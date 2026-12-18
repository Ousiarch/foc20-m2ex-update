// Mercenary camps (2026-12-12) - the guild-like camp, per Paul's rulings: module-offered
// popup (the guild_system pattern), standing fed by war state + treasury + mercenary hires,
// fondaco-scale pre-placement at the historical muster markets (descr_strat), famous named
// companies keep roaming (mercenary_companies.nut untouched), a few far bands kept as spice.
//
// The mercenary_barracks chain (mercenary_camp -> mercenary_barracks) stays a normal EDB chain
// with one gate change: level 1 requires the never-set merc_camp_charter event counter, so
// nobody can BUILD a camp - it comes to you. This module owns everything else:
//
//   - STANDING, per settlement, saved with the campaign (persistent.mercCamps):
//       +6/turn to every settlement of a faction at war, -2/turn at peace,
//       +2/turn while the faction treasury holds 5000+,
//       +8 per mercenary-pool hire (HireMercenaries) at the hiring settlement.
//     The war state is read live through Campaign.diplomacyWith(...).state (600 = at war).
//   - OFFER at standing 100: a captain petitions (native choice popup via raiseEvent, the
//     random_mercenary_offers pattern); accepting charges 1200 (the EDB cost) and creates the
//     camp through Settlement.createBuilding. Declining costs 30 standing and closes that
//     settlement to petitions for 10 turns. One petition per faction at a time, best standing
//     wins, settlement must be large enough for the EDB settlement_min.
//   - AI factions get no popup: the camp is created directly at the same threshold, charged,
//     max 2 module-spawned camps per faction (the descr_strat pre-placements do not count).
//   - UPGRADE to mercenary_barracks at standing 250 in a regional capital, charged 6400, for
//     every faction without a popup - the guild upgrade precedent. The level-2 EDB gate
//     (regional_capital) stays player-buildable, so a camp holder may also raise the barracks
//     himself; the module checks the current level first, the two paths cannot collide.
//
//   - YEARLY BANDS (2026-12-12, Paul's rework; winter season + next-turn arrival the same
//     night): each campaign year each region group re-rolls 2 of its bands (all of them when
//     the group has fewer) - the reroll comes with the WINTER turn (turn % 4 == 3, the
//     corrected derivation, see isWinter below; campaign().season is engine-broken), and the
//     bands then hire ALL YEAR ROUND until the next winter's reroll (2026-12-12 night, Paul:
//     "have them all year round and just reroll on winter"). The roll feeds the BAND LOGOS on the camp
//     building's own details card - the same anchor the government integration circles ride
//     (the 48px band flush under the card's picture-block rule, centred on the picture): a
//     logo hires the WHOLE band at once. The band ARRIVES ONE TURN LATER ("delay arrival by
//     1 turn"): the coin is charged at the hire, the tile is picked then, and a mercenary
//     captain (a spawned general with the Mercenary_Leader trait) musters on that tile with
//     every roster card (BAND_UNITS below - the EDB trio the old pool lines carried, 2/2/1
//     cards) on the hiring faction's next turn; the queue rides the persistent table, so a
//     save between hire and arrival keeps the band on its way. Priced at the roster's recruit
//     costs with the markup (MARKUP), rounded up to 25. One hire per band per settlement per
//     roll cycle (rollCycle below); the AI hires the same way, one band per faction per turn,
//     when the treasury holds the price times AI_BAND_RESERVE.
//     The camps' own pools now hold only the always-on specialists (gunpowder, bombards,
//     corsairs, the galiot - the only units that are supposed to sit in the camp's own hire
//     list, Paul's ruling); the old band pool lines are retrain-only repair rows now, so a
//     hired band's casualties are repaired at any camp of the group. Region groups, matching
//     the EDB hidden-resource gates: romania, bulgaria, turkish, serbia, dalmatia, albania,
//     italy, frankish, hungary, poland, tatar, caucasus, colonies (maritime coasts).
//
// Console: EX.mercCamps.standings() dumps the tracked standing table; EX.mercCamps.bands()
//     dumps the current yearly band set; EX.mercCamps.hires() dumps the band hires;
//     EX.mercCamps.pending() dumps the bands on their way (hired, arriving next turn);
//     EX.mercCamps.reroll() forces a re-roll now.

const OFFER_AT          = 100
const UPGRADE_AT        = 250
const WAR_FEED          = 6
const PEACE_DECAY       = 2
const RICH_FEED         = 2
const RICH_TREASURY     = 5000
const HIRE_FEED         = 8
const HIRE_FEED_EACH    = 2
const DECLINE_PENALTY   = 30
const DECLINE_COOLDOWN  = 10
const CAMP_COST         = 1200
const BARRACKS_COST     = 6400
const SPAWN_CAP         = 2
const CHAIN             = "mercenary_barracks"
const CAMP_LEVEL        = "mercenary_camp"
const BARRACKS_LEVEL    = "mercenary_barracks"
const EVENT             = "MERC_CAMP_PETITION"
// 2026-12-12 the band rework (Paul): the bands are hired as FULL mini-armies through the logos
const MARKUP            = 1.5   // the hire price is the roster's recruit costs with the markup
const PRICE_STEP        = 25    // prices round up to the nearest step
const AI_BAND_RESERVE   = 2     // an AI hire keeps this many times the price in the treasury
const CARD              = "building_info_scroll"   // the camp building details card
// the fallback card slot, 1080p physical pixels (the live anchor is walked in BandLogos.frame;
// same values as gov_reform - the card, the building picture, the rule under the picture block)
const CARD_X = 82
const CARD_Y = 46
const CARD_W = 795
const CARD_H = 700
const IMG_X = 198
const IMG_Y = 82
const IMG_W = 562
const IMG_H = 344
const RULE_GAP = 11

local persistent = require("game.persistent")
local math = require("math")   //2026-12-12 the border_raids/elective_succession idiom: math.* needs the require

local function say(what) {
    println("mercenary_camps: " + what)
}

local warned = {}
local function warnOnce(key, what) {
    if (key in warned)
        return
    warned[key] <- true
    println("mercenary_camps: " + what)
}

// ---- persistent state ------------------------------------------------------------------------------

local function st() {
    if (!("mercCamps" in persistent)) persistent.mercCamps <- {}
    local t = persistent.mercCamps
    if (!("standing" in t)) t.standing <- {}
    if (!("pending" in t)) t.pending <- {}     // faction name -> settlement name
    if (!("cooldown" in t)) t.cooldown <- {}   // settlement name -> turn stamp
    if (!("spawned" in t)) t.spawned <- {}     // faction name -> module-spawned camp count
    if (!("hires" in t)) t.hires <- {}         // 2026-12-12 "settlement|group/band" -> hire year
    if (!("bandArrivals" in t)) t.bandArrivals <- {}   // 2026-12-12 night: faction name -> array of hired bands awaiting their arrival turn
    return t
}

local function getStanding(t, name) {
    return (name in t.standing) ? t.standing[name] : 0
}

local function addStanding(t, name, pts) {
    local v = getStanding(t, name) + pts
    if (v < 0) v = 0
    if (v > 999) v = 999
    t.standing[name] <- v
}

// ---- helpers ---------------------------------------------------------------------------------------

local function counter(c, name) {
    local v = null
    try { v = c.getEventCounter(name) } catch (_e) {}
    return v == null ? 0 : v
}

// 2026-12-12 night (Paul: "open recruitment in winter"), corrected same night (Paul: "winter
// actually starts on turn 4", counting his turns 1-based): the band muster season, turn-derived,
// never campaign().season. TRUE winter = turnNumber % 4 == 3: the engine's own turn-start log
// lines print "year 1448, season summer" for c.turnNumber 0, 1 AND 2 - the first non-summer
// round is 3 (the player's 4th turn), and the engine's campaign().season returns 0 (SUMMER, the
// Dec-5 winter_season.nut header mislabeled it "winter") on exactly the % 4 != 3 rounds. The
// old calendar-model guess (0 summer, 1 autumn, 2 winter) was wrong; see winter_season.nut.
const WINTER_TURN = 3
local function isWinter(c) {
    try {
        return (c.turnNumber % 4) == WINTER_TURN
    }
    catch (_e) {
        return false
    }
}

local function isAI(c, f) {
    try {
        return ::legacy.cond(c, "I_IsFactionAIControlled " + f.name, f.name)
    }
    catch (_e) {
        return false
    }
}

local function settlementByName(f, name) {
    for (local i = 0; i < f.settlementCount; i++) {
        local s = null
        try { s = f.settlement(i) } catch (_e) {}
        if (s != null && s.valid && s.name == name)
            return s
    }
    return null
}

local function isRegionalCapital(s) {
    try {
        local r = ::stratMap.region(s.regionId)
        return r != null && r.hasHiddenResource("regional_capital")
    }
    catch (_e) {
        return false
    }
}

// settlement big enough for the camp's EDB settlement_min - mirrors guild_system's level check,
// deliberately WITHOUT canConstruct: the charter gate is meant to refuse everyone
local campMinLevel = null
local function bigEnough(s) {
    try {
        if (campMinLevel == null) {
            local bt = ::buildings.byName(CHAIN)
            campMinLevel = ::buildings.levelMinSettlement(::buildings.level(bt, 0))
        }
        return s.level >= campMinLevel
    }
    catch (e) {
        warnOnce("minlevel", "camp settlement-min lookup failed - " + e)
        return true    // refuse nobody on a lookup failure
    }
}

local function hasCamp(s) {
    try {
        return s.buildingOfChain(CHAIN) != null
    }
    catch (_e) {
        return true   // on a broken probe, treat as present: never offer
    }
}

local function atWar(c, f) {
    for (local i = 0; i < ::game.factionCount(); i++) {
        local g = null
        try { g = ::game.faction(i) } catch (_e) {}
        if (g == null || !g.valid || g.name == f.name || g.name == "slave")
            continue
        local d = null
        try { d = c.diplomacyWith(f.id, g.id) } catch (_e) {}
        if (d != null && d.state == 600)
            return true
    }
    return false
}

local function makeCamp(c, f, s) {
    local t = st()
    if (f.money < CAMP_COST) {
        say(s.name + ": the captain waits for a fuller treasury (" + CAMP_COST + ")")
        return false
    }
    local b = null
    try { b = s.createBuilding(CAMP_LEVEL) }
    catch (err) { warnOnce("create:" + s.name, "createBuilding threw at " + s.name + " - " + err) }
    if (b == null) {
        // belt and braces: should createBuilding ever honour the requires gates, flip the
        // never-set charter counter for the duration of this synchronous call
        c.setEventCounter("merc_camp_charter", 1)
        try { b = s.createBuilding(CAMP_LEVEL) }
        catch (err) { warnOnce("create2:" + s.name, "createBuilding (charter flip) threw at " + s.name + " - " + err) }
        c.setEventCounter("merc_camp_charter", 0)
    }
    if (b == null) {
        warnOnce("refused:" + s.name, "createBuilding(" + CAMP_LEVEL + ") refused at " + s.name + " for " + f.name)
        return false
    }
    f.money = f.money - CAMP_COST
    t.spawned[f.name] <- ((f.name in t.spawned) ? t.spawned[f.name] : 0) + 1
    say(s.name + " (" + f.name + "): mercenary camp established for " + CAMP_COST)
    return true
}

// ---- the yearly band roll (2026-12-12) --------------------------------------------------------------

// Region groups -> band ids. The EDB pool line for a band unit carries
//   requires ... and hidden_resource <group gate> and event_counter merc_band_<group>_<band> 1
// so a camp in the group's regions offers exactly the bands whose counters are on. Counters
// are saved campaign state: no live EDB edits, no save/load hazards.

const BAND_ROLL = 2          // bands each group offers per year (fewer if the group has fewer)

local BAND_GROUPS = {
    romania   = ["vlach_horse", "vlach_foot", "vlach_scout"],
    bulgaria  = ["voynuk", "bulgarian_foot"],
    turkish   = ["turkoman_horse", "turkoman_raid"],
    serbia    = ["serb_horse", "serb_foot", "bosnian"],
    dalmatia  = ["uskok", "hajduk"],
    albania   = ["arvanite_horse", "albanian_foot"],
    italy     = ["condotta_pike", "condotta_shot"],
    frankish  = ["frankish_company", "flemish_band"],
    hungary   = ["black_army", "hussite", "border"],
    poland    = ["ruthenian", "boyar"],
    tatar     = ["tatar_horse", "steppe_raid"],
    caucasus  = ["armenian", "shirvan"],
    persian   = ["persian_foot", "persian_mount", "persian_forest"],   //2026-12-13 turcoman port
    colonies  = ["latin_band", "colonial_marines"],
}

local function rollBands(c, verbose) {
    local t = st()
    local names = []
    foreach (group, bands in BAND_GROUPS) {
        local pool = clone bands
        local want = (bands.len() < BAND_ROLL) ? bands.len() : BAND_ROLL
        local picked = []
        for (local n = 0; n < want; n++) {
            local i = math.rand() % pool.len()   //2026-12-12 math.rand(): the campaign-seeded RNG (bare rand() does not exist here)
            picked.append(pool[i])
            pool.remove(i)
        }
        foreach (b in bands)
            c.setEventCounter("merc_band_" + group + "_" + b, 0)
        foreach (b in picked) {
            c.setEventCounter("merc_band_" + group + "_" + b, 1)
            names.append(group + "/" + b)
        }
    }
    local line = ""
    foreach (n in names)
        line = line + (line == "" ? "" : ", ") + n
    t.bands <- {}            // 2026-12-12 night: a TABLE, not an array - tables are the one shape
                             // the persistent store is known to round-trip (the mercenary_companies
                             // warSnapshot rule); a save+reload must not lose the roll
    foreach (n in names)
        t.bands[n] <- 1
    if (verbose)
        println("mercenary_camps: yearly bands - " + line)
}

// ---- the band hire (2026-12-12, Paul's rework) ------------------------------------------------------
// A band is a fixed mini-army: [unit, cards] pairs, the counts taken verbatim from the EDB
// trio the old pool lines carried (their pool initials - 2/2/1 cards). The unit names are the
// internal EDU types of the camp chain's retrain-only repair rows, so what a logo hires is
// exactly what a camp of the group can repair.

local BAND_UNITS = {
    romania = {
        vlach_horse = [["Viteji Horse Archers", 2], ["wallachia Calarasi Horse Archers", 2], ["wallachia Curteni Light Cavalry", 1]],
        vlach_foot  = [["Mosneni Archers", 2], ["Vlach Warriors", 1], ["Voinici Spearmen", 2]],
        vlach_scout = [["Mosneni Archers", 1], ["Vlach Horsemen", 2], ["wallachia Calarasi Horse Archers", 1]],
    },
    bulgaria = {
        voynuk         = [["Voynuk Auxiliaries", 2], ["Bulgarian Bowmen", 2], ["Vlach Warriors", 1]],
        bulgarian_foot = [["Bulgarian Bowmen", 2], ["Hajduks", 1], ["Dinaric Archers", 1]],
    },
    turkish = {
        turkoman_horse = [["Turkmen Tribal Horsemen", 2], ["Turkoman Medium Cavalry", 2], ["Turkoman Lancers", 1]],
        turkoman_raid  = [["Turkmen Tribal Horsemen", 2], ["Martolos", 2], ["Tatar Foot Archers", 1]],
    },
    serbia = {
        serb_horse = [["Serbian Knights", 1], ["Serbian Gusars Mercs", 2], ["Vlach Horsemen", 1]],
        serb_foot  = [["Krajisnici", 2], ["Serbian Gusars Mercs", 1], ["Bosnian Axemen", 2]],
        bosnian    = [["Bosnian Axemen", 2], ["Hajduks", 2], ["Vlach Warriors", 1]],
    },
    dalmatia = {
        uskok  = [["Uskok Arquebusiers", 2], ["Dinaric Archers", 2], ["Hajduks", 2]],
        hajduk = [["Hajduks", 2], ["Dinaric Archers", 2], ["Vlach Warriors", 1]],
    },
    albania = {
        arvanite_horse = [["Albanian Cavalry", 2], ["Albanian Horse Archers", 1], ["Arvanite Heavy Lancers", 2]],
        albanian_foot  = [["Albanian Archers", 2], ["Albanian Horse Archers", 2], ["Arvanite Heavy Lancers", 1]],
    },
    italy = {
        condotta_pike = [["Condotta Pikemen", 2], ["Dismounted Armigeri", 1], ["Sienese Pavise Crossbowmen", 1]],
        condotta_shot = [["Condotta Handgunners", 2], ["Guastatori Marauders", 2], ["Mercenary Crossbowmen", 2]],
    },
    frankish = {
        frankish_company = [["French Knights", 1], ["English Men at Arms", 2], ["English Longbowmen", 2]],
        flemish_band     = [["Flemish Pikemen", 2], ["Burgundian Archers", 2], ["French Spearmen", 1]],
    },
    hungary = {
        black_army = [["Hungarian Mercenary Swordsmen", 2], ["Hungarian Mercenary Halberdiers", 2], ["Hussite Pavise Handgunners", 1]],
        hussite    = [["Hussite Halberdiers", 2], ["Hussite Pavise Crossbowmen", 2], ["Hussite Pavise Handgunners", 1]],
        border     = [["Plaiesi Border Riders", 2], ["Hungarian Mercenary Spearmen", 2], ["Hajduks", 1]],
    },
    poland = {
        ruthenian = [["Ruthenian Spearmen", 2], ["Lithuanian Boyars", 2], ["Cossack Marauders", 1]],
        boyar     = [["Lithuanian Boyars", 2], ["Ruthenian Spearmen", 2], ["Tatar Foot Archers", 1]],
    },
    tatar = {
        tatar_horse = [["Tatar Horse Archers Mercs", 2], ["Tatar Lancers", 2], ["Tatar Foot Archers", 1]],
        steppe_raid = [["Tatar Horse Archers Mercs", 2], ["Cossack Marauders", 2], ["Tatar Lancers", 1]],
    },
    caucasus = {
        armenian = [["Armenian Spearmen", 2], ["Armenian Archers", 2], ["Tatar Lancers", 1]],
        shirvan  = [["Shirvan Mail Cavalry", 2], ["Zirihgaran Highlanders", 2], ["Talish Skirmishers", 1]],   //2026-12-13 turcoman port
    },
    persian = {   //2026-12-13 turcoman port: persian corridor bands (map extension to Isfahan is a later installment)
        persian_foot   = [["Isfahani Footmen", 2], ["Kamandaran Archers", 2], ["Bildaran Sappers", 1]],
        persian_mount  = [["Lur Retainers", 2], ["Talish Skirmishers", 2], ["Kamandaran Archers", 1]],
        persian_forest = [["Gilani Forest Warriors", 2], ["Talish Skirmishers", 2], ["Kamandaran Archers", 1]],
    },
    colonies = {
        latin_band        = [["Latin Crossbowmen", 2], ["Turcopoles", 2], ["Cretan Archers", 1]],
        colonial_marines  = [["Guastatori Marauders", 2], ["Merc Italian Spear Militia", 1], ["Latin Handgunners", 1]],
    },
}

// the logos' display names (no string case tools in this Squirrel: the names are tabled)
local BAND_DISPLAY = {
    vlach_horse = "Vlach Horse", vlach_foot = "Vlach Foot", vlach_scout = "Vlach Scout",
    voynuk = "Voynuk", bulgarian_foot = "Bulgarian Foot",
    turkoman_horse = "Turkoman Horse", turkoman_raid = "Turkoman Raid",
    serb_horse = "Serb Horse", serb_foot = "Serb Foot", bosnian = "Bosnian",
    uskok = "Uskok", hajduk = "Hajduk",
    arvanite_horse = "Arvanite Horse", albanian_foot = "Albanian Foot",
    condotta_pike = "Condotta Pike", condotta_shot = "Condotta Shot",
    frankish_company = "Frankish Company", flemish_band = "Flemish Band",
    black_army = "Black Army", hussite = "Hussite", border = "Border",
    ruthenian = "Ruthenian", boyar = "Boyar",
    tatar_horse = "Tatar Horse", steppe_raid = "Steppe Raid",
    armenian = "Armenian", shirvan = "Shirvan",
    persian_foot = "Persian Foot", persian_mount = "Persian Mount", persian_forest = "Persian Forest",
    latin_band = "Latin Band", colonial_marines = "Colonial Marines",
}
local function bandDisplay(band) {
    return (band in BAND_DISPLAY) ? BAND_DISPLAY[band] : band
}

// a unit's display name: strip the internal faction prefix ("wallachia Calarasi Horse
// Archers" -> "Calarasi Horse Archers") - the prefix rides lowercase, the true name does not
local function unitDisplay(name) {
    local sp = name.indexof(" ")
    if (sp <= 0)
        return name
    local head = name.slice(0, 1)
    if (head >= "a" && head <= "z")
        return name.slice(sp + 1)
    return name
}

// region groups -> the hidden resources that bind them (the retrain rows' own gates). Each
// entry is a list of alternatives; EVERY resource of one alternative must be present.
local GROUP_GATES = {
    romania  = [["core_romania"]],
    bulgaria = [["core_bulgaria"]],
    turkish  = [["core_turkish"]],
    serbia   = [["core_serbia"], ["core_bosnia"]],
    dalmatia = [["aor_dalmatia"], ["core_croatia"]],
    albania  = [["aor_albania"]],
    italy    = [["aor_italy"]],
    frankish = [["core_frankish"]],
    hungary  = [["core_hungary"]],
    poland   = [["aor_poland"]],
    tatar    = [["core_tatar"]],
    caucasus = [["aor_caucasus"]],
    persian  = [["aor_caspian"], ["aor_mesopotamia"], ["aor_zagros"]],   //2026-12-13 turcoman port: deliberately no aor_caucasus, so Erevan/Nakhichivan stay caucasus
    colonies = [["maritime_colony", "coastal"]],
}

// the settlement's region group, or null when the region belongs to no band market
local function groupOf(s) {
    local r = null
    try { r = ::stratMap.region(s.regionId) } catch (_e) {}
    if (r == null)
        return null
    foreach (group, alts in GROUP_GATES) {
        foreach (alt in alts) {
            local all = true
            foreach (res in alt) {
                local has = false
                try { has = r.hasHiddenResource(res) } catch (_e) {}
                if (!has) {
                    all = false
                    break
                }
            }
            if (all)
                return group
        }
    }
    return null
}

// the group's bands on this year's roll
// 2026-12-12 night crash fix: NO string.len() here - this house Squirrel has no len() on
// strings (only arrays; the item-92 missing string.find family), and the old prefix strip
// killed the whole turn pass at the winter roll AND every UI frame. Membership test on the
// catalog instead: walk BAND_UNITS[group]'s own keys and keep the ones the roll picked.
local function rolledBands(t, group) {
    local out = []
    if (!("bands" in t) || !(group in BAND_UNITS))
        return out
    foreach (band, _v in BAND_UNITS[group]) {
        if ((group + "/" + band) in t.bands)
            out.append(band)
    }
    return out
}

// the band's roster, or null when the catalog has no such band
local function rosterOf(group, band) {
    if (!(group in BAND_UNITS) || !(band in BAND_UNITS[group]))
        return null
    return BAND_UNITS[group][band]
}

// 2026-12-12 (Paul: the band logo becomes the band's FIRST unit card): the card picture's VFS
// path for a unit, resolved by the engine (::units.get(name).cardPath(faction) walks card_pic_dir,
// the faction dir, all/ and mercs/). Picture() paths are data-relative, so a leading "data/" is
// cut. Cached per faction|unit; "" when nothing resolves (the view then draws a plain cell).
local cardCache = {}
local function cardOf(unitName, facName) {
    local k = facName + "|" + unitName
    if (k in cardCache)
        return cardCache[k]
    local p = ""
    try {
        local ut = ::units.get(unitName)
        if (ut != null)
            p = ut.cardPath(facName)
    }
    catch (_e) {}
    if (p == null)
        p = ""
    foreach (pre in ["data/", "Data/", "DATA/", "data\\", "Data\\"]) {
        local at = p.indexof(pre)
        if (at != null && at == 0) {
            p = p.slice(5)
            break
        }
    }
    cardCache[k] <- p
    println("mercenary bands: card " + unitName + " (" + facName + ") -> '" + p + "'")
    return p
}

// the hire price: the roster's recruit costs with the markup, rounded up to PRICE_STEP.
// ::units.get(name).recruitCost is the engine's own recruit cost (SqUnitType SQ_UNIT_INT).
local priceCache = {}
local function bandPrice(group, band) {
    local k = group + "/" + band
    if (k in priceCache)
        return priceCache[k]
    local roster = rosterOf(group, band)
    if (roster == null || roster.len() == 0) {
        warnOnce("roster:" + k, "no roster for band " + k + " - the hire is closed")
        priceCache[k] <- 0
        return 0
    }
    local total = 0
    foreach (u in roster) {
        local uc = 0
        try {
            local ut = ::units.get(u[0])
            if (ut != null)
                uc = ut.recruitCost
        }
        catch (_e) {}
        if (uc <= 0) {
            warnOnce("cost:" + u[0], "recruit cost lookup failed for " + u[0] + " - counted at 400")
            uc = 400
        }
        total = total + uc * u[1]
    }
    local p = total * MARKUP + 0.5
    p = p.tointeger()
    p = ((p + PRICE_STEP - 1) / PRICE_STEP) * PRICE_STEP
    priceCache[k] <- p
    return p
}

local function hireKey(s, group, band) {
    return s.name + "|" + group + "/" + band
}
// the roll cycle: 0 before the first winter, then +1 at every winter reroll (turns 3, 7, 11...
// - (turnNumber + 1) / 4 integer-divides to the next value exactly there). c.year is FRACTIONAL
// (+0.25 per turn), so a c.year stamp would expire one turn after the winter hire; the cycle
// stamp holds each hire until the NEXT winter's reroll (2026-12-12 night, bands year-round).
local function rollCycle(c) {
    return (c.turnNumber + 1) / 4
}

local function hiredThisYear(t, c, s, group, band) {
    local k = hireKey(s, group, band)
    return (k in t.hires) && t.hires[k] == rollCycle(c)
}

// The hire itself: the WHOLE band at once. The coin is charged at the hire and the band is
// QUEUED - it arrives one turn later (Paul, 2026-12-12 night: "delay arrival by 1 turn"),
// mustering on the nearest free tile to the camp, the tile picked at the hire. A spawned
// mercenary captain (the random_mercenary_offers pattern) carries every roster card - the
// first card rides as his bodyguard, the rest are created one card per call. A spawn refusal
// at the arrival refunds. Hiring opens in WINTER only (the same night's ruling): the bands
// muster in their winter camps.
local function hireBand(c, f, s, group, band, via) {
    local t = st()
    local price = bandPrice(group, band)
    local roster = rosterOf(group, band)
    if (price <= 0 || roster == null || roster.len() == 0)
        return false
    if (!hasCamp(s)) {
        say(s.name + ": no mercenary camp stands here - hire refused")
        return false
    }
    // 2026-12-12 night (Paul: "have them all year round and just reroll on winter"): no
    // winter gate on the hire any more - the bands stand at the camps all year; only the
    // REROLL comes with the winter.
    if (hiredThisYear(t, c, s, group, band)) {
        say(s.name + ": the " + bandDisplay(band) + " band has already been hired here this year")
        return false
    }
    if (f.money < price) {
        say(s.name + " (" + f.name + "): the treasury cannot afford the " + bandDisplay(band) + " band (" + price + ")")
        return false
    }
    // the muster tile: the nearest free land tile to the camp (the commandery pattern), picked
    // NOW - the band arrives on it one turn later
    local x = s.tileX
    local y = s.tileY
    try {
        local tile = ::stratMap.findValidTileNear(x, y, ::Enum.CharacterType.general)
        if (tile != null) {
            x = tile.x
            y = tile.y
        }
    }
    catch (_e) {}
    f.money = f.money - price
    // the queue is a TABLE of TABLES (the hire key is unique: one hire per band per settlement
    // per year) - tables are the one shape the persistent store is known to round-trip
    if (!(f.name in t.bandArrivals)) t.bandArrivals[f.name] <- {}
    t.bandArrivals[f.name][hireKey(s, group, band)] <- { x = x, y = y, group = group, band = band,
                                                         price = price, settlement = s.name }
    t.hires[hireKey(s, group, band)] <- rollCycle(c)
    addStanding(t, s.name, HIRE_FEED)
    say(s.name + " (" + f.name + "): " + bandDisplay(band) + " band hired for " + price
        + " - the band arrives next turn, via " + via)
    return true
}

// 2026-12-13 (Paul, B2 strip: "apply both clicking and unclicking"): the second click on a
// hired band takes the hire back while it is still on its way - the coin is refunded, the
// arrival dropped, the year's hire mark and the camp standing it fed taken back. A band
// that has already mustered cannot be unhired.
local function unhireBand(c, f, s, group, band) {
    local t = st()
    local k = hireKey(s, group, band)
    if (!(f.name in t.bandArrivals) || !(k in t.bandArrivals[f.name]))
        return false
    local ent = t.bandArrivals[f.name][k]
    local price = ("price" in ent) ? ent.price : bandPrice(group, band)
    t.bandArrivals[f.name].$rawdelete(k)
    if (k in t.hires)
        t.hires.$rawdelete(k)
    addStanding(t, s.name, -HIRE_FEED)
    f.money = f.money + price
    say(s.name + " (" + f.name + "): " + bandDisplay(band) + " band hire cancelled - " + price + " refunded")
    return true
}

// The arrival half of the hire (2026-12-12 night): runs on the hiring faction's NEXT turn.
// The coin was charged at the hire; the captain and every card muster on the queued tile. A
// missing roster or a refused spawn refunds.
local function arriveBand(c, f, ent) {
    local roster = rosterOf(ent.group, ent.band)
    if (roster == null || roster.len() == 0) {
        f.money = f.money + ent.price
        warnOnce("roster:" + ent.settlement, "the arriving " + bandDisplay(ent.band) + " band lost its roster; refunded " + ent.price + " to " + f.name)
        return
    }
    local army = null
    local leadIdx = -1
    try { leadIdx = ::units.indexOf(roster[0][0]) } catch (_e) {}
    try {
        army = f.spawnArmy(bandDisplay(ent.band), "", ::Enum.CharacterType.general, "", "",
                           ent.x, ent.y, 40, false, -1, leadIdx, 0, 0, 0, -1)
    }
    catch (err) {
        warnOnce("spawn:" + ent.settlement, "spawnArmy threw for the arriving " + bandDisplay(ent.band) + " band at " + ent.settlement + " - " + err)
    }
    if (army == null) {
        f.money = f.money + ent.price
        warnOnce("refused:" + ent.settlement, "spawnArmy refused the arriving " + bandDisplay(ent.band) + " band at " + ent.settlement + " for " + f.name + "; refunded")
        return
    }
    local rec = null
    try { rec = army.leader.record } catch (_e) {}
    if (rec != null) {
        try { rec.randomiseName(f.id) } catch (_e) {}
        try { rec.addTrait("Mercenary_Leader", 1) } catch (_e) {}
    }
    local cards = 1          // the bodyguard is the first roster card
    for (local i = 0; i < roster.len(); i++) {
        local start = (i == 0) ? 1 : 0
        for (local n = start; n < roster[i][1]; n++) {
            local ok = null
            try { ok = army.createUnit(roster[i][0], 0, 0, 0, -1) } catch (_e) {}
            if (ok == null)
                warnOnce("unit:" + roster[i][0], "band card not created - " + roster[i][0] + " for " + f.name + " at " + ent.settlement)
            else
                cards++
        }
    }
    say(ent.settlement + " (" + f.name + "): the " + bandDisplay(ent.band) + " band has arrived - a captain with " + cards + " cards")
}

// 2026-12-12 (Paul, evening): the muster. The engine grants a pool line's `initial` stock only
// when its BUILDING completes (recruitment_pool.cpp building_completed) - pools that turned on
// after the pre-placed camps were built bank EMPTY and trickle in at 0.5/turn. With the year's
// roll the camps now MUSTER: every active pooled unit's bank is raised to its merged initial
// stock, the AI's camps as well (recruitCapability walks the live, already-gated capabilities;
// setRecruitPool keys the bank by unit type). Never drains: a bank above initial keeps its
// surplus. After the band rework this pass stocks the ALWAYS-ON SPECIALIST pools only (the
// band rows are retrain-only repair banks now and are skipped by the retrainOnly check below);
// a mercenary camp musters its whole specialist roster with the year.
local function muster(c) {
    local seeded = 0
    local factions = 0
    try { factions = ::game.factionCount() } catch (_e) { return }
    for (local fi = 0; fi < factions; fi++) {
        local f = null
        try { f = ::game.faction(fi) } catch (_e) { continue }
        if (f == null || !f.valid)
            continue
        local n = 0
        try { n = f.settlementCount } catch (_e) {}
        for (local si = 0; si < n; si++) {
            local s = null
            try { s = f.settlement(si) } catch (_e) {}
            if (s == null || !s.valid)
                continue
            local b = null
            try { b = s.buildingOfChain(CHAIN) } catch (_e) {}
            if (b == null || !b.valid)
                continue
            // the banks as they stand, keyed by unit type (the slot list compacts on empty)
            local banks = {}
            try {
                for (local bi = 0; bi < s.recruitPoolCount; bi++) {
                    local e = null
                    try { e = s.recruitPool(bi) } catch (_e) {}
                    if (e != null && "unitTypeIndex" in e)
                        banks[e.unitTypeIndex] <- ("available" in e) ? e.available : 0.0
                }
            }
            catch (_e) {}
            local caps = 0
            try { caps = s.recruitCapabilityCount } catch (_e) {}
            for (local ci = 0; ci < caps; ci++) {
                local cap = null
                try { cap = s.recruitCapability(ci) } catch (_e) {}
                if (cap == null)
                    continue
                if ("retrainOnly" in cap && cap.retrainOnly)
                    continue          // the .99 repair rows are never mustered
                if (!("initialSize" in cap) || cap.initialSize <= 0)
                    continue
                local have = (cap.unitTypeIndex in banks) ? banks[cap.unitTypeIndex] : 0.0
                if (have >= cap.initialSize)
                    continue          // already stocked (or a surplus from last year)
                try {
                    if (s.setRecruitPool(cap.unitTypeIndex, cap.initialSize))
                        seeded++
                }
                catch (_e) {}
            }
        }
    }
    println("mercenary_camps: yearly muster - " + seeded + " pool banks stocked at the camps")
}

// ---- the turn pass ----------------------------------------------------------------------------------

::events.on("FactionTurnStart", function(e) {
    try {
        if (e == null || e.faction == null)
            return
        local f = e.faction
        if (!f.valid || f.name == "slave")
            return
        local c = null
        try { c = ::game.campaign() } catch (_e) {}
        if (c == null)
            return
        local t = st()

        // 0. the yearly muster of the specialist banks (2026-12-12 night optimization, Paul:
        //    "does it slow down the turn roll a lot?"): the old lastBandYear != c.year guard
        //    fired EVERY round - c.year is fractional (1448.0 at turn 0, +0.25 per turn), so
        //    it never repeated within a round but refired at each next one, walking every
        //    faction x every settlement four times a year instead of one, and keeping the
        //    banks permanently full (the specialists' replenish rates never meant anything).
        //    The year's first round is turnNumber % 4 == 0 (turns 0, 4, 8 = c.year 1448.0,
        //    1449.0, ...); the turn stamp keeps it to ONE pass per round even though every
        //    faction's turn start reaches here. The BAND ROLL itself stays a winter matter
        //    (Paul: "open recruitment in winter"): see the isWinter block below.
        if (c.turnNumber % 4 == 0 && (!("lastMusterTurn" in t) || t.lastMusterTurn != c.turnNumber)) {
            t.lastMusterTurn <- c.turnNumber
            muster(c)      // 2026-12-12 the camps muster with the year (specialist banks only)
        }
        // 0.2 the winter REROLL (2026-12-12 night, Paul: "have them all year round and just
        //     reroll on winter"): the only winter-gated thing left - each winter turn re-rolls
        //     the year's bands (once per winter: the rollCycle stamp); the bands themselves
        //     hire at the camps all year round until the next reroll.
        if (isWinter(c) && (!("lastBandRoll" in t) || t.lastBandRoll != rollCycle(c))) {
            t.lastBandRoll <- rollCycle(c)
            rollBands(c, true)
        }

        // 0.5 the band arrivals (2026-12-12 night, Paul: "delay arrival by 1 turn"): a band
        //     hired since this faction's last turn musters NOW on the tile picked at the hire.
        //     The queue rides the persistent table, so a save made between hire and arrival
        //     keeps the band on its way.
        if (f.name in t.bandArrivals) {
            local queue = t.bandArrivals[f.name]
            t.bandArrivals.$rawdelete(f.name)
            foreach (_k, ent in queue)
                arriveBand(c, f, ent)
        }

        // 0.6 the winter reminder (2026-12-12 night, Paul: "maybe together with an even but
        //     no pop-up reminding player that they are looking for a job"): once per winter,
        //     at the player's own winter turn, a feed note that the year's bands are looking
        //     for work. say(), never raiseEvent - no popup to click away.
        if (!isAI(c, f) && isWinter(c) && counter(c, "scripted_events_disabled") == 0) {
            local looking = false
            for (local i = 0; i < f.settlementCount; i++) {
                local s = null
                try { s = f.settlement(i) } catch (_e) {}
                if (s == null || !s.valid)
                    continue
                if (!hasCamp(s))
                    continue
                local g = groupOf(s)
                if (g == null)
                    continue
                if (rolledBands(t, g).len() > 0) {
                    looking = true
                    break
                }
            }
            if (looking)
                say("The bands are looking for work: the year's mercenaries have mustered at the camps - open a camp's card and hire them through the band logos")
        }

        // 1. feeds: war/peace drift + a rich treasury, every settlement of the faction
        local war = atWar(c, f)
        for (local i = 0; i < f.settlementCount; i++) {
            local s = null
            try { s = f.settlement(i) } catch (_e) {}
            if (s == null || !s.valid)
                continue
            local d = war ? WAR_FEED : -PEACE_DECAY
            if (f.money >= RICH_TREASURY)
                d += RICH_FEED
            addStanding(t, s.name, d)
        }

        // 2. resolve a standing petition (the choice resolves one turn transition later)
        if (f.name in t.pending) {
            local name = t.pending[f.name]
            if (counter(c, EVENT + "_accepted") > 0) {
                c.setEventCounter(EVENT + "_accepted", 0)
                c.setEventCounter(EVENT, 0)
                local s = settlementByName(f, name)
                if (s != null && !hasCamp(s))
                    makeCamp(c, f, s)
                else
                    warnOnce("honour:" + name, "petition for " + name + " could not be honoured (lost or already holds a camp)")
                t.pending.$rawdelete(f.name)
            }
            else if (counter(c, EVENT + "_declined") > 0) {
                c.setEventCounter(EVENT + "_declined", 0)
                c.setEventCounter(EVENT, 0)
                addStanding(t, name, -DECLINE_PENALTY)
                t.cooldown[name] <- c.turnNumber + DECLINE_COOLDOWN
                t.pending.$rawdelete(f.name)
                say(name + ": the captain took his offer elsewhere")
            }
        }

        // 3. upgrades: camp -> barracks at 250 standing in a regional capital, charged
        for (local i = 0; i < f.settlementCount; i++) {
            local s = null
            try { s = f.settlement(i) } catch (_e) {}
            if (s == null || !s.valid)
                continue
            local b = null
            try { b = s.buildingOfChain(CHAIN) } catch (_e) {}
            if (b == null)
                continue
            local lv = null
            try { lv = b.levelName } catch (_e) {}
            if (lv != CAMP_LEVEL)
                continue
            if (getStanding(t, s.name) < UPGRADE_AT)
                continue
            if (!isRegionalCapital(s))
                continue
            if (f.money < BARRACKS_COST)
                continue
            try { b.level = 1 }
            catch (err) {
                warnOnce("upg:" + s.name, "barracks upgrade refused at " + s.name + " - " + err)
                continue
            }
            local chk = null
            try { chk = s.buildingOfChain(CHAIN) } catch (_e) {}
            local chkLv = null
            if (chk != null) { try { chkLv = chk.levelName } catch (_e) {} }
            if (chkLv != BARRACKS_LEVEL) {
                f.money = f.money + BARRACKS_COST
                warnOnce("upgchk:" + s.name, "upgrade of " + s.name + " did not stick; refunded")
                continue
            }
            f.money = f.money - BARRACKS_COST
            say(s.name + " (" + f.name + "): camp upgraded to " + BARRACKS_LEVEL + " for " + BARRACKS_COST)
        }

        // 3.5 the bands (2026-12-12 rework): an AI camp holder hires the year's rolled bands
        //     as full mini-armies when the treasury allows - the same hire the band logos
        //     offer the player, auto-hired like the camp petition. One band per faction per
        //     turn, and the AI keeps AI_BAND_RESERVE times the price in the treasury. The
        //     bands hire ALL YEAR ROUND (2026-12-12 night, Paul: "have them all year round
        //     and just reroll on winter"); the band arrives on the AI's next turn.
        if (isAI(c, f)) {
            for (local i = 0; i < f.settlementCount; i++) {
                local s = null
                try { s = f.settlement(i) } catch (_e) {}
                if (s == null || !s.valid)
                    continue
                if (!hasCamp(s))
                    continue
                local group = groupOf(s)
                if (group == null)
                    continue
                local done = false
                foreach (band in rolledBands(t, group)) {
                    if (hiredThisYear(t, c, s, group, band))
                        continue
                    local price = bandPrice(group, band)
                    if (price <= 0)
                        continue
                    if (f.money < price * AI_BAND_RESERVE)
                        continue
                    hireBand(c, f, s, group, band, "the AI sweep")
                    done = true
                    break
                }
                if (done)
                    break
            }
        }

        // 4. a new petition: best qualifying settlement of the faction
        if (f.name in t.pending)
            return
        local spawned = (f.name in t.spawned) ? t.spawned[f.name] : 0
        if (spawned >= SPAWN_CAP)
            return
        local best = null
        local bestSt = 0
        for (local i = 0; i < f.settlementCount; i++) {
            local s = null
            try { s = f.settlement(i) } catch (_e) {}
            if (s == null || !s.valid)
                continue
            if (hasCamp(s) || !bigEnough(s))
                continue
            local stv = getStanding(t, s.name)
            if (stv < OFFER_AT)
                continue
            if (s.name in t.cooldown && c.turnNumber < t.cooldown[s.name])
                continue
            if (stv > bestSt) {
                best = s
                bestSt = stv
            }
        }
        if (best == null)
            return
        if (isAI(c, f)) {
            makeCamp(c, f, best)    // AI: no popup, direct spawn at the same threshold
            return
        }
        if (counter(c, "scripted_events_disabled") > 0)
            return
        local ok = false
        try {
            ok = c.raiseEvent(EVENT,
                "A Mercenary Captain at the Gates",
                best.name + ": a captain of the companies asks leave to raise a winter camp outside the walls - the bands would muster through it for the war. (Cost " + CAMP_COST + " florins)",
                true, -1, -1, [f.id])
        }
        catch (err) {
            warnOnce("raise", "raiseEvent failed - " + err)
        }
        if (ok) {
            t.pending[f.name] <- best.name
            say(best.name + " (" + f.name + "): camp petition raised (standing " + bestSt + ")")
        }
    }
    catch (err) {
        println("mercenary_camps: turn pass FAILED - " + err)
    }
})

// ---- the hire feed -----------------------------------------------------------------------------------

::events.on("HireMercenaries", function(e) {
    try {
        if (e == null || e.faction == null || !e.faction.valid)
            return
        local t = st()
        local s = null
        try { s = e.settlement } catch (_e) {}
        if (s != null && s.valid) {
            addStanding(t, s.name, HIRE_FEED)
            return
        }
        // no settlement on the payload: spread a small credit over the faction's settlements
        for (local i = 0; i < e.faction.settlementCount; i++) {
            local x = null
            try { x = e.faction.settlement(i) } catch (_e) {}
            if (x != null && x.valid)
                addStanding(t, x.name, HIRE_FEED_EACH)
        }
    }
    catch (err) {
        println("mercenary_camps: hire feed FAILED - " + err)
    }
})

// ---- the band logos controller -----------------------------------------------------------------------
// Paul (12 Dec 2026, the rework): the year's rolled bands are hired through band LOGOS riding
// the camp building's own details card - the same 48px parchment band the government
// integration circles ride, flush under the card's picture-block rule, centred on the
// picture. One logo per rolled band of the settlement's region group; a click opens the
// confirm box (the band costs real money); Confirm hires the whole band at once through
// hireBand(). The logos are drawn ONLY while the card is open about THIS settlement's own
// camp (a left click from the settlement panel or a bare right-click alike); a greyed logo
// stays hoverable, so the tooltip can say why (mustered already this year, the winter gate,
// or the empty purse).

class BandLogos {
    shownFor = null       // the settlement the confirm box belongs to
    pick = ""             // the confirm box is open for this band id ("group/band"; "" = closed)

    function current() {
        local bs = null
        try { bs = ::ui.buildingScroll() } catch (_e) {}
        if (bs == null || !bs.valid)
            return null
        local s = null
        try { s = bs.settlement } catch (_e) {}
        if (s == null || !s.valid)
            return null
        if (s.owner == null || s.owner.id != ::game.localFactionId())
            return null
        return s
    }

    // Everything the view draws, or null when hidden. `key` changes when anything visible does.
    function frame() {
        if (!::stratMap.isLoaded())
            return null
        // 2026-12-13 (Paul: the panels "linger briefly in space" after End Turn): hide the
        // moment the turn can no longer be ended - the native scroll is already closing, and the
        // script frame may not tick again until the AI turns are through.
        local turnOpen = true
        try {
            turnOpen = ::ui.canEndTurn()
        }
        catch (_e) {}
        if (!turnOpen)
            return null
        local s = this.current()
        if (s == null) {
            this.shownFor = null
            this.pick = ""
            return null
        }
        if (s.name != this.shownFor) {
            this.shownFor = s.name
            this.pick = ""
        }
        // gated on the card being open about this settlement's own camp
        local e = ::ui.element(CARD)
        if (e == null || !e.valid)
            return null
        local bs = null
        try { bs = ::ui.buildingScroll() } catch (_e) {}
        if (bs == null || !bs.valid)
            return null
        local cb = null
        try { cb = bs.building } catch (_e) {}
        if (cb == null || !cb.valid || cb.chainName != CHAIN)
            return null
        local group = groupOf(s)
        if (group == null)
            return null
        local c = null
        try { c = ::game.campaign() } catch (_e) {}
        if (c == null)
            return null
        local t = st()
        local f = s.owner
        local bands = rolledBands(t, group)
        local actions = []
        if (bands.len() == 0) {
            // 2026-12-12 night (Paul: "some explaining for the tooltip, to tell people that
            // only winters they appear"): before the first winter roll a single dim placeholder
            // logo still rides the card - hover it to learn the bands come with the winter.
            // begin() rejects its id, so it never opens the confirm box.
            actions.append({
                id = "_winter", name = "Winter bands", letter = "*",
                price = 0, comp = "", compLines = [],
                allowed = false, hired = 0, card = "", count = 0,
                tip = "The mercenary bands muster in their winter camps: each winter the captains raise a new year's bands here, hired through these logos at any time of the year - a captain with his whole company, arriving the turn after the hire.",
                key = "winter0"
            })
        }
        foreach (band in bands) {
            local name = bandDisplay(band)
            local price = bandPrice(group, band)
            local hired = hiredThisYear(t, c, s, group, band)
            local poor = f.money < price
            // 2026-12-12 night (Paul: "have them all year round and just reroll on winter"):
            // no winter term in allowed any more - the logos stay live year-round; only the
            // REROLL comes with the winter.
            local allowed = price > 0 && !hired && !poor
            local comp = ""
            local compLines = []
            local roster = rosterOf(group, band)
            local card = ""
            local count = 0
            local cards = []      // 2026-12-12 round 4: every unit of the band, one card per roster line
            if (roster != null) {
                if (roster.len() > 0)
                    card = cardOf(roster[0][0], f.name)      // 2026-12-12: the band's face = its first card
                foreach (u in roster) {
                    cards.append({ card = cardOf(u[0], f.name), count = u[1], name = unitDisplay(u[0]) })
                    count += u[1]
                    comp = comp + (comp == "" ? "" : ", ") + unitDisplay(u[0]) + " x " + u[1]
                    compLines.append(unitDisplay(u[0]) + " x " + u[1])
                }
            }
            local tip = ""
            // 2026-12-12 night (Paul): the composition shows on EVERY tooltip, dim reasons
            // included - the player can read what the band is while waiting for winter.
            local compLead = name + " band" + (comp == "" ? "" : ": " + comp + ".")
            if (allowed)
                tip = compLead + "\nHire the whole band at once for " + price
                        + " florins - it arrives next turn: a mercenary captain musters by the camp with every card."
            else if (hired)
                tip = compLead + "\nMustered here already this year; the next roll comes with the winter."
            else if (poor)
                tip = compLead + "\n" + price + " florins; the treasury cannot afford it."
            else
                tip = name + " band: no roster - the hire is closed."
            // 2026-12-12 round 4: hired and still on its way (arrives on the next turn)
            local arriving = false
            if (hired && (f.name in t.bandArrivals) && (hireKey(s, group, band) in t.bandArrivals[f.name]))
                arriving = true
            // 2026-12-13 B2: a band on its way can be clicked again to cancel
            if (arriving)
                tip = compLead + "\nHired for " + price + " florins - it arrives next turn. Click again to cancel and get the money back."
            actions.append({
                id = group + "/" + band, name = name, letter = name.slice(0, 1),
                price = price, comp = comp, compLines = compLines, allowed = allowed,
                hired = hired ? 1 : 0, arriving = arriving ? 1 : 0, tip = tip, card = card, count = count,
                cards = cards,
                key = band + (allowed ? "1" : "0") + (hired ? "1" : "0") + (arriving ? "1" : "0")
            })
        }

        // 2026-12-12 live anchor, gov_reform round 4 verbatim: the parchment card is the
        // biggest child of the building details scroll; the BUILDING PICTURE is the biggest
        // child of the card that is NOT a card-wide strip; the row rides flush under the
        // card-wide ~2px RULE under the picture block. All rects are walked live; CARD_*/
        // IMG_* are only the fallback if a walk ever fails.
        local card = null
        local best = 0
        local n = 0
        try { n = e.childCount } catch (_e) {}
        for (local i = 0; i < n; i++) {
            local ch = null
            try { ch = e.child(i) } catch (_e) {}
            if (ch == null || !ch.valid)
                continue
            local cw = 0
            local cht = 0
            try { cw = ch.screenWidth; cht = ch.screenHeight } catch (_e) {}
            if (cw * cht > best) {
                best = cw * cht
                card = ch
            }
        }
        local ax = CARD_X
        local ay = CARD_Y
        local aw = CARD_W
        local ah = CARD_H
        if (card != null) {
            try { ax = card.screenX; ay = card.screenY; aw = card.screenWidth; ah = card.screenHeight } catch (_e) {}
        }
        local img = null
        local ibest = 0
        local inn = 0
        try { inn = card.childCount } catch (_e) {}
        for (local i = 0; i < inn; i++) {
            local ch = null
            try { ch = card.child(i) } catch (_e) {}
            if (ch == null || !ch.valid)
                continue
            local cw = 0
            local cht = 0
            try { cw = ch.screenWidth; cht = ch.screenHeight } catch (_e) {}
            if (cw * cht > ibest && cht >= 24 && cw < aw - 8) {
                ibest = cw * cht
                img = ch
            }
        }
        local rule = null
        local ruly = 0
        for (local i = 0; i < inn; i++) {
            local ch = null
            try { ch = card.child(i) } catch (_e) {}
            if (ch == null || !ch.valid)
                continue
            local cw = 0
            local cht = 0
            local cy = 0
            try { cw = ch.screenWidth; cht = ch.screenHeight; cy = ch.screenY } catch (_e) {}
            if (cht > 0 && cht <= 6 && cw >= aw - 8 && cy + cht > ruly) {
                ruly = cy + cht
                rule = ch
            }
        }
        local ix = IMG_X
        local iy = IMG_Y
        local iw = IMG_W
        local ih = IMG_H
        if (img != null) {
            try { ix = img.screenX; iy = img.screenY; iw = img.screenWidth; ih = img.screenHeight } catch (_e) {}
        }
        local ry = iy + ih + RULE_GAP
        if (rule != null && ruly > 0)
            ry = ruly

        // 2026-12-13 B2: the owner's culture picks that culture's steel arrows (CONTROL_DEC/INC
        // differ per culture sheet); same order as descr_cultures, as in regime_choice
        local cult = "eastern_european"
        try {
            local ci = s.owner.cultureId
            local CULTS = ["slavic", "southern_european", "northern_european", "mediterranean",
                           "greek", "eastern_european", "middle_eastern", "north_african"]
            if (ci != null && ci >= 0 && ci < CULTS.len())
                cult = CULTS[ci]
        }
        catch (_e) {}
        // 2026-12-13 (Paul: "Depending on the tier ... there will be 2 or 4 slots. When nobody is
        // to hire the empty slots are visible"): the camp level shows 2 band slots, the
        // barracks level 4.
        local slots = 4
        try {
            local campB = s.buildingOfChain(CHAIN)
            if (campB != null && campB.levelName == CAMP_LEVEL)
                slots = 2
        }
        catch (_e) {}
        local stt = {
            cult = cult, slots = slots,
            x = ax, y = ay, w = aw, h = ah,          // the card: the confirm box centres on it
            px = ix, py = iy, pw = iw, ph = ih,      // the picture: the row is centred on its width
            ry = ry,                                 // the rule's bottom edge: the row rides flush under it
            city = s.displayName, group = group,
            actions = actions, pick = this.pick
        }
        local key = stt.x + "," + stt.y + "," + stt.w + "," + stt.h + "|" + s.name + "|" + this.pick
                + "|" + f.money + "|" + stt.px + "," + stt.py + "," + stt.pw + "," + stt.ph + "|" + stt.ry
                + "|" + group + "|" + cult + "|" + slots
        foreach (a in actions)
            key = key + "|" + a.key
        stt.key <- key
        return stt
    }

    function begin(id) {
        // the placeholder tooltip logo never opens the confirm box (2026-12-12 night)
        if (id == "_winter")
            return
        // open the confirm box; the logos are only drawn when a target exists, but re-check
        local s = this.current()
        if (s != null && groupOf(s) != null)
            this.pick = id
    }

    function later() {
        this.pick = ""
    }

    // 2026-12-13 B2: one click hires the band, a second click (while it is still on its way)
    // cancels and refunds. No confirm box.
    function toggle(id) {
        if (id == "_winter")
            return
        local s = this.current()
        if (s == null)
            return
        local c = null
        try { c = ::game.campaign() } catch (_e) {}
        if (c == null)
            return
        local group = groupOf(s)
        if (group == null)
            return
        local slash = id.indexof("/")
        if (slash == null || slash < 1)
            return
        local band = id.slice(slash + 1)
        if (band == "")
            return
        if (unhireBand(c, s.owner, s, group, band))
            return
        if (!hasCamp(s))
            return
        hireBand(c, s.owner, s, group, band, "the band strip")
    }

    function confirm() {
        local s = this.current()
        local id = this.pick
        this.pick = ""
        if (s == null || id == "")
            return
        local c = null
        try { c = ::game.campaign() } catch (_e) {}
        if (c == null)
            return
        local group = groupOf(s)
        if (group == null)
            return
        // 2026-12-12 night crash fix: split on the slash with indexof, never string.len()
        // (this Squirrel has no len() on strings - see rolledBands). indexof's miss is
        // guarded both ways: regime_style null-test and the ledger_icon -1 rule.
        local slash = id.indexof("/")
        if (slash == null || slash < 1)
            return
        local band = id.slice(slash + 1)
        if (band == "")
            return
        if (!hasCamp(s))
            return
        hireBand(c, s.owner, s, group, band, "the band logo")
    }
}

local bandLogos = BandLogos()

// ---- console handle -----------------------------------------------------------------------------------

if (!("EX" in getroottable()))
    ::EX <- {}
::EX.mercCamps <- {
    standings = function() {
        local t = st()
        local n = 0
        foreach (name, v in t.standing) {
            println("mercenary_camps: " + name + " = " + v)
            n++
        }
        println("mercenary_camps: " + n + " settlements tracked")
    }
    bands = function() {
        local t = st()
        local line = ""
        local n = 0
        if ("bands" in t) {
            foreach (k, _v in t.bands) {
                line = line + (line == "" ? "" : ", ") + k
                n++
            }
        }
        if (n == 0) {
            println("mercenary_camps: no band set rolled yet")
            return
        }
        println("mercenary_camps: current bands - " + line)
    }
    hires = function() {
        local t = st()
        local n = 0
        if ("hires" in t) {
            foreach (k, yr in t.hires) {
                println("mercenary_camps: " + k + " = year " + yr)
                n++
            }
        }
        if (n == 0)
            println("mercenary_camps: no band hires recorded yet")
    }
    pending = function() {
        local t = st()
        local n = 0
        if ("bandArrivals" in t) {
            foreach (fname, queue in t.bandArrivals) {
                foreach (_k, ent in queue) {
                    println("mercenary_camps: " + fname + " awaits the " + bandDisplay(ent.band)
                            + " band at " + ent.settlement + " (" + ent.price + " florins, tile "
                            + ent.x + "," + ent.y + ")")
                    n++
                }
            }
        }
        if (n == 0)
            println("mercenary_camps: no band arrivals pending")
    }
    reroll = function() {
        local c = null
        try { c = ::game.campaign() } catch (_e) {}
        if (c == null) {
            println("mercenary_camps: no campaign handle")
            return
        }
        rollBands(c, true)
        muster(c)        // the console reroll musters too, so a mid-year test shows stocked bands
    }
}

println("mercenary_camps: module ready (module-offered camps, war+treasury+hires standing, band logos)")

// ---- the band logos view (2026-12-12 rework) ----------------------------------------------------------
if (!(("uiTools") in getroottable()))
    ::uiTools <- {}
::uiTools.mercBands <- { module = "ui.mercenary_bands", ctl = bandLogos }
try {
    require("game.ui").hud.keepScene(true)
}
catch (e) {
    println("mercenary_camps: overlay scene could not be kept - " + e)
}
