// Ragusa's protector (2026-12-11): the 1458 question, scripted.
//
// HISTORY. The Republic of Ragusa bought its safety twice over: first from the Hungarian crown
// (the ban of Bosnia's reach, then the King's, then in practice whoever held the Sava line),
// and after the fall of Bosnia to the Ottomans, tribute went to the Porte - the treaty of
// 1458, the annual payment buying free trade and free walls. The city never changed hands;
// only the recipient of the tribute changed.
//
// THE BOND. Ragusa starts as a Hungarian shadow vassal (vassal_wars.nut runtime bond via
// ::vassalShadowAdd), NOT an engine client_of in descr_strat: the engine's one-slot client
// rule would make the 1458 switch impossible to do cleanly (breaking a descr_strat client
// needs a real war declaration, with its ally cascade). The shadow bond gives the same
// behaviour - Ragusa follows Hungary's wars under the vassal_wars refusal rules - and the
// switch to the Porte is then a clean setStance(R.suzerain, ragusa, ottoman), the cyprus_fate
// "the Venetian bride" move. descr_strat keeps ragusa allied_to hungary (that alliance is
// never broken), and ragusa->ottoman standing was raised to 0.8 in descr_strat so the
// vassal_wars refusal rule (likes the enemy >= the partner) keeps Ragusa out of Hungary's
// Ottoman war while the shadow bond holds.
//
// THE TRIGGER. Any Bosnian royal seat in Ottoman hands (Bobovac, Duvno, Jajce, Doboj,
// Srebrenik, Pavlovac): with the King's protection gone from the Balkan interior, the
// Republic reconsiders who it pays.
//
// THE ASK. A player Ragusa is asked (default: accept). A player Ottoman is asked (default:
// accept). AI to AI: the switch happens when the trigger fires. Popups respect the mod-wide
// scripted_events_disabled kill switch; asks wait PATIENCE turns for an answer and then
// take the default (the turcoman_hegemony ask machinery, as cyprus_fate).
//
// THE TRIBUTE. A real engine tribute, not a script transfer: diplomacyWith(ottoman, ragusa)
// .tributePerTurn = TRIBUTE_PER_TURN (what the Porte receives from Ragusa each turn), so it
// shows in the finance screen as tribute. 625/turn = 2500/yr at 4 turns/yr, the 1458 treaty
// figure scaled to the mod's economy. Re-armed on every campaignMapLoaded (the engine cell
// persists in the save, but turnsLeft is capped high and re-armed anyway). Console kill
// switch: set_event_counter ragusa_tribute_active 0 stops the arming (and zeroes the cell).
//
// ON DECLINE. A player Ragusa that refuses the Porte still loses the Hungarian shadow bond
// (the King can no longer protect the city with the Ottomans on the Sava), keeps the
// Hungarian alliance, and pays no one. The question closes either way.
//
// Lives at <mod>/script/modules/ragusa_fate.nut. Auto-loads via tsardoms_main.nut
// (scripting.listModules("modules")).

// ---- tuning ---------------------------------------------------------------------------------------
const PREFIX = "rf_"                    // saved counters: rf_switched, rf_asked_switch, rf_askturn_switch
const POPUPS_OFF = "scripted_events_disabled"
const PATIENCE = 3                      // turns an unanswered ask waits before its default fires

const RAGUSA = "ragusa"
const HUNGARY = "hungary"
const OTTOMAN = "ottoman"

// the Bosnian royal seats; any one in Ottoman hands is the trigger
const BOSNIAN_SEATS = ["Bobovac", "Duvno", "Jajce", "Doboj", "Srebrenik", "Pavlovac"]

const TRIBUTE_PER_TURN = 625            // 2500/yr at 4 turns/yr, the 1458 settlement scaled
const TRIBUTE_COUNTER = "ragusa_tribute_active"   // 0 = the tribute is cut; any other value = it stands

// the asks: the switch has two audiences
local ASKS = [
    { key = "switch_ragusa", name = "RAGUSA_PROTECTOR", def = true },   // asked of a player Ragusa: pay
    { key = "switch_ottoman", name = "RAGUSA_VASSAL", def = true },     // asked of a player Ottoman: take
]

// ---- helpers ---------------------------------------------------------------------------------------
local R = ::Enum.DiplomaticRelation

local function log(line) {
    println("ragusa fate: " + line)
}

local function counter(c, name) {
    local v = 0
    try { v = c.getEventCounter(name) } catch (_e) {
        try { v = ::game.eventCounter(name) } catch (_e2) {}
    }
    return v == null ? 0 : v
}

local function faction(c, name) {
    local f = null
    try { f = c.factionByName(name) } catch (_e) {}
    return (f != null && f.valid) ? f : null
}

local function isHuman(f) {
    return f.isPlayerControlled || f.id == ::game.localFactionId()
}

local function settlementOf(c, name) {
    local s = null
    try { s = c.settlementByName(name) } catch (_e) {}
    return (s != null && s.valid) ? s : null
}

local function ownerName(s) {
    try {
        if (s != null && s.owner != null)
            return s.owner.name
    }
    catch (_e) {}
    return ""
}

local function atWar(c, a, b) {
    if (a == null || b == null) return false
    local war = false
    try { war = c.checkStance(R.war, a, b) } catch (_e) {}
    return war == true
}

local function isClientOf(c, vassal, lord) {
    if (vassal == null || lord == null) return false
    local held = false
    try { held = c.checkStance(R.suzerain, vassal, lord) } catch (_e) {}
    return held == true
}

// a popup: choice = true for asks (the engine sets <name>_accepted / <name>_declined)
local function raise(c, ev) {
    local ids = []
    if (ev.factions != null) {
        foreach (n in ev.factions) {
            local f = faction(c, n)
            if (f != null) ids.append(f.id)
        }
    }
    else {
        ids.append(::game.localFactionId())
    }
    if (ids.len() == 0) {
        c.setEventCounter(ev.name, 1)
        return false
    }
    if (counter(c, POPUPS_OFF) > 0) {
        c.setEventCounter(ev.name, 1)
        return false
    }
    c.raiseEvent(ev.name, ev.title, ev.body, ev.choice, -1, -1, ids)
    return true
}

// the real engine tribute: what the Porte receives from the Republic each turn
local function armTribute(c, on) {
    local ot = faction(c, OTTOMAN)
    local ra = faction(c, RAGUSA)
    if (ot == null || ra == null) return
    local d = null
    try { d = c.diplomacyWith(ot.id, ra.id) } catch (_e) {}
    if (d == null) {
        log("no diplomacy cell for the tribute")
        return
    }
    try {
        d.tributePerTurn = on ? TRIBUTE_PER_TURN : 0
        if (on)
            d.tributeTurnsLeft = 9999
        log(on ? "the tribute armed - the Porte receives " + TRIBUTE_PER_TURN + " per turn from Ragusa"
               : "the tribute zeroed by console counter")
    }
    catch (_e) {
        log("tribute write refused - " + _e)
    }
}

// ---- the asks (the turcoman_hegemony machinery) ----------------------------------------------------

local function askOf(key) {
    foreach (a in ASKS)
        if (a.key == key) return a
    return null
}

local function applySwitch(c, accepted) {
    c.setEventCounter(PREFIX + "switched", 1)        // the question closes either way
    // the Hungarian shadow bond ends with the question: the King cannot reach past the Sava
    ::vassalShadowRemove(RAGUSA, HUNGARY)
    if (!accepted) {
        log("the switch refused - Ragusa pays no one, the Hungarian alliance stands")
        return
    }
    local ra = faction(c, RAGUSA)
    local ot = faction(c, OTTOMAN)
    if (ra == null || ot == null || ra.settlementCount == 0 || ot.settlementCount == 0) return
    if (atWar(c, ra, ot)) {
        log("a war stands between the Republic and the Porte - no switch")
        return
    }
    if (isClientOf(c, ra, ot)) {
        log("Ragusa is already the Porte's")
        armTribute(c, true)
        return
    }
    local ok = false
    try { ok = c.setStance(R.suzerain, ra, ot) } catch (_e) {}
    if (!ok || !isClientOf(c, ra, ot)) {
        log("the suzerain stance refused (the client slot may be taken)")
        return
    }
    armTribute(c, true)
    try { ra.setStandingTowards(ot, 0.5) } catch (_e) {}
    try { ot.setStandingTowards(ra, 0.4) } catch (_e) {}
    raise(c, {
        name = "RAGUSA_SWITCH_MADE",
        title = "A new protector for the Republic",
        body = "With the Bosnian crown fallen to the Ottomans, the Ragusan Republic has concluded its settlement with the Porte: an annual tribute buys the city its walls, its trade and its liberty, as the King's protection once did. Ragusa answers to a new protector and remains what it always was - free, and for sale only on its own terms.",
        choice = false,
        factions = [RAGUSA, HUNGARY, OTTOMAN, "venice"],
    })
    log("the switch made - Ragusa under the Porte, tribute " + TRIBUTE_PER_TURN + "/turn")
}

local function applyAsk(c, key, accepted) {
    if (key == "switch_ragusa" || key == "switch_ottoman")
        applySwitch(c, accepted)
}

local function ask(c, key, title, body, factions, turn) {
    local a = askOf(key)
    if (a == null) { log("ask: unknown key " + key); return }
    c.setEventCounter(PREFIX + "asked_" + key, 1)
    local shown = raise(c, { name = a.name, title = title, body = body, choice = true, factions = factions })
    if (!shown) {
        log("ask " + key + ": popup suppressed, defaulting (" + (a.def ? "accepted" : "declined") + ")")
        applyAsk(c, key, a.def)
        return
    }
    c.setEventCounter(PREFIX + "askturn_" + key, turn)
}

local function resolvePending(c, turn) {
    foreach (a in ASKS) {
        if (counter(c, PREFIX + "asked_" + a.key) == 0) continue
        if (counter(c, PREFIX + "askturn_" + a.key) == 0) continue
        // already answered
        if (counter(c, a.name + "_accepted") > 0 || counter(c, a.name + "_declined") > 0) {
            applyAsk(c, a.key, counter(c, a.name + "_accepted") > 0)
            c.setEventCounter(PREFIX + "askturn_" + a.key, 0)
            continue
        }
        if (turn - counter(c, PREFIX + "askturn_" + a.key) < PATIENCE) continue
        log("ask " + a.key + ": no answer in " + PATIENCE + " turns, defaulting")
        applyAsk(c, a.key, a.def)
        c.setEventCounter(PREFIX + "askturn_" + a.key, 0)
    }
}

// ---- the watch --------------------------------------------------------------------------------------

local function switchWatch(c, turn) {
    if (counter(c, PREFIX + "switched") > 0) return

    local ra = faction(c, RAGUSA)
    local ot = faction(c, OTTOMAN)
    // no Republic, or no Porte at the gates: nothing to ask
    if (ra == null || ra.status != 0 || ra.settlementCount == 0) {
        c.setEventCounter(PREFIX + "switched", 1)
        log("the Republic is gone, the question closed")
        return
    }
    if (ot == null || ot.status != 0 || ot.settlementCount == 0) return

    // the trigger: any Bosnian royal seat in Ottoman hands
    local taken = 0
    foreach (seat in BOSNIAN_SEATS) {
        local s = settlementOf(c, seat)
        if (s != null && ownerName(s) == OTTOMAN)
            taken++
    }
    if (taken == 0) return

    // a war between the two suspends the switch; the watch keeps looking
    if (atWar(c, ra, ot)) return

    // a played Ragusa is asked, never forced
    if (isHuman(ra)) {
        ask(c, "switch_ragusa", "A new protector",
            "The Ottomans hold the Bosnian interior; the Hungarian crown's protection can no longer reach past the Sava. The Porte offers the terms it gives its tributaries: an annual tribute of " +
            (TRIBUTE_PER_TURN * 4) + " florins, and Ragusa keeps its walls, its laws and its trade. The Republic would follow the Sultan's wars as it once followed the King's.\n\nRefuse, and Ragusa keeps its Hungarian alliance - and pays for its freedom alone.",
            [RAGUSA], turn)
        return
    }
    // a played Porte is asked before the tribute flows
    if (isHuman(ot)) {
        ask(c, "switch_ottoman", "The Ragusan settlement",
            "The Ragusan Republic, its Hungarian protection hollowed out by the fall of Bosnia, offers the Porte its tribute: " +
            (TRIBUTE_PER_TURN * 4) + " florins a year for its walls and its trade, as the Adriatic's merchants have always bought their liberty. The Sultan would gain a tributary without a sword drawn.",
            [OTTOMAN], turn)
        return
    }
    // AI to AI: the settlement concludes itself
    applySwitch(c, true)
}

// ---- the wire --------------------------------------------------------------------------------------

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev != null ? ev.faction : null
        if (f == null || !f.valid) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        // the asks are resolved on every faction's turn, the turcoman rule
        resolvePending(c, turn)

        if (f.name == OTTOMAN || f.name == "bosnia" || f.name == RAGUSA)
            switchWatch(c, turn)
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// re-apply on every map load: the runtime shadow bond is not saved (vassal_wars reads it live),
// and the tribute cell is re-armed against drift (idempotent either way)
::events.on("campaignMapLoaded", function() {
    try {
        local c = ::game.campaign()
        if (c == null) return
        if (counter(c, PREFIX + "switched") == 0) {
            ::vassalShadowAdd(RAGUSA, HUNGARY)
        }
        else {
            // TRIBUTE_COUNTER unset (or any non-zero value) = the tribute stands; 0 = cut by console
            local tc = 1
            try { local v = c.getEventCounter(TRIBUTE_COUNTER); if (v != null) tc = v } catch (_e) {}
            if (tc != 0 && isClientOf(c, faction(c, RAGUSA), faction(c, OTTOMAN)))
                armTribute(c, true)
            else if (tc == 0)
                armTribute(c, false)
        }
    }
    catch (err) {
        log("FAILED (campaignMapLoaded) - " + err)
    }
})

::events.on("GameReloaded", function(_e) {
    try {
        local c = ::game.campaign()
        if (c == null) return
        if (counter(c, PREFIX + "switched") == 0)
            ::vassalShadowAdd(RAGUSA, HUNGARY)
    }
    catch (err) {
        log("FAILED (GameReloaded) - " + err)
    }
})

println("ragusa fate: ready (Hungarian shadow bond, the 1458 switch when Bosnia falls, tribute " + TRIBUTE_PER_TURN + "/turn)")
