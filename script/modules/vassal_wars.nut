// War obligations: vassals, suzerains and close allies (2026-12-05 rewrite).
//
// 2026-12-12 RETIRED, systemic parts (Paul): the vassal and client system supersedes the
// obligation enforcement - ENABLED below is the switch. With it false the module stays loaded
// (compiled, dormant): no war is joined for a suzerain, a vassal or a close ally, and the
// catch-up sweep stands down. The shadow-bond API (::vassalShadowAdd / ::vassalShadowRemove and
// the SHADOW_VASSALS table) is KEPT because ragusa_fate.nut calls it - the bonds are still
// recorded, but nothing enforces them into wars any more. The scripted tributes are NOT part
// of this module and are untouched (campaign_tributes.nut writes the real engine tribute cells;
// mamluk/moldova/gattilusi/peters pence are their own modules).
//
// The engine already does part of this itself. Every war declaration runs
// DIPLOMACY_MANAGER::factions_at_war -> cascade_clients_into_war (faction_diplomacy.cpp): the
// protectorates of BOTH belligerents are put at war with the other side, unconditionally and
// recursively (clients of clients). No script can veto that - FactionWarDeclared fires after it.
// This module adds what the engine does not:
//
//   1. SUZERAIN DEFENDS VASSAL. When a protectorate is attacked, its suzerain declares war on the
//      attacker - if the suzerain thinks well enough of its vassal (SUZERAIN_MIN). With
//      SUZERAIN_DEFENSIVE_ONLY the suzerain does not follow a vassal's own wars of aggression.
//   2. CLOSE ALLIES JOIN. When one of two allies is at war, the other joins if the two hold each
//      other in very high regard, BOTH directions (ALLY_MIN). ALLY_DEFENSIVE_ONLY: only when the
//      ally was attacked, not when it attacked.
//   3. VASSAL CATCH-UP. Wars the engine cascade could not cover (a war that predates the
//      protectorate, or a script_reload mid-campaign) are joined by the vassal at the start of its
//      OWN turn - once a round per vassal, instead of once per faction turn; a war declared after
//      the vassal's turn is joined at its next turn, at most one round late. Fresh declarations are
//      answered at once by the engine cascade (real protectorates) and the obligations handler
//      (suzerains defending), so this sweep is the safety net, not the fast path. The vassal joins
//      if its regard for its suzerain is at least VASSAL_MIN.
//   4. SHADOW VASSALAGE. The engine gives a faction ONE protectorate slot:
//      make_faction_a_client_of_faction_b returns early when the would-be client is already a
//      client (faction_diplomacy.cpp), so history's double vassalage cannot be entered into the
//      engine at all - not by diplomacy, not by descr_strat. Bonds listed in SHADOW_VASSALS are
//      enforced by this module alone, exactly like a real protectorate (defended by their lord,
//      catch up on their lord's wars), but with no engine stance behind them, so the war cascade
//      can never weaponise the second bond.
//
// Every joiner also refuses when it
//   - likes the enemy at least as much as the partner it would fight for (nobody goes to war for a
//     friend against a better friend),
//   - is allied with the enemy, or is the enemy's suzerain or protectorate,
//   - is human-controlled (unless INCLUDE_PLAYER).
// Only war is forced, never peace.
//
// Standing is Faction.standingTowards (-1.0 .. 1.0, the diplomacy screen's relations value).
//
// Re-entrancy: setStance(war) fires FactionWarDeclared again from inside our own handler (and the
// engine cascade fires it for every client it drags in). Declarations are queued and drained by the
// outermost handler, so a chain of obligations is walked breadth-first, at most MAX_JOINS_PER_CHAIN
// joins per original declaration.
//
// Engine notes (accessors/Campaign.cpp):
//   checkStance(suzerain, a, b)   -> a is a protectorate OF b (a = vassal, b = protector).
//   setStance(war, a, b)          -> full engine war declaration (message, ally break, client
//                                    cascade, AI reaction). Returns false only when the AI papacy
//                                    declines a war on an unexcommunicated co-religionist.
//
// Lives at <mod>/script/modules/vassal_wars.nut.

// ---- tuning -------------------------------------------------------------------------------------
const SUZERAIN_MIN = 0.2            // suzerain's regard for its vassal needed to defend it
const SUZERAIN_DEFENSIVE_ONLY = true
const ALLY_MIN = 0.6                // regard needed BOTH ways for an ally to join
const ALLY_DEFENSIVE_ONLY = true
const VASSAL_MIN = -0.2             // vassal's regard for its suzerain needed to join a war late
const MAX_JOINS_PER_CHAIN = 24      // runaway brake for one declaration's chain of obligations
const INCLUDE_PLAYER = false        // false: never force a human-controlled faction into a war
const LOG = true                    // one mod-log line per declaration / refusal on standing
const ENABLED = false               // 2026-12-12 Paul: retired - the vassal/client system supersedes it

// ---- engine shorthands --------------------------------------------------------------------------
local R = ::Enum.DiplomaticRelation

// Vassalage the engine's one-slot protectorate cannot hold. 2026-12-11: Wallachia's Porte bond
// is now a real engine client_of in descr_strat, and the Hungarian bond a plain alliance
// (wallachia allied_to hungary, standings 0.6 both ways >= ALLY_MIN, ALLY_DEFENSIVE_ONLY), so
// the Danube double vassalage no longer lives here. The shadow machinery stays for any future
// bond the one-slot rule cannot hold.
local SHADOW_VASSALS = {
}

// 2026-12-11: runtime-mutable shadow bonds. ragusa_fate.nut uses these to hold Ragusa as a
// Hungarian shadow vassal without burning its one engine client slot, then drop the bond when
// the Porte takes Bosnia. Runtime bonds are NOT saved with the campaign: the owning module
// must re-apply them on every campaignMapLoaded (ragusa_fate does). shadowBound/protectorsOf
// read SHADOW_VASSALS at call time, so entries added here work mid-campaign.
::vassalShadowAdd <- function(vassal, lord) {
    if (!(vassal in SHADOW_VASSALS))
        SHADOW_VASSALS[vassal] <- []
    foreach (existing in SHADOW_VASSALS[vassal])
        if (existing == lord)
            return
    SHADOW_VASSALS[vassal].append(lord)
    println("vassal_wars: shadow bond added at runtime - " + vassal + " follows " + lord)
}

::vassalShadowRemove <- function(vassal, lord) {
    if (!(vassal in SHADOW_VASSALS))
        return
    local kept = []
    foreach (existing in SHADOW_VASSALS[vassal])
        if (existing != lord)
            kept.append(existing)
    // 2026-12-12 was `delete SHADOW_VASSALS[vassal]`: the Quirrel VM forbids the delete operator
    // (compile error 96:8 on every campaign start); $rawdelete is the codebase idiom (bank_loans.nut)
    if (kept.len() == 0)
        SHADOW_VASSALS.$rawdelete(vassal)
    else
        SHADOW_VASSALS[vassal] = kept
    println("vassal_wars: shadow bond removed at runtime - " + vassal + " no longer follows " + lord)
}

local function isAlive(f) {
    return f != null && f.valid && f.name != "slave" && f.settlementCount > 0
}

local function isHuman(f) {
    return f.isPlayerControlled || f.id == ::game.localFactionId()
}

local function liveFactions() {
    local out = []
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (isAlive(f))
            out.append(f)
    }
    return out
}

// How much `a` likes `b`, -1.0 .. 1.0; 0 when the engine has no value.
local function regard(a, b) {
    try {
        local s = a.standingTowards(b)
        return s == null ? 0.0 : s
    }
    catch (_e) {
        return 0.0
    }
}

local function fmt(v) {
    return ((v * 100).tointeger() / 100.0).tostring()
}

// True when `a` owes `b` a shadow bond (see SHADOW_VASSALS). M2EX has no array.find() (the
// 2026-12-06 peters_pence log: "the index 'find' does not exist"), so the lords are walked.
local function shadowBound(a, b) {
    if (!(a.name in SHADOW_VASSALS))
        return false
    foreach (lord in SHADOW_VASSALS[a.name])
        if (lord == b.name)
            return true
    return false
}

// Every protector of `vassal`: the engine stance, plus any shadow bond. The engine holds one
// protectorate slot per faction; shadow bonds carry the double vassalage it cannot.
local function protectorsOf(c, vassal, live) {
    local out = []
    foreach (p in live) {
        if (p.id != vassal.id && c.checkStance(R.suzerain, vassal, p))
            out.append(p)
    }
    if (vassal.name in SHADOW_VASSALS) {
        foreach (lname in SHADOW_VASSALS[vassal.name]) {
            local lord = c.factionByName(lname)
            if (!isAlive(lord) || lord.id == vassal.id)
                continue
            local known = false
            foreach (p in out) {
                if (p.id == lord.id)
                    known = true
            }
            if (!known)
                out.append(lord)
        }
    }
    return out
}

// `joiner` enters `partner`'s war against `enemy`. Returns true when a war was actually opened.
local function join(c, joiner, partner, enemy, why) {
    if (joiner.id == enemy.id || joiner.id == partner.id || !isAlive(joiner) || !isAlive(enemy))
        return false
    if (!INCLUDE_PLAYER && isHuman(joiner))
        return false
    if (c.checkStance(R.war, joiner, enemy))
        return false                                    // already in this war
    if (c.checkStance(R.alliance, joiner, enemy)
        || c.checkStance(R.suzerain, joiner, enemy) || c.checkStance(R.suzerain, enemy, joiner)
        || shadowBound(joiner, enemy) || shadowBound(enemy, joiner))
        return false                                    // bound to the other side
    local forPartner = regard(joiner, partner)
    local forEnemy = regard(joiner, enemy)
    if (forEnemy >= forPartner) {
        if (LOG)
            println("vassal_wars: " + joiner.name + " stays out of " + partner.name + "'s war on "
                    + enemy.name + " (" + why + ": likes " + enemy.name + " " + fmt(forEnemy)
                    + " >= " + partner.name + " " + fmt(forPartner) + ")")
        return false
    }
    local ok = c.setStance(R.war, joiner, enemy)
    if (LOG)
        println("vassal_wars: " + joiner.name + " declares on " + enemy.name + " (" + why + ") "
                + (ok ? "" : "- REFUSED by the engine"))
    return ok
}

// ---- obligations triggered by one declaration: aggressor declared war on target --------------------
local function obligations(c, aggressor, target, live) {
    local joined = 0
    foreach (side in [[target, aggressor, true], [aggressor, target, false]]) {
        local partner = side[0]
        local enemy = side[1]
        local defending = side[2]
        if (!isAlive(partner) || !isAlive(enemy))
            continue

        // 1. the partner's suzerains defend it (engine stance or shadow bond)
        if (defending || !SUZERAIN_DEFENSIVE_ONLY) {
            foreach (lord in protectorsOf(c, partner, live)) {
                if (lord.id == enemy.id)
                    continue                            // a lord never defends against itself
                local r = regard(lord, partner)
                if (r >= SUZERAIN_MIN) {
                    if (join(c, lord, partner, enemy, "protector of " + partner.name))
                        joined++
                }
                else if (LOG && !c.checkStance(R.war, lord, enemy))
                    println("vassal_wars: " + lord.name + " abandons its vassal " + partner.name
                            + " against " + enemy.name + " (regard " + fmt(r) + " < " + SUZERAIN_MIN + ")")
            }
        }

        // 2. close allies join
        if (defending || !ALLY_DEFENSIVE_ONLY) {
            foreach (a in live) {
                if (a.id == partner.id || a.id == enemy.id || !c.checkStance(R.alliance, a, partner))
                    continue
                local there = regard(a, partner)
                local back = regard(partner, a)
                if (there >= ALLY_MIN && back >= ALLY_MIN) {
                    if (join(c, a, partner, enemy, "close ally of " + partner.name))
                        joined++
                }
            }
        }
    }
    return joined
}

// ---- event queue (setStance re-fires FactionWarDeclared inside our own handler) ----------------
local pending = []
local draining = false

local function drain() {
    draining = true
    local joins = 0
    try {
        local c = ::game.campaign()
        while (pending.len() > 0) {
            local ev = pending.remove(0)
            if (joins >= MAX_JOINS_PER_CHAIN) {
                println("vassal_wars: chain capped at " + MAX_JOINS_PER_CHAIN + " joins, "
                        + (pending.len() + 1) + " declarations left unanswered")
                pending.clear()
                break
            }
            joins += obligations(c, ev[0], ev[1], liveFactions())
        }
    }
    catch (err) {
        pending.clear()
        println("vassal_wars: FAILED (drain) - " + err)
    }
    draining = false
}

::events.on("FactionWarDeclared", function(e) {
    if (!ENABLED)
        return
    try {
        local a = e.faction
        local b = e.targetFaction
        if (a == null || b == null || a.id == b.id)
            return
        pending.append([a, b])
        if (!draining)
            drain()
    }
    catch (err) {
        println("vassal_wars: FAILED (FactionWarDeclared) - " + err)
    }
})

// ---- 3. vassal catch-up sweep: each vassal once a round, at its own turn start ---------------------
// One faction per call instead of the whole world per faction turn: the old whole-world sweep cost
// O(factions^2) checkStance scans at EVERY FactionTurnStart (roughly 30x this per round) for a pass
// whose fresh declarations the obligations handler above already answers at once.
local function sweep(c, vassal) {
    if (!isAlive(vassal))
        return
    if (!INCLUDE_PLAYER && isHuman(vassal))
        return
    local live = liveFactions()
    local lords = protectorsOf(c, vassal, live)
    if (lords.len() == 0)
        return                                        // no protector at all
    foreach (lord in lords) {
        if (c.checkStance(R.war, vassal, lord))
            continue                                // a broken relationship
        if (regard(vassal, lord) < VASSAL_MIN)
            continue
        foreach (enemy in live) {
            if (enemy.id == lord.id || enemy.id == vassal.id || !c.checkStance(R.war, lord, enemy))
                continue
            join(c, vassal, lord, enemy, lord.name + "'s war")
        }
    }
}

::events.on("FactionTurnStart", function(e) {
    if (!ENABLED || draining)
        return
    try {
        draining = true                                 // our declarations queue instead of recursing
        local c = ::game.campaign()
        if (c != null && e != null && e.faction != null)
            sweep(c, e.faction)
        draining = false
        if (pending.len() > 0)
            drain()
    }
    catch (err) {
        draining = false
        pending.clear()
        println("vassal_wars: FAILED (FactionTurnStart) - " + err)
    }
})

local shadowCount = 0
foreach (_v, lords in SHADOW_VASSALS)
    shadowCount += lords.len()
println(ENABLED
    ? "vassal_wars: ready (suzerain >= " + SUZERAIN_MIN + ", ally >= " + ALLY_MIN
      + " both ways, vassal catch-up >= " + VASSAL_MIN + ", shadow bonds: " + shadowCount + ")"
    : "vassal_wars: retired (2026-12-12, the vassal/client system supersedes it) - loaded dormant, shadow API kept for ragusa_fate")
