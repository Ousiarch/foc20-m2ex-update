// Historical character spawns (moved out of campaign_script.txt 7 Dec 2026).
//
// The single home for date-gated historical character spawns. The first three entries are the
// young priests the old I_TurnNumber monitors spawned (originals in campaign_script.txt.pre_hist_spawns.bak,
// pointer comment left at the old site):
//   Giuliano della Rovere  genoa    turn 40   WARRIOR_POPE_RISING
//   Giovanni de' Medici    florence turn 172  GIOVANNI_MEDICI_RISING
//   Ippolito d'Este        ferrara  turn 184  IPPOLITO_ESTE_RISING
// Turn numbers include the +4 (one year at 4 turns/year) shift that keeps the birth years right
// after the age-14 -> age-15 fix; turn 40 = 1458, turn 172 = 1490, turn 184 = 1493.
//
// How it works:
//   - every entry is checked at its own faction's FactionTurnStart, from round `turn` on
//   - `condition` is a campaign-script condition line, evaluated verbatim
//   - when it holds: faction:createCharacter makes the agent, traits and ancillaries are applied
//     to his record, the historic event is raised, and a done counter (hs_done_<key>, saved with
//     the campaign) is set so it never fires twice
//   - saves from before the move: if the old monitor already fired, its historic_event bumped the
//     event counter of event.name; that seeds the done counter, so nobody spawns twice. If the
//     monitor never fired (the age-14 monitors did not build at all), the spawn fires on the
//     next round of the faction - late, but on the map
//   - unlike the old one-shot monitors a missed spawn is NOT lost: if the condition did not hold
//     in round `turn` (faction dead or landless), the entry retries every round until it does
//
// Deliberate differences to the campaign_script monitors:
//   - the spawn lands at the faction's own turn start, so the character is alive for its whole
//     round, not at the monitor's evaluation point
//   - traits are applied first, ancillaries after (the old give_trait/give_ancillary interleaving
//     had no effect on the outcome)
//   - the popup respects the mod's scripted_events_disabled counter; the spawn itself does not
//   - raiseEvent takes literal title/body strings, it does not look up event_strings.txt keys -
//     the old monitors had no text entries there anyway (the popups showed raw keys). Edit
//     title/body below.
//   - the popup goes only to the factions named in event.factions that are alive; if none are,
//     no popup is raised but the event counter is still set (raiseEvent with an empty list means
//     "everybody", which the monitor never meant)
//
// Adding more spawns: copy an entry. `type` is a descr_character.txt title ("priest", "spy",
// "diplomat", "named character"). For generals WITH units use faction:spawnArmy(name, lastName,
// characterType, label, portrait, x, y, age, family, subFaction, unitIndex, experience,
// weaponUpgrade, armourUpgrade, soldiers) - same table shape, extend spawn() when the first such
// entry arrives.
//
// Since 2026-12-07 this module also hosts the scripted Battle of Piombino sequence (see the
// section below): the turn-0 siege order, the relief attack and the aftermath, all issued
// through ::game.runScriptCommand.
//
// Lives at <mod>/script/modules/historical_spawns.nut.

const PREFIX = "hs_done_"           // done counters: hs_done_<key>, saved with the campaign
const POPUPS_OFF = "scripted_events_disabled"   // mod-wide popup kill switch (bank_loans, merc companies)

// ---- the spawn table --------------------------------------------------------------------------------

local SPAWNS = [
    {
        key = "giuliano_della_rovere",        // future Pope Julius II, b. 1443 near Savona
        turn = 40,
        faction = "genoa",
        condition = "I_NumberOfSettlements genoa > 0",
        type = "priest",
        age = 15,
        name = "Giuliano",
        lastName = "della_Rovere",
        portrait = "",
        x = 83,
        y = 332,
        traits = [
            ["Biography_Julius_II", 1],
            ["Ethnic_Ligurian", 1],
            ["NaturalPriestSkill", 2],
            ["StrongFaith", 2],
            ["Warmonger", 2],
            ["EthnoDetermined", 1],
        ],
        ancillaries = null,
        event = {
            name = "WARRIOR_POPE_RISING",
            title = "A Warrior Pope Rises",
            body = "Giuliano della Rovere, the ambitious Ligurian nephew of the late Pope Sixtus, has taken holy orders at Genoa. Learned, worldly and fond of the sword, he has Rome in his eye.",
            factions = ["florence", "genoa", "milan", "venice", "ferrara", "trinacria"],
        },
    },
    {
        key = "giovanni_medici",             // future Pope Leo X, b. 1475
        turn = 172,
        faction = "florence",
        condition = "I_SettlementOwner Firenze = florence",
        type = "priest",
        age = 15,
        name = "Giovanni",
        lastName = "Medici",
        portrait = "",
        x = 111,
        y = 322,
        traits = [
            ["Biography_Giovanni_Medici", 1],
            ["Ethnic_Florentine", 1],
            ["Royal_Blood_Florentine", 1],
            ["NaturalPriestSkill", 2],
            ["StrongFaith", 2],
            ["Warmonger", 2],
            ["ExpensiveTastes", 3],
            ["EthnoDetermined", 1],
            ["Anti_Level", 1],
        ],
        ancillaries = ["House_Florence_1_Medici"],
        event = {
            name = "GIOVANNI_MEDICI_RISING",
            title = "A Medici Takes Orders",
            body = "Giovanni de' Medici, son of Lorenzo the Magnificent, enters the Church at Florence. The Medici bank will see to his career.",
            factions = ["florence", "genoa", "milan", "venice", "ferrara", "trinacria"],
        },
    },
    {
        key = "ippolito_d_este",             // Cardinal of Santa Maria in Aquiro, b. 1479 Ferrara
        turn = 184,
        faction = "ferrara",
        condition = "I_NumberOfSettlements ferrara > 0",
        type = "priest",
        age = 15,
        name = "Ippolito",
        lastName = "d'Este",
        portrait = "",
        x = 124,
        y = 339,
        traits = [
            ["Biography_Ippolito_Este", 1],
            ["Ethnic_Romagnol", 1],
            ["Royal_Blood_Ferrarese", 1],
            ["NaturalPriestSkill", 2],
            ["StrongFaith", 1],
            ["EthnoDetermined", 1],
            ["Anti_Level", 1],
        ],
        ancillaries = ["House_Ferrara_1_Este"],
        event = {
            name = "IPPOLITO_ESTE_RISING",
            title = "An Este in the Church",
            body = "Ippolito d'Este, son of Duke Ercole, takes orders at Ferrara. A prince of the Church with a cardinal's eye for art and hunting.",
            factions = ["ferrara"],
        },
    },
]

// ---- machinery ----------------------------------------------------------------------------------------

local function log(msg) { println("historical spawns: " + msg) }

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

// done counters: set after a spawn. Seeded from the old historic-event counters so a save that
// already saw the campaign_script monitor fire does not spawn a second priest.
local function alreadyDone(c, s) {
    if (counter(c, PREFIX + s.key) > 0) return true
    if (s.event != null && counter(c, s.event.name) > 0) {
        c.setEventCounter(PREFIX + s.key, 1)
        return true
    }
    return false
}

local function conditionHolds(s) {
    if (s.condition == null) return true
    return ::game.evaluateCondition(s.condition)
}

local function raiseEvent(c, s) {
    if (s.event == null) return
    local ids = []
    foreach (n in s.event.factions) {
        local f = c.factionByName(n)
        if (f != null && f.valid)
            ids.append(f.id)
    }
    if (ids.len() == 0) {
        // nobody of the named factions is alive; set the counter, raise no popup
        // (an empty faction list in raiseEvent means "everybody")
        c.setEventCounter(s.event.name, 1)
        return
    }
    if (counter(c, POPUPS_OFF) > 0) {
        c.setEventCounter(s.event.name, 1)
        return
    }
    c.raiseEvent(s.event.name, s.event.title, s.event.body, false, -1, -1, ids)
}

local function spawn(c, f, s) {
    local ch = f.createCharacter(s.type, s.age, s.name, s.lastName, -1, s.portrait, s.x, s.y)
    if (ch == null) {
        log(s.key + ": createCharacter refused (bad tile, sea tile, or no descr_character entry for " + s.type + ")")
        return false
    }
    local rec = ch.record
    foreach (t in s.traits) {
        if (!rec.addTrait(t[0], t[1]))
            log(s.key + ": trait not applied - " + t[0] + " " + t[1])
    }
    if (s.ancillaries != null)
        foreach (a in s.ancillaries)
            if (!rec.addAncillary(a))
                log(s.key + ": ancillary not applied - " + a)
    raiseEvent(c, s)
    c.setEventCounter(PREFIX + s.key, 1)
    log(s.key + ": " + s.name + " " + s.lastName + " (" + s.type + ", age " + s.age + ") spawned for " + s.faction + " at " + s.x + "," + s.y + " (turn " + c.turnNumber + ")")
    return true
}

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null || !f.valid) return
        local c = ::game.campaign()
        if (c == null) return
        if (c.turnNumber < 0) return
        foreach (s in SPAWNS) {
            if (c.turnNumber < s.turn) continue
            if (alreadyDone(c, s)) continue
            if (s.faction != f.name) continue
            if (!conditionHolds(s)) continue
            spawn(c, f, s)
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// ---- Battle of Piombino scripted sequence (added 2026-12-07) ------------------------------------
//
// A map-level Battle of Piombino for campaigns where the player is neither florence nor
// trinacria (the old campaign_script.txt cinematic - popup, camera, forced engage_armies at
// 100,305 - still covers those two). Sequence, every order issued through
// ::game.runScriptCommand, the engine's own campaign-script command parser:
//
//   turn 0    trinacria turn start: Emanuele_Appiani1 (the Aragonese stack at 101,304) is
//             ordered to besiege rebel-held Piombino (siege_settlement ... maintain)
//   turn 0+   florence turn start, once the siege stands: Rinaldo_Orsini1 (the "Piombino PSF"
//             at 99,304) gets the relief stack created on him and is ordered to attack the
//             besieger (engage_armies); the relief battle resolves between the AIs
//   turn 1+   aftermath at trinacria turn start: while Emanuele is alive and Piombino still
//             rebel-held he is re-ordered to hold the siege whenever it is not standing, and
//             from turn PBN_FIRST_ASSAULT_TURN on to attempt the assault (siege_settlement
//             ... attack, at most PBN_MAX_ASSAULTS tries)
//
// campaign_script.txt side of the same change (2026-12-07): the turn-0 kills of the three
// Piombino characters (for players other than florence/trinacria) and the cinematic's
// post-battle kills were removed, so the cast survives to fight and survivors carry on.
//
// Notes on the mechanism:
//   - runScriptCommand executes a command once; the re-exec pass a monitor-issued
//     siege_settlement uses to queue siege equipment does not run. The assault does not need
//     equipment (M2 gate torching) and an AI besieger builds its own, so this is cosmetic.
//   - a runScriptCommand'd command reports true when it parsed and ran even if the engine then
//     dropped the order (character already acting, campaign battle slot busy), so the sequence
//     re-checks state every turn and re-orders rather than trusting a single call
//   - phase 1 and 2 are skipped when the player is florence or trinacria: the cinematic owns
//     those campaigns, and its forced engage_armies cannot land while Emanuele is already
//     marching to besiege. Their aftermath (phase 3) is still driven here, once the cinematic
//     battle has resolved (piombino_battle counter set at turn 0, battle within that turn)
//   - everything gives up quietly when Emanuele dies or Piombino changes hands, and the whole
//     sequence respects the scripted_events_disabled kill switch

const PBN_PREFIX = "hs_pbn_"                 // sequence state, saved with the campaign
const PBN_SETTLEMENT = "Piombino"
const PBN_BESIEGER = "Emanuele_Appiani1"     // trinacria, the Aragonese stack at 101,304
const PBN_RELIEF = "Rinaldo_Orsini1"         // florence, the "Piombino PSF" at 99,304
const PBN_FIRST_ASSAULT_TURN = 4             // siege turn 0, relief ~turn 0-2, assault from here
const PBN_MAX_ASSAULTS = 3                   // scripted assault attempts, then organic
const PBN_GIVE_UP_TURN = 12                  // no more maintain re-orders after this turn

// the relief stack: exactly what the old cinematic created on Rinaldo_Orsini1
local PBN_RELIEF_UNITS = [
    ["Condottieri Heavy Cavalry", 2],
    ["Lanzelonghe Militia", 2],
    ["Italian Pavise Spearmen", 3],
    ["Dismounted Armigeri", 2],
    ["Doppisoldi Longswordsmen", 1],
    ["Italian Crossbow Militia", 2],
    ["Condotta Handgunners", 1],
    ["Giavellottieri Skirmishers", 2],
    ["NE Cannon", 1],
]

local function pbnCond(s) {
    return ::game.evaluateCondition(s)
}

local function pbnCmd(name, args) {
    if (::game.runScriptCommand(name, args)) return true
    log("piombino: runScriptCommand refused - " + name + " " + args)
    return false
}

::events.on("PreFactionTurnStart", function(e) {
    try {
        local f = (e != null && e?.faction != null) ? e.faction : null
        if (f == null || !f.valid) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        if (counter(c, POPUPS_OFF) > 0) return                       // scripted_events_disabled
        if (counter(c, PBN_PREFIX + "over") > 0) return

        local besiegerAlive = pbnCond("I_CharacterExists " + PBN_BESIEGER)
        local stillRebel = pbnCond("I_SettlementOwner " + PBN_SETTLEMENT + " = slave")
        local siegeOrdered = counter(c, PBN_PREFIX + "siege_ordered") > 0
        local reliefDone = counter(c, PBN_PREFIX + "relief_done") > 0
        local battled = reliefDone || pbnCond("I_CompareCounter piombino_battle = 1")

        // once a battle has happened, a dead commander or a captured town ends the sequence
        if (battled) {
            if (!besiegerAlive) {
                c.setEventCounter(PBN_PREFIX + "over", 1)
                log("piombino: over - " + PBN_BESIEGER + " is dead (turn " + turn + ")")
                return
            }
            if (!stillRebel) {
                c.setEventCounter(PBN_PREFIX + "over", 1)
                log("piombino: over - " + PBN_SETTLEMENT + " is no longer rebel-held (turn " + turn + ")")
                return
            }
        }

        // phase 1 - trinacria's first turn start: order the siege (cinematic players excluded,
        // see the header note)
        if (f.name == "trinacria" && !siegeOrdered && !battled) {
            if (!besiegerAlive) {
                c.setEventCounter(PBN_PREFIX + "over", 1)
                log("piombino: over before it began - " + PBN_BESIEGER + " does not exist")
                return
            }
            if (pbnCond("I_LocalFaction florence") || pbnCond("I_LocalFaction trinacria")) return
            if (pbnCmd("siege_settlement", PBN_BESIEGER + ", " + PBN_SETTLEMENT + ", maintain")) {
                c.setEventCounter(PBN_PREFIX + "siege_ordered", 1)
                log("piombino: " + PBN_BESIEGER + " ordered to besiege " + PBN_SETTLEMENT
                    + " (turn " + turn + ")")
            }
            return
        }

        // phase 2 - florence's turn start, once the siege stands: give the PSF its relief
        // stack and order it to attack the besieger
        if (f.name == "florence" && siegeOrdered && !reliefDone) {
            if (pbnCond("I_LocalFaction florence") || pbnCond("I_LocalFaction trinacria")) return
            if (!besiegerAlive) {
                c.setEventCounter(PBN_PREFIX + "over", 1)
                log("piombino: over - " + PBN_BESIEGER + " died before the relief (turn " + turn + ")")
                return
            }
            if (!pbnCond("I_CharacterExists " + PBN_RELIEF)) return
            if (!pbnCond("I_SettlementUnderSiege " + PBN_SETTLEMENT)) return   // retry next turn
            foreach (u in PBN_RELIEF_UNITS)
                pbnCmd("create_unit", PBN_RELIEF + ", " + u[0] + ", num " + u[1] + ", exp 0, arm 0, wep 0")
            if (pbnCmd("engage_armies", PBN_RELIEF + ", " + PBN_BESIEGER)) {
                c.setEventCounter(PBN_PREFIX + "relief_done", 1)
                log("piombino: relief - " + PBN_RELIEF + " given " + PBN_RELIEF_UNITS.len()
                    + " units and ordered to attack " + PBN_BESIEGER + " (turn " + turn + ")")
            }
            return
        }

        // phase 3 - trinacria's turn start: hold the siege whenever it is not standing, then
        // attempt the assault once a battle has happened. Survivors carry on: no scripted
        // kills anywhere in the sequence
        if (f.name == "trinacria" && besiegerAlive && stillRebel && (battled || siegeOrdered)) {
            local underSiege = pbnCond("I_SettlementUnderSiege " + PBN_SETTLEMENT)
            if (!underSiege) {
                if (turn < PBN_GIVE_UP_TURN) {
                    pbnCmd("siege_settlement", PBN_BESIEGER + ", " + PBN_SETTLEMENT + ", maintain")
                }
                else {
                    c.setEventCounter(PBN_PREFIX + "over", 1)
                    log("piombino: over - siege not standing by turn " + turn + ", giving up")
                }
                return
            }
            if (battled) {
                local assaults = counter(c, PBN_PREFIX + "assaults")
                if (turn >= PBN_FIRST_ASSAULT_TURN && assaults < PBN_MAX_ASSAULTS) {
                    if (pbnCmd("siege_settlement", PBN_BESIEGER + ", " + PBN_SETTLEMENT + ", attack")) {
                        assaults++
                        c.setEventCounter(PBN_PREFIX + "assaults", assaults)
                        log("piombino: assault attempt " + assaults + "/" + PBN_MAX_ASSAULTS
                            + " ordered (turn " + turn + ")")
                        if (assaults >= PBN_MAX_ASSAULTS) {
                            c.setEventCounter(PBN_PREFIX + "over", 1)
                            log("piombino: over - assault attempts exhausted, the rest is organic")
                        }
                    }
                }
            }
        }
    }
    catch (err) {
        log("FAILED (PreFactionTurnStart, piombino) - " + err)
    }
})

// Console handle: EX.histSpawns.report() prints every entry's state, so a missed spawn is
// visible at a glance in the console.
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.histSpawns <- {
    report = function() {
        local c = ::game.campaign()
        if (c == null) {
            log("no campaign open")
            return
        }
        foreach (s in SPAWNS) {
            local done = counter(c, PREFIX + s.key)
            local old = s.event != null ? counter(c, s.event.name) : 0
            println("  " + s.key + ": turn " + s.turn + " (now " + c.turnNumber + "), faction " + s.faction
                + ", done " + (done > 0 ? "yes" : "no")
                + (old > 0 ? " [old monitor counter set]" : ""))
        }
    },
    piombino = function() {
        local c = ::game.campaign()
        if (c == null) {
            log("no campaign open")
            return
        }
        println("  piombino: turn " + c.turnNumber
            + ", siege_ordered " + (counter(c, PBN_PREFIX + "siege_ordered") > 0 ? "yes" : "no")
            + ", relief_done " + (counter(c, PBN_PREFIX + "relief_done") > 0 ? "yes" : "no")
            + ", assaults " + counter(c, PBN_PREFIX + "assaults") + "/" + PBN_MAX_ASSAULTS
            + (counter(c, PBN_PREFIX + "over") > 0 ? ", OVER" : ""))
    },
}

println("historical spawns: ready (" + SPAWNS.len() + " entries: "
    + SPAWNS[0].name + " " + SPAWNS[0].lastName + " turn " + SPAWNS[0].turn
    + ", " + SPAWNS[1].name + " " + SPAWNS[1].lastName + " turn " + SPAWNS[1].turn
    + ", " + SPAWNS[2].name + " " + SPAWNS[2].lastName + " turn " + SPAWNS[2].turn + ")")

println("historical spawns: piombino sequence ready (siege turn 0, relief once the siege stands,"
    + " assault from turn " + PBN_FIRST_ASSAULT_TURN + ")")
