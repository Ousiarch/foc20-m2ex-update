// Campaign-start tributes (2026-12-11): the vassals pay from the first turn.
//
// THE DESIGN (Paul): instead of purse increments or add_money script writes, the tributary
// countries are REAL engine tributaries from the pre-turn start. The engine's tribute cell
// is written directly at campaignMapLoaded - diplomacyWith(payee, payer).tributePerTurn - so
// the money moves as the engine's own tribute machinery, shows on the finance screen, and
// fires ET_GIVE_MONEY like a negotiated settlement. The script only arms the cells and guards
// them (item 46: cell[first][second] = what FIRST receives from SECOND per turn).
//
// THE PAYERS (Paul's pick, the solid four minus Cyprus, which lives in mamluk_tribute.nut):
// - Wallachia -> the Porte: the Danesti voivodes bought their thrones from the sultan;
//   Vladislav II holds his as an Ottoman client and pays for it (2000/yr = 500/turn).
// - Serbia -> the Porte: the Brankovic vassalage, tribute as the fiction's proof
//   (1000/yr = 250/turn; the 1448-53 truce holds, the tribute flows, as it should).
// - Athens -> the Porte: the Acciaiuoli protectorate under duress (500/yr = 125/turn);
//   completes "the Duke pays the Porte to keep his duchy" from the descr_strat comments.
//
// GUARDS. A tribute suspends while payer and payee are at war (the cell is zeroed, no money
// moves) and re-arms itself on the next peace - synced every payer turn, so a mid-session
// peace restores the flow without a reload. Console kill switches: set_event_counter
// <name>_tribute_active 0 cuts it (any other value or unset restores it). A dead payer or
// payee ends the arrangement silently. No war-on-miss machinery: the engine pays what it
// can collect, and there is no miss signal to read (Paul's call, item 48).
//
// Lives at <mod>/script/modules/campaign_tributes.nut. Auto-loads via tsardoms_main.nut.

// ---- the tribute table --------------------------------------------------------------------------------
const TRIBUTE_TURNS = 9999    // effectively permanent, re-armed on every load anyway

local TRIBUTES = [
    { payer = "wallachia",  payee = "ottoman", perTurn = 500, active = "wallachia_tribute_active" },
    { payer = "serbia",     payee = "ottoman", perTurn = 250, active = "serbia_tribute_active" },
    { payer = "acciaiuoli", payee = "ottoman", perTurn = 125, active = "athens_tribute_active" },
]

// ---- helpers ------------------------------------------------------------------------------------------
local R = ::Enum.DiplomaticRelation

local function log(line) {
    println("campaign tributes: " + line)
}

local function faction(c, name) {
    local f = null
    try { f = c.factionByName(name) } catch (_e) {}
    return (f != null && f.valid) ? f : null
}

// unset means armed (the mamluk_tribute convention)
local function isActive(c, counterName) {
    local v = 1
    try { local raw = c.getEventCounter(counterName); if (raw != null) v = raw } catch (_e) {}
    return v != 0
}

local function atWar(c, a, b) {
    if (a == null || b == null) return false
    local war = false
    try { war = c.checkStance(R.war, a, b) } catch (_e) {}
    return war == true
}

// write the cell: what the payee receives from the payer each turn
local function setCell(c, payee, payer, perTurn) {
    if (payee == null || payer == null) return false
    local d = null
    try { d = c.diplomacyWith(payee.id, payer.id) } catch (_e) {}
    if (d == null) return false
    try {
        d.tributePerTurn = perTurn
        if (perTurn > 0)
            d.tributeTurnsLeft = TRIBUTE_TURNS
        return true
    }
    catch (_e) {
        log("tribute write refused (" + payer.name + " -> " + payee.name + ") - " + _e)
        return false
    }
}

// ---- the sync -----------------------------------------------------------------------------------------
// Resolves one tribute to its current state and writes the cell. Returns a state string for
// the load-time log; turn-time callers ignore it (the write is idempotent, the log stays quiet).
local function sync(c, t) {
    local payer = faction(c, t.payer)
    local payee = faction(c, t.payee)
    if (payer == null || payee == null || payer.settlementCount == 0 || payee.settlementCount == 0)
        return "ended"                                   // no payer, or no lord to pay
    if (!isActive(c, t.active)) {
        setCell(c, payee, payer, 0)
        return "cut"
    }
    if (atWar(c, payer, payee)) {
        setCell(c, payee, payer, 0)
        return "war"                                     // wars pause the tribute
    }
    setCell(c, payee, payer, t.perTurn)
    return "armed"
}

local function syncAll(c, announce) {
    foreach (t in TRIBUTES) {
        local state = sync(c, t)
        if (announce)
            log(t.payer + " -> " + t.payee + ": " + state +
                (state == "armed" ? " - the lord receives " + t.perTurn + "/turn" : ""))
    }
}

// ---- the wire -----------------------------------------------------------------------------------------

::events.on("campaignMapLoaded", function() {
    try {
        local c = ::game.campaign()
        if (c == null) return
        syncAll(c, true)
    }
    catch (err) {
        log("FAILED (campaignMapLoaded) - " + err)
    }
})

::events.on("GameReloaded", function(_e) {
    try {
        local c = ::game.campaign()
        if (c == null) return
        syncAll(c, false)
    }
    catch (err) {
        log("FAILED (GameReloaded) - " + err)
    }
})

// per-turn sync on the payer's own turn: a peace signed mid-session restores the flow at once
::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev != null ? ev.faction : null
        if (f == null || !f.valid) return
        foreach (t in TRIBUTES) {
            if (f.name != t.payer)
                continue
            local c = ::game.campaign()
            if (c == null) return
            sync(c, t)
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

println("campaign tributes: ready (" + TRIBUTES.len() + " real engine tributes armed at map load)")
