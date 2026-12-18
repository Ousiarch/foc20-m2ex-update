// strategist.nut - goal-driven strategic layer for steered factions (DRY-RUN, 2026-12-17)
//
// Reads the LIVE map and the faction's own victory condition and works out, every turn of each
// faction marked with the hotseat AI badge:
//   - GOALS    from Faction.winCondition: hold_regions (held / missing), take_regions quota, outlive.
//   - HEAT     per own region: hostile strength within 2 land hops vs own strength on and next to it.
//   - FRONTS   own frontier grouped by enemy faction: pressure, trend since last turn, recent losses
//              -> QUIET / HOLDING / STRAINED / COLLAPSING, and ONE focus front.
//   - TARGETS  enemy / rebel / neutral regions within 2 hops, scored goal + economy - cost - risk.
//   - PLAN     zone anchors with commitment (hysteresis), guard circles, kill list - written as a
//              policy.txt-grammar line (AIB:STRAT|POLICY|...). NOTHING IS ISSUED: this module only
//              logs. The executor in ai_bridge.nut keeps running from policy.txt as before.
//
// It also dumps the static land/sea REGION GRAPH once per campaign load (AIB:SGRAPH|... lines). The
// Lua relay (ai_bridge_io.lua) routes those to ai_bridge/map_graph.txt and the STRAT lines to
// ai_bridge/strat_<faction>.txt, so the LLM (MCP aib_map / aib_strat) and this module read the same
// picture.
//
// Data comes straight from the engine (Region.neighbour(i).moveCost, Region.seaConnected,
// Region.hostileArmiesStrength, Faction.winCondition), not from map_regions.tga, so it follows any
// map edit after map.rwm is rebuilt.
//
// Dialect notes (same traps as ai_bridge.nut): everything is a `local function` declared BEFORE use
// (forward references compile as root lookups = null), and no nested scope reuses an enclosing
// local's name (that is a compile error in this Quirrel build).

// Which factions: the hotseat AI-badge set, published by ai_bridge.nut as ::EX.aibBridged
// (badge -> relay -> AIB:CFG -> applyBadgeConfig -> exportBridged). STRAT_FALLBACK is used
// only while that set is empty (bridge not configured yet).
// ---------------------------------------------------------------- tuning
local STRAT_FALLBACK = ["ottoman", "bosnia"]
local COMMIT_TURNS   = 8      // a zone plan holds at least this many turns unless a trigger fires
local SWITCH_FACTOR  = 1.3    // ...and is replaced only by a plan this much better (+ SWITCH_ADD)
local SWITCH_ADD     = 100.0
local ZONE_R         = 12     // zone radius written into the suggested policy line
local GUARD_GOAL_R   = 12
local GUARD_FRONT_R  = 10
local TARGET_HOPS    = 2      // candidate targets: at most this many land hops from own land
local GOAL_HOPS      = 6      // goal-path bonus reaches this far (land hops, sea hop = 2)
local SEA_KEEP       = 6      // sea links kept per region in the graph dump (shortest lanes)
local MAX_HEAT_LINES = 15
local MAX_TARGETS    = 8
local MIN_DEF        = 2000.0 // pressure denominator floor (an empty region is not infinitely hot)
local HOT_MIN_THREAT = 10000  // a critical region gets its own guard only above this enemy strength
local REVIEW_EVERY   = 5      // turns between LLM reviews (STRAT|REVIEW line -> MCP aib_review)
// v3 (2026-12-17, campaign review: the plan never went for Candar / Albania / Epirus - their towns
// scored ~0 because nothing valued ELIMINATING a faction, and one collapsing front anywhere capped
// the plan at a single zone):
local NAVAL_SEA_HOPS = 6      // island targets: at most this many sea-weighted hops (sea hop = 2) from our land
local NAVAL_HOLD     = 6      // a naval target is kept at least this many turns while it is still theirs
local ENCLAVE_MIN    = 0.5    // share of a region's surroundings we own before it counts as an enclave
local ENCLAVE_BONUS  = 700.0  // bonus at 100% (scaled: (share-MIN)/(1-MIN)), clears pockets and islands inside our realm
local ENCLAVE_R      = 28     // islands (no land neighbours): settlements within this many tiles are its surroundings
local NAVAL_NEAR     = 3      // beyond this many sea-weighted hops an island is only a fallback (no bonuses)
local NAVAL_RAID_MEM = 16     // turns a raider (front STRAINED/COLLAPSING) stays remembered as one
local FINISH_MAX     = 3      // an at-war enemy down to this many land regions is "finishable"
local FINISH_BASE    = 700.0  // bonus for a region of a faction on its last region (-STEP per extra)
local FINISH_STEP    = 150.0
local FINISH_LAST    = 500.0  // extra for a faction's very LAST town: one-town enemies head the list
local CONTINUE_BONUS = 250.0  // regions of a faction this plan is already fighting (finish the job)
local ENGAGED_BONUS  = 150.0  // our field armies already outweigh the defenders there
local STALL_TURNS    = 4      // a zone plan scoring below 0 this long may be replaced early
local FINISH_GIVEUP  = 10
local FIST_HOP_COST  = 70.0   // THEATRE: score lost per hop between our main field army and a target
local FIST_HOP_CAP   = 12     // ...counted up to this many hops (a sea hop counts 2)
local FIN_TIER       = 450.0  // finishing pick: worth of one region fewer left; FIST_HOP_COST*2 per hop
                              // away from the main army is weighed against it (near 2-town > far 1-town)
local FAR_GUARD_HOPS = 6
local FIN_MAX_HOPS   = 6      // a finishing campaign starts only within this many hops of the main army      // a hotspot this far from the main army is the OTHER theatre: guarded sooner
local FINISH_COOL    = 8      // a stalled finishing campaign waits this many turns; the next faction goes first     // a finishing campaign that takes no town for this many turns is dropped
local GUARD_HOLD     = 4      // a guard circle stays at least this many turns while the region is warm

local PFX = "AIB:"

// ---------------------------------------------------------------- persistent state
// `persistent` is NOT a global: it comes from require("game.persistent") (same guarded
// pattern as ai_bridge.nut; the bare name failed to compile in the 2026-12-17 test load)
local persistent = null
try {
    persistent = require("game.persistent")
} catch (eRequire) {
    persistent = {}      // stand-in: the module still runs, trends just reset on reload
}
// Fetched FRESH on every use, never cached at module load: on script_reload the engine runs
// the module bodies BEFORE it restores `persistent` into the new VM (ScriptReload.cpp step 4),
// so a table grabbed at load time is an empty stand-in that the restore then replaces - the
// 2026-12-17 test lost the committed plan and the review timer on every reload that way.
local function stState() {
    if (!("strat" in persistent)) persistent.strat <- {}
    local ss = persistent.strat
    if (!("owned" in ss)) ss.owned <- {}       // faction -> [region ids] at last analysis
    if (!("losses" in ss)) ss.losses <- {}     // faction -> [{t, r, by}] (last 20)
    if (!("fronts" in ss)) ss.fronts <- {}     // faction -> { enemy -> pressure*100 (int) }
    if (!("plan" in ss)) ss.plan <- {}         // faction -> { zones = [ids], since = turn, score = int }
    if (!("lastRun" in ss)) ss.lastRun <- {}   // faction -> turnNumber
    if (!("review" in ss)) ss.review <- {}     // faction -> turn of the last review request
    if (!("dirSeen" in ss)) ss.dirSeen <- {}   // faction -> { "kind=value@set" -> first turn applied }
    if (!("v" in ss) || ss.v != 2) {           // v2 threat model: v1 trends and plans are meaningless
        ss.fronts = {}
        ss.plan = {}
        if ("v" in ss) ss.v = 2
        else ss.v <- 2
    }
    return ss
}

// ---------------------------------------------------------------- helpers
local function slog(msg) {
    try { ::game.log(PFX + msg) } catch (eLog) {}
}

// read a property without letting a dead reference or a missing binding throw
local function rd(obj, key, def) {
    if (obj == null) return def
    try {
        local v = obj[key]
        return (v == null) ? def : v
    } catch (eRd) {
        return def
    }
}

local function f2(x) {
    local neg = x < 0
    local v = ((neg ? -x : x) * 100.0 + 0.5).tointeger()
    local fr = v % 100
    return (neg ? "-" : "") + (v / 100) + "." + (fr < 10 ? "0" : "") + fr
}

// array(n, v) without the base-library global (no other module uses it; a free
// name this Quirrel build cannot resolve fails the whole module at compile time)
local function mkArr(n, v) {
    local arr = []
    arr.resize(n, v)
    return arr
}

local function isqrt(n) {
    if (n <= 0) return 0
    local x = n
    local y = (x + 1) / 2
    while (y < x) { x = y; y = (x + n / x) / 2 }
    return x
}

local function imin(a, b) { return a < b ? a : b }
local function imax(a, b) { return a > b ? a : b }

local function setPut(tbl, k, v) {
    if (k in tbl) tbl[k] = v
    else tbl[k] <- v
}

local function facByName(fname) {
    local n = 0
    try { n = ::game.factionCount() } catch (eN) { return null }
    for (local i = 0; i < n; i++) {
        local f = null
        try { f = ::game.faction(i) } catch (eF) { continue }
        if (f != null && rd(f, "valid", false) && rd(f, "name", "") == fname) return f
    }
    return null
}

local function facAliveById(fi) {
    local f = null
    try { f = ::game.faction(fi) } catch (eA) { return false }
    if (f == null || !rd(f, "valid", false)) return false
    if (rd(f, "status", 0) != 0) return false
    return rd(f, "settlementCount", 1) > 0
}

// a faction with no town left but still alive (Skanderbeg's League of Lezhe keeps its field army and
// retakes towns): finishing it means hunting that army, not declaring it done
local function facLandless(fname) {
    local f = facByName(fname)
    if (f == null || rd(f, "status", 0) != 0) return false
    return rd(f, "settlementCount", 0) == 0 && rd(f, "armyCount", 0) > 0
}

// ---------------------------------------------------------------- static graph
// G.nodes[regionId] = { id, rn, sn, x, y, nb = [{to, mc, cr}], sea = [{to, len}] } or null (sea/invalid)
local G = { built = false, nodes = [], land = 0 }

local function nodeName(id) {
    if (id < 0 || id >= G.nodes.len() || G.nodes[id] == null) return "?" + id
    local nd = G.nodes[id]
    return nd.sn != "" ? nd.sn : nd.rn
}

local function buildGraph() {
    local cnt = 0
    try { cnt = ::stratMap.regionCount() } catch (eC) { return false }
    if (cnt <= 0) return false
    local nodes = mkArr(cnt, null)
    local land = 0
    for (local ri = 0; ri < cnt; ri++) {
        local r = null
        try { r = ::stratMap.region(ri) } catch (eR) { continue }
        if (r == null || !rd(r, "valid", false) || rd(r, "isSea", false)) continue
        // sn = INTERNAL settlement name (what policy.txt anchors and the executor's
        // findSettlementTile match); dn = the name shown in game, for the LLM only
        local stl = rd(r, "settlement", null)
        local snI = rd(stl, "name", "")
        local dnS = rd(r, "settlementName", "")
        local nd = { id = ri, rn = rd(r, "name", ""), sn = (snI != "" ? snI : dnS), dn = dnS,
                     x = rd(r, "settlementX", -1), y = rd(r, "settlementY", -1), nb = [], sea = [] }
        local nc = rd(r, "neighbourCount", 0)
        for (local ni = 0; ni < nc; ni++) {
            local nr = null
            try { nr = r.neighbour(ni) } catch (eNb) { continue }
            if (nr == null || rd(nr, "isBlocked", false)) continue
            local other = rd(nr, "region", null)
            local oid = rd(other, "id", -1)
            if (oid < 0 || oid == ri) continue
            nd.nb.append({ to = oid, mc = rd(nr, "moveCost", 0.0), cr = rd(nr, "crossingCount", 0) })
        }
        local sc = rd(r, "seaConnectedCount", 0)
        local seaAll = []
        for (local si = 0; si < sc; si++) {
            local sr = null
            try { sr = r.seaConnected(si) } catch (eSea) { continue }
            if (sr == null) continue
            local sid = rd(sr, "regionId", -1)
            if (sid < 0 || sid == ri) continue
            seaAll.append({ to = sid, len = rd(sr, "tradeLaneLength", 0) })
        }
        nd.sea = seaAll         // trimmed below, once every node's xy is known
        nodes[ri] = nd
        land++
    }
    // drop edges that point at sea / invalid slots
    foreach (gn in nodes) {
        if (gn == null) continue
        local keepNb = []
        foreach (en in gn.nb) if (en.to < cnt && nodes[en.to] != null) keepNb.append(en)
        gn.nb = keepNb
        // keep the SEA_KEEP nearest sea links by map distance between the settlements
        // (Region.seaConnected reports tradeLaneLength 0 when no lane is cached, so
        // sorting by it kept arbitrary links - Kos -> Egyptian ports in the test load)
        local keepSea = []
        foreach (es in gn.sea) {
            if (es.to < cnt && nodes[es.to] != null) {
                local ox = nodes[es.to].x - gn.x
                local oy = nodes[es.to].y - gn.y
                es.d2 <- ox * ox + oy * oy
                keepSea.append(es)
            }
        }
        keepSea.sort(function(sa, sb) { return sa.d2 <=> sb.d2 })
        if (keepSea.len() > SEA_KEEP) keepSea.resize(SEA_KEEP)
        gn.sea = keepSea
    }
    G.nodes = nodes
    G.land = land
    G.built = true
    return true
}

// one line per land region, readable by the LLM and greppable:
// AIB:SGRAPH|R|<settlement>|<region>|id=N|xy=x,y|nb=<settl>:<moveCost>:<crossings>+...|sea=<settl>:<tiles>+...
local function dumpGraph() {
    if (!G.built && !buildGraph()) { slog("SGRAPH|ERR|region graph unavailable"); return }
    slog("SGRAPH|BEGIN|regions=" + G.nodes.len() + "|land=" + G.land)
    foreach (gd in G.nodes) {
        if (gd == null) continue
        local nbs = ""
        foreach (e1 in gd.nb) nbs += (nbs == "" ? "" : "+") + nodeName(e1.to) + ":" + f2(e1.mc) + ":" + e1.cr
        local seas = ""
        foreach (e2 in gd.sea) seas += (seas == "" ? "" : "+") + nodeName(e2.to) + ":" + isqrt(e2.d2)
        slog("SGRAPH|R|" + nodeName(gd.id) + "|" + gd.rn + "|id=" + gd.id + "|xy=" + gd.x + "," + gd.y
             + "|nb=" + nbs + "|sea=" + seas + ((gd.dn != "" && gd.dn != gd.sn) ? "|shown=" + gd.dn : ""))
    }
    slog("SGRAPH|END")
}

// Share of a region's surroundings we own. Land regions: their land neighbours. A region with
// no land neighbour (an island): every settlement within ENCLAVE_R tiles. Returns 0..1, or -1
// when there is nothing around it to judge.
local function enclaveShare(ti, own, fid) {
    local gn = G.nodes[ti]
    if (gn == null) return -1.0
    local tot = 0, ours = 0
    if (gn.nb.len() > 0) {
        local seenE = {}
        foreach (en in gn.nb) {
            if ((en.to in seenE) || G.nodes[en.to] == null) continue
            seenE[en.to] <- true
            tot++
            if (own[en.to] == fid) ours++
        }
    } else {
        if (gn.x < 0) return -1.0
        local r2 = ENCLAVE_R * ENCLAVE_R
        for (local oi2 = 0; oi2 < G.nodes.len(); oi2++) {
            local on2 = G.nodes[oi2]
            if (on2 == null || oi2 == ti || on2.x < 0) continue
            local ddx = on2.x - gn.x, ddy = on2.y - gn.y
            if (ddx * ddx + ddy * ddy > r2) continue
            tot++
            if (own[oi2] == fid) ours++
        }
    }
    if (tot == 0) return -1.0
    return ours.tofloat() / tot
}

// hop distances from a set of regions; a sea hop counts 2 when useSea
local function hops(srcs, maxD, useSea) {
    local n = G.nodes.len()
    local dist = mkArr(n, -1)
    local q = []
    foreach (s0 in srcs) {
        if (s0 >= 0 && s0 < n && G.nodes[s0] != null && dist[s0] < 0) { dist[s0] = 0; q.append(s0) }
    }
    local head = 0
    while (head < q.len()) {
        local cur = q[head]
        head++
        local dc = dist[cur]
        if (dc >= maxD) continue
        foreach (eh in G.nodes[cur].nb) {
            if (dist[eh.to] < 0) { dist[eh.to] = dc + 1; q.append(eh.to) }
        }
        if (useSea && dc + 2 <= maxD) {
            foreach (es2 in G.nodes[cur].sea) {
                if (dist[es2.to] < 0) { dist[es2.to] = dc + 2; q.append(es2.to) }
            }
        }
    }
    return dist
}

// regions within 1 hop of any source (sources included) and exactly 2 hops away
local function rings(srcs) {
    local r1 = {}
    foreach (s1 in srcs) r1[s1] <- true
    foreach (s2 in srcs) {
        foreach (e1 in G.nodes[s2].nb) if (!(e1.to in r1)) r1[e1.to] <- true
    }
    local r2 = {}
    foreach (k1, _v1 in r1) {
        foreach (e2 in G.nodes[k1].nb) if (!(e2.to in r1) && !(e2.to in r2)) r2[e2.to] <- true
    }
    return { r1 = r1, r2 = r2 }
}

// ---------------------------------------------------------------- LLM directives (review loop)
// The LLM reviews each steered faction every REVIEW_EVERY turns (MCP aib_review) and answers
// with bounded, EXPIRING knobs (MCP aib_directive -> ai_bridge/directives.txt -> relay ->
// AIB:DIR lines -> ai_bridge.nut -> ::EX.stratDir[faction] = ["kind=value|until=T|set=T", ...]).
// Nothing here issues orders: directives only bend the scoring and the plan. An expired or
// missing directive simply falls back to the defaults, so the game plays on without the LLM.
//   pin=<settlement>      force as a zone (max 2; may target a faction not yet at war)
//   ban=<settlement|faction>  never a target / zone
//   w_goal|w_econ|w_cost|w_risk=<0..3>  scoring weights (default 1)
//   zones=<0..2>          zone cap (0 = defensive: guards only)
//   replan=force|hold     force one re-plan now / never switch unless a zone is taken or lost
//   guard=<settlement>:<radius>  extra guard circle
local function findNode(name) {
    if (name == "") return -1
    local want = name.tolower()
    for (local fni = 0; fni < G.nodes.len(); fni++) {
        local fnd = G.nodes[fni]
        if (fnd == null) continue
        if (fnd.sn.tolower() == want || fnd.rn.tolower() == want || fnd.dn.tolower() == want) return fni
    }
    return -1
}

// A directive's lifetime counts from the turn the strategist FIRST applies it, not from the
// turn the server stamped (the 2026-12-17 test: written at turn 40 from a lagging strat file,
// delivered at turn 44 -> 1 effective turn instead of 5). until stays a floor.
local function readDirectives(fname, turn, sst) {
    local dv = { pins = [], banR = {}, banF = {}, wg = 1.0, we = 1.0, wc = 1.0, wr = 1.0,
                 zones = -1, replan = "", replanSet = -1, guards = [], active = [], expired = 0, bad = [] }
    local raw = null
    try {
        if (("EX" in getroottable()) && ("stratDir" in ::EX) && (fname in ::EX.stratDir)) raw = ::EX.stratDir[fname]
    } catch (eDr) { raw = null }
    if (!(fname in sst.dirSeen)) sst.dirSeen[fname] <- {}
    local seen = sst.dirSeen[fname]
    local seenNow = {}
    if (raw == null) raw = []
    foreach (dln in raw) {
        local dfl = dln.split("|")
        if (dfl.len() == 0) continue
        local dkv = dfl[0].split("=")
        if (dkv.len() < 2) { dv.bad.append(dfl[0]); continue }
        local dk = dkv[0]
        local dval = dkv[1]
        local dUntil = -1
        local dSet = -1
        for (local dpj = 1; dpj < dfl.len(); dpj++) {
            local pkv = dfl[dpj].split("=")
            if (pkv.len() < 2) continue
            try {
                if (pkv[0] == "until") dUntil = pkv[1].tointeger()
                else if (pkv[0] == "set") dSet = pkv[1].tointeger()
            } catch (eNum) {}
        }
        local dKey = dfl[0] + "@" + dSet
        if (!(dKey in seen)) seen[dKey] <- turn
        seenNow[dKey] <- seen[dKey]
        if (dSet >= 0 && dUntil >= dSet) dUntil = imax(dUntil, seen[dKey] + (dUntil - dSet))
        if (dUntil < turn) { dv.expired++; continue }
        local okD = true
        try {
            if (dk == "pin") {
                local pr = findNode(dval)
                if (pr < 0 || dv.pins.len() >= 2) okD = false
                else dv.pins.append(pr)
            } else if (dk == "ban") {
                local br = findNode(dval)
                if (br >= 0) dv.banR[br] <- true
                else dv.banF[dval] <- true
            } else if (dk == "w_goal") dv.wg = dval.tofloat()
            else if (dk == "w_econ") dv.we = dval.tofloat()
            else if (dk == "w_cost") dv.wc = dval.tofloat()
            else if (dk == "w_risk") dv.wr = dval.tofloat()
            else if (dk == "zones") dv.zones = dval.tointeger()
            else if (dk == "replan") { dv.replan = dval; dv.replanSet = dSet }
            else if (dk == "guard") {
                local gp = dval.split(":")
                local gr2 = findNode(gp[0])
                local grad = gp.len() > 1 ? gp[1].tointeger() : GUARD_FRONT_R
                if (gr2 < 0) okD = false
                else dv.guards.append({ r = gr2, rad = grad })
            } else okD = false
        } catch (eDv) { okD = false }
        if (okD) dv.active.append(dk + "=" + dval + "@" + dUntil)
        else dv.bad.append(dk + "=" + dval)
    }
    sst.dirSeen[fname] = seenNow          // forget directives that left the file
    return dv
}

// ---------------------------------------------------------------- analysis
local function stanceTo(c, fid, oid, oname, cache) {
    if (oid < 0) return 200
    if (oid == fid) return -1
    if (oname == "slave") return 600
    if (oid in cache) return cache[oid]
    local v = 200
    try {
        local d = c.diplomacyWith(fid, oid)
        if (d != null && rd(d, "valid", false)) v = rd(d, "state", 200)
    } catch (eDip) {}
    cache[oid] <- v
    return v
}

local function frontState(p, trend, lost) {
    if (p >= 3.0 || (p >= 2.0 && trend > 0.25) || (lost > 0 && p >= 1.0)) return "COLLAPSING"
    if (p >= 1.2) return "STRAINED"
    if (p >= 0.6) return "HOLDING"
    return "QUIET"
}

local function heatLevel(p) {
    if (p >= 2.0) return "critical"
    if (p >= 1.0) return "danger"
    if (p >= 0.5) return "watch"
    return "calm"
}

local function analyse(fname) {
    local S = stState()
    if (!G.built && !buildGraph()) { slog("STRAT|ERR|" + fname + "|no region graph"); return }
    local f = facByName(fname)
    if (f == null) { slog("STRAT|ERR|" + fname + "|faction not found"); return }
    local fid = rd(f, "index", -1)
    local c = null
    try { c = ::game.campaign() } catch (eCmp) { return }
    local turn = rd(c, "turnNumber", -1)
    local year = rd(c, "year", 0)
    local N = G.nodes.len()

    // ---- live per-region state
    local own = mkArr(N, -1)
    local ownName = mkArr(N, "")
    local garr = mkArr(N, 0)
    local pop = mkArr(N, 0)
    local trade = mkArr(N, 0)
    local stance = mkArr(N, 200)
    local stCache = {}
    for (local ri = 0; ri < N; ri++) {
        if (G.nodes[ri] == null) continue
        local r = null
        try { r = ::stratMap.region(ri) } catch (eReg) { continue }
        if (r == null) continue
        local of = rd(r, "faction", null)
        if (of != null) { own[ri] = rd(of, "index", -1); ownName[ri] = rd(of, "name", "") }
        local s = rd(r, "settlement", null)
        if (s != null) {
            local ga = rd(s, "army", null)
            if (ga != null && rd(ga, "valid", false)) garr[ri] = rd(ga, "strength", 0)
            pop[ri] = rd(s, "population", 0)
        }
        trade[ri] = rd(r, "tradeValue", 0)
        stance[ri] = stanceTo(c, fid, own[ri], ownName[ri], stCache)
    }
    // ---- every land stack on the map, attributed by faction and stance. v2 (2026-12-17
    // test load): Region.hostileArmiesStrength counted hostile-STANCE stacks and
    // garrisons, and each stack once per bordering region, so every front read
    // COLLAPSING at turn 3. Now: at-war stacks (+ rebels) count fully, hostile-stance
    // stacks at 0.3, garrisons are not a threat, and each stack is counted once per ring.
    local warF = mkArr(N, 0)      // field stacks of factions at war with us, and rebels
    local hosF = mkArr(N, 0)      // field stacks of hostile-stance factions (not at war)
    local ownF = mkArr(N, 0)      // our field stacks
    local ownG = mkArr(N, 0)      // our garrisons
    local byFac = mkArr(N, null)  // region -> { enemy faction -> field strength } (war + rebels)
    local fistR = -1              // THEATRE: the region of our strongest field army (the executor's fist)
    local fistStr = 0
    local nfa = 0
    try { nfa = ::game.factionCount() } catch (eNfa) { nfa = 0 }
    for (local fa = 0; fa < nfa; fa++) {
        local af = null
        try { af = ::game.faction(fa) } catch (eAf) { continue }
        if (af == null || !rd(af, "valid", false)) continue
        local afId = rd(af, "index", -1)
        local afName = rd(af, "name", "")
        local ast = stanceTo(c, fid, afId, afName, stCache)
        if (afId != fid && ast < 400) continue          // neutral / allied stacks: no threat
        local nArmies = rd(af, "armyCount", 0)
        for (local aj = 0; aj < nArmies; aj++) {
            local am = null
            try { am = af.army(aj) } catch (eAm) { continue }
            if (am == null || !rd(am, "valid", false) || rd(am, "isNavy", false)) continue
            local arid = rd(am, "regionId", -1)
            if (arid < 0 || arid >= N) continue
            local astr = rd(am, "strength", 0)
            local garrisoned = false
            try {
                local gs0 = am.inSettlement()
                garrisoned = (gs0 != null && rd(gs0, "valid", false))
            } catch (eIs) {}
            if (afId == fid) {
                if (garrisoned) { ownG[arid] += astr }
                else {
                    ownF[arid] += astr
                    if (astr > fistStr) { fistStr = astr; fistR = arid }
                }
            } else if (!garrisoned) {
                if (ast >= 600) {
                    warF[arid] += astr
                    if (byFac[arid] == null) byFac[arid] = {}
                    if (afName in byFac[arid]) byFac[arid][afName] += astr
                    else byFac[arid][afName] <- astr
                } else {
                    hosF[arid] += astr
                }
            }
        }
    }

    // ---- ownership history: losses / gains since the last analysis
    local ownedNow = []
    for (local oi = 0; oi < N; oi++) if (own[oi] == fid) ownedNow.append(oi)
    local prevOwned = (fname in S.owned) ? S.owned[fname] : []
    if (!(fname in S.losses)) S.losses[fname] <- []
    local losses = S.losses[fname]
    local gained = {}
    local prevSet = {}
    foreach (po in prevOwned) prevSet[po] <- true
    local lostNow = []
    foreach (po2 in prevOwned) {
        if (po2 < N && own[po2] != fid) {
            losses.append({ t = turn, r = po2, by = ownName[po2] })
            lostNow.append(po2)
        }
    }
    foreach (cn in ownedNow) if (!(cn in prevSet) && prevOwned.len() > 0) gained[cn] <- true
    while (losses.len() > 20) losses.remove(0)
    setPut(S.owned, fname, ownedNow)

    // ---- heat per own region: enemy field strength within 2 hops vs ours within 2 hops
    local heat = []
    local heatById = {}
    foreach (R in ownedNow) {
        local rg = rings([R])
        local enemy = 0.0
        local mineS = ownG[R].tofloat()
        foreach (k3, _v3 in rg.r1) { enemy += warF[k3] + 0.3 * hosF[k3]; mineS += ownF[k3] }
        foreach (k4, _v4 in rg.r2) { enemy += 0.5 * (warF[k4] + 0.3 * hosF[k4]); mineS += 0.5 * ownF[k4] }
        local p = enemy / (mineS > MIN_DEF ? mineS : MIN_DEF)
        local h = { r = R, p = p, thr = enemy.tointeger(), def = mineS.tointeger() }
        heat.append(h)
        heatById[R] <- h
    }
    heat.sort(function(h1, h2) { return h2.p <=> h1.p })

    // ---- fronts: own frontier grouped by enemy faction AT WAR (rebels included)
    local fronts = {}
    foreach (R2 in ownedNow) {
        local enemies = {}
        foreach (e4 in G.nodes[R2].nb) {
            local Q3 = e4.to
            if (own[Q3] != fid && stance[Q3] >= 600 && ownName[Q3] != "") enemies[ownName[Q3]] <- true
        }
        foreach (en, _v in enemies) {
            if (!(en in fronts)) fronts[en] <- { name = en, regs = [], thr = 0.0, def = 0.0, worst = -1, worstP = -1.0 }
            local fr = fronts[en]
            local hr = heatById[R2]
            fr.regs.append(R2)
            if (hr.p > fr.worstP) { fr.worstP = hr.p; fr.worst = R2 }
        }
    }
    if (!(fname in S.fronts)) S.fronts[fname] <- {}
    local prevFronts = S.fronts[fname]
    local newFronts = {}
    local frontList = []
    local focus = null
    local focusScore = -1.0
    foreach (fen, fr2 in fronts) {
        // that enemy's field stacks around the whole front (each counted once) vs ours
        local frg = rings(fr2.regs)
        local fe = 0.0
        local fo = 0.0
        foreach (k5, _v5 in frg.r1) {
            if (byFac[k5] != null && (fen in byFac[k5])) fe += byFac[k5][fen]
            fo += ownF[k5]
        }
        foreach (k6, _v6 in frg.r2) {
            if (byFac[k6] != null && (fen in byFac[k6])) fe += 0.5 * byFac[k6][fen]
            fo += 0.5 * ownF[k6]
        }
        foreach (rr in fr2.regs) fo += ownG[rr]
        fr2.thr = fe
        fr2.def = fo
        local fp = fe / (fo > MIN_DEF ? fo : MIN_DEF)
        local trend = (fen in prevFronts) ? fp - prevFronts[fen] / 100.0 : 0.0
        local lost = 0
        foreach (ls in losses) if (ls.by == fen && ls.t >= turn - 2) lost++
        fr2.p <- fp
        fr2.trend <- trend
        fr2.lost <- lost
        fr2.state <- frontState(fp, trend, lost)
        newFronts[fen] <- (fp * 100.0).tointeger()
        frontList.append(fr2)
        local fs = fp * (1.0 + (trend > 0 ? trend : 0.0)) + 1.0 * lost
        if (fs > focusScore) { focusScore = fs; focus = fr2 }
    }
    S.fronts[fname] = newFronts
    frontList.sort(function(fa2, fb2) { return fb2.p <=> fa2.p })

    // ---- goals from the faction's own victory condition
    local wc = rd(f, "winCondition", null)
    local goalIds = []
    local need = 0
    local outlive = []
    local outliveSet = {}
    local isShort = false
    if (wc != null && rd(wc, "valid", false)) {
        isShort = rd(wc, "isShortVictory", false)
        local hc = rd(wc, "regionToHoldCount", 0)
        for (local gi = 0; gi < hc; gi++) {
            local gr = null
            try { gr = wc.regionToHold(gi) } catch (eGr) { continue }
            local gid = rd(gr, "id", -1)
            if (gid >= 0 && gid < N && G.nodes[gid] != null) goalIds.append(gid)
        }
        need = rd(wc, "regionsRequired", 0)
        local nf = 0
        try { nf = ::game.factionCount() } catch (eNf) { nf = 0 }
        for (local fi = 0; fi < nf; fi++) {
            local ol = false
            try { ol = wc.outlivesFaction(fi) } catch (eOl) { ol = false }
            if (!ol) continue
            local ofac = null
            try { ofac = ::game.faction(fi) } catch (eOf) { continue }
            local on = rd(ofac, "name", "")
            if (on == "") continue
            outlive.append({ name = on, alive = facAliveById(fi) })
            outliveSet[on] <- true
        }
    }
    local heldGoals = []
    local missGoals = []
    foreach (g in goalIds) { if (own[g] == fid) heldGoals.append(g); else missGoals.append(g) }

    // ---- LLM directives (expired ones are dropped here)
    local dv = readDirectives(fname, turn, S)

    // ---- target scoring
    local distOwn = hops(ownedNow, TARGET_HOPS, false)
    // THEATRE (2026-12-17 test: the fist was sent Berat -> Boyabat -> Athens -> Boyabat -> Athens ->
    // Alaiye, across the whole map, while Epirus sat next to it): targets cost more the farther they
    // are from our main army, so it works through its own theatre before marching off.
    local fistD = (fistR >= 0) ? hops([fistR], FIST_HOP_CAP, true) : mkArr(N, -1)
    local goalDist = []
    foreach (mg in missGoals) goalDist.append({ g = mg, d = hops([mg], GOAL_HOPS, true) })
    local goalSet = {}
    foreach (g2 in goalIds) goalSet[g2] <- true
    // land regions left per faction (finish targets), and the factions this plan already fights
    local facRegs = {}
    for (local fr0 = 0; fr0 < N; fr0++) {
        if (G.nodes[fr0] == null || own[fr0] < 0 || own[fr0] == fid) continue
        local on0 = ownName[fr0]
        if (on0 == "" || on0 == "slave") continue
        if (on0 in facRegs) facRegs[on0]++
        else facRegs[on0] <- 1
    }
    local campFoes = {}
    if ((fname in S.plan) && ("foes" in S.plan[fname])) {
        foreach (cfn in S.plan[fname].foes) if (cfn in facRegs) campFoes[cfn] <- true
    }
    local cands = []
    local candById = {}
    for (local ti = 0; ti < N; ti++) {
        local dt = distOwn[ti]
        if (dt < 1 || own[ti] == fid) continue
        local stt = stance[ti]
        if (stt == 0 && ownName[ti] != "slave") continue   // allied: never a target
        if ((ti in dv.banR) || (ownName[ti] in dv.banF)) continue
        local why = []
        local goalV = 0.0
        if (ti in goalSet) { goalV += 1000.0; why.append("hold-goal") }
        local bestPath = 0.0
        local bestG = -1
        foreach (gdd in goalDist) {
            if (gdd.g == ti) continue
            local dg = gdd.d[ti]
            if (dg < 0) continue
            local pv = 500.0 / (1 + dg)
            if (pv > bestPath) { bestPath = pv; bestG = gdd.g }
        }
        if (bestG >= 0) { goalV += bestPath; why.append("toward:" + nodeName(bestG)) }
        if (ownName[ti] in outliveSet) { goalV += 300.0; why.append("outlive") }
        local econ = imin(pop[ti] / 100, 200) + imin(trade[ti] / 5, 150)
        // support = our field stacks on and next to the target
        local near = ownF[ti]
        foreach (e5 in G.nodes[ti].nb) near += ownF[e5.to]
        local fieldT = warF[ti] + hosF[ti]
        local fh = (fistR >= 0) ? fistD[ti] : 0
        if (fh < 0) fh = FIST_HOP_CAP
        local cost = garr[ti] / 40.0 + fieldT / 60.0 + (dt - 1) * 150.0 + fh * FIST_HOP_COST
        if (fistR >= 0 && fh >= FAR_GUARD_HOPS) why.append("far-from-fist:" + fh)
        local risk = 0.0
        if (ownName[ti] == "slave") { risk = -50.0; why.append("rebels") }
        else if (stt == 400) risk = 60.0
        else if (stt < 400) { risk = 300.0; why.append("new-war") }
        local feas = 0.0
        local engaged = false
        if (near < (garr[ti] + fieldT) * 1.2) { feas = 150.0; why.append("thin-support") }
        else if (near > 0 && stt >= 600) engaged = true
        // finish the job: a faction at war on its last FINISH_MAX regions, the one we already fight,
        // and armies already standing there outweigh any ordinary economic target
        local finV = 0.0
        local finishing = false
        local nLeft = (ownName[ti] in facRegs) ? facRegs[ownName[ti]] : 99
        if (stt >= 600 && ownName[ti] != "slave" && nLeft <= FINISH_MAX) {
            finV += FINISH_BASE - FINISH_STEP * (nLeft - 1)
            if (nLeft == 1) finV += FINISH_LAST
            finishing = true
            why.append("finish:" + ownName[ti] + "(" + nLeft + " left)")
        }
        if (stt >= 600 && (ownName[ti] in campFoes)) { finV += CONTINUE_BONUS; why.append("continue") }
        if (engaged) { finV += ENGAGED_BONUS; why.append("engaged") }
        // enclave: a pocket our realm surrounds is cheap to hold and a standing thorn - clear it
        if (stt >= 600 || ownName[ti] == "slave") {
            local esh = enclaveShare(ti, own, fid)
            if (esh >= ENCLAVE_MIN) {
                finV += ENCLAVE_BONUS * (esh - ENCLAVE_MIN) / (1.0 - ENCLAVE_MIN)
                why.append("enclave:" + (esh * 100).tointeger() + "%")
            }
        }
        local score = goalV * dv.wg + econ * dv.we - cost * dv.wc - risk * dv.wr - feas + finV
        local cd = { r = ti, score = score, goal = goalV.tointeger(), econ = econ, cost = cost.tointeger(),
                     risk = risk.tointeger(), near = near, why = why, owner = ownName[ti], st = stt,
                     fin = finV.tointeger(), finishing = finishing, engaged = engaged, fh = fh }
        cands.append(cd)
        candById[ti] <- cd
    }
    cands.sort(function(ca, cb) { return cb.score <=> ca.score })

    // ---- plan: zones (committed), guard (free), kill (derived)
    local collapsing = []
    foreach (fl in frontList) if (fl.state == "COLLAPSING") collapsing.append(fl)
    local maxZones = collapsing.len() > 0 ? 1 : 2     // a collapsing front -> concentrate
    if (dv.zones >= 0) maxZones = imin(dv.zones, 2)
    local propZones = []
    local pinSet = {}
    foreach (pn in dv.pins) {
        if (own[pn] == fid || (pn in pinSet)) continue  // already ours: the pin is done
        pinSet[pn] <- true
        propZones.append(pn)
    }
    if (propZones.len() > maxZones) maxZones = propZones.len()
    foreach (cz in cands) {
        if (propZones.len() >= maxZones || cz.score <= 0) break
        if (cz.st < 600) continue                // zones never open a new war
        local clash = false
        foreach (pz0 in propZones) {
            local dz = hops([pz0], 2, false)
            if (dz[cz.r] >= 0) { clash = true; break }   // same cluster as an earlier zone
        }
        if (clash) continue
        propZones.append(cz.r)
    }
    // a finishing blow does not wait for a far-away front: one zone beyond the cap for a faction on
    // its last regions where our armies already stand (never with zones=0 from the LLM).
    // v4 FINISH LOCK (2026-12-17 test: Candar's zone hopped Kangri/Sinop/Boyabat every turn and Epirus
    // stole the slot every other turn, so no siege was ever finished): once a finishing campaign
    // starts it is committed to that faction until it is dead, no longer at war, unreachable, or has
    // lost no town for FINISH_GIVEUP turns - and its target town stays the same until it falls.
    if (!(fname in S.plan)) S.plan[fname] <- { zones = [], since = -1, score = 0 }
    local planF = S.plan[fname]
    if (!("finish" in planF)) planF.finish <- { owner = "", since = -1, region = -1, regs = 0, progress = -1 }
    local fin = planF.finish
    if (!("finCool" in planF)) planF.finCool <- {}
    if (!("hunt" in fin)) fin.hunt <- false
    if (fin.owner != "") {
        local fAlive = (fin.owner in facRegs)
        // v8 (2026-12-18 run: Albania lost its last town at turn 16, the lock said "done", the 55k
        // army left for Constantinople and Albania's field army retook Ohrid, Stip and more - the
        // Ottomans fell from 89 to 78 regions): a landless faction that still lives is HUNTED until dead
        local wasHunt = fin.hunt
        fin.hunt = (!fAlive && facLandless(fin.owner))
        if (fin.hunt) {
            fAlive = true
            if (!wasHunt) { fin.progress = turn; slog("STRAT|FINISH|" + fname + "|hunt|" + fin.owner + "|landless") }
        }
        local fReach = false
        foreach (cf0 in cands) if (cf0.owner == fin.owner && cf0.st >= 600) { fReach = true; break }
        local fRegs = (fin.owner in facRegs) ? facRegs[fin.owner] : 0
        if (fin.hunt) fReach = true
        if (fAlive && fRegs < fin.regs) { fin.regs = fRegs; fin.progress = turn }
        local finWhy = ""
        if (!fAlive) finWhy = "done"
        else if (!fReach) finWhy = "unreachable"
        else if (turn - fin.progress >= FINISH_GIVEUP) finWhy = "stalled"
        if (finWhy != "") {
            if (finWhy == "stalled") setPut(planF.finCool, fin.owner, turn)
            slog("STRAT|FINISH|" + fname + "|end|" + fin.owner + "|why=" + finWhy + "|turns=" + (turn - fin.since))
            fin.owner = ""; fin.since = -1; fin.region = -1; fin.regs = 0; fin.progress = -1; fin.hunt = false
        }
    }
    // v6 (2026-12-17 test: Albania, Athens and Epirus each sat on one town for 20+ turns): the
    // FEWEST regions left goes first - a one-town faction before a two-town one - then our armies
    // already there, then score. A one-town faction needs no army on the spot yet; the others do.
    // A stalled one waits FINISH_COOL turns so the next faction gets its turn instead of a restart.
    if (fin.owner == "" && dv.zones != 0) {
        local fBest = null, fBestL = 99, fBestP = -99999.0
        foreach (cf in cands) {
            if (cf.st < 600 || !cf.finishing) continue
            if ((cf.r in dv.banR) || (cf.owner in dv.banF)) continue
            local cl = (cf.owner in facRegs) ? facRegs[cf.owner] : 99
            if (!cf.engaged && cl > 1) continue
            // v7 (2026-12-17 run: locks started at fistHops=11-12 ping-ponged Greece <-> Anatolia and
            // all stalled while 24 regions were lost): only in the main army's theatre, or already engaged
            if (!cf.engaged && cf.fh > FIN_MAX_HOPS) continue
            if ((cf.owner in planF.finCool) && turn - planF.finCool[cf.owner] < FINISH_COOL && turn >= planF.finCool[cf.owner]) continue
            local pri = (FINISH_MAX + 1 - cl) * FIN_TIER - cf.fh * FIST_HOP_COST * 2 + (cf.engaged ? 200.0 : 0.0)
            if (fBest == null || pri > fBestP || (pri == fBestP && cf.score > fBest.score)) { fBest = cf; fBestL = cl; fBestP = pri }
        }
        if (fBest != null) {
            fin.owner = fBest.owner; fin.since = turn; fin.region = -1; fin.progress = turn
            fin.regs = fBestL
            slog("STRAT|FINISH|" + fname + "|start|" + fin.owner + "|left=" + fin.regs + "|town=" + nodeName(fBest.r)
                 + "|fistHops=" + fBest.fh)
        }
    }
    if (fin.owner != "" && dv.zones != 0) {
        // the target town: last turn's while it is still theirs and reachable, else their best one
        local fTr = -1
        if (fin.region >= 0 && (fin.region in candById) && candById[fin.region].owner == fin.owner) fTr = fin.region
        if (fTr < 0) {
            foreach (cf2 in cands) {
                if (cf2.owner != fin.owner || cf2.st < 600 || (cf2.r in dv.banR)) continue
                fTr = cf2.r
                break
            }
        }
        fin.region = fTr
        if (fTr >= 0) {
            // the lock owns that front: a regular zone on the same faction gives way to the target
            local fKeep = []
            foreach (pz1 in propZones) {
                if ((pz1 in pinSet) || !((pz1 in candById) && candById[pz1].owner == fin.owner)) fKeep.append(pz1)
            }
            propZones = fKeep
            // v6b (user: "can't Constantinople wait until Albania, Epirus and the other smaller
            // factions are destroyed?"): while a finishing campaign runs it is the ONLY offensive
            // zone - big sieges like Constantinople wait. LLM pins stay; guard circles are separate.
            local fOnly = [fTr]
            foreach (pz3 in propZones) if ((pz3 in pinSet) && pz3 != fTr) fOnly.append(pz3)
            propZones = fOnly
        }
    }
    local allowedZones = imax(maxZones, propZones.len())
    local propScore = 0.0
    foreach (pz in propZones) if (pz in candById) propScore += candById[pz].score

    if (!(fname in S.plan)) S.plan[fname] <- { zones = [], since = -1, score = 0 }
    local plan = S.plan[fname]
    if (!("foes" in plan)) plan.foes <- []
    if (!("guards" in plan)) plan.guards <- []
    local reason = ""
    local curScore = 0.0
    local zoneSet = {}
    foreach (zc in plan.zones) {
        zoneSet[zc] <- true
        if (zc < N && own[zc] == fid) { reason = "captured:" + nodeName(zc); break }
        if (zc < N && ((zc in dv.banR) || (ownName[zc] in dv.banF))) { reason = "directive:ban:" + nodeName(zc); break }
        if (!(zc in candById)) {
            if (zc in pinSet) continue
            reason = "unreachable:" + nodeName(zc)
            break
        }
        curScore += candById[zc].score
    }
    local holdPlan = (dv.replan == "hold")
    if (reason == "" && plan.since < 0) reason = "init"
    if (reason == "") {
        foreach (pn3, _pv in pinSet) if (!(pn3 in zoneSet)) { reason = "directive:pin:" + nodeName(pn3); break }
    }
    if (reason == "" && dv.replan == "force" && plan.since < dv.replanSet) reason = "directive:replan"
    if (reason == "" && !holdPlan && plan.zones.len() > allowedZones)
        reason = collapsing.len() > 0 ? "collapse:" + collapsing[0].name : "zone-cap:" + maxZones
    // the finishing focus: the plan still holds zones beyond the finishing target (and pins)
    if (reason == "" && !holdPlan && fin.owner != "" && fin.region >= 0 && dv.zones != 0) {
        foreach (zc3 in plan.zones) {
            if (zc3 != fin.region && !(zc3 in pinSet)) { reason = "finish-focus:" + fin.owner; break }
        }
        if (reason == "" && !(fin.region in zoneSet)) reason = "finish:" + fin.owner
    }
    // a finishing blow became possible and the plan does not have it yet
    if (reason == "" && !holdPlan) {
        foreach (pf2 in propZones) {
            if ((pf2 in candById) && pf2 == fin.region && !(pf2 in zoneSet)) {
                local fOwner = candById[pf2].owner
                local fought = false
                foreach (zc2 in plan.zones) if ((zc2 in candById) && candById[zc2].owner == fOwner) fought = true
                if (!fought) { reason = "finish:" + fOwner; break }
            }
        }
    }
    if (reason == "" && !holdPlan && curScore < 0 && turn - plan.since >= STALL_TURNS && propScore > curScore + SWITCH_ADD)
        reason = "stalled:" + curScore.tointeger() + "->" + propScore.tointeger()
    if (reason == "" && !holdPlan && plan.zones.len() == 0 && propZones.len() > 0) reason = "fill"
    if (reason == "" && !holdPlan && turn - plan.since >= COMMIT_TURNS && propScore > curScore * SWITCH_FACTOR + SWITCH_ADD)
        reason = "better:" + curScore.tointeger() + "->" + propScore.tointeger()
    local verdict = "keep"
    if (reason != "") {
        verdict = "switch"
        plan.zones = propZones
        plan.since = turn
        plan.score = propScore.tointeger()
        // the factions this plan fights stay "continue" targets until they are gone - so taking a
        // zone rolls straight on into that faction's next town instead of wandering off
        local nf = []
        foreach (pz2 in propZones) {
            if ((pz2 in candById) && candById[pz2].owner != "slave") {
                local zo = candById[pz2].owner
                local have = false
                foreach (x1 in nf) if (x1 == zo) have = true
                if (!have) nf.append(zo)
            }
        }
        foreach (of2 in plan.foes) {
            local have2 = false
            foreach (x2 in nf) if (x2 == of2) have2 = true
            if (!have2 && (of2 in facRegs) && nf.len() < 3) nf.append(of2)
        }
        plan.foes = nf
    }
    local zones = plan.zones

    // guard: held goal regions under any pressure + worst region of each collapsing/strained front
    local guard = []
    local guardR = {}
    // keep the previous guard circles for GUARD_HOLD turns while the region is ours and still warm
    // (v3: the circles changed every turn - Craciuna, Uluborlu, Mangavat... - which would drag
    // armies back and forth once the plan is live)
    local keptG = []
    foreach (og in plan.guards) {
        if (keptG.len() >= 3) break
        if (og.r < N && own[og.r] == fid && og.until >= turn && (og.r in heatById) && heatById[og.r].p >= 0.3) {
            guard.append(og.r)
            guardR[og.r] <- og.rad
            keptG.append(og)
        }
    }
    foreach (hg in heldGoals) {
        if ((hg in heatById) && heatById[hg].p >= 0.5 && guard.len() < 4 && !(hg in guardR)) { guard.append(hg); guardR[hg] <- GUARD_GOAL_R }
    }
    foreach (fl2 in frontList) {
        if (guard.len() >= 5) break
        if ((fl2.state == "COLLAPSING" || fl2.state == "STRAINED") && fl2.worst >= 0 && !(fl2.worst in guardR)) {
            guard.append(fl2.worst)
            guardR[fl2.worst] <- GUARD_FRONT_R
        }
    }
    // a critical LOCAL hotspot needs a guard even when its front as a whole holds
    // (test campaign 2026-12-17: Golubac p=6.2 under a HOLDING Hungary front had none);
    // tiny absolute threats (a lone raider) are not worth a circle
    // THEATRE: a hotspot far from the main army has nobody near to help, so it is guarded sooner
    foreach (hg2 in heat) {
        if (guard.len() >= 5 || hg2.p < 1.4) break
        local gfh = (fistR >= 0 && fistD[hg2.r] >= 0) ? fistD[hg2.r] : FIST_HOP_CAP
        if (hg2.p < 2.0 && gfh < FAR_GUARD_HOPS) continue
        if (hg2.thr < HOT_MIN_THREAT || (hg2.r in guardR)) continue
        guard.append(hg2.r)
        guardR[hg2.r] <- GUARD_FRONT_R
    }
    local newG = []
    foreach (gk2 in guard) {
        local kept = null
        foreach (kg in keptG) if (kg.r == gk2) kept = kg
        newG.append(kept != null ? kept : { r = gk2, rad = guardR[gk2], until = turn + GUARD_HOLD })
    }
    plan.guards = newG                       // LLM directive guards are not remembered past their expiry
    // v8: a hunted landless faction - a guard circle on our region nearest its biggest field army
    if (fin.owner != "" && fin.hunt) {
        local hbR = -1, hbS = 0
        for (local hr = 0; hr < N; hr++) {
            if (byFac[hr] == null || !(fin.owner in byFac[hr])) continue
            if (byFac[hr][fin.owner] > hbS) { hbS = byFac[hr][fin.owner]; hbR = hr }
        }
        if (hbR >= 0 && own[hbR] != fid) {
            local hbest = -1
            foreach (e2 in G.nodes[hbR].nb) if (own[e2.to] == fid) { hbest = e2.to; break }
            hbR = hbest
        }
        if (hbR >= 0 && !(hbR in guardR)) {
            guard.insert(0, hbR)
            guardR[hbR] <- GUARD_FRONT_R
            slog("STRAT|FINISH|" + fname + "|hunt-guard|" + fin.owner + "|at=" + nodeName(hbR) + "|str=" + hbS)
        }
    }
    foreach (dgd in dv.guards) {
        if (dgd.r in guardR) continue
        guard.append(dgd.r)
        guardR[dgd.r] <- dgd.rad
    }
    // kill: owners of the zone targets and of the best targets (at war / hostile, never rebels),
    // then living outlive targets; priority 800 stepping down by 100, floor 300, max 5
    local kill = []
    local killSet = {}
    local addKill = function(nm) {
        if (nm == "" || nm == "slave" || (nm in killSet) || kill.len() >= 5) return
        killSet[nm] <- true
        kill.append(nm)
    }
    if (fin.owner != "" && fin.hunt) addKill(fin.owner)          // v8: the hunted landless faction first
    foreach (zk in zones) if (zk < N) addKill(ownName[zk])
    foreach (ck in cands) { if (ck.st >= 600 && ck.score > 0) addKill(ck.owner) }   // live: wars we already fight
    foreach (ok in outlive) if (ok.alive) addKill(ok.name)

    // ---- naval: islands no land route reaches (Rhodes, the Aegean) - the engine's own sea planner
    // picks the landing; ai_bridge.nut narrows its candidates to the factions named here.
    local landD = hops(ownedNow, 9999, false)
    local seaD = hops(ownedNow, NAVAL_SEA_HOPS, true)
    local planN = S.plan[fname]
    if (!("naval" in planN)) planN.naval <- { region = -1, since = -1 }
    if (!("owner" in planN.naval)) planN.naval.owner <- ""
    if (!("raid" in planN)) planN.raid <- {}
    foreach (flN in frontList) {
        if (flN.state == "COLLAPSING" || flN.state == "STRAINED") setPut(planN.raid, flN.name, turn)
    }
    local raidMem = {}
    foreach (rdn, rdt in planN.raid) if (turn - rdt <= NAVAL_RAID_MEM && turn >= rdt) raidMem[rdn] <- rdt
    local navC = []
    local navById = {}
    for (local ni = 0; ni < N; ni++) {
        if (G.nodes[ni] == null || own[ni] == fid || landD[ni] >= 0 || seaD[ni] < 0) continue
        local nOwner = ownName[ni]
        if (nOwner == "" || (ni in dv.banR) || (nOwner in dv.banF)) continue
        if (stance[ni] < 600 && nOwner != "slave") continue          // never a new war by sea either
        // distance dominates: an island off our own coast (sea=2) beats a far one with a better story
        local nSea = seaD[ni]
        local nv = 200.0 + imin(pop[ni] / 100, 200) + imin(trade[ni] / 5, 150) - garr[ni] / 40.0 - (nSea - 2) * 150.0
        local nwhy = []
        local nNear = nSea <= NAVAL_NEAR
        if (nOwner == "slave") { nv -= 100.0; nwhy.append("rebels") }
        else if (nNear) {
            nv += 250.0; nwhy.append("doorstep")         // an enemy island off our coast is a standing threat
            if (nOwner in raidMem) { nv += 400.0; nwhy.append("raider@" + raidMem[nOwner]) }
            local nLeft2 = (nOwner in facRegs) ? facRegs[nOwner] : 99
            if (nLeft2 <= FINISH_MAX) { nv += (FINISH_BASE - FINISH_STEP * (nLeft2 - 1)) / 2; nwhy.append("finish:" + nOwner + "(" + nLeft2 + " left)") }
        }
        else nwhy.append("far")
        local nesh = enclaveShare(ni, own, fid)
        if (nesh >= ENCLAVE_MIN) {
            nv += ENCLAVE_BONUS * (nesh - ENCLAVE_MIN) / (1.0 - ENCLAVE_MIN)
            nwhy.append("enclave:" + (nesh * 100).tointeger() + "%")
        }
        local nc = { r = ni, score = nv, owner = nOwner, why = nwhy, sea = nSea }
        navC.append(nc)
        navById[ni] <- nc
    }
    navC.sort(function(na, nb) { return nb.score <=> na.score })
    local nvl = planN.naval
    local navWhy = "keep"
    if (nvl.region >= 0 && !(nvl.region in navById)) { navWhy = (own[nvl.region] == fid) ? "captured" : "gone"; nvl.region = -1 }
    // OWNER LOCK: once a campaign against an island foe starts, its next island follows when one falls;
    // another foe only replaces it after NAVAL_HOLD turns and with a clearly better score.
    if (nvl.region < 0 && nvl.owner != "") {
        foreach (ncO in navC) {
            if (ncO.owner == nvl.owner && ncO.score > 0) { nvl.region = ncO.r; if (navWhy == "keep") navWhy = "next"; break }
        }
        if (nvl.region < 0) nvl.owner = ""
    }
    if (nvl.region >= 0 && navC.len() > 0 && navC[0].owner != nvl.owner && turn - nvl.since >= NAVAL_HOLD
        && navC[0].score > navById[nvl.region].score * SWITCH_FACTOR + SWITCH_ADD) { navWhy = "better"; nvl.region = -1 }
    if (nvl.region < 0) {
        if (navC.len() > 0 && navC[0].score > 0) {
            nvl.region = navC[0].r; nvl.owner = navC[0].owner; nvl.since = turn
            if (navWhy == "keep") navWhy = "new"
        }
        else { nvl.since = -1; nvl.owner = "" }
    }
    local navFacs = []
    if (nvl.region >= 0) {
        navFacs.append(navById[nvl.region].owner)
        foreach (nc2 in navC) {                     // one more NEAR foe's islands as a second choice
            if (navFacs.len() >= 2 || nc2.score <= 0) break
            if (nc2.owner != navFacs[0] && nc2.owner != "slave" && nc2.sea <= NAVAL_NEAR) navFacs.append(nc2.owner)
        }
    }
    local navStr = ""
    foreach (nf1 in navFacs) navStr += (navStr == "" ? "" : "+") + nf1

    // ---- output
    local ownedCount = ownedNow.len()
    local lastRev = (fname in S.review) ? S.review[fname] : -999
    local revDue = (turn - lastRev >= REVIEW_EVERY) || (turn < lastRev)   // turn < last: older save loaded
    if (revDue) { setPut(S.review, fname, turn); lastRev = turn }
    slog("STRAT|BEGIN|" + fname + "|year=" + year + "|turn=" + turn + "|regions=" + ownedCount
         + "|mode=plan|review=" + (revDue ? "due" : "next@" + (lastRev + REVIEW_EVERY)))
    if (revDue) slog("STRAT|REVIEW|" + fname + "|turn=" + turn + "|every=" + REVIEW_EVERY)
    if (fistR >= 0) slog("STRAT|FIST|" + fname + "|at=" + nodeName(fistR) + "|str=" + fistStr)
    local fieldSum = 0
    local garrSum = 0
    foreach (oe in ownedNow) garrSum += ownG[oe]
    for (local fe2 = 0; fe2 < N; fe2++) fieldSum += ownF[fe2]
    slog("STRAT|ECON|" + fname + "|money=" + rd(f, "money", 0) + "|income=" + rd(f, "projectedIncome", 0)
         + "|purse=" + rd(f, "kingsPurse", 0) + "|field=" + fieldSum + "|garrison=" + garrSum)
    local das = ""
    foreach (da in dv.active) das += (das == "" ? "" : "+") + da
    local dbs = ""
    foreach (db in dv.bad) dbs += (dbs == "" ? "" : "+") + db
    slog("STRAT|DIR|" + fname + "|active=" + (das == "" ? "none" : das) + "|expired=" + dv.expired
         + (dbs != "" ? "|rejected=" + dbs : ""))
    local hn = ""
    foreach (h1 in heldGoals) hn += (hn == "" ? "" : "+") + nodeName(h1)
    local mn = ""
    foreach (m1 in missGoals) mn += (mn == "" ? "" : "+") + nodeName(m1)
    local olv = ""
    foreach (o1 in outlive) olv += (olv == "" ? "" : "+") + o1.name + ":" + (o1.alive ? "alive" : "dead")
    slog("STRAT|GOAL|" + fname + "|" + (wc == null ? "none" : (isShort ? "short" : "long"))
         + "|hold=" + heldGoals.len() + "/" + goalIds.len() + "|held=" + hn + "|missing=" + mn
         + "|take=" + ownedCount + "/" + need + "|outlive=" + olv)
    foreach (fl3 in frontList) {
        slog("STRAT|FRONT|" + fname + "|vs=" + fl3.name + "|state=" + fl3.state + "|p=" + f2(fl3.p)
             + "|trend=" + f2(fl3.trend) + "|lost2t=" + fl3.lost + "|regions=" + fl3.regs.len()
             + "|thr=" + fl3.thr.tointeger() + "|own=" + fl3.def.tointeger()
             + "|worst=" + (fl3.worst >= 0 ? nodeName(fl3.worst) : "-"))
    }
    if (focus != null) slog("STRAT|FOCUS|" + fname + "|vs=" + focus.name + "|state=" + focus.state)
    for (local hi = 0; hi < heat.len() && hi < MAX_HEAT_LINES; hi++) {
        local hh = heat[hi]
        if (hh.p < 0.5) break
        slog("STRAT|HEAT|" + fname + "|" + nodeName(hh.r) + "|lvl=" + heatLevel(hh.p) + "|p=" + f2(hh.p)
             + "|thr=" + hh.thr + "|own=" + hh.def + ((hh.r in goalSet) ? "|goal" : ""))
    }
    for (local ci = 0; ci < cands.len() && ci < MAX_TARGETS; ci++) {
        local ct = cands[ci]
        local ws = ""
        foreach (w in ct.why) ws += (ws == "" ? "" : ",") + w
        slog("STRAT|TARGET|" + fname + "|" + (ci + 1) + "|" + nodeName(ct.r) + "|owner=" + ct.owner
             + "|score=" + ct.score.tointeger() + "|goal=" + ct.goal + "|econ=" + ct.econ + "|cost=" + ct.cost
             + "|risk=" + ct.risk + "|finish=" + ct.fin + "|support=" + ct.near + "|why=" + ws)
    }
    local zs = ""
    foreach (z1 in zones) zs += (zs == "" ? "" : "+") + nodeName(z1) + ":" + ZONE_R
    local gs = ""
    foreach (g1 in guard) gs += (gs == "" ? "" : "+") + nodeName(g1) + ":" + guardR[g1]
    local ks = ""
    for (local ki = 0; ki < kill.len(); ki++) ks += (ki == 0 ? "" : "+") + kill[ki] + ":" + imax(800 - 100 * ki, 300)
    local foesStr = ""
    foreach (fo1 in plan.foes) foesStr += (foesStr == "" ? "" : "+") + fo1
    slog("STRAT|PLAN|" + fname + "|" + verdict + (reason != "" ? "|why=" + reason : "")
         + "|since=" + plan.since + "|zone=" + zs + "|guard=" + gs + "|kill=" + ks
         + "|focus=" + (focus != null ? focus.name + ":" + focus.state : "-") + "|foes=" + foesStr)
    // the same plan in policy.txt grammar (dry-run: compare with the hand-written line, nothing is armed)
    local pol = "kill=" + ks
    if (zs != "") pol += ",zone=" + zs
    if (gs != "") pol += ",guard=" + gs
    slog("STRAT|POLICY|" + fname + "|" + pol + (navStr != "" ? ",naval=" + navStr : ""))
    for (local nk = 0; nk < navC.len() && nk < 3; nk++) {
        local nc3 = navC[nk]
        local nws = ""
        foreach (w3 in nc3.why) nws += (nws == "" ? "" : ",") + w3
        slog("STRAT|NAVAL|" + fname + "|" + (nk + 1) + "|" + nodeName(nc3.r) + "|owner=" + nc3.owner + "|score="
             + nc3.score.tointeger() + "|sea=" + nc3.sea + (nws != "" ? "|why=" + nws : ""))
    }
    slog("STRAT|NAVALPLAN|" + fname + "|" + navWhy + "|target=" + (nvl.region >= 0 ? nodeName(nvl.region) : "-")
         + "|since=" + nvl.since + "|factions=" + (navStr == "" ? "-" : navStr))
    // live hand-off: ai_bridge.nut steers with this plan for every faction whose policy has auto=1
    try {
        if (!("EX" in getroottable())) ::EX <- {}
        if (!("stratLive" in ::EX)) ::EX.stratLive <- {}
        ::EX.stratLive[fname] <- { kill = ks, zone = zs, guard = gs, turn = turn, naval = navStr,
                                   navalRegion = nvl.region }
    } catch (eLive) { slog("STRAT|ERR|live|" + eLive) }
    foreach (lr in lostNow) slog("STRAT|LOST|" + fname + "|" + nodeName(lr) + "|to=" + ownName[lr] + "|turn=" + turn)
    local gl = ""
    foreach (gk, _gv in gained) gl += (gl == "" ? "" : "+") + nodeName(gk)
    if (gl != "") slog("STRAT|GAINED|" + fname + "|" + gl)
    slog("STRAT|END|" + fname)
    setPut(S.lastRun, fname, turn)
}

local function stratFactions() {
    try {
        if (("EX" in getroottable()) && ("aibBridged" in ::EX) && ::EX.aibBridged.len() > 0) return ::EX.aibBridged
    } catch (eBr) {}
    return STRAT_FALLBACK
}

local function inStrat(fname) {
    foreach (sf in stratFactions()) if (sf == fname) return true
    return false
}

local function safeAnalyse(fname, force) {
    local tn = -1
    try { tn = ::game.campaign().turnNumber } catch (eT) { tn = -1 }
    local sLast = stState().lastRun
    if (!force && (fname in sLast) && sLast[fname] == tn) return
    try { analyse(fname) } catch (eAn) { slog("STRAT|ERR|" + fname + "|" + eAn) }
}

local function onMapUp() {
    G.built = false
    try {
        if (buildGraph()) dumpGraph()
        else slog("SGRAPH|ERR|buildGraph failed")
    } catch (eG) { slog("SGRAPH|ERR|" + eG) }
}

// ---------------------------------------------------------------- hooks
local function hook(name, fn) {
    try { ::events.on(name, fn) } catch (eHook) { slog("STRAT|ERR|hook " + name + "|" + eHook) }
}

hook("campaignMapLoaded", function() {
    onMapUp()
})

hook("FactionTurnStart", function(ev) {
    local ef = null
    try { ef = ev.faction } catch (eEv) { return }
    local en2 = rd(ef, "name", "")
    if (en2 != "" && inStrat(en2)) safeAnalyse(en2, false)
})

// script_reload / mid-campaign module load: the map is already up, so build + report right away
local mapIsUp = false
try { mapIsUp = ::stratMap.isLoaded() } catch (eUp) { mapIsUp = false }
// The graph is stateless, so it is built right away; the report waits for the first
// campaignTick, which only fires after the reload swap - i.e. after `persistent` is restored.
local RT = { refresh = false }
if (mapIsUp) {
    onMapUp()
    RT.refresh = true
}
hook("campaignTick", function() {
    if (!RT.refresh) return
    RT.refresh = false
    foreach (sf2 in stratFactions()) safeAnalyse(sf2, true)
})
