// Client rulers (government overhaul, spec R3.2; one-chain trim 6 Dec 2026).
//
// When a retained patrimony regime of the government chain (lord_retain / bey_retain / march_retain /
// prelate_retain) is completed, a local lord is spawned next to the settlement and sent into it:
// a non-family named character of the region's ethnicity, with the local noble cavalry as his
// bodyguard and the ClientRuler trait (EDCT: leash, growing tax cut). On the first turn (regimes
// seeded in descr_strat) and every spring the regimes are checked: if its client is dead (his script
// label is gone) while the retain regime still stands, his heir is spawned the same way. There are no
// eroded seat levels in the trimmed chain: a ruler is deposed only when the regime itself is destroyed
// or the settlement is upgraded into the state ladder, which removes the seat and his leash decays
// through the ClientRuler trait.
//
// Ethnicity comes from the region's core_* / aor_* hidden resource (ETHNIC below): the name faction
// (subFaction: portrait and model), the bodyguard unit and the Ethnic_* trait. Names are drawn from
// the owner's name list (the spawn API draws from the owning faction only).
//
// Lives at <mod>/script/modules/client_ruler.nut.

const AGE = 34
const FALLBACK_UNIT = "Lesser Knights"

const CHAIN = "government"     // urban regime merged into the government chain (6 Dec 2026)

// True spring per the campaign calendar (turn % 4 == 3); the engine's campaign().season is
// misreported (0 on 3 of every 4 rounds; see winter_season.nut).
local SPRING_TURN = 3
local SEATS = {         // government-chain regime levels that carry a client ruler (the retain regimes)
    lord_retain = 1, bey_retain = 1, march_retain = 1 // 2026-12-18 prelate_retain cut (Paul, Item 107)
}

// resource -> [name faction, bodyguard unit, ethnic trait ("" = none)]; first match wins, core before aor
local ETHNIC = [
    ["core_hungary", "hungary", "Baronial Banderium", "Ethnic_Magyar"],
    ["core_croatia", "croatia", "Croatian Banderium", "Ethnic_Croat"],
    ["core_frankopans", "frankopans", "Croatian Banderium", "Ethnic_Croat"],
    ["core_bosnia", "bosnia", "Bosnian Vlastella", "Ethnic_Bosnian"],
    ["core_serbia", "serbia", "Serbian Knights", "Ethnic_Serbian"],
    ["core_bulgaria", "serbia", "Pronijar Cavalry", "Ethnic_Bulgarian"],
    ["core_albania", "albania", "Albanian Nobles", "Ethnic_Albanian"],
    ["core_ragusa", "ragusa", "Ragusan Patricians", "Ethnic_Ragusan"],
    ["core_byzantine", "byzantium", "Dynatoi Nobles", "Ethnic_Rhomaios"],
    ["core_trebizond", "trebizond", "Archontopouloi", "Ethnic_Rhomaios"],
    ["core_epirus", "epirus", "Catalan Knights", "Ethnic_Greek"],
    ["core_athens", "acciaiuoli", "Catalan Knights", "Ethnic_Greek"],
    ["core_archipelago", "archipelago", "Frankish Knights", "Ethnic_Frank"],
    ["core_gattilusi", "gattilusi", "Signori Noble Cavalry", "Ethnic_Genoese"],
    ["core_rhodes", "rhodes", "Hospitaller Knights", "Ethnic_Frank"],
    ["core_cyprus", "cyprus", "Lusignan Men-at-Arms", "Ethnic_Frank"],
    ["core_frankish", "cyprus", "Caballarii", "Ethnic_Frank"],
    ["core_georgia", "georgia", "Aznauri Lancers", ""],
    ["core_romania", "wallachia", "Boieri", "Ethnic_Muntenian"],
    ["core_wallachia", "wallachia", "Boieri", "Ethnic_Muntenian"],
    ["core_moldova", "moldova", "Boieri", "Ethnic_Moldovan"],
    ["core_kiev", "kiev", "Russian Vityaz Cavalry", "Ethnic_Ruthenian"],
    ["core_poland", "poland", "Polish Knights", "Ethnic_Polish"],
    ["core_bohemia", "bohemia", "Ritters", "Ethnic_Bohemian"],
    ["core_austria", "austria", "Ritters", "Ethnic_Austrian"],
    ["core_cilli", "austria", "Ritters", "Ethnic_Styrian"],
    ["core_bavaria", "bavaria", "Ritters", "Ethnic_Bavarian"],
    ["core_landshut", "landshut", "Ritters", "Ethnic_Bavarian"],
    ["core_wurttemberg", "wurttemberg", "Ritters", "Ethnic_Swabian"],
    ["core_freiburg", "freiburg", "Ritters", "Ethnic_Swabian"],
    ["core_tyrol", "tyrol", "Ritters", "Ethnic_Tyrolean"],
    ["core_germany", "wurttemberg", "Ritters", "Ethnic_German"],
    ["core_swiss", "switzerland", "Lesser Knights", "Ethnic_Old_Kantons"],
    ["core_france", "france", "French Knights", "Ethnic_French"],
    ["core_burgundy", "burgundy", "French Knights", "Ethnic_Burgundian"],
    ["core_savoy", "savoy", "French Knights", "Ethnic_Provencal"],
    ["core_anjou", "anjou", "French Knights", "Ethnic_French"],
    ["core_venice", "venice", "Signori Noble Cavalry", "Ethnic_Mainland_Venetian"],
    ["core_milan", "milan", "Signori Noble Cavalry", "Ethnic_Milanese"],
    ["core_genoa", "genoa", "Signori Noble Cavalry", "Ethnic_Genoese"],
    ["core_florence", "florence", "Signori Noble Cavalry", "Ethnic_Florentine"],
    ["core_siena", "siena", "Signori Noble Cavalry", "Ethnic_Sienese"],
    ["core_ferrara", "ferrara", "Signori Noble Cavalry", "Ethnic_Romagnol"],
    ["core_papal", "papal_states", "Signori Noble Cavalry", "Ethnic_Roman"],
    ["core_trinacria", "trinacria", "Signori Noble Cavalry", "Ethnic_Sicilian"],
    ["core_turkish", "ottoman", "Sipahi Lancers", "Ethnic_Osman"],
    ["core_turkmen", "karaman", "Karamanlu Lancers", "Ethnic_Turkoman"],
    ["core_qara_qoyunlu", "qara_qoyunlu", "Baharlu Nobles", "Ethnic_Turkoman"],
    ["core_aq_qoyunlu", "aq_qoyunlu", "Noker Retainers", "Ethnic_Turkoman"],
    ["core_dulkadirs", "dulkadirs", "Noker Retainers", "Ethnic_Turkoman"],
    ["core_ramadanids", "ramadanids", "Noker Retainers", "Ethnic_Turkoman"],
    ["core_alaiye", "alaiye", "Noker Retainers", "Ethnic_Turkoman"],
    ["core_bitlis", "bitlis", "Clan Lancers", ""],
    ["core_tatar", "tatars", "Mirza Lancers", "Ethnic_Tatar"],
    ["core_horde", "horde", "Mirza Lancers", "Ethnic_Tatar"],
    ["core_circassia", "circassia", "Werq Nobles", ""],
    ["core_mamluks", "mamluks", "Faris Lancers", ""],
    ["core_hafsids", "hafsids", "Faris Lancers", ""],
    ["aor_anatolia", "ottoman", "Turkoman Lancers", "Ethnic_Turkoman"],
    ["aor_transylvania", "hungary", "Szekely Lancers", "Ethnic_Szekely"],
    ["aor_steppe", "poland", "Lithuanian Boyars", "Ethnic_Lithuanian"],
    ["aor_italy", "venice", "Signori Noble Cavalry", "Ethnic_Lombard"],
    ["aor_provence", "anjou", "Lesser Knights", "Ethnic_Provencal"],
    ["aor_caspian", "qara_qoyunlu", "Karamanlu Lancers", "Ethnic_Turkoman"],
    ["aor_bedouin", "al_fadl", "Bedouin Cavalry", ""],
    ["aor_sinai", "al_fadl", "Bedouin Cavalry", ""],          // AoR rev3: Sinai split from aor_bedouin
    ["aor_sahara", "awlad_sulaym", "Bedouin Cavalry", ""],    // AoR rev3: Cyrenaica, Tripolitania, oases (Banu Sulaym country)
    ["aor_berber", "hafsids", "Arab Cavalry", ""],
    ["aor_syria", "mamluks", "Faris Lancers", ""],
    ["aor_levant", "mamluks", "Faris Lancers", ""],
    ["aor_egypt", "mamluks", "Faris Lancers", ""],
    ["aor_mesopotamia", "qara_qoyunlu", "Karamanlu Lancers", ""],
]

local factionIds = null
local function factionId(name) {
    if (factionIds == null) {
        factionIds = {}
        for (local i = 0; i < ::game.factionCount(); i++) {
            local f = ::game.faction(i)
            if (f != null)
                factionIds[f.name] <- f.id
        }
    }
    return (name in factionIds) ? factionIds[name] : -1
}

local function seatOf(s) {
    for (local i = 0; i < s.buildingCount; i++) {
        local b = s.building(i)
        if (b != null && b.chainName == CHAIN && (b.levelName in SEATS))
            return b
    }
    return null
}

// Labels are client_<region>, then client_<region>_1, _2 ... for heirs. The engine keeps a dead
// character's record (and its label) forever, and a client who defected keeps his, so a spawn
// must take the first label nobody holds. Returns null when this faction already has a living client.
local function clientLabel(f, rid) {
    local camp = ::game.campaign()
    for (local n = 0; n < 50; n++) {
        local label = n == 0 ? "client_" + rid : "client_" + rid + "_" + n
        local rec = camp.findCharacterByLabel(label)
        if (rec == null)
            return label
        if (rec.isAlive && rec.faction != null && rec.faction.id == f.id)
            return null
    }
    return null
}

// findValidTileNear can answer a sea tile next to a port; walk the rings around the town for a
// passable land tile instead and confirm the engine's pick is land too.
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

local refused = {}      // regionId -> turn of the last failed spawn; no retry within the same turn

local function ethnicity(s) {
    local r = ::stratMap.region(s.regionId)
    if (r != null)
        foreach (e in ETHNIC)
            if (r.hasHiddenResource(e[0]))
                return e
    return null
}

local function spawnClient(f, s, why) {
    local turn = ::game.campaign().turnNumber
    if ((s.regionId in refused) && refused[s.regionId] == turn)
        return
    local label = clientLabel(f, s.regionId)
    if (label == null)
        return
    local e = ethnicity(s)
    local unit = ::units.indexOf(e != null ? e[2] : FALLBACK_UNIT)
    if (unit < 0)
        unit = ::units.indexOf(FALLBACK_UNIT)
    local sub = e != null ? factionId(e[1]) : -1
    local t = landTileNear(s)
    if (t == null) {
        refused[s.regionId] <- turn
        println("client ruler: no free land tile near " + s.name)
        return
    }
    local army = f.spawnArmy("", "", ::Enum.CharacterType.namedCharacter, label, "", t.x, t.y, AGE, false, sub, unit, 1, 0, 0, -1)
    if (army == null || army.leader == null) {
        refused[s.regionId] <- turn
        println("client ruler: spawn refused at " + s.name)
        return
    }
    local c = army.leader
    c.record.addTrait("ClientRuler", 1)
    if (e != null && e[3] != "") {
        try {
            c.record.addTrait(e[3], 1)
        }
        catch (_x) {}
    }
    try {
        c.moveTo(s.tileX, s.tileY)          // walks into the town and takes the governorship
    }
    catch (_x) {}
    println("client ruler: " + why + " at " + s.name + " (" + (e != null ? e[0] : "no ethnicity") + ")")
}

local function check(f, s, why) {
    local b = seatOf(s)
    if (b != null)
        spawnClient(f, s, why)
}

::events.on("BuildingCompleted", function(e) {
    try {
        local s = e.settlement
        if (s == null)
            return
        local f = e.faction != null ? e.faction : s.owner
        if (f == null || f.name == "slave")
            return
        check(f, s, "seat completed")
    }
    catch (err) {
        println("client ruler: FAILED (BuildingCompleted) - " + err)
    }
})

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        local c = ::game.campaign()
        if (f == null || f.name == "slave" || ((c.turnNumber % 4) != SPRING_TURN && c.turnNumber > 1))   // true spring (see SPRING_TURN), and the opening turns (seeded seats)
            return
        for (local i = 0; i < f.settlementCount; i++) {
            local s = f.settlement(i)
            if (s != null)
                check(f, s, "heir confirmed")
        }
    }
    catch (err) {
        println("client ruler: FAILED (FactionTurnStart) - " + err)
    }
})

if (!("EX" in getroottable()))
    ::EX <- {}
::EX.clientRuler <- { check = check }      // regime_choice.nut calls this after spawning a seat

println("client ruler: ready")
