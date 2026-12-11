// The Calabrian expedition (2026-12-09).
//
// Rene of Anjou's claim on Naples is the anjou plan's whole war aim (ai_focus.nut insists
// trinacria until 1480, the year Rene dies), but the claim never goes anywhere on its own:
// the two houses are not at war at turn 0, and the AI does not declare trans-sea wars
// against a 26-town kingdom. The historical beat is scripted here instead: Jean de
// Calabre's 1460 expedition, sailed from Marseille with the Angevin war chest, riding the
// barons' rising against the new king Ferrante (Fernando Trastamara, Alfonso's heir).
//
// Timing: 1459 when Alfonso is already dead (the succession crisis is the revolt's hour);
// if Alfonso still stands through 1459 the beat fires in 1460 regardless.
//
// The beat is a fuse, not a railroad. It declares the war, moves the duke to the coast,
// gives him his expedition (stack, war chest and a seeded fleet at Marseille), and raises
// two hosts of the barons (Campania and Apulia, slave). No attack orders are issued
// anywhere: the ai_focus plan and the naval planner carry the crossing, and a player on
// either crown keeps full control of his own armies.
//
// A trinacria player never sees this beat: his campaign has its own scripted invasion
// (campaign_script.txt, ANGEVIN_INVASION at turn 49, Jean and Centelles as slave stacks at
// Napoli's walls). The watch defers to it and closes.
//
// Endings, watched every round once the fleet has sailed:
//   - Napoli passes to anjou: THE ANGEVIN RESTORATION (the claim is won)
//   - the duke dies with the claim still unsatisfied: THE CLAIM IS BROKEN
// Gates: anjou, trinacria and Jean de Calabre must all stand; Napoli already Angevin, or
// either crown gone, closes the question without popups.
//
// Lives at <mod>/script/modules/calabria_expedition.nut.

const PREFIX = "calabria_"                     // saved counters: calabria_done, calabria_sailed, ...
const POPUPS_OFF = "scripted_events_disabled"  // mod-wide popup kill switch (historical_spawns)

const JEAN_LABEL = "Jean_de_Calabre1"
const ALFONSO_LABEL = "Alfonso_V1"

// the duke's muster: the French core of the 1460 expedition plus one condotta of Italian exiles
local EXPEDITION_UNITS = [
    ["French Knights", 2],
    ["French Pikemen", 2],
    ["French Spearmen", 2],
    ["French Arquebusiers", 1],
    ["Mounted Crossbowmen", 1],
    ["Condottieri Heavy Cavalry", 1],
]

// the fleet seeded at Marseille: the ships the naval planner fills with the expedition
local EXPEDITION_FLEET = [
    ["galley", 2],
    ["light galley", 1],
]

// the barons' rising: one host in Campania (Salerno), one in Apulia (Taranto) - the feudal
// levee that opened the kingdom to the duke, not a peasant rabble. Unit entries are
// [name, count, armour, weapon] as in hungarian_civil_war's army tables.
local REVOLT_HOSTS = [
    {
        name = "Centelles", age = 42, settlement = "Salerno",      // Antonio Centelles, the exiled marquis of Crotone
        units = [["Italian Pavise Spearmen", 2, 0, 0], ["Italian Spear Militia", 2, 0, 0],
                 ["Italian Crossbow Militia", 2, 0, 0], ["Doppisoldi Longswordsmen", 1, 0, 0],
                 ["Condottieri Heavy Cavalry", 1, 0, 0]],
    },
    {
        name = "Leonessa", age = 45, settlement = "Taranto",      // Giovanni della Leonessa, the barons' captain
        units = [["Italian Pavise Spearmen", 2, 0, 0], ["Italian Spear Militia", 2, 0, 0],
                 ["Italian Crossbow Militia", 2, 0, 0], ["Lanzelonghe Militia", 1, 0, 0],
                 ["Condottieri Heavy Cavalry", 1, 0, 0]],
    },
]

// ---- helpers (house idioms: historical_spawns, hungarian_civil_war) --------------------------------

local function log(line) {
    println("calabria: " + line)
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

local function localName() {
    local f = null
    try { f = ::game.localFaction() } catch (_e) {}
    if (f == null || !f.valid) return ""
    return f.name
}

local function condHolds(cond) {
    return ::legacy.cond(::game.campaign(), cond)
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

local function raise(c, ev) {
    local ids = []
    foreach (n in ev.factions) {
        local f = faction(c, n)
        if (f != null) ids.append(f.id)
    }
    if (ids.len() == 0) {
        c.setEventCounter(ev.name, 1)
        return
    }
    if (counter(c, POPUPS_OFF) > 0) {
        c.setEventCounter(ev.name, 1)
        return
    }
    c.raiseEvent(ev.name, ev.title, ev.body, false, -1, -1, ids)
}

// a free land tile within three rings of the settlement (client_ruler.nut's landTileNear)
local function landTileNear(s) {
    for (local r = 1; r <= 3; r++)
        for (local dx = -r; dx <= r; dx++)
            for (local dy = -r; dy <= r; dy++) {
                if (dx != r && dx != -r && dy != r && dy != -r)
                    continue
                local tl = ::stratMap.tile(s.tileX + dx, s.tileY + dy)
                if (tl == null || !tl.isLand || tl.isImpassable)
                    continue
                local t = ::stratMap.findValidTileNear(s.tileX + dx, s.tileY + dy, ::Enum.CharacterType.namedCharacter)
                if (t == null)
                    continue
                local tt = ::stratMap.tile(t.x, t.y)
                if (tt != null && tt.isLand)
                    return t
            }
    return null
}

// a rebel host for the slave faction, the baronial-army pattern from hungarian_civil_war
local function spawnHost(c, h, t) {
    local f = faction(c, "slave")
    if (f == null) {
        log("host: the slave faction is not there for " + h.name)
        return null
    }
    local unitIndex = ::units.indexOf(h.units[0][0])
    local army = f.spawnArmy(h.name, "", ::Enum.CharacterType.namedCharacter, "", "",
                             t.x, t.y, h.age, false, -1,
                             unitIndex, h.units[0][1], h.units[0][3], h.units[0][2], -1)
    if (army == null) {
        log("host: spawnArmy refused for " + h.name + " at " + t.x + "," + t.y)
        return null
    }
    local rec = army.leader.record
    foreach (tr in [["GoodCommander", 1], ["ReligionStarter", 1]]) {
        if (!rec.addTrait(tr[0], tr[1]))
            log("host: trait not applied - " + tr[0] + " on " + h.name)
    }
    for (local i = 1; i < h.units.len(); i++) {
        local u = h.units[i]
        if (army.createUnit(u[0], u[1], u[2], u[3], -1) == null)
            log("host: unit not created - " + u[0] + " on " + h.name)
    }
    return army
}

// ---- the fuse --------------------------------------------------------------------------------------

local function expeditionWatch(c, turn) {
    if (counter(c, PREFIX + "done") > 0) return
    local year = 0
    try { year = ::game.campaign().year } catch (_e) {}
    if (year < 1459) return

    // a trinacria player has his own scripted invasion (campaign_script ANGEVIN_INVASION);
    // a save that already saw it carries the historic_event counter
    if (localName() == "trinacria" || counter(c, "ANGEVIN_INVASION") > 0) {
        c.setEventCounter(PREFIX + "done", 1)
        log("expedition: the trinacria crown has its own scripted invasion - closed")
        return
    }

    local anj = faction(c, "anjou")
    local tri = faction(c, "trinacria")
    if (anj == null || anj.status != 0) {
        c.setEventCounter(PREFIX + "done", 1)
        log("expedition: anjou is gone, the claim dies in Aix")
        return
    }
    if (tri == null || tri.status != 0) {
        c.setEventCounter(PREFIX + "done", 1)
        log("expedition: trinacria is gone, there is no throne to claim")
        return
    }
    if (!condHolds("I_CharacterExists " + JEAN_LABEL)) {
        c.setEventCounter(PREFIX + "done", 1)
        log("expedition: the duke of Calabria is dead, the fleet never sails")
        return
    }
    // 1459 wants the succession crisis: the beat waits for Alfonso's death, but not past 1460
    if (year == 1459 && condHolds("I_CharacterExists " + ALFONSO_LABEL)) return

    // the fuse is lit: once, whatever the ending
    c.setEventCounter(PREFIX + "done", 1)
    local nap = settlementOf(c, "Napoli")
    if (ownerName(nap) == "anjou") {
        log("expedition: Napoli is already the duke's - no fleet sails")
        return
    }

    // the war of the claim
    local warOk = true
    try { c.setStance(::Enum.DiplomaticRelation.war, anj, tri) } catch (_e) { warOk = false }
    try { c.setStance(::Enum.DiplomaticRelation.war, tri, anj) } catch (_e) { warOk = false }
    if (warOk) log("expedition: the claim is declared - anjou and trinacria at war (year " + year + ")")

    // the war chest
    cmd(c, "add_money", "anjou 12000")

    // the muster: the duke rides to Marseille, the stack forms on him
    local mrs = settlementOf(c, "Marseille")
    local t = mrs != null ? landTileNear(mrs) : null
    if (t != null) {
        cmd(c, "move_character", JEAN_LABEL + ", " + t.x + ", " + t.y)
        log("expedition: the duke marches to Marseille (" + t.x + "," + t.y + ")")
    }
    else log("expedition: no tile near Marseille - the duke musters where he stands")
    foreach (u in EXPEDITION_UNITS)
        cmd(c, "create_unit", JEAN_LABEL + ", " + u[0] + ", num " + u[1] + ", exp 1, arm 0, wep 0")

    // the fleet at the port
    if (mrs != null)
        foreach (s in EXPEDITION_FLEET)
            cmd(c, "create_unit", "Marseille, " + s[0] + ", num " + s[1] + ", exp 0, arm 0, wep 0")

    // the barons' rising
    foreach (h in REVOLT_HOSTS) {
        local s = settlementOf(c, h.settlement)
        local tl = s != null ? landTileNear(s) : null
        if (tl == null) {
            log("expedition: no land tile near " + h.settlement + " - " + h.name + "'s host skipped")
            continue
        }
        if (spawnHost(c, h, tl) != null)
            log("expedition: " + h.name + "'s host rises at " + h.settlement + "'s gates (" + tl.x + "," + tl.y + ")")
    }

    raise(c, {
        name = "CALABRIAN_EXPEDITION",
        title = "The Calabrian Expedition",
        body = "The barons of the kingdom rise against King Ferrante and call on the house of Anjou: Jean, duke of Calabria, takes his father's claim across the sea. The war chest is opened, the fleet musters at Marseille, and two hosts of the king's own barons rise in Campania and Apulia. Naples will be Angevin, or the claim dies on the strand.",
        factions = ["anjou", "trinacria", "papal_states"],
    })
    c.setEventCounter(PREFIX + "sailed", 1)
    log("expedition: the fleet has sailed (year " + year + ")")
}

// ---- the endings (watched every round once the fleet is out) ---------------------------------------

local function resolutionWatch(c, turn) {
    if (counter(c, PREFIX + "sailed") == 0) return

    // the restoration: Napoli in Angevin hands
    if (counter(c, PREFIX + "restored") == 0) {
        local nap = settlementOf(c, "Napoli")
        if (ownerName(nap) == "anjou") {
            c.setEventCounter(PREFIX + "restored", 1)
            raise(c, {
                name = "ANGEVIN_RESTORATION",
                title = "The Angevin Restoration",
                body = "Naples is Angevin again. The duke of Calabria sits in his father's kingdom, and the barons who rose for him hold their fiefs of the house of Anjou. The feud of the Sicilian Vespers is settled in Rene's favour at last.",
                factions = ["anjou", "trinacria", "papal_states", "milan", "florence"],
            })
            log("expedition: the restoration - Napoli is the duke's (turn " + turn + ")")
            return
        }
    }

    // the broken claim: the duke dead with the claim unsatisfied
    if (counter(c, PREFIX + "restored") == 0 && counter(c, PREFIX + "broken") == 0) {
        if (!condHolds("I_CharacterExists " + JEAN_LABEL)) {
            c.setEventCounter(PREFIX + "broken", 1)
            raise(c, {
                name = "ANGEVIN_CLAIM_BROKEN",
                title = "The Claim Is Broken",
                body = "Jean, duke of Calabria, is dead, and with him the expedition's sword. The barons make their peace with the king or die on their walls, and Rene's claim on Naples goes back to being a title on parchment.",
                factions = ["anjou", "trinacria", "papal_states"],
            })
            log("expedition: the claim is broken - the duke is dead (turn " + turn + ")")
        }
    }
}

// ---- the wire --------------------------------------------------------------------------------------

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev != null ? ev.faction : null
        if (f == null || !f.valid) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        resolutionWatch(c, turn)
        if (f.name == "anjou")
            expeditionWatch(c, turn)
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})
