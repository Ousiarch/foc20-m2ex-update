// Time-boxed truces between named pairs. 2026-12-08, born as the Brankovic guard.
//
// 2026-12-12 RETIRED (Paul): the vassal and client system supersedes this watchdog - the module
// stays loaded (compiled, dormant) but enforces nothing; ENABLED below is the switch. The
// scripted tributes are NOT part of this module and are untouched: the Brankovic tribute is a
// real engine tribute cell (campaign_tributes.nut, diplomacyWith(payee, payer).tributePerTurn),
// self-suspending while payer and payee are at war and re-arming on peace, so the flow no longer
// needs an alliance held by force. descr_campaign_ai_db.xml still gates the AI Ottoman's desire
// (invade_none on Serbia until turn 11) - that is data, not this script.
//
// The pairs in TRUCES are held at their historic arrangement for the window's years, inclusive:
// the campaign script's tribute system (OTTOMAN_TRIBUTE) already binds the vassal when a human
// plays it, and descr_campaign_ai_db.xml gates the AI Ottoman's *desire* (invade_none on Serbia
// until turn 11); this module is the AI-vs-AI watchdog that restores the stance when something
// the db cannot reach drags the pair apart - the engine's protectorate cascade, alliance pulls,
// or a scripted stance change. It never touches a pair with a human on either side, so the
// human-Serbia tribute refusal path (console_command diplomatic_stance ... war) is never fought.
//
// Enforcement runs at the start of each member's turn: a war opened mid-turn costs at most the
// offender's own turn before the stance is restored. War casualties in that window are possible;
// they are the reason this restores ALLIANCE rather than peace - the vassal's obligations
// (tribute monitors read DiplomaticStanceFromFaction ottoman = Allied) resume intact.
//
// Engine notes (accessors/Campaign.cpp, dipStanceSet):
//   setStance(alliance, a, b) -> factions_allied(a, b), the same transition the tribute script
//   drives through the console; an already-satisfied request is a success, not an assert, and a
//   forever-war pair is declined (logged) - the truce then stops trying.
//   checkStance reads DS_ALLIED exactly; DS_SUSPICIOUS/DS_HOSTILE read false, so a pair that has
//   merely drifted from its alliance is pulled back too.

// ---- tuning -------------------------------------------------------------------------------------
const LOG = true                 // one mod-log line per restore / refusal
const ENABLED = false            // 2026-12-12 Paul: retired - the vassal/client system supersedes it

// Stance the pair is held at while the campaign year is inside [from, to], inclusive.
//   pair  the two internal faction names, either order
//   from  first campaign year held (inclusive)
//   to    last campaign year held (inclusive); the year after is the historic release
//   why   the log line's reason
local TRUCES = [
    // The Brankovic vassalage, 1448-1453: Murad II keeps his loyal vassal who blocked Hunyadi's
    // road to Kosovo; released in 1454, the year Mehmed II marches - the "serbia" campaign of
    // invasions.nut (from = 1454, targets Smederovo and Novo Brdo, the mining belt).
    { pair = ["ottoman", "serbia"], from = 1448, to = 1453, why = "Brankovic vassalage" },
]

// ---- engine shorthands --------------------------------------------------------------------------
local R = ::Enum.DiplomaticRelation

local function say(msg) {
    if (LOG)
        println("truce: " + msg)
}

local function isAlive(f) {
    return f != null && f.valid && f.name != "slave" && f.settlementCount > 0
}

local function isHuman(f) {
    return f.isPlayerControlled || f.id == ::game.localFactionId()
}

// Pairs whose forever war (or death) removes them from enforcement for good, by pair key.
local givenUp = {}

local function pairKey(a, b) {
    return a < b ? (a + "|" + b) : (b + "|" + a)
}

// Restore the truce for every entry that includes `f`. Returns the number of restores.
local function enforce(c, f, live) {
    local n = 0
    foreach (t in TRUCES) {
        if (t.pair[0] != f.name && t.pair[1] != f.name)
            continue
        local other = live[t.pair[0] == f.name ? t.pair[1] : t.pair[0]]
        if (other == null)
            continue
        local key = pairKey(t.pair[0], t.pair[1])
        if (key in givenUp)
            continue
        if (isHuman(f) || isHuman(other))
            continue
        if (c.checkStance(R.alliance, f, other))
            continue
        if (c.isForeverWar(f, other)) {
            givenUp[key] <- true
            say(f.name + " - " + other.name + " (" + t.why + "): forever war, standing down")
            continue
        }
        // The window is read from the calendar, not from a counter: releasing in the campaign's
        // own year units keeps this line readable next to the invasions.nut campaign tables.
        local year = c.year
        if (year < t.from || year > t.to)
            continue
        c.setStance(R.alliance, f, other)
        local ok = c.checkStance(R.alliance, f, other)
        if (!ok) {
            givenUp[key] <- true
            say(f.name + " - " + other.name + " (" + t.why + "): REFUSED by the engine, standing down")
        } else {
            say(f.name + " - " + other.name + " (" + t.why + ") restored alliance, year " + year)
            n++
        }
    }
    return n
}

// Live factions by internal name, rebuilt each pass (cheap, survives factions dying).
local function liveFactions() {
    local out = {}
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (isAlive(f))
            out[f.name] <- f
    }
    return out
}

::events.on("FactionTurnStart", function(e) {
    if (!ENABLED)
        return
    try {
        local f = e.faction
        if (f == null || !f.valid)
            return
        local c = ::game.campaign()
        if (c == null)
            return
        enforce(c, f, liveFactions())
    }
    catch (err) {
        println("truce: FAILED - " + err)
    }
})

println("truce: " + (ENABLED ? "ready, " + TRUCES.len() + " truces" : "retired (2026-12-12, the vassal/client system supersedes it) - loaded dormant"))
