// The Hungarian civil war of 1448-1458 (8 Dec 2026).
//
// The war is a contest over the sources of legitimacy in the kingdom of St Stephen:
// the person of the child king Ladislaus V (hostage in Vienna from the campaign's
// start until 1452), the regency mandate of Janos Hunyadi, the Holy Crown itself
// (held by Frederick of Habsburg until the HUNGARIAN_CROWN settlement), and the
// anti-Ottoman prestige decided on the field of Kosovo. This module ports the
// hungary-facing civil war content out of campaign_script.txt and adds the layer
// the old script never had: a persistent custody/phase state machine and dynamic
// leader titles.
//
// Ownership (do not duplicate):
//   - historical_heroes.nut owns the Rise-of-Heroes beats: the turn-2 third-party
//     BATTLE_OF_KOSOVO notice, MATYAS_HUNYADI_RISING,
//     the death of Ladislaus V (the turn-38 spawns, the turn-39 kills) and the
//     HUNGARIAN_ELECTION notice, and the turn-56 third-party crown transfer.
//   - campaign_script.txt keeps: the turn-0 off-map parking of Ladislaus Habsburg
//     and Laszlo Luxemburgi, the trait-driven coronation events (they set the
//     Hungarian_King_coronation counter this module reads), and the generic
//     faction-re-emergence monitors (Buda, Cilli, Bobovac) - not civil war content.
//   - this module owns: the local (hungary/ottoman) battle of Kosovo with the
//     HUNYADI_CAPTURED ransom, the king's custody beats and the phase machine,
//     the dynamic leader titles, the crown choice events, the hungary-facing
//     historic deaths, the baronial rebellion, the hussite rising in Upper
//     Hungary, the Black Army captains (moved in from historical_heroes.nut) and
//     Jiskra's capitainty folding into the crown (1462).
//
// Calendar: 4 turns per year, turn 0 = 1448. The local battle of Kosovo plays as
// the opening beat of a hungary or ottoman campaign (first local turn, as in the
// old script); third parties hear the news on turn 2 (historical_heroes.nut).
// Turn 16 = 1452, Frederick hands the king back. Turn 39 = the death of Ladislaus
// V (the kills live in historical_heroes.nut); this module reacts on turn 40 with
// the vacancy fork. Turn 48 = the austria-side crown settlement. Turn 56 = 1462,
// the capitainty of the Brethren folds into the crown, Spis alone staying out.
//
// House conventions: no blocking while-loops. A choice popup is raised at the beat
// and the answer counters are read at the next turn boundary; a pending ask older
// than Hcw patience turns resolves by its historical default. Done flags are
// event counters (hcw_done_<key>, saved with the campaign); the phase machine
// lives in persistent.hungarianCivilWar. Popups respect the mod-wide
// scripted_events_disabled kill switch.
//
// Deliberate deviations from the old script, logged in place:
//   - the historic-death, ransom and crown choices resolve one turn later (house
//     pattern; the old while-loops froze the turn instead);
//   - reposition_character is issued as console move_character (bridge-verified);
//   - campaign_wait pauses are dropped (no blocking waits in Squirrel);
//   - the ransomed Hunyadi gets the regent ancillary set back (the old
//     hungary-local branch never restored what captivity took; the ottoman-local
//     respawn did - the title layer below keeps the regency legible).
//
// TODO (design agreed, stubs at the bottom):
//   the Frankopan banate loyalty and the Kingdom of Croatia unlock; a Hungary
//   election drawing on elective_succession.

// ---- tuning ---------------------------------------------------------------------------------------

local PREFIX = "hcw_done_"            // done flags: hcw_done_<key>, saved with the campaign
local PENDING = "hcw_pending_"        // pending asks: hcw_pending_<key>
local ASKTURN = "hcw_askturn_"        // the turn an ask was raised at
local POPUPS_OFF = "scripted_events_disabled"
local PATIENCE = 3                    // turns an unanswered ask waits before its default fires
local STAGE = "hcw_kosovo_stage"     // 0 none, 1 popup raised, 2 armies engaged, 3 ransom pending

local REGENT_NAME = "Regent Janos Hunyadi"
local KING_NAME = "King Matyas Hunyadi"

// ---- state ----------------------------------------------------------------------------------------

local persistent = require("game.persistent")
local campaign = ::game.campaign()

local function log(line) {
    println("hungarian civil war: " + line)
}

// the custody/phase machine. Saved with the campaign.
//   phase:   regency -> kingdom (a crowned king stands) | interregnum (the throne stands empty)
//   king:    vienna (Ladislaus V a hostage) -> returned (1452) -> dead (1457)
//   hunyadi: field -> captive (Kosovo lost) -> ransomed | executed -> dead
//   authority: the legitimacy ledger, a stub - adjusted at the beats, shown in the report
local function cw() {
    if (!("hungarianCivilWar" in persistent)) persistent.hungarianCivilWar <- {}
    local st = persistent.hungarianCivilWar
    if (!("phase" in st)) st.phase <- "regency"
    if (!("king" in st)) st.king <- "vienna"
    if (!("hunyadi" in st)) st.hunyadi <- "field"
    if (!("authority" in st)) st.authority <- 0
    return st
}

// ---- machinery ------------------------------------------------------------------------------------

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

local function condHolds(cond) {
    return ::game.evaluateCondition(cond)
}

local function faction(c, name) {
    local f = null
    try { f = c.factionByName(name) } catch (_e) {}
    if (f == null || !f.valid) return null
    return f
}

local function localName() {
    local f = null
    try { f = ::game.localFaction() } catch (_e) {}
    if (f == null || !f.valid) return ""
    return f.name
}

local function cmd(c, command, args) {
    if (!::game.runScriptCommand(command, args))
        log("script command refused - " + command + " " + args)
}

local function con(command, args) {
    local ok = ::game.runConsoleCommand(command, args)
    if (ok == null || ok == false)
        log("console command refused - " + command + " " + args)
}

local CHAR_TYPE = {
    ["named character"] = ::Enum.CharacterType.namedCharacter,
    general = ::Enum.CharacterType.general,
}

local function spawnArmy(c, op) {
    local f = faction(c, op.faction)
    if (f == null) {
        log("army: faction " + op.faction + " not found, spawn skipped")
        return null
    }
    local t = ::Enum.CharacterType.general
    if (op.type in CHAR_TYPE) t = CHAR_TYPE[op.type]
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
                             op.x, op.y, op.age, op.family, -1,
                             unitIndex, exp, wep, arm, -1)
    if (army == null) {
        log("army: spawnArmy refused for " + op.name + " at " + op.x + "," + op.y)
        return null
    }
    local rec = army.leader.record
    foreach (tr in op.traits) {
        if (!rec.addTrait(tr[0], tr[1]))
            log("army: trait not applied - " + tr[0] + " on " + op.name)
    }
    for (local i = 1; i < op.units.len(); i++) {
        local u = op.units[i]
        if (army.createUnit(u[0], u[1], u[2], u[3], -1) == null)
            log("army: unit not created - " + u[0] + " on " + op.name)
    }
    return army
}

local function giveAnc(label, anc) {
    con("give_ancillary", label + " " + anc)
}

// a popup. Returns true when it was actually raised; when nobody could see it, or
// the mod-wide popup kill switch is on, the counter is still set and false comes back.
local function raise(c, ev, choice) {
    local ids = []
    if (ev.factions != null) {
        foreach (n in ev.factions) {
            local f = faction(c, n)
            if (f != null) ids.append(f.id)
        }
    }
    else {
        ids.append(::game.localFactionId())
    }
    if (ids.len() == 0) {
        c.setEventCounter(ev.name, 1)
        return false
    }
    if (counter(c, POPUPS_OFF) > 0) {
        c.setEventCounter(ev.name, 1)
        return false
    }
    c.raiseEvent(ev.name, ev.title, ev.body, choice, -1, -1, ids)
    return true
}

// ---- dynamic leader titles ------------------------------------------------------------------------
// Layer one: the displayName stamp (the engine may rebuild it, so it is reapplied
// at every turn start and on map load / reload). Layer two: the regent ancillary is
// kept on the man while the regency lasts. Layer three: the crown ancillary rides
// the HUNGARIAN_CROWN events above. The king's own two bodies (Ladislaus Habsburg,
// Laszlo Luxemburgi) are parked off-map by campaign_script.txt and live only for a
// turn around their deaths (historical_heroes.nut), so they are not stamped.

local function stampHungary(c) {
    local f = faction(c, "hungary")
    if (f == null) return
    local st = cw()

    if (st.phase == "regency") {
        foreach (lbl in ["Janos_Hunyadi1", "Janos_Hunyadi2"]) {
            local rec = null
            try { rec = f.findCharacterByLabel(lbl) } catch (_e) {}
            if (rec == null || !rec.valid || !rec.isAlive) continue
            if (rec.displayName != REGENT_NAME) {
                rec.displayName = REGENT_NAME
                log("titles: " + lbl + " stamped as " + REGENT_NAME)
            }
            try {
                if (!rec.hasAncillary("regent_of_hungary")) rec.acquireAncillary("regent_of_hungary", true)
            } catch (_e) {}
        }
    }

    local king = null
    try { king = f.findCharacterByLabel("Matyas_Hunyadi1") } catch (_e) {}
    if (king != null && king.valid && king.isAlive) {
        local crowned = st.phase == "kingdom"
        if (!crowned) {
            try { crowned = king.hasAncillary("crown_of_saint_stephen") } catch (_e) {}
        }
        if (crowned && king.displayName != KING_NAME) {
            king.displayName = KING_NAME
            log("titles: Matyas_Hunyadi1 stamped as " + KING_NAME)
        }
    }
}

// ---- kosovo data ----------------------------------------------------------------------------------

local HUNYADI_TRAITS = [
    ["Biography_Janos_Hunyadi", 1], ["LoyaltyStarter", 1], ["ReligionStarter", 1],
    ["Ethnic_Transilvanian_Vlach", 1], ["Royal_Founder", 1], ["MilitaryInclination", 1],
    ["NaturalMilitarySkill", 3], ["Military_Edu", 4], ["GoodCommander", 3],
    ["VictorVirtue", 1], ["GoodRiskyAttacker", 1], ["Hardened", 1], ["TacticalSkill", 2],
    ["InspiringSpeaker", 2], ["Brave", 3], ["Energetic", 2], ["CrusaderHistory", 2],
    ["StrategyChivalry", 1], ["Loyal", 3], ["Just", 2], ["GoodAdministrator", 2],
    ["HatesOttoman", 2], ["AdoredByPope", 1], ["House_Hungary_1_Hunyadi_t", 1],
    ["EthnoDetermined", 1],
]

local HUNYADI_ANCS = ["House_Hungary_1_Hunyadi", "regent_of_hungary", "marshall_hungary", "marcin_krol", "trusty_steed"]

// the respawn after the battle in an ottoman-local campaign (the old Janos_Hunyadi2)
local HUNYADI_RESPAWN = {
    faction = "hungary", name = "Janos Hunyadi", type = "named character", age = 42,
    x = 253, y = 292, label = "Janos_Hunyadi2", portrait = "Janos_Hunyadi", family = false,
    traits = HUNYADI_TRAITS, units = [["Late Royal Banderium", 4, 0, 0]],
}

// the respawn from the Serbian captivity (the old accept/decline spawn, label reused)
local HUNYADI_RANSOM = {
    faction = "hungary", name = "Janos Hunyadi", type = "named character", age = 42,
    x = 233, y = 392, label = "Janos_Hunyadi1", portrait = null, family = false,
    traits = [], units = [["Late Royal Banderium", 4, 0, 0]],
}

local MURAD_RESPAWN = {
    faction = "ottoman", name = "Murad Osmanoglu", type = "named character", age = 42,
    x = 257, y = 289, label = "Murad_II2", portrait = null, family = false,
    traits = [], units = [["Silahdar Corps", 3, 0, 0]],
}

// ---- the Jiskra capitainty: the absorption (1462, new content) ------------------------------------
// The Brethren hold the upper lands from the start (Kassa, Cremnicia, Lucenec and
// Spis in descr_strat; the hussite rising above arms their captains). At the treaty
// of 1462 Jan Jiskra laid the capitainty down: the whole of the Bratrici-held land
// surrenders to the crown - the pledged land of Spis alone stays out, held of Poland -
// and the captains take service under the Black Army. Solymos and Lippa, the pension
// castles of the first design, are not on this map; the settlement is paid in money
// alone: 25000 florins from the Hungarian purse to the Brethren. In a hungary
// campaign the pardon is the player's choice; every other campaign takes the
// historical default silently.

local JISKRA_TURN = 56                           // 1462, four turns per year from 1448
local JISKRA_PRICE = 25000                       // the settlement paid to the Brethren
local SPIS_NAMES = ["Spis", "Spisz", "Szepes"]   // internal descr_strat names, exact match
local CAPTAIN_LABELS = ["Jan_Jiskra1", "Jan_Talafus1", "Jan_Svehla1"]
local FRONTIER_TILES = {                         // known-good southern tiles, toward Bosnia
    Jan_Jiskra1 = "215, 383",
    Jan_Talafus1 = "210, 400",
    Jan_Svehla1 = "234, 395",
}

local function spisRegionIds(c) {
    local ids = {}
    foreach (n in SPIS_NAMES) {
        local s = null
        try { s = c.settlementByName(n) } catch (_e) {}
        if (s == null || !s.valid) continue
        if (!(s.regionId in ids))
            ids[s.regionId] <- true
    }
    return ids
}

// is there still a capitainty to absorb? Any Brethren-held town beyond the Spis
// exemption, or any of the three captains still standing, makes the beat worth its
// price; a realm that wiped the Brethren out by force needs no pardon.
local function jiskraWorthAsking(c) {
    local spis = spisRegionIds(c)
    local b = faction(c, "bratrici")
    if (b != null) {
        for (local i = 0; i < b.settlementCount; i++) {
            local s = b.settlement(i)
            if (s == null || !s.valid) continue
            if (!(s.regionId in spis)) return true
        }
    }
    foreach (lbl in CAPTAIN_LABELS) {
        local rec = null
        try { rec = c.findCharacterByLabel(lbl) } catch (_e) {}
        if (rec != null && rec.valid && rec.isAlive) return true
    }
    return false
}

// the surrender itself, shared by the hungary-local pardon and the historical default
local function jiskraSurrender(c) {
    local h = faction(c, "hungary")
    if (h == null || h.status != 0) {
        log("jiskra: no crown standing to receive the surrender")
        return
    }
    cmd(c, "add_money", "hungary -" + JISKRA_PRICE)
    cmd(c, "add_money", "bratrici " + JISKRA_PRICE)

    // the whole of the capitainty's land surrenders, Spis alone excepted
    local spis = spisRegionIds(c)
    local b = faction(c, "bratrici")
    if (b != null) {
        local toMove = []
        for (local i = 0; i < b.settlementCount; i++) {
            local s = b.settlement(i)
            if (s == null || !s.valid) continue
            if (s.regionId in spis) continue
            toMove.append(s)
        }
        foreach (s in toMove) {
            if (s.changeOwner(h, false))
                log("jiskra: " + s.name + " surrendered to the crown")
            else
                log("jiskra: " + s.name + " refused the handover")
        }
        if (toMove.len() == 0)
            log("jiskra: the Brethren hold nothing beyond Spis to surrender")
    }

    // the captains take service under the Black Army and march for the frontier
    foreach (lbl in CAPTAIN_LABELS) {
        local rec = null
        try { rec = c.findCharacterByLabel(lbl) } catch (_e) {}
        if (rec == null || !rec.valid || !rec.isAlive) continue
        local moved = true
        try { rec.faction = h } catch (_e) { moved = false }
        local nf = null
        try { nf = rec.faction } catch (_e) {}
        if (!moved || nf == null || nf.id != h.id) {
            log("jiskra: " + lbl + " could not be taken into hungarian service")
            continue
        }
        local spot = FRONTIER_TILES[lbl]
        if (spot != null)
            con("move_character", lbl + " " + spot)
        log("jiskra: " + lbl + " takes service under the Black Army")
    }
}

// ---- the asks (choice popups) ---------------------------------------------------------------------
// raised at the beat, answered at the next turn boundary. def is the historical
// default that fires on a timeout or when popups are suppressed.

local ASKS = [
    { key = "hunyadi_captive", name = "HUNYADI_CAPTURED", def = true },
    { key = "death_hunyadi", name = "HISTORIC_DEATH_HUNYADI", def = false },
    { key = "death_laszlo", name = "HISTORIC_DEATH_LADISLAUS", def = false },
    { key = "death_matthias", name = "HISTORIC_DEATH_MATTHIAS", def = false },
    { key = "crown", name = "HUNGARIAN_CROWN", def = false },
    { key = "crown2", name = "HUNGARIAN_CROWN2", def = false },
    { key = "jiskra_pardon", name = "JISKRA_PARDON", def = true },
]

local function askOf(key) {
    foreach (a in ASKS)
        if (a.key == key) return a
    return null
}

local function applyAsk(c, key, accepted) {
    local st = cw()
    switch (key) {
        case "hunyadi_captive":
            if (accepted) {
                cmd(c, "add_money", "hungary -8000")
                cmd(c, "add_money", "serbia 8000")
                spawnArmy(c, HUNYADI_RANSOM)
                foreach (anc in HUNYADI_ANCS) giveAnc("Janos_Hunyadi1", anc)
                cmd(c, "move_strat_camera", "187, 220")
                cmd(c, "zoom_strat_camera", "0")
                st.hunyadi = "ransomed"
                st.authority = st.authority + 2
                log("kosovo: Hunyadi ransomed (8000 florins to Serbia)")
            }
            else {
                spawnArmy(c, HUNYADI_RANSOM)
                cmd(c, "kill_character", "DET_EXECUTED Janos_Hunyadi1")
                st.hunyadi = "executed"
                st.authority = st.authority - 10
                log("kosovo: ransom refused, Hunyadi executed")
            }
            c.setEventCounter(STAGE, 0)
            break
        case "death_hunyadi":
            if (accepted) {
                cmd(c, "kill_character", "DET_NATURAL Janos_Hunyadi1")
                st.hunyadi = "dead"
                log("historic death: Janos Hunyadi accepted")
            }
            break
        case "death_laszlo":
            if (accepted) {
                cmd(c, "kill_character", "DET_EXECUTED Laszlo_Hunyadi1")
                log("historic death: Laszlo Hunyadi accepted")
            }
            break
        case "death_matthias":
            if (accepted) {
                cmd(c, "kill_character", "DET_NATURAL Matyas_Hunyadi1")
                st.phase = "interregnum"
                log("historic death: Matthias accepted, the throne stands empty")
            }
            break
        case "crown":
            cmd(c, "add_money", "hungary -8000")
            cmd(c, "add_money", "austria 8000")
            if (condHolds("I_CharacterExists Matyas_Hunyadi1")) {
                con("remove_ancillary", "Friedrich_Habsburg1 crown_of_saint_stephen")
                giveAnc("Matyas_Hunyadi1", "crown_of_saint_stephen")
                st.phase = "kingdom"
                st.authority = st.authority + 5
                log("crown: Hungary buys the Holy Crown back (8000 florins)")
            }
            else {
                log("crown: paid, but Matthias is gone - the crown stays with Friedrich")
            }
            break
        case "crown2":
            cmd(c, "add_money", "austria 5000")
            if (condHolds("I_CharacterExists Matyas_Hunyadi1")) {
                con("remove_ancillary", "Friedrich_Habsburg1 crown_of_saint_stephen")
                giveAnc("Matyas_Hunyadi1", "crown_of_saint_stephen")
                st.phase = "kingdom"
                st.authority = st.authority + 5
                log("crown: Austria sells the Holy Crown (5000 florins)")
            }
            else {
                log("crown: sold, but Matthias is gone - the crown stays with Friedrich")
            }
            break
        case "jiskra_pardon":
            if (accepted) {
                jiskraSurrender(c)
                st.authority = st.authority + 3
                log("jiskra: the capitainty surrenders, the Brethren take the king's pay")
            }
            else {
                log("jiskra: the pardon refused, the war in the upper lands goes on")
            }
            break
    }
}

local function ask(c, key, title, body, factions, turn) {
    local a = askOf(key)
    if (a == null) { log("ask: unknown key " + key); return }
    c.setEventCounter(PENDING + key, 1)
    c.setEventCounter(ASKTURN + key, turn)
    local shown = raise(c, { name = a.name, title = title, body = body, factions = factions }, true)
    if (!shown) {
        // popups off or nobody to ask: the historical default fires at once
        log("ask " + key + ": popup suppressed, defaulting (" + (a.def ? "accepted" : "declined") + ")")
        applyAsk(c, key, a.def)
        c.setEventCounter(PENDING + key, 0)
    }
}

local function resolvePending(c, turn) {
    foreach (a in ASKS) {
        if (counter(c, PENDING + a.key) == 0) continue
        local acc = counter(c, a.name + "_accepted")
        local dec = counter(c, a.name + "_declined")
        if (acc == 0 && dec == 0 && turn - counter(c, ASKTURN + a.key) < PATIENCE) continue
        local accepted
        if (acc > 0) accepted = true
        else if (dec > 0) accepted = false
        else accepted = a.def        // timed out
        if (acc == 0 && dec == 0)
            log("ask " + a.key + ": no answer in " + PATIENCE + " turns, defaulting")
        applyAsk(c, a.key, accepted)
        c.setEventCounter(PENDING + a.key, 0)
        stampHungary(c)
    }
}

// ---- the Jiskra absorption beat (1462) -------------------------------------------------------------

// the beat: turn 56 (1462) or the first turn at or after it, once. The hungary player
// gets the pardon as a choice popup; every other campaign applies the historical
// default at once, silently. A campaign that wiped the Brethren out by force skips
// the beat for good - there is nobody left to pardon.
local function jiskraAbsorption(c, turn) {
    if (turn < JISKRA_TURN) return
    if (counter(c, PREFIX + "jiskra") > 0) return
    local h = faction(c, "hungary")
    if (h == null || h.status != 0) return            // no crown standing; retried next turn
    if (!jiskraWorthAsking(c)) {
        c.setEventCounter(PREFIX + "jiskra", 1)
        log("jiskra: nothing left of the capitainty, the pardon is moot")
        return
    }
    c.setEventCounter(PREFIX + "jiskra", 1)
    if (localName() == "hungary") {
        ask(c, "jiskra_pardon", "The Pardon of Jan Jiskra",
            "Fourteen years of war in the upper lands end at the table: Jan Jiskra is ready to lay the capitainty down for a royal pardon. Pay the Brethren " + JISKRA_PRICE + " florins and every town and castle they hold passes to the crown, the pledged land of Spis alone excepted. The three captains take service under the Black Army.",
            ["hungary"], turn)
    }
    else {
        log("jiskra: the capitainty folds into the crown (historical default, turn " + turn + ")")
        jiskraSurrender(c)
        local st = cw()
        st.authority = st.authority + 3
    }
}

// ---- the battle of Kosovo (hungary/ottoman local) --------------------------------------------------
// Ported from the BATTLE OF KOSOVO monitors of campaign_script.txt. The popup and
// the engage are the old MessageClosed dance; the outcomes are the old PostBattle
// branches. Third parties get the turn-2 notice from historical_heroes.nut.

local function kosovoStart(c, f, turn) {
    if (f.id != ::game.localFactionId()) return
    local ln = localName()
    if (ln != "ottoman" && ln != "hungary") return
    if (counter(c, PREFIX + "kosovo") > 0) return
    if (counter(c, STAGE) > 0) return

    con("move_character", "Murad_II1 257, 289")
    con("move_character", "Janos_Hunyadi1 253, 292")

    local cam = ln == "ottoman" ? "252, 301" : "251, 304"
    local shown = raise(c, {
        name = "BATTLE_OF_KOSOVO",
        title = "Battle of Kosovo",
        body = "On the field of Kosovo the crusading host under Janos Hunyadi and Djuradj Brankovic meets the army of Murad II. The fate of Hungary is decided here.",
        factions = [ln],
    }, false)
    c.setEventCounter("BATTLE_OF_KOSOVO", 1)
    c.setEventCounter(PREFIX + "kosovo", 1)
    cmd(c, "hide_ui", "")
    cmd(c, "disable_movie_view", "")
    cmd(c, "move_strat_camera", cam)
    cmd(c, "zoom_strat_camera", "0")

    if (shown) {
        c.setEventCounter(STAGE, 1)
        c.setEventCounter("hcw_kosovo_askturn", turn)
    }
    else {
        // popups suppressed: no message to close, engage at once
        cmd(c, "engage_armies", ln == "ottoman" ? "Janos_Hunyadi1, Murad_II1" : "Murad_II1, Janos_Hunyadi1")
        c.setEventCounter(STAGE, 2)
    }
    log("kosovo: opening beat staged for the " + ln + " campaign (turn " + turn + ")")
}

local function kosovoWatchdog(c, turn) {
    // the popup was raised but the battle never engaged (message lost)
    if (counter(c, STAGE) == 1 && turn - counter(c, "hcw_kosovo_askturn") > PATIENCE) {
        log("kosovo: no message closed in time, the beat is abandoned")
        c.setEventCounter(STAGE, 0)
    }
}

local function kosovoOutcome(c) {
    local ln = localName()
    cmd(c, "show_ui", "")

    if (ln == "ottoman") {
        // the old ottoman-local PostBattle: Hunyadi falls and returns as Janos_Hunyadi2
        if (condHolds("I_CharacterExists Janos_Hunyadi1")) {
            con("move_character", "Janos_Hunyadi1 253, 292")
            cmd(c, "kill_character", "DET_NATURAL Janos_Hunyadi1")
            spawnArmy(c, HUNYADI_RESPAWN)
            foreach (anc in HUNYADI_ANCS) giveAnc("Janos_Hunyadi2", anc)
        }
        log("kosovo: resolved in the ottoman campaign, Hunyadi remade as Janos_Hunyadi2")
        c.setEventCounter(STAGE, 0)
        return
    }

    if (ln == "hungary") {
        // the old hungary-local PostBattle: Murad leaves the field as Murad_II2
        if (condHolds("I_CharacterExists Murad_II1")) {
            con("move_character", "Murad_II1 257, 289")
            cmd(c, "send_character_off_map", "Murad_II1")
            spawnArmy(c, MURAD_RESPAWN)
        }
        if (condHolds("I_WonBattle ottoman") && condHolds("I_CharacterExists Janos_Hunyadi1")) {
            // the disaster: captivity in Serbia, the ransom question
            cmd(c, "send_character_off_map", "Janos_Hunyadi1")
            local st = cw()
            st.hunyadi = "captive"
            st.authority = st.authority - 5
            c.setEventCounter(STAGE, 3)
            ask(c, "hunyadi_captive", "Hunyadi Captured",
                "After the disaster on the field of Kosovo, Janos Hunyadi has fallen into the hands of Djuradj Brankovic. The despot of Serbia offers to release the regent for a ransom of 8000 florins.",
                ["hungary"], c.turnNumber)
        }
        else {
            log("kosovo: resolved in the hungarian campaign (Hunyadi holds the field)")
            c.setEventCounter(STAGE, 0)
        }
    }
}

// ---- the king's custody and the phase machine ------------------------------------------------------

local function custodyBeats(c, turn) {
    local st = cw()

    // 1452 (turn 16): Frederick hands the king over; the crown stays in Vienna
    if (turn >= 16 && st.king == "vienna") {
        st.king = "returned"
        st.authority = st.authority + 2
        raise(c, {
            name = "THE_KING_RETURNS",
            title = "The King Returns",
            body = "Frederick of Habsburg has yielded to the estates: the young king Ladislaus V is handed over and comes to Buda, still under the regent's protection. The Holy Crown itself stays in Vienna.",
            factions = ["hungary", "austria"],
        }, false)
        log("custody: Ladislaus V handed over by Frederick (turn " + turn + ")")
    }

    // 1457/58 (turn 40, one turn after the historical_heroes kills): the vacancy fork
    if (turn >= 40 && st.king != "dead") {
        st.king = "dead"
        if (condHolds("I_CharacterExists Matyas_Hunyadi1")) {
            st.phase = "kingdom"
            raise(c, {
                name = "THE_EMPTY_THRONE",
                title = "The Empty Throne",
                body = "Ladislaus V is dead without an heir. The diet of Hungary has elected Matthias Corvinus, the son of the regent, to be king.",
                factions = ["hungary"],
            }, false)
            log("custody: the king is dead, Matthias stands elected")
        }
        else {
            st.phase = "interregnum"
            raise(c, {
                name = "THE_EMPTY_THRONE",
                title = "The Empty Throne",
                body = "Ladislaus V is dead without an heir, and no Hunyadi stands to be elected. The barons quarrel over the empty throne.",
                factions = ["hungary"],
            }, false)
            log("custody: the king is dead and nobody stands elected")
        }
    }
}

// ---- the crown question (ported) ------------------------------------------------------------------

local function crownOffers(c, turn) {
    local ln = localName()

    // the hungary-side HUNGARIAN_CROWN: offered once the coronation counter is set
    // and both men stand (the old hungary FactionTurnEnd monitor, moved to the turn
    // start; gate at turn 200 as before)
    if (ln == "hungary" && counter(c, PREFIX + "crown") == 0 && counter(c, PENDING + "crown") == 0
        && turn <= 200
        && condHolds("I_EventCounter Hungarian_King_coronation > 0")
        && condHolds("I_CharacterExists Matyas_Hunyadi1")
        && condHolds("I_CharacterExists Friedrich_Habsburg1")) {
        c.setEventCounter(PREFIX + "crown", 1)
        ask(c, "crown", "The Holy Crown",
            "Frederick of Habsburg is prepared to give up the Holy Crown of Saint Stephen, for a price. Pay 8000 florins and crown Matthias with the realm's own crown?",
            ["hungary"], turn)
    }

    // the austria-side HUNGARIAN_CROWN2: the 1460 settlement, offered once (turn 48)
    if (ln == "austria" && turn == 48
        && counter(c, PREFIX + "crown2") == 0 && counter(c, PENDING + "crown2") == 0
        && condHolds("I_NumberOfSettlements hungary > 0")
        && condHolds("I_CharacterExists Friedrich_Habsburg1")) {
        c.setEventCounter(PREFIX + "crown2", 1)
        ask(c, "crown2", "The Hungarian Question",
            "Frederick of Habsburg stands pressed on every side. Selling the Holy Crown to Matthias Corvinus would bring 5000 florins and peace on the Hungarian border.",
            ["austria"], turn)
    }
}

// ---- the historic deaths (ported) -----------------------------------------------------------------

local function historicDeaths(c, turn) {
    local ln = localName()
    if (ln != "hungary") return

    if (turn == 35 && counter(c, PREFIX + "death_hunyadi") == 0
        && condHolds("I_CharacterExists Janos_Hunyadi1")) {
        c.setEventCounter(PREFIX + "death_hunyadi", 1)
        ask(c, "death_hunyadi", "Historic Death: Janos Hunyadi",
            "The regent is worn out by the wars against the Turk. Let Janos Hunyadi die in his bed, as history records?",
            ["hungary"], turn)
    }
    if (turn == 37 && counter(c, PREFIX + "death_laszlo") == 0
        && condHolds("I_CharacterExists Laszlo_Hunyadi1")) {
        c.setEventCounter(PREFIX + "death_laszlo", 1)
        ask(c, "death_laszlo", "Historic Death: Laszlo Hunyadi",
            "Laszlo Hunyadi stands accused of the murder of Ulrik Cillei, and the young king demands his head. Let the execution proceed, as history records?",
            ["hungary"], turn)
    }
    if (turn == 169 && counter(c, PREFIX + "death_matthias") == 0
        && condHolds("I_CharacterExists Matyas_Hunyadi1")) {
        c.setEventCounter(PREFIX + "death_matthias", 1)
        ask(c, "death_matthias", "Historic Death: Matthias Corvinus",
            "King Matthias has reached the end of his road. Let the Raven King die, as history records?",
            ["hungary"], turn)
    }
}

// ---- the baronial rebellion (ported) --------------------------------------------------------------

local BARONIAL_ARMIES = [
    {
        name = "Istvan", age = 40, x = 222, y = 389,
        traits = [["LoyaltyStarter", 1], ["Ethnic_Magyar", 1], ["ReligionStarter", 1], ["Western_Edu", 2],
                  ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["Bloodthirsty", 1], ["Gregarious", 2],
                  ["Energetic", 2], ["InspiringSpeaker", 2], ["EthnoDetermined", 1]],
        units = [["Late Royal Banderium", 2, 1, 1], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0],
                 ["Baronial Banderium", 2, 1, 0], ["Hungarian Hussars", 2, 0, 0], ["Hungarian Hussars", 2, 0, 0],
                 ["Hungarian Hussars", 2, 0, 0], ["Armati Halberdiers", 2, 0, 0], ["Armati Halberdiers", 2, 0, 0],
                 ["Clipeati Pavisers", 2, 0, 0], ["Clipeati Pavisers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0],
                 ["Saxon Halberdiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0],
                 ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0],
                 ["Hungarian Pavise Crossbowmen", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0]],
    },
    {
        name = "Pal", age = 35, x = 234, y = 395,
        traits = [["LoyaltyStarter", 1], ["Ethnic_Magyar", 1], ["ReligionStarter", 1], ["Western_Edu", 2],
                  ["NaturalMilitarySkill", 1], ["GoodCommander", 2], ["Bloodthirsty", 1], ["Gregarious", 2],
                  ["Energetic", 2], ["InspiringSpeaker", 1], ["EthnoDetermined", 1]],
        units = [["Late Royal Banderium", 2, 1, 1], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0],
                 ["Baronial Banderium", 2, 1, 0], ["Hungarian Hussars", 2, 0, 0], ["Hungarian Hussars", 2, 0, 0],
                 ["Clipeati Pavisers", 2, 0, 0], ["Clipeati Pavisers", 2, 0, 0], ["Castle Spearmen", 2, 0, 0],
                 ["Castle Spearmen", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0],
                 ["Saxon Halberdiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0],
                 ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0],
                 ["Hungarian Pavise Crossbowmen", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0]],
    },
    {
        name = "Imre", age = 42, x = 210, y = 400,
        traits = [["LoyaltyStarter", 1], ["Ethnic_Magyar", 1], ["ReligionStarter", 1], ["Western_Edu", 2],
                  ["NaturalMilitarySkill", 2], ["GoodCommander", 2], ["BattleChivalry", 2], ["Brave", 1],
                  ["Loyal", 2], ["Drink", 1], ["InspiringSpeaker", 1], ["EthnoDetermined", 1]],
        units = [["Late Royal Banderium", 2, 1, 1], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0],
                 ["Baronial Banderium", 2, 1, 0], ["Hungarian Hussars", 2, 0, 0], ["Hungarian Hussars", 2, 0, 0],
                 ["Hungarian Hussars", 2, 0, 0], ["Castle Spearmen", 2, 0, 0], ["Castle Spearmen", 2, 0, 0],
                 ["German Pikemen", 2, 0, 0], ["Armati Halberdiers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0],
                 ["Saxon Halberdiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0],
                 ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0],
                 ["Hungarian Pavise Crossbowmen", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0]],
    },
    {
        name = "Janos", age = 32, x = 215, y = 383,
        traits = [["LoyaltyStarter", 1], ["Ethnic_Magyar", 1], ["ReligionStarter", 1], ["Western_Edu", 2],
                  ["NaturalMilitarySkill", 1], ["GoodCommander", 2], ["BattleChivalry", 2], ["Loyal", 2],
                  ["Drink", 1], ["InspiringSpeaker", 2], ["EthnoDetermined", 1]],
        units = [["Late Royal Banderium", 2, 1, 1], ["Baronial Banderium", 2, 1, 0], ["Baronial Banderium", 2, 1, 0],
                 ["Baronial Banderium", 2, 1, 0], ["Hungarian Hussars", 2, 0, 0], ["Hungarian Hussars", 2, 0, 0],
                 ["Hungarian Hussars", 2, 0, 0], ["Castle Spearmen", 2, 0, 0], ["Castle Spearmen", 2, 0, 0],
                 ["German Pikemen", 2, 0, 0], ["Armati Halberdiers", 2, 0, 0], ["Saxon Halberdiers", 2, 0, 0],
                 ["Saxon Halberdiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0], ["Hungarian Arquebusiers", 2, 0, 0],
                 ["Hungarian Hook Gunners", 2, 0, 0], ["Hungarian Hook Gunners", 2, 0, 0],
                 ["Hungarian Pavise Crossbowmen", 2, 0, 0], ["Hungarian Pavise Crossbowmen", 2, 0, 0]],
    },
]

// the DEATH OF CORVINUS monitor: no Matthias standing between turns 80 and 240, and
// the realm falls to the barons (hungary campaigns only, as before)
local function baronialRebellion(c, f, turn) {
    if (localName() != "hungary") return
    if (f.name != "slave") return
    if (counter(c, PREFIX + "baronial") > 0) return
    if (turn < 80 || turn > 240) return
    if (condHolds("I_CharacterExists Matyas_Hunyadi1")) return
    if (counter(c, POPUPS_OFF) > 0) {
        // the old monitor terminated for good when popups were off; same here
        c.setEventCounter(PREFIX + "baronial", 1)
        log("baronial: skipped, scripted events disabled")
        return
    }
    c.setEventCounter(PREFIX + "baronial", 1)
    local st = cw()
    st.phase = "interregnum"
    raise(c, {
        name = "BARONIAL_REBELLION",
        title = "Baronial Rebellion",
        body = "With no crowned king to hold them, the Magyar barons rise in open rebellion against the regency.",
        factions = null,
    }, false)
    foreach (op in BARONIAL_ARMIES) spawnArmy(c, {
        faction = "slave", name = op.name, type = "named character", age = op.age,
        x = op.x, y = op.y, label = null, portrait = null, family = false,
        traits = op.traits, units = op.units,
    })
    log("baronial rebellion: four baronial hosts raised (turn " + turn + ")")
}

// ---- the hussite rising in Upper Hungary (ported) -------------------------------------------------
// The old monitor ran once, at the local faction's first turn start. For a hungary
// campaign the Brethren take shape: the ros_po_bonus/ros_target handover, the double
// faction_emerge from hungary, and the arming of the three captains from descr_strat
// (Jan Svehla at Kassa, Jan Talafus and Jan Jiskra with war wagons). For every other
// campaign the two mining towns get their rebel garrisons. The campaign_wait pauses
// of the original are dropped (no blocking waits).

local HUSSITE_PO = ["Buda", "Pest", "Pozsony", "Pecs", "Ujlak", "Knin", "Bihac", "Nandorfehervar",
                    "Temesvar", "Szeged", "Varad", "Debrecen", "Beszterce", "Gyulafehervar",
                    "Fagaras", "Kronstadt", "Chilia"]

local function hussiteRising(c, turn) {
    if (turn > 1) return
    local ln = localName()

    if (ln == "hungary") {
        if (counter(c, PREFIX + "hussites_hun") > 0) return
        c.setEventCounter(PREFIX + "hussites_hun", 1)
        foreach (s in HUSSITE_PO) con("create_building", s + " ros_po_bonus")
        con("create_building", "Kassa ros_target")
        con("create_building", "Cremnicia ros_target")
        cmd(c, "add_settlement_turmoil", "Kassa 15")
        cmd(c, "add_settlement_turmoil", "Cremnicia 15")
        cmd(c, "faction_emerge", "slave hungary 1 400.0 0.0 1.2 town false")
        cmd(c, "faction_emerge", "slave hungary 1 400.0 0.0 1.2 town false")
        cmd(c, "destroy_buildings", "hungary ros_temp_buildings false")
        cmd(c, "destroy_buildings", "slave ros_temp_buildings false")

        con("move_character", "Jan_Svehla1 257, 414")
        con("create_unit", "Kassa, Hussite Halberdiers, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Kassa, Bohemian Flailmen, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Kassa, Hussite Pavise Crossbowmen, num 2, exp 1, arm 0, wep 0")

        con("move_character", "Jan_Talafus1 254, 413")
        con("create_unit", "Jan_Talafus1, Lesser Knights, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Talafus1, Hussite Halberdiers, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Talafus1, Hungarian Mercenary Spearmen, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Talafus1, Bohemian Macemen, num 3, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Talafus1, Hussite Pavise Crossbowmen, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Talafus1, Bohemian Archers, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Talafus1, carrohus crew1, num 1, exp 1, arm 0, wep 0")

        // the old two-step walk of Jiskra into the Upper Hungarian hills
        con("move_character", "Jan_Jiskra1 225, 414")
        con("move_character", "Jan_Jiskra1 228, 407")
        con("create_unit", "Jan_Jiskra1, Lesser Knights, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Jiskra1, Hussite Halberdiers, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Jiskra1, Hungarian Mercenary Spearmen, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Jiskra1, Bohemian Flailmen, num 3, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Jiskra1, Hussite Pavise Crossbowmen, num 3, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Jiskra1, Bohemian Archers, num 2, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Jiskra1, carrohus crew1, num 1, exp 1, arm 0, wep 0")

        con("create_unit", "Cremnicia, Mounted Sergeants, num 2, exp 0, arm 0, wep 0")
        con("create_unit", "Cremnicia, Pavise Spearmen, num 2, exp 0, arm 0, wep 0")
        con("create_unit", "Cremnicia, Bohemian Macemen, num 2, exp 0, arm 0, wep 0")
        con("create_unit", "Cremnicia, Hungarian Hook Gunners, num 2, exp 0, arm 0, wep 0")
        log("hussites: Upper Hungary handed to the Brethren (hungary campaign)")
        return
    }

    if (counter(c, PREFIX + "hussites_ai") > 0) return
    c.setEventCounter(PREFIX + "hussites_ai", 1)
    con("create_unit", "Kassa, Mounted Sergeants, num 2, exp 0, arm 0, wep 0")
    con("create_unit", "Kassa, Hungarian Spear Militia, num 2, exp 0, arm 0, wep 0")
    con("create_unit", "Kassa, Hungarian Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0")
    con("create_unit", "Cremnicia, Mounted Sergeants, num 2, exp 0, arm 0, wep 0")
    con("create_unit", "Cremnicia, Castle Spearmen, num 2, exp 0, arm 0, wep 0")
    con("create_unit", "Cremnicia, Hungarian Hook Gunners, num 2, exp 0, arm 0, wep 0")
    log("hussites: mining towns garrisoned (" + ln + " campaign)")
}

// ---- the Black Army (moved from historical_heroes.nut) --------------------------------------------
// The six Rise-of-Heroes blocks that raised the Black Army - the third-party money
// and captains blocks and the hungary-local Peter Gereb - moved here 8 Dec 2026: the
// corps belongs to this war's story, and the Jiskra absorption above feeds it. Nothing
// else changed: they fire at the local faction's turn exactly, the conds are
// campaign-script lines evaluated verbatim, and the done flags keep their
// historical_heroes names (hh_done_<key>), so a save that already saw a block fire
// does not run it twice. historical_heroes.nut no longer carries them.

local BLACK_PREFIX = "hh_done_"              // the historical_heroes flag names, kept

local BLACK_ARMY_ENTRIES = [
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
        key = "peter_gereb1_1",
        turn = 41,
        conds = ["I_LocalFaction hungary"],
        ops = [
            { op = "army", faction = "hungary", subFaction = null, name = "Peter Gereb", type = "named character", age = 35, x = 224, y = 390, label = "Peter_Gereb1", portrait = "Black_Army_Captain", family = false, traits = [["Ethnic_Magyar", 1], ["Mercenary_Leader", 1], ["GoodCommander", 1], ["BattleDread", 2], ["Loyal", 3], ["ReligionStarter", 1], ["Military_Edu", 3], ["LoyaltyStarter", 1], ["EthnoDetermined", 1], ["MilitaryInclination", 1], ["Black_Army", 1]], units = [["Late Royal Banderium", 2, 0, 0], ["Royal Heavy Cavalry", 2, 0, 0]] },
            { op = "console", cmd = "give_ancillary", args = "Peter_Gereb1 Black_Army_Commander" },
        ],
    },
]

local function runBlackOp(c, op) {
    switch (op.op) {
        case "army":
            spawnArmy(c, op)
            break
        case "unit":
            if (!::game.runScriptCommand("create_unit", op.args))
                log("black army: create_unit refused - " + op.args)
            break
        case "console":
            con(op.cmd, op.args)
            break
        case "cmd":
            if (op.via == "console")
                con(op.cmd, op.args)
            else
                cmd(c, op.cmd, op.args)
            break
        default:
            log("black army: unknown op - " + op.op)
    }
}

local function blackArmyTurn(c, f, turn) {
    if (f.id != ::game.localFactionId()) return    // the old monitor was FactionIsLocal
    foreach (entry in BLACK_ARMY_ENTRIES) {
        if (turn != entry.turn) continue             // exact turn, never retried
        if (counter(c, BLACK_PREFIX + entry.key) > 0) continue
        local ok = true
        foreach (cond in entry.conds)
            if (!condHolds(cond)) { ok = false; break }
        if (!ok) continue                           // the turn passes unrewarded, as before
        foreach (op in entry.ops)
            runBlackOp(c, op)
        c.setEventCounter(BLACK_PREFIX + entry.key, 1)
        log("black army: " + entry.key + " ran (turn " + turn + ")")
    }
}

// ---- wiring --------------------------------------------------------------------------------------

::events.on("PreFactionTurnStart", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        local c = campaign
        if (c == null || c.turnNumber < 0) return
        kosovoStart(c, f, c.turnNumber)
    }
    catch (err) {
        log("FAILED (PreFactionTurnStart) - " + err)
    }
})

::events.on("MessageClosed", function(ev) {
    try {
        local c = campaign
        if (c == null) return
        if (counter(c, STAGE) != 1) return
        if (counter(c, "BATTLE_OF_KOSOVO") == 0) return
        local ln = localName()
        cmd(c, "engage_armies", ln == "ottoman" ? "Janos_Hunyadi1, Murad_II1" : "Murad_II1, Janos_Hunyadi1")
        c.setEventCounter(STAGE, 2)
        log("kosovo: the armies are engaged")
    }
    catch (err) {
        log("FAILED (MessageClosed) - " + err)
    }
})

::events.on("PostBattle", function(ev) {
    try {
        local c = campaign
        if (c == null) return
        if (counter(c, STAGE) != 2) return
        kosovoOutcome(c)
    }
    catch (err) {
        log("FAILED (PostBattle) - " + err)
    }
})

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        local c = campaign
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        resolvePending(c, turn)      // last turn's answers first
        kosovoWatchdog(c, turn)
        hussiteRising(c, turn)
        jiskraAbsorption(c, turn)
        blackArmyTurn(c, f, turn)
        historicDeaths(c, turn)
        crownOffers(c, turn)
        baronialRebellion(c, f, turn)
        custodyBeats(c, turn)
        stampHungary(c)
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// the engine may rebuild display names around map load and reload: restamp
::events.on("campaignMapLoaded", function(ev) {
    try {
        if (campaign != null) stampHungary(campaign)
    }
    catch (err) {
        log("FAILED (campaignMapLoaded) - " + err)
    }
})

::events.on("GameReloaded", function(ev) {
    try {
        if (campaign != null) stampHungary(campaign)
    }
    catch (err) {
        log("FAILED (GameReloaded) - " + err)
    }
})

// a new leader takes the stamp at once
::events.on("BecomesFactionLeader", function(ev) {
    try {
        if (campaign != null) stampHungary(campaign)
    }
    catch (err) {
        log("FAILED (BecomesFactionLeader) - " + err)
    }
})

// ---- console handle -------------------------------------------------------------------------------

if (!(("EX") in getroottable()))
    ::EX <- {}
::EX.civilWar <- {
    report = function() {
        local c = campaign
        if (c == null) {
            println("hungarian civil war: no campaign open")
            return
        }
        local st = cw()
        println("hungarian civil war: phase " + st.phase + ", king " + st.king + ", hunyadi " + st.hunyadi
            + ", authority " + st.authority)
        println("  kosovo stage " + counter(c, STAGE) + " (0 idle, 1 popup, 2 engaged, 3 ransom pending)")
        foreach (a in ASKS) {
            if (counter(c, PENDING + a.key) > 0)
                println("  pending ask " + a.key + " (" + a.name + "), raised at turn " + counter(c, ASKTURN + a.key))
        }
        foreach (k in ["kosovo", "hussites_hun", "hussites_ai", "baronial", "crown", "crown2",
                       "death_hunyadi", "death_laszlo", "death_matthias", "jiskra"]) {
            if (counter(c, PREFIX + k) > 0)
                println("  done: " + k)
        }
        foreach (e in BLACK_ARMY_ENTRIES) {
            if (e.turn > c.turnNumber) continue
            if (counter(c, BLACK_PREFIX + e.key) > 0) continue
            println("  pending black army: " + e.key + " (turn " + e.turn + ", now " + c.turnNumber + ")")
        }
    },
}

// ---- stubs ---------------------------------------------------------------------------------------
// The Frankopan banate (agreed design): frankopans start loyal to the Hunyadi
// regency, keyed to a banate office ancillary; the Kingdom of Croatia unlock is
// gated on the crown vacancy after 1457 and on beating the Cilli league and Venice.
//
// The Hungarian election (agreed design): extend elective_succession.nut with a
// hungary method (the diet of 1458) so an AI or player vacancy after the king's
// death draws Matthias instead of falling to the barons.

println("hungarian civil war: ready (kosovo, ransom, custody, titles, crown, deaths, baronial, hussites, black army, jiskra)")

