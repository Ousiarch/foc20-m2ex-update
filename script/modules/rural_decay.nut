// Countryside decay (rural estate rework, 12 Dec 2026).
//
// Once a year (spring turn; true spring is turn % 4 == 3, because the engine's campaign().season is
// misreported - see winter_season.nut), for every faction, AI included: each settlement
// with a rural_estates building may fall one step (DECAY below). The life farm (farm_malikane) and
// magnate_fiefs are
// never built by hand: only this script and the pre-built starts reach them (Building.level write,
// which runs the engine's level_set and reseeds the pools). 2026-12-12 the hereditary fief is now a
// panel first pick for every fief-holding state (regime_choice.nut NO_FIEF_FIRST bars only the nine
// iqta powers and the nomads), and it decays onward: for the magnate crowns the magnates swallow it
// like any other fief (MAGNATE_CAPTURE).
// Going back up is the Fief Reform button (fief_reform.nut): magnate_fiefs recovers into the
// Cadastre, the rebuild hub whose EDB edges re-grant the land along any path (2026-12-12).
//
// 2026-12-12 rework (Paul's rulings): the GovLocalNetwork capture trigger is gone. Decay is now
// three vectors, all global (no leader-strength immunity):
//   1. Overmighty governor: the seated governor's Authority (Management for the republics and
//      signorie, both sides read the same stat) >= the ruler's stat + GAP. Even a strong king
//      loses the estate when a greater man sits on it.
//   2. Ungoverned land under a weak ruler: no governor seated and ruler stat < VERY_WEAK
//      (< WEAK_MAMLUKS for the mamluks: the sultanate's politics - coups, regicides, emirs).
//   3. Multi-turn debt: four consecutive turns in the red clientelise one estate per spring -
//      petty nobility and peasant land get swallowed by whoever can lend (magnate crowns collect
//      magnate_fiefs, everyone else takes the normal decay step).
//   plus the mamluk tax-farm special: every spring each mamluk farm_auctioned has
//   MAMLUK_FARM_DECAY percent chance to fall to a malikane even under a strong sultan: the
//   multazim's estate quietly becomes his life farm.
// 2026-12-12 archetype collapse (Paul): four archetypes - free peasants, service grants, hereditary
// grants, domain - each with a t2 fork; the decay endpoints are script-only (never an EDB edge).
// Service (grant1, grant2_c, farm_auctioned, iqta) decays to the single Life Farm (farm_malikane)
// for everyone, magnate crowns included. Hereditary grants (grant_hereditary, grant2_a, grant2_b)
// fall only for the magnate crowns, into magnate_fiefs; domain land (domain1, domain_demense,
// domain_leasehold) is alienated - domain_hereditary for everyone, magnate_fiefs for the magnate
// crowns. Free peasant t2s lapse back to the register, colonist t2s to the charter. The cadastre
// no longer decays: it is the rebuild hub, reached only by the reform button.
//
// Level indexes are read from the engine at load (::buildings.byName), so the index table can
// never drift from the EDB again (the 2026-12-11 resync bug class is dead).
//
// Lives at <mod>/script/modules/rural_decay.nut.

const GAP = 3               // the governor must outshine the ruler by this much to take over
const VERY_WEAK = 3         // ungoverned land slips below this ruler stat
const WEAK_MAMLUKS = 6      // ... the mamluks need more (the EDB malikane revocation threshold is 6)
const MAMLUK_FARM_DECAY = 15 // yearly percent chance a mamluk tax farm sinks to a life farm
const DEBT_TURNS = 4        // consecutive turns in the red before one estate clientelises per spring

// True spring per the campaign calendar (turn % 4 == 3); the engine's campaign().season is
// misreported (0 on 3 of every 4 rounds; see winter_season.nut).
local SPRING_TURN = 3

const RURAL = "rural_estates"

// rural_estates level indexes, read from the engine at load - never hand-synced again
local L = {}
local bt = ::buildings.byName(RURAL)
if (bt != null)
    for (local i = 0; i < ::buildings.levelCount(bt); i++)
        L[::buildings.levelName(::buildings.level(bt, i))] <- i

local DECAY = {
    grant1 = "farm_malikane",                                        // the service grant becomes the holder's life farm
    grant2_c = "farm_malikane",                                      // the colonial grant calcifies likewise
    farm_auctioned = "farm_malikane",                                // the auctioned farm becomes the farmer's
    iqta = "farm_malikane",                                          // the revocable tenure becomes a life farm
    domain1 = "domain_hereditary",                                  // the stewards take the crown land
    domain_demense = "domain1",                                     // the demesne falls back to the old domain
    domain_leasehold = "domain1",                                   // the leases fold back into the domain
    free_peasantry = "peasants",                                    // the free village falls to the common register
    second_serfdom = "peasants",                                    // the serfdom sinks to the common register
    colonist_towns = "colonisation",                                // the colonist towns stay charter land
    colonist_march = "colonisation",                               // the colonist march stays charter land
    money_fief = "grant_hereditary"                                // 2026-12-13 cyprus pass (Paul): the commuted fief calcifies back into hereditary grants under a weak ruler
}

// the five magnate crowns: grants and domain land both decay into private magnate hands
local MAGNATE_FACTIONS = { poland = 1, hungary = 1, kiev = 1, bohemia = 1, byzantium = 1 }
local MAGNATE_CAPTURE = {
    // hereditary grant family: the magnates swallow fiefs held of blood
    grant_hereditary = 1, grant2_a = 1, grant2_b = 1, money_fief = 1, // 2026-12-13 cyprus pass: the commuted fief is swallowed too
    // domain family: the domains decay into private hands too
    domain1 = 1, domain_demense = 1, domain_leasehold = 1
}
// republics and signorie: both the ruler and the governor are measured in Management
local MANAGEMENT_FACTIONS = { venice = 1, genoa = 1, ragusa = 1, florence = 1, siena = 1, milan = 1, ferrara = 1, papal_states = 1 }

// 2026-12-12 the hereditary family falls only to the magnates (Paul): grant_hereditary and its t2s
// (grant2_a, grant2_b) sit in MAGNATE_CAPTURE but not in DECAY - the magnate crowns lose them under
// the same three vectors, everyone else's hereditary fiefs are the stable end of their chain
local function canFall(f, lv) {
    if (lv in DECAY)
        return true
    return (f.name in MAGNATE_FACTIONS) && (lv in MAGNATE_CAPTURE)
}

local NAMES = {
    peasants = "the free land fell back to the common register",
    farm_malikane = "the service grant became a life farm (malikane)",
    domain_hereditary = "the crown land was alienated",
    domain1 = "the estate fell back to the crown domain",
    magnate_fiefs = "the land was swallowed by the magnates",
    colonisation = "the charter lapsed: the land reverted to settlement charter"
}

local math = require("math")
local persistent = require("game.persistent")
local turnReport = require("turn_report")
turnReport.expect("rural", "The countryside", 3, "tsardoms_desertion")

// saved with the campaign: the debt streak, faction id -> consecutive turns below zero
local function debtState() {
    if (!("ruralDecay" in persistent)) persistent.ruralDecay <- {}
    if (!("debtStreak" in persistent.ruralDecay)) persistent.ruralDecay.debtStreak <- {}
    return persistent.ruralDecay.debtStreak
}

// True while the chain has an item in the construction queue. Changing or creating a building of a
// chain the queue still references leaves the queue item pointing at the old building, which the
// engine and the AI builder then reject (settlement_construction.cpp 2421).
local function queued(s, chain) {
    for (local i = 0; i < s.constructionQueueCount; i++) {
        local q = s.queuedConstruction(i)
        if (q != null && q.chainName == chain)
            return true
    }
    return false
}

local function rulerStat(f) {
    local r = f.leader
    if (r == null)
        return 0
    local v = null
    try {
        v = (f.name in MANAGEMENT_FACTIONS) ? r.management : r.authority
    }
    catch (_e) {}
    return v == null ? 0 : v
}

// the seated governor's stat in the faction's currency; null when no governor sits, 0 when one
// sits but the stat cannot be read (a seated nobody never takes over and never counts as ungoverned)
local function govStat(f, s) {
    local g = s.governor
    if (g == null)
        return null
    local v = null
    try {
        v = (f.name in MANAGEMENT_FACTIONS) ? g.management : g.authority
    }
    catch (_e) {}
    return v == null ? 0 : v
}

local function estates(s) {
    for (local i = 0; i < s.buildingCount; i++) {
        local b = s.building(i)
        if (b != null && b.chainName == RURAL)
            return b
    }
    return null
}

// the decay target of a level, magnate crowns redirected per the ruling; null when not writable
local function decayTarget(f, levelName) {
    local target = DECAY[levelName]
    if ((f.name in MAGNATE_FACTIONS) && (levelName in MAGNATE_CAPTURE))
        target = "magnate_fiefs"               // hereditary grants and domain land feed the magnates
    return (target in L) ? target : null
}

local function sweep(f) {
    local lines = []
    local stat = rulerStat(f)
    local isMamluk = f.name == "mamluks"
    local weakFloor = isMamluk ? WEAK_MAMLUKS : VERY_WEAK
    for (local i = 0; i < f.settlementCount; i++) {
        local s = f.settlement(i)
        if (s == null)
            continue
        local b = estates(s)
        if (b == null || !canFall(f, b.levelName) || queued(s, b.chainName))
            continue
        local gov = govStat(f, s)
        local why = null
        // vector 1: the overmighty governor (global - the leader's own strength does not shield)
        if (gov != null && gov >= stat + GAP)
            why = "the governor outshone the crown"
        // vector 2: ungoverned land under a weak ruler
        else if (gov == null && stat < weakFloor)
            why = "no governor, and the crown too weak to answer"
        // mamluk tax-farm instability: even a strong sultan loses farms to the emirs
        if (why == null && isMamluk && b.levelName == "farm_auctioned" && (math.rand() % 100) < MAMLUK_FARM_DECAY)
            why = "the multazim's estate quietly became his life farm"
        if (why == null)
            continue
        local target = decayTarget(f, b.levelName)
        if (target == null)
            continue
        b.level = L[target]
        lines.append(s.name + ": " + NAMES[target] + " (" + why + ")")
    }
    return lines
}

// vector 3: four consecutive turns in the red - one estate clientelises per spring, whichever
// falls first in the settlement list (persistent streak, so a spring of solvency resets it)
local function debtFall(f) {
    local st = debtState()
    local key = "" + f.id
    if (!(key in st) || st[key] < DEBT_TURNS)
        return null
    for (local i = 0; i < f.settlementCount; i++) {
        local s = f.settlement(i)
        if (s == null)
            continue
        local b = estates(s)
        if (b == null || !canFall(f, b.levelName) || queued(s, b.chainName))
            continue
        local target = decayTarget(f, b.levelName)
        if (target == null)
            continue
        b.level = L[target]
        return s.name + ": " + NAMES[target] + " (the crown borrowed against the land)"
    }
    return null
}

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null || f.name == "slave")
            return
        // debt streak: every turn, every faction
        local st = debtState()
        local key = "" + f.id
        local inDebt = false
        try { inDebt = f.money < 0 } catch (_e) {}
        if (inDebt) {
            if (key in st) st[key] = st[key] + 1
            else st[key] <- 1
        }
        else if (key in st)
            st.rawdelete(key) // the Quirrel VM forbids the delete operator (vassal_wars lesson)
        if ((::game.campaign().turnNumber % 4) != SPRING_TURN)
            return
        local lines = sweep(f)
        local debtLine = debtFall(f)
        if (debtLine != null)
            lines.append(debtLine)
        if (f.id == ::game.localFactionId())
            turnReport.report("rural", lines)
    }
    catch (err) {
        println("rural decay: FAILED - " + err)
    }
})

println("rural decay: ready")
