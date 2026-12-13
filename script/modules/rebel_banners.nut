// Rebel banner colours - one standard colour per rebel sub-faction.
//
// descr_rebel_factions.txt has no colour keyword (the classic parser accepts only category /
// chance / description / unit), but the engine keeps a per-record banner-colour override in
// Data::RebelFactionRegistry, read by ARMY::banner_display_colour_get at draw time. This module
// writes it once per script world through the house rebels API:
//
//     rebels.setBannerColour(rebels.styleOf(faction), r, g, b)   // also switches the override on
//
// Engine facts worth knowing (SqRebelFaction.cpp, RebelFactionRegistry.h):
//   * The repaint shows on the next frame - the standard reads the override when drawn.
//   * An army that sets its OWN colour (army.usesOwnBannerColour, e.g. mercenary_companies.nut)
//     still wins over this per-faction override.
//   * rebels.setBannerSymbol() IS drawn (bullet rewritten 2026-12-11 - the old text said
//     "stored but NOT drawn yet", which predated the WP3.12 banner registry): a symbol
//     registered with game.models.addBanner swaps the whole STANDARD_FAC texture+rect at
//     draw time and beats the culture's crossed-swords sheet quadrant.
//   * The radar/minimap is NOT affected: a rebel-held settlement belongs to the slave faction,
//     so the region fill keeps the slave faction's primary_colour from descr_sm_factions.txt.
//   * DB edits are live and not saved, so the colours are re-applied on GameReloaded and
//     campaignMapLoaded (idempotent writes, safe to run repeatedly).
//
// Palette policy (2026-12-07 rewrite): per-faction heraldry, not regional groups.
//   * Where a 15th-c. coat exists, the banner takes one of its tinctures; the comment says which.
//   * Checked against descr_sm_factions.txt so a rebel stack never flies its region owner's
//     primary_colour (mod colours: serbia yellow, croatia cream, hungary salmon, ottoman green,
//     byzantium purple, ragusa white, austria black, milan steel blue, mamluks yellow...).
//     Where the faction took one tincture of the arms, the rebels take the other - e.g. Polish
//     rebels fly the eagle's silver because Poland flies the crimson field.
//   * Entries whose arms are unrecorded or post-date 1448 say so in the comment and take a
//     regional shade chosen for map readability. Correct them freely.
//
// NOTE: descr_rebel_factions.txt contains Signoria_of_Vicenza_Rebels twice (two separate
// records). Both get the same colour here; byName-style lookups only ever find the first.

// name -> [r, g, b]. Per-name entries, grouped by region, one comment each.
local COLOURS = {

    // ------------------------------------------------------------------ generic
    ["brigands"]           = [96, 82, 58],   // road-worn dun
    ["pirates"]            = [26, 32, 48],   // dark sea navy
    ["gladiator_uprising"] = [148, 24, 24],  // arena crimson

    // ------------------------------------------------------------------ Croatian lands
    ["Croatian_Rebels"]          = [176, 30, 40],   // chequy gules-argent; Croatia flies the cream field
    ["Slavonian_Rebels"]         = [126, 96, 62],   // the kuna marten of the banate arms; brown to split from Croatia's red
    ["Dalmatian_Rebels"]         = [40, 90, 160],   // three crowned leopard heads on azure
    ["Istrian_Rebels"]           = [200, 160, 40],  // the Istrian goat Or
    ["Ragusan_Rebels"]           = [170, 36, 52],  // St Blaise crimson; Ragusa flies white
    ["Duchy_of_Split_Rebels"]    = [92, 116, 144],  // communal arms unrecorded; Dalmatian steel
    ["Duchy_of_Zachlumia_Rebels"] = [206, 200, 190], // pre-heraldic principality; pale sand

    // ------------------------------------------------------------------ Serbian lands
    ["Serbian_Rebels"]                    = [176, 24, 24],  // Nemanjic eagle argent on gules; Serbia flies yellow
    ["Principality_of_Zeta_Rebels"]       = [138, 22, 22],  // Crnojevic; deeper Nemanjic red
    ["Lordship_of_Prilep_Rebels"]         = [198, 60, 56],  // Mrnjavcevic domain; lighter red
    ["Principality_of_Velbazd_Rebels"]    = [178, 72, 42],  // Constantine Dragas; brick
    ["Kingdom_of_Lower_Syrmia_Rebels"]    = [156, 40, 44],  // Syrmia; wine red

    // ------------------------------------------------------------------ Bosnia
    ["Bosnian_Rebels"] = [196, 156, 44],  // Kotromanic lilies Or on azure; Bosnia flies the azure

    // ------------------------------------------------------------------ Bulgarian lands
    ["Bulgarian_Rebels"]            = [204, 130, 36],  // armorial golden lion on gules
    ["Tsardom_of_Bdin_Rebels"]      = [186, 116, 30],  // Vidin branch of the same lion
    ["Lordship_of_Lovets_Rebels"]   = [170, 100, 26],  // Lovech; gold-brown
    ["Despotate_of_Dobrudzha_Rebels"] = [150, 84, 24], // Dobrotitsa; bronze

    // ------------------------------------------------------------------ Byzantine / Greek
    ["Greek_Rebels"]                       = [140, 100, 200], // imperial purple, lifted off the faction's porphyry
    ["Principality_of_Theodoro_Rebels"]    = [150, 120, 210], // Gothia; Palaiologan violet, lighter
    ["Zealots_of_Thessalonica_Rebels"]     = [168, 52, 96],   // the radical commune; crimson-rose
    ["Despotate_of_Morea"]                 = [122, 46, 130],  // Palaiologan despotate; deep violet
    ["Despotate_of_Epirus_Rebels"]          = [80, 120, 190],  // Angelos eagle argent on azure; Epirus flies teal
    ["Despotate_of_Valona_Rebels"]          = [44, 40, 108],   // Arianiti sphere; indigo
    ["Archbishopric_of_Patras"]             = [178, 178, 186], // Latin church lands; silver
    ["Principality_of_Achaia"]              = [186, 110, 44],  // Latin Morea; Villehardouin tinctures unrecorded, Latin-empire gold-on-red blend
    ["Duchy_of_Naxos_Rebels"]               = [70, 130, 180],  // Crispi duchy; Aegean blue
    ["Triarchy_of_Negroponte_Rebels"]       = [100, 20, 44],   // Venetian Euboea; dark crimson
    ["Lordship_of_Chios_Rebels"]            = [186, 48, 56],   // the Maona; Genoese cross red
    ["Lordship_of_Lesbos_Rebels"]           = [210, 70, 70],  // Gattilusi; Genoese red, lighter than the faction's orange
    ["Kingdom_of_Cyprus_Rebels"]            = [40, 70, 150],  // Lusignan barry argent-azure; Cyprus flies lilac
    ["Cretan_Rebels"]                        = [96, 16, 32],    // Venetian Candia; deep crimson
    ["Pontic_Rebels"]                       = [216, 168, 48],  // Trapezuntine Komnenian gold; Trebizond flies deep violet

    // ------------------------------------------------------------------ Albania
    ["Albanian_Rebels"] = [32, 32, 38],  // Kastrioti eagle sable; Albania flies gules

    // ------------------------------------------------------------------ Hungarian crown
    ["Hungarian_Rebels"]          = [88, 96, 168],   // faction flies salmon; Arpad red-white crowded out by neighbours
    ["Slovak_Rebels"]             = [130, 140, 190], // Upper Hungary; pale blue
    ["Syrmian_Rebels"]            = [64, 72, 140],   // deeper crown blue
    ["Banat_Rebels"]              = [108, 120, 170],
    ["Saxon_Rebels"]              = [140, 140, 150], // Transylvanian Saxon grey
    ["Duchy_of_Fagaras_Rebels"]   = [96, 110, 160],
    ["Banate_of_Severin_Rebels"]  = [76, 100, 156],

    // ------------------------------------------------------------------ Romanian lands
    ["Transylvanian_Rebels"] = [100, 90, 110],   // voivodeship under the crown; slate
    ["Oltenian_Rebels"]      = [160, 120, 34],   // Lesser Wallachia; gold-brown
    ["Muntenian_Rebels"]     = [176, 140, 40],   // Wallachia: canting corvin arms, sable on or; faction flies blue
    ["Bessarabian_Rebels"]    = [130, 70, 20],    // between the two principalities; dark bronze
    ["Moldavian_Rebels"]      = [204, 176, 92],  // aurochs head sable on or; Moldova flies deep red

    // ------------------------------------------------------------------ Polish-Lithuanian-Ruthenian
    ["Polish_Rebels"]                             = [232, 232, 232], // eagle argent on gules; Poland flies the crimson field
    ["Duchy_of_Lithuania_Rebels"]                 = [200, 50, 90],   // Vytis rider argent on gules; rose-red to split from Poland
    ["Ruthenian_Rebels"]                          = [60, 80, 150],   // Rus' lands under Lithuania; Ruthenian blue
    ["Podolian_Rebels"]                           = [90, 140, 200],  // arms unrecorded; lighter Ruthenian blue
    ["Principality_of_Galicia-Volhynia_Rebels"]   = [80, 110, 190],  // Romanovich lion; deeper blue

    // ------------------------------------------------------------------ Bohemian crown
    ["Bohemian_Rebels"]              = [210, 90, 100],  // lion argent on gules; both neighbouring factions fly red fields, lightened
    ["Margravate_of_Moravia_Rebels"] = [50, 90, 170],   // chequy eagle argent-gules on azure
    ["Duchy_of_Silesia_Rebels"]      = [230, 190, 40],   // Piast eagle sable with crescent argent on a gold field - yellow

    // ------------------------------------------------------------------ German lands
    ["Austrian_Rebels"]                    = [190, 40, 40],    // Bindenschild; Austria flies black
    ["Swabian_Rebels"]                     = [214, 160, 30],   // Hohenstaufen: three lions sable on or
    ["Duchy_of_Bavaria_Rebels"]            = [225, 225, 230],  // lozengy argent-azure; Bavaria flies the blue
    ["Duchy_of_Wurttemberg_Rebels"]        = [45, 48, 52],     // antlers sable on or; Wurttemberg flies the gold
    ["Prince-Bishopric_of_Constance_Rebels"] = [190, 190, 200], // ecclesiastical silver
    ["Archbishopric_of_Salzburg_Rebels"]   = [170, 40, 80],    // prince-archbishopric crimson
    ["County_of_Tyrol_Rebels"]             = [170, 50, 50],    // eagle gules on argent; Tyrol flies near-black
    ["Bishopric_of_Chur_Rebels"]           = [150, 150, 160],  // ecclesiastical; grey
    ["Duchy_of_Carniola_Rebels"]           = [140, 170, 200],  // arms post-date the era; Alpine blue
    ["Duchy_of_Carinthia_Rebels"]          = [186, 70, 60],    // the Carinthian panther
    ["Duchy_of_Styria_Rebels"]             = [50, 120, 70],    // panther argent, horns gules, on vert
    ["County_of_Gorizia_Rebels"]            = [160, 120, 60],   // arms obscure; gold-brown
    ["County_of_Cilli_Rebels"]              = [120, 130, 150],  // arms obscure; steel
    ["County_of_Freiburg_Rebels"]           = [200, 70, 70],    // city cross gules; Freiburg flies near-black
    ["Burgraviate_of_Nuremberg_Rebels"]    = [200, 160, 40],   // imperial burggraviate gold
    ["Bishopric_of_Strassburg_Rebels"]     = [180, 40, 60],    // ecclesiastical crimson-rose
    ["Rhenish_Rebels"]                      = [150, 120, 170],  // league rather than a state; violet-grey
    ["Swiss_Rebels"]                        = [228, 228, 228],  // cross argent on gules; the faction flies the gules

    // ------------------------------------------------------------------ French west
    ["Burgundian_Rebels"] = [150, 30, 40],   // the Burgundian cross of St Andrew, gules; Burgundy flies pink
    ["Walloon_Rebels"]    = [210, 180, 60],  // the Walloon gold cockerel
    ["Champagne_Rebels"]  = [216, 180, 60],  // or, a bend gules
    ["Languedoc_Rebels"]  = [222, 190, 90],  // Occitan cross Or on gules; took the cross
    ["Provencal_Rebels"]  = [100, 80, 160],  // Anjou-Provence; violet like the Anjou faction, darkened
    ["Savoyard_Rebels"]   = [200, 200, 205], // cross argent; Savoy flies gules

    // ------------------------------------------------------------------ North Italy
    ["Venetian_Rebels"]               = [210, 160, 70],  // winged lion Or; Venice flies the crimson gonfalone
    ["Patriarchate_of_Aquileia_Rebels"] = [210, 190, 120], // church lands; pale gold
    ["Signoria_of_Treviso_Rebels"]    = [130, 160, 200], // Venetian-held; light blue
    ["Commune_of_Padua_Rebels"]       = [200, 160, 40],  // da Carrara cart Or
    ["Signoria_of_Vicenza_Rebels"]    = [120, 100, 160], // arms unrecorded; violet
    ["Commune_of_Verona_Rebels"]      = [140, 150, 190], // della Scala ladder; tinctures vary by roll
    ["Signoria_of_Brescia_Rebels"]    = [70, 130, 110],  // arms unrecorded; teal
    ["Lombard_Rebels"]                = [130, 130, 140], // the carroccio communes; steel
    ["Piedmontese_Rebels"]            = [200, 205, 215], // Savoy-held; cross argent
    ["Ligurian_Rebels"]                = [186, 40, 48],   // the Genoese cross sphere; Genoa flies white
    ["Republic_of_Genoa_Rebels"]       = [186, 40, 48],   // the red cross of St George; Genoa flies white
    ["Signoria_of_Piacenza_Rebels"]   = [190, 140, 70],  // Sforza-held 1449; gold-tan
    ["County_of_Como_Rebels"]         = [120, 170, 160], // communal arms unrecorded; teal
    ["County_of_Asti_Rebels"]         = [170, 50, 60],   // communal red
    ["Commune_of_Parma_Rebels"]       = [190, 90, 40],   // arms unrecorded; orange-tan
    ["Duchy_of_Modena_Rebels"]        = [130, 90, 160],  // Este; violet
    ["Duchy_of_Ferrara_Rebels"]       = [196, 80, 140],  // Este; Ferrara flies blue
    ["Signoria_of_Bologna_Rebels"]    = [200, 50, 80],   // communal cross gules on argent
    ["Republic_of_Lucca_Rebels"]      = [100, 130, 170], // arms unrecorded; mid blue
    ["Republic_of_Pisa_Rebels"]       = [220, 180, 60],  // the Pisan cross Or; communal gold
    ["Republic_of_Siena_Rebels"]      = [230, 230, 230], // the balzana's argent half; Siena flies the sable half
    ["Republic_of_Florence_Rebels"]   = [150, 20, 30],   // the Guelph giglio, gules on argent; Florence flies pink
    ["Duchy_of_Urbino_Rebels"]        = [100, 140, 120], // Montefeltro; green-slate
    ["March_of_Ancona_Rebels"]        = [90, 130, 170],  // communal blue
    ["Signoria_of_Perugia_Rebels"]    = [90, 90, 130],   // the griffin's argent; slate
    ["Duchy_of_Spoleto_Rebels"]       = [130, 110, 170], // arms unrecorded; violet
    ["Signoria_of_Rovigo_Rebels"]     = [140, 100, 120], // Venetian Polesine; mauve
    ["Lordship_of_Pontremoli_Rebels"] = [150, 160, 120], // mountain commune; olive
    ["March_of_Montferrat_Rebels"]    = [180, 60, 90],   // the marquesses were Palaiologoi; rose-crimson nod
    ["Duchy_of_Milan_Rebels"]         = [200, 60, 70],   // Ambrosian cross gules on argent; Milan flies steel blue
    ["Signoria_of_Mantova_Rebels"]    = [120, 110, 160], // Gonzaga; violet-grey
    ["Signoria_of_Forli_Rebels"]      = [150, 90, 130],  // Ordelaffi rose
    ["Signoria_of_Rimini_Rebels"]     = [140, 110, 70],  // Malatesta elephant; tan
    ["Signoria_of_Ascoli_Rebels"]     = [100, 140, 120], // arms unrecorded; green-slate
    ["Signoria_of_Ravenna_Rebels"]    = [160, 170, 130], // Venetian-held; olive
    ["Duchy_of_Camerino_Rebels"]      = [100, 100, 150], // da Varano; blue
    ["County_of_Terni_Rebels"]        = [120, 150, 160], // communal teal
    ["Signoria_of_Viterbo_Rebels"]    = [150, 130, 160], // papal city; mauve
    ["Signoria_of_Volterra_Rebels"]   = [90, 130, 130],  // Florentine-held; teal
    ["Romagnan_Rebels"]               = [190, 195, 205], // the crossed keys' argent
    ["Tuscan_Rebels"]                 = [190, 110, 70],  // Tuscan terracotta
    ["Duchy_of_Piombino_Rebels"]      = [255, 255, 255], // 2026-12-11 white field per Paul; was [176, 100, 60] Appiani terracotta

    // ------------------------------------------------------------------ South Italy and islands
    ["Roman_Rebels"]                      = [200, 150, 30],  // SPQR amber; the papal faction flies pale gold
    ["Neapolitan_Rebels"]                 = [190, 90, 50],   // Aragonese pales, or and gules
    ["Apulian_Rebels"]                    = [80, 120, 180],  // regional blue
    ["Calabrian_Rebels"]                  = [100, 140, 190],
    ["Sicilian_Rebels"]                   = [180, 140, 40],  // Hohenstaufen eagle sable on or; Trinacria flies orange
    ["Maltese_Rebels"]                    = [190, 40, 60],   // Norman red-white
    ["Corsican_Rebels"]                   = [40, 44, 50],    // the Moor's head, sable on argent
    ["Giudicato_of_Cagliari_Rebels"]      = [190, 170, 120], // Sardinian sand
    ["Principality_of_Salerno_Rebels"]    = [150, 90, 130],  // arms unrecorded; rose
    ["Principality_of_Taranto_Rebels"]    = [130, 90, 150],
    ["Principality_of_Naples_Rebels"]     = [170, 100, 80],  // arms unrecorded; tan-rose
    ["County_of_Fondi_Rebels"]           = [140, 150, 170],
    ["County_of_Aquila_Rebels"]          = [170, 90, 90],
    ["County_of_San_Severo_Rebels"]      = [120, 140, 100],
    ["Principality_of_Basilicata_Rebels"] = [100, 120, 140],
    ["Principality_of_Benevento_Rebels"]  = [130, 70, 70],   // papal enclave; dusty rose
    ["Duchy_of_Gaeta_Rebels"]             = [130, 110, 150],
    ["County_of_Pescara_Rebels"]          = [120, 140, 170],
    ["County_of_Molise_Rebels"]           = [110, 130, 150],
    ["Duchy_of_Bari_Rebels"]              = [140, 120, 170],
    ["County_of_Otranto_Rebels"]          = [90, 140, 160],
    ["County_of_Cosenza_Rebels"]         = [150, 140, 100],
    ["County_of_Crotone_Rebels"]         = [160, 130, 100],
    ["County_of_Palermo_Rebels"]         = [200, 170, 60],   // Sicilian gold
    ["County_of_Messina_Rebels"]         = [190, 160, 70],
    ["County_of_Catania_Rebels"]         = [180, 150, 80],
    ["County_of_Caltanissetta_Rebels"]   = [170, 140, 90],
    ["County_of_Reggio_Rebels"]          = [160, 130, 100],

    // ------------------------------------------------------------------ Turkish lands
    ["Osmanli_Rebels"]          = [180, 30, 30],   // Ottoman banner gules; the faction flies green
    ["Aydinid_Rebels"]         = [32, 148, 140],  // beylik turquoise; Aydin flies dark red
    ["Karamanid_Rebels"]       = [96, 24, 24],    // the Ottomans' chief rival; near-black red, Karaman flies navy
    ["Beylik_of_Karesi_Rebels"]   = [30, 140, 132],
    ["Beylik_of_Saruhan_Rebels"]  = [40, 150, 128],
    ["Beylik_of_Mentese_Rebels"]  = [50, 156, 120],
    ["Beylik_of_Teke_Rebels"]     = [60, 160, 112],
    ["Beylik_of_Ladik_Rebels"]    = [36, 144, 140],
    ["Beylik_of_Hamid_Rebels"]    = [46, 150, 130],
    ["Beylik_of_Sahib_Ata_Rebels"] = [56, 154, 122],
    ["Beylik_of_Eshref_Rebels"]   = [40, 142, 136],
    ["Beylik_of_Germiyan_Rebels"] = [70, 160, 100],
    ["Beylik_of_Ahi_Rebels"]      = [26, 138, 146],
    ["Beylik_of_Candar_Rebels"]   = [34, 146, 134],
    ["Azerbaijan_Rebels"]     = [36, 140, 150],  // Qara Qoyunlu is a faction in black; Turkic turquoise instead

    // ------------------------------------------------------------------ Steppe and Caucasus
    ["Tatar_Rebels"]          = [156, 124, 64],  // Golden Horde ochre; the horde faction flies gold
    ["Crimean_Rebels"]        = [170, 130, 70],   // Giray Crimea under the Horde
    ["Circassian_Rebels"]     = [110, 100, 70],  // Circassia flies pale green
    ["Georgian_Rebels"]       = [216, 216, 208], // St George argent; Georgia flies gules
    ["Armenian_Highland_Rebels"] = [142, 28, 52], // Armenian rubine

    // ------------------------------------------------------------------ Arab lands and North Africa
    ["Arab_Rebels"]      = [22, 122, 82],    // green of the Prophet's banner convention
    ["Iraqi_Rebels"]     = [40, 100, 70],    // deeper green
    ["Kurdish_Rebels"]   = [60, 100, 60],    // highland green-grey; both sheep confederations are factions
    ["Mushasha_Rebels"]  = [90, 120, 110],   // the Musha'sha' of Hoveyzeh; sea-green
    ["Syrian_Rebels"]    = [60, 130, 90],
    ["Levantine_Rebels"] = [44, 110, 76],
    ["Egyptian_Rebels"]  = [50, 110, 140],   // Mamluks fly yellow; Nile blue instead
    ["Sinai_Rebels"]     = [198, 170, 70],    // desert sand
    ["Saharan_Rebels"]   = [198, 150, 48],
    ["Ifriqiyan_Rebels"] = [180, 140, 60],   // Hafsid Ifriqiya; the faction flies off-white
    ["Djerban_Rebels"]   = [190, 160, 80],
    ["Berber_Rebels"]    = [170, 120, 60],   // Zanata tan
}

// ---------------------------------------------------------------------------

local function colourFor(name) {
    return (name in COLOURS) ? COLOURS[name] : null
}

// Handles read null, never dangle; treat a missing .valid as alive (id types carry it,
// anything else is fine to use).
local function alive(v) {
    if (v == null) return false
    try { return v.valid } catch (_e) { return true }
}

local function apply() {
    if (!("rebels" in getroottable())) {
        println("rebel banners: rebels table missing - engine build predates the rebel API")
        return
    }
    try {
        local total = ::rebels.count()
        local done = 0
        local missing = []
        for (local i = 0; i < total; i++) {
            local f = ::rebels.at(i)
            if (!alive(f)) continue
            local nm = ::rebels.name(f)
            local c = colourFor(nm)
            if (c == null) {
                missing.append(nm)
                continue
            }
            local style = ::rebels.styleOf(f)
            if (!alive(style)) continue
            if (::rebels.setBannerColour(style, c[0], c[1], c[2])) done++
        }
        println("rebel banners: " + done + " of " + total + " rebel factions coloured")
        if (missing.len() > 0) {
            local s = ""
            foreach (n in missing) s += n + " "
            println("rebel banners: left on slave colour: " + s)
        }
    }
    catch (err) {
        println("rebel banners: FAILED - " + err)
    }
}

// 2026-12-11 campaignMapLoaded is a lifecycle hook and passes NO arguments - a
// function(_e) signature reads as 2 required and the engine throws
// "wrong number of parameters (1 passed, 2 required)". GameReloaded below is a
// trigger event and DOES pass a payload, so it keeps its parameter.
::events.on("GameReloaded", function(_e) { apply() })
::events.on("campaignMapLoaded", function() { apply() })

// ---------------------------------------------------------------------------
// Banner symbols (2026-12-10) - per-rebel-faction standard icons.
//
// The engine (WP3.12) draws these: game.models.addBanner(name, path, l, t, r, b)
// registers a rectangle of a .tga. The path goes straight to texture_page_add
// (no setup_path_make), so it must be the canonical data/-prefixed form that the
// IO overlay resolves against the mod chain - "data/banners/..." like the
// descr_standards.txt entries after setup_path_make. The four coordinates are
// fractions 0-1. 2026-12-11: this was "banners/..." and every sheet failed to
// load with 'would not load'. rebels.setBannerSymbol(style, name)
// then names it on one faction. The standard display swaps the whole texture+rect
// at draw time, beating the culture's crossed-swords sheet (the rebels_factions
// quadrants of banners/symbols14-15.tga are 64x64, so icons are square RGBA with
// a transparent background; a full-frame icon uses 0,0,1,1).
//
// Same lifetime rules as the colours: the registry is transient, never saved,
// re-applied on campaignMapLoaded / GameReloaded. addBanner and setBannerSymbol
// are order-independent - the name is resolved when a standard is drawn, not when
// it is set. A faction without an entry here keeps its culture's rebel symbol;
// re-registering a name rewrites its slot, so repeated apply passes are safe.

// 2026-12-11: icons live as CELLS of spritesheets (1024x1024, 8x8 grid of 128px
// RGBA cells), packed by rebel-icons tools/rebel_symbol_sheets.py, which also
// rewrites the generated block between the >>> and <<< markers below on every
// run. A cell entry carries its own uv rect:
//   ["name"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.0, t = 0.0, r = 0.125, b = 0.125 }
// A plain string entry is still legal and means the full frame 0,0,1,1.

local SYMBOLS = {
    // >>> rebel symbol entries (generated by rebel_symbol_sheets.py - keep this marker line intact)
    ["Albanian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.0, t = 0.0, r = 0.125, b = 0.125 },
    ["Apulian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.125, t = 0.0, r = 0.25, b = 0.125 },
    ["Archbishopric_of_Patras"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.25, t = 0.0, r = 0.375, b = 0.125 },
    ["Archbishopric_of_Salzburg_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.375, t = 0.0, r = 0.5, b = 0.125 },
    ["Armenian_Highland_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.5, t = 0.0, r = 0.625, b = 0.125 },
    ["Austrian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.625, t = 0.0, r = 0.75, b = 0.125 },
    ["Aydinid_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.75, t = 0.0, r = 0.875, b = 0.125 },
    ["Azerbaijan_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.875, t = 0.0, r = 1.0, b = 0.125 },
    ["Banat_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.0, t = 0.125, r = 0.125, b = 0.25 },
    ["Berber_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.125, t = 0.125, r = 0.25, b = 0.25 },
    ["Bessarabian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.25, t = 0.125, r = 0.375, b = 0.25 },
    ["Beylik_of_Germiyan_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.375, t = 0.125, r = 0.5, b = 0.25 },
    ["Beylik_of_Karesi_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.5, t = 0.125, r = 0.625, b = 0.25 },
    ["Beylik_of_Ladik_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.625, t = 0.125, r = 0.75, b = 0.25 },
    ["Beylik_of_Sahib_Ata_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.75, t = 0.125, r = 0.875, b = 0.25 },
    ["Beylik_of_Teke_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.875, t = 0.125, r = 1.0, b = 0.25 },
    ["Bishopric_of_Chur_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.0, t = 0.25, r = 0.125, b = 0.375 },
    ["Bishopric_of_Strassburg_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.125, t = 0.25, r = 0.25, b = 0.375 },
    ["Bohemian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.25, t = 0.25, r = 0.375, b = 0.375 },
    ["Bosnian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.375, t = 0.25, r = 0.5, b = 0.375 },
    ["Burgraviate_of_Nuremberg_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.5, t = 0.25, r = 0.625, b = 0.375 },
    ["Burgundian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.625, t = 0.25, r = 0.75, b = 0.375 },
    ["Champagne_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.75, t = 0.25, r = 0.875, b = 0.375 },
    ["Circassian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.875, t = 0.25, r = 1.0, b = 0.375 },
    ["Commune_of_Parma_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.0, t = 0.375, r = 0.125, b = 0.5 },
    ["Commune_of_Verona_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.125, t = 0.375, r = 0.25, b = 0.5 },
    ["Corsican_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.25, t = 0.375, r = 0.375, b = 0.5 },
    ["County_of_Aquila_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.375, t = 0.375, r = 0.5, b = 0.5 },
    ["County_of_Asti_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.5, t = 0.375, r = 0.625, b = 0.5 },
    ["County_of_Caltanissetta_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.625, t = 0.375, r = 0.75, b = 0.5 },
    ["County_of_Catania_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.75, t = 0.375, r = 0.875, b = 0.5 },
    ["County_of_Cilli_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.875, t = 0.375, r = 1.0, b = 0.5 },
    ["County_of_Como_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.0, t = 0.5, r = 0.125, b = 0.625 },
    ["County_of_Crotone_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.125, t = 0.5, r = 0.25, b = 0.625 },
    ["County_of_Fondi_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.25, t = 0.5, r = 0.375, b = 0.625 },
    ["County_of_Gorizia_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.375, t = 0.5, r = 0.5, b = 0.625 },
    ["County_of_Messina_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.5, t = 0.5, r = 0.625, b = 0.625 },
    ["County_of_Molise_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.625, t = 0.5, r = 0.75, b = 0.625 },
    ["County_of_Otranto_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.75, t = 0.5, r = 0.875, b = 0.625 },
    ["County_of_Palermo_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.875, t = 0.5, r = 1.0, b = 0.625 },
    ["County_of_Reggio_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.0, t = 0.625, r = 0.125, b = 0.75 },
    ["County_of_Tyrol_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.125, t = 0.625, r = 0.25, b = 0.75 },
    ["Cretan_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.25, t = 0.625, r = 0.375, b = 0.75 },
    ["Dalmatian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.375, t = 0.625, r = 0.5, b = 0.75 },
    ["Despotate_of_Epirus_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.5, t = 0.625, r = 0.625, b = 0.75 },
    ["Despotate_of_Morea"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.625, t = 0.625, r = 0.75, b = 0.75 },
    ["Despotate_of_Valona_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.75, t = 0.625, r = 0.875, b = 0.75 },
    ["Duchy_of_Bari_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.875, t = 0.625, r = 1.0, b = 0.75 },
    ["Duchy_of_Bavaria_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.0, t = 0.75, r = 0.125, b = 0.875 },
    ["Duchy_of_Camerino_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.125, t = 0.75, r = 0.25, b = 0.875 },
    ["Duchy_of_Carinthia_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.25, t = 0.75, r = 0.375, b = 0.875 },
    ["Duchy_of_Carniola_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.375, t = 0.75, r = 0.5, b = 0.875 },
    ["Duchy_of_Lithuania_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.5, t = 0.75, r = 0.625, b = 0.875 },
    ["Duchy_of_Milan_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.625, t = 0.75, r = 0.75, b = 0.875 },
    ["Duchy_of_Modena_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.75, t = 0.75, r = 0.875, b = 0.875 },
    ["Duchy_of_Piombino_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.875, t = 0.75, r = 1.0, b = 0.875 },
    ["Duchy_of_Spoleto_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.0, t = 0.875, r = 0.125, b = 1.0 },
    ["Duchy_of_Styria_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.125, t = 0.875, r = 0.25, b = 1.0 },
    ["Duchy_of_Urbino_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.25, t = 0.875, r = 0.375, b = 1.0 },
    ["Duchy_of_Zachlumia_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.375, t = 0.875, r = 0.5, b = 1.0 },
    ["Georgian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.5, t = 0.875, r = 0.625, b = 1.0 },
    ["Giudicato_of_Cagliari_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.625, t = 0.875, r = 0.75, b = 1.0 },
    ["Greek_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.75, t = 0.875, r = 0.875, b = 1.0 },
    ["Hungarian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet1.tga", l = 0.875, t = 0.875, r = 1.0, b = 1.0 },
    ["Istrian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.0, t = 0.0, r = 0.125, b = 0.125 },
    ["Karamanid_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.125, t = 0.0, r = 0.25, b = 0.125 },
    ["Kingdom_of_Cyprus_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.25, t = 0.0, r = 0.375, b = 0.125 },
    ["Languedoc_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.375, t = 0.0, r = 0.5, b = 0.125 },
    ["Ligurian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.5, t = 0.0, r = 0.625, b = 0.125 },
    ["Lordship_of_Chios_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.625, t = 0.0, r = 0.75, b = 0.125 },
    ["Lordship_of_Lovets_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.75, t = 0.0, r = 0.875, b = 0.125 },
    ["Lordship_of_Prilep_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.875, t = 0.0, r = 1.0, b = 0.125 },
    ["Maltese_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.0, t = 0.125, r = 0.125, b = 0.25 },
    ["March_of_Ancona_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.125, t = 0.125, r = 0.25, b = 0.25 },
    ["March_of_Montferrat_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.25, t = 0.125, r = 0.375, b = 0.25 },
    ["Margravate_of_Moravia_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.375, t = 0.125, r = 0.5, b = 0.25 },
    ["Moldavian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.5, t = 0.125, r = 0.625, b = 0.25 },
    ["Oltenian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.625, t = 0.125, r = 0.75, b = 0.25 },
    ["Patriarchate_of_Aquileia_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.75, t = 0.125, r = 0.875, b = 0.25 },
    ["Piedmontese_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.875, t = 0.125, r = 1.0, b = 0.25 },
    ["pirates"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.0, t = 0.25, r = 0.125, b = 0.375 },
    ["Podolian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.125, t = 0.25, r = 0.25, b = 0.375 },
    ["Polish_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.25, t = 0.25, r = 0.375, b = 0.375 },
    ["Principality_of_Achaia"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.375, t = 0.25, r = 0.5, b = 0.375 },
    ["Principality_of_Benevento_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.5, t = 0.25, r = 0.625, b = 0.375 },
    ["Principality_of_Galicia-Volhynia_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.625, t = 0.25, r = 0.75, b = 0.375 },
    ["Principality_of_Naples_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.75, t = 0.25, r = 0.875, b = 0.375 },
    ["Principality_of_Salerno_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.875, t = 0.25, r = 1.0, b = 0.375 },
    ["Principality_of_Taranto_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.0, t = 0.375, r = 0.125, b = 0.5 },
    ["Principality_of_Theodoro_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.125, t = 0.375, r = 0.25, b = 0.5 },
    ["Principality_of_Zeta_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.25, t = 0.375, r = 0.375, b = 0.5 },
    ["Provencal_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.375, t = 0.375, r = 0.5, b = 0.5 },
    ["Ragusan_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.5, t = 0.375, r = 0.625, b = 0.5 },
    ["Republic_of_Florence_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.625, t = 0.375, r = 0.75, b = 0.5 },
    ["Republic_of_Genoa_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.75, t = 0.375, r = 0.875, b = 0.5 },
    ["Republic_of_Lucca_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.875, t = 0.375, r = 1.0, b = 0.5 },
    ["Republic_of_Pisa_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.0, t = 0.5, r = 0.125, b = 0.625 },
    ["Rhenish_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.125, t = 0.5, r = 0.25, b = 0.625 },
    ["Romagnan_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.25, t = 0.5, r = 0.375, b = 0.625 },
    ["Ruthenian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.375, t = 0.5, r = 0.5, b = 0.625 },
    ["Savoyard_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.5, t = 0.5, r = 0.625, b = 0.625 },
    ["Saxon_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.625, t = 0.5, r = 0.75, b = 0.625 },
    ["Serbian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.75, t = 0.5, r = 0.875, b = 0.625 },
    ["Sicilian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.875, t = 0.5, r = 1.0, b = 0.625 },
    ["Signoria_of_Ascoli_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.0, t = 0.625, r = 0.125, b = 0.75 },
    ["Signoria_of_Bologna_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.125, t = 0.625, r = 0.25, b = 0.75 },
    ["Signoria_of_Brescia_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.25, t = 0.625, r = 0.375, b = 0.75 },
    ["Signoria_of_Forli_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.375, t = 0.625, r = 0.5, b = 0.75 },
    ["Signoria_of_Perugia_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.5, t = 0.625, r = 0.625, b = 0.75 },
    ["Signoria_of_Piacenza_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.625, t = 0.625, r = 0.75, b = 0.75 },
    ["Signoria_of_Rimini_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.75, t = 0.625, r = 0.875, b = 0.75 },
    ["Signoria_of_Rovigo_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.875, t = 0.625, r = 1.0, b = 0.75 },
    ["Signoria_of_Treviso_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.0, t = 0.75, r = 0.125, b = 0.875 },
    ["Signoria_of_Vicenza_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.125, t = 0.75, r = 0.25, b = 0.875 },
    ["Signoria_of_Viterbo_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.25, t = 0.75, r = 0.375, b = 0.875 },
    ["Slavonian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.375, t = 0.75, r = 0.5, b = 0.875 },
    ["Slovak_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.5, t = 0.75, r = 0.625, b = 0.875 },
    ["Swabian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.625, t = 0.75, r = 0.75, b = 0.875 },
    ["Swiss_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.75, t = 0.75, r = 0.875, b = 0.875 },
    ["Tatar_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.875, t = 0.75, r = 1.0, b = 0.875 },
    ["Transylvanian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.0, t = 0.875, r = 0.125, b = 1.0 },
    ["Tsardom_of_Bdin_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.125, t = 0.875, r = 0.25, b = 1.0 },
    ["Tuscan_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.25, t = 0.875, r = 0.375, b = 1.0 },
    ["Venetian_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.375, t = 0.875, r = 0.5, b = 1.0 },
    ["Walloon_Rebels"] = { f = "data/banners/rebel_symbols/rebsym_sheet2.tga", l = 0.5, t = 0.875, r = 0.625, b = 1.0 },
    // <<< rebel symbol entries (generated by rebel_symbol_sheets.py - keep this marker line intact)
}

local function applySymbols() {
    if (!("rebels" in getroottable())) return
    if (!("game" in getroottable()) || !("models" in ::game)) {
        println("rebel symbols: game.models table missing - engine build predates WP3.12")
        return
    }
    if (SYMBOLS.len() == 0) return
    local set = 0
    local failed = []
    for (local i = 0; i < ::rebels.count(); i++) {
        local f = ::rebels.at(i)
        if (!alive(f)) continue
        local nm = ::rebels.name(f)
        if (!(nm in SYMBOLS)) continue
        local style = ::rebels.styleOf(f)
        if (!alive(style)) continue
        local reg = "rebsym_" + nm
        local e = SYMBOLS[nm]
        local path = e
        local l = 0.0, t = 0.0, r = 1.0, b = 1.0
        if (typeof(e) == "table") {
            // 2026-12-11 spritesheet cell: f = texture path, l/t/r/b = uv rect.
            path = e.f; l = e.l; t = e.t; r = e.r; b = e.b
        }
        if (!::game.models.addBanner(reg, path, l, t, r, b)) {
            failed.append(path)
            continue
        }
        if (::rebels.setBannerSymbol(style, reg)) set++
    }
    println("rebel symbols: " + set + " standard symbols set")
    if (failed.len() > 0) {
        local s = ""
        foreach (p in failed) s += p + " "
        println("rebel symbols: texture failed to load: " + s)
    }
}

::events.on("GameReloaded", function(_e) { applySymbols() })
::events.on("campaignMapLoaded", function() { applySymbols() }) // 2026-12-11 hook passes no args (was function(_e))

// Console handles.
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.rebelBanners <- {
    report = function() {
        if (!("rebels" in getroottable())) {
            println("rebel banners: rebels table missing - engine build predates the rebel API")
            return
        }
        try {
            local total = ::rebels.count()
            for (local i = 0; i < total; i++) {
                local f = ::rebels.at(i)
                if (!alive(f)) continue
                local nm = ::rebels.name(f)
                local style = ::rebels.styleOf(f)
                if (!alive(style)) continue
                local packed = ::rebels.bannerColour(style)
                local c = colourFor(nm)
                local want = (c == null) ? "default" : (c[0] + "," + c[1] + "," + c[2])
                local have = (packed < 0) ? "default"
                    : (((packed >> 16) & 0xFF) + "," + ((packed >> 8) & 0xFF) + "," + (packed & 0xFF))
                local sym = ""
                try { sym = ::rebels.bannerSymbol(style) } catch (_e) { sym = "?" }
                println("rebel banners: " + nm + " - want [" + want + "], live [" + have + "], symbol [" + sym + "]")
            }
        }
        catch (err) {
            println("rebel banners: report FAILED - " + err)
        }
    },
}

apply()
applySymbols()
println("rebel banners: ready (heraldic palette, " + COLOURS.len() + " named entries, "
    + SYMBOLS.len() + " symbols)")
