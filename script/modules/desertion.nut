// Desertion in enemy lands.
//
// The count: the hidden trait FieldFatigue (export_descr_character_traits.txt) on every army leader,
// named general or captain. Its triggers add 1 point for each turn ended in the field in enemy
// lands and take 2 off for each turn ended at home or inside a settlement; one level per point,
// 0..10. Named generals also carry the visible LongInTheField trait, fed by the same triggers.
// The engine stores and saves both, so this script keeps no save data of its own.
//
// This script, at the start of each faction's turn:
//   1. Carries fatigue across leader changes. Every unit remembers its stack's fatigue for the
//      session; a unit that arrives in another stack (merge, split) or a stack that gets a new
//      leader brings its count along, and the leader's trait is raised to the highest one.
//      So swapping generals, merging into a fresh stack or splitting does not reset anything.
//   2. Takes men away from stacks past the grace period, at a rate set by how long they have
//      been out and modified by where they stand, the season, siege, treasury, logistics and
//      mercenaries. A unit that falls below a small remnant leaves altogether.
//   3. Tells the player which of their armies lost men.
//
// Lives at <mod>/script/modules/desertion.nut.
//
// 2026-12-05: two winter fixes.
//   - campaign().season is misreported by the engine (it reads 0 "winter" on 3 of every 4 rounds;
//     see winter_season.nut for the evidence), which made the winter hazard and the WINTER_FACTOR
//     fire almost year-round. Both now use the turn-derived season (isWinter/isSummer below).
//   - Mediterranean-climate tiles (index 0) no longer suffer the winter field hazard: armies on
//     the Aegean and Levant coasts (e.g. around Bodrum) were dying of "the winter" in mild coastal
//     winters. Mountain ground and alpine climates keep the mountain-winter hazard.
//
// 2026-12-06: the deep-debt vector. A faction whose treasury has fallen below -10,000 adds a second
//   desertion vector on top of the regular one, worth 110% of it (so at the same fatigue and
//   ground a deep-in-debt faction loses 2.1x the men of a merely broke one): armies whose pay is
//   years in arrears melt away. It stacks with DEBT_FACTOR and fires under the same conditions as
//   regular desertion (past the grace period, on foreign soil).
//
// 2026-12-07: deep debt also eats armies at home. The arrears vector used to fire only past the
//   fatigue grace on foreign ground, so a bankrupt AI could park its whole host on its own soil and
//   sit out the debt (Albania ran -9k to -12k for decades that way). An AI army standing in its
//   own, allied or military-access land, outside a settlement, now also loses men each turn while
//   the treasury is under DEEP_DEBT_FLOOR: DEEP_DEBT_HOME_RATE, mercenaries at MERCENARY_FACTOR,
//   LogisticalSkill still softens it. AI-only by default (DEEP_DEBT_HOME_AI_ONLY); the const is the
//   real AI rate, so AI_FACTOR does not halve it. Garrisons inside settlements stay exempt.
//
// 2026-12-08: crusade and jihad armies are exempt. An army whose leader is on a crusade or a jihad
//   (Character.isCrusading() is true for both) takes no losses from this script at all: no field
//   desertion, no arrears desertion, no terrain attrition. The cause carries the pay and the
//   convoys; hosts were melting in enemy lands long before they reached the enemy (the Ottoman
//   jihads of the 1453+ campaigns are the case study). The script's own fatigue count pauses while
//   the army is under the cross or the crescent: these turns add no script memory, but the engine
//   trait triggers keep feeding FieldFatigue, so when the crusade or jihad ends the host picks its
//   count back up from the leader's trait - a host three years in the field still comes home tired.

// ---- tuning -------------------------------------------------------------------------------------
const GRACE = 2             // turns in enemy lands before anyone leaves (4 turns = 1 year)
const BASE_RATE = 0.04      // share of a unit's men lost in the first turn past the grace period
const STEP_RATE = 0.02      // added for every further turn
const MAX_RATE = 0.15       // ceiling before modifiers
const REMNANT = 0.15        // a unit below this share of its full size leaves entirely

const NEUTRAL_FACTOR = 0.5  // neutral land; at war, rebel or unowned land counts 1.0; own,
                            // allied and military-access land 0 (the count still runs there)
const MERCENARY_FACTOR = 1.5
const SIEGE_FACTOR = 1.25
const WINTER_FACTOR = 1.5   // true winter only (turn-derived, see isWinter below)
const DEBT_FACTOR = 1.5     // faction treasury below zero
const DEEP_DEBT_FLOOR = -10000 // faction treasury this far in the red: the pay is in arrears
const DEEP_DEBT_VECTOR = 1.10  // additional desertion vector, this share of the regular loss on top
const DEEP_DEBT_HOME_RATE = 0.04     // per turn in own, allied or access land while under DEEP_DEBT_FLOOR
const DEEP_DEBT_HOME_AI_ONLY = true  // player home armies are exempt while this is true
const LOGISTICS_STEP = 0.25 // each LogisticalSkill level takes this much off, down to LOGISTICS_FLOOR
const LOGISTICS_FLOOR = 0.25
const AI_FACTOR = 0.5       // AI factions desert at this share of the player's rate

const FATIGUE_TRAIT = "FieldFatigue"
const VISIBLE_TRAIT = "LongInTheField"
const MAX_LEVEL = 10

// ---- session memory (rebuilt per faction every turn, so it never grows) -------------------------
local unitMemory = {}       // faction id -> { unit key -> { f, army } }
local armyLeaders = {}      // faction id -> { army key -> leader key }
local fallback = {}         // faction id -> { army key -> fatigue } for captains, if traits do not stick
local S = {
    captainTraits = null    // null untested, true works, false does not
}

local function key(o) {
    return o.index + ":" + o.generation
}

local function isNamed(c) {
    return c.typeName == "named character"
}

local function say(line) {
    println("desertion: " + line)
}

// ---- the notice: the desertion section of the one turn-start event message (script/turn_report.nut) ----
local turnReport = require("turn_report")
turnReport.expect("desertion", "Desertion and attrition", 2, "tsardoms_desertion")   // ui/slavic/eventpics/

// ---- the captain self-check ---------------------------------------------------------------------
// The trait is declared for captains ("Characters family, general"); this proves the engine keeps
// points on them. If it does not, captain-led stacks are counted by this script instead, in memory.
local function testCaptainTraits(faction) {
    for (local i = 0; i < faction.armyCount; i++) {
        local a = faction.army(i)
        if (a == null || a.isNavy || a.leader == null || isNamed(a.leader))
            continue
        local r = a.leader.record
        local before = r.traitLevel(FATIGUE_TRAIT)
        if (before >= MAX_LEVEL)
            return
        r.addTraitPoints(FATIGUE_TRAIT, 1)
        local after = r.traitLevel(FATIGUE_TRAIT)
        if (after > before)
            r.addTraitPoints(FATIGUE_TRAIT, -1)
        S.captainTraits = after > before
        say("captain trait check: " + (S.captainTraits ? "traits stick on captains"
            : "traits do NOT stick on captains - their stacks are counted in memory and reset on reload"))
        return
    }
}

// ---- where the army stands ----------------------------------------------------------------------
// 0 own / allied / military access, NEUTRAL_FACTOR neutral, 1 at war, rebel or nobody's.
local function landFactor(faction, army) {
    local owner = ::game.regionOwner(army.regionId)
    if (owner == null)
        return 1.0
    if (owner.id == faction.id)
        return 0.0
    local d = ::game.campaign().diplomacyWith(faction.id, owner.id)
    if (d.hasMilitaryAccess)
        return 0.0
    local state = d.state      // 0 allied, 100 suspicious, 200 neutral, 400 hostile, 600 at war
    if (state <= 0)
        return 0.0
    return state >= 400 ? 1.0 : NEUTRAL_FACTOR
}

// ---- terrain attrition --------------------------------------------------------------------------
// Armies ending a turn in the field on hostile ground lose men to thirst, cold or fever, outside
// their own, allied and military-access land. Rates per turn, before logistics and the AI factor.
const ATTRITION_AT_HOME = false
const DESERT_RATE = 0.03        // sandy or rocky desert climate, any season
const DESERT_SUMMER = 1.5       // extra in summer
const SWAMP_RATE = 0.02         // swamp ground, any season
const SWAMP_SUMMER = 1.5        // fevers in summer
const MOUNTAIN_WINTER_RATE = 0.04   // high or low mountains, or alpine climate, in winter only
const WINTER_FIELD_RATE = 0.015     // any other ground in winter: cold, mud, hunger in the camps
// Longer stays hurt more: the rate grows by ATTRITION_STEP for every turn of field fatigue past the
// first (the same FieldFatigue count desertion uses, so it is saved with the leader), up to
// ATTRITION_MAX times the base rate.
const ATTRITION_STEP = 0.25
const ATTRITION_MAX = 3.0
// Climate indices in descr_climates.txt order (mediterranean 0, sandy_desert 1, rocky_desert 2,
// unused1 3, steppe 4, temperate_deciduous_forest 5, temperate_coniferous_forest 6, unused2 7,
// highland 8, alpine 9, tropical 10, semi_arid 11).
local DESERT_CLIMATES = [1, 2]
local ALPINE_CLIMATES = [9]
local MEDITERRANEAN_CLIMATES = [0]  // mild coastal winters: no WINTER_FIELD_RATE there (see header)
local function inList(list, v) {
    foreach (x in list)
        if (x == v)
            return true
    return false
}

// Turn-derived season (the engine's campaign().season is misreported: 0 on 3 of 4 rounds; see
// winter_season.nut, 2026-12-05). start_date "1448 summer" + timescale 0.25 -> turn 0 = summer,
// 1 = autumn, 2 = winter, 3 = spring. Kept as locals to avoid clashing consts across modules.
local WINTER_TURN = 2
local function isWinter() {
    local c = ::game.campaign()
    return (c != null) ? ((c.turnNumber % 4) == WINTER_TURN) : false
}
local function isSummer() {
    local c = ::game.campaign()
    return (c != null) ? ((c.turnNumber % 4) == 0) : false
}

// { rate, name } for the ground the army stands on, or null.
local function terrainHazard(faction, army) {
    if (army.tileX == null)
        return null
    local t = ::stratMap.tile(army.tileX, army.tileY)
    if (t == null || !t.isLand)
        return null
    local winter = isWinter()
    local summer = isSummer()
    local g = t.groundType
    local G = ::Enum.StrategyGroundType
    if (inList(DESERT_CLIMATES, t.climate))
        return { rate = DESERT_RATE * (summer ? DESERT_SUMMER : 1.0), name = "the desert" }
    if (g == G.swamp)
        return { rate = SWAMP_RATE * (summer ? SWAMP_SUMMER : 1.0), name = "fever in the marshes" }
    if (winter && (g == G.highMountains || g == G.lowMountains || inList(ALPINE_CLIMATES, t.climate)))
        return { rate = MOUNTAIN_WINTER_RATE, name = "the mountain winter" }
    if (winter && !inList(MEDITERRANEAN_CLIMATES, t.climate))
        return { rate = WINTER_FIELD_RATE, name = "the winter" }
    return null
}

// ---- one army -----------------------------------------------------------------------------------
// Returns { men, gone } lost, or null when nothing happened.
local function processArmy(faction, army, newMemory, newLeaders, newFallback, oldMemory, oldLeaders, oldFallback, isLocal) {
    local leader = army.leader
    if (leader == null || army.isNavy || army.inBattle)
        return null
    // 2026-12-08: no losses while on a crusade or a jihad - the cause carries the pay (see header)
    if (leader.isCrusading())
        return null
    local record = leader.record
    local named = isNamed(leader)
    local armyKey = key(army)
    local leaderKey = key(leader)
    local useTrait = named || S.captainTraits != false

    // 1. the count, carried across merges, splits and leader changes
    local level = 0
    if (useTrait) {
        level = record.traitLevel(FATIGUE_TRAIT)
    }
    else {
        local prev = (armyKey in oldFallback) ? oldFallback[armyKey] : 0
        level = (leader.inEnemyTerritory && leader.settlement == null) ? prev + 1 : prev - 2
        level = level < 0 ? 0 : (level > MAX_LEVEL ? MAX_LEVEL : level)
    }
    local leaderChanged = (armyKey in oldLeaders) && oldLeaders[armyKey] != leaderKey

    local units = []
    for (local i = 0; i < army.unitCount; i++) {
        local u = army.unit(i)
        if (u != null)
            units.append(u)
    }
    local f = level
    foreach (u in units) {
        local k = key(u)
        if (!(k in oldMemory))
            continue
        local m = oldMemory[k]
        if ((m.army != armyKey || leaderChanged) && m.f > f)
            f = m.f
    }
    if (f > level) {
        if (useTrait) {
            record.addTraitPoints(FATIGUE_TRAIT, f - level)
            if (named)
                record.addTraitPoints(VISIBLE_TRAIT, f - level)
        }
    }
    if (!useTrait)
        newFallback[armyKey] <- f
    newLeaders[armyKey] <- leaderKey
    foreach (u in units)
        newMemory[key(u)] <- { f = f, army = armyKey }

    // 2. losses: desertion (fatigue past grace, by land) and attrition (hostile ground)
    if (leader.settlement != null)
        return null
    local land = landFactor(faction, army)

    local desert = 0.0      // field desertion: fatigue past grace, on foreign ground
    local homeDesert = 0.0  // arrears desertion: deep debt, on home ground
    local deep = false
    if (f > GRACE && land > 0.0) {
        desert = BASE_RATE + STEP_RATE * (f - GRACE - 1)
        desert = desert > MAX_RATE ? MAX_RATE : desert
        desert *= land
        if (army.siege != null)
            desert *= SIEGE_FACTOR
        if (isWinter())
            desert *= WINTER_FACTOR
        if (faction.money < 0)
            desert *= DEBT_FACTOR
        if (faction.money < DEEP_DEBT_FLOOR) {
            desert += desert * DEEP_DEBT_VECTOR   // the additional vector: 110% of the regular loss
            deep = true
        }
    }
    if (land == 0.0 && faction.money < DEEP_DEBT_FLOOR
            && (DEEP_DEBT_HOME_AI_ONLY ? !isLocal : true)) {
        homeDesert = DEEP_DEBT_HOME_RATE              // unpaid men also walk at home
        deep = true
    }
    local hazard = (land > 0.0 || ATTRITION_AT_HOME) ? terrainHazard(faction, army) : null
    local attrition = 0.0
    if (hazard != null) {
        local grow = 1.0 + ATTRITION_STEP * (f > 1 ? f - 1 : 0)
        attrition = hazard.rate * (grow > ATTRITION_MAX ? ATTRITION_MAX : grow)
    }
    if (desert <= 0.0 && homeDesert <= 0.0 && attrition <= 0.0)
        return null

    local common = 1.0
    local logistics = 1.0
    if (named) {
        logistics = 1.0 - LOGISTICS_STEP * record.traitLevel("LogisticalSkill")
        logistics = logistics < LOGISTICS_FLOOR ? LOGISTICS_FLOOR : logistics
        common *= logistics
    }
    if (!isLocal)
        common *= AI_FACTOR
    desert *= common
    homeDesert *= logistics   // the home rate is already the real AI rate: no AI_FACTOR on it
    attrition *= common
    local rate = desert + homeDesert

    local men = 0
    local dead = 0
    local gone = 0
    foreach (u in units) {
        if (!u.valid || u.general != null)       // the general's bodyguard stays
            continue
        local n = u.soldiers
        if (n <= 0)
            continue
        local d = u.isMercenary ? rate * MERCENARY_FACTOR : rate
        local leave = (n * d + 0.5).tointeger()
        local die = (n * attrition + 0.5).tointeger()
        local lose = leave + die
        if (lose <= 0)
            continue
        local full = u.soldiersMax > n ? u.soldiersMax : n
        if (n - lose < (full * REMNANT).tointeger() && units.len() > 1) {
            men += n - die > 0 ? n - die : 0
            dead += die < n ? die : n
            gone += 1
            u.soldiers = 0                       // the rest go home: the unit is removed
        }
        else {
            if (lose >= n) {
                lose = n - 1
                die = die > lose ? lose : die
                leave = lose - die
            }
            men += leave
            dead += die
            u.soldiers = n - lose
        }
    }
    if (men <= 0 && dead <= 0)
        return null
    return { men = men, dead = dead, gone = gone, f = f, hazard = hazard != null ? hazard.name : null, deep = deep, home = homeDesert > 0.0 }
}

// ---- the faction's turn -------------------------------------------------------------------------
local function processFaction(faction) {
    if (faction.name == "slave")        // rebels: not a realm, and hundreds of scattered stacks
        return
    local fid = faction.id
    local isLocal = fid == ::game.localFactionId()
    if (S.captainTraits == null)
        testCaptainTraits(faction)

    local oldMemory = (fid in unitMemory) ? unitMemory[fid] : {}
    local oldLeaders = (fid in armyLeaders) ? armyLeaders[fid] : {}
    local oldFallback = (fid in fallback) ? fallback[fid] : {}
    local newMemory = {}
    local newLeaders = {}
    local newFallback = {}

    local lines = []
    local homeMen = 0
    local homeArmies = 0
    for (local i = 0; i < faction.armyCount; i++) {
        local a = faction.army(i)
        if (a == null)
            continue
        local result = null
        try {
            result = processArmy(faction, a, newMemory, newLeaders, newFallback,
                                 oldMemory, oldLeaders, oldFallback, isLocal)
        }
        catch (e) {
            say("army FAILED - " + e)
        }
        if (result != null && !isLocal && result.home && result.men > 0) {
            homeMen += result.men
            homeArmies += 1
        }
        if (result != null && isLocal) {
            local who = a.leader != null ? a.leader.record.displayName : "an army"
            local parts = []
            if (result.men > 0) {
                if (result.home)
                    parts.append(result.men + " men deserted (the pay in arrears)")
                else
                    parts.append(result.men + " men deserted (" + result.f + " turns in enemy lands"
                        + (result.deep ? ", the pay in arrears" : "") + ")")
            }
            if (result.dead > 0)
                parts.append(result.dead + " lost to " + result.hazard)
            if (result.gone > 0)
                parts.append(result.gone + " unit(s) dissolved")
            local text = who + ": "
            foreach (i, p in parts)
                text += (i > 0 ? ", " : "") + p
            lines.append(text)
        }
    }
    if (!isLocal && homeMen > 0)
        say(faction.name + ": " + homeMen + " men left "
            + homeArmies + (homeArmies > 1 ? " armies" : " army") + " at home - the pay is in arrears")
    unitMemory[fid] <- newMemory
    armyLeaders[fid] <- newLeaders
    fallback[fid] <- newFallback

    if (isLocal) {
        foreach (l in lines)
            say(l)
    }
    return lines
}

::events.on("FactionTurnStart", function(e) {
    local f = null
    local lines = null
    try {
        f = e.faction
        if (f != null)
            lines = processFaction(f)
    }
    catch (err) {
        say("FactionTurnStart FAILED - " + err)
    }
    try {
        if (f != null && f.id == ::game.localFactionId())
            turnReport.report("desertion", lines)
    }
    catch (err) {
        say("report FAILED - " + err)
    }
})

say("ready")
