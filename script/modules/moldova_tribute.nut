// The Moldavian tribute (2026-12-11): the voivode sends gold to Krakow.
//
// HISTORY. Moldavia sat between three chairs - the Hungarian crown (its western reaches and
// the Csángó settlements), the Polish crown (the historical overlordship the voivodes kept
// alive with silver and honey), and the Porte (later, the 1455-56 arrangements). In 1448 the
// voivode pays Poland: the tribute the Polish chroniclers record as the price of the
// frontier's peace, and the alliance with Hungary stands beside it.
//
// MECHANICS. A real engine tribute, not a script transfer (2026-12-11): the engine's
// tribute_per_turn cell is written directly, diplomacyWith(poland, moldova).tributePerTurn
// = TRIBUTE_PER_TURN - what Krakow receives from Suceava each turn. It shows in the finance
// screen as tribute and the engine pays it itself; the script only arms the cell and
// guards it. descr_strat holds moldova allied_to hungary beside this (the western chair).
//
// GUARDS. The tribute stops while the two are at war (the cell is zeroed, the arrangement
// suspended) and re-arms itself on the next map load after a peace. Console kill switch:
// set_event_counter moldova_tribute_active 0 cuts it permanently (any other value restores
// it). A dead payer or payee ends the arrangement silently.
//
// Lives at <mod>/script/modules/moldova_tribute.nut. Auto-loads via tsardoms_main.nut.

// ---- tuning ---------------------------------------------------------------------------------------
const PAYER = "moldova"                  // the voivode in Suceava
const PAYEE = "poland"                   // the Polish crown in Krakow
const TRIBUTE_PER_TURN = 500             // 2000/yr at 4 turns/yr
const ACTIVE_COUNTER = "moldova_tribute_active"   // 0 = cut; unset or any other value = it stands

local R = ::Enum.DiplomaticRelation

local function log(line) {
    println("moldova tribute: " + line)
}

local function faction(c, name) {
    local f = null
    try { f = c.factionByName(name) } catch (_e) {}
    return (f != null && f.valid) ? f : null
}

local function isActive(c) {
    local v = 1
    try { local raw = c.getEventCounter(ACTIVE_COUNTER); if (raw != null) v = raw } catch (_e) {}
    return v != 0
}

local function atWar(c, a, b) {
    if (a == null || b == null) return false
    local war = false
    try { war = c.checkStance(R.war, a, b) } catch (_e) {}
    return war == true
}

// write the cell: what Krakow receives from the voivode each turn
local function setTribute(c, perTurn) {
    local pl = faction(c, PAYEE)
    local mo = faction(c, PAYER)
    if (pl == null || mo == null) return false
    local d = null
    try { d = c.diplomacyWith(pl.id, mo.id) } catch (_e) {}
    if (d == null) return false
    try {
        d.tributePerTurn = perTurn
        if (perTurn > 0)
            d.tributeTurnsLeft = 9999
        return true
    }
    catch (_e) {
        log("tribute write refused - " + _e)
        return false
    }
}

// ---- the wire --------------------------------------------------------------------------------------

::events.on("campaignMapLoaded", function() {
    try {
        local c = ::game.campaign()
        if (c == null) return
        local pl = faction(c, PAYEE)
        local mo = faction(c, PAYER)
        if (pl == null || mo == null || pl.settlementCount == 0 || mo.settlementCount == 0)
            return                                   // no crown to pay, or no voivode to pay it
        if (!isActive(c)) {
            setTribute(c, 0)
            log("cut by console counter - the cell zeroed")
            return
        }
        if (atWar(c, mo, pl)) {
            setTribute(c, 0)
            log("suspended - the voivode and the crown are at war")
            return
        }
        if (setTribute(c, TRIBUTE_PER_TURN))
            log("armed - Krakow receives " + TRIBUTE_PER_TURN + "/turn from Suceava")
    }
    catch (err) {
        log("FAILED (campaignMapLoaded) - " + err)
    }
})

::events.on("GameReloaded", function(_e) {
    try {
        local c = ::game.campaign()
        if (c == null) return
        // a peace signed mid-session re-arms the tribute on the next load; a war zeroes it
        if (isActive(c) && !atWar(c, faction(c, PAYER), faction(c, PAYEE))) {
            if (setTribute(c, TRIBUTE_PER_TURN))
                log("re-armed after reload")
        }
        else {
            setTribute(c, 0)
        }
    }
    catch (err) {
        log("FAILED (GameReloaded) - " + err)
    }
})

println("moldova tribute: ready (" + TRIBUTE_PER_TURN + "/turn to Krakow, " + (TRIBUTE_PER_TURN * 4) + "/yr)")
