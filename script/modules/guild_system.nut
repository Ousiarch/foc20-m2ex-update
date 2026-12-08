// Guild system (2026-12-06) - the data-only half of the guild redesign.
//
// The EDG (export_descr_guilds.txt) carries the 23 redesigned guilds with stock syntax; the stock
// engine folds its hidden-resource seeds at world init and runs its own offer path: ONE guild
// offer per faction per round, and after a settlement holds its first guild building the engine
// only ever upgrades that one (legacy single-pointer). This module adds what the engine cannot:
//
//   1. Trade-resource seeds. The stock engine resolves EDG `resource` seeds as hidden resources
//      only, so the slaves/paper/sugar/gold/salt/dates seeds cannot live in the EDG. On campaign
//      load the module walks the map regions: each region with one of those TRADE resource nodes
//      gets the seed added straight into guild standing (setGuildStanding). No hidden-resource
//      bits are involved: idempotency comes from the standing itself (a region's applicable seed
//      points are aggregated per guild and applied only while that guild's standing at the
//      settlement is still zero, i.e. at the start of a campaign); guild scores are serialized
//      with the settlement, so reloads never re-apply the seed.
//
//   2. Extra category slots. The engine gives one guild per settlement; the redesign wants one
//      guild per category (two industry seats in regional capitals). Each faction turn the
//      module spawns ADDITIONAL guilds (categories with a free seat) in settlements that
//      already hold at least one guild building, when standing crossed the level-1 threshold,
//      the EDB build guard passes (canConstruct honours the requires clauses) and the treasury
//      covers the cost (charged). Upgrades of module-relevant chains likewise run at the 250/500
//      thresholds, so guilds the engine never offered still grow.
//
//   3. Grandmaster seats. World-unique per guild (one HQ in the world), except the bell foundry
//      whose great cannon foundry is one per FACTION; the engine never offers that level
//      (threshold 10000 in the EDG), the module spawns it per faction.
//
// Everything is logged with the "guild_system:" prefix. Failures of individual API calls are
// caught and logged, never fatal to a turn.

const LOG = true                 // per-action log lines
const SEED_ON_MAP_LOAD = true    // trade seeds on campaignMapLoaded / GameReloaded
const PROCESS_TURNS = true       // spawn/upgrade pass on FactionTurnStart
const CHARGE_COSTS = true        // charge the EDB level cost from the treasury
const RHODES_GUILD_PURSE = true  // hospitaller chapters abroad feed the Order's kings purse
const PURSE_PER_SITE = 6          // purse per turn per foreign chapter site (24/yr, the old yearly weight)
const FONDACO_PAY = true          // fondaco tribute: every fondaco building pays its patron each turn
const BANK_SPAWN = true          // home-bank self-heal: (re)create each republic's bank in its capital

// saved with the campaign: the module's counters
local persistent = require("game.persistent")

// EDG block order (0-based) - fallback when ::EDB.getGuildByName is unavailable.
local GIDX = {
    glassmakers_guild = 0, silk_guild = 1, wool_guild = 2, sugar_guild = 3, armourers_guild = 4,
    slave_market_guild = 5, bell_foundry_guild = 6, paper_guild = 7, ahi_brotherhood_guild = 8,
    gold_road_guild = 9, franciscans_guild = 10, dominicans_guild = 11, hospitallers_guild = 12,
    hesychasts_guild = 13, sufis_guild = 14, venetian_fondaco = 15, genoese_fondaco = 16,
    ragusan_fondaco = 17, fugger_bank = 18, medici_bank = 19, san_giorgio_bank = 20,
    boromei_bank = 21, imprestiti_bank = 22
}

// The 23 guilds. cat: industry / orders / fondaco / bank. gm: world-unique or per-faction HQ.
local GUILDS = [
    { g = "glassmakers_guild",     chain = "guild_glassmakers",     cat = "industry", gm = "world",   levels = ["glassmakers", "m_glassmakers", "gm_glassmakers"] },
    { g = "silk_guild",            chain = "guild_silk",            cat = "industry", gm = "world",   levels = ["silk_guild", "m_silk_guild", "gm_silk_guild"] },
    { g = "wool_guild",            chain = "guild_wool",            cat = "industry", gm = "world",   levels = ["wool_guild", "m_wool_guild", "gm_wool_guild"] },
    { g = "sugar_guild",            chain = "guild_sugar",           cat = "industry", gm = "world",   levels = ["sugar_guild", "m_sugar_guild", "gm_sugar_guild"] },
    { g = "armourers_guild",        chain = "guild_armourers",       cat = "industry", gm = "world",   levels = ["armourers_guild", "m_armourers_guild", "gm_armourers_guild"] },
    { g = "slave_market_guild",    chain = "guild_slave_market",    cat = "industry", gm = "world",   levels = ["slave_market", "m_slave_market", "gm_slave_market"] },
    { g = "bell_foundry_guild",    chain = "guild_bell_foundry",    cat = "industry", gm = "faction", levels = ["bell_foundry", "cannon_foundry", "great_cannon_foundry"] },
    { g = "paper_guild",            chain = "guild_paper",           cat = "industry", gm = "world",   levels = ["paper_mill", "great_paper_mill", "press"] },
    { g = "ahi_brotherhood_guild", chain = "guild_ahi_brotherhood", cat = "industry", gm = "world",   levels = ["ahi_guild", "ahi_mguild", "ahi_headquarters"] },
    { g = "gold_road_guild",        chain = "guild_gold_road",       cat = "industry", gm = "world",   levels = ["gold_road_house", "m_gold_road_house", "gm_gold_road_house"] },
    { g = "franciscans_guild",      chain = "guild_franciscans",     cat = "orders",   gm = "world",   levels = ["franciscans_house", "m_franciscans_house", "gm_franciscans_house"] },
    { g = "dominicans_guild",       chain = "guild_dominicans",      cat = "orders",   gm = "world",   levels = ["dominicans_house", "m_dominicans_house", "gm_dominicans_house"] },
    { g = "hospitallers_guild",     chain = "guild_hospitallers",    cat = "orders",   gm = "world",   levels = ["hospitallers_ch", "m_hospitallers_ch", "gm_hospitallers_ch"] },
    { g = "hesychasts_guild",       chain = "guild_hesychasts",      cat = "orders",   gm = "world",   levels = ["hesychasts_house", "m_hesychasts_house", "gm_hesychasts_house"] },
    { g = "sufis_guild",            chain = "guild_sufis",           cat = "orders",   gm = "world",   levels = ["sufis_zaviya", "m_sufis_zaviya", "gm_sufis_zaviya"] },
    { g = "venetian_fondaco",       chain = "guild_venetian_fondaco", cat = "fondaco", gm = "world", levels = ["venetian_fondaco", "m_venetian_fondaco", "gm_venetian_fondaco"] },
    { g = "genoese_fondaco",        chain = "guild_genoese_fondaco", cat = "fondaco",  gm = "world",   levels = ["genoese_fondaco", "m_genoese_fondaco", "gm_genoese_fondaco"] },
    { g = "ragusan_fondaco",        chain = "guild_ragusan_fondaco", cat = "fondaco",  gm = "world",   levels = ["ragusan_fondaco", "m_ragusan_fondaco", "gm_ragusan_fondaco"] },
    { g = "fugger_bank",            chain = "guild_fugger_bank",     cat = "bank",     gm = "world",   levels = ["fugger_bank", "m_fugger_bank", "gm_fugger_bank"] },
    { g = "medici_bank",            chain = "guild_medici_bank",     cat = "bank",     gm = "world",   levels = ["medici_bank", "m_medici_bank", "gm_medici_bank"] },
    { g = "san_giorgio_bank",        chain = "guild_san_giorgio_bank", cat = "bank",   gm = "world",   levels = ["san_giorgio_bank", "m_san_giorgio_bank", "gm_san_giorgio_bank"] },
    { g = "boromei_bank",           chain = "guild_boromei_bank",    cat = "bank",     gm = "world",   levels = ["boromei_bank", "m_boromei_bank", "gm_boromei_bank"] },
    { g = "imprestiti_bank",        chain = "guild_imprestiti_bank", cat = "bank",     gm = "world",   levels = ["imprestiti_bank", "m_imprestiti_bank", "gm_imprestiti_bank"] }
]

// Fondaco tribute (moved 2026-12-06 from campaign_script.txt): the patron republic each
// fondaco chain serves, its building levels and the per-turn payment per level. Whoever
// holds the settlement pays - AI hosts too. The level is matched by levelName, not by
// b.level, so an absolute EDB level base cannot skew the index.
local FONDACO_PATRONS = [
    { f = "venice", chain = "guild_venetian_fondaco", levels = ["venetian_fondaco", "m_venetian_fondaco", "gm_venetian_fondaco"], pays = [40, 80, 150] },
    { f = "genoa",  chain = "guild_genoese_fondaco",  levels = ["genoese_fondaco",  "m_genoese_fondaco",  "gm_genoese_fondaco"],  pays = [40, 80, 150] },
    { f = "ragusa", chain = "guild_ragusan_fondaco",  levels = ["ragusan_fondaco",  "m_ragusan_fondaco",  "gm_ragusan_fondaco"],  pays = [30, 60, 110] }
]

// Republic home banks (moved 2026-12-06 from campaign_script.txt): the folded `bank` chain
// level each merchant republic holds in its capital, and the capital's settlement name
// (descr_strat/descr_regions names, stable under the settlement_names display renames).
local HOME_BANKS = [
    { f = "venice",   s = "Venezia", b = "bank_imprestiti"    },
    { f = "genoa",    s = "Genova",   b = "bank_san_giorgio"   },
    { f = "florence", s = "Firenze",  b = "bank_medici"        },
    { f = "siena",    s = "Siena",    b = "bank_monte_paschi"  },
    { f = "milan",    s = "Milan",    b = "bank_boromei"       },
    { f = "ragusa",   s = "Ragusa",   b = "bank_sponza"        }
]

// Vanilla-derived chains still in the EDB but outside the redesign (no EDG entry, never offered).
// A pre-placed one (e.g. the Milan thieves) counts as "settlement already holds a guild" for the
// spawn rule, but holds no category seat.
local LEGACY_CHAINS = ["guild_thiefs_guild", "guild_assassins_guild", "guild_assassins_muslim_guild",
                      "guild_masons_guild", "guild_theologians_guild", "guild_merchants_guild",
                      "guild_alchemists_guild", "guild_explorers_guild", "guild_woodsmens_guild",
                      "guild_horse_breeders_guild"]

// Trade-resource seeds (descr_sm_resources.txt `type` order, 0-based) applied per region with
// the resource node. The points go straight into guild standing; no hidden-resource bits.
local TRADE_SEEDS = [
    { rt = 24, res = "slaves", g = "slave_market_guild", pts = 40 },
    { rt = 51, res = "paper",  g = "paper_guild",       pts = 30 },
    { rt = 59, res = "sugar",  g = "sugar_guild",       pts = 20 },
    { rt = 0,  res = "gold",   g = "gold_road_guild",   pts = 30 },
    { rt = 19, res = "salt",   g = "gold_road_guild",   pts = 20 },
    { rt = 49, res = "dates",  g = "gold_road_guild",   pts = 10 },
    // Gunfounder seeds (2026-12-07): iron for the guns, tin for the bell metal
    { rt = 2,  res = "iron",   g = "bell_foundry_guild", pts = 20 },
    { rt = 45, res = "tin",    g = "bell_foundry_guild", pts = 30 }
]

local THRESH = [100, 250, 500]   // standing for level 1 / 2 / 3
local COSTS  = {                 // EDB level costs by category
    industry = [1000, 2000, 4000],
    orders   = [1000, 2000, 3000],
    fondaco  = [1500, 3000, 6000],
    bank     = [7200, 9600, 12000]
}

// ---- small helpers -------------------------------------------------------------------------------

local function say(what) {
    if (LOG)
        println("guild_system: " + what)
}

local warned = {}
local function warnOnce(key, what) {
    if (key in warned)
        return
    warned[key] <- true
    println("guild_system: " + what)
}

// Guild id from the EDG block order. ::EDB.getGuildByName when present, GIDX fallback.
local gidCache = {}
local function guildId(gname) {
    if (gname in gidCache)
        return gidCache[gname]
    local id = null
    try {
        local v = ::EDB.getGuildByName(gname)
        if (v != null && v >= 0)
            id = v
    }
    catch (_e) {}
    if (id == null && gname in GIDX)
        id = GIDX[gname]
    if (id == null)
        warnOnce("gid:" + gname, "no guild id for " + gname + " (EDB.getGuildByName missing and not in GIDX?)")
    gidCache[gname] <- id
    return id
}

local function standing(s, gid) {
    if (gid == null)
        return 0
    try {
        return s.getGuildStanding(gid)
    }
    catch (e) {
        warnOnce("getGuildStanding", "settlement.getGuildStanding unavailable - " + e)
        return 0
    }
}

local function addStanding(s, gid, pts) {
    if (gid == null)
        return false
    try {
        s.setGuildStanding(gid, s.getGuildStanding(gid) + pts)
        return true
    }
    catch (e) {
        warnOnce("setGuildStanding", "settlement.setGuildStanding unavailable - " + e)
        return false
    }
}

// ---- building database (chain -> type, level name -> level index) ----------------------------------

local types = {}
local levelIdx = {}      // level name -> [chain name, index]
local function chainType(name) {
    if (name in types)
        return types[name]
    local bt = null
    try {
        bt = ::buildings.byName(name)
        if (bt != null)
            for (local i = 0; i < ::buildings.levelCount(bt); i++) {
                local ln = ::buildings.levelName(::buildings.level(bt, i))
                levelIdx[ln] <- [name, i]
            }
    }
    catch (e) {
        warnOnce("chain:" + name, "::buildings lookup failed for " + name + " - " + e)
        bt = null
    }
    types[name] <- bt
    return bt
}

local function chainLevelName(chain, idx) {
    local bt = chainType(chain)
    if (bt == null)
        return null
    try {
        return ::buildings.levelName(::buildings.level(bt, idx))
    }
    catch (_e) {
        return null
    }
}

local function canBuild(s, chain, idx) {
    local bt = chainType(chain)
    if (bt == null || chainLevelName(chain, idx) == null)
        return false
    try {
        local lv = ::buildings.level(bt, idx)
        if (s.level < ::buildings.levelMinSettlement(lv))
            return false
        return s.canConstruct(bt, idx)
    }
    catch (err) {
        warnOnce("canConstruct:" + chain, "canConstruct(" + chain + ") - " + err)
        return false
    }
}

// ---- world scan helpers ---------------------------------------------------------------------------

local function levelCountInFaction(f, chain, levelName) {
    local n = 0
    for (local i = 0; i < f.settlementCount; i++) {
        local s = f.settlement(i)
        if (s == null || !s.valid)
            continue
        local b = s.buildingOfChain(chain)
        if (b != null && b.levelName == levelName)
            n++
    }
    return n
}

local function levelCountInWorld(chain, levelName) {
    local n = 0
    local fc = 0
    try {
        fc = ::game.factionCount()
    }
    catch (_e) {
        return 0
    }
    for (local fi = 0; fi < fc; fi++) {
        local f = ::game.faction(fi)
        if (f == null || !f.valid || f.name == "slave")
            continue
        n += levelCountInFaction(f, chain, levelName)
    }
    return n
}

// ---- 1. trade seeds --------------------------------------------------------------------------------

local function seedRegion(id) {
    local r = ::stratMap.region(id)
    if (r == null || r.isSea)
        return false

    local s = null
    try {
        s = r.settlement
    }
    catch (_e) {}
    if (s != null && !s.valid)
        s = null
    if (s == null)
        return false

    // Aggregate this region's trade nodes into seed points per guild.
    local totals = {}   // gid -> points
    local names = {}    // gid -> guild name (log)
    local nodes = {}    // gid -> resource list (log)
    foreach (ts in TRADE_SEEDS) {
        local has = false
        try {
            has = r.hasResourceType(ts.rt)
        }
        catch (e) {
            warnOnce("hasResourceType", "region.hasResourceType unavailable - " + e)
            return false
        }
        if (!has)
            continue
        local gid = guildId(ts.g)
        if (gid == null)
            continue
        if (!(gid in totals)) {
            totals[gid] <- ts.pts
            names[gid] <- ts.g
            nodes[gid] <- ts.res
        }
        else {
            totals[gid] += ts.pts
            nodes[gid] += "+" + ts.res
        }
    }

    // The standing itself is the idempotency guard: the seed is applied once, while the
    // settlement's standing for that guild is still zero (start of a campaign). Guild scores
    // are serialized with the settlement, so reloads skip regions already seeded.
    local seeded = false
    foreach (gid, pts in totals) {
        if (standing(s, gid) != 0)
            continue
        if (addStanding(s, gid, pts)) {
            say("seed " + s.name + ": " + nodes[gid] + " nodes -> " + names[gid] + " +" + pts)
            seeded = true
        }
    }
    return seeded
}

local function seedPass(reason) {
    local n = 0
    local regions = 0
    try {
        regions = ::stratMap.regionCount()
    }
    catch (e) {
        warnOnce("regionCount", "::stratMap.regionCount unavailable - " + e)
        return
    }
    for (local id = 0; id < regions; id++) {
        try {
            if (seedRegion(id))
                n++
        }
        catch (err) {
            warnOnce("seed:" + id, "seed region " + id + " FAILED - " + err)
        }
    }
    say("trade seed pass (" + reason + "): " + n + " regions newly seeded")
}

// ---- 2/3. spawns and upgrades ----------------------------------------------------------------------

// chain name -> guild record (LEGACY_CHAINS map to true, a marker, not a guild). Built once.
local chainIndex = null
local function chains() {
    if (chainIndex != null)
        return chainIndex
    local t = {}
    foreach (g in GUILDS)
        t[g.chain] <- g
    foreach (c in LEGACY_CHAINS)
        if (!(c in t))
            t[c] <- true
    chainIndex = t
    return t
}

// regional_capital hidden resource by region id, cached for the session (it never moves).
local capitalCache = {}
local function isRegionalCapital(s) {
    if (s.regionId in capitalCache)
        return capitalCache[s.regionId]
    local yes = false
    try {
        local r = ::stratMap.region(s.regionId)
        yes = r != null && r.hasHiddenResource("regional_capital")
    }
    catch (_e) {}
    capitalCache[s.regionId] <- yes
    return yes
}

local function levelIndex(g, b) {
    // Current level index of a building of chain g, by level name (robust against b.level base).
    local name = null
    try {
        name = b.levelName
    }
    catch (_e) {}
    if (name != null)
        for (local i = 0; i < g.levels.len(); i++)
            if (g.levels[i] == name)
                return i
    try {
        return b.level
    }
    catch (_e) {
        return -1
    }
}

// Grandmaster seat taken? world-unique per guild, per-faction for the bell foundry.
local function gmTaken(g, f) {
    local lvName = g.levels[2]
    if (g.gm == "faction")
        return levelCountInFaction(f, g.chain, lvName) > 0
    return levelCountInWorld(g.chain, lvName) > 0
}

local function tryUpgrade(f, s, g, b) {
    local idx = levelIndex(g, b)
    if (idx < 0 || idx >= 2)
        return false
    local next = idx + 1
    local gid = guildId(g.g)
    if (standing(s, gid) < THRESH[next])
        return false
    if (next == 2 && gmTaken(g, f)) {
        say(s.name + ": " + g.g + " grandmaster seat already taken, no HQ upgrade")
        return false
    }
    if (!canBuild(s, g.chain, next))
        return false
    local cost = CHARGE_COSTS ? COSTS[g.cat][next] : 0
    if (f.money < cost) {
        say(s.name + ": " + g.g + " upgrade to " + g.levels[next] + " waits for treasury (" + cost + ")")
        return false
    }
    f.money = f.money - cost
    try {
        b.level = next
    }
    catch (err) {
        f.money = f.money + cost
        warnOnce("levelset:" + g.chain, "building.level set failed on " + g.chain + " - " + err)
        return false
    }
    local chk = s.buildingOfChain(g.chain)
    if (chk == null || levelIndex(g, chk) != next) {
        f.money = f.money + cost
        warnOnce("levelchk:" + g.chain, "upgrade of " + g.chain + " at " + s.name + " did not stick; refunded")
        return false
    }
    say(s.name + " (" + f.name + "): " + g.g + " upgraded to " + g.levels[next] + " for " + cost)
    return true
}

local function trySpawn(f, s, g) {
    local gid = guildId(g.g)
    if (standing(s, gid) < THRESH[0])
        return false
    if (!canBuild(s, g.chain, 0))
        return false
    local cost = CHARGE_COSTS ? COSTS[g.cat][0] : 0
    if (f.money < cost) {
        say(s.name + ": " + g.g + " spawn waits for treasury (" + cost + ")")
        return false
    }
    f.money = f.money - cost
    local b = null
    try {
        b = s.createBuilding(g.levels[0])
    }
    catch (err) {
        warnOnce("createBuilding:" + g.chain, "createBuilding threw on " + g.chain + " - " + err)
    }
    if (b == null) {
        f.money = f.money + cost
        say(s.name + ": createBuilding(" + g.levels[0] + ") refused for " + f.name)
        return false
    }
    say(s.name + " (" + f.name + "): " + g.g + " established (" + g.cat + " seat) for " + cost)
    return true
}

local function processSettlement(f, s) {
    local present = {}
    local catCount = { industry = 0, orders = 0, fondaco = 0, bank = 0 }
    local anyGuild = false

    // ONE pass over the settlement's buildings, matched by chain name - instead of one
    // buildingOfChain probe per guild chain (23) plus one per legacy chain (10) per settlement
    // per faction turn. Settlement.building(i) walks the constructed buildings only (the
    // construction queue is a separate list), so this is exactly what the probes returned.
    local byChain = chains()
    for (local i = 0; i < s.buildingCount; i++) {
        local b = null
        try {
            b = s.building(i)
        }
        catch (_e) {}
        if (b == null)
            continue
        local ch = null
        try {
            ch = b.chainName
        }
        catch (_e) {}
        if (ch == null || !(ch in byChain))
            continue
        local g = byChain[ch]
        if (g == true) {                    // a legacy chain: a pre-placed guild, no category seat
            anyGuild = true
            continue
        }
        present[ch] <- b
        catCount[g.cat] = catCount[g.cat] + 1
        anyGuild = true
    }
    if (!anyGuild)
        return   // the stock engine owns the first guild of a settlement

    // industry seats: two in regional capitals, one elsewhere
    local indLimit = isRegionalCapital(s) ? 2 : 1

    // upgrades first (they never take a new seat)
    foreach (g in GUILDS)
        if (g.chain in present)
            tryUpgrade(f, s, g, present[g.chain])

    // then spawns into free category seats
    foreach (g in GUILDS) {
        if (g.chain in present)
            continue
        local lim = g.cat == "industry" ? indLimit : 1
        if (catCount[g.cat] >= lim)
            continue
        if (trySpawn(f, s, g))
            catCount[g.cat] = catCount[g.cat] + 1
    }
}

local function processFaction(f) {
    if (f == null || !f.valid || f.name == "slave")
        return
    for (local i = 0; i < f.settlementCount; i++) {
        local s = null
        try {
            s = f.settlement(i)
        }
        catch (_e) {}
        if (s == null || !s.valid)
            continue
        try {
            processSettlement(f, s)
        }
        catch (err) {
            warnOnce("settlement:" + s.name, "processing " + s.name + " FAILED - " + err)
        }
    }
}

// ---- wiring ----------------------------------------------------------------------------------------

if (SEED_ON_MAP_LOAD) {
    foreach (ev in ["campaignMapLoaded", "GameReloaded"]) {
        local name = ev
        ::events.on(name, function(...) {
            try {
                seedPass(name)
            }
            catch (err) {
                println("guild_system: seed pass FAILED (" + name + ") - " + err)
            }
        })
    }
}

if (PROCESS_TURNS) {
    ::events.on("FactionTurnStart", function(e) {
        try {
            if (e != null && e.faction != null)
                processFaction(e.faction)
        }
        catch (err) {
            println("guild_system: turn pass FAILED - " + err)
        }
    })
}

// Rhodes guild purse: every hospitaller chapter house standing OUTSIDE Rhodes' own settlements
// feeds the Order's kings purse. Each Rhodes turn start the module counts chapter sites in
// foreign hands (any level of guild_hospitallers, one site per settlement) and moves the purse
// by the change since the last count through increment_kings_purse - the purse goes up when a
// faction founds a new commandery and back down when the chapter is lost to Rhodes or to
// another power, with no BuildingCompleted bookkeeping to miss. The delta recalculation is
// also what makes it reload-safe: the purse itself is campaign state (saved with the campaign),
// and only the last count lives in the persistent store. Counting starts from zero, so
// chapters already standing abroad at campaign start are priced in on turn 0 on top of the
// descr_strat purse. PreFactionTurnStart is the first thing FACTION::strat_start_turn does,
// before income and the AI's turn-start decisions, so the adjusted purse is in force for the
// whole turn.
if (RHODES_GUILD_PURSE) {
    ::events.on("PreFactionTurnStart", function(e) {
        try {
            if (e == null || e.faction == null)
                return
            local f = e.faction
            if (!f.valid || f.name != "rhodes")
                return
            local n = 0
            for (local fi = 0; fi < ::game.factionCount(); fi++) {
                local hf = null
                try { hf = ::game.faction(fi) } catch (_e) {}
                if (hf == null || !hf.valid || hf.name == "rhodes")
                    continue
                for (local si = 0; si < hf.settlementCount; si++) {
                    local s = null
                    try { s = hf.settlement(si) } catch (_e) {}
                    if (s != null && s.valid && s.buildingOfChain("guild_hospitallers") != null)
                        n++
                }
            }
            if (!("guildSystem" in persistent)) persistent.guildSystem <- {}
            local st = persistent.guildSystem
            if (!("rhodesPurseSites" in st)) st.rhodesPurseSites <- 0
            local delta = n - st.rhodesPurseSites
            if (delta != 0) {
                local pay = PURSE_PER_SITE * delta
                if (::game.runScriptCommand("increment_kings_purse", "rhodes " + pay)) {
                    st.rhodesPurseSites = n
                    if (LOG) println("guild_system: rhodes purse " + (pay > 0 ? "+" : "") + pay
                                     + " (" + n + " foreign hospitaller chapters)")
                }
                else {
                    println("guild_system: rhodes purse increment_kings_purse refused (delta " + delta + ")")
                }
            }
        }
        catch (err) {
            println("guild_system: rhodes purse FAILED - " + err)
        }
    })
}

// Fondaco tribute: each fondaco building in the world pays its patron republic every turn,
// whoever holds the settlement (AI hosts pay too, as the old campaign_script monitors did).
// The pass runs on the patron's own PreFactionTurnStart - the same slot as the responsion
// above - so the tribute is in the treasury before income, queue purchases and the AI's
// turn-start decisions. If the patron is destroyed the event never fires and the tribute
// stops by itself (the old I_NumberOfSettlements guard).
if (FONDACO_PAY) {
    ::events.on("PreFactionTurnStart", function(e) {
        try {
            if (e == null || e.faction == null)
                return
            local f = e.faction
            if (!f.valid)
                return
            local patron = null
            for (local pi = 0; pi < FONDACO_PATRONS.len(); pi++) {
                if (f.name == FONDACO_PATRONS[pi].f) {
                    patron = FONDACO_PATRONS[pi]
                    break
                }
            }
            if (patron == null)
                return
            local pay = 0
            local n = 0
            for (local fi = 0; fi < ::game.factionCount(); fi++) {
                local hf = ::game.faction(fi)
                if (hf == null || !hf.valid)
                    continue
                for (local si = 0; si < hf.settlementCount; si++) {
                    local s = null
                    try { s = hf.settlement(si) } catch (_e) {}
                    if (s == null || !s.valid)
                        continue
                    local b = null
                    try { b = s.buildingOfChain(patron.chain) } catch (_e) {}
                    if (b == null)
                        continue
                    for (local li = 0; li < patron.levels.len(); li++) {
                        if (b.levelName == patron.levels[li]) {
                            pay = pay + patron.pays[li]
                            n++
                            break
                        }
                    }
                }
            }
            if (n > 0) {
                f.money = f.money + pay
                if (LOG) println("guild_system: " + f.name + " fondaco tribute +" + pay + " (" + n + " fondaco buildings)")
            }
        }
        catch (err) {
            println("guild_system: fondaco tribute FAILED - " + err)
        }
    })
}

// Home-bank spawn (moved 2026-12-06 from campaign_script.txt): each merchant republic keeps
// one home bank of the folded `bank` chain in its capital, self-healing exactly like the old
// SettlementTurnStart monitors: on the republic's own PreFactionTurnStart - the same early
// slot as the fondaco tribute above - if it owns its capital and holds no bank of its own
// level anywhere, the home bank is (re)created in the capital, free, as the old console
// create_building was. The building follows the settlement on conquest, so retaking a city
// never duplicates it (the faction-wide level check, the old FactionBuildingExists guard);
// losing the capital stops the spawn (no settlement of that name among the republic's, the
// old I_SettlementOwner guard); a destroyed republic never fires the event (the old
// I_NumberOfSettlements guard).
if (BANK_SPAWN) {
    ::events.on("PreFactionTurnStart", function(e) {
        try {
            if (e == null || e.faction == null)
                return
            local f = e.faction
            if (!f.valid)
                return
            local home = null
            for (local bi = 0; bi < HOME_BANKS.len(); bi++) {
                if (f.name == HOME_BANKS[bi].f) {
                    home = HOME_BANKS[bi]
                    break
                }
            }
            if (home == null)
                return
            // faction-wide: does it hold its home bank level anywhere?
            for (local si = 0; si < f.settlementCount; si++) {
                local s = null
                try { s = f.settlement(si) } catch (_e) {}
                if (s == null || !s.valid)
                    continue
                local b = null
                try { b = s.buildingOfChain("bank") } catch (_e) {}
                if (b != null && b.levelName == home.b)
                    return
            }
            // find the capital by name; no capital, no spawn
            for (local si = 0; si < f.settlementCount; si++) {
                local s = null
                try { s = f.settlement(si) } catch (_e) {}
                if (s == null || !s.valid || s.name != home.s)
                    continue
                local b = null
                try {
                    b = s.createBuilding(home.b)
                }
                catch (err) {
                    warnOnce("homebank:" + home.f, "createBuilding(" + home.b + ") threw - " + err)
                    return
                }
                if (b != null)
                    say(s.name + " (" + f.name + "): home bank " + home.b + " (re)created")
                else
                    warnOnce("homebank:" + home.f, "createBuilding(" + home.b + ") refused at " + s.name)
                return
            }
        }
        catch (err) {
            println("guild_system: home-bank spawn FAILED - " + err)
        }
    })
}

// Console handle: EX.guildSystem.seed() / EX.guildSystem.check() / EX.guildSystem.checkFaction("venice")
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.guildSystem <- {
    seed = function() { seedPass("console") },
    check = function() {
        local n = 0
        for (local fi = 0; fi < ::game.factionCount(); fi++) {
            local f = ::game.faction(fi)
            if (f != null && f.valid && f.name != "slave") {
                processFaction(f)
                n++
            }
        }
        println("guild_system: checked " + n + " factions")
    },
    checkFaction = function(name) {
        local f = ::game.campaign().factionByName(name)
        if (f == null) {
            println("guild_system: unknown faction " + name)
            return
        }
        processFaction(f)
    }
}

println("guild_system: module ready (23 guilds, 4 categories, data-only redesign)")
