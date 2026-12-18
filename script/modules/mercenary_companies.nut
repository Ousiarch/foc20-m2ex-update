// Mercenary companies (ported from the classic campaign script's company offers, 6 Dec 2026).
//
// The preset companies of the old mercenary script, rebuilt on the house API: the Catalan Company,
// an Italian condotta, a Landsknecht band, a Swiss war company, a Hussite war band and an Orphan
// band of the Bohemian brotherhood. Each carries its own captain,
// bodyguard, roster, price and list of would-be employers.
//
// When they come knocking:
//   - a war anywhere has ended, and the demobilized companies go looking for a new paymaster
//     (the stronger pulse - demobilization feeds the market), or
//   - the player is at war and has the coin; between contracts, companies prefer a fighting patron.
// The offer is a choice event: accept and the price is paid and the company spawns under your
// banner; refuse and half the time the company takes to the countryside instead, spawning as a
// rebel host near one of your settlements. Accepting with an empty treasury is a broken promise,
// and a company cheated of its pay never takes the road quietly.
//
// The hire is a contract, not a purchase: the price is the signing bonus, and for its year the
// company draws its quarter's wages each turn. Paid on time, the captain's loyalty grows; paid
// late, the men desert a few at a time - and a treacherous captain, marked at signing, may sell
// the contract outright to whatever enemy you are fighting, the banners turning where they stand.
// Contracts are signed at the winter muster and run one year, winter to winter. When the war
// they were hired for ends, or the year is out, the company stands mustered and asks to be
// renewed or released: a renewal dissolves the old muster and pulls fresh men in around the
// captain, so each year's company is a new muster of the same banner.
//
// Each company keeps a homeland: the muster falls in the company's own provinces, not on the
// employer's doorstep. A hire spawns at a random valid tile among them - the provinces the
// employer himself holds there first, then any of them on his land mass, then overseas
// (HOME_OVERSEAS 0 keeps a company on land-reachable ground); only with no home to muster in
// does the company report to the capital as before. A refused company still camps on the
// refuser's land: turned away, it is already at his door.
//
// Like the classic monitors, offers go to the human faction only; the AI hires from the pools in
// descr_mercenaries.txt. The classic system rolled one counter per round (mercenary_companies
// 1..100); this module rolls its own chances on the saved math.rand() stream, so it never
// perturbs the engine's RNG and replays identically from a reloaded save.
//
// All rosters use units verified against export_descr_unit.txt; the event pictures exist in the
// culture folders (historic_event.tga is the fallback). Lives at <mod>/script/modules/mercenary_companies.nut.

local math = require("math")
local persistent = require("game.persistent")
local campaign = ::game.campaign()

// ---- tuning --------------------------------------------------------------------------------------

local OFFER_COOLDOWN = 4     // rounds between any two offers (with winter musters, the next winter)
local COMPANY_COOLDOWN = 8   // rounds before a company the player refused asks again (two winters)
local SOLD_COOLDOWN = 16     // rounds before a served company is between contracts again
local WAR_END_WINDOW = 8     // rounds after a war ends that the demobilized companies come knocking
local WAR_END_CHANCE = 60    // percent, at the winter muster, while that window is open
local AT_WAR_CHANCE = 40     // percent, at the winter muster, while the player fights and has the coin
local RAVAGE_CHANCE = 50     // percent chance a refused company turns to ravaging
local PENDING_TTL = 2        // rounds an unanswered offer stands before it lapses
local CONTRACT_TERM = 4      // rounds a signing bonus buys: a year, one winter to the next
local PAY_INTERVAL = 1       // rounds between stipend payments (the quarter's wages, each turn)
local DESERTION = 2          // units that walk out per missed payday, honest captains
local DESERTION_FLOOR = 2    // the guard and one pike block are the last to leave
local TREACHEROUS_FLIP = 50  // percent: a treacherous captain defects at the FIRST missed pay
local TREACHEROUS_FLIP2 = 35 // percent: every missed pay after that
local LOYAL_FLIP_STRIKES = 3 // missed paydays after which even an honest captain listens to offers
local LOYAL_FLIP = 25        // percent: the chance he takes one
local HOME_TRIES = 40       // random home tiles probed per tier before the fallback
local HOME_OVERSEAS = 0     // 0: no home on the employer's land mass means the capital instead
// 2026-12-15 Paul: overseas muster was a bug (Catalan Company hired by cyprus spawned in
// Lavoro, unreachable without a fleet); companies now muster at the employer's capital instead.

// ---- the companies --------------------------------------------------------------------------------

local COMPANIES = {
    catalan = {
        display = "Catalan Company",
        captain = "Bernat", captainLast = "Vidal", age = 36,  // 2026-12-15 Paul: generic 15th-c. Catalan corsair name (was Roger de Flor, the historical 1303 captain)
        origin = "trinacria",
        home = { Palermo_Region = 1, Messina_Region = 1, Catania_Region = 1, Caltanissetta_Region = 1,
                 Malta_Region = 1, Reggio_Region = 1, Napoli_Region = 1, Salerno_Region = 1,
                 Benevento_Region = 1, San_Severo_Region = 1, Bari_Region = 1, Taranto_Region = 1,
                 Lecce_Region = 1, Cosenza_Region = 1, Potenza_Region = 1, Cagliari_Region = 1,
                 Sassari_Region = 1, Oristano_Region = 1 },
        price = 10000, fromTurn = 10,
        stipend = 250, treachery = 55, banner = [176, 34, 24],
        bodyguard = "Late Aragonese Bodyguard",
        ancillary = "mercenary_captain",
        traits = [["Catalan_Leader", 1], ["Mercenary_Leader", 1], ["Ethnic_Catalan", 1], ["Despoiler", 2],
                  ["BattleDread", 2], ["Brave", 1], ["HaleAndHearty", 5], ["ReligionStarter", 1], ["EthnoDetermined", 1]],
        roster = [
            ["Catalan Knights", 2, 1], ["Alforrats", 2, 1], ["Navarrese Infantry", 2, 2],
            ["Almogavars", 2, 2], ["Catalan Crossbowmen", 2, 2],
        ],
        ravager = [
            ["Catalan Knights", 2, 1], ["Alforrats", 2, 1], ["Jinetes", 2, 2], ["Aragonese Peones", 1, 1],
            ["Navarrese Infantry", 2, 2], ["Almogavar Long Spearmen", 1, 2], ["Almogavars", 3, 2],
            ["Catalan Crossbowmen", 2, 1], ["Almogavar Archers", 2, 1],
        ],
        offerTo = { byzantium = 1, trebizond = 1, epirus = 1, acciaiuoli = 1, archipelago = 1, gattilusi = 1, cyprus = 1 },
        pictures = { offer = "HE_CATALAN_MERCENARIES_OFFER", taken = "HE_NEW_CATALAN_COMPANY", traitor = "HE_TRAITOR_CATALAN_COMPANY" },
        offer = "The Catalan Company, the almogavers and the hard men of Aragon, is between contracts. They have fought for the Greeks and the Franks alike, and they ask a post again.",
        taken = "The florins are counted out and the banner changes hands; the almogavers march under your standard.",
        traitor = "Cheated of their post, the almogavers remember what they did to the Greeks: the countryside burns, and no road is safe.",
    },
    condotta = {
        display = "Italian Condotta",
        captain = "Giovanni", captainLast = "", age = 32,
        origin = "milan",
        home = { Milan_Region = 1, Pavia_Region = 1, Cremona_Region = 1, Piacenza_Region = 1,
                 Parma_Region = 1, Modena_Region = 1, Reggio_di_Lombardia_Region = 1,
                 Bologna_Region = 1, Ferrara_Region = 1, Mantova_Region = 1, Mirandola_Region = 1,
                 Verona_Region = 1, Vicenza_Region = 1, Padova_Region = 1, Treviso_Region = 1,
                 Brescia_Region = 1, Bergamo_Region = 1, Como_Region = 1, Novara_Region = 1,
                 Alessandria_Region = 1, Tortona_Region = 1, Casale_Region = 1, Asti_Region = 1,
                 Genova_Region = 1, Savona_Region = 1, Firenze_Region = 1, Lucca_Region = 1,
                 Pisa_Region = 1, Siena_Region = 1, Urbino_Region = 1, Ravenna_Region = 1,
                 Forli_Region = 1, Rimini_Region = 1, Ancona_Region = 1 },
        price = 10000, fromTurn = 10,
        stipend = 250, treachery = 65, banner = [28, 48, 118],
        bodyguard = "Late Famiglia Ducale",
        ravagerBodyguard = "Late Italian Bodyguard",
        ancillary = "mercenary_captain",
        traits = [["Condottiere_Leader", 1], ["Mercenary_Leader", 1], ["Despoiler", 2], ["BattleDread", 2],
                  ["Unjust", 2], ["HaleAndHearty", 5], ["ReligionStarter", 1]],
        roster = [
            ["Condottieri Heavy Cavalry", 3, 1], ["Dismounted Armigeri", 2, 1], ["Guastatori Marauders", 1, 1],
            ["Condotta Pikemen", 1, 1], ["Condotta Handgunners", 3, 1], ["Italian Pavise Crossbowmen", 2, 1],
        ],
        ravager = [
            ["Condottieri Heavy Cavalry", 3, 1], ["Lanze Spezzate Cavalry", 2, 2], ["Dismounted Armigeri", 2, 2],
            ["Guastatori Marauders", 1, 2], ["Condotta Pikemen", 2, 2], ["Condotta Handgunners", 2, 1],
            ["Italian Pavise Crossbowmen", 4, 1],
        ],
        offerTo = { milan = 1, venice = 1, genoa = 1, florence = 1, siena = 1, ferrara = 1, papal_states = 1, trinacria = 1, savoy = 1 },
        pictures = { offer = "HE_CONDOTTA_MERCENARIES_OFFER", taken = "HE_NEW_CONDOTTA_COMPANY", traitor = "HE_TRAITOR_CONDOTTA_COMPANY" },
        offer = "A condotta of the Italian companies, lances and pikemen under a captain of the schools, seeks employment. Peace on one frontier frees them; your war invites them.",
        taken = "The condotta is paid and the contract sworn on the saints; the lances ride under your banner.",
        traitor = "No contract, no bread: the company disperses into the countryside, and the farms pay what the treasury would not.",
    },
    landsknecht = {
        display = "Landsknecht Band",
        captain = "Georg", captainLast = "", age = 34,
        origin = "austria",
        home = { Wien_Region = 1, Wiener_Neustadt_Region = 1, Sankt_Polten_Region = 1,
                 Linz_Region = 1, Salzburg_Region = 1, Gratz_Region = 1, Innsbruck_Region = 1,
                 Bolzano_Region = 1, Sterzing_Region = 1, Schwaz_Region = 1, Passau_Region = 1,
                 Muhldorf_Region = 1, Munchen_Region = 1, Ingolstadt_Region = 1,
                 Landsberg_Region = 1, Landshut_Region = 1, Augsburg_Region = 1,
                 Nurnberg_Region = 1, Konstanz_Region = 1, Freiburg_Region = 1,
                 Strassburg_Region = 1, Ulm_Region = 1, Goppingen_Region = 1,
                 Stuttgart_Region = 1, Urach_Region = 1, Ravensburg_Region = 1,
                 Wurzburg_Region = 1, Bamberg_Region = 1, Ansbach_Region = 1, Prague_Region = 1,
                 Plzen_Region = 1, Cheb_Region = 1, Chomutov_Region = 1, Kutna_Hora_Region = 1,
                 Hradec_Kralove_Region = 1, Brunn_Region = 1, Ceske_Budejovice_Region = 1,
                 Opava_Region = 1,
                 // the Italian wars: the band musters anywhere in Italy (7 Dec 2026, Paul's ruling)
                 Aosta_Region = 1, Ivrea_Region = 1, Torino_Region = 1, Asti_Region = 1,
                 Cuneo_Region = 1, Monferrato_Region = 1, Pinerolo_Region = 1, Saluzzo_Region = 1,
                 Vercelli_Region = 1, Novara_Region = 1, Casale_Region = 1, Tortona_Region = 1,
                 Alessandria_Region = 1, Milan_Region = 1, Pavia_Region = 1, Cremona_Region = 1,
                 Piacenza_Region = 1, Brescia_Region = 1, Bergamo_Region = 1, Como_Region = 1,
                 Mantova_Region = 1, Verona_Region = 1, Vicenza_Region = 1, Padova_Region = 1,
                 Treviso_Region = 1, Venezia_Region = 1, Udine_Region = 1, Rovigo_Region = 1,
                 Parma_Region = 1, Reggio_di_Lombardia_Region = 1, Modena_Region = 1,
                 Bologna_Region = 1, Ferrara_Region = 1, Mirandola_Region = 1, Ravenna_Region = 1,
                 Forli_Region = 1, Rimini_Region = 1, Genova_Region = 1, Savona_Region = 1,
                 Sarzano_Region = 1, Firenze_Region = 1, Lucca_Region = 1, Pisa_Region = 1,
                 Siena_Region = 1, Arezzo_Region = 1, Volterra_Region = 1, Citta_di_Castello_Region = 1,
                 Grosetto_Region = 1, Piombino_Region = 1, Pontremoli_Region = 1, Perugia_Region = 1,
                 Spoleto_Region = 1, Terni_Region = 1, Camerino_Region = 1, Ancona_Region = 1,
                 Ascoli_Region = 1, Urbino_Region = 1, Viterbo_Region = 1, Gaeta_Region = 1,
                 Napoli_Region = 1, Salerno_Region = 1, Benevento_Region = 1, Aquila_Region = 1,
                 Campobasso_Region = 1, Termoli_Region = 1, San_Severo_Region = 1, Bari_Region = 1,
                 Taranto_Region = 1, Lecce_Region = 1, Otranto_Region = 1, Cosenza_Region = 1,
                 Potenza_Region = 1, Crotone_Region = 1, Reggio_Region = 1, Palermo_Region = 1,
                 Messina_Region = 1, Catania_Region = 1, Caltanissetta_Region = 1, Malta_Region = 1,
                 Cagliari_Region = 1, Sassari_Region = 1, Oristano_Region = 1, Gallura_Region = 1,
                 Bastia_Region = 1, Corte_Region = 1, Bonifacio_Region = 1 },
        price = 7000, fromTurn = 40,
        stipend = 175, treachery = 25, banner = [232, 232, 232],
        bodyguard = "Austrian Late Bodyguard",
        ancillary = "mercenary_captain_ger",
        traits = [["Mercenary_Leader", 1], ["Ethnic_Swabian", 1], ["Despoiler", 2], ["BattleDread", 2],
                  ["GoodCommander", 2], ["LogisticalSkill", 1], ["Brave", 2], ["HaleAndHearty", 4],
                  ["ReligionStarter", 1], ["LoyaltyStarter", 1]],
        roster = [
            ["Doppelsoldner Swordsmen", 2, 2], ["Landsknecht Pikemen", 2, 2],
            ["Landsknecht Halberdiers", 2, 1], ["Landsknecht Arquebusiers", 2, 2],
        ],
        ravager = [
            ["Welsche Garde", 2, 1], ["Doppelsoldner Swordsmen", 2, 2], ["Landsknecht Pikemen", 2, 2],
            ["Landsknecht Halberdiers", 2, 2], ["Landsknecht Arquebusiers", 2, 3],
        ],
        offerTo = { austria = 1, tyrol = 1, bavaria = 1, landshut = 1, wurttemberg = 1, freiburg = 1, bohemia = 1, hungary = 1, burgundy = 1, france = 1,
                    milan = 1, venice = 1, genoa = 1, florence = 1, siena = 1, ferrara = 1, papal_states = 1, trinacria = 1, savoy = 1 },
        pictures = { offer = "HE_LANDSKNECHT_MERCENARIES_OFFER", taken = "HE_NEW_LANDSKNECHT_COMPANY", traitor = "HE_TRAITOR_LANDSKNECHT_COMPANY" },
        offer = "A band of Landsknechte, double pay men and pike squares, is mustered out and wants a war. Their colonel names his price; the men behind him name nothing, and take everything.",
        taken = "The band is paid its doppelgelder and swears the colonel's oath; the squares march under your standard.",
        traitor = "Unpaid, the band lives off the land the way Landsknechte do: what the pike does not take, the matchlock burns.",
    },
    swiss = {
        display = "Swiss War Company",
        captain = "Hans", captainLast = "", age = 30,
        origin = "switzerland",
        home = { Zurich_Region = 1, Luzern_Region = 1, Bern_Region = 1, Chur_Region = 1,
                 Sion_Region = 1, Basel_Region = 1, Geneva_Region = 1, Neuchatel_Region = 1,
                 Vaud_Region = 1, Belinzona_Region = 1, Mustair_Region = 1, Chiavenna_Region = 1,
                 // whole Italy: the pike companies march over the Alps for whoever pays (7 Dec 2026)
                 Aosta_Region = 1, Ivrea_Region = 1, Torino_Region = 1, Asti_Region = 1,
                 Cuneo_Region = 1, Monferrato_Region = 1, Pinerolo_Region = 1, Saluzzo_Region = 1,
                 Vercelli_Region = 1, Novara_Region = 1, Casale_Region = 1, Tortona_Region = 1,
                 Alessandria_Region = 1, Milan_Region = 1, Pavia_Region = 1, Cremona_Region = 1,
                 Piacenza_Region = 1, Brescia_Region = 1, Bergamo_Region = 1, Como_Region = 1,
                 Mantova_Region = 1, Verona_Region = 1, Vicenza_Region = 1, Padova_Region = 1,
                 Treviso_Region = 1, Venezia_Region = 1, Udine_Region = 1, Rovigo_Region = 1,
                 Parma_Region = 1, Reggio_di_Lombardia_Region = 1, Modena_Region = 1,
                 Bologna_Region = 1, Ferrara_Region = 1, Mirandola_Region = 1, Ravenna_Region = 1,
                 Forli_Region = 1, Rimini_Region = 1, Genova_Region = 1, Savona_Region = 1,
                 Sarzano_Region = 1, Firenze_Region = 1, Lucca_Region = 1, Pisa_Region = 1,
                 Siena_Region = 1, Arezzo_Region = 1, Volterra_Region = 1, Citta_di_Castello_Region = 1,
                 Grosetto_Region = 1, Piombino_Region = 1, Pontremoli_Region = 1, Perugia_Region = 1,
                 Spoleto_Region = 1, Terni_Region = 1, Camerino_Region = 1, Ancona_Region = 1,
                 Ascoli_Region = 1, Urbino_Region = 1, Viterbo_Region = 1, Gaeta_Region = 1,
                 Napoli_Region = 1, Salerno_Region = 1, Benevento_Region = 1, Aquila_Region = 1,
                 Campobasso_Region = 1, Termoli_Region = 1, San_Severo_Region = 1, Bari_Region = 1,
                 Taranto_Region = 1, Lecce_Region = 1, Otranto_Region = 1, Cosenza_Region = 1,
                 Potenza_Region = 1, Crotone_Region = 1, Reggio_Region = 1, Palermo_Region = 1,
                 Messina_Region = 1, Catania_Region = 1, Caltanissetta_Region = 1, Malta_Region = 1,
                 Cagliari_Region = 1, Sassari_Region = 1, Oristano_Region = 1, Gallura_Region = 1,
                 Bastia_Region = 1, Corte_Region = 1, Bonifacio_Region = 1 },
        price = 8000, fromTurn = 16,
        stipend = 200, treachery = 15, banner = [206, 24, 24],
        bodyguard = "Bannerwacht Bodyguard",
        ancillary = "mercenary_captain_ger",
        traits = [["Mercenary_Leader", 1], ["Ethnic_Old_Kantons", 1], ["Despoiler", 2], ["BattleDread", 2],
                  ["GoodCommander", 2], ["Brave", 2], ["HaleAndHearty", 4], ["ReligionStarter", 1], ["LoyaltyStarter", 1]],
        roster = [
            ["Swiss Mercenary Pikemen", 2, 2], ["Swiss Mercenary Halberdiers", 2, 2],
            ["Swiss Crossbowmen", 2, 1], ["Swiss Pavise Crossbowmen", 2, 1],
        ],
        ravager = [
            ["Swiss Mercenary Pikemen", 3, 2], ["Swiss Mercenary Halberdiers", 2, 2], ["Auszug Pikemen", 1, 1],
            ["Landwehr Halberdiers", 1, 2], ["Swiss Crossbowmen", 2, 2], ["Swiss Pavise Crossbowmen", 2, 2],
        ],
        offerTo = { france = 1, burgundy = 1, savoy = 1, milan = 1, papal_states = 1, venice = 1, genoa = 1, trinacria = 1,
                    florence = 1, siena = 1, ferrara = 1 },
        pictures = { offer = "HE_SWISS_MERCENARIES_OFFER", taken = "HE_NEW_SWISS_COMPANY", traitor = "swiss_mercenaries" },
        offer = "A war company of the forest cantons, pikes drilled to a man, marches wherever the pay is honest. They have heard your treasury is deep and your wars many.",
        taken = "The cantonal banner is bent to yours; paid in good silver, the pikes march where you point them.",
        traitor = "The company takes its pay from the land instead: cattle, grain and whatever else the countryside will not miss quietly.",
    },
    // The Bohemian brotherhood after the compacta (7 Dec 2026, Paul's request): the war bands that
    // broke five crusades never went home. They roam Bohemia, Moravia, Silesia, Poland, Hungary and
    // the Empire between contracts, and a refused band takes to the countryside like any other.
    hussite = {
        display = "Hussite War Band",
        captain = "Prokop", captainLast = "", age = 46,
        origin = "bohemia",
        home = { Prague_Region = 1, Plzen_Region = 1, Cheb_Region = 1, Chomutov_Region = 1,
                 Kutna_Hora_Region = 1, Hradec_Kralove_Region = 1, Brunn_Region = 1,
                 Ceske_Budejovice_Region = 1, Opava_Region = 1, Nysa_Region = 1, Ratibor_Region = 1,
                 Krakow_Region = 1, Sandomierz_Region = 1, Nowy_Targ_Region = 1, Oswiecim_Region = 1,
                 Biecz_Region = 1, Pilzno_Region = 1, Cieszyn_Region = 1, Przemysl_Region = 1,
                 Lwow_Region = 1, Halicz_Region = 1, Krzemieniec_Region = 1, Bratzlav_Region = 1,
                 Spis_Region = 1,
                 Buda_Region = 1, Pest_Region = 1, Pozsony_Region = 1, Nitra_Region = 1,
                 Kassa_Region = 1, Nandorfehervar_Region = 1, Szeged_Region = 1, Debrecen_Region = 1,
                 Pecs_Region = 1, Varad_Region = 1, Gyulafehervar_Region = 1, Sopron_Region = 1,
                 Bacs_Region = 1, Veszprem_Region = 1, Lucenec_Region = 1,
                 Munchen_Region = 1, Ingolstadt_Region = 1, Landsberg_Region = 1, Augsburg_Region = 1,
                 Nurnberg_Region = 1, Wurzburg_Region = 1, Bamberg_Region = 1, Ansbach_Region = 1,
                 Konstanz_Region = 1, Ulm_Region = 1, Goppingen_Region = 1, Stuttgart_Region = 1,
                 Urach_Region = 1, Ravensburg_Region = 1, Passau_Region = 1, Muhldorf_Region = 1,
                 Straubing_Region = 1, Weiden_Region = 1, Chemnitz_Region = 1, Trier_Region = 1,
                 Luxembourg_Region = 1, Saarbrucken_Region = 1, Zweibrucken_Region = 1,
                 Hohenzollern_Region = 1, Marburg_Region = 1,
                 Wien_Region = 1, Wiener_Neustadt_Region = 1, Sankt_Polten_Region = 1, Linz_Region = 1,
                 Gratz_Region = 1, Salzburg_Region = 1, Judenburg_Region = 1, Innsbruck_Region = 1,
                 Bolzano_Region = 1, Sterzing_Region = 1, Schwaz_Region = 1, Feldkirch_Region = 1 },
        price = 6500, fromTurn = 6,
        stipend = 160, treachery = 20, banner = [92, 16, 16],
        bodyguard = "Bohemian Bodyguard",
        ancillary = "mercenary_captain_ger",
        traits = [["Hussite", 1], ["Ethnic_Bohemian", 1], ["Mercenary_Leader", 1], ["Despoiler", 2],
                  ["BattleDread", 2], ["GoodCommander", 2], ["Brave", 2], ["HaleAndHearty", 4],
                  ["ReligionStarter", 1], ["LoyaltyStarter", 1]],
        roster = [
            ["Hussite Halberdiers", 2, 2], ["Hussite Pavise Crossbowmen", 2, 2],
            ["Hussite Pavise Handgunners", 2, 2], ["Bohemian Flailmen", 2, 1],
        ],
        ravager = [
            ["Bohemian Flailmen", 2, 2], ["Bohemian Macemen", 1, 2], ["Hussite Halberdiers", 2, 2],
            ["Hussite Pavise Crossbowmen", 2, 1], ["Hussite Pavise Handgunners", 2, 2],
            ["Bohemian Archers", 2, 2],
        ],
        offerTo = { poland = 1, bohemia = 1, bratrici = 1, hungary = 1, austria = 1, bavaria = 1,
                    landshut = 1, wurttemberg = 1, freiburg = 1, tyrol = 1 },
        pictures = { offer = "HE_HUSSITE_MERCENARIES_OFFER", taken = "hussites", traitor = "HE_TRAITOR_HUSSITE_COMPANY" },
        offer = "A war band of the Bohemian brotherhood, halberds and handguns and the preachers' word still in their ears, stands mustered between wars. They broke crusades for the chalice; they ask a banner worth following and a purse worth the oath.",
        taken = "The chalice is raised, the oath sworn on the book, and the war band falls in under your standard.",
        traitor = "Unpaid, the brotherhood remembers the wagon forts and the burning fields: what they defended at home, they now take from your countryside with interest.",
    },
    orphans = {
        display = "Orphan Band",
        captain = "Jan", captainLast = "Jiskra", age = 44,
        origin = "bohemia",
        home = { Kassa_Region = 1, Nitra_Region = 1, Pozsony_Region = 1, Buda_Region = 1,
                 Pest_Region = 1, Varad_Region = 1, Szeged_Region = 1, Debrecen_Region = 1,
                 Pecs_Region = 1, Sopron_Region = 1, Bacs_Region = 1, Veszprem_Region = 1,
                 Lucenec_Region = 1, Munkacs_Region = 1, Huszt_Region = 1, Ujlak_Region = 1,
                 Nagybanya_Region = 1, Kovin_Region = 1, Beszterce_Region = 1, Kronstadt_Region = 1,
                 Sibiu_Region = 1, Nandorfehervar_Region = 1, Gyulafehervar_Region = 1,
                 Brunn_Region = 1, Opava_Region = 1, Nysa_Region = 1, Ratibor_Region = 1,
                 Prague_Region = 1, Kutna_Hora_Region = 1, Hradec_Kralove_Region = 1,
                 Ceske_Budejovice_Region = 1, Plzen_Region = 1,
                 Krakow_Region = 1, Sandomierz_Region = 1, Nowy_Targ_Region = 1, Oswiecim_Region = 1,
                 Biecz_Region = 1, Pilzno_Region = 1, Cieszyn_Region = 1, Przemysl_Region = 1,
                 Lwow_Region = 1, Spis_Region = 1 },
        price = 5000, fromTurn = 12,
        stipend = 130, treachery = 35, banner = [64, 64, 64],
        bodyguard = "Bohemian Bodyguard",
        ancillary = "mercenary_captain_ger",
        traits = [["Hussite", 1], ["Ethnic_Bohemian", 1], ["Mercenary_Leader", 1], ["Despoiler", 2],
                  ["BattleDread", 2], ["Brave", 2], ["HaleAndHearty", 4],
                  ["ReligionStarter", 1], ["LoyaltyStarter", 1]],
        roster = [
            ["Bohemian Flailmen", 2, 2], ["Bohemian Macemen", 1, 2], ["Hussite Halberdiers", 2, 1],
            ["Hussite Pavise Crossbowmen", 2, 1], ["Bohemian Archers", 2, 1],
        ],
        ravager = [
            ["Bohemian Flailmen", 3, 2], ["Bohemian Macemen", 2, 2], ["Hussite Halberdiers", 1, 2],
            ["Bohemian Archers", 2, 2], ["Hussite Pavise Crossbowmen", 1, 1],
        ],
        offerTo = { poland = 1, bohemia = 1, bratrici = 1, hungary = 1, austria = 1 },
        pictures = { offer = "HE_HUSSITE_MERCENARIES_OFFER", taken = "hussites", traitor = "HE_TRAITOR_HUSSITE_COMPANY" },
        offer = "The Orphans, the brothers who never went home, ride the roads between Poland and the mountains of Hungary. Sons of a war that ended before they did, they know no trade but the flail and the pike, and they ask employment.",
        taken = "Silver is counted, the brothers mount up, and the Orphan band rides under your banner.",
        traitor = "The Orphans were promised pay and given words. They take their wage from the countryside instead, as they have done before, and the roads remember them.",
    },
}

// ---- state and helpers ----------------------------------------------------------------------------

local function log(line) {
    println("[mercenary] " + line)
}

// saved with the campaign: the open offer, the cooldowns, and the war snapshot that detects peace
local function state() {
    if (!("mercenaryCompanies" in persistent)) persistent.mercenaryCompanies <- {}
    local st = persistent.mercenaryCompanies
    if (!("lastOfferTurn" in st)) st.lastOfferTurn <- -99
    if (!("pending" in st)) st.pending <- ""        // the company key with an open offer
    if (!("pendingTurn" in st)) st.pendingTurn <- -1
    if (!("contracts" in st)) st.contracts <- {}     // the active company contracts
    if (!("pendingMuster" in st)) st.pendingMuster <- ""   // the company key with an open muster-out
    if (!("pendingMusterTurn" in st)) st.pendingMusterTurn <- -1
    if (!("lastWarEndTurn" in st)) st.lastWarEndTurn <- -99
    if (!("wars" in st)) st.wars <- {}                // the war snapshot, keys "id-id"
    if (!("companies" in st)) st.companies <- {}
    foreach (k, _c in COMPANIES)
        if (!(k in st.companies)) st.companies[k] <- { offered = -99, sold = -99 }
    return st
}

local function isRealm(f) {
    return f != null && f.valid && f.status == 0 && f.name != "slave"
}

// FactionDiplomacy.state: 0 allied, 100 suspicious, 200 neutral, 400 hostile, 600 at war
local function atWar(a, b) {
    local d = campaign.diplomacyWith(a.id, b.id)
    return d != null && d.valid && d.state == 600
}

// findValidTileNear can answer a sea tile next to a port; walk the rings around the town for a
// passable land tile instead (the client_ruler land walk, kept local on purpose)
local function landTileNear(x, y) {
    for (local r = 1; r <= 3; r++)
        for (local dx = -r; dx <= r; dx++)
            for (local dy = -r; dy <= r; dy++) {
                if (dx != r && dx != -r && dy != r && dy != -r)
                    continue
                local tl = ::stratMap.tile(x + dx, y + dy)
                if (tl == null || !tl.isLand || tl.isImpassable)
                    continue
                local t = ::stratMap.findValidTileNear(x + dx, y + dy, ::Enum.CharacterType.namedCharacter)
                if (t == null)
                    continue
                local tt = ::stratMap.tile(t.x, t.y)
                if (tt != null && tt.isLand)
                    return t
            }
    return null
}

// the land mass a position stands on, or -1: the connectivity test for a home muster
local function landMassAt(x, y) {
    local rid = ::game.tileRegionId(x, y)
    if (rid == null)
        return -1
    local r = ::stratMap.region(rid)
    return r != null && r.valid && r.landMass != null && r.landMass.valid ? r.landMass.index : -1
}

// the company's home provinces, by descr_regions name; names the map does not know are skipped
local function homeRegions(c) {
    local out = []
    foreach (rn, _v in c.home) {
        local r = ::stratMap.findRegion(rn)
        if (r != null && r.valid && !r.isSea && r.tileCount > 0)
            out.append(r)
    }
    return out
}

// a random free land tile among the given home regions, or null after HOME_TRIES probes
local function freeTileIn(regions) {
    for (local i = 0; i < HOME_TRIES; i++) {
        local r = regions[math.rand() % regions.len()]
        local t = r.tileAt(math.rand() % r.tileCount)
        if (t == null || !t.valid || !t.isLand || t.isImpassable)
            continue
        if (!::game.isTileFree(t.x, t.y))
            continue
        return t
    }
    return null
}

// Where a company musters: a random valid tile in its homeland - the provinces the employer
// holds there himself first, then any of them on his land mass, then across the sea when
// HOME_OVERSEAS allows it. Null means no home to muster in; the caller falls back to his capital.
local function homeTile(f, c, seat) {
    local regions = homeRegions(c)
    if (regions.len() == 0)
        return null
    local owned = []
    local near = []
    local myMass = seat != null ? landMassAt(seat.tileX, seat.tileY) : -1
    foreach (r in regions) {
        if (r.faction != null && r.faction.valid && r.faction.id == f.id)
            owned.append(r)
        else if (myMass >= 0 && r.landMass != null && r.landMass.valid && r.landMass.index == myMass)
            near.append(r)
    }
    local t = owned.len() > 0 ? freeTileIn(owned) : null
    if (t == null && near.len() > 0)
        t = freeTileIn(near)
    if (t == null && HOME_OVERSEAS != 0)
        t = freeTileIn(regions)
    return t
}

// the engine keeps a dead character's label forever, so every spawn takes a name nobody holds
local function mercLabel(key) {
    for (local n = 0; n < 50; n++) {
        local label = n == 0 ? "merc_" + key : "merc_" + key + "_" + n
        if (campaign.findCharacterByLabel(label) == null)
            return label
    }
    return null
}

local function originId(name) {
    local f = campaign.factionByName(name)
    return f != null && f.valid ? f.id : -1
}

// The company takes service: one stack, the captain and his guard at its head, the roster behind,
// mustered in its homeland rather than on the employer's doorstep. The money moves only after
// the spawn succeeds - a refused spawn must not eat the treasury. Returns the muster's province
// name, or null when no muster could be placed.
local function hire(f, c, key, st, turn) {
    local seat = f.capital
    if (seat == null && f.settlementCount > 0)
        seat = f.settlement(0)
    if (seat == null)
        return null
    // the company musters in its homeland; the capital is only the fallback
    local t = homeTile(f, c, seat)
    if (t == null)
        t = landTileNear(seat.tileX, seat.tileY)
    if (t == null) {
        log("no free land tile to muster on; the deal falls through")
        return null
    }
    local label = mercLabel(key)
    if (label == null)
        return null
    local bg = ::units.indexOf(c.bodyguard)
    if (bg < 0) {
        log("bodyguard unit unknown: " + c.bodyguard)
        return null
    }
    local army = f.spawnArmy(c.captain, c.captainLast, ::Enum.CharacterType.namedCharacter, label, "",
                             t.x, t.y, c.age, false, originId(c.origin), bg, 2, 0, 0, -1)
    if (army == null || army.leader == null) {
        log("spawn refused at " + t.x + "," + t.y)
        return null
    }
    foreach (e in c.roster)
        for (local i = 0; i < e[2]; i++)
            army.createUnit(e[0], e[1], 0, 0, -1)
    try {
        foreach (t2 in c.traits)
            army.leader.record.addTrait(t2[0], t2[1])
        army.leader.record.acquireAncillary(c.ancillary, true)
    }
    catch (err) {
        log("captain traits/ancillary at " + seat.name + " - " + err)
    }
    // the company keeps its own banner colour, in your army list or anyone else's
    try {
        army.usesOwnBannerColour = true
        army.bannerRed = c.banner[0]
        army.bannerGreen = c.banner[1]
        army.bannerBlue = c.banner[2]
    }
    catch (err) {
        log("banner colours refused - " + err)
    }
    // the contract: the term, the wars it was hired to fight, and the captain's oath
    local units = 1
    foreach (e in c.roster)
        units = units + e[2]
    local ct = { hired = turn, strikes = 0, renewed = 0, muster = 0, units = units, label = label,
                 traitor = (math.rand() % 100) < c.treachery ? 1 : 0, wars = {} }
    local n = ::game.factionCount()
    for (local i = 0; i < n; i++) {
        local b = ::game.faction(i)
        if (!isRealm(b) || b.id == f.id) continue
        if (atWar(f, b)) ct.wars[b.id] <- 1
    }
    st.contracts[key] <- ct
    try { army.leader.record.loyalty = 6 } catch (err) { }
    local muster = t.x + "," + t.y
    local rid = ::game.tileRegionId(t.x, t.y)
    if (rid != null) {
        local mr = ::stratMap.region(rid)
        if (mr != null && mr.valid && mr.displayName != "")
            muster = mr.displayName
    }
    log(c.display + " hired by " + f.name + ", mustered in " + muster +
        (ct.traitor == 1 ? " (the captain's oath is flexible)" : ""))
    return muster
}

// The company ravages the countryside: a rebel host in the victim's own culture, camped on the
// land of one of his settlements. Where it marches from there is the slave AI's business.
local function ravage(f, c, key) {
    if (f.settlementCount == 0)
        return false
    local s = f.settlement(math.rand() % f.settlementCount)
    if (s == null)
        return false
    local t = landTileNear(s.tileX, s.tileY)
    if (t == null) {
        log("no free land tile near " + s.name + "; the company moves on")
        return false
    }
    local label = mercLabel(key + "_raider")
    if (label == null)
        return false
    local slave = campaign.factionByName("slave")
    if (slave == null || !slave.valid)
        return false
    local bgName = "ravagerBodyguard" in c ? c.ravagerBodyguard : c.bodyguard
    local bg = ::units.indexOf(bgName)
    if (bg < 0)
        bg = ::units.indexOf(c.bodyguard)
    local army = slave.spawnArmy(c.captain, c.captainLast, ::Enum.CharacterType.namedCharacter, label, "",
                                 t.x, t.y, c.age, false, originId(c.origin), bg, 3, 0, 0, -1)
    if (army == null || army.leader == null) {
        log("ravager spawn refused at " + s.name)
        return false
    }
    foreach (e in c.ravager)
        for (local i = 0; i < e[2]; i++)
            army.createUnit(e[0], e[1], 0, 0, -1)
    try {
        foreach (t2 in c.traits)
            army.leader.record.addTrait(t2[0], t2[1])
        army.leader.record.acquireAncillary(c.ancillary, true)
    }
    catch (err) {
        log("ravager traits/ancillary at " + s.name + " - " + err)
    }
    log(c.display + " refused by " + f.name + ", ravaging the countryside of " + s.name)
    return true
}

// ---- the war watch ---------------------------------------------------------------------------------

// one snapshot per round of every standing war between living realms, keyed "id-id" (a table,
// not an array: tables are the one shape the persistent store is known to round-trip)
local function warSnapshot() {
    local snap = {}
    local n = ::game.factionCount()
    for (local i = 0; i < n; i++) {
        local a = ::game.faction(i)
        if (!isRealm(a)) continue
        for (local j = i + 1; j < n; j++) {
            local b = ::game.faction(j)
            if (!isRealm(b)) continue
            if (atWar(a, b))
                snap[(a.id < b.id ? a.id + "-" + b.id : b.id + "-" + a.id)] <- true
        }
    }
    return snap
}

// A pair in the old snapshot and gone from the new one is a war that ended: the companies muster
// out and go looking for a paymaster. The first snapshot of a campaign only records the baseline.
local function watchWars(st, turn) {
    local snap = warSnapshot()
    local ended = false
    foreach (p, _v in st.wars)
        if (!(p in snap)) { ended = true; break }
    if (ended) {
        st.lastWarEndTurn = turn
        log("a war has ended; the demobilized companies go looking for employment")
    }
    st.wars = snap
}

local function playerAtWar(f) {
    local n = ::game.factionCount()
    for (local i = 0; i < n; i++) {
        local b = ::game.faction(i)
        if (!isRealm(b) || b.id == f.id) continue
        if (atWar(f, b)) return true
    }
    return false
}

// ---- the offer --------------------------------------------------------------------------------------

local function counter(name) {
    local v = campaign.getEventCounter(name)
    return v == null ? 0 : v
}

local function eligible(st, turn, fname, treasury) {
    local out = []
    foreach (k, c in COMPANIES) {
        if (turn < c.fromTurn) continue
        if (!(fname in c.offerTo)) continue
        if (treasury < c.price) continue
        local cs = st.companies[k]
        if (turn - cs.offered < COMPANY_COOLDOWN) continue
        if (turn - cs.sold < SOLD_COOLDOWN) continue
        if (k in st.contracts) continue   // under contract: not on the market
        out.append(k)
    }
    return out
}

local function makeOffer(f, st, turn, warJustEnded) {
    local cands = eligible(st, turn, f.name, f.money)
    if (cands.len() == 0) return
    local chance = warJustEnded ? WAR_END_CHANCE : AT_WAR_CHANCE
    if ((math.rand() % 100) >= chance) return

    local k = cands[math.rand() % cands.len()]
    local c = COMPANIES[k]
    local body = c.offer + "\n\nThe captain asks " + c.price + " florins for the company's contract." +
        (warJustEnded
            ? "Their paymaster made his peace, and the company must eat."
            : "They hear your realm is at war, and wars feed companies.") +
        "\n\nAccept, and they march under your banner. Refuse, and they may take what you would not give."
    campaign.setEventCounter(c.pictures.offer + "_accepted", 0)
    campaign.setEventCounter(c.pictures.offer + "_declined", 0)
    campaign.raiseEvent(c.pictures.offer, "A Company Seeks Employment", body, true, -1, -1, [f.id])
    st.pending = k
    st.pendingTurn = turn
    st.lastOfferTurn = turn
    st.companies[k].offered = turn
    log("offer: " + c.display + " to " + f.name + " (turn " + turn + ")")
}

local function resolvePending(f, st, turn) {
    if (st.pending == "") return
    local k = st.pending
    if (!(k in COMPANIES)) { st.pending = ""; return }   // a save from another module version
    local c = COMPANIES[k]

    local acc = counter(c.pictures.offer + "_accepted")
    local dec = counter(c.pictures.offer + "_declined")
    if (acc == 0 && dec == 0) {
        // unanswered: the offer stands a round, then the company moves on
        if (turn - st.pendingTurn >= PENDING_TTL) {
            st.pending = ""
            log(c.display + ": the offer lapsed unanswered")
        }
        return
    }
    campaign.setEventCounter(c.pictures.offer + "_accepted", 0)
    campaign.setEventCounter(c.pictures.offer + "_declined", 0)
    st.pending = ""

    if (acc > 0) {
        if (f == null || !f.valid || f.status != 0) return
        if (f.money < c.price) {
            // a broken promise: the company takes the treachery worse than a plain refusal
            log(c.display + ": the treasury could not pay; the contract is broken")
            if (ravage(f, c, k)) {
                campaign.raiseEvent(c.pictures.traitor, "The Company Turns on You",
                    "The silver you promised was not in the treasury, and the company does not forgive a debt. " + c.traitor,
                    false, -1, -1, [f.id])
            }
            return
        }
        local where = hire(f, c, k, st, turn)
        if (where != null) {
            f.money = f.money - c.price
            st.companies[k].sold = turn
            campaign.raiseEvent(c.pictures.taken, "The " + c.display + " Takes Service",
                c.taken + " The " + c.price + " florins are paid; the company musters at " + where + ".",
                false, -1, -1, [f.id])
        }
        return
    }

    // declined: half the time the company takes to the countryside
    if ((math.rand() % 100) < RAVAGE_CHANCE) {
        if (f != null && f.valid && f.status == 0 && ravage(f, c, k)) {
            campaign.raiseEvent(c.pictures.traitor, "The Company Ravages the Countryside",
                "They were told there was no employment, and the company found employment of its own. " + c.traitor,
                false, -1, -1, [f.id])
        }
    }
    else
        log(c.display + ": refused, and the company took the road")
}

// ---- the contract ------------------------------------------------------------------------------------

// The captain sells the contract. An enemy at war buys the stack where it stands, out of that
// enemy's own treasury; with no war to sell it to, the company rides out and turns brigand under
// the slave banner. Treacherous captains give no warning - that is what treacherous means.
local function defect(f, c, cap, turn) {
    local army = cap.army
    if (army == null || !army.valid)
        return false
    local enemies = []
    local n = ::game.factionCount()
    for (local i = 0; i < n; i++) {
        local b = ::game.faction(i)
        if (!isRealm(b) || b.id == f.id) continue
        if (atWar(f, b)) enemies.append(b)
    }
    if (enemies.len() > 0) {
        local buyer = enemies[math.rand() % enemies.len()]
        army.faction = buyer
        local fee = c.price / 2
        buyer.money = buyer.money > fee ? buyer.money - fee : 0
        try { cap.record.loyalty = 3 } catch (err) { }
        campaign.raiseEvent(c.pictures.traitor, "The Company Defects",
            "The " + c.display + " has sold its contract. Their banner turned in the night: they march now for " +
            buyer.name + ", bought with silver that should have been yours. The captain sends his regards.",
            false, -1, -1, [f.id])
        log(c.display + " defected to " + buyer.name + " (turn " + turn + ")")
        return true
    }
    local slave = campaign.factionByName("slave")
    if (slave == null || !slave.valid)
        return false
    army.faction = slave
    try { cap.record.loyalty = 0 } catch (err) { }
    campaign.raiseEvent(c.pictures.traitor, "The Company Rides Out",
        "Unpaid and undeceived, the " + c.display + " has quit your service. " + c.traitor,
        false, -1, -1, [f.id])
    log(c.display + " quit the service of " + f.name + " and turned brigand (turn " + turn + ")")
    return true
}

// The term is spent, or the war that hired them is over: the company stands mustered and asks
// whether the contract is renewed (half the signing price) or dissolved.
local function openMuster(f, st, k, c, reason, turn) {
    local ct = st.contracts[k]
    local bonus = c.price / 2
    campaign.setEventCounter(c.pictures.offer + "_MUSTER_accepted", 0)
    campaign.setEventCounter(c.pictures.offer + "_MUSTER_declined", 0)
    local body = reason == "war"
        ? "The war that hired the " + c.display + " is over, and the company stands mustered on your lands, waiting on your word."
        : "The " + c.display + "'s year is out: the contract stands at its winter's end, and the captain asks what follows."
    body = body + "\n\nRenew the contract for " + bonus + " florins and they muster fresh men for another year, or disband the company and let the men go."
    campaign.raiseEvent(c.pictures.offer + "_MUSTER", "The Muster Rolls", body, true, -1, -1, [f.id])
    ct.muster = 1
    st.pendingMuster = k
    st.pendingMusterTurn = turn
    log(c.display + ": muster-out offered (" + reason + ", turn " + turn + ")")
}

// A contract names the enemies it was hired against; when none of them still stands, the
// company's war is over and it stands mustered - the same choice as the term running out.
local function contractWarWatch(st, turn) {
    if (st.pendingMuster != "") return
    local player = campaign.factionById(::game.localFactionId())
    if (player == null || !player.valid || player.status != 0) return
    foreach (k, ct in st.contracts) {
        if (ct.muster == 1) continue
        if (turn - ct.hired <= 0) continue
        if (ct.wars.len() == 0) continue
        local fighting = false
        foreach (id, _v in ct.wars) {
            local b = campaign.factionById(id)
            if (b != null && b.valid && atWar(player, b)) { fighting = true; break }
        }
        if (!fighting && k in COMPANIES) {
            openMuster(player, st, k, COMPANIES[k], "war", turn)
            if (st.pendingMuster != "") return
        }
    }
}

// Every PAY_INTERVAL rounds the company draws its stipend at the player's turn start. Paid, the
// arrears heal and the captain's loyalty grows; unpaid, the men desert a few at a time, and the
// captain starts listening to other voices. The units guard leaves stacks the player has mixed
// his own men into alone.
local function payDay(f, st, turn) {
    local gone = []
    foreach (k, ct in st.contracts) {
        if (!(k in COMPANIES)) { gone.append(k); continue }
        local c = COMPANIES[k]
        local elapsed = turn - ct.hired
        if (elapsed <= 0) continue
        // the year is out: the company stands mustered at the following winter (re-asked at the
        // pay cadence, so a renewal that cannot be paid keeps being pressed)
        if (campaign.season == 0 && elapsed >= CONTRACT_TERM) {
            if (ct.muster == 0 && st.pendingMuster == "" && turn - st.pendingMusterTurn >= PAY_INTERVAL)
                openMuster(f, st, k, c, "term", turn)
            continue
        }
        if (elapsed % PAY_INTERVAL != 0) continue
        local cap = campaign.findCharacterByLabel(ct.label)
        if (cap == null || !cap.valid) {
            log(c.display + ": the captain is gone; the contract is ended")
            campaign.raiseEvent(c.pictures.taken, "The Company Is No More",
                "The " + c.display + " died in your wars, and the survivors have scattered to the roads.",
                false, -1, -1, [f.id])
            gone.append(k)
            continue
        }
        local army = cap.army
        local hasStack = army != null && army.valid && army.unitCount <= ct.units
        if (f.money >= c.stipend) {
            f.money = f.money - c.stipend
            if (ct.strikes > 0) ct.strikes = ct.strikes - 1
            try { if (cap.record.loyalty < 8) cap.record.loyalty = cap.record.loyalty + 1 }
            catch (err) { }
            log(c.display + ": paid " + c.stipend + "f (turn " + turn + ")")
        }
        else {
            ct.strikes = ct.strikes + 1
            local flipped = false
            if (ct.traitor == 1) {
                // no warning, no desertion: one missed pay and the captain may simply sell you
                local chance = ct.strikes == 1 ? TREACHEROUS_FLIP : TREACHEROUS_FLIP2
                if (hasStack && (math.rand() % 100) < chance)
                    flipped = defect(f, c, cap, turn)
                else if (hasStack && army.unitCount - 1 >= DESERTION_FLOOR)
                    army.unitCount = army.unitCount - 1
            }
            else {
                if (hasStack && army.unitCount - DESERTION >= DESERTION_FLOOR)
                    army.unitCount = army.unitCount - DESERTION
                if (ct.strikes >= LOYAL_FLIP_STRIKES && hasStack && (math.rand() % 100) < LOYAL_FLIP)
                    flipped = defect(f, c, cap, turn)
            }
            if (flipped)
                gone.append(k)
            else {
                log(c.display + ": the pay is in arrears (strikes " + ct.strikes + ")")
                campaign.raiseEvent(c.pictures.traitor, "The Company's Pay Is In Arrears",
                    "The treasury could not meet the " + c.display + "'s stipend. " +
                    (ct.traitor == 1
                        ? "The captain is a man of flexible oaths. Watch him."
                        : "Honest captains have honest limits; the men are counting days.") +
                    " " + c.traitor,
                    false, -1, -1, [f.id])
            }
        }
    }
    foreach (k in gone) {
        st.companies[k].sold = turn
        if (k in st.contracts) st.contracts.$rawdelete(k)
    }
}

// The muster-out choice resolves like an offer: renewed at half the signing price, or disbanded.
// Left unanswered it lapses into a strike - kept waiting, the company takes offense.
local function resolveMuster(f, st, turn) {
    if (st.pendingMuster == "") return
    local k = st.pendingMuster
    if (!(k in COMPANIES) || !(k in st.contracts)) { st.pendingMuster = ""; return }
    local c = COMPANIES[k]
    local ct = st.contracts[k]
    local acc = counter(c.pictures.offer + "_MUSTER_accepted")
    local dec = counter(c.pictures.offer + "_MUSTER_declined")
    if (acc == 0 && dec == 0) {
        if (turn - st.pendingMusterTurn >= PENDING_TTL) {
            st.pendingMuster = ""
            ct.muster = 0
            ct.strikes = ct.strikes + 1
            // rebuild the war list so the war watch does not ask again next round; the spent
            // term keeps the question alive, at the pay cadence
            if (f != null && f.valid && f.status == 0) {
                ct.wars = {}
                local nw = ::game.factionCount()
                for (local i = 0; i < nw; i++) {
                    local b = ::game.faction(i)
                    if (!isRealm(b) || b.id == f.id) continue
                    if (atWar(f, b)) ct.wars[b.id] <- 1
                }
            }
            log(c.display + ": the muster-out lapsed unanswered; the company waits, sourly")
        }
        return
    }
    campaign.setEventCounter(c.pictures.offer + "_MUSTER_accepted", 0)
    campaign.setEventCounter(c.pictures.offer + "_MUSTER_declined", 0)
    st.pendingMuster = ""
    ct.muster = 0

    if (acc > 0) {
        // a dead captain ends the contract: no renewal, and no bonus leaves the treasury
        local cap = campaign.findCharacterByLabel(ct.label)
        if (cap == null || !cap.valid) {
            st.contracts.$rawdelete(k)
            st.companies[k].sold = turn
            log(c.display + ": the captain is gone; the contract is ended")
            return
        }
        local bonus = c.price / 2
        if (f == null || !f.valid || f.status != 0) return
        if (f.money < bonus) {
            ct.strikes = ct.strikes + 1
            ct.wars = {}
            local nw = ::game.factionCount()
            for (local i = 0; i < nw; i++) {
                local b = ::game.faction(i)
                if (!isRealm(b) || b.id == f.id) continue
                if (atWar(f, b)) ct.wars[b.id] <- 1
            }
            log(c.display + ": the renewal could not be paid")
            return
        }
        f.money = f.money - bonus
        ct.hired = turn
        ct.renewed = ct.renewed + 1
        ct.strikes = 0
        ct.wars = {}
        local n = ::game.factionCount()
        for (local i = 0; i < n; i++) {
            local b = ::game.faction(i)
            if (!isRealm(b) || b.id == f.id) continue
            if (atWar(f, b)) ct.wars[b.id] <- 1
        }
        // the renewal dissolves the old muster and pulls fresh men in around the captain: the
        // guard stands, the year's survivors take their discharge, the new muster falls in
        local army = cap.army
        if ((army == null || !army.valid) && cap.isGeneral())
            army = cap.createArmy()
        if (army != null && army.valid && army.unitCount <= ct.units) {
            try { army.unitCount = 1 } catch (err) { log("re-muster: " + err) }
            foreach (e in c.roster)
                for (local i = 0; i < e[2]; i++)
                    army.createUnit(e[0], e[1], 0, 0, -1)
        }
        else
            log(c.display + ": re-muster skipped, the stack is tangled with the player's own men")
        campaign.raiseEvent(c.pictures.taken, "The Contract Renewed",
            "The " + c.display + "'s year is paid for. The old muster takes its discharge, fresh men fall in under the " +
            "captain's guard, and the company stands for another year under your banner.",
            false, -1, -1, [f.id])
        log(c.display + ": contract renewed, fresh muster pulled in (year " + (ct.renewed + 1) + ")")
        return
    }

    // disband: the stack dissolves, the captain leaves your service, the men take the road
    local cap = campaign.findCharacterByLabel(ct.label)
    if (cap != null && cap.valid) {
        local army = cap.army
        if (army != null && army.valid && army.unitCount <= ct.units) {
            try { army.unitCount = 0 } catch (err) { log("disband: " + err) }
        }
        try { cap.kill() } catch (err) { log("disband: " + err) }
    }
    st.contracts.$rawdelete(k)
    // a company released cleanly comes back to the market sooner than one that left angry
    st.companies[k].sold = turn - (SOLD_COOLDOWN - COMPANY_COOLDOWN)
    st.companies[k].offered = turn
    if (f != null && f.valid)
        campaign.raiseEvent(c.pictures.taken, "The Company Is Disbanded",
            "The " + c.display + " is paid off and mustered out. The men take the road; the captain keeps your name in his book.",
            false, -1, -1, [f.id])
    log(c.display + ": disbanded at muster-out")
}

// ---- wiring -----------------------------------------------------------------------------------------

::events.on("FactionTurnStart", function(e) {
    local f = e.faction
    if (f == null || !f.valid || f.id != ::game.localFactionId()) return
    try {
        local st = state()
        local turn = campaign.turnNumber
        // a stale pending is resolved here too, so a lapsed offer never blocks a new one
        resolvePending(f, st, turn)
        resolveMuster(f, st, turn)
        payDay(f, st, turn)
        if (st.pending != "") return
        if (counter("scripted_events_disabled") > 0) return
        if (f.status != 0 || f.settlementCount == 0) return
        if (turn - st.lastOfferTurn < OFFER_COOLDOWN) return
        local warJustEnded = (turn - st.lastWarEndTurn) <= WAR_END_WINDOW
        local atWarNow = playerAtWar(f)
        if (!warJustEnded && !atWarNow) return
        // contracts are signed at the winter muster: no company takes the field mid-year
        if (campaign.season != 0) return
        makeOffer(f, st, turn, warJustEnded)
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// The player answers during his turn; the round's end resolves the offer and watches the wars
::events.on("turnChanged", function(turn) {
    try {
        local st = state()
        watchWars(st, turn)
        contractWarWatch(st, turn)
        local f = campaign.factionById(::game.localFactionId())
        resolvePending(f, st, turn)
        resolveMuster(f, st, turn)
    }
    catch (err) {
        log("FAILED (turnChanged) - " + err)
    }
})

// record the opening wars without treating them as endings
state().wars = warSnapshot()
log("loaded: " + COMPANIES.len() + " mercenary companies")
