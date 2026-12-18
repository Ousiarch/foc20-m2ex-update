// Wall upkeep and decay. 2026-12-18 (Paul).
//
// Walls at the frontier cost money: the garrison must be fed, the curtains patched, the gates
// manned. Interior walls, safe behind the marches, are lucky to see a mason once a generation,
// so they quietly crumble while nobody looks.
//
// Frontier upkeep (the frontier resource is kept live by frontier.nut - rebuilt after every
// change of hands, so the bill follows the map):
//   - every faction pays tier x FEE_PER_TIER per frontier settlement per turn (tier = wall
//     level index: wooden wall / wooden castle = 1 ... huge stone wall / citadel = 4; the
//     palisade and the motte are the everywhere baseline and cost nothing);
//   - AI factions in debt are exempt from the whole upkeep machinery (economy finding
//     2026-12-09: no new drain on the debt spirals); rebels never pay;
//   - when the treasury cannot cover the bill, nothing is charged: instead the walls suffer -
//     the highest-tier frontier wall loses one tier that turn, paid in stone instead of coin.
//
// Interior decay: every non-frontier walled settlement (tier >= 1) has a flat 0.25%/turn
// chance (~1%/yr) to lose one wall tier - everyone, always, rebels included - never sinking
// below the palisade/motte baseline.
//
// A wall with anything queued for its chain (upgrade, repair, demolition) is never damaged or
// decayed: script never fights the builders (the dangling-queue crash class, repair_guard.nut).
// Upkeep is still charged for a wall under upgrade - the current tier is held and manned.
//
// The player sees the bill and the damage in the turn report ("Reports from the provinces").
// Lives at <mod>/script/modules/wall_upkeep.nut.

// ---- tuning --------------------------------------------------------------------------------------

const FEE_PER_TIER = 100         // per frontier settlement per turn (2026-12-18 Paul: light)
const DECAY_PER_MYRIAD = 25      // interior decay: 25/10000 = 0.25%/turn, ~1%/yr (Paul: slow)

// ---- the wall chains -----------------------------------------------------------------------------

local CHAINS = ["core_building", "core_castle_building"]

// Level indexes are read from the engine at load (::buildings.byName, the rural_decay pattern),
// so a reordered levels line in the EDB can never desync the tier table.
local TIER = {}     // levelName -> tier
local TN = {}       // chainName -> [level name by tier]
foreach (cn in CHAINS) {
    local names = []
    local bt = null
    try { bt = ::buildings.byName(cn) } catch (_e) {}
    if (bt != null) {
        for (local i = 0; i < ::buildings.levelCount(bt); i++) {
            local n = ::buildings.levelName(::buildings.level(bt, i))
            TIER[n] <- i
            names.append(n)
        }
    }
    TN[cn] <- names
}

// report prose keyed by level NAME, so the wording can never misalign with a reindex
local PROSE = {
    wooden_pallisade = "a bare palisade", wooden_wall = "timber walls",
    stone_wall = "stone walls", large_stone_wall = "great stone walls",
    huge_stone_wall = "huge stone walls",
    motte_and_bailey = "a motte-and-bailey", wooden_castle = "a wooden castle",
    castle = "a castle of stone", fortress = "a great fortress", citadel = "a citadel"
}
local function prose(levelName) {
    return (levelName in PROSE) ? PROSE[levelName] : levelName
}

local math = require("math")
local turnReport = require("turn_report")
turnReport.expect("walls", "Walls and fortresses", 4, "tsardoms_desertion")   // ui/slavic/eventpics/

// ---- helpers -------------------------------------------------------------------------------------

local function wallOf(s) {
    foreach (cn in CHAINS) {
        local b = null
        try { b = s.buildingOfChain(cn) } catch (_e) {}
        if (b != null && b.valid)
            return b
    }
    return null
}

// anything queued for this chain? a wall the builders hold is never touched by the decay and
// damage paths (a queued repair/upgrade must not meet a target the script moved underneath)
local function queued(s, chain) {
    local n = 0
    try { n = s.constructionQueueCount } catch (_e) { return false }
    for (local i = 0; i < n; i++) {
        local q = null
        try { q = s.queuedConstruction(i) } catch (_e) {}
        if (q != null && q.chainName == chain)
            return true
    }
    return false
}

local function isFrontier(s) {
    try {
        local r = ::stratMap.region(s.regionId)
        return r != null && r.hasHiddenResource("frontier")
    }
    catch (_e) {
        return false
    }
}

// ---- the turn ------------------------------------------------------------------------------------

local function processFaction(f) {
    local isLocal = f.id == ::game.localFactionId()
    local isRebel = f.name == "slave"
    local money = 0
    try { money = f.money } catch (_e) {}
    // AI in debt: exempt from the whole upkeep machinery (rebels never pay); interior decay
    // below hits everyone, always
    local exempt = isRebel || (!isLocal && money < 0)

    local decayLines = []
    local bill = 0
    local nBilled = 0
    local worst = null       // the insolvent damage pick: highest-tier frontier wall not under build
    local worstTier = 0

    for (local i = 0; i < f.settlementCount; i++) {
        local s = null
        try { s = f.settlement(i) } catch (_e) {}
        if (s == null || !s.valid)
            continue
        local w = wallOf(s)
        if (w == null || !(w.levelName in TIER))
            continue
        local tier = TIER[w.levelName]
        if (tier < 1)
            continue                          // the palisade/motte baseline is free
        local busy = queued(s, w.chainName)
        if (isFrontier(s)) {
            if (!exempt) {
                bill += FEE_PER_TIER * tier
                nBilled++
                if (!busy && tier > worstTier) {
                    worst = { s = s, w = w, tier = tier }
                    worstTier = tier
                }
            }
        }
        else if (!busy && (math.rand() % 10000) < DECAY_PER_MYRIAD) {
            local target = TN[w.chainName][tier - 1]
            w.level = tier - 1
            decayLines.append(s.displayName + ": neglect - the walls decay to " + prose(target))
            println("wall upkeep: " + s.displayName + " (" + f.name + ", interior) decayed to " + target)
        }
    }

    local lines = []
    if (bill > 0) {
        if (money >= bill) {
            f.money = money - bill
            println("wall upkeep: " + f.name + " paid " + bill + " for " + nBilled
                    + " frontier fortresses")
            lines.append("frontier upkeep paid: " + bill + " florins ("
                         + nBilled + (nBilled == 1 ? " fortress)" : " fortresses)"))
        }
        else if (worst != null) {
            local target = TN[worst.w.chainName][worst.tier - 1]
            worst.w.level = worst.tier - 1
            println("wall upkeep: " + f.name + " could not pay " + bill + " - "
                    + worst.s.displayName + " decayed to " + target)
            lines.append(worst.s.displayName + ": no coin for the masons - the walls decay to "
                         + prose(target) + " (upkeep " + bill + " unpaid)")
        }
        else {
            // nothing chargeable and nothing free to decay: the garrisons go unpaid, no charge
            println("wall upkeep: " + f.name + " could not pay " + bill + " - nothing left to decay")
        }
    }
    foreach (l in decayLines)
        lines.append(l)
    return lines
}

::events.on("FactionTurnStart", function(e) {
    local f = null
    local lines = null
    try {
        f = e.faction
        if (f != null)
            lines = processFaction(f)
    }
    catch (err) {
        println("wall upkeep: FAILED - " + err)
    }
    try {
        if (f != null && f.id == ::game.localFactionId())
            turnReport.report("walls", lines)
    }
    catch (err) {
        println("wall upkeep: report FAILED - " + err)
    }
})

println("wall upkeep: ready")
