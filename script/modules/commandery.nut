// The Hospitaller commandery of Corycos (2026-12-11).
//
// Corycos starts the campaign as the Order's commandery on the Cilician coast, held of the crown
// of Cyprus (the 1360 pledge the brothers never gave up). Two beats live here:
//
//   THE GRANT (from turn 1). No yes/no anymore (2026-12-12 Paul). The crown keeps Corycos only
//   while the king passes the pledge test: "4+ is the minimum to pass, the king fails on
//   0,1,2,3,4" - so the crown holds at Authority 5 or better, and a king who fails hands the
//   town over to the Order outright, with the hcw handover order (residents read first, then
//   the town, then the garrison takes the black) and the CORYCOS_GRANTED word to both courts.
//   Gates: the Order lives (Rhodes stands, no war between the two) and the crown still holds
//   Corycos; otherwise the watch keeps looking. Player and AI kings alike. THE DANGER below
//   stays for the bankrupt crown, the wartime handover and the decayed house.
//
//   THE DANGER (every spring). The grand commandery is property the Order holds of the crown:
//   under a very weak king (Authority < 3) or a bankrupt one (treasury below zero), each spring
//   sweep hands every grand commandery the crown still holds over to the Order, the same
//   handover order, with a word of it to both courts. If the Order itself is gone, the grand
//   commandery decays back to a plain commandery instead (the script owns backward moves).
//   A plain commandery never secedes: the t1 house is the crown's own foundation.
//
//   THE BROTHER (2026-12-12 Paul). Every commandery - plain or grand - raises the Order's general
//   once: the commander takes the field with a foot bodyguard of dismounted knights, when the house
//   is completed and at the spring muster for the pre-built ones. One founder per house: the cmd_
//   counter is never cleared, so a rebuilt house does not raise a second one.
//
// Popups respect the mod-wide scripted_events_disabled kill switch. The ask machinery below
// (resolvePending) now only serves a pre-change save with a pending click: no new ask is ever
// raised, the grant is automatic (2026-12-12).
//
// Lives at <mod>/script/modules/commandery.nut; auto-loads with tsardoms_main.

const PREFIX = "cmd_"                    // saved counters: cmd_grant, cmd_asked_*, cmd_askturn_*
const POPUPS_OFF = "scripted_events_disabled"
const PATIENCE = 3                       // turns an unanswered ask waits before its default fires
const SPRING_TURN = 3                    // turn % 4 == 3, the campaign calendar's spring
const VERY_WEAK = 3                       // FL Authority below this: the crown cannot protect its own
const GRANT_PASS = 5                      // 2026-12-12 Paul: "4+ is the minimum to pass, king fails on 0,1,2,3,4" - at 5+ the crown keeps Corycos, at 4 or below it hands over

// government chain indices (keep synced with export_descr_buildings.txt)
const GRAND_COMMANDERY = "order_grand_commandery"
const ORDER_COMMANDERY = "order_commandery" // 2026-12-12 the brother: the plain house stands on its own name
const ORDER_COMMANDERY_IDX = 10           // order_commandery; a decayed grand house falls back to it

local CYPRUS = "cyprus"
local RHODES = "rhodes"
local CORYCOS = "Corycos"

local ASKS = [
    { key = "grant_cyprus", name = "CORYCOS_GRANT", def = false },   // pre-change saves only (a pending click)
]

// ---- helpers (the cyprus_fate idioms) ----------------------------------------------------------------

local function log(line) {
    println("commandery: " + line)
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

local R = ::Enum.DiplomaticRelation

local function atWar(c, a, b) {
    if (a == null || b == null) return false
    local war = false
    try { war = c.checkStance(R.war, a, b) } catch (_e) {}
    return war == true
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

// ---- the handover (the hcw order: residents read first, then the town, then the garrison) -------------

local function handover(c, s, to, fromName) {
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
    if (!s.changeOwner(to, false)) {
        log("handover: " + s.name + " refused")
        return false
    }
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
        if (rc == null || rc.name != fromName) continue
        try { rec.faction = to } catch (_e) {}
    }
    return true
}

// ---- the grant ----------------------------------------------------------------------------------------

// 2026-12-12: the askOf/ask raisers are gone with the yes/no (see grantWatch). A pre-change
// save with a pending click still resolves through resolvePending below.

local function grantHandover(c) {
    // the gates may have moved under the decision: check them again
    local cy = faction(c, CYPRUS)
    local rh = faction(c, RHODES)
    if (cy == null || rh == null || rh.status != 0) {
        log("grant: a court is gone, no handover")
        return
    }
    local s = settlementOf(c, CORYCOS)
    if (s == null || ownerName(s) != CYPRUS) {
        log("grant: the crown no longer holds Corycos")
        return
    }
    if (atWar(c, cy, rh)) {
        log("grant: a war broke out under the offer, no handover")
        return
    }
    if (!handover(c, s, rh, CYPRUS))
        return
    raise(c, {
        name = "CORYCOS_GRANTED",
        title = "Corycos is the Order's",
        body = "The town of Corycos with its garrison has passed to the Knights of the Hospital. The brothers keep the coast watch against the Turkmen as they have since the old kings pledged it, the commandery answers to the Convent at Rhodes, and the crown keeps its fleet and its island. The Order's property in Cilicia is the Order's own.",
        choice = false,
        factions = [CYPRUS, RHODES, "papal_states"],
    })
    log("grant: Corycos passed to the Order")
}

local function applyGrant(c, accepted) {
    c.setEventCounter(PREFIX + "grant", 1)            // closes either way (pre-change saves only)
    if (!accepted) {
        log("grant: the crown keeps Corycos, no re-offer")
        return
    }
    grantHandover(c)
}

local function applyAsk(c, key, accepted) {
    if (key == "grant_cyprus")
        applyGrant(c, accepted)
}

local function resolvePending(c, turn) {
    foreach (a in ASKS) {
        // 2026-12-12 fix: asked_* is the pending marker. The old askturn == 0 guard swallowed a
        // turn-0 ask forever (click and all); askturn_* now stores turn + 1, and a 0 here means
        // a turn-0 ask from a pre-fix save - the patience clock reads turn + 1 - askturn either way.
        if (counter(c, PREFIX + "asked_" + a.key) == 0) continue
        local askturn = counter(c, PREFIX + "askturn_" + a.key)
        // already answered
        if (counter(c, a.name + "_accepted") > 0 || counter(c, a.name + "_declined") > 0) {
            applyAsk(c, a.key, counter(c, a.name + "_accepted") > 0)
            c.setEventCounter(PREFIX + "asked_" + a.key, 0)   // consumed; never re-applied
            c.setEventCounter(PREFIX + "askturn_" + a.key, 0)
            continue
        }
        if (turn + 1 - askturn < PATIENCE) continue
        log("ask " + a.key + ": no answer in " + PATIENCE + " turns, defaulting")
        applyAsk(c, a.key, a.def)
        c.setEventCounter(PREFIX + "asked_" + a.key, 0)
        c.setEventCounter(PREFIX + "askturn_" + a.key, 0)
    }
}

// 2026-12-12 Paul, corrected same evening: the ask is gone, and the polarity is INVERTED from
// the first cut - a STRONG king keeps the town, a FAILING one hands it over. The king passes at
// Authority 5+ ("4+ is the minimum to pass"); on the fail set 0,1,2,3,4 the town passes to the
// Order outright, player or AI alike. THE DANGER stays for bankruptcy, war and the decayed house.
local function grantWatch(c) {
    if (counter(c, PREFIX + "grant") > 0) return
    local cy = faction(c, CYPRUS)
    // the crown gone: close without a word
    if (cy == null || cy.status != 0) {
        c.setEventCounter(PREFIX + "grant", 1)
        log("grant: the crown is gone, the question closed")
        return
    }
    local auth = 0
    try {
        local r = cy.leader
        if (r != null && r.authority != null) auth = r.authority
    }
    catch (_e) {}
    if (auth >= GRANT_PASS) return             // the king passes: the crown keeps its hold; keep watching
    local s = settlementOf(c, CORYCOS)
    if (s == null || ownerName(s) != CYPRUS) return      // the crown lost the town; the watch keeps looking
    local rh = faction(c, RHODES)
    if (rh == null || rh.status != 0) return             // the Order is gone; the watch keeps looking
    if (atWar(c, cy, rh)) return
    c.setEventCounter(PREFIX + "grant", 1)              // it fires: the beat closes
    log("grant: the king fails the pledge test (Authority " + auth + "), the town passes")
    grantHandover(c)
}

// ---- the danger --------------------------------------------------------------------------------------

local function dangerWatch(c, f) {
    // the crown can still protect its own: nothing moves
    local auth = 0
    try {
        local r = f.leader
        if (r != null && r.authority != null) auth = r.authority
    }
    catch (_e) {}
    if (auth >= VERY_WEAK && f.money >= 0) return

    local rh = faction(c, RHODES)
    for (local i = 0; i < f.settlementCount; i++) {
        local s = null
        try { s = f.settlement(i) } catch (_e) {}
        if (s == null) continue
        local b = null
        try { b = s.buildingOfChain("government") } catch (_e) {}
        if (b == null || b.levelName != GRAND_COMMANDERY) continue
        if (rh == null || rh.status != 0) {
            // the Order is gone: the grand house decays to a plain commandery
            b.level = ORDER_COMMANDERY_IDX
            log("danger: " + s.name + " grand commandery decayed (the Order is gone)")
            continue
        }
        if (!handover(c, s, rh, CYPRUS)) continue
        raise(c, {
            name = "CORYCOS_SEIZED",
            title = "The Order takes its due",
            body = "The crown cannot answer for its debts, and the grand commandery of " + s.name + " has passed to the Knights of the Hospital. What the Order holds of itself it does not give back: the brothers keep the town, the garrison and the coast watch, and the king's writ stops at the commandery gate.",
            choice = false,
            factions = [CYPRUS, RHODES],
        })
        log("danger: " + s.name + " passed to the Order (Authority " + auth + ", treasury " + f.money + ")")
    }
}

// ---- the brother (2026-12-12 Paul: a commandery spawns the Order's general, on foot) ------------------

// Every commandery - plain or grand - raises its commander once, with a foot bodyguard: the
// dismounted knights of the house. Fired when the house is completed and at the spring muster
// for the pre-built ones (the opening turns cover a start-position commandery). One founder
// per settlement: the cmd_ counter is never cleared, so a reload never doubles him and a
// rebuilt house does not raise a second one.
local BROTHER_UNIT = "Dismounted Hospitaller Knights"
local BROTHER_AGE = 40
// 2026-12-12 Paul: the brother wears the habit - a visible Hospitaller trait, the Order's
// strat-map captain model, and a small bundle of fitting virtues, applied at spawn and
// re-applied by upkeep so an older save (traitless, default-model Jean) is caught too.
local BROTHER_TRAIT = "Brother_of_the_Hospital"
local BROTHER_TRAITS = [
    [BROTHER_TRAIT, 1],
    ["GoodCommander", 1],
    ["PublicFaith", 1],
]
local BROTHER_STRAT_MODEL = "rhd_captain"

local function brotherLabel(c, s) {
    for (local n = 0; n < 20; n++) {
        local label = n == 0 ? PREFIX + "brother_" + s.name : PREFIX + "brother_" + s.name + "_" + n
        local rec = null
        try { rec = c.findCharacterByLabel(label) } catch (_e) {}
        if (rec == null)
            return label
    }
    return null
}

// 2026-12-12 Paul: the brother must stand close to his town, not two tiles out. Seed the search
// at the settlement tile itself: the tile carries the garrison army, so findValidTileNear
// returns the nearest free land tile - adjacent to the walls instead of a spiral away from it.
local function landTileNear(s) {
    local t = ::stratMap.findValidTileNear(s.tileX, s.tileY, ::Enum.CharacterType.namedCharacter)
    if (t == null)
        return null
    local tl = ::stratMap.tile(t.x, t.y)
    if (tl == null || !tl.isLand || tl.isImpassable)
        return null
    return t
}

local function spawnBrother(c, f, s, why) {
    local flag = PREFIX + "brother_" + s.name
    if (counter(c, flag) > 0)
        return
    local b = null
    try { b = s.buildingOfChain("government") } catch (_e) {}
    if (b == null || (b.levelName != ORDER_COMMANDERY && b.levelName != GRAND_COMMANDERY))
        return
    local unit = ::units.indexOf(BROTHER_UNIT)
    if (unit < 0) {
        log("brother: no such unit - " + BROTHER_UNIT)
        return
    }
    local label = brotherLabel(c, s)
    if (label == null)
        return
    local sub = -1
    local rh = faction(c, RHODES)
    if (rh != null && rh.valid)
        sub = rh.id                     // the Order's own look, whichever crown holds the town
    local t = landTileNear(s)
    if (t == null) {
        log("brother: no free land tile near " + s.name)
        return
    }
    local army = null
    try {
        army = f.spawnArmy("Jean", "de " + s.name, ::Enum.CharacterType.namedCharacter, label, "",
                           t.x, t.y, BROTHER_AGE, false, sub, unit, 1, 0, 0, -1)
    }
    catch (_e) {}
    if (army == null || army.leader == null) {
        log("brother: spawn refused at " + s.name)
        return
    }
    c.setEventCounter(flag, 1)
    // the habit: visible trait, virtues, and the Order's strat-map model
    local rec = army.leader.record
    foreach (tr in BROTHER_TRAITS) {
        if (!rec.addTrait(tr[0], tr[1]))
            log("brother: trait not applied - " + tr[0])
    }
    if (!army.leader.setStratModel(BROTHER_STRAT_MODEL))
        log("brother: strat model not set - " + BROTHER_STRAT_MODEL)
    log("brother: the commander of " + s.name + " has taken the field (" + why + ")")
}

// 2026-12-12 Paul: catch-up pass for brothers already on the map (an old save's Jean stands two
// tiles out, traitless and in a default model). Every turn per commandery settlement: walk the
// label family, and for each live brother - give the habit if missing, restore the model (no
// readable getter, so re-apply), and pull him back to the town if he drifted further than one
// tile (garrisoned reads distance 0 and is never touched).
local function brotherUpkeep(c, s) {
    for (local n = 0; n < 20; n++) {
        local label = n == 0 ? PREFIX + "brother_" + s.name : PREFIX + "brother_" + s.name + "_" + n
        local rec = null
        try { rec = c.findCharacterByLabel(label) } catch (_e) {}
        if (rec == null)
            break
        local ch = rec.character
        if (ch == null || !ch.valid)
            continue
        if (rec.traitLevel(BROTHER_TRAIT) <= 0) {
            foreach (tr in BROTHER_TRAITS) {
                if (!rec.addTrait(tr[0], tr[1]))
                    log("brother: trait not applied - " + tr[0])
            }
            log("brother: the habit given to the commander of " + s.name)
        }
        if (!ch.setStratModel(BROTHER_STRAT_MODEL))
            log("brother: strat model not set - " + BROTHER_STRAT_MODEL)
        local far = (ch.x > s.tileX ? ch.x - s.tileX : s.tileX - ch.x)
        local dy = (ch.y > s.tileY ? ch.y - s.tileY : s.tileY - ch.y)
        if (far < dy)
            far = dy
        if (far > 1 && !ch.relocate(s.tileX, s.tileY))
            log("brother: could not relocate to " + s.name)
    }
}

local function brotherWatch(c, f) {
    for (local i = 0; i < f.settlementCount; i++) {
        local s = null
        try { s = f.settlement(i) } catch (_e) {}
        if (s != null && s.valid)
            spawnBrother(c, f, s, "the spring muster")
    }
}

// ---- the wire ----------------------------------------------------------------------------------------

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev != null ? ev.faction : null
        if (f == null || !f.valid) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        // the ask is resolved on every faction's turn, the cyprus_fate rule
        resolvePending(c, turn)

        if (f.name == CYPRUS) {
            grantWatch(c)
            if ((turn % 4) == SPRING_TURN)
                dangerWatch(c, f)
        }

        // 2026-12-12 the brother: each spring both Order-holding courts muster their commanders
        // (the opening turns cover a start-position commandery like Corycos), and every turn
        // the habit upkeep pass catches brothers from older saves (traits, model, position).
        if (f.name == CYPRUS || f.name == RHODES) {
            if ((turn % 4) == SPRING_TURN || turn <= 1)
                brotherWatch(c, f)
            for (local i = 0; i < f.settlementCount; i++) {
                local s = null
                try { s = f.settlement(i) } catch (_e) {}
                if (s == null || !s.valid)
                    continue
                local b = null
                try { b = s.buildingOfChain("government") } catch (_e) {}
                if (b != null && (b.levelName == ORDER_COMMANDERY || b.levelName == GRAND_COMMANDERY))
                    brotherUpkeep(c, s)
            }
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// a commandery completed mid-campaign raises its commander at once
::events.on("BuildingCompleted", function(ev) {
    try {
        local s = ev != null ? ev.settlement : null
        if (s == null || !s.valid) return
        local f = (ev.faction != null) ? ev.faction : s.owner
        if (f == null || !f.valid || (f.name != CYPRUS && f.name != RHODES)) return
        spawnBrother(::game.campaign(), f, s, "the house completed")
    }
    catch (err) {
        log("FAILED (BuildingCompleted) - " + err)
    }
})

println("commandery: ready (the Corycos grant under a failing king, the spring seizure watch, the brother muster)")
