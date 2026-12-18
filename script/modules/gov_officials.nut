// Hired officials for the centralised government (Paul's ruling 12 Dec 2026).
//
// With a settlement raised to gov_core (the third centralization tier), an official can be hired
// to take its governor's seat: a non-family general of the Enum.CharacterType.general kind, a
// captain-general with his own retinue, standing for the hired officials and their followings
// that a centralised state plants in its provinces. This keeps units explicitly named "royal"
// or "ducal" guard out of the recruitment pools: a leader's retinue never becomes a recruitable
// general (the EDU gates do the same on their side: only pools that cannot stack with the
// landmark/palace general sources remain).
//
// The retinue is AoR-driven (Paul): the choice is drawn from the settlement's OWN recruitment
// options, so an official rides in with whatever the land can field - a Stradiot bodyguard where
// Stradiots are hired, heavy infantry where the city trains men-at-arms. Three kinds are offered
// (heavy cavalry, light cavalry, heavy infantry), the priciest per kind; mercenaries, agents and
// general-unit bodyguards never qualify. No cap on how many may serve; one hire per city every
// COOLDOWN turns, 3000 florins flat.
//
// Player: a Hire Official chip sits inside the engine's own empty-governor frame on the
// settlement scroll (own_settlement_governor_info_panel, settlement_info_pieces.cpp 2587; the
// chip anchors to that element when it resolves, and falls back to the scroll's corner). Clicking
// opens a retinue box: choose the retinue, Confirm, and the official spawns on a free tile by the
// town and walks in (client_ruler's pattern) to take the governorship.
//
// AI: mirrored on FactionTurnStart - one hire per turn, hc then hi then lc, same cost and
// cooldown, only with a treasury reserve to spare.
//
// The view is ui/gov_officials.nut (registered through ::uiTools, like the reform chip).
// Lives at <mod>/script/modules/gov_officials.nut.

const GOV = "government"
const CORE = "gov_core"       // the centralised tier whose officials are hired
const COST = 3000             // florins, flat (Paul's ruling)
const COOLDOWN = 12           // turns between two hires in the same city (Paul: no cap, cooldown only)
const AI_RESERVE = 2          // an AI hirer keeps this many times the cost beyond the hire

local persistent = require("game.persistent")
local math = require("math")   //2026-12-12 the border_raids/elective_succession idiom: math.* needs the require
if (!("govOfficials" in persistent))
    persistent.govOfficials <- { last = {} }
local cooldowns = persistent.govOfficials        // settlement name -> turn of the last hire

local function turn() {
    local c = null
    try {
        c = ::game.campaign()
    }
    catch (_e) {}
    return c == null ? -1 : c.turnNumber
}

// findValidTileNear can answer a sea tile next to a port; walk the rings around the town for a
// passable land tile instead (client_ruler's search, verbatim).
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

// label nobody holds; the engine ignores a spawn under a label that already exists, so walk the
// suffixes (client_ruler's clientLabel, without its one-client cap: officials may follow officials)
local function freeLabel(s) {
    local camp = null
    try {
        camp = ::game.campaign()
    }
    catch (_e) {}
    if (camp == null)
        return "official_" + s.name
    local root = "official_" + s.name   //2026-12-12 base is a reserved word in Squirrel - renamed
    for (local n = 0; n < 50; n++) {
        local label = n == 0 ? root : root + "_" + n
        if (camp.findCharacterByLabel(label) == null)
            return label
    }
    return root
}

local KINDS = [
    ["hc", "Heavy cavalry"],
    ["lc", "Light cavalry"],
    ["hi", "Heavy infantry"],
]

// The retinues an official could bring: the settlement's own recruitment (AoR), the priciest unit
// of each kind. Paul's rule: general_unit bodyguards never enter this pool - the leader's
// household keeps to its own channels - and neither do mercenaries or agents.
local function retinueOptions(s) {
    // 2026-12-15 ghost-settlement guard (CTD report-Miszel-16764, campaign 7 turn 0):
    // a settlement can sit in a faction's list with a NULL faction pointer; the engine's
    // recruitment row builder (recruitmentOption -> queue_card_get -> rebel_remapped_
    // faction_type_get, settlement.cpp:254) dereferences it and takes the game down -
    // Squirrel try/catch cannot catch a native access violation. owner reads null safely
    // (refTo is noexcept on a null guest_ptr), so screen the ghost out here. The engine-side
    // null guard is prepared in m2tw-2022; this script guard is the no-rebuild stopgap.
    local ow = null
    try { ow = s.owner } catch (_e) { return [] }
    if (ow == null || !ow.valid) return []
    local best = {}
    local summary = null
    try {
        summary = s.recruitmentOptions()
    }
    catch (_e) {
        return []
    }
    if (summary == null || summary.count == null)
        return []
    for (local i = 0; i < summary.count; i++) {
        local it = null
        try {
            it = s.recruitmentOption(i)
        }
        catch (_e) {
            continue
        }
        if (it == null)
            continue
        if (it.isMercenary || it.frozen)
            continue
        local ut = it.unitType
        if (ut == null || !ut.valid)
            continue
        local isGen = false
        try {
            isGen = ut.generalUnit
        }
        catch (_e) {}
        if (isGen)
            continue
        local kind = null
        if (ut.category == ::Enum.UnitCategory.cavalry) {
            if (ut.unitClass == ::Enum.UnitClass.heavy)
                kind = "hc"
            else if (ut.unitClass == ::Enum.UnitClass.light || ut.unitClass == ::Enum.UnitClass.missile)
                kind = "lc"
        }
        else if (ut.category == ::Enum.UnitCategory.infantry && ut.unitClass == ::Enum.UnitClass.heavy)
            kind = "hi"
        if (kind == null)
            continue
        local name = ""
        try {
            name = ut.name
        }
        catch (_e) {
            continue
        }
        if (name == "")
            continue
        local cost = it.cost != null ? it.cost : 0
        if (!(kind in best))
            best[kind] <- { name = name, cost = cost }
        else if (cost > best[kind].cost)
            best[kind] = { name = name, cost = cost }
    }
    local out = []
    local n = 0
    foreach (k in KINDS)
        if (k[0] in best) {
            out.append({ idx = n, kind = k[0], label = k[1], name = best[k[0]].name, cost = best[k[0]].cost })
            n++
        }
    return out
}

// The seat is open for an official only under the centralised government and with nobody governing.
local function seatOpen(s) {
    local b = s.buildingOfChain(GOV)
    if (b == null || !b.valid || b.levelName != CORE)
        return false
    local gov = s.governor
    return gov == null || !gov.valid
}

// Spawn the official with his retinue, charge the purse, stamp the cooldown. Refused spawns are
// refunded; the label walk keeps every official addressable. Returns true when he is on the map.
local function hireOfficial(f, s, pick, why) {
    local t = turn()
    if (s.name in cooldowns.last && t - cooldowns.last[s.name] < COOLDOWN)
        return false
    if (f.money < COST)
        return false
    local idx = ::units.indexOf(pick.name)
    if (idx < 0) {
        println("gov officials: unknown retinue unit " + pick.name)
        return false
    }
    local tile = landTileNear(s)
    if (tile == null) {
        println("gov officials: no free land tile near " + s.name)
        return false
    }
    f.money = f.money - COST
    local army = f.spawnArmy("", "", ::Enum.CharacterType.general, freeLabel(s), "", tile.x, tile.y,
                             32 + (math.rand() % 18), false, -1, idx, 1, 0, 0, -1)   //2026-12-12 math.rand(): the campaign-seeded RNG (bare rand() does not exist here)
    if (army == null || army.leader == null) {
        f.money = f.money + COST       // a refused spawn costs nothing
        println("gov officials: spawn refused at " + s.name + " (" + why + ")")
        return false
    }
    try {
        army.leader.moveTo(s.tileX, s.tileY)   // walks into the town and takes the governorship
    }
    catch (_x) {}
    if (s.name in cooldowns.last)
        cooldowns.last[s.name] = t
    else
        cooldowns.last[s.name] <- t
    println("gov officials: " + f.name + " hired an official with " + pick.label + " [" + pick.name
            + "] at " + s.name + " for " + COST + " (" + why + ")")
    return true
}

// ---- the button controller ---------------------------------------------------------------------------

class GovOfficials {
    shownFor = null       // the settlement the box belongs to
    pick = false          // the retinue box is open
    retinue = -1          // the picked retinue's idx into frame().options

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
            this.retinue = -1
            return null
        }
        if (s.name != this.shownFor) {
            this.shownFor = s.name
            this.pick = false
            this.retinue = -1
        }
        // the regime panel still owes this city its first picks and covers the whole scroll: step aside
        try {
            if ("EX" in getroottable() && "regimeChoice" in ::EX && ::EX.regimeChoice.frame() != null)
                return null
        }
        catch (_e) {}
        if (!seatOpen(s))
            return null
        local e = ::ui.element("own_settlement_info_scroll")
        if (e == null || !e.valid)
            return null
        local f = s.owner
        local t = turn()
        local cd = 0
        if (s.name in cooldowns.last) {
            cd = COOLDOWN - (t - cooldowns.last[s.name])
            if (cd < 0)
                cd = 0
        }
        local options = retinueOptions(s)
        local allowed = cd <= 0 && options.len() > 0 && f.money >= COST
        local reason = ""
        if (cd > 0)
            reason = "An official was hired here too recently: the next may be hired in " + cd
                   + " turn" + (cd == 1 ? "" : "s") + "."
        else if (options.len() == 0)
            reason = "No retinue can be raised here right now - officials follow what the land can field."
        else if (f.money < COST)
            reason = "An official and his retinue cost " + COST + " florins; the treasury cannot afford it."
        local tip = allowed
            ? ("Hire an appointed official - a hired captain-general - for this city. He arrives with his own\n"
               + "retinue, drawn from what this region fields, walks in and takes the governor's seat.\n"
               + "Cost " + COST + " florins; one hire per city every " + COOLDOWN + " turns.")
            : reason
        // the chip anchors inside the engine's own governor frame when the element resolves
        local p = null
        try {
            p = ::ui.element("own_settlement_governor_info_panel")
        }
        catch (_e) {}
        local hasPanel = p != null && p.valid
        local st = {
            x = e.screenX, y = e.screenY, w = e.screenWidth, h = e.screenHeight,
            city = s.displayName,
            px = hasPanel ? p.screenX : e.screenX + e.screenWidth - 320,
            py = hasPanel ? p.screenY : e.screenY + 96,
            pw = hasPanel ? p.screenWidth : 300,
            ph = hasPanel ? p.screenHeight : 72,
            options = options, cost = COST, cooldown = COOLDOWN, cd = cd,
            allowed = allowed, pick = this.pick, retinue = this.retinue, tip = tip
        }
        st.key <- st.x + "," + st.y + "," + st.w + "," + st.h + "|" + s.name + "|" + st.px + "," + st.py
                + "|" + allowed + "|" + this.pick + "|" + this.retinue + "|" + f.money + "|" + cd
                + "|" + options.len()
        return st
    }

    function open() {
        // open the retinue box; re-check the seat, the chip is only drawn when it is empty
        local s = this.current()
        if (s == null || !seatOpen(s))
            return
        this.retinue = 0          // the first retinue is preselected
        this.pick = true
    }

    function pickRetinue(i) {
        this.retinue = i
    }

    function later() {
        this.pick = false
    }

    function confirm() {
        local s = this.current()
        this.pick = false
        if (s == null)
            return
        local options = retinueOptions(s)
        if (this.retinue < 0 || this.retinue >= options.len())
            return
        hireOfficial(s.owner, s, options[this.retinue], "the button")
    }
}

local govOfficials = GovOfficials()
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.govOfficials <- govOfficials

// ---- AI: the mirrored hire, one city per turn ---------------------------------------------------------

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null || f.name == "slave" || f.isPlayerControlled)
            return
        if (f.money < COST * AI_RESERVE)
            return
        for (local i = 0; i < f.settlementCount; i++) {
            local s = f.settlement(i)
            if (s == null || !s.valid)
                continue
            if (!seatOpen(s))
                continue
            // the AI's preference: a heavy cavalry retinue, then heavy infantry, then light cavalry
            local options = retinueOptions(s)
            local pick = null
            foreach (o in options)
                if (o.kind == "hc") {
                    pick = o
                    break
                }
            if (pick == null)
                foreach (o in options)
                    if (o.kind == "hi") {
                        pick = o
                        break
                    }
            if (pick == null && options.len() > 0)
                pick = options[0]
            if (pick == null)
                continue
            if (hireOfficial(f, s, pick, "AI sweep"))
                break                  // one hire per turn, like a ruler's attention
        }
    }
    catch (err) {
        println("gov officials: AI sweep FAILED - " + err)
    }
})

// ---- the view -------------------------------------------------------------------------------------------

if (!("uiTools" in getroottable()))
    ::uiTools <- {}
::uiTools.govOfficials <- { module = "ui.gov_officials", ctl = govOfficials }
try {
    require("game.ui").hud.keepScene(true)
}
catch (e) {
    println("gov officials: overlay scene could not be kept - " + e)
}

println("gov officials: ready")
