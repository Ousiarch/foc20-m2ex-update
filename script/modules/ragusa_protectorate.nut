// Ragusa under the Porte's shield (added 9 Dec 2026).
//
// When Venice attacks the republic, Ragusa turns to the Ottoman side for protection. The grant
// is the engine's own make-protectorate transition (setStance(suzerain, ragusa, ottoman) - the
// same path the Frankopan vassalage in hungarian_civil_war.nut uses), so it carries the real
// mechanics: the Porte's war cascade drags the vassal into its wars, vassal_wars.nut makes the
// suzerain defend it, the pair shares fog, and the tribute flows. Historically Ragusa began
// paying tribute to the Ottomans in 1458 and kept its liberty for four centuries by staying
// useful to both sides; the Porte's guarantee was the republic's answer to Venetian appetite.
//
// Trigger:
//   - FactionWarDeclared venice -> ragusa: the immediate grant, the moment the attack comes
//   - a once-per-round catch-up at ragusa's own turn start: a war that began while the module
//     was not loaded (script_reload, a save from before it existed) is caught there
//
// Guards: ragusa AI-controlled and alive (a human Ragusa keeps its own council, as vassal_wars
// refuses to force human factions), the Porte alive and not itself at war with Ragusa, no
// protectorate held already (the engine holds one slot per faction), and the mod-wide
// scripted_events_disabled kill switch - the grant waits and retries while it is on.
//
// One grant per campaign: the done counter is only set once the engine confirms the stance,
// so a refused grant (busy war, dead Porte) keeps its chance on later rounds.
//
// Lives at <mod>/script/modules/ragusa_protectorate.nut.

const RG_DONE = "rg_protectorate_done"      // saved with the campaign
const POPUPS_OFF = "scripted_events_disabled"

// 2026-12-12 Paul's ruling on who else hears the news: "keep it regional - a Venice, Bosnia or
// Hungary player cares, burgundy/hafsids/tatars do not." The named audience below stays as it
// was; a LOCAL faction outside it is added only when it is one of these Adriatic/Balkan powers.
const ADRIATIC_SPHERE = [
    "croatia", "frankopans", "bosnia", "sava", "serbia", "albania",     // the Balkans
    "wallachia", "moldova", "epirus", "byzantium",                     // the hinterland
    "genoa", "milan", "florence", "siena", "ferrara", "papal_states",  // the Italian sea powers
    "trinacria", "austria"                                             // the Gulf's southern and northern rims
]

local function log(msg) {
    println("ragusa: " + msg)
}

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

local function isAlive(f) {
    return f != null && f.valid && f.status == 0 && f.settlementCount > 0
}

local function isHuman(f, c) {
    if (f == null || !f.valid)
        return true
    try {
        if (f.isPlayerControlled)
            return true
    }
    catch (_e) {}
    return f.id == ::game.localFactionId()
}

// the grant itself; returns true only when the engine confirms the protectorate
local function grant(c) {
    local ragusa = c.factionByName("ragusa")
    local otto = c.factionByName("ottoman")
    if (!isAlive(ragusa) || !isAlive(otto)) {
        log("grant held - ragusa or the Porte is gone")
        return false
    }
    if (isHuman(ragusa, c)) {
        log("grant held - ragusa is the player's")
        c.setEventCounter(RG_DONE, 1)        // do not nag a human republic every round
        return false
    }
    if (counter(c, POPUPS_OFF) > 0)
        return false

    local R = ::Enum.DiplomaticRelation
    try {
        if (c.checkStance(R.suzerain, ragusa, otto)) {
            c.setEventCounter(RG_DONE, 1)    // already held (descr_strat, diplomacy, an older save)
            return true
        }
        if (c.checkStance(R.war, ragusa, otto)) {
            log("grant held - the Porte is at war with Ragusa")
            return false
        }
        if (!c.setStance(R.suzerain, ragusa, otto)) {
            log("setStance refused (turn " + c.turnNumber + ") - retrying next round")
            return false
        }
        if (!c.checkStance(R.suzerain, ragusa, otto)) {
            log("setStance reported success but the stance did not hold (turn " + c.turnNumber + ")")
            return false
        }
    }
    catch (err) {
        log("FAILED (grant) - " + err)
        return false
    }

    c.setEventCounter(RG_DONE, 1)
    log("the republic swears to the Porte (turn " + c.turnNumber + ")")

    // the popup, to the three parties and the crowned heads that watch the Adriatic
    local names = ["ragusa", "ottoman", "venice", "hungary"]
    local ids = []
    foreach (n in names) {
        local f = c.factionByName(n)
        if (f != null && f.valid)
            ids.append(f.id)
    }
    local lf = ::game.localFactionId()
    local seen = false
    foreach (i in ids)
        if (i == lf)
            seen = true
    if (!seen && lf >= 0) {
        // 2026-12-12 regional ruling (see ADRIATIC_SPHERE): only a local power of the Adriatic
        // and its Balkan hinterland hears the swearing; a distant player does not.
        local me = null
        try { me = c.factionById(lf) } catch (_e) {}
        if (me != null && me.valid)
            foreach (n in ADRIATIC_SPHERE)
                if (n == me.name) {
                    ids.append(lf)
                    break
                }
    }
    if (ids.len() > 0)
        c.raiseEvent("RAGUSA_SWEARS_PORTE", "Ragusa under the Porte's Shield",
            "With Venetian galleys in the Adriatic and the republic's walls within their reach, "
            "the Ragusan councils have sent their tribute east and sworn themselves clients of "
            "the Sultan. The Ottoman ahdname names Ragusa under the Porte's protection: her "
            "ships pass, her liberty stands, and Venice's quarrel is now the Sultan's.",
            false, -1, -1, ids)
    return true
}

// the immediate grant, at the declaration
::events.on("FactionWarDeclared", function(e) {
    try {
        local f = (e != null && e?.faction != null) ? e.faction : null
        local t = (e != null && e?.targetFaction != null) ? e.targetFaction : null
        if (f == null || !f.valid || t == null || !t.valid)
            return
        if (f.name != "venice" || t.name != "ragusa")
            return
        local c = ::game.campaign()
        if (c == null)
            return
        if (counter(c, RG_DONE) > 0)
            return
        grant(c)
    }
    catch (err) {
        log("FAILED (FactionWarDeclared) - " + err)
    }
})

// the catch-up sweep, once per round at Ragusa's own turn start
::events.on("FactionTurnStart", function(e) {
    try {
        local f = (e != null && e?.faction != null) ? e.faction : null
        if (f == null || !f.valid || f.name != "ragusa")
            return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0)
            return
        if (counter(c, RG_DONE) > 0)
            return
        local ragusa = c.factionByName("ragusa")
        if (!isAlive(ragusa))
            return
        local venice = c.factionByName("venice")
        local R = ::Enum.DiplomaticRelation
        local atWar = false
        try { atWar = c.checkStance(R.war, ragusa, venice) } catch (_e) {}
        if (!atWar)
            return
        grant(c)
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// Console handle: EX.ragusa.report() prints the state at a glance.
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.ragusa <- {
    report = function() {
        local c = ::game.campaign()
        if (c == null) {
            println("ragusa: no campaign open")
            return
        }
        local ragusa = c.factionByName("ragusa")
        local otto = c.factionByName("ottoman")
        local venice = c.factionByName("venice")
        local R = ::Enum.DiplomaticRelation
        local held = false
        local atWar = false
        try { held = c.checkStance(R.suzerain, ragusa, otto) } catch (_e) {}
        try { atWar = c.checkStance(R.war, ragusa, venice) } catch (_e) {}
        println("  ragusa: done counter " + counter(c, RG_DONE)
            + ", at war with venice " + (atWar ? "yes" : "no")
            + ", protectorate of the Porte " + (held ? "yes" : "no")
            + " (turn " + c.turnNumber + ")")
    },
}
