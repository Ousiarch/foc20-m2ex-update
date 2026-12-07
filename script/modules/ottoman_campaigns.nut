// Ottoman invasions on the jihad engine. Native jihads are switched off; this module calls the jihad
// (renamed "Ottoman Invasion" in the text tables) against Christian neighbours of the Ottoman state,
// and only Ottoman armies take part. The jihad machinery gives the invasion doubled movement for the
// marching armies (descr_campaign_db movement_points_modifier), the AI crusade controller driving them
// at the target at top priority, crusading-only mercenaries, and the reward on success.
//
// Native paths closed (engine source, build 2026-12-03):
//   - AI imams (ai_priest_controller.cpp) and the player's imam "Call Jihad" button
//     (character_info_pieces.cpp) both need piety >= required_jihad_piety, now 99 in
//     descr_campaign_db; jihad_called_start_turn int="9999" is a second lock on the AI.
//   - Anything else (console, an old save): CrusadeCalled for a jihad this module did not start is
//     cancelled on the next frame.
//
// Keeping other Muslim factions out. Every islam AI faction joins a running jihad on its own
// (AI_GLOBAL_STRATEGY_DIRECTOR::pr_consider_crusade) and joining declares war on the target
// (CRUSADE_BASE::on_character_join). The only gate is CHARACTER::can_join_crusade's join window, so
// for an AI sultan the window is closed the moment the invasion starts (joinWindow 0, startTurn one
// back) and the module joins Ottoman stacks itself: Character.joinJihad() skips can_join_crusade.
// Each Ottoman turn it tops the force up. The per-general no-progress test runs from each general's
// own join turn and only penalises humans, so the closed window costs nothing.
// A human Ottoman player gets an open window (JOIN_WINDOW_HUMAN), joins by hand, and no levy is made.
//
// Targets are NEVER Muslim-owned. The jihad is hard-wired as Muslims against infidels:
// AI_CRUSADE_CONTROLLER::pr_can_attack_army will not engage Muslim field armies, and the strat UI
// refuses a human jihad army's attack on a Muslim faction (TMT_JIHAD_CANNOT_ATTACK_MUSLIM). Karaman
// and the other beyliks are steered through ai_focus.nut (the Ottoman long-term goal director) instead.
//
// Neighbours first. Every round the eligible (campaign, target) pairs are collected; targets whose
// region borders Ottoman land are tried before any other, in campaign-list order. Overseas or distant
// targets (Rhodes, Otranto, Negroponte) only come up when no bordering target is available.
//
// Engine rules worth knowing:
//   - Success: an army on the invasion takes the target.
//   - Cancelled: a Muslim army NOT on the invasion takes it (JIHAD::on_target_taken), e.g. an
//     unlevied Ottoman stack. The campaign is spent either way (a repeating one goes on cooldown).
//   - Failed: after the window, no general left on it or too little army left.
//   - The crusade controller has no naval logic of its own: island and across-the-sea targets rely on
//     the general AI's fleets.
//
// State in event counters (saved by the engine):
//   ottoman_evt_<id>            turn that campaign was last called (0 = never)
//   ottoman_jihad_active        1 while the running jihad is ours
//   ottoman_jihad_last_end      turn the last one ended

// ---- tuning -------------------------------------------------------------------------------------
const OTTOMAN = "ottoman"
const MIN_GAP_TURNS = 6          // turns between the end of one invasion and the next call (4 = a year)
const LEVY_ARMIES = 2            // 2026-12-07 3 -> 2: enough pressure without draining the field armies
const LEVY_MIN_UNITS = 8         // smallest stack sent (the engine's own join rule is 8)
const LEVY_MAX_TILES = 70        // ignore stacks farther than this from the target (straight line)
const JOIN_WINDOW_HUMAN = 8      // join window when the Ottomans are player-controlled
const LOG = true

// Campaigns, in priority order within each tier (bordering first, then the rest).
//   id        counter suffix, never rename after release (saves key on it)
//   from/to   campaign years, inclusive
//   chance    percent per round once the campaign is the one picked
//   targets   regions in priority order; the first eligible one is used
//   owners    no `targets`: any eligible settlement of these factions bordering Ottoman land, the one
//             closest to an Ottoman field stack. "*" = any non-Muslim owner (rebels included).
//   repeat    turns before the same campaign may be called again; absent = once only
local CAMPAIGNS = [
    { id = "constantinople", from = 1449, to = 1460, chance = 40, targets = ["Constantinople_Region"] },
    { id = "serbia",         from = 1454, to = 1465, chance = 30, targets = ["Smederovo_Region", "Novo_Brdo_Region"] },
    { id = "belgrade",       from = 1455, to = 1475, chance = 20, targets = ["Nandorfehervar_Region"] },
    { id = "morea",          from = 1458, to = 1466, chance = 30, targets = ["Mystras_Region", "Corinth_Region", "Athens_Region"] },
    { id = "trebizond",      from = 1460, to = 1470, chance = 30, targets = ["Trebizond_Region"] },
    { id = "wallachia",      from = 1461, to = 1470, chance = 25, targets = ["Targoviste_Region"] },
    { id = "bosnia",         from = 1462, to = 1470, chance = 30, targets = ["Bobovac_Region", "Jajce_Region"] },
    { id = "albania",        from = 1466, to = 1480, chance = 25, targets = ["Kruje_Region"] },
    { id = "moldavia",       from = 1475, to = 1490, chance = 25, targets = ["Cetatea_Alba_Region", "Chilia_Region"] },
    { id = "negroponte",     from = 1469, to = 1476, chance = 25, targets = ["Negroponte_Region"] },
    { id = "rhodes",         from = 1479, to = 1490, chance = 25, targets = ["Rhodes_Region"] },
    { id = "otranto",        from = 1479, to = 1485, chance = 20, targets = ["Otranto_Region"] },
    // Standing frontier pressure once the named campaigns are spent or not yet due.
    { id = "frontier",       from = 1450, to = 1530, chance = 20, owners = ["*"], repeat = 12 },
]

// ---- helpers ------------------------------------------------------------------------------------
local math = require("math")
local S = { cancel = false, regionIds = null }

local function say(msg) {
    if (LOG)
        println("ottoman_campaigns: " + msg)
}

local function counter(name, dflt) {
    local v = ::game.eventCounter(name)
    return v == null ? dflt : v
}

local function regionIdByName(name) {
    if (S.regionIds == null) {
        S.regionIds = {}
        local n = ::stratMap.regionCount()
        for (local i = 0; i < n; i++) {
            local r = ::stratMap.region(i)
            if (r != null)
                S.regionIds[r.name] <- i
        }
    }
    return (name in S.regionIds) ? S.regionIds[name] : -1
}

local function isHuman(f) {
    return f.isPlayerControlled || f.id == ::game.localFactionId()
}

local function ours() {
    return counter("ottoman_jihad_active", 0) == 1
}

local function listed(list, name) {
    foreach (o in list)
        if (o == "*" || o == name)
            return true
    return false
}

// A settlement the invasion may target: not ours, not Muslim (see header), not our protectorate.
local function eligibleOwner(c, owner, otto) {
    if (owner == null || !owner.valid || owner.id == otto.id)
        return false
    if (owner.name != "slave" && ::game.religionName(owner.religionId) == "islam")
        return false
    if (owner.name != "slave" && c.checkStance(::Enum.DiplomaticRelation.suzerain, owner, otto))
        return false
    return true
}

local function bordersOttoman(regionId, otto) {
    local r = ::stratMap.region(regionId)
    for (local i = 0; i < r.neighbourCount; i++) {
        local nb = r.neighbour(i)
        if (nb == null)
            continue
        local s = ::stratMap.region(nb.regionId)?.settlement
        if (s != null && s.owner != null && s.owner.id == otto.id)
            return true
    }
    return false
}

// Ottoman field stacks eligible for the invasion: led by a general, on land, not in a settlement or
// fort, big enough, not already marching. Each entry carries its tile for distance tests.
local function fieldStacks(otto) {
    local out = []
    for (local i = 0; i < otto.armyCount; i++) {
        local a = otto.army(i)
        if (a == null || a.isNavy || a.unitCount < LEVY_MIN_UNITS || a.tileX == null)
            continue
        local g = a.leader
        if (g == null || g.isCrusading() || g.settlement != null || g.fort != null)
            continue
        out.append({ g = g, x = a.tileX, y = a.tileY })
    }
    return out
}

local function dist2(ax, ay, bx, by) {
    return (ax - bx) * (ax - bx) + (ay - by) * (ay - by)
}

// Squared distance from a settlement to the nearest stack, or -1 when none is within reach.
local function nearestStack(stacks, s) {
    local best = -1
    foreach (st in stacks) {
        local d = dist2(st.x, st.y, s.tileX, s.tileY)
        if (d <= LEVY_MAX_TILES * LEVY_MAX_TILES && (best < 0 || d < best))
            best = d
    }
    return best
}

// Reach test for a target. AI: a levy stack must be in range. Human: always reachable.
local function reachable(stacks, human, s) {
    return human || nearestStack(stacks, s) >= 0
}

// The target one campaign would use now, or null.
local function targetFor(c, ev, otto, stacks, human) {
    if ("targets" in ev) {
        foreach (rname in ev.targets) {
            local rid = regionIdByName(rname)
            if (rid < 0) {
                say("campaign '" + ev.id + "': unknown region " + rname)
                continue
            }
            local s = ::stratMap.region(rid).settlement
            if (s != null && eligibleOwner(c, s.owner, otto) && reachable(stacks, human, s))
                return { s = s, rid = rid }
        }
        return null
    }
    // owners mode: bordering settlements of the listed owners, closest to a stack (or the capital)
    local best = null
    local bestD = -1
    local cap = otto.capital
    local n = ::stratMap.regionCount()
    for (local rid = 0; rid < n; rid++) {
        local s = ::stratMap.region(rid)?.settlement
        if (s == null || s.owner == null || !listed(ev.owners, s.owner.name))
            continue
        if (!eligibleOwner(c, s.owner, otto) || !bordersOttoman(rid, otto))
            continue
        local d = human ? (cap != null ? dist2(cap.tileX, cap.tileY, s.tileX, s.tileY) : 0)
                        : nearestStack(stacks, s)
        if (d < 0)
            continue
        if (bestD < 0 || d < bestD) {
            best = { s = s, rid = rid }
            bestD = d
        }
    }
    return best
}

local function due(c, ev) {
    local last = counter("ottoman_evt_" + ev.id, 0)
    if (last == 0)
        return true
    return ("repeat" in ev) && c.turnNumber - last >= ev.repeat
}

local function marchingCount(otto) {
    local n = 0
    for (local i = 0; i < otto.armyCount; i++) {
        local a = otto.army(i)
        if (a != null && !a.isNavy && a.leader != null && a.leader.isCrusading())
            n++
    }
    return n
}

// Join the nearest eligible stacks until LEVY_ARMIES are marching.
local function levy(otto, target) {
    local need = LEVY_ARMIES - marchingCount(otto)
    if (need <= 0)
        return 0
    local cands = []
    foreach (st in fieldStacks(otto)) {
        local d = dist2(st.x, st.y, target.tileX, target.tileY)
        if (d <= LEVY_MAX_TILES * LEVY_MAX_TILES)
            cands.append({ g = st.g, d = d })
    }
    cands.sort(@(a, b) a.d <=> b.d)
    local joined = 0
    foreach (cd in cands) {
        if (joined >= need)
            break
        if (cd.g.joinJihad())
            joined++
    }
    return joined
}

local function considerCampaigns(c, otto, jh) {
    if (c.turnNumber < 1)
        return                                   // the window trick needs startTurn - 1
    if (c.turnNumber - counter("ottoman_jihad_last_end", -1000) < MIN_GAP_TURNS)
        return
    local human = isHuman(otto)
    local stacks = human ? [] : fieldStacks(otto)
    if (!human && stacks.len() == 0)
        return                                   // nothing to send: the jihad would fail at once
    local year = c.year

    // collect, then neighbours first
    local near = []
    local far = []
    foreach (ev in CAMPAIGNS) {
        if (year < ev.from || year > ev.to || !due(c, ev))
            continue
        local t = targetFor(c, ev, otto, stacks, human)
        if (t == null)
            continue
        if (bordersOttoman(t.rid, otto))
            near.append({ ev = ev, t = t })
        else
            far.append({ ev = ev, t = t })
    }
    local pick = near.len() > 0 ? near[0] : (far.len() > 0 ? far[0] : null)
    if (pick == null)
        return
    local ev = pick.ev
    local target = pick.t.s
    if (math.rand() % 100 >= ev.chance)
        return                                   // the picked campaign failed its roll this round

    ::game.setEventCounter("ottoman_jihad_active", 1)   // before start: CrusadeCalled fires inside it
    if (!jh.start(target, human ? JOIN_WINDOW_HUMAN : 1, null)) {
        ::game.setEventCounter("ottoman_jihad_active", 0)
        say("campaign '" + ev.id + "': engine refused start against " + target.name)
        return
    }
    ::game.setEventCounter("ottoman_evt_" + ev.id, c.turnNumber)
    local tier = near.len() > 0 ? "bordering" : "distant"
    if (!human) {
        local n = levy(otto, target)
        jh.joinWindow = 0                        // close it: no one else can join from here on
        jh.startTurn = c.turnNumber - 1
        say("invasion '" + ev.id + "' against " + target.name + " (" + target.owner.name + ", "
            + tier + "), year " + year + ", " + n + " armies sent")
    }
    else
        say("invasion '" + ev.id + "' against " + target.name + " (" + target.owner.name + ", "
            + tier + "), year " + year + ", player joins by hand")
}

// ---- triggers -----------------------------------------------------------------------------------

// Once per round, on the Ottoman turn: top up a running invasion, or call the next one.
::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null || f.name != OTTOMAN || f.settlementCount <= 0)
            return
        local c = ::game.campaign()
        local jh = c.jihad
        if (jh == null)
            return
        if (jh.target != null) {
            if (ours() && !isHuman(f)) {
                local n = levy(f, jh.target)
                if (n > 0)
                    say("reinforced the invasion of " + jh.target.name + " with " + n + " armies")
            }
            return
        }
        //2026-12-07 slot-clear end detection: CrusadeEnds only fires on success (outcome 1); failed
        // or cancelled invasions clear the slot silently, so the end is recorded here whenever the
        // active counter still claims ours but no jihad is running.
        if (ours()) {
            ::game.setEventCounter("ottoman_jihad_active", 0)
            ::game.setEventCounter("ottoman_jihad_last_end", c.turnNumber)
            say("invasion ended (slot clear), turn " + c.turnNumber)
        }
        considerCampaigns(c, f, jh)
    }
    catch (err) {
        println("ottoman_campaigns: FAILED (FactionTurnStart) - " + err)
    }
})

// Fires for crusades AND jihads, from inside start(). Mark a foreign jihad for cancelling.
::events.on("CrusadeCalled", function(e) {
    try {
        local c = ::game.campaign()
        local jh = c.jihad
        if (jh == null || jh.target == null || ours())
            return
        if (jh.startTurn != c.turnNumber)
            return                               // a crusade was called; the running jihad is older
        S.cancel = true
        say("native jihad against " + jh.target.name + " will be cancelled")
    }
    catch (err) {
        println("ottoman_campaigns: FAILED (CrusadeCalled) - " + err)
    }
})

// Fires for crusades AND jihads. Only act when the jihad slot is actually empty now.
::events.on("CrusadeEnds", function(e) {
    try {
        local c = ::game.campaign()
        local jh = c.jihad
        if (jh == null || jh.target != null || !ours())
            return
        ::game.setEventCounter("ottoman_jihad_active", 0)
        ::game.setEventCounter("ottoman_jihad_last_end", c.turnNumber)
        say("invasion ended, outcome " + jh.outcome + " (1 success, 2 failure, 3 cancelled)")
    }
    catch (err) {
        println("ottoman_campaigns: FAILED (CrusadeEnds) - " + err)
    }
})

// The cancel runs one frame later, so the engine finishes start() (and its message) first.
::events.on("campaignTick", function(...) {
    if (!S.cancel)
        return
    S.cancel = false
    try {
        local jh = ::game.campaign().jihad
        if (jh != null && jh.target != null && !ours()) {
            local name = jh.target.name
            jh.stop(3)
            say("cancelled native jihad against " + name)
        }
    }
    catch (err) {
        println("ottoman_campaigns: FAILED (cancel) - " + err)
    }
})

println("ottoman_campaigns: ready (" + CAMPAIGNS.len() + " campaigns)")
