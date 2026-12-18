// The Queen's two crowns (2026-12-09).
//
// How far the campaign is from the purchase of Cyprus: the island kingdom's road to Venice
// is dated, and every stone of it is inside the mod's scripted horizon (the condotta offers
// run to 1497). John II, the descr_strat leader Jean de Lusignan, dies in 1458; 1460 to 1464
// the bastard James takes the throne from his sister Charlotte in a civil war Venice
// bankrolled; in 1468 the Senate resolves to marry the new king to a Venetian; 1472 James II
// weds Caterina Cornaro; 1473 the king dies and the queen rules under the Signoria's
// protection; 1489 Caterina lays down her crown and the island passes to Venice outright.
// At four turns a year: 1460 is turn 48, 1472 is turn 96, 1489 is turn 164.
//
// The module carries the three beats that matter on the map. The civil war IS scripted now
// (2026-12-14, Paul): the roster still has no Charlotte - the sides are courts and stances,
// not shadow factions, and the island's garrisons still fight their own battles.
//
//   THE BASTARD'S WAR (from 1460). The old king is dead and the crown is contested: James the
//   bastard, the archbishop of Nicosia, against his sister Queen Charlotte - Cairo's fleet
//   behind him, the West's gold behind her. A played Cyprus is asked whose crown it crowns
//   (default: the bastard, the 1460 way); a played Venice is asked to back the queen with
//   troops; a played Mamluks to back the bastard with the Sultan's fleet. The bastard's win
//   is history: the tribute stands, and the two beats below follow as written. The queen's
//   win turns the island west (2026-12-14, Paul): the Cairo tribute is repudiated - the war
//   comes on the next Cyprus turn, the mamluk_tribute machinery - and where the Signoria
//   backed her the kingdom becomes a VENETIAN CLIENT at once, the Lion's crown decades early;
//   the Sultan's expedition lands to punish it (a scripted mini-invasion, skipped for a played
//   Cairo), the Lion's expedition lands to hold it, and the Cornaro match never comes (the
//   House of Savoy keeps its queen). A Venice that backed a queen who lost lands its
//   expedition as an enemy: the Signoria will not have Cairo's bastard on the island throne.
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
//   THE QUEEN DEPARTS (from 1489, or whenever the line runs out of heirs - 2026-12-14, Paul:
//   the takeover is heir-conditional). Gates: the kingdom still stands, still under the Lion's
//   protection, and is not a played hand. Caterina Cornaro abdicates: every island region the
//   house still holds (Nicosie, Paphos, Corycos, and Kolossi or Famagusta when the house won
//   them - 2026-12-14) passes to the Signoria with the hcw handover order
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
const CIVIL_WAR_YEAR = 1460            // the bastard lands: the crown contested, Cairo against the West
const TRIBUTE = "cyprus_tribute_active" // mamluk_tribute's own counter: 0 = repudiated, and the war comes
const PATIENCE = 3                       // turns an unanswered ask waits before its default fires

local CYPRUS = "cyprus"
local VENICE = "venice"

// the island kingdom, the regions that pass with the crown: the whole island, conquests on it
// included. 2026-12-14: Kolossi and Famagusta added - a Cyprus that took Kolossi from the Order
// kept it at the crown and survived as a one-town faction; the beat only hands what the house
// still holds, so a Genoese Famagusta or a Hospitaller Kolossi are untouched by it.
local ISLANDS = ["Nicosie", "Paphos", "Corycos", "Kolossi", "Famagusta"]

// the asks: the war has three audiences, the match two, the crown one
local ASKS = [
    { key = "war_cyprus",  name = "CYPRUS_BASTARD",   def = true },    // asked of a player Cyprus: accept = the bastard, Cairo's man; decline = Queen Charlotte, the West's
    { key = "war_venice",  name = "VENICE_CHARLOTTE", def = true },    // asked of a player Venice: back the queen with troops
    { key = "war_mamluks", name = "MAMLUKS_BASTARD",  def = true },    // asked of a player Mamluks: back the bastard with the Sultan's fleet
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

// ---- the bastard's war (2026-12-14) -----------------------------------------------------------------

// the answer a settled ask left behind, by its event name: true accepted, false declined, null none
local function answerOf(c, name) {
    if (counter(c, name + "_accepted") > 0) return true
    if (counter(c, name + "_declined") > 0) return false
    return null
}

// an island town the house still holds: the war is fought over the island itself
local function islandSeatOf(c) {
    foreach (n in ISLANDS) {
        local s = settlementOf(c, n)
        if (s != null && ownerName(s) == CYPRUS) return s
    }
    return null
}

// the rings around a town, the client_ruler way: findValidTileNear can answer a sea tile
local function landTileNear(s) {
    for (local r = 1; r <= 3; r++)
        for (local dx = -r; dx <= r; dx++)
            for (local dy = -r; dy <= r; dy++) {
                if (dx != r && dx != -r && dy != r && dy != -r)
                    continue
                local tl = null
                try { tl = ::stratMap.tile(s.tileX + dx, s.tileY + dy) } catch (_e) {}
                if (tl == null || !tl.isLand || tl.isImpassable)
                    continue
                local t = null
                try { t = ::stratMap.findValidTileNear(s.tileX + dx, s.tileY + dy, ::Enum.CharacterType.namedCharacter) } catch (_e) {}
                if (t == null)
                    continue
                local tt = null
                try { tt = ::stratMap.tile(t.x, t.y) } catch (_e) {}
                if (tt != null && tt.isLand)
                    return t
            }
    return null
}

// an expedition lands: the commander with his bodyguard, then the rest of the stack
local function expedition(c, owner, first, last, label, bodyguard, extras, near) {
    local f = faction(c, owner)
    if (f == null) {
        log("war: " + owner + " is gone, the expedition stays home")
        return false
    }
    local t = landTileNear(near)
    if (t == null) {
        log("war: no free land tile near " + near.name + ", " + owner + "'s expedition stays home")
        return false
    }
    local ui = -1
    try { ui = ::units.indexOf(bodyguard) } catch (_e) {}
    if (ui < 0) {
        log("war: " + bodyguard + " unknown to the EDU, " + owner + "'s expedition stays home")
        return false
    }
    local army = null
    try { army = f.spawnArmy(first, last, ::Enum.CharacterType.namedCharacter, label, "", t.x, t.y, 35, false, -1, ui, 1, 0, 0, -1) } catch (_e) {}
    if (army == null) {
        log("war: spawnArmy refused for " + first + " near " + near.name)
        return false
    }
    foreach (u in extras) {
        local made = null
        try { made = army.createUnit(u, 1, 0, 0, -1) } catch (_e) {}
        if (made == null)
            log("war: " + u + " refused for the " + owner + " expedition")
    }
    log("war: the " + owner + " expedition landed near " + near.name)
    return true
}

// the fork settles: whose crown the island crowns, and what the great powers do about it
local function settleWar(c) {
    c.setEventCounter(PREFIX + "war", 1)
    local seat = islandSeatOf(c)
    if (seat == null) {
        log("war: the island slipped the house's hold, no crown to take")
        return
    }
    local cy = faction(c, CYPRUS)
    local ven = faction(c, VENICE)
    local venBacked = counter(c, PREFIX + "war_asked_ve") > 0 && answerOf(c, "VENICE_CHARLOTTE") == true
    local mamPlayed = counter(c, PREFIX + "war_asked_ma") > 0

    // the crown's own court decides first: a played Cyprus answers for its throne.
    // An unplayed court falls to whoever's candidate came with troops: the queen wins only
    // where the Signoria actively backed her; every other road is the bastard's, history's.
    local side = "james"
    if (counter(c, PREFIX + "war_asked_cy") > 0) {
        if (answerOf(c, "CYPRUS_BASTARD") == false)
            side = "charlotte"
    }
    else if (venBacked)
        side = "charlotte"

    if (side == "james") {
        c.setEventCounter(PREFIX + "war_side", 1)
        // a Signoria that backed a queen who lost will not have Cairo's bastard on the throne:
        // the West's expedition lands as an enemy, the Lion's own war
        if (venBacked && ven != null) {
            local ok = false
            try { ok = c.setStance(R.war, ven, cy) } catch (_e) {}
            if (ok)
                expedition(c, VENICE, "Nicolo", "Contarini", PREFIX + "war_venice", "Excusati Guard",
                    ["Italian Spear Militia", "Italian Spear Militia", "Italian Spear Militia", "Stradiots", "Stradiots"], seat)
            else
                log("war: the Signoria's war declaration refused")
        }
        raise(c, {
            name = "CYPRUS_BASTARD_WON",
            title = "The Bastard is King",
            body = "James the bastard has taken his sister's crown and crowned himself James II: Cairo's man still, the tribute still flowing to the Sultan as it always has. The queen's party is broken or fled and the West looked away, and the island waits for the bride the Signoria will send when the bastard asks for one.",
            choice = false,
            factions = [CYPRUS, VENICE, "mamluks", "papal_states"],
        })
        log("war: the bastard is king (venice backed: " + (venBacked ? "yes" : "no") + ")")
    }
    else {
        c.setEventCounter(PREFIX + "war_side", 2)
        // the House of Savoy keeps its queen: the Cornaro match never comes
        c.setEventCounter(PREFIX + "bride", 1)
        // where the Signoria backed her, the kingdom becomes the Lion's client at once
        if (venBacked && ven != null) {
            local ok = false
            try { ok = c.setStance(R.suzerain, cy, ven) } catch (_e) {}
            if (ok && isClientOf(c, cy, ven)) {
                try { cy.setStandingTowards(ven, 0.5) } catch (_e) {}
                try { ven.setStandingTowards(cy, 0.4) } catch (_e) {}
                expedition(c, VENICE, "Nicolo", "Contarini", PREFIX + "war_venice", "Excusati Guard",
                    ["Italian Spear Militia", "Italian Spear Militia", "Italian Spear Militia", "Stradiots", "Stradiots"], seat)
            }
            else
                log("war: the suzerain stance refused (the client slot may be taken)")
        }
        // the tribute repudiated: Cairo's war comes on the next Cyprus turn (mamluk_tribute's own machinery)
        c.setEventCounter(TRIBUTE, 0)
        // the Sultan's punishment lands: a scripted mini-invasion, never forced on a played Cairo
        if (!mamPlayed)
            expedition(c, "mamluks", "Janim", "ibn Inal", PREFIX + "war_mamluks", "Khassakiyya",
                ["Amiri Mamluks", "Amiri Mamluks", "Askar al-Sham", "Askar al-Sham", "Askar al-Sham"], seat)
        raise(c, {
            name = "CYPRUS_CHARLOTTE_WON",
            title = "The Queen Holds",
            body = "Queen Charlotte holds her father's crown: the bastard's party is broken, and the island turns west. The tribute to Cairo is repudiated - liberation is bought with a war, and the Sultan's fleet will come for it - and where the Signoria backed her, the Lion's protection stands over the kingdom. The Cornaro match will never come now: the House of Savoy keeps its queen.",
            choice = false,
            factions = [CYPRUS, VENICE, "mamluks", "papal_states", "rhodes"],
        })
        log("war: the queen holds (venice backed: " + (venBacked ? "yes" : "no") + ", the tribute repudiated)")
    }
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
    local cy = faction(c, CYPRUS)
    local year = 0
    try { year = ::game.campaign().year } catch (_e) {}
    // 2026-12-14 Paul: the takeover is heir-conditional as well as dated - a Lusignan line with
    // no heir left to inherit abdicates to the Lion whenever the line ends, not only in 1489
    local heirsGone = false
    try { heirsGone = cy != null && cy.heir == null } catch (_e) {}
    if (year < CROWN_YEAR && !heirsGone) return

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
            "Caterina Cornaro, widow and queen, has asked to lay down her crown and go home to Venice. The Signoria can accept the island kingdom into its own hands: every town the house holds on Cyprus passes to the Republic, the queen pensioned for life. The last Lusignan crown goes home with its queen.",
            [VENICE], turn)
        c.setEventCounter(PREFIX + "crown", 1)
        return
    }
    // AI to AI
    applyCrown(c, true)
}

local function warWatch(c, turn) {
    if (counter(c, PREFIX + "war") > 0) return
    local year = 0
    try { year = ::game.campaign().year } catch (_e) {}
    if (year < CIVIL_WAR_YEAR) return

    local cy = faction(c, CYPRUS)
    // the kingdom gone, or the island not the house's: no crown worth a war
    if (cy == null || cy.status != 0 || cy.settlementCount == 0 || islandSeatOf(c) == null) {
        c.setEventCounter(PREFIX + "war", 1)
        log("war: the island is not the house's to fight over, the question closed")
        return
    }

    if (counter(c, PREFIX + "war_fired") == 0) {
        // the asks go out once, to whichever of the three thrones is played
        if (isHuman(cy)) {
            ask(c, "war_cyprus", "The Bastard's War",
                "The old king is dead and his bastards do not wait: James the bastard, the archbishop of Nicosia, claims the crown his sister Charlotte was born to wear, and Cairo's fleet can carry him to it as Cairo's gold has carried the tribute away. The queen's party looks west: Savoy's duke, the Pope's gold, Venice's ships. Accept, and the island weds itself to Cairo; decline, and the queen turns it west, tribute and all.",
                [CYPRUS], turn)
            c.setEventCounter(PREFIX + "war_asked_cy", 1)
        }
        local ven = faction(c, VENICE)
        if (isHuman(ven)) {
            ask(c, "war_venice", "The Queen's Cause",
                "Cyprus has its civil war: the bastard James against Queen Charlotte, Cairo's fleet against the West's gold. The Signoria can back the queen with troops - galleys, Italian spears, Stradiots - and win an island's friendship for the Republic, a client crown at Cairo's doorstep. Accept, and the Lion's men sail for Charlotte; decline, and the West looks away as it always has.",
                [VENICE], turn)
            c.setEventCounter(PREFIX + "war_asked_ve", 1)
        }
        local mam = faction(c, "mamluks")
        if (isHuman(mam)) {
            ask(c, "war_mamluks", "The Bastard's Claim",
                "James the bastard claims his sister's crown, and he asks the Sultan for what his party cannot raise: ships, swords and Cairo's blessing - the 1460 way, thrones delivered as tribute is owed. Accept, and the Sultan's expedition carries the bastard to the tributary island's throne; decline, and the crown falls to whoever's party is stronger on the ground.",
                ["mamluks"], turn)
            c.setEventCounter(PREFIX + "war_asked_ma", 1)
        }
        c.setEventCounter(PREFIX + "war_fired", 1)
        // three AI courts: history takes its course at once, the bastard is king
        if (counter(c, PREFIX + "war_asked_cy") == 0 && counter(c, PREFIX + "war_asked_ve") == 0 && counter(c, PREFIX + "war_asked_ma") == 0)
            settleWar(c)
        return
    }
    // asks are out: settle when every fired one is consumed (answered, or defaulted by PATIENCE)
    local done = true
    if (counter(c, PREFIX + "war_asked_cy") > 0 && counter(c, PREFIX + "asked_war_cyprus") > 0) done = false
    if (counter(c, PREFIX + "war_asked_ve") > 0 && counter(c, PREFIX + "asked_war_venice") > 0) done = false
    if (counter(c, PREFIX + "war_asked_ma") > 0 && counter(c, PREFIX + "asked_war_mamluks") > 0) done = false
    if (done)
        settleWar(c)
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

        if (f.name == CYPRUS || f.name == VENICE || f.name == "mamluks") {
            brideWatch(c, turn)
            crownWatch(c, turn)
            warWatch(c, turn)
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

println("cyprus fate: ready (the Bastard's War from " + CIVIL_WAR_YEAR + ", the Cornaro match from " + BRIDE_YEAR + ", the Queen departs from " + CROWN_YEAR + " or the line's end)")
