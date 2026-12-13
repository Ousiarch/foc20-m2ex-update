// Bejaia, 1448-1452: the last Hafsid of the west (moved out of campaign_script.txt 9 Dec 2026).
//
// Abu al-Hasan Ali, son of Abu Faris, lost Bejaia to his cousin Uthman in 1439 and fought on from
// Kabylie until betrayed and executed in 1452. bejaia starts dead_until_resurrected (descr_strat,
// already at war with the hafsids and the rebels); this module runs the whole arc the old
// campaign_script monitor began:
//
//   turn 0     hafsids' FactionTurnStart: the horde is resurrected exactly as the old
//              spawn_army did - three family generals with their stacks, war with Tunis
//              re-declared - but on tiles west of the city (4,170) (5,171) (6,168) instead of
//              the old spawns twelve tiles east in the Setif hills: Abu al-Hasan stands two
//              tiles from his lost city
//   turn 0+    bejaia's PreFactionTurnStart: Abu al-Hasan (bejaia_siege1) is ordered to besiege
//              Hafsid-held Bejaia (siege_settlement ... maintain, re-ordered whenever the siege
//              is not standing, until BJ_GIVE_UP_TURN)
//   turn 4+    assault attempts (Army.besiegeSettlement(assault = true), at most BJ_MAX_ASSAULTS,
//              re-queued mid-turn through campaignTick exactly as the Piombino assault, so a
//              dropped or AI-overwritten order gets another chance)
//   turn 16    the death clock (1452 at four turns a year): if bejaia still holds no settlement
//              it is killed outright (kill_faction) - the betrayal. Taking Bejaia, or any other
//              town, means survival; losing everything later re-arms the same clock
//   later      CityRiots in Bejaia while the Hafsid line is dead: it rises again - a drawn
//              claimant with a stack at the city gate, ros_target and turmoil, then
//              faction_emerge from whoever holds the city. The clock re-arms, so the cycle can
//              repeat
//
// The engine's own shadowing (descr_sm_factions: hafsids shadowed_by bejaia) can raise the
// faction independently of all this; the two paths coexist - a shadow-emerged bejaia owns a
// settlement, so neither the clock nor the riot path touches it.
//
// Everything is saved in bj_* event counters. The popups respect the mod-wide
// scripted_events_disabled kill switch; the state changes themselves do not (the old
// campaign_script spawn and death monitors never did either). The descr_strat war lines stand.
//
// Lives at <mod>/script/modules/bejaia.nut.

const BJ_CITY = "Bejaia"
const BJ_LEADER = "bejaia_siege1"         // Abu al-Hasan, the siege leader
const BJ_SPAWN_DONE = "bj_spawned"        // saved with the campaign
const BJ_SIEGE_OVER = "bj_siege_over"
const BJ_ASSAULTS = "bj_assaults"
const BJ_KILLED = "bj_killed"
const BJ_FIRST_ASSAULT_TURN = 4           // a year of siege, then the storm
const BJ_MAX_ASSAULTS = 3                // scripted assault attempts, then organic
const BJ_GIVE_UP_TURN = 12                // 1451: no more maintain re-orders after this
const BJ_DEATH_TURN = 16                  // 1448 + 4 years = 1452, the betrayal
const POPUPS_OFF = "scripted_events_disabled"

// 2026-12-12 Paul's ruling on who hears scripted news: "keep it regional." The named audience of
// each popup below stays as it was; a LOCAL faction outside it is added only when it is one of
// these Maghrebin powers around the Hafsid world (Tunis's own tributaries and neighbours).
const MAGHREB_SPHERE = ["touggourt", "dabbab", "dhawwawuda", "awlad_sulaym", "banu_uqba"]

// ---- helpers --------------------------------------------------------------------------------------

local function log(msg) {
    println("bejaia: " + msg)
}

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

local function cond(c, s) {
    return ::legacy.cond(c, s)
}

// one campaign-script command; logs a refusal once
local function cmd(c, name, args) {
    if (::game.runScriptCommand(name, args))
        return true
    log("runScriptCommand refused - " + name + " " + args)
    return false
}

// popup to the named factions plus the local player when it is a regional power (2026-12-12
// ruling, see MAGHREB_SPHERE), honoring the kill switch; the counter is set either way, as
// historical_spawns.nut does
local function popup(c, name, title, body, factionNames) {
    local ids = []
    foreach (n in factionNames) {
        local f = c.factionByName(n)
        if (f != null && f.valid)
            ids.append(f.id)
    }
    local lf = ::game.localFactionId()
    local seen = false
    foreach (i in ids)
        if (i == lf)
            seen = true
    if (!seen && lf >= 0) {
        local me = null
        try { me = c.factionById(lf) } catch (_e) {}
        if (me != null && me.valid)
            foreach (n in MAGHREB_SPHERE)
                if (n == me.name) {
                    ids.append(lf)
                    break
                }
    }
    if (counter(c, POPUPS_OFF) > 0 || ids.len() == 0) {
        c.setEventCounter(name, 1)
        return
    }
    c.raiseEvent(name, title, body, false, -1, -1, ids)
}

// ---- the horde (the old campaign_script stacks, bodyguard through spawnArmy,
// the rest one create_unit batch per (unit, exp) pair) --------------------------------------------

const BJ_BODYGUARD = "Hafsid Royal Guard"

// label, name, surname, age, tile, bodyguard experience, traits, then [unit, count, exp, arm, wep]
local HORDE = [
    {
        label = "bejaia_siege1", name = "Abu_al_Hasan", surname = "Hafsid",
        age = 45, x = 4, y = 170, bodyExp = 3,
        traits = [["GoodCommander", 2]],
        units = [
            ["Hafsid Royal Guard", 1, 1, 0, 0],
            ["Kurdish Javelinmen", 3, 1, 0, 0],
            ["Kurdish Javelinmen", 3, 0, 0, 0],
            ["Ghazi Infantry", 1, 1, 0, 0],
            ["Zwawa Highlanders", 1, 1, 0, 0],
            ["Zwawa Highlanders", 1, 0, 0, 0],
            ["Andalusi Crossbowmen", 1, 1, 0, 0],
            ["Arab Cavalry", 1, 1, 0, 0],
            ["Foot Askari", 1, 0, 0, 0],
        ],
    },
    {
        label = "bejaia_siege2", name = "Yahya", surname = "al_Bujayi",
        age = 38, x = 5, y = 171, bodyExp = 1,
        traits = [["GoodCommander", 1]],
        units = [
            ["Kurdish Javelinmen", 3, 0, 0, 0],
            ["Ghazi Infantry", 2, 0, 0, 0],
            ["Zwawa Highlanders", 1, 0, 0, 0],
            ["Andalusi Crossbowmen", 1, 0, 0, 0],
            ["Arab Cavalry", 1, 0, 0, 0],
            ["Foot Askari", 1, 0, 0, 0],
        ],
    },
    {
        label = "bejaia_siege3", name = "Ismail", surname = "al_Jazairi",
        age = 33, x = 6, y = 168, bodyExp = 1,
        traits = [["GoodCommander", 1]],
        units = [
            ["Kurdish Javelinmen", 3, 0, 0, 0],
            ["Ghazi Infantry", 1, 0, 0, 0],
            ["Zwawa Highlanders", 1, 0, 0, 0],
            ["Andalusi Crossbowmen", 2, 0, 0, 0],
            ["Arab Cavalry", 1, 0, 0, 0],
            ["Faris Lancers", 1, 0, 0, 0],
        ],
    },
]

// the claimant stack of the riot reemergence: a drawn name from the bejaia pool, the same
// shape the FACTION REEMERGENCE monitors give their houses (campaign_script.txt, Buda)
local CLAIMANT_TRAITS = [
    ["ReligionStarter", 1],
    ["LoyaltyStarter", 1],
    ["NaturalMilitarySkill", 2],
    ["GoodCommander", 2],
    ["BattleDread", 2],
    ["Brave", 2],
    ["Anger", 1],
]

local CLAIMANT_UNITS = [
    ["Hafsid Royal Guard", 2, 4, 1, 0],
    ["Kurdish Javelinmen", 4, 3, 0, 0],
    ["Zwawa Highlanders", 4, 3, 0, 0],
    ["Andalusi Crossbowmen", 4, 3, 0, 0],
    ["Arab Cavalry", 2, 3, 0, 0],
    ["Faris Lancers", 2, 3, 0, 0],
    ["Foot Askari", 4, 2, 0, 0],
]

local CLAIMANT_GARRISON = [
    ["Kurdish Javelinmen", 2, 3, 0, 0],
    ["Andalusi Crossbowmen", 2, 3, 0, 0],
]

// ---- turn 0: the resurrection ---------------------------------------------------------------------

::events.on("FactionTurnStart", function(e) {
    try {
        local f = (e != null && e?.faction != null) ? e.faction : null
        if (f == null || !f.valid || f.name != "hafsids")
            return
        local c = ::game.campaign()
        if (c == null || c.turnNumber != 0)
            return
        if (counter(c, BJ_SPAWN_DONE) > 0)
            return

        local bejaia = c.factionByName("bejaia")
        if (bejaia == null || !bejaia.valid) {
            log("no bejaia faction - the resurrection never ran")
            return
        }
        local bg = ::units.indexOf(BJ_BODYGUARD)
        if (bg < 0) {
            log("no EDU record for " + BJ_BODYGUARD + " - nothing spawned")
            return
        }

        foreach (h in HORDE) {
            // 2026-12-09 fix: spawnArmy wants the CharacterType enum, not the descr_character
            // title string - "named character" here threw "Wrong argument type, expected
            // 'integer', got 'string'" at every hafsids turn 0, so the horde never stood
            local army = bejaia.spawnArmy(h.name, h.surname, ::Enum.CharacterType.namedCharacter, h.label, "",
                                          h.x, h.y, h.age, true, -1, bg, h.bodyExp, 0, 0, -1)
            if (army == null) {
                log("spawnArmy refused for " + h.name + " at " + h.x + "," + h.y)
                continue
            }
            local rec = null
            try { rec = c.findCharacterByLabel(h.label) } catch (_e) {}
            if (rec != null && rec.valid)
                foreach (t in h.traits)
                    if (!rec.addTrait(t[0], t[1]))
                        log("trait not applied - " + t[0] + " " + t[1] + " on " + h.label)
            foreach (u in h.units)
                cmd(c, "create_unit", h.label + ", " + u[0] + ", num " + u[1]
                    + ", exp " + u[2] + ", arm " + u[3] + ", wep " + u[4])
        }

        // the old monitor's console_command diplomatic_stance hafsids bejaia war, through the
        // same engine transition vassal_wars uses; descr_strat already declares the pair at war,
        // so this is the belt-and-braces half (asking for the current stance is a no-op success)
        local hafsids = f
        local R = ::Enum.DiplomaticRelation
        try { c.setStance(R.war, hafsids, bejaia) } catch (_e) {}

        c.setEventCounter(BJ_SPAWN_DONE, 1)
        log("the horde of Abu al-Hasan stands west of " + BJ_CITY + " (turn " + c.turnNumber + ")")
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// ---- the siege ------------------------------------------------------------------------------------

local bjBejaiaTurn = false      // campaignTick gate: true through bejaia's own turn
local bjTickPushTurn = -1       // one assault re-queue log line per turn

local function armyOf(c, label) {
    local rec = null
    try { rec = c.findCharacterByLabel(label) } catch (_e) {}
    if (rec == null || !rec.valid) return null
    local ch = null
    try { ch = rec.character } catch (_e) {}
    if (ch == null || !ch.valid) return null
    local a = null
    try { a = ch.army } catch (_e) {}
    return (a != null && a.valid) ? a : null
}

local function settlementOf(c, name) {
    local s = null
    try { s = c.settlementByName(name) } catch (_e) {}
    return (s != null && s.valid) ? s : null
}

::events.on("PreFactionTurnStart", function(e) {
    try {
        local f = (e != null && e?.faction != null) ? e.faction : null
        if (f == null || !f.valid)
            return
        bjBejaiaTurn = (f.name == "bejaia")

        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0)
            return
        if (!bjBejaiaTurn)
            return
        if (counter(c, BJ_SPAWN_DONE) < 1)
            return
        if (counter(c, BJ_SIEGE_OVER) > 0)
            return
        if (counter(c, POPUPS_OFF) > 0)
            return
        local turn = c.turnNumber

        // over when the old man is gone, or when Bejaia is no longer Hafsid (won by bejaia
        // itself - survival - or taken by anyone else: the grudge is spent either way)
        if (!cond(c, "I_CharacterExists " + BJ_LEADER)) {
            c.setEventCounter(BJ_SIEGE_OVER, 1)
            log("siege over - " + BJ_LEADER + " is gone (turn " + turn + ")")
            return
        }
        if (!cond(c, "I_SettlementOwner " + BJ_CITY + " = hafsids")) {
            c.setEventCounter(BJ_SIEGE_OVER, 1)
            log("siege over - " + BJ_CITY + " is no longer Hafsid (turn " + turn + ")")
            return
        }

        // hold the siege whenever it is not standing
        if (!cond(c, "I_SettlementUnderSiege " + BJ_CITY)) {
            if (turn < BJ_GIVE_UP_TURN) {
                cmd(c, "siege_settlement", BJ_LEADER + ", " + BJ_CITY + ", maintain")
            }
            else {
                c.setEventCounter(BJ_SIEGE_OVER, 1)
                log("siege over - not standing by turn " + turn + ", the rest is organic")
            }
            return
        }

        // the storm, from BJ_FIRST_ASSAULT_TURN on
        if (turn >= BJ_FIRST_ASSAULT_TURN) {
            local attempts = counter(c, BJ_ASSAULTS)
            if (attempts >= BJ_MAX_ASSAULTS)
                return
            local s = settlementOf(c, BJ_CITY)
            local a = armyOf(c, BJ_LEADER)
            local can = false
            if (s != null && a != null) { try { can = a.canAssault(s) } catch (_e) {} }
            if (can && a.besiegeSettlement(s, true)) {
                attempts++
                c.setEventCounter(BJ_ASSAULTS, attempts)
                log("assault attempt " + attempts + "/" + BJ_MAX_ASSAULTS
                    + " queued on the general (turn " + turn + ")")
                if (attempts >= BJ_MAX_ASSAULTS) {
                    c.setEventCounter(BJ_SIEGE_OVER, 1)
                    log("siege over - scripted attempts spent, the rest is organic")
                }
            }
        }
    }
    catch (err) {
        log("FAILED (PreFactionTurnStart) - " + err)
    }
})

// the mid-turn push, exactly as the Piombino assault: the PreFactionTurnStart order can be
// dropped by the engine or overwritten by the faction AI's own planning, which runs right
// after that event; a push issued later in the turn survives. besiegeSettlement is idempotent
// while the order sits in the queue, so re-issuing every tick is safe. One log line per turn.
::events.on("campaignTick", function(...) {
    try {
        if (!bjBejaiaTurn)
            return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < BJ_FIRST_ASSAULT_TURN)
            return
        if (counter(c, BJ_SPAWN_DONE) < 1 || counter(c, BJ_SIEGE_OVER) > 0)
            return
        if (counter(c, POPUPS_OFF) > 0)
            return
        if (counter(c, BJ_ASSAULTS) >= BJ_MAX_ASSAULTS)
            return
        local s = settlementOf(c, BJ_CITY)
        if (s == null)
            return
        local owner = null
        try { owner = s.owner } catch (_e) {}
        if (owner == null || owner.name != "hafsids")
            return
        if (s.siegeCount <= 0)
            return
        local a = armyOf(c, BJ_LEADER)
        if (a == null)
            return
        local can = false
        try { can = a.canAssault(s) } catch (_e) { return }
        if (!can)
            return
        if (a.besiegeSettlement(s, true) && bjTickPushTurn != c.turnNumber) {
            bjTickPushTurn = c.turnNumber
            log("assault re-queued mid-turn (turn " + c.turnNumber + ")")
        }
    }
    catch (_e) {}
})

// ---- the death clock ------------------------------------------------------------------------------

::events.on("turnChanged", function(turn) {
    try {
        local c = ::game.campaign()
        if (c == null || turn < BJ_DEATH_TURN)
            return
        if (counter(c, BJ_KILLED) > 0)
            return
        local bejaia = c.factionByName("bejaia")
        if (bejaia == null || !bejaia.valid)
            return
        if (bejaia.status != 0)          // 0 alive: only a living, landless bejaia can be betrayed
            return
        if (bejaia.settlementCount > 0)
            return

        // 1452: the old man is lured to Tunis with promises of peace and dies there
        local reply = ::game.runConsoleCommand("kill_faction", "bejaia")
        c.setEventCounter(BJ_KILLED, 1)
        log("the death clock - bejaia held nothing, the faction is executed (turn " + turn
            + ") " + (reply != null ? reply : ""))
        popup(c, "BEJAIA_BETRAYAL", "The Last Hafsid of the West",
            "Lured to Tunis with promises of peace, Abu al-Hasan Ali has been seized and strangled "
            "by the men he trusted. The Kabylie hills give up their dead king without a rising; his "
            "captains scatter to Tunis, Tlemcen and the sea. The line of the Hafsid west is extinct.",
            ["hafsids"])
    }
    catch (err) {
        log("FAILED (turnChanged) - " + err)
    }
})

// ---- the riot reemergence -------------------------------------------------------------------------

::events.on("CityRiots", function(e) {
    try {
        local c = ::game.campaign()
        if (c == null)
            return
        local s = (e != null && e?.settlement != null) ? e.settlement : null
        if (s == null || !s.valid || s.name != BJ_CITY)
            return

        // only while the line is dead and landless: a living horde or an emerged bejaia is
        // nobody's ghost (status: 0 alive, 1 death pending, 2 dead, 3 dead until resurrected)
        local bejaia = c.factionByName("bejaia")
        if (bejaia == null || !bejaia.valid)
            return
        if (bejaia.status < 2)
            return
        if (bejaia.settlementCount > 0)
            return
        if (cond(c, "I_SettlementUnderSiege " + BJ_CITY))
            return

        local owner = null
        try { owner = s.owner } catch (_e) {}
        if (owner == null || !owner.valid || owner.name == "bejaia" || owner.name == "slave")
            return

        // ros_target and turmoil, as the FACTION REEMERGENCE monitors do
        ::game.runConsoleCommand("create_building", BJ_CITY + " ros_target")
        cmd(c, "add_settlement_turmoil", BJ_CITY + " 10")

        // a drawn claimant of the house, with the guard stack, at the city gate
        local bg = ::units.indexOf(BJ_BODYGUARD)
        if (bg < 0) {
            log("no EDU record for " + BJ_BODYGUARD + " - no reemergence")
            return
        }
        local army = bejaia.spawnArmy("random_name", "", ::Enum.CharacterType.namedCharacter, "bejaia_claimant1", "",
                                      5, 169, 30, true, -1, bg, 4, 0, 1, -1)
        if (army == null) {
            log("spawnArmy refused for the claimant at 5,169 - no reemergence")
            return
        }
        local rec = null
        try { rec = c.findCharacterByLabel("bejaia_claimant1") } catch (_e) {}
        if (rec != null && rec.valid)
            foreach (t in CLAIMANT_TRAITS)
                if (!rec.addTrait(t[0], t[1]))
                    log("trait not applied - " + t[0] + " " + t[1] + " on the claimant")
        foreach (u in CLAIMANT_UNITS)
            cmd(c, "create_unit", "bejaia_claimant1, " + u[0] + ", num " + u[1]
                + ", exp " + u[2] + ", arm " + u[3] + ", wep " + u[4])

        // the handover, from whoever holds the city
        cmd(c, "faction_emerge", "bejaia " + owner.name + " 1 400.0 0.0 1.2 town false")
        foreach (u in CLAIMANT_GARRISON)
            cmd(c, "create_unit", BJ_CITY + ", " + u[0] + ", num " + u[1]
                + ", exp " + u[2] + ", arm " + u[3] + ", wep " + u[4])

        // the clock re-arms for the faction's new life; the old horde's siege arc is spent
        c.setEventCounter(BJ_KILLED, 0)
        c.setEventCounter(BJ_SIEGE_OVER, 1)
        log("the line rises again in " + BJ_CITY + ", out of " + owner.name
            + " hands (turn " + c.turnNumber + ")")
        popup(c, "BEJAIA_REEMERGE", "The Hafsid Line Rises Again",
            "Riots in Bejaia have opened the gates to the old house. A claimant of the Hafsid "
            "line marches his guard through the streets his cousins lost, and the city that "
            "Uthman took in 1439 is Hafsid ground again.",
            [owner.name, "hafsids"])
    }
    catch (err) {
        log("FAILED (CityRiots) - " + err)
    }
})

// Console handle: EX.bejaia.report() prints the whole state at a glance.
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.bejaia <- {
    report = function() {
        local c = ::game.campaign()
        if (c == null) {
            println("bejaia: no campaign open")
            return
        }
        local b = c.factionByName("bejaia")
        println("  bejaia: status " + (b != null && b.valid ? b.status : "?")
            + ", settlements " + (b != null && b.valid ? b.settlementCount : "?"))
        println("  spawned " + counter(c, BJ_SPAWN_DONE) + ", siege over " + counter(c, BJ_SIEGE_OVER)
            + ", assaults " + counter(c, BJ_ASSAULTS) + ", killed " + counter(c, BJ_KILLED)
            + " (turn " + c.turnNumber + ")")
    },
}
