// The Queen's two crowns (2026-12-09).
//
// How far the campaign is from the purchase of Cyprus: the island kingdom's road to Venice
// is dated, and every stone of it is inside the mod's scripted horizon (the condotta offers
// run to 1497). John II, the descr_strat leader Jean de Lusignan, dies in 1458; 1460 to 1464
// the bastard James takes the throne from his sister Charlotte in a civil war Venice
// bankrolled; in 1468 the Senate resolves to marry the new king to a Venetian; 1472 James II
// weds Caterina Cornaro; 1473 the king dies and the queen rules under the Signoria's
// protection; 1489 Caterina lays down her crown and the island passes to Venice outright.
// At four turns a year: 1472 is turn 96, 1489 is turn 164.
//
// The module carries the two beats that matter on the map. The civil war is not scripted:
// the roster has no Charlotte, and the island's garrisons can fight their own battles.
//
//   THE VENETIAN BRIDE (from 1472). Gates: Cyprus and Venice alive, at peace, Cyprus no
//   one's client. Then the dowry is paid, 6000 florins from the Signoria to the king, the
//   standings rise both ways, and the kingdom enters the Lion's protection: the suzerain
//   stance, the engine's own protectorate, vassal_wars carrying the obligations after it.
//   The Mamluk tribute is untouched: the island went on paying Cairo under Venice, exactly
//   as it had under the Lusignans (if Cairo comes for the tribute, the clientage is what it
//   is, and Venice answers for her island: emergent, and no less historical for it).
//   A player Cyprus is asked, accept the default; a player Venice is asked, decline the
//   default, the dowry is real gold; a refused match never re-offers.
//
//   THE QUEEN DEPARTS (from 1489). Gates: the kingdom still stands, still under the Lion's
//   protection, and is not a played hand. Caterina Cornaro abdicates: the three island
//   regions (Nicosie, Paphos, Corycos) pass to the Signoria with the hcw handover order
//   (residents read first, then the town, then the garrison takes the new colours); any
//   conquests beyond the island stay with the house, so a Cyprus that grew keeps what it
//   won. A player Venice is asked before the crown is accepted. A player Cyprus is never
//   carved: the beat closes unspent, and the island keeps its king as long as he lives.
//
// Popups respect the mod-wide scripted_events_disabled kill switch; asks wait PATIENCE
// turns for an answer and then take the default (the turcoman_hegemony ask machinery).
// Gates: either throne gone close the question without a word.
//
// Lives at <mod>/script/modules/cyprus_fate.nut; auto-loads with tsardoms_main.

const PREFIX = "cf_"                    // saved counters: cf_bride, cf_crown, cf_asked_*, cf_askturn_*
const POPUPS_OFF = "scripted_events_disabled"

const DOWRY = 15000                      // the Cornaro dowry, paid from the Signoria to the king (2026-12-09: 6000 read as far too cheap)
const BRIDE_YEAR = 1472                 // James II weds Caterina Cornaro at Famagusta
const CROWN_YEAR = 1489                 // the queen abdicates and the island passes outright
const PATIENCE = 3                       // turns an unanswered ask waits before its default fires

local CYPRUS = "cyprus"
local VENICE = "venice"

// the island kingdom, the regions that pass with the crown
local ISLANDS = ["Nicosie", "Paphos", "Corycos"]

// the asks: the match has two audiences, the crown has one
local ASKS = [
    { key = "bride_cyprus", name = "CYPRUS_BRIDE",  def = true },    // asked of a player Cyprus: wed
    { key = "bride_venice", name = "VENICE_DOWRY",  def = false },   // asked of a player Venice: pay
    { key = "crown_venice", name = "CYPRUS_CROWN",  def = true },    // asked of a player Venice: take
]

// ---- helpers (the house idioms: turcoman_hegemony, calabria_expedition) ----------------------------

local function log(line) {
    println("cyprus fate: " + line)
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

// ---- the asks (the turcoman_hegemony machinery) ----------------------------------------------------

local function askOf(key) {
    foreach (a in ASKS)
        if (a.key == key) return a
    return null
}

// the match itself: the dowry, the standings, the suzerain stance
local function applyBride(c, accepted) {
    c.setEventCounter(PREFIX + "bride", 1)            // the question closes either way
    if (!accepted) {
        log("bride: the match refused, no re-offer")
        return
    }
    // the gates may have moved under the ask: whoever was asked consented, the rest is checked again
    local cy = faction(c, CYPRUS)
    local ven = faction(c, VENICE)
    if (cy == null || ven == null || cy.settlementCount == 0 || ven.settlementCount == 0) return
    if (atWar(c, cy, ven)) {
        log("bride: a war broke out under the match, no wedding")
        return
    }
    if (isClientOf(c, cy, ven)) {
        log("bride: the kingdom is already under the Lion")
        return
    }
    local ok = false
    try { ok = c.setStance(R.suzerain, cy, ven) } catch (_e) {}
    if (!ok || !isClientOf(c, cy, ven)) {
        log("bride: the suzerain stance refused (the client slot may be taken)")
        return
    }
    cmd(c, "add_money", VENICE + " -" + DOWRY)
    cmd(c, "add_money", CYPRUS + " " + DOWRY)
    try { cy.setStandingTowards(ven, 0.5) } catch (_e) {}
    try { ven.setStandingTowards(cy, 0.4) } catch (_e) {}
    raise(c, {
        name = "CYPRUS_BRIDE_MADE",
        title = "A queen for the last kingdom",
        body = "Caterina Cornaro has landed at Famagusta and married the king of Cyprus, the dowry paid and the kingdom set under the wing of the Lion. The last crusader kingdom of the east is now a Venetian protector in all but name, and Cairo's tribute is paid to the Sultan as it always was.",
        choice = false,
        factions = [CYPRUS, VENICE, "mamluks", "papal_states"],
    })
    log("bride: the Cornaro match made, the dowry " + DOWRY)
}

// the abdication: the island regions pass to the Signoria, the hcw handover order
local function applyCrown(c, accepted) {
    c.setEventCounter(PREFIX + "crown", 1)            // the question closes either way
    if (!accepted) {
        log("crown: the Signoria declines the crown, the queen keeps it")
        return
    }
    local cy = faction(c, CYPRUS)
    local ven = faction(c, VENICE)
    if (cy == null || ven == null || cy.settlementCount == 0 || ven.settlementCount == 0) return
    if (!isClientOf(c, cy, ven)) {
        log("crown: the protection is gone, no crown to take")
        return
    }
    local moved = 0
    foreach (n in ISLANDS) {
        local s = settlementOf(c, n)
        if (s == null || ownerName(s) != CYPRUS) continue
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
                if (rc == null || rc.name != CYPRUS) continue
                try { rec.faction = ven } catch (_e) {}
            }
            moved++
        }
        else
            log("crown: " + n + " refused the handover")
    }
    if (moved == 0) {
        log("crown: nothing left to take")
        return
    }
    raise(c, {
        name = "CYPRUS_ANNEXED",
        title = "The kingdom of Cyprus is Venetian",
        body = "Caterina Cornaro has laid down her crown at Nicosie and sailed for Venice. The kingdom of Cyprus, won with a dowry and kept with a pension, is the Republic's: the Lion holds the wine, the sugar and the cotton of the last crusader island, and Cairo is told with the rest.",
        choice = false,
        factions = [VENICE, "mamluks", "papal_states", "ottoman"],
    })
    log("crown: " + moved + " island regions passed to the Signoria")
}

local function applyAsk(c, key, accepted) {
    if (key == "bride_cyprus" || key == "bride_venice")
        applyBride(c, accepted)
    else if (key == "crown_venice")
        applyCrown(c, accepted)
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
    // 2026-12-12 fix: store turn + 1. A turn-0 ask stored 0, which resolvePending read as
    // "no pending ask" - the player's click was then never applied (commandery.nut's bug).
    c.setEventCounter(PREFIX + "askturn_" + key, turn + 1)
}

local function resolvePending(c, turn) {
    foreach (a in ASKS) {
        // 2026-12-12 fix: asked_* is the pending marker; askturn_* stores turn + 1 (a 0 here is
        // a turn-0 ask from a pre-fix save). The old askturn == 0 guard swallowed turn-0 asks.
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

// ---- the beats --------------------------------------------------------------------------------------

local function brideWatch(c, turn) {
    if (counter(c, PREFIX + "bride") > 0) return
    local year = 0
    try { year = ::game.campaign().year } catch (_e) {}
    if (year < BRIDE_YEAR) return

    local cy = faction(c, CYPRUS)
    local ven = faction(c, VENICE)
    // no king, no Signoria, no match
    if (cy == null || cy.status != 0 || cy.settlementCount == 0 || ven == null || ven.status != 0) {
        c.setEventCounter(PREFIX + "bride", 1)
        log("bride: a throne is empty, the question closed")
        return
    }
    // a war between the two suspends the match; the watch keeps looking
    if (atWar(c, cy, ven)) return
    // already under someone's protection: the question closed
    if (isClientOf(c, cy, ven)) {
        c.setEventCounter(PREFIX + "bride", 1)
        log("bride: the kingdom is already the Lion's")
        return
    }

    // a played Cyprus is asked, never forced
    if (isHuman(cy)) {
        ask(c, "bride_cyprus", "A Venetian bride",
            "The Senate offers the hand of Caterina Cornaro, daughter of a great house of the Signoria, with a dowry of " +
            DOWRY + " florins. A king of the Lusignan line who weds her weds the Lion's protection with her: Venice's fleet, Venice's gold, and Venice's long memory for the island's safety.",
            [CYPRUS], turn)
        c.setEventCounter(PREFIX + "bride", 1)
        return
    }
    // a played Signoria is asked before her gold moves
    if (isHuman(ven)) {
        if (ven.money < DOWRY) return              // she waits until she can pay
        ask(c, "bride_venice", "The Cornaro match",
            "The Senate's plan for the island kingdom can be bought now: a dowry of " + DOWRY +
            " florins marries Caterina Cornaro to the king of Cyprus and puts the Lusignan crown under the Lion's protection. The island already pays Cairo for its throne; with Venice it would answer to no one else.",
            [VENICE], turn)
        c.setEventCounter(PREFIX + "bride", 1)
        return
    }
    // AI to AI: the Signoria pays when she can
    if (ven.money < DOWRY) return
    applyBride(c, true)
}

local function crownWatch(c, turn) {
    if (counter(c, PREFIX + "crown") > 0) return
    local year = 0
    try { year = ::game.campaign().year } catch (_e) {}
    if (year < CROWN_YEAR) return

    local cy = faction(c, CYPRUS)
    local ven = faction(c, VENICE)
    // the kingdom gone: no crown to take, the question closes without a word
    if (cy == null || cy.status != 0 || cy.settlementCount == 0) {
        c.setEventCounter(PREFIX + "crown", 1)
        log("crown: the kingdom is gone, the question closed")
        return
    }
    // a played Cyprus is never carved (the vassal_wars rule)
    if (isHuman(cy)) {
        c.setEventCounter(PREFIX + "crown", 1)
        log("crown: the island is played, its king is its own")
        return
    }
    if (ven == null || ven.status != 0 || ven.settlementCount == 0) {
        c.setEventCounter(PREFIX + "crown", 1)
        log("crown: the Lion is gone, the question closed")
        return
    }
    // only the Lion's own protection abdicates to the Lion
    if (!isClientOf(c, cy, ven)) {
        c.setEventCounter(PREFIX + "crown", 1)
        log("crown: the protection never stood, no crown to take")
        return
    }

    // a played Signoria is asked before the crown is accepted
    if (isHuman(ven)) {
        ask(c, "crown_venice", "The Queen departs",
            "Caterina Cornaro, widow and queen, has asked to lay down her crown and go home to Venice. The Signoria can accept the island kingdom into its own hands: Nicosie, Paphos and Corycos pass to the Republic, the queen pensioned for life. The last Lusignan crown goes home with its queen.",
            [VENICE], turn)
        c.setEventCounter(PREFIX + "crown", 1)
        return
    }
    // AI to AI
    applyCrown(c, true)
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

        if (f.name == CYPRUS || f.name == VENICE) {
            brideWatch(c, turn)
            crownWatch(c, turn)
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

println("cyprus fate: ready (the Cornaro match from " + BRIDE_YEAR + ", the Queen departs from " + CROWN_YEAR + ")")
