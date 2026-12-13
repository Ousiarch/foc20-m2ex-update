// Random mercenary offers (ported out of campaign_script.txt 8 Dec 2026).
//
// The recurring offers of the old mercenary script: the random-gated company offers that
// fired whenever the slave turn-end roll of the 'mercenary_companies' counter hit their
// number - the French, Turk, Vlach, Albanian, Hajduk, Russian, Tatar and Serbian bands,
// the Hospitaller reinforcements (three different companies behind one event name), the
// Imperial Army musters for a Holy_Roman_Emperor general, and Orban's guns. Rebuilt on
// the house API; the fixed-date offers live next door in mercenary_offers.nut.
//
// The Imperial Army came in TWO monitor sets in the old file: the mercenary-script set
// (bavaria, austria, wurttemberg) and an identical 'Impacts' set (bohemia, bavaria,
// austria, wurttemberg). Both are ported, keys '_impacts' mark the second set: while a
// gate value stands, those factions can be offered again after each answer, exactly as
// the duplicated monitors did. bohemia only ever had the Impacts set.
//
// How it works:
//   - the slave FactionTurnEnd roller runs verbatim through the campaign-script bridge
//     (runScriptCommand): the engine's own generate_random_counter keeps rolling
//     'mercenary_companies' 1..100 every turn, so the odds and the shared counter stream
//     are exactly the old ones
//   - at the offered faction's FactionTurnStart (CharacterTurnStart for the Imperial
//     Army entries, PreFactionTurnStart for Orban) the old guards are kept one for one:
//     an AI-controlled faction, the scripted_events_disabled counter, or (where the old
//     monitor had it) passing the turn limit terminates the entry for good
//   - a surviving entry offers when the roll equals its gate value (a monitor with
//     several gates became several entries, one per gate value - the Hospitaller and
//     Imperial companies differ per roll) and no offer with the same event name is
//     standing; the offer is a native choice popup through raiseEvent
//   - at the NEXT FactionTurnStart of any faction the answer is read and the accept or
//     decline ops run; then, exactly as the old script did, the answer counter and the
//     offer counter are reset so the next matching roll can offer again (Orban's
//     one-shot offer keeps its counters, as the old terminate_monitor did)
//   - the choice resolves one turn transition later than the old while-loop pause (the
//     house rule: a Squirrel handler never blocks the turn)
//
// Deliberate differences to the campaign_script monitors:
//   - random_name captains draw their name through CharacterRecord.randomiseName, from
//     the same per-faction name lists the engine used
//   - the decline-side 'if RandomPercent < 50' traitor-companies roll is evaluated
//     verbatim through game.evaluateCondition, keeping the engine's odds
//   - raiseEvent takes literal title/body strings (generated templates, edit freely)
//   - direction / battle_model on spawn_army lines are not ported (cosmetic only)
//   - Orban's factionless add_money is kept verbatim through runConsoleCommand, which
//     bills the local treasury, as the console command did
//
// Saves from before the move: the recurring entries are not seeded from the old event
// counters - the old script reset them after every answer, so a standing counter means
// nothing except for Orban's one-shot offer, which seeds done from its popup counter.
//
// Lives at <mod>/script/modules/random_mercenary_offers.nut. Deploy together with the
// stripped campaign_script.txt from this repository: both sides firing would double
// every offer.

const DONE = "rmo_done_"           // terminated entries, saved with the campaign
const PENDING = "rmo_pending_"      // offer standing, saved with the campaign
const POPUPS_OFF = "scripted_events_disabled"
const GATE = "mercenary_companies"  // the roller-fed counter the gates read

// 2026-12-12 camp interface (Paul): the neighbourhood bands - French, Turk, Vlach, Albanian,
// Hajduk, Serbian - muster through the mercenary camps now (EDB pools + mercenary_camps.nut
// offering the buildings); their popups are retired here. The far-travelling Russian and
// Tatar bands keep roaming, with the Hospitaller companies, the Imperial musters and Orban's
// guns. A pending offer from an older save still resolves: only the offer side is switched off.
// 2026-12-12 the band entries above (french/turk/vlach/albanian/hajduk/serbian) are tagged
// retired = true in ENTRIES - no key prefix list is kept.

// ---- the offers ----------------------------------------------------------------------

local ENTRIES = [
    {
        key = "he_french_mercenaries_offer_switzerland",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "switzerland",
        turn = null,
        turnMax = 208,
        conds = ["I_SettlementOwner Luzern = switzerland"],
        gateValue = 4,
        event = { name = "HE_FRENCH_MERCENARIES_OFFER", title = "He French Mercenaries Offer", body = "A mercenary company offers its services to switzerland. The price of the contract is 6000 florins.", factions = ["switzerland"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "switzerland, -6000" },
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "75, 400" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "switzerland", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 79, y = 392,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["French Knights", 3, 0, 0], ["English Men at Arms", 3, 0, 0], ["Flemish Pikemen", 3, 0, 0], ["English Longbowmen", 3, 0, 0], ["English Longbowmen", 3, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_FRENCH_COMPANY", title = "He Traitor French Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["switzerland"] },
                    { op = "camera", cmd = "move_strat_camera", args = "75, 400" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "france",
                      name = "Raynald", type = "named character", age = 38, x = 79, y = 392,
                      label = "french_army1", portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_French", 1], ["Mercenary_Leader", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["Rabblerouser", 4], ["BattleDread", 2], ["GoodCommander", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["French Knights", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["English Men at Arms", 2, 0, 0], ["Flemish Pikemen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Arbaletriers de Provence", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["Burgundian Archers", 2, 0, 0], ["Burgundian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "french_army1 mercenary_captain_ger" },
            ] },
        ]
    },
    {
        key = "he_french_mercenaries_offer_wurttemberg",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "wurttemberg",
        turn = null,
        turnMax = 208,
        conds = ["I_SettlementOwner Stuttgart = wurttemberg"],
        gateValue = 4,
        event = { name = "HE_FRENCH_MERCENARIES_OFFER", title = "He French Mercenaries Offer", body = "A mercenary company offers its services to wurttemberg. The price of the contract is 6000 florins.", factions = ["wurttemberg"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "wurttemberg, -6000" },
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "86, 429" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wurttemberg", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 90, y = 421,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["French Knights", 3, 0, 0], ["English Men at Arms", 3, 0, 0], ["Flemish Pikemen", 3, 0, 0], ["English Longbowmen", 3, 0, 0], ["English Longbowmen", 3, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_FRENCH_COMPANY", title = "He Traitor French Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["wurttemberg"] },
                    { op = "camera", cmd = "move_strat_camera", args = "86, 429" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "france",
                      name = "Raynald", type = "named character", age = 38, x = 90, y = 421,
                      label = "french_army1", portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_French", 1], ["Mercenary_Leader", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["Rabblerouser", 4], ["BattleDread", 2], ["GoodCommander", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["French Knights", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["English Men at Arms", 2, 0, 0], ["Flemish Pikemen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Arbaletriers de Provence", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["Burgundian Archers", 2, 0, 0], ["Burgundian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "french_army1 mercenary_captain_ger" },
            ] },
        ]
    },
    {
        key = "he_french_mercenaries_offer_bavaria",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "bavaria",
        turn = null,
        turnMax = 208,
        conds = ["I_SettlementOwner Munchen = bavaria"],
        gateValue = 4,
        event = { name = "HE_FRENCH_MERCENARIES_OFFER", title = "He French Mercenaries Offer", body = "A mercenary company offers its services to bavaria. The price of the contract is 6000 florins.", factions = ["bavaria"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "bavaria, -6000" },
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "121, 413" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bavaria", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 125, y = 405,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["French Knights", 3, 0, 0], ["English Men at Arms", 3, 0, 0], ["Flemish Pikemen", 3, 0, 0], ["English Longbowmen", 3, 0, 0], ["English Longbowmen", 3, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_FRENCH_COMPANY", title = "He Traitor French Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["bavaria"] },
                    { op = "camera", cmd = "move_strat_camera", args = "121, 413" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "france",
                      name = "Raynald", type = "named character", age = 38, x = 125, y = 405,
                      label = "french_army1", portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_French", 1], ["Mercenary_Leader", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["Rabblerouser", 4], ["BattleDread", 2], ["GoodCommander", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["French Knights", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["English Men at Arms", 2, 0, 0], ["Flemish Pikemen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Arbaletriers de Provence", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["Burgundian Archers", 2, 0, 0], ["Burgundian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "french_army1 mercenary_captain_ger" },
            ] },
        ]
    },
    {
        key = "he_french_mercenaries_offer_austria",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "austria",
        turn = null,
        turnMax = 208,
        conds = ["I_SettlementOwner Freiburg = austria"],
        gateValue = 4,
        event = { name = "HE_FRENCH_MERCENARIES_OFFER", title = "He French Mercenaries Offer", body = "A mercenary company offers its services to austria. The price of the contract is 6000 florins.", factions = ["austria"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "austria, -6000" },
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "69, 417" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 73, y = 409,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["French Knights", 3, 0, 0], ["English Men at Arms", 3, 0, 0], ["Flemish Pikemen", 3, 0, 0], ["English Longbowmen", 3, 0, 0], ["English Longbowmen", 3, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_FRENCH_COMPANY", title = "He Traitor French Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["austria"] },
                    { op = "camera", cmd = "move_strat_camera", args = "69, 417" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "france",
                      name = "Raynald", type = "named character", age = 38, x = 73, y = 409,
                      label = "french_army1", portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_French", 1], ["Mercenary_Leader", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["Rabblerouser", 4], ["BattleDread", 2], ["GoodCommander", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["French Knights", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["English Men at Arms", 2, 0, 0], ["Flemish Pikemen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Arbaletriers de Provence", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["Burgundian Archers", 2, 0, 0], ["Burgundian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "french_army1 mercenary_captain_ger" },
            ] },
        ]
    },
    {
        key = "he_french_mercenaries_offer_genoa",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "genoa",
        turn = null,
        turnMax = 208,
        conds = ["I_SettlementOwner Genova = genoa"],
        gateValue = 4,
        event = { name = "HE_FRENCH_MERCENARIES_OFFER", title = "He French Mercenaries Offer", body = "A mercenary company offers its services to genoa. The price of the contract is 6000 florins.", factions = ["genoa"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "genoa, -6000" },
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "75, 345" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "genoa", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 79, y = 337,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["French Knights", 3, 0, 0], ["English Men at Arms", 3, 0, 0], ["Flemish Pikemen", 3, 0, 0], ["English Longbowmen", 3, 0, 0], ["English Longbowmen", 3, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_FRENCH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_FRENCH_COMPANY", title = "He Traitor French Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["genoa"] },
                    { op = "camera", cmd = "move_strat_camera", args = "75, 345" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "france",
                      name = "Raynald", type = "named character", age = 38, x = 79, y = 337,
                      label = "french_army1", portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_French", 1], ["Mercenary_Leader", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["Rabblerouser", 4], ["BattleDread", 2], ["GoodCommander", 1], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["French Knights", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["Mounted Sergeants", 2, 0, 0], ["English Men at Arms", 2, 0, 0], ["Flemish Pikemen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["French Spearmen", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Arbaletriers de Provence", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["English Longbowmen", 2, 0, 0], ["Burgundian Archers", 2, 0, 0], ["Burgundian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "french_army1 mercenary_captain_ger" },
            ] },
        ]
    },
    {
        key = "hospitaller_reinforcements_rhodes_g30",
        kind = "faction",            // faction | charturn | localpre
        faction = "rhodes",
        turn = null,
        turnMax = null,
        conds = null,
        gateValue = 30,
        event = { name = "HOSPITALLER_REINFORCEMENTS", title = "Hospitaller Reinforcements", body = "A mercenary company offers its services to rhodes. The price of the contract is 4500 florins.", factions = ["rhodes"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "rhodes, -4500" },
            { op = "counter", name = "HOSPITALLER_REINFORCEMENTS_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "358, 171" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "rhodes", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 363, y = 164,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Provencal", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Frankish Knights", 2, 0, 0], ["Hospitaller Brothers-in-Arms", 2, 0, 0], ["Neapolitan Voulgier Levy", 2, 0, 0], ["Merc Italian Spear Militia", 2, 0, 0], ["Latin Handgunners", 2, 0, 0], ["Burgundian Archers", 2, 0, 0]] },
            { op = "army", faction = "rhodes", subFaction = null,
              name = "random_name", type = "admiral", age = 40, x = 361, y = 165,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_French", 1], ["EthnoDetermined", 1], ["Sailor", 2]], units = [["heavy galley", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "hospitaller_reinforcements_rhodes_g31",
        kind = "faction",            // faction | charturn | localpre
        faction = "rhodes",
        turn = null,
        turnMax = null,
        conds = null,
        gateValue = 31,
        event = { name = "HOSPITALLER_REINFORCEMENTS", title = "Hospitaller Reinforcements", body = "A mercenary company offers its services to rhodes. The price of the contract is 4500 florins.", factions = ["rhodes"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "rhodes, -4500" },
            { op = "counter", name = "HOSPITALLER_REINFORCEMENTS_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "358, 171" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "rhodes", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 363, y = 164,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Aragonese", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Catalan Knights", 2, 0, 0], ["Alforrats", 2, 0, 0], ["Navarrese Infantry", 2, 0, 0], ["Navarrese Infantry", 2, 0, 0], ["Almogavars", 2, 0, 0], ["Catalan Crossbowmen", 2, 0, 0]] },
            { op = "army", faction = "rhodes", subFaction = null,
              name = "random_name", type = "admiral", age = 40, x = 361, y = 165,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Aragonese", 1], ["EthnoDetermined", 1], ["Sailor", 2]], units = [["heavy galley", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "hospitaller_reinforcements_rhodes_g32",
        kind = "faction",            // faction | charturn | localpre
        faction = "rhodes",
        turn = null,
        turnMax = null,
        conds = null,
        gateValue = 32,
        event = { name = "HOSPITALLER_REINFORCEMENTS", title = "Hospitaller Reinforcements", body = "A mercenary company offers its services to rhodes. The price of the contract is 4500 florins.", factions = ["rhodes"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "rhodes, -4500" },
            { op = "counter", name = "HOSPITALLER_REINFORCEMENTS_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "358, 171" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "rhodes", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 363, y = 164,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_German", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["German Knights", 2, 0, 0], ["Hospitaller Brothers-in-Arms", 2, 0, 0], ["Dismounted Armigeri", 2, 0, 0], ["German Spearmen", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Merc Genoese Pavise Crossbowmen", 2, 0, 0]] },
            { op = "army", faction = "rhodes", subFaction = null,
              name = "random_name", type = "admiral", age = 40, x = 361, y = 165,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_German", 1], ["EthnoDetermined", 1], ["Sailor", 2]], units = [["heavy galley", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_bavaria_g30",
        kind = "charturn",            // faction | charturn | localpre
        faction = "bavaria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 30,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to bavaria. The price of the contract is 7000 florins.", factions = ["bavaria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["bavaria"] },
            { op = "console", cmd = "add_money", args = "bavaria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "141, 431" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bavaria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 145, y = 423,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Polearm Militia", 2, 0, 0], ["German Polearm Militia", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_bavaria_g31",
        kind = "charturn",            // faction | charturn | localpre
        faction = "bavaria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 31,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to bavaria. The price of the contract is 7000 florins.", factions = ["bavaria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["bavaria"] },
            { op = "console", cmd = "add_money", args = "bavaria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "141, 431" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bavaria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 145, y = 423,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Polearm Militia", 2, 0, 0], ["German Polearm Militia", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_bavaria_g32",
        kind = "charturn",            // faction | charturn | localpre
        faction = "bavaria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 32,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to bavaria. The price of the contract is 7000 florins.", factions = ["bavaria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["bavaria"] },
            { op = "console", cmd = "add_money", args = "bavaria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "141, 431" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bavaria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 145, y = 423,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Polearm Militia", 2, 0, 0], ["German Polearm Militia", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_austria_g30",
        kind = "charturn",            // faction | charturn | localpre
        faction = "austria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 30,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to austria. The price of the contract is 7000 florins.", factions = ["austria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["austria"] },
            { op = "console", cmd = "add_money", args = "austria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "183, 411" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 187, y = 403,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_austria_g31",
        kind = "charturn",            // faction | charturn | localpre
        faction = "austria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 31,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to austria. The price of the contract is 7000 florins.", factions = ["austria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["austria"] },
            { op = "console", cmd = "add_money", args = "austria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "183, 411" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 187, y = 403,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_austria_g32",
        kind = "charturn",            // faction | charturn | localpre
        faction = "austria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 32,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to austria. The price of the contract is 7000 florins.", factions = ["austria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["austria"] },
            { op = "console", cmd = "add_money", args = "austria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "183, 411" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 187, y = 403,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_wurttemberg_g30",
        kind = "charturn",            // faction | charturn | localpre
        faction = "wurttemberg",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 30,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to wurttemberg. The price of the contract is 7000 florins.", factions = ["wurttemberg"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["wurttemberg"] },
            { op = "console", cmd = "add_money", args = "wurttemberg, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "97, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wurttemberg", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 101, y = 418,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_wurttemberg_g31",
        kind = "charturn",            // faction | charturn | localpre
        faction = "wurttemberg",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 31,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to wurttemberg. The price of the contract is 7000 florins.", factions = ["wurttemberg"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["wurttemberg"] },
            { op = "console", cmd = "add_money", args = "wurttemberg, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "97, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wurttemberg", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 101, y = 418,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_wurttemberg_g32",
        kind = "charturn",            // faction | charturn | localpre
        faction = "wurttemberg",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 32,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to wurttemberg. The price of the contract is 7000 florins.", factions = ["wurttemberg"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["wurttemberg"] },
            { op = "console", cmd = "add_money", args = "wurttemberg, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "97, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wurttemberg", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 101, y = 418,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_albanian_mercenaries_offer_byzantium",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "byzantium",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Mystras = byzantium"],
        gateValue = 8,
        event = { name = "HE_ALBANIAN_MERCENARIES_OFFER", title = "He Albanian Mercenaries Offer", body = "A mercenary company offers its services to byzantium. The price of the contract is 5000 florins.", factions = ["byzantium"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "byzantium, -5000" },
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "269, 196" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "byzantium", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 273, y = 188,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Arvanite Heavy Lancers", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "He Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["byzantium"] },
                    { op = "camera", cmd = "move_strat_camera", args = "269, 196" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "albania",
                      name = "Gjin", type = "named character", age = 32, x = 273, y = 188,
                      label = "albanian_army1", portrait = "Albanian_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "albanian_army1 stradiot_captain" },
            ] },
        ]
    },
    {
        key = "he_albanian_mercenaries_offer_ottoman",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "ottoman",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Valona = ottoman"],
        gateValue = 8,
        event = { name = "HE_ALBANIAN_MERCENARIES_OFFER", title = "He Albanian Mercenaries Offer", body = "A mercenary company offers its services to ottoman. The price of the contract is 5000 florins.", factions = ["ottoman"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "ottoman, -5000" },
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "229, 259" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "ottoman", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 233, y = 251,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Arvanite Heavy Lancers", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "He Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["ottoman"] },
                    { op = "camera", cmd = "move_strat_camera", args = "229, 259" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "albania",
                      name = "Gjin", type = "named character", age = 32, x = 233, y = 251,
                      label = "albanian_army1", portrait = "Albanian_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "albanian_army1 stradiot_captain" },
            ] },
        ]
    },
    {
        key = "he_albanian_mercenaries_offer_epirus",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "epirus",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Arta = epirus"],
        gateValue = 8,
        event = { name = "HE_ALBANIAN_MERCENARIES_OFFER", title = "He Albanian Mercenaries Offer", body = "A mercenary company offers its services to epirus. The price of the contract is 5000 florins.", factions = ["epirus"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "epirus, -5000" },
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "248, 235" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "epirus", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 252, y = 228,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Arvanite Heavy Lancers", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "He Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["epirus"] },
                    { op = "camera", cmd = "move_strat_camera", args = "248, 235" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "albania",
                      name = "Gjin", type = "named character", age = 32, x = 252, y = 228,
                      label = "albanian_army1", portrait = "Albanian_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "albanian_army1 stradiot_captain" },
            ] },
        ]
    },
    {
        key = "he_albanian_mercenaries_offer_trinacria",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "trinacria",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Taranto = trinacria"],
        gateValue = 8,
        event = { name = "HE_ALBANIAN_MERCENARIES_OFFER", title = "He Albanian Mercenaries Offer", body = "A mercenary company offers its services to trinacria. The price of the contract is 5000 florins.", factions = ["trinacria"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "trinacria, -5000" },
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "199, 263" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "trinacria", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 203, y = 256,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Arvanite Heavy Lancers", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "He Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["trinacria"] },
                    { op = "camera", cmd = "move_strat_camera", args = "199, 263" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "albania",
                      name = "Gjin", type = "named character", age = 32, x = 203, y = 256,
                      label = "albanian_army1", portrait = "Albanian_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "albanian_army1 stradiot_captain" },
            ] },
        ]
    },
    {
        key = "he_albanian_mercenaries_offer_ragusa",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "ragusa",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Ragusa = ragusa"],
        gateValue = 8,
        event = { name = "HE_ALBANIAN_MERCENARIES_OFFER", title = "He Albanian Mercenaries Offer", body = "A mercenary company offers its services to ragusa. The price of the contract is 5000 florins.", factions = ["ragusa"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "ragusa, -5000" },
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "208, 305" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "ragusa", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 212, y = 297,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Arvanite Heavy Lancers", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "He Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["ragusa"] },
                    { op = "camera", cmd = "move_strat_camera", args = "208, 305" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "albania",
                      name = "Gjin", type = "named character", age = 32, x = 212, y = 297,
                      label = "albanian_army1", portrait = "Albanian_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "albanian_army1 stradiot_captain" },
            ] },
        ]
    },
    {
        key = "he_albanian_mercenaries_offer_serbia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "serbia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Prizren = serbia"],
        gateValue = 8,
        event = { name = "HE_ALBANIAN_MERCENARIES_OFFER", title = "He Albanian Mercenaries Offer", body = "A mercenary company offers its services to serbia. The price of the contract is 5000 florins.", factions = ["serbia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "serbia, -5000" },
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "241, 295" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "serbia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 245, y = 288,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Arvanite Heavy Lancers", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "He Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["serbia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "241, 295" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "albania",
                      name = "Gjin", type = "named character", age = 32, x = 245, y = 288,
                      label = "albanian_army1", portrait = "Albanian_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "albanian_army1 stradiot_captain" },
            ] },
        ]
    },
    {
        key = "he_albanian_mercenaries_offer_venice",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "venice",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Modon = venice"],
        gateValue = 8,
        event = { name = "HE_ALBANIAN_MERCENARIES_OFFER", title = "He Albanian Mercenaries Offer", body = "A mercenary company offers its services to venice. The price of the contract is 5000 florins.", factions = ["venice"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "venice, -5000" },
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "262, 187" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "venice", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 266, y = 179,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Arvanite Heavy Lancers", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_ALBANIAN_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_ALBANIAN_COMPANY", title = "He Traitor Albanian Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["venice"] },
                    { op = "camera", cmd = "move_strat_camera", args = "262, 187" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "albania",
                      name = "Gjin", type = "named character", age = 32, x = 266, y = 179,
                      label = "albanian_army1", portrait = "Albanian_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Albanian", 1], ["Albanian_Rebel", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["Drink", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Albanian Nobles", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Stradiots", 2, 0, 0], ["Arvanite Heavy Lancers", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Cavalry", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Horse Archers", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Spearmen", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Skirmishers", 2, 0, 0], ["Albanian Archers", 2, 0, 0], ["Albanian Archers", 2, 0, 0]] },
                    { op = "console", cmd = "give_ancillary", args = "albanian_army1 stradiot_captain" },
            ] },
        ]
    },
    {
        key = "he_turk_mercenaries_offer_byzantium",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "byzantium",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Constantinople = byzantium", "not DiplomaticStanceFromFaction ottoman = AtWar"],
        gateValue = 12,
        event = { name = "HE_TURK_MERCENARIES_OFFER", title = "He Turk Mercenaries Offer", body = "A mercenary company offers its services to byzantium. The price of the contract is 5000 florins.", factions = ["byzantium"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "byzantium, -5000" },
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "358, 273" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "byzantium", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 362, y = 265,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TURK_COMPANY", title = "He Traitor Turk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["byzantium"] },
                    { op = "camera", cmd = "move_strat_camera", args = "358, 273" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "ottoman",
                      name = "Selim", type = "named character", age = 38, x = 362, y = 265,
                      label = "turk_army1", portrait = "Turk_General1", family = false,
                      randomName = false,
                      traits = [["Ethnic_Turkoman", 1], ["Turk_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turcopoles", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_turk_mercenaries_offer_serbia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "serbia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Novo_Brdo = serbia", "not DiplomaticStanceFromFaction ottoman = AtWar"],
        gateValue = 12,
        event = { name = "HE_TURK_MERCENARIES_OFFER", title = "He Turk Mercenaries Offer", body = "A mercenary company offers its services to serbia. The price of the contract is 5000 florins.", factions = ["serbia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "serbia, -5000" },
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "254, 295" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "serbia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 258, y = 288,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TURK_COMPANY", title = "He Traitor Turk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["serbia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "254, 295" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "ottoman",
                      name = "Selim", type = "named character", age = 38, x = 258, y = 288,
                      label = "turk_army1", portrait = "Turk_General1", family = false,
                      randomName = false,
                      traits = [["Ethnic_Turkoman", 1], ["Turk_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turcopoles", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_turk_mercenaries_offer_bosnia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "bosnia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Bobovac = bosnia", "not DiplomaticStanceFromFaction ottoman = AtWar"],
        gateValue = 12,
        event = { name = "HE_TURK_MERCENARIES_OFFER", title = "He Turk Mercenaries Offer", body = "A mercenary company offers its services to bosnia. The price of the contract is 5000 florins.", factions = ["bosnia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "bosnia, -5000" },
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "220, 325" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bosnia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 224, y = 318,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TURK_COMPANY", title = "He Traitor Turk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["bosnia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "220, 325" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "ottoman",
                      name = "Selim", type = "named character", age = 38, x = 224, y = 318,
                      label = "turk_army1", portrait = "Turk_General1", family = false,
                      randomName = false,
                      traits = [["Ethnic_Turkoman", 1], ["Turk_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turcopoles", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_turk_mercenaries_offer_ragusa",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "ragusa",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Ragusa = ragusa", "not DiplomaticStanceFromFaction ottoman = AtWar"],
        gateValue = 12,
        event = { name = "HE_TURK_MERCENARIES_OFFER", title = "He Turk Mercenaries Offer", body = "A mercenary company offers its services to ragusa. The price of the contract is 5000 florins.", factions = ["ragusa"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "ragusa, -5000" },
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "254, 295" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "ragusa", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 258, y = 288,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TURK_COMPANY", title = "He Traitor Turk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["ragusa"] },
                    { op = "camera", cmd = "move_strat_camera", args = "254, 295" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "ottoman",
                      name = "Selim", type = "named character", age = 38, x = 258, y = 288,
                      label = "turk_army1", portrait = "Turk_General1", family = false,
                      randomName = false,
                      traits = [["Ethnic_Turkoman", 1], ["Turk_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turcopoles", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_turk_mercenaries_offer_epirus",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "epirus",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Arta = epirus", "not DiplomaticStanceFromFaction ottoman = AtWar"],
        gateValue = 12,
        event = { name = "HE_TURK_MERCENARIES_OFFER", title = "He Turk Mercenaries Offer", body = "A mercenary company offers its services to epirus. The price of the contract is 5000 florins.", factions = ["epirus"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "epirus, -5000" },
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "248, 237" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "epirus", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 252, y = 229,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TURK_COMPANY", title = "He Traitor Turk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["epirus"] },
                    { op = "camera", cmd = "move_strat_camera", args = "248, 237" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "ottoman",
                      name = "Selim", type = "named character", age = 38, x = 252, y = 229,
                      label = "turk_army1", portrait = "Turk_General1", family = false,
                      randomName = false,
                      traits = [["Ethnic_Turkoman", 1], ["Turk_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turcopoles", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_turk_mercenaries_offer_wallachia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "wallachia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Targoviste = wallachia", "not DiplomaticStanceFromFaction ottoman = AtWar"],
        gateValue = 12,
        event = { name = "HE_TURK_MERCENARIES_OFFER", title = "He Turk Mercenaries Offer", body = "A mercenary company offers its services to wallachia. The price of the contract is 5000 florins.", factions = ["wallachia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "wallachia, -5000" },
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "325, 337" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wallachia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 329, y = 329,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TURK_COMPANY", title = "He Traitor Turk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["wallachia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "325, 337" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "ottoman",
                      name = "Selim", type = "named character", age = 38, x = 329, y = 329,
                      label = "turk_army1", portrait = "Turk_General1", family = false,
                      randomName = false,
                      traits = [["Ethnic_Turkoman", 1], ["Turk_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turcopoles", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_turk_mercenaries_offer_moldova",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "moldova",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Bacau = moldova", "not DiplomaticStanceFromFaction ottoman = AtWar"],
        gateValue = 12,
        event = { name = "HE_TURK_MERCENARIES_OFFER", title = "He Turk Mercenaries Offer", body = "A mercenary company offers its services to moldova. The price of the contract is 5000 florins.", factions = ["moldova"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "moldova, -5000" },
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "337, 365" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "moldova", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 341, y = 357,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TURK_COMPANY", title = "He Traitor Turk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["moldova"] },
                    { op = "camera", cmd = "move_strat_camera", args = "337, 365" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "ottoman",
                      name = "Selim", type = "named character", age = 38, x = 341, y = 357,
                      label = "turk_army1", portrait = "Turk_General1", family = false,
                      randomName = false,
                      traits = [["Ethnic_Turkoman", 1], ["Turk_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turcopoles", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_turk_mercenaries_offer_tatars",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "tatars",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Ozu-Cale = tatars"],
        gateValue = 12,
        event = { name = "HE_TURK_MERCENARIES_OFFER", title = "He Turk Mercenaries Offer", body = "A mercenary company offers its services to tatars. The price of the contract is 5000 florins.", factions = ["tatars"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "tatars, -5000" },
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "385, 379" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "tatars", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 389, y = 371,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TURK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TURK_COMPANY", title = "He Traitor Turk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["tatars"] },
                    { op = "camera", cmd = "move_strat_camera", args = "385, 379" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "ottoman",
                      name = "Selim", type = "named character", age = 38, x = 389, y = 371,
                      label = "turk_army1", portrait = "Turk_General1", family = false,
                      randomName = false,
                      traits = [["Ethnic_Turkoman", 1], ["Turk_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Turkoman Lancers", 2, 0, 0], ["Turkoman Lancers", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Deli Frontier Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Turkoman Medium Cavalry", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Akinji Horse Archers", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Musellem Cavalry", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turkmen Tribal Horsemen", 2, 0, 0], ["Turcopoles", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_tatar_mercenaries_offer_wallachia",
        kind = "faction",            // faction | charturn | localpre
        faction = "wallachia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Braila = wallachia"],
        gateValue = 10,
        event = { name = "HE_TATAR_MERCENARIES_OFFER", title = "He Tatar Mercenaries Offer", body = "A mercenary company offers its services to wallachia. The price of the contract is 4000 florins.", factions = ["wallachia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "wallachia, -4000" },
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "348, 354" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wallachia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 352, y = 346,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TATAR_COMPANY", title = "He Traitor Tatar Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["wallachia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "348, 354" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "tatars",
                      name = "Kublai", type = "named character", age = 38, x = 352, y = 346,
                      label = "tatar_army1", portrait = "tatar_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Tatar", 1], ["Tatar_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Khans Guard", 2, 0, 0], ["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Tatar Foot Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_tatar_mercenaries_offer_kiev",
        kind = "faction",            // faction | charturn | localpre
        faction = "kiev",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Cherkasy = kiev"],
        gateValue = 10,
        event = { name = "HE_TATAR_MERCENARIES_OFFER", title = "He Tatar Mercenaries Offer", body = "A mercenary company offers its services to kiev. The price of the contract is 4000 florins.", factions = ["kiev"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "kiev, -4000" },
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "414, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "kiev", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 418, y = 418,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TATAR_COMPANY", title = "He Traitor Tatar Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["kiev"] },
                    { op = "camera", cmd = "move_strat_camera", args = "414, 426" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "tatars",
                      name = "Kublai", type = "named character", age = 38, x = 418, y = 418,
                      label = "tatar_army1", portrait = "tatar_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Tatar", 1], ["Tatar_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Khans Guard", 2, 0, 0], ["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Tatar Foot Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_tatar_mercenaries_offer_moldova",
        kind = "faction",            // faction | charturn | localpre
        faction = "moldova",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Iasi = moldova"],
        gateValue = 10,
        event = { name = "HE_TATAR_MERCENARIES_OFFER", title = "He Tatar Mercenaries Offer", body = "A mercenary company offers its services to moldova. The price of the contract is 4000 florins.", factions = ["moldova"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "moldova, -4000" },
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "360, 395" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "moldova", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 366, y = 388,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TATAR_COMPANY", title = "He Traitor Tatar Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["moldova"] },
                    { op = "camera", cmd = "move_strat_camera", args = "360, 395" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "tatars",
                      name = "Kublai", type = "named character", age = 38, x = 364, y = 388,
                      label = "tatar_army1", portrait = "tatar_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Tatar", 1], ["Tatar_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Khans Guard", 2, 0, 0], ["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Tatar Foot Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_tatar_mercenaries_offer_poland",
        kind = "faction",            // faction | charturn | localpre
        faction = "poland",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Kamianets = poland"],
        gateValue = 10,
        event = { name = "HE_TATAR_MERCENARIES_OFFER", title = "He Tatar Mercenaries Offer", body = "A mercenary company offers its services to poland. The price of the contract is 4000 florins.", factions = ["poland"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "poland, -4000" },
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "335, 425" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "poland", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 339, y = 417,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TATAR_COMPANY", title = "He Traitor Tatar Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["poland"] },
                    { op = "camera", cmd = "move_strat_camera", args = "335, 425" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "tatars",
                      name = "Kublai", type = "named character", age = 38, x = 339, y = 417,
                      label = "tatar_army1", portrait = "tatar_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Tatar", 1], ["Tatar_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Khans Guard", 2, 0, 0], ["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Tatar Foot Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_tatar_mercenaries_offer_hungary",
        kind = "faction",            // faction | charturn | localpre
        faction = "hungary",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Kronstadt = hungary"],
        gateValue = 10,
        event = { name = "HE_TATAR_MERCENARIES_OFFER", title = "He Tatar Mercenaries Offer", body = "A mercenary company offers its services to hungary. The price of the contract is 4000 florins.", factions = ["hungary"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "hungary, -4000" },
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "321, 367" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "hungary", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 325, y = 359,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_TATAR_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_TATAR_COMPANY", title = "He Traitor Tatar Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["hungary"] },
                    { op = "camera", cmd = "move_strat_camera", args = "321, 367" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "tatars",
                      name = "Kublai", type = "named character", age = 38, x = 325, y = 359,
                      label = "tatar_army1", portrait = "tatar_general", family = false,
                      randomName = false,
                      traits = [["Ethnic_Tatar", 1], ["Tatar_Rebel", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Khans Guard", 2, 0, 0], ["Tatar Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Tatar Light Lancers", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tatar Horse Archers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Tribal Skirmishers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Kipchak Archers", 2, 0, 0], ["Tatar Foot Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_hajduk_mercenaries_offer_wallachia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "wallachia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Targoviste = wallachia"],
        gateValue = 9,
        event = { name = "HE_HAJDUK_MERCENARIES_OFFER", title = "He Hajduk Mercenaries Offer", body = "A mercenary company offers its services to wallachia. The price of the contract is 4000 florins.", factions = ["wallachia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "wallachia, -4000" },
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "322, 347" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wallachia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 326, y = 339,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_HAJDUK_COMPANY", title = "He Traitor Hajduk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["wallachia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "322, 347" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "bosnia",
                      name = "Bogdan", type = "named character", age = 32, x = 326, y = 339,
                      label = null, portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_Bulgarian", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Gusars", 2, 0, 0], ["Serbian Gusars", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Bulgarian Town Watch", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Balkan Javelinmen", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Lefegii Handgunners", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_hajduk_mercenaries_offer_moldova",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "moldova",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Suceava = moldova"],
        gateValue = 9,
        event = { name = "HE_HAJDUK_MERCENARIES_OFFER", title = "He Hajduk Mercenaries Offer", body = "A mercenary company offers its services to moldova. The price of the contract is 4000 florins.", factions = ["moldova"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "moldova, -4000" },
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "army", faction = "moldova", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 331, y = 391,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
            { op = "camera", cmd = "move_strat_camera", args = "327, 399" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
        ],
        decline = [
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_HAJDUK_COMPANY", title = "He Traitor Hajduk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["moldova"] },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Bogdan", type = "named character", age = 32, x = 331, y = 391,
                      label = null, portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_Bulgarian", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Gusars", 2, 0, 0], ["Serbian Gusars", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Bulgarian Town Watch", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Balkan Javelinmen", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Lefegii Handgunners", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
                    { op = "camera", cmd = "move_strat_camera", args = "327, 399" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            ] },
        ]
    },
    {
        key = "he_hajduk_mercenaries_offer_albania",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "albania",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Kruje = albania"],
        gateValue = 9,
        event = { name = "HE_HAJDUK_MERCENARIES_OFFER", title = "He Hajduk Mercenaries Offer", body = "A mercenary company offers its services to albania. The price of the contract is 4000 florins.", factions = ["albania"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "albania, -4000" },
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "army", faction = "albania", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 236, y = 274,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
            { op = "camera", cmd = "move_strat_camera", args = "232, 282" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
        ],
        decline = [
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_HAJDUK_COMPANY", title = "He Traitor Hajduk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["albania"] },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Bogdan", type = "named character", age = 32, x = 236, y = 274,
                      label = null, portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_Bulgarian", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Gusars", 2, 0, 0], ["Serbian Gusars", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Bulgarian Town Watch", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Balkan Javelinmen", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Lefegii Handgunners", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
                    { op = "camera", cmd = "move_strat_camera", args = "232, 282" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            ] },
        ]
    },
    {
        key = "he_hajduk_mercenaries_offer_serbia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "serbia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Smederovo = serbia"],
        gateValue = 9,
        event = { name = "HE_HAJDUK_MERCENARIES_OFFER", title = "He Hajduk Mercenaries Offer", body = "A mercenary company offers its services to serbia. The price of the contract is 4000 florins.", factions = ["serbia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "serbia, -4000" },
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "252, 337" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "serbia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 256, y = 329,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Gusars", 2, 0, 0], ["Serbian Gusars", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_HAJDUK_COMPANY", title = "He Traitor Hajduk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["serbia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "252, 337" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Bogdan", type = "named character", age = 32, x = 256, y = 329,
                      label = null, portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_Bulgarian", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Gusars", 2, 0, 0], ["Serbian Gusars", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Bulgarian Town Watch", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Balkan Javelinmen", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Lefegii Handgunners", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_hajduk_mercenaries_offer_bosnia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "bosnia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Bobovac = bosnia"],
        gateValue = 9,
        event = { name = "HE_HAJDUK_MERCENARIES_OFFER", title = "He Hajduk Mercenaries Offer", body = "A mercenary company offers its services to bosnia. The price of the contract is 4000 florins.", factions = ["bosnia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "bosnia, -4000" },
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "army", faction = "bosnia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 213, y = 327,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
            { op = "camera", cmd = "move_strat_camera", args = "194, 215" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
        ],
        decline = [
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_HAJDUK_COMPANY", title = "He Traitor Hajduk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["bosnia"] },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Bogdan", type = "named character", age = 32, x = 213, y = 327,
                      label = null, portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_Bulgarian", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Gusars", 2, 0, 0], ["Serbian Gusars", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Bulgarian Town Watch", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Balkan Javelinmen", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Lefegii Handgunners", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
                    { op = "camera", cmd = "move_strat_camera", args = "209, 335" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            ] },
        ]
    },
    {
        key = "he_hajduk_mercenaries_offer_hungary",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "hungary",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Nandorfehervar = hungary"],
        gateValue = 9,
        event = { name = "HE_HAJDUK_MERCENARIES_OFFER", title = "He Hajduk Mercenaries Offer", body = "A mercenary company offers its services to hungary. The price of the contract is 4000 florins.", factions = ["hungary"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "hungary, -4000" },
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "241, 342" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "hungary", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 245, y = 334,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_HAJDUK_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_HAJDUK_COMPANY", title = "He Traitor Hajduk Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["hungary"] },
                    { op = "camera", cmd = "move_strat_camera", args = "241, 342" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "bosnia",
                      name = "Bogdan", type = "named character", age = 32, x = 245, y = 334,
                      label = null, portrait = null, family = false,
                      randomName = false,
                      traits = [["Ethnic_Bulgarian", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Gusars", 2, 0, 0], ["Serbian Gusars", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Voynuk Auxiliaries", 2, 0, 0], ["Bulgarian Town Watch", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Balkan Javelinmen", 2, 0, 0], ["Uskok Arquebusiers", 2, 0, 0], ["Lefegii Handgunners", 2, 0, 0], ["Hajduks", 2, 0, 0], ["Hajduks", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_vlach_mercenaries_offer_poland",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "poland",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Kamianets = poland"],
        gateValue = 7,
        event = { name = "HE_VLACH_MERCENARIES_OFFER", title = "He Vlach Mercenaries Offer", body = "A mercenary company offers its services to poland. The price of the contract is 4000 florins.", factions = ["poland"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "poland, -4000" },
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "326, 424" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "poland", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 330, y = 416,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Viteji Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_VLACH_COMPANY", title = "He Traitor Vlach Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["poland"] },
                    { op = "camera", cmd = "move_strat_camera", args = "326, 424" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "wallachia",
                      name = "Radu", type = "named character", age = 32, x = 330, y = 416,
                      label = null, portrait = "vlach_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Vlach", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Viteji Horse Archers", 2, 1, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Voinici Spearmen", 2, 0, 0], ["Mosneni Archers", 2, 0, 0], ["Mosneni Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_vlach_mercenaries_offer_genoa",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "genoa",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Chilia = genoa"],
        gateValue = 7,
        event = { name = "HE_VLACH_MERCENARIES_OFFER", title = "He Vlach Mercenaries Offer", body = "A mercenary company offers its services to genoa. The price of the contract is 4000 florins.", factions = ["genoa"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "genoa, -4000" },
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "366, 365" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "genoa", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 370, y = 357,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Viteji Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_VLACH_COMPANY", title = "He Traitor Vlach Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["genoa"] },
                    { op = "camera", cmd = "move_strat_camera", args = "366, 365" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "wallachia",
                      name = "Radu", type = "named character", age = 32, x = 370, y = 357,
                      label = null, portrait = "vlach_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Vlach", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Viteji Horse Archers", 2, 1, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Voinici Spearmen", 2, 0, 0], ["Mosneni Archers", 2, 0, 0], ["Mosneni Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_vlach_mercenaries_offer_tatars",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "tatars",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Cetatea_Alba = tatars"],
        gateValue = 7,
        event = { name = "HE_VLACH_MERCENARIES_OFFER", title = "He Vlach Mercenaries Offer", body = "A mercenary company offers its services to tatars. The price of the contract is 4000 florins.", factions = ["tatars"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "tatars, -4000" },
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "378, 373" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "tatars", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 382, y = 365,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Viteji Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_VLACH_COMPANY", title = "He Traitor Vlach Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["tatars"] },
                    { op = "camera", cmd = "move_strat_camera", args = "378, 373" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "wallachia",
                      name = "Radu", type = "named character", age = 32, x = 382, y = 365,
                      label = null, portrait = "vlach_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Vlach", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Viteji Horse Archers", 2, 1, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Voinici Spearmen", 2, 0, 0], ["Mosneni Archers", 2, 0, 0], ["Mosneni Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_vlach_mercenaries_offer_hungary",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "hungary",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Gyulafehervar = hungary"],
        gateValue = 7,
        event = { name = "HE_VLACH_MERCENARIES_OFFER", title = "He Vlach Mercenaries Offer", body = "A mercenary company offers its services to hungary. The price of the contract is 4000 florins.", factions = ["hungary"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "hungary, -4000" },
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "289, 368" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "hungary", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 293, y = 360,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Viteji Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_VLACH_COMPANY", title = "He Traitor Vlach Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["hungary"] },
                    { op = "camera", cmd = "move_strat_camera", args = "289, 368" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "wallachia",
                      name = "Radu", type = "named character", age = 32, x = 293, y = 360,
                      label = null, portrait = "vlach_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Vlach", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Viteji Horse Archers", 2, 1, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Voinici Spearmen", 2, 0, 0], ["Mosneni Archers", 2, 0, 0], ["Mosneni Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_vlach_mercenaries_offer_serbia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "serbia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Smederovo = serbia"],
        gateValue = 7,
        event = { name = "HE_VLACH_MERCENARIES_OFFER", title = "He Vlach Mercenaries Offer", body = "A mercenary company offers its services to serbia. The price of the contract is 4000 florins.", factions = ["serbia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "serbia, -4000" },
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "259, 340" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "serbia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 263, y = 332,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Viteji Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_VLACH_COMPANY", title = "He Traitor Vlach Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["serbia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "259, 340" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "wallachia",
                      name = "Radu", type = "named character", age = 32, x = 263, y = 332,
                      label = null, portrait = "vlach_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Vlach", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Viteji Horse Archers", 2, 1, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Voinici Spearmen", 2, 0, 0], ["Mosneni Archers", 2, 0, 0], ["Mosneni Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_vlach_mercenaries_offer_ottoman",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "ottoman",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Tarnovo = ottoman"],
        gateValue = 7,
        event = { name = "HE_VLACH_MERCENARIES_OFFER", title = "He Vlach Mercenaries Offer", body = "A mercenary company offers its services to ottoman. The price of the contract is 4000 florins.", factions = ["ottoman"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "ottoman, -4000" },
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "322, 313" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "ottoman", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 326, y = 305,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Viteji Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_VLACH_COMPANY", title = "He Traitor Vlach Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["ottoman"] },
                    { op = "camera", cmd = "move_strat_camera", args = "322, 313" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "wallachia",
                      name = "Radu", type = "named character", age = 32, x = 326, y = 305,
                      label = null, portrait = "vlach_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Vlach", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Viteji Horse Archers", 2, 1, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Voinici Spearmen", 2, 0, 0], ["Mosneni Archers", 2, 0, 0], ["Mosneni Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "he_vlach_mercenaries_offer_byzantium",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "byzantium",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Varna = byzantium"],
        gateValue = 7,
        event = { name = "HE_VLACH_MERCENARIES_OFFER", title = "He Vlach Mercenaries Offer", body = "A mercenary company offers its services to byzantium. The price of the contract is 4000 florins.", factions = ["byzantium"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "byzantium, -4000" },
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "351, 316" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "byzantium", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 355, y = 308,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Viteji Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "HE_VLACH_MERCENARIES_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "HE_TRAITOR_VLACH_COMPANY", title = "He Traitor Vlach Company", body = "The company, cheated of its pay, takes to the countryside.", choice = false, factions = ["byzantium"] },
                    { op = "camera", cmd = "move_strat_camera", args = "351, 316" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "wallachia",
                      name = "Radu", type = "named character", age = 32, x = 355, y = 308,
                      label = null, portrait = "vlach_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Vlach", 1], ["Turk_Rebel2", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Bloodthirsty", 1], ["Brave", 1], ["NaturalMilitarySkill", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Viteji Horse Archers", 2, 1, 0], ["Plaiesi Border Riders", 2, 0, 0], ["Plaiesi Border Riders", 2, 0, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Calarasi Horse Archers", 2, 1, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["wallachia Curteni Light Cavalry", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Horsemen", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Vlach Warriors", 2, 0, 0], ["Voinici Spearmen", 2, 0, 0], ["Mosneni Archers", 2, 0, 0], ["Mosneni Archers", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "rus_mercs_offer_poland",
        kind = "faction",            // faction | charturn | localpre
        faction = "poland",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Lwow = poland"],
        gateValue = 18,
        event = { name = "RUS_MERCS_OFFER", title = "Rus Mercs Offer", body = "A mercenary company offers its services to poland. The price of the contract is 6000 florins.", factions = ["poland"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "poland, -6000" },
            { op = "counter", name = "RUS_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "312, 440" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "poland", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 316, y = 432,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Dvor Horse Archers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0]] },
        ],
        decline = [
            { op = "counter", name = "RUS_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "RUS_MERCS_TRAITOR", title = "Rus Mercs Traitor", body = "Rus Mercs Traitor. Edit this text freely.", choice = false, factions = ["poland"] },
                    { op = "camera", cmd = "move_strat_camera", args = "312, 440" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "kiev",
                      name = "Aleksandr", type = "named character", age = 32, x = 316, y = 432,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Ruthenian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Rus Bodyguard", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Rus Horse Archers", 2, 0, 0], ["Rus Guard Axemen", 2, 0, 0], ["Rus Axemen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Dismounted Dvor", 2, 0, 0], ["Mongol Handgunners", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Rus Javelinmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "rus_mercs_offer_tatars",
        kind = "faction",            // faction | charturn | localpre
        faction = "tatars",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Oleski = tatars"],
        gateValue = 18,
        event = { name = "RUS_MERCS_OFFER", title = "Rus Mercs Offer", body = "A mercenary company offers its services to tatars. The price of the contract is 6000 florins.", factions = ["tatars"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "tatars, -6000" },
            { op = "counter", name = "RUS_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "427, 379" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "tatars", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 431, y = 371,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Dvor Horse Archers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0]] },
        ],
        decline = [
            { op = "counter", name = "RUS_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "RUS_MERCS_TRAITOR", title = "Rus Mercs Traitor", body = "Rus Mercs Traitor. Edit this text freely.", choice = false, factions = ["tatars"] },
                    { op = "camera", cmd = "move_strat_camera", args = "427, 379" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "kiev",
                      name = "Aleksandr", type = "named character", age = 32, x = 431, y = 371,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Ruthenian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Rus Bodyguard", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Rus Horse Archers", 2, 0, 0], ["Rus Guard Axemen", 2, 0, 0], ["Rus Axemen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Dismounted Dvor", 2, 0, 0], ["Mongol Handgunners", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Rus Javelinmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "rus_mercs_offer_wallachia",
        kind = "faction",            // faction | charturn | localpre
        faction = "wallachia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Braila = wallachia"],
        gateValue = 18,
        event = { name = "RUS_MERCS_OFFER", title = "Rus Mercs Offer", body = "A mercenary company offers its services to wallachia. The price of the contract is 6000 florins.", factions = ["wallachia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "wallachia, -6000" },
            { op = "counter", name = "RUS_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "346, 352" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wallachia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 350, y = 346,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Dvor Horse Archers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0]] },
        ],
        decline = [
            { op = "counter", name = "RUS_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "RUS_MERCS_TRAITOR", title = "Rus Mercs Traitor", body = "Rus Mercs Traitor. Edit this text freely.", choice = false, factions = ["wallachia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "346, 352" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "kiev",
                      name = "Aleksandr", type = "named character", age = 32, x = 350, y = 346,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Ruthenian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Rus Bodyguard", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Rus Horse Archers", 2, 0, 0], ["Rus Guard Axemen", 2, 0, 0], ["Rus Axemen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Dismounted Dvor", 2, 0, 0], ["Mongol Handgunners", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Rus Javelinmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "rus_mercs_offer_moldova",
        kind = "faction",            // faction | charturn | localpre
        faction = "moldova",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Iasi = moldova"],
        gateValue = 18,
        event = { name = "RUS_MERCS_OFFER", title = "Rus Mercs Offer", body = "A mercenary company offers its services to moldova. The price of the contract is 6000 florins.", factions = ["moldova"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "moldova, -6000" },
            { op = "counter", name = "RUS_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "347, 395" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "moldova", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 351, y = 387,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Dvor Horse Archers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0]] },
        ],
        decline = [
            { op = "counter", name = "RUS_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "RUS_MERCS_TRAITOR", title = "Rus Mercs Traitor", body = "Rus Mercs Traitor. Edit this text freely.", choice = false, factions = ["moldova"] },
                    { op = "camera", cmd = "move_strat_camera", args = "347, 395" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "kiev",
                      name = "Aleksandr", type = "named character", age = 32, x = 351, y = 387,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Ruthenian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Rus Bodyguard", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Rus Horse Archers", 2, 0, 0], ["Rus Guard Axemen", 2, 0, 0], ["Rus Axemen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Dismounted Dvor", 2, 0, 0], ["Mongol Handgunners", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Rus Javelinmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "rus_mercs_offer_ottoman",
        kind = "faction",            // faction | charturn | localpre
        faction = "ottoman",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Varna = ottoman"],
        gateValue = 18,
        event = { name = "RUS_MERCS_OFFER", title = "Rus Mercs Offer", body = "A mercenary company offers its services to ottoman. The price of the contract is 6000 florins.", factions = ["ottoman"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "ottoman, -6000" },
            { op = "counter", name = "RUS_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "329, 321" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "ottoman", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 333, y = 313,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Dvor Horse Archers", 2, 0, 0], ["Tatar Horse Archers Mercs", 2, 0, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0]] },
        ],
        decline = [
            { op = "counter", name = "RUS_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "RUS_MERCS_TRAITOR", title = "Rus Mercs Traitor", body = "Rus Mercs Traitor. Edit this text freely.", choice = false, factions = ["ottoman"] },
                    { op = "camera", cmd = "move_strat_camera", args = "329, 321" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "kiev",
                      name = "Aleksandr", type = "named character", age = 32, x = 333, y = 313,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Ruthenian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Rus Bodyguard", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Russian Vityaz Cavalry", 2, 0, 0], ["Nuker Horse Archers", 2, 0, 0], ["Rus Horse Archers", 2, 0, 0], ["Rus Guard Axemen", 2, 0, 0], ["Rus Axemen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Ruthenian Spearmen", 2, 1, 0], ["Dismounted Dvor", 2, 0, 0], ["Mongol Handgunners", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Luchniki Militia", 2, 1, 0], ["Rus Javelinmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "serbian_mercs_offer_poland",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "poland",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Krakow = poland", "I_TurnNumber > 80"],
        gateValue = 17,
        event = { name = "SERBIAN_MERCS_OFFER", title = "Serbian Mercs Offer", body = "A mercenary company offers its services to poland. The price of the contract is 6000 florins.", factions = ["poland"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "poland, -6000" },
            { op = "counter", name = "SERBIAN_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "260, 437" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "poland", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 264, y = 429,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "SERBIAN_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "SERBIAN_MERCS_TRAITOR", title = "Serbian Mercs Traitor", body = "Serbian Mercs Traitor. Edit this text freely.", choice = false, factions = ["poland"] },
                    { op = "camera", cmd = "move_strat_camera", args = "260, 437" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Stefan", type = "named character", age = 32, x = 264, y = 429,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Rascian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "serbian_mercs_offer_hungary",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "hungary",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Temesvar = hungary"],
        gateValue = 17,
        event = { name = "SERBIAN_MERCS_OFFER", title = "Serbian Mercs Offer", body = "A mercenary company offers its services to hungary. The price of the contract is 6000 florins.", factions = ["hungary"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "hungary, -6000" },
            { op = "counter", name = "SERBIAN_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "251, 352" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "hungary", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 255, y = 344,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "SERBIAN_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "SERBIAN_MERCS_TRAITOR", title = "Serbian Mercs Traitor", body = "Serbian Mercs Traitor. Edit this text freely.", choice = false, factions = ["hungary"] },
                    { op = "camera", cmd = "move_strat_camera", args = "251, 352" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Stefan", type = "named character", age = 32, x = 255, y = 344,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Rascian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "serbian_mercs_offer_bosnia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "bosnia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Bobovac = bosnia"],
        gateValue = 17,
        event = { name = "SERBIAN_MERCS_OFFER", title = "Serbian Mercs Offer", body = "A mercenary company offers its services to bosnia. The price of the contract is 6000 florins.", factions = ["bosnia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "bosnia, -6000" },
            { op = "counter", name = "SERBIAN_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "222, 334" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bosnia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 226, y = 326,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "SERBIAN_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "SERBIAN_MERCS_TRAITOR", title = "Serbian Mercs Traitor", body = "Serbian Mercs Traitor. Edit this text freely.", choice = false, factions = ["hungary"] },
                    { op = "camera", cmd = "move_strat_camera", args = "222, 334" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Stefan", type = "named character", age = 32, x = 226, y = 326,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Rascian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "serbian_mercs_offer_byzantium",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "byzantium",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Constantinople = byzantium"],
        gateValue = 17,
        event = { name = "SERBIAN_MERCS_OFFER", title = "Serbian Mercs Offer", body = "A mercenary company offers its services to byzantium. The price of the contract is 6000 florins.", factions = ["byzantium"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "byzantium, -6000" },
            { op = "counter", name = "SERBIAN_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "359, 272" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "byzantium", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 363, y = 264,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "SERBIAN_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "SERBIAN_MERCS_TRAITOR", title = "Serbian Mercs Traitor", body = "Serbian Mercs Traitor. Edit this text freely.", choice = false, factions = ["byzantium"] },
                    { op = "camera", cmd = "move_strat_camera", args = "359, 272" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Stefan", type = "named character", age = 32, x = 363, y = 264,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Rascian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "serbian_mercs_offer_ragusa",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "ragusa",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Ragusa = ragusa"],
        gateValue = 17,
        event = { name = "SERBIAN_MERCS_OFFER", title = "Serbian Mercs Offer", body = "A mercenary company offers its services to ragusa. The price of the contract is 6000 florins.", factions = ["ragusa"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "ragusa, -6000" },
            { op = "counter", name = "SERBIAN_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "207, 305" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "ragusa", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 211, y = 297,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "SERBIAN_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "SERBIAN_MERCS_TRAITOR", title = "Serbian Mercs Traitor", body = "Serbian Mercs Traitor. Edit this text freely.", choice = false, factions = ["ragusa"] },
                    { op = "camera", cmd = "move_strat_camera", args = "207, 305" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Stefan", type = "named character", age = 32, x = 211, y = 297,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Rascian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "serbian_mercs_offer_albania",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "albania",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Kruje = albania"],
        gateValue = 17,
        event = { name = "SERBIAN_MERCS_OFFER", title = "Serbian Mercs Offer", body = "A mercenary company offers its services to albania. The price of the contract is 6000 florins.", factions = ["albania"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "albania, -6000" },
            { op = "counter", name = "SERBIAN_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "235, 286" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "albania", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 239, y = 278,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "SERBIAN_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "SERBIAN_MERCS_TRAITOR", title = "Serbian Mercs Traitor", body = "Serbian Mercs Traitor. Edit this text freely.", choice = false, factions = ["albania"] },
                    { op = "camera", cmd = "move_strat_camera", args = "235, 286" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Stefan", type = "named character", age = 32, x = 239, y = 278,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Rascian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "serbian_mercs_offer_wallachia",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "wallachia",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Severin = wallachia"],
        gateValue = 17,
        event = { name = "SERBIAN_MERCS_OFFER", title = "Serbian Mercs Offer", body = "A mercenary company offers its services to wallachia. The price of the contract is 6000 florins.", factions = ["wallachia"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "wallachia, -6000" },
            { op = "counter", name = "SERBIAN_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "275, 344" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wallachia", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 279, y = 336,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "SERBIAN_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "SERBIAN_MERCS_TRAITOR", title = "Serbian Mercs Traitor", body = "Serbian Mercs Traitor. Edit this text freely.", choice = false, factions = ["wallachia"] },
                    { op = "camera", cmd = "move_strat_camera", args = "275, 344" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Stefan", type = "named character", age = 32, x = 279, y = 336,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Rascian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "serbian_mercs_offer_moldova",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "moldova",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Bacau = moldova"],
        gateValue = 17,
        event = { name = "SERBIAN_MERCS_OFFER", title = "Serbian Mercs Offer", body = "A mercenary company offers its services to moldova. The price of the contract is 6000 florins.", factions = ["moldova"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "moldova, -6000" },
            { op = "counter", name = "SERBIAN_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "332, 374" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "moldova", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 336, y = 366,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "SERBIAN_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "SERBIAN_MERCS_TRAITOR", title = "Serbian Mercs Traitor", body = "Serbian Mercs Traitor. Edit this text freely.", choice = false, factions = ["moldova"] },
                    { op = "camera", cmd = "move_strat_camera", args = "332, 374" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Stefan", type = "named character", age = 32, x = 336, y = 366,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Rascian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "serbian_mercs_offer_ottoman",
        retired = true,
        kind = "faction",            // faction | charturn | localpre
        faction = "ottoman",
        turn = null,
        turnMax = null,
        conds = ["I_SettlementOwner Skopje = ottoman"],
        gateValue = 17,
        event = { name = "SERBIAN_MERCS_OFFER", title = "Serbian Mercs Offer", body = "A mercenary company offers its services to ottoman. The price of the contract is 6000 florins.", factions = ["ottoman"] },
        resets = true,
        accept = [
            { op = "console", cmd = "add_money", args = "ottoman, -6000" },
            { op = "counter", name = "SERBIAN_MERCS_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "264, 295" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "ottoman", subFaction = null,
              name = "random_name", type = "general", age = 32, x = 268, y = 287,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0]] },
        ],
        decline = [
            { op = "counter", name = "SERBIAN_MERCS_OFFER_declined", value = 0 },
            { op = "if", conds = ["RandomPercent < 50"], ops = [
                    { op = "event", name = "SERBIAN_MERCS_TRAITOR", title = "Serbian Mercs Traitor", body = "Serbian Mercs Traitor. Edit this text freely.", choice = false, factions = ["ottoman"] },
                    { op = "camera", cmd = "move_strat_camera", args = "264, 295" },
                    { op = "camera", cmd = "zoom_strat_camera", args = "0" },
                    { op = "army", faction = "slave", subFaction = "serbia",
                      name = "Stefan", type = "named character", age = 32, x = 268, y = 287,
                      label = null, portrait = "serbian_rebel", family = false,
                      randomName = false,
                      traits = [["Ethnic_Rascian", 1], ["Rabblerouser", 3], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["TacticalSkill", 2], ["Bloodthirsty", 1], ["Brave", 1], ["GoodCavalryGeneral", 2], ["Drink", 1], ["Gregarious", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Serbian Knights", 2, 0, 0], ["Serbian Knights", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Serbian Gusars Mercs", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Krajisnici", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Spearmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0], ["Serbian Crossbowmen", 2, 0, 0]] },
            ] },
        ]
    },
    {
        key = "orban_offer_ottoman",
        kind = "localpre",            // faction | charturn | localpre
        faction = "ottoman",
        turn = 16,
        turnMax = null,
        conds = null,
        gateValue = null,
        event = { name = "ORBAN_OFFER", title = "Urban the Master Gun-Founder", body = "Urban of Brassov, a master of bronze from Transylvania, offers the Sultan his services: he will cast the greatest bombard the world has ever seen, and forge the guns to breach the Theodosian walls. The price of the contract is 5000 florins.", factions = ["ottoman"] },
        resets = false,
        accept = [
            { op = "console", cmd = "add_money", args = "-5000" },
            { op = "army", faction = "ottoman", subFaction = null,
              name = "random_name", type = "general", age = 35, x = 344, y = 273,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [], units = [["ME Monster Bombard", 3, 0, 0], ["ME Grand Bombard", 3, 0, 0], ["ME Grand Bombard", 3, 0, 0], ["ME Cannon", 3, 0, 0], ["ME Mortar", 3, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Mehmed_II1 Orban_Brasov" },
            { op = "camera", cmd = "move_strat_camera", args = "340, 281" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_bohemia_g30",
        kind = "charturn",            // faction | charturn | localpre
        faction = "bohemia",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 30,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to bohemia. The price of the contract is 7000 florins.", factions = ["bohemia"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["bohemia"] },
            { op = "console", cmd = "add_money", args = "bohemia, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "172, 443" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bohemia", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 176, y = 435,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_bohemia_g31",
        kind = "charturn",            // faction | charturn | localpre
        faction = "bohemia",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 31,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to bohemia. The price of the contract is 7000 florins.", factions = ["bohemia"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["bohemia"] },
            { op = "console", cmd = "add_money", args = "bohemia, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "172, 443" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bohemia", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 176, y = 435,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_bohemia_g32",
        kind = "charturn",            // faction | charturn | localpre
        faction = "bohemia",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 32,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to bohemia. The price of the contract is 7000 florins.", factions = ["bohemia"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["bohemia"] },
            { op = "console", cmd = "add_money", args = "bohemia, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "172, 443" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bohemia", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 176, y = 435,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_bavaria_g30_impacts",
        kind = "charturn",            // faction | charturn | localpre
        faction = "bavaria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 30,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to bavaria. The price of the contract is 7000 florins.", factions = ["bavaria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["bavaria"] },
            { op = "console", cmd = "add_money", args = "bavaria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "141, 431" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bavaria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 145, y = 423,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Polearm Militia", 2, 0, 0], ["German Polearm Militia", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_bavaria_g31_impacts",
        kind = "charturn",            // faction | charturn | localpre
        faction = "bavaria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 31,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to bavaria. The price of the contract is 7000 florins.", factions = ["bavaria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["bavaria"] },
            { op = "console", cmd = "add_money", args = "bavaria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "141, 431" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bavaria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 145, y = 423,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Polearm Militia", 2, 0, 0], ["German Polearm Militia", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_bavaria_g32_impacts",
        kind = "charturn",            // faction | charturn | localpre
        faction = "bavaria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 32,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to bavaria. The price of the contract is 7000 florins.", factions = ["bavaria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["bavaria"] },
            { op = "console", cmd = "add_money", args = "bavaria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "141, 431" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "bavaria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 145, y = 423,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["German Polearm Militia", 2, 0, 0], ["German Polearm Militia", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_austria_g30_impacts",
        kind = "charturn",            // faction | charturn | localpre
        faction = "austria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 30,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to austria. The price of the contract is 7000 florins.", factions = ["austria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["austria"] },
            { op = "console", cmd = "add_money", args = "austria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "183, 411" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 187, y = 403,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_austria_g31_impacts",
        kind = "charturn",            // faction | charturn | localpre
        faction = "austria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 31,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to austria. The price of the contract is 7000 florins.", factions = ["austria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["austria"] },
            { op = "console", cmd = "add_money", args = "austria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "183, 411" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 187, y = 403,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_austria_g32_impacts",
        kind = "charturn",            // faction | charturn | localpre
        faction = "austria",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 32,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to austria. The price of the contract is 7000 florins.", factions = ["austria"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["austria"] },
            { op = "console", cmd = "add_money", args = "austria, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "183, 411" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "austria", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 187, y = 403,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_wurttemberg_g30_impacts",
        kind = "charturn",            // faction | charturn | localpre
        faction = "wurttemberg",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 30,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to wurttemberg. The price of the contract is 7000 florins.", factions = ["wurttemberg"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["wurttemberg"] },
            { op = "console", cmd = "add_money", args = "wurttemberg, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "97, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wurttemberg", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 101, y = 418,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_wurttemberg_g31_impacts",
        kind = "charturn",            // faction | charturn | localpre
        faction = "wurttemberg",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 31,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to wurttemberg. The price of the contract is 7000 florins.", factions = ["wurttemberg"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["wurttemberg"] },
            { op = "console", cmd = "add_money", args = "wurttemberg, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "97, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wurttemberg", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 101, y = 418,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
    {
        key = "he_imperial_army_offer_wurttemberg_g32_impacts",
        kind = "charturn",            // faction | charturn | localpre
        faction = "wurttemberg",
        turn = null,
        turnMax = null,
        conds = ["FactionIsLocal"],
        gateValue = 32,
        event = { name = "HE_IMPERIAL_ARMY_OFFER", title = "He Imperial Army Offer", body = "A mercenary company offers its services to wurttemberg. The price of the contract is 7000 florins.", factions = ["wurttemberg"] },
        resets = true,
        accept = [
            { op = "event", name = "HE_NEW_IMPERIAL_ARMY", title = "He New Imperial Army", body = "The new Imperial Army musters for the Emperor.", choice = false, factions = ["wurttemberg"] },
            { op = "console", cmd = "add_money", args = "wurttemberg, -7000" },
            { op = "counter", name = "HE_IMPERIAL_ARMY_OFFER_accepted", value = 0 },
            { op = "camera", cmd = "move_strat_camera", args = "97, 426" },
            { op = "camera", cmd = "zoom_strat_camera", args = "0" },
            { op = "army", faction = "wurttemberg", subFaction = null,
              name = "random_name", type = "general", age = 40, x = 101, y = 418,
              label = null, portrait = null, family = false,
              randomName = true,
              traits = [["Ethnic_Swabian", 1], ["Rabblerouser", 1], ["LoyaltyStarter", 1], ["Despoiler", 2], ["ReligionStarter", 1], ["BattleDread", 2], ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 1], ["HaleAndHearty", 4], ["EthnoDetermined", 1]], units = [["Saint George Banner", 2, 0, 0], ["Teutonic Knights", 2, 0, 0], ["German Knights", 2, 0, 0], ["German Pikemen", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0], ["Dismounted Bavarian Knights", 2, 0, 0]] },
        ],
        decline = [

        ]
    },
]


// ---- machinery -----------------------------------------------------------------------------------------

local function log(msg) { println("random merc offers: " + msg) }

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

// faction: the offer entry's own faction, the context the argument-less FactionIsLocal needs
local function condHolds(cond, faction = null) {
    return ::legacy.cond(::game.campaign(), cond, faction)
}

// the roller: the old slave FactionTurnEnd monitor, verbatim through the campaign-script
// bridge so the engine keeps drawing the shared 1..100 counter
::events.on("FactionTurnEnd", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        if (f.name != "slave") return
        if (!::game.runScriptCommand("generate_random_counter", "mercenary_companies 1 100"))
            log("roller refused - generate_random_counter mercenary_companies 1 100")
    }
    catch (err) {
        log("FAILED (FactionTurnEnd roller) - " + err)
    }
})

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

local function runOp(c, op) {
    if (op.op == "event") {
        // a notice popup inside a branch (HE_TRAITOR_* / HE_NEW_IMPERIAL_ARMY)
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
        }
        else {
            c.raiseEvent(op.name, op.title, op.body, false, -1, -1, ids)
        }
    }
    else if (op.op == "army") {
        spawnArmyOp(c, op)
    }
    else if (op.op == "unit") {
        runCmd({ cmd = "create_unit", via = "script", args = op.args })
    }
    else if (op.op == "console") {
        ::game.runConsoleCommand(op.cmd, op.args)
    }
    else if (op.op == "cmd") {
        runCmd(op)
    }
    else if (op.op == "camera") {
        ::game.runScriptCommand(op.cmd, op.args)
    }
    else if (op.op == "counter") {
        c.setEventCounter(op.name, op.value)
    }
    else if (op.op == "if") {
        local ok = true
        foreach (cond in op.conds)
            if (!condHolds(cond)) { ok = false; break }
        if (ok)
            foreach (sub in op.ops)
                runOp(c, sub)
    }
    else {
        log("unknown op - " + op.op)
    }
}

local function runOps(c, ops) {
    foreach (op in ops)
        runOp(c, op)
}

// resolve + offer, shared by the three drivers
local function resolveStanding(c, turn) {
    foreach (e in ENTRIES) {
        if (counter(c, PENDING + e.key) == 0) continue
        if (counter(c, e.event.name + "_accepted") > 0) {
            runOps(c, e.accept)
            if (e.resets) {
                c.setEventCounter(e.event.name + "_accepted", 0)
                c.setEventCounter(e.event.name, 0)
            }
            c.setEventCounter(PENDING + e.key, 0)
            log(e.key + ": accepted, company delivered (turn " + turn + ")")
        }
        else if (counter(c, e.event.name + "_declined") > 0) {
            runOps(c, e.decline)
            if (e.resets) {
                c.setEventCounter(e.event.name + "_declined", 0)
                c.setEventCounter(e.event.name, 0)
            }
            c.setEventCounter(PENDING + e.key, 0)
            log(e.key + ": declined (turn " + turn + ")")
        }
    }
}

local function anyStanding(c, eventName) {
    foreach (e in ENTRIES)
        if (e.event.name == eventName && counter(c, PENDING + e.key) > 0)
            return true
    return false
}

local function guardsHold(c, e) {
    // the old terminate_monitor guards: AI-controlled, kill switch, turn limit
    if (condHolds("I_IsFactionAIControlled " + e.faction) || counter(c, POPUPS_OFF) > 0)
        return false
    if (e.turnMax != null && c.turnNumber > e.turnMax)
        return false
    return true
}

local function tryOffer(c, e) {
    // 2026-12-12 retired: the neighbourhood bands come through the mercenary camps now.
    // The retired entries are tagged retired = true in ENTRIES: M2EX Squirrel has no
    // string.find (2026-12-12 log: "the index 'find' does not exist"), so the old
    // key prefix match had to go. GOTCHA (2026-12-12 evening, log: "the index 'retired'
    // (type='string') does not exist"): Squirrel THROWS on a missing table index (unlike
    // Lua's nil), and only the 42 retired entries carry the field - the bare e.retired
    // killed every FactionTurnStart/CharacterTurnStart pass on the first live entry
    // (the roaming Russian/Tatar bands, the Hospitallers, the Imperial musters, Orban).
    // Test the index first, never read a maybe-missing field.
    if ("retired" in e && e.retired == true)
        return
    if (counter(c, DONE + e.key) > 0) return
    if (counter(c, PENDING + e.key) > 0) return
    if (!guardsHold(c, e)) {
        c.setEventCounter(DONE + e.key, 1)
        return
    }
    if (e.conds != null) {
        foreach (cond in e.conds)
            if (!condHolds(cond, e.faction)) return
    }
    if (e.gateValue != null && !condHolds("I_EventCounter " + GATE + " = " + e.gateValue)) return
    if (anyStanding(c, e.event.name)) return
    local of = null
    try { of = c.factionByName(e.faction) } catch (_e) {}
    if (of == null || !of.valid) {
        c.setEventCounter(DONE + e.key, 1)
        return
    }
    c.raiseEvent(e.event.name, e.event.title, e.event.body, true, -1, -1, [of.id])
    c.setEventCounter(PENDING + e.key, 1)
    if (e.kind == "localpre" || e.turn != null)
        c.setEventCounter(DONE + e.key, 1)      // the old one-shot monitors terminated
    log(e.key + ": offered to " + e.faction + " (turn " + c.turnNumber + ")")
}

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        resolveStanding(c, turn)

        foreach (e in ENTRIES) {
            if (e.kind != "faction") continue
            if (e.faction != f.name) continue
            tryOffer(c, e)
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// Orban's guns: the old PreFactionTurnStart FactionIsLocal monitor, turn 16, once only
::events.on("PreFactionTurnStart", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        if (f.id != ::game.localFactionId()) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        resolveStanding(c, c.turnNumber)
        foreach (e in ENTRIES) {
            if (e.kind != "localpre") continue
            if (c.turnNumber != e.turn) continue
            // a pre-move save: the popup already showed - the offer is done
            if (counter(c, e.event.name) > 0) {
                c.setEventCounter(DONE + e.key, 1)
                continue
            }
            tryOffer(c, e)
        }
    }
    catch (err) {
        log("FAILED (PreFactionTurnStart) - " + err)
    }
})

// 2026-12-12 (Paul): the great guns must reach an AI Mehmed as well - the monitor above is
// FactionIsLocal, so an AI ottoman never saw the offer. Same turn-16 schedule, auto-accepted:
// an AI cannot answer popups, so the contract is simply signed. add_money must name the
// faction - the factionless form bills the local player - and the camera ops are skipped.
::events.on("PreFactionTurnStart", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        if (f.id == ::game.localFactionId()) return
        if (!condHolds("I_IsFactionAIControlled " + f.name)) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        foreach (e in ENTRIES) {
            if (e.kind != "localpre") continue
            if (e.faction != f.name) continue
            if (c.turnNumber != e.turn) continue
            if (counter(c, DONE + e.key) > 0) continue
            // a pre-move save: the popup already showed to a human - the offer is done
            if (counter(c, e.event.name) > 0) {
                c.setEventCounter(DONE + e.key, 1)
                continue
            }
            if (counter(c, POPUPS_OFF) > 0) {
                c.setEventCounter(DONE + e.key, 1)
                continue
            }
            c.setEventCounter(DONE + e.key, 1)
            foreach (op in e.accept) {
                if (op.op == "camera") continue
                if (op.op == "console" && op.cmd == "add_money")
                    ::game.runConsoleCommand(op.cmd, e.faction + ", " + op.args)
                else
                    runOp(c, op)
            }
            log(e.key + ": auto-accepted for the AI " + f.name + " (turn " + c.turnNumber + ")")
        }
    }
    catch (err) {
        log("FAILED (PreFactionTurnStart AI offers) - " + err)
    }
})

// the Imperial Army: CharacterTurnStart on a local Holy_Roman_Emperor general
::events.on("CharacterTurnStart", function(ev) {
    try {
        local ch = ev.character
        if (ch == null || !ch.valid) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        resolveStanding(c, c.turnNumber)
        local rec = ch.record
        if (rec == null || !rec.valid) return
        if (rec.traitLevel("Holy_Roman_Emperor") <= 1) return
        if (ch.faction == null || !ch.faction.valid) return
        if (ch.faction.id != ::game.localFactionId()) return
        foreach (e in ENTRIES) {
            if (e.kind != "charturn") continue
            tryOffer(c, e)
        }
    }
    catch (err) {
        log("FAILED (CharacterTurnStart) - " + err)
    }
})

// Console handle: EX.randMercOffers.report() prints the standing/terminated entries
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.randMercOffers <- {
    report = function() {
        local c = ::game.campaign()
        if (c == null) {
            log("no campaign open")
            return
        }
        local standing = 0
        local done = 0
        foreach (e in ENTRIES) {
            if (counter(c, DONE + e.key) > 0) { done++; continue }
            println("  " + e.key + ": gate " + e.gateValue
                + (counter(c, PENDING + e.key) > 0 ? ", PENDING" : "")
                + (e.turnMax != null ? ", limit " + e.turnMax : ""))
            standing++
        }
        println("random merc offers: " + standing + " live, " + done
            + " terminated, at turn " + c.turnNumber)
    },
}

println("random merc offers: ready (" + ENTRIES.len() + " entries behind the "
    + GATE + " roll)")

