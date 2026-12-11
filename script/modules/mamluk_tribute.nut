// The Lusignan tribute (2026-12-08): Cyprus pays Cairo for its crown.
//
// After the Mamluk invasion of 1426 the Kingdom of Cyprus was a tributary of the Sultan: formally
// an ally, never a vassal, the annual tribute the price of the throne. descr_strat has cyprus
// allied_to mamluks (standings raised to 0.6 / 0.5, same date); this module is the other half of
// the arrangement: the money, and the war when it stops.
//
// PAYMENT. Every spring (turnNumber % 4 == 3; turn 0 = summer 1448), at Cyprus's own turn start,
// the kingdom pays TRIBUTE straight into the Mamluk treasury - the peters pence pattern: the money
// is written to both treasuries at once, so the economy CSV sees it in the money column, not the
// income columns. Log lines carry the prefix "mamluk tribute:".
//
// DEFAULT. A spring treasury that cannot cover the payment misses it; MISS_LIMIT consecutive
// misses and Cairo declares war (setStance(war): the full engine declaration - message, ally
// cascade). One payment clears the count, and no count ticks while the two are at war by whatever
// road the war came. Peace resumes the arrangement.
//
// REPUDIATION. The tribute is Cyprus's to cut: set the event counter cyprus_tribute_active to 0
// (console: set_event_counter cyprus_tribute_active 0) and the next Cyprus turn start is the
// repudiation - Cairo declares war at once, unless the Mamluks are player-held (the declaration
// is then logged and left to the player). Liberation is bought with a war, as it should be. Set
// the counter back to 1 after a peace to resume the tribute, a new settlement.
//
// Lives at <mod>/script/modules/mamluk_tribute.nut.

// ---- tuning ---------------------------------------------------------------------------------------
const PAYER = "cyprus"
const PAYEE = "mamluks"
const TRIBUTE = 1500     // per year, the spring instalment of the 1426 settlement
const SPRING = 3         // turnNumber % 4: 0 summer, 1 autumn, 2 winter, 3 spring (1448 summer start)
const MISS_LIMIT = 2     // consecutive missed spring instalments before Cairo declares war
const ACTIVE_COUNTER = "cyprus_tribute_active"   // 0 = repudiated; any other value = the tribute stands
const MISSED_COUNTER = "cyprus_tribute_missed"
const AT_WAR = 600       // diplomacy state for war (as peters pence / border_raids)
const LOG = true

// ---- helpers ---------------------------------------------------------------------------------------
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

// ---- the turn hook ----------------------------------------------------------------------------------
::events.on("FactionTurnStart", function(e) {
    try {
        local cyprus = e.faction
        if (cyprus == null || cyprus.name != PAYER)
            return
        local mamluks = byName(PAYEE)
        if (mamluks == null || mamluks.settlementCount <= 0 || cyprus.settlementCount <= 0)
            return                                   // no payer, or no Sultan to pay
        local c = ::game.campaign()
        if (c == null)
            return
        if (counter(ACTIVE_COUNTER, 1) == 0) {
            // repudiation: Cyprus cut the tribute; the price is the war. The counter is the
            // message, not the state - it re-arms at once, so a peace can restore the tribute.
            ::game.setEventCounter(ACTIVE_COUNTER, 1)
            cairoDeclares(c, mamluks, cyprus, "the tribute repudiated")
            return
        }
        if (atWar(c, cyprus, mamluks))
            return                                   // wars pause the tribute, peace resumes it
        if ((c.turnNumber % 4) != SPRING)
            return
        if (cyprus.money >= TRIBUTE) {
            cyprus.money = cyprus.money - TRIBUTE
            mamluks.money = mamluks.money + TRIBUTE
            if (counter(MISSED_COUNTER, 0) > 0)
                ::game.setEventCounter(MISSED_COUNTER, 0)
            say("the spring instalment " + TRIBUTE + " paid (Cyprus " + cyprus.money
                + ", Cairo " + mamluks.money + ")")
        }
        else {
            local missed = counter(MISSED_COUNTER, 0) + 1
            ::game.setEventCounter(MISSED_COUNTER, missed)
            say("Cyprus cannot pay the spring instalment - missed " + missed + " of " + MISS_LIMIT
                + " (treasury " + cyprus.money + ")")
            if (missed >= MISS_LIMIT) {
                ::game.setEventCounter(MISSED_COUNTER, 0)
                cairoDeclares(c, mamluks, cyprus, "the tribute in default")
            }
        }
    }
    catch (err) {
        println("mamluk tribute: FAILED - " + err)
    }
})

say("ready")
