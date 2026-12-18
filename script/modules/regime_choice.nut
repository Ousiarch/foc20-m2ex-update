// Regime choice (government overhaul, one-chain trim 6 Dec 2026).
//
// One government chain, one slot per settlement (t0 root -> gov_basic | 8 basic regimes ->
// variants -> gov_resident -> gov_regional -> gov_core). A settlement holds either a state tier
// or an urban regime, never both.
//
// 2026-12-13 cyprus pass (Paul): gov_basic is the military occupation root (evening ruling: display
// name "Transition"). 2026-12-15 (Paul): the occupation itself must bite - happiness bonus cut from
// +7 (matched the state tier, so a conquered town felt no disorder at all) to +2, five pips under
// every fork branch. Every capture replaces the government with it (see
// occupy() at the bottom): +2 happiness (EDB) and every chain outside the government fork locked
// while it stands. The panel then offers the fork - the regime picks of the faction's preset, or
// integration straight into gov_resident - and the pick replaces the root, lifting the lock. The
// prelate's see is no longer a pick anywhere (pre-placed sees keep working through RETAINED_SEATS).
//
// Player: when the settlement scroll of one of your own settlements opens and that settlement lacks
// a government level or (town and up) a countryside regime, a panel over the scroll offers the fork
// in ONE round (2026-12-15, Paul: "there should be no 2 rounds. Transition is the root - it gets
// generated automatically on settlement taking"): in one Government list, the resident
// administration (gov_resident - a governor), the basic regimes of the faction's type (feudals
// charter their towns - no sworn commune), plus the
// countryside branch. The occupation root (gov_basic, Transition) is never a pick: a capture
// generates it by itself (occupy() at the bottom), an ungoverned settlement spawns the chosen fork
// level straight from empty, an occupied one has its root moved to the pick. At the faction capital the top tier (gov_core, Core administration) can be
// founded outright instead of climbing the ladder. Confirm
// spawns the chosen level, free; picking nothing founds nothing (use "Later" to defer). Later steps
// are not panel actions: a commune upgrades to the capitoli variant in the scroll (12 Dec 2026:
// subjugation is retired, its gate reads hidden_resource non-existent), any regime integrates to
// gov_resident in the scroll (a governor must sit) or reforms straight into it by ruler's authority
// through the Reform button (modules/gov_reform.nut, 12 Dec 2026), and the state ladder climbs to
// gov_regional and gov_core. Only options whose EDB build guard the
// settlement satisfies are offered (Settlement.canConstruct), so tradition, faith, own-core and
// frontier gates all apply. "Later" hides the panel until the scroll is reopened.
//
// AI: start positions are seeded in descr_strat (gen/seed_strat.py). When an AI faction takes a settlement,
// its type preset (below) is applied at once; a yearly sweep fills anything still missing.
//
// The view is ui/regime_choice.nut (registered through ::uiTools, like the transplant toolbar).
// Lives at <mod>/script/modules/regime_choice.nut.

const GOV = "government"
const URBAN = "government"     // urban regime merged into the government chain (6 Dec 2026): same tree, one slot
const RURAL = "rural_estates"
const SCROLL = "own_settlement_info_scroll"

// True spring per the campaign calendar (turn % 4 == 3); the engine's campaign().season is
// misreported (0 on 3 of every 4 rounds; see winter_season.nut).
local SPRING_TURN = 3

// basic regimes in display order (the panel's only picks): [level, short label]
// the capitoli variant and integration (gov_resident) are manual upgrades; subjugation is retired
// (12 Dec 2026, gov_reform.nut owns centralization now)
local URBAN_FIRST = [
    ["sworn_commune", "Negotiated town"], // 2026-12-15 franchise fold (Paul): ONE negotiated town for every tradition - covenant (islamic) and assize (latin maritime) are its culture variants in the EDB now, both levels retired
    ["lord_retain", "Retained lord"],
    ["bey_retain", "Bey lordship"], // 2026-12-13 cyprus pass (Paul): renamed from "Retained bey"; the card reads Bey Lordship (Retained)
    ["march_retain", "Frontier lordship"], // 2026-12-13 cyprus pass (Paul): aligned with the card's Frontier Lordship (Retained)
    // 2026-12-13 cyprus pass (Paul): prelate_retain is no longer a first pick - the level stays in
    // the chain for the pre-placed sees only (RETAINED_SEATS still honors them); no new sees are founded
    ["order_commandery", "Hospitaller commandery"], // 2026-12-11 Corycos commandery: gated to hospitaller_knights_chapter_house regions, cyprus/rhodes only
]
local RURAL_FIRST = [
    ["iqta", "Iqta"], // 2026-12-12 iqta cadastre: revocable service tenure for the nine, listed ahead of the grants
    ["grant1", "Military grants"],
    ["grant_hereditary", "Hereditary fief"], // 2026-12-12 the two fief kinds (Paul): service grants above, the hereditary fief below
    ["burgess_tenure", "Burgess tenure"], // 2026-12-13 cyprus pass (Paul): hereditary burgher countryside under the Cour de Bourgeois; EDB-gated to the Latin East states, so it shows for them only
    ["colonisation", "Colonisation"],
    ["peasants", "Free peasant land"],
    ["domain1", "Crown land"],
]
// 2026-12-12 magnate_fiefs is NOT a first pick (Paul): it is the decay form of the demesne and the
// grants (rural_decay.nut) plus a few pre-built starts (descr_strat), never a fresh build
local RETAINED_SEATS = { lord_retain = 1, bey_retain = 1, march_retain = 1, order_commandery = 1, order_grand_commandery = 1 } // 2026-12-12 a commandery holds its land like a retained seat: no countryside regime under it (Paul's ruling) // 2026-12-18 prelate_retain cut (Paul, Item 107): the level died; sees re-seated in descr_strat
// 2026-12-12 Paul: commanderies are castle houses - a town hall never hosts the Order. allowed()
// reads this for the panel, the AI presets and every other script pick; the EDB `castle` token
// on the two level headers locks the manual scroll path the same way.
// 2026-12-12 Paul (evening): lordships and frontier lords are castle houses too, just like the
// commandery - and the charter regimes (the sworn commune and the free town) are city houses:
// charters are urban, a town never hosts a march. The EDB settlement-type tokens match.
local CASTLE_ONLY = { order_commandery = 1, order_grand_commandery = 1, lord_retain = 1, march_retain = 1 }
local CITY_ONLY = { sworn_commune = 1 } // 2026-12-15 franchise fold (Paul): charter_free_town is state-branch t2 now (an upgrade from gov_resident, never a panel pick)
local TAHRIR = { ottoman = 1 }
// 2026-12-12 iqta cadastre: the nine service-tenure states get iqta, never a first outright grant
local IQTA_POWERS = { mamluks = 1, karaman = 1, aydin = 1, alaiye = 1, ramadanids = 1, dulkadirs = 1, bitlis = 1, qara_qoyunlu = 1, aq_qoyunlu = 1 }
// 2026-12-12 the fief kinds (Paul): service grants and hereditary fiefs are both first picks. The
// service grants' EDB gate offers them to the revocable-tenure states; the hereditary fief is the
// universal feudal form - every fief-holding state may choose it (the service states too: the crown
// keeps the summons with service grants, the blood keeps the land with hereditary ones). Barred as
// first picks: the nine iqta powers (iqta is their tenure, never a first outright grant) and the
// steppe/desert nomads, who hold no fiefs at all.
local NO_FIEF_FIRST = { tatars = 1, horde = 1, touggourt = 1, dabbab = 1, al_fadl = 1, banu_uqba = 1, awlad_sulaym = 1, hawwara = 1, al_mughamis = 1 }

// ---- AI presets by faction type (same as gen/seed_strat.py, which seeds the start positions) ------------
local TYPE = {}
foreach (t, fs in {
    SUL = ["ottoman", "mamluks", "hafsids", "bejaia"],
    BEY = ["karaman", "aydin", "alaiye", "dulkadirs", "ramadanids", "bitlis", "qara_qoyunlu", "aq_qoyunlu"],
    NOM = ["tatars", "horde", "touggourt", "dabbab", "al_fadl", "banu_uqba", "awlad_sulaym", "hawwara", "al_mughamis"],
    NOC = ["circassia"],
    BYZ = ["byzantium", "trebizond", "georgia", "samtskhe"],
    FEU = ["hungary", "poland", "croatia", "bosnia", "sava", "serbia", "wallachia", "moldova", "bohemia", "bratrici",
           "austria", "tyrol", "freiburg", "france", "burgundy", "savoy", "anjou", "bavaria", "landshut", "wurttemberg",
           "trinacria", "kiev", "epirus", "acciaiuoli", "archipelago", "gattilusi", "frankopans", "cyprus"],
    SIG = ["milan", "ferrara", "papal_states"],
    REP = ["venice", "genoa", "ragusa", "florence", "siena"],
    CONF = ["switzerland", "albania"],
    ORD = ["rhodes"]
})
    foreach (f in fs)
        TYPE[f] <- t
// basic regime candidates outside the state ladder, first one the settlement allows wins
local URBAN_PRESET = {
    // 2026-12-15 franchise fold (Paul): covenant_council/assize_burgesses presets now point at the folded negotiated town (sworn_commune); charter_free_town is state-branch t2, so it leaves the fork presets (the crown reaches the royal town through the resident officer, not the panel)
    SUL = ["sworn_commune", "bey_retain", "lord_retain"], BEY = ["sworn_commune", "bey_retain", "lord_retain"],
    NOM = ["sworn_commune", "bey_retain", "lord_retain"], NOC = ["bey_retain", "lord_retain"],
    FEU = ["order_commandery", "lord_retain", "bey_retain"], // 2026-12-11 commandery first: the gate makes it Corycos-only for cyprus; 2026-12-13 bey lordship appended (Paul): the EDB bey gate is regional now (trad_islamic/trad_steppe), so feudals confirming bey-land houses see it (cyprus at Silfike); 2026-12-15 charter_free_town removed (franchise fold: royal towns are state-branch t2 now)
    SIG = ["sworn_commune", "lord_retain"],
    REP = ["sworn_commune", "lord_retain"],
    BYZ = ["lord_retain", "bey_retain"], CONF = ["sworn_commune", "lord_retain"], ORD = ["order_commandery", "sworn_commune", "bey_retain"] // 2026-12-11 the Order takes its own houses first; 2026-12-13 bey lordship for BYZ/ORD too (Paul: trebizond and the hospitallers may confirm bey-land houses, region-gated) ; prelate_retain removed from every preset (13 Dec); 2026-12-15 franchise fold: charter out of CONF (state-branch t2), assize folded into the negotiated town for ORD
}
local RURAL_PRESET = {
    SUL = "peasants", BEY = "grant1", NOM = "grant1", NOC = "grant1", FEU = "grant1", SIG = "peasants", REP = "peasants",
    BYZ = "grant1", CONF = "peasants", ORD = "grant1"
}

// ---- building database lookups (cached) -----------------------------------------------------------
local types = {}
local levelIdx = {}        // level name -> [chain, index]
local function chainType(name) {
    if (!(name in types)) {
        types[name] <- ::buildings.byName(name)
        local bt = types[name]
        if (bt != null)
            for (local i = 0; i < ::buildings.levelCount(bt); i++)
                levelIdx[::buildings.levelName(::buildings.level(bt, i))] <- [name, i]
    }
    return types[name]
}
foreach (c in [GOV, URBAN, RURAL])
    chainType(c)

// countryside regime from town up (settlement_min of every first level): a static EDB value,
// read once. needs() used to resolve it per call - per settlement, in the yearly sweep and on
// every settlement-scroll frame.
local RURAL_LEVEL = 1
try {
    // levelOf is declared further down, so resolve estate_survey's level inline here
    if ("estate_survey" in levelIdx) {
        local es = levelIdx["estate_survey"]
        RURAL_LEVEL = ::buildings.levelMinSettlement(::buildings.level(types[es[0]], es[1]))
    }
}
catch (_e) {}

local function levelOf(name) {
    if (!(name in levelIdx))
        return null
    local e = levelIdx[name]
    return ::buildings.level(types[e[0]], e[1])
}

// kind: 0 name, 1 description, 2 short description (faction -> culture -> generic text keys)
local function levelText(name, s, kind) {
    local lv = levelOf(name)
    if (lv == null)
        return kind == 0 ? name : ""
    try {
        local t = ::buildings.levelText(lv, s.owner.id, kind)
        if (t != null && t != "")
            return t
    }
    catch (_e) {}
    return kind == 0 ? name : ""
}
local displayName = @(name, s) levelText(name, s, 0)

// The build guard holds here and the settlement is big enough. Upgrade edges are not consulted on purpose:
// the panel skips the first levels.
local function allowed(s, name) {
    if (!(name in levelIdx))
        return false
    // 2026-12-12 Paul: a commandery stands in a castle, never in a town
    if (name in CASTLE_ONLY && !s.isCastle)
        return false
    // 2026-12-12 Paul: a charter stands in a city, never in a castle
    if (name in CITY_ONLY && s.isCastle)
        return false
    local e = levelIdx[name]
    local bt = types[e[0]]
    try {
        if (s.level < ::buildings.levelMinSettlement(::buildings.level(bt, e[1])))
            return false
        return s.canConstruct(bt, e[1])
    }
    catch (err) {
        println("regime choice: canConstruct(" + name + ") - " + err)
        return false
    }
}

local function has(s, chain) {
    return s.buildingOfChain(chain) != null
}

// A retained seat (a *_retain level) holds the land for its lord: no countryside regime while it
// stands (v6 12.2), except the Ottoman bey whose tahrir surveys anyway. One rule for needs() and
// ruralBlocked(), so the panel and the option list can never disagree.
local function retainedHolds(s, lv) {
    if (lv == null || (!(lv in RETAINED_SEATS) && lv.indexof("_retain") == null))
        return false
    return !(s.owner.name in TAHRIR && lv.indexof("bey_") == 0)
}

local function needs(s) {
    local seat = s.buildingOfChain(URBAN)
    local lv = seat != null ? seat.levelName : null
    return {
        gov = !has(s, GOV)
        // 2026-12-13 cyprus pass (Paul): a captured settlement stands occupied at gov_basic; the fork
        // (the regime picks, or state integration) is offered from there until a pick replaces it
        occupied = lv == "gov_basic"
        urban = !has(s, URBAN) || lv == "gov_basic"
        // 2026-12-12 Paul: while a retained lord holds the land his seat IS the countryside
        // decision, so the panel must not reappear every time the city is opened.
        rural = !has(s, RURAL) && s.level >= RURAL_LEVEL
              && !retainedHolds(s, lv)
    }
}

// the player sees the regime menu of their faction type, not all 8 basics (Paul's ruling 6 Dec 2026):
// feudals charter their towns, communes belong to Italy, Germany and the confederations, etc.
local function presetOf(f) {
    return (f != null && f.name in TYPE) ? TYPE[f.name] : "FEU"
}
local function presetHas(t, level) {
    local cands = (t in URBAN_PRESET) ? URBAN_PRESET[t] : ["lord_retain"]
    // no array.find in this Squirrel build (see 0827 channel file)
    foreach (c in cands)
        if (c == level)
            return true
    return false
}

local function urbanOptions(s) {
    local t = presetOf(s.owner)
    local out = []
    foreach (o in URBAN_FIRST)
        if (presetHas(t, o[0]) && allowed(s, o[0]))
            out.append({ level = o[0], label = o[1], name = displayName(o[0], s), desc = levelText(o[0], s, 1) })
    return out
}

// the state tiers are explicit picks too, in the same Government list as the regimes; a regime and a
// state tier cannot stack, so the two picks are mutually exclusive in the controller
// 2026-12-15 (Paul: "there should be no 2 rounds. Transition is the root - it gets generated
// automatically on settlement taking. And even if its not there gov script should lead directly to
// a choice between governor, autonomous city or vassal"): gov_basic is never a panel pick - the old
// STATE_FIRST list is gone. The occupation root stands only as what a capture generates (occupy()
// at the bottom); the panel leads straight to the fork.
local STATE_NEXT = [
    ["gov_resident", "State administration"], // the fork's state branch: a governor's administration, offered occupied and ungoverned alike (2026-12-15: one round, no Transition step between)
]
// The faction capital may found the top tier (gov_core) outright (Paul's ruling 6 Dec 2026): no ladder
// climb needed there. Like every panel pick it is spawned by script, so the EDB build guard (which asks
// a resident, non-client, non-corrupt governor for the manual upgrade path) does not apply; the
// settlement must still be at least as large as the level's settlement_min.
local function coreAllowed(s) {
    if (s.owner == null || s.owner.capital == null || s.owner.capital.name != s.name)
        return false
    local lv = levelOf("gov_core")
    if (lv == null)
        return false
    try {
        return s.level >= ::buildings.levelMinSettlement(lv)
    }
    catch (_e) {
        return false
    }
}
local function stateOptions(s) {
    local out = []
    // 2026-12-15 (Paul): one round, one list. The resident administration is offered the same way
    // occupied (gov_basic stands; the pick moves the building's level) and ungoverned (no government
    // at all; the pick spawns it straight from empty, the AI fallback's proven path). Transition is
    // never offered. The manual scroll path still asks a governor (gov_resident's EDB guard); the
    // panel pick bypasses it, so the option is always shown.
    foreach (o in STATE_NEXT)
        out.append({ level = o[0], label = o[1], name = displayName(o[0], s), desc = levelText(o[0], s, 1) })
    if (coreAllowed(s))
        out.append({ level = "gov_core", label = "Core administration", name = displayName("gov_core", s), desc = levelText("gov_core", s, 1) })
    return out
}

// A retained lord's seat blocks the land survey (v6 12.2); the Ottoman tahrir is not blocked by a bey.
local function ruralBlocked(s, urbanPick) {
    local current = s.buildingOfChain(URBAN)
    local lv = urbanPick != null ? urbanPick : (current != null ? current.levelName : null)
    return retainedHolds(s, lv)
}

local function ruralOptions(s, urbanPick) {
    if (ruralBlocked(s, urbanPick))
        return []
    local out = []
    foreach (o in RURAL_FIRST) {
        // 2026-12-12 iqta cadastre: the nine service-tenure states are offered iqta, not grant1
        // (2026-12-12 archetype collapse: the old rollback edges are gone - the only way back up
        // is the Fief Reform button into the Cadastre, then the cadastre's rebuild edges)
        if (o[0] == "grant1" && s.owner.name in IQTA_POWERS)
            continue
        // 2026-12-12 the hereditary fief: every fief-holding state's pick, never the nine's or the nomads'
        if (o[0] == "grant_hereditary" && ((s.owner.name in IQTA_POWERS) || (s.owner.name in NO_FIEF_FIRST)))
            continue
        if (allowed(s, o[0]))
            out.append({ level = o[0], label = o[1], name = displayName(o[0], s), desc = levelText(o[0], s, 1) })
    }
    return out
}

// True while the chain has an item in the construction queue. Changing or creating a building of a
// chain the queue still references leaves the queue item pointing at the old building, which the
// engine and the AI builder then reject (settlement_construction.cpp 2421).
local function queued(s, chain) {
    for (local i = 0; i < s.constructionQueueCount; i++) {
        local q = s.queuedConstruction(i)
        if (q != null && q.chainName == chain)
            return true
    }
    return false
}

local function spawn(s, name) {
    if ((name in levelIdx) && queued(s, levelIdx[name][0])) {
        println("regime choice: " + name + " skipped at " + s.name + " (chain already queued)")
        return false
    }
    local b = s.createBuilding(name)
    if (b == null)
        println("regime choice: createBuilding(" + name + ") refused at " + s.name)
    return b != null
}

local function clientCheck(s) {
    try {
        if ("EX" in getroottable() && "clientRuler" in ::EX)
            ::EX.clientRuler.check(s.owner, s, "seat chosen")
    }
    catch (e) {
        println("regime choice: client ruler - " + e)
    }
}

// 2026-12-13 cyprus pass (Paul): the fork from the occupied root - move the government building's
// level directly (the rural_decay/commandery pattern), which bypasses the EDB requires like every
// panel pick. The queue guard applies: the chain must not move under a queued item.
local function isOccupied(s) {
    local b = s.buildingOfChain(GOV)
    return b != null && b.levelName == "gov_basic"
}
local function setGovLevel(s, name) {
    local b = s.buildingOfChain(GOV)
    if (b == null)
        return false
    if (queued(s, GOV)) {
        println("regime choice: " + name + " skipped at " + s.name + " (government chain queued)")
        return false
    }
    // 2026-12-15 (Paul: the Subasi pick at Qazvin logged done yet the card still read Transition):
    // a Squirrel property write discards the accessor's bool and a stale reference no-ops silently,
    // so a level move is never trusted without a read-back (the ai_bridge GOV idiom).
    b.level = levelIdx[name][1]
    local nb = s.buildingOfChain(GOV)
    if (nb != null && nb.levelName == name)
        return true
    println("regime choice: level write to " + name + " did not stick at " + s.name
            + " (still " + (nb != null ? nb.levelName : "nothing") + ") - recreating")
    // the fallback: tear the chain down and rebuild at the target level - createBuilding is the
    // engine's completion path and cannot silently fail the way a level write can
    // (s.destroyBuilding(chain, refund) - the colony_fate pattern)
    if (nb != null)
        s.destroyBuilding(GOV, false)
    if (spawn(s, name)) {
        println("regime choice: " + s.name + " rebuilt at " + name)
        return true
    }
    println("regime choice: recreate(" + name + ") failed at " + s.name)
    return false
}
local function apply(s, urban, rural, govLevel) {
    local done = []
    // one slot: a regime pick or the state's first tier (the picks are mutually exclusive upstream)
    if (urban != null) {
        if (!has(s, GOV) && spawn(s, urban)) {
            done.append(urban)
            clientCheck(s)
        } else if (has(s, GOV) && isOccupied(s) && setGovLevel(s, urban)) {
            // 2026-12-13 cyprus pass (Paul): confirm the rights, then the fork replaces the occupation
            done.append(urban)
            clientCheck(s)
        }
    } else if (govLevel != null) {
        if (!has(s, GOV) && spawn(s, govLevel))
            done.append(govLevel)
        // 2026-12-15 (Paul): the pick replaces the root in one round - the resident administration,
        // or the core outright at the capital (both ride the hardened level move with its read-back)
        else if (has(s, GOV) && isOccupied(s) && (govLevel == "gov_resident" || govLevel == "gov_core")
                 && setGovLevel(s, govLevel))
            done.append(govLevel)
    }
    if (rural != null && !has(s, RURAL) && spawn(s, rural))
        done.append(rural)
    return done
}

// ---- the panel controller ---------------------------------------------------------------------------
class RegimeChoice {
    shownFor = null       // name of the settlement the picks belong to
    dismissed = null      // settlement name hidden with "Later" while its scroll stays open
    urban = null
    state = null          // the picked state tier (gov_basic) - exclusive with the regime pick
    rural = null
    gov = true
    note = ""

    function current() {
        local sc = null
        try {
            sc = ::ui.settlementScroll()
        }
        catch (_e) {}
        if (sc == null || !sc.valid || sc.settlement == null || !sc.settlement.valid)
            return null
        local s = sc.settlement
        if (s.owner == null || s.owner.id != ::game.localFactionId())
            return null
        return s
    }

    function reset(name) {
        this.shownFor = name
        this.urban = null
        this.state = null
        this.rural = null
        this.gov = true
        this.note = ""
    }

    function pickUrban(level) {
        this.urban = this.urban == level ? null : level
        if (this.urban != null)
            this.state = null          // a regime and a state tier cannot stack
        if (this.rural != null && ruralBlocked(this.current(), this.urban))
            this.rural = null
    }

    function pickState(level) {
        this.state = this.state == level ? null : level
        if (this.state != null)
            this.urban = null          // ... and vice versa
    }

    function pickRural(level) {
        this.rural = this.rural == level ? null : level
    }

    function later() {
        this.dismissed = this.shownFor
    }

    function confirm() {
        local s = this.current()
        if (s == null)
            return
        local n = needs(s)
        local done = apply(s, n.urban ? this.urban : null, n.rural ? this.rural : null,
                           (n.gov || n.occupied) ? this.state : null)
        local txt = ""
        foreach (i, d in done)
            txt += (i > 0 ? ", " : "") + d
        println("regime choice: " + s.name + " <- " + (txt != "" ? txt : "nothing"))
        this.reset(s.name)
    }

    // Everything the view draws, or null when hidden. `key` changes when anything visible does.
    function frame() {
        if (!::stratMap.isLoaded())
            return null
        // 2026-12-13 (Paul: the panels "linger briefly in space" after End Turn): hide the
        // moment the turn can no longer be ended - the native scroll is already closing, and the
        // script frame may not tick again until the AI turns are through.
        local turnOpen = true
        try {
            turnOpen = ::ui.canEndTurn()
        }
        catch (_e) {}
        if (!turnOpen)
            return null
        local s = this.current()
        if (s == null) {
            this.dismissed = null
            this.shownFor = null
            return null
        }
        if (s.name != this.shownFor)
            this.reset(s.name)
        if (this.dismissed == s.name)
            return null
        local n = needs(s)
        if (!n.gov && !n.urban && !n.rural)
            return null
        local e = ::ui.element(SCROLL)
        if (e == null || !e.valid)
            return null
        local uo = n.urban ? urbanOptions(s) : []
        local so = (n.gov || n.occupied) ? stateOptions(s) : []
        // 2026-12-13 (Paul, governor-panel rework): the slots start EMPTY - the player fills each
        // one from its popup; the seal stays dead until every needed slot is filled.
        local ro = n.rural ? ruralOptions(s, this.urban) : []
        // 2026-12-12 (scroll-style panel): the owner's culture folder, so the view can show each
        // option as the engine's own building card ui/<culture>/buildings/#<culture>_<level>.tga.
        // Order = data/descr_cultures.txt.
        local cult = "eastern_european"
        try {
            local ci = s.owner.cultureId
            local CULTS = ["slavic", "southern_european", "northern_european", "mediterranean",
                           "greek", "eastern_european", "middle_eastern", "north_african"]
            if (ci != null && ci >= 0 && ci < CULTS.len())
                cult = CULTS[ci]
        }
        catch (_e) {}
        // 2026-12-12 round 4 (Paul: "as for whitening i meant only the construction part (with
        // building icons), like when city is automanaged"): the native construction grid and queue
        // rects, washed by the view; an element that does not resolve is simply not washed.
        local wash = []
        foreach (id in ["available_construction_options", "construction_queue"]) {
            try {
                local we = ::ui.element(id)
                if (we != null && we.valid && we.screenWidth > 0 && we.screenHeight > 0)
                    wash.append({ x = we.screenX, y = we.screenY, w = we.screenWidth, h = we.screenHeight })
            }
            catch (_e) {}
        }
        // 2026-12-13: the overlay covers the native governor panel ("No governor ..." box)
        local gx = e.screenX
        local gy = e.screenY
        local gw = e.screenWidth
        local gh = 0
        try {
            local ge = ::ui.element("own_settlement_governor_info_panel")
            if (ge != null && ge.valid && ge.screenWidth > 0 && ge.screenHeight > 0) {
                gx = ge.screenX
                gy = ge.screenY
                gw = ge.screenWidth
                gh = ge.screenHeight
            }
        }
        catch (_e) {}
        local citiesDone = !(n.gov || n.urban) || this.urban != null || this.state != null
        local landDone = !n.rural || ro.len() == 0 || this.rural != null
        // 2026-12-13 (Paul): a part decided before shows its building, greyed, in its frame
        local cityHave = null
        local landHave = null
        try {
            if (!(n.gov || n.urban)) {
                local b = s.buildingOfChain(URBAN)
                if (b != null)
                    cityHave = { level = b.levelName, name = displayName(b.levelName, s) }
            }
            if (!n.rural) {
                local b2 = s.buildingOfChain(RURAL)
                if (b2 != null)
                    landHave = { level = b2.levelName, name = displayName(b2.levelName, s) }
            }
        }
        catch (_e) {}
        local st = {
            cityHave = cityHave, landHave = landHave,
            gx = gx, gy = gy, gw = gw, gh = gh,
            iconCult = cult == "north_african" ? "middle_eastern" : cult,
            ready = citiesDone && landDone,
            x = e.screenX, y = e.screenY, w = e.screenWidth, h = e.screenHeight, cult = cult, wash = wash,
            city = s.displayName, gov = n.gov, urbanNeeded = n.urban, ruralNeeded = n.rural,
            urbanOptions = uo, stateOptions = so, ruralOptions = ro,
            urbanPick = this.urban, statePick = this.state, ruralPick = this.rural,
            ruralBlocked = n.rural && ro.len() == 0
        }
        local k = st.x + "," + st.y + "," + st.w + "," + st.h + "|" + gx + "," + gy + "," + gw + "," + gh + "|" + s.name + "|" + wash.len() + "|" + n.gov + n.urban + n.rural
                + "|" + this.urban + "|" + this.state + "|" + this.rural
        foreach (o in uo)
            k += "|" + o.level
        foreach (o in so)
            k += "|" + o.level
        foreach (o in ro)
            k += "|" + o.level
        st.key <- k
        return st
    }
}

local regimeChoice = RegimeChoice()
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.regimeChoice <- regimeChoice

// ---- AI: presets on conquest, plus a yearly sweep for anything still missing ----------------------------
local function aiPreset(f, s) {
    local n = needs(s)
    if (!n.gov && !n.urban && !n.rural)
        return
    local t = (f.name in TYPE) ? TYPE[f.name] : "FEU"
    local urban = null
    if (n.urban) {
        local cands = (t in URBAN_PRESET) ? URBAN_PRESET[t] : ["lord_retain"]
        foreach (c in cands)
            if (allowed(s, c)) {
                urban = c
                break
            }
    }
    local rural = null
    if (n.rural && !ruralBlocked(s, urban)) {
        // 2026-12-12 iqta cadastre: the nine service-tenure states preset to iqta, fall back to peasants
        if (f.name in IQTA_POWERS)
            rural = allowed(s, "iqta") ? "iqta" : (allowed(s, "peasants") ? "peasants" : null)
        else {
            // 2026-12-13 cyprus pass (Paul): burgess tenure at home on the Frankish island (the AI
            // settles Cyprus under its burgesses), military grants abroad - the override sits before
            // the preset exactly like the iqta one for the nine
            if (f.name == "cyprus") {
                local r = ::stratMap.region(s.regionId)
                if (r != null && r.hasHiddenResource("core_frankish") && allowed(s, "burgess_tenure"))
                    rural = "burgess_tenure"
            }
            if (rural == null)
                rural = (t in RURAL_PRESET) ? RURAL_PRESET[t] : "peasants"
            // 2026-12-12 fief fallback: a state that cannot take its preset grant falls to the
            // hereditary fief (never to a service grant), except the nine (iqta) and the nomads
            if (!allowed(s, rural)) {
                if (!(f.name in IQTA_POWERS) && !(f.name in NO_FIEF_FIRST) && allowed(s, "grant_hereditary"))
                    rural = "grant_hereditary"
                else
                    rural = allowed(s, "peasants") ? "peasants" : null
            }
        }
    }
    // 2026-12-13 cyprus pass (Paul): the AI fallback is the stable state root (gov_resident) - the
    // occupation root (gov_basic) now carries the -15 lock and is never a resting state
    local done = apply(s, urban, rural, urban != null ? null : "gov_resident")
    if (done.len() > 0)
        println("regime choice: AI " + f.name + " at " + s.name + " (" + t + ")")
}

local function isAi(f) {
    return f != null && f.name != "slave" && f.id != ::game.localFactionId() && !f.isPlayerControlled
}

// 2026-12-13 cyprus pass (Paul): a captured settlement stands occupied - whatever government was
// there is replaced by the chain's root (gov_basic, Transition): +2 happiness (EDB; cut from +7 on
// 2026-12-15 so the occupation itself brings disorder) and every chain outside the government fork locked (the EDB sweep of 13 Dec 2026).
// The player lifts it through the panel fork; an AI owner applies its preset at once and leaves the
// root the same moment.
local function occupy(s) {
    if (s == null || !s.valid)
        return false
    if (queued(s, GOV)) {
        println("regime choice: occupation skipped at " + s.name + " (government chain queued)")
        return false
    }
    local b = s.buildingOfChain(GOV)
    if (b == null) {
        local nb = s.createBuilding("gov_basic")
        if (nb == null)
            println("regime choice: occupation createBuilding(gov_basic) refused at " + s.name)
        return nb != null
    }
    if (b.levelName == "gov_basic")
        return true
    // 2026-12-15: the demote rides the hardened level move (read-back + recreate), so a capture
    // always leaves the occupation root standing
    return setGovLevel(s, "gov_basic")
}
// a settlement changed hands: occupy it, then the new AI owner applies its preset at once
// (conquest wipes the administration, the lordship and the countryside regime; a commune only drops a level)
local function onTaken(s) {
    if (s == null || !s.valid || s.owner == null)
        return
    occupy(s)
    if (isAi(s.owner))
        aiPreset(s.owner, s)
}

::events.on("OccupySettlement", function(e) {
    try {
        local r = e.regionId != null ? ::stratMap.region(e.regionId) : null
        onTaken(r != null ? r.settlementAt(0) : null)
    }
    catch (err) {
        println("regime choice: OccupySettlement - " + err)
    }
})
::events.on("GiveSettlement", function(e) {
    try {
        onTaken(e.settlement)
    }
    catch (err) {
        println("regime choice: GiveSettlement - " + err)
    }
})
::events.on("GeneralCaptureSettlement", function(e) {
    // 2026-12-13 cyprus pass (Paul): the siege-capture anchor - occupy() is idempotent, so a capture
    // that also fired OccupySettlement is a no-op here
    try {
        local s = null
        if (e.settlement != null && e.settlement.valid)
            s = e.settlement
        else if (e.targetSettlement != null && e.targetSettlement.valid)
            s = e.targetSettlement
        else if (e.regionId != null) {
            local r = ::stratMap.region(e.regionId)
            s = r != null ? r.settlementAt(0) : null
        }
        onTaken(s)
    }
    catch (err) {
        println("regime choice: GeneralCaptureSettlement - " + err)
    }
})

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (!isAi(f))
            return
        local spring = (::game.campaign().turnNumber % 4) == SPRING_TURN
        for (local i = 0; i < f.settlementCount; i++) {
            local s = f.settlement(i)
            if (s == null)
                continue
            // 2026-12-13 cyprus pass (Paul): an AI seat standing occupied forks out the same turn -
            // this also clears the 36 legacy gov_basic starts on a new campaign's first round
            if (isOccupied(s)) {
                aiPreset(f, s)
                continue
            }
            if (spring)
                aiPreset(f, s)
        }
    }
    catch (err) {
        println("regime choice: AI sweep FAILED - " + err)
    }
})

// ---- the view -----------------------------------------------------------------------------------------
if (!("uiTools" in getroottable()))
    ::uiTools <- {}
::uiTools.regimeChoice <- { module = "ui.regime_choice", ctl = regimeChoice }
try {
    require("game.ui").hud.keepScene(true)
}
catch (e) {
    println("regime choice: overlay scene could not be kept - " + e)
}

println("regime choice: ready")

// console handle for the client-ruler spawn hook is in modules/client_ruler.nut (::EX.clientRuler)
