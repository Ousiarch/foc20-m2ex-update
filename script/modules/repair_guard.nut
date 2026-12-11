// Dangling-repair guard. 2026-12-09, born from the turn-73 crash (ottoman end-of-turn,
// building_construction_item.cpp:540: "Unable to locate building to repair").
//
// The engine fatally asserts when a construction queue holds a REPAIR item whose building no
// longer exists in its settlement: BUILDING_CONSTRUCTION_ITEM::use_construction_points looks the
// target up with building_by_description_index and asserts on null (and on an object mismatch),
// with no recovery path. Repair items are never cleaned up by the engine's own sweeps:
// SETTLEMENT::strip_queues_of_invalid_items only drops items whose construction_conditions_met
// fails, and that function returns true unconditionally for repairs
// (building_construction_item.cpp:512). Every path that removes a building therefore leaves a
// queued repair behind:
//   - capture: the surrender processing damages and destroys buildings (sack ranges,
//     settlement.cpp:3745-3751; the level knock-down loop, 3786-3842) and process_auto_deconstruct
//     (3862) removes enemy buildings - while the queue, repairs included, passes to the capturer;
//   - city/castle conversion destroys the old form's buildings (its own strip never touches
//     repairs for the same reason);
//   - script destroyBuilding / console destroy_buildings.
// The dangling item then crashes the owner's FACTION::strat_end_turn the moment the queue reaches
// it - and "the moment" can be turns later, because items behind a multi-turn build are skipped
// until they reach the processable head of the queue. That is how a conquest from turn ~71 sat
// frozen and detonated at turn 73.
//
// The guard removes exactly those items, nothing else: a queued REPAIR (plus UPGRADE and
// DEMOLITION, the same dangling-pointer class, both pointing at a target building) is dropped
// when its chain no longer exists in the settlement - the same lookup the engine asserts on -
// or when the paid-for target building no longer matches the settlement's building of that chain.
// Repairs of a live, matching building are never touched, whoever owns the settlement.
//
// Sweeps run:
//   - PreFactionTurnStart: that faction's own settlements, every faction, every turn;
//   - every change of hands and conversion (OccupySettlement, GiveSettlement,
//     GeneralCaptureSettlement, CityRebels, GovernorCityRebels, SettlementConverted) plus
//     BuildingDestroyed, SackSettlement, ExterminatePopulation and GameReloaded: a full sweep,
//     because a capture mid-turn precedes the capturer's own end-of-turn processing.
// Removals are logged loudly, naming the settlement and the chain: that is also the post-mortem
// the system.log cannot give, since the engine's assert names neither.

// ---- tuning -------------------------------------------------------------------------------------

const LOG = true                 // one mod-log line per removal / failure

local CT = ::Enum.ConstructionType

local function say(msg) {
    if (LOG)
        println("repair guard: " + msg)
}

// One queue item: is its target building still the settlement's own? Returns one of
//   "ok"        the chain exists and the paid-for target matches its building
//   "dangling"  the chain is gone, the target ref is dead, or another object now holds the chain
local function itemState(s, item) {
    local found = null
    try { found = s.buildingOfChain(item.chainName) } catch (_e) {}
    if (found == null)
        return "dangling"              // the chain is gone: exactly the lookup the engine asserts on
    local b = item.building
    if (b == null || !b.valid)
        return "dangling"              // the target the item was charged for is dead
    if (b.index != found.index || b.generation != found.generation)
        return "dangling"              // a rebuilt object now holds the chain; the item points at the old one
    return "ok"
}

// One settlement's queue. Returns the number of dangling items removed.
local function sweepSettlement(s, why) {
    if (s == null || !s.valid)
        return 0
    local count = 0
    try { count = s.constructionQueueCount } catch (_e) { return 0 }
    local removed = 0
    // Descending: removal compacts the queue behind the removed index.
    for (local i = count - 1; i >= 0; i--) {
        local item = null
        try { item = s.queuedConstruction(i) } catch (_e) {}
        if (item == null)
            continue
        local kind = null
        if (item.constructionType == CT.repair)
            kind = "repair"
        else if (item.constructionType == CT.upgrade)
            kind = "upgrade"
        else if (item.constructionType == CT.demolition)
            kind = "dismantle"
        if (kind == null)
            continue                   // new builds carry no target building reference
        if (itemState(s, item) != "dangling")
            continue
        local what = kind + " of " + item.chainName + " (level " + item.level + ")"
        if (s.removeQueuedConstruction(i))
            say(s.name + ": dropped dangling " + what + " - " + why)
        removed++
    }
    return removed
}

// Every settlement of every faction.
local function sweepAll(why) {
    local removed = 0
    local fc = ::game.factionCount()
    for (local fi = 0; fi < fc; fi++) {
        local f = null
        try { f = ::game.faction(fi) } catch (_e) {}
        if (f == null || !f.valid)
            continue
        for (local si = 0; si < f.settlementCount; si++) {
            local s = null
            try { s = f.settlement(si) } catch (_e) {}
            removed += sweepSettlement(s, why)
        }
    }
    return removed
}

// ---- wiring --------------------------------------------------------------------------------------

::events.on("PreFactionTurnStart", function(e) {
    try {
        if (e == null || e.faction == null || !e.faction.valid)
            return
        local f = e.faction
        for (local si = 0; si < f.settlementCount; si++) {
            local s = null
            try { s = f.settlement(si) } catch (_e) {}
            sweepSettlement(s, "turn start (" + f.name + ")")
        }
    }
    catch (err) {
        println("repair guard: FAILED (PreFactionTurnStart) - " + err)
    }
})

// The full-sweep set: ownership changes, conversions and destructions. The `local name = ev`
// rebind is required - a Squirrel closure sees the shared loop variable otherwise.
foreach (ev in ["OccupySettlement", "GiveSettlement", "GeneralCaptureSettlement", "CityRebels",
                "GovernorCityRebels", "SettlementConverted", "BuildingDestroyed", "SackSettlement",
                "ExterminatePopulation", "GameReloaded"]) {
    local name = ev
    ::events.on(name, function(_e) {
        try {
            sweepAll(name)
        }
        catch (err) {
            println("repair guard: FAILED (" + name + ") - " + err)
        }
    })
}

println("repair guard: ready")
