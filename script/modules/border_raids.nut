// Border raiding, population flight, harvests and famine.
//
// RAIDS. A settlement whose region borders a region held by a raiding faction it is at war with is
// a border settlement. Each turn of its owner it
//   - loses FLIGHT_PER_NEIGHBOUR of its people per raider-held neighbouring region (up to
//     MAX_FLIGHT), doubled while a raider army stands in its own region or a neighbouring one;
//     a castle loses none of it - the walls hold the people (2026-12-18, Paul: CASTLE_FLIGHT 0);
//     the flight itself was raised 50% the same day (Paul: "up the migrations");
//   - has its turmoil held at TURMOIL_HOLD or more (steady unrest, fading once the war ends);
//   - sends those who fled to the nearest of its owner's settlements that is not on the border.
// Raiders themselves are not affected. The population floor of the settlement's level is kept.
//
// PLUNDER (2026-12-05). Raiding now pays: every person driven from a border settlement while
// raiders ride through its region is worth CAPTIVE_VALUE florins to each raider faction with an
// army standing in that region - cattle, goods and captives. The steppe khanates (SLAVERS) take
// double: their captives go to the Kaffa/Qirim slave markets. The Turkoman beyliks (TURKOMANS)
// take half again: the ghazi frontier drives captives and herds west at swordpoint. Raiders
// merely standing across the
// border (no army in the region) get nothing. The money is written to the raider's treasury at
// the victim's turn start, so it lands in the economy CSV's money column, not tradeIncome.
//
// HARVESTS. The engine rolls the harvest once a year (WORLD_MAP::determine_harvest): a quarter of
// each land mass is set poor or excellent 50/50 and every other region averages its neighbours.
// Right after that roll, European regions are rolled again toward average and worse harvests
// (BIAS_*), and any region whose fertile land is badly devastated gets a poor harvest. A harvest
// turned poor here raises the famine threat from where it stood before the roll, as the engine
// would have.
//
// FAMINE. Devastation keeps a famine floor on its region every turn (DEVASTATION_FAMINE). Famine of
// any cause - bad harvests or devastation - costs each settlement in the region FAMINE_LOSS of its
// people per turn and holds its turmoil at FAMINE_TURMOIL. The engine itself does nothing with
// famine beyond firing the character famine trigger. Raiders starve like everyone else.
// Winter (2026-12-07): in the true winter round every settlement without a granary loses
// WINTER_FAMINE_FACTOR times its famine deaths - the stored surplus is the counterplay.
// BREAD RIOTS (2026-12-10). A city too big to feed itself off its fields buys its bread, so
// famine hits its streets before its granaries: a city-sized, granary-less settlement under
// famine (threat 3+) takes extra turmoil on top of the famine hold - more under extortionate
// taxes, less under cheap ones, less again while grain comes in - a point for a market's overland
// carts, a point for an unblockaded port's grain fleet, the trade that fed Florence and Dijon;
// a hostile fleet picketing the port cuts the sea-borne point (2026-12-10, same day: the EDB
// granary chain's Grain Harbor tier is the stored counterpart, and like any granary it holds
// even under blockade). Turmoil is the whole lever: the engine's own order and
// riot mechanics turn it into rioting and decide what burns. Rarely, when the pressure is real,
// the mob takes the streets outright: BREAD_REVOLT_CHANCE schedules the engine's scripted
// rebellion and the game itself runs the revolt. A granary is full immunity, as against winter.
//
// Lives at <mod>/script/modules/border_raids.nut.

// ---- tuning: raids ------------------------------------------------------------------------------
// Decentralised raiding powers: the Ottomans and the Turkoman beyliks and confederations, the
// Tatar hordes and the Bedouin and Berber tribes. Hafsids and Mamluks are deliberately absent, and
// so are the Kurdish marches (Bitlis): they hold their mountains, they do not ride out of them.
// Albania (2026-12-06): Skanderbeg's war was a chevauchee war - his chevauchees into Ottoman
// Macedonia and Kosovo fed the league, and the stradioti his hills produced became the era's
// famous raiders in Venetian and Neapolitan pay. A raider earns only with an army standing in the
// enemy's border region, so this pays when Albania campaigns, not when it sits in Kruje; and the
// league no longer bleeds population to Ottoman raids it cannot answer. Run 4 (2026-12-06, -ai
// economy): Albania's real settlement income 72/turn against ~3,300 of army and court, so the
// crown cannot live off its two castle-towns however they are taxed.
// Circassia (2026-12-08): the other steppe march. The Xhabze hills rode for captives like the
// horde did - their captives went to the Kaffa markets and their sons to the Mamluk throne - so
// Circassia rides as a slaver (double plunder, like the horde) and, like every raider, does not
// bleed population to the Horde's counter-raids. A raider earns only with an army standing in
// the enemy's border region: the ai_focus.nut plan (the rebel belt, then the Horde from the
// Manych, then the Georgian kingdoms and Trebizond) is what puts those armies there.
local RAIDERS = [
    "ottoman", "aydin", "karaman", "dulkadirs", "ramadanids", "alaiye", "aq_qoyunlu", "qara_qoyunlu",
    "tatars", "horde", "circassia",
    "dabbab", "al_fadl", "banu_uqba", "awlad_sulaym", "hawwara", "al_mughamis",
    "albania"
]
// 2026-12-17: the one raider list, published for the other modules - desertion's foraging cut
// sizes itself from it. Root-table publishes are last-writer-wins; nothing else publishes this.
::raiderFactions <- RAIDERS
const AT_WAR = 600              // diplomacy state for war
const FLIGHT_PER_NEIGHBOUR = 0.015  // 2026-12-18 (Paul): migrations up 50% - the frontier bleeds harder
const MAX_FLIGHT = 0.045            // before the raider-army doubling; 2026-12-18 (Paul): scaled with the 50% rise
const CASTLE_FLIGHT = 0.0           // 2026-12-18 (Paul): castles prevent depopulation - full immunity from raiding flight
const ARMY_FACTOR = 2.0
const TURMOIL_HOLD = 2
const REFUGEES = true           // false: those who flee are simply lost

// Plunder: what a raider earns per person driven from a settlement his army's region holds
// (see header). Tuned so a tatar war on Poland or Moldova is worth a few thousand a turn.
const CAPTIVE_VALUE = 8        // florins per person carried off
local SLAVERS = ["tatars", "horde", "circassia"]   // the slave-market steppe takes double plunder; Circassia's captives go to Kaffa
const SLAVER_FACTOR = 2.0
local TURKOMANS = ["aydin", "karaman", "alaiye", "dulkadirs", "ramadanids", "aq_qoyunlu", "qara_qoyunlu"]   // the ghazi frontier takes half again (the Kurds are no ghazis: they defend, they do not raid)
const TURKOMAN_FACTOR = 1.5

local function inList(list, name) {
    foreach (n in list)
        if (n == name)
            return true
    return false
}

// ---- tuning: harvests and famine ----------------------------------------------------------------
// Region.harvestSuccess: 0 poor, 1 normal, 2 good, 3 excellent.
// Region.famineThreat:   0 ok, 1 hungry, 2-4 famine levels 1-3.
const BIAS_EXCELLENT_TO_GOOD = 50       // % of European excellent harvests that turn out only good
const BIAS_EXCELLENT_TO_NORMAL = 25     // % that turn out normal (the rest stay excellent)
const BIAS_GOOD_TO_NORMAL = 50          // % of good harvests that turn out normal
const BIAS_NORMAL_TO_POOR = 15          // % of normal harvests that fail
const DEVASTATED_POOR_HARVEST = 0.30    // devastated share of fertile tiles that ruins the year's harvest
// devastated share of fertile tiles -> famine floor: hungry, famine 1, famine 2, famine 3
local DEVASTATION_FAMINE = [0.15, 0.30, 0.50, 0.70]
// per famineThreat 0..4: share of the people lost each turn, and the turmoil held
local FAMINE_LOSS = [0.0, 0.0, 0.01, 0.02, 0.04]
local FAMINE_TURMOIL = [0, 0, 1, 2, 3]
const HARVEST_YEAR_COUNTER = "harvest_bias_year"   // event counter: the year the bias last ran
// Winter bites hardest where no granary holds a stored surplus: famine deaths in a granary-less
// settlement are multiplied in the true winter round (turn-derived season, see yearlyHarvest).
const WINTER_FAMINE_FACTOR = 4.0     // famine deaths in a settlement with no granary, winter only
const GRANARY_CHAIN = "granary"
local WINTER_TURN = 2                // same turn-derived seasons as desertion.nut

// ---- tuning: bread riots (2026-12-10) ------------------------------------------------------------
// Cities under real famine (threat 3-4) that have no granary take extra turmoil, re-applied
// while the famine lasts: the counter counts down one turn each round, so a passing famine
// fades and a lasting one holds. BREAD_TURMOIL_CAP keeps a long famine from piling it without
// end. The grain trade absorbs one point per source - the market's overland carts, and the
// port's grain fleet while no hostile fleet pickets it - capped at BREAD_IMPORT_MAX; low taxes
// absorb one; extortionate taxes add one. BREAD_REVOLT_CHANCE is the rare spark: per turn of
// real pressure (2+ points after relief), the engine's own scripted rebellion is scheduled,
// and the game's revolt mechanics run it and decide what burns.
const BREAD_CITY_POP = 3000             // people: a settlement this size must buy its bread
local BREAD_TURMOIL = [0, 0, 0, 1, 2]   // per famineThreat: extra turmoil a hungry city takes
const BREAD_IMPORT_MAX = 2              // import relief cap: one point per source (market, port)
const BREAD_TURMOIL_CAP = 6             // do not pile the counter higher than this
const BREAD_REVOLT_CHANCE = 4            // % per turn of real pressure: schedule the revolt
const MARKET_CHAIN = "market"

// ---- tuning: port blockade (2026-12-10) ---------------------------------------------------------
// The port_blocked hidden resource is declared in export_descr_buildings.txt (this engine's
// master list lives there, unlike vanilla's descr_regions) but no region carries it in
// descr_regions: it exists only at runtime. Region.setHiddenResource writes the live mask the
// EDB's hidden_resource conditions read, so a blockading fleet cuts the Grain Harbor's trade
// and flips its comfort to panic in pure data, with no script-side bookkeeping of effects.
// Not saved: rebuilt every faction's turn and at campaign/reload, before anyone builds or
// collects. Region-granular (one city per region here); the bread-riot import relief above
// keeps its own settlement-precise Port.isBlockaded read.
const PORT_BLOCKED_HR = "port_blocked"

// Europe: regions carrying one of these core_/aor_ resources (the European halves of the trad_*
// aliases in export_descr_buildings.txt), plus the untagged European regions in EUROPE_EXTRA.
// Georgia, Trebizond, Cyprus, the Pontic steppe and Crimea are left to the engine's own roll.
local EUROPE_RESOURCES = [
    "core_hungary", "core_poland", "core_croatia", "core_cilli", "core_bosnia", "core_ragusa",
    "core_serbia", "core_albania", "core_bulgaria", "core_romania", "core_byzantine", "core_epirus",
    "core_rhodes", "core_venice", "core_milan", "core_genoa", "core_florence", "core_papal",
    "core_ferrara", "core_trinacria", "core_swiss", "core_austria", "core_bavaria", "core_germany",
    "core_bohemia", "core_kiev", "core_anjou", "core_burgundy", "core_savoy", "core_france",
    "core_freiburg", "core_wurttemberg", "core_tyrol", "core_landshut", "core_athens",
    "core_gattilusi", "core_frankopans", "core_archipelago", "core_siena", "core_wallachia",
    "core_moldova", "core_tuscany",
    "aor_albania", "aor_transylvania", "aor_steppe", "aor_italy", "aor_dalmatia", "aor_poland",
    "aor_milan", "aor_suceava", "aor_low_countries", "aor_rhine", "aor_alps", "aor_burgundy",
    "aor_provence", "aor_northern_hungary", "aor_silesia", "aor_france", "aor_wallonia"
]
local EUROPE_EXTRA = ["Krusevac_Region", "Pavlovac_Region", "Pozega_Region",
                      "Monemvasia_Region", "Skyros_Region", "Sitia_Region"]

local math = require("math")

// ---- session caches -----------------------------------------------------------------------------
local neighbours = {}           // region id -> [neighbour region ids], read once per session
local S = { raiderIds = null, europe = null }
local famineSeen = {}           // region id -> famineThreat at its owner's last turn (pre-roll value)

local function raiderIds() {
    if (S.raiderIds != null)
        return S.raiderIds
    local names = {}
    foreach (n in RAIDERS)
        names[n] <- true
    local ids = {}
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (f != null && (f.name in names))
            ids[f.id] <- true
    }
    S.raiderIds = ids
    return ids
}

local function neighboursOf(regionId) {
    if (regionId in neighbours)
        return neighbours[regionId]
    local list = []
    local r = ::stratMap.region(regionId)
    if (r != null) {
        for (local i = 0; i < r.neighbourCount; i++) {
            local nb = r.neighbour(i)
            if (nb != null)
                list.append(nb.regionId)
        }
    }
    neighbours[regionId] <- list
    return list
}

// The raider factions with an army standing in the region (empty when none).
local function raiderArmiesIn(regionId, enemies) {
    local found = []
    local r = ::stratMap.region(regionId)
    if (r == null)
        return found
    for (local i = 0; i < r.armyCount; i++) {
        local a = r.army(i)
        if (a != null && a.faction != null && (a.faction.id in enemies)) {
            local seen = false
            foreach (f in found)
                if (f.id == a.faction.id) {
                    seen = true
                    break
                }
            if (!seen)
                found.append(a.faction)
        }
    }
    return found
}

// Just "is any raider army standing here": returns on the first hit, no array built. This runs per
// neighbouring region per border settlement per faction turn, so it must stay allocation-free.
local function raiderArmyIn(regionId, enemies) {
    local r = ::stratMap.region(regionId)
    if (r == null)
        return false
    for (local i = 0; i < r.armyCount; i++) {
        local a = r.army(i)
        if (a != null && a.faction != null && (a.faction.id in enemies))
            return true
    }
    return false
}

// region id -> true for every European land region, built once per session
local function europe() {
    if (S.europe != null)
        return S.europe
    local extra = {}
    foreach (n in EUROPE_EXTRA)
        extra[n] <- true
    local set = {}
    for (local id = 0; id < ::stratMap.regionCount(); id++) {
        local r = ::stratMap.region(id)
        if (r == null || r.isSea)
            continue
        if (r.name in extra) {
            set[id] <- true
            continue
        }
        foreach (res in EUROPE_RESOURCES) {
            if (r.hasHiddenResource(res)) {
                set[id] <- true
                break
            }
        }
    }
    S.europe = set
    return set
}

local function devastatedShare(r) {
    local fertile = r.fertileTileCount
    if (fertile <= 0)
        return 0.0
    return r.devastatedTileCount.tofloat() / fertile
}

local function devastationFloor(r) {
    local share = devastatedShare(r)
    for (local i = DEVASTATION_FAMINE.len() - 1; i >= 0; i--)
        if (share >= DEVASTATION_FAMINE[i])
            return i + 1
    return 0
}

// ---- the yearly harvest pass --------------------------------------------------------------------
// The engine rolls the harvest at the END of the summer round (CALENDER::year_event_due, the summer
// slot of the season sequence), so this runs on the first faction turn of the following autumn
// round. The year it last ran is kept in an event counter, which is saved with the campaign, so a
// reload never rolls a year twice. Never on a campaign's opening turn: nothing has been rolled yet.
// 2026-12-05: campaign().season is misreported by the engine (0 on 3 of every 4 rounds; see
// winter_season.nut), so the season is turn-derived: start_date "1448 summer" + timescale 0.25 ->
// turn 0 = summer, 1 = autumn, 2 = winter, 3 = spring. This used to wait for season == 3, which the
// engine never reports, so the yearly harvest pass never ran at all. The roll follows true summer
// (turn % 4 == 0), so the pass runs on the first true autumn turn (turn % 4 == 1) of each year.
local ROLL_FOLLOWS_TURN = 1     // true autumn: the first faction turn after the true summer roll
local function yearlyHarvest() {
    local campaign = ::game.campaign()
    if (campaign.turnNumber < 1 || (campaign.turnNumber % 4) != ROLL_FOLLOWS_TURN)
        return
    local year = campaign.year.tointeger()
    local last = campaign.getEventCounter(HARVEST_YEAR_COUNTER)
    if (last != null && last == year)
        return
    campaign.setEventCounter(HARVEST_YEAR_COUNTER, year)

    local eu = europe()
    local failed = 0
    local devastated = 0
    for (local id = 0; id < ::stratMap.regionCount(); id++) {
        local r = ::stratMap.region(id)
        if (r == null || r.isSea)
            continue
        local h = r.harvestSuccess
        local was = h
        if (id in eu) {
            local roll = math.rand() % 100
            if (h == 3) {
                if (roll < BIAS_EXCELLENT_TO_NORMAL)
                    h = 1
                else if (roll < BIAS_EXCELLENT_TO_NORMAL + BIAS_EXCELLENT_TO_GOOD)
                    h = 2
            }
            else if (h == 2) {
                if (roll < BIAS_GOOD_TO_NORMAL)
                    h = 1
            }
            else if (h == 1) {
                if (roll < BIAS_NORMAL_TO_POOR)
                    h = 0
            }
        }
        if (h > 0 && devastatedShare(r) >= DEVASTATED_POOR_HARVEST) {
            h = 0
            devastated++
        }
        if (h == was)
            continue
        r.harvestSuccess = h
        if (h == 0 && was != 0) {
            // the engine reset the threat for a harvest it rolled as not poor; a poor one raises it
            local before = (id in famineSeen) ? famineSeen[id] : 0
            local t = before + 1
            r.famineThreat = t > 4 ? 4 : t
            failed++
        }
    }
    println("famine: harvest year " + year + " - " + failed + " harvests failed (" + devastated + " to devastation)")
}

// ---- famine for one faction's settlements -------------------------------------------------------
local function isWinter() {
    local c = ::game.campaign()
    return (c != null) ? ((c.turnNumber % 4) == WINTER_TURN) : false
}

// Any granary level stores the surplus. buildingOfChain walks constructed buildings only, so a
// settlement building one now counts as granary-less this winter. Defensive, as in bank_loans.
local function hasGranary(s) {
    local b = null
    try { b = s.buildingOfChain(GRANARY_CHAIN) } catch (_e) { b = null }
    return b != null
}

// The grain trade: a market of any level, or a port. Same defensive walk as hasGranary.
local function hasChainBuilt(s, chain) {
    local b = null
    try { b = s.buildingOfChain(chain) } catch (_e) { b = null }
    return b != null
}

// The grain fleet's fate: a fleet on the dock or an army picketing the land section, straight
// from the engine's own port state (Port.isBlockaded). Defensive, as hasGranary.
local function portBlockaded(s) {
    local p = null
    try { p = s.port } catch (_e) { p = null }
    return p != null && p.isBlockaded
}

// 2026-12-10: write the live port_blocked mask for the EDB. One city per region here, so the
// settlement's own port decides its region's flag; a region with no port is never touched, and
// the flag cannot go stale (a port never disappears - capture only changes whose turn rewrites it).
// Per faction, before that faction builds or collects; the all-faction pass below covers loads.
local function syncPortBlocked(faction) {
    for (local i = 0; i < faction.settlementCount; i++) {
        local s = faction.settlement(i)
        if (s == null || !s.valid)
            continue
        local hasPort = false
        try { hasPort = s.hasPort } catch (_e) { hasPort = false }
        if (!hasPort)
            continue
        local r = ::stratMap.region(s.regionId)
        if (r == null)
            continue
        try { r.setHiddenResource(PORT_BLOCKED_HR, portBlockaded(s)) } catch (_e) { }
    }
}

local function syncAllPortBlocked() {
    local n = 0
    try { n = ::game.factionCount() } catch (_e) { return }
    for (local i = 0; i < n; i++) {
        local f = null
        try { f = ::game.faction(i) } catch (_e) { f = null }
        if (f != null)
            syncPortBlocked(f)
    }
}

local function famineFaction(faction) {
    local isLocal = faction.id == ::game.localFactionId()
    local winter = isWinter()
    local lines = []
    local done = {}
    for (local i = 0; i < faction.settlementCount; i++) {
        local s = faction.settlement(i)
        if (s == null || !s.valid)
            continue
        local rid = s.regionId
        local r = ::stratMap.region(rid)
        if (r == null)
            continue
        if (!(rid in done)) {
            done[rid] <- true
            local floor = devastationFloor(r)
            if (floor > r.famineThreat)
                r.famineThreat = floor
            famineSeen[rid] <- r.famineThreat
        }
        local t = r.famineThreat
        if (t < 0)
            t = 0
        if (t >= FAMINE_LOSS.len())
            t = FAMINE_LOSS.len() - 1
        if (FAMINE_TURMOIL[t] > 0 && s.turmoil < FAMINE_TURMOIL[t])
            s.turmoil = FAMINE_TURMOIL[t]

        // 2026-12-10 bread riots: urban hunger turns to street pressure before it kills. The
        // engine's own riot mechanics do the rest - scriptRebel only lights the fuse.
        if (t >= 3 && !s.isCastle && s.population >= BREAD_CITY_POP && !hasGranary(s)) {
            local bread = BREAD_TURMOIL[t]
            local cut = s.hasPort && portBlockaded(s)    // a fleet strangles the grain route
            local relief = 0
            if (hasChainBuilt(s, MARKET_CHAIN))
                relief += 1                          // overland carts keep coming
            if (s.hasPort && !cut)
                relief += 1                          // the grain fleet is in
            if (relief > BREAD_IMPORT_MAX)
                relief = BREAD_IMPORT_MAX
            bread -= relief
            if (s.taxLevel >= 3)
                bread += 1                          // a loaf at a day's wage
            else if (s.taxLevel == 0)
                bread -= 1                          // cheap bread calms the crowd
            if (bread > 0) {
                if (s.turmoil < BREAD_TURMOIL_CAP)
                    s.turmoil = s.turmoil + bread
                if (isLocal)
                    lines.append(s.displayName + ": bread riots - the crowds demand grain"
                                 + (s.taxLevel >= 3 ? ", priced out by the tax" : "")
                                 + (cut ? ", the port is blockaded" : ""))
                if (bread >= 2 && (math.rand() % 100) < BREAD_REVOLT_CHANCE) {
                    s.scriptRebel = 1               // the engine runs the revolt, and the burning
                    if (isLocal)
                        lines.append(s.displayName + ": the mob has taken the streets")
                    println("bread riots: " + faction.name + " - revolt in " + s.displayName)
                }
            }
        }
        else if (s.scriptRebel != 0)
            s.scriptRebel = 0                       // the famine passed: withdraw the request

        if (FAMINE_LOSS[t] <= 0.0)
            continue
        local loss = FAMINE_LOSS[t]
        local noGranary = false
        if (winter) {
            noGranary = !hasGranary(s)
            if (noGranary)
                loss *= WINTER_FAMINE_FACTOR
        }
        local pop = s.population
        local dead = (pop * loss).tointeger()
        if (pop - dead < s.populationMin)
            dead = pop - s.populationMin
        if (dead <= 0)
            continue
        s.population = pop - dead
        if (isLocal)
            lines.append(s.displayName + ": famine (level " + (t - 1) + ") - " + dead + " starved or left"
                         + (devastatedShare(r) >= DEVASTATION_FAMINE[0] ? ", the fields lie waste" : "")
                         + (noGranary ? ", no granary against the winter" : ""))
    }
    if (isLocal) {
        foreach (l in lines)
            println("famine: " + l)
    }
    return lines
}

// ---- the notices: sections of the one turn-start event message (script/turn_report.nut) ---------
local turnReport = require("turn_report")
turnReport.expect("raids", "Raids on the frontier", 1, "tsardoms_border_raids")   // ui/slavic/eventpics/
turnReport.expect("famine", "Hunger in the provinces", 2, "tsardoms_border_raids")

// 2026-12-18 (Paul): disclaimers at the bottom of each section - what is happening, why, how to stop it
const RAID_NOTE = "Riding war: while a raider realm holds a neighbouring region, its people flee the frontier each turn - raider armies riding through double the flight, and the raiders grow rich on what they carry off. The fled are not lost: they migrate to your interior towns. A castle holds its people behind its walls - no one flees a fortified seat. End the war, or fortify the frontier."
const FAMINE_NOTE = "Hunger follows failed harvests and fields devastated by war; while it lasts it takes its share of the people each turn, and a granary-less winter is four times as deadly. Build granaries - against the winter famine a granary is full immunity - and when the crowds gather keep the bread cheap: low taxes calm them, and markets and open ports bring grain in."

// ---- the faction's turn: raids ------------------------------------------------------------------
local function processFaction(faction) {
    if (faction.name == "slave")        // rebels: not a realm, and hundreds of scattered stacks
        return
    local raiders = raiderIds()
    if (faction.id in raiders)
        return

    // raiders this faction is at war with, asked once this turn
    local enemies = {}
    local campaign = ::game.campaign()
    foreach (rid, _ in raiders) {
        local d = campaign.diplomacyWith(faction.id, rid)
        if (d != null && d.state >= AT_WAR)
            enemies[rid] <- true
    }
    if (enemies.len() == 0)
        return

    // pass 1: which settlements are on the border, and how hard
    local border = []
    local interior = []
    for (local i = 0; i < faction.settlementCount; i++) {
        local s = faction.settlement(i)
        if (s == null || !s.valid)
            continue
        local count = 0
        local present = raiderArmiesIn(s.regionId, enemies)   // raiders riding through: they take plunder
        local armies = present.len() > 0
        foreach (nb in neighboursOf(s.regionId)) {
            local owner = ::game.regionOwner(nb)
            if (owner != null && (owner.id in enemies)) {
                count++
                if (!armies && raiderArmyIn(nb, enemies))
                    armies = true
            }
        }
        if (count > 0)
            border.append({ s = s, count = count, armies = armies, present = present })
        else
            interior.append(s)
    }

    // pass 2: flight, unrest, refugees
    local isLocal = faction.id == ::game.localFactionId()
    local lines = []
    foreach (b in border) {
        local s = b.s
        local flight = FLIGHT_PER_NEIGHBOUR * b.count
        flight = flight > MAX_FLIGHT ? MAX_FLIGHT : flight
        if (b.armies)
            flight *= ARMY_FACTOR
        if (s.isCastle)
            flight *= CASTLE_FLIGHT    // 2026-12-18 (Paul): the walls hold the people - turmoil still rises, no one flees
        local pop = s.population
        local floor = s.populationMin
        local fled = (pop * flight).tointeger()
        if (pop - fled < floor)
            fled = pop - floor
        if (s.turmoil < TURMOIL_HOLD)
            s.turmoil = TURMOIL_HOLD
        if (fled <= 0)
            continue
        s.population = pop - fled

        // plunder: every raider with an army in the region carries off captives and cattle
        foreach (rf in b.present) {
            local take = fled * CAPTIVE_VALUE
            if (inList(SLAVERS, rf.name))
                take = (take * SLAVER_FACTOR).tointeger()
            else if (inList(TURKOMANS, rf.name))
                take = (take * TURKOMAN_FACTOR).tointeger()
            try {
                rf.money = rf.money + take
                println("border raids: " + rf.name + " carried off " + take + " florins from "
                        + s.displayName + " (" + fled + " captives)")
            }
            catch (err) {
                println("border raids: plunder FAILED - " + err)
            }
        }

        local haven = null
        if (REFUGEES && interior.len() > 0) {
            local best = -1
            foreach (t in interior) {
                local dx = t.tileX - s.tileX
                local dy = t.tileY - s.tileY
                local d2 = dx * dx + dy * dy
                if (best < 0 || d2 < best) {
                    best = d2
                    haven = t
                }
            }
            haven.population = haven.population + fled
        }
        if (isLocal)
            lines.append(s.displayName + ": " + fled + " fled" + (b.armies ? " from raiders in the area" : " the frontier")
                         + (haven != null ? ", to " + haven.displayName : ""))
    }

    if (isLocal) {
        foreach (l in lines)
            println("border raids: " + l)
    }
    return lines
}

::events.on("FactionTurnStart", function(e) {
    local f = null
    local lines = null
    local famine = null
    try {
        yearlyHarvest()
    }
    catch (err) {
        println("famine: harvest FAILED - " + err)
    }
    try {
        f = e.faction
        if (f != null)
            lines = processFaction(f)
    }
    catch (err) {
        println("border raids: FAILED - " + err)
    }
    try {
        if (f != null && f.name != "slave")
            famine = famineFaction(f)
    }
    catch (err) {
        println("famine: FAILED - " + err)
    }
    try {
        if (f != null)
            syncPortBlocked(f)   // slave too: a rebel port can be picketed, the mask should not lie
    }
    catch (err) {
        println("port blocked: FAILED - " + err)
    }
    try {
        if (f != null && f.id == ::game.localFactionId()) {
            if (lines != null && lines.len() > 0)
                lines.append(RAID_NOTE)    // 2026-12-18 (Paul): the disclaimer rides at the bottom of the section
            if (famine != null && famine.len() > 0)
                famine.append(FAMINE_NOTE)
            turnReport.report("raids", lines)
            turnReport.report("famine", famine)
        }
    }
    catch (err) {
        println("border raids: report FAILED - " + err)
    }
})

// Not saved: the mask is rebuilt from descr_regions at every load, so re-derive it before the
// first faction acts (campaignMapLoaded: new campaign and saved-game loads, GameReloaded: same).
::events.on("campaignMapLoaded", function() { syncAllPortBlocked() }) // 2026-12-11 hook passes no args (was function(_e))
::events.on("GameReloaded", function(_e) { syncAllPortBlocked() })

println("border raids: ready (with harvests, famine and blockades)")
