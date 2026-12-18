// The mission framework (2026-12-09, v2: the systemic guild set).
//
// What it replaces: the hardcoded guild mission sections of descr_missions.txt (removed
// 2026-12-09). The engine's mission types are a closed set of C++ classes that pick their
// own targets and cannot be aimed at a named settlement, and the 23-guild payback stacks
// showed their reward line sixteen times over while paying guilds the faction did not hold.
// The whole flavour lives here now, with the historical mission sets to come.
//
// A mission is data plus three hooks, all optional wiring:
//   gate(c, f, m)  can the ask be made now (the guild chain is held, the target exists)
//   pick(c, f, m)  choose and store the target (factor missions store a region id)
//   cond(c, f, m)  is the mission achieved
// Phases, per mission, in saved counters (save-safe): 0 unoffered, 1 asked, 2 active,
// 3 done, 4 closed. A closed mission re-offers after COOLDOWN turns (the guild asks again;
// the pirates do not leave). The scripted_events_disabled kill switch suppresses the asks;
// offers retry. At most ONE ask is raised per turn (popup discipline).
//
// The systemic guild set, one mission per guild of the 22-guild redesign, tailored by kind:
//   industry/fondaco - FACTOR: post a merchant in a foreign region holding the guild's
//                      resource (silk, wool, glass, iron, slaves, paper, gold, tin,
//                      textiles, cotton, alum, silver); the target region is picked at
//                      offer from the live map, so it is always a real, reachable place
//   orders           - FRIAR: take a new priest into the flock (muslim imams are the
//                      priest type); hospitallers - CROSS: send any character on crusade
//   bank             - RESERVE: bring the treasury to the bank's goal once
// Rewards are florins plus guild standing at every settlement the faction holds a seat of
// that guild in (setGuildStanding, the guild_system idiom; guild id via ::EDB).
//
// The native engine never offers missions to AI factions (MISSION_MANAGER::issue_missions
// returns before selection for anything not player-owned); this framework keeps the same
// rule. An AI branch (auto-accept and background reward) slots into watch() if wanted.
//
// Lives at <mod>/script/modules/missions.nut; auto-loads with tsardoms_main.

const PREFIX = "mis_"                // saved counters: mis_<key>_phase, _askturn, ...
const POPUPS_OFF = "scripted_events_disabled"

const PATIENCE = 3                    // turns an unanswered ask waits before it lapses
const COOLDOWN = 24                   // turns after a close before the ask returns
const FROM_TURN = 10                  // earliest offer turn for the systemic set
const TREASURY_GOAL = 20000           // the banks' reserve missions

local RHODES = "rhodes"
local VENICE = "venice"
local GENOA = "genoa"

local CT = ::Enum.CharacterType
local MSL = ::Enum.MissionSuccessLevel

// descr_sm_resources.txt type order (0-based), verified against guild_system's TRADE_SEEDS
// 2026-12-11 wool fold: wool (12) stays defined in descr_sm_resources for index stability, all its
// descr_strat nodes are now sheep (48); the wool factor targets sheep. Sheep's insertion at 48
// shifted every later type +1: dates 50, paper 52, cotton 59, sugar 60, alum 61. silk = 4 added
// (pre-existing omission, the silk factor could never pick a target).
local RES = {
    gold = 0, silver = 1, iron = 2, silk = 4, textiles = 11, sheep = 48, salt = 19, slaves = 24,
    glass = 25, tin = 45, dates = 50, paper = 52, cotton = 59, sugar = 60, alum = 61,
}

// ---- base helpers (the house idioms: epirus_fate, turcoman_hegemony) ------------------------------

local function log(line) {
    println("missions: " + line)
}

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

local function faction(c, name) {
    local f = null
    try { f = c.factionByName(name) } catch (_e) {}
    return (f != null && f.valid) ? f : null
}

local function isHuman(f) {
    return f.isPlayerControlled || f.id == ::game.localFactionId()
}

local function cmd(c, command, args) {
    if (!::game.runScriptCommand(command, args))
        log("script command refused - " + command + " " + args)
}

local function settlementOf(c, name) {
    local s = null
    try { s = c.settlementByName(name) } catch (_e) {}
    return (s != null && s.valid) ? s : null
}

local function ownerName(s) {
    try {
        if (s != null && s.owner != null)
            return s.owner.name
    }
    catch (_e) {}
    return ""
}

// a popup: choice = true for asks (the engine sets <name>_accepted / <name>_declined)
local function raise(c, ev) {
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
    c.raiseEvent(ev.name, ev.title, ev.body, ev.choice, -1, -1, ids)
    return true
}

// the engine's answer counters persist after an ask; a re-offer would read the stale
// answer instantly, so they are wiped before every raise and after every read
local function clearAnswer(c, m) {
    c.setEventCounter(m.event + "_accepted", 0)
    c.setEventCounter(m.event + "_declined", 0)
}

local function phase(c, m) {
    return counter(c, PREFIX + m.key + "_phase")
}

local function setPhase(c, m, v) {
    c.setEventCounter(PREFIX + m.key + "_phase", v)
}

local function candidate(m, name) {
    if (m.factions == null) return true
    foreach (n in m.factions)
        if (n == name) return true
    return false
}

// ---- guild helpers --------------------------------------------------------------------------------

// does this faction hold a seat of the guild (any level of the chain)?
local function holdsChain(f, chain) {
    for (local i = 0; i < f.settlementCount; i++) {
        local s = null
        try { s = f.settlement(i) } catch (_e) {}
        if (s == null || !s.valid) continue
        local b = null
        try { b = s.buildingOfChain(chain) } catch (_e) {}
        if (b != null && b.valid) return true
    }
    return false
}

// add standing for the guild at every seat the faction holds (the guild_system idiom)
local function addStanding(c, f, guild, pts) {
    if (guild == null || pts == 0) return
    local gid = null
    try { gid = ::EDB.getGuildByName(guild) } catch (_e) {}
    if (gid == null) {
        log("standing skipped for " + guild + " (no guild id)")
        return
    }
    for (local i = 0; i < f.settlementCount; i++) {
        local s = null
        try { s = f.settlement(i) } catch (_e) {}
        if (s == null || !s.valid) continue
        local b = null
        try { b = s.buildingOfChain("guild_" + guild) } catch (_e) {}
        if (b == null || !b.valid) continue
        try { s.setGuildStanding(gid, s.getGuildStanding(gid) + pts) } catch (_e) {}
    }
}

// regions holding a resource type, cached once per campaign (resources never move).
// rt may be a single type id or an ARRAY of ids: the ragusan metals entry passes a list
// (silver, gold, iron, tin) and matches any of them; lists are not cached.
local resCache = {}
local function regionsWith(rt) {
    local multi = (typeof rt == "array")
    if (!multi) {
        if (rt in resCache) return resCache[rt]
    }
    local ids = []
    local n = 0
    try { n = ::stratMap.regionCount() } catch (_e) { n = 0 }
    for (local i = 0; i < n; i++) {
        local r = null
        try { r = ::stratMap.region(i) } catch (_e) {}
        if (r == null || !r.valid) continue
        local sea = true
        try { sea = r.isSea } catch (_e) {}
        if (sea) continue
        local has = false
        if (multi) {
            foreach (t in rt) {
                local h = false
                try { h = r.hasResourceType(t) } catch (_e) {}
                if (h) { has = true; break }
            }
        }
        else {
            try { has = r.hasResourceType(rt) } catch (_e) {}
        }
        if (has) ids.append(i)
    }
    if (!multi) resCache[rt] <- ids
    return ids
}

// ---- the condition palette ------------------------------------------------------------------------

// FACTOR: pick the target at offer - the nearest foreign land region with the resource
// 2026-12-13 cyprus pass (Paul): "smart" variants - score every candidate by its Manhattan distance
// to the faction's nearest settlement, so a Cyprus merchant is never sent to Lyon while Candaro
// buys wax next door. First-candidate order stays the tie-break (and the fallback for a faction
// whose settlement tiles cannot be read).
local function pickFactor(c, f, m) {
    local target = -1
    local best = -1
    local tiles = []
    try {
        for (local i = 0; i < f.settlementCount; i++) {
            local s = null
            try { s = f.settlement(i) } catch (_e) {}
            if (s != null && s.valid)
                tiles.append([s.tileX, s.tileY])
        }
    }
    catch (_e) {}
    foreach (rid in regionsWith(m.rt)) {
        local r = null
        try { r = ::stratMap.region(rid) } catch (_e) {}
        if (r == null || !r.valid) continue
        local owner = null
        try { owner = r.faction } catch (_e) {}
        if (owner != null && owner.valid && owner.name == f.name) continue
        local st = null
        try { st = r.settlementAt(0) } catch (_e) {}
        if (st == null || !st.valid) continue
        local d = 0
        if (tiles.len() > 0) {
            d = -1
            foreach (t in tiles) {
                local dx = st.tileX > t[0] ? st.tileX - t[0] : t[0] - st.tileX
                local dy = st.tileY > t[1] ? st.tileY - t[1] : t[1] - st.tileY
                local dd = dx + dy
                if (d < 0 || dd < d)
                    d = dd
            }
        }
        if (best < 0 || d < best) {
            best = d
            target = rid
        }
    }
    if (target < 0) return false
    c.setEventCounter(PREFIX + m.key + "_target", target)
    return true
}

// FACTOR: one of this faction's merchants stands in the target region
local function condFactor(c, f, m) {
    local target = counter(c, PREFIX + m.key + "_target")
    if (target <= 0) return false
    for (local i = 0; i < f.characterCount; i++) {
        local ch = null
        try { ch = f.character(i) } catch (_e) {}
        if (ch == null || !ch.valid) continue
        local merchant = false
        try { merchant = ch.typeId == CT.merchant } catch (_e) {}
        if (!merchant) continue
        local where = -1
        try { where = ch.regionId } catch (_e) {}
        if (where == target) return true
    }
    return false
}

// FRIAR: a new agent of the type since the accept (imams are the priest type)
local function condRecruit(c, f, m) {
    local n = -1
    try { n = f.countCharactersOfType(m.agentType) } catch (_e) {}
    return n > counter(c, PREFIX + m.key + "_base")
}

// RESERVE: the treasury reached the bank's goal
local function condTreasury(c, f, m) {
    local money = -1
    try { money = f.money } catch (_e) {}
    return money >= m.goal
}

// CROSS: any character of the faction has taken the cross
local function condCrusade(c, f, m) {
    for (local i = 0; i < f.characterCount; i++) {
        local ch = null
        try { ch = f.character(i) } catch (_e) {}
        if (ch == null || !ch.valid) continue
        local onCross = false
        try { onCross = ch.crusade != null } catch (_e) {}
        if (onCross) return true
    }
    return false
}

// MONOPOLY: the AcquisitionMission handler set the flag (a successful takeover)
local function condAcquire(c, f, m) {
    return counter(c, PREFIX + m.key + "_flag") > 0
}

// CAPTURE: the faction owns the named settlement (the Djerba kind)
local function condCapture(c, f, m) {
    return ownerName(settlementOf(c, m.settlement)) == f.name
}

// gates
local function gateChain(c, f, m) {
    return holdsChain(f, m.chain)
}

local function gateDjerba(c, f, m) {
    local s = settlementOf(c, m.settlement)
    if (s == null) return false
    return ownerName(s) == m.holder
}

// the Djerba loss: a third hand took the prize while the ask was open
local function loseDjerba(c, f, m) {
    local owner = ownerName(settlementOf(c, m.settlement))
    return owner != m.holder && owner != f.name
}

// ---- the mission set ------------------------------------------------------------------------------

// a factor mission: the guild wants a merchant in a region holding its resource
local function factor(key, ev, chain, guild, rt, reward, pts, askTitle, askLead, askTail, successTitle, successBody) {
    return {
        key = key, event = ev, kind = "factor", quiet = true,
        factions = null, chain = chain, guild = guild, rt = rt,
        fromTurn = FROM_TURN, deadline = 24, reward = reward, standing = pts,
        gate = gateChain, pick = pickFactor, cond = condFactor, lose = null,
        askTitle = askTitle, askLead = askLead, askTail = askTail,
        successTitle = successTitle, successBody = successBody,
    }
}

// a friar mission: the order wants a new priest
local function friar(key, ev, chain, guild, agentType, reward, pts, askTitle, askBody, successTitle, successBody) {
    return {
        key = key, event = ev, kind = "recruit", quiet = true,
        factions = null, chain = chain, guild = guild, agentType = agentType,
        fromTurn = FROM_TURN, deadline = 12, reward = reward, standing = pts,
        gate = gateChain, pick = null, cond = condRecruit, lose = null,
        askTitle = askTitle, askLead = askBody, askTail = "",
        successTitle = successTitle, successBody = successBody,
    }
}

// a reserve mission: the bank wants the treasury at the goal once
local function reserve(key, ev, chain, guild, reward, pts, askTitle, askBody, successTitle, successBody) {
    return {
        key = key, event = ev, kind = "treasury", quiet = true,
        factions = null, chain = chain, guild = guild, goal = TREASURY_GOAL,
        fromTurn = FROM_TURN, deadline = 24, reward = reward, standing = pts,
        gate = gateChain, pick = null, cond = condTreasury, lose = null,
        askTitle = askTitle, askLead = askBody, askTail = "",
        successTitle = successTitle, successBody = successBody,
    }
}

local MISSIONS = [
    // ---- the Djerba commission (the first entry of v1, kept as the capture kind) -----
    {
        key = "djerba", event = "DJERBA_PIRACY", kind = "capture", quiet = false,
        factions = [RHODES, VENICE, GENOA], settlement = "Jirba", holder = "slave",
        fromTurn = 8, deadline = 20, reward = 6000, standing = 0, guild = null,
        gate = gateDjerba, pick = null, cond = condCapture, lose = loseDjerba,
        askTitle = "The corsairs of Djerba",
        askLead = "The pirate nest on Djerba fattens on every Christian hull that dares the narrow sea: " +
            "merchantmen ransomed off Gabes, pilgrims sold in the souks, and the corsairs' galiots out again " +
            "before any fleet can answer. Clear the nest: take the island of Djerba within 20 turns " +
            "and the customs of the freed lanes are yours, 6000 florins from the grateful merchants " +
            "whose goods sail safe again.",
        askTail = "",
        successTitle = "Djerba is cleansed",
        successBody = "The corsairs' nest is broken and the island flies your colours. The lanes south of Sicily " +
            "are open, the merchants' gratitude is counted out in florins, and the Barbary coast knows the " +
            "counter-raid has a name.",
        lostTitle = "Another hand took Djerba",
        lostBody = "The prize was claimed before your expedition sailed: the corsairs' nest has fallen to " +
            "another flag. The window is closed; the merchants will thank someone else.",
    },
    // ---- industry: the factor missions -----------------------------------------------
    factor("silk", "FACTOR_SILK", "guild_silk", "silk_guild", RES.silk, 2000, 40,
        "The looms ask for silk",
        "The silk weavers' seats stand empty of raw thread and the Levant's caravan roads know where it lies. " +
        "Post a factor of the guild to ",
        ": let him stand where the cocoons are sold and let the bales start west. The guild pays on the first " +
            "honest season's word.",
        "The silk is flowing",
        "A factor of the guild stands in the silk country and the first bales are moving west. The looms of " +
            "Lombardy will not stand empty this season, and the guild remembers who filled them."),
    factor("wool", "FACTOR_WOOL", "guild_wool", "wool_guild", RES.sheep, 2000, 40,
        "The sacks of the wool road",
        "The looms of the cloth towns drink fleeces by the thousand sack, and the buyers abroad pay silver for " +
            "the finished bolt. Send a factor of the wool guild to ",
        ", where the flocks are shorn, and hold the buying season for the guild.",
        "The fleece is bought",
        "A factor of the guild stands in the wool country and the season's clip is the guild's to price. The " +
            "cloth towns will weave and the buyers will pay; the guild's hall grows heavier."),
    factor("glass", "FACTOR_GLASS", "guild_glassmakers", "glassmakers_guild", RES.glass, 2000, 40,
        "Sand and fire for the furnaces",
        "The glassmakers' furnaces want their secret earth, and the master blowers will not bake river sand. " +
            "Send a factor to the glass country of ",
        " and secure the crucibles' cargo: the guild's mirrors and beads sell from Novgorod to Cairo.",
        "The crucibles are full",
        "A factor of the guild stands in the glass country and the furnace earth is moving. The blowers of " +
            "the guild will turn sand into silver, and the guild's lamps will burn at every altar."),
    factor("iron", "FACTOR_IRON", "guild_armourers", "armourers_guild", RES.iron, 2000, 40,
        "Iron for the armourers' shops",
        "The armourers' shops hammer out harness for half of Christendom, and harness begins in the ore pits. " +
            "Post a factor to the iron country of ",
        " and buy the bloom before the rival houses bid it away.",
        "The bloom is bought",
        "A factor of the guild stands in the iron country and the bloom is moving to the guild's forges. The " +
            "shops will hammer, the knights will pay, and the guild's stamp goes on every breastplate."),
    factor("slaves", "FACTOR_SLAVES", "guild_slave_market", "slave_market_guild", RES.slaves, 2000, 40,
        "The barracoons await cargo",
        "The slave markets' barracoons stand half empty and the galleys pay only for full decks. Send a factor " +
            "of the guild to the slaving grounds of ",
        " and hold the season's cargo: the guild's ledgers do not blush, they balance.",
        "The cargo is secured",
        "A factor of the guild stands over the season's cargo and the barracoons are filling. The galleys will " +
            "sail heavy, the buyers will pay, and the guild's cut is counted first."),
    factor("paper", "FACTOR_PAPER", "guild_paper", "paper_guild", RES.paper, 2000, 40,
        "Rags for the paper mills",
        "The printing presses of the age are hungry and the paper mills grind only as fast as rag and reed are " +
            "brought to them. Send a factor of the guild to ",
        " and secure the mills' stuff: no banker, notary or scholar pays less for a clean sheet.",
        "The mills are grinding",
        "A factor of the guild stands in the paper country and the bales of stuff are moving to the mills. " +
            "The presses will run, the ledgers will close, and the guild's watermark goes on every quire."),
    factor("gold", "FACTOR_GOLD", "guild_gold_road", "gold_road_guild", RES.gold, 2500, 40,
        "The gold road's missing mile",
        "The gold road houses move dust and coin from the Sudan to the mints of the west, and the road is only " +
            "as long as the last mile a factor holds. Ride for the gold country of ",
        " and put the guild's mark on the caravan's gold.",
        "The mile is held",
        "A factor of the guild stands in the gold country and the caravans carry the guild's mark. The mints " +
            "will eat, the road will pay its tolls, and the guild's houses grow heavier on the way."),
    factor("tin", "FACTOR_TIN", "guild_bell_foundry", "bell_foundry_guild", RES.tin, 2500, 40,
        "Bell metal for the foundry",
        "A great bell is a quarter copper and three quarters tin, and the foundry's pewterers have run the " +
            "crucibles dry. Send a factor to the tin country of ",
        " and buy the foundry's metal before the potmongers take it all.",
        "The bell metal is bought",
        "A factor of the guild stands in the tin country and the bell metal is moving to the crucibles. The " +
            "next casting will ring over the guild's yard, and the guns will take their share of the pour."),
    factor("textiles", "FACTOR_TEXTILES", "guild_ahi_brotherhood", "ahi_brotherhood_guild", RES.textiles, 2000, 40,
        "The brotherhood's cloth",
        "The ahi brotherhood trades cloth from caravanserai to bazaar and its fütüvvet oath holds the roads " +
            "open. Send a brother with the guild's seal to the cloth country of ",
        " and buy the bales in the guild's name.",
        "The bales are the brotherhood's",
        "A brother of the guild stands in the cloth country and the bales carry its seal. The caravanserai " +
            "will fill, the bazaar will pay, and the brotherhood's oath feeds another mile of road."),
    // ---- orders: the friar missions and the cross -------------------------------------
    friar("franciscans", "FRIAR_FRANCISCANS", "guild_franciscans", "franciscans_guild", CT.priest, 1500, 40,
        "A friar among the poor",
        "The Order of the Lesser Brothers grows by the sermon in the square, not by the bishop's crozier. " +
            "Give the province a new friar of the Franciscans within 12 turns: a preacher for the poor, a " +
            "confessor for the plague-houses, and a name that draws the guild's houses alms.",
        "A friar takes the road",
        "A new friar of the Lesser Brothers walks the province with his knotted rope and his patched robe. " +
            "The poor hear him, the alms flow, and the guild's houses stand that much firmer."),
    friar("dominicans", "FRIAR_DOMINICANS", "guild_dominicans", "dominicans_guild", CT.priest, 1500, 40,
        "A preacher of the true word",
        "The Order of Preachers asks for a brother who can argue a heretic into silence and a university " +
            "into applause. Put a new Dominican into the province within 12 turns: the pulpit is the " +
            "guild's forge and the sermon its hammer.",
        "The pulpit is filled",
        "A new Dominican has taken the pulpit and the province hears the true word argued rather than shouted. " +
            "The guild's chapter stands prouder, and the inquisitor's courtesy is the guild's to enjoy."),
    friar("hesychasts", "FRIAR_HESYCHASTS", "guild_hesychasts", "hesychasts_guild", CT.priest, 1500, 40,
        "A monk of the quiet prayer",
        "The hesychast houses of the Holy Mountain pray the world quiet, one breath at a time, and their " +
            "influence grows one monk at a time. Send the province a new monk of the quiet prayer within " +
            "12 turns: the candle he lights is the guild's standing.",
        "The candle is lit",
        "A new monk of the quiet prayer has settled into the province's cell, and the Jesus prayer rises " +
            "with the dawn smoke. The guild's houses share in the quiet, and the quiet holds."),
    friar("sufis", "FRIAR_SUFIS", "guild_sufis", "sufis_guild", CT.priest, 1500, 40,
        "An imam of the dhikr",
        "The sufi zaviyas keep the dhikr turning and the road-side kitchens of the dervishes fed, and every " +
            "new imam they raise widens the order's circle. Give the province a new imam within 12 turns: " +
            "the lodge's lamp is the guild's standing.",
        "The dhikr widens",
        "A new imam has joined the province's zaviya and the dhikr turns wider than before. The kitchens " +
            "feed the poor, the road is safer for the order's sake, and the guild's seat grows warm."),
    {
        key = "cross", event = "TAKE_THE_CROSS", kind = "crusade", quiet = true,
        factions = null, chain = "guild_hospitallers", guild = "hospitallers_guild",
        fromTurn = FROM_TURN, deadline = 30, reward = 3000, standing = 40,
        gate = gateChain, pick = null, cond = condCrusade, lose = null,
        askTitle = "The Order takes the cross",
        askLead = "The Hospital of Saint John was built on the pilgrim road, and the pilgrim road is a war " +
            "road again. When holy war is called, let a captain of the realm march under the cross: any " +
            "lord of yours who joins a crusade within 30 turns honours the Order, and the Order's " +
            "treasury honours him.",
        askTail = "",
        successTitle = "A captain under the cross",
        successBody = "A lord of the realm marches under the cross, and the Hospital's black banner rides " +
            "with him in spirit if not in silk. The Order's chapter has sent its thanks in counted " +
            "florins, and the guild's standing rises with the dust of the march.",
    },
    // ---- fondaco: the republics' factor missions ---------------------------------------
    factor("cotton", "FACTOR_COTTON", "guild_venetian_fondaco", "venetian_fondaco", RES.cotton, 2000, 50,
        "The fondaco wants cotton",
        "The Venetian fondaco buys the Levant's cotton by the carico and sells it to the looms of the north. " +
            "Post a factor of the fondaco to the cotton country of ",
        " and let the bales carry the Lion's brand.",
        "The cotton is the Lion's",
        "A factor of the fondaco stands in the cotton country and the bales carry the Lion's brand. The " +
            "looms of the north will pay the fondaco's price, and the custodian writes the season into " +
            "his ledger with a satisfied hand."),
    factor("alum", "FACTOR_ALUM", "guild_genoese_fondaco", "genoese_fondaco", RES.alum, 2000, 50,
        "The alum of the dyers",
        "Every bolt of cloth that is not grey is dyed with alum, and the alum of the sea comes from the rock " +
            "the Genoese fondaco claims. Send a factor of the fondaco to the alum country of ",
        " and hold the dyers' salt for the Bank's account.",
        "The dyers' salt is held",
        "A factor of the fondaco stands on the alum rock and the dyers' salt moves on the Bank's galleys. " +
            "The dyers of two continents will pay the fondaco's price, and the fortress keeps what the " +
            "ledger claims."),
    // 2026-12-09 the ragusan mission follows the guild redesign: any of the four metals
    factor("metals", "FACTOR_METALS", "guild_ragusan_fondaco", "ragusan_fondaco", [RES.silver, RES.gold, RES.iron, RES.tin], 2000, 50,
        "The Balkan metal roads",
        "The Ragusan fondaco lives on the inland dig: the silver of Srebrenica, the gold of the mountains, " +
            "the iron of the hills and the tin for the mint's bronze all move on its account, and the road runs " +
            "safe only where a factor of the republic holds it. Ride to the metal country of ",
        " and put the ore on the Sponza's account.",
        "The ore is on the road",
        "A factor of the fondaco stands in the metal country and the ore moves toward the Sponza's vaults. " +
            "The caravans pay their toll, the miners drink the republic's health, and the ledger closes " +
            "the season in good metal."),
    // ---- the banks: the reserve missions ------------------------------------------------
    reserve("fugger", "RESERVE_FUGGER", "guild_fugger_bank", "fugger_bank", 1000, 40,
        "The count's reserve",
        "The house of Fugger lends to kings, and lends only where a reserve stands ready to be counted. " +
            "Let the treasury hold " + TREASURY_GOAL + " florins once within 24 turns, and the factor " +
            "of Augsburg writes the realm into his book of credit.",
        "The book of credit",
        "The treasury has stood at the reserve and the house of Fugger has written its mark beside the " +
            "realm's name. The guild's standing rises with the count, and the count's credit grows " +
            "another digit."),
    reserve("medici", "RESERVE_MEDICI", "guild_medici_bank", "medici_bank", 1000, 40,
        "The deposit the Medici count",
        "A bank that pays the deposits of Tuscany must see a reserve before it talks of discount and " +
            "correspondence. Let the treasury hold " + TREASURY_GOAL + " florins once within 24 turns, " +
            "and the Medici's factor takes his seat at the realm's table.",
        "A seat at the realm's table",
        "The treasury has stood at the reserve and the Medici's factor has taken his seat. The letters of " +
            "credit are drawn, the deposits are safe, and the guild's houses stand behind the crown's " +
            "signature."),
    reserve("san_giorgio", "RESERVE_SAN_GIORGIO", "guild_san_giorgio_bank", "san_giorgio_bank", 1000, 40,
        "The Casa's reserve",
        "The Casa di San Giorgio holds Genoa's debt and her sea-lanes both, and it respects a treasury " +
            "that can be counted twice. Let the treasury hold " + TREASURY_GOAL + " florins once within " +
            "24 turns, and the Casa opens its books to the realm.",
        "The Casa opens its books",
        "The treasury has stood at the reserve and the Casa di San Giorgio has opened its books to the " +
            "realm. The galleys fly the cross of Saint George on easier terms, and the bank's standing " +
            "follows the realm's signature."),
    reserve("boromei", "RESERVE_BOROMEI", "guild_boromei_bank", "boromei_bank", 1000, 40,
        "The Borromei standard",
        "The houses of Milan discount through the Borromei, and the Borromei discount through a reserve " +
            "seen with their own eyes. Let the treasury hold " + TREASURY_GOAL + " florins once within " +
            "24 turns, and the house's factor stands at the realm's door.",
        "The factor stands at the door",
        "The treasury has stood at the reserve and the Borromei factor has taken his place at the realm's " +
            "door. Milan's wool and silk move on the house's paper, and the guild's seat in the city " +
            "grows another story."),
    reserve("imprestiti", "RESERVE_IMPRESTITI", "guild_imprestiti_bank", "imprestiti_bank", 1000, 40,
        "The Monte's reserve",
        "The monte delle imprestiti funds the republic's wars on the credit of its reserve, and it counts " +
            "every ducat twice. Let the treasury hold " + TREASURY_GOAL + " florins once within 24 " +
            "turns, and the monte's managers rate the realm's debt honest.",
        "The realm's debt is honest",
        "The treasury has stood at the reserve and the monte's managers have rated the realm's debt " +
            "honest. The imprestiti's shares sell at a premium, and the guild's hall on the Rialto " +
            "counts the realm a friend."),
]

// ---- the state machine ----------------------------------------------------------------------------

// phase 0: is the mission offerable to this player now? (raises at most one ask per pass)
local function watch(c, m, turn, f) {
    if (turn < m.fromTurn) return false
    if (!m.gate(c, f, m)) return false
    if (m.pick != null && !m.pick(c, f, m)) return false
    if (m.cond != null && m.cond(c, f, m)) {
        setPhase(c, m, 3)              // already achieved: the ask would be an insult
        log(m.key + ": already achieved before any ask, closed with honours")
        return false
    }
    clearAnswer(c, m)
    local targetName = null
    if (m.kind == "factor") {
        local rid = counter(c, PREFIX + m.key + "_target")
        local r = null
        try { r = ::stratMap.region(rid) } catch (_e) {}
        if (r != null && r.valid) targetName = r.displayName
    }
    local body = m.askLead + (targetName != null ? targetName + m.askTail : m.askTail)
    local shown = raise(c, {
        name = m.event,
        title = m.askTitle,
        body = body,
        choice = true,
        factions = [f.name],
    })
    if (!shown) return false
    setPhase(c, m, 1)
    c.setEventCounter(PREFIX + m.key + "_askturn", turn)
    log(m.key + ": offered to " + f.name + " (turn " + turn + ")")
    return true
}

// phase 1: the ask stands; wait for the answer, then act
local function resolvePending(c, m, turn, f) {
    local asked = counter(c, PREFIX + m.key + "_askturn")
    if (counter(c, m.event + "_accepted") > 0 || counter(c, m.event + "_declined") > 0) {
        if (counter(c, m.event + "_accepted") > 0) {
            clearAnswer(c, m)
            setPhase(c, m, 2)
            c.setEventCounter(PREFIX + m.key + "_acceptturn", turn)
            if (m.kind == "recruit") {
                local n = -1
                try { n = f.countCharactersOfType(m.agentType) } catch (_e) {}
                c.setEventCounter(PREFIX + m.key + "_base", n < 0 ? 0 : n)
            }
            log(m.key + ": accepted, the clock runs " + m.deadline + " turns")
        }
        else {
            clearAnswer(c, m)
            setPhase(c, m, 4)          // declined: the ask returns after the cooldown
            c.setEventCounter(PREFIX + m.key + "_askturn", turn)
            log(m.key + ": declined")
        }
        return
    }
    if (turn - asked < PATIENCE) return
    setPhase(c, m, 4)                  // lapsed: same cooldown as a decline
    c.setEventCounter(PREFIX + m.key + "_askturn", turn)
    log(m.key + ": no answer in " + PATIENCE + " turns, lapsed")
}

// phase 2: the mission is on the desk; win, lose, or run out of time
local function active(c, m, turn, f) {
    if (m.cond != null && m.cond(c, f, m)) {
        cmd(c, "add_money", f.name + " " + m.reward)
        addStanding(c, f, m.guild, m.standing)
        raise(c, {
            name = m.event + "_DONE",
            title = m.successTitle,
            body = m.successBody,
            choice = false,
            factions = [f.name],
        })
        setPhase(c, m, 3)
        log(m.key + ": " + f.name + " achieved it, paid " + m.reward +
            (m.standing > 0 ? " and " + m.standing + " guild standing" : ""))
        return
    }
    if (m.lose != null && m.lose(c, f, m)) {
        if (!m.quiet) {
            raise(c, {
                name = m.event + "_LOST",
                title = m.lostTitle,
                body = m.lostBody,
                choice = false,
                factions = [f.name],
            })
        }
        setPhase(c, m, 4)
        c.setEventCounter(PREFIX + m.key + "_askturn", turn)
        log(m.key + ": the window closed")
        return
    }
    if (turn - counter(c, PREFIX + m.key + "_acceptturn") >= m.deadline) {
        if (!m.quiet) {
            raise(c, {
                name = m.event + "_EXPIRED",
                title = "The commission lapses",
                body = "The seasons granted to \"" + m.askTitle + "\" are spent and the work stands undone. " +
                    "The offer is withdrawn; it may be made again when the seasons turn.",
                choice = false,
                factions = [f.name],
            })
        }
        setPhase(c, m, 4)              // expired: the guild asks again after the cooldown
        c.setEventCounter(PREFIX + m.key + "_askturn", turn)
        log(m.key + ": expired, it will be asked again")
    }
}

// phase 4: closed; every mission re-offers after the cooldown if its world still matches
local function closed(c, m, turn) {
    if (turn - counter(c, PREFIX + m.key + "_askturn") < COOLDOWN) return
    setPhase(c, m, 0)
}

// ---- the wire --------------------------------------------------------------------------------------

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev != null ? ev.faction : null
        if (f == null || !f.valid || !isHuman(f)) return
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        local offered = false            // popup discipline: one ask per turn
        foreach (m in MISSIONS) {
            if (!candidate(m, f.name)) continue
            local p = phase(c, m)
            if (p == 0) {
                if (!offered)
                    offered = watch(c, m, turn, f)
            }
            else if (p == 1) resolvePending(c, m, turn, f)
            else if (p == 2) active(c, m, turn, f)
            else if (p == 4) closed(c, m, turn)
        }
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// MONOPOLY: a merchant of the player's completed an acquisition (any rival, any place)
::events.on("AcquisitionMission", function(ev) {
    try {
        local f = ev != null ? ev.faction : null
        if (f == null || !f.valid || !isHuman(f)) return
        local lvl = null
        try { lvl = ev.missionSuccessLevel } catch (_e) {}
        if (lvl == null || lvl == MSL.notSuccessful) return
        local c = ::game.campaign()
        if (c == null) return
        foreach (m in MISSIONS) {
            if (m.kind != "acquire") continue
            if (phase(c, m) != 2) continue
            c.setEventCounter(PREFIX + m.key + "_flag", 1)
            log(m.key + ": a successful acquisition, the flag is up")
        }
    }
    catch (err) {
        log("FAILED (AcquisitionMission) - " + err)
    }
})

println("missions: ready (" + MISSIONS.len() + " in the set: djerba, the 23 systemic guild missions)")
