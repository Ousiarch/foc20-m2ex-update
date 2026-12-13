// The Lusignan tribute (2026-12-08): Cyprus pays Cairo for its crown.
//
// After the Mamluk invasion of 1426 the Kingdom of Cyprus was a tributary of the Sultan: the
// annual tribute the price of the throne, paid continuously 1426-1517. 2026-12-11: descr_strat
// has cyprus client_of mamluks (the real engine client status, standings 0.6 / 0.5), and the
// money is now a REAL ENGINE TRIBUTE, not a script transfer: the tribute cell is written
// directly, diplomacyWith(mamluks, cyprus).tributePerTurn = 375 (what the Sultan receives
// from the king each turn; 1500/yr at 4 turns/yr), armed at campaignMapLoaded so it is live
// from the pre-turn start, exactly like a negotiated settlement - the finance screen shows
// it, the engine pays it, ET_GIVE_MONEY fires (item 46's verified convention).
//
// PAYMENT (2026-12-11 conversion, Paul's call). The engine moves the money itself; the old
// spring-instalment treasury writes and the war-on-default machinery are GONE - a real
// tribute has no miss signal to read. The engine collects what the treasury can cover. The
// tribute suspends while the two are at war (the cell is zeroed, no money moves) and re-arms
// on the next Cyprus turn after a peace. No count ticks, no automatic war over a default.
//
// REPUDIATION (kept per Paul's call). The tribute is Cyprus's to cut: set the event counter
// cyprus_tribute_active to 0 (console: set_event_counter cyprus_tribute_active 0) and the next
// Cyprus turn start is the repudiation - Cairo declares war at once (setStance(war): the full
// engine declaration - message, ally cascade), unless the Mamluks are player-held (the
// declaration is then logged and left to the player). Liberation is bought with a war, as it
// should be. Set the counter back to 1 after a peace to resume the tribute, a new settlement.
//
// Lives at <mod>/script/modules/mamluk_tribute.nut.

// ---- tuning -----------------------------------------------------------------------------------------
const PAYER = "cyprus"
const PAYEE = "mamluks"
const TRIBUTE_PER_TURN = 375             // 1500/yr at 4 turns/yr, the 1426 settlement
const TRIBUTE_TURNS = 9999               // effectively permanent, re-armed on every load anyway
const ACTIVE_COUNTER = "cyprus_tribute_active"   // 0 = repudiated; any other value = the tribute stands
const AT_WAR = 600                       // diplomacy state for war (cell-based stance read)
const LOG = true

// ---- helpers -----------------------------------------------------------------------------------------
local function say(line) {
    if (LOG)
        println("mamluk tribute: " + line)
}

local function counter(name, dflt) {
    local v = ::game.eventCounter(name)
    return v == null ? dflt : v
}

local function byName(name) {
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (f != null && f.name == name)
            return f
    }
    return null
}

local function isHuman(f) {
    return f.isPlayerControlled || f.id == ::game.localFactionId()
}

local function atWar(c, a, b) {
    local d = null
    try { d = c.diplomacyWith(a.id, b.id) } catch (_e) {}
    return d != null && d.state >= AT_WAR
}

// write the cell: what the Sultan receives from the king each turn
local function setCell(c, perTurn) {
    local mamluks = byName(PAYEE)
    local cyprus = byName(PAYER)
    if (mamluks == null || cyprus == null) return false
    local d = null
    try { d = c.diplomacyWith(mamluks.id, cyprus.id) } catch (_e) {}
    if (d == null) return false
    try {
        d.tributePerTurn = perTurn
        if (perTurn > 0)
            d.tributeTurnsLeft = TRIBUTE_TURNS
        return true
    }
    catch (_e) {
        say("tribute write refused - " + _e)
        return false
    }
}

// ---- the sword behind the settlement ----------------------------------------------------------------
// setStance(war) is the full engine declaration (message, ally break, client cascade, AI
// reaction), the same call vassal_wars.nut uses; its re-entrancy note does not bite here because
// this module listens to no diplomacy events itself.
local function cairoDeclares(c, mamluks, cyprus, reason) {
    if (isHuman(mamluks)) {
        say("Cairo is player-held - " + reason + ", but the declaration is the player's to make")
        return
    }
    local ok = c.setStance(::Enum.DiplomaticRelation.war, mamluks, cyprus)
    say("Cairo declares war on " + cyprus.name + " (" + reason + ")" + (ok ? "" : " - REFUSED by the engine"))
}

// ---- the sync ----------------------------------------------------------------------------------------
// Resolves the tribute to its current state and writes the cell (idempotent).
local function sync(c, announce) {
    local mamluks = byName(PAYEE)
    local cyprus = byName(PAYER)
    if (mamluks == null || cyprus == null || mamluks.settlementCount <= 0 || cyprus.settlementCount <= 0)
        return                                   // no payer, or no Sultan to pay
    if (counter(ACTIVE_COUNTER, 1) == 0) {
        setCell(c, 0)
        if (announce) say("cut by console counter - the cell zeroed")
        return
    }
    if (atWar(c, cyprus, mamluks)) {
        setCell(c, 0)
        if (announce) say("suspended - the kingdom and the Sultan are at war")
        return
    }
    setCell(c, TRIBUTE_PER_TURN)
    if (announce) say("armed - the Sultan receives " + TRIBUTE_PER_TURN + "/turn from the kingdom")
}

// ---- the turn hook ----------------------------------------------------------------------------------
::events.on("FactionTurnStart", function(e) {
    try {
        local cyprus = e.faction
        if (cyprus == null || cyprus.name != PAYER)
            return
        local c = ::game.campaign()
        if (c == null)
            return
        if (counter(ACTIVE_COUNTER, 1) == 0) {
            // repudiation: Cyprus cut the tribute; the price is the war. The counter is the
            // message, not the state - it re-arms at once, so a peace can restore the tribute.
            ::game.setEventCounter(ACTIVE_COUNTER, 1)
            local mamluks = byName(PAYEE)
            if (mamluks != null && mamluks.settlementCount > 0 && cyprus.settlementCount > 0)
                cairoDeclares(c, mamluks, cyprus, "the tribute repudiated")
            return
        }
        // per-turn sync: a peace signed mid-session restores the flow at once
        sync(c, false)
    }
    catch (err) {
        println("mamluk tribute: FAILED - " + err)
    }
})

::events.on("campaignMapLoaded", function() {
    try {
        local c = ::game.campaign()
        if (c == null) return
        sync(c, true)
    }
    catch (err) {
        println("mamluk tribute: FAILED (campaignMapLoaded) - " + err)
    }
})

::events.on("GameReloaded", function(_e) {
    try {
        local c = ::game.campaign()
        if (c == null) return
        sync(c, false)
    }
    catch (err) {
        println("mamluk tribute: FAILED (GameReloaded) - " + err)
    }
})

say("ready (a real engine tribute, " + TRIBUTE_PER_TURN + "/turn to Cairo, " + (TRIBUTE_PER_TURN * 4) + "/yr)")
