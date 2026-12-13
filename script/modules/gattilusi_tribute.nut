// The Gattilusi tribute (2026-12-11): Lesbos pays Constantinople.
//
// HISTORY. The Gattilusi of Lesbos held their Aegean lordships as Byzantine vassals: Dorino I
// Gattilusio's title to Mytilene ran through the Emperor, and the family's fortunes rose and
// fell with Constantinople's. The payment stands for that dependence - the lords of Lesbos
// send gold to the Queen of Cities while she stands.
//
// MECHANICS. A real engine tribute, not a script transfer (2026-12-11): the engine's
// tribute_per_turn cell is written directly, diplomacyWith(byzantium, archipelago)
// .tributePerTurn = TRIBUTE_PER_TURN - what the Emperor receives from the Gattilusi each
// turn. It shows in the finance screen as tribute and the engine pays it itself; the script
// only arms the cell and guards it.
//
// GUARDS. The tribute stops while the two are at war (the cell is zeroed, the arrangement
// suspended) and re-arms itself on the next map load after a peace. Console kill switch:
// set_event_counter gattilusi_tribute_active 0 cuts it permanently (any other value
// restores it). A dead payer or payee ends the arrangement silently.
//
// Lives at <mod>/script/modules/gattilusi_tribute.nut. Auto-loads via tsardoms_main.nut.

// ---- tuning ---------------------------------------------------------------------------------------
const PAYER = "archipelago"             // the Gattilusi (Mytilene, Lesbos and the Aegean lordships)
const PAYEE = "byzantium"               // the Emperor in Constantinople
const TRIBUTE_PER_TURN = 125            // 500/yr at 4 turns/yr
const ACTIVE_COUNTER = "gattilusi_tribute_active"   // 0 = cut; unset or any other value = it stands

local R = ::Enum.DiplomaticRelation

local function log(line) {
    println("gattilusi tribute: " + line)
}

local function faction(c, name) {
    local f = null
    try { f = c.factionByName(name) } catch (_e) {}
    return (f != null && f.valid) ? f : null
}

// unset means armed (the mamluk_tribute convention)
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

// write the cell: what the Emperor receives from the Gattilusi each turn
local function setTribute(c, perTurn) {
    local em = faction(c, PAYEE)
    local ga = faction(c, PAYER)
    if (em == null || ga == null) return false
    local d = null
    try { d = c.diplomacyWith(em.id, ga.id) } catch (_e) {}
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
        local em = faction(c, PAYEE)
        local ga = faction(c, PAYER)
        if (em == null || ga == null || em.settlementCount == 0 || ga.settlementCount == 0)
            return                                   // no Emperor to pay, or no Lesbos to pay it
        if (!isActive(c)) {
            setTribute(c, 0)
            log("cut by console counter - the cell zeroed")
            return
        }
        if (atWar(c, ga, em)) {
            setTribute(c, 0)
            log("suspended - the lords and the Emperor are at war")
            return
        }
        if (setTribute(c, TRIBUTE_PER_TURN))
            log("armed - the Emperor receives " + TRIBUTE_PER_TURN + "/turn from Lesbos")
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

println("gattilusi tribute: ready (" + TRIBUTE_PER_TURN + "/turn to Constantinople, " + (TRIBUTE_PER_TURN * 4) + "/yr)")
