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
//     HUNGARIAN_ELECTION notice. (Its turn-56 third-party crown transfer is retired,
//     9 Dec 2026: the AI-side crown purchase below now settles third-party hands.)
//   - campaign_script.txt keeps: the turn-0 off-map parking of Ladislaus Habsburg
//     and Laszlo Luxemburgi, the trait-driven coronation events (they set the
//     Hungarian_King_coronation counter this module reads), and the generic
//     faction-re-emergence monitors (Buda, Cilli, Bobovac) - not civil war content.
//   - this module owns: the local (hungary/ottoman) battle of Kosovo with the
//     HUNYADI_CAPTURED ransom, the king's custody beats and the phase machine,
//     the dynamic leader titles, the crown choice events, the hungary-facing
//     historic deaths, the baronial rebellion, the hussite rising in Upper
//     Hungary, the Black Army captains (moved in from historical_heroes.nut),
//     Jiskra's capitainty folding into the crown (1462), the Cilli inheritance
//     settling with the crown question (1463), the Cilli regency: a croatia
//     player who breaks the Hunyadis in war inherits hungary itself - its land,
//     treasury, maps, UI colours and very name - and the Frankopan question:
//     after the crown settles, the banate weighs the king's suzerainty at random,
//     the answer graded by Matthias's own authority - annexation, the sworn Banate
//     of Croatia, or refusal.
//
// Calendar: 4 turns per year, turn 0 = 1448. The local battle of Kosovo plays as
// the opening beat of a hungary or ottoman campaign (first local turn, as in the
// old script); third parties hear the news on turn 2 (historical_heroes.nut).
// Turn 16 = 1452, Frederick hands the king back. Turn 39 = the death of Ladislaus
// V (the kills live in historical_heroes.nut); this module reacts on turn 40 with
// the vacancy fork. Turn 48 = the austria-side crown settlement. Turn 56 = 1462,
// the capitainty of the Brethren folds into the crown, Spis alone staying out.
// Turn 60 = 1463, the Wiener Neustadt table settles the Cilli lands with the crown:
// the kingdom-side returns to the crown while the house stands, an extinct house
// falling to the Habsburgs. Only the count's hereditary land ever moves - conquests
// beyond it stay where they are - and the turn-60 default fires only where hungary
// is AI and nobody plays the Cilli house; a hungary player settles it at the crown
// asks instead, a Cilli player keeps the house's fate in their own hand. That fate
// can be the regency itself: a croatia player who has been at war with hungary while
// a Hunyadi stood, and who leaves no Hunyadi alive, is offered the regency of the
// kingdom - accepting inherits the whole realm (the land, the purse, the maps, the
// colours and the name of hungary), and the engine then retires the crown by its own
// elimination path. And once the crown settles anywhere (the kingdom stands and
// Matthias stands with it), the Frankopan banate weighs his suzerainty at random,
// the answer graded by the king's own authority: at six or better the banate is
// annexed outright, at three it swears vassalage and is named the Banate of Croatia,
// below that the counts refuse - and the crown asks again in time.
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
//   the Frankopan banate-office loyalty system and the Kingdom of Croatia unlock
//   (the banate's suzerainty question above is delivered); a Hungary election
//   drawing on elective_succession.

// ---- tuning ---------------------------------------------------------------------------------------

local PREFIX = "hcw_done_"            // done flags: hcw_done_<key>, saved with the campaign
local PENDING = "hcw_pending_"        // pending asks: hcw_pending_<key>
local ASKTURN = "hcw_askturn_"        // the turn an ask was raised at
local POPUPS_OFF = "scripted_events_disabled"
local PATIENCE = 3                    // turns an unanswered ask waits before its default fires
local STAGE = "hcw_kosovo_stage"     // 0 none, 1 popup raised, 2 armies engaged, 3 ransom pending, 4 quiet-resolve retry

local REGENT_NAME = "Regent Janos Hunyadi"
local KING_NAME = "King Matyas Hunyadi"

// ---- state ----------------------------------------------------------------------------------------

local persistent = require("game.persistent")
local math = require("math")           // math.rand() below: bare math is not a known variable at compile time
local campaign = ::game.campaign()

local function log(line) {
    println("hungarian civil war: " + line)
}

// the custody/phase machine. Saved with the campaign.
//   phase:   regency -> kingdom (a crowned king stands) | interregnum (the throne stands empty)
//   king:    vienna (Ladislaus V a hostage) -> returned (1452) -> dead (1457)
//   hunyadi: field -> captive (Kosovo lost) -> ransomed | executed -> dead
//   authority: the legitimacy ledger, a stub - adjusted at the beats, shown in the report
//   cilliWarSeen: the house (a croatia player) has been at war with hungary while a
//                 Hunyadi still stood - the swordwork half of the regency claim
//   cilliRegent:  the house has taken the regency and inherited the kingdom
//   regentName:   the display name the house took with the regency, re-stamped on reload
//   frankopanBanate: the banate swore vassalage and is named the Banate of Croatia
local function cw() {
    if (!("hungarianCivilWar" in persistent)) persistent.hungarianCivilWar <- {}
    local st = persistent.hungarianCivilWar
    if (!("phase" in st)) st.phase <- "regency"
    if (!("king" in st)) st.king <- "vienna"
    if (!("hunyadi" in st)) st.hunyadi <- "field"
    if (!("authority" in st)) st.authority <- 0
    if (!("cilliWarSeen" in st)) st.cilliWarSeen <- false
    if (!("cilliRegent" in st)) st.cilliRegent <- false
    if (!("frankopanBanate" in st)) st.frankopanBanate <- false
    if (!("regentName" in st)) st.regentName <- ""
    return st
}

// ---- machinery ------------------------------------------------------------------------------------

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

local function condHolds(cond) {
    return ::legacy.cond(::game.campaign(), cond)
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

// the Cilli regent stamp (8 Dec 2026): when the house has taken the regency, its
// leader is the regent of Hungary. The display name is rebuilt from the record's
// own name parts - the engine may rebuild display names around leader moves, so
// the stamp is reapplied wherever stampHungary runs. The faction's own display
// name is re-stamped too: the record's name is not guaranteed to survive a save
// cycle (setBannerFrom's colours ARE saved, the name is re-applied here).
local function stampCilliRegent(c) {
    local st = cw()
    if (!st.cilliRegent) return
    local k = faction(c, "croatia")
    if (k == null) return
    if (st.regentName != "" && k.displayName != st.regentName) {
        k.displayName = st.regentName
        log("titles: the house re-stamped as " + st.regentName)
    }
    local lead = null
    try { lead = k.leader } catch (_e) {}
    if (lead == null || !lead.valid || !lead.isAlive) return
    local first = ""
    local last = ""
    try { first = lead.displayFirstName } catch (_e) {}
    try { last = lead.displayLastName } catch (_e) {}
    local target = "Regent " + first
    if (last != "") target = target + " " + last
    if (lead.displayName != target) {
        lead.displayName = target
        log("titles: the regent stamped as " + target)
    }
    try {
        if (!lead.hasAncillary("regent_of_hungary")) lead.acquireAncillary("regent_of_hungary", true)
    } catch (_e) {}
}

// the Banate of Croatia stamp (9 Dec 2026): once the banate swears vassalage to the
// crown, the faction is re-named for the crown's gift. The engine may rebuild display
// names around map loads and leader moves, so the stamp is reapplied wherever
// stampHungary runs - the same contract as the Cilli regent's name above.
local FRANKO_BANATE_NAME = "Banate of Croatia"

local function stampFrankopans(c) {
    local st = cw()
    if (!("frankopanBanate" in st) || !st.frankopanBanate) return
    local f = faction(c, "frankopans")
    if (f == null || f.status != 0) return
    if (f.displayName != FRANKO_BANATE_NAME) {
        f.displayName = FRANKO_BANATE_NAME
        log("titles: the banate re-stamped as " + FRANKO_BANATE_NAME)
    }
}

local function stampHungary(c) {
    stampCilliRegent(c)     // layer zero: the Cilli regent, whenever the house took the crown
    stampFrankopans(c)     // layer zero and a half: the sworn banate's new name, whenever it swore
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

// 2026-12-08: the FALLBACK garrison, seated only when a surrendered town has no
// Brethren garrison left to convert, or when the engine refuses to install the
// converted stack (settlement.army checks faction match, empty garrison slot and
// room for the units). The primary path converts the local garrison in place; see
// jiskraSurrender. The handover itself boots the old garrison out ("Reason -
// DIPLOMACY" in the log); with no army inside, the town gets +30 on the revolt
// roll and flips to the rebels (Cremnicia did exactly that in the 1448 test run).
// Four units restore the garrison order bonus and remove that +30. create_unit
// takes the settlement by internal name (s.name), the same form as the hussite
// rising's Kassa and Cremnicia calls below.
local JISKRA_GARRISON = [
    "Hungarian Spear Militia, num 2, exp 0, arm 0, wep 0",
    "Hungarian Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0",
]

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

// a town handover shared by the surrenders: every settlement the source faction
// holds, except the regions named, passes to the destination faction. An `only`
// list, when given, narrows the rule further - no region outside it moves, so
// conquests far from the beat stay where the flag that took them planted it.
local function handOverTowns(c, b, h, except, tag, tokenMilitia, nothingMsg, only = null) {
    if (b == null) return
    local toMove = []
    for (local i = 0; i < b.settlementCount; i++) {
        local s = b.settlement(i)
        if (s == null || !s.valid) continue
        if (s.regionId in except) continue
        if (only != null && !(s.regionId in only)) continue
        toMove.append(s)
    }
    foreach (s in toMove) {
        // the garrison stack and everyone inside, read before the handover empties the town
        local garrison = null
        local residents = []
        try { garrison = s.army } catch (_e) {}
        try {
            local n = s.characterCount
            for (local i = 0; i < n; i++) {
                local ch = null
                try { ch = s.character(i) } catch (_e) {}
                if (ch != null) residents.append(ch)
            }
        } catch (_e) {}

        if (!s.changeOwner(h, false)) {
            log(tag + ": " + s.name + " refused the handover")
            continue
        }
        log(tag + ": " + s.name + " handed over")

        // 2026-12-08: the handover evacuates the old garrison ("Reason - DIPLOMACY"
        // in the log), and an empty town riots and flips to the rebels within
        // rounds (Cremnicia: order 91 -> 38 one turn after the handover, revolt
        // to slave two rounds later). So the local garrison does what loyalist
        // rebels did in Rome: everyone the evacuation moved out takes the king's
        // shilling - characterRecord.faction runs the engine's full factionSwitch,
        // which keeps the stack - and the same army is then installed straight
        // back into the garrison slot, which the engine allows exactly because
        // its faction now matches the new owner. The token militia below fires
        // only as the fallback: no garrison to convert, or the install refused.
        local converted = 0
        foreach (ch in residents) {
            local rec = null
            try { rec = ch.record } catch (_e) {}
            if (rec == null) rec = ch
            if (rec == null) continue
            local alive = true
            try { alive = rec.valid && rec.isAlive } catch (_e) {}
            if (!alive) continue
            local cur = null
            try { cur = rec.faction } catch (_e) {}
            if (cur == null || cur.id != b.id) continue   // only the handing side's men take the shilling
            try { rec.faction = h } catch (_e) {}
            local nf = null
            try { nf = rec.faction } catch (_e) {}
            if (nf != null && nf.id == h.id) converted++
        }
        if (converted > 0)
            log(tag + ": " + converted + " of the " + s.name + " garrison took the king's shilling")

        local installed = false
        if (garrison != null && converted > 0) {
            try { s.army = garrison } catch (_e) {}
            local now = null
            try { now = s.army } catch (_e) {}
            installed = now != null
        }
        if (installed) {
            log(tag + ": " + s.name + " keeps its garrison")
        } else {
            if (garrison != null)
                log(tag + ": " + s.name + " garrison install refused, token militia seated")
            else
                log(tag + ": " + s.name + " had no garrison, token militia seated")
            foreach (u in tokenMilitia)
                con("create_unit", s.name + ", " + u)
        }
    }
    if (toMove.len() == 0)
        log(tag + ": " + nothingMsg)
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

    // the captains take service under the Black Army and march for the frontier.
    // 2026-12-08: this now runs BEFORE the town handover, so a captain caught
    // garrisoning a surrendered town marches out with his stack first, and the
    // handover below never has to uninstall him from a garrison it just seated.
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

    // the whole of the capitainty's land surrenders, Spis alone excepted
    handOverTowns(c, faction(c, "bratrici"), h, spisRegionIds(c), "jiskra", JISKRA_GARRISON,
        "the Brethren hold nothing beyond Spis to surrender")
}

// ---- the Cilli inheritance (1463, the Wiener Neustadt table) --------------------------------------
// The crown question settles the count's lands with it (agreed design): while the
// house of Cilli stands, the kingdom-side holdings - the banates of Croatia and
// Slavonia - return to the crown and the imperial patrimony around Celje stays with
// the house; an extinct house leaves its hereditary land to the Habsburgs, as the
// 1443 pact wrote it. Fired by either crown purchase, and by the historical default
// from 1463 on in campaigns where hungary is AI and nobody plays the Cilli house.
// Only the hereditary regions below ever move: anything else croatia holds - Sankt
// Veit and other conquests - is the house's own gain and settles with the house.

local CILLI_TURN = 60                           // 1463, the Wiener Neustadt table
local CILLI_HOUSE_ANC = "House_Cilli_1_von_Cilli"
local CILLI_HOUSE_TRAIT = "House_Cilli_1_von_Cilli_t"
local CILLI_KINGDOM = ["Zagreb", "Krupa", "Sisak", "Varasd"]   // the banates, same
// patrimony + banates: the count's whole hereditary land, all that ever moves
local CILLI_HEREDITY = ["Cilli", "Celje", "Zagreb", "Krupa", "Sisak", "Varasd"]
local CILLI_GARRISON = [
    "Hungarian Spear Militia, num 2, exp 0, arm 0, wep 0",
    "Hungarian Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0",
]

local function cilliRegionIds(c, names) {
    local ids = {}
    foreach (n in names) {
        local s = null
        try { s = c.settlementByName(n) } catch (_e) {}
        if (s == null || !s.valid) continue
        if (!(s.regionId in ids))
            ids[s.regionId] <- true
    }
    return ids
}

// does the house still stand? Any living record wearing the house's colours - the
// count's ancillary or the dynastic trait - keeps it alive. The markers only land
// at sixteen (the ComesOfAge trigger), so a living child leader or heir keeps the
// house standing too: his blood is the house, married-in adults are not.
local function cilliHouseStands(k) {
    local n = 0
    try { n = k.characterRecordCount } catch (_e) {}
    for (local i = 0; i < n; i++) {
        local rec = null
        try { rec = k.characterRecord(i) } catch (_e) {}
        if (rec == null || !rec.valid || !rec.isAlive) continue
        local ofHouse = false
        try { ofHouse = rec.hasAncillary(CILLI_HOUSE_ANC) } catch (_e) {}
        if (!ofHouse) {
            local lvl = 0
            try { lvl = rec.traitLevel(CILLI_HOUSE_TRAIT) } catch (_e) {}
            ofHouse = lvl > 0
        }
        if (!ofHouse) {
            local childBlood = false
            try { childBlood = rec.isChild } catch (_e) {}
            if (childBlood) {
                local leads = false
                try { leads = rec.isLeader() } catch (_e) {}
                if (!leads) {
                    try { leads = rec.isHeir() } catch (_e) {}
                }
                ofHouse = leads
            }
        }
        if (ofHouse) return true
    }
    return false
}

// the settlement itself, shared by the crown purchases and the historical default
local function cilliInheritance(c) {
    local k = faction(c, "croatia")
    if (k == null || k.status != 0) {
        c.setEventCounter(PREFIX + "cilli", 1)
        log("cilli: the house is gone, the inheritance is moot")
        return
    }
    if (!cilliHouseStands(k)) {
        local a = faction(c, "austria")
        if (a == null || a.status != 0) {
            c.setEventCounter(PREFIX + "cilli", 1)
            log("cilli: the house is extinct and no Habsburg stands to inherit")
            return
        }
        c.setEventCounter(PREFIX + "cilli", 1)
        log("cilli: the house extinct, the count's hereditary land falls to the Habsburgs")
        handOverTowns(c, k, a, {}, "cilli", CILLI_GARRISON, "the house holds nothing to inherit",
            cilliRegionIds(c, CILLI_HEREDITY))
        return
    }
    local h = faction(c, "hungary")
    if (h == null || h.status != 0) {
        log("cilli: no crown standing to receive the return")   // retried next turn
        return
    }
    c.setEventCounter(PREFIX + "cilli", 1)
    log("cilli: the house stands, the kingdom-side lands return to the crown")
    handOverTowns(c, k, h, {}, "cilli", CILLI_GARRISON,
        "the house holds no kingdom-side land to return", cilliRegionIds(c, CILLI_KINGDOM))
}

// the historical default: from the 1463 table on, any campaign where Matthias stands
// crowned settles the count's lands, popup or no popup - but only where the table has
// no player at it. A hungary player settles it through the crown asks (the purchases
// fire the same settlement directly, so this never doubles), and a Cilli player keeps
// the house's lands in their own hand: no script fiat takes their towns away.
local function cilliWatch(c, turn) {
    if (turn < CILLI_TURN) return
    if (counter(c, PREFIX + "cilli") > 0) return
    local ln = localName()
    if (ln == "hungary" || ln == "croatia") return   // played hands settle the table
    if (!condHolds("I_CharacterExists Matyas_Hunyadi1")) return
    local st = cw()
    if (st.phase != "kingdom" && !condHolds("I_EventCounter Hungarian_King_coronation > 0")) return
    log("cilli: the crown settlement lands, the count's lands settle with it (turn " + turn + ")")
    cilliInheritance(c)
    if (counter(c, PREFIX + "cilli") > 0)
        st.authority = st.authority + 2   // only when the table actually settled
}

// ---- the Cilli regency (new, 8 Dec 2026) -----------------------------------------------------------
// A croatia player who breaks the Hunyadi regime by the sword can take its place:
// once the house has been at war with hungary while a Hunyadi still stood, and no
// Hunyadi is left alive, the estates offer the count the regency of the kingdom.
// Accepting inherits the whole realm: every hungarian settlement (garrisons take
// the shilling, as at the Jiskra surrender), the field characters with stack and
// bodyguard, the treasury, the explored maps, hungary's banner/symbol/UI logos
// (Faction.setBannerFrom) and hungary's own display name. The crown then dies by
// the engine's own elimination path - a family-tree faction with zero
// settlements and no horde is grant_deathwish'd at the next turn processing,
// which fires FACTION_DESTROYED and leaves the faction dead-until-resurrected,
// so the Buda re-emergence monitor keeps its vanilla behaviour. The 1463 Wiener
// Neustadt table is moot once the house IS the crown (hcw_done_cilli set). A
// Hunyadi that rises in the window between the offer and the answer (the turn-35
// MATYAS_HUNYADI_RISING) dies with the regime at the application.

local HUNYADI_LABELS = ["Janos_Hunyadi1", "Janos_Hunyadi2", "Laszlo_Hunyadi1", "Matyas_Hunyadi1"]

local REG_GARRISON = [
    "Hungarian Spear Militia, num 2, exp 0, arm 0, wep 0",
    "Hungarian Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0",
]

local function applyCilliRegency(c) {
    local k = faction(c, "croatia")
    local h = faction(c, "hungary")
    if (k == null || k.status != 0) {
        log("regency: no house standing to receive the crown")
        return
    }
    if (h == null || h.status != 0) {
        log("regency: no crown standing to inherit")
        return
    }

    // 2026-12-09 the warlock's latch lifts with the crown: the regency's own scripted
    // peace must not be held shut by the civil-war lock
    try { c.setForeverWar(h, k, false) } catch (_e) {}
    try { c.setForeverWar(k, h, false) } catch (_e) {}
    local stw = cw()
    if ("cilliWarlock" in stw) stw.cilliWarlock <- false

    // a Hunyadi produced by the rising in the offer's window dies with the regime
    foreach (lbl in HUNYADI_LABELS) {
        if (condHolds("I_CharacterExists " + lbl)) {
            cmd(c, "kill_character", "DET_EXECUTED " + lbl)
            log("regency: " + lbl + " dies with the regime")
        }
    }

    // the purse
    local purse = 0
    try { purse = h.money } catch (_e) {}
    if (purse != 0) {
        k.money = k.money + purse
        h.money = 0
        log("regency: the treasury of " + purse + " florins falls to the regent")
    }

    // the realm first: every hungarian settlement, garrisons taking the shilling
    // in place exactly as at the Jiskra surrender (switching a garrisoned
    // character's faction while his town still belongs to hungary would evict
    // him from the garrison slot - the same lesson jiskraSurrender records)
    handOverTowns(c, h, k, {}, "regency", REG_GARRISON, "the crown holds nothing to inherit")

    // then the barons: every hungarian still on the field takes the regent's
    // peace, stack and bodyguard included, so the crown dies holding nothing.
    // Collected before the transfer empties the faction's character list.
    local toJoin = []
    local n = 0
    try { n = h.characterCount } catch (_e) {}
    for (local i = 0; i < n; i++) {
        local ch = null
        try { ch = h.character(i) } catch (_e) {}
        if (ch == null || !ch.valid) continue
        toJoin.append(ch)
    }
    local joined = 0
    foreach (ch in toJoin) {
        local rec = null
        try { rec = ch.record } catch (_e) {}
        if (rec == null) rec = ch
        if (rec == null) continue
        local alive = true
        try { alive = rec.valid && rec.isAlive } catch (_e) {}
        if (!alive) continue
        local moved = true
        try { rec.faction = k } catch (_e) { moved = false }
        if (moved) joined++
        else log("regency: a hungarian captain would not take the peace")
    }
    if (joined > 0)
        log("regency: " + joined + " hungarians take the regent's peace")

    // the maps, the colours, the name
    try {
        if (k.takeMapInfoFrom(h)) log("regency: the kingdom's maps fall to the regent")
    } catch (_e) {}
    if (k.setBannerFrom("hungary"))
        log("regency: the house takes the kingdom's colours, banners and UI")
    local hn = null
    try { hn = h.displayName } catch (_e) {}
    if (hn == null || hn == "") hn = "Hungary"
    k.displayName = hn

    // the man and the bookkeeping
    local st = cw()
    st.regentName = hn
    st.cilliRegent = true
    st.authority = st.authority + 10
    c.setEventCounter(PREFIX + "cilli", 1)   // the 1463 table is moot: the house is the crown
    stampCilliRegent(c)
    raise(c, {
        name = "CILLI_REGENT",
        title = "The Regency Taken",
        body = "The regent of Hungary rides through Buda. The crown lands, the treasury and the maps of the kingdom have passed to the house of Cilli, and its banners now fly the colours of the kingdom of St Stephen.",
        factions = ["croatia"],
    }, false)
    log("regency: the house is proclaimed " + hn + "; the Hunyadi crown is the count's")
}

// ---- the Frankopan question (graded, 9 Dec 2026) --------------------------------------------------
// Once the crown settles (phase kingdom, Matthias standing), the Frankopan banate -
// Senj, Modrus, Trsat, Krk and Bihac - weighs the king's suzerainty. The question
// comes at random (FRANKO_FIRE_CHANCE per hungary round, weighed at the crown's own
// turn so it rolls once a round), and the answer is graded by the king's own
// AUTHORITY - the character stat, the same number the UI shows, 0 through 10:
//   at FRANKO_AUTH_ANNEX or better the banate is annexed outright: the five towns
//     pass to the crown through the shared handover (garrisons converted in place
//     and reinstalled), the field counts take the king's shilling, and the empty
//     house folds on its own;
//   at FRANKO_AUTH_BANATE (half the annexation grade) the banate swears vassalage -
//     the engine's own make-protectorate transition (setStance(suzerain, vassal,
//     suzerain); the banate keeps its land and law) - and is re-named for the
//     crown's gift: the Banate of Croatia;
//   below that the counts refuse - and the crown asks again, once its patience
//     (FRANKO_RETRY rounds) and the king's authority have had time to grow.
// A frankopan player answers a popup of his own: swearing binds the vassal banate
// and its new name (the script never annexes a player's house out from under him),
// a refusal stands for its rounds. A sworn AI banate stays armed for the upgrade:
// once the king's authority grows to the annexation grade, the vassal house is
// absorbed outright. A pair at war waits for the peace. The banate-office loyalty
// system and the Croatia unlock of the old design stay stubbed below - this beat
// settles the question itself.

local FRANKO_FIRE_CHANCE = 25            // per hungary round, once the gates stand
local FRANKO_AUTH_ANNEX = 6              // the king's authority that annexes the banate outright
local FRANKO_AUTH_BANATE = 3             // half of it: the banate swears vassalage and takes its new name
local FRANKO_RETRY = 8                   // rounds the crown waits before asking a refused banate again
local FRANKO_LAND = ["Senj", "Modrus", "Trsat", "Krk", "Bihac"]   // internal descr_strat names, exact match

// the token garrison, seated only where a handed-over town has no garrison left to
// convert or the engine refuses the install - see handOverTowns and JISKRA_GARRISON
local FRANKO_GARRISON = [
    "Hungarian Spear Militia, num 2, exp 0, arm 0, wep 0",
    "Hungarian Pavise Crossbowmen, num 2, exp 0, arm 0, wep 0",
]

local function frankopanRegionIds(c) {
    local ids = {}
    foreach (n in FRANKO_LAND) {
        local s = null
        try { s = c.settlementByName(n) } catch (_e) {}
        if (s == null || !s.valid) continue
        if (!(s.regionId in ids))
            ids[s.regionId] <- true
    }
    return ids
}

// the outright annexation: the whole of the banate passes to the crown. The towns go
// through the shared handover (the garrisons converted in place and reinstalled);
// the field counts then take the king's shilling through characterRecord.faction,
// the same full factionSwitch the Jiskra captains got - the records are read into a
// list first, so the pass never walks a collection it is changing. A house left with
// neither land nor men is done: the engine folds the empty faction on its own.
local function frankopanAnnexation(c) {
    local h = faction(c, "hungary")
    local fr = faction(c, "frankopans")
    if (h == null || h.status != 0 || fr == null || fr.status != 0) return
    local st = cw()
    handOverTowns(c, fr, h, {}, "frankopan", FRANKO_GARRISON,
        "the banate holds nothing to annex", frankopanRegionIds(c))
    local field = []
    local n = 0
    try { n = fr.characterRecordCount } catch (_e) {}
    for (local i = 0; i < n; i++) {
        local rec = null
        try { rec = fr.characterRecord(i) } catch (_e) {}
        if (rec == null || !rec.valid) continue
        local alive = true
        try { alive = rec.isAlive } catch (_e) {}
        if (!alive) continue
        field.append(rec)
    }
    local shillings = 0
    foreach (rec in field) {
        local cur = null
        try { cur = rec.faction } catch (_e) {}
        if (cur == null || cur.id != fr.id) continue   // already the king's man (a converted garrison)
        try { rec.faction = h } catch (_e) {}
        local nf = null
        try { nf = rec.faction } catch (_e) {}
        if (nf != null && nf.id == h.id) shillings++
    }
    if (shillings > 0)
        log("frankopan: " + shillings + " of the house take the king's shilling")
    st.authority = st.authority + 5
    log("frankopans: the banate is annexed by the crown")
    raise(c, {
        name = "FRANKOPAN_ANSWER",
        title = "The Frankopan Answer",
        body = "The crown of St Stephen will no longer wait on the counts' pleasure: Senj, Modrus, Trsat, Krk and Bihac pass to the realm, their garrisons take the king's shilling, and the house of Frankopan folds into the kingdom.",
        factions = ["hungary", "frankopans"],
    }, false)
}

// the middle answer: the banate swears vassalage and takes the crown's name for it
local function frankopanBanate(c) {
    local h = faction(c, "hungary")
    local f = faction(c, "frankopans")
    if (h == null || h.status != 0 || f == null || f.status != 0) return false
    local ok = false
    try { ok = c.setStance(::Enum.DiplomaticRelation.suzerain, f, h) } catch (_e) {}
    if (!ok) {
        log("frankopans: the engine refused the suzerain stance")
        return false
    }
    local st = cw()
    st.frankopanBanate = true
    st.authority = st.authority + 3
    stampFrankopans(c)
    log("frankopans: the banate swears fealty to the crown, the Banate of Croatia is proclaimed")
    raise(c, {
        name = "FRANKOPAN_ANSWER",
        title = "The Frankopan Answer",
        body = "The Frankopan counts bend the knee to Buda: the banate keeps its land and law, owing tribute and arms to the crown of St Stephen - and takes the crown's name for it, the Banate of Croatia.",
        factions = ["hungary", "frankopans"],
    }, false)
    return true
}

// the refusal: the banate stands apart, and the crown asks again in FRANKO_RETRY rounds
local function frankopanRefusal(c, turn) {
    c.setEventCounter(PREFIX + "frankopans_retry", turn)
    log("frankopans: the banate stands apart from the crown")
    raise(c, {
        name = "FRANKOPAN_ANSWER",
        title = "The Frankopan Answer",
        body = "The Frankopan banate refuses the crown's suzerainty: the counts of Senj and Modrus keep their own councils by the Adriatic.",
        factions = ["hungary", "frankopans"],
    }, false)
}

// the answer to the player's own popup: a frankopan player who swears keeps his
// realm - vassalage and the banate's new name; a refusal stands, and the crown
// asks again in time
local function applyFrankopanFealty(c, accepted, turn) {
    local h = faction(c, "hungary")
    local f = faction(c, "frankopans")
    if (h == null || h.status != 0) {
        log("frankopans: no crown standing to swear to")
        return
    }
    if (f == null || f.status != 0) {
        log("frankopans: no banate standing to swear")
        return
    }
    if (accepted)
        frankopanBanate(c)
    else
        frankopanRefusal(c, turn)
}

// the king's authority, the weight of his claim
local function matyasAuthority(c) {
    local rec = null
    try { rec = c.findCharacterByLabel("Matyas_Hunyadi1") } catch (_e) {}
    if (rec == null || !rec.valid || !rec.isAlive) return 0
    local auth = 0
    try { auth = rec.authority } catch (_e) {}
    return auth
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
    { key = "cilli_regency", name = "CILLI_REGENCY", def = true },
    { key = "frankopan_fealty", name = "FRANKOPAN_FEALTY", def = true },
]

local function askOf(key) {
    foreach (a in ASKS)
        if (a.key == key) return a
    return null
}

local function applyAsk(c, key, accepted, turn) {
    local st = cw()
    if (key == "hunyadi_captive") {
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
    }
    else if (key == "death_hunyadi") {
        if (accepted) {
            cmd(c, "kill_character", "DET_NATURAL Janos_Hunyadi1")
            st.hunyadi = "dead"
            log("historic death: Janos Hunyadi accepted")
        }
    }
    else if (key == "death_laszlo") {
        if (accepted) {
            cmd(c, "kill_character", "DET_EXECUTED Laszlo_Hunyadi1")
            log("historic death: Laszlo Hunyadi accepted")
        }
    }
    else if (key == "death_matthias") {
        if (accepted) {
            cmd(c, "kill_character", "DET_NATURAL Matyas_Hunyadi1")
            st.phase = "interregnum"
            log("historic death: Matthias accepted, the throne stands empty")
        }
    }
    else if (key == "crown") {
        if (!accepted) {
            log("crown: Hungary lets the Holy Crown stay in Vienna")
            return
        }
        cmd(c, "add_money", "hungary -8000")
        cmd(c, "add_money", "austria 8000")
        if (condHolds("I_CharacterExists Matyas_Hunyadi1")) {
            con("remove_ancillary", "Friedrich_Habsburg1 crown_of_saint_stephen")
            giveAnc("Matyas_Hunyadi1", "crown_of_saint_stephen")
            st.phase = "kingdom"
            st.authority = st.authority + 5
            log("crown: Hungary buys the Holy Crown back (8000 florins)")
            cilliInheritance(c)   // the count's lands settle at the same table
        }
        else {
            log("crown: paid, but Matthias is gone - the crown stays with Friedrich")
        }
    }
    else if (key == "crown2") {
        if (!accepted) {
            log("crown: Austria keeps the Holy Crown")
            return
        }
        cmd(c, "add_money", "austria 5000")
        if (condHolds("I_CharacterExists Matyas_Hunyadi1")) {
            con("remove_ancillary", "Friedrich_Habsburg1 crown_of_saint_stephen")
            giveAnc("Matyas_Hunyadi1", "crown_of_saint_stephen")
            st.phase = "kingdom"
            st.authority = st.authority + 5
            log("crown: Austria sells the Holy Crown (5000 florins)")
            cilliInheritance(c)   // the count's lands settle at the same table
        }
        else {
            log("crown: sold, but Matthias is gone - the crown stays with Friedrich")
        }
    }
    else if (key == "jiskra_pardon") {
        if (accepted) {
            jiskraSurrender(c)
            st.authority = st.authority + 3
            log("jiskra: the capitainty surrenders, the Brethren take the king's pay")
        }
        else {
            log("jiskra: the pardon refused, the war in the upper lands goes on")
        }
    }
    else if (key == "cilli_regency") {
        if (accepted)
            applyCilliRegency(c)
        else
            log("regency: the regency refused, the house stays the house")
    }
    else if (key == "frankopan_fealty") {
        applyFrankopanFealty(c, accepted, turn)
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
        applyAsk(c, key, a.def, turn)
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
        applyAsk(c, a.key, accepted, turn)
        c.setEventCounter(PENDING + a.key, 0)
        stampHungary(c)
    }
}

// ---- the Cilli regency watch ----------------------------------------------------------------------

// the swordwork ledger: the offer follows once the house has fought the Hunyadi
// regime while a Hunyadi still stood AND no Hunyadi is left alive. A Hunyadi that
// falls in another's war counts while the house's own war is on - the regime
// collapsed under the regent's arms either way; one that dies in bed at peace
// does not. AI croatia never gets the offer; a croatia campaign where hungary
// dies before the Hunyadis do closes the question for good.
local function cilliRegencyWatch(c, turn) {
    if (localName() != "croatia") return
    if (counter(c, PREFIX + "cilli_regency") > 0) return
    local k = faction(c, "croatia")
    if (k == null || k.status != 0) return
    local h = faction(c, "hungary")
    if (h == null || h.status != 0) {
        c.setEventCounter(PREFIX + "cilli_regency", 1)
        log("regency: the crown is gone, there is nothing to inherit")
        return
    }
    local st = cw()
    local anyHunyadi = false
    foreach (lbl in HUNYADI_LABELS) {
        if (condHolds("I_CharacterExists " + lbl)) { anyHunyadi = true; break }
    }
    if (anyHunyadi) {
        local d = null
        try { d = c.diplomacyWith(k.id, h.id) } catch (_e) {}
        if (d != null && d.state >= 600 && !st.cilliWarSeen) {
            st.cilliWarSeen = true
            log("regency: the house is at war with the Hunyadi regime - the claim is being written in sword")
        }
        return
    }
    if (!st.cilliWarSeen) return      // they fell in another's war at peace, or in bed
    c.setEventCounter(PREFIX + "cilli_regency", 1)
    ask(c, "cilli_regency", "The Regency of Hungary",
        "The Hunyadi cause is broken: no man of the raven's line stands against the house. The estates of the kingdom offer the count the regency of Hungary. Accept, and the crown lands, the treasury, the maps, the very banners and name of the kingdom pass to the house of Cilli; the barons and their banderia take the regent's peace. Refuse, and the house stays what it is.",
        ["croatia"], turn)
    log("regency: the estates offer the count the regency (turn " + turn + ")")
}

// ---- the Cilli warlock (2026-12-09) ----------------------------------------------------------------
// The Cilli war is a civil war, and a civil war ends with one side squashed. A diplomacy
// peace between the two houses freezes the question with both standing - and the regency
// is the croatia player's table alone, so an AI-vs-AI peace resolves nothing at all. The
// latch locks the war the moment it burns: forever-war both ways, and a peace that slips
// through before the latch is re-declared and then locked. A human on either crown keeps
// the war negotiable, the Ottoman warlock's own precedent (invasions.nut warlockCandidate).
// The latch lifts with the crown itself: applyCilliRegency clears it before the handover.
local function cilliWarlock(c, turn) {
    local h = faction(c, "hungary")
    if (h == null || h.status != 0) return
    local k = faction(c, "croatia")
    if (k == null || k.status != 0) return
    local st = cw()
    if ("cilliWarlock" in st && st.cilliWarlock) return     // latched: the flag is the saved state
    local human = false
    try { human = h.isPlayerControlled || k.isPlayerControlled } catch (_e) {}
    if (!human) {
        try { human = h.id == ::game.localFactionId() || k.id == ::game.localFactionId() } catch (_e) {}
    }
    if (human) return
    local atWar = false
    try { atWar = c.checkStance(::Enum.DiplomaticRelation.war, h, k) } catch (_e) {}
    if (!atWar) {
        // peaced away before the latch ever burned: the civil war is re-declared, then locked
        try { c.setStance(::Enum.DiplomaticRelation.war, h, k) } catch (_e) {}
        try { c.setStance(::Enum.DiplomaticRelation.war, k, h) } catch (_e) {}
        log("warlock: a peace slipped the latch - the Cilli war is re-declared")
    }
    local ok = true
    try { c.setForeverWar(h, k, true) } catch (_e) { ok = false }
    try { c.setForeverWar(k, h, true) } catch (_e) { ok = false }
    if (ok) {
        st.cilliWarlock <- true
        log("warlock: the Cilli war is locked - no peace while both houses stand")
    }
}

// the Frankopan question's drumbeat: weighed once a round, at the crown's own turn,
// so the random timing is per round and not per faction turn. The answer is graded
// by the king's own authority - see the Frankopan question block above
local function frankopanWatch(c, f, turn) {
    if (f.name != "hungary") return
    if (counter(c, PREFIX + "frankopans") > 0) return
    local st = cw()
    if (st.phase != "kingdom") return
    if (!condHolds("I_CharacterExists Matyas_Hunyadi1")) return
    local h = faction(c, "hungary")
    local fr = faction(c, "frankopans")
    if (h == null || h.status != 0) return
    if (fr == null || fr.status != 0) {
        c.setEventCounter(PREFIX + "frankopans", 1)
        log("frankopans: the banate is gone, the question is moot")
        return
    }
    // a refusal stands for its rounds: the crown waits before asking again
    local retry = counter(c, PREFIX + "frankopans_retry")
    if (retry > 0 && turn - retry < FRANKO_RETRY) return
    local bound = false
    try { bound = c.checkStance(::Enum.DiplomaticRelation.suzerain, fr, h) } catch (_e) {}
    if (bound) {
        // a sworn banate stays armed for the upgrade: once the king's authority grows
        // to the annexation grade, the vassal house is absorbed outright. A player's
        // own sworn realm is never annexed out from under him; any other binding
        // (an engine-made protectorate) settles the question where it stands
        if (("frankopanBanate" in st) && st.frankopanBanate) {
            if (localName() != "frankopans" && matyasAuthority(c) >= FRANKO_AUTH_ANNEX) {
                c.setEventCounter(PREFIX + "frankopans", 1)
                frankopanAnnexation(c)
                return
            }
            return          // sworn and standing: the question stays armed, quietly
        }
        c.setEventCounter(PREFIX + "frankopans", 1)
        log("frankopans: the banate is already the crown's")
        return
    }
    local d = null
    try { d = c.diplomacyWith(h.id, fr.id) } catch (_e) {}
    if (d != null && d.state >= 600) return     // at war: the question waits for the peace
    if (math.rand() % 100 >= FRANKO_FIRE_CHANCE) return
    local auth = matyasAuthority(c)
    if (localName() == "frankopans") {
        ask(c, "frankopan_fealty", "The Frankopan Question",
            "The crown of St Stephen is settled on Matthias Hunyadi, and his envoys come to Senj: the king offers the banate his protection - land and law kept, tribute and arms owed to Buda, the banate to bear the crown's name for it. The king's authority stands at " + auth + ". Swear fealty?",
            ["frankopans"], turn)
        log("frankopans: the crown's offer reaches Senj (turn " + turn + ", authority " + auth + ")")
        return
    }
    // the banate's answer, graded by the king's own authority: a commanding king is
    // not refused, a weak one is not sworn to
    if (auth >= FRANKO_AUTH_ANNEX) {
        c.setEventCounter(PREFIX + "frankopans", 1)
        frankopanAnnexation(c)
    }
    else if (auth >= FRANKO_AUTH_BANATE) {
        // no done flag: the bound branch above stays armed for the upgrade
        frankopanBanate(c)
    }
    else {
        // no done flag: the crown asks again once its patience returns
        frankopanRefusal(c, turn)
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
//
// HOTSEAT RULING (Paul, 2026-12-16): "remove the Kosovo script from the hotseat
// and start with the historical result." In a hotseat the opening beat is theatre
// nobody asked for - a camera pan, hidden UI, a message to click and a scripted
// battle re-enacted at every campaign start, and in an all-AI hotseat a popup
// standing open on a seat the relay has to nurse. When the campaign is a hotseat,
// kosovoStart resolves the beat AT ONCE to the historical October 1448 result
// instead: the crusading host is destroyed on the field, Murad stands victorious,
// the regent falls (ottoman-local: remade as Janos_Hunyadi2, the old PostBattle
// branch; hungary-local: captivity, then the ransom's own historical default).
// No camera, no popup, no engage, no UI hide - and no dependence on module load
// order vs the ai_bridge seat flip.

local function hotseatCampaign() {
    try { return (::game.options.hotseatMode() != 0) } catch (_e) { return false }
}

local function kosovoHistorical(c, ln, turn) {
    // destroy a labelled character's stack - the crusading host dies on the
    // field; the Army.unitCount write destroys units from the tail through the
    // same path Unit.kill uses - then hand the character back for his fate
    local function crushStack(label) {
        local rec = null
        try { rec = c.findCharacterByLabel(label) } catch (_e) { return null }
        if (rec == null || !rec.valid || rec.deathType != 0) return null
        local ch = null
        try { ch = rec.character } catch (_e) { return null }
        if (ch == null || !ch.valid) return null
        local a = null
        try { a = ch.army } catch (_e) {}
        if (a != null && a.valid && a.unitCount > 0) {
            try { a.unitCount = 0 } catch (_e) { log("kosovo: hotseat - stack crush refused for " + label) }
        }
        return ch
    }

    c.setEventCounter("BATTLE_OF_KOSOVO", 1)
    c.setEventCounter(PREFIX + "kosovo", 1)

    if (ln == "ottoman") {
        // the regent must leave his tile BEFORE the respawn: his starting
        // stack stands exactly where Janos_Hunyadi2 appears (descr_strat
        // x 253 y 292), and spawnArmy refuses a tile that still holds a
        // second army object. Off-map frees the tile at once (the module's
        // own parking mechanism); the kill after it frees the record at
        // the sweep, exactly as the old PostBattle flow did.
        if (crushStack("Janos_Hunyadi1") != null && condHolds("I_CharacterExists Janos_Hunyadi1")) {
            cmd(c, "send_character_off_map", "Janos_Hunyadi1")
            cmd(c, "kill_character", "DET_NATURAL Janos_Hunyadi1")
        }
        local rec2 = null
        try { rec2 = c.findCharacterByLabel("Janos_Hunyadi2") } catch (_e) {}
        if (rec2 == null || !rec2.valid) {
            if (spawnArmy(c, HUNYADI_RESPAWN) == null) return false   // refused: caller defers a retry
            foreach (anc in HUNYADI_ANCS) giveAnc("Janos_Hunyadi2", anc)
        }
        log("kosovo: hotseat - resolved to the historical result at once (Hunyadi remade as Janos_Hunyadi2)")
        c.setEventCounter(STAGE, 0)
    }
    else {
        if (condHolds("I_CharacterExists Murad_II1")) {
            cmd(c, "send_character_off_map", "Murad_II1")
            if (spawnArmy(c, MURAD_RESPAWN) == null) return false     // refused: caller defers a retry
        }
        if (crushStack("Janos_Hunyadi1") != null && condHolds("I_CharacterExists Janos_Hunyadi1")) {
            cmd(c, "send_character_off_map", "Janos_Hunyadi1")
            local st = cw()
            st.hunyadi = "captive"
            st.authority = st.authority - 5
            // The ransom OFFER stays - it is the hungary player's decision, not
            // theatre (Paul, 2026-12-16). A human hungary answers the
            // Brankovic event; an AI hungary resolves it by the ask's own
            // historical default (ransomed) once its patience runs out.
            ask(c, "hunyadi_captive", "Hunyadi Captured",
                "After the disaster on the field of Kosovo, Janos Hunyadi has fallen into the hands of Djuradj Brankovic. The despot of Serbia offers to release the regent for a ransom of 8000 florins.",
                ["hungary"], turn)
            c.setEventCounter(STAGE, 3)
            log("kosovo: hotseat - the historical result at once (host destroyed, regent captive, ransom offered)")
            return true                                   // stage 3 pending: resolvePending owns it from here
        }
        else log("kosovo: hotseat - Hunyadi not found, the beat is marked done")
        c.setEventCounter(STAGE, 0)
    }
    return true
}

local function kosovoStart(c, f, turn) {
    if (f.id != ::game.localFactionId()) return
    local ln = localName()
    if (ln != "ottoman" && ln != "hungary") return
    if (counter(c, PREFIX + "kosovo") > 0) return
    if (counter(c, STAGE) > 0) return
    // opening beat only (October 1448, turns 0-2): a mid-campaign switch into
    // ottoman or hungary must not stage Kosovo decades late. The old script
    // latched this by terminating at the campaign's first local turn whenever
    // ottoman/hungary stood AI; here the latch is temporal instead.
    if (turn > 2) return

    // the hotseat ruling above: no theatre, the historical result at once
    if (hotseatCampaign()) {
        if (kosovoHistorical(c, ln, turn)) return
        // a spawn was refused (a tile still occupied): the resolve retries at
        // the next faction turn starts through kosovoQuietResolve
        c.setEventCounter(STAGE, 4)
        c.setEventCounter("hcw_kosovo_tries", 0)
        log("kosovo: hotseat - a spawn was refused, the resolve is deferred to the next turns")
        return
    }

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
    c.setEventCounter("hcw_kosovo_askturn", turn)   // the watchdog's clock, popup or not

    if (shown) {
        c.setEventCounter(STAGE, 1)
    }
    else {
        // popups suppressed: no message to close, engage at once
        cmd(c, "engage_armies", ln == "ottoman" ? "Janos_Hunyadi1, Murad_II1" : "Murad_II1, Janos_Hunyadi1")
        c.setEventCounter(STAGE, 2)
    }
    log("kosovo: opening beat staged for the " + ln + " campaign (turn " + turn + ")")
}

// stage 4: a hotseat quiet resolve whose spawn was refused (the tile still
// held another army object) retries here at each faction turn start. The
// engine sweep may clear the blocker, or the local hand may have changed -
// after a few tries the beat is abandoned rather than looping forever.
local function kosovoQuietResolve(c, turn) {
    if (counter(c, STAGE) != 4) return
    local ln = localName()
    if (ln != "ottoman" && ln != "hungary") {
        log("kosovo: hotseat quiet resolve - the local hand changed, abandoned")
        c.setEventCounter(STAGE, 0)
        return
    }
    local tries = counter(c, "hcw_kosovo_tries") + 1
    c.setEventCounter("hcw_kosovo_tries", tries)
    if (kosovoHistorical(c, ln, turn)) return          // resolved: the stage is now 0 or 3
    if (tries >= 12) {
        log("kosovo: hotseat quiet resolve gave up after " + tries + " tries")
        c.setEventCounter(STAGE, 0)
    }
    else log("kosovo: hotseat - spawn refused again, retrying")
}

local function kosovoWatchdog(c, turn) {
    // the beat darkened the UI on the promise that PostBattle would light it again.
    // When the message is lost (stage 1) or the engage never brings a battle
    // (stage 2), that promise dies with the stage - so the UI comes back here
    // instead of staying hidden for the rest of the campaign.
    if (counter(c, STAGE) != 1 && counter(c, STAGE) != 2) return
    if (turn - counter(c, "hcw_kosovo_askturn") <= PATIENCE) return
    if (counter(c, STAGE) == 1)
        log("kosovo: no message closed in time, the beat is abandoned")
    else
        log("kosovo: no battle came of the engage, the beat is abandoned")
    cmd(c, "show_ui", "")
    c.setEventCounter(STAGE, 0)
}

local function kosovoOutcome(c) {
    local ln = localName()
    cmd(c, "show_ui", "")

    // The old monitor's 'I_WonBattle ottoman', natively. The engage was Murad_II1 vs
    // Janos_Hunyadi1, so the ottoman side won exactly when Murad's stack survived the
    // battle and Janos's did not: a hungarian victory destroys Murad's stack, a withdrawal
    // leaves both alive. Read BEFORE the blocks below move anyone off map.
    local function stackAlive(label) {
        local rec = null
        try { rec = c.findCharacterByLabel(label) } catch (_e) {}
        if (rec == null || !rec.valid || rec.deathType != 0) return false
        local ch = null
        try { ch = rec.character } catch (_e) {}
        if (ch == null || !ch.valid) return false
        local a = null
        try { a = ch.army } catch (_e) {}
        return a != null && a.valid && a.unitCount > 0
    }
    local ottomanWon = stackAlive("Murad_II1") && !stackAlive("Janos_Hunyadi1")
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
        if (ottomanWon && condHolds("I_CharacterExists Janos_Hunyadi1")) {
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
        if (st.cilliRegent) {
            // the house holds the regency: the throne stands empty, the regency does not
            raise(c, {
                name = "THE_EMPTY_THRONE",
                title = "The Empty Throne",
                body = "Ladislaus V is dead without an heir. The regent of Cilli holds the realm for the house; the throne stands empty, the regency does not.",
                factions = ["croatia"],
            }, false)
            log("custody: the king is dead, the Cilli regent holds the realm")
        }
        else if (condHolds("I_CharacterExists Matyas_Hunyadi1")) {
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

// ---- the AI-side crown purchase (new, 9 Dec 2026) --------------------------------------------------
// The crown question is a player ask for hungary (the offer above) and austria (the
// turn-48 sale). For an AI hungary the old turn-56 fixed-date ancillary transfer in
// historical_heroes.nut settled it; that entry is retired and the deal now works for
// the AI the way it works for a player, rolled instead of scheduled: from 1462 (turn
// 56, the talks that closed at Wiener Neustadt in 1463) on, at hungary's own turn
// start, Matthias presses Frederick once per turn with a chance that grows every
// turn - 10% at turn 56, +5 points per turn, certain by turn 74 (1467). The roll
// rides the saved math.rand() stream, so it replays identically from a reload. The
// landed deal mirrors the hungary player's: 8000 florins to austria, the Holy Crown
// to Buda, the kingdom phase, and the Cilli table settles with it.

local AI_CROWN_TURN = 56                  // 1462, the talks before Wiener Neustadt

local function aiCrownWatch(c, f, turn) {
    if (f.name != "hungary") return       // hungary's diplomacy, hungary's own turn
    if (counter(c, PREFIX + "ai_crown") > 0) return
    // a save that already ran the old fixed-date transfer keeps its crown settled
    if (counter(c, "hh_done_turn56") > 0) {
        c.setEventCounter(PREFIX + "ai_crown", 1)
        return
    }
    local ln = localName()
    if (ln == "hungary" || ln == "austria") return   // played hands settle the crown themselves
    if (turn < AI_CROWN_TURN) return
    local st = cw()
    if (st.phase != "kingdom" && !condHolds("I_EventCounter Hungarian_King_coronation > 0")) return
    if (!condHolds("I_CharacterExists Matyas_Hunyadi1")) return
    if (!condHolds("I_CharacterExists Friedrich_Habsburg1")) return

    local chance = 10 + 5 * (turn - AI_CROWN_TURN)
    if (chance > 100) chance = 100
    if (math.rand() % 100 >= chance) return

    c.setEventCounter(PREFIX + "ai_crown", 1)
    cmd(c, "add_money", "hungary -8000")
    cmd(c, "add_money", "austria 8000")
    con("remove_ancillary", "Friedrich_Habsburg1 crown_of_saint_stephen")
    giveAnc("Matyas_Hunyadi1", "crown_of_saint_stephen")
    st.phase = "kingdom"
    st.authority = st.authority + 5
    cilliInheritance(c)   // the count's lands settle at the same table
    raise(c, {
        name = "HUNGARIAN_CROWN",
        title = "The Holy Crown",
        body = "Matthias Corvinus has bought the Holy Crown of Saint Stephen from Frederick of Habsburg for 8000 florins. The king is crowned with the realm's own crown at Buda.",
        factions = null,      // the chronicle reaches whoever plays now
    }, false)
    log("ai crown: the Holy Crown lands in Buda (turn " + turn + ", the press stood at " + chance + "%)")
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
                    "Sibiu", "Kronstadt", "Chilia"]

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
        // 2026-12-08 trim: the rising once handed Talafus a 14-unit second army on top
        // of his descr_strat stack. The Brethren are a problem for hungary as occupiers
        // of the wealthy mining towns, not as invaders, so the reinforcement is now a
        // token retinue of three units.
        con("create_unit", "Jan_Talafus1, Lesser Knights, num 1, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Talafus1, Bohemian Macemen, num 1, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Talafus1, Hussite Pavise Crossbowmen, num 1, exp 1, arm 0, wep 0")

        // the old two-step walk of Jiskra into the Upper Hungarian hills
        con("move_character", "Jan_Jiskra1 225, 414")
        con("move_character", "Jan_Jiskra1 228, 407")
        // 2026-12-08 trim: token retinue of three units, was a 15-unit second army
        con("create_unit", "Jan_Jiskra1, Lesser Knights, num 1, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Jiskra1, Bohemian Flailmen, num 1, exp 1, arm 0, wep 0")
        con("create_unit", "Jan_Jiskra1, Hussite Pavise Crossbowmen, num 1, exp 1, arm 0, wep 0")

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
    if (op.op == "army") {
        spawnArmy(c, op)
    }
    else if (op.op == "unit") {
        if (!::game.runScriptCommand("create_unit", op.args))
            log("black army: create_unit refused - " + op.args)
    }
    else if (op.op == "console") {
        con(op.cmd, op.args)
    }
    else if (op.op == "cmd") {
        if (op.via == "console")
            con(op.cmd, op.args)
        else
            cmd(c, op.cmd, op.args)
    }
    else {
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
        if (ln != "ottoman" && ln != "hungary") {
            // the local hand changed while the popup stood open: abandon the
            // beat rather than engage it from a third party's perspective
            cmd(c, "show_ui", "")
            c.setEventCounter(STAGE, 0)
            log("kosovo: local hand changed before the message closed, the beat is abandoned")
            return
        }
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
        kosovoQuietResolve(c, turn)
        hussiteRising(c, turn)
        jiskraAbsorption(c, turn)
        cilliWatch(c, turn)
        cilliRegencyWatch(c, turn)
        cilliWarlock(c, turn)
        frankopanWatch(c, f, turn)
        blackArmyTurn(c, f, turn)
        historicDeaths(c, turn)
        crownOffers(c, turn)
        aiCrownWatch(c, f, turn)
        baronialRebellion(c, f, turn)
        custodyBeats(c, turn)
        stampHungary(c)
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// the engine may rebuild display names around map load and reload: restamp
::events.on("campaignMapLoaded", function() { // 2026-12-11 hook passes no args (was function(ev); ev unused)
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
        // 2026-12-14 phase guard: restarting a campaign from the menu re-enters DataBuild
        // while this handler (registered in the previous campaign's script world) stays
        // live, and the trigger fires ~70x during the descr_strat parse, before persistent
        // exists again - each hit raised the out-of-phase guard ("?.hungarianCivilWar",
        // 3 log lines apiece). rawin reads the CLEARED game table through the stock
        // table delegate, silently, where any normal member read (or `in`) would raise.
        // Initial leaders are covered by the campaignMapLoaded restamp; skip.
        if (!::game.rawin("campaign")) return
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
        if (st.cilliRegent) println("  the Cilli regent holds the crown of Hungary")
        else if (st.cilliWarSeen) println("  the house has fought the Hunyadi regime, the claim stands")
        if (("frankopanBanate" in st) && st.frankopanBanate)
            println("  the banate is sworn: the Banate of Croatia (king's authority " + matyasAuthority(c) + ")")
        println("  kosovo stage " + counter(c, STAGE) + " (0 idle, 1 popup, 2 engaged, 3 ransom pending)")
        foreach (a in ASKS) {
            if (counter(c, PENDING + a.key) > 0)
                println("  pending ask " + a.key + " (" + a.name + "), raised at turn " + counter(c, ASKTURN + a.key))
        }
        foreach (k in ["kosovo", "hussites_hun", "hussites_ai", "baronial", "crown", "crown2",
                       "death_hunyadi", "death_laszlo", "death_matthias", "jiskra", "cilli",
                       "cilli_regency", "frankopans"]) {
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
// The Frankopan banate (agreed design, partly delivered): the suzerainty question
// above settles the banate's fate, graded by the king's authority - annexation, the
// sworn Banate of Croatia, or refusal; what remains is the office layer - frankopans
// loyal to the Hunyadi regency, keyed to a banate office ancillary - and the Kingdom
// of Croatia unlock, gated on the crown vacancy after 1457 and on beating the Cilli
// league and Venice.
//
// The Hungarian election (agreed design): extend elective_succession.nut with a
// hungary method (the diet of 1458) so an AI or player vacancy after the king's
// death draws Matthias instead of falling to the barons.

println("hungarian civil war: ready (kosovo, ransom, custody, titles, crown, deaths, baronial, hussites, black army, jiskra, cilli, regency, frankopans)")

