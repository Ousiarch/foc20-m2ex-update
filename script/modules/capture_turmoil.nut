// Capture turmoil - war leaves a mark.
//
// Every time a settlement is TAKEN by force - GeneralCaptureSettlement, the moment a general
// walks in, whatever the aftermath choice turns out to be - the place takes CAPTURE_MIN..
// CAPTURE_MAX extra pips of turmoil on top of whatever it already carries. Turmoil is the
// engine's own unrest counter (Settlement.turmoil, the add_settlement_turmoil pip: one pip of
// public-order unrest per turn, ticking down by itself each round). The counter is NOT reset
// when a settlement changes hands (verified: SETTLEMENT_MECHANICS::owner_set only swaps the
// faction pointer), so a bitterly fought-over border town stacks pips with every capture and
// stays restless long after either banner goes up.
//
// Scope: military capture only. Diplomatic hand-overs (GiveSettlement) and revolts
// (CityRebels) do not count - the town is not taken by force. Of the script systems that move
// settlements around, only transplant adds its own turmoil (5 turns source, 3 destination);
// the fate modules and the commandery grant hand towns over with no added unrest (2026-12-15
// audit). The engine's own aftermath bonuses are untouched: sacking still adds its
// built-in up-to-6-turn unrest on top of this, extermination its fear turns.
//
// Lives at <mod>/script/modules/capture_turmoil.nut; the base main.nut requires every module
// under script/modules, so dropping the file in is the whole install. Live on script_reload.

// ---- tuning -------------------------------------------------------------------------------------

const CAPTURE_MIN = 2         // pips added on capture, low roll
const CAPTURE_MAX = 3         // ... high roll (inclusive)
const LOG = true              // one mod-log line per capture

local math = require("math")  // math.rand(): the campaign-seeded saved stream (bare rand() is not a variable here)

::events.on("GeneralCaptureSettlement", function(e) {
    try {
        local s = e.settlement
        if (s == null || !s.valid)
            s = e.targetSettlement
        if (s == null || !s.valid) {
            println("capture turmoil: no settlement on the capture event - nothing done")
            return
        }
        local add = CAPTURE_MIN + (math.rand() % (CAPTURE_MAX - CAPTURE_MIN + 1))
        s.turmoil = s.turmoil + add
        if (LOG)
            println("capture turmoil: " + s.name + " taken by "
                    + (e.faction != null && e.faction.valid ? e.faction.name : "?")
                    + ", +" + add + " turmoil (now " + s.turmoil + ")")
    }
    catch (err) {
        println("capture turmoil: FAILED - " + err)
    }
})

println("capture turmoil: ready")
