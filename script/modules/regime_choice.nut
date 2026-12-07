// Regime choice (government overhaul, one-chain trim 6 Dec 2026).
//
// One government chain, one slot per settlement (t0 root -> gov_basic | 8 basic regimes ->
// variants -> gov_resident -> gov_regional -> gov_core). A settlement holds either a state tier
// or an urban regime, never both.
//
// Player: when the settlement scroll of one of your own settlements opens and that settlement lacks
// a government level or (town and up) a countryside regime, a panel over the scroll offers the first
// choice only: in one Government list, the state's first tier (gov_basic, Confirmation of Rights) and
// the basic regimes of the faction's type (feudals charter their towns - no sworn commune), plus the
// countryside branch. At the faction capital the top tier (gov_core, Core administration) can be
// founded outright instead of climbing the ladder. Confirm
// spawns the chosen level, free; picking nothing founds nothing (use "Later" to defer). Later steps
// are manual construction upgrades, not panel actions: a commune upgrades
// to the capitoli variant or to subjugation, any regime upgrades to gov_resident (integration), and
// the state ladder climbs to gov_regional and gov_core. Only options whose EDB build guard the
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
// the variants (sworn_capitoli, subjugated) and integration (gov_resident) are manual upgrades
local URBAN_FIRST = [
    ["sworn_commune", "Sworn commune"],
    ["charter_free_town", "Chartered town"],
    ["covenant_council", "Covenant town"],
    ["assize_burgesses", "Assize court"],
    ["lord_retain", "Retained lord"],
    ["bey_retain", "Retained bey"],
    ["march_retain", "Frontier lord"],
    ["prelate_retain", "Prelate's see"],
]
local RURAL_FIRST = [
    ["grant1", "Military grants"],
    ["colonisation", "Colonisation"],
    ["magnate_fiefs", "Magnate fiefs"],
    ["peasants", "Free peasant land"],
    ["domain1", "Crown land"],
]
local RETAINED_SEATS = { lord_retain = 1, bey_retain = 1, march_retain = 1, prelate_retain = 1 }
local TAHRIR = { ottoman = 1 }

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
    SUL = ["covenant_council", "bey_retain", "lord_retain"], BEY = ["covenant_council", "bey_retain", "lord_retain"],
    NOM = ["covenant_council", "bey_retain", "lord_retain"], NOC = ["bey_retain", "lord_retain"],
    FEU = ["charter_free_town", "lord_retain", "prelate_retain"],
    SIG = ["sworn_commune", "lord_retain", "prelate_retain"],
    REP = ["sworn_commune", "lord_retain", "prelate_retain"],
    BYZ = ["lord_retain", "prelate_retain"], CONF = ["sworn_commune", "charter_free_town", "lord_retain"], ORD = ["assize_burgesses", "prelate_retain"]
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

local function needs(s) {
    return {
        gov = !has(s, GOV)
        urban = !has(s, URBAN)
        rural = !has(s, RURAL) && s.level >= RURAL_LEVEL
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
local STATE_FIRST = [
    ["gov_basic", "State administration"],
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
    foreach (o in STATE_FIRST)
        if (allowed(s, o[0]))
            out.append({ level = o[0], label = o[1], name = displayName(o[0], s), desc = levelText(o[0], s, 1) })
    if (coreAllowed(s))
        out.append({ level = "gov_core", label = "Core administration", name = displayName("gov_core", s), desc = levelText("gov_core", s, 1) })
    return out
}

// A retained lord's seat blocks the land survey (v6 12.2); the Ottoman tahrir is not blocked by a bey.
local function ruralBlocked(s, urbanPick) {
    local current = s.buildingOfChain(URBAN)
    local lv = urbanPick != null ? urbanPick : (current != null ? current.levelName : null)
    if (lv == null || !(lv in RETAINED_SEATS) && lv.indexof("_retain") == null)
        return false
    return !(s.owner.name in TAHRIR && lv.indexof("bey_") == 0)
}

local function ruralOptions(s, urbanPick) {
    if (ruralBlocked(s, urbanPick))
        return []
    local out = []
    foreach (o in RURAL_FIRST)
        if (allowed(s, o[0]))
            out.append({ level = o[0], label = o[1], name = displayName(o[0], s), desc = levelText(o[0], s, 1) })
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

local function apply(s, urban, rural, govLevel) {
    local done = []
    // one slot: a regime pick or the state's first tier (the picks are mutually exclusive upstream)
    if (urban != null) {
        if (!has(s, GOV) && spawn(s, urban)) {
            done.append(urban)
            clientCheck(s)
        }
    } else if (govLevel != null && !has(s, GOV) && spawn(s, govLevel))
        done.append(govLevel)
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
                           n.gov ? this.state : null)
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
        local so = n.gov ? stateOptions(s) : []
        local ro = n.rural ? ruralOptions(s, this.urban) : []
        local st = {
            x = e.screenX, y = e.screenY, w = e.screenWidth, h = e.screenHeight,
            city = s.displayName, gov = n.gov, urbanNeeded = n.urban, ruralNeeded = n.rural,
            urbanOptions = uo, stateOptions = so, ruralOptions = ro,
            urbanPick = this.urban, statePick = this.state, ruralPick = this.rural,
            ruralBlocked = n.rural && ro.len() == 0
        }
        local k = st.x + "," + st.y + "," + st.w + "," + st.h + "|" + s.name + "|" + n.gov + n.urban + n.rural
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
        rural = (t in RURAL_PRESET) ? RURAL_PRESET[t] : "peasants"
        if (!allowed(s, rural))
            rural = allowed(s, "peasants") ? "peasants" : null
    }
    local done = apply(s, urban, rural, urban != null ? null : "gov_basic")
    if (done.len() > 0)
        println("regime choice: AI " + f.name + " at " + s.name + " (" + t + ")")
}

local function isAi(f) {
    return f != null && f.name != "slave" && f.id != ::game.localFactionId() && !f.isPlayerControlled
}

// a settlement changed hands: the new AI owner applies its preset at once (conquest wipes the administration,
// the lordship and the countryside regime; a commune only drops a level)
local function onTaken(s) {
    if (s == null || !s.valid || s.owner == null || !isAi(s.owner))
        return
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

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (!isAi(f) || (::game.campaign().turnNumber % 4) != SPRING_TURN)
            return
        for (local i = 0; i < f.settlementCount; i++) {
            local s = f.settlement(i)
            if (s != null)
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
