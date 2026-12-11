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
// section below): the turn-0 siege order, the condotta hire (2026-12-09: both captains spawn
// here, asked of a florence player and marched at once by an AI) and the aftermath, all
// issued through ::game.runScriptCommand.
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
    return ::legacy.cond(::game.campaign(), s.condition)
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

// ---- Battle of Piombino scripted sequence (added 2026-12-07, reworked 2026-12-09) ----------------
//
// A map-level Battle of Piombino for every campaign. Since 2026-12-09 the two condottieri
// are no longer descr_strat characters: the condotta is hired whole from this module, at
// the moment the siege of Piombino stands. Sequence, every order issued through
// ::game.runScriptCommand, the engine's own campaign-script command parser:
//
//   turn 0    trinacria turn start: Emanuele_Appiani1 (the Aragonese stack at 101,304) is
//             ordered to besiege rebel-held Piombino (siege_settlement ... maintain).
//             A trinacria player besieges in person - no order is forced on him
//   turn 0+   florence turn start, once the siege stands: the hire.
//             - an AI florence (every campaign but a florence player's own) hires at once:
//               both captains spawn with their condotte and are ordered to attack the
//               besieger (engage_armies)
//             - a florence player is asked: hire the condotta? (PBN_HIRE, yes/no, default
//               hire after PBN_ASK_PATIENCE turns). On yes the condotta is his to march;
//               on no the question closes with no relief
//   turn 1+   the fate watch, every turn while the question is live:
//             - the besieger destroyed: the condotta has won. The captains are paid off
//               and sent home (send_character_off_map), and the sequence is over
//             - both captains gone with the besieger alive: the condotta is destroyed,
//               and the Aragonese get a free hand at the walls
//   turn 1+   aftermath at trinacria turn start: while Emanuele is alive and Piombino
//             still rebel-held he is re-ordered to hold the siege whenever it is not
//             standing; once the field is clear (the condotta destroyed or never hired,
//             or an old save's fought piombino_battle) he attempts the assault at once,
//             at most PBN_MAX_ASSAULTS tries - a host with guns owes no wait for siege
//             equipment, and canAssault is the honest gate for one without
//
// campaign_script.txt side (2026-12-09): the florence/trinacria cinematic is retired with
// this change - it armed and moved the two captains by label, and the labels left
// descr_strat with them. The piombino_battle counter is still read, so a save that fought
// the old battle settles cleanly into the new aftermath.
//
// Notes on the mechanism:
//   - 2026-12-09 rework: the assault is no longer ordered through runScriptCommand (the
//     engine could silently drop that one-shot order, burning attempts with nothing
//     visible). Phase 3 now queues a native Army.besiegeSettlement(assault = true) order on
//     the general - an issue-and-return order that resolves over the following ticks - and
//     a campaignTick handler re-queues it during trinacria's turn, after the faction AI
//     has committed its own orders, so the order cannot be lost to a drop or an overwrite.
//     canAssault gates both paths and an attempt counter is only spent when the order is
//     actually accepted.
//   - 2026-12-09 the pin: the faction AI re-plans right after FACTION::start_turn, so any
//     order it can walk away from, it walks away from. The engine refills every pool
//     between ET_PRE_FACTION_TURN_START and ET_FACTION_TURN_START, so the drain lands at
//     the latter, the last anchor before the AI plans: while the siege stands (or on the
//     turn the order was issued - descr_strat stands the host adjacent), Emanuele's
//     movement points and his army's planner cache are zeroed (Character.movementPoints /
//     movementPointsWithArmy, the write the engine docs call "what a pre-move handler
//     wants"). Maintaining the siege and assaulting with guns cost no movement; walking
//     home does. A host not yet before the walls is re-ordered to march with its legs
//     intact, and a trinacria player is never pinned.
//   - runScriptCommand executes a command once; the re-exec pass a monitor-issued
//     siege_settlement uses to queue siege equipment does not run. The assault does not need
//     equipment (M2 gate torching) and an AI besieger builds its own, so this is cosmetic.
//   - a runScriptCommand'd command reports true when it parsed and ran even if the engine then
//     dropped the order (character already acting, campaign battle slot busy), so the sequence
//     re-checks state every turn and re-orders rather than trusting a single call
//   - the hire is gated on the siege itself standing (I_SettlementUnderSiege), not on the
//     scripted siege order having run: a trinacria player's own siege opens the question too
//   - saves from the old flow carry hs_pbn_relief_done; it is migrated to hs_pbn_hired on
//     load, and the old condotta (the descr_strat captains, already armed by the old
//     script) falls under the new fate watch unchanged
//   - everything gives up quietly when Emanuele dies or Piombino changes hands, and the whole
//     sequence respects the scripted_events_disabled kill switch (the fate watch alone runs
//     under it, so an already-hired condotta still gets paid off)

const PBN_PREFIX = "hs_pbn_"                 // sequence state, saved with the campaign
const PBN_SETTLEMENT = "Piombino"
const PBN_BESIEGER = "Emanuele_Appiani1"     // trinacria, the Aragonese stack at 101,304
const PBN_MAX_ASSAULTS = 3                   // scripted assault attempts, then organic
const PBN_GIVE_UP_TURN = 12                  // no more maintain re-orders after this turn
const PBN_ASK_PATIENCE = 3                   // turns an unanswered hire ask waits, then hires
const PBN_ASK_NAME = "PBN_HIRE"              // the ask; engine sets PBN_HIRE_accepted/_declined

// the condotta, 2026-12-09: both captains spawn from this table, once per campaign, hired
// at the moment the siege stands. Rinaldo Orsini (the lord the Signoria's silver puts
// first) marches at eight men with his bodyguard, Sigismondo Malatesta (the wolf of Rimini,
// in Florentine pay this very war) at seven - fifteen together, the exact weight of the
// Aragonese host's fighting men (Emanuele's bodyguard and fourteen; the sixteenth, the
// bombard added 2026-12-09 so canAssault holds from turn 0, is dead weight in a field
// battle), so the relief battle is a genuine coin flip. Traits and ancillaries are the
// ones the two carried in descr_strat.
local PBN_CAPTAINS = [
    {
        name = "Rinaldo Orsini",
        label = "Rinaldo_Orsini1",
        portrait = "",
        x = 99, y = 304,
        age = 46,
        bodyguardExp = 1,
        traits = [
            ["Biography_Rinaldo_Orsini", 1],
            ["LoyaltyStarter", 1],
            ["Ethnic_Roman", 1],
            ["ReligionStarter", 1],
            ["MilitaryInclination", 1],
            ["Condottiere_Leader", 1],
            ["Western_Edu", 2],
            ["Bloodthirsty", 1],
            ["GoodCommander", 1],
            ["Brave", 1],
            ["BattleDread", 1],
            ["EthnoDetermined", 1],
            ["Loyalty_Bonus", 2],
        ],
        ancillaries = ["mercenary_captain"],
        units = [
            ["Condottieri Heavy Cavalry", 2],
            ["Italian Pavise Spearmen", 2],
            ["Lanzelonghe Militia", 1],
            ["Dismounted Armigeri", 1],
            ["Italian Crossbow Militia", 1],
        ],
    },
    {
        name = "Sigismondo Malatesti",
        label = "Sigismondo_Malatesti2",
        portrait = "Sigismondo_Malatesti",
        x = 100, y = 306,
        age = 31,
        bodyguardExp = 5,
        traits = [
            ["Biography_Sigismondo_Malatesti", 1],
            ["LoyaltyStarter", 1],
            ["Ethnic_Marche", 1],
            ["BastardSon", 1],
            ["Excommunication", 1],
            ["Military_Edu", 3],
            ["Condottiere_Leader", 1],
            ["Brave", 3],
            ["GoodCommander", 3],
            ["GoodRiskyAttacker", 2],
            ["Feck", 2],
            ["Bloodthirsty", 1],
            ["StrategyDread", 2],
            ["BattleDread", 1],
            ["Intelligent", 1],
            ["Girls", 5],
            ["Aesthetic", 1],
            ["PublicAtheism", 1],
            ["MilitaryInclination", 1],
            ["EthnoDetermined", 1],
            ["House_Rebel_1_Malatesta_t", 1],
            ["Malatesti", 1],
        ],
        ancillaries = ["House_Rebel_1_Malatesta", "signore_of_rimini", "mercenary_captain", "bard"],
        units = [
            ["Italian Lesser Knights", 1],
            ["Mounted Crossbowmen", 1],
            ["Italian Pavise Spearmen", 1],
            ["Lanzelonghe Militia", 1],
            ["Italian Crossbow Militia", 1],
            ["Giavellottieri Skirmishers", 1],
        ],
    },
]

local function pbnCond(s) {
    return ::legacy.cond(::game.campaign(), s)
}

local function pbnCmd(name, args) {
    if (::game.runScriptCommand(name, args)) return true
    log("piombino: runScriptCommand refused - " + name + " " + args)
    return false
}

// 2026-12-09 assault rework: the old path ordered the assault through
// runScriptCommand("siege_settlement ... attack"), which the engine may drop silently
// (the command reports success even when issue_action refuses a busy character, and the
// faction AI re-plans right after PreFactionTurnStart and can overwrite the order). All
// three scripted attempts could burn away with nothing visible happening. The assault now
// goes through the native Army.besiegeSettlement(settlement, true) - an issue-and-return
// order queued on the general that resolves over the following ticks - gated honestly by
// Army.canAssault, and re-queued mid-turn by the campaignTick handler below so a drop or
// an AI overwrite gets another chance after the AI has done its issuing.
local pbnTrinacriaTurn = false

local function pbnArmy(c) {
    local rec = null
    try { rec = c.findCharacterByLabel(PBN_BESIEGER) } catch (_e) {}
    if (rec == null || !rec.valid) return null
    local ch = null
    try { ch = rec.character } catch (_e) {}
    if (ch == null || !ch.valid) return null
    local a = null
    try { a = ch.army } catch (_e) {}
    return (a != null && a.valid) ? a : null
}

local function pbnSettlement(c) {
    local s = null
    try { s = c.settlementByName(PBN_SETTLEMENT) } catch (_e) {}
    return (s != null && s.valid) ? s : null
}

// 2026-12-09 the pin, part 1: zero the besieger's movement. movementPoints writes the
// general's and his bodyguard's pools and recalculates the stack's (the engine's own
// three-way write, bodyguard first); movementPointsWithArmy forces the planner cache
// the AI's re-plan reads, which nothing recomputes until the stack next acts - and a
// drained stack does not act. Returns false when the general cannot be reached, so
// the caller logs instead of guessing.
local function pbnDrain(c) {
    local rec = null
    try { rec = c.findCharacterByLabel(PBN_BESIEGER) } catch (_e) {}
    if (rec == null || !rec.valid) return false
    local ch = null
    try { ch = rec.character } catch (_e) {}
    if (ch == null || !ch.valid) return false
    try {
        ch.movementPoints = 0.0
        ch.movementPointsWithArmy = 0.0
    }
    catch (err) {
        log("piombino: movement drain refused - " + err)
        return false
    }
    return true
}

// a free tile near the captain's ground: the descr_strat spots may be busy at hire time
local function pbnTileNear(x, y) {
    try {
        local t = ::stratMap.findValidTileNear(x, y, ::Enum.CharacterType.namedCharacter)
        if (t != null) return t
    } catch (_e) {}
    return null
}

// spawn one captain with his bodyguard, his descr_strat traits and ancillaries, and his
// condotta created on his own label (create_unit ... num N, the pattern this section
// always used for the old relief)
local function pbnSpawnCaptain(c, f, k, turn) {
    local t = pbnTileNear(k.x, k.y)
    if (t == null) {
        log("piombino: no free tile near " + k.x + "," + k.y + " for " + k.name)
        return false
    }
    local unitIndex = -1
    try { unitIndex = ::units.indexOf("Late Italian Bodyguard") } catch (_e) {}
    if (unitIndex < 0) {
        log("piombino: Late Italian Bodyguard unknown to the EDU, " + k.name + " not spawned")
        return false
    }
    local army = null
    try {
        army = f.spawnArmy(k.name, "", ::Enum.CharacterType.namedCharacter, k.label, k.portrait,
                           t.x, t.y, k.age, false, -1,
                           unitIndex, k.bodyguardExp, 0, 0, -1)
    } catch (_e) {}
    if (army == null) {
        log("piombino: spawnArmy refused for " + k.name + " at " + t.x + "," + t.y)
        return false
    }
    local rec = null
    try { rec = army.leader.record } catch (_e) {}
    if (rec != null) {
        foreach (tr in k.traits)
            if (!rec.addTrait(tr[0], tr[1]))
                log("piombino: trait not applied - " + tr[0] + " " + tr[1] + " on " + k.name)
        foreach (a in k.ancillaries)
            if (!rec.addAncillary(a))
                log("piombino: ancillary not applied - " + a + " on " + k.name)
    }
    local n = 0
    foreach (u in k.units) {
        if (pbnCmd("create_unit", k.label + ", " + u[0] + ", num " + u[1] + ", exp 0, arm 0, wep 0"))
            n += u[1]
    }
    log("piombino: " + k.name + " hired at " + t.x + "," + t.y + " with " + n + " men-at-arms (turn " + turn + ")")
    return true
}

// a chronicle popup to the named factions, literal title/body, kill-switch aware
local function pbnRaise(c, name, title, body, factionNames) {
    local ids = []
    foreach (n in factionNames) {
        local f = null
        try { f = c.factionByName(n) } catch (_e) {}
        if (f != null && f.valid) ids.append(f.id)
    }
    if (ids.len() == 0) return
    if (counter(c, POPUPS_OFF) > 0) return
    c.raiseEvent(name, title, body, false, -1, -1, ids)
}

// the hire itself: both captains take the field. `press` adds the attack order for an AI
// florence (a florence player marches his own condotta)
local function pbnGrantCondotta(c, press, turn) {
    local flor = null
    try { flor = c.factionByName("florence") } catch (_e) {}
    if (flor == null || !flor.valid) {
        c.setEventCounter(PBN_PREFIX + "over", 1)
        log("piombino: over - florence is gone, nobody hires the condotta")
        return
    }
    local spawned = 0
    foreach (k in PBN_CAPTAINS) {
        if (pbnSpawnCaptain(c, flor, k, turn))
            spawned++
    }
    c.setEventCounter(PBN_PREFIX + "hired", 1)
    if (spawned == 0) {
        // nothing could take the field: the question closes without a relief
        c.setEventCounter(PBN_PREFIX + "lost", 1)
        log("piombino: neither captain could be spawned, the condotta never forms")
        return
    }
    if (press) {
        foreach (k in PBN_CAPTAINS) {
            if (pbnCond("I_CharacterExists " + k.label))
                pbnCmd("engage_armies", k.label + ", " + PBN_BESIEGER)
        }
    }
    pbnRaise(c, "PBN_CONDOTTA", "The Condotta Takes the Field",
        "Hired lances march for Piombino: Rinaldo Orsini at their head and Sigismondo Malatesta riding beside him, the Signoria's silver in their purses and the Aragonese host waiting at the walls.",
        ["florence", "trinacria"])
    log("piombino: the condotta hired, " + spawned + " captains on the field"
        + (press ? ", ordered to attack the besieger" : "") + " (turn " + turn + ")")
}

// the fate watch, every faction's turn while the question is live:
//   the besieger destroyed - the condotta has won: paid off and sent home, sequence over
//   both captains gone, besieger alive - the condotta is destroyed: the walls are naked
local function pbnFate(c, turn) {
    if (counter(c, PBN_PREFIX + "over") > 0) return
    if (counter(c, PBN_PREFIX + "hired") == 0) return
    local besiegerAlive = pbnCond("I_CharacterExists " + PBN_BESIEGER)
    if (!besiegerAlive) {
        foreach (k in PBN_CAPTAINS) {
            if (pbnCond("I_CharacterExists " + k.label))
                pbnCmd("send_character_off_map", k.label)
        }
        c.setEventCounter(PBN_PREFIX + "over", 1)
        pbnRaise(c, "PBN_CONDOTTA_PAID_OFF", "The Condotta Goes Home",
            "The Aragonese host is broken before Piombino. Their contract discharged and their purses full, Orsini and Malatesta strike camp and ride off to better wars, and the ravelin keeps its colours.",
            ["florence", "trinacria"])
        log("piombino: over - the condotta won, the captains paid off and sent home (turn " + turn + ")")
        return
    }
    if (counter(c, PBN_PREFIX + "lost") > 0) return
    local anyCaptain = false
    foreach (k in PBN_CAPTAINS)
        if (pbnCond("I_CharacterExists " + k.label)) { anyCaptain = true; break }
    if (!anyCaptain) {
        c.setEventCounter(PBN_PREFIX + "lost", 1)
        pbnRaise(c, "PBN_CONDOTTA_LOST", "The Condotta Destroyed",
            "The hired lances are dead or scattered before Piombino, and the Signoria's silver bought nothing. The Aragonese turn on the ravelin itself, and the town's fate is its own garrison's to make.",
            ["florence", "trinacria"])
        log("piombino: the condotta is destroyed, the Aragonese get a free hand at the walls (turn " + turn + ")")
    }
}

::events.on("PreFactionTurnStart", function(e) {
    try {
        local f = (e != null && e?.faction != null) ? e.faction : null
        if (f == null || !f.valid) return
        pbnTrinacriaTurn = (f.name == "trinacria")
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        // migration: a save from the old flow already has its condotta (the descr_strat
        // captains, armed by the old relief); it falls under the new machinery unchanged
        if (counter(c, PBN_PREFIX + "relief_done") > 0 && counter(c, PBN_PREFIX + "hired") == 0) {
            c.setEventCounter(PBN_PREFIX + "hired", 1)
            log("piombino: old save - relief_done migrated to hired")
        }

        // the fate watch runs even under the popup kill switch: an already-hired condotta
        // still gets paid off (its popups alone are suppressed)
        pbnFate(c, turn)

        // the ask resolution, the turcoman rule: on every faction's turn
        if (counter(c, PBN_PREFIX + "asked") > 0 && counter(c, PBN_PREFIX + "hired") == 0
            && counter(c, PBN_PREFIX + "lost") == 0 && counter(c, PBN_PREFIX + "over") == 0) {
            if (counter(c, PBN_ASK_NAME + "_accepted") > 0)
                pbnGrantCondotta(c, false, turn)
            else if (counter(c, PBN_ASK_NAME + "_declined") > 0) {
                c.setEventCounter(PBN_PREFIX + "declined", 1)
                c.setEventCounter(PBN_PREFIX + "lost", 1)
                log("piombino: florence refuses the condotta, the town stands alone")
            }
            else if (turn - counter(c, PBN_PREFIX + "askturn") >= PBN_ASK_PATIENCE) {
                log("piombino: no answer to the hire ask, defaulting to hire")
                pbnGrantCondotta(c, false, turn)
            }
        }

        if (counter(c, POPUPS_OFF) > 0) return                       // scripted_events_disabled
        if (counter(c, PBN_PREFIX + "over") > 0) return

        local besiegerAlive = pbnCond("I_CharacterExists " + PBN_BESIEGER)
        local stillRebel = pbnCond("I_SettlementOwner " + PBN_SETTLEMENT + " = slave")
        local underSiege = pbnCond("I_SettlementUnderSiege " + PBN_SETTLEMENT)
        local siegeOrdered = counter(c, PBN_PREFIX + "siege_ordered") > 0
        local hired = counter(c, PBN_PREFIX + "hired") > 0
        // the field is clear when the relief question closed without a surviving condotta:
        // destroyed, refused, or an old save's fought cinematic battle
        local fieldClear = counter(c, PBN_PREFIX + "lost") > 0
            || pbnCond("I_CompareCounter piombino_battle = 1")

        if (!stillRebel) {
            c.setEventCounter(PBN_PREFIX + "over", 1)
            log("piombino: over - " + PBN_SETTLEMENT + " is no longer rebel-held (turn " + turn + ")")
            return
        }

        // phase 1 - trinacria's first turn start: order the siege. A trinacria player
        // besieges in person; every other campaign, a florence player's included, keeps
        // the scripted order (the retired cinematic used to own those)
        if (f.name == "trinacria" && !siegeOrdered && !hired && !fieldClear) {
            if (!besiegerAlive) {
                c.setEventCounter(PBN_PREFIX + "over", 1)
                log("piombino: over before it began - " + PBN_BESIEGER + " does not exist")
                return
            }
            if (pbnCond("I_LocalFaction trinacria")) return
            if (pbnCmd("siege_settlement", PBN_BESIEGER + ", " + PBN_SETTLEMENT + ", maintain")) {
                c.setEventCounter(PBN_PREFIX + "siege_ordered", 1)
                c.setEventCounter(PBN_PREFIX + "siege_order_turn", turn)
                log("piombino: " + PBN_BESIEGER + " ordered to besiege " + PBN_SETTLEMENT
                    + " (turn " + turn + ")")
            }
            return
        }

        // phase 2 - florence's turn start, once the siege stands: the hire
        if (f.name == "florence" && !hired && !fieldClear) {
            if (!besiegerAlive) {
                c.setEventCounter(PBN_PREFIX + "over", 1)
                log("piombino: over - " + PBN_BESIEGER + " died before the hire (turn " + turn + ")")
                return
            }
            if (!underSiege) return                                  // the question opens with the siege
            if (pbnCond("I_LocalFaction florence")) {
                // the player's question, asked once
                if (counter(c, PBN_PREFIX + "asked") == 0) {
                    c.setEventCounter(PBN_PREFIX + "asked", 1)
                    c.setEventCounter(PBN_PREFIX + "askturn", turn)
                    local ids = []
                    local flor = null
                    try { flor = c.factionByName("florence") } catch (_e) {}
                    if (flor != null && flor.valid)
                        ids.append(flor.id)
                    if (ids.len() > 0)
                        c.raiseEvent(PBN_ASK_NAME,
                            "The Condotta",
                            "The Aragonese host lies before Piombino, and the ravelin cannot hold alone. Rinaldo Orsini offers his lance to the Signoria, with Sigismondo Malatesta riding at his side: two banners against Alfonso's. Hire the condotta?",
                            true, -1, -1, ids)
                    log("piombino: the hire asked of florence (turn " + turn + ")")
                }
                return
            }
            // an AI florence hires at once and marches
            pbnGrantCondotta(c, true, turn)
            return
        }

        // phase 2b - an AI florence presses the attack while the question is live: the
        // engage order is a one-shot the engine or the faction AI can drop, so it is
        // re-ordered each turn, the way the siege is, until the fight resolves
        if (f.name == "florence" && hired && !fieldClear && !pbnCond("I_LocalFaction florence")) {
            if (!besiegerAlive) return                               // the fate watch owns this end
            foreach (k in PBN_CAPTAINS) {
                if (pbnCond("I_CharacterExists " + k.label))
                    pbnCmd("engage_armies", k.label + ", " + PBN_BESIEGER)
            }
            return
        }

        // phase 3 - trinacria's turn start: hold the siege whenever it is not standing, then
        // attempt the assault once the field is clear. Survivors carry on: no scripted
        // kills anywhere in the sequence. A trinacria player fights his own war while the
        // question is live; once the field is clear the aftermath presses his host for
        // him, the way the retired cinematic's used to
        if (f.name == "trinacria" && besiegerAlive && (siegeOrdered || hired || fieldClear)) {
            if (pbnCond("I_LocalFaction trinacria") && !fieldClear) return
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
            if (fieldClear) {
                local assaults = counter(c, PBN_PREFIX + "assaults")
                // 2026-12-09 the guns rule: a host with artillery owes no wait for siege
                // equipment, so the assault goes in the moment the field is clear - the
                // turn-4 gate is gone and canAssault alone decides
                if (assaults < PBN_MAX_ASSAULTS) {
                    local s = pbnSettlement(c)
                    local a = pbnArmy(c)
                    local can = false
                    if (s != null && a != null) { try { can = a.canAssault(s) } catch (_e) {} }
                    if (can && a.besiegeSettlement(s, true)) {
                        assaults++
                        c.setEventCounter(PBN_PREFIX + "assaults", assaults)
                        log("piombino: assault attempt " + assaults + "/" + PBN_MAX_ASSAULTS
                            + " queued on the general (turn " + turn + ")")
                        if (assaults >= PBN_MAX_ASSAULTS) {
                            c.setEventCounter(PBN_PREFIX + "over", 1)
                            log("piombino: over - assault attempts exhausted, the rest is organic")
                        }
                    }
                    else
                        log("piombino: assault not ordered - canAssault " + can + " (turn " + turn + ")")
                }
            }
        }
    }
    catch (err) {
        log("FAILED (PreFactionTurnStart, piombino) - " + err)
    }
})

// 2026-12-09 the pin, part 2 - the Kosovo lesson. The mid-turn re-order alone was not
// enough: the faction AI plans its turn the moment FACTION::start_turn is done, and a
// host with movement left in its pool can always re-decide and walk home the instant
// the tick's back is turned. The engine's own turn sequence is the answer (faction.cpp):
// ET_PRE_FACTION_TURN_START fires, then new_turn_init refills every character's pool,
// then ET_FACTION_TURN_START fires - and only after that does the AI plan. So the pin
// lands at trinacria's FactionTurnStart, after the refill and before the cogitation:
// the host standing before Piombino has its pools and its planner cache zeroed, and a
// drained host cannot lift the siege and march away - maintaining a siege and
// assaulting with guns cost no movement, walking home does. A host NOT yet before the
// walls is re-ordered to march and left its legs, because the march needs them; the
// pin takes it the moment the siege stands again. On the turn the order was issued the
// pin drains anyway: descr_strat stands Emanuele adjacent to Piombino, so the order
// needs no movement, and the AI must never get the turn-0 window to re-plan it away.
// A trinacria player is never pinned.
::events.on("FactionTurnStart", function(e) {
    try {
        local f = (e != null && e?.faction != null) ? e.faction : null
        if (f == null || !f.valid || f.name != "trinacria") return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        if (counter(c, POPUPS_OFF) > 0 || counter(c, PBN_PREFIX + "over") > 0) return
        if (counter(c, PBN_PREFIX + "siege_ordered") == 0) return  // the question never opened
        if (pbnCond("I_LocalFaction trinacria")) return           // the player keeps his legs
        if (!pbnCond("I_CharacterExists " + PBN_BESIEGER)) return
        if (!pbnCond("I_SettlementOwner " + PBN_SETTLEMENT + " = slave")) return
        local underSiege = pbnCond("I_SettlementUnderSiege " + PBN_SETTLEMENT)
        local justOrdered = c.turnNumber == counter(c, PBN_PREFIX + "siege_order_turn")
        if (!underSiege && !justOrdered) {
            // not before the walls: re-order the march on the town, movement intact
            if (c.turnNumber < PBN_GIVE_UP_TURN)
                pbnCmd("siege_settlement", PBN_BESIEGER + ", " + PBN_SETTLEMENT + ", maintain")
            return
        }
        if (pbnDrain(c))
            log("piombino: the host pinned before " + PBN_SETTLEMENT
                + " (turn " + c.turnNumber + ")")
    }
    catch (err) {
        log("FAILED (FactionTurnStart, piombino pin) - " + err)
    }
})

// 2026-12-09 assault rework, part 2 - and the maintain push, part 3 (added the same day:
// the AI lifted the siege and marched Emanuele home after winning the field battle, because
// a turn-start order is exactly what the faction AI overwrites right after the event). Both
// orders are re-queued during trinacria's own turn: a push issued after the AI has
// committed its own orders survives and resolves over the following ticks. The
// besiegeSettlement call is idempotent while the order sits in the queue, so re-issuing it
// every tick is safe, and the maintain re-issue is the same one-shot command the turn-start
// path uses. One log line per turn at most. A trinacria player is never pushed while the
// question is live; once the field is clear the aftermath presses his host for him.
local pbnTickPushTurn = -1
::events.on("campaignTick", function(...) {
    try {
        if (!pbnTrinacriaTurn) return
        local c = ::game.campaign()
        if (c == null) return
        if (counter(c, POPUPS_OFF) > 0 || counter(c, PBN_PREFIX + "over") > 0) return
        local fieldClear = counter(c, PBN_PREFIX + "lost") > 0
            || pbnCond("I_CompareCounter piombino_battle = 1")
        if (pbnCond("I_LocalFaction trinacria") && !fieldClear) return
        local s = pbnSettlement(c)
        if (s == null) return
        local owner = null
        try { owner = s.owner } catch (_e) {}
        if (owner == null || owner.name != "slave") return
        local a = pbnArmy(c)
        if (a == null) return

        // the maintain push: a dropped or AI-overwritten siege order is re-issued
        // mid-turn, until the give-up turn
        if (s.siegeCount <= 0) {
            if (c.turnNumber < PBN_GIVE_UP_TURN) {
                if (::game.runScriptCommand("siege_settlement",
                        PBN_BESIEGER + ", " + PBN_SETTLEMENT + ", maintain")
                    && pbnTickPushTurn != c.turnNumber) {
                    pbnTickPushTurn = c.turnNumber
                    log("piombino: siege re-ordered mid-turn (turn " + c.turnNumber + ")")
                }
            }
            return
        }

        // the assault push, once the field is clear: guns need no equipment, so the
        // first attempt goes in the moment the battle is won
        if (!fieldClear) return
        local can = false
        try { can = a.canAssault(s) } catch (_e) { return }
        if (!can) return
        if (a.besiegeSettlement(s, true) && pbnTickPushTurn != c.turnNumber) {
            pbnTickPushTurn = c.turnNumber
            log("piombino: assault re-queued mid-turn (turn " + c.turnNumber + ")")
        }
    }
    catch (_e) {}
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
            + ", hired " + (counter(c, PBN_PREFIX + "hired") > 0 ? "yes" : "no")
            + ", asked " + (counter(c, PBN_PREFIX + "asked") > 0 ? "yes" : "no")
            + ", field " + (counter(c, PBN_PREFIX + "lost") > 0 ? "clear" : "contested")
            + ", assaults " + counter(c, PBN_PREFIX + "assaults") + "/" + PBN_MAX_ASSAULTS
            + (counter(c, PBN_PREFIX + "over") > 0 ? ", OVER" : ""))
    },
}

println("historical spawns: ready (" + SPAWNS.len() + " entries: "
    + SPAWNS[0].name + " " + SPAWNS[0].lastName + " turn " + SPAWNS[0].turn
    + ", " + SPAWNS[1].name + " " + SPAWNS[1].lastName + " turn " + SPAWNS[1].turn
    + ", " + SPAWNS[2].name + " " + SPAWNS[2].lastName + " turn " + SPAWNS[2].turn + ")")

println("historical spawns: piombino sequence ready (siege turn 0, the condotta hired once the"
    + " siege stands - asked of a florence player, marched at once by an AI florence -"
    + " and the assault the moment the field is clear)")
