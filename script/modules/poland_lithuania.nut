// The Union of the Crown and the Grand Duchy (2026-12-09).
//
// History: Casimir IV Jagiellon was crowned King of Poland on 25 June 1447 while remaining
// Grand Duke of Lithuania - the personal union the campaign opens on. Its first great settlement
// followed Svitrigaila's death (Lutsk, February 1452): the old duke bequeathed his Podolian and
// Volhynian possessions - Krzemieniec's castle had been his prison and his stronghold - to the
// Lithuanian state, and in 1471, after Prince Semen Olelkovich died, Casimir abolished the
// Principality of Kiev and made it a voivodeship of the Grand Duchy.
//
// In the campaign: kiev holds the Ruthenian lands of the Grand Duchy (Kyiv, Cherkasy, Poltava)
// and Krzemieniec stands rebel-held in Volhynia. From UNION_TURN, once poland and kiev both
// stand and kiev is not the player's faction, the whole of kiev - and the rebel-held Krzemieniec -
// passes to poland in a single act of union: the 1452 Volhynian bequest and the 1471 dissolution
// of the Kiev principality compressed into one scripted handover. A HUMAN kiev is never
// annexed. A dead poland delays the union until the crown stands again; a dead kiev cancels it;
// Krzemieniec is only taken while it stands rebel-held - the union does not steal from a living
// third party (if the horde or moldova holds it, it stays theirs and the log says so).
//
// The handover itself: give_everything_to_faction (the engine's own wholesale transfer, the
// same command the old campaign_script used for scripted annexations), and for Krzemieniec
// the hcw handover order (residents first, then changeOwner, then the new colours) with the
// garrison the castle is owed. The first cut used the POLISH_ULTIMATUM ros_target /
// faction_emerge pair instead; it flipped the town and then lost it: the emerge's +15 turmoil
// on an ungarrisoned castle put public order at -18 and the town rioted straight back to
// rebel within the season (2026-12-09, the log's own testimony). The repair pass below mends
// saves that already consumed the union the old way: while the castle stands rebel and the
// crown stands, it bows to Casimir once more, and a town that revolts from Polish hands
// afterward is the engine's business, not the union's.
//
// Lives at <mod>/script/modules/poland_lithuania.nut.

// ---- tuning ---------------------------------------------------------------------------------------
const UNION_TURN = 16              // summer 1452 (1448 + turn/4)
const DONE = "plu_union_done"      // 1 once the union has been settled or cancelled, saved
const KRZ_DONE = "plu_krzemieniec_done"   // 1 once the castle question is closed, saved
const POPUPS_OFF = "scripted_events_disabled"
const KRZEMIENIEC_REGION = "Krzemieniec_Region"
local KIEV = "kiev"
local POLAND = "poland"
local SLAVE = "slave"

// the garrison the union owes the castle on the day it bows: units the Volhynian castle can
// actually field (Polish Knights, Lithuanian Spearmen and Archers, the castle's own recruits)
local KRZ_GARRISON = [
    ["Polish Knights", 1],
    ["Lithuanian Spearmen", 2],
    ["Lithuanian Archers", 1],
]

// ---- helpers --------------------------------------------------------------------------------------

local function log(msg) {
    println("poland-lithuania: " + msg)
}

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

local function byName(c, name) {
    try { return c.factionByName(name) }
    catch (_e) { return null }
}

local function alive(f) {
    return f != null && f.valid && f.settlementCount > 0
}

// The owner faction name of the named region's settlement, or null.
local function settlementOwnerName(regionName) {
    local n = ::stratMap.regionCount()
    for (local i = 0; i < n; i++) {
        local r = ::stratMap.region(i)
        if (r == null || r.name != regionName)
            continue
        local s = r.settlement
        return (s != null && s.owner != null) ? s.owner.name : null
    }
    return null
}

// The named region's settlement object, or null.
local function settlementOf(regionName) {
    local n = ::stratMap.regionCount()
    for (local i = 0; i < n; i++) {
        local r = ::stratMap.region(i)
        if (r == null || r.name != regionName)
            continue
        local s = r.settlement
        return (s != null && s.valid) ? s : null
    }
    return null
}

local function cmd(c, command, args) {
    if (!::game.runScriptCommand(command, args))
        log("script command refused - " + command + " " + args)
}

// ---- the castle ------------------------------------------------------------------------------------

// The single-town handover, the hcw/turcoman order: residents read first, then the town
// changes hands, then the residents take the new colours, then the garrison the union owes
// the castle is created and the old emerge pair's marker buildings are swept away. Returns
// true when the castle is Polish (or was already).
local function handoverKrzemieniec(c) {
    local owner = settlementOwnerName(KRZEMIENIEC_REGION)
    if (owner == POLAND)
        return true
    if (owner != SLAVE)
        return false
    local poland = byName(c, POLAND)
    if (!alive(poland))
        return false
    local s = settlementOf(KRZEMIENIEC_REGION)
    if (s == null)
        return false

    // the residents, read before the flip
    local residents = []
    try {
        local n = s.characterCount
        for (local i = 0; i < n; i++) {
            local ch = null
            try { ch = s.character(i) } catch (_e) {}
            if (ch != null) residents.append(ch)
        }
    }
    catch (_e) {}

    if (!s.changeOwner(poland, false)) {
        log("changeOwner refused for Krzemieniec - the castle stays rebel this turn")
        return false
    }
    foreach (ch in residents) {
        local rec = null
        try { rec = ch.record } catch (_e) {}
        if (rec == null) rec = ch
        if (rec == null) continue
        local okRec = false
        try { okRec = rec.valid && rec.isAlive } catch (_e) {}
        if (!okRec) continue
        local rc = null
        try { rc = rec.faction } catch (_e) {}
        if (rc == null || rc.name != SLAVE) continue
        try { rec.faction = poland } catch (_e) {}
    }

    // the garrison: the first season's order must hold, the 1452 lesson
    foreach (u in KRZ_GARRISON)
        cmd(c, "create_unit", "Krzemieniec, " + u[0] + ", num " + u[1] + ", exp 1, arm 0, wep 0")

    // the marker buildings the old ros_target / faction_emerge pair ever created
    cmd(c, "destroy_buildings", POLAND + " ros_temp_buildings false")
    cmd(c, "destroy_buildings", SLAVE + " ros_temp_buildings false")
    return true
}

// The repair pass: a union that already settled (a save from before this handover existed)
// can leave the castle rebel - the old emerge pair flipped it, then the +15 turmoil on an
// ungarrisoned town rioted it straight back. While the castle stands rebel and the crown
// stands, the union mends itself once; a living third party keeps the town and the question
// closes; a town that revolts from Polish hands afterward is the engine's business.
local function repairPass(c) {
    if (counter(c, KRZ_DONE) > 0) return
    if (counter(c, DONE) == 0) return            // until the union settles, it owns the question
    if (handoverKrzemieniec(c)) {
        c.setEventCounter(KRZ_DONE, 1)
        if (counter(c, POPUPS_OFF) > 0) {
            c.setEventCounter("KRZEMIENIEC_SETTLED", 1)
        }
        else {
            c.raiseEvent("KRZEMIENIEC_SETTLED",
                "Volhynia Settled",
                "The castle of Krzemieniec, Svitrigaila's old prison and stronghold, bows to Casimir IV at last. The Volhynian bequest is complete, and the union of the Crown and the Grand Duchy stands whole.",
                false, -1, -1, [::game.localFactionId()])
        }
        log("the repair pass - Krzemieniec bows to the crown after all (turn " + c.turnNumber + ")")
        return
    }
    local owner = settlementOwnerName(KRZEMIENIEC_REGION)
    if (owner != SLAVE && owner != POLAND) {
        c.setEventCounter(KRZ_DONE, 1)
        log("the repair pass - Krzemieniec is held by " + (owner == null ? "nobody" : owner)
            + ", the question closes")
    }
    // slave-held with the handover refused, or the crown down: retried next poland turn
}

// ---- the union ------------------------------------------------------------------------------------

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid || f.name != POLAND)
            return
        local c = ::game.campaign()
        if (c == null)
            return

        // the repair pass runs every poland turn until it closes
        repairPass(c)

        if (counter(c, DONE) > 0)
            return
        if (c.turnNumber < UNION_TURN)
            return
        local kiev = byName(c, KIEV)
        // a player's kiev is never annexed: the union is cancelled outright
        if (kiev != null && kiev.valid && kiev.id == ::game.localFactionId()) {
            c.setEventCounter(DONE, 1)
            log("union cancelled: kiev is the player's faction")
            return
        }
        if (!alive(kiev)) {
            c.setEventCounter(DONE, 1)        // nothing left to unite
            return
        }
        if (f.settlementCount <= 0)
            return                            // the crown is down; the union waits for its revival

        // the union fires: once, forever
        c.setEventCounter(DONE, 1)
        if (counter(c, POPUPS_OFF) > 0) {
            c.setEventCounter("POLISH_LITHUANIAN_UNION", 1)   // popups off; counter still set
        }
        else {
            c.raiseEvent("POLISH_LITHUANIAN_UNION",
                "The Polish-Lithuanian Union",
                "Under the union of the Crown and the Grand Duchy, the Ruthenian lands pass to the crown of Poland. The principality of Kiev is dissolved; its towns, from Krzemieniec to Kiev itself, bow to Casimir IV.",
                false, -1, -1, [::game.localFactionId()])
        }

        // 1. the whole of kiev: settlements, armies and fleets
        if (!::game.runConsoleCommand("give_everything_to_faction", "kiev poland false"))
            log("give_everything_to_faction refused - kiev still stands")

        // 2. Krzemieniec, while it stands rebel-held: the hcw handover order
        if (handoverKrzemieniec(c))
            c.setEventCounter(KRZ_DONE, 1)
        else {
            local owner = settlementOwnerName(KRZEMIENIEC_REGION)
            if (owner != KIEV)
                log("Krzemieniec is held by " + (owner == null ? "nobody" : owner)
                    + " - the union leaves it alone")
        }

        log("the union settled (turn " + c.turnNumber + "): the whole of kiev is Polish")
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

println("poland-lithuania: ready (union at turn " + UNION_TURN + ", never against a player's kiev)")
