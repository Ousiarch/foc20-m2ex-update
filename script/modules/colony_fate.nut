// Colony fate - a merchant republic's colony does not survive a change of banner.
//
// The colony chains (venetian/genoese/ragusan outpost -> colony) are the merchant republics'
// exclusive instrument: the EDB gates every level to its patron alone (2026-12-15 gate fix,
// the dead "or event_counter dummy 1" disjunct removed - stradiot or-precedence bug class).
// Two leaks the gate cannot close by itself:
//
//   1. REPAIR. A repair of a damaged building bypasses the construct gates entirely - that is
//      how Cyprus repaired the wrecked genoese colony in Famagusta while the build option sat
//      behind "factions { genoa, }". As long as a colony STANDS in a foreign-held town, the
//      conqueror can keep patching it.
//   2. PRE-PLACED STARTS. Genoa starts with colonies in Galata, Caffa, Cembalo and Famagusta;
//      whoever takes those towns inherits a standing colony chain.
//
// So the colony is removed at the source: the moment a settlement carrying a colony passes
// OUT of the patron's hands - capture, occupation, diplomatic hand-over, revolt - the colony
// building is destroyed. In its place, if the town does not already hold one, the patron's
// FONDACO appears (level 1 of the patron's guild fondaco chain): the colonial administration
// is gone, but the warehouses, the wharf and the resident merchants stay. That is the fate
// Paul picked over a plain autodestruct ("turned via script into genoese fondaco sounds like
// the better option").
//
// Details:
//   - The patron keeps its own colony (owner == patron -> untouched, whatever the event).
//   - Rebels and unowned towns convert too: a rebel-held colonial outpost is the same fiction
//     gone wrong, and the check must not depend on which banner sits on the town.
//   - START STATES are never touched: the module fires on hand-over events only, so the
//     archipelago's venetian outposts (Nasso, Andros) stay as designed until someone takes them.
//   - The granted fondaco occupies the town's fondaco guild seat, so guild_system will not
//     offer a second one (its seat check counts built buildings); the direct createBuilding
//     mirrors guild_system's own grant idiom.
//   - A repair queued against the destroyed colony is a dangling item the engine would assert
//     on; repair_guard sweeps on these very same anchors (and again at the capturer's next
//     PreFactionTurnStart), so the queue is cleaned before the crash window.
//
// Lives at <mod>/script/modules/colony_fate.nut; the base main.nut requires every module under
// script/modules, so dropping the file in is the whole install. Live on script_reload.

// ---- tuning -------------------------------------------------------------------------------------

const LOG = true   // one mod-log line per conversion

// The three colonies: chain in the EDB, patron faction, and the fondaco level + chain the
// colony turns into.
local COLONIES = [
    { chain = "venetian_colony", patron = "venice", fondaco = "venetian_fondaco", fondacoChain = "guild_venetian_fondaco" },
    { chain = "genoese_colony",  patron = "genoa",  fondaco = "genoese_fondaco",  fondacoChain = "guild_genoese_fondaco" },
    { chain = "ragusan_colony",  patron = "ragusa", fondaco = "ragusan_fondaco",  fondacoChain = "guild_ragusan_fondaco" },
]

// ---- core ---------------------------------------------------------------------------------------

local function convert(s) {
    if (s == null || !s.valid)
        return
    foreach (c in COLONIES) {
        local b = null
        try { b = s.buildingOfChain(c.chain) } catch (_e) { b = null }
        if (b == null || !b.valid)
            continue
        // the patron keeps its own colony, whatever event fired
        local owner = "?"
        try { owner = s.owner != null ? s.owner.name : "unowned" } catch (_e) {}
        if (owner == c.patron)
            continue
        if (!s.destroyBuilding(c.chain, false)) {
            if (LOG)
                println("colony fate: " + s.name + " - destroyBuilding(" + c.chain + ") REFUSED under " + owner)
            continue
        }
        local fb = null
        try { fb = s.buildingOfChain(c.fondacoChain) } catch (_e) { fb = null }
        if (fb != null) {
            if (LOG)
                println("colony fate: " + s.name + " - " + c.chain + " destroyed under " + owner
                        + "; " + c.fondacoChain + " already present, no new fondaco")
            continue
        }
        local nb = null
        try { nb = s.createBuilding(c.fondaco) } catch (err) {
            println("colony fate: " + s.name + " - createBuilding(" + c.fondaco + ") THREW - " + err)
            continue
        }
        if (LOG)
            println("colony fate: " + s.name + " - " + c.chain + " -> " + c.fondaco + " under " + owner
                    + (nb != null ? "" : " (createBuilding refused - colony destroyed, no fondaco)"))
    }
}

// resolve the settlement off a hand-over event's payload; full-scan fallback if the event
// carries none of the three shapes
local function payload(e) {
    if (e.settlement != null && e.settlement.valid)
        return e.settlement
    if (e.targetSettlement != null && e.targetSettlement.valid)
        return e.targetSettlement
    if (e.regionId != null) {
        local r = ::stratMap.region(e.regionId)
        if (r != null)
            return r.settlementAt(0)
    }
    return null
}

local function fullScan(why) {
    local fc = ::game.factionCount()
    for (local fi = 0; fi < fc; fi++) {
        local f = null
        try { f = ::game.faction(fi) } catch (_e) {}
        if (f == null || !f.valid)
            continue
        for (local si = 0; si < f.settlementCount; si++) {
            local s = null
            try { s = f.settlement(si) } catch (_e) {}
            if (s != null && s.valid)
                convert(s)
        }
    }
}

// ---- anchors ------------------------------------------------------------------------------------

foreach (ev in ["OccupySettlement", "GiveSettlement", "GeneralCaptureSettlement", "CityRebels",
                "GovernorCityRebels"]) {
    local name = ev
    ::events.on(name, function(e) {
        try {
            local s = payload(e)
            if (s == null) {
                fullScan(name + " (no payload)")
                return
            }
            convert(s)
        }
        catch (err) {
            println("colony fate: FAILED (" + name + ") - " + err)
        }
    })
}

println("colony fate: ready")
