// The fate of the Despotate of Epirus (2026-12-09).
//
// How it runs without this module: Epirus starts at war with the Ottomans (Murad II's demand
// of 1448, the thessaly front of the descr_strat reinforcement plan), allied to Venice, an
// opportunist on the XML ladder with -1.0 toward the Sultan. The engine then writes one of
// two endings early: the Sultan eats the mainland in the 1450s, far too fast, and the
// islands follow by sea, or the despotate freezes into a permanent siege line. History took
// thirty more years and bought each ending instead: Turahan's raid of October 1449 bent
// Leonardo III Tocco to a yearly tribute, the despotate survived as the Sultan's client
// until 1479, and when the mainland finally fell the Ionian islands passed, sold, to the
// Lion: Cephalonia and its sisters are Venetian to this day.
//
// This module gives the despotate that ledger, not a railroad. Two beats, both reactive:
//
//   THE SULTAN'S TRIBUTE. Watched at Epirus's own turn from 1449 on: when a peace, however
//   it came, stands between the despotate and the Sultan, Arta is still Tocco's and Epirus
//   is no one's client, the despot bends the knee he bent in 1449: the suzerain stance, the
//   engine's own protectorate, with vassal_wars carrying the obligations after it. While
//   the clientage stands and the peace holds, the court of Arta pays 400 florins every
//   spring (the mamluk_tribute pattern: war suspends the payment, peace resumes it, a spring
//   that cannot cover it is missed, not owed). A played Epirus is never forced: the beat
//   closes for the player, and the tribute follows only a clientage the player buys from
//   the diplomacy screen himself.
//
//   THE LION'S WING. When the mainland patrimony is gone, Arta and Angelokastro both lost
//   however they were lost, and the islands remain, Venice buys the Ionian islands outright:
//   3000 florins to the despot, the three islands to the Signoria, the hcw handover order
//   (residents read first, then the town, then the garrison takes the new colours). An AI
//   Venice that cannot cover the price waits until it can; Venice dead, or at war with the
//   despot, means no sale, and the watch keeps looking. A played hand is never forced and
//   never carved: a player Epirus is asked whether to sell (accept the default, the islands
//   cannot be held alone), a player Venice is asked whether to buy (decline the default,
//   the Signoria's gold is not free). Whoever declines, the question closes.
//
// Popups respect the mod-wide scripted_events_disabled kill switch; asks wait PATIENCE
// turns for an answer and then take the default (the turcoman_hegemony ask machinery).
// Gates: Epirus gone, or the islands lost to some third hand, close the question without
// a word.
//
// Lives at <mod>/script/modules/epirus_fate.nut; auto-loads with tsardoms_main.

const PREFIX = "ef_"                    // saved counters: ef_client, ef_islands, ef_asked_*, ef_askturn_*
const POPUPS_OFF = "scripted_events_disabled"

const TRIBUTE = 400                      // the yearly price of the despotate's crown, the spring instalment
const ISLAND_PRICE = 12000                // what the Signoria pays for the Ionian islands (2026-12-09: 3000 read as far too cheap)
const TRIBUTE_FROM = 1449                // Turahan's raid: the year the demand becomes scripted history
const SPRING = 3                         // turnNumber % 4: 0 summer, 1 autumn, 2 winter, 3 spring
const PATIENCE = 3                       // turns an unanswered ask waits before its default fires

local EPIRUS = "epirus"
local OTTOMAN = "ottoman"
local VENICE = "venice"

// the 1448 patrimony: the mainland that, once lost, opens the island question
local MAINLAND = ["Arta", "Angelokastro"]
// the islands the Lion buys when the mainland is gone
local ISLANDS = ["Cephalonia", "Lefkada", "Zakynthos"]

// the asks: one question, two audiences (only one of them can be played in a campaign)
local ASKS = [
    { key = "islands_despot", name = "EPIRUS_ISLANDS", def = true },    // asked of a player Epirus: sell
    { key = "islands_venice", name = "VENICE_ISLANDS", def = false },  // asked of a player Venice: buy
]

// ---- helpers (the house idioms: turcoman_hegemony, calabria_expedition) ----------------------------

local function log(line) {
    println("epirus fate: " + line)
}

local function counter(c, name) {
    local v = c.getEventCounter(name)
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

local function cmd(c, command, args) {
    if (!::game.runScriptCommand(command, args))
        log("script command refused - " + command + " " + args)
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

local function owns(c, name, who) {
    return ownerName(settlementOf(c, name)) == who
}

local R = ::Enum.DiplomaticRelation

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

// ---- the asks (the turcoman_hegemony machinery, two audiences, one question) -----------------------

local function askOf(key) {
    foreach (a in ASKS)
        if (a.key == key) return a
    return null
}

// the sale itself: the coin both ways, then the islands, the hcw handover order
local function sellIslands(c) {
    local ep = faction(c, EPIRUS)
    local ven = faction(c, VENICE)
    if (ep == null || ven == null) {
        log("sale: a party is gone, no sale")
        return false
    }
    local sold = 0
    local kept = 0
    foreach (n in ISLANDS) {
        local s = settlementOf(c, n)
        if (s == null || ownerName(s) != EPIRUS) continue
        local residents = []
        try {
            local n2 = s.characterCount
            for (local i = 0; i < n2; i++) {
                local ch = null
                try { ch = s.character(i) } catch (_e) {}
                if (ch != null) residents.append(ch)
            }
        }
        catch (_e) {}
        if (s.changeOwner(ven, false)) {
            foreach (ch in residents) {
                local rec = null
                try { rec = ch.record } catch (_e) {}
                if (rec == null) rec = ch
                if (rec == null) continue
                local alive = false
                try { alive = rec.valid && rec.isAlive } catch (_e) {}
                if (!alive) continue
                local rc = null
                try { rc = rec.faction } catch (_e) {}
                if (rc == null || rc.name != EPIRUS) continue
                try { rec.faction = ven } catch (_e) {}
            }
            sold++
        }
        else {
            kept++
            log("sale: " + n + " refused the handover")
        }
    }
    if (sold == 0) {
        log("sale: nothing left to sell")
        return false
    }
    cmd(c, "add_money", VENICE + " -" + ISLAND_PRICE)
    cmd(c, "add_money", EPIRUS + " " + ISLAND_PRICE)
    try { ep.setStandingTowards(ven, 0.4) } catch (_e) {}
    try { ven.setStandingTowards(ep, 0.3) } catch (_e) {}
    raise(c, {
        name = "EPIRUS_ISLANDS_SOLD",
        title = "The Ionian islands pass to Venice",
        body = "Cephalonia, Lefkada and Zakynthos are Venetian, bought and paid from the last despot of the Tocco line. The Lion now holds both horns of the Adriatic's mouth, and the house that ruled the islands for seventy years retires on the Signoria's estates.",
        choice = false,
        factions = [VENICE, EPIRUS, OTTOMAN],
    })
    log("sale: " + sold + " islands sold for " + ISLAND_PRICE +
        (kept > 0 ? ", " + kept + " refused the handover" : ""))
    return true
}

local function applyAsk(c, key, accepted) {
    if (key != "islands_despot" && key != "islands_venice") return
    c.setEventCounter(PREFIX + "islands", 1)          // the question closes either way
    if (!accepted) {
        log("islands: the ask declined, the question closed")
        return
    }
    // the gates may have moved under the ask: whoever was asked consented, the rest is checked again
    local ep = faction(c, EPIRUS)
    local ven = faction(c, VENICE)
    if (ep == null || ven == null || ep.settlementCount == 0 || ven.settlementCount == 0) return
    if (atWar(c, ep, ven)) {
        log("islands: a war broke out under the ask, no sale")
        return
    }
    sellIslands(c)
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

// ---- the Sultan's tribute --------------------------------------------------------------------------

// the clientage beat: the peace of 1449, whenever the war actually grants it
local function clientWatch(c, turn) {
    if (counter(c, PREFIX + "client") > 0) return
    local year = 0
    try { year = ::game.campaign().year } catch (_e) {}
    if (year < TRIBUTE_FROM) return

    local ep = faction(c, EPIRUS)
    local ott = faction(c, OTTOMAN)
    // no despot, no Sultan, no question
    if (ep == null || ep.status != 0 || ep.settlementCount == 0 || ott == null || ott.status != 0) {
        c.setEventCounter(PREFIX + "client", 1)
        log("client: a throne is empty, the question closed")
        return
    }
    // a played Epirus is never forced (the vassal_wars INCLUDE_PLAYER rule)
    if (isHuman(ep)) {
        c.setEventCounter(PREFIX + "client", 1)
        log("client: the despot is played, his knee is his own")
        return
    }
    // the clientage already stands, whoever granted it
    if (isClientOf(c, ep, ott)) {
        c.setEventCounter(PREFIX + "client", 1)
        log("client: the despotate already pays the Sultan")
        return
    }
    // the war must first spend itself into a peace
    if (atWar(c, ep, ott)) return
    // Arta still Tocco's: a despot without a despotate has nothing to bend with
    if (!owns(c, "Arta", EPIRUS)) return

    local ok = false
    try { ok = c.setStance(R.suzerain, ep, ott) } catch (_e) {}
    if (!ok || !isClientOf(c, ep, ott)) {
        // the engine gives a faction one client slot: taken means taken
        log("client: the suzerain stance refused (the client slot may be taken)")
        return
    }
    try { ep.setStandingTowards(ott, 0.3) } catch (_e) {}
    try { ott.setStandingTowards(ep, 0.2) } catch (_e) {}
    c.setEventCounter(PREFIX + "client", 1)
    raise(c, {
        name = "EPIRUS_VASSALAGE",
        title = "The Sultan's tribute",
        body = "The war on the despotate has ended in the only peace the Sultan sells: Leonardo III Tocco bends the knee and keeps his despotate at the price of a yearly tribute. The court of Arta now pays for its crown each spring, and the Lion of Saint Mark, the despot's sworn ally, is told with the rest of the world.",
        choice = false,
        factions = [EPIRUS, OTTOMAN, VENICE],
    })
    log("client: the despotate bends the knee, " + TRIBUTE + " a year (year " + year + ")")
}

// the instalment: every spring while the clientage stands and the peace holds
local function tribute(c, turn) {
    if (turn % 4 != SPRING) return
    local ep = faction(c, EPIRUS)
    local ott = faction(c, OTTOMAN)
    if (ep == null || ott == null) return
    if (ep.settlementCount == 0 || ott.settlementCount == 0) return
    if (!isClientOf(c, ep, ott)) return
    if (atWar(c, ep, ott)) return                 // war suspends the payment; peace resumes it
    if (ep.money < TRIBUTE) {
        log("tribute: Arta cannot pay this spring (missed)")
        return
    }
    cmd(c, "add_money", EPIRUS + " -" + TRIBUTE)
    cmd(c, "add_money", OTTOMAN + " " + TRIBUTE)
    log("tribute: Arta pays the Sultan " + TRIBUTE)
}

// ---- the Lion's wing -------------------------------------------------------------------------------

local function islandsWatch(c, turn) {
    if (counter(c, PREFIX + "islands") > 0) return

    local ep = faction(c, EPIRUS)
    if (ep == null || ep.status != 0 || ep.settlementCount == 0) {
        c.setEventCounter(PREFIX + "islands", 1)
        log("islands: the despotate is gone, the question closed")
        return
    }
    // the mainland patrimony must be lost first, however it was lost
    foreach (n in MAINLAND)
        if (owns(c, n, EPIRUS)) return
    // and the islands must remain to be sold
    local left = 0
    foreach (n in ISLANDS)
        if (owns(c, n, EPIRUS)) left++
    if (left == 0) {
        c.setEventCounter(PREFIX + "islands", 1)
        log("islands: no islands left in Tocco hands, the question closed")
        return
    }

    local ven = faction(c, VENICE)
    if (ven == null || ven.status != 0 || ven.settlementCount == 0) {
        c.setEventCounter(PREFIX + "islands", 1)
        log("islands: the Lion is gone, the question closed")
        return
    }
    // a war between the two suspends the sale; the watch keeps looking
    if (atWar(c, ep, ven)) return

    // a played despot is asked, never carved
    if (isHuman(ep)) {
        ask(c, "islands_despot", "The Lion's wing",
            "The mainland patrimony is lost and the Sultan's galleys are never far. The Most Serene Signoria offers " +
            ISLAND_PRICE + " florins for Cephalonia, Lefkada and Zakynthos: the islands under the Lion's protection, the despot's house pensioned and kept. A despotate that cannot hold them sells them; one that refuses holds them alone.",
            [EPIRUS], turn)
        c.setEventCounter(PREFIX + "islands", 1)      // the question closes at the answer
        return
    }
    // a played Signoria is asked before her gold moves
    if (isHuman(ven)) {
        if (ven.money < ISLAND_PRICE) return          // she waits until she can pay
        ask(c, "islands_venice", "The despot's islands",
            "The house of Tocco has lost the mainland and offers its islands: Cephalonia, Lefkada and Zakynthos for " +
            ISLAND_PRICE + " florins, the ports of the Ionian sea under the Lion. The Signoria's galleys could hold what the despot cannot.",
            [VENICE], turn)
        c.setEventCounter(PREFIX + "islands", 1)
        return
    }
    // AI to AI: the Lion pays when she can
    if (ven.money < ISLAND_PRICE) return
    if (sellIslands(c))
        c.setEventCounter(PREFIX + "islands", 1)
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

        if (f.name == EPIRUS) {
            clientWatch(c, turn)
            tribute(c, turn)
            islandsWatch(c, turn)
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

println("epirus fate: ready (the Sultan's tribute from the peace of " + TRIBUTE_FROM + ", the Lion's wing when the mainland is gone)")
