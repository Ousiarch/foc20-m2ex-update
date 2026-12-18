// Rise of Heroes (ported out of campaign_script.txt 8 Dec 2026).
//
// The old RISE OF HEROES banner section: 258 of its 263 turn blocks, rebuilt on the house
// API. Each block was one 'if I_TurnNumber = N [and COND]...' inside the single
// FactionTurnStart FactionIsLocal monitor, firing once, at the local faction's turn N
// exactly, never retried - the module keeps those semantics one for one. The five blocks
// that needed the engine's random names or a player decision live next door in
// roh_special_blocks.nut (see below).
//
// How it works:
//   - every entry is checked at the local faction's FactionTurnStart only (the old
//     monitor was FactionIsLocal), when the campaign turn is exactly entry.turn
//   - entry.conds are campaign-script condition lines (nested 'if I_LocalFaction X' etc.
//     were split into their own entries with the condition carried along), evaluated
//     verbatim through game.evaluateCondition
//   - when they all hold the ops run in the original order and a done counter
//     (hh_done_<key>, saved with the campaign) is set; the turn is never retried
//   - ops are a small faithful vocabulary of the old statements:
//       event   - raiseEvent popup + event counter (see below)
//       army    - faction:spawnArmy (name/age/label/portrait/family/traits/units),
//                family entries may carry father (+fatherFaction): the spawn keeps its
//                army/place, and the record is re-parented onto the named father so the
//                tree shows the historical line; unresolved or refused fathers fall back
//                to the engine's auto-placement, with a log line either way,
//                 the first unit is the bodyguard, the rest via army.createUnit
//       agent   - spawn_character, verbatim through runScriptCommand
//       unit    - create_unit, runScriptCommand verbatim (or native on a label this
//                 entry just spawned)
//       console - console_command give_trait / give_ancillary / remove_ancillary /
//                 diplomatic_stance, verbatim through runConsoleCommand
//       cmd     - bare script commands (add_money, increment_kings_purse,
//                 kill_character, siege_settlement, send_character_off_map) through
//                 runScriptCommand with the original argument text
//       camera  - move_strat_camera / zoom_strat_camera / reveal_tile /
//                 hide_all_revealed_tiles through runScriptCommand
//       counter - set_event_counter, native
//
// Deliberate differences to the campaign_script blocks:
//   - an army spawn for a dead faction is refused outright (see the deadStatus guard in
//     spawnArmyOp): the engine would silently resurrect the faction and kill it off again
//     the same turn for lack of a settlement, leaking the label for the comeback monitors.
//     The campaign_script.txt faction_emerge monitors own resurrection; heroes only reinforce
//     the living. Label-referencing follow-up ops of a skipped spawn are skipped quietly
//   - campaign_wait is not ported: a Squirrel handler must never block the turn. The
//     camera moves still run, back to back instead of paced
//   - the popup respects the mod's scripted_events_disabled counter (popup only, the
//     spawns and effects always run); the old blocks had no such switch at all
//   - the popup goes only to the factions named in the event that are alive; an event
//     with no factions clause went to the local player and still does
//   - the popup rides the engine's own historic_event command, so the scroll resolves
//     the <name>_TITLE / <name>_BODY text out of historic_events.txt exactly as the old
//     campaign_script blocks did; the entry's title/body templates are only the fallback
//     (names in LITERAL_EVENTS and a refused command raise them as literal text instead)
//   - a spawn's direction and battle_model are not ported (cosmetic only, the house API
//     has no parameter for them)
//
// Saves from before the move: if the old block already fired, its historic_event bumped
// the event counter; entries with a popup seed their done counter from it, so nothing
// fires twice. Entries without a popup cannot seed, but they only ever fired at one
// exact turn, and the turn has passed in any save that saw them.
//
// The five blocks this module does not carry moved 8 Dec 2026 to
// script/modules/roh_special_blocks.nut, which resolves the choices without pausing:
//   - turn 108: the SWISS_HELP choice offer and the BATTLE_OF_HERICOURT notice
//   - turn 112: the SWISS_HELP aftermath (generate_random_counter John-of-Luxemburg
//     spawns) and the NICOLA_MONFORTE_OFFER decline follow-up
//   - turns 121 / 136 / 149: random_name spawns (randomiseName rolls the general's name)
//
// Lives at <mod>/script/modules/historical_heroes.nut. Deploy together with the stripped
// campaign_script.txt from this repository: both sides of a block firing at once would
// double every spawn.

const PREFIX = "hh_done_"           // done counters: hh_done_<key>, saved with the campaign
const POPUPS_OFF = "scripted_events_disabled"   // mod-wide popup kill switch

// ---- the entries ---------------------------------------------------------------------------

local ENTRIES = [
    {
        key = "battle_of_kosovo",
        turn = 2,
        conds = ["not I_LocalFaction ottoman", "not I_LocalFaction hungary"],
        ops = [
            { op = "event", name = "BATTLE_OF_KOSOVO", title = "Battle of Kosovo", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "andreas_palaiologos_rising",
        turn = 76,
        conds = ["I_SettlementOwner Constantinople = byzantium"],
        ops = [
            { op = "event", name = "ANDREAS_PALAIOLOGOS_RISING", title = "Andreas Palaiologos Rising", body = "Andreas Palaiologos has come of age and taken the field for byzantium.", choice = false, factions = ["byzantium"] },
            { op = "army", faction = "byzantium", subFaction = null, name = "Andreas Palaiologos", type = "named character", age = 16, x = 371, y = 263, label = "Andreas_Palaiologos1", portrait = "Andreas_Palaiologos", family = true, father = "Thomas Palaiologos", traits = [["Biography_Andreas_Palaiologos", 1], ["Ethnic_Constantinopolitan", 1], ["Royal_Blood_Greek", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 2], ["ExpensiveTastes", 2], ["GovernorInclination", 1], ["GoodAdministrator", 1], ["NaturalMilitarySkill", 2], ["Loyal", 1], ["PublicFaith", 1], ["Cultured", 1], ["BiologicalSon", 1], ["HaleAndHearty", 6], ["House_Roman_1_Palaiologoi_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 2]], units = [["Oikeioi", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Andreas_Palaiologos1 House_Roman_1_Palaiologoi" },
        ],
    },
    {
        key = "mesih_rising",
        turn = 32,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "MESIH_RISING", title = "Mesih Rising", body = "Mesih has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Mesih", type = "named character", age = 16, x = 342, y = 270, label = null, portrait = "Mesih_Pasha", family = false, traits = [["Biography_Mesih_Pasha", 1], ["Ethnic_Constantinopolitan", 1], ["Royal_Blood_Greek", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 2], ["GoodDiplomat", 4], ["StrategicSkill", 2], ["PoliticsSkill", 2], ["Eastern_Edu", 1], ["Loyal", 2], ["GoodAdministrator", 2], ["Energetic", 3], ["LogisticalSkill", 2], ["GoodTrader", 1], ["GovernorInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["PublicFaith", 2], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "ivan_crnojevic_rising",
        turn = 32,   // 1456; 2026-12-13 zeta: Ivan Crnojevic, Stefan's son, is not in descr_strat (age 8 at the 1448 start)
        conds = ["I_NumberOfSettlements zeta > 0"],
        ops = [
            { op = "event", name = "IVAN_CRNOJEVIC_RISING", title = "Ivan Crnojevic Rising", body = "Ivan Crnojevic, son of Stefan Crnojevic, has come of age at Zabljak and taken the field for zeta.", choice = false, factions = ["serbia", "venice", "ragusa"] },
            { op = "army", faction = "zeta", subFaction = null, name = "Ivan Crnojevic", type = "named character", age = 16, x = 226, y = 286, label = "Ivan_Crnojevic1", portrait = null, family = true, father = "Stefan Crnojevic", traits = [["Biography_Ivan_Crnojevic", 1], ["Ethnic_Duclian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 1], ["NaturalMilitarySkill", 2], ["GoodCommander", 1], ["House_Zeta_Crnojevic_t", 1], ["BiologicalSon", 1], ["PublicFaith", 1], ["EthnoDetermined", 1]], units = [["Serbian Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ivan_Crnojevic1 House_Zeta_Crnojevic" },
        ],
    },
    {
        key = "koca_davud_rising",
        turn = 48,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "KOCA_DAVUD_RISING", title = "Koca Davud Rising", body = "Davud has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Davud", type = "named character", age = 16, x = 342, y = 270, label = null, portrait = "Koca_Davud", family = false, traits = [["Biography_Koca_Davud", 1], ["Ethnic_Tosk", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodCavalryGeneral", 1], ["Bloodthirsty", 1], ["GoodAttacker", 1], ["Energetic", 2], ["Disciplinarian", 1], ["LogisticalSkill", 2], ["Brave", 2], ["Eastern_Edu", 1], ["Loyal", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 3], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "bayezid_ii",
        turn = 52,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "BAYEZID_II", title = "Bayezid Ii", body = "The chronicle records the event.", choice = false, factions = null },
            // 2026-12-12 FutureHeir console grant removed along with the trait (was a Lua-style -- comment, which broke the module)
        ],
    },
    {
        key = "kraloglu_rising",
        turn = 60,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "KRALOGLU_RISING", title = "Kraloglu Rising", body = "Ishak has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Ishak", type = "named character", age = 16, x = 342, y = 270, label = null, portrait = "Ishak_Kraloglu", family = false, traits = [["Biography_Ishak_Kraloglu", 1], ["Ethnic_Bosnian", 1], ["Royal_Blood_Bosnian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 2], ["StrategicSkill", 2], ["Eastern_Edu", 1], ["GoodAdministrator", 1], ["GoodTrader", 1], ["GovernorInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["PublicFaith", 1], ["Wantschool", 32]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "ali_hadim_rising",
        turn = 80,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "ALI_HADIM_RISING", title = "Ali Hadim Rising", body = "Ali Hadim has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Ali Hadim", type = "named character", age = 16, x = 342, y = 270, label = null, portrait = "Ali_Hadim", family = false, traits = [["Biography_Ali_Hadim", 1], ["Ethnic_Bosnian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodAttacker", 1], ["StrategicSkill", 1], ["Energetic", 1], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["Eastern_Edu", 1], ["Loyal", 2], ["GoodBuilder", 1], ["PublicFaith", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "sinan_hadim_rising",
        turn = 100,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "SINAN_HADIM_RISING", title = "Sinan Hadim Rising", body = "Sinan Hadim has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Sinan Hadim", type = "named character", age = 16, x = 342, y = 270, label = "Sinan_Hadim1", portrait = "Sinan_Hadim", family = false, traits = [["Biography_Sinan_Hadim", 1], ["Ethnic_Bosnian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodAttacker", 1], ["StrategicSkill", 1], ["Loyal", 2], ["Brave", 1], ["Drink", 1], ["Eastern_Edu", 1], ["GoodBuilder", 1], ["ReligiousActivity", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Silahdar Corps", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Sinan_Hadim1 eunuch" },
        ],
    },
    {
        key = "suleyman_hadim_rising",
        turn = 132,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "SULEYMAN_HADIM_RISING", title = "Suleyman Hadim Rising", body = "Suleyman Hadim has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Suleyman Hadim", type = "named character", age = 16, x = 342, y = 270, label = "Suleyman_Hadim1", portrait = "Suleyman_Hadim", family = false, traits = [["Biography_Suleyman_Hadim", 1], ["Ethnic_Magyar", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["GoodAdministrator", 2], ["StrategicSkill", 1], ["Loyal", 2], ["Eastern_Edu", 1], ["GoodTrader", 1], ["ReligiousActivity", 1], ["GovernorInclination", 1], ["HaleAndHearty", 7], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Silahdar Corps", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Suleyman_Hadim1 eunuch" },
        ],
    },
    {
        key = "mehmed_ayas_rising",
        turn = 196,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "MEHMED_AYAS_RISING", title = "Mehmed Ayas Rising", body = "Mehmed has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Mehmed", type = "named character", age = 16, x = 342, y = 270, label = "Mehmed_Ayas1", portrait = "Mehmed_Ayas", family = false, traits = [["Biography_Mehmed_Ayas", 1], ["Ethnic_Tosk", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 1], ["StrategicSkill", 2], ["Loyal", 1], ["Eastern_Edu", 1], ["GoodTaxman", 2], ["Gregarious", 1], ["GovernorInclination", 1], ["HaleAndHearty", 3], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "yunus_pasha_rising",
        turn = 140,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "YUNUS_PASHA_RISING", title = "Yunus Pasha Rising", body = "Yunus has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Yunus", type = "named character", age = 16, x = 342, y = 270, label = "Yunus_Pasha1", portrait = "Yunus_Pasha", family = false, traits = [["Biography_Yunus_Pasha", 1], ["Ethnic_Greek", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["Bloodthirsty", 1], ["Loyal", 1], ["Eastern_Edu", 1], ["Corrupt", 2], ["Gregarious", 2], ["GovernorInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "mehmed_piri_rising",
        turn = 124,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "MEHMED_PIRI_RISING", title = "Mehmed Piri Rising", body = "Mehmed Piri has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Mehmed Piri", type = "named character", age = 16, x = 342, y = 270, label = null, portrait = "Mehmed_Piri", family = false, traits = [["Biography_Mehmed_Piri", 1], ["Ethnic_Turkoman", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 2], ["GoodAdministrator", 2], ["Loyal", 2], ["Brave", 1], ["StrategicSkill", 2], ["GoodRiskyAttacker", 1], ["Energetic", 1], ["GoodTaxman", 1], ["Eastern_Edu", 1], ["PublicFaith", 1], ["GovernorInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "selim_rising",
        turn = 144,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "SELIM_RISING", title = "Selim Rising", body = "Selim Osmanoglu has come of age and taken the field for ottoman.", choice = false, factions = null },
            { op = "army", faction = "ottoman", subFaction = null, name = "Selim Osmanoglu", type = "named character", age = 16, x = 361, y = 266, label = "Selim1", portrait = "Selim_I", family = true, father = "Bayezid Osmanoglu", traits = [["Biography_Selim_I", 1], ["Ethnic_Osman", 1], ["Royal_Blood_Ottoman", 1], ["FathersLegacy", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Authoritarian", 1], ["NaturalMilitarySkill", 3], ["Anger", 1], ["GoodRiskyAttacker", 1], ["InspiringSpeaker", 2], ["BattleDread", 2], ["Brave", 1], ["Disloyal", 2], ["StrategyDread", 1], ["Energetic", 3], ["Disciplinarian", 3], ["LogisticalSkill", 2], ["Cultured", 2], ["Gregarious", 2], ["PublicFaith", 2], ["BiologicalSon", 1], ["MilitaryInclination", 1], ["Eastern_Edu", 1], ["HaleAndHearty", 2], ["House_Ottoman_1_Osmanoglu_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Silahdar Corps", 1, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Selim1 House_Ottoman_1_Osmanoglu" },
            { op = "console", cmd = "give_ancillary", args = "Selim1 musician" },
        ],
    },
    {
        key = "barbarossa_rising",
        turn = 208,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "BARBAROSSA_RISING", title = "Barbarossa Rising", body = "Hayreddin has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Hayreddin", type = "admiral", age = 20, x = 329, y = 254, label = "barbarossa1", portrait = "Barbarossa", family = false, traits = [["Biography_Barbarossa", 1], ["Ethnic_Turkoman", 1], ["EthnoDetermined", 1], ["Sailor", 2], ["FamousPirate", 2]], units = [["heavy galley", 4, 0, 0], ["heavy galley", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "barbarossa1 kaptaniderya" },
        ],
    },
    {
        key = "suleyman_rising",
        turn = 240,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "SULEYMAN_RISING", title = "Suleyman Rising", body = "Suleyman Osmanoglu has come of age and taken the field for ottoman.", choice = false, factions = null },
            { op = "army", faction = "ottoman", subFaction = null, name = "Suleyman Osmanoglu", type = "named character", age = 16, x = 361, y = 266, label = "Suleyman1", portrait = "Suleyman_I", family = true, father = "Selim1", traits = [["Biography_Suleyman_I", 1], ["Ethnic_Osman", 1], ["Royal_Blood_Ottoman", 1], ["FathersLegacy", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["StrategicSkill", 2], ["Eastern_Edu", 2], ["GoodRiskyAttacker", 2], ["GoodAdministrator", 3], ["Energetic", 3], ["Disciplinarian", 1], ["StrategyChivalry", 2], ["LogisticalSkill", 3], ["Cultured", 2], ["Gregarious", 2], ["GoodBuilder", 2], ["GoodTaxman", 1], ["PublicFaith", 1], ["BiologicalSon", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 7], ["House_Ottoman_1_Osmanoglu_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Silahdar Corps", 1, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Suleyman1 House_Ottoman_1_Osmanoglu" },
            { op = "console", cmd = "give_ancillary", args = "Suleyman1 mimar_sinan" },
        ],
    },
    {
        key = "selim_ii_rising",
        turn = 360,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "SELIM_II_RISING", title = "Selim Ii Rising", body = "Selim Osmanoglu has come of age and taken the field for ottoman.", choice = false, factions = null },
            { op = "army", faction = "ottoman", subFaction = null, name = "Selim Osmanoglu", type = "named character", age = 16, x = 361, y = 266, label = "Selim2", portrait = "Selim_II", family = true, father = "Suleyman1", traits = [["Biography_Selim_II", 1], ["Ethnic_Osman", 1], ["Royal_Blood_Ottoman", 1], ["FathersLegacy", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 1], ["NonAuthoritarian", 1], ["NaturalMilitarySkill", 2], ["Drink", 3], ["Generous", 2], ["InspiringSpeaker", 1], ["StrategyChivalry", 2], ["Slothful", 2], ["Cultured", 2], ["Gregarious", 1], ["PublicFaith", 2], ["Loyal", 2], ["BiologicalSon", 1], ["GovernorInclination", 1], ["Eastern_Edu", 1], ["HaleAndHearty", 3], ["House_Ottoman_1_Osmanoglu_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Silahdar Corps", 1, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Selim2 House_Ottoman_1_Osmanoglu" },
            { op = "console", cmd = "give_ancillary", args = "Selim2 musician" },
        ],
    },
    {
        key = "hersekzade_rising",
        turn = 100,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "HERSEKZADE_RISING", title = "Hersekzade Rising", body = "Ahmed has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Ahmed", type = "named character", age = 16, x = 342, y = 270, label = "Hersekzade1", portrait = null, family = false, traits = [["Biography_Hersekzade", 1], ["Ethnic_Humlian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["StrategicSkill", 2], ["Eastern_Edu", 1], ["Loyal", 2], ["GoodAdministrator", 2], ["Energetic", 2], ["Disciplinarian", 1], ["LogisticalSkill", 2], ["Gregarious", 1], ["GoodBuilder", 1], ["GoodTaxman", 1], ["GovernorInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 2]], units = [["Silahdar Corps", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Hersekzade1 tutor" },
        ],
    },
    {
        key = "husrev_gazi_rising",
        turn = 185,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "HUSREV_GAZI_RISING", title = "Husrev Gazi Rising", body = "Husrev has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Husrev", type = "named character", age = 16, x = 342, y = 270, label = "Husrev_Gazi1", portrait = "Husrev_Gazi", family = false, traits = [["Biography_Husrev_Gazi", 1], ["Ethnic_Humlian", 1], ["Royal_Relation_Ottoman", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodCommander", 1], ["GoodRiskyAttacker", 2], ["Eastern_Edu", 1], ["Loyal", 2], ["GoodAdministrator", 1], ["Energetic", 2], ["GoodBuilder", 2], ["LogisticalSkill", 2], ["StrategicSkill", 1], ["Gregarious", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 7], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 2]], units = [["Silahdar Corps", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Husrev_Gazi1 ghazi_warrior" },
        ],
    },
    {
        key = "lutfi_pasha_rising",
        turn = 216,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "LUTFI_PASHA_RISING", title = "Lutfi Pasha Rising", body = "Lutfi has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Lutfi", type = "named character", age = 16, x = 342, y = 270, label = "Lutfi_Pasha1", portrait = "Lutfi_Pasha", family = false, traits = [["Biography_Lutfi_Pasha", 1], ["Ethnic_Tosk", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Anger", 2], ["GoodAdministrator", 2], ["StrategicSkill", 1], ["StrategyDread", 1], ["Eastern_Edu", 1], ["GoodTaxman", 1], ["Drink", 1], ["Gregarious", 1], ["GovernorInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "ibrahim_pasha_rising",
        turn = 244,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "IBRAHIM_PASHA_RISING", title = "Ibrahim Pasha Rising", body = "Ibrahim has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Ibrahim", type = "named character", age = 16, x = 342, y = 270, label = "Ibrahim_Pasha1", portrait = "Ibrahim_Pasha", family = false, traits = [["Biography_Ibrahim_Pasha", 1], ["Ethnic_Greek", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 3], ["GoodAdministrator", 3], ["PoliticsSkill", 2], ["NaturalDiplomatSkill", 3], ["StrategicSkill", 3], ["Eastern_Edu", 1], ["GoodTaxman", 2], ["Gregarious", 2], ["GovernorInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "malkochoglu_rising",
        turn = 245,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "MALKOCHOGLU_RISING", title = "Malkochoglu Rising", body = "Bali Malkochoglu has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Bali Malkochoglu", type = "named character", age = 16, x = 342, y = 270, label = "Bali_Malkochoglu1", portrait = "Bali_Malkochoglu", family = false, traits = [["Biography_Bali_Malkochoglu", 1], ["Ethnic_Serbian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodCavalryGeneral", 1], ["Eastern_Edu", 1], ["Loyal", 2], ["GoodAdministrator", 1], ["LogisticalSkill", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 3], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 1], ["House_Ottoman_5_Malkochoglu_t", 1]], units = [["Silahdar Corps", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bali_Malkochoglu1 House_Ottoman_5_Malkochoglu" },
        ],
    },
    {
        key = "rustem_pasha_rising",
        turn = 264,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "RUSTEM_PASHA_RISING", title = "Rustem Pasha Rising", body = "Rustem has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Rustem", type = "named character", age = 16, x = 342, y = 270, label = "Rustem_Pasha1", portrait = "Rustem_Pasha", family = false, traits = [["Biography_Rustem_Pasha", 1], ["Ethnic_Croat", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["Intelligent", 2], ["Loyal", 2], ["StrategyChivalry", 1], ["Upright", 2], ["Just", 1], ["Eastern_Edu", 1], ["GoodTaxman", 2], ["Generous", 2], ["GoodBuilder", 1], ["Drink", 1], ["Gregarious", 2], ["StrategicSkill", 2], ["GovernorInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "sokollu_pasha_rising",
        turn = 284,
        conds = ["I_NumberOfSettlements ottoman > 0"],
        ops = [
            { op = "event", name = "SOKOLLU_PASHA_RISING", title = "Sokollu Pasha Rising", body = "Mehmed has come of age and taken the field for ottoman.", choice = false, factions = ["ottoman"] },
            { op = "army", faction = "ottoman", subFaction = null, name = "Mehmed", type = "named character", age = 16, x = 342, y = 270, label = "Sokollu_Pasha1", portrait = "Sokollu_Pasha", family = false, traits = [["Biography_Sokollu_Pasha", 1], ["Ethnic_Serbian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodDiplomacy", 1], ["GoodAdministrator", 2], ["Intelligent", 2], ["GoodRiskyAttacker", 1], ["GoodBuilder", 2], ["StrategyChivalry", 2], ["Eastern_Edu", 1], ["GoodTaxman", 2], ["Generous", 1], ["PublicFaith", 2], ["StrategicSkill", 2], ["GovernorInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Silahdar Corps", 0, 0, 0]] },
        ],
    },
    {
        key = "menli_giray_rising",
        turn = 44,
        conds = ["I_SettlementOwner Qirim = tatars"],
        ops = [
            { op = "event", name = "MENLI_GIRAY_RISING", title = "Menli Giray Rising", body = "Menli Giray has come of age and taken the field for tatars.", choice = false, factions = ["tatars"] },
            { op = "army", faction = "tatars", subFaction = null, name = "Menli Giray", type = "named character", age = 16, x = 452, y = 346, label = "Menli_Giray1", portrait = "Menli_Giray", family = true, father = "Haci_Giray1", traits = [["Biography_Menli_Giray", 1], ["Ethnic_Borjigin", 1], ["Royal_Blood_Tatar", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["Energetic", 3], ["Bloodthirsty", 1], ["Eastern_Edu", 1], ["Disloyal", 2], ["LogisticalSkill", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Wantschool", 32], ["House_Tatars_2_Giray_t", 1]], units = [["Khans Guard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Menli_Giray1 House_Tatars_2_Giray" },
        ],
    },
    {
        key = "mehmed_giray_rising",
        turn = 124,
        conds = ["I_SettlementOwner Qirim = tatars"],
        ops = [
            { op = "event", name = "MEHMED_GIRAY_RISING", title = "Mehmed Giray Rising", body = "Mehmed Giray has come of age and taken the field for tatars.", choice = false, factions = ["tatars"] },
            { op = "army", faction = "tatars", subFaction = null, name = "Mehmed Giray", type = "named character", age = 16, x = 452, y = 346, label = "Mehmed_Giray1", portrait = "Mehmed_Giray", family = true, father = "Menli_Giray1", traits = [["Biography_Mehmed_Giray", 1], ["Ethnic_Borjigin", 1], ["Royal_Blood_Tatar", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["Eastern_Edu", 1], ["GoodAdministrator", 1], ["LogisticalSkill", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1], ["Wantschool", 32], ["House_Tatars_2_Giray_t", 1]], units = [["Khans Guard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mehmed_Giray1 House_Tatars_2_Giray" },
        ],
    },
    {
        key = "devlet_giray_rising",
        turn = 288,
        conds = ["I_SettlementOwner Qirim = tatars"],
        ops = [
            { op = "event", name = "DEVLET_GIRAY_RISING", title = "Devlet Giray Rising", body = "Devlet Giray has come of age and taken the field for tatars.", choice = false, factions = ["tatars"] },
            { op = "army", faction = "tatars", subFaction = null, name = "Devlet Giray", type = "named character", age = 16, x = 452, y = 346, label = "Devlet_Giray1", portrait = "Devlet_Giray", family = true, traits = [["Biography_Devlet_Giray", 1], ["Ethnic_Borjigin", 1], ["Royal_Blood_Tatar", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["GoodCavalryGeneral", 1], ["Eastern_Edu", 1], ["GoodTrader", 1], ["LogisticalSkill", 1], ["InspiringSpeaker", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32], ["House_Tatars_2_Giray_t", 1]], units = [["Khans Guard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Devlet_Giray1 House_Tatars_2_Giray" },
        ],
    },
    {
        key = "devlet_barin1",
        turn = 128,
        conds = ["I_SettlementOwner Qirim = tatars"],
        ops = [
            { op = "army", faction = "tatars", subFaction = null, name = "Devlet Barin", type = "named character", age = 16, x = 452, y = 346, label = "Devlet_Barin1", portrait = null, family = false, traits = [["Ethnic_Tatar", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodAdministrator", 2], ["PoliticsSkill", 1], ["Energetic", 1], ["EthnoDetermined", 1], ["House_Tatars_3_Kiyat_t", 1], ["GovernorInclination", 1], ["Wantschool", 32]], units = [["Khans Guard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Devlet_Barin1 House_Tatars_3_Kiyat" },
        ],
    },
    {
        key = "agish_shirin1",
        turn = 148,
        conds = ["I_SettlementOwner Qirim = tatars"],
        ops = [
            { op = "army", faction = "tatars", subFaction = null, name = "Agish Shirin", type = "named character", age = 16, x = 452, y = 346, label = "Agish_Shirin1", portrait = null, family = false, traits = [["Ethnic_Sirin", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["TacticalSkill", 1], ["Loyal", 1], ["House_Tatars_5_Shirin_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Khans Guard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Agish_Shirin1 House_Tatars_5_Shirin" },
        ],
    },
    {
        key = "azika_manghud1",
        turn = 216,
        conds = ["I_SettlementOwner Qirim = tatars"],
        ops = [
            { op = "army", faction = "tatars", subFaction = null, name = "Azika Manghud", type = "named character", age = 20, x = 452, y = 346, label = "Azika_Manghud1", portrait = null, family = false, traits = [["Ethnic_Mangud", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["GoodCommander", 1], ["LogisticalSkill", 1], ["Loyal", 2], ["House_Tatars_4_Manghud_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Khans Guard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Azika_Manghud1 House_Tatars_4_Manghud" },
        ],
    },
    {
        key = "horde_civil_war",
        turn = 68,
        conds = null,
        ops = [
            { op = "event", name = "HORDE_CIVIL_WAR", title = "Horde Civil War", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "vladislav_jagellonsky1",
        turn = 88,
        conds = ["I_NumberOfSettlements bohemia > 0", "not I_LocalFaction bohemia"],
        ops = [
            { op = "army", faction = "bohemia", subFaction = null, name = "Vladislav Jagellonsky", type = "named character", age = 16, x = 167, y = 432, label = "Vladislav_Jagellonsky1", portrait = "Vladislav_Jagellonsky", family = true, father = "Casimir_IV1", fatherFaction = "poland", traits = [["Biography_Vladislav_Jagellonsky", 1], ["Ethnic_Lithuanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["PopeName1", 2], ["Catholic_Religion", 1], ["Royal_Blood_Polish", 1], ["Royal_Relation_Austrian", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["StrategyChivalry", 2], ["Just", 2], ["GoodTaxman", 1], ["NonAuthoritarian", 2], ["BadDiplomacy", 2], ["Cultured", 2], ["NaturalMilitarySkill", 1], ["TacticalSkill", 1], ["House_Bohemia_5_Jagiellon_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32], ["Loyalty_Bonus", 2]], units = [["Bohemian Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Vladislav_Jagellonsky1 House_Bohemia_5_Jagiellon" },
        ],
    },
    {
        key = "ctibor_tovacovsky_rising",
        turn = 40,
        conds = ["I_NumberOfSettlements bohemia > 0"],
        ops = [
            { op = "event", name = "CTIBOR_TOVACOVSKY_RISING", title = "Ctibor Tovacovsky Rising", body = "Ctibor z_Cimburka has come of age and taken the field for bohemia.", choice = false, factions = ["bohemia"] },
            { op = "army", faction = "bohemia", subFaction = null, name = "Ctibor z_Cimburka", type = "named character", age = 20, x = 167, y = 432, label = null, portrait = "Ctibor_z_Cimburka", family = false, traits = [["Biography_Ctibor_z_Cimburka", 1], ["Ethnic_Moravian", 1], ["Hussite_Religion", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Loyal", 3], ["StrategyChivalry", 1], ["GoodTaxman", 1], ["GoodAdministrator", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 1], ["Drink", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["Western_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Wantschool", 16]], units = [["Bohemian Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "vilem_z_pernstejna_rising",
        turn = 48,
        conds = ["I_NumberOfSettlements bohemia > 0"],
        ops = [
            { op = "event", name = "VILEM_Z_PERNSTEJNA_RISING", title = "Vilem Z Pernstejna Rising", body = "Vilem z_Pernstejna has come of age and taken the field for bohemia.", choice = false, factions = ["bohemia"] },
            { op = "army", faction = "bohemia", subFaction = null, name = "Vilem z_Pernstejna", type = "named character", age = 22, x = 191, y = 427, label = null, portrait = "Vilem_z_Pernstejna", family = false, traits = [["Biography_Vilem_z_Pernstejna", 1], ["Ethnic_Moravian", 1], ["Hussite_Religion", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["Intelligent", 2], ["PoliticsSkill", 2], ["StrategyChivalry", 1], ["GoodTaxman", 1], ["StrategicSkill", 2], ["GoodCommander", 1], ["InspiringSpeaker", 2], ["GovernorInclination", 1], ["Western_Edu", 3], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Loyalty_Bonus", 1]], units = [["Bohemian Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "vratislav_z_pernstejna_rising",
        turn = 120,
        conds = ["I_NumberOfSettlements bohemia > 0"],
        ops = [
            { op = "event", name = "VRATISLAV_Z_PERNSTEJNA_RISING", title = "Vratislav Z Pernstejna Rising", body = "Vratislav z_Pernstejna has come of age and taken the field for bohemia.", choice = false, factions = ["bohemia"] },
            { op = "army", faction = "bohemia", subFaction = null, name = "Vratislav z_Pernstejna", type = "named character", age = 16, x = 191, y = 427, label = null, portrait = "Vratislav_z_Pernstejna", family = false, traits = [["Biography_Vratislav_z_Pernstejna", 1], ["Ethnic_Moravian", 1], ["Hussite_Religion", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["Intelligent", 1], ["PoliticsSkill", 1], ["GoodTaxman", 1], ["StrategicSkill", 1], ["GoodCommander", 1], ["InspiringSpeaker", 2], ["GovernorInclination", 1], ["Western_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 2], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Bohemian Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "albrecht_z_kolowrat_rising",
        turn = 116,
        conds = ["I_NumberOfSettlements bohemia > 0"],
        ops = [
            { op = "event", name = "ALBRECHT_Z_KOLOWRAT_RISING", title = "Albrecht Z Kolowrat Rising", body = "Albrecht z_Kolowrat has come of age and taken the field for bohemia.", choice = false, factions = ["bohemia"] },
            { op = "army", faction = "bohemia", subFaction = null, name = "Albrecht z_Kolowrat", type = "named character", age = 16, x = 191, y = 427, label = "Albrecht_z_Kolowrat1", portrait = "Albrecht_z_Kolowrat", family = false, traits = [["Biography_Albrecht_z_Kolowrat", 1], ["Ethnic_Bohemian", 1], ["Catholic_Religion", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 1], ["Intelligent", 1], ["PoliticsSkill", 2], ["Loyal", 2], ["StrategyChivalry", 1], ["GoodTaxman", 1], ["StrategicSkill", 2], ["GovernorInclination", 1], ["Western_Edu", 1], ["ReligiousActivity", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 3], ["Wantschool", 32], ["House_Bohemia_3_Kolowrat_t", 1]], units = [["Bohemian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Albrecht_z_Kolowrat1 House_Bohemia_3_Kolowrat" },
        ],
    },
    {
        key = "jaroslav_rozmital_rising",
        turn = 76,
        conds = ["I_EventCounter COMPACTA_ANNULED_accepted = 1"],
        ops = [
            { op = "event", name = "JAROSLAV_ROZMITAL_RISING", title = "Jaroslav Rozmital Rising", body = "Jaroslav z_Rozmitala has come of age and taken the field for bohemia.", choice = false, factions = ["bohemia"] },
            { op = "army", faction = "bohemia", subFaction = null, name = "Jaroslav z_Rozmitala", type = "named character", age = 20, x = 177, y = 435, label = "Jaroslav_z_Rozmitala1", portrait = null, family = false, traits = [], units = [["Bohemian Bodyguard", 3, 0, 0]] },
        ],
    },
    {
        key = "zdenek_rozmital_rising",
        turn = 104,
        conds = ["I_EventCounter COMPACTA_ANNULED_accepted = 1"],
        ops = [
            { op = "event", name = "ZDENEK_ROZMITAL_RISING", title = "Zdenek Rozmital Rising", body = "Zdenek z_Rozmitala has come of age and taken the field for bohemia.", choice = false, factions = ["bohemia"] },
            { op = "army", faction = "bohemia", subFaction = null, name = "Zdenek z_Rozmitala", type = "named character", age = 16, x = 177, y = 435, label = "Zdenek_z_Rozmitala1", portrait = "Zdenek_z_Rozmitala", family = false, traits = [["Biography_Zdenek_z_Rozmitala", 1], ["Ethnic_Bohemian", 1], ["Catholic_Religion", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["Authoritarian", 2], ["HarshRuler", 1], ["Intelligent", 2], ["ExpensiveTastes", 1], ["PoliticsSkill", 2], ["GoodTaxman", 1], ["StrategicSkill", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["ReligiousActivity", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 32], ["House_Bohemia_6_Rozmital_t", 1], ["Loyalty_Bonus", 1]], units = [["Bohemian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Zdenek_z_Rozmitala1 House_Bohemia_6_Rozmital" },
        ],
    },
    {
        key = "ostap_rising",
        turn = 90,
        conds = ["I_NumberOfSettlements kiev > 0"],
        ops = [
            { op = "event", name = "OSTAP_RISING", title = "Ostap Rising", body = "Ostafiy has come of age and taken the field for kiev.", choice = false, factions = null },
            { op = "army", faction = "kiev", subFaction = null, name = "Ostafiy", type = "named character", age = 16, x = 393, y = 444, label = "Ostap1", portrait = "Ostap", family = false, traits = [["Biography_Ostap", 1], ["Ethnic_Ruthenian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["StrategyChivalry", 2], ["Brave", 1], ["Gregarious", 2], ["InspiringSpeaker", 2], ["StrategicSkill", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 32]], units = [["Rus Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "thirteen_years_war",
        turn = 25,
        conds = ["not I_LocalFaction poland"],
        ops = [
            { op = "event", name = "THIRTEEN_YEARS_WAR", title = "Thirteen Years War", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "thirteen_years_war_player",
        turn = 25,
        conds = ["I_LocalFaction poland"],
        ops = [
            { op = "cmd", cmd = "increment_kings_purse", via = "script", args = "poland -2000" },
            { op = "event", name = "THIRTEEN_YEARS_WAR_PLAYER", title = "Thirteen Years War Player", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "siege_of_cherbourg",
        turn = 10,
        conds = null,
        ops = [
            { op = "event", name = "SIEGE_OF_CHERBOURG", title = "Siege of Cherbourg", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "john_albert_rising",
        turn = 101,
        conds = ["I_NumberOfSettlements poland > 0"],
        ops = [
            { op = "event", name = "JOHN_ALBERT_RISING", title = "John Albert Rising", body = "Jan Jagiellonczyk has come of age and taken the field for poland.", choice = false, factions = null },
            { op = "army", faction = "poland", subFaction = null, name = "Jan Jagiellonczyk", type = "named character", age = 16, x = 250, y = 436, label = "Jan_Olbracht_Jagiellon1", portrait = "Jan_Olbracht_Jagiellon", family = true, father = "Casimir_IV1", traits = [["Biography_Jan_Jagiellon", 1], ["Ethnic_Lithuanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Polish", 1], ["Royal_Relation_Austrian", 1], ["MilitaryInclination", 1], ["Western_Edu", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Energetic", 2], ["Authoritarian", 1], ["BadDiplomacy", 1], ["Aesthetic", 1], ["Berserker", 1], ["Corrupt", 1], ["PublicFaith", 1], ["House_Poland_1_Jagiellon_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 2], ["Wantschool", 32]], units = [["Bohemian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jan_Olbracht_Jagiellon1 House_Poland_1_Jagiellon" },
        ],
    },
    {
        key = "alexander_i_rising",
        turn = 109,
        conds = ["I_NumberOfSettlements poland > 0"],
        ops = [
            { op = "event", name = "ALEXANDER_I_RISING", title = "Alexander I Rising", body = "Aleksander Jagiellonczyk has come of age and taken the field for poland.", choice = false, factions = null },
            { op = "army", faction = "poland", subFaction = null, name = "Aleksander Jagiellonczyk", type = "named character", age = 16, x = 250, y = 436, label = "Aleksander_Jagiellon1", portrait = "Aleksander_Jagiellon", family = true, father = "Casimir_IV1", traits = [["Biography_Aleksander_Jagiellon", 1], ["Ethnic_Lithuanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Polish", 1], ["Royal_Relation_Austrian", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["NaturalMilitarySkill", 1], ["BadDefender", 2], ["BadDiplomacy", 2], ["NonAuthoritarian", 1], ["Trusting", 1], ["House_Poland_1_Jagiellon_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 2], ["Wantschool", 32]], units = [["Bohemian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Aleksander_Jagiellon1 House_Poland_1_Jagiellon" },
        ],
    },
    {
        key = "sigismund_i_rising",
        turn = 132,
        conds = ["I_NumberOfSettlements poland > 0"],
        ops = [
            { op = "event", name = "SIGISMUND_I_RISING", title = "Sigismund I Rising", body = "Zygmunt Jagiellonczyk has come of age and taken the field for poland.", choice = false, factions = null },
            { op = "army", faction = "poland", subFaction = null, name = "Zygmunt Jagiellonczyk", type = "named character", age = 16, x = 250, y = 436, label = "Zygmunt_Jagiellon1", portrait = "Zygmunt_Jagiellon", family = true, father = "Casimir_IV1", traits = [["Biography_Zygmunt_Jagiellon", 1], ["Ethnic_Lithuanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Polish", 1], ["Royal_Relation_Austrian", 1], ["MilitaryInclination", 1], ["Western_Edu", 1], ["NaturalMilitarySkill", 2], ["GoodAttacker", 1], ["PoliticsSkill", 2], ["Energetic", 3], ["StrategicSkill", 1], ["Authoritarian", 1], ["StrategyChivalry", 1], ["Cultured", 2], ["GoodAdministrator", 1], ["GoodTaxman", 1], ["PublicFaith", 1], ["House_Poland_1_Jagiellon_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 32]], units = [["Bohemian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Zygmunt_Jagiellon1 House_Poland_1_Jagiellon" },
        ],
    },
    {
        key = "kamieniecki_rising",
        turn = 104,
        conds = ["I_NumberOfSettlements poland > 0"],
        ops = [
            { op = "event", name = "KAMIENIECKI_RISING", title = "Kamieniecki Rising", body = "Mikolaj Kamieniecki has come of age and taken the field for poland.", choice = false, factions = ["poland"] },
            { op = "army", faction = "poland", subFaction = null, name = "Mikolaj Kamieniecki", type = "named character", age = 16, x = 268, y = 437, label = "Mikolaj_Kamieniecki1", portrait = "Mikolaj_Kamieniecki", family = false, traits = [["Biography_Mikolaj_Kamieniecki", 1], ["Ethnic_Polish", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["Loyal", 2], ["Intelligent", 2], ["TacticalSkill", 1], ["Brave", 1], ["Western_Edu", 1], ["Energetic", 2], ["PublicFaith", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Bohemian Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "jerzy_radziwill_rising",
        turn = 184,
        conds = ["I_NumberOfSettlements poland > 0", "not I_LocalFaction kiev"],
        ops = [
            { op = "event", name = "JERZY_RADZIWILL_RISING", title = "Jerzy Radziwill Rising", body = "Jerzy Radziwill has come of age and taken the field for kiev.", choice = false, factions = ["poland"] },
            { op = "army", faction = "kiev", subFaction = null, name = "Jerzy Radziwill", type = "named character", age = 16, x = 268, y = 437, label = "Jerzy_Radziwill1", portrait = "Jerzy_Radziwill", family = false, traits = [["Biography_Jerzy_Radziwill", 1], ["Ethnic_Lithuanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["GoodRiskyAttacker", 1], ["Loyal", 2], ["Intelligent", 2], ["TacticalSkill", 1], ["GoodCommander", 1], ["Brave", 1], ["Western_Edu", 1], ["Energetic", 2], ["GoodAdministrator", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Wantschool", 32]], units = [["Bohemian Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "konstanty_ostrogski_rising",
        turn = 115,
        conds = ["I_NumberOfSettlements poland > 0", "I_SettlementOwner Krzemieniec = poland", "I_SettlementOwner Bratzlav = poland", "not I_LocalFaction kiev"],
        ops = [
            { op = "event", name = "KONSTANTY_OSTROGSKI_RISING", title = "Konstanty Ostrogski Rising", body = "Konstanty has come of age and taken the field for poland.", choice = false, factions = ["poland"] },
            { op = "army", faction = "poland", subFaction = null, name = "Konstanty", type = "named character", age = 16, x = 268, y = 437, label = "Konstanty_Ostrogski1", portrait = "Konstanty_Ostrogski", family = false, traits = [["Biography_Konstanty_Ostrogski", 1], ["Ethnic_Ruthenian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["Loyal", 1], ["Intelligent", 2], ["StrategicSkill", 1], ["Brave", 1], ["BadSiegeAttacker", 1], ["Western_Edu", 1], ["Energetic", 3], ["ReligiousActivity", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Bohemian Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "konstanty_ostrogski_rising_1",
        turn = 115,
        conds = ["I_LocalFaction kiev"],
        ops = [
            { op = "event", name = "KONSTANTY_OSTROGSKI_RISING", title = "Konstanty Ostrogski Rising", body = "Konstantin Ostrozkiy has come of age and taken the field for kiev.", choice = false, factions = ["kiev"] },
            { op = "army", faction = "kiev", subFaction = null, name = "Konstantin Ostrozkiy", type = "named character", age = 16, x = 393, y = 443, label = "Konstanty_Ostrogski1", portrait = "Konstanty_Ostrogski", family = false, traits = [["Biography_Konstanty_Ostrogski", 1], ["Ethnic_Ruthenian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["Loyal", 1], ["Intelligent", 2], ["Brave", 1], ["BadSiegeAttacker", 1], ["Western_Edu", 1], ["Energetic", 3], ["ReligiousActivity", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32], ["House_Kiev_5_Ostrozkiy_t", 1]], units = [["Rus Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Konstanty_Ostrogski1 House_Kiev_5_Ostrozkiy" },
        ],
    },
    {
        key = "jerzy_radziwill_rising_1",
        turn = 184,
        conds = ["I_LocalFaction kiev"],
        ops = [
            { op = "event", name = "JERZY_RADZIWILL_RISING", title = "Jerzy Radziwill Rising", body = "Yurii has come of age and taken the field for poland.", choice = false, factions = ["poland"] },
            { op = "army", faction = "poland", subFaction = null, name = "Yurii", type = "named character", age = 16, x = 393, y = 443, label = "Jerzy_Radziwill1", portrait = "Jerzy_Radziwill", family = false, traits = [["Biography_Jerzy_Radziwill", 1], ["Ethnic_Lithuanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["GoodRiskyAttacker", 1], ["Loyal", 2], ["Intelligent", 2], ["TacticalSkill", 1], ["GoodCommander", 1], ["Brave", 1], ["Western_Edu", 1], ["Energetic", 2], ["GoodAdministrator", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Wantschool", 32]], units = [["Rus Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "firlej_rising",
        turn = 144,
        conds = ["I_NumberOfSettlements poland > 0"],
        ops = [
            { op = "event", name = "FIRLEJ_RISING", title = "Firlej Rising", body = "Mikolaj has come of age and taken the field for poland.", choice = false, factions = ["poland"] },
            { op = "army", faction = "poland", subFaction = null, name = "Mikolaj", type = "named character", age = 16, x = 268, y = 437, label = "Mikolaj_Firlej1", portrait = "Mikolaj_Firlej", family = false, traits = [["Biography_Mikolaj_Firlej", 1], ["Ethnic_Polish", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["NaturalMilitarySkill", 1], ["Drink", 1], ["BadCavalryGeneral", 1], ["Loyal", 2], ["Intelligent", 1], ["Bloodthirsty", 1], ["Western_Edu", 1], ["Energetic", 2], ["PublicFaith", 1], ["GovernorInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Wantschool", 32]], units = [["Bohemian Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "jan_tarnowski_rising",
        turn = 216,
        conds = ["I_NumberOfSettlements poland > 0"],
        ops = [
            { op = "event", name = "JAN_TARNOWSKI_RISING", title = "Jan Tarnowski Rising", body = "Jan_Amor Tarnowski has come of age and taken the field for poland.", choice = false, factions = null },
            { op = "army", faction = "poland", subFaction = null, name = "Jan_Amor Tarnowski", type = "named character", age = 16, x = 268, y = 437, label = "Jan_Tarnowski1", portrait = "Jan_Tarnowski", family = false, traits = [["Biography_Jan_Tarnowski", 1], ["Ethnic_Polish", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["GoodRiskyAttacker", 1], ["Loyal", 2], ["Intelligent", 2], ["TacticalSkill", 2], ["Brave", 1], ["GoodAdministrator", 1], ["Western_Edu", 1], ["Energetic", 3], ["BattleChivalry", 1], ["Just", 1], ["BiologicalSon", 1], ["PublicFaith", 2], ["MilitaryInclination", 1], ["House_Poland_2_Tarnowski_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 32], ["Loyalty_Bonus", 2]], units = [["Bohemian Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jan_Tarnowski1 House_Poland_2_Tarnowski" },
            { op = "console", cmd = "give_ancillary", args = "Jan_Tarnowski1 captain_ordinance_hun" },
        ],
    },
    {
        key = "mihnea_the_mean_rising",
        turn = 112,
        conds = ["I_NumberOfSettlements wallachia > 0"],
        ops = [
            { op = "event", name = "MIHNEA_THE_MEAN_RISING", title = "Mihnea the Mean Rising", body = "Mihnea has come of age and taken the field for wallachia.", choice = false, factions = ["wallachia"] },
            { op = "army", faction = "wallachia", subFaction = null, name = "Mihnea", type = "named character", age = 16, x = 324, y = 341, label = "Mihnea_The_Mean1", portrait = "Mihnea_The_Mean", family = true, father = "Vlad_III Basarab", traits = [["Biography_Mihnea_The_Mean", 1], ["Ethnic_Vlach", 1], ["Royal_Blood_Wallachian", 1], ["Draculesti", 2], ["Bloodthirsty", 1], ["Authoritarian", 2], ["GoodRiskyAttacker", 1], ["BattleDread", 2], ["HarshRuler", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["StrategicSkill", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["NightBattleCapable", 1], ["HatesOttoman", 1], ["PublicFaith", 1], ["BiologicalSon", 1], ["House_Wallachia_1_Basarab_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mihnea_The_Mean1 House_Wallachia_1_Basarab" },
        ],
    },
    {
        key = "radu_the_great_rising",
        turn = 132,
        conds = ["I_NumberOfSettlements wallachia > 0"],
        ops = [
            { op = "event", name = "RADU_THE_GREAT_RISING", title = "Radu the Great Rising", body = "Radu has come of age and taken the field for wallachia.", choice = false, factions = ["wallachia"] },
            { op = "army", faction = "wallachia", subFaction = null, name = "Radu", type = "named character", age = 16, x = 324, y = 341, label = "Radu_IV1", portrait = "Radu_IV", family = true, father = "Vlad_IV Basarab", traits = [["Biography_Radu_IV", 1], ["Ethnic_Vlach", 1], ["Royal_Blood_Wallachian", 1], ["Draculesti", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 2], ["GoodDiplomacy", 1], ["GoodDiplomat", 4], ["KindRuler", 2], ["GoodBuilder", 1], ["GoodTrader", 2], ["Cultured", 2], ["GoodAdministrator", 1], ["NaturalMilitarySkill", 1], ["ReligiousActivity", 2], ["StrategyChivalry", 2], ["PublicFaith", 1], ["Just", 1], ["GovernorInclination", 1], ["HaleAndHearty", 4], ["NightBattleCapable", 1], ["FearsOttoman", 1], ["BiologicalSon", 1], ["House_Wallachia_1_Basarab_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 2]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Radu_IV1 House_Wallachia_1_Basarab" },
        ],
    },
    {
        key = "mircea_iii_rising",
        turn = 200,
        conds = ["I_NumberOfSettlements wallachia > 0"],
        ops = [
            { op = "event", name = "MIRCEA_III_RISING", title = "Mircea Iii Rising", body = "Mircea has come of age and taken the field for wallachia.", choice = false, factions = ["wallachia"] },
            { op = "army", faction = "wallachia", subFaction = null, name = "Mircea", type = "named character", age = 16, x = 324, y = 341, label = "Mircea_III1", portrait = null, family = true, father = "Vlad_III Basarab", traits = [["Biography_Mircea_III", 1], ["Ethnic_Vlach", 1], ["Royal_Blood_Wallachian", 1], ["Draculesti", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Brave", 1], ["Bloodthirsty", 1], ["BattleDread", 1], ["NaturalMilitarySkill", 1], ["ReligiousActivity", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["NightBattleCapable", 1], ["HatesOttoman", 1], ["BiologicalSon", 1], ["House_Wallachia_1_Basarab_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mircea_III1 House_Wallachia_1_Basarab" },
        ],
    },
    {
        key = "radu_of_afumati_rising",
        turn = 208,
        conds = ["I_NumberOfSettlements wallachia > 0"],
        ops = [
            { op = "event", name = "RADU_OF_AFUMATI_RISING", title = "Radu of Afumati Rising", body = "Radu has come of age and taken the field for wallachia.", choice = false, factions = ["wallachia"] },
            { op = "army", faction = "wallachia", subFaction = null, name = "Radu", type = "named character", age = 16, x = 324, y = 341, label = "Radu_of_Afumati1", portrait = "Radu_of_Afumati", family = true, father = "Radu_IV1", traits = [["Biography_Radu_of_Afumati", 1], ["Ethnic_Vlach", 1], ["Royal_Blood_Wallachian", 1], ["Draculesti", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Brave", 2], ["GoodRiskyAttacker", 1], ["LogisticalSkill", 1], ["ReligiousActivity", 1], ["MilitaryInclination", 1], ["Drink", 1], ["HaleAndHearty", 5], ["NightBattleCapable", 1], ["HatesOttoman", 1], ["BiologicalSon", 1], ["House_Wallachia_1_Basarab_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Radu_of_Afumati1 House_Wallachia_1_Basarab" },
        ],
    },
    {
        key = "vintila_florescu_rising",
        turn = 24,
        conds = ["I_NumberOfSettlements wallachia > 0"],
        ops = [
            { op = "event", name = "VINTILA_FLORESCU_RISING", title = "Vintila Florescu Rising", body = "Vintila Florescu has come of age and taken the field for wallachia.", choice = false, factions = ["wallachia"] },
            { op = "army", faction = "wallachia", subFaction = null, name = "Vintila Florescu", type = "named character", age = 16, x = 283, y = 333, label = "Vintila_Florescu1", portrait = null, family = false, traits = [["Biography_Vintila_Florescu", 1], ["Ethnic_Oltenian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["FearsOttoman", 2], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["TacticalSkill", 1], ["GoodAdministrator", 2], ["GoodAmbusher", 1], ["Xenophilia", 1], ["BattleDread", 1], ["GoodTaxman", 1], ["BiologicalSon", 1], ["House_Wallachia_3_Florescu_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Vintila_Florescu1 House_Wallachia_3_Florescu" },
        ],
    },
    {
        key = "barbu_craiovescu_rising",
        turn = 60,
        conds = ["I_NumberOfSettlements wallachia > 0"],
        ops = [
            { op = "event", name = "BARBU_CRAIOVESCU_RISING", title = "Barbu Craiovescu Rising", body = "Barbu Craiovescu has come of age and taken the field for wallachia.", choice = false, factions = ["wallachia"] },
            { op = "army", faction = "wallachia", subFaction = null, name = "Barbu Craiovescu", type = "named character", age = 16, x = 298, y = 327, label = "Barbu_Craiovescu1", portrait = null, family = false, traits = [["Biography_Barbu_Craiovescu", 1], ["Ethnic_Oltenian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["PublicFaith", 2], ["TacticalSkill", 1], ["GoodAdministrator", 2], ["GoodAmbusher", 1], ["Xenophilia", 1], ["BattleDread", 1], ["GoodTaxman", 1], ["BiologicalSon", 1], ["House_Wallachia_2_Craiovescu_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Barbu_Craiovescu1 House_Wallachia_2_Craiovescu" },
        ],
    },
    {
        key = "neagoe_basarab_rising",
        turn = 100,
        conds = ["I_NumberOfSettlements wallachia > 0"],
        ops = [
            { op = "event", name = "NEAGOE_BASARAB_RISING", title = "Neagoe Basarab Rising", body = "Neagoe Craiovescu has come of age and taken the field for wallachia.", choice = false, factions = ["wallachia"] },
            { op = "army", faction = "wallachia", subFaction = null, name = "Neagoe Craiovescu", type = "named character", age = 16, x = 298, y = 327, label = "Neagoe_Craiovescu2", portrait = "Neagoe_Craiovescu", family = false, traits = [["Biography_Neagoe_Basarab", 1], ["BasarabDisplay", 1], ["Ethnic_Oltenian", 1], ["Royal_Relation_Wallachian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["GoodAdministrator", 2], ["PoliticsSkill", 2], ["PublicFaith", 2], ["StrategyChivalry", 2], ["StrategicSkill", 2], ["GoodTaxman", 1], ["Cultured", 1], ["BiologicalSon", 1], ["House_Wallachia_2_Craiovescu_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Neagoe_Craiovescu2 House_Wallachia_2_Craiovescu" },
        ],
    },
    {
        key = "radu_the_handsome1",
        turn = 56,
        conds = ["not I_LocalFaction wallachia", "I_SettlementOwner Targoviste = wallachia"],
        ops = [
            { op = "army", faction = "slave", subFaction = "wallachia", name = "Radu", type = "named character", age = 25, x = 325, y = 339, label = "Radu_the_Handsome1", portrait = "Radu_the_Handsome", family = false, traits = [["Ethnic_Vlach", 1], ["Tatar_Rebel", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Wallachian", 1], ["Draculesti", 2], ["Handsome", 4], ["Arse", 3], ["KindRuler", 2], ["NaturalMilitarySkill", 3], ["GoodCommander", 3], ["StrategyChivalry", 2], ["Rabblerouser", 4], ["Energetic", 2], ["Brave", 2], ["PoliticsSkill", 2], ["FearsOttoman", 3], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Garda Domneasca", 3, 0, 0], ["Boieri", 1, 0, 0], ["Boieri", 1, 0, 0], ["Boieri Mici Lancers", 1, 0, 0], ["Sipahi Horse Archers", 1, 0, 0], ["Sipahi Horse Archers", 1, 0, 0], ["Mosneni Warband", 1, 0, 0], ["Mosneni Warband", 1, 0, 0], ["Mosneni Warband", 1, 0, 0], ["Mosneni Archers", 1, 0, 0], ["Mosneni Archers", 1, 0, 0], ["Mosneni Archers", 1, 0, 0], ["Janissary Archers", 1, 0, 0], ["Janissary Archers", 1, 0, 0], ["Janissary Heavy Infantry", 1, 0, 0], ["Janissary Heavy Infantry", 1, 0, 0], ["Voynuk Auxiliaries", 1, 0, 0], ["Voynuk Auxiliaries", 1, 0, 0], ["Voynuk Auxiliaries", 1, 0, 0], ["Voynuk Auxiliaries", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Radu_the_Handsome1 House_Wallachia_1_Basarab" },
        ],
    },
    {
        key = "bogdan_iii_rising",
        turn = 180,
        conds = ["I_NumberOfSettlements moldova > 0"],
        ops = [
            { op = "event", name = "BOGDAN_III_RISING", title = "Bogdan Iii Rising", body = "Bogdan Musat has come of age and taken the field for moldova.", choice = false, factions = ["moldova"] },
            { op = "army", faction = "moldova", subFaction = null, name = "Bogdan Musat", type = "named character", age = 16, x = 331, y = 391, label = "Bogdan_III1", portrait = "Bogdan_III", family = true, father = "Stefan_III Musat", traits = [["Biography_Bogdan_III", 1], ["Ethnic_Moldovan", 1], ["Royal_Blood_Moldovan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["TacticalSkill", 1], ["StrategicSkill", 1], ["StrategyChivalry", 2], ["HatesTatars", 1], ["HaleAndHearty", 2], ["GoodAmbusher", 1], ["BiologicalSon", 1], ["PublicFaith", 1], ["MilitaryInclination", 1], ["House_Moldova_1_Bogdan-Musat_t", 1], ["EthnoDetermined", 1]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bogdan_III1 House_Moldova_1_Bogdan-Musat" },
        ],
    },
    {
        key = "petru_rares_rising",
        turn = 184,
        conds = ["I_NumberOfSettlements moldova > 0"],
        ops = [
            { op = "event", name = "PETRU_RARES_RISING", title = "Petru Rares Rising", body = "Petru Musat has come of age and taken the field for moldova.", choice = false, factions = ["moldova"] },
            { op = "army", faction = "moldova", subFaction = null, name = "Petru Musat", type = "named character", age = 16, x = 331, y = 391, label = "Petru_Rares1", portrait = "Petru_Rares", family = true, father = "Stefan_III Musat", traits = [["Biography_Petru_Rares", 1], ["Ethnic_Moldovan", 1], ["Royal_Blood_Moldovan", 1], ["BastardSon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Energetic", 3], ["Brave", 1], ["TacticalSkill", 1], ["StrategicSkill", 1], ["BattleDread", 2], ["ReligiousActivity", 1], ["HaleAndHearty", 4], ["GoodAmbusher", 1], ["PublicFaith", 2], ["MilitaryInclination", 1], ["House_Moldova_1_Bogdan-Musat_t", 1], ["EthnoDetermined", 1]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petru_Rares1 House_Moldova_1_Bogdan-Musat" },
        ],
    },
    {
        key = "luca_arbore_rising",
        turn = 88,
        conds = ["I_NumberOfSettlements moldova > 0"],
        ops = [
            { op = "event", name = "LUCA_ARBORE_RISING", title = "Luca Arbore Rising", body = "Luca Arbore has come of age and taken the field for moldova.", choice = false, factions = ["moldova"] },
            { op = "army", faction = "moldova", subFaction = null, name = "Luca Arbore", type = "named character", age = 16, x = 331, y = 391, label = "Luca_Arbore1", portrait = "Luca_Arbore", family = false, traits = [["Biography_Luca_Arbore", 1], ["Ethnic_Moldovan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyDefender", 2], ["Brave", 1], ["Loyal", 3], ["PoliticsSkill", 2], ["StrategicSkill", 1], ["GoodAdministrator", 2], ["Upright", 1], ["MilitaryInclination", 1], ["Cultured", 1], ["ReligiousActivity", 2], ["House_Moldova_3_Arbore_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Garda Domneasca", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Luca_Arbore1 House_Moldova_3_Arbore" },
        ],
    },
    {
        key = "david_hajdau_rising",
        turn = 208,
        conds = ["I_NumberOfSettlements moldova > 0"],
        ops = [
            { op = "event", name = "DAVID_HAJDAU_RISING", title = "David Hajdau Rising", body = "David Hajdau has come of age and taken the field for moldova.", choice = false, factions = ["moldova"] },
            { op = "army", faction = "moldova", subFaction = null, name = "David Hajdau", type = "named character", age = 16, x = 331, y = 391, label = "David_Hajdau1", portrait = null, family = false, traits = [["LoyaltyStarter", 1], ["Ethnic_Bessarabian", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["NaturalMilitarySkill", 1], ["Handsome", 1], ["Generous", 1], ["Gregarious", 1], ["GoodFarmer", 1], ["House_Moldova_4_Hajdau_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Garda Domneasca", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "David_Hajdau1 House_Moldova_4_Hajdau" },
        ],
    },
    {
        key = "purice_movila_rising",
        turn = 138,
        conds = ["I_NumberOfSettlements moldova > 0"],
        ops = [
            { op = "event", name = "PURICE_MOVILA_RISING", title = "Purice Movila Rising", body = "Purice Movila has come of age and taken the field for moldova.", choice = false, factions = ["moldova"] },
            { op = "army", faction = "moldova", subFaction = null, name = "Purice Movila", type = "named character", age = 16, x = 331, y = 391, label = null, portrait = null, family = false, traits = [["Ethnic_Moldovan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 1], ["Loyal", 2], ["Brave", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["Upright", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Garda Domneasca", 0, 0, 0]] },
        ],
    },
    {
        key = "ioan_balsa_rising",
        turn = 68,
        conds = ["I_NumberOfSettlements moldova > 0"],
        ops = [
            { op = "event", name = "IOAN_BALSA_RISING", title = "Ioan Balsa Rising", body = "Ioan Balsa has come of age and taken the field for moldova.", choice = false, factions = ["moldova"] },
            { op = "army", faction = "moldova", subFaction = null, name = "Ioan Balsa", type = "named character", age = 30, x = 331, y = 391, label = null, portrait = null, family = false, traits = [["Ethnic_Duclian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Loyal", 1], ["GoodAdministrator", 1], ["Greek_Edu", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 1], ["GoodTrader", 1], ["Upright", 1], ["HatesOttoman", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4]], units = [["Garda Domneasca", 1, 0, 0]] },
        ],
    },
    {
        key = "avram_huiban_rising",
        turn = 89,
        conds = ["I_NumberOfSettlements moldova > 0"],
        ops = [
            { op = "event", name = "AVRAM_HUIBAN_RISING", title = "Avram Huiban Rising", body = "Avram Huiban has come of age and taken the field for moldova.", choice = false, factions = ["moldova"] },
            { op = "army", faction = "moldova", subFaction = null, name = "Avram Huiban", type = "named character", age = 20, x = 331, y = 391, label = null, portrait = "Avram_Huiban", family = false, traits = [["Ethnic_Transilvanian_Vlach", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Brave", 3], ["Loyal", 2], ["NaturalMilitarySkill", 2], ["Military_Edu", 2], ["Berserker", 1], ["StrategicSkill", 1], ["TacticalSkill", 2], ["GoodCommander", 1], ["GoodTrader", 1], ["Upright", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 10]], units = [["Garda Domneasca", 1, 0, 1]] },
        ],
    },
    {
        key = "ioan_tautu",
        turn = 128,
        conds = ["I_NumberOfSettlements moldova > 0"],
        ops = [
            { op = "army", faction = "moldova", subFaction = null, name = "Ioan Tautu", type = "named character", age = 20, x = 331, y = 391, label = null, portrait = "Ioan_Tautu", family = false, traits = [["Ethnic_Moldovan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["GoodDiplomacy", 2], ["Loyal", 2], ["StrategicSkill", 2], ["GoodTaxman", 2], ["Upright", 1], ["ReligiousActivity", 2], ["GovernorInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Garda Domneasca", 1, 0, 0]] },
        ],
    },
    {
        key = "marin_goze1",
        turn = 32,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Marin Goze", type = "named character", age = 20, x = 209, y = 298, label = "Marin_Goze1", portrait = null, family = false, traits = [["Ethnic_Rascian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["PoliticsSkill", 1], ["Magnanimus_Ruler", 1], ["Loyalty_Bonus", 2], ["GoodRiskyDefender", 1], ["NaturalMilitarySkill", 2], ["GoodBuilder", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["House_Ragusa_2_Gozze_t", 1], ["Wantschool", 12]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Marin_Goze1 House_Ragusa_2_Gozze" },
        ],
    },
    {
        key = "vladislav_goze1",
        turn = 54,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Vladislav Goze", type = "named character", age = 20, x = 209, y = 298, label = "Vladislav_Goze1", portrait = null, family = false, traits = [["Ethnic_Rascian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 2], ["GoodAdministrator", 2], ["GoodTrader", 2], ["PoliticsSkill", 1], ["StrategicSkill", 1], ["GoodDefender", 1], ["StrategyChivalry", 2], ["Gregarious", 2], ["Loyalty_Bonus", 1], ["GovernorInclination", 1], ["NaturalMilitarySkill", 2], ["Western_Edu", 1], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 12], ["House_Ragusa_2_Gozze_t", 1]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Vladislav_Goze1 House_Ragusa_2_Gozze" },
        ],
    },
    {
        key = "nikola_menze1",
        turn = 48,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Nikola Menze", type = "named character", age = 20, x = 209, y = 298, label = "Nikola_Menze1", portrait = null, family = false, traits = [["Ethnic_Ragusan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["MilitaryInclination", 1], ["Western_Edu", 2], ["GoodCommander", 2], ["PoliticsSkill", 1], ["GoodAdministrator", 1], ["GoodTaxman", 1], ["StrategyDread", 1], ["EthnoDetermined", 1], ["House_Ragusa_3_Menze_t", 1], ["Loyalty_Bonus", 2]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Nikola_Menze1 House_Ragusa_3_Menze" },
        ],
    },
    {
        key = "orsat_bona1",
        turn = 80,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Orsat Bona", type = "named character", age = 20, x = 209, y = 298, label = "Orsat_Bona1", portrait = null, family = false, traits = [["Ethnic_Ragusan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 2], ["GoodAdministrator", 2], ["GoodTrader", 2], ["PoliticsSkill", 1], ["StrategicSkill", 1], ["GoodDefender", 1], ["StrategyChivalry", 2], ["Gregarious", 2], ["Loyalty_Bonus", 1], ["GovernorInclination", 1], ["NaturalMilitarySkill", 2], ["Western_Edu", 1], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 12], ["House_Ragusa_1_Bona_t", 1]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Orsat_Bona1 House_Ragusa_1_Bona" },
        ],
    },
    {
        key = "dragoe_goze1",
        turn = 60,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Dragoe Goze", type = "named character", age = 20, x = 209, y = 298, label = "Dragoe_Goze1", portrait = null, family = false, traits = [["Ethnic_Rascian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["PoliticsSkill", 1], ["GoodAdministrator", 2], ["GoodTaxman", 1], ["StrategicSkill", 2], ["Corrupt", 1], ["Gregarious", 2], ["Loyalty_Bonus", 1], ["Drink", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["EthnoDetermined", 1], ["Wantschool", 10], ["HaleAndHearty", 6], ["House_Ragusa_2_Gozze_t", 1]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Dragoe_Goze1 House_Ragusa_2_Gozze" },
        ],
    },
    {
        key = "ivan_goze1",
        turn = 100,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Ivan Goze", type = "named character", age = 20, x = 209, y = 298, label = "Ivan_Goze1", portrait = null, family = false, traits = [["Ethnic_Rascian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["PoliticsSkill", 1], ["GoodAdministrator", 2], ["GoodTaxman", 1], ["StrategicSkill", 1], ["Corrupt", 1], ["Gregarious", 2], ["Loyalty_Bonus", 1], ["Drink", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["EthnoDetermined", 1], ["Wantschool", 10], ["HaleAndHearty", 6], ["House_Ragusa_2_Gozze_t", 1]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ivan_Goze1 House_Ragusa_2_Gozze" },
        ],
    },
    {
        key = "brno_bona1",
        turn = 90,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Brno Bona", type = "named character", age = 20, x = 209, y = 298, label = "Brno_Bona1", portrait = null, family = false, traits = [["Ethnic_Ragusan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 2], ["GoodAdministrator", 1], ["GoodTaxman", 2], ["PoliticsSkill", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["StrategyChivalry", 1], ["InspiringSpeaker", 1], ["Loyalty_Bonus", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 12], ["House_Ragusa_1_Bona_t", 1]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Brno_Bona1 House_Ragusa_1_Bona" },
        ],
    },
    {
        key = "luca_bona1",
        turn = 120,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Luca Bona", type = "named character", age = 20, x = 209, y = 298, label = "Luca_Bona1", portrait = null, family = false, traits = [["Ethnic_Ragusan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 2], ["GoodTaxman", 1], ["PoliticsSkill", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["StrategyChivalry", 1], ["InspiringSpeaker", 1], ["Loyalty_Bonus", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 12], ["House_Ragusa_1_Bona_t", 1]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Luca_Bona1 House_Ragusa_1_Bona" },
        ],
    },
    {
        key = "jako_bona1",
        turn = 164,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Jako Bona", type = "named character", age = 20, x = 209, y = 298, label = "Jako_Bona1", portrait = null, family = false, traits = [["Biography_Jako_Bona", 1], ["Ethnic_Ragusan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 2], ["GoodTrader", 2], ["Cultured", 2], ["PoliticsSkill", 1], ["NaturalMilitarySkill", 2], ["StrategyChivalry", 2], ["Loyal", 2], ["InspiringSpeaker", 1], ["Loyalty_Bonus", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 12], ["House_Ragusa_1_Bona_t", 1]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jako_Bona1 House_Ragusa_1_Bona" },
        ],
    },
    {
        key = "sigismondo_menze1",
        turn = 116,
        conds = ["I_NumberOfSettlements ragusa > 0"],
        ops = [
            { op = "army", faction = "ragusa", subFaction = null, name = "Sigismondo Menze", type = "named character", age = 20, x = 209, y = 298, label = "Sigismondo_Menze1", portrait = null, family = false, traits = [["Biography_Sigismondo_Menze", 1], ["Ethnic_Ragusan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["PoliticsSkill", 1], ["GoodAdministrator", 2], ["GoodTaxman", 1], ["StrategicSkill", 1], ["Corrupt", 1], ["Gregarious", 2], ["Loyalty_Bonus", 1], ["Drink", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["EthnoDetermined", 1], ["Wantschool", 10], ["HaleAndHearty", 6], ["House_Ragusa_3_Menze_t", 1]], units = [["Ragusan Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Menze1 House_Ragusa_3_Menze" },
        ],
    },
    {
        key = "leonardo_loredan_rising",
        turn = 8,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "LEONARDO_LOREDAN_RISING", title = "Leonardo Loredan Rising", body = "Leonardo Loredan has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Leonardo Loredan", type = "named character", age = 16, x = 131, y = 349, label = null, portrait = "Leonardo_Loredan", family = false, traits = [["Biography_Leonardo_Loredan", 1], ["Ethnic_Mainland_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 2], ["GoodAdministrator", 2], ["GoodTrader", 2], ["PoliticsSkill", 1], ["StrategicSkill", 2], ["GoodDefender", 1], ["StrategyChivalry", 2], ["Gregarious", 2], ["Loyalty_Bonus", 1], ["GovernorInclination", 1], ["NaturalMilitarySkill", 2], ["Western_Edu", 1], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 7]], units = [["Excusati Guard", 1, 0, 0]] },
        ],
    },
    {
        key = "antonio_grimani_rising",
        turn = 24,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "ANTONIO_GRIMANI_RISING", title = "Antonio Grimani Rising", body = "Antonio Grimani has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Antonio Grimani", type = "named character", age = 20, x = 131, y = 349, label = null, portrait = "Antonio_Grimani", family = false, traits = [["Biography_Antonio_Grimani", 1], ["Ethnic_Mainland_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["PoliticsSkill", 1], ["GoodAdministrator", 2], ["GoodTaxman", 1], ["StrategicSkill", 2], ["Corrupt", 1], ["Gregarious", 2], ["Loyalty_Bonus", 1], ["Drink", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["EthnoDetermined", 1], ["Wantschool", 20], ["HaleAndHearty", 7]], units = [["Excusati Guard", 1, 0, 0]] },
        ],
    },
    {
        key = "andrea_gritti_rising",
        turn = 108,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "ANDREA_GRITTI_RISING", title = "Andrea Gritti Rising", body = "Andrea Gritti has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Andrea Gritti", type = "named character", age = 20, x = 131, y = 349, label = null, portrait = "Andrea_Gritti", family = false, traits = [["Biography_Andrea_Gritti", 1], ["Ethnic_Mainland_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["PoliticsSkill", 1], ["Disciplinarian", 2], ["LogisticalSkill", 2], ["GoodAdministrator", 1], ["GoodTrader", 1], ["StrategicSkill", 2], ["BattleDread", 2], ["Gregarious", 2], ["Loyalty_Bonus", 2], ["MilitaryInclination", 1], ["Western_Edu", 1], ["EthnoDetermined", 1], ["Wantschool", 20], ["HaleAndHearty", 7]], units = [["Excusati Guard", 1, 0, 0]] },
        ],
    },
    {
        key = "francesco_mocenigo_rising",
        turn = 104,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "FRANCESCO_MOCENIGO_RISING", title = "Francesco Mocenigo Rising", body = "Francesco Mocenigo has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Francesco Mocenigo", type = "named character", age = 16, x = 131, y = 349, label = "Francesco_Mocenigo1", portrait = null, family = false, traits = [["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_2_Mocenigo_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Excusati Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Francesco_Mocenigo1 House_Venice_2_Mocenigo" },
        ],
    },
    {
        key = "andrea_mocenigo2_rising",
        turn = 156,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "ANDREA_MOCENIGO2_RISING", title = "Andrea Mocenigo2 Rising", body = "Andrea Mocenigo has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Andrea Mocenigo", type = "named character", age = 16, x = 131, y = 349, label = "Andrea_Mocenigo2", portrait = null, family = false, traits = [["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_2_Mocenigo_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Excusati Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Andrea_Mocenigo2 House_Venice_2_Mocenigo" },
        ],
    },
    {
        key = "alvise_mocenigo_rising",
        turn = 292,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "ALVISE_MOCENIGO_RISING", title = "Alvise Mocenigo Rising", body = "Alvise Mocenigo has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Alvise Mocenigo", type = "named character", age = 16, x = 131, y = 349, label = "Alvise_Mocenigo1", portrait = null, family = false, traits = [["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_2_Mocenigo_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Excusati Guard", 1, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Alvise_Mocenigo1 House_Venice_2_Mocenigo" },
        ],
    },
    {
        key = "antonio_dandolo2_rising",
        turn = 20,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "ANTONIO_DANDOLO2_RISING", title = "Antonio Dandolo2 Rising", body = "Antonio Dandolo has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Antonio Dandolo", type = "named character", age = 16, x = 131, y = 349, label = "Antonio_Dandolo2", portrait = null, family = false, traits = [["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_1_Dandolo_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Excusati Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Antonio_Dandolo2 House_Venice_1_Dandolo" },
        ],
    },
    {
        key = "marco_dandolo_rising",
        turn = 96,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "MARCO_DANDOLO_RISING", title = "Marco Dandolo Rising", body = "Marco Dandolo has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Marco Dandolo", type = "named character", age = 16, x = 131, y = 349, label = "Marco_Dandolo1", portrait = null, family = false, traits = [["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_1_Dandolo_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Excusati Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Marco_Dandolo1 House_Venice_1_Dandolo" },
        ],
    },
    {
        key = "zuan_venier_rising",
        turn = 64,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "ZUAN_VENIER_RISING", title = "Zuan Venier Rising", body = "Zuane Venier has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Zuane Venier", type = "named character", age = 16, x = 131, y = 349, label = "Zuan_Venier1", portrait = null, family = false, traits = [["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_4_Venier_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Excusati Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Zuan_Venier1 House_Venice_4_Venier" },
        ],
    },
    {
        key = "giovanni_venier_rising",
        turn = 88,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "GIOVANNI_VENIER_RISING", title = "Giovanni Venier Rising", body = "Giovanni Venier has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Giovanni Venier", type = "named character", age = 16, x = 131, y = 349, label = "Giovanni_Venier1", portrait = null, family = false, traits = [["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_4_Venier_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Excusati Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Venier1 House_Venice_4_Venier" },
        ],
    },
    {
        key = "francesco_venier_rising2",
        turn = 220,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "FRANCESCO_VENIER_RISING2", title = "Francesco Venier Rising2", body = "Francesco Venier has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Francesco Venier", type = "named character", age = 16, x = 131, y = 349, label = "Francesco_Venier2", portrait = "Francesco_Venier", family = false, traits = [["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["NaturalMilitarySkill", 2], ["GoodAdministrator", 1], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_4_Venier_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Excusati Guard", 1, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Francesco_Venier2 House_Venice_4_Venier" },
        ],
    },
    {
        key = "sebastiano_venier_rising",
        turn = 248,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "SEBASTIANO_VENIER_RISING", title = "Sebastiano Venier Rising", body = "Sebastiano Venier has come of age and taken the field for venice.", choice = false, factions = null },
            { op = "army", faction = "venice", subFaction = null, name = "Sebastiano Venier", type = "named character", age = 16, x = 131, y = 349, label = "Sebastiano_Venier1", portrait = "Sebastiano_Venier", family = false, traits = [["Biography_Sebastiano_Venier", 1], ["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["NaturalMilitarySkill", 2], ["GoodAdministrator", 2], ["Intelligent", 2], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_4_Venier_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Excusati Guard", 1, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Sebastiano_Venier1 House_Venice_4_Venier" },
        ],
    },
    {
        key = "domenico_morosini2_rising",
        turn = 296,
        conds = ["I_SettlementOwner Venezia = venice"],
        ops = [
            { op = "event", name = "DOMENICO_MOROSINI2_RISING", title = "Domenico Morosini2 Rising", body = "Domenico Morosini has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Domenico Morosini", type = "named character", age = 16, x = 131, y = 349, label = "Domenico_Morosini2", portrait = null, family = false, traits = [["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["Loyalty_Bonus", 1], ["House_Venice_3_Morosini_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Excusati Guard", 1, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Domenico_Morosini2 House_Venice_3_Morosini" },
        ],
    },
    {
        key = "bartholomeo_minio_rising",
        turn = 16,
        conds = ["I_SettlementOwner Corfu = venice"],
        ops = [
            { op = "event", name = "BARTHOLOMEO_MINIO_RISING", title = "Bartholomeo Minio Rising", body = "Bartolomeo Minio has come of age and taken the field for venice.", choice = false, factions = ["venice"] },
            { op = "army", faction = "venice", subFaction = null, name = "Bartolomeo Minio", type = "named character", age = 24, x = 235, y = 235, label = null, portrait = "Bartolomeo_Minio", family = false, traits = [["Biography_Bartolomeo_Minio", 1], ["Ethnic_Venetian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 2], ["GoodAdministrator", 2], ["GoodTrader", 1], ["PoliticsSkill", 1], ["StrategicSkill", 2], ["GoodDefender", 1], ["Gregarious", 2], ["Loyalty_Bonus", 1], ["GovernorInclination", 1], ["NaturalMilitarySkill", 1], ["Western_Edu", 1], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 7]], units = [["Excusati Guard", 1, 0, 0]] },
        ],
    },
    {
        key = "antoniotto_adorno2_rising",
        turn = 180,
        conds = ["I_NumberOfSettlements genoa > 0"],
        ops = [
            { op = "event", name = "ANTONIOTTO_ADORNO2_RISING", title = "Antoniotto Adorno2 Rising", body = "Antoniotto Adorno has come of age and taken the field for genoa.", choice = false, factions = ["genoa"] },
            { op = "army", faction = "genoa", subFaction = null, name = "Antoniotto Adorno", type = "named character", age = 16, x = 83, y = 332, label = "Antoniotto_Adorno2", portrait = "Antoniotto_Adorno", family = false, traits = [["Biography_Antoniotto_Adorno", 1], ["Ethnic_Genoese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["ghibellin", 2], ["Loyalty_Bonus", 1], ["House_Genoa_2_Adorno_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Genoese Ducal Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Antoniotto_Adorno2 House_Genoa_2_Adorno" },
        ],
    },
    {
        key = "andrea_doria_rising",
        turn = 128,
        conds = ["I_NumberOfSettlements genoa > 0"],
        ops = [
            { op = "event", name = "ANDREA_DORIA_RISING", title = "Andrea Doria Rising", body = "Andrea Doria has come of age and taken the field for genoa.", choice = false, factions = null },
            { op = "army", faction = "genoa", subFaction = null, name = "Andrea Doria", type = "named character", age = 16, x = 83, y = 332, label = "Andrea_Doria1", portrait = "Andrea_Doria", family = false, traits = [["Biography_Andrea_Doria", 1], ["Ethnic_Genoese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Western_Edu", 1], ["Loyal", 2], ["GoodAdministrator", 2], ["NaturalMilitarySkill", 3], ["Brave", 2], ["StrategyChivalry", 2], ["GoodSiegeDefender", 2], ["Energetic", 3], ["GoodBuilder", 2], ["PoliticsSkill", 2], ["Loyalty_Bonus", 1], ["House_Genoa_3_Doria_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 32]], units = [["Genoese Ducal Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Andrea_Doria1 House_Genoa_3_Doria" },
        ],
    },
    {
        key = "battista_compofregoso_rising",
        turn = 64,
        conds = ["I_NumberOfSettlements genoa > 0"],
        ops = [
            { op = "event", name = "BATTISTA_COMPOFREGOSO_RISING", title = "Battista Compofregoso Rising", body = "Battista Campofregoso has come of age and taken the field for genoa.", choice = false, factions = ["genoa"] },
            { op = "army", faction = "genoa", subFaction = null, name = "Battista Campofregoso", type = "named character", age = 16, x = 83, y = 332, label = "Battista_Campofregoso1", portrait = "Battista_Campofregoso", family = false, traits = [["Biography_Battista_Campofregoso", 1], ["Ethnic_Genoese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["guelpf", 2], ["GoodAdministrator", 1], ["StrategicSkill", 2], ["PoliticsSkill", 1], ["Corrupt", 1], ["Loyalty_Bonus", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["House_Genoa_1_Fregoso_t", 1], ["Wantschool", 32]], units = [["Genoese Ducal Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Battista_Campofregoso1 House_Genoa_1_Fregoso" },
        ],
    },
    {
        key = "agostino_compofregoso_rising",
        turn = 32,
        conds = ["I_NumberOfSettlements genoa > 0"],
        ops = [
            { op = "event", name = "AGOSTINO_COMPOFREGOSO_RISING", title = "Agostino Compofregoso Rising", body = "Agostino Campofregoso has come of age and taken the field for genoa.", choice = false, factions = ["genoa"] },
            { op = "army", faction = "genoa", subFaction = null, name = "Agostino Campofregoso", type = "named character", age = 16, x = 83, y = 332, label = "Agostino_Campofregoso1", portrait = null, family = false, traits = [["Biography_Agostino_Campofregoso", 1], ["Ethnic_Genoese", 1], ["guelpf", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["LogisticalSkill", 1], ["MilitaryInclination", 1], ["Loyalty_Bonus", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["House_Genoa_1_Fregoso_t", 1], ["Wantschool", 32]], units = [["Genoese Ducal Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Agostino_Campofregoso1 House_Genoa_1_Fregoso" },
        ],
    },
    {
        key = "giano_compofregoso_rising",
        turn = 84,
        conds = ["I_NumberOfSettlements genoa > 0"],
        ops = [
            { op = "event", name = "GIANO_COMPOFREGOSO_RISING", title = "Giano Compofregoso Rising", body = "Giano Campofregoso has come of age and taken the field for genoa.", choice = false, factions = ["genoa"] },
            { op = "army", faction = "genoa", subFaction = null, name = "Giano Campofregoso", type = "named character", age = 16, x = 83, y = 332, label = "Giano_II_Campofregoso1", portrait = null, family = false, traits = [["Biography_Giano_II_Campofregoso", 1], ["Ethnic_Genoese", 1], ["PopeName1", 2], ["guelpf", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["GoodCavalryGeneral", 1], ["GoodAttacker", 1], ["BattleChivalry", 1], ["Loyalty_Bonus", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["House_Genoa_1_Fregoso_t", 1], ["Wantschool", 32]], units = [["Genoese Ducal Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giano_II_Campofregoso1 House_Genoa_1_Fregoso" },
        ],
    },
    {
        key = "ottavio_compofregoso_rising",
        turn = 144,
        conds = ["I_NumberOfSettlements genoa > 0"],
        ops = [
            { op = "event", name = "OTTAVIO_COMPOFREGOSO_RISING", title = "Ottavio Compofregoso Rising", body = "Ottaviano Campofregoso has come of age and taken the field for genoa.", choice = false, factions = ["genoa"] },
            { op = "army", faction = "genoa", subFaction = null, name = "Ottaviano Campofregoso", type = "named character", age = 16, x = 83, y = 332, label = "Ottavio_Campofregoso1", portrait = "Ottavio_Campofregoso", family = false, traits = [["Biography_Ottaviano_Campofregoso", 1], ["Ethnic_Genoese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["guelpf", 2], ["Magnanimus_Ruler", 3], ["Loyalty_Bonus", 1], ["GoodRiskyDefender", 1], ["NaturalMilitarySkill", 2], ["GoodBuilder", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["House_Genoa_1_Fregoso_t", 1], ["Wantschool", 32]], units = [["Genoese Ducal Guard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ottavio_Campofregoso1 House_Genoa_1_Fregoso" },
        ],
    },
    {
        key = "lorenzo_medici_rising",
        turn = 60,
        conds = ["I_SettlementOwner Firenze = florence"],
        ops = [
            { op = "event", name = "LORENZO_MEDICI_RISING", title = "Lorenzo Medici Rising", body = "Lorenzo Medici has come of age and taken the field for florence.", choice = false, factions = null },
            { op = "army", faction = "florence", subFaction = null, name = "Lorenzo Medici", type = "named character", age = 16, x = 111, y = 322, label = "Lorenzo_Medici1", portrait = "Lorenzo_Medici", family = true, father = "Piero Medici", traits = [["Biography_Lorenzo_Medici", 1], ["Magnificent", 1], ["Ethnic_Florentine", 1], ["Royal_Blood_Florentine", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Ugly", 2], ["GovernorInclination", 1], ["PoliticsSkill", 3], ["GoodAdministrator", 2], ["StrategicSkill", 2], ["TourneyKnight", 2], ["Western_Edu", 2], ["InspiringSpeaker", 2], ["GoodDiplomat", 5], ["GoodTaxman", 1], ["Just", 1], ["KindRuler", 1], ["GoodBuilder", 1], ["StrategyChivalry", 2], ["Cultured", 2], ["Coward", 1], ["House_Florence_1_Medici_t", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Late Italian Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Lorenzo_Medici1 House_Florence_1_Medici" },
            { op = "console", cmd = "give_ancillary", args = "Lorenzo_Medici1 marsilio_ficino" },
            { op = "console", cmd = "give_ancillary", args = "Lorenzo_Medici1 cristoforo_landino" },
        ],
    },
    {
        key = "giuliano_medici_rising",
        turn = 76,
        conds = ["I_SettlementOwner Firenze = florence"],
        ops = [
            { op = "event", name = "GIULIANO_MEDICI_RISING", title = "Giuliano Medici Rising", body = "Giuliano Medici has come of age and taken the field for florence.", choice = false, factions = null },
            { op = "army", faction = "florence", subFaction = null, name = "Giuliano Medici", type = "named character", age = 16, x = 111, y = 322, label = "Giuliano_Medici1", portrait = "Giuliano_Medici", family = true, father = "Piero Medici", traits = [["Biography_Giuliano_Medici", 1], ["Ethnic_Florentine", 1], ["LoyaltyStarter", 1], ["Royal_Blood_Florentine", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Handsome", 3], ["GoodAdministrator", 1], ["Western_Edu", 1], ["PoliticsSkill", 1], ["GoodTaxman", 1], ["Ignorance", 1], ["LaxPersonalSecurity", 3], ["Coward", 1], ["KindRuler", 1], ["GoodBuilder", 1], ["StrategyChivalry", 2], ["Cultured", 1], ["Drink", 1], ["House_Florence_1_Medici_t", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2], ["HaleAndHearty", 3], ["Wantschool", 32]], units = [["Late Italian Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giuliano_Medici1 House_Florence_1_Medici" },
        ],
    },
    {
        key = "piero_medici_rising",
        turn = 152,
        conds = ["I_SettlementOwner Firenze = florence"],
        ops = [
            { op = "event", name = "PIERO_MEDICI_RISING", title = "Piero Medici Rising", body = "Piero Medici has come of age and taken the field for florence.", choice = false, factions = null },
            { op = "army", faction = "florence", subFaction = null, name = "Piero Medici", type = "named character", age = 16, x = 111, y = 322, label = "Piero_the_Unfortunate1", portrait = "Piero_the_Unfortunate", family = true, father = "Lorenzo_Medici1", traits = [["Biography_Piero_the_Unfortunate", 1], ["Ethnic_Florentine", 1], ["LoyaltyStarter", 1], ["Royal_Blood_Florentine", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["BadDiplomacy", 2], ["Western_Edu", 1], ["Handsome", 2], ["GoodAdministrator", 1], ["GoodTaxman", 1], ["Coward", 2], ["StrategyDread", 2], ["Bloodthirsty", 1], ["BadDisciplinarian", 1], ["Cultured", 1], ["BattleDread", 1], ["House_Florence_1_Medici_t", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Late Italian Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Piero_the_Unfortunate1 House_Florence_1_Medici" },
        ],
    },
    {
        key = "giuliano_medici_rising2",
        turn = 180,
        conds = ["I_SettlementOwner Firenze = florence"],
        ops = [
            { op = "event", name = "GIULIANO_MEDICI_RISING2", title = "Giuliano Medici Rising2", body = "Giuliano Medici has come of age and taken the field for florence.", choice = false, factions = ["florence"] },
            { op = "army", faction = "florence", subFaction = null, name = "Giuliano Medici", type = "named character", age = 16, x = 111, y = 322, label = "Giuliano_Medici2", portrait = "Giuliano_Medici2", family = true, father = "Lorenzo_Medici1", traits = [["Biography_Giuliano_Medici2", 1], ["Ethnic_Florentine", 1], ["LoyaltyStarter", 1], ["Royal_Blood_Florentine", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Handsome", 2], ["GoodAdministrator", 1], ["Western_Edu", 1], ["PoliticsSkill", 1], ["GoodTaxman", 1], ["StrategicSkill", 1], ["KindRuler", 1], ["GoodBuilder", 1], ["StrategyChivalry", 2], ["Cultured", 1], ["Drink", 1], ["House_Florence_1_Medici_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 2], ["Wantschool", 32]], units = [["Late Italian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giuliano_Medici1 House_Florence_1_Medici" },
        ],
    },
    {
        key = "lorenzo_medici2_rising",
        turn = 232,
        conds = ["I_SettlementOwner Firenze = florence"],
        ops = [
            { op = "event", name = "LORENZO_MEDICI2_RISING", title = "Lorenzo Medici2 Rising", body = "Lorenzo Medici has come of age and taken the field for florence.", choice = false, factions = ["florence"] },
            { op = "army", faction = "florence", subFaction = null, name = "Lorenzo Medici", type = "named character", age = 16, x = 111, y = 322, label = "Lorenzo_Medici2", portrait = "Lorenzo_Medici2", family = true, father = "Piero_the_Unfortunate1", traits = [["Biography_Lorenzo_Medici2", 1], ["Ethnic_Florentine", 1], ["LoyaltyStarter", 1], ["Royal_Blood_Florentine", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Handsome", 2], ["GoodAdministrator", 1], ["Western_Edu", 1], ["PoliticsSkill", 1], ["GoodTaxman", 1], ["StrategicSkill", 1], ["KindRuler", 1], ["GoodBuilder", 1], ["StrategyChivalry", 2], ["Cultured", 1], ["Drink", 1], ["House_Florence_1_Medici_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 2], ["Wantschool", 32]], units = [["Late Italian Bodyguard", 0, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Lorenzo_Medici2 House_Florence_1_Medici" },
        ],
    },
    {
        key = "piero_soderini_rising",
        turn = 68,
        conds = ["I_SettlementOwner Firenze = florence"],
        ops = [
            { op = "event", name = "PIERO_SODERINI_RISING", title = "Piero Soderini Rising", body = "Piero Soderini has come of age and taken the field for florence.", choice = false, factions = ["florence"] },
            { op = "army", faction = "florence", subFaction = null, name = "Piero Soderini", type = "named character", age = 16, x = 111, y = 322, label = "Piero_Soderini1", portrait = "Piero_Soderini", family = false, traits = [["Biography_Piero_Soderini", 1], ["Ethnic_Florentine", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["GoodAdministrator", 1], ["PoliticsSkill", 3], ["Rabblerouser", 3], ["Western_Edu", 1], ["Handsome", 1], ["InspiringSpeaker", 2], ["GoodTaxman", 1], ["StrategyChivalry", 2], ["BadDisciplinarian", 1], ["StrategicSkill", 2], ["Coward", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Wantschool", 32]], units = [["Late Italian Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "savonarola_rising",
        turn = 185,
        conds = null,
        ops = [
            { op = "event", name = "SAVONAROLA_RISING", title = "Savonarola Rising", body = "Girolamo Savonarola has appeared in the world, and word follows him.", choice = false, factions = ["florence", "genoa", "milan", "venice", "ferrara", "trinacria"] },
            { op = "cmd", cmd = "send_character_off_map", via = "script", args = "Louis_of_France1" },
            { op = "agent", args = "slave Girolamo Savonarola, heretic,, age 42, x 111, y 322" },
            { op = "console", cmd = "give_trait", args = "\"Girolamo Savonarola\" Biography_Girolamo_Savonarola 1" },
            { op = "console", cmd = "give_trait", args = "\"Girolamo Savonarola\" Ethnic_Mainland_Venetian 1" },
            { op = "console", cmd = "give_trait", args = "\"Girolamo Savonarola\" NaturalHereticSkill 2" },
            { op = "console", cmd = "give_trait", args = "\"Girolamo Savonarola\" StrongFaith 3" },
            { op = "console", cmd = "give_trait", args = "\"Girolamo Savonarola\" GrowingConviction 2" },
            { op = "console", cmd = "give_trait", args = "\"Girolamo Savonarola\" Authoritarian 2" },
            { op = "console", cmd = "give_trait", args = "\"Girolamo Savonarola\" EthnoDetermined 1" },
            { op = "console", cmd = "give_ancillary", args = "\"Girolamo Savonarola\" girolamo_savonarola" },
        ],
    },
    {
        key = "turn280",
        turn = 280,
        conds = null,
        ops = [
            { op = "agent", args = "slave Martin Luther, heretic,, age 35, x 114, y 407" },
            { op = "console", cmd = "give_trait", args = "\"Martin Luther\" Biography_Martin_Luther 1" },
            { op = "console", cmd = "give_trait", args = "\"Martin Luther\" Ethnic_Saxon 1" },
            { op = "console", cmd = "give_trait", args = "\"Martin Luther\" NaturalHereticSkill 2" },
            { op = "console", cmd = "give_trait", args = "\"Martin Luther\" StrongFaith 3" },
            { op = "console", cmd = "give_trait", args = "\"Martin Luther\" GrowingConviction 2" },
            { op = "console", cmd = "give_trait", args = "\"Martin Luther\" Authoritarian 2" },
            { op = "console", cmd = "give_trait", args = "\"Martin Luther\" EthnoDetermined 1" },
            { op = "console", cmd = "give_ancillary", args = "\"Martin Luther\" martin_luther" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 415" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "camera", cmd = "reveal_tile", args = "110, 407" },
            { op = "camera", cmd = "hide_all_revealed_tiles", args = "" },
        ],
    },
    {
        key = "ludovico_sforza_rising",
        turn = 72,
        conds = ["I_NumberOfSettlements milan > 0"],
        ops = [
            { op = "event", name = "LUDOVICO_SFORZA_RISING", title = "Ludovico Sforza Rising", body = "Ludovico_Maria Sforza has come of age and taken the field for milan.", choice = false, factions = null },
            { op = "army", faction = "milan", subFaction = null, name = "Ludovico_Maria Sforza", type = "named character", age = 16, x = 90, y = 354, label = "Ludovico_Maria_Sforza1", portrait = "Ludovico_Maria_Sforza", family = true, father = "Francesco_Sforza1", traits = [["Biography_Ludovico_Maria_Sforza", 1], ["Ethnic_Romagnol", 1], ["Royal_Blood_Milanese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["Humane", 1], ["Intelligent", 2], ["GoodAdministrator", 2], ["BadDiplomacy", 2], ["StrategicSkill", 1], ["GoodTaxman", 1], ["GoodFarmer", 2], ["Just", 1], ["KindRuler", 1], ["GoodBuilder", 1], ["StrategyChivalry", 2], ["Cultured", 2], ["Coward", 2], ["Girls", 3], ["House_Milan_1_Sforza_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 5]], units = [["Late Famiglia Ducale", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ludovico_Maria_Sforza1 House_Milan_1_Sforza" },
        ],
    },
    {
        key = "massimiliano_sforza_rising",
        turn = 256,
        conds = ["I_NumberOfSettlements milan > 0"],
        ops = [
            { op = "event", name = "MASSIMILIANO_SFORZA_RISING", title = "Massimiliano Sforza Rising", body = "Massimiliano Sforza has come of age and taken the field for milan.", choice = false, factions = ["milan"] },
            { op = "army", faction = "milan", subFaction = null, name = "Massimiliano Sforza", type = "named character", age = 19, x = 90, y = 354, label = "Massimiliano_Sforza1", portrait = "Massimiliano_Sforza", family = true, father = "Ludovico_Maria_Sforza1", traits = [["Biography_Massimiliano_Sforza", 1], ["Ethnic_Romagnol", 1], ["Royal_Blood_Milanese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Energetic", 2], ["Introvert", 1], ["ExpensiveTastes", 1], ["BadDiplomacy", 2], ["BadAdministrator", 1], ["StrategicSkill", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["House_Milan_1_Sforza_t", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1], ["Wantschool", 32], ["HaleAndHearty", 2]], units = [["Late Famiglia Ducale", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Massimiliano_Sforza1 House_Milan_1_Sforza" },
        ],
    },
    {
        key = "galeazzo_sanseverino_rising",
        turn = 112,
        conds = ["I_LocalFaction milan"],
        ops = [
            { op = "event", name = "GALEAZZO_SANSEVERINO_RISING", title = "Galeazzo Sanseverino Rising", body = "Galeazzo has come of age and taken the field for milan.", choice = false, factions = ["milan"] },
            { op = "army", faction = "milan", subFaction = null, name = "Galeazzo", type = "named character", age = 16, x = 90, y = 354, label = "Galeazzo_Sanseverino1", portrait = "Galeazzo_Sanseverino", family = false, traits = [["Biography_Galeazzo_Sanseverino", 1], ["Ethnic_Apulese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["EthnoDetermined", 1], ["Handsome", 2], ["Brave", 2], ["NaturalMilitarySkill", 2], ["Gregarious", 3], ["Drink", 1], ["StrategyChivalry", 1], ["Loyalty_Bonus", 1], ["Wantschool", 32], ["HaleAndHearty", 5]], units = [["Late Famiglia Ducale", 0, 0, 0]] },
        ],
    },
    {
        key = "alfonso_este_rising",
        turn = 168,
        conds = ["I_NumberOfSettlements ferrara > 0"],
        ops = [
            { op = "event", name = "ALFONSO_ESTE_RISING", title = "Alfonso Este Rising", body = "Alfonso d'Este has come of age and taken the field for ferrara.", choice = false, factions = null },
            { op = "army", faction = "ferrara", subFaction = null, name = "Alfonso d'Este", type = "named character", age = 16, x = 124, y = 339, label = "Alfonso_Este1", portrait = "Alfonso_Este", family = true, father = "Ercole d'Este", traits = [["Biography_Alfonso_Este", 1], ["Ethnic_Romagnol", 1], ["Royal_Blood_Ferrarese", 1], ["Royal_Relation_Trinacrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Magnanimus_Ruler", 1], ["NaturalMilitarySkill", 2], ["MilitaryInclination", 1], ["Western_Edu", 1], ["Energetic", 1], ["Intelligent", 1], ["GoodDefender", 1], ["PoliticsSkill", 1], ["StrategicSkill", 1], ["Cultured", 1], ["House_Ferrara_1_Este_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 5]], units = [["Late Italian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Alfonso_Este1 House_Ferrara_1_Este" },
        ],
    },
    {
        key = "ferrante_este_rising",
        turn = 172,
        conds = ["I_NumberOfSettlements ferrara > 0"],
        ops = [
            { op = "event", name = "FERRANTE_ESTE_RISING", title = "Ferrante Este Rising", body = "Ferrante d'Este has come of age and taken the field for ferrara.", choice = false, factions = ["ferrara"] },
            { op = "army", faction = "ferrara", subFaction = null, name = "Ferrante d'Este", type = "named character", age = 16, x = 124, y = 339, label = "Ferrante_Este1", portrait = "Ferrante_Este", family = true, father = "Ercole d'Este", traits = [["Biography_Ferrante_Este", 1], ["Ethnic_Romagnol", 1], ["Royal_Blood_Ferrarese", 1], ["Royal_Relation_Trinacrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Handsome", 2], ["Intelligent", 1], ["NaturalMilitarySkill", 2], ["MilitaryInclination", 1], ["Western_Edu", 1], ["Energetic", 1], ["Disloyal", 2], ["PoliticsSkill", 2], ["House_Ferrara_1_Este_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 6]], units = [["Late Italian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ferrante_Este1 House_Ferrara_1_Este" },
        ],
    },
    {
        key = "sigismondo_este_rising",
        turn = 184,
        conds = ["I_NumberOfSettlements ferrara > 0"],
        ops = [
            { op = "event", name = "SIGISMONDO_ESTE_RISING", title = "Sigismondo Este Rising", body = "Sigismondo d'Este has come of age and taken the field for ferrara.", choice = false, factions = ["ferrara"] },
            { op = "army", faction = "ferrara", subFaction = null, name = "Sigismondo d'Este", type = "named character", age = 16, x = 124, y = 339, label = "Sigismondo_Este1", portrait = "Sigismondo_Este", family = true, father = "Ercole d'Este", traits = [["Biography_Sigismondo_Este", 1], ["Ethnic_Romagnol", 1], ["Royal_Blood_Ferrarese", 1], ["Royal_Relation_Trinacrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Handsome", 1], ["Intelligent", 1], ["NaturalMilitarySkill", 1], ["GovernorInclination", 1], ["Western_Edu", 1], ["Slothful", 2], ["Loyal", 3], ["KindRuler", 1], ["BoringSpeaker", 2], ["GoodAdministrator", 1], ["House_Ferrara_1_Este_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 3]], units = [["Late Italian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Este1 House_Ferrara_1_Este" },
        ],
    },
    {
        key = "death_of_ladislaus",
        turn = 39,
        conds = null,
        ops = [
            { op = "event", name = "DEATH_OF_LADISLAUS", title = "Death of Ladislaus", body = "Ladislaus Habsburg has come of age and taken the field for austria.", choice = false, factions = null },
            { op = "army", faction = "austria", subFaction = null, name = "Ladislaus Habsburg", type = "named character", age = 20, x = 175, y = 430, label = "Ladislaus_the_Posthumous1", portrait = null, family = false, traits = [], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
            { op = "army", faction = "hungary", subFaction = null, name = "Laszlo Luxemburgi", type = "named character", age = 20, x = 174, y = 430, label = "Laszlo_the_Posthumous1", portrait = null, family = false, traits = [], units = [["Late Royal Banderium", 0, 0, 0]] },
            { op = "cmd", cmd = "kill_character", via = "script", args = "DET_NATURAL Ladislaus Habsburg" },
        ],
    },
    {
        key = "turn39",
        turn = 39,
        conds = ["I_CharacterExists Ladislaus_the_Posthumous1"],
        ops = [
            { op = "cmd", cmd = "kill_character", via = "script", args = "DET_NATURAL Ladislaus_the_Posthumous1" },
        ],
    },
    {
        key = "turn39_1",
        turn = 39,
        conds = null,
        ops = [
            { op = "cmd", cmd = "kill_character", via = "script", args = "DET_NATURAL Laszlo Luxemburgi" },
        ],
    },
    {
        key = "turn39_2",
        turn = 39,
        conds = ["I_CharacterExists Laszlo_the_Posthumous1"],
        ops = [
            { op = "cmd", cmd = "kill_character", via = "script", args = "DET_NATURAL Laszlo_the_Posthumous1" },
        ],
    },
    {
        key = "hungarian_election",
        turn = 39,
        conds = null,
        ops = [
            { op = "event", name = "HUNGARIAN_ELECTION", title = "Hungarian Election", body = "The chronicle records the event.", choice = false, factions = ["hungary"] },
        ],
    },
    // (the turn-56 third-party crown transfer retired here, 9 Dec 2026: the AI-side
    //  crown purchase in hungarian_civil_war.nut now settles third-party hands, rolled
    //  from turn 56 on instead of scheduled)
    {
        key = "restore_achaea",
        turn = 16,
        conds = ["I_LocalFaction epirus"],
        ops = [
            { op = "event", name = "RESTORE_ACHAEA", title = "Restore Achaea", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "restore_achaea_1",
        turn = 16,
        conds = ["I_LocalFaction genoa"],
        ops = [
            { op = "event", name = "RESTORE_ACHAEA", title = "Restore Achaea", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "restore_achaea_2",
        turn = 16,
        conds = ["I_LocalFaction rhodes"],
        ops = [
            { op = "event", name = "RESTORE_ACHAEA", title = "Restore Achaea", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "restore_achaea_3",
        turn = 16,
        conds = ["I_LocalFaction florence"],
        ops = [
            { op = "event", name = "RESTORE_ACHAEA", title = "Restore Achaea", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "maximilian_habsburg_rising",
        turn = 100,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "MAXIMILIAN_HABSBURG_RISING", title = "Maximilian Habsburg Rising", body = "Maximilian Habsburg has come of age and taken the field for austria.", choice = false, factions = null },
            { op = "event", name = "MAXIMILIAN_MARRIAGE", title = "Maximilian Marriage", body = "Maximilian Habsburg has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Maximilian Habsburg", type = "named character", age = 16, x = 189, y = 401, label = "Maximilian_Habsburg1", portrait = "Maximilian_Habsburg", family = true, father = "Friedrich_Habsburg1", traits = [["Biography_Maximilian_Habsburg", 1], ["TheLastKnight", 1], ["Ethnic_Austrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Austrian", 1], ["NaturalMilitarySkill", 3], ["Intelligent", 2], ["Energetic", 3], ["Brave", 1], ["TourneyKnight", 3], ["Authoritarian", 2], ["ExpensiveTastes", 3], ["Handsome", 2], ["Ignorance", 1], ["StrategyChivalry", 1], ["BattleChivalry", 1], ["GoodDiplomat", 4], ["Western_Edu", 1], ["GoodAdministrator", 1], ["Cultured", 2], ["Liar", 1], ["Drink", 2], ["Gregarious", 1], ["Girls", 2], ["HaleAndHearty", 5], ["PublicFaith", 2], ["MilitaryInclination", 1], ["BiologicalSon", 1], ["House_Austria_1_Habsburg_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Maximilian_Habsburg1 House_Austria_1_Habsburg" },
            { op = "console", cmd = "give_ancillary", args = "Maximilian_Habsburg1 armour_custom" },
        ],
    },
    {
        key = "turn100",
        turn = 100,
        conds = ["I_NumberOfSettlements austria > 0", "not I_LocalFaction austria"],
        ops = [
            { op = "cmd", cmd = "increment_kings_purse", via = "script", args = "austria 2000" },
            { op = "counter", name = "BURGUNDIAN_UNITS", value = 1 },
            { op = "unit", args = "Maximilian_Habsburg1, Welsche Garde, num 3, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Maximilian_Habsburg1, Mounted Crossbowmen, num 2, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Maximilian_Habsburg1, Austrian Armoured Halberdiers, num 2, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Maximilian_Habsburg1, Pavise Spearmen, num 2, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Maximilian_Habsburg1, Flemish Pikemen, num 3, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Maximilian_Habsburg1, Pavise Hookgunners, num 2, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Maximilian_Habsburg1, Burgundian Archers, num 2, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Maximilian_Habsburg1, NE Cannon, num 2, exp 3, arm 0, wep 0" },
        ],
    },
    {
        key = "niklas_von_salm_rising",
        turn = 102,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "NIKLAS_VON_SALM_RISING", title = "Niklas Von Salm Rising", body = "Nikolaus von_Salm has come of age and taken the field for austria.", choice = false, factions = null },
            { op = "army", faction = "austria", subFaction = null, name = "Nikolaus von_Salm", type = "named character", age = 16, x = 186, y = 401, label = null, portrait = "Nikolaus_von_Salm", family = false, traits = [["Biography_Nikolaus_von_Salm", 1], ["Ethnic_Thuringian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 3], ["GoodRiskyDefender", 2], ["InspiringSpeaker", 2], ["BattleChivalry", 2], ["Loyal", 3], ["Military_Edu", 1], ["Brave", 2], ["Intelligent", 2], ["TacticalSkill", 1], ["BiologicalSon", 1], ["HaleAndHearty", 7], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "georg_von_frundsberg_rising",
        turn = 156,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "GEORG_VON_FRUNDSBERG_RISING", title = "Georg Von Frundsberg Rising", body = "Georg von_Frundsberg has come of age and taken the field for austria.", choice = false, factions = null },
            { op = "army", faction = "austria", subFaction = null, name = "Georg von_Frundsberg", type = "named character", age = 16, x = 189, y = 401, label = "Georg_von_Frundsberg1", portrait = "Georg_von_Frundsberg", family = false, traits = [["Biography_Georg_von_Frundsberg", 1], ["Ethnic_Tyrolean", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["GoodInfantryGeneral", 2], ["InspiringSpeaker", 2], ["StrategyChivalry", 1], ["Loyal", 3], ["BattleChivalry", 2], ["Military_Edu", 1], ["StrategicSkill", 1], ["Brave", 2], ["Gregarious", 2], ["Disciplinarian", 2], ["MilitaryInclination", 1], ["BiologicalSon", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Doppelsoldner Swordsmen", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Frundsberg1 drillmaster" },
            { op = "unit", args = "Georg_von_Frundsberg1, Landsknecht Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Georg_von_Frundsberg1, Landsknecht Arquebusiers, num 1, exp 2, arm 0, wep 0" },
        ],
    },
    {
        key = "philipp_habsburg_rising",
        turn = 176,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "PHILIPP_HABSBURG_RISING", title = "Philipp Habsburg Rising", body = "Philipp Habsburg has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Philipp Habsburg", type = "named character", age = 16, x = 189, y = 401, label = "Philipp_Habsburg1", portrait = "Philipp_Habsburg", family = true, father = "Maximilian_Habsburg1", traits = [["Biography_Philipp_Habsburg", 1], ["Ethnic_Burgundian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Austrian", 1], ["Handsome", 4], ["Gregarious", 2], ["NaturalMilitarySkill", 1], ["GoodBuilder", 1], ["GoodAdministrator", 1], ["Western_Edu", 1], ["StrategicSkill", 1], ["StrategyChivalry", 1], ["PublicFaith", 1], ["BiologicalSon", 1], ["GovernorInclination", 1], ["HaleAndHearty", 2], ["House_Austria_1_Habsburg_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Philipp_Habsburg1 House_Austria_1_Habsburg" },
            { op = "console", cmd = "give_ancillary", args = "Philipp_Habsburg1 order_of_the_golden_fleece" },
        ],
    },
    {
        key = "charles_v_rising",
        turn = 264,
        conds = ["not I_LocalFaction trinacria", "I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "CHARLES_V_RISING", title = "Charles V Rising", body = "Karl Habsburg has come of age and taken the field for austria.", choice = false, factions = null },
            { op = "army", faction = "austria", subFaction = null, name = "Karl Habsburg", type = "named character", age = 16, x = 189, y = 401, label = "Charles_V", portrait = "Charles_V", family = true, father = "Philipp_Habsburg1", traits = [["Biography_Charles_Habsburg", 1], ["PopeName1", 5], ["Ethnic_Burgundian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Austrian", 1], ["Energetic", 3], ["Authoritarian", 1], ["Gregarious", 2], ["StrategicSkill", 2], ["Brave", 1], ["NaturalMilitarySkill", 1], ["GoodAttacker", 2], ["Western_Edu", 1], ["ExpensiveTastes", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["PublicFaith", 2], ["BiologicalSon", 1], ["GovernorInclination", 1], ["HaleAndHearty", 5], ["House_Austria_1_Habsburg_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Charles_V House_Austria_1_Habsburg" },
            { op = "console", cmd = "give_ancillary", args = "Charles_V order_of_the_golden_fleece" },
        ],
    },
    {
        key = "turn264",
        turn = 264,
        conds = ["not I_LocalFaction trinacria", "I_NumberOfSettlements austria > 0", "I_CharacterExists Philipp_Habsburg1"],
        ops = [
            { op = "cmd", cmd = "kill_character", via = "script", args = "DET_NATURAL Philipp_Habsburg1" },
        ],
    },
    {
        key = "ferdinand_habsburg_rising",
        turn = 274,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "FERDINAND_HABSBURG_RISING", title = "Ferdinand Habsburg Rising", body = "Ferdinand Habsburg has come of age and taken the field for austria.", choice = false, factions = null },
            { op = "army", faction = "austria", subFaction = null, name = "Ferdinand Habsburg", type = "named character", age = 16, x = 189, y = 401, label = "Ferdinand_Habsburg1", portrait = "Ferdinand_Habsburg", family = true, father = "Philipp_Habsburg1", traits = [["Biography_Ferdinand_Habsburg", 1], ["PopeName1", 1], ["Ethnic_Austrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Austrian", 1], ["MilitaryInclination", 1], ["Gregarious", 2], ["NaturalMilitarySkill", 1], ["GoodDefender", 2], ["IndecisiveAttacker", 2], ["GoodDiplomat", 4], ["Western_Edu", 1], ["StrategicSkill", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["PublicFaith", 2], ["BiologicalSon", 1], ["HaleAndHearty", 5], ["House_Austria_1_Habsburg_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ferdinand_Habsburg1 House_Austria_1_Habsburg" },
            { op = "console", cmd = "give_ancillary", args = "Ferdinand_Habsburg1 order_of_the_golden_fleece" },
        ],
    },
    {
        key = "albrecht_of_saxony1",
        turn = 108,
        conds = ["I_NumberOfSettlements austria > 0", "not I_LocalFaction austria"],
        ops = [
            { op = "army", faction = "austria", subFaction = null, name = "Albrecht von_Sachsen", type = "named character", age = 32, x = 179, y = 399, label = "Albrecht_of_Saxony1", portrait = "Albrecht_of_Saxony", family = false, traits = [["Biography_Albrecht_of_Saxony", 1], ["Ethnic_Saxon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Loyal", 3], ["Brave", 3], ["NaturalMilitarySkill", 2], ["BattleChivalry", 2], ["TourneyKnight", 3], ["Military_Edu", 3], ["GoodCommander", 1], ["PublicFaith", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Austrian Late Bodyguard", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Albrecht_of_Saxony1 knight_chivalrous" },
        ],
    },
    {
        key = "kaspar_von_rogendorf",
        turn = 48,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "army", faction = "austria", subFaction = null, name = "Kaspar von_Rogendorf", type = "named character", age = 16, x = 179, y = 399, label = null, portrait = null, family = false, traits = [["Biography_Kaspar_von_Rogendorf", 1], ["Ethnic_Styrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 2], ["GovernorInclination", 1], ["Loyal", 2], ["GoodAdministrator", 1], ["NaturalMilitarySkill", 1], ["StrategicSkill", 1], ["Gregarious", 1], ["GoodTaxman", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "wolfgang_von_furstenberg1",
        turn = 124,
        conds = ["not I_LocalFaction wurttemberg"],
        ops = [
            { op = "army", faction = "austria", subFaction = null, name = "Wolfgang von_Furstenberg", type = "named character", age = 16, x = 179, y = 399, label = "Wolfgang_von_Furstenberg1", portrait = null, family = false, traits = [["Biography_Wolfgang_von_Furstenberg", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Loyal", 3], ["Intelligent", 2], ["NaturalMilitarySkill", 2], ["Gregarious", 2], ["GoodCommander", 1], ["GoodAdministrator", 1], ["GoodTaxman", 1], ["Military_Edu", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "wilhelm_von_rogendorf1",
        turn = 188,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "army", faction = "austria", subFaction = null, name = "Wilhelm von_Rogendorf", type = "named character", age = 16, x = 179, y = 399, label = "Wilhelm_von_Rogendorf1", portrait = "Wilhelm_von_Rogendorf", family = false, traits = [["Biography_Wilhelm_von_Rogendorf", 1], ["Ethnic_Styrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Loyal", 2], ["Intelligent", 1], ["Brave", 1], ["MilitaryInclination", 1], ["Drink", 1], ["GoodDefender", 1], ["BadSiegeAttacker", 2], ["Gregarious", 2], ["BattleChivalry", 2], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wilhelm_von_Rogendorf1 lancebearer" },
        ],
    },
    {
        key = "wolfgang_von_polheim",
        turn = 96,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "WOLFGANG_VON_POLHEIM", title = "Wolfgang Von Polheim", body = "Wolfgang von_Polheim has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Wolfgang von_Polheim", type = "named character", age = 16, x = 179, y = 399, label = "Wolfgang_von_Polheim1", portrait = "Wolfgang_von_Polheim", family = false, traits = [["Biography_Wolfgang_von_Polheim", 1], ["Ethnic_Austrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["TourneyKnight", 1], ["Loyal", 2], ["Intelligent", 1], ["GoodAdministrator", 1], ["Unjust", 2], ["StrategyDread", 1], ["HarshRuler", 1], ["GoodTaxman", 1], ["GovernorInclination", 1], ["StrategicSkill", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wolfgang_von_Polheim1 lancebearer" },
        ],
    },
    {
        key = "von_wulfersdorf1",
        turn = 88,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "army", faction = "austria", subFaction = null, name = "Hans", type = "named character", age = 16, x = 179, y = 399, label = "von_Wulfersdorf1", portrait = "von_Wulfersdorf", family = false, traits = [["Biography_von_Wulfersdorf", 1], ["Ethnic_Austrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Loyal", 1], ["Brave", 2], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["GoodCommander", 1], ["Drink", 1], ["LogisticalSkill", 1], ["Gregarious", 1], ["StrategyChivalry", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "von_Wulfersdorf1 lancebearer" },
        ],
    },
    {
        key = "andreas_waldburg_rising",
        turn = 140,
        conds = ["I_LocalFaction austria"],
        ops = [
            { op = "event", name = "ANDREAS_WALDBURG_RISING", title = "Andreas Waldburg Rising", body = "Andreas von_Waldburg has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Andreas von_Waldburg", type = "named character", age = 30, x = 179, y = 399, label = "Andreas_von_Waldburg1", portrait = "Andreas_von_Waldburg", family = false, traits = [["Biography_Andreas_Waldburg", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["GoodAdministrator", 1], ["Loyal", 2], ["Western_Edu", 2], ["InspiringSpeaker", 2], ["GoodRiskyAttacker", 1], ["StrategyChivalry", 1], ["GoodCommander", 2], ["LaxPersonalSecurity", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "von_braunschweig_rising",
        turn = 168,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "VON_BRAUNSCHWEIG_RISING", title = "Von Braunschweig Rising", body = "Erich von_Braunschweig has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Erich von_Braunschweig", type = "named character", age = 20, x = 179, y = 399, label = "von_Braunschweig1", portrait = "von_Braunschweig", family = false, traits = [["Biography_von_Braunschweig", 1], ["Ethnic_Saxon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Loyal", 3], ["Brave", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleChivalry", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "rudolf_anhalt_rising",
        turn = 152,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "RUDOLF_ANHALT_RISING", title = "Rudolf Anhalt Rising", body = "Rudolf has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Rudolf", type = "named character", age = 20, x = 179, y = 399, label = "Rudolf_Anfhalt1", portrait = null, family = false, traits = [["Biography_Rudolf_Anfhalt", 1], ["Ethnic_Saxon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Loyal", 2], ["Brave", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["TacticalSkill", 1], ["BattleChivalry", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "wilhelm_waldburg_rising",
        turn = 176,
        conds = ["I_NumberOfSettlements austria > 0", "not I_LocalFaction wurttemberg"],
        ops = [
            { op = "event", name = "WILHELM_WALDBURG_RISING", title = "Wilhelm Waldburg Rising", body = "Wilhelm von_Waldburg has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Wilhelm von_Waldburg", type = "named character", age = 20, x = 179, y = 399, label = null, portrait = "Wilhelm_Waldburg", family = false, traits = [["Biography_Wilhelm_Waldburg", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["Loyal", 2], ["Austere", 2], ["GoodDiplomat", 2], ["InspiringSpeaker", 1], ["NaturalMilitarySkill", 2], ["StrategyChivalry", 2], ["GovernorInclination", 1], ["HaleAndHearty", 7], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "johann_katzianer_rising",
        turn = 224,
        conds = ["not I_LocalFaction croatia", "I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "JOHANN_KATZIANER_RISING", title = "Johann Katzianer Rising", body = "Johann has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Johann", type = "named character", age = 16, x = 171, y = 361, label = null, portrait = "Johann_Katzianer", family = false, traits = [["Biography_Johann_Katzianer", 1], ["Ethnic_Carniolan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodCavalryGeneral", 1], ["TacticalSkill", 1], ["GoodCommander", 1], ["InspiringSpeaker", 2], ["Coward", 1], ["Loyal", 1], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "johann_katzianer_rising_1",
        turn = 224,
        conds = ["I_LocalFaction croatia", "I_NumberOfSettlements croatia > 0"],
        ops = [
            { op = "event", name = "JOHANN_KATZIANER_RISING", title = "Johann Katzianer Rising", body = "Johann has come of age and taken the field for croatia.", choice = false, factions = ["croatia"] },
            { op = "army", faction = "croatia", subFaction = null, name = "Johann", type = "named character", age = 16, x = 171, y = 361, label = null, portrait = "Johann_Katzianer", family = false, traits = [["Biography_Johann_Katzianer", 1], ["Ethnic_Carniolan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodCavalryGeneral", 1], ["TacticalSkill", 1], ["GoodCommander", 1], ["InspiringSpeaker", 2], ["Coward", 1], ["Loyal", 1], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Cillian Household", 1, 0, 0]] },
        ],
    },
    {
        key = "fernando_davalos_rising",
        turn = 220,
        conds = ["I_LocalFaction austria"],
        ops = [
            { op = "event", name = "FERNANDO_DAVALOS_RISING", title = "Fernando Davalos Rising", body = "Ferdinand has come of age and taken the field for austria.", choice = false, factions = null },
            { op = "army", faction = "austria", subFaction = null, name = "Ferdinand", type = "named character", age = 16, x = 179, y = 399, label = "Fernando_Avalos1", portrait = "Fernando_Avalos", family = false, traits = [["Biography_Fernando_Avalos", 1], ["Ethnic_Aragonese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 2], ["NaturalMilitarySkill", 3], ["Brave", 2], ["LogisticalSkill", 2], ["GoodRiskyAttacker", 1], ["Loyal", 3], ["StrategicSkill", 1], ["Energetic", 2], ["HaleAndHearty", 5], ["EthnoDetermined", 1]], units = [["Austrian Late Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "charles_de_lannoy_rising",
        turn = 212,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "CHARLES_DE_LANNOY_RISING", title = "Charles De Lannoy Rising", body = "Karl has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Karl", type = "named character", age = 16, x = 179, y = 399, label = "Charles_de_Lannoy1", portrait = "Charles_de_Lannoy", family = false, traits = [["Biography_Charles_de_Lannoy", 1], ["Ethnic_Burgundian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Loyal", 3], ["Brave", 2], ["NaturalMilitarySkill", 3], ["Intelligent", 2], ["GoodCommander", 1], ["TacticalSkill", 2], ["Gregarious", 1], ["BattleChivalry", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 2], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 0, 0, 0]] },
        ],
    },
    {
        key = "diet_of_konstanz",
        turn = 236,
        conds = null,
        ops = [
            { op = "event", name = "DIET_OF_KONSTANZ", title = "Diet of Konstanz", body = "The chronicle records the event.", choice = false, factions = null },
            { op = "cmd", cmd = "add_money", via = "script", args = "austria 5000" },
            { op = "cmd", cmd = "add_money", via = "script", args = "bavaria -1000" },
            { op = "cmd", cmd = "add_money", via = "script", args = "wurttemberg -1000" },
            { op = "cmd", cmd = "add_money", via = "script", args = "croatia -1000" },
            { op = "cmd", cmd = "add_money", via = "script", args = "bohemia -1000" },
        ],
    },
    {
        key = "italienzug",
        turn = 240,
        conds = null,
        ops = [
            { op = "event", name = "ITALIENZUG", title = "Italienzug", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "johann",
        turn = 240,
        conds = ["not I_LocalFaction austria", "I_SettlementOwner Trient = austria"],
        ops = [
            { op = "army", faction = "austria", subFaction = null, name = "Johann", type = "named character", age = 40, x = 126, y = 356, label = null, portrait = null, family = false, traits = [["Ethnic_Austrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Loyal", 2], ["Brave", 1], ["NaturalMilitarySkill", 2], ["BattleChivalry", 2], ["Military_Edu", 3], ["GoodCommander", 2], ["PublicFaith", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Austrian Late Bodyguard", 2, 0, 0], ["German Knights", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["NE Cannon", 1, 0, 0]] },
        ],
    },
    {
        key = "wolfgang_oettingen_rising",
        turn = 85,
        conds = ["I_LocalFaction austria", "I_SettlementOwner Ingolstadt = austria"],
        ops = [
            { op = "event", name = "WOLFGANG_OETTINGEN_RISING", title = "Wolfgang Oettingen Rising", body = "Wolfgang has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "113, 424" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Wolfgang", type = "named character", age = 16, x = 117, y = 416, label = "Wolfgang_von_Oettingen1", portrait = "Wolfgang_von_Oettingen", family = false, traits = [["Biography_Wolfgang_von_Oettingen", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["NaturalMilitarySkill", 2], ["BattleChivalry", 1], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1], ["German Knights", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["NE Cannon", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wolfgang_von_Oettingen1 House_Bavaria_4_von_Oettingen" },
        ],
    },
    {
        key = "wolfgang_oettingen_rising_1",
        turn = 85,
        conds = ["I_LocalFaction switzerland", "I_SettlementOwner Ingolstadt = switzerland"],
        ops = [
            { op = "event", name = "WOLFGANG_OETTINGEN_RISING", title = "Wolfgang Oettingen Rising", body = "Wolfgang has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "113, 424" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Wolfgang", type = "named character", age = 16, x = 117, y = 416, label = "Wolfgang_von_Oettingen1", portrait = "Wolfgang_von_Oettingen", family = false, traits = [["Biography_Wolfgang_von_Oettingen", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["NaturalMilitarySkill", 2], ["BattleChivalry", 1], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1], ["German Knights", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["NE Cannon", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wolfgang_von_Oettingen1 House_Bavaria_4_von_Oettingen" },
        ],
    },
    {
        key = "wolfgang_oettingen_rising_2",
        turn = 85,
        conds = ["I_LocalFaction wurttemberg", "I_SettlementOwner Ingolstadt = wurttemberg"],
        ops = [
            { op = "event", name = "WOLFGANG_OETTINGEN_RISING", title = "Wolfgang Oettingen Rising", body = "Wolfgang has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "113, 424" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Wolfgang", type = "named character", age = 16, x = 117, y = 416, label = "Wolfgang_von_Oettingen1", portrait = "Wolfgang_von_Oettingen", family = false, traits = [["Biography_Wolfgang_von_Oettingen", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["NaturalMilitarySkill", 2], ["BattleChivalry", 1], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1], ["German Knights", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["NE Cannon", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wolfgang_von_Oettingen1 House_Bavaria_4_von_Oettingen" },
        ],
    },
    {
        key = "wolfgang_oettingen_rising_3",
        turn = 85,
        conds = ["I_LocalFaction bohemia", "I_SettlementOwner Ingolstadt = bohemia"],
        ops = [
            { op = "event", name = "WOLFGANG_OETTINGEN_RISING", title = "Wolfgang Oettingen Rising", body = "Wolfgang has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "113, 424" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Wolfgang", type = "named character", age = 16, x = 117, y = 416, label = "Wolfgang_von_Oettingen1", portrait = "Wolfgang_von_Oettingen", family = false, traits = [["Biography_Wolfgang_von_Oettingen", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["NaturalMilitarySkill", 2], ["BattleChivalry", 1], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1], ["German Knights", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["NE Cannon", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wolfgang_von_Oettingen1 House_Bavaria_4_von_Oettingen" },
        ],
    },
    {
        key = "wolfgang_oettingen_rising_4",
        turn = 85,
        conds = ["I_LocalFaction milan", "I_SettlementOwner Ingolstadt = milan"],
        ops = [
            { op = "event", name = "WOLFGANG_OETTINGEN_RISING", title = "Wolfgang Oettingen Rising", body = "Wolfgang has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "113, 424" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Wolfgang", type = "named character", age = 16, x = 117, y = 416, label = "Wolfgang_von_Oettingen1", portrait = "Wolfgang_von_Oettingen", family = false, traits = [["Biography_Wolfgang_von_Oettingen", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["NaturalMilitarySkill", 2], ["BattleChivalry", 1], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1], ["German Knights", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["NE Cannon", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wolfgang_von_Oettingen1 House_Bavaria_4_von_Oettingen" },
        ],
    },
    {
        key = "cristoph_von_baden_rising",
        turn = 108,
        conds = ["I_LocalFaction austria", "I_SettlementOwner Stuttgart = austria"],
        ops = [
            { op = "event", name = "CRISTOPH_VON_BADEN_RISING", title = "Cristoph Von Baden Rising", body = "Christoph von_Baden has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "77, 427" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Christoph von_Baden", type = "named character", age = 22, x = 81, y = 419, label = "Christoph_von_Baden1", portrait = "Christoph_von_Baden", family = false, traits = [["Biography_Christoph_von_Baden", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GovernorInclination", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["GoodCommander", 1], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1]] },
            { op = "unit", args = "Christoph_von_Baden1, German Knights, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Mounted Sergeants, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, German Polearm Militia, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Spearmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Burg Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, NE Cannon, num 2, exp 0, arm 0, wep 0" },
        ],
    },
    {
        key = "cristoph_von_baden_rising_1",
        turn = 108,
        conds = ["I_LocalFaction bavaria", "I_SettlementOwner Stuttgart = bavaria"],
        ops = [
            { op = "event", name = "CRISTOPH_VON_BADEN_RISING", title = "Cristoph Von Baden Rising", body = "Christoph von_Baden has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "77, 427" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Christoph von_Baden", type = "named character", age = 22, x = 81, y = 419, label = "Christoph_von_Baden1", portrait = "Christoph_von_Baden", family = false, traits = [["Biography_Christoph_von_Baden", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GovernorInclination", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["GoodCommander", 1], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1]] },
            { op = "unit", args = "Christoph_von_Baden1, German Knights, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Mounted Sergeants, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, German Polearm Militia, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Spearmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Burg Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, NE Cannon, num 2, exp 0, arm 0, wep 0" },
        ],
    },
    {
        key = "cristoph_von_baden_rising_2",
        turn = 108,
        conds = ["I_LocalFaction wurttemberg", "I_SettlementOwner Stuttgart = wurttemberg"],
        ops = [
            { op = "event", name = "CRISTOPH_VON_BADEN_RISING", title = "Cristoph Von Baden Rising", body = "Christoph von_Baden has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "77, 427" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Christoph von_Baden", type = "named character", age = 22, x = 81, y = 419, label = "Christoph_von_Baden1", portrait = "Christoph_von_Baden", family = false, traits = [["Biography_Christoph_von_Baden", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GovernorInclination", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["GoodCommander", 1], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1]] },
            { op = "unit", args = "Christoph_von_Baden1, German Knights, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Mounted Sergeants, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, German Polearm Militia, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Spearmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Burg Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, NE Cannon, num 2, exp 0, arm 0, wep 0" },
        ],
    },
    {
        key = "cristoph_von_baden_rising_3",
        turn = 108,
        conds = ["I_LocalFaction switzerland", "I_SettlementOwner Stuttgart = switzerland"],
        ops = [
            { op = "event", name = "CRISTOPH_VON_BADEN_RISING", title = "Cristoph Von Baden Rising", body = "Christoph von_Baden has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "77, 427" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Christoph von_Baden", type = "named character", age = 22, x = 81, y = 419, label = "Christoph_von_Baden1", portrait = "Christoph_von_Baden", family = false, traits = [["Biography_Christoph_von_Baden", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GovernorInclination", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["GoodCommander", 1], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1]] },
            { op = "unit", args = "Christoph_von_Baden1, German Knights, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Mounted Sergeants, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, German Polearm Militia, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Spearmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Burg Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, NE Cannon, num 2, exp 0, arm 0, wep 0" },
        ],
    },
    {
        key = "cristoph_von_baden_rising_4",
        turn = 108,
        conds = ["I_LocalFaction bohemia", "I_SettlementOwner Stuttgart = bohemia"],
        ops = [
            { op = "event", name = "CRISTOPH_VON_BADEN_RISING", title = "Cristoph Von Baden Rising", body = "Christoph von_Baden has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "77, 427" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Christoph von_Baden", type = "named character", age = 22, x = 81, y = 419, label = "Christoph_von_Baden1", portrait = "Christoph_von_Baden", family = false, traits = [["Biography_Christoph_von_Baden", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GovernorInclination", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["GoodCommander", 1], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1]] },
            { op = "unit", args = "Christoph_von_Baden1, German Knights, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Mounted Sergeants, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, German Polearm Militia, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Spearmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Burg Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, NE Cannon, num 2, exp 0, arm 0, wep 0" },
        ],
    },
    {
        key = "cristoph_von_baden_rising_5",
        turn = 108,
        conds = ["I_LocalFaction milan", "I_SettlementOwner Stuttgart = milan"],
        ops = [
            { op = "event", name = "CRISTOPH_VON_BADEN_RISING", title = "Cristoph Von Baden Rising", body = "Christoph von_Baden has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "77, 427" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Christoph von_Baden", type = "named character", age = 22, x = 81, y = 419, label = "Christoph_von_Baden1", portrait = "Christoph_von_Baden", family = false, traits = [["Biography_Christoph_von_Baden", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GovernorInclination", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["GoodCommander", 1], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1]] },
            { op = "unit", args = "Christoph_von_Baden1, German Knights, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Mounted Sergeants, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, German Polearm Militia, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Spearmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Burg Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, NE Cannon, num 2, exp 0, arm 0, wep 0" },
        ],
    },
    {
        key = "cristoph_von_baden_rising_6",
        turn = 108,
        conds = ["I_LocalFaction venice", "I_SettlementOwner Stuttgart = venice"],
        ops = [
            { op = "event", name = "CRISTOPH_VON_BADEN_RISING", title = "Cristoph Von Baden Rising", body = "Christoph von_Baden has come of age and taken the field for slave.", choice = false, factions = null },
            { op = "camera", cmd = "move_strat_camera", args = "77, 427" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = null, name = "Christoph von_Baden", type = "named character", age = 22, x = 81, y = 419, label = "Christoph_von_Baden1", portrait = "Christoph_von_Baden", family = false, traits = [["Biography_Christoph_von_Baden", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GovernorInclination", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["GoodCommander", 1], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 1]] },
            { op = "unit", args = "Christoph_von_Baden1, German Knights, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Mounted Sergeants, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, German Polearm Militia, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Spearmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, Burg Crossbowmen, num 2, exp 0, arm 0, wep 0" },
            { op = "unit", args = "Christoph_von_Baden1, NE Cannon, num 2, exp 0, arm 0, wep 0" },
        ],
    },
    {
        key = "albert_wittelsbach_rising",
        turn = 52,
        conds = ["I_NumberOfSettlements bavaria > 0"],
        ops = [
            { op = "event", name = "ALBERT_WITTELSBACH_RISING", title = "Albert Wittelsbach Rising", body = "Albrecht Wittelsbach has come of age and taken the field for bavaria.", choice = false, factions = null },
            { op = "army", faction = "bavaria", subFaction = null, name = "Albrecht Wittelsbach", type = "named character", age = 16, x = 125, y = 405, label = "Albrecht_Wittelsbach1", portrait = "Albrecht_Wittelsbach", family = true, father = "Albrecht_III_of_Bavaria1", traits = [["Biography_Albrecht_Wittelsbach", 1], ["Ethnic_Bavarian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Bavarian", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["Western_Edu", 1], ["PoliticsSkill", 1], ["Authoritarian", 1], ["Intelligent", 2], ["Energetic", 1], ["StrategyChivalry", 1], ["BiologicalSon", 1], ["PublicFaith", 2], ["House_Bavaria_1_Wittselbach_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Bavarian Ducal Household", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Albrecht_Wittelsbach1 House_Bavaria_1_Wittselbach" },
        ],
    },
    {
        key = "wilhelm_wittelsbach_rising",
        turn = 236,
        conds = ["I_NumberOfSettlements bavaria > 0"],
        ops = [
            { op = "event", name = "WILHELM_WITTELSBACH_RISING", title = "Wilhelm Wittelsbach Rising", body = "Wilhelm Wittelsbach has come of age and taken the field for bavaria.", choice = false, factions = ["bavaria"] },
            { op = "army", faction = "bavaria", subFaction = null, name = "Wilhelm Wittelsbach", type = "named character", age = 16, x = 125, y = 405, label = "Wilhelm_Wittelsbach1", portrait = "Wilhelm_Wittelsbach", family = true, father = "Albrecht_Wittelsbach1", traits = [["Biography_Wilhelm_Wittelsbach", 1], ["PopeName1", 4], ["Ethnic_Bavarian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Bavarian", 1], ["Royal_Relation_Austrian", 1], ["NaturalMilitarySkill", 2], ["Western_Edu", 1], ["Authoritarian", 1], ["Intelligent", 1], ["Cultured", 2], ["StrategyChivalry", 1], ["BiologicalSon", 1], ["PublicFaith", 2], ["GovernorInclination", 1], ["House_Bavaria_1_Wittselbach_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 3], ["Wantschool", 32]], units = [["Bavarian Ducal Household", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wilhelm_Wittelsbach1 House_Bavaria_1_Wittselbach" },
        ],
    },
    {
        key = "leonhard_von_eck_rising",
        turn = 184,
        conds = ["I_NumberOfSettlements bavaria > 0"],
        ops = [
            { op = "event", name = "LEONHARD_VON_ECK_RISING", title = "Leonhard Von Eck Rising", body = "Leonhard von_Eck has come of age and taken the field for bavaria.", choice = false, factions = ["bavaria"] },
            { op = "army", faction = "bavaria", subFaction = null, name = "Leonhard von_Eck", type = "named character", age = 16, x = 125, y = 405, label = "Leonhard_von_Eck1", portrait = "Leonhard_von_Eck", family = false, traits = [["Biography_Leonhard_von_Eck", 1], ["Ethnic_Bavarian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Western_Edu", 1], ["Authoritarian", 2], ["Loyal", 2], ["GoodAdministrator", 2], ["Intelligent", 2], ["GoodTaxman", 1], ["StrategyChivalry", 1], ["StrategicSkill", 2], ["BiologicalSon", 1], ["PublicFaith", 2], ["GovernorInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Bavarian Ducal Household", 0, 0, 0]] },
        ],
    },
    {
        key = "wolfgang_oettingen2_rising",
        turn = 85,
        conds = ["I_NumberOfSettlements bavaria > 0"],
        ops = [
            { op = "event", name = "WOLFGANG_OETTINGEN2_RISING", title = "Wolfgang Oettingen2 Rising", body = "Wolfgang von_Oettingen has come of age and taken the field for bavaria.", choice = false, factions = ["bavaria"] },
            { op = "army", faction = "bavaria", subFaction = null, name = "Wolfgang von_Oettingen", type = "named character", age = 16, x = 117, y = 416, label = "Wolfgang_von_Oettingen1", portrait = "Wolfgang_von_Oettingen", family = false, traits = [["Biography_Wolfgang_von_Oettingen", 1], ["LoyaltyStarter", 1], ["Ethnic_Swabian", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["NaturalMilitarySkill", 1], ["BattleChivalry", 1], ["Intelligent", 2], ["Brave", 1], ["Gregarious", 2], ["GoodCommander", 1], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32], ["House_Bavaria_4_von_Oettingen_t", 1]], units = [["Bavarian Ducal Household", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wolfgang_von_Oettingen1 House_Bavaria_4_von_Oettingen" },
        ],
    },
    {
        key = "eberhard_wurttemberg_rising",
        turn = 44,
        conds = ["I_NumberOfSettlements wurttemberg > 0"],
        ops = [
            { op = "event", name = "EBERHARD_WURTTEMBERG_RISING", title = "Eberhard Wurttemberg Rising", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "ulrich_wurttemberg_rising",
        turn = 212,
        conds = ["I_NumberOfSettlements wurttemberg > 0"],
        ops = [
            { op = "event", name = "ULRICH_WURTTEMBERG_RISING", title = "Ulrich Wurttemberg Rising", body = "Ulrich von_Wurttemberg has come of age and taken the field for wurttemberg.", choice = false, factions = ["wurttemberg"] },
            { op = "army", faction = "wurttemberg", subFaction = null, name = "Ulrich von_Wurttemberg", type = "named character", age = 16, x = 91, y = 418, label = "Ulrich_Wurttemberg1", portrait = "Ulrich_Wurttemberg", family = true, traits = [["Biography_Ulrich_von_Wurttemberg2", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Swabian", 1], ["Anger", 2], ["Energetic", 2], ["HarshRuler", 1], ["Bloodthirsty", 1], ["ExpensiveTastes", 2], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 1], ["BadTaxman", 1], ["Western_Edu", 1], ["Authoritarian", 1], ["BiologicalSon", 1], ["PublicFaith", 2], ["House_Wurttemberg_1_von_Wurttemberg_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 3], ["Wantschool", 32]], units = [["Wurttemberg Household", 0, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Eberhard_Wurttemberg1 House_Wurttemberg_1_von_Wurttemberg" },
        ],
    },
    {
        key = "heinrich_von_furstenberg1",
        turn = 120,
        conds = ["I_NumberOfSettlements wurttemberg > 0"],
        ops = [
            { op = "army", faction = "wurttemberg", subFaction = null, name = "Heinrich von_Furstenberg", type = "named character", age = 16, x = 91, y = 418, label = "Heinrich_von_Furstenberg1", portrait = null, family = false, traits = [["Biography_Heinrich_von_Furstenberg", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Loyal", 1], ["Ignorance", 1], ["LaxPersonalSecurity", 2], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["TourneyKnight", 1], ["Military_Edu", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32], ["House_Wurttemberg_3_von_Furstenberg_t", 1]], units = [["Wurttemberg Household", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Heinrich_von_Furstenberg1 House_Wurttemberg_3_von_Furstenberg" },
        ],
    },
    {
        key = "wolfgang_von_furstenberg1_1",
        turn = 124,
        conds = ["I_LocalFaction wurttemberg"],
        ops = [
            { op = "army", faction = "wurttemberg", subFaction = null, name = "Wolfgang von_Furstenberg", type = "named character", age = 16, x = 91, y = 418, label = "Wolfgang_von_Furstenberg1", portrait = null, family = false, traits = [["Biography_Wolfgang_von_Furstenberg", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Loyal", 3], ["Intelligent", 2], ["NaturalMilitarySkill", 2], ["Gregarious", 2], ["GoodAdministrator", 1], ["GoodTaxman", 1], ["Military_Edu", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32], ["House_Wurttemberg_3_von_Furstenberg_t", 1]], units = [["Wurttemberg Household", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wolfgang_von_Furstenberg1 House_Wurttemberg_3_von_Furstenberg" },
        ],
    },
    {
        key = "wilhelm_waldburg_rising_1",
        turn = 140,
        conds = ["I_LocalFaction wurttemberg"],
        ops = [
            { op = "event", name = "WILHELM_WALDBURG_RISING", title = "Wilhelm Waldburg Rising", body = "Wilhelm von_Waldburg has come of age and taken the field for wurttemberg.", choice = false, factions = ["wurttemberg"] },
            { op = "army", faction = "wurttemberg", subFaction = null, name = "Wilhelm von_Waldburg", type = "named character", age = 16, x = 91, y = 418, label = "Wilhelm_Waldburg1", portrait = "Wilhelm_Waldburg", family = false, traits = [["Biography_Wilhelm_Waldburg", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodAdministrator", 2], ["Loyal", 2], ["Austere", 2], ["GoodDiplomat", 2], ["InspiringSpeaker", 1], ["NaturalMilitarySkill", 2], ["StrategyChivalry", 2], ["GovernorInclination", 1], ["HaleAndHearty", 7], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["House_Wurttemberg_4_von_Waldburg_t", 1]], units = [["Wurttemberg Household", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wilhelm_Waldburg1 House_Wurttemberg_4_von_Waldburg" },
        ],
    },
    {
        key = "andreas_waldburg_rising_1",
        turn = 100,
        conds = ["I_NumberOfSettlements wurttemberg > 0", "not I_LocalFaction austria"],
        ops = [
            { op = "event", name = "ANDREAS_WALDBURG_RISING", title = "Andreas Waldburg Rising", body = "Andreas von_Waldburg has come of age and taken the field for wurttemberg.", choice = false, factions = ["wurttemberg"] },
            { op = "army", faction = "wurttemberg", subFaction = null, name = "Andreas von_Waldburg", type = "named character", age = 16, x = 91, y = 418, label = "Andreas_von_Waldburg1", portrait = "Andreas_von_Waldburg", family = false, traits = [["Biography_Andreas_Waldburg", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["GoodAdministrator", 1], ["Loyal", 2], ["Western_Edu", 2], ["InspiringSpeaker", 2], ["GoodRiskyAttacker", 1], ["StrategyChivalry", 1], ["LaxPersonalSecurity", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["PublicFaith", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["House_Wurttemberg_4_von_Waldburg_t", 1], ["Loyalty_Bonus", 1]], units = [["Wurttemberg Household", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Andreas_von_Waldburg1 House_Wurttemberg_4_von_Waldburg" },
        ],
    },
    {
        key = "rudolf_von_wrdenberg2_rising",
        turn = 128,
        conds = ["I_NumberOfSettlements wurttemberg > 0"],
        ops = [
            { op = "event", name = "RUDOLF_VON_WRDENBERG2_RISING", title = "Rudolf Von Wrdenberg2 Rising", body = "Rudolf von_Werdenberg has come of age and taken the field for wurttemberg.", choice = false, factions = ["wurttemberg"] },
            { op = "army", faction = "wurttemberg", subFaction = null, name = "Rudolf von_Werdenberg", type = "named character", age = 37, x = 91, y = 418, label = "Rudolf_von_Werdenberg2", portrait = "Rudolf_von_Werdenberg", family = false, traits = [["Biography_Rudolf_von_Werdenberg", 1], ["Ethnic_Swabian", 1], ["Royal_Relation_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["CrusaderHistory", 1], ["Intelligent", 1], ["StrategyChivalry", 1], ["GoodCommander", 2], ["PublicFaith", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["GoodAdministrator", 1], ["EthnoDetermined", 1], ["House_Wurttemberg_2_von_Werdenberg_t", 1]], units = [["Hospitaller Knights", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Rudolf_von_Werdenberg2 House_Wurttemberg_2_von_Werdenberg" },
            { op = "console", cmd = "give_ancillary", args = "Rudolf_von_Werdenberg2 knight_stjohn" },
        ],
    },
    {
        key = "nokolaus_von_bern_rising",
        turn = 40,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "event", name = "NOKOLAUS_VON_BERN_RISING", title = "Nokolaus Von Bern Rising", body = "Nikolaus von_Bern has come of age and taken the field for switzerland.", choice = false, factions = ["switzerland"] },
            { op = "army", faction = "switzerland", subFaction = null, name = "Nikolaus von_Bern", type = "named character", age = 33, x = 66, y = 386, label = "Nikolaus_von_Bern1", portrait = "Nikolaus_von_Bern", family = false, traits = [["Biography_Nikolaus_von_Bern", 1], ["Ethnic_Old_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Western_Edu", 2], ["GoodCommander", 2], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["GoodAdministrator", 2], ["GoodAttacker", 1], ["InspiringSpeaker", 1], ["GoodTaxman", 1], ["Energetic", 2], ["GovernorInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["House_Swiss_3_Bernese_Patrician_t", 1], ["Loyalty_Bonus", 2]], units = [["Bannerwacht Bodyguard", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Nikolaus_von_Bern1 House_Swiss_3_Bernese_Patrician" },
        ],
    },
    {
        key = "wilhelm_herter1",
        turn = 70,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "army", faction = "switzerland", subFaction = null, name = "Wilhelm", type = "named character", age = 35, x = 80, y = 389, label = "Wilhelm_Herter1", portrait = "Wilhelm_Herter", family = false, traits = [["Biography_Wilhelm_Herter", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Loyal", 2], ["GoodCommander", 2], ["GoodRiskyAttacker", 1], ["InspiringSpeaker", 2], ["Gregarious", 2], ["LogisticalSkill", 2], ["Energetic", 2], ["BattleChivalry", 1], ["MilitaryInclination", 1], ["Military_Edu", 3], ["EthnoDetermined", 1], ["HaleAndHearty", 3]], units = [["Bannerwacht Bodyguard", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wilhelm_Herter1 knight_chivalrous" },
        ],
    },
    {
        key = "hans_hengart1",
        turn = 68,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "army", faction = "switzerland", subFaction = null, name = "Hans am_Hengart", type = "named character", age = 16, x = 80, y = 389, label = "Hans_Hengart1", portrait = null, family = false, traits = [["Ethnic_Rural_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["Loyal", 1], ["Drink", 1], ["GoodAttacker", 1], ["InspiringSpeaker", 1], ["Bloodthirsty", 1], ["LogisticalSkill", 1], ["Energetic", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32], ["House_Swiss_2_Zurich_Patrician_t", 1]], units = [["Bannerwacht Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Hans_Hengart1 House_Swiss_2_Zurich_Patrician" },
        ],
    },
    {
        key = "rudolf_von_erlach1",
        turn = 72,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "army", faction = "switzerland", subFaction = null, name = "Rudolf von_Erlach", type = "named character", age = 18, x = 66, y = 386, label = "Rudolf_von_Erlach1", portrait = "Rudolf_von_Erlach", family = false, traits = [["Biography_Rudolf_von_Erlach", 1], ["Ethnic_Old_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["GoodAdministrator", 2], ["GoodAttacker", 1], ["InspiringSpeaker", 1], ["GoodTaxman", 1], ["Energetic", 2], ["GovernorInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 24], ["House_Swiss_3_Bernese_Patrician_t", 1], ["Loyalty_Bonus", 1]], units = [["Bannerwacht Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Rudolf_von_Erlach1 House_Swiss_3_Bernese_Patrician" },
        ],
    },
    {
        key = "asperlin1",
        turn = 28,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "army", faction = "switzerland", subFaction = null, name = "Hans Asperlin", type = "named character", age = 16, x = 80, y = 389, label = "Asperlin1", portrait = null, family = false, traits = [["Ethnic_Rural_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodRiskyDefender", 1], ["Gregarious", 2], ["StrategicSkill", 1], ["GoodAdministrator", 2], ["Energetic", 1], ["LogisticalSkill", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32], ["House_Swiss_4_Swiss_Nobility_t", 1]], units = [["Bannerwacht Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Asperlin1 House_Swiss_4_Swiss_Nobility" },
        ],
    },
    {
        key = "supersaxo1",
        turn = 40,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "army", faction = "switzerland", subFaction = null, name = "Walther Supersaxo", type = "named character", age = 16, x = 80, y = 389, label = "Supersaxo1", portrait = null, family = false, traits = [["Ethnic_Urban_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodInfantryGeneral", 1], ["Drink", 1], ["InspiringSpeaker", 2], ["Loyal", 2], ["BattleChivalry", 1], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32], ["House_Swiss_4_Swiss_Nobility_t", 1]], units = [["Bannerwacht Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Supersaxo1 House_Swiss_4_Swiss_Nobility" },
        ],
    },
    {
        key = "marx_roist_rising",
        turn = 88,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "event", name = "MARX_ROIST_RISING", title = "Marx Roist Rising", body = "Marx has come of age and taken the field for switzerland.", choice = false, factions = ["switzerland"] },
            { op = "army", faction = "switzerland", subFaction = null, name = "Marx", type = "named character", age = 16, x = 80, y = 389, label = "Marx_Roist1", portrait = "Marx_Roist", family = false, traits = [["Biography_Marx_Roist", 1], ["Ethnic_Urban_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodInfantryGeneral", 1], ["Loyal", 3], ["InspiringSpeaker", 2], ["Gregarious", 2], ["LogisticalSkill", 1], ["Energetic", 1], ["BattleDread", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["PublicFaith", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["House_Swiss_2_Zurich_Patrician_t", 1], ["Wantschool", 32]], units = [["Bannerwacht Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Marx_Roist1 House_Swiss_2_Zurich_Patrician" },
        ],
    },
    {
        key = "ulrich_von_sax1",
        turn = 116,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "army", faction = "switzerland", subFaction = null, name = "Ulrich", type = "named character", age = 16, x = 80, y = 389, label = "Ulrich_von_Sax1", portrait = null, family = false, traits = [["Biography_Ulrich_von_Sax", 1], ["Ethnic_Rural_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Disloyal", 2], ["InspiringSpeaker", 2], ["GoodCommander", 1], ["FearsAustria", 1], ["Gregarious", 2], ["Energetic", 1], ["LogisticalSkill", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32], ["House_Swiss_4_Swiss_Nobility_t", 1]], units = [["Bannerwacht Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ulrich_von_Sax1 House_Swiss_4_Swiss_Nobility" },
        ],
    },
    {
        key = "jakob_meyer_rising",
        turn = 192,
        conds = ["I_LocalFaction switzerland"],
        ops = [
            { op = "event", name = "JAKOB_MEYER_RISING", title = "Jakob Meyer Rising", body = "Jakob Meyer has come of age and taken the field for switzerland.", choice = false, factions = ["switzerland"] },
            { op = "army", faction = "switzerland", subFaction = null, name = "Jakob Meyer", type = "named character", age = 16, x = 68, y = 394, label = "Jakob_Meyer2", portrait = "Jakob_Meyer", family = false, traits = [["Biography_Jakob_Meyer", 1], ["Ethnic_Urban_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodAttacker", 1], ["InspiringSpeaker", 2], ["Intelligent", 2], ["Disloyal", 2], ["Corrupt", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["House_Swiss_4_Swiss_Nobility_t", 1]], units = [["Bannerwacht Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jakob_Meyer2 House_Swiss_4_Swiss_Nobility" },
        ],
    },
    {
        key = "caspar_roist_rising",
        turn = 184,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "event", name = "CASPAR_ROIST_RISING", title = "Caspar Roist Rising", body = "Caspar has come of age and taken the field for switzerland.", choice = false, factions = ["switzerland"] },
            { op = "army", faction = "switzerland", subFaction = null, name = "Caspar", type = "named character", age = 16, x = 80, y = 389, label = "Caspar_Roist1", portrait = "Caspar_Roist", family = false, traits = [["Biography_Caspar_Roist", 1], ["Ethnic_Urban_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodInfantryGeneral", 2], ["Loyal", 2], ["GoodRiskyDefender", 1], ["InspiringSpeaker", 2], ["Brave", 2], ["MilitaryInclination", 1], ["PublicFaith", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["House_Swiss_2_Zurich_Patrician_t", 1], ["Wantschool", 32]], units = [["Bannerwacht Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Caspar_Roist1 House_Swiss_2_Zurich_Patrician" },
        ],
    },
    {
        key = "jakop_stapfer_rising",
        turn = 168,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "event", name = "JAKOP_STAPFER_RISING", title = "Jakop Stapfer Rising", body = "Jakob Stapfer has come of age and taken the field for switzerland.", choice = false, factions = ["switzerland"] },
            { op = "army", faction = "switzerland", subFaction = null, name = "Jakob Stapfer", type = "named character", age = 16, x = 80, y = 389, label = "Jakob_Stapfer1", portrait = null, family = false, traits = [["Ethnic_Urban_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodAttacker", 1], ["InspiringSpeaker", 2], ["Brave", 1], ["Miserly", 1], ["Corrupt", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["House_Swiss_2_Zurich_Patrician_t", 1], ["Wantschool", 32]], units = [["Bannerwacht Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jakob_Stapfer1 House_Swiss_2_Zurich_Patrician" },
        ],
    },
    {
        key = "oskar_zurlaben_rising",
        turn = 184,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "event", name = "OSKAR_ZURLABEN_RISING", title = "Oskar Zurlaben Rising", body = "Oskar von_Zurlauben has come of age and taken the field for switzerland.", choice = false, factions = ["switzerland"] },
            { op = "army", faction = "switzerland", subFaction = null, name = "Oskar von_Zurlauben", type = "named character", age = 16, x = 80, y = 389, label = "von_Zurlauben1", portrait = null, family = false, traits = [["Ethnic_Urban_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["StrategicSkill", 1], ["InspiringSpeaker", 2], ["Loyal", 2], ["BattleChivalry", 1], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32], ["House_Swiss_4_Swiss_Nobility_t", 1]], units = [["Bannerwacht Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "von_Zurlauben1 House_Swiss_4_Swiss_Nobility" },
        ],
    },
    {
        key = "matthaus_schiner_rising",
        turn = 148,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "event", name = "MATTHAUS_SCHINER_RISING", title = "Matthaus Schiner Rising", body = "Matthaus has come of age and taken the field for switzerland.", choice = false, factions = ["switzerland"] },
            { op = "army", faction = "switzerland", subFaction = null, name = "Matthaus", type = "named character", age = 20, x = 80, y = 389, label = "Matthaus_Schiner1", portrait = "Matthaus_Schiner", family = false, traits = [["Biography_Matthaus_Schiner", 1], ["Ethnic_Rural_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodDiplomacy", 1], ["GoodDiplomat", 2], ["NaturalMilitarySkill", 2], ["GoodAttacker", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["Gregarious", 2], ["LogisticalSkill", 1], ["Energetic", 2], ["GovernorInclination", 1], ["ReligiousActivity", 2], ["Western_Edu", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Wantschool", 10]], units = [["Bannerwacht Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "kaspar_von_silenen1",
        turn = 132,
        conds = ["I_NumberOfSettlements switzerland > 0"],
        ops = [
            { op = "army", faction = "switzerland", subFaction = null, name = "Kaspar", type = "named character", age = 16, x = 80, y = 389, label = "Kaspar_von_Silenen1", portrait = "Kaspar_von_Silenen", family = false, traits = [["Biography_Kaspar_von_Silenen", 1], ["Ethnic_Urban_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["GoodInfantryGeneral", 1], ["Loyal", 1], ["Ignorance", 1], ["InspiringSpeaker", 2], ["Gregarious", 2], ["Drink", 3], ["BattleDread", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["House_Swiss_1_Lucerne_Patrician_t", 1], ["Wantschool", 32]], units = [["Bannerwacht Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Kaspar_von_Silenen1 House_Swiss_1_Lucerne_Patrician" },
        ],
    },
    {
        key = "eitel_von_hohenzollern_rising",
        turn = 72,
        conds = ["I_NumberOfSettlements austria > 0"],
        ops = [
            { op = "event", name = "EITEL_VON_HOHENZOLLERN_RISING", title = "Eitel Von Hohenzollern Rising", body = "Friedrich von_Hohenzollern has come of age and taken the field for austria.", choice = false, factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Friedrich von_Hohenzollern", type = "named character", age = 16, x = 83, y = 408, label = "Eitel_von_Hohenzollern1", portrait = "Eitel_von_Hohenzollern", family = false, traits = [["Biography_Eitel_von_Hohenzollern", 1], ["Ethnic_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodCavalryGeneral", 1], ["Loyal", 3], ["Intelligent", 2], ["Brave", 1], ["GoodAdministrator", 1], ["NaturalMilitarySkill", 2], ["Western_Edu", 1], ["Energetic", 1], ["StrategyChivalry", 1], ["BiologicalSon", 1], ["PublicFaith", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Austrian Late Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "burgundian_invasion",
        turn = 110,
        conds = ["I_LocalFaction switzerland"],
        ops = [
            { op = "event", name = "BURGUNDIAN_INVASION", title = "Burgundian Invasion", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "burgundian_invasion_1",
        turn = 110,
        conds = ["I_LocalFaction austria", "I_SettlementOwner Bern = austria"],
        ops = [
            { op = "event", name = "BURGUNDIAN_INVASION", title = "Burgundian Invasion", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "burgundian_invasion_2",
        turn = 110,
        conds = ["I_LocalFaction bavaria", "I_SettlementOwner Bern = bavaria"],
        ops = [
            { op = "event", name = "BURGUNDIAN_INVASION", title = "Burgundian Invasion", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "burgundian_invasion_3",
        turn = 110,
        conds = ["I_LocalFaction wurttemberg", "I_SettlementOwner Bern = wurttemberg"],
        ops = [
            { op = "event", name = "BURGUNDIAN_INVASION", title = "Burgundian Invasion", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "burgundian_invasion_4",
        turn = 110,
        conds = ["I_LocalFaction milan", "I_SettlementOwner Bern = milan"],
        ops = [
            { op = "event", name = "BURGUNDIAN_INVASION", title = "Burgundian Invasion", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "burgundian_invasion_5",
        turn = 110,
        conds = ["I_LocalFaction venice", "I_SettlementOwner Bern = venice"],
        ops = [
            { op = "event", name = "BURGUNDIAN_INVASION", title = "Burgundian Invasion", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "burgundian_invasion_6",
        turn = 110,
        conds = ["I_LocalFaction croatia", "I_SettlementOwner Bern = croatia"],
        ops = [
            { op = "event", name = "BURGUNDIAN_INVASION", title = "Burgundian Invasion", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "burgundian_invasion_7",
        turn = 110,
        conds = ["I_LocalFaction bohemia", "I_SettlementOwner Bern = bohemia"],
        ops = [
            { op = "event", name = "BURGUNDIAN_INVASION", title = "Burgundian Invasion", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "burgundian_invasion_8",
        turn = 110,
        conds = ["I_LocalFaction ferrara", "I_SettlementOwner Bern = ferrara"],
        ops = [
            { op = "event", name = "BURGUNDIAN_INVASION", title = "Burgundian Invasion", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "rudolf_von_wrdenberg_rising",
        turn = 52,
        conds = ["I_NumberOfSettlements rhodes > 0"],
        ops = [
            { op = "event", name = "RUDOLF_VON_WRDENBERG_RISING", title = "Rudolf Von Wrdenberg Rising", body = "Rodolphus has come of age and taken the field for rhodes.", choice = false, factions = ["rhodes"] },
            { op = "army", faction = "rhodes", subFaction = null, name = "Rodolphus", type = "named character", age = 18, x = 365, y = 165, label = "Rudolf_von_Werdenberg1", portrait = "Rudolf_von_Werdenberg", family = false, traits = [["Biography_Rudolf_von_Werdenberg", 1], ["Ethnic_Swabian", 1], ["Royal_Relation_Swabian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["Intelligent", 2], ["GoodRiskyAttacker", 1], ["StrategyChivalry", 1], ["PublicFaith", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["GoodAdministrator", 1], ["EthnoDetermined", 1], ["House_Rhodes_6_Langue_of_Germany_t", 1]], units = [["Late Knights of the Grand Cross", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Rudolf_von_Werdenberg1 House_Rhodes_6_Langue_of_Germany" },
        ],
    },
    {
        key = "guy_de_blanchefort_rising",
        turn = 72,
        conds = ["I_NumberOfSettlements rhodes > 0"],
        ops = [
            { op = "event", name = "GUY_DE_BLANCHEFORT_RISING", title = "Guy De Blanchefort Rising", body = "Guy de_Blanchefort has come of age and taken the field for rhodes.", choice = false, factions = ["rhodes"] },
            { op = "army", faction = "rhodes", subFaction = null, name = "Guy de_Blanchefort", type = "named character", age = 20, x = 365, y = 165, label = "Guy_de_Blanchefort1", portrait = "Guy_de_Blanchefort", family = false, traits = [["Biography_Guy_de_Blanchefort", 1], ["Ethnic_Occitan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Western_Edu", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["Energetic", 1], ["GoodCommander", 1], ["GoodAttacker", 1], ["Military_Edu", 2], ["Brave", 1], ["PublicFaith", 2], ["GoodBuilder", 1], ["Loyal", 3], ["House_Rhodes_1_Langue_of_Auvergne_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 10]], units = [["Late Knights of the Grand Cross", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Guy_de_Blanchefort1 House_Rhodes_1_Langue_of_Auvergne" },
        ],
    },
    {
        key = "fabrizio_carretto_rising",
        turn = 112,
        conds = ["I_NumberOfSettlements rhodes > 0"],
        ops = [
            { op = "event", name = "FABRIZIO_CARRETTO_RISING", title = "Fabrizio Carretto Rising", body = "Fabrizio del_Carretto has come of age and taken the field for rhodes.", choice = false, factions = ["rhodes"] },
            { op = "army", faction = "rhodes", subFaction = null, name = "Fabrizio del_Carretto", type = "named character", age = 20, x = 365, y = 165, label = "Fabrizio_del_Carretto1", portrait = "Fabrizio_del_Carretto", family = false, traits = [["Biography_Fabrizio_del_Carretto", 1], ["Ethnic_Ligurian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Western_Edu", 2], ["GovernorInclination", 1], ["GoodBuilder", 2], ["GoodAdministrator", 1], ["NaturalMilitarySkill", 2], ["GoodDefender", 1], ["Military_Edu", 2], ["BattleChivalry", 1], ["GoodCommander", 1], ["PublicFaith", 2], ["HaleAndHearty", 7], ["EthnoDetermined", 1], ["Wantschool", 10], ["House_Rhodes_7_Langue_of_Italy_t", 1]], units = [["Late Knights of the Grand Cross", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Fabrizio_del_Carretto1 House_Rhodes_7_Langue_of_Italy" },
        ],
    },
    {
        key = "phillipe_de_villiers_rising",
        turn = 144,
        conds = ["I_NumberOfSettlements rhodes > 0"],
        ops = [
            { op = "event", name = "PHILLIPE_DE_VILLIERS_RISING", title = "Phillipe De Villiers Rising", body = "Phillipe de_Villiers has come of age and taken the field for rhodes.", choice = false, factions = ["rhodes"] },
            { op = "army", faction = "rhodes", subFaction = null, name = "Phillipe de_Villiers", type = "named character", age = 20, x = 365, y = 165, label = "Phillipe_de_Villiers1", portrait = "Phillipe_de_Villiers", family = false, traits = [["Biography_Phillipe_de_Villiers", 1], ["Ethnic_Occitan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Western_Edu", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 3], ["Energetic", 2], ["GoodSiegeDefender", 1], ["GoodCommander", 1], ["Military_Edu", 2], ["Brave", 2], ["PublicFaith", 2], ["GoodBuilder", 1], ["Loyal", 2], ["Just", 1], ["BattleChivalry", 1], ["House_Rhodes_1_Langue_of_Auvergne_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 10]], units = [["Late Knights of the Grand Cross", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Phillipe_de_Villiers1 House_Rhodes_1_Langue_of_Auvergne" },
        ],
    },
    {
        key = "juan_de_homedes_rising",
        turn = 196,
        conds = ["I_NumberOfSettlements rhodes > 0"],
        ops = [
            { op = "event", name = "JUAN_DE_HOMEDES_RISING", title = "Juan De Homedes Rising", body = "Juan de_Homedes has come of age and taken the field for rhodes.", choice = false, factions = ["rhodes"] },
            { op = "army", faction = "rhodes", subFaction = null, name = "Juan de_Homedes", type = "named character", age = 20, x = 365, y = 165, label = "Juan_de_Homedes1", portrait = "Juan_de_Homedes", family = false, traits = [["Biography_Juan_de_Homedes", 1], ["Ethnic_Aragonese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Western_Edu", 1], ["MilitaryInclination", 1], ["NaturalMilitarySkill", 2], ["Energetic", 2], ["HarshRuler", 2], ["Unforgiving_Ruler", 1], ["GoodCommander", 1], ["Military_Edu", 2], ["Brave", 1], ["StrategyDread", 1], ["PublicFaith", 1], ["GoodBuilder", 1], ["Loyal", 1], ["House_Rhodes_4_Langue_of_Aragon_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 10]], units = [["Late Knights of the Grand Cross", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Juan_de_Homedes1 House_Rhodes_4_Langue_of_Aragon" },
        ],
    },
    {
        key = "jean_de_valette_rising",
        turn = 264,
        conds = ["I_NumberOfSettlements rhodes > 0"],
        ops = [
            { op = "event", name = "JEAN_DE_VALETTE_RISING", title = "Jean De Valette Rising", body = "Jean de_Valette has come of age and taken the field for rhodes.", choice = false, factions = ["rhodes"] },
            { op = "army", faction = "rhodes", subFaction = null, name = "Jean de_Valette", type = "named character", age = 20, x = 365, y = 165, label = "Jean_de_Valette1", portrait = "Jean_de_Valette", family = false, traits = [["Biography_Jean_de_Valette", 1], ["Ethnic_Provencal", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["GoodRiskyDefender", 2], ["Handsome", 3], ["GoodBuilder", 2], ["Western_Edu", 1], ["MilitaryInclination", 1], ["Energetic", 2], ["StrategyChivalry", 2], ["Upright", 1], ["Military_Edu", 2], ["Brave", 2], ["PublicFaith", 2], ["Loyal", 2], ["Just", 1], ["House_Rhodes_2_Langue_of_Provence_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 7], ["Wantschool", 10]], units = [["Late Knights of the Grand Cross", 2, 1, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Jean_de_Valette1 House_Rhodes_2_Langue_of_Provence" },
        ],
    },
    {
        key = "ferdinand_of_naples_rising",
        turn = 132,
        conds = ["I_NumberOfSettlements trinacria > 0"],
        ops = [
            { op = "event", name = "FERDINAND_OF_NAPLES_RISING", title = "Ferdinand of Naples Rising", body = "Fernando Trastamara has come of age and taken the field for trinacria.", choice = false, factions = null },
            { op = "army", faction = "trinacria", subFaction = null, name = "Fernando Trastamara", type = "named character", age = 16, x = 150, y = 261, label = "Fernando_II_Trastamara1", portrait = "Fernando_II_Trastamara", family = true, traits = [["Biography_Fernando_II_Trastamara", 1], ["Ethnic_Aragonese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Trinacrian", 1], ["Handsome", 3], ["Brave", 2], ["NaturalMilitarySkill", 2], ["StrategyChivalry", 2], ["GoodAdministrator", 1], ["KindRuler", 2], ["Intelligent", 2], ["Energetic", 3], ["BattleChivalry", 1], ["Cultured", 1], ["BiologicalSon", 1], ["PublicFaith", 2], ["House_Sicily_1_Trastamara_t", 1], ["EthnoDetermined", 1], ["MilitaryInclination", 1], ["Western_Edu", 1], ["HaleAndHearty", 3], ["Wantschool", 32]], units = [["Late Aragonese Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Fernando_II_Trastamara1 House_Sicily_1_Trastamara" },
        ],
    },
    {
        key = "charles_v_rising_1",
        turn = 264,
        conds = ["I_LocalFaction trinacria"],
        ops = [
            { op = "event", name = "CHARLES_V_RISING", title = "Charles V Rising", body = "Carlos Habsburgo has come of age and taken the field for trinacria.", choice = false, factions = null },
            { op = "army", faction = "trinacria", subFaction = null, name = "Carlos Habsburgo", type = "named character", age = 16, x = 150, y = 261, label = "Charles_V", portrait = "Charles_V", family = true, traits = [["Biography_Charles_Habsburg", 1], ["PopeName1", 1], ["Ethnic_Burgundian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Austrian", 1], ["Energetic", 3], ["Authoritarian", 1], ["Gregarious", 2], ["StrategicSkill", 2], ["Brave", 1], ["NaturalMilitarySkill", 1], ["GoodAttacker", 2], ["Western_Edu", 1], ["ExpensiveTastes", 1], ["GoodAdministrator", 2], ["StrategyChivalry", 2], ["PublicFaith", 2], ["BiologicalSon", 1], ["GovernorInclination", 1], ["HaleAndHearty", 5], ["House_Sicily_6_Habsburg_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Late Aragonese Bodyguard", 1, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Charles_V House_Sicily_6_Habsburg" },
            { op = "console", cmd = "give_ancillary", args = "Charles_V order_of_the_golden_fleece" },
        ],
    },
    {
        key = "galeazzo_sanseverino_rising_1",
        turn = 112,
        conds = ["not I_LocalFaction milan"],
        ops = [
            { op = "event", name = "GALEAZZO_SANSEVERINO_RISING", title = "Galeazzo Sanseverino Rising", body = "Galeazzo Sanseverino has come of age and taken the field for trinacria.", choice = false, factions = ["trinacria"] },
            { op = "army", faction = "trinacria", subFaction = null, name = "Galeazzo Sanseverino", type = "named character", age = 16, x = 167, y = 272, label = "Galeazzo_Sanseverino1", portrait = "Galeazzo_Sanseverino", family = false, traits = [["Biography_Galeazzo_Sanseverino", 1], ["Ethnic_Apulese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["EthnoDetermined", 1], ["Handsome", 2], ["Brave", 2], ["NaturalMilitarySkill", 2], ["Gregarious", 3], ["StrategyChivalry", 1], ["House_Sicily_3_Sanseverino_t", 1], ["Loyalty_Bonus", 1], ["Wantschool", 32], ["HaleAndHearty", 5]], units = [["Late Aragonese Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Galeazzo_Sanseverino1 House_Sicily_3_Sanseverino" },
        ],
    },
    {
        key = "ramon_cardona_rising",
        turn = 200,
        conds = ["I_LocalFaction trinacria"],
        ops = [
            { op = "event", name = "RAMON_CARDONA_RISING", title = "Ramon Cardona Rising", body = "Ramon Cardona has come of age and taken the field for trinacria.", choice = false, factions = ["trinacria"] },
            { op = "army", faction = "trinacria", subFaction = null, name = "Ramon Cardona", type = "named character", age = 31, x = 155, y = 261, label = "Ramon_Cardona1", portrait = "Ramon_Cardona", family = false, traits = [["Biography_Ramon_Cardona", 1], ["Ethnic_Catalan", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Brave", 1], ["GoodCommander", 2], ["StrategyDread", 2], ["Loyal", 1], ["BattleDread", 1], ["GoodAdministrator", 2], ["HaleAndHearty", 3], ["EthnoDetermined", 1]], units = [["Late Aragonese Bodyguard", 2, 0, 0]] },
        ],
    },
    {
        key = "diego_mendoza_rising",
        turn = 189,
        conds = ["I_NumberOfSettlements trinacria > 0"],
        ops = [
            { op = "event", name = "DIEGO_MENDOZA_RISING", title = "Diego Mendoza Rising", body = "Diego de_Mendoza has come of age and taken the field for trinacria.", choice = false, factions = ["trinacria"] },
            { op = "army", faction = "trinacria", subFaction = null, name = "Diego de_Mendoza", type = "named character", age = 26, x = 155, y = 261, label = "Diego_de_Mendoza1", portrait = "Diego_de_Mendoza", family = false, traits = [["Biography_Diego_de_Mendoza", 1], ["Ethnic_Castillian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Brave", 2], ["GoodCommander", 2], ["StrategyChivalry", 2], ["Loyal", 1], ["LogisticalSkill", 1], ["LenientJustice", 1], ["GoodAdministrator", 2], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Late Aragonese Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "pedro_navarro_rising",
        turn = 189,
        conds = ["I_NumberOfSettlements trinacria > 0"],
        ops = [
            { op = "event", name = "PEDRO_NAVARRO_RISING", title = "Pedro Navarro Rising", body = "Pedro Navarro has come of age and taken the field for trinacria.", choice = false, factions = ["trinacria"] },
            { op = "army", faction = "trinacria", subFaction = null, name = "Pedro Navarro", type = "named character", age = 35, x = 150, y = 261, label = "Pedro_Navarro1", portrait = "Pedro_Navarro", family = false, traits = [["Biography_Pedro_Navarro", 1], ["Ethnic_Navarrese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 2], ["StrategicSkill", 2], ["Brave", 1], ["GoodCommander", 2], ["LogisticalSkill", 2], ["GoodRiskyDefender", 2], ["Disloyal", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Late Aragonese Bodyguard", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Pedro_Navarro1 military_engineer" },
        ],
    },
    {
        key = "fernando_davalos_rising_1",
        turn = 220,
        conds = ["I_NumberOfSettlements trinacria > 0", "not I_LocalFaction austria"],
        ops = [
            { op = "event", name = "FERNANDO_DAVALOS_RISING", title = "Fernando Davalos Rising", body = "Fernando d'Avalos has come of age and taken the field for trinacria.", choice = false, factions = null },
            { op = "army", faction = "trinacria", subFaction = null, name = "Fernando d'Avalos", type = "named character", age = 16, x = 150, y = 261, label = "Fernando_Avalos1", portrait = "Fernando_Avalos", family = false, traits = [["Biography_Fernando_Avalos", 1], ["Ethnic_Aragonese", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 2], ["NaturalMilitarySkill", 3], ["Brave", 2], ["LogisticalSkill", 2], ["GoodRiskyAttacker", 1], ["Loyal", 3], ["StrategicSkill", 1], ["Energetic", 2], ["HaleAndHearty", 5], ["EthnoDetermined", 1]], units = [["Late Aragonese Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "gran_capitan_rising2",
        turn = 188,
        conds = ["I_NumberOfSettlements trinacria > 0", "not I_LocalFaction trinacria"],
        ops = [
            { op = "event", name = "GRAN_CAPITAN_RISING2", title = "Gran Capitan Rising2", body = "Gonzalo de_Cordoba has come of age and taken the field for trinacria.", choice = false, factions = null },
            { op = "army", faction = "trinacria", subFaction = null, name = "Gonzalo de_Cordoba", type = "named character", age = 42, x = 157, y = 202, label = "El_Gran_Capitan1", portrait = "El_Gran_Capitan", family = false, traits = [["Biography_El_Gran_Capitan", 1], ["Ethnic_Castillian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 4], ["NaturalMilitarySkill", 3], ["VictorVirtue", 1], ["TacticalSkill", 3], ["GoodCommander", 4], ["Brave", 2], ["LogisticalSkill", 1], ["Gregarious", 3], ["Bloodthirsty", 1], ["ExpensiveTastes", 2], ["PublicFaith", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Late Aragonese Bodyguard", 4, 0, 0], ["Catalan Knights", 2, 0, 0], ["Catalan Knights", 2, 0, 0], ["Jinetes", 2, 0, 0], ["Jinetes", 2, 0, 0], ["Alabarderos Guardsmen", 2, 0, 0], ["Navarrese Infantry", 2, 0, 0], ["Navarrese Infantry", 2, 0, 0], ["Colunela Pikemen", 2, 0, 0], ["Colunela Pikemen", 2, 0, 0], ["Colunela Pikemen", 2, 0, 0], ["Rodeleros", 2, 0, 0], ["Rodeleros", 2, 0, 0], ["Spanish Arquebusiers", 2, 0, 0], ["Spanish Arquebusiers", 2, 0, 0], ["Spanish Arquebusiers", 2, 0, 0], ["Catalan Crossbowmen", 2, 0, 0], ["Catalan Crossbowmen", 2, 0, 0], ["NE Basilisk", 2, 0, 0], ["NE Basilisk", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "El_Gran_Capitan1 captain_ordinance_hun" },
            { op = "console", cmd = "give_ancillary", args = "El_Gran_Capitan1 drillmaster" },
            { op = "console", cmd = "give_ancillary", args = "El_Gran_Capitan1 diego_paredes" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria 15000" },
        ],
    },
    {
        key = "placeholderheir1",
        turn = 35,
        conds = ["I_NumberOfSettlements hungary > 0"],
        ops = [
            { op = "army", faction = "hungary", subFaction = null, name = "Ulrik Cillei", type = "named character", age = 20, x = 222, y = 389, label = "placeholderheir1", portrait = null, family = false, traits = [], units = [["Late Royal Banderium", 4, 0, 0]] },
            { op = "cmd", cmd = "kill_character", via = "script", args = "DET_NATURAL placeholderheir1" },
            { op = "event", name = "MATYAS_HUNYADI_RISING", title = "Matyas Hunyadi Rising", body = "Ulrik Cillei has come of age and taken the field for hungary.", choice = false, factions = null },
            { op = "army", faction = "hungary", subFaction = null, name = "Matyas Hunyadi", type = "named character", age = 16, x = 222, y = 389, label = "Matyas_Hunyadi1", portrait = "Matyas_Hunyadi", family = true, father = "Janos_Hunyadi1", traits = [["Biography_Matyas_Hunyadi", 1], ["Ethnic_Transilvanian_Vlach", 1], ["LoyaltyStarter", 1], ["FathersLegacy", 1], ["Brave", 1], ["ReligionStarter", 1], ["StrategyChivalry", 2], ["Energetic", 2], ["Just", 2], ["GoodTaxman", 3], ["Authoritarian", 2], ["Cultured", 2], ["NaturalMilitarySkill", 3], ["TacticalSkill", 1], ["Infertile", 2], ["GovernorInclination", 1], ["Western_Edu", 1], ["PublicFaith", 1], ["HaleAndHearty", 2], ["House_Hungary_1_Hunyadi_t", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Late Royal Banderium", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Matyas_Hunyadi1 House_Hungary_1_Hunyadi" },
            { op = "console", cmd = "give_ancillary", args = "Matyas_Hunyadi1 ivan_vitez" },
        ],
    },
    {
        key = "peter_gereb1",
        turn = 35,
        conds = ["I_NumberOfSettlements hungary > 0", "not I_LocalFaction hungary"],
        ops = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary 15000" },
            { op = "cmd", cmd = "increment_kings_purse", via = "script", args = "hungary 6000" },
            { op = "unit", args = "Matyas_Hunyadi1, Royal Heavy Cavalry, num 5, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Matyas_Hunyadi1, Mounted Crossbowmen, num 2, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Matyas_Hunyadi1, Serbian Gusars Mercs, num 4, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Matyas_Hunyadi1, Armati Halberdiers, num 2, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Matyas_Hunyadi1, Clipeati Pavisers, num 2, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Matyas_Hunyadi1, Hungarian Hook Gunners, num 1, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Matyas_Hunyadi1, Hungarian Pavise Crossbowmen, num 1, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Matyas_Hunyadi1, NE Culverin, num 1, exp 3, arm 0, wep 0" },
            { op = "unit", args = "Matyas_Hunyadi1, carrohus crew1, num 1, exp 3, arm 0, wep 0" },
            { op = "army", faction = "hungary", subFaction = null, name = "Peter Gereb", type = "named character", age = 32, x = 224, y = 390, label = "Peter_Gereb1", portrait = "Black_Army_Captain", family = false, traits = [["Ethnic_Magyar", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["Bloodthirsty", 1], ["BattleDread", 2], ["Loyal", 2], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["EthnoDetermined", 1], ["Black_Army", 1]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Armati Halberdiers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Hungarian Hook Gunners", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["NE Culverin", 1, 0, 0], ["carrohus crew1", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Peter_Gereb1 Black_Army_Commander" },
            { op = "army", faction = "hungary", subFaction = null, name = "Istvan", type = "named character", age = 37, x = 272, y = 357, label = null, portrait = null, family = false, traits = [["Ethnic_Magyar", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["Bloodthirsty", 1], ["BattleDread", 2], ["Loyal", 2], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["EthnoDetermined", 1], ["Black_Army", 1]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Armati Halberdiers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Hungarian Hook Gunners", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["NE Culverin", 1, 0, 0], ["carrohus crew1", 1, 0, 0]] },
        ],
    },
    {
        key = "wilhelm_tettauer1",
        turn = 80,
        conds = ["I_NumberOfSettlements hungary > 0", "not I_LocalFaction hungary"],
        ops = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary 15000" },
            { op = "army", faction = "hungary", subFaction = null, name = "Vilmos", type = "named character", age = 31, x = 272, y = 357, label = "Wilhelm_Tettauer1", portrait = "Black_Army_Captain", family = false, traits = [["Biography_Wilhelm_Tettauer", 1], ["Ethnic_Austrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["Military_Edu", 3], ["Brave", 1], ["Loyal", 2], ["GoodCommander", 1], ["HaleAndHearty", 5], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Armati Halberdiers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Hungarian Hook Gunners", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["NE Culverin", 1, 0, 0], ["carrohus crew1", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Wilhelm_Tettauer1 Black_Army_Commander" },
        ],
    },
    {
        key = "ferenc_hag1",
        turn = 85,
        conds = ["I_NumberOfSettlements hungary > 0", "not I_LocalFaction hungary"],
        ops = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary 15000" },
            { op = "army", faction = "hungary", subFaction = null, name = "Ferenc", type = "named character", age = 40, x = 272, y = 357, label = "Ferenc_Hag1", portrait = "Black_Army_Captain", family = false, traits = [["Biography_Ferenc_Hag", 1], ["Ethnic_Bohemian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["Military_Edu", 3], ["Brave", 1], ["Loyal", 2], ["GoodCommander", 1], ["HaleAndHearty", 5], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Armati Halberdiers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Hungarian Hook Gunners", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["NE Culverin", 1, 0, 0], ["carrohus crew1", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ferenc_Hag1 Black_Army_Commander" },
        ],
    },
    {
        key = "jan_zeleni1",
        turn = 96,
        conds = ["I_NumberOfSettlements hungary > 0", "not I_LocalFaction hungary"],
        ops = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary 15000" },
            { op = "army", faction = "hungary", subFaction = null, name = "Janos", type = "named character", age = 40, x = 272, y = 357, label = "Jan_Zeleni1", portrait = "Black_Army_Captain", family = false, traits = [["Biography_Jan_Zeleni", 1], ["Ethnic_Bohemian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["Military_Edu", 3], ["Brave", 1], ["Loyal", 2], ["GoodCommander", 1], ["HaleAndHearty", 5], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Armati Halberdiers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Hungarian Hook Gunners", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["NE Culverin", 1, 0, 0], ["carrohus crew1", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jan_Zeleni1 Black_Army_Commander" },
        ],
    },
    {
        key = "janos_haugwitz1",
        turn = 110,
        conds = ["I_NumberOfSettlements hungary > 0", "not I_LocalFaction hungary"],
        ops = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary 15000" },
            { op = "army", faction = "hungary", subFaction = null, name = "Janos", type = "named character", age = 30, x = 272, y = 357, label = "Janos_Haugwitz1", portrait = "Janos_Haugwitz", family = false, traits = [["Biography_Janos_Haugwitz", 1], ["Ethnic_Silesian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["Military_Edu", 3], ["Brave", 1], ["Loyal", 2], ["GoodCommander", 2], ["HaleAndHearty", 5], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Royal Heavy Cavalry", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Serbian Gusars Mercs", 1, 0, 0], ["Armati Halberdiers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Clipeati Pavisers", 1, 0, 0], ["Hungarian Hook Gunners", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["Hungarian Pavise Crossbowmen", 1, 0, 0], ["NE Culverin", 1, 0, 0], ["carrohus crew1", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Janos_Haugwitz1 Black_Army_Commander" },
        ],
    },
    {
        key = "albrecht_of_saxony1_1",
        turn = 68,
        conds = ["I_NumberOfSettlements austria > 0", "not I_LocalFaction austria"],
        ops = [
            { op = "cmd", cmd = "add_money", via = "script", args = "austria 15000" },
            { op = "army", faction = "austria", subFaction = null, name = "Albrecht von_Sachsen", type = "named character", age = 23, x = 179, y = 399, label = "Albrecht_of_Saxony1", portrait = "Albrecht_of_Saxony", family = false, traits = [["Biography_Albrecht_of_Saxony", 1], ["Ethnic_Saxon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Loyal", 3], ["Brave", 3], ["NaturalMilitarySkill", 2], ["BattleChivalry", 2], ["TourneyKnight", 3], ["Military_Edu", 3], ["GoodCommander", 1], ["PublicFaith", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Austrian Late Bodyguard", 2, 0, 0], ["German Knights", 1, 0, 0], ["German Knights", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Sergeants", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Mounted Crossbowmen", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["Austrian Armoured Halberdiers", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["German Pikemen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Crossbowmen", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0], ["Pavise Hookgunners", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Albrecht_of_Saxony1 knight_chivalrous" },
        ],
    },
    {
        key = "istvan",
        turn = 168,
        conds = ["I_NumberOfSettlements hungary > 0", "not I_LocalFaction hungary"],
        ops = [
            { op = "cmd", cmd = "increment_kings_purse", via = "script", args = "hungary -6000" },
            { op = "army", faction = "slave", subFaction = null, name = "Istvan", type = "named character", age = 40, x = 222, y = 389, label = null, portrait = null, family = false, traits = [["LoyaltyStarter", 1], ["Ethnic_Magyar", 1], ["ReligionStarter", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["Bloodthirsty", 1], ["Gregarious", 2], ["Energetic", 2], ["InspiringSpeaker", 2], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 2, 1, 1], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0], ["Hungarian Hussars", 2, 0, 0], ["Hungarian Hussars", 2, 0, 0], ["Hungarian Hussars", 2, 0, 0], ["Armati Halberdiers", 2, 0, 0], ["Armati Halberdiers", 2, 0, 0], ["Clipeati Pavisers", 2, 0, 0], ["Clipeati Pavisers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0]] },
            { op = "army", faction = "slave", subFaction = null, name = "Pal", type = "named character", age = 35, x = 234, y = 395, label = null, portrait = null, family = false, traits = [["LoyaltyStarter", 1], ["Ethnic_Magyar", 1], ["ReligionStarter", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 1], ["GoodCommander", 2], ["Bloodthirsty", 1], ["Gregarious", 2], ["Energetic", 2], ["InspiringSpeaker", 1], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 2, 1, 1], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0], ["Hungarian Hussars", 2, 0, 0], ["Hungarian Hussars", 2, 0, 0], ["Clipeati Pavisers", 2, 0, 0], ["Clipeati Pavisers", 2, 0, 0], ["Castle Spearmen", 2, 0, 0], ["Castle Spearmen", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0]] },
            { op = "army", faction = "slave", subFaction = null, name = "Imre", type = "named character", age = 42, x = 210, y = 400, label = null, portrait = null, family = false, traits = [["LoyaltyStarter", 1], ["Ethnic_Magyar", 1], ["ReligionStarter", 1], ["Western_Edu", 2], ["NaturalMilitarySkill", 1], ["GoodCommander", 2], ["BattleChivalry", 2], ["Loyal", 2], ["Drink", 1], ["InspiringSpeaker", 1], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 2, 1, 1], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0], ["Hungarian Hussars", 2, 0, 0], ["Hungarian Hussars", 2, 0, 0], ["Hungarian Hussars", 2, 0, 0], ["Castle Spearmen", 2, 0, 0], ["Castle Spearmen", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Armati Halberdiers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0]] },
        ],
    },
    {
        key = "john_corvin_rising",
        turn = 152,
        conds = ["I_NumberOfSettlements hungary > 0"],
        ops = [
            { op = "event", name = "JOHN_CORVIN_RISING", title = "John Corvin Rising", body = "Janos Hunyadi has come of age and taken the field for hungary.", choice = false, factions = null },
            { op = "army", faction = "hungary", subFaction = null, name = "Janos Hunyadi", type = "named character", age = 16, x = 222, y = 389, label = "Janos_Corvin1", portrait = "Janos_Corvin", family = true, father = "Matyas_Hunyadi1", traits = [["Biography_Janos_Corvin", 1], ["Ethnic_Transilvanian_Vlach", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Hungarian", 1], ["BastardSon", 1], ["BadDiplomacy", 3], ["Ignorance", 1], ["FathersLegacy", 1], ["NaturalMilitarySkill", 2], ["GoodDefender", 1], ["Loyal", 2], ["Just", 1], ["Arse", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 4], ["House_Hungary_1_Hunyadi_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Late Royal Banderium", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Janos_Corvin1 House_Hungary_1_Hunyadi" },
        ],
    },
    {
        key = "janos_ernuszt_rising",
        turn = 40,
        conds = ["I_NumberOfSettlements hungary > 0"],
        ops = [
            { op = "event", name = "JANOS_ERNUSZT_RISING", title = "Janos Ernuszt Rising", body = "Janos has come of age and taken the field for hungary.", choice = false, factions = ["hungary"] },
            { op = "army", faction = "hungary", subFaction = null, name = "Janos", type = "named character", age = 37, x = 222, y = 389, label = "Janos_Ernuszt1", portrait = null, family = false, traits = [["Biography_Janos_Ernuszt", 1], ["Ethnic_Jew", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Intelligent", 2], ["GoodTaxman", 2], ["GoodMiner", 1], ["GoodAdministrator", 3], ["Authoritarian", 1], ["Corrupt", 1], ["GovernorInclination", 1], ["Western_Edu", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 3]], units = [["Late Royal Banderium", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Janos_Ernuszt1 money_counter" },
        ],
    },
    {
        key = "peter_gereb1_1",
        turn = 41,
        conds = ["I_LocalFaction hungary"],
        ops = [
            { op = "army", faction = "hungary", subFaction = null, name = "Peter Gereb", type = "named character", age = 35, x = 224, y = 390, label = "Peter_Gereb1", portrait = "Black_Army_Captain", family = false, traits = [["Ethnic_Magyar", 1], ["Mercenary_Leader", 1], ["GoodCommander", 1], ["BattleDread", 2], ["Loyal", 3], ["ReligionStarter", 1], ["Military_Edu", 3], ["LoyaltyStarter", 1], ["EthnoDetermined", 1], ["MilitaryInclination", 1], ["Black_Army", 1]], units = [["Late Royal Banderium", 2, 0, 0], ["Royal Heavy Cavalry", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Peter_Gereb1 Black_Army_Commander" },
        ],
    },
    {
        key = "lorinc_ujlaki_rising",
        turn = 100,
        conds = ["I_NumberOfSettlements hungary > 0"],
        ops = [
            { op = "event", name = "LORINC_UJLAKI_RISING", title = "Lorinc Ujlaki Rising", body = "Lorinc Ujlaki has come of age and taken the field for hungary.", choice = false, factions = ["hungary"] },
            { op = "army", faction = "hungary", subFaction = null, name = "Lorinc Ujlaki", type = "named character", age = 16, x = 225, y = 349, label = "Lorinc_Ujlaki1", portrait = "Lorinc_Ujlaki", family = false, traits = [["Biography_Lorinc_Ujlaki", 1], ["Ethnic_Slavonian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodDefender", 1], ["Handsome", 1], ["Infertile", 2], ["Gregarious", 1], ["Brave", 1], ["BattleChivalry", 2], ["GoodBuilder", 1], ["PublicFaith", 2], ["MilitaryInclination", 1], ["Western_Edu", 1], ["House_Hungary_6_Ujlaki_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Wantschool", 32]], units = [["Late Royal Banderium", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Lorinc_Ujlaki1 House_Hungary_6_Ujlaki" },
        ],
    },
    {
        key = "istvan_bathory_rising",
        turn = 224,
        conds = ["I_NumberOfSettlements hungary > 0"],
        ops = [
            { op = "event", name = "ISTVAN_BATHORY_RISING", title = "Istvan Bathory Rising", body = "Istvan Bathory has come of age and taken the field for hungary.", choice = false, factions = ["hungary"] },
            { op = "army", faction = "hungary", subFaction = null, name = "Istvan Bathory", type = "named character", age = 16, x = 223, y = 388, label = "Istvan_VII_Bathory1", portrait = "Istvan_VII_Bathory", family = false, traits = [["Biography_Istvan_VII_Bathory", 1], ["Ethnic_Magyar", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Western_Edu", 1], ["GoodAdministrator", 1], ["RhetoricSkill", 1], ["Handsome", 1], ["Corrupt", 1], ["Girls", 4], ["StrategicSkill", 1], ["StrategyDread", 2], ["Loyal", 1], ["Authoritarian", 1], ["NaturalMilitarySkill", 1], ["PublicFaith", 1], ["House_Hungary_4_Bathory_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Late Royal Banderium", 0, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Istvan_VII_Bathory1 House_Hungary_4_Bathory" },
        ],
    },
    {
        key = "john_zapolya_rising",
        turn = 212,
        conds = ["I_NumberOfSettlements hungary > 0"],
        ops = [
            { op = "event", name = "JOHN_ZAPOLYA_RISING", title = "John Zapolya Rising", body = "Janos Zapolya has come of age and taken the field for hungary.", choice = false, factions = ["hungary"] },
            { op = "army", faction = "hungary", subFaction = null, name = "Janos Zapolya", type = "named character", age = 16, x = 223, y = 388, label = "Janos_Zapolya1", portrait = "Janos_Zapolya", family = false, traits = [["Biography_Janos_Zapolya", 1], ["LoyaltyStarter", 1], ["Ethnic_Slavonian", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Western_Edu", 1], ["Intelligent", 2], ["PoliticsSkill", 3], ["Authoritarian", 2], ["GoodTaxman", 2], ["NaturalMilitarySkill", 2], ["GoodRiskyAttacker", 1], ["Gregarious", 2], ["GoodAdministrator", 2], ["BattleDread", 2], ["House_Hungary_5_Zapolya_t", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1], ["Wantschool", 32]], units = [["Late Royal Banderium", 0, 1, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Janos_Zapolya1 House_Hungary_5_Zapolya" },
        ],
    },
    {
        key = "pal_tomori_rising",
        turn = 164,
        conds = ["I_NumberOfSettlements hungary > 0"],
        ops = [
            { op = "event", name = "PAL_TOMORI_RISING", title = "Pal Tomori Rising", body = "Pal Tomori has come of age and taken the field for hungary.", choice = false, factions = null },
            { op = "army", faction = "hungary", subFaction = null, name = "Pal Tomori", type = "named character", age = 16, x = 260, y = 354, label = "Pal_Tomori1", portrait = "Pal_Tomori", family = false, traits = [["Biography_Pal_Tomori", 1], ["Ethnic_Magyar", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Loyal", 3], ["Brave", 1], ["Intelligent", 2], ["NaturalMilitarySkill", 2], ["Military_Edu", 1], ["StrategyChivalry", 2], ["ReligiousActivity", 1], ["StrategicSkill", 2], ["TacticalSkill", 1], ["Gregarious", 2], ["PublicFaith", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Late Royal Banderium", 1, 0, 1]] },
        ],
    },
    {
        key = "pavle_bakic_rising",
        turn = 200,
        conds = ["I_LocalFaction hungary"],
        ops = [
            { op = "event", name = "PAVLE_BAKIC_RISING", title = "Pavle Bakic Rising", body = "Pal Bakics has come of age and taken the field for hungary.", choice = false, factions = ["hungary"] },
            { op = "army", faction = "hungary", subFaction = null, name = "Pal Bakics", type = "named character", age = 16, x = 251, y = 332, label = null, portrait = null, family = false, traits = [["Biography_Pavle_Bakic", 1], ["Ethnic_Rascian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodCavalryGeneral", 2], ["TacticalSkill", 1], ["GoodCommander", 1], ["InspiringSpeaker", 2], ["Brave", 1], ["Loyal", 3], ["GoodInfantryGeneral", 1], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Late Royal Banderium", 1, 0, 0]] },
        ],
    },
    {
        key = "berislavic_rising",
        turn = 168,
        conds = ["I_LocalFaction hungary"],
        ops = [
            { op = "event", name = "BERISLAVIC_RISING", title = "Berislavic Rising", body = "Janos has come of age and taken the field for hungary.", choice = false, factions = ["hungary"] },
            { op = "army", faction = "hungary", subFaction = null, name = "Janos", type = "named character", age = 16, x = 217, y = 350, label = null, portrait = null, family = false, traits = [["Biography_Janos_Berizslo", 1], ["Ethnic_Slavonian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["GoodCavalryGeneral", 1], ["TacticalSkill", 1], ["GoodCommander", 1], ["Gregarious", 2], ["Loyal", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Late Royal Banderium", 1, 0, 0]] },
        ],
    },
    {
        key = "berislavic_rising_1",
        turn = 168,
        conds = ["I_LocalFaction bosnia"],
        ops = [
            { op = "event", name = "BERISLAVIC_RISING", title = "Berislavic Rising", body = "Ivanis Berislavic has come of age and taken the field for bosnia.", choice = false, factions = ["bosnia"] },
            { op = "army", faction = "bosnia", subFaction = null, name = "Ivanis Berislavic", type = "named character", age = 16, x = 200, y = 331, label = null, portrait = null, family = false, traits = [["Biography_Ivan_Berislavic", 1], ["Ethnic_Slavonian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["GoodCavalryGeneral", 1], ["TacticalSkill", 1], ["GoodCommander", 1], ["Gregarious", 2], ["Loyal", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Bosnian Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "djordje_brankovic_rising",
        turn = 108,
        conds = ["I_NumberOfSettlements serbia > 0"],
        ops = [
            { op = "event", name = "DJORDJE_BRANKOVIC_RISING", title = "Djordje Brankovic Rising", body = "Djordje Brankovic has come of age and taken the field for serbia.", choice = false, factions = ["serbia"] },
            { op = "army", faction = "serbia", subFaction = null, name = "Djordje Brankovic", type = "named character", age = 16, x = 253, y = 330, label = "Djordje_Brankovic1", portrait = "Djordje_Brankovic", family = true, father = "Stefan Brankovic", traits = [["Biography_Djordje_Brankovic", 1], ["Ethnic_Humlian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Brave", 1], ["PublicFaith", 2], ["StrategyChivalry", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["Loyal", 2], ["ReligiousActivity", 1], ["GovernorInclination", 1], ["Greek_Edu", 1], ["EthnoDetermined", 1], ["House_Serbia_1_Brankovic_t", 1], ["HaleAndHearty", 4], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Serbian Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Djordje_Brankovic1 House_Serbia_1_Brankovic" },
        ],
    },
    {
        key = "jovan_brankovic_rising",
        turn = 124,
        conds = ["I_NumberOfSettlements serbia > 0"],
        ops = [
            { op = "event", name = "JOVAN_BRANKOVIC_RISING", title = "Jovan Brankovic Rising", body = "Jovan Brankovic has come of age and taken the field for serbia.", choice = false, factions = ["serbia"] },
            { op = "army", faction = "serbia", subFaction = null, name = "Jovan Brankovic", type = "named character", age = 16, x = 253, y = 330, label = "Jovan_Brankovic1", portrait = "Jovan_Brankovic", family = true, father = "Stefan Brankovic", traits = [["Biography_Jovan_Brankovic", 1], ["Ethnic_Humlian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Brave", 1], ["PublicFaith", 2], ["StrategyChivalry", 1], ["NaturalMilitarySkill", 1], ["StrategicSkill", 1], ["GoodAttacker", 1], ["Energetic", 2], ["Gregarious", 1], ["Loyal", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["House_Serbia_1_Brankovic_t", 1], ["HaleAndHearty", 4], ["Wantschool", 32], ["Loyalty_Bonus", 1]], units = [["Serbian Bodyguard", 1, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jovan_Brankovic1 House_Serbia_1_Brankovic" },
        ],
    },
    {
        key = "berislavic_rising_2",
        turn = 168,
        conds = ["I_LocalFaction serbia"],
        ops = [
            { op = "event", name = "BERISLAVIC_RISING", title = "Berislavic Rising", body = "Ivan has come of age and taken the field for serbia.", choice = false, factions = ["serbia"] },
            { op = "army", faction = "serbia", subFaction = null, name = "Ivan", type = "named character", age = 16, x = 253, y = 330, label = null, portrait = null, family = false, traits = [["Biography_Ivan_Berislavic", 1], ["Ethnic_Slavonian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 1], ["GoodCavalryGeneral", 1], ["TacticalSkill", 1], ["GoodCommander", 1], ["Gregarious", 2], ["Loyal", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Serbian Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "radoslav_rising",
        turn = 200,
        conds = ["I_NumberOfSettlements serbia > 0"],
        ops = [
            { op = "event", name = "RADOSLAV_RISING", title = "Radoslav Rising", body = "Radoslav has come of age and taken the field for serbia.", choice = false, factions = ["serbia"] },
            { op = "army", faction = "serbia", subFaction = null, name = "Radoslav", type = "named character", age = 16, x = 253, y = 330, label = null, portrait = null, family = false, traits = [["Biography_Radoslav_Celnik", 1], ["Ethnic_Slavonian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Loyal", 2], ["NaturalMilitarySkill", 2], ["Energetic", 2], ["StrategicSkill", 1], ["Brave", 1], ["Gregarious", 2], ["PublicFaith", 1], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Serbian Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "pavle_bakic_rising_1",
        turn = 202,
        conds = ["I_LocalFaction serbia"],
        ops = [
            { op = "event", name = "PAVLE_BAKIC_RISING", title = "Pavle Bakic Rising", body = "Pavle Bakic has come of age and taken the field for serbia.", choice = false, factions = ["serbia"] },
            { op = "army", faction = "serbia", subFaction = null, name = "Pavle Bakic", type = "named character", age = 16, x = 253, y = 330, label = null, portrait = null, family = false, traits = [["Biography_Pavle_Bakic", 1], ["Ethnic_Rascian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodCavalryGeneral", 2], ["TacticalSkill", 1], ["GoodCommander", 1], ["InspiringSpeaker", 2], ["Brave", 1], ["Loyal", 3], ["GoodInfantryGeneral", 1], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Serbian Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "jovan_nenad_rising",
        turn = 232,
        conds = ["I_NumberOfSettlements serbia > 0", "not I_LocalFaction hungary"],
        ops = [
            { op = "event", name = "JOVAN_NENAD_RISING", title = "Jovan Nenad Rising", body = "Jovan Nenad has come of age and taken the field for serbia.", choice = false, factions = ["serbia"] },
            { op = "army", faction = "serbia", subFaction = null, name = "Jovan Nenad", type = "named character", age = 16, x = 253, y = 330, label = null, portrait = "Jovan_Nenad", family = false, traits = [["Biography_Jovan_Nenad", 1], ["Ethnic_Serbian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["StrategyChivalry", 1], ["PublicFaith", 2], ["TacticalSkill", 1], ["Brave", 1], ["InspiringSpeaker", 2], ["Just", 1], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Serbian Bodyguard", 1, 0, 0]] },
        ],
    },
    {
        key = "matija_vojsalic1",
        turn = 40,
        conds = ["I_NumberOfSettlements bosnia > 0"],
        ops = [
            { op = "army", faction = "bosnia", subFaction = null, name = "Matija Vojsalic", type = "named character", age = 18, x = 214, y = 323, label = "Matija_Vojsalic1", portrait = null, family = false, traits = [["Biography_Matija_Vojsalic", 1], ["Ethnic_Croat", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Military_Edu", 1], ["NaturalMilitarySkill", 2], ["Loyal", 2], ["PublicFaith", 2], ["House_Bosnia_2_Hrvatinic_t", 1], ["EthnoDetermined", 1]], units = [["Bosnian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Matija_Vojsalic1 House_Bosnia_2_Hrvatinic" },
        ],
    },
    {
        key = "gjon_kastrioti_rising",
        turn = 72,
        conds = ["I_NumberOfSettlements albania > 0"],
        ops = [
            { op = "event", name = "GJON_KASTRIOTI_RISING", title = "Gjon Kastrioti Rising", body = "Gjon Kastrioti has come of age and taken the field for albania.", choice = false, factions = null },
            { op = "army", faction = "albania", subFaction = null, name = "Gjon Kastrioti", type = "named character", age = 16, x = 238, y = 274, label = "Gjon_Kastrioti1", portrait = "Gjon_Kastrioti", family = true, father = "Gjergj_Kastrioti1", traits = [["Biography_Gjon_Kastrioti", 1], ["Ethnic_Gheg", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Royal_Blood_Albanian", 1], ["FathersLegacy", 2], ["ChivalryLegacy", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["LogisticalSkill", 1], ["Loyal", 3], ["Energetic", 1], ["Drink", 1], ["Handsome", 1], ["InspiringSpeaker", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["House_Albania_2_Kastrioti_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Albanian Bodyguards", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Gjon_Kastrioti1 House_Albania_2_Kastrioti" },
        ],
    },
    {
        key = "teodor_bua_rising",
        turn = 124,
        conds = ["I_NumberOfSettlements albania > 0"],
        ops = [
            { op = "event", name = "TEODOR_BUA_RISING", title = "Teodor Bua Rising", body = "Teodor Bua has come of age and taken the field for albania.", choice = false, factions = ["albania"] },
            { op = "army", faction = "albania", subFaction = null, name = "Teodor Bua", type = "named character", age = 20, x = 238, y = 274, label = null, portrait = null, family = false, traits = [["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Energetic", 1], ["Drink", 1], ["Handsome", 1], ["InspiringSpeaker", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Albanian Bodyguards", 0, 0, 0]] },
        ],
    },
    {
        key = "mercurio_bua_rising",
        turn = 196,
        conds = ["I_NumberOfSettlements albania > 0"],
        ops = [
            { op = "event", name = "MERCURIO_BUA_RISING", title = "Mercurio Bua Rising", body = "Merkur Bua has come of age and taken the field for albania.", choice = false, factions = ["albania"] },
            { op = "army", faction = "albania", subFaction = null, name = "Merkur Bua", type = "named character", age = 16, x = 238, y = 274, label = "Mercurio_Bua1", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["GoodCommander", 1], ["Bloodthirsty", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Wantschool", 32]], units = [["Albanian Bodyguards", 0, 0, 0]] },
        ],
    },
    {
        key = "demetrio_capuzzimati1",
        turn = 200,
        conds = ["I_NumberOfSettlements albania > 0"],
        ops = [
            { op = "army", faction = "albania", subFaction = null, name = "Dhimiter", type = "named character", age = 20, x = 238, y = 274, label = "Demetrio_Capuzzimati1", portrait = "Albanian_general", family = false, traits = [["Biography_Dhimiter_Kepucmadh", 1], ["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["NaturalMilitarySkill", 2], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Demetrio_Capuzzimati1 stradiot_captain" },
        ],
    },
    {
        key = "teodor_bua_rising_1",
        turn = 124,
        conds = ["I_NumberOfSettlements epirus > 0"],
        ops = [
            { op = "event", name = "TEODOR_BUA_RISING", title = "Teodor Bua Rising", body = "Teodoro Bua has come of age and taken the field for epirus.", choice = false, factions = ["epirus"] },
            { op = "army", faction = "epirus", subFaction = null, name = "Teodoro Bua", type = "named character", age = 20, x = 250, y = 225, label = "Teodor_Bua1", portrait = null, family = false, traits = [["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Energetic", 1], ["Handsome", 1], ["InspiringSpeaker", 1], ["MilitaryInclination", 1], ["HaleAndHearty", 5], ["EthnoDetermined", 1], ["Wantschool", 32], ["House_Epirus_3_Bua_t", 1]], units = [["Late Italian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Teodor_Bua1 House_Epirus_3_Bua" },
        ],
    },
    {
        key = "mercurio_bua_rising_1",
        turn = 196,
        conds = ["I_NumberOfSettlements epirus > 0"],
        ops = [
            { op = "event", name = "MERCURIO_BUA_RISING", title = "Mercurio Bua Rising", body = "Mercurio Bua has come of age and taken the field for epirus.", choice = false, factions = ["epirus"] },
            { op = "army", faction = "epirus", subFaction = null, name = "Mercurio Bua", type = "named character", age = 16, x = 250, y = 225, label = "Mercurio_Bua1", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Wantschool", 32], ["House_Epirus_3_Bua_t", 1]], units = [["Late Italian Bodyguard", 0, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua1 House_Epirus_3_Bua" },
        ],
    },
    {
        key = "krokodeilos_kladas1",
        turn = 108,
        conds = ["I_LocalFaction byzantium"],
        ops = [
            { op = "army", faction = "byzantium", subFaction = null, name = "Krokodeilos", type = "named character", age = 40, x = 273, y = 188, label = "Krokodeilos_Kladas1", portrait = "Krokodeilos_Kladas", family = false, traits = [["Biography_Krokodeilos_Kladas", 1], ["Ethnic_Tsakonian", 1], ["Mercenary_Leader", 1], ["Brave", 2], ["Bloodthirsty", 1], ["Disloyal", 2], ["MilitaryInclination", 1], ["Greek_Edu", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["BattleDread", 2], ["Gregarious", 2], ["HatesOttoman", 1], ["NightBattleCapable", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Arvanite Heavy Lancers", 5, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Krokodeilos_Kladas1 stradiot_captain" },
        ],
    },
    {
        key = "siege_of_neuss",
        turn = 106,
        conds = null,
        ops = [
            { op = "event", name = "SIEGE_OF_NEUSS", title = "Siege of Neuss", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "siege_of_neuss_lifted",
        turn = 110,
        conds = null,
        ops = [
            { op = "event", name = "SIEGE_OF_NEUSS_LIFTED", title = "Siege of Neuss Lifted", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "provence_inheritance",
        turn = 133,
        conds = null,
        ops = [
            { op = "event", name = "PROVENCE_INHERITANCE", title = "Provence Inheritance", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "ivan_the_young_dies",
        turn = 168,
        conds = null,
        ops = [
            { op = "event", name = "IVAN_THE_YOUNG_DIES", title = "Ivan the Young Dies", body = "The chronicle records the event.", choice = false, factions = ["moldova", "byzantium", "poland", "kiev", "tatars"] },
        ],
    },
    {
        key = "dmitry_heir",
        turn = 200,
        conds = ["I_EventCounter IVAN_THE_YOUNG_MARRIES_accepted = 1"],
        ops = [
            { op = "event", name = "DMITRY_HEIR", title = "Dmitry Heir", body = "The chronicle records the event.", choice = false, factions = ["moldova"] },
        ],
    },
    {
        key = "muscovite_conspiracy",
        turn = 216,
        conds = null,
        ops = [
            { op = "event", name = "MUSCOVITE_CONSPIRACY", title = "Muscovite Conspiracy", body = "The chronicle records the event.", choice = false, factions = ["moldova", "byzantium"] },
        ],
    },
    {
        key = "provence_annexed",
        turn = 153,
        conds = null,
        ops = [
            { op = "event", name = "PROVENCE_ANNEXED", title = "Provence Annexed", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "breton_war",
        turn = 157,
        conds = null,
        ops = [
            { op = "event", name = "BRETON_WAR", title = "Breton War", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "swabian_league",
        turn = 160,
        conds = null,
        ops = [
            { op = "event", name = "SWABIAN_LEAGUE", title = "Swabian League", body = "The chronicle records the event.", choice = false, factions = ["switzerland", "wurttemberg", "bavaria", "austria", "bohemia", "milan", "venice"] },
        ],
    },
    {
        key = "duke_of_brittany",
        turn = 162,
        conds = null,
        ops = [
            { op = "event", name = "DUKE_OF_BRITTANY", title = "Duke of Brittany", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "pope_invites_france",
        turn = 165,
        conds = null,
        ops = [
            { op = "event", name = "POPE_INVITES_FRANCE", title = "Pope Invites France", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "treaty_of_etaples",
        turn = 177,
        conds = null,
        ops = [
            { op = "event", name = "TREATY_OF_ETAPLES", title = "Treaty of Etaples", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "french_preparations",
        turn = 180,
        conds = null,
        ops = [
            { op = "event", name = "FRENCH_PREPARATIONS", title = "French Preparations", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "diplomatic_maneuvers",
        turn = 181,
        conds = null,
        ops = [
            { op = "event", name = "DIPLOMATIC_MANEUVERS", title = "Diplomatic Maneuvers", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "french_on_the_move",
        turn = 184,
        conds = null,
        ops = [
            { op = "event", name = "FRENCH_ON_THE_MOVE", title = "French On the Move", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "french_claim_milan",
        turn = 204,
        conds = null,
        ops = [
            { op = "event", name = "FRENCH_CLAIM_MILAN", title = "French Claim Milan", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "french_warning",
        turn = 240,
        conds = null,
        ops = [
            { op = "event", name = "FRENCH_WARNING", title = "French Warning", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "reformation_spreads",
        turn = 293,
        conds = null,
        ops = [
            { op = "event", name = "REFORMATION_SPREADS", title = "Reformation Spreads", body = "Johann Brenz has appeared in the world, and word follows him.", choice = false, factions = null },
            { op = "agent", args = "slave Johann Brenz, heretic,, age 22, x 88, y 426" },
            { op = "console", cmd = "give_trait", args = "\"Johann Brenz\" Biography_Johann_Brenz 1" },
            { op = "console", cmd = "give_trait", args = "\"Johann Brenz\" Ethnic_Swabian 1" },
            { op = "console", cmd = "give_trait", args = "\"Johann Brenz\" NaturalHereticSkill 2" },
            { op = "console", cmd = "give_trait", args = "\"Johann Brenz\" GrowingConviction 2" },
            { op = "console", cmd = "give_trait", args = "\"Johann Brenz\" EthnoDetermined 1" },
            { op = "agent", args = "slave Erhard, heretic,, age 26, x 100, y 413" },
            { op = "console", cmd = "give_trait", args = "Erhard Biography_Erhard_Schnepf 1" },
            { op = "console", cmd = "give_trait", args = "Erhard Ethnic_Swabian 1" },
            { op = "console", cmd = "give_trait", args = "Erhard NaturalHereticSkill 2" },
            { op = "console", cmd = "give_trait", args = "Erhard GrowingConviction 3" },
            { op = "console", cmd = "give_trait", args = "Erhard EthnoDetermined 1" },
            { op = "agent", args = "slave Philipp, heretic,, age 24, x 77, y 424" },
            { op = "console", cmd = "give_trait", args = "Philipp Biography_Philip_Melanchthon 1" },
            { op = "console", cmd = "give_trait", args = "Philipp Ethnic_Swabian 1" },
            { op = "console", cmd = "give_trait", args = "Philipp NaturalHereticSkill 3" },
            { op = "console", cmd = "give_trait", args = "Philipp GrowingConviction 3" },
            { op = "console", cmd = "give_trait", args = "Philipp EthnoDetermined 1" },
            { op = "agent", args = "slave Andreas Karlstadt, heretic,, age 35, x 111, y 431" },
            { op = "console", cmd = "give_trait", args = "\"Andreas Karlstadt\" Biography_Andreas_Karlstadt 1" },
            { op = "console", cmd = "give_trait", args = "\"Andreas Karlstadt\" Ethnic_Franconian 1" },
            { op = "console", cmd = "give_trait", args = "\"Andreas Karlstadt\" NaturalHereticSkill 2" },
            { op = "console", cmd = "give_trait", args = "\"Andreas Karlstadt\" GrowingConviction 2" },
            { op = "console", cmd = "give_trait", args = "\"Andreas Karlstadt\" EthnoDetermined 1" },
            { op = "agent", args = "slave Johannes, heretic,, age 36, x 124, y 419" },
            { op = "console", cmd = "give_trait", args = "Johannes Biography_Johannes_Bugenhagen 1" },
            { op = "console", cmd = "give_trait", args = "Johannes Ethnic_Saxon 1" },
            { op = "console", cmd = "give_trait", args = "Johannes NaturalHereticSkill 3" },
            { op = "console", cmd = "give_trait", args = "Johannes GrowingConviction 2" },
            { op = "console", cmd = "give_trait", args = "Johannes EthnoDetermined 1" },
            { op = "agent", args = "slave Justus, heretic,, age 28, x 139, y 417" },
            { op = "console", cmd = "give_trait", args = "Justus Biography_Justus_Jonas 1" },
            { op = "console", cmd = "give_trait", args = "Justus Ethnic_Saxon 1" },
            { op = "console", cmd = "give_trait", args = "Justus NaturalHereticSkill 3" },
            { op = "console", cmd = "give_trait", args = "Justus GrowingConviction 2" },
            { op = "console", cmd = "give_trait", args = "Justus EthnoDetermined 1" },
            { op = "agent", args = "slave Caspar, heretic,, age 17, x 127, y 406" },
            { op = "console", cmd = "give_trait", args = "Caspar Biography_Caspar_Creuziger 1" },
            { op = "console", cmd = "give_trait", args = "Caspar Ethnic_Thuringian 1" },
            { op = "console", cmd = "give_trait", args = "Caspar NaturalHereticSkill 2" },
            { op = "console", cmd = "give_trait", args = "Caspar GrowingConviction 2" },
            { op = "console", cmd = "give_trait", args = "Caspar EthnoDetermined 1" },
            { op = "agent", args = "slave Johann Schneider, heretic,, age 27, x 155, y 404" },
            { op = "console", cmd = "give_trait", args = "\"Johann Schneider\" Biography_Johannes_Agricola 1" },
            { op = "console", cmd = "give_trait", args = "\"Johann Schneider\" Ethnic_Saxon 1" },
            { op = "console", cmd = "give_trait", args = "\"Johann Schneider\" NaturalHereticSkill 2" },
            { op = "console", cmd = "give_trait", args = "\"Johann Schneider\" GrowingConviction 3" },
            { op = "console", cmd = "give_trait", args = "\"Johann Schneider\" EthnoDetermined 1" },
            { op = "agent", args = "slave Urbanus, heretic,, age 32, x 91, y 401" },
            { op = "console", cmd = "give_trait", args = "Urbanus Biography_Urbanus_Rhegius 1" },
            { op = "console", cmd = "give_trait", args = "Urbanus Ethnic_Saxon 1" },
            { op = "console", cmd = "give_trait", args = "Urbanus NaturalHereticSkill 2" },
            { op = "console", cmd = "give_trait", args = "Urbanus GrowingConviction 3" },
            { op = "console", cmd = "give_trait", args = "Urbanus EthnoDetermined 1" },
            { op = "camera", cmd = "reveal_tile", args = "84, 426" },
            { op = "camera", cmd = "reveal_tile", args = "96, 413" },
            { op = "camera", cmd = "reveal_tile", args = "73, 424" },
            { op = "camera", cmd = "reveal_tile", args = "107, 431" },
            { op = "camera", cmd = "reveal_tile", args = "120, 419" },
            { op = "camera", cmd = "reveal_tile", args = "123, 406" },
            { op = "camera", cmd = "reveal_tile", args = "75, 297" },
            { op = "camera", cmd = "reveal_tile", args = "91, 284" },
            { op = "camera", cmd = "reveal_tile", args = "87, 401" },
            { op = "camera", cmd = "hide_all_revealed_tiles", args = "" },
        ],
    },
    {
        key = "turn23",
        turn = 23,
        conds = ["not I_LocalFaction ottoman", "not I_LocalFaction serbia"],
        ops = [
            { op = "console", cmd = "diplomatic_stance", args = "ottoman serbia war" },
        ],
    },
    {
        key = "safavids_rising",
        turn = 209,
        conds = ["I_LocalFaction ottoman"],
        ops = [
            { op = "event", name = "SAFAVIDS_RISING", title = "Safavids Rising", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "safavids_rising2",
        turn = 213,
        conds = ["I_LocalFaction ottoman"],
        ops = [
            { op = "event", name = "SAFAVIDS_RISING2", title = "Safavids Rising2", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "safavids_rising3",
        turn = 221,
        conds = ["I_LocalFaction ottoman"],
        ops = [
            { op = "event", name = "SAFAVIDS_RISING3", title = "Safavids Rising3", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "safavids_rising4",
        turn = 225,
        conds = ["I_LocalFaction ottoman"],
        ops = [
            { op = "event", name = "SAFAVIDS_RISING4", title = "Safavids Rising4", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "safavids_rising5",
        turn = 237,
        conds = ["I_LocalFaction ottoman"],
        ops = [
            { op = "event", name = "SAFAVIDS_RISING5", title = "Safavids Rising5", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "safavids_rising6",
        turn = 241,
        conds = ["I_LocalFaction ottoman"],
        ops = [
            { op = "event", name = "SAFAVIDS_RISING6", title = "Safavids Rising6", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "safavids_rising7",
        turn = 249,
        conds = ["I_LocalFaction ottoman"],
        ops = [
            { op = "event", name = "SAFAVIDS_RISING7", title = "Safavids Rising7", body = "The chronicle records the event.", choice = false, factions = null },
        ],
    },
    {
        key = "paolo_orsini1",
        turn = 64,
        conds = ["I_NumberOfSettlements papal_states > 0"],
        ops = [
            { op = "army", faction = "papal_states", subFaction = null, name = "Paolo Orsini", type = "named character", age = 16, x = 131, y = 282, label = "Paolo_Orsini1", portrait = "roman_lord4", family = false, traits = [["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["Bloodthirsty", 1], ["Military_Edu", 1], ["Energetic", 1], ["TacticalSkill", 1], ["MilitaryInclination", 1], ["Disloyal", 2], ["House_Papal_States_1_Orsini_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 4]], units = [["Condottieri Heavy Cavalry", 1, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Paolo_Orsini1 House_Papal_States_1_Orsini" },
        ],
    },
    {
        key = "giulio_orsini1",
        turn = 70,
        conds = ["I_NumberOfSettlements papal_states > 0"],
        ops = [
            { op = "army", faction = "papal_states", subFaction = null, name = "Giulio Orsini", type = "named character", age = 16, x = 131, y = 282, label = "Giulio_Orsini1", portrait = "roman_lord4", family = false, traits = [["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Drink", 1], ["Military_Edu", 1], ["Energetic", 1], ["TacticalSkill", 1], ["MilitaryInclination", 1], ["House_Papal_States_1_Orsini_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 4]], units = [["Condottieri Heavy Cavalry", 1, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Giulio_Orsini1 House_Papal_States_1_Orsini" },
        ],
    },
    {
        key = "antonello_savelli1",
        turn = 65,
        conds = ["I_NumberOfSettlements papal_states > 0"],
        ops = [
            { op = "army", faction = "papal_states", subFaction = null, name = "Antonello Savelli", type = "named character", age = 16, x = 131, y = 282, label = "Antonello_Savelli1", portrait = "roman_lord5", family = false, traits = [["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["NaturalMilitarySkill", 1], ["Military_Edu", 1], ["Energetic", 1], ["LogisticalSkill", 1], ["MilitaryInclination", 1], ["Gregarious", 1], ["House_Papal_States_3_Savelli_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 3]], units = [["Condottieri Heavy Cavalry", 1, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Antonello_Savelli1 House_Papal_States_3_Savelli" },
        ],
    },
    {
        key = "prospero_colonna1",
        turn = 72,
        conds = ["I_NumberOfSettlements papal_states > 0", "not I_LocalFaction austria", "not I_LocalFaction trinacria"],
        ops = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Prospero Colonna", type = "named character", age = 16, x = 131, y = 282, label = "Prospero_Colonna1", portrait = "Prospero_Colonna", family = false, traits = [["Biography_Prospero_Colonna", 1], ["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["ghibellin", 2], ["NaturalMilitarySkill", 3], ["Military_Edu", 2], ["Liar", 1], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["Brave", 1], ["House_Papal_States_2_Colonna_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 6]], units = [["Condottieri Heavy Cavalry", 2, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Prospero_Colonna1 House_Papal_States_2_Colonna" },
        ],
    },
    {
        key = "marcantonio_colonna1",
        turn = 176,
        conds = ["I_NumberOfSettlements papal_states > 0"],
        ops = [
            { op = "army", faction = "papal_states", subFaction = null, name = "Marcantonio Colonna", type = "named character", age = 16, x = 131, y = 282, label = "Marcantonio_Colonna1", portrait = "Marcantonio_Colonna", family = false, traits = [["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["ghibellin", 2], ["NaturalMilitarySkill", 1], ["Military_Edu", 2], ["Brave", 1], ["TacticalSkill", 2], ["MilitaryInclination", 1], ["Gregarious", 1], ["House_Papal_States_2_Colonna_t", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 5], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 2, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Marcantonio_Colonna1 House_Papal_States_2_Colonna" },
        ],
    },
    {
        key = "cesare_borgia_rising",
        turn = 200,
        conds = ["not I_LocalFaction florence", "not I_LocalFaction ferrara", "not I_LocalFaction trinacria"],
        ops = [
            { op = "event", name = "CESARE_BORGIA_RISING", title = "Cesare Borgia Rising", body = "Cesare Borgia has come of age and taken the field for papal_states.", choice = false, factions = null },
            { op = "cmd", cmd = "add_money", via = "script", args = "papal_states 10000" },
            { op = "army", faction = "papal_states", subFaction = null, name = "Cesare Borgia", type = "named character", age = 23, x = 131, y = 282, label = "Cesare_Borgia1", portrait = "Cesare_Borgia", family = false, traits = [["Biography_Cesare_Borgia", 1], ["Ethnic_Aragonese", 1], ["BastardSon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["Intelligent", 3], ["Energetic", 4], ["GoodCommander", 1], ["DeceiverVirtue", 2], ["PoliticsSkill", 2], ["Western_Edu", 3], ["Bloodthirsty", 1], ["GoodRiskyAttacker", 1], ["BattleDread", 2], ["Gregarious", 3], ["GoodAdministrator", 2], ["Drink", 1], ["StrategyDread", 2], ["PublicFaith", 1], ["Near_Loyalty", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Late Italian Bodyguard", 2, 1, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 duke_of_romagna" },
            { op = "unit", args = "Cesare_Borgia1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Swiss Mercenary Halberdiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Swiss Mercenary Pikemen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Sienese Pavise Crossbowmen, num 3, exp 2, arm 0, wep 0" },
        ],
    },
    {
        key = "girolamo_riario1",
        turn = 37,
        conds = ["I_NumberOfSettlements papal_states > 0", "not I_LocalFaction florence"],
        ops = [
            { op = "army", faction = "papal_states", subFaction = null, name = "Girolamo", type = "named character", age = 16, x = 131, y = 282, label = "Girolamo_Riario1", portrait = "Girolamo_Riario", family = false, traits = [["Biography_Girolamo_Riario", 1], ["Ethnic_Ligurian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Intelligent", 2], ["DeceiverVirtue", 2], ["AssassinMaster", 1], ["PoliticsSkill", 2], ["Western_Edu", 1], ["Bloodthirsty", 1], ["GoodRiskyAttacker", 1], ["Gregarious", 2], ["GoodAdministrator", 2], ["Drink", 1], ["StrategyDread", 2], ["PublicFaith", 1], ["Near_Loyalty", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2], ["Wantschool", 32]], units = [["Late Italian Bodyguard", 1, 0, 1]] },
        ],
    },
    {
        key = "giovanni_rovere1",
        turn = 92,
        conds = null,
        ops = [
            { op = "cmd", cmd = "add_money", via = "script", args = "papal_states 12000" },
            { op = "army", faction = "papal_states", subFaction = null, name = "Giovanni", type = "named character", age = 16, x = 131, y = 282, label = "Giovanni_Rovere1", portrait = "Giovanni_Rovere", family = false, traits = [["Biography_Giovanni_Rovere", 1], ["LoyaltyStarter", 1], ["Ethnic_Ligurian", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["NaturalMilitarySkill", 2], ["Military_Edu", 2], ["Brave", 1], ["Loyal", 2], ["TacticalSkill", 2], ["MilitaryInclination", 1], ["Gregarious", 1], ["Aesthetic", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 5], ["Loyalty_Bonus", 2]], units = [["Late Italian Bodyguard", 1, 0, 1]] },
            { op = "unit", args = "Giovanni_Rovere1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Rovere1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Rovere1, Swiss Mercenary Halberdiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Rovere1, Swiss Mercenary Pikemen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Rovere1, Sienese Pavise Crossbowmen, num 3, exp 2, arm 0, wep 0" },
        ],
    },
    {
        key = "guidobaldo_montefeltro_rising",
        turn = 152,
        conds = ["not I_EventCounter scripted_events_disabled > 0"],
        ops = [
            { op = "event", name = "GUIDOBALDO_MONTEFELTRO_RISING", title = "Guidobaldo Montefeltro Rising", body = "Guidobaldo has come of age and taken the field for slave.", choice = false, factions = ["venice", "genoa", "milan", "ferrara", "florence", "trinacria"] },
            { op = "army", faction = "slave", subFaction = null, name = "Guidobaldo", type = "named character", age = 16, x = 131, y = 316, label = "Guidobaldo_Montefeltro1", portrait = "Guidobaldo_Montefeltro", family = false, traits = [["Biography_Guidobaldo_Montefeltro", 1], ["LoyaltyStarter", 1], ["Ethnic_Romagnol", 1], ["Infertile", 2], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["Condottiere_Leader", 1], ["NaturalMilitarySkill", 2], ["BattleChivalry", 2], ["Intelligent", 1], ["Brave", 1], ["Gregarious", 2], ["Cultured", 2], ["GoodBuilder", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 2], ["Wantschool", 32], ["Condottieri_lvl", 1]], units = [["Late Italian Bodyguard", 1, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Guidobaldo_Montefeltro1 duke_of_urbino" },
            { op = "unit", args = "Guidobaldo_Montefeltro1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Guidobaldo_Montefeltro1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guidobaldo_Montefeltro1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guidobaldo_Montefeltro1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guidobaldo_Montefeltro1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guidobaldo_Montefeltro1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guidobaldo_Montefeltro1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guidobaldo_Montefeltro1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guidobaldo_Montefeltro1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
        ],
    },
    {
        key = "turn152",
        turn = 152,
        conds = ["not I_EventCounter scripted_events_disabled > 0", "not I_SettlementOwner Urbino = slave", "not I_SettlementUnderSiege Urbino"],
        ops = [
            { op = "cmd", cmd = "siege_settlement", via = "script", args = "Guidobaldo_Montefeltro1, Urbino, maintain" },
        ],
    },
    {
        key = "francesco_della_rovere_rising",
        turn = 240,
        conds = ["not I_EventCounter scripted_events_disabled > 0"],
        ops = [
            { op = "event", name = "FRANCESCO_DELLA_ROVERE_RISING", title = "Francesco Della Rovere Rising", body = "Francesco has come of age and taken the field for slave.", choice = false, factions = ["venice", "genoa", "milan", "ferrara", "florence", "trinacria", "austria", "switzerland", "bavaria", "wurttemberg", "ragusa"] },
            { op = "army", faction = "slave", subFaction = null, name = "Francesco", type = "named character", age = 18, x = 131, y = 316, label = "Francesco_della_Rovere1", portrait = "Francesco_della_Rovere", family = false, traits = [["Biography_Francesco_della_Rovere", 1], ["LoyaltyStarter", 1], ["Ethnic_Ligurian", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["NaturalMilitarySkill", 2], ["BattleDread", 2], ["CaptorDread", 2], ["Intelligent", 1], ["Brave", 1], ["Gregarious", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["MilitaryInclination", 1], ["Military_Edu", 2], ["Wantschool", 32], ["Condottieri_lvl", 1]], units = [["Late Italian Bodyguard", 2, 1, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Francesco_della_Rovere1 duke_of_urbino" },
            { op = "unit", args = "Francesco_della_Rovere1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Francesco_della_Rovere1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_della_Rovere1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_della_Rovere1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_della_Rovere1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_della_Rovere1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_della_Rovere1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_della_Rovere1, NE Basilisk, num 2, exp 2, arm 0, wep 0" },
        ],
    },
    {
        key = "turn240",
        turn = 240,
        conds = ["not I_EventCounter scripted_events_disabled > 0", "not I_SettlementOwner Urbino = slave", "not I_SettlementUnderSiege Urbino"],
        ops = [
            { op = "cmd", cmd = "siege_settlement", via = "script", args = "Francesco_della_Rovere1, Urbino, maintain" },
        ],
    },
    {
        key = "orlandi_rebellion",
        turn = 185,
        conds = ["not I_EventCounter scripted_events_disabled > 0"],
        ops = [
            { op = "event", name = "ORLANDI_REBELLION", title = "Orlandi Rebellion", body = "Simon has come of age and taken the field for slave.", choice = false, factions = ["venice", "genoa", "milan", "ferrara", "florence", "trinacria", "austria", "switzerland", "bavaria", "wurttemberg", "ragusa"] },
            { op = "army", faction = "slave", subFaction = null, name = "Simon", type = "named character", age = 40, x = 101, y = 316, label = "Simon_Orlandi1", portrait = null, family = false, traits = [["Biography_Simon_Orlandi", 1], ["LoyaltyStarter", 1], ["Ethnic_Pisan", 1], ["ReligionStarter", 1], ["InspiringSpeaker", 2], ["Brave", 3], ["Gregarious", 2], ["Intelligent", 2], ["StrategyChivalry", 2], ["GoodAdministrator", 2], ["Western_Edu", 2], ["StrategicSkill", 2], ["GovernorInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Condottieri_lvl", 1]], units = [["Late Italian Bodyguard", 3, 0, 1]] },
            { op = "unit", args = "Simon_Orlandi1, Signori Noble Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Simon_Orlandi1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Simon_Orlandi1, Provisionati Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Simon_Orlandi1, French Spearmen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Simon_Orlandi1, Provisionati Ronconieri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Simon_Orlandi1, Rotulari, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Simon_Orlandi1, Pisan Archers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Simon_Orlandi1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Simon_Orlandi1, NE Basilisk, num 2, exp 2, arm 0, wep 0" },
        ],
    },
    {
        key = "turn186",
        turn = 186,
        conds = ["I_CharacterExists Simon_Orlandi1", "not I_SettlementOwner Pisa = slave", "not I_SettlementUnderSiege Pisa"],
        ops = [
            { op = "cmd", cmd = "siege_settlement", via = "script", args = "Simon_Orlandi1, Pisa, maintain" },
        ],
    },
    // mamluk rework (2026-12-13): 'Abid al-Bunduqiyya raised 1496, paid off 1498 (PDF D1-10)
    {
        key = "abid_al_bunduqiyya_raised",
        turn = 192,
        conds = ["I_SettlementOwner Cairo = mamluks"],
        ops = [
            { op = "event", name = "ABID_AL_BUNDUQIYYA", title = "The 'Abid al-Bunduqiyya", body = "Slave arquebusiers have been enrolled in the citadel of Cairo.", choice = false, factions = ["mamluks"] },
            { op = "unit", args = "Cairo, Abid al-Bunduqiyya, num 2, exp 0, arm 0, wep 0" },
        ],
    },
    {
        key = "abid_al_bunduqiyya_disbanded",
        turn = 200,
        conds = ["I_SettlementOwner Cairo = mamluks"],
        ops = [
            { op = "event", name = "ABID_DISBANDED", title = "The 'Abid al-Bunduqiyya paid off", body = "The corps of slave arquebusiers is dismissed and its arms returned to the armoury.", choice = false, factions = ["mamluks"] },
            { op = "console", cmd = "remove_units", args = "Cairo \"Abid al-Bunduqiyya\" 2" },
        ],
    },
]
// ---- machinery ----------------------------------------------------------------------------------------

local function log(msg) { println("historical heroes: " + msg) }

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

// done counters: set after an entry ran. Entries with a popup seed from the old historic-event
// counters, so a save that already saw the campaign_script block fire does not run it twice.
local function alreadyDone(c, entry) {
    if (counter(c, PREFIX + entry.key) > 0)
        return true
    foreach (op in entry.ops) {
        if (op.op == "event" && counter(c, op.name) > 0) {
            c.setEventCounter(PREFIX + entry.key, 1)
            return true
        }
    }
    return false
}

local function condHolds(cond) {
    return ::legacy.cond(::game.campaign(), cond)
}

// raise the popup, house style: only the named factions that are alive, popup suppressed when
// the mod's kill switch is set (the counter is still written), no-faction events go local.
// The popup itself rides the engine's own historic_event command, so the scroll resolves the
// <name>_TITLE / <name>_BODY descriptions out of historic_events.txt exactly as the old
// campaign_script blocks did - the entry's title/body is only the fallback (LITERAL_EVENTS
// names and a refused command raise it as literal text instead).
local LITERAL_EVENTS = {
    [ "GIULIANO_MEDICI_RISING2" ] = true,     // no table entry of its own
}

local function raiseEvent(c, op) {
    local ids = []
    local names = []
    if (op.factions != null) {
        foreach (n in op.factions) {
            local f = null
            try { f = c.factionByName(n) } catch (_e) {}
            if (f != null && f.valid) {
                ids.append(f.id)
                names.append(n)
            }
        }
    }
    else {
        ids.append(::game.localFactionId())
        local lf = null
        try { lf = ::game.localFaction() } catch (_e) {}
        if (lf != null && lf.valid)
            names.append(lf.name)
    }
    if (ids.len() == 0) {
        c.setEventCounter(op.name, 1)     // nobody alive to see it; counter still set
        return
    }
    if (counter(c, POPUPS_OFF) > 0) {
        c.setEventCounter(op.name, 1)     // popups off; counter still set
        return
    }
    if (!(op.name in LITERAL_EVENTS)) {
        local list = ""
        local ok = true
        foreach (n in names) {
            if (n == "") { ok = false; break }
            list = list + (list == "" ? "" : ", ") + n
        }
        if (ok && ::game.runScriptCommand("historic_event", op.name + " factions { " + list + ", }"))
            return
        log("event: " + op.name + " raised with the template text (the historic_event bridge said no)")
    }
    c.raiseEvent(op.name, op.title, op.body, op.choice, -1, -1, ids)
}

local CHAR_TYPE = {
    ["named character"] = ::Enum.CharacterType.namedCharacter,
    general = ::Enum.CharacterType.general,
    admiral = ::Enum.CharacterType.admiral,
}

// Father resolution for the family spawns: script label first (a descr_strat label or a
// module-spawned one), then a scan of the faction's records by fullName. A dead father record
// is fine - the family tree keeps the dead, so posthumous attachment still draws the lineage.
local function findRecord(f, ref) {
    local r = null
    try { r = f.findCharacterByLabel(ref) } catch (_e) {}
    if (r != null && r.valid)
        return r
    local i = 0
    for (;;) {
        local cr = null
        try { cr = f.characterRecord(i) } catch (_e) { break }
        if (cr == null)
            break
        if (cr.valid && cr.fullName == ref)
            return cr
        i++
    }
    return null
}

// spawn_army, rebuilt: the first unit is the bodyguard (spawnArmy's own unit), the rest are
// added with army.createUnit; traits go on the leader's record; the label (if any) is kept for
// later ops (create_unit / give_trait by label)
local function spawnArmyOp(c, op, ctx) {
    local f = null
    try { f = c.factionByName(op.faction) } catch (_e) {}
    if (f == null || !f.valid) {
        log("army: faction " + op.faction + " not found, spawn skipped")
        return
    }
    // Guard: spawning an army for a dead faction silently resurrects it
    // (FACTION::spawned_army_resurrect_faction), and a resurrected faction with no
    // settlement is killed off again the same turn - leaking the spawn label and
    // poisoning the comeback monitors that own resurrection. Hero risings are for
    // living factions only. deadStatus: 0 = ALIVE, >0 = any dead state.
    local dead = 0
    try { dead = f.deadStatus } catch (_e) {}
    if (dead > 0) {
        if (op.label != null)
            ctx.skipped[op.label] <- true
        log("army: faction " + op.faction + " is dead (status " + dead + "), spawn of " + op.name + " skipped")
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
    if (op.units.len() > 0)
        unitIndex = ::units.indexOf(op.units[0][0])
    if (unitIndex < 0 && op.units.len() > 0)
        log("army: bodyguard unit " + op.units[0][0] + " unknown to export_descr_unit")
    if (op.units.len() > 0) {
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
    foreach (tr in op.traits) {
        if (!rec.addTrait(tr[0], tr[1]))
            log("army: trait not applied - " + tr[0] + " " + tr[1] + " on " + op.name)
    }
    if ("father" in op) {
        local ff = f
        if ("fatherFaction" in op) {
            local fff = null
            try { fff = c.factionByName(op.fatherFaction) } catch (_e) {}
            if (fff != null && fff.valid)
                ff = fff
        }
        local fr = findRecord(ff, op.father)
        if (fr == null || !fr.valid) {
            log("army: father " + op.father + " not found, " + op.name + " keeps the auto-placed father")
        }
        else {
            rec.parent = fr
            local back = rec.parent
            if (back == null || !back.valid || back.index != fr.index)
                log("army: re-parent refused - " + op.name + " onto " + op.father)
            else
                log("army: " + op.name + " attached to father " + op.father)
        }
    }
    for (local i = 1; i < op.units.len(); i++) {
        local u = op.units[i]
        if (army.createUnit(u[0], u[1], u[2], u[3], -1) == null)
            log("army: unit not created - " + u[0] + " on " + op.name)
    }
    if (op.label != null)
        ctx.labels[op.label] <- army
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

// When an army spawn was skipped (dead faction), the label-referencing follow-up ops in the
// same entry (create_unit / give_trait / give_ancillary / kill_character by label) would only
// log "character not found" noise - skip them quietly.
local function firstToken(s) {
    local t = ""
    foreach (ch in s) {
        if (ch == ',' || ch == ' ' || ch == '\t')
            break
        t += ch.tochar()
    }
    return t
}

local function onSkippedLabel(ctx, args) {
    if (typeof args != "string")
        return false
    local t = firstToken(args)
    return t != "" && (t in ctx.skipped)
}

local function runOp(c, op, ctx) {
    if (op.op == "event") {
        raiseEvent(c, op)
    }
    else if (op.op == "army") {
        spawnArmyOp(c, op, ctx)
    }
    else if (op.op == "agent" || op.op == "unit") {
        if (op.op == "unit" && onSkippedLabel(ctx, op.args)) {
            log("unit: spawn was skipped, create_unit skipped - " + op.args)
            return
        }
        runCmd({ cmd = op.op == "agent" ? "spawn_character" : "create_unit",
                 via = "script", args = op.args })
    }
    else if (op.op == "console") {
        if (onSkippedLabel(ctx, op.args)) {
            log("console: spawn was skipped, " + op.cmd + " skipped - " + op.args)
            return
        }
        ::game.runConsoleCommand(op.cmd, op.args)
    }
    else if (op.op == "cmd") {
        if (onSkippedLabel(ctx, op.args)) {
            log("cmd: spawn was skipped, " + op.cmd + " skipped - " + op.args)
            return
        }
        runCmd(op)
    }
    else if (op.op == "camera") {
        ::game.runScriptCommand(op.cmd, op.args)
    }
    else if (op.op == "counter") {
        c.setEventCounter(op.name, op.value)
    }
    else {
        log("unknown op - " + op.op)
    }
}

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        if (f.id != ::game.localFactionId()) return      // the old monitor was FactionIsLocal
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber
        foreach (entry in ENTRIES) {
            if (turn != entry.turn) continue              // exact turn, never retried
            if (alreadyDone(c, entry)) continue
            local ok = true
            if (entry.conds != null)
                foreach (cond in entry.conds)
                    if (!condHolds(cond)) { ok = false; break }
            if (!ok) continue                           // the turn passes unrewarded, as before
            local ctx = { labels = {}, skipped = {} }
            foreach (op in entry.ops)
                runOp(c, op, ctx)
            c.setEventCounter(PREFIX + entry.key, 1)
            log(entry.key + " ran (turn " + turn + ")")
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// Console handle: EX.histHeroes.report() prints every entry still pending for turns <= now
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.histHeroes <- {
    report = function() {
        local c = ::game.campaign()
        if (c == null) {
            log("no campaign open")
            return
        }
        local shown = 0
        foreach (entry in ENTRIES) {
            if (entry.turn > c.turnNumber) continue
            if (counter(c, PREFIX + entry.key) > 0) continue
            println("  pending: " + entry.key + " (turn " + entry.turn + ", now " + c.turnNumber + ")")
            shown++
        }
        println("historical heroes: " + shown + " pending entries at or before turn " + c.turnNumber)
    },
}

println("historical heroes: ready (" + ENTRIES.len() + " entries, first " + ENTRIES[0].key
    + " turn " + ENTRIES[0].turn + ", last " + ENTRIES[ENTRIES.len() - 1].key
    + " turn " + ENTRIES[ENTRIES.len() - 1].turn + ")")
