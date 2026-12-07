// Winter flag for EDB.
//
// EDB has no season condition, so this module mirrors the campaign season into the global event
// counter "season_winter" (1 in winter, 0 otherwise). Buildings test it with
//     requires event_counter season_winter 1
// Used by: hinterland_farms (farm_income_bonus bonus -75 in winter).
//
// 2026-12-05: campaign().season is misreported by the engine. With start_date "1448 summer" and
// timescale 0.25 (4 turns per year: turn 0 = summer, 1 = autumn, 2 = winter, 3 = spring) the true
// season cycle is [2, 3, 0, 1], but the engine returns 0 ("winter") on 3 of every 4 rounds (rounds
// where turnNumber % 4 != 3). Evidence from the 2026-12-05 run, two independent paths:
//   - desertion.nut reads campaign().season == 0 directly (NOT this counter) and its "lost to the
//     winter" attrition fired in rounds 4, 5, 6, 9, 25, 33, 41 and 49 - every one of them a
//     turnNumber % 4 != 3 round;
//   - the hinterland_farms winter malus followed the same 3-of-4 pattern in the economy export
//     (full farming only on rounds 3, 7, 11, ...).
// So the EDB event_counter condition and this module's counter were working correctly all along;
// the engine's season value itself is wrong. Until that is fixed in the engine (probably in how the
// season is derived from the advancing date / timescale), this module derives the true season from
// the turn number instead: winter = turnNumber % 4 == WINTER_TURN.
//
// Modules that read campaign().season directly still see the engine's broken value: desertion.nut
// (winter attrition, WINTER_FACTOR, mountain-winter hazard), border_raids.nut (the autumn roll,
// season == 3 - explains why raids never fired), rural_decay.nut (the spring pass), client_ruler.nut
// (spring seeding). They need the same treatment or an engine fix.
//
// The counter is synced before every faction's turn, so it always matches the season of the round
// being played, including the end-of-round income calculation that follows the last faction.
// Event counters are saved with the campaign; the sync on load and on GameReloaded also corrects a
// save made by an older version of this module.
//
// Lives at <mod>/script/modules/winter_season.nut.

const COUNTER = "season_winter"
const WINTER_TURN = 2   // turn % 4 == 2 is winter: turn 0 = summer 1448 (start_date), timescale 0.25

// True winter per the campaign calendar, NOT campaign().season (engine bug, see header).
local function isWinter(c) {
    try {
        return (c.turnNumber % 4) == WINTER_TURN
    }
    catch (err) {
        println("winter season: FAILED - " + err)
        return false
    }
}

local function sync() {
    try {
        local c = ::game.campaign()
        local want = isWinter(c) ? 1 : 0
        local have = c.getEventCounter(COUNTER)
        if (have == null || have != want)
            c.setEventCounter(COUNTER, want)
    }
    catch (err) {
        println("winter season: FAILED - " + err)
    }
}

::events.on("PreFactionTurnStart", function(_e) { sync() })
::events.on("GameReloaded", function(_e) { sync() })

// Console handles: EX.winter.report() prints both the engine's season and this module's
// turn-derived one, so the engine bug is visible at a glance in the console.
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.winter <- {
    isWinter = function() {
        local c = ::game.campaign()
        return (c != null) ? ((c.turnNumber % 4) == WINTER_TURN) : false
    },
    engineSeason = function() {
        local c = ::game.campaign()
        return (c != null) ? c.season : null
    },
    report = function() {
        local c = ::game.campaign()
        if (c == null) {
            println("winter season: no campaign")
            return
        }
        println("winter season: turn " + c.turnNumber
                 + " -> turn-derived winter: " + ((c.turnNumber % 4) == WINTER_TURN)
                 + ", engine season: " + c.season
                 + " (expected [2, 3, 0, 1] cycling: 0 = summer 1448 start)")
    }
}

sync()
println("winter season: ready (winter = turn % 4 == " + WINTER_TURN + ", engine season value bypassed)")
