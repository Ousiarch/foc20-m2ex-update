// Scripted crusades. The engine's own crusade calling is shut off and replaced by a short list of
// historical crusade events, each aimed at a named Christian city that has fallen to a Muslim power.
//
// Why: the native papal AI (PAPAL_FACTION::consider_crusade, papal_faction.cpp) ranks targets with
// CRUSADE::rank_targets (crusade.cpp), which takes EVERY faction that is not orthodox and not an
// unexcommunicated catholic - so hussites, taborites, krstjani, armenians, georgians and
// excommunicated catholics are all fair game. That is the Christian infighting.
//
// How the native paths are closed (engine source, build 2026-12-03):
//   1. Papal AI call    - descr_campaign_db <crusades><crusade_called_start_turn int="9999"/>.
//                          (The old float="20" attribute was never read: the parser asks for "int",
//                          so the engine default of 10 was in force.)
//   2. Player request   - the Pope diplomacy scroll's "Call Crusade" button. It greys out while
//                          crusade.endTurn > 0 and endTurn + 10 > turn (faction_scrolls.cpp
//                          set_buttons), so this module keeps endTurn fresh while no crusade runs.
//                          The same keeps the papal AI's 10-turn cooldown closed: a second lock on 1.
//   3. Anything else    - console request_crusade, turn 0 (endTurn cannot be raised above 0 yet),
//                          a save from before this module: CrusadeCalled for a crusade this module did
//                          not start cancels it on the next frame (stop(3), no rewards).
//
// Jihads are NOT touched (imams and the AI priest controller still call them).
//
// AI joining needs nothing from here: AI_GLOBAL_STRATEGY_DIRECTOR::pr_consider_crusade sends armies
// of every unexcommunicated catholic AI faction that dislikes the target, exactly as for a native
// crusade. The player joins with the normal character button.
//
// State lives in event counters (saved by the engine):
//   crusade_evt_<id>          1 once that event has fired
//   crusade_script_start      turn the running scripted crusade was called, -1 when none
//   crusade_script_last_end   turn the last scripted crusade ended (the gap between events)
//
// Frontier focus and the deep-Constantinople rule (2026-12-09). The first run showed the flaw:
// BOTH scripted crusades (1454 and 1466) went to Constantinople the moment it fell, and the first
// ran 48 turns - a twelve-year dogpile at the most fragile point of the Ottoman rise. Now a
// target qualifies only while it sits on the Christian-Muslim frontier: its region borders a
// Christian-held region by land (islands count as frontier by nature - the sea is their border).
// The single exception is Constantinople, on DEEP_TARGETS: the recovery crusade is called only
// once the city lies deep inside the empire, with no Christian-held region within DEEP_HOPS land
// hops of it. A fresh conquest on the frontier does not get it; a capital the empire has swallowed
// does. Both tests are evaluated live every round, so no new state is kept.

// ---- tuning -------------------------------------------------------------------------------------
const JOIN_WINDOW = 8          // turns to join (the engine's own calls use 10); 4 turns = 1 year
const MIN_GAP_TURNS = 12       // turns between the end of one scripted crusade and the next call
const ENDTURN_REFRESH = 8      // re-stamp crusade.endTurn this many turns after the last stamp (< 10)
const LOG = true

// Owner religions a crusade may be called against. Anything else (every Christian confession,
// judaism, old_faith) is never a target.
local TARGET_RELIGIONS = { islam = true, shia = true, sufi = true, ibadi = true }

// The frontier rules (2026-12-09):
//   - a normal target must border a Christian-held region by land; an island (no land
//     neighbours at all) passes by definition, the sea is its frontier
//   - a DEEP_TARGET inverts the rule: it qualifies only once no Christian-held region lies
//     within DEEP_HOPS land hops - deep inside the empire, not fresh on the frontier
const DEEP_HOPS = 3
local DEEP_TARGETS = ["Constantinople_Region"]

// The events. Checked once per round, on the papal faction's turn, in this order; at most one fires.
//   id       counter suffix, never rename after release (saves key on it)
//   from/to  campaign years, inclusive
//   chance   percent per round once every condition holds
//   targets  regions in priority order; the first one held by a TARGET_RELIGIONS faction is used
//   owners   optional: only these owning factions count
local EVENTS = [
    {   // Callixtus III, Ad summi apostolatus (1455): recover Constantinople
        id = "callixtus", from = 1453, to = 1462, chance = 35,
        targets = ["Constantinople_Region"]
    },
    {   // Pius II: Congress of Mantua (1459), bull Ezechielis (1463), Ancona (1464)
        id = "pius", from = 1459, to = 1468, chance = 25,
        targets = ["Constantinople_Region", "Smederovo_Region", "Jajce_Region", "Bobovac_Region",
                   "Kruje_Region", "Athens_Region", "Mytilene_Region"]
    },
    {   // Sixtus IV's naval league after the loss of Negroponte (1470)
        id = "sixtus", from = 1470, to = 1478, chance = 25,
        targets = ["Negroponte_Region", "Mytilene_Region", "Athens_Region", "Constantinople_Region"]
    },
    {   // Otranto (1480-81): an Ottoman foothold in Italy brings an immediate crusade
        id = "otranto", from = 1460, to = 1530, chance = 60,
        targets = ["Otranto_Region", "Lecce_Region"]
    },
    {   // Rhodes, the Hospitaller bastion
        id = "rhodes", from = 1460, to = 1530, chance = 40,
        targets = ["Rhodes_Region"]
    },
]

// ---- helpers ------------------------------------------------------------------------------------
local math = require("math")
local S = { cancel = false, regionIds = null }

local function say(msg) {
    if (LOG)
        println("crusades: " + msg)
}

local function counter(name, dflt) {
    local v = ::game.eventCounter(name)
    return v == null ? dflt : v
}

local function regionIdByName(name) {
    if (S.regionIds == null) {
        S.regionIds = {}
        local n = ::stratMap.regionCount()
        for (local i = 0; i < n; i++) {
            local r = ::stratMap.region(i)
            if (r != null)
                S.regionIds[r.name] <- i
        }
    }
    return (name in S.regionIds) ? S.regionIds[name] : -1
}

local function isTargetOwner(f, ev) {
    if (f == null || !f.valid || f.name == "slave" || f.settlementCount <= 0)
        return false
    if ("owners" in ev) {
        local listed = false
        foreach (o in ev.owners)
            if (o == f.name)
                listed = true
        if (!listed)
            return false
    }
    return ::game.religionName(f.religionId) in TARGET_RELIGIONS
}

// A Christian-held region: any live faction whose religion is not a target religion. Rebels
// (slave) do not count - Christendom is held by its own crowns, or not at all.
local function isChristianOwner(f) {
    return f != null && f.valid && f.name != "slave" && f.settlementCount > 0
        && !(::game.religionName(f.religionId) in TARGET_RELIGIONS)
}

local function ownerIsChristian(rid) {
    local s = ::stratMap.region(rid)?.settlement
    return s != null && isChristianOwner(s.owner)
}

// The frontier test (2026-12-09): the target region borders Christian-held land. Islands have
// no land neighbours at all - for them the frontier is the sea, and they always pass.
local function onFrontier(rid) {
    local r = ::stratMap.region(rid)
    if (r == null)
        return false
    if (r.neighbourCount == 0)
        return true
    for (local i = 0; i < r.neighbourCount; i++) {
        local nb = r.neighbour(i)
        if (nb != null && ownerIsChristian(nb.regionId))
            return true
    }
    return false
}

// Is any Christian-held region reachable from rid within `hops` land steps? (Breadth-first,
// through every region whatever its owner - the question is distance, not passage.)
local function christianWithin(rid, hops) {
    local seen = {}
    seen[rid] <- true
    local frontier = [rid]
    for (local d = 0; d < hops; d++) {
        local next = []
        foreach (cr in frontier) {
            local r = ::stratMap.region(cr)
            if (r == null)
                continue
            for (local i = 0; i < r.neighbourCount; i++) {
                local nb = r.neighbour(i)
                if (nb == null)
                    continue
                local nid = nb.regionId
                if (nid in seen)
                    continue
                seen[nid] <- true
                if (ownerIsChristian(nid))
                    return true
                next.append(nid)
            }
        }
        frontier = next
    }
    return false
}

local function isDeepTarget(rname) {
    foreach (n in DEEP_TARGETS)
        if (n == rname)
            return true
    return false
}

// The first target of ev that currently qualifies, or null.
local function pickTarget(ev) {
    foreach (rname in ev.targets) {
        local rid = regionIdByName(rname)
        if (rid < 0) {
            say("event '" + ev.id + "': unknown region " + rname)
            continue
        }
        local s = ::stratMap.region(rid).settlement
        if (s == null || !isTargetOwner(s.owner, ev))
            continue
        // 2026-12-09: the frontier rules. Border regions only - and the deep targets
        // (Constantinople) only once the empire has swallowed them.
        if (isDeepTarget(rname)) {
            if (christianWithin(rid, DEEP_HOPS))
                continue
        }
        else if (!onFrontier(rid))
            continue
        return s
    }
    return null
}

local function isOurs(cr) {
    return cr.target != null && counter("crusade_script_start", -1) == cr.startTurn
}

// Keep the native "Call Crusade" button greyed and the papal AI cooldown closed.
local function refreshEndTurn(c, cr) {
    if (cr.target != null)
        return                                   // never touch a running crusade
    local turn = c.turnNumber
    if (turn < 1)
        return                                   // endTurn must stay 0 on turn 0; the cancel net covers it
    if (cr.endTurn == 0 || turn - cr.endTurn >= ENDTURN_REFRESH)
        cr.endTurn = turn
}

local function considerEvents(c, cr) {
    if (cr.target != null)
        return                                   // one crusade at a time (the engine refuses a second)
    local lastEnd = counter("crusade_script_last_end", -1000)
    if (c.turnNumber - lastEnd < MIN_GAP_TURNS)
        return
    local year = c.year
    foreach (ev in EVENTS) {
        if (counter("crusade_evt_" + ev.id, 0) != 0)
            continue
        if (year < ev.from || year > ev.to)
            continue
        local target = pickTarget(ev)
        if (target == null)
            continue
        if (math.rand() % 100 >= ev.chance)
            return                               // the eligible event failed its roll: nothing this round
        ::game.setEventCounter("crusade_script_start", c.turnNumber)   // set BEFORE start: CrusadeCalled fires inside it
        if (!cr.start(target, JOIN_WINDOW, null)) {
            ::game.setEventCounter("crusade_script_start", -1)
            say("event '" + ev.id + "': engine refused start against " + target.name)
            return
        }
        ::game.setEventCounter("crusade_evt_" + ev.id, 1)
        say("event '" + ev.id + "' called against " + target.name + " (" + target.owner.name
            + "), year " + year + ", join window " + JOIN_WINDOW)
        return
    }
}

// ---- triggers -----------------------------------------------------------------------------------

// Once per round, on the papacy's turn. No living papacy, no crusades.
::events.on("FactionTurnStart", function(e) {
    try {
        local c = ::game.campaign()
        local f = e.faction
        local pope = c.papalFaction
        local cr = c.crusade
        if (f == null || pope == null || cr == null || f.id != pope.id)
            return
        //2026-12-07 slot-clear end detection: CrusadeEnds only fires on success; a failed or
        // cancelled crusade clears the slot silently, so record the end here while the counter
        // still claims ours.
        if (cr.target == null && counter("crusade_script_start", -1) >= 0) {
            ::game.setEventCounter("crusade_script_start", -1)
            ::game.setEventCounter("crusade_script_last_end", c.turnNumber)
            say("scripted crusade ended (slot clear), turn " + c.turnNumber)
        }
        considerEvents(c, cr)
        refreshEndTurn(c, cr)
    }
    catch (err) {
        println("crusades: FAILED (FactionTurnStart) - " + err)
    }
})

// Fires for crusades AND jihads, from inside start(). Mark a foreign crusade for cancelling.
::events.on("CrusadeCalled", function(e) {
    try {
        local cr = ::game.campaign().crusade
        if (cr == null || cr.target == null || isOurs(cr))
            return
        if (cr.startTurn != ::game.campaign().turnNumber)
            return                               // a jihad was called; the running crusade is older
        S.cancel = true
        say("native crusade against " + cr.target.name + " will be cancelled")
    }
    catch (err) {
        println("crusades: FAILED (CrusadeCalled) - " + err)
    }
})

// Fires for crusades AND jihads. Only act when the crusade slot is actually empty now.
::events.on("CrusadeEnds", function(e) {
    try {
        local c = ::game.campaign()
        local cr = c.crusade
        if (cr == null || cr.target != null)
            return
        if (counter("crusade_script_start", -1) >= 0) {
            ::game.setEventCounter("crusade_script_start", -1)
            ::game.setEventCounter("crusade_script_last_end", c.turnNumber)
            say("scripted crusade ended, outcome " + cr.outcome)
        }
    }
    catch (err) {
        println("crusades: FAILED (CrusadeEnds) - " + err)
    }
})

// The cancel runs one frame later, so the engine finishes start() (and its message) first.
::events.on("campaignTick", function(...) {
    if (!S.cancel)
        return
    S.cancel = false
    try {
        local cr = ::game.campaign().crusade
        if (cr != null && cr.target != null && !isOurs(cr)) {
            local name = cr.target.name
            cr.stop(3)
            say("cancelled native crusade against " + name)
        }
    }
    catch (err) {
        println("crusades: FAILED (cancel) - " + err)
    }
})

println("crusades: ready (" + EVENTS.len() + " events, frontier focus, deep Constantinople)")
