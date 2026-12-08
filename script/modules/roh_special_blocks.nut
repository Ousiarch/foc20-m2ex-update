// Rise of Heroes: the five special blocks (ported out of campaign_script.txt 8 Dec 2026).
//
// The five turn blocks the first Rise-of-Heroes pass left behind, now rebuilt on the house
// API too. They needed two things the first pass did not have: the engine's random
// character names, and a decision on the blocking while-loop pause. Both are solved:
//   - random_name spawns draw their name through CharacterRecord.randomiseName, from the
//     same per-faction name lists the engine used
//   - the SWISS_HELP choice is raised at turn 108 and read at the next turn transition,
//     exactly like the offers in mercenary_offers.nut - a Squirrel handler never blocks
//     the turn, and the caller accepted the one-turn-later resolution
//
// What is in here (turn = the local faction's FactionTurnStart, exact turn, never retried):
//   t108 - the SWISS_HELP choice offer to switzerland (add_money -3000 on accept) plus the
//          BATTLE_OF_HERICOURT notice, which always fires
//   t112 - BATTLE_OF_MURAT: Charles the Bold, Jacques of Savoy and Antoine of Burgundy
//          muster under 'slave' with a swiss sub-faction, besiege Bern, and one of three
//          Jean variants follows, depending on who is local and on the SWISS_HELP answer;
//          the NICOLA_MONFORTE_OFFER follow-up reads the counter mercenary_offers.nut
//          left behind (never reset, on purpose)
//   t121 - BURGUNDIAN_INHERITANCE2 (only when the ported BURGUNDIAN_INHERITANCE was
//          accepted): an Austrian relief army with a random-named general
//   t136 - MUSCOVITE_EMBASSY: tatars money and a random-named reinforcement army
//          (only while the tatars hold a settlement)
//   t149 - a random-named trinacrian general spawns (unless trinacria is local)
//
// Deliberate differences to the campaign_script blocks:
//   - the SWISS_HELP popup resolves one turn transition later than the old while-loop
//     pause; everything else in these blocks runs the same turn as before
//   - generate_random_counter runs verbatim through the campaign-script bridge
//     (runScriptCommand), so the burgundian_reinforcements roll keeps the engine's RNG
//   - popups respect the mod's scripted_events_disabled counter (popup only, effects
//     always run); the old blocks had no such switch
//   - raiseEvent takes literal title/body strings (generated templates, edit freely)
//   - direction / battle_model on spawn_army lines are not ported (cosmetic only)
//
// Saves from before the move: an entry whose popup already showed is seeded done from its
// event counter. SWISS_HELP is finer-grained: popup counter set but no answer yet seeds
// the pending state instead, so an unanswered offer still resolves.
//
// Lives at <mod>/script/modules/roh_special_blocks.nut. Deploy together with the stripped
// campaign_script.txt from this repository: both sides firing would double every block.

const DONE = "rsb_done_"        // done counters, saved with the campaign
const PENDING = "rsb_pending_" // offer standing, saved with the campaign
const POPUPS_OFF = "scripted_events_disabled"

// ---- the blocks ---------------------------------------------------------------------

local ENTRIES = [
    {
        key = "t108_swiss_help",
        turn = 108,
        conds = null,
        seed = "BATTLE_OF_HERICOURT",
        offer = {
            name = "SWISS_HELP", title = "Swiss Help", body = "The Swiss cantons ask switzerland to help fund the war effort against Burgundy.",
            factions = ["switzerland"],
            offerConds = ["I_LocalFaction switzerland"],
            accept = [
                { op = "cmd", cmd = "add_money", via = "script", args = "switzerland -3000" },
            ],
            decline = []
        },
        ops = [
            { op = "event", name = "BATTLE_OF_HERICOURT", title = "Battle Of Hericourt", body = "Battle Of Hericourt. Edit this text freely.", choice = false, factions = null },
        ]
    },
    {
        key = "t112_battle_of_murat",
        turn = 112,
        conds = null,
        seed = "BATTLE_OF_MURAT",
        ops = [
            { op = "event", name = "BATTLE_OF_MURAT", title = "Battle Of Murat", body = "Battle Of Murat - BATTLE_OF_MURAT in event_strings.txt may hold the real text; edit freely.", choice = false, factions = null },
            { op = "army", faction = "slave", subFaction = "switzerland",
              name = "Charles", type = "named character", age = 43, x = 65, y = 385,
              label = "Charles_the_Bold1", portrait = "Charles_the_Bold", family = false,
              randomName = false,
              traits = [["Biography_Charles_the_Bold", 1], ["Ethnic_Burgundian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["Intelligent", 2], ["Bloodthirsty", 1], ["InspiringSpeaker", 2], ["BattleDread", 2], ["Brave", 1], ["Austere", 1], ["Energetic", 2], ["StrategyDread", 2], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Welsche Garde", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Charles_the_Bold1 duke_of_burgundy" },
            { op = "console", cmd = "give_ancillary", args = "Charles_the_Bold1 order_of_the_golden_fleece" },
            { op = "console", cmd = "give_ancillary", args = "Charles_the_Bold1 chancellor_burgundy" },
            { op = "unit", args = "Charles_the_Bold1, Welsche Garde, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, French Knights, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, Mounted Sergeants, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, Austrian Armoured Halberdiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, English Men at Arms, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, Flemish Pikemen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, Arbaletriers de Provence, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, Burgundian Guard Archers, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, Burgundian Archers, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, French Arquebusiers, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Charles_the_Bold1, NE Basilisk, num 2, exp 2, arm 0, wep 0" },
            { op = "if", conds = ["not I_SettlementUnderSiege Bern", "not I_SettlementOwner Bern = slave"], ops = [
                    { op = "cmd", cmd = "siege_settlement", via = "script", args = "Charles_the_Bold1, Bern, maintain" },
            ] },
            { op = "army", faction = "slave", subFaction = "switzerland",
              name = "Jacques", type = "named character", age = 26, x = 64, y = 385,
              label = "Jacques_of_Savoy1", portrait = "Jacques_of_Savoy", family = false,
              randomName = false,
              traits = [["Biography_Jacques_of_Savoy", 1], ["Ethnic_Burgundian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Brave", 2], ["GoodCommander", 2], ["BattleChivalry", 2], ["Loyal", 2], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["French Knights", 3, 0, 0]] },
            { op = "unit", args = "Jacques_of_Savoy1, French Knights, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Jacques_of_Savoy1, Mounted Sergeants, num 3, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Jacques_of_Savoy1, Neapolitan Voulgier Levy, num 3, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Jacques_of_Savoy1, Flemish Pikemen, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Jacques_of_Savoy1, Pavise Spearmen, num 3, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Jacques_of_Savoy1, Burgundian Archers, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Jacques_of_Savoy1, Merc Genoese Pavise Crossbowmen, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Jacques_of_Savoy1, NE Basilisk, num 1, exp 1, arm 0, wep 0" },
            { op = "army", faction = "slave", subFaction = "switzerland",
              name = "Antoine", type = "named character", age = 55, x = 64, y = 382,
              label = "Antoine_of_Burgundy1", portrait = "Antoine_of_Burgundy", family = false,
              randomName = false,
              traits = [["Biography_Antoine_of_Burgundy", 1], ["Ethnic_Burgundian", 1], ["BastardSon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Brave", 2], ["GoodCommander", 2], ["TourneyKnight", 3], ["GoodAdministrator", 1], ["Loyal", 1], ["CrusaderHistory", 1], ["Gregarious", 1], ["Cultured", 1], ["Girls", 2], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Austrian Late Bodyguard", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Antoine_of_Burgundy1 order_of_the_golden_fleece" },
            { op = "unit", args = "Antoine_of_Burgundy1, Welsche Garde, num 1, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Antoine_of_Burgundy1, Mounted Sergeants, num 1, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Antoine_of_Burgundy1, Mounted Crossbowmen, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Antoine_of_Burgundy1, Neapolitan Voulgier Levy, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Antoine_of_Burgundy1, French Pikemen, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Antoine_of_Burgundy1, German Spearmen, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Antoine_of_Burgundy1, English Longbowmen, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Antoine_of_Burgundy1, Pavise Hookgunners, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Antoine_of_Burgundy1, NE Cannon, num 1, exp 1, arm 0, wep 0" },
            { op = "if", conds = ["not I_LocalFaction switzerland"], ops = [
                    { op = "army", faction = "slave", subFaction = "switzerland",
                      name = "Jean", type = "named character", age = 40, x = 65, y = 382,
                      label = "John_of_Luxemburg1", portrait = "John_of_Luxemburg", family = false,
                      randomName = false,
                      traits = [["Biography_John_of_Luxemburg", 1], ["Ethnic_Burgundian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["Brave", 1], ["GoodCommander", 2], ["GoodAdministrator", 1], ["Loyal", 1], ["Drink", 1], ["HaleAndHearty", 4], ["ReligiousActivity", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Austrian Late Bodyguard", 2, 0, 0]] },
                    { op = "unit", args = "John_of_Luxemburg1, Ritters, num 1, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, Mounted Sergeants, num 2, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, Neapolitan Voulgier Levy, num 2, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, German Pikemen, num 2, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, German Spearmen, num 2, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, Burgundian Archers, num 1, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, Pavise Hookgunners, num 2, exp 1, arm 0, wep 0" },
            ] },
            { op = "if", conds = ["I_LocalFaction switzerland", "I_EventCounter SWISS_HELP_declined = 1"], ops = [
                    { op = "army", faction = "slave", subFaction = "switzerland",
                      name = "Jean", type = "named character", age = 40, x = 65, y = 382,
                      label = "John_of_Luxemburg1", portrait = "John_of_Luxemburg", family = false,
                      randomName = false,
                      traits = [["Biography_John_of_Luxemburg", 1], ["Ethnic_Burgundian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["Brave", 1], ["GoodCommander", 2], ["Handsome", 1], ["Loyal", 1], ["Drink", 1], ["HaleAndHearty", 4], ["ReligiousActivity", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Austrian Late Bodyguard", 2, 0, 0]] },
                    { op = "unit", args = "John_of_Luxemburg1, Ritters, num 1, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, Mounted Sergeants, num 2, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, Neapolitan Voulgier Levy, num 2, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, German Pikemen, num 2, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, German Spearmen, num 2, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, Burgundian Archers, num 1, exp 1, arm 0, wep 0" },
                    { op = "unit", args = "John_of_Luxemburg1, Pavise Hookgunners, num 2, exp 1, arm 0, wep 0" },
            ] },
            { op = "if", conds = ["I_LocalFaction switzerland", "I_EventCounter SWISS_HELP_accepted = 1"], ops = [
                    { op = "cmd", cmd = "generate_random_counter", via = "script", args = "burgundian_reinforcements 1 2" },
                    { op = "if", conds = ["I_EventCounter burgundian_reinforcements = 1"], ops = [
                            { op = "army", faction = "slave", subFaction = "switzerland",
                              name = "Jean", type = "named character", age = 40, x = 65, y = 382,
                              label = "John_of_Luxemburg1", portrait = "John_of_Luxemburg", family = false,
                              randomName = false,
                              traits = [["Biography_John_of_Luxemburg", 1], ["Ethnic_Burgundian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["Brave", 1], ["GoodCommander", 2], ["GoodAdministrator", 1], ["Loyal", 1], ["Drink", 1], ["HaleAndHearty", 4], ["ReligiousActivity", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Austrian Late Bodyguard", 2, 0, 0]] },
                            { op = "unit", args = "John_of_Luxemburg1, Ritters, num 1, exp 1, arm 0, wep 0" },
                            { op = "unit", args = "John_of_Luxemburg1, Mounted Sergeants, num 2, exp 1, arm 0, wep 0" },
                            { op = "unit", args = "John_of_Luxemburg1, Neapolitan Voulgier Levy, num 2, exp 1, arm 0, wep 0" },
                            { op = "unit", args = "John_of_Luxemburg1, German Pikemen, num 2, exp 1, arm 0, wep 0" },
                            { op = "unit", args = "John_of_Luxemburg1, German Spearmen, num 2, exp 1, arm 0, wep 0" },
                            { op = "unit", args = "John_of_Luxemburg1, Burgundian Archers, num 1, exp 1, arm 0, wep 0" },
                            { op = "unit", args = "John_of_Luxemburg1, Pavise Hookgunners, num 2, exp 1, arm 0, wep 0" },
                    ] },
                    { op = "if", conds = ["I_EventCounter burgundian_reinforcements = 2"], ops = [
                    ] },
            ] },
            { op = "if", conds = ["I_LocalFaction switzerland", "I_EventCounter NICOLA_MONFORTE_OFFER_declined = 1"], ops = [
                    { op = "army", faction = "slave", subFaction = "milan",
                      name = "Nicola", type = "named character", age = 47, x = 68, y = 394,
                      label = "Nicola_Monforte1", portrait = null, family = false,
                      randomName = false,
                      traits = [["Biography_Nicola_Monforte", 1], ["Ethnic_Campanian", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Condottieri_lvl", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "Nicola_Monforte1 mercenary_captain" },
                    { op = "unit", args = "Nicola_Monforte1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
                    { op = "unit", args = "Nicola_Monforte1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
                    { op = "unit", args = "Nicola_Monforte1, Condotta Pikemen, num 3, exp 2, arm 0, wep 0" },
                    { op = "unit", args = "Nicola_Monforte1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
                    { op = "unit", args = "Nicola_Monforte1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
                    { op = "unit", args = "Nicola_Monforte1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
                    { op = "unit", args = "Nicola_Monforte1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            ] },
        ]
    },
    {
        key = "t121_burgundian_inheritance2",
        turn = 121,
        conds = ["I_EventCounter BURGUNDIAN_INHERITANCE_accepted = 1"],
        seed = "BURGUNDIAN_INHERITANCE2",
        ops = [
            { op = "event", name = "BURGUNDIAN_INHERITANCE2", title = "Burgundian Inheritance2", body = "Burgundian Inheritance2 - BURGUNDIAN_INHERITANCE2 in event_strings.txt may hold the real text; edit freely.", choice = false, factions = null },
            { op = "counter", name = "BURGUNDIAN_UNITS", value = 1 },
            { op = "camera", cmd = "move_strat_camera", args = "122, 291" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 186, y = 403,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Burgundian", 1], ["GoodCommander", 2], ["Loyal", 3], ["EthnoDetermined", 1]], units = [["Welsche Garde", 2, 0, 0], ["Welsche Garde", 2, 0, 0], ["Flemish Pikemen", 2, 0, 0], ["Burgundian Guard Archers", 2, 0, 0], ["Burgundian Archers", 2, 0, 0]] },
        ]
    },
    {
        key = "t136_muscovite_embassy",
        turn = 136,
        conds = ["I_NumberOfSettlements tatars > 0"],
        seed = "MUSCOVITE_EMBASSY",
        ops = [
            { op = "event", name = "MUSCOVITE_EMBASSY", title = "Muscovite Embassy", body = "Muscovite Embassy - MUSCOVITE_EMBASSY in event_strings.txt may hold the real text; edit freely.", choice = false, factions = null },
            { op = "console", cmd = "add_money", args = "tatars, 2000" },
            { op = "army", faction = "tatars", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 453, y = 346,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Dvor Horse Archers", 2, 0, 0], ["Dvor Horse Archers", 2, 0, 0]] },
            { op = "if", conds = ["I_LocalFaction tatars"], ops = [
                    { op = "camera", cmd = "move_strat_camera", args = "389, 234" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            ] },
        ]
    },
    {
        key = "t149_spawn_149",
        turn = 149,
        conds = ["not I_LocalFaction trinacria"],
        seed = null,
        ops = [
            { op = "army", faction = "trinacria", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 130, y = 202,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Provvisionati Demaniali", 2, 0, 0], ["Provvisionati Demaniali", 2, 0, 0]] },
        ]
    },
]


// ---- machinery -----------------------------------------------------------------------------------------

local function log(msg) { println("roh special blocks: " + msg) }

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

local function condHolds(cond) {
    return ::game.evaluateCondition(cond)
}

local CHAR_TYPE = {
    ["named character"] = ::Enum.CharacterType.namedCharacter,
    general = ::Enum.CharacterType.general,
    admiral = ::Enum.CharacterType.admiral,
}

local function spawnArmyOp(c, op) {
    local f = null
    try { f = c.factionByName(op.faction) } catch (_e) {}
    if (f == null || !f.valid) {
        log("army: faction " + op.faction + " not found, spawn skipped")
        return
    }
    local subId = -1
    if (op.subFaction != null) {
        local sf = null
        try { sf = c.factionByName(op.subFaction) } catch (_e) {}
        if (sf != null && sf.valid)
            subId = sf.id
    }
    local t = ::Enum.CharacterType.general
    if (op.type in CHAR_TYPE)
        t = CHAR_TYPE[op.type]
    local unitIndex = -1
    local exp = 0
    local wep = 0
    local arm = 0
    if (op.units.len() > 0) {
        unitIndex = ::units.indexOf(op.units[0][0])
        exp = op.units[0][1]
        wep = op.units[0][3]
        arm = op.units[0][2]
    }
    local army = f.spawnArmy(op.name, "", t, op.label == null ? "" : op.label,
                             op.portrait == null ? "" : op.portrait,
                             op.x, op.y, op.age, op.family, subId,
                             unitIndex, exp, wep, arm, -1)
    if (army == null) {
        log("army: spawnArmy refused for " + op.name + " at " + op.x + "," + op.y)
        return
    }
    local rec = army.leader.record
    if (op.randomName) {
        // the old 'random_name': draw first name and surname from the faction's own list
        if (!rec.randomiseName(f.id))
            log("army: randomiseName refused for the " + op.faction + " captain")
    }
    foreach (tr in op.traits) {
        if (!rec.addTrait(tr[0], tr[1]))
            log("army: trait not applied - " + tr[0] + " " + tr[1] + " on " + op.name)
    }
    for (local i = 1; i < op.units.len(); i++) {
        local u = op.units[i]
        if (army.createUnit(u[0], u[1], u[2], u[3], -1) == null)
            log("army: unit not created - " + u[0] + " on " + op.name)
    }
}

local function runCmd(op) {
    local ok = false
    if (op.via == "console")
        ok = ::game.runConsoleCommand(op.cmd, op.args)
    else
        ok = ::game.runScriptCommand(op.cmd, op.args)
    if (!ok)
        log("command refused - " + op.cmd + " " + op.args)
}

local function raiseEvent(c, op, choice) {
    local ids = []
    if (op.factions != null) {
        foreach (n in op.factions) {
            local f = null
            try { f = c.factionByName(n) } catch (_e) {}
            if (f != null && f.valid)
                ids.append(f.id)
        }
    }
    else {
        ids.append(::game.localFactionId())
    }
    if (ids.len() == 0) {
        c.setEventCounter(op.name, 1)     // nobody alive to see it; counter still set
        return
    }
    if (counter(c, POPUPS_OFF) > 0) {
        c.setEventCounter(op.name, 1)     // popups off; counter still set
        return
    }
    c.raiseEvent(op.name, op.title, op.body, choice, -1, -1, ids)
}

local function runOp(c, op) {
    switch (op.op) {
        case "event":
            raiseEvent(c, op, op.choice)
            break
        case "army":
            spawnArmyOp(c, op)
            break
        case "unit":
            runCmd({ cmd = "create_unit", via = "script", args = op.args })
            break
        case "console":
            ::game.runConsoleCommand(op.cmd, op.args)
            break
        case "cmd":
            runCmd(op)
            break
        case "camera":
            ::game.runScriptCommand(op.cmd, op.args)
            break
        case "counter":
            c.setEventCounter(op.name, op.value)
            break
        case "if": {
            local ok = true
            foreach (cond in op.conds)
                if (!condHolds(cond)) { ok = false; break }
            if (ok)
                foreach (sub in op.ops)
                    runOp(c, sub)
            break
        }
        default:
            log("unknown op - " + op.op)
    }
}

local function runOps(c, ops) {
    foreach (op in ops)
        runOp(c, op)
}

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        // 1. resolve the standing SWISS_HELP offer - any faction's turn start, as soon as
        //    the answer is in. The answer counters are NOT reset: the turn-112 block below
        //    still reads them, exactly as the old script did.
        foreach (e in ENTRIES) {
            if (e.offer == null) continue
            if (counter(c, PENDING + e.key) == 0) continue
            if (counter(c, e.offer.name + "_accepted") > 0) {
                runOps(c, e.offer.accept)
                c.setEventCounter(PENDING + e.key, 0)
                log(e.key + ": swiss help accepted, the treasury pays (turn " + turn + ")")
            }
            else if (counter(c, e.offer.name + "_declined") > 0) {
                c.setEventCounter(PENDING + e.key, 0)
                log(e.key + ": swiss help declined (turn " + turn + ")")
            }
        }

        // 2. run the blocks, at the local faction's turn only, exact turn, never retried
        if (f.id != ::game.localFactionId()) return
        foreach (e in ENTRIES) {
            if (turn != e.turn) continue
            if (counter(c, DONE + e.key) > 0) continue
            // a pre-move save: the popup already showed (and was answered) - block done
            if (e.seed != null && (counter(c, e.seed) > 0)) {
                c.setEventCounter(DONE + e.key, 1)
                continue
            }
            local ok = true
            if (e.conds != null)
                foreach (cond in e.conds)
                    if (!condHolds(cond)) { ok = false; break }
            if (!ok) {
                c.setEventCounter(DONE + e.key, 1)   // the turn passes unrewarded, as before
                continue
            }
            // the SWISS_HELP offer: finer-grained seeding - popup raised but unanswered in
            // a pre-move save seeds the pending state, so the answer still resolves
            if (e.offer != null) {
                local raised = counter(c, e.offer.name) > 0
                local answered = counter(c, e.offer.name + "_accepted") > 0
                    || counter(c, e.offer.name + "_declined") > 0
                if (!raised && !answered) {
                    local offerOk = true
                    foreach (cond in e.offer.offerConds)
                        if (!condHolds(cond)) { offerOk = false; break }
                    if (offerOk) {
                        raiseEvent(c, { name = e.offer.name, title = e.offer.title,
                                        body = e.offer.body, factions = e.offer.factions }, true)
                        c.setEventCounter(PENDING + e.key, 1)
                        log(e.key + ": SWISS_HELP offered (turn " + turn + ")")
                    }
                }
                else if (raised && !answered) {
                    c.setEventCounter(PENDING + e.key, 1)
                    log(e.key + ": SWISS_HELP re-armed from an old save (turn " + turn + ")")
                }
            }
            runOps(c, e.ops)
            c.setEventCounter(DONE + e.key, 1)
            log(e.key + " ran (turn " + turn + ")")
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// Console handle: EX.rohBlocks.report() prints every block still pending
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.rohBlocks <- {
    report = function() {
        local c = ::game.campaign()
        if (c == null) {
            log("no campaign open")
            return
        }
        local shown = 0
        foreach (e in ENTRIES) {
            if (e.turn > c.turnNumber) continue
            local st = counter(c, DONE + e.key) > 0 ? "done"
                : (counter(c, PENDING + e.key) > 0 ? "PENDING" : "pending")
            println("  " + e.key + ": turn " + e.turn + " (now " + c.turnNumber + "), " + st)
            shown++
        }
        println("roh special blocks: " + shown + " blocks at or before turn " + c.turnNumber)
    },
}

println("roh special blocks: ready (" + ENTRIES.len() + " blocks, turns "
    + ENTRIES[0].turn + "-" + ENTRIES[ENTRIES.len() - 1].turn + ")")

