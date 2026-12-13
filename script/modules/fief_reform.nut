// Fief reform button (Paul's ruling 12 Dec 2026).
//
// Magnate fiefs are never built by hand: they are the decay form of the demesne and the grants
// (rural_decay.nut) plus a few pre-built starts (descr_strat: Sandomierz, Halicz, Kyiv). What the
// crown alienated, a strong ruler can take back: the Execution of the laws.
//
// This button rides the own-settlement scroll of any magnate crown's town whose countryside is held
// as magnate fiefs. One move, made through the chip: the fiefs are recovered into the Cadastre, the
// re-survey - the single tier from whose EDB edges the land may be re-granted along any path
// (service grants, hereditary fiefs, crown land, free peasants, colonisation), for every magnate
// crown alike (2026-12-12 archetype collapse: the faction-specific targets are gone). The leader
// must be strong enough (Authority >= 6), the Cadastre's EDB cost is charged, and the countryside
// is thrown into turmoil: Settlement.turmoil = 4, the engine's own unrest counter
// (-5% public order per remaining turn, one less each round - about -20% fading over the year).
//
// The chip's tooltip is the whole story: can, with the price and the turmoil warning, or cannot,
// with the actual attribute against the threshold, the empty purse, the busy queue (the button
// always explains itself - same ruling as the gov reform chip). Clicking opens a confirm box;
// Confirm applies the recovery at once.
//
// AI: the same reform, mirrored on FactionTurnStart - an AI ruler strong enough recovers one
// estate per turn, pays the same cost and suffers the same turmoil. The AI sweep also climbs out
// of the other script-only decay forms (alienated domain, life farm) into the Cadastre: the AI has
// no UI to demolish them with (the player's dismantle path is a separate, pending feature).
//
// The view is ui/fief_reform.nut (registered through ::uiTools, like the gov reform chip).
// Lives at <mod>/script/modules/fief_reform.nut.

const RURAL = "rural_estates"
const SCROLL = "own_settlement_info_scroll"
const SEAT = "magnate_fiefs"      // the decayed estate the button recovers
const NEED = 6                    // the ruler Authority threshold (the EDB rollback gates' own)
const TURMOIL_TURNS = 4           // a year of unrest, -5% order per remaining turn
const AI_RESERVE = 3              // an AI reformer keeps this many times the cost in the treasury

// every magnate crown recovers into the same re-survey: the Cadastre is the rebuild hub
local TARGETS = { poland = "cadastre", hungary = "cadastre", kiev = "cadastre", bohemia = "cadastre", byzantium = "cadastre" }

// the decay forms the AI sweep recovers as well (the player will one day demolish these by hand)
local AI_SEATS = { magnate_fiefs = 1, domain_hereditary = 1, farm_malikane = 1 }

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
chainType(RURAL)

local function levelOf(name) {
    if (!(name in levelIdx))
        return null
    local e = levelIdx[name]
    return ::buildings.level(types[e[0]], e[1])
}

// the EDB cost of the Cadastre, the recovery target; a constant fallback for a lookup failure
local function cost(f) {
    local lv = (f.name in TARGETS) ? levelOf(TARGETS[f.name]) : null
    if (lv == null)
        return 2000
    try {
        local c = ::buildings.levelCost(lv)
        if (c != null && c > 0)
            return c
    }
    catch (_e) {}
    return 2000
}

// kind: 0 name (faction -> culture -> generic text keys)
local function levelNameOf(name, s) {
    local lv = levelOf(name)
    if (lv == null)
        return name
    try {
        local t = ::buildings.levelText(lv, s.owner.id, 0)
        if (t != null && t != "")
            return t
    }
    catch (_e) {}
    return name
}

// True while the chain has an item in the construction queue (rural_decay's rule: a level write
// under a queued item of the same chain leaves the queue pointing at the old building).
local function queued(s, chain) {
    for (local i = 0; i < s.constructionQueueCount; i++) {
        local q = s.queuedConstruction(i)
        if (q != null && q.chainName == chain)
            return true
    }
    return false
}

// the ruler's Authority - every magnate crown is measured in it
local function rulerStat(f) {
    local r = f.leader
    if (r == null)
        return 0
    local v = null
    try {
        v = r.authority
    }
    catch (_e) {}
    return v == null ? 0 : v
}

// The settlement's rural estate, when it can be recovered: held as one of the given decay forms by
// a magnate crown. Null when there is nothing to recover.
local function recoverable(s, seats) {
    if (s.owner == null || !(s.owner.name in TARGETS))
        return null
    local b = s.buildingOfChain(RURAL)
    if (b == null || !b.valid || !(b.levelName in seats))
        return null
    if (!(TARGETS[s.owner.name] in levelIdx))
        return null
    return b
}

// the player's chip: magnate fiefs only (the dismantle feature will one day cover the other forms)
local function recoverableChip(s) {
    return recoverable(s, { magnate_fiefs = 1 })
}

// ---- the recovery itself ---------------------------------------------------------------------------
local function applyReform(f, s, b, why) {
    local target = TARGETS[f.name]
    local c = cost(f)
    if (queued(s, RURAL)) {
        println("fief reform: " + s.name + " skipped (" + why + ") - rural chain is queued")
        return false
    }
    if (f.money < c) {
        println("fief reform: " + s.name + " skipped (" + why + ") - cannot afford " + c)
        return false
    }
    f.money = f.money - c
    b.level = levelIdx[target][1]
    // the engine's own unrest counter: -5% public order per remaining turn, one less each round
    local t = s.turmoil
    local turns = (t != null && t > TURMOIL_TURNS) ? t : TURMOIL_TURNS
    s.turmoil = turns
    println("fief reform: " + f.name + " recovered " + s.name + " (" + b.levelName + " -> " + target
            + ", " + why + "): cost " + c + ", turmoil " + turns)
    return true
}

// ---- the button controller -------------------------------------------------------------------------
class FiefReform {
    shownFor = null       // the settlement the confirm box belongs to
    pick = false          // the confirm box is open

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

    // Everything the view draws, or null when hidden. `key` changes when anything visible does.
    function frame() {
        if (!::stratMap.isLoaded())
            return null
        local s = this.current()
        if (s == null) {
            this.shownFor = null
            this.pick = false
            return null
        }
        if (s.name != this.shownFor) {
            this.shownFor = s.name
            this.pick = false
        }
        // the regime panel still owes this city its first picks and covers the whole scroll: step aside
        try {
            if ("EX" in getroottable() && "regimeChoice" in ::EX && ::EX.regimeChoice.frame() != null)
                return null
        }
        catch (_e) {}
        local b = recoverableChip(s)
        if (b == null)
            return null
        local e = ::ui.element(SCROLL)
        if (e == null || !e.valid)
            return null
        local f = s.owner
        local stat = rulerStat(f)
        local target = TARGETS[f.name]
        local c = cost(f)
        local q = queued(s, RURAL)
        local allowed = stat >= NEED && f.money >= c && !q
        local reason = ""
        if (stat < NEED)
            reason = "Your ruler's Authority is " + stat + ", below the " + NEED
                   + " needed: the crown is not strong enough to face the magnates yet."
        else if (f.money < c)
            reason = "The recovery costs " + c + " florins; the treasury cannot afford it."
        else if (q)
            reason = "The rural chain is in the construction queue here; wait for it to finish."
        local tip = allowed
            ? ("Reform: recover the magnates' fiefs into the " + levelNameOf(target, s)
               + " by your ruler's own Authority (" + stat + ", needs " + NEED + "). Cost " + c + " florins.\n"
               + "Warning: the recovery will throw the countryside into turmoil and disorder for "
               + TURMOIL_TURNS + " turns (public order about -" + (TURMOIL_TURNS * 5) + "%, fading).")
            : reason
        local st = {
            x = e.screenX, y = e.screenY, w = e.screenWidth, h = e.screenHeight,
            city = s.displayName, seat = levelNameOf(SEAT, s),
            target = levelNameOf(target, s),
            stat = stat, need = NEED, cost = c,
            turmoil = TURMOIL_TURNS, allowed = allowed, tip = tip, pick = this.pick
        }
        st.key <- st.x + "," + st.y + "," + st.w + "," + st.h + "|" + s.name + "|" + allowed
                + "|" + this.pick + "|" + stat + "|" + f.money
        return st
    }

    function reform() {
        // open the confirm box; the chip is only drawn when a recovery target exists, but re-check
        local s = this.current()
        if (s != null && recoverableChip(s) != null)
            this.pick = true
    }

    function later() {
        this.pick = false
    }

    function confirm() {
        local s = this.current()
        this.pick = false
        if (s == null)
            return
        local b = recoverableChip(s)
        if (b == null)
            return
        applyReform(s.owner, s, b, "the button")
    }
}

local fiefReform = FiefReform()
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.fiefReform <- fiefReform

// ---- AI: the mirrored recovery, one estate per turn -------------------------------------------------
::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null || f.name == "slave" || f.isPlayerControlled)
            return
        if (!(f.name in TARGETS))
            return
        if (rulerStat(f) < NEED)
            return
        local c = cost(f)
        if (f.money < c * AI_RESERVE)
            return
        for (local i = 0; i < f.settlementCount; i++) {
            local s = f.settlement(i)
            if (s == null || !s.valid)
                continue
            local t = s.turmoil
            if (t != null && t > 0)
                continue              // already in disorder: let it settle first
            local b = recoverable(s, AI_SEATS)
            if (b == null)
                continue
            applyReform(f, s, b, "AI sweep")
            break                      // one recovery per turn, like a ruler's attention
        }
    }
    catch (err) {
        println("fief reform: AI sweep FAILED - " + err)
    }
})

// ---- the view -----------------------------------------------------------------------------------------
if (!("uiTools" in getroottable()))
    ::uiTools <- {}
::uiTools.fiefReform <- { module = "ui.fief_reform", ctl = fiefReform }
try {
    require("game.ui").hud.keepScene(true)
}
catch (e) {
    println("fief reform: overlay scene could not be kept - " + e)
}

println("fief reform: ready")
