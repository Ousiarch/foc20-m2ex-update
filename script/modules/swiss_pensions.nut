// Swiss pensions: the export muster (10 Dec 2026).
//
// The Confederacy's third economy channel is its men. When the treasury runs thin at the start
// of the confederate turn - wars, upkeep, bad seasons - the cantons do what the cantons have
// always done: they sell pikes. A captain of one of the town garrisons offers his band to a
// foreign paymaster; the men march out of a random town (the walls stand thinner for it), and
// the silver reaches the treasury the next season, well below what the great powers pay for
// whole companies on the open market: a signing sum, then a small pension for every season the
// band serves.
//
// The AI confederacy signs on its own whenever it is poor; a player Confederacy is asked
// (accept: the band takes the road; refuse: the garrisons stand). The paymaster is drawn from
// the historical employer list, realms at war first (a fighting patron has coin and need), and
// he pays the signing sum and the pension out of his own treasury - the money moves between
// factions, it is not minted. The band serves as a normal army under his banner; when its term
// is out, the paymaster is gone, or the pension falls too far in arrears, the men take the road
// home and the pension stops. The signing sum is scheduled at the muster and lands at the next
// confederate turn: next season's money, as the pitch had it.
//
// The payments are scripted money, so the economy log's income channels stay clean: the
// archetype triangle sees the swiss exactly as they are - farms, mines, and a purse that does
// not quite explain itself. Lives at <mod>/script/modules/swiss_pensions.nut; auto-loads
// (the base main.nut requires every module under script/modules).

local math = require("math")
local persistent = require("game.persistent")
local campaign = ::game.campaign()

// ---- tuning --------------------------------------------------------------------------------------

local THRESHOLD = 1000     // florins: the treasury is approaching zero
local SIGNING = 2500        // the paymaster's signing sum, paid at the muster
local PENSION = 100         // per season, while the band serves
local COOLDOWN = 4          // seasons between export musters
local FROM_TURN = 10        // let the campaign settle first
local MAX_BANDS = 2         // bands that may serve abroad at once
local BAND_MAX = 3          // units that march out of one town
local SERVICE_TERM = 8      // seasons a band serves before the men go home
local ARREARS_LIMIT = 2     // missed pensions before the band gives up on the paymaster
local PENDING_TTL = 2       // rounds an unanswered offer stands before it lapses

local EMPLOYERS = { france = 1, burgundy = 1, savoy = 1, milan = 1, papal_states = 1,
                    venice = 1, genoa = 1, trinacria = 1, florence = 1, siena = 1, ferrara = 1 }

local BAND_ROSTER = [
    ["Swiss Mercenary Pikemen", 2],
    ["Swiss Mercenary Halberdiers", 2],
    ["Swiss Pavise Crossbowmen", 1],
]

local CAPTAIN_FIRSTS = ["Konrad", "Rudolf", "Niklaus", "Werner", "Ulrich", "Heinrich"]
local CAPTAIN_LASTS = ["im Feld", "von Aarau", "am Wald", "von Burgdorf", "zur Linde"]

local BODYGUARD = "Bannerwacht Bodyguard"
local ANCILLARY = "mercenary_captain_ger"
local TRAITS = [["Mercenary_Leader", 1], ["Ethnic_Old_Kantons", 1], ["Despoiler", 2], ["BattleDread", 2],
               ["GoodCommander", 2], ["Brave", 2], ["HaleAndHearty", 4], ["ReligionStarter", 1], ["LoyaltyStarter", 1]]

local PICTURES = { offer = "HE_SWISS_MERCENARIES_OFFER", taken = "HE_NEW_SWISS_COMPANY" }

// ---- state and helpers ---------------------------------------------------------------------------

local function log(line) {
    println("[swiss_pensions] " + line)
}

// saved with the campaign: the cooldown, the open offer, the scheduled payout, the serving bands
local function state() {
    if (!("swissPensions" in persistent)) persistent.swissPensions <- {}
    local st = persistent.swissPensions
    if (!("lastExportTurn" in st)) st.lastExportTurn <- -99
    if (!("pending" in st)) st.pending <- ""        // the paymaster name with an open offer
    if (!("pendingTurn" in st)) st.pendingTurn <- -1
    if (!("payout" in st)) st.payout <- 0           // the signing sum, paid next season
    if (!("bands" in st)) st.bands <- {}            // the serving bands, keyed by captain label
    return st
}

local function counter(name) {
    local v = campaign.getEventCounter(name)
    return v == null ? 0 : v
}

local function isRealm(f) {
    return f != null && f.valid && f.status == 0 && f.name != "slave"
}

// FactionDiplomacy.state: 600 at war (the mercenary companies' helper, kept local on purpose)
local function atWar(a, b) {
    local d = campaign.diplomacyWith(a.id, b.id)
    return d != null && d.valid && d.state == 600
}

local function atWarAny(f) {
    local n = ::game.factionCount()
    for (local i = 0; i < n; i++) {
        local b = ::game.faction(i)
        if (!isRealm(b) || b.id == f.id) continue
        if (atWar(f, b)) return true
    }
    return false
}

// walk the rings around a position for a passable land tile (the companies' land walk)
local function landTileNear(x, y) {
    for (local r = 1; r <= 3; r++)
        for (local dx = -r; dx <= r; dx++)
            for (local dy = -r; dy <= r; dy++) {
                if (dx != r && dx != -r && dy != r && dy != -r)
                    continue
                local tl = ::stratMap.tile(x + dx, y + dy)
                if (tl == null || !tl.isLand || tl.isImpassable)
                    continue
                local t = ::stratMap.findValidTileNear(x + dx, y + dy, ::Enum.CharacterType.namedCharacter)
                if (t == null)
                    continue
                local tt = ::stratMap.tile(t.x, t.y)
                if (tt != null && tt.isLand)
                    return t
            }
    return null
}

// the engine keeps a dead character's label forever, so every spawn takes a name nobody holds
local function mercLabel(key) {
    for (local n = 0; n < 50; n++) {
        local label = n == 0 ? "swiss_" + key : "swiss_" + key + "_" + n
        if (campaign.findCharacterByLabel(label) == null)
            return label
    }
    return null
}

local function originId(name) {
    local f = campaign.factionByName(name)
    return f != null && f.valid ? f.id : -1
}

// a paymaster from the historical list, at war first, with the coin in hand
local function pickEmployer() {
    local fighting = []
    local able = []
    foreach (name, _v in EMPLOYERS) {
        local f = campaign.factionByName(name)
        if (!isRealm(f)) continue
        if (f.money < SIGNING) continue
        if (atWarAny(f)) fighting.append(f)
        else able.append(f)
    }
    if (fighting.len() > 0) return fighting[math.rand() % fighting.len()]
    if (able.len() > 0) return able[math.rand() % able.len()]
    return null
}

// ---- the garrison --------------------------------------------------------------------------------

// soldiers the town can spare: not the general's guard, not the free-upkeep backbone
local function garrisonAvail(s) {
    local a = s.army
    if (a == null || a.isNavy || a.inBattle)
        return -1
    local n = 0
    for (local j = 0; j < a.unitCount; j++) {
        local u = a.unit(j)
        if (u == null || !u.valid || u.general != null || u.isFreeUpkeep) continue
        if (u.soldiers <= 0) continue
        n++
    }
    return n
}

// one random town with men to spare (at least two strippable units: one marches, one stays)
local function pickTown(f) {
    local towns = []
    for (local i = 0; i < f.settlementCount; i++) {
        local s = f.settlement(i)
        if (s == null || !s.valid) continue
        local avail = garrisonAvail(s)
        if (avail >= 2) towns.append({ s = s, avail = avail })
    }
    if (towns.len() == 0) return null
    return towns[math.rand() % towns.len()]
}

// the men march out: whole units leave the garrison
local function stripUnits(s, want) {
    local a = s.army
    if (a == null || !a.valid) return 0
    local taken = 0
    for (local j = 0; j < a.unitCount && taken < want; j++) {
        local u = a.unit(j)
        if (u == null || !u.valid || u.general != null || u.isFreeUpkeep) continue
        if (u.soldiers <= 0) continue
        u.soldiers = 0
        taken++
    }
    return taken
}

// ---- the band ------------------------------------------------------------------------------------

local function disbandBand(cap, b) {
    local army = cap.army
    // only dissolve a stack the paymaster has not tangled with his own men
    if (army != null && army.valid && army.unitCount <= b.units + 1) {
        try { army.unitCount = 0 } catch (err) { log("disband: " + err) }
    }
    try { cap.kill() } catch (err) { log("disband: " + err) }
}

// The export muster: the band reports for duty at the paymaster's capital, the men march out
// of the confederate town, the paymaster is charged, and the confederacy is paid next season.
// The money moves only after the spawn succeeds - a refused spawn must not eat the garrison.
local function doExport(swiss, emp, st, turn) {
    local pick = pickTown(swiss)
    if (pick == null) return false
    local n = pick.avail - 1
    if (n > BAND_MAX) n = BAND_MAX
    if (n < 1) return false
    local seat = emp.capital
    if (seat == null && emp.settlementCount > 0)
        seat = emp.settlement(0)
    if (seat == null) return false
    local t = landTileNear(seat.tileX, seat.tileY)
    if (t == null) { log("no free land tile at " + seat.name + "; the deal falls through"); return false }
    local label = mercLabel("band")
    if (label == null) return false
    local bg = ::units.indexOf(BODYGUARD)
    if (bg < 0) { log("bodyguard unit unknown: " + BODYGUARD); return false }
    local army = emp.spawnArmy(CAPTAIN_FIRSTS[math.rand() % CAPTAIN_FIRSTS.len()],
                               CAPTAIN_LASTS[math.rand() % CAPTAIN_LASTS.len()],
                               ::Enum.CharacterType.namedCharacter, label, "",
                               t.x, t.y, 28 + math.rand() % 12, false, originId("switzerland"), bg, 2, 0, 0, -1)
    if (army == null || army.leader == null) { log("spawn refused at " + t.x + "," + t.y); return false }
    for (local i = 0; i < n && i < BAND_ROSTER.len(); i++)
        army.createUnit(BAND_ROSTER[i][0], BAND_ROSTER[i][1], 0, 0, -1)
    try {
        foreach (tr in TRAITS)
            army.leader.record.addTrait(tr[0], tr[1])
        army.leader.record.acquireAncillary(ANCILLARY, true)
    }
    catch (err) {
        log("captain traits/ancillary - " + err)
    }
    try { army.leader.record.loyalty = 6 } catch (err) { }
    // the men march out of the town; the walls stand thinner
    local taken = stripUnits(pick.s, n)
    if (taken < 1) {
        // the garrison emptied between the pick and the muster: nobody marches, nothing is paid
        try { army.unitCount = 0 } catch (err) { }
        try { army.leader.kill() } catch (err) { }
        log("garrison at " + pick.s.name + " emptied before the muster; cancelled")
        return false
    }
    // the silver: the paymaster pays now, the confederacy is paid next season
    emp.money = emp.money - SIGNING
    st.payout = st.payout + SIGNING
    st.bands[label] <- { employer = emp.id, hired = turn, units = taken, strikes = 0 }
    if (emp.id == ::game.localFactionId())
        campaign.raiseEvent(PICTURES.taken, "Swiss Pensioners Take Service",
            "A band of the Confederacy's men has taken service under your banner: pikes out of a poor cantonal purse. " +
            "The " + SIGNING + " florins are paid at the muster, and a pension of " + PENSION + " florins follows for every " +
            "season they serve; when the term is out, the men take the road home.",
            false, -1, -1, [emp.id])
    log("export muster: " + taken + " units out of " + pick.s.name + " to " + emp.name +
        " for " + SIGNING + "f, pension " + PENSION + "f (turn " + turn + ")")
    return true
}

// ---- the pension roll ------------------------------------------------------------------------------

// Next season's signing sum lands, and every serving band draws its pension out of the
// paymaster's treasury. A band whose paymaster is gone, whose captain died, whose term is out,
// or whose pension fell too far in arrears, is mustered off the rolls.
local function payPensions(f, st, turn) {
    if (st.payout > 0) {
        f.money = f.money + st.payout
        log("signing sum reaches the treasury: " + st.payout + "f (turn " + turn + ")")
        st.payout = 0
    }
    local gone = []
    foreach (label, b in st.bands) {
        local emp = campaign.factionById(b.employer)
        if (emp == null || !emp.valid || emp.status != 0) {
            gone.append(label)
            continue
        }
        local cap = campaign.findCharacterByLabel(label)
        if (cap == null || !cap.valid) {
            gone.append(label)
            continue
        }
        if (turn - b.hired >= SERVICE_TERM) {
            disbandBand(cap, b)
            gone.append(label)
            log("the band's term is out; the men take the road home (turn " + turn + ")")
            continue
        }
        if (emp.money >= PENSION) {
            emp.money = emp.money - PENSION
            f.money = f.money + PENSION
        }
        else {
            b.strikes = b.strikes + 1
            if (b.strikes >= ARREARS_LIMIT) {
                disbandBand(cap, b)
                gone.append(label)
                log("the pension fell in arrears; the band goes home unpaid (turn " + turn + ")")
            }
        }
    }
    foreach (label in gone)
        st.bands.$rawdelete(label)
}

// ---- the offer --------------------------------------------------------------------------------------

// A player Confederacy answers in its own time; the answer resolves like a company offer.
local function resolvePending(f, st, turn) {
    if (st.pending == "") return
    local acc = counter("swiss_export_accepted")
    local dec = counter("swiss_export_declined")
    if (acc == 0 && dec == 0) {
        if (turn - st.pendingTurn >= PENDING_TTL) {
            st.pending = ""
            log("the offer lapsed unanswered; the garrisons stand")
        }
        return
    }
    campaign.setEventCounter("swiss_export_accepted", 0)
    campaign.setEventCounter("swiss_export_declined", 0)
    local empName = st.pending
    st.pending = ""
    if (acc > 0) {
        // the offered paymaster first; if his war ended or his coin went, take another
        local emp = campaign.factionByName(empName)
        if (!isRealm(emp) || emp.money < SIGNING)
            emp = pickEmployer()
        if (emp == null) {
            log("no paymaster with coin; the offer comes to nothing")
            return
        }
        if (!doExport(f, emp, st, turn))
            log("the muster fell through (" + empName + ")")
    }
    else
        log("refused; the garrisons stand")
}

// ---- wiring ------------------------------------------------------------------------------------------

::events.on("FactionTurnStart", function(e) {
    local f = e.faction
    if (f == null || !f.valid || f.name != "switzerland" || f.status != 0) return
    try {
        local st = state()
        local turn = campaign.turnNumber
        payPensions(f, st, turn)
        resolvePending(f, st, turn)
        if (f.settlementCount == 0) return
        if (turn < FROM_TURN) return
        if (turn - st.lastExportTurn < COOLDOWN) return
        if (st.pending != "") return
        if (f.money >= THRESHOLD) return
        local nb = 0
        foreach (_label, _b in st.bands) nb++
        if (nb >= MAX_BANDS) return
        local emp = pickEmployer()
        if (emp == null) return
        if (f.id == ::game.localFactionId()) {
            if (counter("scripted_events_disabled") > 0) return
            campaign.setEventCounter("swiss_export_accepted", 0)
            campaign.setEventCounter("swiss_export_declined", 0)
            campaign.raiseEvent(PICTURES.offer, "A Captain Offers His Band",
                "The treasury is down to " + f.money + " florins, and idle soldiers eat whether they are paid or not. " +
                "A captain of the town garrisons offers to march his band abroad: " + emp.name + " would pay " + SIGNING +
                " florins for the muster, and a pension of " + PENSION + " florins for every season the band serves. " +
                "The silver reaches the treasury next season, and one of the towns stands with thinner walls.\n\n" +
                "Accept, and the band takes the road under " + emp.name + "'s banner. Refuse, and the garrisons stand as they are.",
                true, -1, -1, [f.id])
            st.pending = emp.name
            st.pendingTurn = turn
            st.lastExportTurn = turn
            log("offer: a band for " + emp.name + " (turn " + turn + ")")
        }
        else {
            if (doExport(f, emp, st, turn))
                st.lastExportTurn = turn
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// the player answers during his turn; the round's end resolves the offer
::events.on("turnChanged", function(turn) {
    try {
        local f = campaign.factionByName("switzerland")
        if (f == null || !f.valid || f.status != 0) return
        if (f.id != ::game.localFactionId()) return
        resolvePending(f, state(), turn)
    }
    catch (err) {
        log("FAILED (turnChanged) - " + err)
    }
})

log("loaded: swiss pensions, threshold " + THRESHOLD + "f, signing " + SIGNING + "f, pension " + PENSION + "f")
