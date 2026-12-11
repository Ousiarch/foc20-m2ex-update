// Countryside decay (government overhaul, spec R4.2 / R4.4).
//
// Once a year (spring turn; true spring is turn % 4 == 3, because the engine's campaign().season is
// misreported - see winter_season.nut), for every faction, AI included: each settlement
// with a rural_estates building may fall one step:
//   military grants   -> grant_hereditary (magnate fiefs for poland/hungary/kiev/bohemia)
//   cadastre          -> free peasant land (colonisation for poland/hungary/kiev/bohemia)
//   tax farm          -> farm_malikane (the farm becomes the farmer's property: tax zeroed)
//   crown land        -> domain_hereditary (no more king's purse)
// when the ruler is weak:
//   - FL Authority (Management for republics/signorie) < WEAK and the governor's GovLocalNetwork >= 3, or
//   - no governor at all and FL stat < VERY_WEAK.
// Hereditary levels and the malikane are never built: only this script reaches them (Building.level
// write, which runs the engine's level_set and reseeds the pools). Going back up is the revocation
// upgrade in the EDB (strong ruler, high cost).
//
// Lives at <mod>/script/modules/rural_decay.nut.
// 2026-12-07 mamluk instability added: mamluk captures fire below WEAK_MAMLUKS (6), and mamluk tax
// farms decay to malikane yearly at MAMLUK_FARM_DECAY percent even under a strong sultan.

const WEAK = 4
const VERY_WEAK = 3
const NETWORK_CAPTURE = 3
// 2026-12-07 mamluk instability (decayed tax farms): the sultanate's politics - coups, regicides,
// emirs - capture the countryside below Authority 6 (the EDB malikane revocation threshold is
// Authority >= 6, so clawing back needs the same firmness); and every spring each mamluk tax farm
// (farm_auctioned) has MAMLUK_FARM_DECAY percent chance to fall to a malikane even under a strong
// sultan: the multazim's estate quietly becomes his life farm.
const WEAK_MAMLUKS = 6
const MAMLUK_FARM_DECAY = 15

// True spring per the campaign calendar (turn % 4 == 3); the engine's campaign().season is
// misreported (0 on 3 of every 4 rounds; see winter_season.nut).
local SPRING_TURN = 3

// rural_estates level order, as in export_descr_buildings.txt
local L = {}
// 2026-12-07 order synced with export_descr_buildings.txt (domain1 was moved before cadastre; the
// old list wrote domain1 when a magnate-faction cadastre decayed to colonisation)
foreach (i, n in ["estate_survey", "grant_hereditary", "farm_malikane", "domain_hereditary",
                  "grant1", "magnate_fiefs", "peasants", "colonisation", "domain1", "cadastre", "farm_auctioned"])
    L[n] <- i

local DECAY = {
    grant1 = "grant_hereditary",                                    // the grants become family property
    cadastre = "peasants",                                          // the register lapses
    farm_auctioned = "farm_malikane",                               // the farm becomes the farmer's
    domain1 = "domain_hereditary"                                   // the stewards take the crown land
}
local MAGNATE_FACTIONS = { poland = 1, hungary = 1, kiev = 1, bohemia = 1 }
local NAMES = {
    grant_hereditary = "the military grants became hereditary",
    peasants = "the cadastre lapsed: the land tax is no longer assessed",
    farm_malikane = "the tax farm became a life farm (malikane)",
    domain_hereditary = "the crown land was alienated",
    magnate_fiefs = "the grants were swallowed by the magnates",
    colonisation = "the register lapsed: the land reverted to settlement charter"
}
local MANAGEMENT_FACTIONS = { venice = 1, genoa = 1, ragusa = 1, florence = 1, siena = 1, milan = 1, ferrara = 1, papal_states = 1 }

local math = require("math")
local turnReport = require("turn_report")
turnReport.expect("rural", "The countryside", 3, "tsardoms_desertion")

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

local function network(s) {
    local g = s.governor
    if (g == null || g.record == null)
        return -1                           // no governor
    local n = 0
    try {
        n = g.record.traitLevel("GovLocalNetwork")
    }
    catch (_e) {}
    return n == null ? 0 : n
}

local function estates(s) {
    for (local i = 0; i < s.buildingCount; i++) {
        local b = s.building(i)
        if (b != null && b.chainName == "rural_estates")
            return b
    }
    return null
}

local function sweep(f) {
    local lines = []
    local stat = rulerStat(f)
    local isMamluk = f.name == "mamluks"
    local strong = stat >= (isMamluk ? WEAK_MAMLUKS : WEAK) // 2026-12-07 mamluk instability: WEAK_MAMLUKS
    if (strong && !isMamluk)
        return lines
    for (local i = 0; i < f.settlementCount; i++) {
        local s = f.settlement(i)
        if (s == null)
            continue
        local b = estates(s)
        if (b == null || !(b.levelName in DECAY) || queued(s, b.chainName))
            continue
        local net = network(s)
        local falls = strong ? false : ((net >= NETWORK_CAPTURE) || (net < 0 && stat < VERY_WEAK))
        // 2026-12-07 mamluk tax-farm instability: even a strong sultan loses farms to the emirs
        if (!falls && isMamluk && b.levelName == "farm_auctioned")
            falls = (math.rand() % 100) < MAMLUK_FARM_DECAY
        if (!falls)
            continue
        local target = DECAY[b.levelName]
        if (f.name in MAGNATE_FACTIONS) {
            if (b.levelName == "grant1")
                target = "magnate_fiefs"           // weak ruler: the magnates take the grants
            if (b.levelName == "cadastre")
                target = "colonisation"            // weak ruler: the register lapses into settlement land
        }
        b.level = L[target]
        lines.append(s.name + ": " + NAMES[target] + (net < 0 ? " (no governor)" : " (the governor's people took over)"))
    }
    return lines
}

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null || f.name == "slave")
            return
        local lines = []
        if ((::game.campaign().turnNumber % 4) == SPRING_TURN)
            lines = sweep(f)
        if (f.id == ::game.localFactionId())
            turnReport.report("rural", lines)
    }
    catch (err) {
        println("rural decay: FAILED - " + err)
    }
})

println("rural decay: ready")
