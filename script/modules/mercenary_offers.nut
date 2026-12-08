// Mercenary offers (ported out of campaign_script.txt 8 Dec 2026).
//
// The fixed-date company offers of the old mercenary script: 77 turn-gated choice events
// (the condotta captains, the Black Army musters, the Greek stratiotai, the Swiss and Swabian
// bands, Orban's guns and the rest), rebuilt on the house API. Each is a once-only offer to
// one faction at one exact turn, faithful to the old terminate_monitor monitors.
//
// How it works:
//   - an entry fires at its faction's FactionTurnStart when the campaign turn is exactly
//     entry.turn, its faction is human-controlled, and entry.conds (monitor- and turn-level
//     'and' lines, evaluated verbatim) all hold
//   - the guards of the old monitors are kept one for one: a faction that is AI-controlled,
//     or the mod's scripted_events_disabled counter, terminates the old monitor for good - the
//     entry is marked done without firing, from the first faction turn on
//   - firing runs entry.pre (the conditional cleanup kills before some offers), raises the
//     choice popup, and sets a pending counter; the accept/decline counters are NOT reset
//     first, exactly as the old script relied on them starting at 0
//   - at the NEXT FactionTurnStart of any faction the answer is read: accepted runs the
//     accept ops (the army, its reinforcements, the price through add_money, the camera),
//     declined runs the decline ops (usually the HE_TRAITOR_* popup and the same company
//     spawning under 'slave' with a sub_faction). The answer counters are then left as they
//     are - the old script never reset them either, and the NICOLA_MONFORTE_OFFER follow-up
//     in campaign_script.txt still reads the declined counter afterwards
//   - the choice resolves one turn transition later than the old while-loop pause (the house
//     rule: a Squirrel handler never blocks the turn); everything else is the same turn
//
// Deliberate differences to the campaign_script monitors:
//   - raiseEvent takes literal title/body strings (the old popups showed raw keys where
//     event_strings.txt had no entry); the texts below are generated templates, edit freely
//   - the popup goes to the offered faction only, suppressed when scripted_events_disabled is
//     set (in which case the entry is marked done without firing, as the old guard did)
//   - the BLACK_ARMY_MERCS2 re-offer quirk is kept: the old turn-124 block re-used the turn-96
//     event name, so a player who accepted at 96 pays again at 124 without being asked - the
//     stale accepted counter resolves the re-offer the same way here
//   - two lines the old parser tolerated are kept verbatim through runScriptCommand: the
//     turn-76 ferrara create_unit with its missing comma, and Giovanni Giustiniani's faction-
//     less add_money (which bills the local treasury, as the console command did)
//   - direction / battle_model on spawn_army lines are not ported (cosmetic only)
//
// Moved 8 Dec 2026 to script/modules/random_mercenary_offers.nut (this file keeps only
// the fixed-date offers):
//   - the 56 random-gated offers (I_EventCounter mercenary_companies = N rolls, random_name
//     captains) and the slave turn-end counter roller that feeds them
//   - the Imperial Army offers (CharacterTurnStart Trait Holy_Roman_Emperor, recurring),
//     including the duplicated 'Impacts' monitor set and its bohemia offers
//   - Orban's one-shot gun offer
//
// Left in campaign_script.txt on purpose (pointer comments at the old sites):
//   - the Sigismondo Malatesta career saga and the two Transgression monitors
//   - the turn-0 send_character_off_map cleanups and the turn-52 Sigismondo-in-Greece block
//
// Saves from before the move: an entry whose old monitor already fired is seeded done from
// the old event counters (the popup or its _accepted/_declined answer set one of them).
//
// Lives at <mod>/script/modules/mercenary_offers.nut. Deploy together with the stripped
// campaign_script.txt from this repository: both sides firing would double every offer.

const DONE = "mo_done_"           // done counters, saved with the campaign
const PENDING = "mo_pending_"      // offer standing, saved with the campaign
const POPUPS_OFF = "scripted_events_disabled"

// ---- the offers ------------------------------------------------------------------------------

local OFFERS = [
    {
        key = "pitigliano_mercenaries_offer_t60_trinacria",
        faction = "trinacria",
        turn = 60,
        conds = null,
        event = { name = "PITIGLIANO_MERCENARIES_OFFER", title = "Pitigliano Mercenaries Offer",
                 body = "Niccolo and his company are between contracts and offer their swords to trinacria. The price of the contract is 10000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Niccolo", type = "named character", age = 21, x = 150, y = 261, label = "Pitigliano1", portrait = "Pitigliano", family = false, traits = [["Biography_Pitigliano", 1], ["Ethnic_Toscan", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Pitigliano1 mercenary_captain" },
            { op = "unit", args = "Pitigliano1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Pitigliano1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 269" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Niccolo", type = "named character", age = 21, x = 150, y = 261, label = "Pitigliano1", portrait = "Pitigliano", family = false, traits = [["Biography_Pitigliano", 1], ["Ethnic_Toscan", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Pitigliano1 mercenary_captain" },
            { op = "unit", args = "Pitigliano1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Pitigliano1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, NE Mortar, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 269" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "pitigliano_mercenaries_offer_t100_florence",
        faction = "florence",
        turn = 100,
        conds = null,
        event = { name = "PITIGLIANO_MERCENARIES_OFFER", title = "Pitigliano Mercenaries Offer",
                 body = "Niccolo and his company are between contracts and offer their swords to florence. The price of the contract is 10000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Niccolo", type = "named character", age = 31, x = 108, y = 322, label = "Pitigliano1", portrait = "Pitigliano", family = false, traits = [["Biography_Pitigliano", 1], ["Ethnic_Toscan", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Pitigliano1 mercenary_captain" },
            { op = "unit", args = "Pitigliano1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Pitigliano1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "104, 330" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Niccolo", type = "named character", age = 31, x = 108, y = 322, label = "Pitigliano1", portrait = "Pitigliano", family = false, traits = [["Biography_Pitigliano", 1], ["Ethnic_Toscan", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Pitigliano1 mercenary_captain" },
            { op = "unit", args = "Pitigliano1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Pitigliano1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, NE Mortar, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "104, 330" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "pitigliano_mercenaries_offer_t188_venice",
        faction = "venice",
        turn = 188,
        conds = null,
        event = { name = "PITIGLIANO_MERCENARIES_OFFER", title = "Pitigliano Mercenaries Offer",
                 body = "Niccolo and his company are between contracts and offer their swords to venice. The price of the contract is 10000 florins.", factions = ["venice"] },
        pre = [],
        accept = [
            { op = "army", faction = "venice", subFaction = null, name = "Niccolo", type = "named character", age = 53, x = 130, y = 351, label = "Pitigliano1", portrait = "Pitigliano", family = false, traits = [["Biography_Pitigliano", 1], ["Ethnic_Toscan", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 2], ["BattleDread", 2], ["GoodCommander", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Pitigliano1 mercenary_captain" },
            { op = "unit", args = "Pitigliano1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Pitigliano1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "venice -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 359" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["venice"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Niccolo", type = "named character", age = 53, x = 130, y = 351, label = "Pitigliano1", portrait = "Pitigliano", family = false, traits = [["Biography_Pitigliano", 1], ["Ethnic_Toscan", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 2], ["BattleDread", 2], ["GoodCommander", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Pitigliano1 mercenary_captain" },
            { op = "unit", args = "Pitigliano1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Pitigliano1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, NE Mortar, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Pitigliano1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 359" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "gonzaga_mercenaries_offer_t164_venice",
        faction = "venice",
        turn = 164,
        conds = null,
        event = { name = "GONZAGA_MERCENARIES_OFFER", title = "Gonzaga Mercenaries Offer",
                 body = "Francesco and his company are between contracts and offer their swords to venice. The price of the contract is 10000 florins.", factions = ["venice"] },
        pre = [],
        accept = [
            { op = "army", faction = "venice", subFaction = null, name = "Francesco", type = "named character", age = 23, x = 130, y = 351, label = "Francesco_Gonzaga1", portrait = "Francesco_Gonzaga", family = false, traits = [["Biography_Francesco_Gonzaga", 1], ["Ethnic_Lombard", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["LogisticalSkill", 2], ["BattleDread", 2], ["Girls", 2], ["Cultured", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 3]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Francesco_Gonzaga1 mercenary_captain" },
            { op = "unit", args = "Francesco_Gonzaga1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "venice -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 359" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["venice"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Francesco", type = "named character", age = 23, x = 130, y = 351, label = "Francesco_Gonzaga1", portrait = "Francesco_Gonzaga", family = false, traits = [["Biography_Francesco_Gonzaga", 1], ["Ethnic_Lombard", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["LogisticalSkill", 2], ["BattleDread", 2], ["Girls", 2], ["Cultured", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 3], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Francesco_Gonzaga1 mercenary_captain" },
            { op = "unit", args = "Francesco_Gonzaga1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, NE Mortar, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 359" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "gonzaga_mercenaries_offer_t216_milan",
        faction = "milan",
        turn = 216,
        conds = null,
        event = { name = "GONZAGA_MERCENARIES_OFFER", title = "Gonzaga Mercenaries Offer",
                 body = "Francesco and his company are between contracts and offer their swords to milan. The price of the contract is 10000 florins.", factions = ["milan"] },
        pre = [],
        accept = [
            { op = "army", faction = "milan", subFaction = null, name = "Francesco", type = "named character", age = 36, x = 89, y = 351, label = "Francesco_Gonzaga1", portrait = "Francesco_Gonzaga", family = false, traits = [["Biography_Francesco_Gonzaga", 1], ["Ethnic_Lombard", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["LogisticalSkill", 2], ["BattleDread", 2], ["Girls", 2], ["Cultured", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 3]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Francesco_Gonzaga1 mercenary_captain" },
            { op = "unit", args = "Francesco_Gonzaga1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "milan -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 359" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["milan"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Francesco", type = "named character", age = 36, x = 89, y = 351, label = "Francesco_Gonzaga1", portrait = "Francesco_Gonzaga", family = false, traits = [["Biography_Francesco_Gonzaga", 1], ["Ethnic_Lombard", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["LogisticalSkill", 2], ["BattleDread", 2], ["Girls", 2], ["Cultured", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 3], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Francesco_Gonzaga1 mercenary_captain" },
            { op = "unit", args = "Francesco_Gonzaga1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, NE Mortar, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Francesco_Gonzaga1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 359" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "montferrato_mercenaries_offer_t28_milan",
        faction = "milan",
        turn = 28,
        conds = null,
        event = { name = "MONTFERRATO_MERCENARIES_OFFER", title = "Montferrato Mercenaries Offer",
                 body = "Guglielmo and his company are between contracts and offer their swords to milan. The price of the contract is 5000 florins.", factions = ["milan"] },
        pre = [],
        accept = [
            { op = "army", faction = "milan", subFaction = null, name = "Guglielmo", type = "named character", age = 35, x = 84, y = 354, label = "Guglielmo_Montferrato1", portrait = "Guglielmo_Montferrato", family = false, traits = [["Biography_Guglielmo_Montferrato", 1], ["ReligionStarter", 1], ["Ethnic_Greek", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["Loyal", 2], ["Energetic", 2], ["GoodAdministrator", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Guglielmo_Montferrato1 mercenary_captain" },
            { op = "unit", args = "Guglielmo_Montferrato1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Guglielmo_Montferrato1, Condotta Pikemen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "milan -5000" },
            { op = "camera", cmd = "move_strat_camera", args = "80, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["milan"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Guglielmo", type = "named character", age = 35, x = 84, y = 354, label = "Guglielmo_Montferrato1", portrait = "Guglielmo_Montferrato", family = false, traits = [["Biography_Guglielmo_Montferrato", 1], ["Ethnic_Greek", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["Loyal", 2], ["Energetic", 2], ["GoodAdministrator", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Guglielmo_Montferrato1 mercenary_captain" },
            { op = "unit", args = "Guglielmo_Montferrato1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Guglielmo_Montferrato1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guglielmo_Montferrato1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guglielmo_Montferrato1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guglielmo_Montferrato1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guglielmo_Montferrato1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Guglielmo_Montferrato1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "80, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "malatesta_mercenaries_offer_t128_florence",
        faction = "florence",
        turn = 128,
        conds = null,
        event = { name = "MALATESTA_MERCENARIES_OFFER", title = "Malatesta Mercenaries Offer",
                 body = "Roberto and his company are between contracts and offer their swords to florence. The price of the contract is 10000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Roberto", type = "named character", age = 38, x = 114, y = 324, label = "Roberto_Malatesta1", portrait = "Roberto_Malatesta", family = false, traits = [["Biography_Roberto_Malatesta", 1], ["Ethnic_Marche", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 2], ["BattleDread", 2], ["AssassinMaster", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 4]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Malatesta1 signore_of_rimini" },
            { op = "unit", args = "Roberto_Malatesta1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 332" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "florence", name = "Roberto", type = "named character", age = 38, x = 114, y = 324, label = "Roberto_Malatesta1", portrait = "Roberto_Malatesta", family = false, traits = [["Biography_Roberto_Malatesta", 1], ["Ethnic_Marche", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 2], ["BattleDread", 2], ["AssassinMaster", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Malatesta1 signore_of_rimini" },
            { op = "unit", args = "Roberto_Malatesta1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, NE Mortar, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 332" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "malatesta_mercenaries_offer_t140_venice",
        faction = "venice",
        turn = 140,
        conds = null,
        event = { name = "MALATESTA_MERCENARIES_OFFER", title = "Malatesta Mercenaries Offer",
                 body = "Roberto and his company are between contracts and offer their swords to venice. The price of the contract is 10000 florins.", factions = ["venice"] },
        pre = [],
        accept = [
            { op = "army", faction = "venice", subFaction = null, name = "Roberto", type = "named character", age = 41, x = 130, y = 352, label = "Roberto_Malatesta1", portrait = "Roberto_Malatesta", family = false, traits = [["Biography_Roberto_Malatesta", 1], ["Ethnic_Marche", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 2], ["BattleDread", 2], ["AssassinMaster", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 4]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Malatesta1 signore_of_rimini" },
            { op = "unit", args = "Roberto_Malatesta1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "venice -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 360" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["venice"] },
            { op = "army", faction = "slave", subFaction = "venice", name = "Roberto", type = "named character", age = 41, x = 130, y = 352, label = "Roberto_Malatesta1", portrait = "Roberto_Malatesta", family = false, traits = [["Biography_Roberto_Malatesta", 1], ["Ethnic_Marche", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 2], ["BattleDread", 2], ["AssassinMaster", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Malatesta1 signore_of_rimini" },
            { op = "unit", args = "Roberto_Malatesta1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, NE Mortar, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Malatesta1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 360" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bentivoglio_mercenaries_offer_t76_milan",
        faction = "milan",
        turn = 76,
        conds = null,
        event = { name = "BENTIVOGLIO_MERCENARIES_OFFER", title = "Bentivoglio Mercenaries Offer",
                 body = "Giovanni and his company are between contracts and offer their swords to milan. The price of the contract is 10000 florins.", factions = ["milan"] },
        pre = [],
        accept = [
            { op = "army", faction = "milan", subFaction = null, name = "Giovanni", type = "named character", age = 24, x = 89, y = 351, label = "Giovanni_Bentivoglio1", portrait = "Giovanni_Bentivoglio", family = false, traits = [["Biography_Giovanni_Bentivoglio", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["GoodCommander", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["StrategyDread", 2], ["Unjust", 2], ["EthnoDetermined", 1], ["GoodBuilder", 2], ["HaleAndHearty", 4], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bentivoglio1 signore_of_bologna" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "milan -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 359" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["milan"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Giovanni", type = "named character", age = 24, x = 89, y = 351, label = "Giovanni_Bentivoglio1", portrait = "Giovanni_Bentivoglio", family = false, traits = [["Biography_Giovanni_Bentivoglio", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleDread", 2], ["StrategyDread", 2], ["Unjust", 2], ["EthnoDetermined", 1], ["GoodBuilder", 2], ["HaleAndHearty", 4], ["Condottieri_lvl", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bentivoglio1 signore_of_bologna" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 359" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bentivoglio_mercenaries_offer_t76_florence",
        faction = "florence",
        turn = 76,
        conds = null,
        event = { name = "BENTIVOGLIO_MERCENARIES_OFFER", title = "Bentivoglio Mercenaries Offer",
                 body = "Giovanni and his company are between contracts and offer their swords to florence. The price of the contract is 10000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Giovanni", type = "named character", age = 24, x = 114, y = 324, label = "Giovanni_Bentivoglio1", portrait = "Giovanni_Bentivoglio", family = false, traits = [["Biography_Giovanni_Bentivoglio", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["GoodCommander", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["StrategyDread", 2], ["Unjust", 2], ["EthnoDetermined", 1], ["GoodBuilder", 2], ["HaleAndHearty", 4], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bentivoglio1 signore_of_bologna" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 332" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Giovanni", type = "named character", age = 24, x = 114, y = 324, label = "Giovanni_Bentivoglio1", portrait = "Giovanni_Bentivoglio", family = false, traits = [["Biography_Giovanni_Bentivoglio", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleDread", 2], ["StrategyDread", 2], ["Unjust", 2], ["EthnoDetermined", 1], ["GoodBuilder", 2], ["HaleAndHearty", 4], ["Condottieri_lvl", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bentivoglio1 signore_of_bologna" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 332" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bentivoglio_mercenaries_offer_t76_trinacria",
        faction = "trinacria",
        turn = 76,
        conds = null,
        event = { name = "BENTIVOGLIO_MERCENARIES_OFFER", title = "Bentivoglio Mercenaries Offer",
                 body = "Giovanni and his company are between contracts and offer their swords to trinacria. The price of the contract is 10000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Giovanni", type = "named character", age = 24, x = 150, y = 261, label = "Giovanni_Bentivoglio1", portrait = "Giovanni_Bentivoglio", family = false, traits = [["Biography_Giovanni_Bentivoglio", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["GoodCommander", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["StrategyDread", 2], ["Unjust", 2], ["EthnoDetermined", 1], ["GoodBuilder", 2], ["HaleAndHearty", 4], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bentivoglio1 signore_of_bologna" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 269" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Giovanni", type = "named character", age = 24, x = 150, y = 261, label = "Giovanni_Bentivoglio1", portrait = "Giovanni_Bentivoglio", family = false, traits = [["Biography_Giovanni_Bentivoglio", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleDread", 2], ["StrategyDread", 2], ["Unjust", 2], ["EthnoDetermined", 1], ["GoodBuilder", 2], ["HaleAndHearty", 4], ["Condottieri_lvl", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bentivoglio1 signore_of_bologna" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 269" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bentivoglio_mercenaries_offer_t76_ferrara",
        faction = "ferrara",
        turn = 76,
        conds = null,
        event = { name = "BENTIVOGLIO_MERCENARIES_OFFER", title = "Bentivoglio Mercenaries Offer",
                 body = "Giovanni and his company are between contracts and offer their swords to ferrara. The price of the contract is 10000 florins.", factions = ["ferrara"] },
        pre = [],
        accept = [
            { op = "army", faction = "ferrara", subFaction = null, name = "Giovanni", type = "named character", age = 24, x = 121, y = 338, label = "Giovanni_Bentivoglio1", portrait = "Giovanni_Bentivoglio", family = false, traits = [["Biography_Giovanni_Bentivoglio", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["GoodCommander", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["StrategyDread", 2], ["Unjust", 2], ["EthnoDetermined", 1], ["GoodBuilder", 2], ["HaleAndHearty", 4], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bentivoglio1 signore_of_bologna" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "ferrara -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "117, 346" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["ferrara"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Giovanni", type = "named character", age = 24, x = 121, y = 338, label = "Giovanni_Bentivoglio1", portrait = "Giovanni_Bentivoglio", family = false, traits = [["Biography_Giovanni_Bentivoglio", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleDread", 2], ["StrategyDread", 2], ["Unjust", 2], ["EthnoDetermined", 1], ["GoodBuilder", 2], ["HaleAndHearty", 4], ["Condottieri_lvl", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bentivoglio1 signore_of_bologna" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bentivoglio1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "117, 346" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "saluzzo_mercenaries_offer_t56_ferrara",
        faction = "ferrara",
        turn = 56,
        conds = null,
        event = { name = "SALUZZO_MERCENARIES_OFFER", title = "Saluzzo Mercenaries Offer",
                 body = "Ludovico and his company are between contracts and offer their swords to ferrara. The price of the contract is 10000 florins.", factions = ["ferrara"] },
        pre = [],
        accept = [
            { op = "army", faction = "ferrara", subFaction = null, name = "Ludovico", type = "named character", age = 25, x = 121, y = 338, label = "Ludovico_of_Saluzzo1", portrait = "Ludovico_of_Saluzzo", family = false, traits = [["Biography_Ludovico_of_Saluzzo", 1], ["LoyaltyStarter", 1], ["Ethnic_Occitan", 1], ["Condottiere_Leader", 1], ["guelpf", 2], ["GoodCommander", 1], ["Military_Edu", 2], ["Loyal", 1], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ludovico_of_Saluzzo1 mercenary_captain" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "ferrara -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "117, 346" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["ferrara"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Ludovico", type = "named character", age = 25, x = 121, y = 338, label = "Ludovico_of_Saluzzo1", portrait = "Ludovico_of_Saluzzo", family = false, traits = [["Biography_Ludovico_of_Saluzzo", 1], ["LoyaltyStarter", 1], ["Ethnic_Occitan", 1], ["Condottiere_Leader", 1], ["guelpf", 2], ["GoodCommander", 1], ["Military_Edu", 2], ["Loyal", 1], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1], ["Condottieri_lvl", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Ludovico_of_Saluzzo1 mercenary_captain" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Ludovico_of_Saluzzo1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "117, 346" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "vitelli_mercenaries_offer_t192_florence",
        faction = "florence",
        turn = 192,
        conds = null,
        event = { name = "VITELLI_MERCENARIES_OFFER", title = "Vitelli Mercenaries Offer",
                 body = "Vitelozzo and his company are between contracts and offer their swords to florence. The price of the contract is 10000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Vitelozzo", type = "named character", age = 38, x = 114, y = 317, label = "Vitelozzo_Vitelli1", portrait = "Vitelozzo_Vitelli", family = false, traits = [["Biography_Vitelozzo_Vitelli", 1], ["Ethnic_Umbrian", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["GoodInfantryGeneral", 2], ["Intelligent", 1], ["LogisticalSkill", 2], ["Energetic", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Vitelozzo_Vitelli1 captain_ordinance_ita" },
            { op = "unit", args = "Vitelozzo_Vitelli1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Vitelozzo_Vitelli1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Vitelozzo_Vitelli1, Rotulari, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 325" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "florence", name = "Vitelozzo", type = "named character", age = 38, x = 114, y = 317, label = "Vitelozzo_Vitelli1", portrait = "Vitelozzo_Vitelli", family = false, traits = [["Biography_Vitelozzo_Vitelli", 1], ["Ethnic_Umbrian", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["GoodInfantryGeneral", 2], ["Intelligent", 1], ["LogisticalSkill", 2], ["Energetic", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 4], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Vitelozzo_Vitelli1 captain_ordinance_ita" },
            { op = "unit", args = "Vitelozzo_Vitelli1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Vitelozzo_Vitelli1, Mounted Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Vitelozzo_Vitelli1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Vitelozzo_Vitelli1, Rotulari, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Vitelozzo_Vitelli1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Vitelozzo_Vitelli1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Vitelozzo_Vitelli1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Vitelozzo_Vitelli1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 325" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "nicola_monforte_offer_t117_genoa",
        faction = "genoa",
        turn = 117,
        conds = null,
        event = { name = "NICOLA_MONFORTE_OFFER", title = "Nicola Monforte Offer",
                 body = "Nicola and his company are between contracts and offer their swords to genoa. The price of the contract is 6000 florins.", factions = ["genoa"] },
        pre = [],
        accept = [
            { op = "army", faction = "genoa", subFaction = null, name = "Nicola", type = "named character", age = 50, x = 79, y = 334, label = "Nicola_Monforte1", portrait = null, family = false, traits = [["Biography_Nicola_Monforte", 1], ["Ethnic_Campanian", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["LoyaltyStarter", 1], ["ReligionStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Nicola_Monforte1 mercenary_captain" },
            { op = "unit", args = "Nicola_Monforte1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "genoa -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "75, 344" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["genoa"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Nicola", type = "named character", age = 50, x = 79, y = 334, label = "Nicola_Monforte1", portrait = null, family = false, traits = [["Biography_Nicola_Monforte", 1], ["Ethnic_Campanian", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Condottieri_lvl", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Nicola_Monforte1 mercenary_captain" },
            { op = "unit", args = "Nicola_Monforte1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Condotta Pikemen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "75, 344" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "nicola_monforte_offer_t117_wurttemberg",
        faction = "wurttemberg",
        turn = 117,
        conds = null,
        event = { name = "NICOLA_MONFORTE_OFFER", title = "Nicola Monforte Offer",
                 body = "Nikolaus and his company are between contracts and offer their swords to wurttemberg. The price of the contract is 6000 florins.", factions = ["wurttemberg"] },
        pre = [],
        accept = [
            { op = "army", faction = "wurttemberg", subFaction = null, name = "Nikolaus", type = "named character", age = 50, x = 89, y = 416, label = "Nicola_Monforte1", portrait = null, family = false, traits = [["Biography_Nicola_Monforte", 1], ["Ethnic_Campanian", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["LoyaltyStarter", 1], ["ReligionStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Nicola_Monforte1 mercenary_captain" },
            { op = "unit", args = "Nicola_Monforte1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "wurttemberg -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["wurttemberg"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Nicola", type = "named character", age = 50, x = 89, y = 416, label = "Nicola_Monforte1", portrait = null, family = false, traits = [["Biography_Nicola_Monforte", 1], ["Ethnic_Campanian", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Condottieri_lvl", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Nicola_Monforte1 mercenary_captain" },
            { op = "unit", args = "Nicola_Monforte1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Condotta Pikemen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "nicola_monforte_offer_t111_switzerland",
        faction = "switzerland",
        turn = 111,
        conds = null,
        event = { name = "NICOLA_MONFORTE_OFFER", title = "Nicola Monforte Offer",
                 body = "Nikolaus and his company are between contracts and offer their swords to switzerland. The price of the contract is 6000 florins.", factions = ["switzerland"] },
        pre = [],
        accept = [
            { op = "army", faction = "switzerland", subFaction = null, name = "Nikolaus", type = "named character", age = 47, x = 69, y = 387, label = "Nicola_Monforte1", portrait = null, family = false, traits = [["Biography_Nicola_Monforte", 1], ["Ethnic_Campanian", 1], ["Mercenary_Leader", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["LoyaltyStarter", 1], ["ReligionStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Nicola_Monforte1 mercenary_captain" },
            { op = "unit", args = "Nicola_Monforte1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Nicola_Monforte1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "switzerland -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "65, 396" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [],
    },
    {
        key = "swabian_mercenaries_offer_t240_wurttemberg",
        faction = "wurttemberg",
        turn = 240,
        conds = null,
        event = { name = "SWABIAN_MERCENARIES_OFFER", title = "Swabian Mercenaries Offer",
                 body = "Georg von_Waldburg and his company are between contracts and offer their swords to wurttemberg. The price of the contract is 10000 florins.", factions = ["wurttemberg"] },
        pre = [],
        accept = [
            { op = "event", name = "HE_NEW_LANDSKNECHT_COMPANY", title = "New Landsknecht Company", body = "Word follows the men.", factions = ["wurttemberg"] },
            { op = "army", faction = "wurttemberg", subFaction = null, name = "Georg von_Waldburg", type = "named character", age = 20, x = 89, y = 416, label = "Georg_von_Waldburg1", portrait = "Georg_von_Waldburg", family = false, traits = [["Biography_Georg_von_Waldburg", 1], ["Ethnic_Swabian", 1], ["Mercenary_Leader", 1], ["Brave", 1], ["Bloodthirsty", 1], ["GoodCommander", 1], ["LogisticalSkill", 1], ["BattleDread", 2], ["GoodTaxman", 2], ["EthnoDetermined", 1], ["StrategyDread", 2], ["HaleAndHearty", 5], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["House_Wurttemberg_4_von_Waldburg_t", 1]], units = [["Wurttemberg Household", 2, 1, 0], ["Doppelsoldner Swordsmen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Halberdiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 House_Wurttemberg_4_von_Waldburg" },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 mercenary_captain_ger" },
            { op = "cmd", cmd = "add_money", via = "script", args = "wurttemberg -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_LANDSKNECHT_COMPANY", title = "Traitor Landsknecht Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["wurttemberg"] },
            { op = "army", faction = "slave", subFaction = "wurttemberg", name = "Georg", type = "named character", age = 20, x = 89, y = 416, label = "Georg_von_Waldburg1", portrait = "Georg_von_Waldburg", family = false, traits = [["Biography_Georg_von_Waldburg", 1], ["Ethnic_Swabian", 1], ["Mercenary_Leader", 1], ["Brave", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleDread", 2], ["GoodTaxman", 2], ["EthnoDetermined", 1], ["StrategyDread", 2], ["HaleAndHearty", 5], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Landsknecht_rebel", 1]], units = [["Austrian Late Bodyguard", 2, 1, 0], ["Welsche Garde", 2, 0, 0], ["Doppelsoldner Swordsmen", 2, 0, 0], ["Doppelsoldner Swordsmen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Halberdiers", 2, 0, 0], ["Landsknecht Halberdiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["NE Basilisk", 2, 0, 0], ["NE Basilisk", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 House_Wurttemberg_4_von_Waldburg" },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 mercenary_captain_ger" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "swabian_mercenaries_offer_t240_austria",
        faction = "austria",
        turn = 240,
        conds = null,
        event = { name = "SWABIAN_MERCENARIES_OFFER", title = "Swabian Mercenaries Offer",
                 body = "Georg von_Waldburg and his company are between contracts and offer their swords to austria. The price of the contract is 10000 florins.", factions = ["austria"] },
        pre = [],
        accept = [
            { op = "event", name = "HE_NEW_LANDSKNECHT_COMPANY", title = "New Landsknecht Company", body = "Word follows the men.", factions = ["austria"] },
            { op = "army", faction = "austria", subFaction = null, name = "Georg von_Waldburg", type = "named character", age = 20, x = 186, y = 403, label = "Georg_von_Waldburg1", portrait = "Georg_von_Waldburg", family = false, traits = [["Biography_Georg_von_Waldburg", 1], ["Ethnic_Swabian", 1], ["Mercenary_Leader", 1], ["Brave", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleDread", 2], ["GoodTaxman", 2], ["EthnoDetermined", 1], ["StrategyDread", 2], ["HaleAndHearty", 5], ["LoyaltyStarter", 1], ["ReligionStarter", 1]], units = [["Austrian Late Bodyguard", 2, 1, 0], ["Doppelsoldner Swordsmen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Halberdiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 mercenary_captain_ger" },
            { op = "cmd", cmd = "add_money", via = "script", args = "austria -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "182, 412" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_LANDSKNECHT_COMPANY", title = "Traitor Landsknecht Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["austria"] },
            { op = "army", faction = "slave", subFaction = "wurttemberg", name = "Georg", type = "named character", age = 20, x = 186, y = 403, label = "Georg_von_Waldburg1", portrait = "Georg_von_Waldburg", family = false, traits = [["Biography_Georg_von_Waldburg", 1], ["Ethnic_Swabian", 1], ["Mercenary_Leader", 1], ["Brave", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleDread", 2], ["GoodTaxman", 2], ["EthnoDetermined", 1], ["StrategyDread", 2], ["HaleAndHearty", 5], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Landsknecht_rebel", 1]], units = [["Austrian Late Bodyguard", 2, 1, 0], ["Welsche Garde", 2, 0, 0], ["Doppelsoldner Swordsmen", 2, 0, 0], ["Doppelsoldner Swordsmen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Halberdiers", 2, 0, 0], ["Landsknecht Halberdiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["NE Basilisk", 2, 0, 0], ["NE Basilisk", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 House_Wurttemberg_4_von_Waldburg" },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 mercenary_captain_ger" },
            { op = "camera", cmd = "move_strat_camera", args = "182, 412" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "swabian_mercenaries_offer_t240_bavaria",
        faction = "bavaria",
        turn = 240,
        conds = null,
        event = { name = "SWABIAN_MERCENARIES_OFFER", title = "Swabian Mercenaries Offer",
                 body = "Georg von_Waldburg and his company are between contracts and offer their swords to bavaria. The price of the contract is 10000 florins.", factions = ["bavaria"] },
        pre = [],
        accept = [
            { op = "event", name = "HE_NEW_LANDSKNECHT_COMPANY", title = "New Landsknecht Company", body = "Word follows the men.", factions = ["bavaria"] },
            { op = "army", faction = "bavaria", subFaction = null, name = "Georg von_Waldburg", type = "named character", age = 20, x = 122, y = 381, label = "Georg_von_Waldburg1", portrait = "Georg_von_Waldburg", family = false, traits = [["Biography_Georg_von_Waldburg", 1], ["Ethnic_Swabian", 1], ["Mercenary_Leader", 1], ["Brave", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleDread", 2], ["GoodTaxman", 2], ["EthnoDetermined", 1], ["StrategyDread", 2], ["HaleAndHearty", 5], ["LoyaltyStarter", 1], ["ReligionStarter", 1]], units = [["Bavarian Ducal Household", 2, 1, 0], ["Doppelsoldner Swordsmen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Halberdiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 mercenary_captain_ger" },
            { op = "cmd", cmd = "add_money", via = "script", args = "bavaria -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "118, 390" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_LANDSKNECHT_COMPANY", title = "Traitor Landsknecht Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["bavaria"] },
            { op = "army", faction = "slave", subFaction = "wurttemberg", name = "Georg", type = "named character", age = 20, x = 122, y = 381, label = "Georg_von_Waldburg1", portrait = "Georg_von_Waldburg", family = false, traits = [["Biography_Georg_von_Waldburg", 1], ["Ethnic_Swabian", 1], ["Mercenary_Leader", 1], ["Brave", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["LogisticalSkill", 1], ["BattleDread", 2], ["GoodTaxman", 2], ["EthnoDetermined", 1], ["StrategyDread", 2], ["HaleAndHearty", 5], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Landsknecht_rebel", 1]], units = [["Austrian Late Bodyguard", 2, 1, 0], ["Welsche Garde", 2, 0, 0], ["Doppelsoldner Swordsmen", 2, 0, 0], ["Doppelsoldner Swordsmen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Pikemen", 2, 0, 0], ["Landsknecht Halberdiers", 2, 0, 0], ["Landsknecht Halberdiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["Landsknecht Arquebusiers", 2, 0, 0], ["NE Basilisk", 2, 0, 0], ["NE Basilisk", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 House_Wurttemberg_4_von_Waldburg" },
            { op = "console", cmd = "give_ancillary", args = "Georg_von_Waldburg1 mercenary_captain_ger" },
            { op = "camera", cmd = "move_strat_camera", args = "118, 390" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bande_nere_mercenaries_offer_t272_florence",
        faction = "florence",
        turn = 272,
        conds = null,
        event = { name = "BANDE_NERE_MERCENARIES_OFFER", title = "Bande Nere Mercenaries Offer",
                 body = "Giovanni Medici and his company are between contracts and offer their swords to florence. The price of the contract is 15000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Giovanni Medici", type = "named character", age = 22, x = 114, y = 317, label = "Giovanni_Bande_Nere1", portrait = "Giovanni_Bande_Nere", family = false, traits = [["Biography_Giovanni_Bande_Nere", 1], ["Ethnic_Florentine", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["TacticalSkill", 3], ["LogisticalSkill", 3], ["Intelligent", 2], ["Energetic", 2], ["GoodCavalryGeneral", 1], ["EthnoDetermined", 1], ["Loyal", 1], ["GoodCommander", 2], ["StrategyDread", 2], ["BattleDread", 2], ["Girls", 4], ["NightBattleCapable", 1], ["HaleAndHearty", 6], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 House_Florence_1_Medici" },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 captain_ordinance_ita" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Black Band Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Musketeers, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 325" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "florence", name = "Giovanni", type = "named character", age = 22, x = 114, y = 317, label = "Giovanni_Bande_Nere1", portrait = "Giovanni_Bande_Nere", family = false, traits = [["Biography_Giovanni_Bande_Nere", 1], ["Ethnic_Florentine", 1], ["Condottiere_Leader", 1], ["Intelligent", 2], ["Brave", 3], ["TacticalSkill", 3], ["LogisticalSkill", 3], ["Energetic", 2], ["GoodCavalryGeneral", 1], ["EthnoDetermined", 1], ["Loyal", 1], ["GoodCommander", 2], ["StrategyDread", 2], ["BattleDread", 2], ["Girls", 4], ["NightBattleCapable", 1], ["HaleAndHearty", 6], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 House_Florence_1_Medici" },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 captain_ordinance_ita" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Mounted Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Rotulari, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Black Band Arquebusiers, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 325" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bande_nere_mercenaries_offer_t272_ferrara",
        faction = "ferrara",
        turn = 272,
        conds = null,
        event = { name = "BANDE_NERE_MERCENARIES_OFFER", title = "Bande Nere Mercenaries Offer",
                 body = "Giovanni and his company are between contracts and offer their swords to ferrara. The price of the contract is 15000 florins.", factions = ["ferrara"] },
        pre = [],
        accept = [
            { op = "army", faction = "ferrara", subFaction = null, name = "Giovanni", type = "named character", age = 22, x = 124, y = 336, label = "Giovanni_Bande_Nere1", portrait = "Giovanni_Bande_Nere", family = false, traits = [["Biography_Giovanni_Bande_Nere", 1], ["Ethnic_Florentine", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["TacticalSkill", 3], ["LogisticalSkill", 3], ["Intelligent", 2], ["Energetic", 2], ["GoodCavalryGeneral", 1], ["EthnoDetermined", 1], ["Loyal", 1], ["GoodCommander", 2], ["StrategyDread", 2], ["BattleDread", 2], ["Girls", 4], ["NightBattleCapable", 1], ["HaleAndHearty", 6], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 captain_ordinance_ita" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Black Band Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Musketeers, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "ferrara -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "120, 344" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["ferrara"] },
            { op = "army", faction = "slave", subFaction = "florence", name = "Giovanni", type = "named character", age = 22, x = 124, y = 336, label = "Giovanni_Bande_Nere1", portrait = "Giovanni_Bande_Nere", family = false, traits = [["Biography_Giovanni_Bande_Nere", 1], ["Ethnic_Florentine", 1], ["Condottiere_Leader", 1], ["Intelligent", 2], ["Brave", 3], ["TacticalSkill", 3], ["LogisticalSkill", 3], ["Energetic", 2], ["GoodCavalryGeneral", 1], ["EthnoDetermined", 1], ["Loyal", 1], ["GoodCommander", 2], ["StrategyDread", 2], ["BattleDread", 2], ["Girls", 4], ["NightBattleCapable", 1], ["HaleAndHearty", 6], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 House_Florence_1_Medici" },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 captain_ordinance_ita" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Mounted Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Rotulari, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Black Band Arquebusiers, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "120, 344" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bande_nere_mercenaries_offer_t272_trinacria",
        faction = "trinacria",
        turn = 272,
        conds = null,
        event = { name = "BANDE_NERE_MERCENARIES_OFFER", title = "Bande Nere Mercenaries Offer",
                 body = "Giovanni and his company are between contracts and offer their swords to trinacria. The price of the contract is 15000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Giovanni", type = "named character", age = 22, x = 151, y = 261, label = "Giovanni_Bande_Nere1", portrait = "Giovanni_Bande_Nere", family = false, traits = [["Biography_Giovanni_Bande_Nere", 1], ["Ethnic_Florentine", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["TacticalSkill", 3], ["LogisticalSkill", 3], ["Intelligent", 2], ["Energetic", 2], ["GoodCavalryGeneral", 1], ["EthnoDetermined", 1], ["Loyal", 1], ["GoodCommander", 2], ["StrategyDread", 2], ["BattleDread", 2], ["Girls", 4], ["NightBattleCapable", 1], ["HaleAndHearty", 6], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 captain_ordinance_ita" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Black Band Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Musketeers, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "147, 269" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "florence", name = "Giovanni", type = "named character", age = 22, x = 151, y = 261, label = "Giovanni_Bande_Nere1", portrait = "Giovanni_Bande_Nere", family = false, traits = [["Biography_Giovanni_Bande_Nere", 1], ["Ethnic_Florentine", 1], ["Condottiere_Leader", 1], ["Intelligent", 2], ["Brave", 3], ["TacticalSkill", 3], ["LogisticalSkill", 3], ["Energetic", 2], ["GoodCavalryGeneral", 1], ["EthnoDetermined", 1], ["Loyal", 1], ["GoodCommander", 2], ["StrategyDread", 2], ["BattleDread", 2], ["Girls", 4], ["NightBattleCapable", 1], ["HaleAndHearty", 6], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 House_Florence_1_Medici" },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 captain_ordinance_ita" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Mounted Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Rotulari, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Black Band Arquebusiers, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "147, 269" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bande_nere_mercenaries_offer_t272_austria",
        faction = "austria",
        turn = 272,
        conds = ["I_SettlementOwner Trient = austria"],
        event = { name = "BANDE_NERE_MERCENARIES_OFFER", title = "Bande Nere Mercenaries Offer",
                 body = "Johann and his company are between contracts and offer their swords to austria. The price of the contract is 15000 florins.", factions = ["austria"] },
        pre = [],
        accept = [
            { op = "army", faction = "austria", subFaction = null, name = "Johann", type = "named character", age = 22, x = 115, y = 358, label = "Giovanni_Bande_Nere1", portrait = "Giovanni_Bande_Nere", family = false, traits = [["Biography_Giovanni_Bande_Nere2", 1], ["Ethnic_Florentine", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["TacticalSkill", 3], ["LogisticalSkill", 3], ["Intelligent", 2], ["Energetic", 2], ["GoodCavalryGeneral", 1], ["EthnoDetermined", 1], ["Loyal", 1], ["GoodCommander", 2], ["StrategyDread", 2], ["BattleDread", 2], ["Girls", 4], ["NightBattleCapable", 1], ["HaleAndHearty", 6], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 captain_ordinance_ger" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Black Band Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Musketeers, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "austria -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "111, 366" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["austria"] },
            { op = "army", faction = "slave", subFaction = "florence", name = "Giovanni", type = "named character", age = 22, x = 115, y = 358, label = "Giovanni_Bande_Nere1", portrait = "Giovanni_Bande_Nere", family = false, traits = [["Biography_Giovanni_Bande_Nere", 1], ["Ethnic_Florentine", 1], ["Condottiere_Leader", 1], ["Intelligent", 2], ["Brave", 3], ["TacticalSkill", 3], ["LogisticalSkill", 3], ["Energetic", 2], ["GoodCavalryGeneral", 1], ["EthnoDetermined", 1], ["Loyal", 1], ["GoodCommander", 2], ["StrategyDread", 2], ["BattleDread", 2], ["Girls", 4], ["NightBattleCapable", 1], ["HaleAndHearty", 6], ["ReligionStarter", 1], ["LoyaltyStarter", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 House_Florence_1_Medici" },
            { op = "console", cmd = "give_ancillary", args = "Giovanni_Bande_Nere1 captain_ordinance_ita" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Mounted Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Rotulari, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, Black Band Arquebusiers, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Bande_Nere1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "111, 366" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "montefeltro_mercenaries_offer_t48_trinacria",
        faction = "trinacria",
        turn = 48,
        conds = null,
        event = { name = "MONTEFELTRO_MERCENARIES_OFFER", title = "Montefeltro Mercenaries Offer",
                 body = "Federico and his company are between contracts and offer their swords to trinacria. The price of the contract is 15000 florins.", factions = ["trinacria"] },
        pre = [
            { op = "if", conds = ["I_CharacterExists Federico_Montefeltro1"], ops = [
            { op = "cmd", cmd = "kill_character", via = "script", args = "DET_ASSASSINATED Federico_Montefeltro1" }] }
        ],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Federico", type = "named character", age = 38, x = 150, y = 262, label = "Federico_Montefeltro2", portrait = "Federico_Montefeltro", family = false, traits = [["Biography_Federico_Montefeltro", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["ReligionStarter", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["GoodCommander", 3], ["BattleScarred", 2], ["KindRuler", 2], ["StrategyChivalry", 2], ["BattleChivalry", 2], ["Intelligent", 2], ["Brave", 2], ["StrategicSkill", 2], ["Gregarious", 3], ["Just", 1], ["Cultured", 2], ["GoodBuilder", 1], ["MilitaryInclination", 1], ["PublicFaith", 2], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Federico_Montefeltro2 duke_of_urbino" },
            { op = "console", cmd = "give_ancillary", args = "Federico_Montefeltro2 mercenary_captain" },
            { op = "console", cmd = "give_ancillary", args = "Federico_Montefeltro2 librarian" },
            { op = "unit", args = "Federico_Montefeltro2, Sforzeschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = null, name = "Federico", type = "named character", age = 38, x = 150, y = 262, label = "Federico_Montefeltro2", portrait = "Federico_Montefeltro", family = false, traits = [["Biography_Federico_Montefeltro", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["ReligionStarter", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["GoodCommander", 3], ["BattleScarred", 2], ["KindRuler", 2], ["StrategyChivalry", 2], ["BattleChivalry", 2], ["Intelligent", 2], ["Brave", 2], ["StrategicSkill", 2], ["Gregarious", 3], ["Just", 1], ["Cultured", 2], ["GoodBuilder", 1], ["MilitaryInclination", 1], ["PublicFaith", 2], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "unit", args = "Federico_Montefeltro2, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "montefeltro_mercenaries_offer_t76_florence",
        faction = "florence",
        turn = 76,
        conds = null,
        event = { name = "MONTEFELTRO_MERCENARIES_OFFER", title = "Montefeltro Mercenaries Offer",
                 body = "Federico and his company are between contracts and offer their swords to florence. The price of the contract is 15000 florins.", factions = ["florence"] },
        pre = [
            { op = "if", conds = ["I_CharacterExists Federico_Montefeltro1"], ops = [
            { op = "cmd", cmd = "kill_character", via = "script", args = "DET_ASSASSINATED Federico_Montefeltro1" }] }
        ],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Federico", type = "named character", age = 45, x = 114, y = 323, label = "Federico_Montefeltro2", portrait = "Federico_Montefeltro", family = false, traits = [["Biography_Federico_Montefeltro", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["ReligionStarter", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["GoodCommander", 3], ["BattleScarred", 2], ["KindRuler", 2], ["StrategyChivalry", 2], ["BattleChivalry", 2], ["Intelligent", 2], ["Brave", 2], ["StrategicSkill", 2], ["Gregarious", 3], ["Just", 1], ["Cultured", 2], ["GoodBuilder", 1], ["MilitaryInclination", 1], ["PublicFaith", 2], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 5, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Federico_Montefeltro2 duke_of_urbino" },
            { op = "console", cmd = "give_ancillary", args = "Federico_Montefeltro2 mercenary_captain" },
            { op = "console", cmd = "give_ancillary", args = "Federico_Montefeltro2 librarian" },
            { op = "unit", args = "Federico_Montefeltro2, Sforzeschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 331" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = null, name = "Federico", type = "named character", age = 45, x = 114, y = 323, label = "Federico_Montefeltro2", portrait = "Federico_Montefeltro", family = false, traits = [["Biography_Federico_Montefeltro", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["ReligionStarter", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["GoodCommander", 3], ["BattleScarred", 2], ["KindRuler", 2], ["StrategyChivalry", 2], ["BattleChivalry", 2], ["Intelligent", 2], ["Brave", 2], ["StrategicSkill", 2], ["Gregarious", 3], ["Just", 1], ["Cultured", 2], ["GoodBuilder", 1], ["MilitaryInclination", 1], ["PublicFaith", 2], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 5, 0, 0]] },
            { op = "unit", args = "Federico_Montefeltro2, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 331" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "montefeltro_mercenaries_offer_t76_ferrara",
        faction = "ferrara",
        turn = 76,
        conds = null,
        event = { name = "MONTEFELTRO_MERCENARIES_OFFER", title = "Montefeltro Mercenaries Offer",
                 body = "Federico and his company are between contracts and offer their swords to ferrara. The price of the contract is 15000 florins.", factions = ["ferrara"] },
        pre = [
            { op = "if", conds = ["I_CharacterExists Federico_Montefeltro1"], ops = [
            { op = "cmd", cmd = "kill_character", via = "script", args = "DET_ASSASSINATED Federico_Montefeltro1" }] }
        ],
        accept = [
            { op = "army", faction = "ferrara", subFaction = null, name = "Federico", type = "named character", age = 45, x = 124, y = 336, label = "Federico_Montefeltro2", portrait = "Federico_Montefeltro", family = false, traits = [["Biography_Federico_Montefeltro", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["ReligionStarter", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["GoodCommander", 3], ["BattleScarred", 2], ["KindRuler", 2], ["StrategyChivalry", 2], ["BattleChivalry", 2], ["Intelligent", 2], ["Brave", 2], ["StrategicSkill", 2], ["Gregarious", 3], ["Just", 1], ["Cultured", 2], ["GoodBuilder", 1], ["MilitaryInclination", 1], ["PublicFaith", 2], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 5, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Federico_Montefeltro2 duke_of_urbino" },
            { op = "console", cmd = "give_ancillary", args = "Federico_Montefeltro2 mercenary_captain" },
            { op = "console", cmd = "give_ancillary", args = "Federico_Montefeltro2 librarian" },
            { op = "cmd", cmd = "create_unit", via = "script", args = "Federico_Montefeltro2, Sforzeschi Knights num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "ferrara -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "120, 344" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["ferrara"] },
            { op = "army", faction = "slave", subFaction = null, name = "Federico", type = "named character", age = 45, x = 124, y = 336, label = "Federico_Montefeltro2", portrait = "Federico_Montefeltro", family = false, traits = [["Biography_Federico_Montefeltro", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["ReligionStarter", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["GoodCommander", 3], ["BattleScarred", 2], ["KindRuler", 2], ["StrategyChivalry", 2], ["BattleChivalry", 2], ["Intelligent", 2], ["Brave", 2], ["StrategicSkill", 2], ["Gregarious", 3], ["Just", 1], ["Cultured", 2], ["GoodBuilder", 1], ["MilitaryInclination", 1], ["PublicFaith", 2], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 5, 0, 0]] },
            { op = "unit", args = "Federico_Montefeltro2, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Federico_Montefeltro2, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "120, 344" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "capuzzimati_mercenaries_offer_t200_trinacria",
        faction = "trinacria",
        turn = 200,
        conds = null,
        event = { name = "CAPUZZIMATI_MERCENARIES_OFFER", title = "Capuzzimati Mercenaries Offer",
                 body = "Demetrio and his company are between contracts and offer their swords to trinacria. The price of the contract is 6000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Demetrio", type = "named character", age = 20, x = 200, y = 251, label = "Demetrio_Capuzzimati1", portrait = "Albanian_general", family = false, traits = [["Biography_Demetrio_Capuzzimati", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Demetrio_Capuzzimati1 stradiot_captain" },
            { op = "unit", args = "Demetrio_Capuzzimati1, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Demetrio_Capuzzimati1, Stradiots, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Demetrio_Capuzzimati1, Albanian Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "196, 259" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Dhimiter", type = "named character", age = 20, x = 200, y = 251, label = "Demetrio_Capuzzimati1", portrait = "Albanian_general", family = false, traits = [["Biography_Dhimiter_Kepucmadh", 1], ["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["StrategicSkill", 2], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Demetrio_Capuzzimati1 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "196, 259" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "capuzzimati_mercenaries_offer_t200_epirus",
        faction = "epirus",
        turn = 200,
        conds = null,
        event = { name = "CAPUZZIMATI_MERCENARIES_OFFER", title = "Capuzzimati Mercenaries Offer",
                 body = "Demetrio and his company are between contracts and offer their swords to epirus. The price of the contract is 6000 florins.", factions = ["epirus"] },
        pre = [],
        accept = [
            { op = "army", faction = "epirus", subFaction = null, name = "Demetrio", type = "named character", age = 20, x = 256, y = 214, label = "Demetrio_Capuzzimati1", portrait = "Albanian_general", family = false, traits = [["Biography_Demetrio_Capuzzimati", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Demetrio_Capuzzimati1 stradiot_captain" },
            { op = "unit", args = "Demetrio_Capuzzimati1, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Demetrio_Capuzzimati1, Stradiots, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Demetrio_Capuzzimati1, Albanian Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "epirus -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "252, 223" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["epirus"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Dhimiter", type = "named character", age = 20, x = 256, y = 214, label = "Demetrio_Capuzzimati1", portrait = "Albanian_general", family = false, traits = [["Biography_Dhimiter_Kepucmadh", 1], ["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["StrategicSkill", 2], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Demetrio_Capuzzimati1 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "252, 223" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bua_mercenaries_offer_t198_trinacria",
        faction = "trinacria",
        turn = 198,
        conds = null,
        event = { name = "BUA_MERCENARIES_OFFER", title = "Bua Mercenaries Offer",
                 body = "Mercurio and his company are between contracts and offer their swords to trinacria. The price of the contract is 8000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Mercurio", type = "named character", age = 20, x = 200, y = 251, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "unit", args = "Mercurio_Bua2, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Stradiots, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Albanian Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "196, 259" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Mercurio", type = "named character", age = 20, x = 200, y = 251, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "196, 259" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bua_mercenaries_offer_t198_milan",
        faction = "milan",
        turn = 198,
        conds = null,
        event = { name = "BUA_MERCENARIES_OFFER", title = "Bua Mercenaries Offer",
                 body = "Mercurio and his company are between contracts and offer their swords to milan. The price of the contract is 8000 florins.", factions = ["milan"] },
        pre = [],
        accept = [
            { op = "army", faction = "milan", subFaction = null, name = "Mercurio", type = "named character", age = 20, x = 89, y = 353, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "unit", args = "Mercurio_Bua2, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Stradiots, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Albanian Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "milan -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 361" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["milan"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Mercurio", type = "named character", age = 20, x = 89, y = 353, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 361" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bua_mercenaries_offer_t198_venice",
        faction = "venice",
        turn = 198,
        conds = ["I_SettlementOwner Modon = venice"],
        event = { name = "BUA_MERCENARIES_OFFER", title = "Bua Mercenaries Offer",
                 body = "Mercurio and his company are between contracts and offer their swords to venice. The price of the contract is 8000 florins.", factions = ["venice"] },
        pre = [],
        accept = [
            { op = "army", faction = "venice", subFaction = null, name = "Mercurio", type = "named character", age = 20, x = 266, y = 181, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "unit", args = "Mercurio_Bua2, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Stradiots, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Albanian Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "venice -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "262, 189" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["venice"] },
            { op = "army", faction = "slave", subFaction = "venice", name = "Mercurio", type = "named character", age = 20, x = 266, y = 181, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "262, 189" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bua_mercenaries_offer_t198_florence",
        faction = "florence",
        turn = 198,
        conds = ["I_SettlementOwner Athens = florence"],
        event = { name = "BUA_MERCENARIES_OFFER", title = "Bua Mercenaries Offer",
                 body = "Mercurio and his company are between contracts and offer their swords to florence. The price of the contract is 8000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Mercurio", type = "named character", age = 20, x = 293, y = 203, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "unit", args = "Mercurio_Bua2, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Stradiots, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Albanian Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "289, 211" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "florence", name = "Mercurio", type = "named character", age = 20, x = 293, y = 203, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "289, 211" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bua_mercenaries_offer_t198_genoa",
        faction = "genoa",
        turn = 198,
        conds = ["I_SettlementOwner Galata = genoa"],
        event = { name = "BUA_MERCENARIES_OFFER", title = "Bua Mercenaries Offer",
                 body = "Mercurio and his company are between contracts and offer their swords to genoa. The price of the contract is 8000 florins.", factions = ["genoa"] },
        pre = [],
        accept = [
            { op = "army", faction = "genoa", subFaction = null, name = "Mercurio", type = "named character", age = 20, x = 372, y = 264, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "unit", args = "Mercurio_Bua2, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Stradiots, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Mercurio_Bua2, Albanian Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "genoa -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "368, 272" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["genoa"] },
            { op = "army", faction = "slave", subFaction = "genoa", name = "Mercurio", type = "named character", age = 20, x = 372, y = 264, label = "Mercurio_Bua2", portrait = "Mercurio_Bua", family = false, traits = [["Biography_Mercurio_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 3], ["Gregarious", 1], ["LogisticalSkill", 3], ["Bloodthirsty", 1], ["GoodCommander", 1], ["Brave", 2], ["Loyal", 2], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mercurio_Bua2 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "368, 272" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bua2_mercenaries_offer_t124_venice",
        faction = "venice",
        turn = 124,
        conds = ["I_SettlementOwner Modon = venice"],
        event = { name = "BUA2_MERCENARIES_OFFER", title = "Bua2 Mercenaries Offer",
                 body = "Teodoro and his company are between contracts and offer their swords to venice. The price of the contract is 6000 florins.", factions = ["venice"] },
        pre = [],
        accept = [
            { op = "army", faction = "venice", subFaction = null, name = "Teodoro", type = "named character", age = 20, x = 266, y = 181, label = "Teodoro_Bua2", portrait = "Albanian_general", family = false, traits = [["Biography_Teodoro_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["Brave", 1], ["Loyal", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Teodoro_Bua2 stradiot_captain" },
            { op = "unit", args = "Teodoro_Bua2, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Teodoro_Bua2, Stradiots, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "venice -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "262, 189" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["venice"] },
            { op = "army", faction = "slave", subFaction = "venice", name = "Teodoro", type = "named character", age = 20, x = 266, y = 181, label = "Teodoro_Bua2", portrait = "Albanian_general", family = false, traits = [["Biography_Teodoro_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["Brave", 1], ["Loyal", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Teodoro_Bua2 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "262, 189" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bua2_mercenaries_offer_t124_florence",
        faction = "florence",
        turn = 124,
        conds = ["I_SettlementOwner Athens = florence"],
        event = { name = "BUA2_MERCENARIES_OFFER", title = "Bua2 Mercenaries Offer",
                 body = "Teodoro and his company are between contracts and offer their swords to florence. The price of the contract is 6000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Teodoro", type = "named character", age = 20, x = 293, y = 203, label = "Teodoro_Bua2", portrait = "Albanian_general", family = false, traits = [["Biography_Teodoro_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["Brave", 1], ["Loyal", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Teodoro_Bua2 stradiot_captain" },
            { op = "unit", args = "Teodoro_Bua2, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Teodoro_Bua2, Stradiots, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "289, 211" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "florence", name = "Teodoro", type = "named character", age = 20, x = 293, y = 203, label = "Teodoro_Bua2", portrait = "Albanian_general", family = false, traits = [["Biography_Teodoro_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["Brave", 1], ["Loyal", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Teodoro_Bua2 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "289, 211" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "bua2_mercenaries_offer_t124_genoa",
        faction = "genoa",
        turn = 124,
        conds = ["I_SettlementOwner Galata = genoa"],
        event = { name = "BUA2_MERCENARIES_OFFER", title = "Bua2 Mercenaries Offer",
                 body = "Teodoro and his company are between contracts and offer their swords to genoa. The price of the contract is 6000 florins.", factions = ["genoa"] },
        pre = [],
        accept = [
            { op = "army", faction = "genoa", subFaction = null, name = "Teodoro", type = "named character", age = 20, x = 372, y = 264, label = "Teodoro_Bua2", portrait = "Albanian_general", family = false, traits = [["Biography_Teodoro_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["Brave", 1], ["Loyal", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Arvanite Heavy Lancers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Teodoro_Bua2 stradiot_captain" },
            { op = "unit", args = "Teodoro_Bua2, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Teodoro_Bua2, Stradiots, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "genoa -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "368, 272" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["genoa"] },
            { op = "army", faction = "slave", subFaction = "genoa", name = "Teodoro", type = "named character", age = 20, x = 372, y = 264, label = "Teodoro_Bua2", portrait = "Albanian_general", family = false, traits = [["Biography_Teodoro_Bua", 1], ["Ethnic_Albanian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["Gregarious", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["GoodCommander", 2], ["Brave", 1], ["Loyal", 1], ["InspiringSpeaker", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Bodyguards", 3, 0, 0], ["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Teodoro_Bua2 stradiot_captain" },
            { op = "camera", cmd = "move_strat_camera", args = "368, 272" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "daragona_mercenaries_offer_t32_milan",
        faction = "milan",
        turn = 32,
        conds = null,
        event = { name = "DARAGONA_MERCENARIES_OFFER", title = "Daragona Mercenaries Offer",
                 body = "Roberto and his company are between contracts and offer their swords to milan. The price of the contract is 7000 florins.", factions = ["milan"] },
        pre = [],
        accept = [
            { op = "army", faction = "milan", subFaction = null, name = "Roberto", type = "named character", age = 38, x = 89, y = 354, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 3], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "milan -7000" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["milan"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Roberto", type = "named character", age = 38, x = 89, y = 354, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Loyal", 1], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 3], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "daragona_mercenaries_offer_t56_florence",
        faction = "florence",
        turn = 56,
        conds = null,
        event = { name = "DARAGONA_MERCENARIES_OFFER", title = "Daragona Mercenaries Offer",
                 body = "Roberto and his company are between contracts and offer their swords to florence. The price of the contract is 7000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Roberto", type = "named character", age = 42, x = 114, y = 324, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 3], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -7000" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 332" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Roberto", type = "named character", age = 42, x = 114, y = 324, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Loyal", 1], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 3], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 332" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "daragona_mercenaries_offer_t56_trinacria",
        faction = "trinacria",
        turn = 56,
        conds = null,
        event = { name = "DARAGONA_MERCENARIES_OFFER", title = "Daragona Mercenaries Offer",
                 body = "Roberto and his company are between contracts and offer their swords to trinacria. The price of the contract is 7000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Roberto", type = "named character", age = 40, x = 150, y = 262, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["House_Sicily_3_Sanseverino_t", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 House_Sicily_3_Sanseverino" },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -7000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Roberto", type = "named character", age = 40, x = 150, y = 262, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Loyal", 1], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 House_Sicily_3_Sanseverino" },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "daragona_mercenaries_offer_t56_genoa",
        faction = "genoa",
        turn = 56,
        conds = null,
        event = { name = "DARAGONA_MERCENARIES_OFFER", title = "Daragona Mercenaries Offer",
                 body = "Roberto and his company are between contracts and offer their swords to genoa. The price of the contract is 7000 florins.", factions = ["genoa"] },
        pre = [],
        accept = [
            { op = "army", faction = "genoa", subFaction = null, name = "Roberto", type = "named character", age = 42, x = 79, y = 337, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 3], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "genoa -7000" },
            { op = "camera", cmd = "move_strat_camera", args = "75, 345" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["genoa"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Roberto", type = "named character", age = 42, x = 79, y = 337, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Loyal", 1], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 3], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "75, 345" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "daragona_mercenaries_offer_t56_venice",
        faction = "venice",
        turn = 56,
        conds = null,
        event = { name = "DARAGONA_MERCENARIES_OFFER", title = "Daragona Mercenaries Offer",
                 body = "Roberto and his company are between contracts and offer their swords to venice. The price of the contract is 7000 florins.", factions = ["venice"] },
        pre = [],
        accept = [
            { op = "army", faction = "venice", subFaction = null, name = "Roberto", type = "named character", age = 42, x = 130, y = 350, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 3], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "venice -7000" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 358" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["venice"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Roberto", type = "named character", age = 42, x = 130, y = 350, label = "Roberto_Aragona1", portrait = "Roberto_Aragona", family = false, traits = [["Biography_Roberto_Aragona", 1], ["Ethnic_Apulese", 1], ["Condottiere_Leader", 1], ["Brave", 3], ["Loyal", 1], ["Intelligent", 3], ["Berserker", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 3], ["TacticalSkill", 2], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Roberto_Aragona1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Roberto_Aragona1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 358" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "colonna_mercenaries_offer_t124_florence",
        faction = "florence",
        turn = 124,
        conds = null,
        event = { name = "COLONNA_MERCENARIES_OFFER", title = "Colonna Mercenaries Offer",
                 body = "Fabrizio and his company are between contracts and offer their swords to florence. The price of the contract is 10000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Fabrizio", type = "named character", age = 30, x = 112, y = 313, label = "Fabrizio_Colonna1", portrait = "Fabrizio_Colonna", family = false, traits = [["Biography_Fabrizio_Colonna", 1], ["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["ghibellin", 2], ["TacticalSkill", 2], ["StrategicSkill", 1], ["Military_Edu", 2], ["MilitaryInclination", 1], ["Gregarious", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 5]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Fabrizio_Colonna1 mercenary_captain" },
            { op = "unit", args = "Fabrizio_Colonna1, Bracceschi Knights, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "108, 320" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Fabrizio", type = "named character", age = 30, x = 112, y = 313, label = "Fabrizio_Colonna1", portrait = "Fabrizio_Colonna", family = false, traits = [["Biography_Fabrizio_Colonna", 1], ["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["ghibellin", 2], ["TacticalSkill", 2], ["StrategicSkill", 1], ["Military_Edu", 2], ["MilitaryInclination", 1], ["Gregarious", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 5], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Roberto_Aragona1 mercenary_captain" },
            { op = "unit", args = "Fabrizio_Colonna1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "108, 320" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "colonna_mercenaries_offer_t124_trinacria",
        faction = "trinacria",
        turn = 124,
        conds = null,
        event = { name = "COLONNA_MERCENARIES_OFFER", title = "Colonna Mercenaries Offer",
                 body = "Fabrizio and his company are between contracts and offer their swords to trinacria. The price of the contract is 10000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Fabrizio", type = "named character", age = 30, x = 150, y = 262, label = "Fabrizio_Colonna1", portrait = "Fabrizio_Colonna", family = false, traits = [["Biography_Fabrizio_Colonna", 1], ["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["ghibellin", 2], ["TacticalSkill", 2], ["StrategicSkill", 1], ["Military_Edu", 2], ["MilitaryInclination", 1], ["Gregarious", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 5]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Fabrizio_Colonna1 mercenary_captain" },
            { op = "unit", args = "Fabrizio_Colonna1, Bracceschi Knights, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Fabrizio", type = "named character", age = 30, x = 150, y = 262, label = "Fabrizio_Colonna1", portrait = "Fabrizio_Colonna", family = false, traits = [["Biography_Fabrizio_Colonna", 1], ["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["GoodCommander", 2], ["ghibellin", 2], ["TacticalSkill", 2], ["StrategicSkill", 1], ["Military_Edu", 2], ["MilitaryInclination", 1], ["Gregarious", 1], ["EthnoDetermined", 1], ["Wantschool", 32], ["HaleAndHearty", 5], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Fabrizio_Colonna1 mercenary_captain" },
            { op = "unit", args = "Fabrizio_Colonna1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Fabrizio_Colonna1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "colonna_mercenaries_offer2_t190_trinacria",
        faction = "trinacria",
        turn = 190,
        conds = null,
        event = { name = "COLONNA_MERCENARIES_OFFER2", title = "Colonna Mercenaries Offer2",
                 body = "Prospero Colonna and his company are between contracts and offer their swords to trinacria. The price of the contract is 10000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Prospero Colonna", type = "named character", age = 43, x = 150, y = 262, label = "Prospero_Colonna1", portrait = "Prospero_Colonna", family = false, traits = [["Biography_Prospero_Colonna", 1], ["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["ghibellin", 2], ["NaturalMilitarySkill", 3], ["GoodCommander", 3], ["Military_Edu", 2], ["Liar", 1], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["Brave", 1], ["Drink", 3], ["Aesthetic", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6]], units = [["Condottieri Heavy Cavalry", 4, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Prospero_Colonna1 mercenary_captain" },
            { op = "unit", args = "Prospero_Colonna1, Bracceschi Knights, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Prospero Colonna", type = "named character", age = 43, x = 130, y = 382, label = "Prospero_Colonna1", portrait = "Prospero_Colonna", family = false, traits = [["Biography_Prospero_Colonna", 1], ["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["ghibellin", 2], ["NaturalMilitarySkill", 3], ["GoodCommander", 2], ["Military_Edu", 2], ["Liar", 1], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["Brave", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Prospero_Colonna1 mercenary_captain" },
            { op = "unit", args = "Prospero_Colonna1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "colonna_mercenaries_offer2_t190_austria",
        faction = "austria",
        turn = 190,
        conds = ["I_SettlementOwner Trient = austria"],
        event = { name = "COLONNA_MERCENARIES_OFFER2", title = "Colonna Mercenaries Offer2",
                 body = "Prosper and his company are between contracts and offer their swords to austria. The price of the contract is 10000 florins.", factions = ["austria"] },
        pre = [],
        accept = [
            { op = "army", faction = "austria", subFaction = null, name = "Prosper", type = "named character", age = 43, x = 115, y = 358, label = "Prospero_Colonna1", portrait = "Prospero_Colonna", family = false, traits = [["Biography_Prospero_Colonna", 1], ["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["ghibellin", 2], ["NaturalMilitarySkill", 3], ["GoodCommander", 3], ["Military_Edu", 2], ["Liar", 1], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["Brave", 1], ["Drink", 3], ["Aesthetic", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6]], units = [["Condottieri Heavy Cavalry", 4, 0, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Prospero_Colonna1 mercenary_captain" },
            { op = "unit", args = "Prospero_Colonna1, Bracceschi Knights, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "austria -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "111, 366" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["austria"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Prospero Colonna", type = "named character", age = 43, x = 115, y = 358, label = "Prospero_Colonna1", portrait = "Prospero_Colonna", family = false, traits = [["Biography_Prospero_Colonna", 1], ["LoyaltyStarter", 1], ["Ethnic_Roman", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["ghibellin", 2], ["NaturalMilitarySkill", 3], ["GoodCommander", 2], ["Military_Edu", 2], ["Liar", 1], ["LogisticalSkill", 2], ["MilitaryInclination", 1], ["Brave", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Prospero_Colonna1 mercenary_captain" },
            { op = "unit", args = "Prospero_Colonna1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Lanze Spezzate Cavalry, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Prospero_Colonna1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "111, 366" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "sforza_mercenaries_offer_t16_milan",
        faction = "milan",
        turn = 16,
        conds = null,
        event = { name = "SFORZA_MERCENARIES_OFFER", title = "Sforza Mercenaries Offer",
                 body = "Bosio Sforza and his company are between contracts and offer their swords to milan. The price of the contract is 6000 florins.", factions = ["milan"] },
        pre = [],
        accept = [
            { op = "army", faction = "milan", subFaction = null, name = "Bosio Sforza", type = "named character", age = 40, x = 89, y = 354, label = "Bosio_Sforza1", portrait = "Bosio_Sforza", family = false, traits = [["Biography_Bosio_Sforza", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["Intelligent", 1], ["Loyal", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 2], ["TacticalSkill", 1], ["Drink", 3], ["MilitaryInclination", 1], ["House_Milan_1_Sforza_t", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bosio_Sforza1 House_Milan_1_Sforza" },
            { op = "console", cmd = "give_ancillary", args = "Bosio_Sforza1 mercenary_captain" },
            { op = "unit", args = "Bosio_Sforza1, Sforzeschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Condotta Pikemen, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Pisan Archers, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "milan -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["milan"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Bosio", type = "named character", age = 40, x = 89, y = 354, label = "Bosio_Sforza1", portrait = "Bosio_Sforza", family = false, traits = [["Biography_Bosio_Sforza", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["Intelligent", 1], ["Loyal", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 2], ["TacticalSkill", 1], ["Drink", 3], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bosio_Sforza1 House_Milan_1_Sforza" },
            { op = "console", cmd = "give_ancillary", args = "Bosio_Sforza1 mercenary_captain" },
            { op = "unit", args = "Bosio_Sforza1, Sforzeschi Knights, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Sforzeschi Targonieri Spearmen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Pisan Archers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, NE Bombard, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "sforza_mercenaries_offer_t40_trinacria",
        faction = "trinacria",
        turn = 40,
        conds = null,
        event = { name = "SFORZA_MERCENARIES_OFFER", title = "Sforza Mercenaries Offer",
                 body = "Bosio and his company are between contracts and offer their swords to trinacria. The price of the contract is 6000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Bosio", type = "named character", age = 46, x = 150, y = 262, label = "Bosio_Sforza1", portrait = "Bosio_Sforza", family = false, traits = [["Biography_Bosio_Sforza", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["Intelligent", 1], ["Loyal", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 2], ["TacticalSkill", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bosio_Sforza1 mercenary_captain" },
            { op = "unit", args = "Bosio_Sforza1, Sforzeschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Condotta Pikemen, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Pisan Archers, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "milan", name = "Bosio", type = "named character", age = 46, x = 150, y = 262, label = "Bosio_Sforza1", portrait = "Bosio_Sforza", family = false, traits = [["Biography_Bosio_Sforza", 1], ["Ethnic_Romagnol", 1], ["Condottiere_Leader", 1], ["Brave", 1], ["Intelligent", 1], ["Loyal", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 2], ["GoodCommander", 2], ["TacticalSkill", 1], ["Drink", 3], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bosio_Sforza1 House_Milan_1_Sforza" },
            { op = "console", cmd = "give_ancillary", args = "Bosio_Sforza1 mercenary_captain" },
            { op = "unit", args = "Bosio_Sforza1, Sforzeschi Knights, num 1, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Sforzeschi Targonieri Spearmen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Dismounted Armigeri, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, Pisan Archers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bosio_Sforza1, NE Bombard, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "jakob_meyer_offer_t256_milan",
        faction = "milan",
        turn = 256,
        conds = null,
        event = { name = "JAKOB_MEYER_OFFER", title = "Jakob Meyer Offer",
                 body = "Iacopo and his company are between contracts and offer their swords to milan. The price of the contract is 8000 florins.", factions = ["milan"] },
        pre = [],
        accept = [
            { op = "army", faction = "milan", subFaction = null, name = "Iacopo", type = "named character", age = 30, x = 84, y = 354, label = "Jakob_Meyer1", portrait = "Jakob_Meyer", family = false, traits = [["Biography_Jakob_Meyer", 1], ["Ethnic_Urban_Kantons", 1], ["Mercenary_Leader", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["GoodCommander", 2], ["InspiringSpeaker", 2], ["Intelligent", 2], ["Disloyal", 2], ["Corrupt", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5]], units = [["Swiss Mercenary Halberdiers", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jakob_Meyer1 Swiss_Merc" },
            { op = "unit", args = "Jakob_Meyer1, Swiss Mercenary Halberdiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jakob_Meyer1, Swiss Mercenary Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jakob_Meyer1, Swiss Crossbowmen, num 2, exp 2, arm 1, wep 0" },
            { op = "event", name = "HE_NEW_SWISS_COMPANY", title = "New Swiss Company", body = "Word follows the men.", factions = ["milan"] },
            { op = "cmd", cmd = "add_money", via = "script", args = "milan -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "80, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["milan"] },
            { op = "army", faction = "slave", subFaction = null, name = "Iacopo", type = "named character", age = 30, x = 84, y = 354, label = "Jakob_Meyer1", portrait = "Jakob_Meyer", family = false, traits = [["Biography_Jakob_Meyer", 1], ["Ethnic_Urban_Kantons", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["GoodAttacker", 1], ["InspiringSpeaker", 2], ["Intelligent", 2], ["Disloyal", 2], ["Corrupt", 2], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 5]], units = [["Swiss Mercenary Halberdiers", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jakob_Meyer1 Swiss_Merc" },
            { op = "unit", args = "Jakob_Meyer1, German Knights, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Jakob_Meyer1, Swiss Mercenary Halberdiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jakob_Meyer1, Swiss Mercenary Pikemen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jakob_Meyer1, Swiss Crossbowmen, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Jakob_Meyer1, Swiss Pavise Hookgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "80, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "sigismondo_mercenaries_offer_t20_trinacria",
        faction = "trinacria",
        turn = 20,
        conds = null,
        event = { name = "SIGISMONDO_MERCENARIES_OFFER", title = "Sigismondo Mercenaries Offer",
                 body = "Sigismondo and his company are between contracts and offer their swords to trinacria. The price of the contract is 8000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Sigismondo", type = "named character", age = 36, x = 150, y = 262, label = "Sigismondo_Malatesti1", portrait = "Sigismondo_Malatesti", family = false, traits = [["Biography_Sigismondo_Malatesti", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["BastardSon", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["Brave", 3], ["GoodCommander", 3], ["GoodRiskyAttacker", 1], ["Feck", 2], ["Bloodthirsty", 1], ["StrategyDread", 2], ["BattleDread", 1], ["Intelligent", 1], ["Girls", 5], ["Aesthetic", 1], ["PublicAtheism", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["House_Rebel_1_Malatesta_t", 1], ["Malatesti", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 House_Rebel_1_Malatesta" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 signore_of_rimini" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 mercenary_captain" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 bard" },
            { op = "unit", args = "Sigismondo_Malatesti1, Bracceschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = null, name = "Sigismondo Malatesti", type = "named character", age = 20, x = 150, y = 262, label = "Sigismondo_Malatesti1", portrait = null, family = false, traits = [], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "unit", args = "Sigismondo_Malatesti1, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, NE Mortar, num 2, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "sigismondo_mercenaries_offer_t16_florence",
        faction = "florence",
        turn = 16,
        conds = null,
        event = { name = "SIGISMONDO_MERCENARIES_OFFER", title = "Sigismondo Mercenaries Offer",
                 body = "Sigismondo and his company are between contracts and offer their swords to florence. The price of the contract is 8000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Sigismondo", type = "named character", age = 35, x = 114, y = 323, label = "Sigismondo_Malatesti1", portrait = "Sigismondo_Malatesti", family = false, traits = [["Biography_Sigismondo_Malatesti", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["BastardSon", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["Brave", 3], ["GoodCommander", 3], ["GoodRiskyAttacker", 1], ["Feck", 2], ["Bloodthirsty", 1], ["StrategyDread", 2], ["BattleDread", 1], ["Intelligent", 1], ["Girls", 5], ["Aesthetic", 1], ["PublicAtheism", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["House_Rebel_1_Malatesta_t", 1], ["Malatesti", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 House_Rebel_1_Malatesta" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 signore_of_rimini" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 mercenary_captain" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 bard" },
            { op = "unit", args = "Sigismondo_Malatesti1, Bracceschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 331" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = null, name = "Sigismondo Malatesti", type = "named character", age = 20, x = 114, y = 323, label = "Sigismondo_Malatesti1", portrait = null, family = false, traits = [], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "unit", args = "Sigismondo_Malatesti1, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sforzeschi Targonieri Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, NE Mortar, num 2, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 331" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "sigismondo_mercenaries_offer_t52_venice",
        faction = "venice",
        turn = 52,
        conds = null,
        event = { name = "SIGISMONDO_MERCENARIES_OFFER", title = "Sigismondo Mercenaries Offer",
                 body = "Sigismondo and his company are between contracts and offer their swords to venice. The price of the contract is 8000 florins.", factions = ["venice"] },
        pre = [],
        accept = [
            { op = "army", faction = "venice", subFaction = null, name = "Sigismondo", type = "named character", age = 44, x = 130, y = 350, label = "Sigismondo_Malatesti1", portrait = "Sigismondo_Malatesti", family = false, traits = [["Biography_Sigismondo_Malatesti", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["BastardSon", 1], ["Excommunication", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["Brave", 3], ["GoodCommander", 3], ["GoodRiskyAttacker", 1], ["Feck", 2], ["Bloodthirsty", 1], ["StrategyDread", 2], ["BattleDread", 1], ["Intelligent", 1], ["Girls", 5], ["Aesthetic", 1], ["PublicAtheism", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["House_Rebel_1_Malatesta_t", 1], ["Malatesti", 1]], units = [["Condottieri Heavy Cavalry", 5, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 House_Rebel_1_Malatesta" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 signore_of_rimini" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 mercenary_captain" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 bard" },
            { op = "unit", args = "Sigismondo_Malatesti1, Bracceschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "venice -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 358" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["venice"] },
            { op = "army", faction = "slave", subFaction = null, name = "Sigismondo Malatesti", type = "named character", age = 20, x = 130, y = 350, label = "Sigismondo_Malatesti1", portrait = null, family = false, traits = [], units = [["Condottieri Heavy Cavalry", 5, 0, 0]] },
            { op = "unit", args = "Sigismondo_Malatesti1, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 358" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "sigismondo_mercenaries_offer_t52_epirus",
        faction = "epirus",
        turn = 52,
        conds = null,
        event = { name = "SIGISMONDO_MERCENARIES_OFFER", title = "Sigismondo Mercenaries Offer",
                 body = "Sigismondo and his company are between contracts and offer their swords to epirus. The price of the contract is 8000 florins.", factions = ["epirus"] },
        pre = [],
        accept = [
            { op = "army", faction = "epirus", subFaction = null, name = "Sigismondo", type = "named character", age = 44, x = 249, y = 223, label = "Sigismondo_Malatesti1", portrait = "Sigismondo_Malatesti", family = false, traits = [["Biography_Sigismondo_Malatesti", 1], ["LoyaltyStarter", 1], ["Ethnic_Marche", 1], ["BastardSon", 1], ["Excommunication", 1], ["Military_Edu", 3], ["Condottiere_Leader", 1], ["Brave", 3], ["GoodCommander", 3], ["GoodRiskyAttacker", 1], ["Feck", 2], ["Bloodthirsty", 1], ["StrategyDread", 2], ["BattleDread", 1], ["Intelligent", 1], ["Girls", 5], ["Aesthetic", 1], ["PublicAtheism", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["House_Rebel_1_Malatesta_t", 1], ["Malatesti", 1]], units = [["Condottieri Heavy Cavalry", 5, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 House_Rebel_1_Malatesta" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 signore_of_rimini" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 mercenary_captain" },
            { op = "console", cmd = "give_ancillary", args = "Sigismondo_Malatesti1 bard" },
            { op = "unit", args = "Sigismondo_Malatesti1, Bracceschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sienese Pavise Crossbowmen, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "epirus -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "245, 231" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["epirus"] },
            { op = "army", faction = "slave", subFaction = null, name = "Sigismondo Malatesti", type = "named character", age = 20, x = 249, y = 223, label = "Sigismondo_Malatesti1", portrait = null, family = false, traits = [], units = [["Condottieri Heavy Cavalry", 5, 0, 0]] },
            { op = "unit", args = "Sigismondo_Malatesti1, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Sigismondo_Malatesti1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "245, 231" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "epirus", subFaction = null, name = "Angelo", type = "admiral", age = 30, x = 247, y = 221, label = null, portrait = null, family = false, traits = [["Ethnic_Venetian", 1], ["EthnoDetermined", 1], ["Sailor", 2]], units = [["galley", 2, 0, 0]] }
        ],
    },
    {
        key = "dalviano_mercenaries_offer_t200_trinacria",
        faction = "trinacria",
        turn = 200,
        conds = null,
        event = { name = "DALVIANO_MERCENARIES_OFFER", title = "Dalviano Mercenaries Offer",
                 body = "Bartolomeo and his company are between contracts and offer their swords to trinacria. The price of the contract is 10000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Bartolomeo", type = "named character", age = 43, x = 150, y = 262, label = "Bartolomeo_dAlviano1", portrait = "Bartolomeo_dAlviano", family = false, traits = [["Biography_Bartolomeo_dAlviano", 1], ["LoyaltyStarter", 1], ["Ethnic_Umbrian", 1], ["Condottiere_Leader", 1], ["guelpf", 2], ["Military_Edu", 3], ["Brave", 1], ["GoodCommander", 2], ["GoodRiskyDefender", 1], ["Bloodthirsty", 1], ["BattleDread", 1], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bartolomeo_dAlviano1 mercenary_captain" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "papal_states", name = "Bartolomeo", type = "named character", age = 43, x = 150, y = 262, label = "Bartolomeo_dAlviano1", portrait = "Bartolomeo_dAlviano", family = false, traits = [["Biography_Bartolomeo_dAlviano", 1], ["LoyaltyStarter", 1], ["Ethnic_Umbrian", 1], ["Condottiere_Leader", 1], ["guelpf", 2], ["Military_Edu", 3], ["Brave", 1], ["GoodCommander", 2], ["GoodRiskyDefender", 1], ["Bloodthirsty", 1], ["BattleDread", 1], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bartolomeo_dAlviano1 mercenary_captain" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Mounted Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Rotulari, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "dalviano_mercenaries_offer_t200_venice",
        faction = "venice",
        turn = 200,
        conds = null,
        event = { name = "DALVIANO_MERCENARIES_OFFER", title = "Dalviano Mercenaries Offer",
                 body = "Bartolomeo and his company are between contracts and offer their swords to venice. The price of the contract is 10000 florins.", factions = ["venice"] },
        pre = [],
        accept = [
            { op = "army", faction = "venice", subFaction = null, name = "Bartolomeo", type = "named character", age = 43, x = 130, y = 350, label = "Bartolomeo_dAlviano1", portrait = "Bartolomeo_dAlviano", family = false, traits = [["Biography_Bartolomeo_dAlviano", 1], ["LoyaltyStarter", 1], ["Ethnic_Umbrian", 1], ["Condottiere_Leader", 1], ["guelpf", 2], ["Military_Edu", 3], ["Brave", 1], ["GoodCommander", 2], ["GoodRiskyDefender", 1], ["Bloodthirsty", 1], ["BattleDread", 1], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bartolomeo_dAlviano1 mercenary_captain" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "venice -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 358" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["venice"] },
            { op = "army", faction = "slave", subFaction = "papal_states", name = "Bartolomeo", type = "named character", age = 43, x = 130, y = 350, label = "Bartolomeo_dAlviano1", portrait = "Bartolomeo_dAlviano", family = false, traits = [["Biography_Bartolomeo_dAlviano", 1], ["LoyaltyStarter", 1], ["Ethnic_Umbrian", 1], ["Condottiere_Leader", 1], ["guelpf", 2], ["Military_Edu", 3], ["Brave", 1], ["GoodCommander", 2], ["GoodRiskyDefender", 1], ["Bloodthirsty", 1], ["BattleDread", 1], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Condottieri Heavy Cavalry", 4, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Bartolomeo_dAlviano1 mercenary_captain" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condottieri Heavy Cavalry, num 2, exp 2, arm 1, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Mounted Arquebusiers, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condotta Pikemen, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Rotulari, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Bartolomeo_dAlviano1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "126, 358" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "trivulzio_mercenaries_offer_t92_trinacria",
        faction = "trinacria",
        turn = 92,
        conds = null,
        event = { name = "TRIVULZIO_MERCENARIES_OFFER", title = "Trivulzio Mercenaries Offer",
                 body = "Gian_Giacomo and his company are between contracts and offer their swords to trinacria. The price of the contract is 10000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Gian_Giacomo", type = "named character", age = 31, x = 150, y = 262, label = "Trivulzio1", portrait = "Trivulzio", family = false, traits = [["Biography_Trivulzio", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Ethnic_Milanese", 1], ["Condottiere_Leader", 1], ["Mercenary_Leader", 1], ["guelpf", 2], ["Military_Edu", 2], ["Brave", 1], ["Loyal", 1], ["GoodAttacker", 1], ["Bloodthirsty", 1], ["StrategyDread", 2], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Trivulzio1 mercenary_captain" },
            { op = "unit", args = "Trivulzio1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "papal_states", name = "Gian_Giacomo", type = "named character", age = 31, x = 150, y = 262, label = "Trivulzio1", portrait = "Trivulzio", family = false, traits = [["Biography_Trivulzio", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Ethnic_Milanese", 1], ["Condottiere_Leader", 1], ["Mercenary_Leader", 1], ["guelpf", 2], ["Military_Edu", 2], ["Brave", 1], ["Loyal", 1], ["GoodAttacker", 1], ["Bloodthirsty", 1], ["StrategyDread", 2], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Trivulzio1 mercenary_captain" },
            { op = "unit", args = "Trivulzio1, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Italian Pavise Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "trivulzio_mercenaries_offer_t92_florence",
        faction = "florence",
        turn = 92,
        conds = null,
        event = { name = "TRIVULZIO_MERCENARIES_OFFER", title = "Trivulzio Mercenaries Offer",
                 body = "Gian_Giacomo and his company are between contracts and offer their swords to florence. The price of the contract is 10000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Gian_Giacomo", type = "named character", age = 31, x = 114, y = 323, label = "Trivulzio1", portrait = "Trivulzio", family = false, traits = [["Biography_Trivulzio", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Ethnic_Milanese", 1], ["Condottiere_Leader", 1], ["Mercenary_Leader", 1], ["guelpf", 2], ["Military_Edu", 2], ["Brave", 1], ["Loyal", 1], ["GoodAttacker", 1], ["Bloodthirsty", 1], ["StrategyDread", 2], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Trivulzio1 mercenary_captain" },
            { op = "unit", args = "Trivulzio1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 331" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "papal_states", name = "Gian_Giacomo", type = "named character", age = 31, x = 114, y = 323, label = "Trivulzio1", portrait = "Trivulzio", family = false, traits = [["Biography_Trivulzio", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Ethnic_Milanese", 1], ["Condottiere_Leader", 1], ["Mercenary_Leader", 1], ["guelpf", 2], ["Military_Edu", 2], ["Brave", 1], ["Loyal", 1], ["GoodAttacker", 1], ["Bloodthirsty", 1], ["StrategyDread", 2], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Trivulzio1 mercenary_captain" },
            { op = "unit", args = "Trivulzio1, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Italian Pavise Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 331" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "trivulzio_mercenaries_offer_t92_milan",
        faction = "milan",
        turn = 92,
        conds = null,
        event = { name = "TRIVULZIO_MERCENARIES_OFFER", title = "Trivulzio Mercenaries Offer",
                 body = "Gian_Giacomo and his company are between contracts and offer their swords to milan. The price of the contract is 10000 florins.", factions = ["milan"] },
        pre = [],
        accept = [
            { op = "army", faction = "milan", subFaction = null, name = "Gian_Giacomo", type = "named character", age = 31, x = 89, y = 354, label = "Trivulzio1", portrait = "Trivulzio", family = false, traits = [["Biography_Trivulzio", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Ethnic_Milanese", 1], ["Condottiere_Leader", 1], ["Mercenary_Leader", 1], ["guelpf", 2], ["Military_Edu", 2], ["Brave", 1], ["Loyal", 1], ["GoodAttacker", 1], ["Bloodthirsty", 1], ["StrategyDread", 2], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Trivulzio1 mercenary_captain" },
            { op = "unit", args = "Trivulzio1, Condottieri Heavy Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Lanze Spezzate Cavalry, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "milan -10000" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["milan"] },
            { op = "army", faction = "slave", subFaction = "papal_states", name = "Gian_Giacomo", type = "named character", age = 31, x = 89, y = 354, label = "Trivulzio1", portrait = "Trivulzio", family = false, traits = [["Biography_Trivulzio", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Ethnic_Milanese", 1], ["Condottiere_Leader", 1], ["Mercenary_Leader", 1], ["guelpf", 2], ["Military_Edu", 2], ["Brave", 1], ["Loyal", 1], ["GoodAttacker", 1], ["Bloodthirsty", 1], ["StrategyDread", 2], ["Intelligent", 1], ["MilitaryInclination", 1], ["EthnoDetermined", 1], ["Condottieri_lvl", 1], ["Loyalty_Bonus", 1]], units = [["Condottieri Heavy Cavalry", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Trivulzio1 mercenary_captain" },
            { op = "unit", args = "Trivulzio1, Condottieri Heavy Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Italian Pavise Spearmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Dismounted Armigeri, num 4, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Trivulzio1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "85, 362" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "borgia_mercenaries_offer_t200_trinacria",
        faction = "trinacria",
        turn = 200,
        conds = null,
        event = { name = "BORGIA_MERCENARIES_OFFER", title = "Borgia Mercenaries Offer",
                 body = "Cesare and his company are between contracts and offer their swords to trinacria. The price of the contract is 15000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "army", faction = "trinacria", subFaction = null, name = "Cesare", type = "named character", age = 23, x = 131, y = 282, label = "Cesare_Borgia1", portrait = "Cesare_Borgia", family = false, traits = [["Biography_Cesare_Borgia", 1], ["Ethnic_Aragonese", 1], ["BastardSon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["Intelligent", 3], ["Energetic", 4], ["GoodCommander", 1], ["DeceiverVirtue", 2], ["PoliticsSkill", 2], ["Western_Edu", 3], ["Bloodthirsty", 1], ["GoodRiskyAttacker", 1], ["BattleDread", 2], ["Gregarious", 3], ["GoodAdministrator", 2], ["Drink", 1], ["Near_Loyalty", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Late Aragonese Bodyguard", 2, 1, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 duke_of_romagna" },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 mercenary_captain" },
            { op = "unit", args = "Cesare_Borgia1, Bracceschi Knights, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Sienese Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["trinacria"] },
            { op = "army", faction = "slave", subFaction = "papal_states", name = "Cesare", type = "named character", age = 23, x = 131, y = 282, label = "Cesare_Borgia1", portrait = "Cesare_Borgia", family = false, traits = [["Biography_Cesare_Borgia", 1], ["Ethnic_Aragonese", 1], ["BastardSon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["Intelligent", 3], ["DeceiverVirtue", 2], ["PoliticsSkill", 2], ["Energetic", 4], ["GoodCommander", 2], ["Western_Edu", 3], ["Bloodthirsty", 1], ["GoodRiskyAttacker", 1], ["BattleDread", 2], ["Gregarious", 3], ["GoodAdministrator", 2], ["Drink", 1], ["Near_Loyalty", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Late Aragonese Bodyguard", 3, 1, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 duke_of_romagna" },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 mercenary_captain" },
            { op = "unit", args = "Cesare_Borgia1, Bracceschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Bracceschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Italian Pavise Spearmen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "146, 270" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "borgia_mercenaries_offer_t200_florence",
        faction = "florence",
        turn = 200,
        conds = null,
        event = { name = "BORGIA_MERCENARIES_OFFER", title = "Borgia Mercenaries Offer",
                 body = "Cesare and his company are between contracts and offer their swords to florence. The price of the contract is 15000 florins.", factions = ["florence"] },
        pre = [],
        accept = [
            { op = "army", faction = "florence", subFaction = null, name = "Cesare", type = "named character", age = 23, x = 114, y = 323, label = "Cesare_Borgia1", portrait = "Cesare_Borgia", family = false, traits = [["Biography_Cesare_Borgia", 1], ["Ethnic_Aragonese", 1], ["BastardSon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["Intelligent", 3], ["Energetic", 4], ["GoodCommander", 1], ["DeceiverVirtue", 2], ["PoliticsSkill", 2], ["Western_Edu", 3], ["Bloodthirsty", 1], ["GoodRiskyAttacker", 1], ["BattleDread", 2], ["Gregarious", 3], ["GoodAdministrator", 2], ["Drink", 1], ["Near_Loyalty", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Late Italian Bodyguard", 2, 1, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 duke_of_romagna" },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 mercenary_captain" },
            { op = "unit", args = "Cesare_Borgia1, Bracceschi Knights, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Sienese Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "florence -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 331" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["florence"] },
            { op = "army", faction = "slave", subFaction = "papal_states", name = "Cesare", type = "named character", age = 23, x = 114, y = 323, label = "Cesare_Borgia1", portrait = "Cesare_Borgia", family = false, traits = [["Biography_Cesare_Borgia", 1], ["Ethnic_Aragonese", 1], ["BastardSon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["Intelligent", 3], ["Energetic", 4], ["GoodCommander", 2], ["DeceiverVirtue", 2], ["PoliticsSkill", 2], ["Western_Edu", 3], ["Bloodthirsty", 1], ["GoodRiskyAttacker", 1], ["BattleDread", 2], ["Gregarious", 3], ["GoodAdministrator", 2], ["Drink", 1], ["Near_Loyalty", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Late Aragonese Bodyguard", 3, 1, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 duke_of_romagna" },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 mercenary_captain" },
            { op = "unit", args = "Cesare_Borgia1, Bracceschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Bracceschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Italian Pavise Spearmen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "110, 331" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "borgia_mercenaries_offer_t200_ferrara",
        faction = "ferrara",
        turn = 200,
        conds = null,
        event = { name = "BORGIA_MERCENARIES_OFFER", title = "Borgia Mercenaries Offer",
                 body = "Cesare and his company are between contracts and offer their swords to ferrara. The price of the contract is 15000 florins.", factions = ["ferrara"] },
        pre = [],
        accept = [
            { op = "army", faction = "ferrara", subFaction = null, name = "Cesare", type = "named character", age = 23, x = 124, y = 336, label = "Cesare_Borgia1", portrait = "Cesare_Borgia", family = false, traits = [["Biography_Cesare_Borgia", 1], ["Ethnic_Aragonese", 1], ["BastardSon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["Intelligent", 3], ["Energetic", 4], ["GoodCommander", 1], ["DeceiverVirtue", 2], ["PoliticsSkill", 2], ["Western_Edu", 3], ["Bloodthirsty", 1], ["GoodRiskyAttacker", 1], ["BattleDread", 2], ["Gregarious", 3], ["GoodAdministrator", 2], ["Drink", 1], ["Near_Loyalty", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Late Italian Bodyguard", 2, 1, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 duke_of_romagna" },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 mercenary_captain" },
            { op = "unit", args = "Cesare_Borgia1, Bracceschi Knights, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Braccheschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Sienese Handgunners, num 1, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "ferrara -15000" },
            { op = "camera", cmd = "move_strat_camera", args = "120, 342" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_CONDOTTA_COMPANY", title = "Traitor Condotta Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["ferrara"] },
            { op = "army", faction = "slave", subFaction = "papal_states", name = "Cesare", type = "named character", age = 23, x = 124, y = 336, label = "Cesare_Borgia1", portrait = "Cesare_Borgia", family = false, traits = [["Biography_Cesare_Borgia", 1], ["Ethnic_Aragonese", 1], ["BastardSon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Condottiere_Leader", 1], ["Intelligent", 3], ["Energetic", 4], ["GoodCommander", 2], ["DeceiverVirtue", 2], ["PoliticsSkill", 2], ["Western_Edu", 3], ["Bloodthirsty", 1], ["GoodRiskyAttacker", 1], ["BattleDread", 2], ["Gregarious", 3], ["GoodAdministrator", 2], ["Drink", 1], ["Near_Loyalty", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Condottieri_lvl", 1]], units = [["Late Aragonese Bodyguard", 3, 1, 1]] },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 duke_of_romagna" },
            { op = "console", cmd = "give_ancillary", args = "Cesare_Borgia1 mercenary_captain" },
            { op = "unit", args = "Cesare_Borgia1, Bracceschi Knights, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Lanze Spezzate Cavalry, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Mounted Arquebusiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Bracceschi Pikemen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Italian Pavise Spearmen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Dismounted Armigeri, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Condotta Handgunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, Sienese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, NE Mortar, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Cesare_Borgia1, NE Culverin, num 1, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "120, 342" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "aksamit_mercenaries_offer_t40_austria",
        faction = "austria",
        turn = 40,
        conds = ["I_SettlementOwner Kassa = austria"],
        event = { name = "AKSAMIT_MERCENARIES_OFFER", title = "Aksamit Mercenaries Offer",
                 body = "Peter and his company are between contracts and offer their swords to austria. The price of the contract is 7000 florins.", factions = ["austria"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "austria -7000" },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null, name = "Peter", type = "named character", age = 50, x = 258, y = 413, label = "Petr_Aksamit1", portrait = "Petr_Aksamit", family = false, traits = [["Biography_Petr_Aksamit", 1], ["Ethnic_Bohemian", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 2], ["Disloyal", 2], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Austrian Late Bodyguard", 4, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Aksamit1 Hussites" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_HUSSITE_COMPANY", title = "Traitor Hussite Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["austria"] },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = "austria", name = "Petr", type = "named character", age = 50, x = 258, y = 413, label = "Petr_Aksamit1", portrait = "Petr_Aksamit", family = false, traits = [["Biography_Petr_Aksamit", 1], ["Ethnic_Bohemian", 1], ["Hussite", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 3], ["Disloyal", 3], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 4, 0, 0], ["Lesser Knights", 2, 0, 0], ["Lesser Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Macemen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Handgunners", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Aksamit1 Hussites" }
        ],
    },
    {
        key = "komorowski_mercenaries_offer_t100_hungary",
        faction = "hungary",
        turn = 100,
        conds = ["I_SettlementOwner Kassa = hungary"],
        event = { name = "KOMOROWSKI_MERCENARIES_OFFER", title = "Komorowski Mercenaries Offer",
                 body = "Peter and his company are between contracts and offer their swords to hungary. The price of the contract is 8000 florins.", factions = ["hungary"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "hungary", subFaction = null, name = "Peter", type = "named character", age = 40, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 2], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 4, 0, 0], ["Polish Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_HUSSITE_COMPANY", title = "Traitor Hussite Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["hungary"] },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = "bohemia", name = "Petr", type = "named character", age = 50, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["Hussite", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 3], ["Disloyal", 3], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 4, 0, 0], ["Polish Knights", 2, 0, 0], ["Lesser Knights", 2, 0, 0], ["Lesser Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Handgunners", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
    },
    {
        key = "komorowski_mercenaries_offer_t100_poland",
        faction = "poland",
        turn = 100,
        conds = ["I_SettlementOwner Kassa = poland"],
        event = { name = "KOMOROWSKI_MERCENARIES_OFFER", title = "Komorowski Mercenaries Offer",
                 body = "Piotr and his company are between contracts and offer their swords to poland. The price of the contract is 8000 florins.", factions = ["poland"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "poland -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "poland", subFaction = null, name = "Piotr", type = "named character", age = 40, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 2], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Bohemian Bodyguard", 4, 0, 0], ["Polish Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_HUSSITE_COMPANY", title = "Traitor Hussite Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["poland"] },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = "bohemia", name = "Petr", type = "named character", age = 50, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["Hussite", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 3], ["Disloyal", 3], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 4, 0, 0], ["Lesser Knights", 2, 0, 0], ["Lesser Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Macemen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Handgunners", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
    },
    {
        key = "komorowski_mercenaries_offer_t100_austria",
        faction = "austria",
        turn = 100,
        conds = ["I_SettlementOwner Kassa = austria"],
        event = { name = "KOMOROWSKI_MERCENARIES_OFFER", title = "Komorowski Mercenaries Offer",
                 body = "Peter and his company are between contracts and offer their swords to austria. The price of the contract is 8000 florins.", factions = ["austria"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "austria -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null, name = "Peter", type = "named character", age = 40, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 2], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Austrian Late Bodyguard", 4, 0, 0], ["Polish Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_HUSSITE_COMPANY", title = "Traitor Hussite Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["austria"] },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = "austria", name = "Petr", type = "named character", age = 50, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["Hussite", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 3], ["Disloyal", 3], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 4, 0, 0], ["Lesser Knights", 2, 0, 0], ["Lesser Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Macemen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Handgunners", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
    },
    {
        key = "komorowski_mercenaries_offer_t100_wallachia",
        faction = "wallachia",
        turn = 100,
        conds = ["I_SettlementOwner Kassa = wallachia"],
        event = { name = "KOMOROWSKI_MERCENARIES_OFFER", title = "Komorowski Mercenaries Offer",
                 body = "Petru and his company are between contracts and offer their swords to wallachia. The price of the contract is 8000 florins.", factions = ["wallachia"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "wallachia -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wallachia", subFaction = null, name = "Petru", type = "named character", age = 40, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 2], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Garda Domneasca", 4, 0, 0], ["Polish Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_HUSSITE_COMPANY", title = "Traitor Hussite Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["wallachia"] },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = "austria", name = "Petr", type = "named character", age = 50, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["Hussite", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 3], ["Disloyal", 3], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 4, 0, 0], ["Lesser Knights", 2, 0, 0], ["Lesser Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Macemen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Handgunners", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
    },
    {
        key = "komorowski_mercenaries_offer_t100_moldova",
        faction = "moldova",
        turn = 100,
        conds = ["I_SettlementOwner Kassa = moldova"],
        event = { name = "KOMOROWSKI_MERCENARIES_OFFER", title = "Komorowski Mercenaries Offer",
                 body = "Petru and his company are between contracts and offer their swords to moldova. The price of the contract is 8000 florins.", factions = ["moldova"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "moldova -8000" },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "moldova", subFaction = null, name = "Petru", type = "named character", age = 40, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 2], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Garda Domneasca", 4, 0, 0], ["Polish Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_HUSSITE_COMPANY", title = "Traitor Hussite Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["moldova"] },
            { op = "camera", cmd = "move_strat_camera", args = "254, 421" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "slave", subFaction = "austria", name = "Petr", type = "named character", age = 50, x = 258, y = 413, label = "Petr_Komorowski1", portrait = "Hussite_General", family = false, traits = [["Biography_Petr_Komorowski", 1], ["Ethnic_Polish", 1], ["Hussite", 1], ["ReligionStarter", 1], ["LoyaltyStarter", 1], ["NaturalMilitarySkill", 2], ["Bloodthirsty", 1], ["Rabblerouser", 4], ["GoodCommander", 3], ["Disloyal", 3], ["TacticalSkill", 1], ["Authoritarian", 1], ["Gregarious", 2], ["GoodTaxman", 2], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 4, 0, 0], ["Lesser Knights", 2, 0, 0], ["Lesser Knights", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Hussite Halberdiers", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Flailmen", 2, 0, 0], ["Bohemian Macemen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Crossbowmen", 2, 0, 0], ["Hussite Pavise Handgunners", 2, 0, 0], ["carrohus crew1", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Petr_Komorowski1 Hussites" }
        ],
    },
    {
        key = "krokodeilos_offer_t48_venice",
        faction = "venice",
        turn = 48,
        conds = ["I_SettlementOwner Modon = venice"],
        event = { name = "KROKODEILOS_OFFER", title = "Krokodeilos Offer",
                 body = "Epifanio and his company are between contracts and offer their swords to venice. The price of the contract is 6000 florins.", factions = ["venice"] },
        pre = [],
        accept = [
            { op = "army", faction = "venice", subFaction = null, name = "Epifanio", type = "named character", age = 35, x = 265, y = 179, label = "Krokodeilos_Kladas1", portrait = "Krokodeilos_Kladas", family = false, traits = [["Biography_Krokodeilos_Kladas2", 1], ["Ethnic_Albanian", 1], ["Mercenary_Leader", 1], ["Brave", 2], ["Bloodthirsty", 1], ["Disloyal", 2], ["MilitaryInclination", 1], ["Greek_Edu", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["BattleDread", 2], ["Gregarious", 2], ["NightBattleCapable", 1], ["HatesOttoman", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Arvanite Heavy Lancers", 6, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Krokodeilos_Kladas1 stradiot_captain" },
            { op = "unit", args = "Krokodeilos_Kladas1, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Stradiots, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "venice -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "261, 187" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["venice"] },
            { op = "army", faction = "slave", subFaction = null, name = "Krokodeilos", type = "named character", age = 20, x = 265, y = 179, label = "Krokodeilos_Kladas1", portrait = null, family = false, traits = [], units = [["Arvanite Heavy Lancers", 6, 0, 0]] },
            { op = "unit", args = "Krokodeilos_Kladas1, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Stradiots, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Albanian Horse Archers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Kontaratoi, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Akontistai Javelinmen, num 3, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "261, 187" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "krokodeilos_offer_t48_epirus",
        faction = "epirus",
        turn = 48,
        conds = null,
        event = { name = "KROKODEILOS_OFFER", title = "Krokodeilos Offer",
                 body = "Epifanio and his company are between contracts and offer their swords to epirus. The price of the contract is 6000 florins.", factions = ["epirus"] },
        pre = [],
        accept = [
            { op = "army", faction = "epirus", subFaction = null, name = "Epifanio", type = "named character", age = 35, x = 256, y = 214, label = "Krokodeilos_Kladas1", portrait = "Krokodeilos_Kladas", family = false, traits = [["Biography_Krokodeilos_Kladas2", 1], ["Ethnic_Albanian", 1], ["Mercenary_Leader", 1], ["Brave", 2], ["Bloodthirsty", 1], ["Disloyal", 2], ["MilitaryInclination", 1], ["Greek_Edu", 2], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["BattleDread", 2], ["Gregarious", 2], ["NightBattleCapable", 1], ["HatesOttoman", 1], ["EthnoDetermined", 1], ["Loyalty_Bonus", 1]], units = [["Arvanite Heavy Lancers", 6, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Krokodeilos_Kladas1 stradiot_captain" },
            { op = "unit", args = "Krokodeilos_Kladas1, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Stradiots, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "epirus -6000" },
            { op = "camera", cmd = "move_strat_camera", args = "252, 223" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", factions = ["epirus"] },
            { op = "army", faction = "slave", subFaction = null, name = "Krokodeilos", type = "named character", age = 20, x = 256, y = 214, label = "Krokodeilos_Kladas1", portrait = null, family = false, traits = [], units = [["Arvanite Heavy Lancers", 6, 0, 0]] },
            { op = "unit", args = "Krokodeilos_Kladas1, Arvanite Heavy Lancers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Stradiots, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Albanian Horse Archers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Kontaratoi, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Krokodeilos_Kladas1, Akontistai Javelinmen, num 3, exp 2, arm 0, wep 0" },
            { op = "camera", cmd = "move_strat_camera", args = "252, 223" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
    },
    {
        key = "gran_capitan_rising_t188_trinacria",
        faction = "trinacria",
        turn = 188,
        conds = null,
        event = { name = "GRAN_CAPITAN_RISING", title = "Gran Capitan Rising",
                 body = "Gonzalo de_Cordoba and his company are between contracts and offer their swords to trinacria. The price of the contract is 12000 florins.", factions = ["trinacria"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "trinacria -12000" },
            { op = "counter", name = "GRAN_CAPITAN_RISING_accepted", value = 0 },
            { op = "army", faction = "trinacria", subFaction = null, name = "Gonzalo de_Cordoba", type = "named character", age = 42, x = 157, y = 202, label = "El_Gran_Capitan1", portrait = "El_Gran_Capitan", family = false, traits = [["Biography_El_Gran_Capitan", 1], ["Ethnic_Castillian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Military_Edu", 4], ["NaturalMilitarySkill", 3], ["VictorVirtue", 1], ["TacticalSkill", 3], ["GoodCommander", 3], ["Brave", 2], ["LogisticalSkill", 1], ["Gregarious", 3], ["Bloodthirsty", 1], ["ExpensiveTastes", 2], ["PublicFaith", 2], ["MilitaryInclination", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1], ["Loyalty_Bonus", 2]], units = [["Late Aragonese Bodyguard", 4, 0, 0], ["Colunela Pikemen", 2, 0, 0], ["Colunela Pikemen", 2, 0, 0], ["Rodeleros", 2, 0, 0], ["Rodeleros", 2, 0, 0], ["Spanish Arquebusiers", 2, 0, 0], ["Spanish Arquebusiers", 2, 0, 0], ["NE Basilisk", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "El_Gran_Capitan1 captain_ordinance_hun" },
            { op = "console", cmd = "give_ancillary", args = "El_Gran_Capitan1 drillmaster" },
            { op = "console", cmd = "give_ancillary", args = "El_Gran_Capitan1 diego_paredes" },
            { op = "camera", cmd = "move_strat_camera", args = "153, 210" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [],
    },
    {
        key = "albert_of_saxony_rising_t108_austria",
        faction = "austria",
        turn = 108,
        conds = null,
        event = { name = "ALBERT_OF_SAXONY_RISING", title = "Albert of Saxony Rising",
                 body = "Albrecht von_Sachsen and his company are between contracts and offer their swords to austria. The price of the contract is 5000 florins.", factions = ["austria"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "austria -5000" },
            { op = "army", faction = "austria", subFaction = null, name = "Albrecht von_Sachsen", type = "named character", age = 32, x = 179, y = 399, label = "Albrecht_of_Saxony1", portrait = "Albrecht_of_Saxony", family = false, traits = [["Biography_Albrecht_of_Saxony", 1], ["Ethnic_Saxon", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["MilitaryInclination", 1], ["Loyal", 3], ["Brave", 3], ["NaturalMilitarySkill", 2], ["BattleChivalry", 2], ["TourneyKnight", 3], ["Military_Edu", 3], ["GoodCommander", 1], ["PublicFaith", 1], ["HaleAndHearty", 6], ["EthnoDetermined", 1]], units = [["Austrian Late Bodyguard", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Polearm Militia", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Albrecht_of_Saxony1 knight_chivalrous" }
        ],
        decline = [],
    },
    {
        key = "black_army_mercs_t80_hungary",
        faction = "hungary",
        turn = 80,
        conds = null,
        event = { name = "BLACK_ARMY_MERCS", title = "Black Army Mercs",
                 body = "Vilmos and his company are between contracts and offer their swords to hungary. The price of the contract is 6000 florins.", factions = ["hungary"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary -6000" },
            { op = "army", faction = "hungary", subFaction = null, name = "Vilmos", type = "named character", age = 31, x = 224, y = 392, label = "Wilhelm_Tettauer1", portrait = "Black_Army_Captain", family = false, traits = [["Biography_Wilhelm_Tettauer", 1], ["Ethnic_Austrian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["Military_Edu", 3], ["Brave", 1], ["Loyal", 2], ["GoodCommander", 1], ["HaleAndHearty", 5], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Armati Halberdiers", 3, 0, 0], ["NE Culverin", 3, 0, 0]] },
            { op = "camera", cmd = "move_strat_camera", args = "220, 400" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [],
    },
    {
        key = "black_army_mercs1_t85_hungary",
        faction = "hungary",
        turn = 85,
        conds = null,
        event = { name = "BLACK_ARMY_MERCS1", title = "Black Army Mercs1",
                 body = "Ferenc and his company are between contracts and offer their swords to hungary. The price of the contract is 6000 florins.", factions = ["hungary"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary -6000" },
            { op = "army", faction = "hungary", subFaction = null, name = "Ferenc", type = "named character", age = 40, x = 224, y = 392, label = "Ferenc_Hag1", portrait = "Black_Army_Captain", family = false, traits = [["Biography_Ferenc_Hag", 1], ["Ethnic_Bohemian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["Military_Edu", 3], ["Brave", 1], ["Loyal", 2], ["GoodCommander", 1], ["HaleAndHearty", 5], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Armati Halberdiers", 3, 0, 0], ["NE Culverin", 3, 0, 0]] },
            { op = "camera", cmd = "move_strat_camera", args = "220, 400" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [],
    },
    {
        key = "black_army_mercs2_t96_hungary",
        faction = "hungary",
        turn = 96,
        conds = null,
        event = { name = "BLACK_ARMY_MERCS2", title = "Black Army Mercs2",
                 body = "Janos and his company are between contracts and offer their swords to hungary. The price of the contract is 6000 florins.", factions = ["hungary"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary -6000" },
            { op = "army", faction = "hungary", subFaction = null, name = "Janos", type = "named character", age = 40, x = 224, y = 392, label = "Jan_Zeleni1", portrait = "Black_Army_Captain", family = false, traits = [["Biography_Jan_Zeleni", 1], ["Ethnic_Bohemian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["Military_Edu", 3], ["Brave", 1], ["Loyal", 2], ["GoodCommander", 1], ["HaleAndHearty", 5], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Armati Halberdiers", 3, 0, 0], ["NE Culverin", 3, 0, 0]] },
            { op = "camera", cmd = "move_strat_camera", args = "220, 400" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [],
    },
    {
        key = "black_army_mercs2_t124_hungary",
        faction = "hungary",
        turn = 124,
        conds = null,
        event = { name = "BLACK_ARMY_MERCS2", title = "Black Army Mercs2",
                 body = "Janos and his company are between contracts and offer their swords to hungary. The price of the contract is 5000 florins.", factions = ["hungary"] },
        pre = [],
        accept = [
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary -5000" },
            { op = "army", faction = "hungary", subFaction = null, name = "Janos", type = "named character", age = 30, x = 224, y = 392, label = "Janos_Haugwitz1", portrait = "Janos_Haugwitz", family = false, traits = [["Biography_Janos_Haugwitz", 1], ["Ethnic_Silesian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["Military_Edu", 3], ["Brave", 1], ["Loyal", 2], ["GoodCommander", 2], ["HaleAndHearty", 5], ["MilitaryInclination", 1], ["EthnoDetermined", 1]], units = [["Late Royal Banderium", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Royal Heavy Cavalry", 3, 0, 0], ["Armati Halberdiers", 3, 0, 0], ["NE Culverin", 3, 0, 0]] },
            { op = "camera", cmd = "move_strat_camera", args = "220, 400" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [],
    },
    {
        key = "serbian_mercenaries_offer_t312_hungary",
        faction = "hungary",
        turn = 312,
        conds = null,
        event = { name = "SERBIAN_MERCENARIES_OFFER", title = "Serbian Mercenaries Offer",
                 body = "Janos and his company are between contracts and offer their swords to hungary. The price of the contract is 20000 florins.", factions = ["hungary"] },
        pre = [],
        accept = [
            { op = "army", faction = "hungary", subFaction = null, name = "Janos", type = "named character", age = 34, x = 240, y = 354, label = "Jovan_Nenad1", portrait = "Jovan_Nenad", family = false, traits = [["Biography_Jovan_Nenad1", 1], ["Ethnic_Serbian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["NaturalMilitarySkill", 3], ["StrategyChivalry", 1], ["PublicFaith", 2], ["TacticalSkill", 1], ["Brave", 1], ["InspiringSpeaker", 2], ["Just", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5]], units = [["Serbian Knights", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jovan_Nenad1 mercenary_captain_ger" },
            { op = "unit", args = "Jovan_Nenad1, Serbian Knights, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Serbian Gusars Mercs, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Voynuk Auxiliaries, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Hajduks, num 2, exp 2, arm 0, wep 0" },
            { op = "cmd", cmd = "add_money", via = "script", args = "hungary -20000" },
            { op = "camera", cmd = "move_strat_camera", args = "237, 361" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" }
        ],
        decline = [
            { op = "event", name = "SERBIAN_MERCENARIES_TRAITOR", title = "Serbian Mercenaries Traitor", body = "The company, cheated of its pay, takes to the countryside.", factions = ["hungary"] },
            { op = "army", faction = "slave", subFaction = null, name = "Janos", type = "named character", age = 34, x = 245, y = 364, label = "Jovan_Nenad1", portrait = "Jovan_Nenad", family = false, traits = [["Biography_Jovan_Nenad1", 1], ["Ethnic_Serbian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Mercenary_Leader", 1], ["NaturalMilitarySkill", 3], ["StrategyChivalry", 1], ["PublicFaith", 2], ["TacticalSkill", 1], ["Brave", 1], ["InspiringSpeaker", 2], ["Just", 1], ["MilitaryInclination", 1], ["Military_Edu", 2], ["EthnoDetermined", 1], ["HaleAndHearty", 5]], units = [["Serbian Knights", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Jovan_Nenad1 mercenary_captain_ger" },
            { op = "unit", args = "Jovan_Nenad1, Serbian Vlastella, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Serbian Knights, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Serbian Gusars, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Dismounted Serbian Knights, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Serbian Heavy Spearmen, num 3, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Serbian Halberdiers, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Serbian Gunners, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Hajduks, num 2, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Jovan_Nenad1, Meropsi, num 2, exp 2, arm 0, wep 0" },
            { op = "army", faction = "slave", subFaction = null, name = "Radoslav", type = "named character", age = 37, x = 245, y = 363, label = "Radoslav_Celnik1", portrait = "serbian_rebel", family = false, traits = [["Biography_Radoslav_Celnik", 1], ["Ethnic_Slavonian", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1], ["Loyal", 2], ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["Energetic", 2], ["StrategicSkill", 1], ["Brave", 1], ["Gregarious", 2], ["PublicFaith", 1], ["MilitaryInclination", 1], ["Military_Edu", 1], ["EthnoDetermined", 1], ["HaleAndHearty", 6], ["Wantschool", 32]], units = [["Serbian Bodyguard", 2, 0, 0]] },
            { op = "unit", args = "Radoslav_Celnik1, Serbian Knights, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Radoslav_Celnik1, Serbian Gusars, num 3, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Radoslav_Celnik1, Bastinik Heavy Infantry, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Radoslav_Celnik1, Voynuk Auxiliaries, num 3, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Radoslav_Celnik1, Serbian Halberdiers, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Radoslav_Celnik1, Hajduks, num 2, exp 1, arm 0, wep 0" },
            { op = "unit", args = "Radoslav_Celnik1, Meropsi, num 2, exp 1, arm 0, wep 0" },
            { op = "cmd", cmd = "siege_settlement", via = "script", args = "Jovan_Nenad1, Szeged, maintain" }
        ],
    },
    {
        key = "giovanni_giustiniani_longo_t20_byzantium",
        faction = "byzantium",
        turn = 20,
        conds = ["I_CompareCounter Giovanni_Giustiniani_Spawns = 0"],
        event = { name = "GIOVANNI_GIUSTINIANI_LONGO", title = "Giovanni Giustiniani Longo",
                 body = "Ioannes and his company are between contracts and offer their swords to byzantium. The price of the contract is 2500 florins.", factions = ["byzantium"] },
        pre = [],
        accept = [
            { op = "console", cmd = "add_money", args = "-2500" },
            { op = "army", faction = "byzantium", subFaction = null, name = "Ioannes", type = "named character", age = 20, x = 373, y = 264, label = "Giovanni_Giustiniani1", portrait = null, family = false, traits = [], units = [["Archontopoula", 4, 1, 0]] },
            { op = "unit", args = "Giovanni_Giustiniani1, Dismounted Armigeri, num 1, exp 2, arm 0, wep 0" },
            { op = "unit", args = "Giovanni_Giustiniani1, Merc Genoese Pavise Crossbowmen, num 2, exp 2, arm 0, wep 0" },
            { op = "army", faction = "byzantium", subFaction = null, name = "Markos", type = "admiral", age = 30, x = 374, y = 258, label = null, portrait = null, family = false, traits = [["Ethnic_Genoese", 1], ["EthnoDetermined", 1], ["Sailor", 2]], units = [["galley", 2, 0, 0]] }
        ],
        decline = [],
    },
]
// ---- machinery ----------------------------------------------------------------------------------------

local function log(msg) { println("mercenary offers: " + msg) }

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

// done: the old monitor terminated (fired once, guarded off, or its answer already recorded in a
// pre-move save - the popup, _accepted or _declined each prove it ran)
local function alreadyDone(c, o) {
    if (counter(c, DONE + o.key) > 0) return true
    if (counter(c, o.event.name) > 0
        || counter(c, o.event.name + "_accepted") > 0
        || counter(c, o.event.name + "_declined") > 0) {
        c.setEventCounter(DONE + o.key, 1)
        return true
    }
    return false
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

local function runOp(c, op) {
    switch (op.op) {
        case "event":
            // a notice popup inside a branch (HE_NEW_* / HE_TRAITOR_*): counter set, popup to the
            // named factions that are alive, suppressed under the kill switch
            local ids = []
            if (op.factions != null) {
                foreach (n in op.factions) {
                    local f = null
                    try { f = c.factionByName(n) } catch (_e) {}
                    if (f != null && f.valid)
                        ids.append(f.id)
                }
            }
            if (ids.len() == 0 || counter(c, POPUPS_OFF) > 0) {
                c.setEventCounter(op.name, 1)
                break
            }
            c.raiseEvent(op.name, op.title, op.body, false, -1, -1, ids)
            break
        case "army":
            spawnArmyOp(c, op)
            break
        case "agent":
            runCmd({ cmd = "spawn_character", via = "script", args = op.args })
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
        case "if":
            local ok = true
            foreach (cond in op.conds)
                if (!condHolds(cond)) { ok = false; break }
            if (ok)
                foreach (sub in op.ops)
                    runOp(c, sub)
            break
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

        // 1. resolve standing offers first - any faction's turn start, as soon as the answer is in
        foreach (o in OFFERS) {
            if (counter(c, PENDING + o.key) == 0) continue
            if (counter(c, o.event.name + "_accepted") > 0) {
                runOps(c, o.accept)
                c.setEventCounter(PENDING + o.key, 0)
                log(o.key + ": accepted, company delivered (turn " + turn + ")")
            }
            else if (counter(c, o.event.name + "_declined") > 0) {
                runOps(c, o.decline)
                c.setEventCounter(PENDING + o.key, 0)
                log(o.key + ": declined, the company walks (turn " + turn + ")")
            }
        }

        // 2. the old guards, kept per faction turn: AI-controlled or the kill switch terminates
        //    the monitor for good
        foreach (o in OFFERS) {
            if (o.faction != f.name) continue
            if (counter(c, DONE + o.key) > 0) continue
            if (counter(c, PENDING + o.key) > 0) continue
            if (condHolds("I_IsFactionAIControlled " + o.faction) || counter(c, POPUPS_OFF) > 0) {
                c.setEventCounter(DONE + o.key, 1)
                continue
            }
            if (turn != o.turn) continue
            if (alreadyDone(c, o)) continue
            local ok = true
            if (o.conds != null)
                foreach (cond in o.conds)
                    if (!condHolds(cond)) { ok = false; break }
            if (!ok) continue

            // fire: pre cleanups, then the choice popup. The answer counters are NOT reset
            // first - the old script relied on them starting at 0, and the BLACK_ARMY_MERCS2
            // re-offer depends on them keeping their old value.
            runOps(c, o.pre)
            c.raiseEvent(o.event.name, o.event.title, o.event.body, true, -1, -1, [f.id])
            c.setEventCounter(PENDING + o.key, 1)
            c.setEventCounter(DONE + o.key, 1)
            log(o.key + ": offered to " + o.faction + " (turn " + turn + ")")
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// Console handle: EX.mercOffers.report() prints every offer for the current campaign state
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.mercOffers <- {
    report = function() {
        local c = ::game.campaign()
        if (c == null) {
            log("no campaign open")
            return
        }
        local shown = 0
        foreach (o in OFFERS) {
            local done = counter(c, DONE + o.key)
            local pending = counter(c, PENDING + o.key)
            if (done > 0 && pending == 0) continue
            println("  " + o.key + ": turn " + o.turn + " (now " + c.turnNumber + "), faction " + o.faction
                + (done > 0 ? ", done" : "") + (pending > 0 ? ", PENDING" : ""))
            shown++
        }
        println("mercenary offers: " + shown + " offers not yet resolved at turn " + c.turnNumber)
    },
}

println("mercenary offers: ready (" + OFFERS.len() + " offers, first " + OFFERS[0].key
    + " turn " + OFFERS[0].turn + ", last " + OFFERS[OFFERS.len() - 1].key
    + " turn " + OFFERS[OFFERS.len() - 1].turn + ")")
