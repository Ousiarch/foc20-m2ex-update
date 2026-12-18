// ai_bridge.nut - MCP AI bridge, game side (v2, 2026-12-14).
//
// Puppeteers the hotseat factions marked with the AI badge on the faction-select screen
// (fs_map.lua writes <mod>/ai_bridge/config.txt; ai_bridge_io.lua relays that file, and the
// orders the MCP server writes to <mod>/ai_bridge/orders.txt, into the engine log).
//
// Bus: every line tagged "AIB:" that crosses the engine log.
//   in  (syslog.poll, relayed by ai_bridge_io.lua):  AIB:CFG|factions=a,b   AIB:ORD|seq|...   AIB:PING
//   out (game.log, tailed by the MCP server):       AIB:READY/CFGOK/BEAT/TURN/TURNPRE/ROUND/SNAP/POP/EVT/AIEV/ACK
//
// v2 - AI-HANDOVER MODE (Paul's ruling, 2026-12-14): a bridged faction stays a HOTSEAT PLAYER
// during its own turn (isPlayerControlled = 1, native campaign AI frozen so orders own it),
// but is HANDED TO THE ENGINE AI for the rest of the round once its turn ends. An AI-owned
// faction gets no prebattle scrolls and no diplomacy screens: the engine auto-resolves
// attacks against it and answers its diplomacy, so the tick never suspends mid-cycle and
// the chat only works the turn proper. Arming is per-faction via the AIAUTO order; the
// reclaim is automatic on PreFactionTurnStart (fires before the slot starts), with
// FactionTurnStart as the safety net. Engine support verified in source:
// FACTION::faction_owner_set(FO_AI/FO_HUMAN) swaps the campaign-AI controller correctly
// and even start_turn()s the AI immediately when handed over mid-slot.
//
// Orders address armies by POSITION ("x,y" of the owning faction - unique in practice), and
// settlements by internal name. Every order carries a sequence number; executed seqs are kept
// in `persistent` so a Lua-side relay restart cannot double-execute an order.

// v2.22 (2026-12-16, campaign 16 live): FIELD-ARMY-FIRST (Paul: "unless you
// can finish the siege quickly first target field armies in the cluster") -
// roaming enemy stacks retake our towns while our fists sit in sieges
// (bosnia lost Bobovac/Duvno exactly this way), so inside the ACTIVE circle
// a beatable kill-list field army jumps the settlement queue in BOTH lanes:
//   - a live siege is kept when it is QUICK (canAssault or >= 3 turns laid);
//     a SLOW siege is abandoned (dest reset, walk lifts it) to hunt instead
//   - hunt picks the NEAREST enemy field army our stack outnumbers; armies
//     garrisoning settlements, navies and leaderless stacks are skipped
//     (attackArmy needs a leadered, ungarrisoned defender; refused attacks
//     just log and fall through)
// New log lines: WAR|<fn>|hunt|attack|x,y|str=|fist=|ok=1, hunt|refused,
// WAR|L2|<fn>|hunt|*. Helpers: circleRad, armyOnSettlement,
// circleFieldTargets, fieldHunt.
//
// v2.22.1 (2026-12-16, campaign 16 live): THREAT DODGE (Paul: "you should
// be aware of the armies that can destroy yours to avoid them" + "artillery
// allows to instantly assault cities in the same turn they were sieged").
// The hunt only engaged armies we outnumber - nothing AVOIDED the stronger
// ones, so a fist could march or sit besieged right next to a superior stack
// and get relieved off (the mirror of the Bobovac/Duvno incident). Now every
// EXPOSED posture (march, siege-lay, slow-siege hold, gear-building) first
// scans for a stronger kill-list field army within DANGER_R=6 tiles (about
// one turn of movement) and shelters in the nearest own settlement instead.
// QUICK sieges are exempt: with artillery on board canAssault is already
// true, the assault resolves the same turn the siege is laid and the town
// falls - the dodge never interrupts an artillery siege.
// New log lines: WAR|<fn>|dodge|x,y->x,y|threat=str@x,y|ok=1,
// dodge|hold|town, dodge|noshelter, WAR|L2|<fn>|dodge|*.
// Helpers: threatScan (leaderless enemy stacks COUNT here - a captain-led
// army can still intercept us even though attackArmy refuses it),
// shelterTile, threatDodge.
//
// v2.23 (2026-12-16, post-campaign-17): ECON-FIRST OPENING (Paul: "maybe
// make economic focus the priority in first 2-3 turns so you can actually
// support your armies later"). Campaign-17 evidence: bosnia (NO econ keys:
// no policy/spend) sat at -947..-1208 income the whole run and never grew
// past 5 towns; ottoman (policy=3,spend=0.9) held +25-35k. New steer key
// econ=N: while campaign turn < N BOTH offensive lanes stand down (no
// marches, sieges or hunts; econfirst|hold log per turn) and the econ
// steering + native construction build the base. The v2.22.1 dodge stays
// armed during the opening. steerSave/steerLoad persist the key.
//
// v2.24 (2026-12-16, post-campaign-17): REINFORCE (Paul: "you also could
// move units from your other cities to the frontline towns. AI usually
// keeps skeleton crews"). Once per turn per faction: the weakest FRONTLINE
// town (own settlement with a kill-list/slave enemy settlement or enemy
// field army within 10 tiles, garrison below the 1500 skeleton line, no
// stack already standing on it) receives the nearest idle own field stack
// marched onto its tile - standing on the tile makes it garrisoned for
// attackArmy purposes and it joins siege defense. Donors: idle roamers
// (>= 1000 str, never the fist or lane 2) first, rear-city garrison stacks
// of 4000+ second (autoGarrison refills). NEVER strips a frontline
// garrison. Runs every turn, including the econ-first opening (defence
// costs nothing). New log: WAR|<fn>|reinforce|from=x,y|to=<town>|str=N|
// gar=N|ok=1. Helpers: frontlineTowns, execReinforce.
//
// v2.25 (2026-12-16, campaign-18 live, Paul: "as bosnia you are real
// pushover, not at a single point you tried to break the siege"):
// SIEGE-BREAKER. Campaign 18 lost Duvno, Jajce, Bobovac, Doboj with ZERO
// relief attempts - structural hole: zoneTarget only scores enemy-held
// settlements, so a besieged OWN town was invisible to every code path;
// the hunt sees only the active circle; guard circles only queue siege
// targets. besiegedTowns(fn,f,pol): own settlements with a kill-list/slave
// enemy field stack within 2 tiles (not excluding settlement-tile stands -
// an army AT our walls counts, any strength). siegeBreak(fn,f,pol,stx,
// army,pfx,dry): at the TOP of both exec lanes (after the econ gate, so
// econ turns stay pure): if this stack outnumbers the nearest winnable
// besieger -> attackArmy it; the won battle lifts the siege. ok=1 ->
// stx.phase="relief", stall reset, dest cleared. Besiegers too strong ->
// falls through to dodge/shelter (no suicide). Combined-arms relief
// (converge fist+L2, merge, attack) deliberately NOT done: it would merge
// the two lanes Paul built - v2.26 candidate only.
// New logs: WAR|<fn>|relief|attack|x,y|town=<name>|str=N|fist=N|ok=1 and
// the L2-tagged twin in lane 2.
//
// v2.26 (2026-12-16, campaign-19 postmortem, Paul approved all five plus
// the drive): the 135k ottoman fist spent campaign 19 as a FIRE BRIGADE -
// average relief battle 7.8k besieger vs 132k fist, both lanes dogpiling
// the same target, conquest stalled (15 captures t0-20 -> 7 in t20-50).
// Fixes: (1) RELIEF TRIPWIRE - a stack only relieves within 8 tiles of
// itself, which also pins the fist to its current zone; (2) THREAT FLOOR -
// besiegers under 2000 are ping sieges for garrison+reinforce; (3) ROLE
// SPLIT - L2 is the fire brigade (any winnable), the fist only breaks
// sieges >= 15000 unless L2 is dead; (4) DEDUPE - stx.rlx/rly/rlt claims
// the lane's relief target for the turn, the other lane skips it: one
// besieger, one stack; (5) MUSTER_CAP 60000 - donors past the cap stay
// separate as local reserves; (6) RECRUITMENT DRIVE (Paul: "a siege should
// result in recruitment drive around besieged region") - execDrive flips
// our regions within 6 tiles of a besieged town to military production
// while the siege lives, econ turns included. New logs:
// STEER|DRIVE|<fn>|siege=<towns>|milRegions=N, WAR|muster|<fn>|cap|fist=N.
//
// v2.27 (2026-12-16, campaign-20 postmortem, Paul ruled "build all" for
// A+B+M7): (A) COMBINED-ARMS RELIEF - a besieger too strong for the fist
// alone but under fist+L2 at 115% gets the lanes merged (L2.mergeInto the
// fist, then attack) when L2 already sits on/next to the fist; lane 2 is
// spent, a one-time emergency move. (B) FIST RECOVERY FLOOR - under 15000
// the fist stands down all offense, shelters, pulls donors and remusters.
// (M7) MERCENARY MUSTER - the Squirrel side cannot hire, so it logs
// WAR|<fn>|MERCREQ|x,y|budget=N|lane=..|reason=..|def=N (one per stack per
// turn) and the Lua relay ai_bridge_io.lua executes the EOP hire from the
// tile's regional pool (createUnit + faction.money charge + currentPool
// decrement), logging WAR|<fn>|MERC|hire|... back into the feed.

// v2.21.1 (2026-12-16): ENEMY-ONLY CLUSTERS (Paul: "the priority should be:
// clear clusters from enemies, ignore neutrals so you can move on after
// clearing the enemies"). zoneCluster now accepts only kill-list owners and
// rebels (slave); neutral towns inside a circle are invisible to it, so a
// cleared circle goes CLEAN and the next zone begins. kill= is therefore
// BOTH the LTGD attitude feed AND the cluster enemy-set definition.

// v2.21 (2026-12-16, campaign 15 turn ~50 doctrine shift): Paul's ruling after
// the 50-turn run (Constantinople taken but Anatolia overrun, bosnian gains
// reversed): "instead of whole-faction elimination, consider PROVINCE CLUSTERS
// to clear (everything in X radius around Adrianople / Milas / Berat / Konya);
// for bosnia pick LEAST DEFENDED provinces or attack 2 AT ONCE". New STEER keys:
//   zone=A:R+B:R  staged clear-clusters: enemy settlements within R tiles of
//                 anchor settlement A (dx*dx+dy*dy <= R*R); anchor tiles cached
//                 in persistent zanchor (tiles never move = lookup table).
//                 Within a circle pick LEAST-DEFENDED (garrison strength, else
//                 pop/50+300), tie-break nearest fist.
//   guard=A:R     defence circles: an enemy settlement inside a guard circle
//                 jumps the queue (defence before offence).
// LANE 2: a second stack (topStacks second) works the SECOND-least-defended
// target of the active circle ("attack 2 at once"), own execState2 lane, L2
// tags, never merged by tryMuster (skipIdx). Both lanes finish a laid siege
// before repicking (no abandoning sieges). Kill mode without zone/guard is the
// legacy behavior, unchanged. New ATLAS order dumps every settlement
// (name|tile|owner|pop|castle) so the chat side can draw the low-res map.

// v2.20 (2026-12-16, campaign 15 restart): (1) Paul's FOW ruling - "assume you
// can always see" neighbouring factions - the kill-front and SNAP FOESET fog
// tests are GONE (fowVisible answers for the current hotseat viewer, not the
// faction's intel; the v2.19 3-tile proxy is superseded). (2) Leaderless-fist
// fix: strongestStack prefers a leadered stack at >= half the top strength,
// and a captain-led stuck fist falls back to moveTo instead of idling
// (bosnia: "no leader to relocate" for 10+ rounds). (3) DEFAULT_FACTIONS now
// ottoman,bosnia - the Lua relay config delivery never landed live, so the
// defaults are the real arming path at a fresh campaign load.

// v2.16 (2026-12-16): CAMPAIGN 10 SWITCH - the bridge plays the OTTOMANS.
// steerDefaults + DEFAULT_FACTIONS now arm ottoman (on, live, def=3, garrison,
// exec; dryrun comes from policy.txt so it can be flipped per M15). Cyprus
// campaign parked: its policy line is commented out in ai_bridge/policy.txt,
// its plan preserved there. Paul's test brief: free hand, prove competence,
// econ steering on.
//
// v2.15 (2026-12-16): ECONOMIC + PERCEPTION STEERING (M18 + knob catalogue) - new
// STEER keys, all applied in the aiTurn hook before the AI plans, all persisted:
//   recBias=N           faction-wide unit-recruitment bias, written to EVERY unit
//                       category via productionAi.setRecruitBias (negative throttles;
//                       per-region controllers re-seed from it each production pass)
//   milRegions=N        productionAi.militaryRegionCount - DURABLE bias knob (the
//                       engine maintains it incrementally and never recomputes it);
//                       write high = "enough military centres", settlements go finance
//   policy=0-4          ltgd.policy doctrine dial (0 intense war 1 war 2 skirmish
//                       3 build up 4 survive)
//   troopStatus=0-3     ltgd.troopStatus troop perception (3 = enough: the director
//                       stops believing it is short of troops)
//   freeStr=N           faction.aiStats().freeArmyStrength inflation (LTGD believes
//                       its force targets met; recomputed each AI turn, so re-written
//                       here every aiTurn)
//   spend=0.0-1.0       faction.spendingLimit, the assistants' spend-vs-save balance
//   prodType=S:T+S:T    per-settlement RegionProductionAi.productionType (0 balanced
//                       1 finance 2 military 3 growth 4 culture), S = settlement
//                       internal name, e.g. prodType=Paphos:1+Corycos:2
//
// v2.6 (2026-12-15): AWARENESS LAYER - module-side world model + threat radar
// ("the module remembers, chat decides"). Fair play by construction: only foreign
// armies inside our detection zones are ever recorded (own settlements r5 per Paul's
// >=5-tile ruling, own field armies/navies r3, manual zones as watchtower proxy).
// State lives in persistent (survives save/load; a script_reload re-baselines - the
// first sweep then reports everything as NEW, which is safe). Verbs: AWARE, ZONE
// add/del/list, AWARECFG on/off/set. Also: guarded require + breadcrumbs + safeOn,
// the self-heal candidates for the silent campaign-start MODULE FAILED (hit at BOTH
// campaign #4 20:46:33 and #5 21:05:56 starts; only a manual reload brought it up).
local persistent = null
try {
    persistent = require("game.persistent")
    try { ::game.log("AIB:LOAD|stage=require|ok") } catch (eLr) {}
} catch (eRequire) {
    // minimal stand-in so the rest of the module still loads; nothing persists
    persistent = { aiBridge = {} }
    try { ::game.log("AIB:LOAD|stage=require|FAILED|" + eRequire) } catch (eLr2) {}
}

// ---------------------------------------------------------------- tuning
local POLL_EVERY = 10     // campaign ticks between bus polls
local BEAT_EVERY = 120    // campaign ticks between heartbeats
local POP_EVERY  = 30     // campaign ticks between popup scans (during a bridged turn)
local MAX_DONE   = 400    // remembered order seqs (bounded)

local AIB = "AIB:"

// ---------------------------------------------------------------- state
local aiFactions = {}     // internal name -> true (hotseat slots we bridge)
local aiauto     = {}     // internal name -> true (auto AI-handover at ENDTURN armed)
local tickN      = 0
local popSeen    = {}     // ui.events message id -> true, cleared per bridged turn
local bridgeOn   = false
local busReady   = false  // READY logged once, on first successful syslog tap
// v2.28 (2026-12-17) badge handshake: once the tap is live we ASK the Lua relay for the
// hotseat AI-badge set (AIB:CFGREQ) until it answers with AIB:CFG|factions=... or
// AIB:CFGNONE. The old blind push (relay re-sends config.txt every 10 s until the
// aib_cfg counter reads 1) never landed in campaigns 14-15: the pushes went out before
// the tap was armed, and a stale saved counter could stop them altogether.
local cfgSeen    = false
local cfgReqN    = 0
local cfgLastCsv = ""     // last badge set applied in this script world (dedups repeat answers)
// pollBus runs ~250x/s (test load 2026-12-17: CFGREQ n=1..3 went out within 0.2 s and
// all three were answered), so ask every 1500 polls (~6 s), at most 20 times
const CFGREQ_EVERY = 1500
// v2.7 pending-move watchdog (2026-12-15, Paul ruling: a stalled MOVE must
// automatically retry with a DIFFERENT mode of movement, and movement points
// must be visible to the driver). Entries: { ld, ox, oy, dx, dy, seq, mp0,
// age, state } - state 0 = ordered, 1 = walking, 3 = fallback issued.
local pendingMoves = []

// NOTE: mpStr/leaderMp are declared here at the top of the file on purpose -
// Squirrel compiles forward references as root-table lookups (null at runtime),
// and runOrder/emitSnap call these helpers.
function mpStr(mp) {
    if (mp == null) return "?"
    if (mp < 0) return "-1"
    local mr = ((mp >= 0) ? (mp * 10.0 + 0.5) : (mp * 10.0 - 0.5)).tointeger()
    return "" + (mr / 10.0)
}

function leaderMp(ld) {
    if (ld == null || !ld.valid) return -1.0
    local mp = -1.0
    try { mp = ld.movementPoints } catch (e) {}
    return mp
}

// v2.9 AI steering, Paul rulings 2026-12-15: instead of hand-moving every
// stack, overwrite the weights/objectives the NATIVE campaign AI computes
// each turn. The LTGD hands the calculateLtgd hook a borrowed WRITABLE view
// after it reads its per-turn parameters and before anything downstream acts
// (ai_long_term_goal_director.cpp:130 fires between the attitude passes and
// the strategy director), so attitude writes there steer THIS turn's
// decisions. FactionAttitude: invadePriority organic band ~250-800; the
// strategy director hands its single attack slot to the highest. Production
// personas go through the aiTurn hook's FactionProductionAi view.
// v2.9: policies are PER FACTION, keyed by internal name - the STEER order's
// faction field selects the policy, so bosnia and ottoman run different war
// plans. kill entries may carry an explicit invadePriority:
//   kill=byzantium:800+aydin:600+karaman:500
// The FIRST entry also gets mustInvade (single attack slot -> highest
// priority), which STAGES the plan: Constantinople first, then Candar
// (faction aydin in this mod - the Candaroglu hold Sinop/Kastamonu inside
// it), then Karaman.
// NOTE: the steering functions live BELOW the st (persistent state) block on
// purpose: they capture st, and this dialect compiles references to
// not-yet-declared locals as ROOT lookups (= null) - the v2.8 single-policy
// version had exactly that bug sleeping in steerSave/steerLoad.
local steerDumped = false
// log hygiene (2026-12-15): STREE/SCROLLKEYS diagnostic dumps are OFF by
// default; runOrder's SCROLLDBG verb writes this, so it is declared up here.
local scrollDbg = false

local facIdCache = {}
function facId(name) {
    if (name in facIdCache) return facIdCache[name]
    local n = 0
    try { n = ::game.factionCount() } catch (e) { return -1 }
    for (local i = 0; i < n; i++) {
        local f = null
        try { f = ::game.faction(i) } catch (e) { continue }
        if (f != null && f.valid) {
            local fn = ""
            try { fn = f.name } catch (e) {}
            local ix = -1
            try { ix = f.index } catch (e) {}
            if (fn != "" && !(fn in facIdCache)) facIdCache[fn] <- ix
            if (fn == name) return ix
        }
    }
    return -1
}

if (!("aiBridge" in persistent)) persistent.aiBridge <- {}
local st = persistent.aiBridge
if (!("done" in st)) st.done <- []
if (!("factions" in st)) st.factions <- []
if (!("aiauto" in st)) st.aiauto <- []
// v2.6 awareness state (encoded pipe-strings, same convention as st.done/st.aiauto)
if (!("awPrev" in st)) st.awPrev <- []   // contacts from last sweep: fac|name|x|y|str|units
if (!("awMan"  in st)) st.awMan  <- []   // manual zones: x|y|r|label
if (!("awOn"   in st)) st.awOn   <- true
// v2.8 steering policy (k=v strings, same convention as st.done/st.aiauto)
if (!("steer"  in st)) st.steer  <- []
local steerPol = {}   // faction internal name -> policy table

function steerGet(name) {
    if (!(name in steerPol)) {
        steerPol[name] <- { on = false, kill = "", ignore = "", defendType = -1,
                            invadePriority = 800, buildingPersona = -1, troopPersona = -1,
                            log = true, live = false, garrison = -1, exec = -1, dryrun = 0,
                            recBias = -999, milRegions = -1, policy = -1, troopStatus = -1,
                            freeStr = -1, spend = -1.0, prodType = "", zone = "", guard = "",
                            econ = 0, maxwars = 2, nm = name, auto = 0,
                            hkill = "", hzone = "", hguard = "", autoSig = "", naval = "" }
    }
    return steerPol[name]
}

// a human slot in LIVE steering mode keeps its engine AI: the pre-turn and
// turn-start reclaim hooks must leave it alone (steer live=1 = the test mode).
function facWantsLive(name) {
    if (name in steerPol) { local p = steerPol[name]; return p.on && p.live }
    return false
}

function applySteerKv(name, k, v) {
    local p = steerGet(name)
    if (k == "on") p.on = (v == "1" || v == "true" || v == "on")
    else if (k == "kill") { p.kill = v; p.hkill = v }
    else if (k == "zone") { p.zone = v; p.hzone = v }
    else if (k == "guard") { p.guard = v; p.hguard = v }
    else if (k == "auto") { p.auto = (v == "1" || v == "true" || v == "on") ? 1 : 0; p.autoSig = "" }
    else if (k == "ignore") p.ignore = v
    else if (k == "defendType") p.defendType = v.tointeger()
    else if (k == "invadePriority") p.invadePriority = v.tointeger()
    else if (k == "buildingPersona") p.buildingPersona = v.tointeger()
    else if (k == "troopPersona") p.troopPersona = v.tointeger()
    else if (k == "garrison") p.garrison = (v == "1" || v == "true" || v == "on") ? 1 : 0
    else if (k == "exec") p.exec = (v == "1" || v == "true" || v == "on") ? 1 : 0
    else if (k == "dryrun") p.dryrun = (v == "1" || v == "true" || v == "on") ? 1 : 0
    else if (k == "recBias") p.recBias = v.tointeger()
    else if (k == "milRegions") p.milRegions = v.tointeger()
    else if (k == "policy") p.policy = v.tointeger()
    else if (k == "troopStatus") p.troopStatus = v.tointeger()
    else if (k == "freeStr") p.freeStr = v.tointeger()
    else if (k == "spend") p.spend = v.tofloat()
    else if (k == "prodType") p.prodType = v
    else if (k == "econ") p.econ = v.tointeger()
    else if (k == "maxwars") p.maxwars = v.tointeger()
    else if (k == "log") p.log = !(v == "0" || v == "false")
}

function steerSave() {
    st.steer = []
    foreach (name, p in steerPol) {
        local ent = ""
        if (p.on) ent += "|on=1"
        if (p.hkill != "") ent += "|kill=" + p.hkill        // v2.30: the hand plan is saved, never the overlay
        if (p.hzone != "") ent += "|zone=" + p.hzone
        if (p.hguard != "") ent += "|guard=" + p.hguard
        if (p.auto == 1) ent += "|auto=1"
        if (p.ignore != "") ent += "|ignore=" + p.ignore
        if (p.defendType >= 0) ent += "|defendType=" + p.defendType
        if (p.invadePriority != 800) ent += "|invadePriority=" + p.invadePriority
        if (p.buildingPersona >= 0) ent += "|buildingPersona=" + p.buildingPersona
        if (p.troopPersona >= 0) ent += "|troopPersona=" + p.troopPersona
        if (!p.log) ent += "|log=0"
        if (p.garrison >= 0) ent += "|garrison=" + p.garrison
        if (p.exec >= 0) ent += "|exec=" + p.exec
        if (p.dryrun == 1) ent += "|dryrun=1"
        if (p.recBias != -999) ent += "|recBias=" + p.recBias
        if (p.milRegions >= 0) ent += "|milRegions=" + p.milRegions
        if (p.policy >= 0) ent += "|policy=" + p.policy
        if (p.troopStatus >= 0) ent += "|troopStatus=" + p.troopStatus
        if (p.freeStr >= 0) ent += "|freeStr=" + p.freeStr
        if (p.spend >= 0) ent += "|spend=" + p.spend
        if (p.econ > 0) ent += "|econ=" + p.econ
        if (p.maxwars != 2) ent += "|maxwars=" + p.maxwars
        if (p.prodType != "") ent += "|prodType=" + p.prodType
        if (p.live) ent += "|live=1"
        if (ent != "") st.steer.append(name + ent)
    }
}

function steerLoad() {
    if (!("steer" in st)) return
    foreach (row in st.steer) {
        local fields = row.split("|")
        // legacy v2.8 rows were bare k=v strings of the old single global
        // policy - that was the bosnia policy, so load them there.
        local fname = "bosnia"
        local start = 0
        if (fields.len() > 1) { fname = fields[0]; start = 1 }
        for (local i = start; i < fields.len(); i++) {
            local kv = fields[i].split("=")
            if (kv.len() < 2) continue
            applySteerKv(fname, kv[0], kv[1])
        }
    }
}

// v2.16 default plan (campaign 10): the bridge plays the OTTOMANS - Paul's
// 2026-12-16 rulings: fresh campaign, cyprus parked; FREE HAND "prove
// competence" (no staged kill list - the bridge plans doctrine, theatres and
// targets itself, war moves still gated by the M15 dryrun cycle); econ
// steering ON (v2.15 keys, applied judiciously from SNAP observations, not
// blindly). The cyprus campaign-9 plan is preserved commented out in
// ai_bridge/policy.txt. steerDefaults must not re-arm cyprus behind that
// file. Ottoman seat: picked at the hotseat screen, flipped to a live engine
// AI (native AI plays the turn, bridge steers + executes); garrison on,
// executor on, DRY for round 1. STEER orders can still override all live.
function steerDefaults() {
    local o = steerGet("ottoman")
    o.on = true
    o.live = true
    if (o.defendType < 0) o.defendType = 3
    if (o.garrison < 0) o.garrison = 1
    if (o.exec < 0) o.exec = 1
    steerSave()
    // logAib is declared further down (helpers section): calling it from here
    // would be a forward ref (root lookup = null at runtime). Log directly.
    try { ::game.log(AIB + "CFG|steer-defaults|ottoman|on=1,live=1,def=" + o.defendType
                     + ",garn=" + o.garrison + ",exec=" + o.exec) } catch (eL) {}
}

steerLoad()
try { ::game.log("AIB:LOAD|stage=state-init|ok") } catch (eLs) {}

// ---------------------------------------------------------------- helpers
function logAib(msg) { ::game.log(AIB + msg) }

function fac(name) {
    try { return ::game.campaign().factionByName(name) } catch (e) { return null }
}

function inSet(set, v) { return v in set && set[v] }

function csvToList(csv) {
    local out = []
    foreach (p in csv.split(",")) {
        local t = p.strip()
        if (t.len() > 0) out.append(t)
    }
    return out
}

function markDone(seq) {
    st.done.append(seq)
    while (st.done.len() > MAX_DONE) st.done.remove(0)
}

function seqDone(seq) { foreach (d in st.done) if (d == seq) return true; return false }

function ack(seq, ok, info) { logAib("ACK|seq=" + seq + "|" + (ok ? "ok" : "err") + "|" + info) }

function localName() {
    try {
        local f = ::game.localFaction()
        if (f != null && f.valid) return f.name
    } catch (e) {}
    return ""
}

function facPc(f) {
    // isPlayerControlled: 1 human, 0 AI (read defensively)
    try { return f.isPlayerControlled } catch (e) { return 1 }
}

// ---------------------------------------------------------------- AI handover
// Hand over: flip ownership to the engine AI. FREEZE-THROUGH (2026-12-15, campaign
// #6): aiFrozen is now set to 1 BEFORE the flip and stays 1. The engine acts at the
// ownership flip (faction.cpp creates the AI controller and calls start_turn there,
// gated on !m_ai_frozen) - with frozen=1 that call is SKIPPED, so the engine AI no
// longer moves our armies / spends the treasury during the pc=0 phase, and the
// assistant's flip-time start_turn at reclaim is skipped the same way. The cycle
// does NOT stall: the turn-finished gate returns true when the AI turn never
// started (paralysis only bites if frozen is set AFTER start_turn began).
// Old behavior (unfreeze at handover so the AI_FACTION acts) is RETIRED: it was
// the auto-recruitment and the round-5 army moves (fort march, Corycos split).
// v2.33: the slot's own pc before the bridge first touched it, so a faction dropped from
// the bridged set can be handed back exactly as the hotseat screen made it.
function notePc(name, f) {
    if (!("origPc" in st)) st.origPc <- {}
    if (name in st.origPc) return
    local pc0 = -1
    try { pc0 = f.isPlayerControlled ? 1 : 0 } catch (e) { pc0 = -1 }
    if (pc0 >= 0) st.origPc[name] <- pc0
}

function releaseSlot(name, why) {
    local f = fac(name)
    if (f == null || !f.valid) return
    local pc0 = -1
    if (("origPc" in st) && (name in st.origPc)) pc0 = st.origPc[name]
    try { f.aiFrozen = 0 } catch (e) {}
    if (pc0 >= 0) { try { f.isPlayerControlled = pc0 } catch (e2) {} }
    if (("origPc" in st) && (name in st.origPc)) st.origPc.$rawdelete(name)
    if (name in aiauto) aiauto.$rawdelete(name)
    logAib("AIEV|release|" + name + "|why=" + why + "|pc=" + facPc(f) + "|orig=" + pc0)
}

function handoverToAi(name) {
    local f = fac(name)
    if (f == null || !f.valid) { logAib("AIEV|handover|err|" + name + "|missing") ; return false }
    notePc(name, f)
    try { f.aiFrozen = 1 } catch (e) { logAib("AIEV|handover|" + name + "|aiFrozen-refused") ; return false }
    try { f.isPlayerControlled = 0 } catch (e) { logAib("AIEV|handover|" + name + "|pc-refused") ; return false }
    logAib("AIEV|handover|" + name + "|pc=" + facPc(f) + "|frozen=1")
    return true
}

// Reclaim: take ownership back for the human, then freeze the assistant AI so
// bridge orders own the turn completely.
function reclaimFromAi(name, why) {
    local f = fac(name)
    if (f == null || !f.valid) { logAib("AIEV|reclaim|err|" + name + "|missing") ; return false }
    notePc(name, f)
    // v2.33: never seize a slot the hotseat screen did not make human (an engine-AI faction)
    if (("origPc" in st) && (name in st.origPc) && st.origPc[name] == 0 && why != "order") {
        logAib("AIEV|reclaim|" + name + "|skip|why=" + why + "|not a human slot")
        return false
    }
    try { f.isPlayerControlled = 1 } catch (e) { logAib("AIEV|reclaim|" + name + "|pc-refused|why=" + why) ; return false }
    try { f.aiFrozen = 1 } catch (e) {}
    logAib("AIEV|reclaim|" + name + "|why=" + why + "|pc=" + facPc(f))
    return true
}

function aiautoOn(name) { return inSet(aiauto, name) }

// v2.9 (Paul 2026-12-15): hand a hotseat HUMAN slot to a LIVE engine AI right
// before its turn starts (frozen=0 so the AI controller acts at the flip).
// Used for steer-only slots picked on the hotseat screen (ottoman: it rotates
// as AI in the round roster, no clicking) and for LIVE-steered human slots
// (bosnia test). Fires at PreFactionTurnStart (race-free: before the slot
// begins) with a FactionTurnStart safety net.
function flipToAi(f, name, why) {
    try { f.aiFrozen = 0 } catch (e) { logAib("STEER|AUTOAI|" + name + "|err|aiFrozen-refused|" + why); return false }
    try { f.isPlayerControlled = 0 } catch (e) { logAib("STEER|AUTOAI|" + name + "|err|pc-refused|" + why); return false }
    logAib("STEER|AUTOAI|" + name + "|why=" + why + "|pc=" + facPc(f) + "|frozen=0 (engine AI plays the slot)")
    return true
}

function saveAiauto() {
    st.aiauto = []
    foreach (n, v in aiauto) { if (v) st.aiauto.append(n) }
}

function loadAiauto() {
    aiauto = {}
    foreach (n in st.aiauto) aiauto[n] <- true
}

// freeze the native campaign AI of every bridged faction the human owns (idempotent;
// re-applied on every campaign map load and turn start, so a save/load cannot let it slip).
// AI-HANDED factions are left alone: freezing them would paralyse them mid-cycle.
function freezeAll() {
    foreach (name, _ in aiFactions) {
        local f = fac(name)
        if (f != null && f.valid) {
            if (facPc(f) == 0) continue
            try { f.aiFrozen = 1 } catch (e) { logAib("EVT|WARN|aiFrozen refused for " + name) }
        }
    }
}

function saveFactions() {
    st.factions = []
    foreach (name, _ in aiFactions) st.factions.append(name)
}

// v2.9 (Paul 2026-12-15): a SECOND steered faction. The ottomans are a pure
// AI slot (never human in the hotseat roster): bridged for monitoring + AI
// steering ONLY. fs_map.lua rewrites config.txt from the hotseat screen picks,
// so the union below is the durable way to keep them bridged. steerOnly marks
// the class difference: handover/reclaim/freeze/aiauto (the human-slot
// machinery) must NEVER fire for these - reclaiming an AI slot would seize it
// as a dead human slot and freeze the engine AI out of its own turn.
// 2026-12-16 campaign 10 (Paul): the bridge plays the OTTOMANS - no extra
// steered factions; the roster is the hotseat pick (ottoman) + liveOnly
// poland (hands-off engine-AI slot if ever picked).
const EXTRA_STEER_FACTIONS = ""
// v2.10 (Paul 2026-12-15): LIVE-ONLY slots - human roster slots handed to the
// engine AI with NO steering (Paul stands as them, hands off; the native AI
// plays them organically). Poland in campaign 8: Paul picks it as his slot,
// the bridge keeps it AI - no policies, no attitude writes, no snapshots.
// v2.28 (2026-12-17): emptied. The hotseat AI badge is now the one source of which
// factions the bridge takes (Paul: "connect everything automatically to the AI button");
// a hard-coded poland slot would override the player's own pick.
const LIVE_SLOTS = ""
local steerOnly = {}
local liveOnly = {}

// v2.28: publish the bridged set for other modules (strategist.nut reads
// ::EX.aibBridged to know which factions to analyse). Live-only slots are
// excluded: the bridge never steers those. Same ::EX convention as bejaia /
// client_ruler / fief_reform.
function exportBridged() {
    try {
        if (!("EX" in getroottable())) ::EX <- {}
        local lst = []
        foreach (name, _ in aiFactions) if (!(name in liveOnly)) lst.append(name)
        if ("aibBridged" in ::EX) ::EX.aibBridged = lst
        else ::EX.aibBridged <- lst
    } catch (eEx) {}
}
function facIsHumanSlot(name) { return !(name in steerOnly) }

// v2.10: ONE predicate for "this slot must be engine-AI-controlled" - the
// continuous-handover contract (Paul: AI just before the turn starts, AI
// right after it ends, AI between turns). All flip points key on it:
//   steerOnly (ottoman)  - steered AI slot
//   liveOnly  (poland)   - engine AI, no steering
//   policy live (bosnia) - live-steered human slot (escape: STEER live=0)
function facWantsAiSlot(name) {
    if (name in steerOnly) return true
    if (name in liveOnly) return true
    if (name in steerPol) { local p = steerPol[name]; return p.on && p.live }
    return false
}

// v2.10b: round-start / load sweep - flip every AI-designated bridged slot
// (facWantsAiSlot) to the engine AI. Closes the campaign-start window where a
// roster slot sat human for the whole first human phase and queued diplomacy
// offers (the campaign-8 stall, Paul's diagnosis).
// ORDERING (hit live 2026-12-15): this engine runs Quirrel 4, which resolves
// free identifiers at COMPILE time against already-declared root slots - a
// function referenced above its definition is "Unknown variable [...]" and the
// whole mod fails to load. aiSlotSweep MUST stay below facWantsAiSlot.
function aiSlotSweep(why) {
    foreach (name, _ in aiFactions) {
        if (!facWantsAiSlot(name)) continue
        local f = fac(name)
        if (f != null && f.valid && facPc(f) == 1) flipToAi(f, name, why)
    }
}

// rebuild aiFactions + steerOnly + liveOnly from persistent state (reload / campaign-load paths)
function restoreFactions() {
    aiFactions = {}
    steerOnly = {}
    liveOnly = {}
    foreach (n in st.factions) aiFactions[n] <- true
    foreach (n in csvToList(EXTRA_STEER_FACTIONS)) {
        aiFactions[n] <- true
        steerOnly[n] <- true
    }
    foreach (n in csvToList(LIVE_SLOTS)) {
        aiFactions[n] <- true
        liveOnly[n] <- true
    }
    bridgeOn = true
    exportBridged()
}

// v2.29 (2026-12-17): re-attach the persistent state after a script_reload / save load.
// The engine runs module bodies BEFORE it restores `persistent` (ScriptReload.cpp step 4:
// PersistSq::decodeNamespaces clears the root table and rawsets a freshly decoded table per
// key), so the `st` grabbed at module load is an empty stand-in from then on: everything the
// bridge wrote went to a table no save ever sees, and the restored state was never read.
// Called at the top of every event hook; an identity compare when nothing changed.
function rebindState() {
    if (!("aiBridge" in persistent)) persistent.aiBridge <- st     // nothing restored: keep ours
    local ps = persistent.aiBridge
    if (ps == st) return false
    st = ps
    if (!("done" in st)) st.done <- []
    if (!("factions" in st)) st.factions <- []
    if (!("aiauto" in st)) st.aiauto <- []
    if (!("awPrev" in st)) st.awPrev <- []
    if (!("awMan"  in st)) st.awMan  <- []
    if (!("awOn"   in st)) st.awOn   <- true
    if (!("steer"  in st)) st.steer  <- []
    steerPol = {}
    steerLoad()
    if (st.factions.len() > 0) {
        restoreFactions()
        loadAiauto()
    }
    try { ::game.log(AIB + "LOAD|state-rebound|factions=" + st.factions.len() + "|steer=" + st.steer.len()
                     + "|done=" + st.done.len()) } catch (eRb) {}
    return true
}

function applyConfig(csv) {
    // v2.9 guard: an EMPTY factions line (config.txt sits between hotseat
    // screen toggles; the relay re-sends it every 10 s) must not unbridge the
    // running set. Keep the current set and let the defaults/restore paths
    // own the fallback.
    local inList = csvToList(csv)
    if (inList.len() == 0) {
        try { ::game.log(AIB + "CFG|empty-ignored|kept=" + (st.factions.len() > 0 ? "persistent" : "defaults")) } catch (eL) {}
        return
    }
    aiFactions = {}
    steerOnly = {}
    liveOnly = {}
    foreach (n in inList) aiFactions[n] <- true
    foreach (n in csvToList(EXTRA_STEER_FACTIONS)) {
        aiFactions[n] <- true
        steerOnly[n] <- true
    }
    foreach (n in csvToList(LIVE_SLOTS)) {
        aiFactions[n] <- true
        liveOnly[n] <- true
    }
    saveFactions()
    exportBridged()
    freezeAll()
    bridgeOn = true
    local autoList = ""
    foreach (n, _ in aiauto) autoList += (autoList == "" ? "" : ",") + n
    logAib("CFGOK|factions=" + csv + "|aiauto=" + (autoList == "" ? "-" : autoList))
    try { ::game.setEventCounter("aib_cfg", 1) } catch (e) {}   // tells the Lua relay to stop re-sending
}

// 2026-12-14 crash-postmortem patch: persistent state does NOT survive script_reload
// (st.factions came up empty live -> reclaim hooks unarmed -> our slots got AI-played
// with the local faction stuck AI-owned, and the live UI crashed on a mid-cycle
// settlement capture). Hardcoded fallback so the safety net can never go unarmed:
// the fixed campaign set with AIAUTO armed. The Lua relay's config.txt re-send still
// overrides this whenever it lands.
// 2026-12-15 campaign 7 (Bosnia): the hotseat runs a single
// bridged faction: the Bosnian kingdom vs the Ottoman/Serbian/Sava war bloc.
// Keep in sync with ai_bridge/config.txt (written by the hotseat screen).
// 2026-12-16 campaign 9 (hotseat): the bridge plays JUST CYPRUS (Paul,
// reiterated: "not bosnia or ottomans" - those run as plain native AI).
// poland stays a liveOnly hands-off slot via LIVE_SLOTS. Keep in sync with
// ai_bridge/config.txt (rewritten by the hotseat screen with its pick list).
// v2.16 (2026-12-16): CAMPAIGN 10 - the bridge plays the OTTOMANS (Paul:
// "this time we will start as ottomans to see how you perform" - free hand,
// prove competence, econ steering ON; cyprus campaign parked). Single bridged
// seat pattern unchanged: picked at the hotseat screen, flipped to a live
// engine AI, native AI plays, hooks steer + execute. Executor starts DRY
// (M15): one full cycle reviewed, then dryrun=0 via policy edit + order.
// poland stays a liveOnly hands-off slot via LIVE_SLOTS. Keep in sync with
// ai_bridge/config.txt (rewritten by the hotseat screen with its pick list).
// v2.20 (2026-12-16, campaign 15 restart): ottoman AND bosnia bridged, matching
// ai_bridge/config.txt. The Lua relay's config.txt re-send never landed live
// (campaigns 14-15: no CFG echo at load, defaults were the real arming path),
// so the DEFAULTS now carry the full campaign-15 pair; the AIB:CFG bus order
// remains the override when the set changes.
// v2.28 (2026-12-17): now only the FALLBACK - the hotseat AI badges (CFGREQ handshake,
// applyBadgeConfig) replace this set as soon as the relay answers.
// v2.33 (2026-12-17, the Bosnia stall): EMPTY. The fallback armed ottoman+bosnia in the
// half second before the badge answer; Bosnia's turn began in that gap, the pre-turn
// reclaim seized the (engine-AI) Bosnian slot as a frozen human seat, and the badge set
// (ottoman only) then dropped it without giving it back - the round waited on Bosnia.
// The CFGREQ badge handshake answers within a second on every load, so nothing is bridged
// until it does.
const DEFAULT_FACTIONS = ""

function armAiautoDefaults() {
    aiauto = {}
    foreach (name, _ in aiFactions) if (facIsHumanSlot(name) && !(name in liveOnly)) aiauto[name] <- true
    saveAiauto()
}

function armDefaults(why) {
    applyConfig(DEFAULT_FACTIONS)
    armAiautoDefaults()
    if ("cfgSrc" in st) st.cfgSrc = "defaults"    // v2.28: a later badge answer replaces this set
    else st.cfgSrc <- "defaults"
    // v2.9: this is also the POLLBUS fallback path (live 2026-12-15: in the
    // hotseat flow campaignMapLoaded can lag behind the first slot - only
    // TURNPRE fired, so the war plans never armed on their own). Arm them
    // here too so every path that arms defaults arms the steering policies.
    steerDefaults()
    logAib("CFG|defaults-armed|why=" + why)
}

// v2.28 (2026-12-17): the hotseat AI badges decide which factions the bridge takes.
// Arrives as AIB:CFG|factions=... in answer to our AIB:CFGREQ (see pollBus).
//   - new campaign (turn 0), nothing bridged yet, or the bridged set came from the
//     DEFAULT_FACTIONS fallback  -> the badge set replaces it.
//   - a SAVED campaign (turn > 0) whose set already came from badges -> the save wins,
//     because config.txt only holds whatever the hotseat screen last wrote.
// Every badge faction gets live steering (native AI plays it, the bridge steers) unless
// a policy for it is already on; policy.txt (re-pumped by the relay right after this
// answer) then adds the war plan. STEER live=0 still turns a faction into a frozen
// order-driven puppet.
function applyBadgeConfig(csv) {
    // a second answer (several CFGREQs in flight, or the old 10 s push) with the same
    // set changes nothing - skip it instead of re-flipping the slots.
    // 2026-12-17 fix (campaign-33 stall): the Squirrel VM persists across campaigns
    // in one game process, so cfgSeen/cfgLastCsv from the PREVIOUS campaign silently
    // swallowed the first answer of a fresh campaign with the SAME badge set ->
    // badges-applied never fired, aiSlotSweep never flipped the slots to AI, and the
    // hotseat round never started (game idled on the map, engine waiting for a
    // "human"). Turn 0 = fresh campaign: always apply, regardless of cfgLastCsv.
    local turnB = -1
    try { turnB = ::game.campaign().turnNumber } catch (eTb) { turnB = -1 }
    if (cfgSeen && csv == cfgLastCsv && turnB > 0) return
    cfgSeen = true
    local want = csvToList(csv)
    if (want.len() == 0) {
        logAib("CFG|badges-none|kept=" + (st.factions.len() > 0 ? "saved" : "defaults"))
        return
    }
    local src = ("cfgSrc" in st) ? st.cfgSrc : ""
    if (turnB > 0 && src == "badges" && st.factions.len() > 0) {
        local saved = ""
        foreach (sn in st.factions) saved += (saved == "" ? "" : ",") + sn
        logAib("CFG|badges-ignored|turn=" + turnB + "|saved=" + saved + "|badges=" + csv)
        return
    }
    local wantSet = {}
    foreach (wn in want) wantSet[wn] <- true
    local dropped = []
    foreach (on, _ in aiFactions) if (!(on in wantSet)) dropped.append(on)
    applyConfig(csv)
    armAiautoDefaults()
    foreach (dn in dropped) releaseSlot(dn, "badges-dropped")
    foreach (bn in want) {
        local bp = steerGet(bn)
        if (!bp.on) {
            bp.on = true
            bp.live = true
            if (bp.defendType < 0) bp.defendType = 3
            if (bp.garrison < 0) bp.garrison = 1
        }
    }
    steerSave()
    aiSlotSweep("badges")
    if ("cfgSrc" in st) st.cfgSrc = "badges"
    else st.cfgSrc <- "badges"
    cfgLastCsv = csv
    logAib("CFG|badges-applied|turn=" + turnB + "|factions=" + csv)
}

// generic payload-key dump: discovers the real field names of a trigger-event
// payload live (ScrollOpened's name field is still unidentified, 2026-12-14).
function dumpKeys(tag, e) {
    local acc = ""
    try {
        foreach (k, v in e) {
            local vs = ""
            try { vs = "" + v } catch (x) { vs = "?" }
            if (vs.len() > 60) vs = vs.slice(0, 60)
            acc += k + "=" + vs + " "
        }
    } catch (x) { acc = "(not enumerable)" }
    logAib(tag + "|" + acc)
}

// ---------------------------------------------------------------- awareness (v2.6)
// Persistent world model + threat radar. Fair play: contacts = foreign armies inside
// our detection zones ONLY (settlements r=AW_SET_R, own field armies/navies r=AW_ARM_R,
// manual zones). The feed carries the full model every sweep (AWARE|C rows = the
// world model; the feed file on disk is the durable history log).
local AW_SET_R = 5   // settlement detection radius (Paul: city detection zone >= 5 tiles)
local AW_ARM_R = 3   // own field army / fleet detection radius
local AW_NEAR  = 3   // WARN/THREAT distance to a settlement
local AW_IMMIN = 2   // IMMINENT distance to a settlement
local AW_PROX  = 5   // proximity fallback for MOVED matching (captains rename)

function awCheb(ax, ay, bx, by) {
    local dx = ax - bx; if (dx < 0) dx = -dx
    local dy = ay - by; if (dy < 0) dy = -dy
    return (dx > dy) ? dx : dy
}

function awLeadName(a) {
    // same two-step name resolution as SNAP/AGENTS (Character has no displayName here)
    local n = ""
    try {
        local lead = a.leader
        if (lead != null && lead.valid) {
            try { n = lead.displayName } catch (e) {}
            if (n == "") { try { n = lead.record.displayName } catch (e2) {} }
        }
    } catch (e) {}
    return n
}

function awDecodeRows(rows) {   // "fac|name|x|y|str|units" -> contact tables
    local out = []
    foreach (r in rows) {
        local p = r.split("|")
        if (p.len() < 5) continue
        out.append({ fac = p[0], name = p[1], x = p[2].tointeger(), y = p[3].tointeger(),
                     str = p[4].tointeger(), units = (p.len() > 5 ? p[5].tointeger() : 0) })
    }
    return out
}

function awDecodeZones(rows) {  // "x|y|r|label" -> zone tables
    local out = []
    foreach (r in rows) {
        local p = r.split("|")
        if (p.len() < 3) continue
        out.append({ x = p[0].tointeger(), y = p[1].tointeger(), r = p[2].tointeger(),
                     label = (p.len() > 3 ? p[3] : "manual") })
    }
    return out
}

function awEncode(contacts) {
    local out = []
    foreach (c in contacts) out.append(c.fac + "|" + c.name + "|" + c.x + "|" + c.y + "|" + c.str + "|" + c.units)
    return out
}

function awZones(f) {
    local zs = []
    local nSet = 0
    try { nSet = f.settlementCount } catch (e) {}
    for (local i = 0; i < nSet; i++) {
        local s = null
        try { s = f.settlement(i) } catch (e) { continue }
        if (s == null || !s.valid) continue
        try { zs.append({ x = s.tileX, y = s.tileY, r = AW_SET_R, label = s.name }) } catch (e) {}
    }
    local nArm = 0
    try { nArm = f.armyCount } catch (e) {}
    for (local i = 0; i < nArm; i++) {
        local a = null
        try { a = f.army(i) } catch (e) { continue }
        if (a == null || !a.valid) continue
        // garrisoned stacks keep a STALE tileX (live fact 2026-12-14): only field
        // stacks make detection zones; a garrison's zone is its settlement's.
        local ins = null
        try { ins = a.inSettlement() } catch (e) {}
        if (ins != null && ins.valid) continue
        try { zs.append({ x = a.tileX, y = a.tileY, r = AW_ARM_R, label = "army" }) } catch (e) {}
    }
    foreach (z in awDecodeZones(st.awMan)) zs.append(z)
    return zs
}

function awThreats(f, now) {
    local nSet = 0
    try { nSet = f.settlementCount } catch (e) { return }
    for (local i = 0; i < nSet; i++) {
        local s = null
        try { s = f.settlement(i) } catch (e) { continue }
        if (s == null || !s.valid) continue
        local sx = 0; local sy = 0; local gstr = 0
        try { sx = s.tileX; sy = s.tileY } catch (e) { continue }
        try { local g = s.army; if (g != null && g.valid) gstr = g.strength } catch (e) {}
        local wc = null; local wd = 99
        foreach (c in now) {
            local d = awCheb(c.x, c.y, sx, sy)
            if (d < wd) { wd = d; wc = c }
        }
        if (wc == null) continue
        local who = wc.fac + " " + wc.name
        if (wd <= AW_IMMIN && wc.str >= gstr)
            logAib("AWARE|THREAT|" + s.name + "|IMMINENT|" + who + "|d=" + wd)
        else if (wd <= AW_NEAR && wc.str >= gstr / 2)
            logAib("AWARE|THREAT|" + s.name + "|THREAT|" + who + "|d=" + wd)
        else if (wd <= AW_NEAR)
            logAib("AWARE|THREAT|" + s.name + "|WARN|" + who + "|d=" + wd)
    }
}

function awDiff(f, year, zs, now) {
    local prev = awDecodeRows(st.awPrev)
    local first = (prev.len() == 0)
    logAib("AWARE|BEGIN|year=" + year + "|zones=" + zs.len() + "|contacts=" + now.len()
             + (first ? "|baseline=1" : ""))
    local matched = {}   // prev index -> true
    foreach (c in now) {
        local mi = -1
        for (local i = 0; i < prev.len(); i++) {
            if (prev[i].fac == c.fac && prev[i].name == c.name) { mi = i; break }
        }
        if (mi < 0 && !first) {
            // proximity fallback: renamed/duplicated captains within AW_PROX tiles
            for (local i = 0; i < prev.len(); i++) {
                if (!(i in matched) && prev[i].fac == c.fac
                        && awCheb(prev[i].x, prev[i].y, c.x, c.y) <= AW_PROX) { mi = i; break }
            }
        }
        local row = "AWARE|C|" + c.fac + "|" + c.name + "|" + c.x + "," + c.y
                     + "|str=" + c.str + "|u=" + c.units
        if (mi < 0) {
            if (!first) { logAib("AWARE|NEW|" + c.fac + "|" + c.name + "|" + c.x + "," + c.y + "|str=" + c.str) }
            logAib(row + (first ? "|new" : ""))
        } else {
            matched[mi] <- true
            local p = prev[mi]
            if (p.x != c.x || p.y != c.y)
                logAib("AWARE|MOVED|" + c.fac + "|" + c.name + "|" + p.x + "," + p.y
                         + "|" + c.x + "," + c.y + "|str=" + c.str)
            else if (c.str > p.str)
                logAib("AWARE|GREW|" + c.fac + "|" + c.name + "|" + c.x + "," + c.y
                         + "|old=" + p.str + "|new=" + c.str)
            logAib(row)
        }
    }
    if (!first) {
        for (local i = 0; i < prev.len(); i++) {
            if (!(i in matched))
                logAib("AWARE|LOST|" + prev[i].fac + "|" + prev[i].name + "|"
                         + prev[i].x + "," + prev[i].y)
        }
    }
    try { awThreats(f, now) } catch (eT) { logAib("AWARE|ERR|threats|" + eT) }
    logAib("AWARE|END")
}

// One sweep: contacts = foreign ARMIES inside any zone (same enumeration FOEARM uses;
// agent stacks show up as tiny armies - legit intel, they are inside our zones).
function awSweep(fname) {
    if (!st.awOn) { logAib("AWARE|off"); return -1 }
    local f = fac(fname)
    if (f == null || !f.valid) return -1
    local year = 0
    try { year = ::game.campaign().year } catch (e) {}
    local zs = []
    try { zs = awZones(f) } catch (eZ) { logAib("AWARE|ERR|zones|" + eZ); return -1 }
    local now = []
    local nf = 0
    try { nf = ::game.factionCount() } catch (e) { return -1 }
    for (local fi = 0; fi < nf; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (e) { continue }
        if (of == null || !of.valid) continue
        try { if (of.name == fname) continue } catch (e) { continue }
        local na = 0
        try { na = of.armyCount } catch (e) { continue }
        for (local ai = 0; ai < na; ai++) {
            local a = null
            try { a = of.army(ai) } catch (e) { continue }
            if (a == null || !a.valid) continue
            local x = 0; local y = 0
            try { x = a.tileX; y = a.tileY } catch (e) { continue }
            local hit = false
            foreach (z in zs) { if (awCheb(x, y, z.x, z.y) <= z.r) { hit = true; break } }
            if (!hit) continue
            local c = { fac = "", name = "", x = x, y = y, str = 0, units = 0 }
            try { c.fac = of.name } catch (e) {}
            c.name = awLeadName(a)
            try { c.str = a.strength; c.units = a.unitCount } catch (e) {}
            now.append(c)
        }
    }
    try { awDiff(f, year, zs, now) } catch (eD) { logAib("AWARE|ERR|diff|" + eD) }
    st.awPrev = awEncode(now)
    return now.len()
}

// guarded event anchor (v2.6): a failing ::events.on at load must not kill the module
function safeOn(hook, fn) {
    try {
        ::events.on(hook, fn)   // NOTE: this call must stay ::events.on, not safeOn
    } catch (e) {
        try { logAib("LOAD|anchor-failed|" + hook + "|" + e) } catch (e2) {}
    }
}

// ---------------------------------------------------------------- snapshot
// Fog-limited: own settlements and armies in full, every settlement whose tile the faction
// can see (fowVisible), and enemy characters it has spotted. One AIB: line per row.
function emitSnap(name) {
    local f = fac(name)
    if (f == null || !f.valid) { logAib("SNAP|BEGIN|" + name + "|missing"); return }
    local c = ::game.campaign()
    local money = 0
    local income = 0
    try { money = f.money; income = f.projectedIncome } catch (e) {}
    local nSet = 0
    local nArm = 0
    try { nSet = f.settlementCount } catch (e) {}
    try { nArm = f.armyCount } catch (e) {}
    local mCnt = -1
    try { mCnt = f.missionCount } catch (e) {}
    logAib("SNAP|BEGIN|" + name + "|turn=" + c.year + "|money=" + money + "|income=" + income
             + "|settlements=" + nSet + "|armies=" + nArm + "|missions=" + mCnt + "|pc=" + facPc(f))

    for (local i = 0; i < nSet; i++) {
        local s = null
        try { s = f.settlement(i) } catch (e) {}
        if (s == null || !s.valid) continue
        local row = "SNAP|SET|" + s.name
        try { row = row + "|" + s.displayName + "|" + (s.isCastle ? "castle" : "city")
                    + "|pop=" + s.population + "|tax=" + s.taxLevel
                    + "|order=" + s.publicOrderLastTurn + "|queue=" + s.constructionQueueCount } catch (e) {}
        // garrison size (added 2026-12-14): moveTo onto an own town only installs
        // the stack when the town has NO garrison; otherwise it stands on the tile
        // and ARM rows can't tell defended towns from empty ones.
        try {
            local g = s.army
            row = row + "|g=" + (g != null && g.valid ? g.unitCount : 0)
        } catch (e) {}
        // government regime level (added 2026-12-15): after a capture the settlement
        // stands at gov_basic (Transition) until the regime choice/preset replaces it;
        // this makes the regime state visible in every SNAP.
        try {
            local gb = s.buildingOfChain("government")
            row = row + "|gov=" + (gb != null && gb.valid ? gb.levelName : "none")
        } catch (e) {}
        // construction queue chains (added 2026-12-15): riot repairs auto-queue and
        // the count alone cannot tell repairs from our own builds.
        try {
            local qs = ""
            // 2026-12-15 fix: this Squirrel build FORBIDS shadowing an enclosing local
            // ("Local variable name 'i' conflicts with existing local variable" killed the
            // whole module compile - MOD FAILED at campaign load, bridge silent). Renamed
            // the loop var qi; sibling for-local-i statements are fine, only NESTED ones.
            for (local qi = 0; qi < s.constructionQueueCount; qi++) {
                local q = s.queuedConstruction(qi)
                if (q == null) continue
                qs = qs + (qi > 0 ? "," : "") + q.chainName
            }
            row = row + "|q=" + qs
        } catch (e) {}
        logAib(row)
    }

    for (local i = 0; i < nArm; i++) {
        local a = null
        try { a = f.army(i) } catch (e) {}
        if (a == null || !a.valid) continue
        local row = "SNAP|ARM|" + a.tileX + "," + a.tileY
        try {
            local lead = a.leader
            local ln = ""
            // Character has no displayName in this build (hit live 2026-12-14: ARM rows
            // printed lead= for every stack); the name lives on the character RECORD.
            try { if (lead != null && lead.valid) ln = lead.displayName } catch (e) {}
            if (ln == "") {
                try { if (lead != null && lead.valid && lead.record != null) ln = lead.record.displayName } catch (e) {}
            }
            row = row + "|str=" + a.strength + "|units=" + a.unitCount + "|lead=" + ln
                     + "|navy=" + (a.isNavy ? 1 : 0)
            // garrison truth (added 2026-12-14): f.army(i) lists garrison stacks too,
            // so a stack standing ON a town tile and one garrisoned INSIDE were
            // indistinguishable in ARM rows. inSettlement() separates them.
            try {
                local g = a.inSettlement()
                if (g != null && g.valid) row = row + "|inset=" + g.name
                else {
                    local fr = a.inFort()
                    if (fr != null && fr.valid) row = row + "|infort=1"
                }
            } catch (e) {}
            if (a.besiegedSettlement != null && a.besiegedSettlement.valid)
                row = row + "|besieging=" + a.besiegedSettlement.name
            // movement points of the leader (Paul 2026-12-15): -1 = no named leader
            if (lead != null && lead.valid)
                row = row + "|mp=" + mpStr(leaderMp(lead))
        } catch (e) {}
        logAib(row)
    }

    // enemy settlements the faction can see
    local nf = 0
    try { nf = ::game.factionCount() } catch (e) {}
    for (local fi = 0; fi < nf; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (e) {}
        if (of == null || !of.valid || of.name == name) continue
        local on = 0
        try { on = of.settlementCount } catch (e) {}
        for (local si = 0; si < on; si++) {
            local s = null
            try { s = of.settlement(si) } catch (e) {}
            if (s == null || !s.valid) continue
            // v2.20 (2026-12-16, Paul's ruling): assume neighbours always
            // visible - no fog test on FOESET rows (fowVisible reads the
            // current hotseat viewer's fog, not this faction's intel).
            logAib("SNAP|FOESET|" + s.name + "|" + s.displayName + "|owner=" + of.name
                     + "|pop=" + s.population + "|castle=" + (s.isCastle ? 1 : 0))
        }
    }

    // enemy stacks in view: scan every foreign faction's on-map characters and
    // keep those our faction can see. NOTE (live 2026-12-14): Character.fowVisible
    // reads fine but answers FALSE for all 989 foreign characters, and
    // Faction.canSee(ch) answers false for all too - character-level fog is
    // unusable in this build, so this scan yields 0 rows (SPOTDBG diagnostic).
    local spNf = 0
    local spDbgChars = 0
    local spDbgFvOk = 0
    local spDbgRows = 0
    try { spNf = ::game.factionCount() } catch (e) {}
    for (local spFi = 0; spFi < spNf; spFi++) {
        local spOf = null
        try { spOf = ::game.faction(spFi) } catch (e) {}
        if (spOf == null || !spOf.valid) continue
        try { if (spOf.name == name) continue } catch (e) { continue }
        local spOc = 0
        try { spOc = spOf.characterCount } catch (e) {}
        for (local spCi = 0; spCi < spOc; spCi++) {
            local spCh = null
            try { spCh = spOf.character(spCi) } catch (e) {}
            if (spCh == null || !spCh.valid) continue
            spDbgChars = spDbgChars + 1
            local spVis = false
            try { spVis = f.canSee(spCh); spDbgFvOk = spDbgFvOk + 1 } catch (e) {
                try { spVis = spCh.fowVisible } catch (e2) {}
            }
            if (!spVis) continue
            try {
                local spRow = "SNAP|SPOT|" + spCh.tileX + "," + spCh.tileY
                try { spRow = spRow + "|" + spCh.displayName } catch (e) {
                    try { spRow = spRow + "|" + spCh.record.displayName } catch (e2) {}
                }
                try { spRow = spRow + "|owner=" + spOf.name } catch (e) {}
                local spEa = null
                try { spEa = spCh.army } catch (e) {}
                if (spEa != null && spEa.valid) {
                    try { spRow = spRow + "|str=" + spEa.strength + "|units=" + spEa.unitCount } catch (e) {}
                    try { if (spEa.isNavy) spRow = spRow + "|navy=1" } catch (e) {}
                }
                local spRec = null
                try { spRec = spCh.record } catch (e) {}
                if (spRec != null && spRec.valid) {
                    try { spRow = spRow + "|cnc=" + spRec.command + "|chv=" + spRec.chivalry } catch (e) {}
                }
                logAib(spRow)
                spDbgRows = spDbgRows + 1
            } catch (e) {}
        }
    }
    logAib("SNAP|SPOTDBG|factions=" + spNf + "|chars=" + spDbgChars + "|fvok=" + spDbgFvOk + "|rows=" + spDbgRows)
    logAib("SNAP|END|" + name)
}

// ---------------------------------------------------------------- popups
// During a bridged faction's turn: messages needing an answer are relayed to the MCP and left
// open; pure reports are dismissed (they would block end turn).
function scanPopups() {
    local ln = localName()
    if (ln == "" || !inSet(aiFactions, ln)) return
    local msgs = null
    try { msgs = ::ui.events.list() } catch (e) { return }
    if (msgs == null) return
    foreach (m in msgs) {
        local id = null
        local needs = false
        try { id = m.id; needs = ::ui.events.needsAnswer(id) } catch (e) { continue }
        if (id == null || inSet(popSeen, id)) continue
        popSeen[id] <- true
        local title = ""
        local body = ""
        try { title = m.title } catch (e) {}
        try { body = m.body } catch (e) {}
        // identity metadata (hit live 2026-12-14: a "Bride Presented" popup names nobody,
        // but ui.events.list() rows carry the event picture and a zoomTo anchor - the
        // portrait filename plus tile pinpoints the character the message is about).
        local meta = ""
        try {
            local img = m.image
            if (img != null && img != "") meta += "|img=" + img
        } catch (e) {}
        try {
            if (m.hasPosition) meta += "|at=" + m.tileX + "," + m.tileY
        } catch (e) {}
        try {
            local ev = m.event
            if (ev != null && ev != "") meta += "|event=" + ev
        } catch (e) {}
        if (needs) {
            logAib("POP|id=" + id + "|title=" + title + "|body=" + body + meta + "|needs=1")
        } else {
            try { ::ui.events.dismiss(id) } catch (e) {}
            logAib("EVT|DISMISSED|id=" + id + "|" + title + meta + "|body=" + body)
            // v2.6: agent detections are attack-intent flags (Paul's ruling
            // 2026-12-14: agents in/near a settlement = the AI wants to attack there)
            try {
                local evs = ""
                try { evs = m.event } catch (eEv) {}
                local iPos = null
                try { iPos = evs.indexof("agent") } catch (eIx) { iPos = null }
                if (evs != "" && iPos != null && iPos >= 0)
                    logAib("AWARE|ATTACKWARN|" + meta + "|event=" + evs)
            } catch (eAw2) {}
        }
    }
}

// ---------------------------------------------------------------- orders
function armyAt(f, pos) {
    local parts = pos.split(",")
    local x = parts[0].tointeger()
    local y = parts.len() > 1 ? parts[1].tointeger() : -1
    local n = 0
    try { n = f.armyCount } catch (e) { return null }
    for (local i = 0; i < n; i++) {
        local a = null
        try { a = f.army(i) } catch (e) { continue }
        if (a != null && a.valid && a.tileX == x && a.tileY == y) return a
    }
    return null
}

function settle(name) {
    try { return ::game.campaign().settlementByName(name) } catch (e) { return null }
}

function fortAt(fx, fy) {
    // fort lookup by tile via per-faction fort lists. campaign().fortCount read 0
    // live on campaign 7 (2026-12-15 report-Miszel-16764) while descr_strat forts
    // exist, so walk FACTION::m_forts through factionByOrder instead.
    local cp = null
    try { cp = ::game.campaign() } catch (e) { return null }
    local nfc = 0
    try { nfc = cp.factionCount } catch (e) { return null }
    for (local fi = 0; fi < nfc; fi++) {
        local fc = null
        try { fc = cp.factionByOrder(fi) } catch (e) { continue }
        if (fc == null || !fc.valid) continue
        local nfr = 0
        try { nfr = fc.fortCount } catch (e) { continue }
        for (local fj = 0; fj < nfr; fj++) {
            local fr = null
            try { fr = fc.fort(fj) } catch (e) { continue }
            if (fr != null && fr.valid && fr.x == fx && fr.y == fy) return fr
        }
    }
    return null
}

function fortCountAll() {
    local cp = null
    try { cp = ::game.campaign() } catch (e) { return 0 }
    local nfc = 0
    try { nfc = cp.factionCount } catch (e) { return 0 }
    local tot = 0
    for (local fi = 0; fi < nfc; fi++) {
        local fc = null
        try { fc = cp.factionByOrder(fi) } catch (e) { continue }
        if (fc == null || !fc.valid) continue
        local nfr = 0
        try { nfr = fc.fortCount } catch (e) { continue }
        tot = tot + nfr
    }
    return tot
}

// recursive walk of a UI element's children, including unnamed ones, with a
// dotted index path used by the CLICK order (hit live 2026-12-14: the post-battle
// OK button is unnamed, so PRESS-by-name cannot reach it).
function walkEl(el, depth, path, lines) {
    if (el == null || !el.valid || depth > 12 || lines.len() > 300) return
    local n = "(unnamed)"
    try { if (el.name != null && el.name != "") n = el.name } catch (e) {}
    local rect = ""
    try { rect = "[" + el.screenX + "," + el.screenY + " " + el.screenWidth + "x" + el.screenHeight + "]" } catch (e) {}
    lines.append(path + " " + n + " " + rect)
    local cnt = 0
    try { cnt = el.childCount } catch (e) {}
    if (cnt > 40) cnt = 40
    for (local i = 0; i < cnt; i++) {
        local ch = null
        try { ch = el.child(i) } catch (e) {}
        walkEl(ch, depth + 1, path + "." + i, lines)
    }
}

function runOrder(seq, parts) {
    // parts: [ORD, seq, faction, CMD, arg...]
    if (parts.len() < 4) { ack(seq, false, "malformed"); return }
    local fname = parts[2]
    local cmd = parts[3]
    local f = fac(fname)
    if (f == null || !f.valid) { ack(seq, false, "faction " + fname + " not found"); return }

    try {
        if (cmd == "SNAP") {
            emitSnap(fname)
            ack(seq, true, "snapshot emitted")
        }
        else if (cmd == "AIAUTO") {
            // AIAUTO|faction|1/0 - arm/disarm the automatic AI handover at ENDTURN
            // NOTE: order args start at parts[4] (fix 2026-12-14: reading parts[5]
            // made AI|0 report and AIAUTO|0 arm instead of disarm)
            local want = (parts.len() > 4) ? parts[4] : "1"
            local on = (want == "1" || want.tolower() == "on" || want.tolower() == "true")
            if (on) {
                if (fname in aiauto) aiauto[fname] = true
                else aiauto[fname] <- true
            } else {
                // this dialect FORBIDS the 'delete' operator (compile error, hit live
                // 2026-12-14): mark disarmed instead; inSet() already treats false as out.
                aiauto[fname] = false
            }
            saveAiauto()
            ack(seq, true, "aiauto " + fname + "=" + (on ? 1 : 0))
        }
        else if (cmd == "AI") {
            // AI|faction|0/1 - force handover to the engine AI / reclaim now
            // AI|faction (no arg) - report state
            local want = (parts.len() > 4) ? parts[4] : ""
            if (want == "0") {
                local hr = handoverToAi(fname)
                ack(seq, hr, hr ? "handed to engine ai" : "handover refused")
            }
            else if (want == "1") {
                local rr = reclaimFromAi(fname, "order")
                ack(seq, rr, rr ? "reclaimed" : "reclaim refused")
            }
            else {
                local frz = 0
                try { frz = f.aiFrozen } catch (e) { frz = 0 }
                ack(seq, true, "pc=" + facPc(f) + "|frozen=" + frz + "|aiauto=" + (aiautoOn(fname) ? 1 : 0))
            }
        }
        else if (cmd == "SCROLLDBG") {
            // SCROLLDBG|1/0 (2026-12-15): STREE/SCROLLKEYS diagnostic dumps are
            // OFF by default - they cost ~400 log lines per opened scroll.
            local w = (parts.len() > 4) ? parts[4] : ""
            scrollDbg = (w == "1" || w.tolower() == "on" || w == "true")
            ack(seq, true, "scrollDbg=" + (scrollDbg ? 1 : 0))
        }
        else if (cmd == "STEER") {
            // STEER|k=v,k=v,... (2026-12-15, Paul: overwrite the native AI's
            // computed objectives instead of hand-moving stacks) - PER FACTION
            // since v2.9: the order's faction field selects the policy, so
            //   AIB:ORD|sN|bosnia|STEER|on=1,kill=sava,...      -> bosnia plan
            //   AIB:ORD|sN|ottoman|STEER|on=1,kill=byzantium:800+aydin:600+karaman:500
            // Keys:
            //   on=1/0            arm/disarm steering (hooks go silent when off)
            //   kill=f1+p  force total war on the listed factions. Entries are
            //               name or name:priority (descending stages the war:
            //               first entry gets mustInvade + the single attack
            //               slot; later entries get invadePriority only).
            //               invasionType=1 immediate, atWar bias, no peace,
            //               defendType if set.
            //   --- v2.21 CLUSTER DOCTRINE (Paul, campaign-15 postmortem:
            //   "province clusters to clear, not whole-faction elimination") ---
            //   zone=A:R+B:R+...  staged CLEAR clusters: everything enemy-held
            //               within R tiles of settlement A, then cluster B.
            //               When set, the executor follows zone= (kill= keeps
            //               feeding LTGD attitudes only). Inside a cluster the
            //               LEAST-DEFENDED settlement goes first (Paul's rule
            //               for bosnia), tie-break nearest to the fist.
            //   guard=A:R+B:R+...  DEFENCE circles around key cities: an enemy
            //               settlement inside a guard circle jumps the whole
            //               offensive queue (lost ground near a key city is
            //               retaken first).
            //   ignore=f1+f2      invasionType=5 do-not-invade, priority 0
            //   defendType=0-5    defensive posture vs kill targets
            //                     (4 fortified recommended for bosnia)
            //   invadePriority=N  kill pressure (organic band ~250-800)
            //   buildingPersona=0-7  7=fortified, via aiTurn hook
            //   troopPersona=N    troop production persona, via aiTurn hook
            //   --- v2.15 economic + perception keys (M18 + knob catalogue) ---
            //   recBias=N        unit-recruit bias to every category (M18: -3)
            //   milRegions=N     militaryRegionCount durable bias
            //   policy=0-4       LTGD doctrine (3 build up, 4 survive)
            //   troopStatus=0-3  LTGD troop perception (3 = enough)
            //   freeStr=N        freeArmyStrength inflation per AI turn
            //   spend=0.0-1.0    assistants spend-vs-save balance
            //   prodType=S:T+... per-settlement production type
            //                    (0 bal 1 fin 2 mil 3 growth 4 culture)
            //   log=1/0           per-turn steering log lines
            //   live=1            THE TEST: hand this HUMAN slot to a LIVE
            //                     engine AI (pc=0, aiFrozen=0) - the native AI
            //                     moves armies; the hooks steer objectives;
            //                     the reclaim hooks leave it alone while the
            //                     policy is on+live. live=0 reclaims manual.
            //                     (steer-only slots like ottoman never need
            //                     this: they are engine AI already.)
            local pol = steerGet(fname)
            local wantLive = null
            if (parts.len() > 4) {
                foreach (kv in parts[4].split(",")) {
                    local p = kv.split("=")
                    if (p.len() < 2) continue
                    if (p[0] == "live") wantLive = (p[1] == "1")
                    else applySteerKv(fname, p[0], p[1])
                }
            }
            if (wantLive != null) pol.live = wantLive
            steerSave()
            if (wantLive != null) {
                if (wantLive) {
                    // v2.10a: liveOnly factions (poland) are NOT in aiauto
                    // (line ~458 excludes them) - plain = throws on a missing
                    // slot, so guard like the AI verb does.
                    if (fname in aiauto) aiauto[fname] = false
                    else aiauto[fname] <- false
                    saveAiauto()
                    try { f.isPlayerControlled = 0 } catch (e) {}
                    try { f.aiFrozen = 0 } catch (e) {}
                    logAib("STEER|LIVE|" + fname + "|pc=" + facPc(f)
                             + "|frozen=0|aiauto=0 (native AI plays, hooks steer)")
                } else {
                    try { f.isPlayerControlled = 1 } catch (e) {}
                    try { f.aiFrozen = 1 } catch (e) {}
                    logAib("STEER|MANUAL|" + fname + "|pc=" + facPc(f))
                }
            }
            ack(seq, true, fname + "|on=" + (pol.on ? 1 : 0) + "|kill=" + pol.kill
                     + "|zone=" + pol.zone + "|guard=" + pol.guard
                     + "|ignore=" + pol.ignore + "|defendType=" + pol.defendType
                     + "|inv=" + pol.invadePriority + "|bp=" + pol.buildingPersona
                     + "|tp=" + pol.troopPersona + "|live=" + (pol.live ? 1 : 0)
                     + "|gar=" + pol.garrison
                     + "|rb=" + pol.recBias + "|mil=" + pol.milRegions
                     + "|pol=" + pol.policy + "|ts=" + pol.troopStatus
                     + "|fs=" + pol.freeStr + "|sp=" + pol.spend
                     + "|pt=" + pol.prodType)
        }
        else if (cmd == "AMSET") {
            // AMSET|faction - report the automanage + freeze state
            // AMSET|faction|k=v,k=v - keys: all/troops/buildings/taxes/freeze (1/0)
            //   all       -> faction.autoManageAll (assistant manages EVERY settlement)
            //   troops    -> faction.autoManageRecruitment (assistant may recruit)
            //   buildings -> faction.autoManageBuildings (assistant may construct)
            //   taxes     -> faction.autoManageTaxes (assistant may set taxes/mechanics)
            //   freeze    -> faction.aiFrozen (skips the AI start_turn at BOTH the
            //                handover phase (engine AI moves armies) and the reclaim
            //                phase (assistant recruits/builds); the turn still
            //                processes - engine faction.cpp gates start_turn on it)
            if (parts.len() < 5) {
                local s = ""
                try {
                    s = "all=" + f.autoManageAll + "|troops=" + f.autoManageRecruitment
                      + "|buildings=" + f.autoManageBuildings + "|taxes=" + f.autoManageTaxes
                } catch (e) { s = "automanage props unavailable: " + e }
                local frz = 0
                try { frz = f.aiFrozen } catch (e) { frz = 0 }
                ack(seq, true, s + "|frozen=" + frz)
            }
            else {
                local pcs = parts[4].split(",")
                local done = ""
                for (local i = 0; i < pcs.len(); i++) {
                    local kv = pcs[i].split("=")
                    local k = (kv.len() > 0) ? kv[0] : ""
                    local v = (kv.len() > 1) ? kv[1] : "1"
                    local on = (v == "1" || v.tolower() == "true" || v.tolower() == "on")
                    try {
                        if (k == "all") f.autoManageAll = on
                        else if (k == "troops") f.autoManageRecruitment = on
                        else if (k == "buildings") f.autoManageBuildings = on
                        else if (k == "taxes") f.autoManageTaxes = on
                        else if (k == "freeze") f.aiFrozen = (on ? 1 : 0)
                        else { done += "|" + k + "=unknown-key"; continue }
                        done += "|" + k + "=" + v
                    } catch (e) { done += "|" + k + "=err:" + e }
                }
                // read back what stuck
                local frz = 0
                try { frz = f.aiFrozen } catch (e) { frz = 0 }
                ack(seq, true, done + "|now frozen=" + frz)
            }
        }
        // v2.21 ATLAS: one-shot dump of every settlement (name, tile, owner,
        // pop, castle flag) so the chat side can build Paul's low-res ASCII
        // map and pick circles. The faction arg only satisfies runOrder's
        // faction lookup - the scan itself covers ALL factions.
        else if (cmd == "ATLAS") {
            local nf = 0
            try { nf = ::game.factionCount() } catch (e) { nf = 0 }
            for (local fi = 0; fi < nf; fi++) {
                local fw = null
                try { fw = ::game.faction(fi) } catch (e) { continue }
                if (fw == null) continue
                local onm = ""
                try { onm = fw.name } catch (e) { continue }
                local ns = 0
                try { ns = fw.settlementCount } catch (e) { ns = 0 }
                for (local si = 0; si < ns; si++) {
                    local s = null
                    try { s = fw.settlement(si) } catch (e) { continue }
                    if (s == null || !s.valid) continue
                    local tx = 0, ty = 0
                    try { tx = s.tileX; ty = s.tileY } catch (e) { continue }
                    local pop = 0
                    try { pop = s.population } catch (e) { pop = 0 }
                    local cas = 0
                    try { cas = s.isCastle ? 1 : 0 } catch (e) { cas = 0 }
                    local snm = ""
                    try { snm = s.name } catch (e) { continue }
                    logAib("ATLAS|" + snm + "|" + tx + "," + ty + "|owner=" + onm
                             + "|pop=" + pop + "|castle=" + cas)
                }
            }
            ack(seq, true, "atlas dumped")
        }
        else if (cmd == "MOVE") {
            local a = armyAt(f, parts[4])
            if (a == null) { ack(seq, false, "no army at " + parts[4]); return }
            local t = parts[5].split(",")
            local dx = t[0].tointeger(), dy = t[1].tointeger()
            // MP visibility (Paul 2026-12-15: keep movement points in check) and
            // stall tracking: capture the tile + leader BEFORE the order - a named
            // leader makes the stack walk as a NEW army, so this reference dies.
            local ox = a.tileX, oy = a.tileY
            local ld = null
            try { ld = a.leader } catch (e) {}
            local mp = leaderMp(ld)
            local r = a.moveTo(dx, dy, false)
            if (r != null) {
                if (ld != null && ld.valid)
                    pendingMoves.append({ ld = ld, ox = ox, oy = oy, dx = dx, dy = dy,
                                          seq = seq, mp0 = mp, age = 0.0, state = 0 })
                ack(seq, true, "moving|mp=" + mpStr(mp))
            } else {
                ack(seq, false, "move refused|mp=" + mpStr(mp))
            }
        }
        else if (cmd == "RELOCATE") {
            // RELOCATE|x,y|tx,ty added 2026-12-15 (Paul ruling: use a different
            // mode of movement when moveTo stalls). Character.relocate places
            // the character instantly - no order, no path, no movement points -
            // and "a character inside a settlement or fort is marched out first
            // through the engine's own exit", which bypasses the garrison-exit
            // stall entirely. The leader's whole stack travels with him.
            local a = armyAt(f, parts[4])
            if (a == null) { ack(seq, false, "no army at " + parts[4]); return }
            local ld = null
            try { ld = a.leader } catch (e) {}
            if (ld == null || !ld.valid) { ack(seq, false, "no leader to relocate"); return }
            local t = parts[5].split(",")
            local ok = false
            try { ok = ld.relocate(t[0].tointeger(), t[1].tointeger()) } catch (e) {}
            ack(seq, ok, ok ? ("relocated to " + parts[5]) : "relocate refused")
        }
        else if (cmd == "ATTACK") {
            local a = armyAt(f, parts[4])
            if (a == null) { ack(seq, false, "no army at " + parts[4]); return }
            local t = parts[5].split(",")
            local target = null
            local n = 0
            try { n = ::game.factionCount() } catch (e) {}
            for (local fi = 0; fi < n && target == null; fi++) {
                local of = null
                try { of = ::game.faction(fi) } catch (e) { continue }
                if (of == null || !of.valid || of.name == fname) continue
                local an = 0
                try { an = of.armyCount } catch (e) { continue }
                for (local ai = 0; ai < an; ai++) {
                    local oa = null
                    try { oa = of.army(ai) } catch (e) { continue }
                    if (oa != null && oa.valid && oa.tileX == t[0].tointeger() && oa.tileY == t[1].tointeger()) {
                        target = oa
                        break
                    }
                }
            }
            if (target == null) { ack(seq, false, "no enemy army at " + parts[5]); return }
            local rc = a.attackArmy(target)
            ack(seq, rc == 1, "attack rc=" + rc)
        }
        else if (cmd == "NIGHT") {
            // 2026-12-15 NIGHT|armyPos - arm a night battle: the leader gains the
            // nightBattle attribute and the campaign clock moves to a night hour,
            // so a battle offered while armed resolves at night. Night battles
            // take no adjacent reinforcements, which isolates the target stack.
            local a = armyAt(f, parts[4])
            if (a == null) { ack(seq, false, "no army at " + parts[4]); return }
            local lead = null
            try { lead = a.leader } catch (e) {}
            if (lead == null || !lead.valid) { ack(seq, false, "no leader: a captain cannot fight at night"); return }
            local nb = ""
            try {
                local rec = lead.record
                local cur = 0
                try { cur = rec.nightBattle } catch (e2) {}
                if (cur == null) cur = 0
                rec.nightBattle = (cur > 0 ? cur : 1)
                ::game.campaign().timeOfDay = 22.0
                nb = "nightBattle=" + (cur > 0 ? cur : 1) + " timeOfDay=22"
            } catch (e) { ack(seq, false, "night error: " + e); return }
            ack(seq, true, nb)
        }
        else if (cmd == "BESIEGE" || cmd == "ASSAULT") {
            local a = armyAt(f, parts[4])
            if (a == null) { ack(seq, false, "no army at " + parts[4]); return }
            local s = settle(parts[5])
            if (s == null || !s.valid) { ack(seq, false, "settlement " + parts[5] + " not found"); return }
            local assault = (cmd == "ASSAULT")
            if (assault) {
                local can = false
                try { can = a.canAssault(s) } catch (e) {}
                if (!can) { ack(seq, false, "cannot assault yet (build siege gear or wait)"); return }
            }
            local ok = a.besiegeSettlement(s, assault)
            ack(seq, ok, ok ? (assault ? "assaulting" : "besieging") : "refused")
        }
        else if (cmd == "LIFTSIEGE") {
            local a = armyAt(f, parts[4])
            if (a == null) { ack(seq, false, "no army at " + parts[4]); return }
            local ok = a.liftSiege()
            ack(seq, ok, ok ? "siege lifted" : "not besieging")
        }
        else if (cmd == "FORTSIEGE") {
            // AIB:ORD|seq|faction|FORTSIEGE|x,y|fx,fy|0-or-1  (0=besiege, 1=assault)  added 2026-12-15 report-Miszel-16764 fort support
            local a = armyAt(f, parts[4])
            if (a == null) { ack(seq, false, "no army at " + parts[4]); return }
            local t = parts[5].split(",")
            local fx = t[0].tointeger()
            local fy = t[1].tointeger()
            local assault = (parts.len() > 6 && parts[6] == "1")
            local fr = fortAt(fx, fy)
            if (fr == null) { ack(seq, false, "no fort at " + parts[5] + " (forts=" + fortCountAll() + ")"); return }
            if (assault) {
                local can = false
                try { can = a.canAssaultFort(fr) } catch (e) {}
                if (!can) { ack(seq, false, "cannot assault fort yet (build siege gear or wait)"); return }
            }
            local ok = a.besiegeFort(fr, assault)
            ack(seq, ok, ok ? (assault ? "assaulting fort" : "besieging fort") : "refused")
        }
        else if (cmd == "FORTINFO") {
            // AIB:ORD|seq|faction|FORTINFO|fx,fy  (or FORTINFO|ALL to dump every fort)  added 2026-12-15 report-Miszel-16764 fort support
            if (parts[4] == "ALL") {
                local tot = fortCountAll()
                local outp = "FORTS|count=" + tot
                local cp = null
                try { cp = ::game.campaign() } catch (e) { cp = null }
                local nfc = 0
                try { nfc = cp.factionCount } catch (e) { nfc = 0 }
                outp = outp + "|factions=" + nfc
                for (local fi = 0; fi < nfc; fi++) {
                    local fc = null
                    try { fc = cp.factionByOrder(fi) } catch (e) { continue }
                    if (fc == null || !fc.valid) continue
                    local nfr = 0
                    try { nfr = fc.fortCount } catch (e) { continue }
                    for (local fj = 0; fj < nfr; fj++) {
                        local of = null
                        try { of = fc.fort(fj) } catch (e) { continue }
                        if (of == null || !of.valid) continue
                        local ownA = "?"
                        try { if (of.owner != null && of.owner.valid) ownA = of.owner.name } catch (e) {}
                        local garA = 0
                        try { if (of.army != null && of.army.valid) garA = of.army.strength } catch (e) {}
                        outp = outp + " [" + of.x + "," + of.y + " " + ownA + " g" + garA + " s" + of.siegeTurnsRemaining + "]"
                    }
                }
                logAib(outp)
                ack(seq, true, "FORTS|count=" + tot + "|factions=" + nfc + " logged")
                return
            }
            local t = parts[4].split(",")
            local fx = t[0].tointeger()
            local fy = t[1].tointeger()
            local fr = fortAt(fx, fy)
            if (fr == null) { ack(seq, false, "no fort at " + parts[4] + " (forts=" + fortCountAll() + ")"); return }
            local own = "null"
            try { if (fr.owner != null && fr.owner.valid) own = fr.owner.name } catch (e) {}
            local gar = 0
            try { if (fr.army != null && fr.army.valid) gar = fr.army.strength } catch (e) {}
            local str = "fort " + fx + "," + fy + " owner " + own + " garrison " + gar + " siegeTurnsRemaining " + fr.siegeTurnsRemaining
            logAib(str)
            ack(seq, true, str)
        }
        else if (cmd == "MERGE") {
            local a = armyAt(f, parts[4])
            local b = armyAt(f, parts[5])
            if (a == null || b == null) { ack(seq, false, "army not found"); return }
            local r = a.mergeInto(b, false)
            ack(seq, r != null, r != null ? "merged" : "merge refused")
        }
        else if (cmd == "DISBAND") {
            // NOTE (live 2026-12-14): Army.releaseUnits() is BATTLE-ONLY - this always
            // refuses on the campaign map. Use CONSOLE|disband_character <name> with the
            // lead name from the ARM rows instead.
            local a = armyAt(f, parts[4])
            if (a == null) { ack(seq, false, "no army at " + parts[4]); return }
            local ok = a.releaseUnits()
            ack(seq, ok, ok ? "released" : "refused")
        }
        else if (cmd == "BUILD") {
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            local ok = s.queueConstructionOption(parts[5].tointeger())
            ack(seq, ok, "construction option " + parts[5])
        }
        else if (cmd == "CANCELBUILD") {
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            local ok = s.removeQueuedConstruction(parts[5].tointeger())
            ack(seq, ok, "cancel construction " + parts[5])
        }
        else if (cmd == "RECRUIT") {
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            local ok = s.queueRecruitmentOption(parts[5].tointeger())
            ack(seq, ok, "recruitment option " + parts[5])
        }
        else if (cmd == "CANCELREC") {
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            // 2026-12-15 arity fix: removeQueuedRecruitment takes ONE explicit param
            // (index) - the returnToGarrison default lives engine-side; the second
            // arg threw "3 passed, 2 required" live.
            local ok = s.removeQueuedRecruitment(parts[5].tointeger())
            ack(seq, ok, "cancel recruitment " + parts[5])
        }
        else if (cmd == "SETTAX") {
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            s.taxLevel = parts[5].tointeger()
            ack(seq, true, "tax set")
        }
        else if (cmd == "GARRISON") {
            // GARRISON|<settlement>|<armyTile> - install a field stack as the town
            // garrison by writing Settlement.army. moveTo onto an own town only
            // auto-installs when the town has NO garrison; otherwise the stack just
            // stands on the tile (hit live 2026-12-14, venice round 1). Engine
            // refuses the write when a garrison exists or there is no room; verify
            // by reading the garrison back (field-write refusals are silent).
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            local a = armyAt(f, parts[5])
            if (a == null) { ack(seq, false, "no army at " + parts[5]); return }
            local before = 0
            try { local g0 = s.army; if (g0 != null && g0.valid) before = g0.unitCount } catch (e) {}
            if (before > 0) { ack(seq, false, "already garrisoned " + before + "u"); return }
            local err = ""
            try { s.army = a } catch (e) { err = "" + e }
            local after = 0
            try { local g1 = s.army; if (g1 != null && g1.valid) after = g1.unitCount } catch (e) {}
            if (after > 0) ack(seq, true, "garrisoned " + parts[4] + " with " + after + "u")
            else ack(seq, false, err != "" ? ("install threw: " + err) : "install refused")
        }
        else if (cmd == "LEAVE1") {
            // LEAVE1|<settlement>|<armyTile>|<unitIdx>  added 2026-12-15 report-Miszel-16764
            // Paul ruling: strip cities to single-unit garrisons, merge the rest into
            // the king and fight back. Protocol: MOVE the garrison stack out first
            // (walk must complete), then this verb: createGarrisonArmy() on the empty
            // settlement creates a fresh stack, and Unit.army = <new stack> transfers
            // one unit back as the sole garrison. The walking stack stands at
            // <armyTile>; verify by reading the garrison back.
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            local a = armyAt(f, parts[5])
            if (a == null) { ack(seq, false, "no army at " + parts[5] + " (move the garrison out first)"); return }
            local cur = 0
            try { local g0 = s.army; if (g0 != null && g0.valid) cur = g0.unitCount } catch (e) {}
            if (cur > 0) { ack(seq, false, "still garrisoned " + cur + "u, stack not departed yet"); return }
            local g1 = null
            try { g1 = s.createGarrisonArmy() } catch (e) { g1 = null }
            if (g1 == null || !g1.valid) { ack(seq, false, "createGarrisonArmy refused"); return }
            local ui = 0
            try { ui = parts[6].tointeger() } catch (e) { ui = 0 }
            local u = null
            try { u = a.unit(ui) } catch (e) { u = null }
            if (u == null || !u.valid) { ack(seq, false, "no unit " + ui + " in stack at " + parts[5]); return }
            local err2 = ""
            try { u.army = g1 } catch (e) { err2 = "" + e }
            local after = 0
            try { local g2 = s.army; if (g2 != null && g2.valid) after = g2.unitCount } catch (e) {}
            local left = 0
            try { left = a.unitCount } catch (e) {}
            if (after == 1) ack(seq, true, "left 1u in " + parts[4] + " (field stack " + left + "u)")
            else ack(seq, false, err2 != "" ? ("transfer threw: " + err2) : ("garrison count " + after + " after transfer"))
        }
        else if (cmd == "ANCHOR") {
            // ANCHOR|tx,ty  added 2026-12-15 report-Miszel-16764: repair stacks whose
            // tile reads null (live hit: LEAVE1 unit transfers on just-walked-out
            // stacks left two field stacks tile-less, str 7882/4u and 1524/4u).
            // For each null-tile own stack: relocate its leader to the tile; a
            // leader-less stack gets its units folded into the first valid own
            // stack via Unit.army writes. Report how many of each.
            local t = parts[4].split(",")
            local tx = t[0].tointeger()
            local ty = t[1].tointeger()
            local n = 0
            try { n = f.armyCount } catch (e) {}
            local fixed = 0
            local fold = 0
            for (local i = 0; i < n; i++) {
                local a = null
                try { a = f.army(i) } catch (e) { continue }
                if (a == null || !a.valid) continue
                local bx = null
                try { bx = a.tileX } catch (e) { continue }
                if (bx != null) continue    // anchored already
                local ld = null
                try { ld = a.leader } catch (e) {}
                if (ld != null && ld.valid) {
                    try { ld.relocate(tx, ty); fixed = fixed + 1 } catch (e) {}
                } else {
                    local tgt = null
                    for (local j = 0; j < n; j++) {
                        local b = null
                        try { b = f.army(j) } catch (e2) { continue }
                        if (b == null || !b.valid || b == a) continue
                        local bx2 = null
                        try { bx2 = b.tileX } catch (e2) {}
                        if (bx2 != null) { tgt = b; break }
                    }
                    if (tgt == null) continue
                    local moved = 0
                    for (local k = 0; k < 20; k++) {
                        local u = null
                        try { u = a.unit(0) } catch (e2) { u = null }
                        if (u == null || !u.valid) break
                        try { u.army = tgt; moved = moved + 1 } catch (e2) { break }
                    }
                    fold = fold + moved
                }
            }
            ack(seq, true, "anchored " + fixed + " folded " + fold)
        }
        else if (cmd == "REGIME") {
            // 2026-12-15 REGIME|settlement|govLevel[|ruralLevel] - the regime fork for an
            // occupied settlement (gov_basic, Transition): move the government chain to
            // the picked regime level the way the regime panel does (setGovLevel bypasses
            // the EDB requires; the queue guard applies), optionally founding a first
            // countryside regime (rural_estates chain, createBuilding). No-UI mirror of
            // modules/regime_choice.nut apply() for the bridge-driven hotseat slot:
            // isAi() is false for a player slot, so the AI preset never fires and the
            // settlement would otherwise sit locked at the occupation root forever.
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            local gb = null
            try { gb = s.buildingOfChain("government") } catch (e) {}
            if (gb == null || !gb.valid) { ack(seq, false, "no government chain"); return }
            for (local i = 0; i < s.constructionQueueCount; i++) {
                local q = null
                try { q = s.queuedConstruction(i) } catch (e) {}
                try { if (q != null && q.chainName == "government") { ack(seq, false, "government chain queued"); return } } catch (e) {}
            }
            if (gb.levelName != "gov_basic") { ack(seq, false, "not occupied (gov=" + gb.levelName + ")"); return }
            local want = parts[5]
            local idx = -1
            try {
                // the regime_choice levelIdx pattern: the buildings table owns the accessors
                local bt = ::buildings.byName("government")
                local lc = ::buildings.levelCount(bt)
                for (local i = 0; i < lc; i++)
                    if (::buildings.levelName(::buildings.level(bt, i)) == want) { idx = i; break }
            } catch (e) { idx = -1 }
            if (idx < 0) { ack(seq, false, "level " + want + " not in government chain"); return }
            try { gb.level = idx } catch (e) { ack(seq, false, "level write: " + e); return }
            if (gb.levelName != want) { ack(seq, false, "level write refused"); return }
            local msg = "gov=" + want
            if (parts.len() > 6 && parts[6] != "none" && parts[6] != "") {
                local rb = null
                try { rb = s.buildingOfChain("rural_estates") } catch (e) {}
                if (rb != null && rb.valid)
                    msg = msg + "|rural=exists:" + rb.levelName
                else {
                    local nb = null
                    try { nb = s.createBuilding(parts[6]) } catch (e) {}
                    msg = msg + "|rural=" + ((nb != null && nb.valid) ? parts[6] : "refused")
                }
            }
            // the panel calls the client-ruler seat check after an urban pick
            try { if ("EX" in getroottable() && "clientRuler" in ::EX) ::EX.clientRuler.check(s.owner, s, "seat chosen") } catch (e) {}
            ack(seq, true, msg)
        }
        else if (cmd == "SEED") {
            // 2026-12-15 SEED|settlement - re-stamp every building by writing its
            // level to itself. The Building.level write (level_set) stamps the
            // creating faction and RE-SEEDS the building's recruitment pools (the
            // gov_reform/regime idiom). A captured settlement keeps the previous
            // owner's empty pools: every unit recruit declines with POOL_TOO_LOW
            // until the pools seed (hit live at Famagusta - agents queue fine,
            // units refuse). Optional second arg: seed only the named chain.
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            local only = (parts.len() > 5) ? parts[5] : ""
            local n = -1
            try { n = s.buildingCount } catch (e) {}
            if (n < 0) { ack(seq, false, "no buildingCount on settlement"); return }
            local done = 0
            for (local i = 0; i < n; i++) {
                local b = null
                try { b = s.building(i) } catch (e) {}
                if (b == null || !b.valid) continue
                local ch = ""
                try { ch = b.chainName } catch (e) {}
                if (only != "" && ch != only) continue
                local lv = -1
                try { lv = b.level } catch (e) {}
                if (lv < 0) continue
                try { b.level = lv; done = done + 1 } catch (e) { logAib("SEED|fail|" + ch + "|" + e) }
            }
            ack(seq, true, "re-stamped " + done + " buildings")
        }
        else if (cmd == "BLIST") {
            // BLIST|settlement - enumerate buildable construction options with
            // names/costs. The option-enumeration accessors are not known until
            // probed live, so try candidates and dumpKeys the first option object.
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            local cnt = -1
            try { cnt = s.constructionOptionCount } catch (e) {}
            if (cnt < 0) { try { cnt = s.buildingOptionCount } catch (e) {} }
            if (cnt < 0) { try { cnt = s.buildOptionCount } catch (e) {} }
            if (cnt < 0) { try { cnt = s.optionCount } catch (e) {} }
            if (cnt < 0) { try { cnt = s.buildingCount } catch (e) {} }
            if (cnt < 0) { ack(seq, false, "no count accessor on settlement"); return }
            if (cnt > 40) cnt = 40
            local dumped = 0
            local reached = 0
            for (local i = 0; i < cnt; i++) {
                local o = null
                try { o = s.constructionOption(i) } catch (e) {}
                if (o == null) { logAib("BL|" + parts[4] + "|" + i + "|unreachable"); continue }
                reached = reached + 1
                local row = "BL|" + parts[4] + "|" + i + "|"
                try { row = row + o.levelName } catch (e) {}
                try { row = row + "|ch=" + o.chainName } catch (e) {}
                try { row = row + "|cost=" + o.cost } catch (e) {}
                try { row = row + "|tr=" + o.turnsRemaining } catch (e) {}
                try { if (o.frozen) row = row + "|frozen=1" } catch (e) {}
                logAib(row)
                if (dumped == 0) { dumpKeys("BLKEYS", o); dumped = 1 }
            }
            ack(seq, true, "blist " + parts[4] + " count=" + cnt + " reached=" + reached)
        }
        else if (cmd == "RLIST") {
            // RLIST|settlement - enumerate recruitables (units AND agents: spies,
            // diplomats, assassins are recruited via the same option list, gated
            // by buildings). Same probe pattern as BLIST: candidates + dumpKeys.
            local s = settle(parts[4])
            if (s == null || !s.valid) { ack(seq, false, "settlement not found"); return }
            local cnt = -1
            // 2026-12-15: the count lives in the recruitmentOptions() summary table
            // (Settlement.md docs; live: the property probes all miss on m2ex).
            try { local ro = s.recruitmentOptions(); if (ro != null) cnt = ro.count } catch (e) {}
            try { if (cnt < 0) cnt = s.recruitmentOptionCount } catch (e) {}
            if (cnt < 0) { try { cnt = s.recruitOptionCount } catch (e) {} }
            if (cnt < 0) { try { cnt = s.unitOptionCount } catch (e) {} }
            if (cnt < 0) { try { cnt = s.optionCount } catch (e) {} }
            if (cnt < 0) { ack(seq, false, "no count accessor on settlement"); return }
            if (cnt > 40) cnt = 40
            local dumped = 0
            local reached = 0
            for (local i = 0; i < cnt; i++) {
                local o = null
                try { o = s.recruitmentOption(i) } catch (e) {}
                if (o == null) { try { o = s.recruitOption(i) } catch (e) {} }
                if (o == null) { try { o = s.unitOption(i) } catch (e) {} }
                if (o == null) { logAib("RL|" + parts[4] + "|" + i + "|unreachable"); continue }
                reached = reached + 1
                local row = "RL|" + parts[4] + "|" + i + "|"
                try { row = row + o.levelName } catch (e) {}
                try { row = row + "|nm=" + o.name } catch (e) {}
                try { row = row + "|un=" + o.unitName } catch (e) {}
                try { row = row + "|ut=" + o.unitType.name } catch (e) {}
                try { row = row + "|cost=" + o.cost } catch (e) {}
                logAib(row)
                if (dumped == 0) { dumpKeys("RLKEYS", o); dumped = 1 }
            }
            ack(seq, true, "rlist " + parts[4] + " count=" + cnt + " reached=" + reached)
            // 2026-12-15: the recruitment QUEUE too (hit live at Famagusta: a captured
            // city inherits the previous owner's queued items, the queue fills up and
            // queueRecruitmentOption declines with "queue is full"). RQ rows = queue.
            local qc = -1
            try { qc = s.recruitmentQueueCount } catch (e) {}
            if (qc > 0) {
                local qdumped = 0
                for (local i = 0; i < qc; i++) {
                    local q = null
                    try { q = s.queuedRecruitment(i) } catch (e) {}
                    if (q == null) { logAib("RQ|" + parts[4] + "|" + i + "|unreadable"); continue }
                    local row = "RQ|" + parts[4] + "|" + i + "|"
                    try { row = row + "ut=" + q.unitType.name } catch (e) {}
                    try { row = row + "|cost=" + q.cost } catch (e) {}
                    try { row = row + "|tr=" + q.turnsRemaining } catch (e) {}
                    logAib(row)
                    if (qdumped == 0) { dumpKeys("RQKEYS", q); qdumped = 1 }
                }
            }
        }
        else if (cmd == "AGENTS") {
            // AGENTS - dump every character of the faction with agent-type
            // indicators (spies/diplomats extend the visible zone when posted on
            // the map, Paul's intel-network doctrine). Field names probed live;
            // dumpKeys the first character + record for discovery.
            local n = 0
            try { n = f.characterCount } catch (e) { ack(seq, false, "no characterCount: " + e); return }
            local dumped = 0
            for (local i = 0; i < n; i++) {
                local ch = null
                try { ch = f.character(i) } catch (e) {}
                if (ch == null) continue
                local row = "AGENT|" + i + "|"
                try { row = row + ch.displayName } catch (e) { try { row = row + ch.record.displayName } catch (e2) { row = row + "?" } }
                local a = null
                try { a = ch.army } catch (e) {}
                if (a != null) {
                    try { row = row + "|at=" + a.tileX + "," + a.tileY } catch (e) {}
                    try { row = row + "|str=" + a.strength + "|units=" + a.unitCount } catch (e) {}
                    try { if (a.isNavy) row = row + "|navy=1" } catch (e) {}
                }
                try { row = row + "|type=" + ch.type } catch (e) {}
                try { row = row + "|ctype=" + ch.characterType } catch (e) {}
                try { row = row + "|rectype=" + ch.record.type } catch (e) {}
                try { if (ch.isSpy) row = row + "|spy=1" } catch (e) {}
                try { if (ch.isDiplomat) row = row + "|dip=1" } catch (e) {}
                try { if (ch.isAssassin) row = row + "|ass=1" } catch (e) {}
                try { if (ch.isGeneral) row = row + "|gen=1" } catch (e) {}
                try { if (ch.isAdmiral) row = row + "|adm=1" } catch (e) {}
                try { if (ch.isNamedCharacter) row = row + "|named=1" } catch (e) {}
                logAib(row)
                if (dumped == 0) { dumpKeys("AGKEYS", ch); dumped = 1 }
            }
            ack(seq, true, "agents n=" + n)
        }
        else if (cmd == "FOEARM") {
            // FOEARM|<radius> - enemy stacks within <radius> tiles of any of our
            // own settlements. Fair-play proxy (Paul's visible-only ruling): a
            // stack standing on or beside our towns is unambiguously visible.
            // Also probes settlement-level besieger accessors live.
            local rad = (parts.len() > 4) ? parts[4].tointeger() : 3
            local nSet = 0
            try { nSet = f.settlementCount } catch (e) {}
            for (local i = 0; i < nSet; i++) {
                local s = null
                try { s = f.settlement(i) } catch (e) {}
                if (s == null) continue
                try { local bc = s.besiegerCount; if (bc != null && bc > 0) logAib("FOE|BES|" + s.name + "|besiegers=" + bc) } catch (e) {}
                try { local b = s.besieger; if (b != null) logAib("FOE|BES|" + s.name + "|besieger=" + b) } catch (e) {}
                try { local b = s.besiegingArmy; if (b != null && b.valid) logAib("FOE|BES|" + s.name + "|besiegingArmy str=" + b.strength) } catch (e) {}
            }
            local nf = 0
            try { nf = ::game.factionCount() } catch (e) { ack(seq, false, "no factionCount"); return }
            local rows = 0
            for (local fi = 0; fi < nf; fi++) {
                local of = null
                try { of = ::game.faction(fi) } catch (e) {}
                if (of == null || !of.valid) continue
                try { if (of.name == fname) continue } catch (e) { continue }
                local na = 0
                try { na = of.armyCount } catch (e) {}
                for (local ai = 0; ai < na; ai++) {
                    local a = null
                    try { a = of.army(ai) } catch (e) {}
                    if (a == null) continue
                    local ax = 0
                    local ay = 0
                    try { ax = a.tileX; ay = a.tileY } catch (e) { continue }
                    local near = ""
                    for (local si = 0; si < nSet; si++) {
                        local s2 = null
                        try { s2 = f.settlement(si) } catch (e) {}
                        if (s2 == null) continue
                        local dx = 0
                        local dy = 0
                        try { dx = ax - s2.tileX; dy = ay - s2.tileY } catch (e) { continue }
                        if (dx * dx + dy * dy <= rad * rad) { near = s2.name; break }
                    }
                    if (near == "") continue
                    local row = "FOE|ARM|" + ax + "," + ay + "|near=" + near
                    try { row = row + "|str=" + a.strength + "|units=" + a.unitCount } catch (e) {}
                    try { row = row + "|fac=" + of.name } catch (e) {}
                    try { if (a.isNavy) row = row + "|navy=1" } catch (e) {}
                    try { local ld = a.leader; if (ld != null && ld.valid) { local ldn = ""; try { ldn = ld.displayName } catch (e2) {}; if (ldn == "") { try { ldn = ld.record.displayName } catch (e3) {} }; row = row + "|lead=" + ldn } } catch (e) {}
                    logAib(row)
                    rows = rows + 1
                }
            }
            ack(seq, true, "foearm radius=" + rad + " rows=" + rows)
        }
        else if (cmd == "SPY" || cmd == "ASSASSINATE" || cmd == "SABOTAGE" || cmd == "DIPLOMAT") {
            local a = armyAt(f, parts[4])
            if (a == null) { ack(seq, false, "no agent stack at " + parts[4]); return }
            local lead = a.leader
            if (lead == null || !lead.valid) { ack(seq, false, "stack has no character"); return }
            local ok = false
            if (parts.len() > 5) {
                local target = settle(parts[5])     // v1: agents act on a settlement
                if (target != null && target.valid) {
                    if (cmd == "SPY") {
                        try { ok = lead.orderSpyOnSettlement(target) } catch (e) {}
                    }
                    else if (cmd == "SABOTAGE") {
                        try { ok = lead.orderSabotageSettlement(target) } catch (e) {}
                    }
                    else {
                        // ASSASSINATE / DIPLOMAT need a person: first character in the settlement
                        local victim = null
                        local cnt = 0
                        try { cnt = target.characterCount } catch (e) {}
                        if (cnt > 0) { try { victim = target.character(0) } catch (e) {} }
                        if (victim != null && victim.valid) {
                            try { ok = (cmd == "ASSASSINATE") ? lead.orderAssassinate(victim)
                                                              : lead.orderDiplomacy(victim) } catch (e) {}
                        }
                    }
                }
            }
            ack(seq, ok, cmd.tolower())
        }
        else if (cmd == "POP") {
            local id = parts[4].tointeger()
            local act = (parts.len() > 5) ? parts[5].toupper() : "DISMISS"
            local ok = false
            if (act == "ACCEPT")      { ok = ::ui.events.accept(id) }
            else if (act == "DECLINE") { ok = ::ui.events.decline(id) }
            else                       { ok = ::ui.events.dismiss(id) }
            ack(seq, ok, act.tolower() + " " + id)
        }
        else if (cmd == "ENDTURN") {
            local ln = localName()
            if (ln != fname) { ack(seq, false, "not " + fname + "'s turn (local=" + ln + ")"); return }
            local can = false
            try { can = ::ui.canEndTurn() } catch (e) {}
            if (!can) { ack(seq, false, "cannot end turn yet (popup or scroll waiting)"); return }
            local ok = ::ui.endTurn()
            ack(seq, ok, ok ? "turn ended" : "endTurn refused")
            // v2 (Paul 2026-12-14 ruling): hand over POST-turn. Handing over before
            // endTurn lets the engine AI play the rest of the open slot - it spends
            // the leftover money and moves armies with remaining MP. Post-turn the
            // slot is closed, so the AI only auto-resolves mid-cycle battles and
            // answers diplomacy until the PreFactionTurnStart reclaim.
            if (ok && aiautoOn(fname)) handoverToAi(fname)
        }
        else if (cmd == "CONSOLE") {
            local rest = parts.slice(4)
            local cmdline = ""
            foreach (p in rest) cmdline += p + " "
            cmdline = cmdline.strip()
            // EOP signature: runConsoleCommand(verb, args) - two strings (hit live
            // 2026-12-14: passing the whole line threw arity 3-vs-2).
            // NOTE: this Squirrel dialect has NO string.find/slice(str,int) -
            // "the index 'find' does not exist" (hit live 2026-12-14). Use split.
            local toks = cmdline.split(" ")
            local verb = toks.len() > 0 ? toks[0] : cmdline
            local cargs = ""
            for (local i = 1; i < toks.len(); i++) cargs += (i > 1 ? " " : "") + toks[i]
            local msg = ""
            try { msg = ::game.runConsoleCommand(verb, cargs) } catch (e) { ack(seq, false, "console error: " + e); return }
            ack(seq, true, "console: " + cmdline + (msg != "" ? (" | " + msg) : ""))
        }
        else if (cmd == "PRESS") {
            local el = ::ui.element(parts[4])
            if (el == null || !el.valid) { ack(seq, false, "element not found: " + parts[4]); return }
            el.press()
            ack(seq, true, "pressed " + parts[4])
        }
        else if (cmd == "WALK") {
            local root = ::ui.element(parts[4])
            if (root == null || !root.valid) { ack(seq, false, "element not found: " + parts[4]); return }
            local lines = []
            walkEl(root, 0, "0", lines)
            foreach (l in lines) logAib("WALKE|" + l)
            ack(seq, true, "walked " + parts[4] + ": " + lines.len() + " nodes")
        }
        else if (cmd == "CLICK") {
            // CLICK|namedRoot|dotted.index.path - press a child even when unnamed
            if (parts.len() < 6) { ack(seq, false, "CLICK needs root and path"); return }
            local el = ::ui.element(parts[4])
            if (el == null || !el.valid) { ack(seq, false, "element not found: " + parts[4]); return }
            local idxs = parts[5].split(".")
            local path = ""
            foreach (i in idxs) {
                local n = -1
                try { n = i.tointeger() } catch (e) {}
                local cnt = 0
                try { cnt = el.childCount } catch (e) {}
                if (n < 0 || n >= cnt) { ack(seq, false, "bad index " + i + " at " + path); return }
                el = el.child(n)
                if (el == null || !el.valid) { ack(seq, false, "null child at " + path); return }
                path = path + (path == "" ? "" : ".") + n
            }
            el.press()
            ack(seq, true, "pressed " + parts[4] + " path " + path)
        }
        else if (cmd == "UIDUMP") {
            local t = ""
            try { t = ::ui.dump() } catch (e) { t = "dump failed: " + e }
            local ls = t.split("\n")
            foreach (l in ls) logAib("UIDE|" + l)
            ack(seq, true, "ui tree dumped: " + ls.len() + " lines")
        }
        else if (cmd == "AWARE") {
            // AWARE - run a detection sweep now (also runs automatically at every
            // own-slot start). Emits AWARE|BEGIN/NEW/MOVED/LOST/GREW/C/THREAT/END.
            local n = awSweep(fname)
            ack(seq, true, "aware swept contacts=" + n)
        }
        else if (cmd == "ZONE") {
            // ZONE|add|x|y|r|label - manual detection zone (watchtower proxy)
            // ZONE|del|x,y   ZONE|list
            local sub = (parts.len() > 4) ? parts[4] : ""
            if (sub == "add") {
                if (parts.len() < 7) { ack(seq, false, "ZONE|add needs x y [r] [label]"); return }
                local r  = (parts.len() > 7) ? parts[7] : "3"
                local lb = (parts.len() > 8) ? parts[8] : "manual"
                st.awMan.append(parts[5] + "|" + parts[6] + "|" + r + "|" + lb)
                ack(seq, true, "zone added " + parts[5] + "," + parts[6] + " r=" + r
                         + " (manual zones=" + st.awMan.len() + ")")
            }
            else if (sub == "del") {
                if (parts.len() < 6) { ack(seq, false, "ZONE|del needs x,y"); return }
                local t = parts[5].split(",")
                local keep = []
                foreach (rz in st.awMan) {
                    local p = rz.split("|")
                    if (p.len() >= 2 && (p[0].tointeger() == t[0].tointeger())
                            && (p[1].tointeger() == (t.len() > 1 ? t[1].tointeger() : -1))) continue
                    keep.append(rz)
                }
                st.awMan = keep
                ack(seq, true, "zone removed (manual zones=" + st.awMan.len() + ")")
            }
            else if (sub == "list") {
                foreach (z in awDecodeZones(st.awMan))
                    logAib("AWARE|ZONE|" + z.x + "|" + z.y + "|" + z.r + "|" + z.label)
                ack(seq, true, "manual zones=" + st.awMan.len())
            }
            else ack(seq, false, "ZONE needs add/del/list")
        }
        else if (cmd == "AWARECFG") {
            // AWARECFG|on/off - kill switch; AWARECFG|set|<setR>|<armR> - tune radii
            local sub = (parts.len() > 4) ? parts[4] : ""
            if (sub == "off")      { st.awOn = false; ack(seq, true, "aware off") }
            else if (sub == "on")  { st.awOn = true;  ack(seq, true, "aware on") }
            else if (sub == "set") {
                if (parts.len() < 7) { ack(seq, false, "AWARECFG|set needs setR armR"); return }
                AW_SET_R = parts[5].tointeger()
                AW_ARM_R = parts[6].tointeger()
                ack(seq, true, "radii set=" + AW_SET_R + "/" + AW_ARM_R)
            }
            else ack(seq, false, "AWARECFG needs on/off/set")
        }
        else {
            ack(seq, false, "unknown command " + cmd)
        }
    } catch (e) {
        ack(seq, false, "exception: " + e)
    }
}

// ---------------------------------------------------------------- bus
// (sendBeat must be defined before handleBusLine: the Squirrel compiler rejects
// forward references to globals at module compile time)
function sendBeat() {
    local ln = localName()
    local year = 0
    try { year = ::game.campaign().year } catch (e) {}
    local can = 0
    try { can = ::ui.canEndTurn() ? 1 : 0 } catch (e) {}
    local list = ""
    foreach (name, _ in aiFactions) list += (list == "" ? "" : ",") + name
    // which bridged factions the engine AI currently owns (v2 handover state)
    local aiList = ""
    foreach (name, _ in aiFactions) {
        local bf = fac(name)
        if (bf != null && bf.valid && facPc(bf) == 0) aiList += (aiList == "" ? "" : ",") + name
    }
    logAib("BEAT|year=" + year + "|local=" + ln + "|canEnd=" + can
             + "|bridged=" + list + "|ai=" + (aiList == "" ? "-" : aiList)
             + "|on=" + (bridgeOn ? 1 : 0))
}

function handleBusLine(msg) {
    local parts = msg.split("|")
    if (parts.len() == 0) return
    if (parts[0] == "CFG") {
        if (parts.len() > 1) {
            local kv = parts[1].split("=")
            if (kv.len() > 1 && kv[0] == "factions") applyBadgeConfig(kv[1])
        }
    }
    else if (parts[0] == "CFGNONE") {
        cfgSeen = true
        logAib("CFG|no-badges|kept=" + (st.factions.len() > 0 ? "saved" : "defaults"))
    }
    else if (parts[0] == "PING") {
        sendBeat()
    }
    // v2.29: LLM review directives for strategist.nut (relay pumps ai_bridge/directives.txt
    // as AIB:DIR|CLEAR then AIB:DIR|<faction>|<kind>=<value>|until=T|set=T per line).
    // Stored as-is in ::EX.stratDir; the strategist parses and expires them itself.
    else if (parts[0] == "DIR") {
        try {
            if (!("EX" in getroottable())) ::EX <- {}
            if (!("stratDir" in ::EX)) ::EX.stratDir <- {}
            if (parts.len() > 1 && parts[1] == "CLEAR") { ::EX.stratDir = {}; return }
            if (parts.len() < 3) return
            local dFac = parts[1]
            local dBody = msg.slice(5 + dFac.len())          // after "DIR|<faction>|"
            if (!(dFac in ::EX.stratDir)) ::EX.stratDir[dFac] <- []
            ::EX.stratDir[dFac].append(dBody)
        } catch (eDir) { logAib("DIR|ERR|" + eDir) }
    }
    else if (parts[0] == "ORD") {
        local seq = parts.len() > 1 ? parts[1] : "0"
        if (seqDone(seq)) { ack(seq, true, "duplicate") ; return }
        markDone(seq)
        runOrder(seq, parts)
    }
}

// ------------------------------------------------- pending-move watchdog
// Runs on every bus poll (campaign ticks only, so a modal pause freezes it -
// no false stalls while a popup is up). For each tracked move:
//   - leader left the origin tile -> MOVECHK|walking (once), keep watching
//   - arrived at destination      -> MOVECHK|arrived, drop
//   - out of movement points mid-path -> MOVECHK|halted, drop (multi-turn
//     moves resume next turn by themselves)
//   - still on the origin tile after ~4 s -> the Army.moveTo order did not
//     stick (the known garrison-exit stall): re-issue as a LEADER-level
//     order via Character.moveTo - a different engine path ("a general brings
//     his stack and merges it on arrival"). Paul ruling 2026-12-15: use a
//     different mode of movement when moveTo stalls; relocation stays a
//     driver-issued last resort.
//   - still stuck ~6 s after the fallback -> MOVECHK|stuck, drop (driver
//     decides: RELOCATE, wait for mp, or ask Paul to click it loose).
function moveWatchdog() {
    if (pendingMoves.len() == 0) return
    // Rough real-time clock (2026-12-15 lesson: the first version used raw poll
    // counts and declared a stall within ~0.3 s of the order, while campaign
    // ticks fire per frame - the armies in fact walked and merged fine, and
    // the char.moveTo fallback returned false because the leader already had
    // an action). One watchdog pass ~= POLL_EVERY frames ~= POLL_EVERY/fps s.
    local fps = 0.0
    try { fps = ::UI.time.fps() } catch (e) { fps = 0.0 }
    if (fps < 1.0) fps = 30.0
    local dt = POLL_EVERY / fps
    local keep = []
    foreach (m in pendingMoves) {
        local ld = m.ld
        if (ld == null || !ld.valid) { logAib("MOVECHK|" + m.seq + "|leader gone"); continue }
        local cx = -1, cy = -1
        try { cx = ld.x; cy = ld.y } catch (e) {}
        local mp = leaderMp(ld)
        m.age = m.age + dt
        if (cx == m.dx && cy == m.dy) { logAib("MOVECHK|" + m.seq + "|arrived"); continue }
        local moved = (cx != m.ox || cy != m.oy)
        // a charged path (mp moved off its pre-order value) also counts as
        // walking: the stack animates onto its first tile within a second
        local charged = (mp >= 0.0 && m.mp0 >= 0.0
                         && (mp > m.mp0 + 0.05 || mp < m.mp0 - 0.05))
        if (m.state == 0 || m.state == 3) {
            if (moved || charged) {
                m.state = 1
                logAib("MOVECHK|" + m.seq + "|walking " + cx + "," + cy + "|mp=" + mpStr(mp))
                keep.append(m)
                continue
            }
            if (m.state == 0 && m.age > 4.0) {
                // the order never took: retry with a DIFFERENT mode of
                // movement (Paul ruling 2026-12-15) - a leader-level order
                // walks a different engine path than Army.moveTo.
                m.state = 3
                m.age = 0.0
                local rc = false
                try { rc = ld.moveTo(m.dx, m.dy) } catch (e) { logAib("MOVECHK|" + m.seq + "|fallback err " + e) }
                logAib("MOVECHK|" + m.seq + "|stall at origin, fallback char.moveTo rc=" + rc
                         + "|mp=" + mpStr(mp))
            } else if (m.state == 3 && m.age > 6.0) {
                logAib("MOVECHK|" + m.seq + "|stuck at origin " + cx + "," + cy + "|mp=" + mpStr(mp)
                         + " (driver: RELOCATE or click loose)")
                continue
            }
            keep.append(m)
            continue
        }
        // state 1: walking
        if (mp >= 0.0 && mp < 0.01) {
            logAib("MOVECHK|" + m.seq + "|halted out of mp at " + cx + "," + cy
                     + " (resumes next turn)")
            continue
        }
        keep.append(m)
    }
    pendingMoves = keep
}

function pollBus() {
    local active = false
    try { active = ::syslog.active() } catch (e) { return }
    if (!active) {
        // campaignMapLoaded fires BEFORE this module registers its handlers (the module
        // require happens late in the campaign load order), so never rely on it for the
        // tap: arm it here, self-healing, on every poll until it holds.
        try { ::syslog.start(false) } catch (e) { return }
    }
    // 2026-12-14: GameReloaded can fire BEFORE this module re-registers its handlers
    // (proven live: post-reload BEAT showed bridged= empty, on=0). pollBus always runs,
    // so it is the reliable last-resort arm point.
    if (!busReady) {
        busReady = true
        if (aiFactions.len() == 0) armDefaults("pollbus")
        logAib("READY|ai_bridge up|v2.37")
    }
    // v2.28: ask the relay for the hotseat badge set until it answers (every 30th
    // poll, at most 20 asks); the tap is live here, so the answer cannot be missed
    if (!cfgSeen && cfgReqN < CFGREQ_EVERY * 20) {
        if (cfgReqN % CFGREQ_EVERY == 0) logAib("CFGREQ|n=" + (cfgReqN / CFGREQ_EVERY + 1))
        cfgReqN++
    }
    local lines = null
    try { lines = ::syslog.poll() } catch (e) { return }
    try { moveWatchdog() } catch (eMw) { logAib("MOVECHK|ERR|" + eMw) }
    if (lines == null) return
    foreach (l in lines) {
        local i = l.indexof(AIB)
        if (i < 0) continue
        handleBusLine(l.slice(i + AIB.len()))
    }
}

// ---------------------------------------------------------------- anchors
safeOn("campaignMapLoaded", function() {
    rebindState()
    try { ::syslog.start(false) } catch (e) {}
    cfgSeen = false      // v2.28: ask the relay for the badge set again on every load
    cfgReqN = 0
    cfgLastCsv = ""
    // drop the config ack so the Lua relay re-sends config.txt: the aib_cfg counter
    // survives reloads while persistent state may not, and a stale ack left the
    // bridge unconfigured after mid-campaign reloads (hit live 2026-12-14).
    try { ::game.setEventCounter("aib_cfg", 0) } catch (e) {}
    // restore the bridged set from the save (mid-campaign reload); the Lua relay re-sends
    // config.txt too, which covers the fresh-campaign case.
    if (st.factions.len() > 0) {
        restoreFactions()
        loadAiauto()
        if (aiauto.len() == 0) { armAiautoDefaults(); logAib("CFG|aiauto-defaults|why=campaign-load") }
    } else {
        armDefaults("campaign-load-no-persistent")
    }
    // v2.9: arm the default war plans (fresh loads reset st.steer)
    steerDefaults()
    freezeAll()
    // v2.10: flip AI-designated slots (ottoman steer-only, poland live-only,
    // bosnia live) to the engine AI NOW - after freezeAll, whose freeze the
    // flip clears. No lingering human slots at campaign start.
    aiSlotSweep("campaign-load")
    if (!busReady) { busReady = true; logAib("READY|ai_bridge up|v2.37") }
})

safeOn("unloadCampaign", function() {
    cfgSeen = false
    cfgReqN = 0
    cfgLastCsv = ""
    aiFactions = {}
    aiauto = {}
    popSeen = {}
    bridgeOn = false
})

safeOn("GameReloaded", function(_) {
    rebindState()
    try { ::syslog.start(false) } catch (e) {}
    // script_reload does not re-fire campaignMapLoaded: drop the config ack here too,
    // so the Lua relay re-sends config.txt after a console script_reload as well.
    try { ::game.setEventCounter("aib_cfg", 0) } catch (e) {}
    // and restore the bridged set from persistent state ourselves: the relay's
    // re-send races (config stayed empty after the 15:41 reload, hit live 2026-12-14)
    // and with it empty the ENDTURN guard and the reclaim hooks silently refuse.
    if (st.factions.len() > 0) {
        restoreFactions()
        loadAiauto()
        if (aiauto.len() == 0) { armAiautoDefaults(); logAib("CFG|aiauto-defaults|why=reload") }
    } else {
        armDefaults("reload-no-persistent")
    }
    // v2.9: re-arm the default war plans (fresh loads reset st.steer)
    steerDefaults()
    freezeAll()
    // v2.10: re-assert AI control on all AI-designated slots after the reload
    aiSlotSweep("reload")
    sendBeat()
})

// v2.11 dynamic staging (Paul 2026-12-15): the kill list is a PLAN, not a
// contract. At LTGD time every kill target is liveness-checked (faction
// status 0 = alive AND settlementCount > 0); dead or eliminated targets are
// skipped and the first LIVE target is promoted to the must slot (idx 0).
// A STEER|RESTAGE line is logged only when a faction's live set CHANGES -
// e.g. sava dies -> bosnia logs "no-live-targets" (next objective needed),
// byzantium dies -> ottoman lead hands over to aydin, then karaman.
local restageSig = {}

function facAlive(name) {
    local f = null
    try { f = fac(name) } catch (eF) { return false }
    if (f == null || !f.valid) return false
    local s = 0
    try { s = f.status } catch (eS) { return true }   // unreadable -> assume alive
    if (s != 0) return false                          // 1 pending, 2 dead, 3/4 dormant
    local sc = 1
    try { sc = f.settlementCount } catch (eC) { return true }
    return sc > 0
}

function stageKills(fn, kills) {
    local out = []
    foreach (ke in kills) {
        if (facAlive(ke.split(":")[0])) out.append(ke)
    }
    local sig = ""
    foreach (ke in out) sig += (sig == "" ? "" : "+") + ke.split(":")[0]
    local last = (fn in restageSig) ? restageSig[fn] : ""
    if (sig != last) {
        if (fn in restageSig) restageSig[fn] = sig
        else restageSig[fn] <- sig
        logAib("STEER|RESTAGE|" + fn + ((sig == "") ? "|no-live-targets" : "|live=" + sig)
               + ((last != "") ? "|was=" + last : "|init"))
    }
    return out
}

// v2.12 auto-garrison (Paul 2026-12-15: "actually place garrison where
// necessary, near hostile frontiers"). On each aiTurn of a steered faction
// with garrison=1: every own settlement whose garrison is EMPTY and that has
// hostile presence nearby - a settlement of a hostile faction within 12
// tiles, or a hostile field army within 4 tiles (the unambiguously-visible
// radius, same fair-play proxy as FOEARM) - gets the nearest idle field
// stack (>= 3 units, land, not besieging, not standing in one of our towns)
// installed as its garrison via the Settlement.army write; if the engine
// refuses the write the stack is ordered to walk there instead (moveTo onto
// an ungarrisoned own town auto-installs on arrival). Max 2 installs per
// faction per turn - this patches frontier holes, it does not fight the
// native AI for every stack. Hostile = stance hostile (400) or at war (600)
// via Campaign.diplomacyWith; the slave faction (rebels) is always hostile.

function stanceState(myId, otherId) {
    if (otherId < 0 || otherId == myId) return 0
    local c = null
    try { c = ::game.campaign() } catch (eC) { return 200 }
    local d = null
    try { d = c.diplomacyWith(myId, otherId) } catch (eD) { return 200 }
    if (d == null || !d.valid) return 200
    local v = 200
    try { v = d.state } catch (eV) { return 200 }
    return v
}

// v2.32 naval lane: the landing stack is found by its general's name (see execNaval)
function genName(a) {
    local n = ""
    try { local ld = a.leader; if (ld != null && ld.valid) n = ld.fullName } catch (e) { n = "" }
    return (n == null) ? "" : n
}

function navReserved(f, a) {
    if (a == null) return false
    if (!("navx" in st)) return false
    local fnm = ""
    try { fnm = f.name } catch (e) { return false }
    if (!(fnm in st.navx)) return false
    local g = st.navx[fnm].gen
    if (g == "") return false
    return genName(a) == g
}

function autoGarrison(fn, f) {
    local myId = -1
    try { myId = f.index } catch (eI) { return }
    local slaveId = facId("slave")
    // pass 1: collect hostile settlements and hostile field armies once
    local hs = []
    local ha = []
    local nf = 0
    try { nf = ::game.factionCount() } catch (eN) { return }
    for (local fi = 0; fi < nf; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (eF) { continue }
        if (of == null || !of.valid) continue
        try { if (of.name == fn) continue } catch (eO) { continue }
        local oid = -1
        try { oid = of.index } catch (eX) { continue }
        if (!(oid == slaveId || stanceState(myId, oid) >= 400)) continue
        local on = 0
        try { on = of.settlementCount } catch (eS) {}
        for (local si = 0; si < on; si++) {
            local s = null
            try { s = of.settlement(si) } catch (eSS) { continue }
            if (s == null || !s.valid) continue
            hs.append({ x = s.tileX, y = s.tileY })
        }
        local an = 0
        try { an = of.armyCount } catch (eA) {}
        for (local ai = 0; ai < an; ai++) {
            local a = null
            try { a = of.army(ai) } catch (eAA) { continue }
            if (a == null || !a.valid) continue
            local nav = false
            try { nav = a.isNavy } catch (eN2) { nav = true }
            if (nav) continue
            ha.append({ x = a.tileX, y = a.tileY })
        }
    }
    if (hs.len() == 0 && ha.len() == 0) return
    // pass 2: own settlements with an EMPTY garrison under hostile pressure
    local acted = 0
    local nSet = 0
    try { nSet = f.settlementCount } catch (eC) { return }
    // own town tiles: donors standing in a town are visitors/garrisons - skip
    local townTiles = []
    for (local i = 0; i < nSet; i++) {
        local s = null
        try { s = f.settlement(i) } catch (eT) { continue }
        if (s != null && s.valid) townTiles.append({ x = s.tileX, y = s.tileY })
    }
    for (local i = 0; i < nSet && acted < 2; i++) {
        local s = null
        try { s = f.settlement(i) } catch (eG) { continue }
        if (s == null || !s.valid) continue
        local g = null
        try { g = s.army } catch (eG2) {}
        if (g != null && g.valid) {
            local gu = 0
            try { gu = g.unitCount } catch (eG3) {}
            if (gu > 0) continue
        }
        local sx = 0, sy = 0
        try { sx = s.tileX; sy = s.tileY } catch (eP) { continue }
        local threat = false
        foreach (e in hs) {
            local dx = e.x - sx, dy = e.y - sy
            if (dx * dx + dy * dy <= 144) { threat = true; break }
        }
        if (!threat) {
            foreach (e in ha) {
                local dx = e.x - sx, dy = e.y - sy
                if (dx * dx + dy * dy <= 16) { threat = true; break }
            }
        }
        if (!threat) continue
        // donor: nearest idle own field stack (>= 3 units)
        local best = null
        local bd = 225
        local na = 0
        try { na = f.armyCount } catch (eM) { continue }
        for (local ai = 0; ai < na; ai++) {
            local a = null
            try { a = f.army(ai) } catch (eMM) { continue }
            if (navReserved(f, a)) continue      // v2.32: the landing force is the naval lane's own
            if (a == null || !a.valid) continue
            local nav = false
            try { nav = a.isNavy } catch (eN3) { nav = true }
            if (nav) continue
            local un = 0
            try { un = a.unitCount } catch (eU) { continue }
            if (un < 3) continue
            local bs = false
            try { bs = (a.besiegedSettlement != null) } catch (eB) { bs = true }
            if (bs) continue
            local ax = 0, ay = 0
            try { ax = a.tileX; ay = a.tileY } catch (eX2) { continue }
            local inTown = false
            foreach (t in townTiles) { if (t.x == ax && t.y == ay) { inTown = true; break } }
            if (inTown) continue
            local dx = ax - sx, dy = ay - sy
            local d2 = dx * dx + dy * dy
            if (d2 <= bd) { bd = d2; best = a }
        }
        if (best == null) continue
        local bx = 0, by = 0, bu = 0
        try { bx = best.tileX; by = best.tileY; bu = best.unitCount } catch (eZ) {}
        local ok = false
        try { s.army = best; ok = true } catch (eW) { ok = false }
        local gnow = null
        try { gnow = s.army } catch (eR) { gnow = null }
        local gn = 0
        if (gnow != null && gnow.valid) { try { gn = gnow.unitCount } catch (eR2) {} }
        if (gn > 0) {
            logAib("GARN|" + fn + "|" + s.name + "|installed=" + gn + "u|from=" + bx + "," + by + "|d2=" + bd)
            acted = acted + 1
        } else {
            // engine refused the install write: walk the stack there instead
            local r = null
            try { r = best.moveTo(sx, sy, false) } catch (eMv) { r = null }
            logAib("GARN|" + fn + "|" + s.name + "|walk|from=" + bx + "," + by + "|d2=" + bd + "|mv=" + (r != null ? 1 : 0))
            if (r != null) acted = acted + 1
        }
    }
}

// v2.13 WAR EXECUTOR (Paul's hybrid ruling 2026-12-15 + doctrine M3/M4/M8/
// M9/M10/M13/M15, ai-bridge-macros.md): the bridge executes the kill front -
// muster, march with ETA state, siege, assault gate - while native AI keeps
// diplomacy/economy/off-front business. Kill switch: STEER exec=0. First
// deployment runs under dryrun=1: full decision chain logged as WAR|DRY|
// lines, ZERO orders issued (M15-R1) until Paul reviews and flips it live.
// Known v1 limitations, accepted: no path API, so a march may route through
// an own empty town and auto-install as its garrison (M9-R4) - the stall
// ladder recovers it; fowVisible reads the CURRENT VIEWER's fog (hotseat
// local seat), not the AI faction's own intel.

function execState(fn) {
    if (!("exec" in st)) st.exec <- {}
    if (!(fn in st.exec))
        st.exec[fn] <- { dest = "", phase = "idle", lastd2 = -1, stall = 0,
                         towns = [], money = -1, assaultN = 0, zone = "", guard = "",
                         rlx = -1, rly = -1, rlt = -2 }
    return st.exec[fn]
}

// v2.21 lane-2 state: the second stack's own march/siege clock, never shared
// with the fist's (dest resets never cross between lanes).
function execState2(fn) {
    if (!("exec2" in st)) st.exec2 <- {}
    if (!(fn in st.exec2))
        st.exec2[fn] <- { dest = "", phase = "idle", lastd2 = -1, stall = 0,
                          towns = [], money = -1, assaultN = 0, zone = "", guard = "",
                          rlx = -1, rly = -1, rlt = -2 }
    return st.exec2[fn]
}

function arrHas(arr, v) {
    foreach (x in arr) { if (x == v) return true }
    return false
}

function iabs(n) { return (n < 0) ? -n : n }

// integer tile-distance estimate (no sqrt in this dialect): Chebyshev + half
// the smaller axis, close enough for ETA ranges
function distEst(dx, dy) {
    local ax = iabs(dx), ay = iabs(dy)
    return (ax > ay) ? (ax + ay / 2) : (ay + ax / 2)
}

// M6 town delta + M5 alarms: own settlements gained/lost, besieged towns,
// treasury crash. Runs every executor turn; cheap (own lists only).
function townDelta(fn, f, stx) {
    local cur = []
    local n = 0
    try { n = f.settlementCount } catch (e) { return }
    for (local i = 0; i < n; i++) {
        local s = null
        try { s = f.settlement(i) } catch (e) { continue }
        if (s == null || !s.valid) continue
        local nm = ""
        try { nm = s.name } catch (e) { continue }
        cur.append(nm)
        if (!arrHas(stx.towns, nm)) logAib("CAPTURE|" + fn + "|+" + nm)
        try { local bc = s.besiegerCount; if (bc != null && bc > 0) logAib("ALERT|" + fn + "|besieged|" + nm + "|n=" + bc) } catch (eB) {}
    }
    foreach (nm in stx.towns) { if (!arrHas(cur, nm)) logAib("CAPTURE|" + fn + "|-" + nm) }
    stx.towns = cur
    local money = -1
    try { money = f.money } catch (e) {}
    if (money >= 0) {
        if (stx.money > 0 && money * 2 < stx.money)
            logAib("ALERT|" + fn + "|treasury|" + stx.money + "->" + money)
        stx.money = money
    }
}

// v2.21: ONE pass, TWO stacks - lane 0 (the fist) and lane 2 (Paul: "attack
// 2 at once to have some chances"). Keeps the v2.20 leader preference for
// the fist: a NAMED-leader stack wins when it carries >= half the top
// strength (a captain-led fist cannot relocate). The second is simply the
// strongest remaining qualifier, tracked by ARMY INDEX so no handle identity
// compares are ever needed. Returns { first, fi, second, si }.
function topStacks(f) {
    local quals = []
    local na = 0
    try { na = f.armyCount } catch (e) { na = 0 }
    for (local i = 0; i < na; i++) {
        local a = null
        try { a = f.army(i) } catch (e) { continue }
        if (navReserved(f, a)) continue      // v2.32: the landing force is the naval lane's own
        if (a == null || !a.valid) continue
        local nav = false
        try { nav = a.isNavy } catch (e) { nav = true }
        if (nav) continue
        local un = 0
        try { un = a.unitCount } catch (e) { continue }
        if (un < 3) continue
        local str = 0
        try { str = a.strength } catch (e) { str = un * 100 }
        local hasLd = false
        try { local ld = a.leader; hasLd = (ld != null && ld.valid) } catch (e) {}
        quals.append({ a = a, i = i, str = str, hasLd = hasLd })
    }
    local first = null, fi = -1
    local bs = -1, bsLd = -1, fiLd = -1
    foreach (q in quals) {
        if (q.str > bs) { bs = q.str; first = q.a; fi = q.i }
        if (q.hasLd && q.str > bsLd) { bsLd = q.str; fiLd = q.i }
    }
    if (fiLd >= 0 && bs >= 0 && bsLd * 2 >= bs) {
        foreach (q in quals) { if (q.i == fiLd) { first = q.a; fi = q.i; break } }
    }
    local second = null, si = -1, ss2 = -1
    foreach (q in quals) {
        if (q.i == fi) continue
        if (q.str > ss2) { ss2 = q.str; second = q.a; si = q.i }
    }
    return { first = first, fi = fi, second = second, si = si }
}

// v2.21 CLUSTER AWARENESS (Paul, 2026-12-16, campaign-15 postmortem: "instead
// of thinking in terms of whole faction elimination, consider province
// clusters to clear - everything in X radius around Adrianople, then Milas or
// Berat or Konya; factions too spread out like the byzantines make no sense
// to focus on all the time"). A zone is anchored by settlement NAME; tiles
// never move, so resolved anchors cache in persistent state (the lookup
// table - cheap, and available before any scan).

function findSettlementTile(sname) {
    local n = 0
    try { n = ::game.factionCount() } catch (e) { return null }
    for (local fi = 0; fi < n; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (e) { continue }
        if (of == null || !of.valid) continue
        local on = 0
        try { on = of.settlementCount } catch (e) { continue }
        for (local si = 0; si < on; si++) {
            local s = null
            try { s = of.settlement(si) } catch (e) { continue }
            if (s == null || !s.valid) continue
            local sn = ""
            try { sn = s.name } catch (e) { continue }
            if (sn == sname)
                try { return { x = s.tileX, y = s.tileY } } catch (e) { return null }
        }
    }
    return null
}

function anchorTile(name) {
    if (!("zanchor" in st)) st.zanchor <- {}
    if (name in st.zanchor) return st.zanchor[name]
    local t = findSettlementTile(name)
    if (t != null) st.zanchor[name] <- t
    return t
}

// v2.21.1 enemy filter (Paul, 2026-12-16: "the priority should be: clear
// clusters from enemies, ignore neutrals so you can move on after clearing
// the enemies"): a settlement counts as a cluster target ONLY when its
// owner is on the kill= list (the single source of "who is an enemy") or
// it is rebel-held (slave). Neutral factions inside a circle are skipped,
// so a circle whose enemies are cleared reads CLEAN and the executor moves
// to the next zone instead of declaring wars on neutrals.
function killHas(pol, onm) {
    if (pol.kill == "") return false
    local ks = pol.kill.split("+")
    local hit = false
    for (local i = 0; i < ks.len(); i++) {
        local p = ks[i].split(":")
        if (p[0] == onm) { hit = true; break }
    }
    if (!hit) return false
    // v2.30: a kill-list faction is only a target while we are AT WAR with it - field hunts,
    // sieges and assaults never open a war (the LTGD war gate decides about new wars).
    local stK = 600
    try { stK = ::game.campaign().diplomacyWith(facId(pol.nm), facId(onm)).state } catch (eK) { stK = 600 }
    return stK >= 600
}

// v2.30 STRATEGIST LIVE: with auto=1 a faction's kill/zone/guard come from strategist.nut
// (::EX.stratLive[fn], refreshed at each of its turn starts). The hand-written guard circles
// stay on top of the strategist's; everything else in the hand line (ignore, personas,
// maxwars, exec...) is untouched. Without a plan yet the hand line is used as is.
function polFor(fn) {
    if (!(fn in steerPol)) return null
    local p = steerPol[fn]
    if (p.auto != 1) return p
    local lv = null
    try { if (("EX" in getroottable()) && ("stratLive" in ::EX) && (fn in ::EX.stratLive)) lv = ::EX.stratLive[fn] } catch (eL) { lv = null }
    if (lv == null) return p
    local gd = lv.guard
    if (p.hguard != "") {
        local have = {}
        if (gd != "") foreach (lg in gd.split("+")) have[lg.split(":")[0]] <- true
        foreach (hg in p.hguard.split("+")) {
            local hn = hg.split(":")[0]
            if (hn in have) continue          // (Quirrel strings have no find())
            have[hn] <- true
            gd += (gd == "" ? "" : "+") + hg
        }
    }
    local nvS = ("naval" in lv) ? lv.naval : ""
    local sig = "" + lv.turn + "|" + lv.zone + "|" + lv.kill + "|" + gd + "|" + nvS
    p.kill = lv.kill
    p.zone = lv.zone
    p.guard = gd
    p.naval <- nvS
    if (sig != p.autoSig) {
        p.autoSig = sig
        logAib("STEER|AUTO|" + fn + "|turn=" + lv.turn + "|zone=" + lv.zone + "|kill=" + lv.kill + "|guard=" + gd
               + (nvS != "" ? "|naval=" + nvS : ""))
    }
    return p
}

// v2.22 helper: radius of a named circle from the pol config
function circleRad(pol, zname, guardFlag) {
    local src = (guardFlag == 1) ? pol.guard : pol.zone
    if (src == "") return 10
    local zs = src.split("+")
    for (local i = 0; i < zs.len(); i++) {
        local p = zs[i].split(":")
        if (p[0] == zname) return (p.len() > 1) ? p[1].tointeger() : 10
    }
    return 10
}

// v2.22 helper: is this army standing ON a settlement tile (garrisoned)?
// attackArmy refuses garrisoned defenders - those are siege/assault jobs.
function armyOnSettlement(ax, ay) {
    local nf = 0
    try { nf = ::game.factionCount() } catch (e) { return false }
    for (local fi = 0; fi < nf; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (e) { continue }
        if (of == null || !of.valid) continue
        local ns = 0
        try { ns = of.settlementCount } catch (e) { continue }
        for (local si = 0; si < ns; si++) {
            local s = null
            try { s = of.settlement(si) } catch (e) { continue }
            if (s == null || !s.valid) continue
            local sx = 0, sy = 0
            try { sx = s.tileX; sy = s.tileY } catch (e) { continue }
            if (sx == ax && sy == ay) return true
        }
    }
    return false
}

// v2.22 helper: kill-list field armies inside the active cluster circle
// (not navy, not garrisoned, leadered - attackArmy needs a general on the
// defender side). Strength carried for the engagement gate.
// v2.30 (2026-12-17): the hunt opened wars. kill=gattilusi was a NEUTRAL faction and the hunt
// attacked its stacks anyway (Gattilusi war, turn 9), and a battle drags in every adjacent stack
// allied to the defender (BATTLE::commit_battle_transgressions - war with each of them). Now only
// factions we are already AT WAR with (or rebels) are hunted, and a target with a stack of any
// not-at-war faction within 2 tiles is skipped.
function circleFieldTargets(fn, f, pol, ax, ay, rad) {
    local out = []
    local nf = 0
    try { nf = ::game.factionCount() } catch (e) { return out }
    local myId = facId(fn)
    local cmpH = null
    try { cmpH = ::game.campaign() } catch (eCh) { return out }
    local bystanders = []
    local reach = rad + 2
    for (local fi = 0; fi < nf; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (e) { continue }
        if (of == null || !of.valid) continue
        local onm = ""
        try { onm = of.name } catch (e) { continue }
        if (onm == fn) continue
        local stH = 600
        if (onm != "slave") {
            stH = -1
            try { stH = cmpH.diplomacyWith(myId, fi).state } catch (eSh) { stH = -1 }
        }
        if (stH < 600) {
            local nb = 0
            try { nb = of.armyCount } catch (eNb) { nb = 0 }
            for (local bi = 0; bi < nb; bi++) {
                local ba = null
                try { ba = of.army(bi) } catch (eBa) { continue }
                if (ba == null || !ba.valid) continue
                local bx = 0, by = 0
                try { bx = ba.tileX; by = ba.tileY } catch (eBx) { continue }
                local bdx = bx - ax, bdy = by - ay
                if (bdx * bdx + bdy * bdy <= reach * reach) bystanders.append({ x = bx, y = by })
            }
            continue                          // not at war: never a hunt target
        }
        if (!killHas(pol, onm) && onm != "slave") continue
        local na = 0
        try { na = of.armyCount } catch (e) { continue }
        for (local ai = 0; ai < na; ai++) {
            local a = null
            try { a = of.army(ai) } catch (e) { continue }
            if (a == null || !a.valid) continue
            local navy = false
            try { navy = a.isNavy } catch (e) { navy = false }
            if (navy) continue
            local ax2 = 0, ay2 = 0
            try { ax2 = a.tileX; ay2 = a.tileY } catch (e) { continue }
            local dx = ax2 - ax, dy = ay2 - ay
            if (dx * dx + dy * dy > rad * rad) continue
            if (armyOnSettlement(ax2, ay2)) continue
            local ld = false
            try { local l = a.leader; ld = (l != null && l.valid) } catch (e) { ld = false }
            if (!ld) continue
            local str = 0
            try { str = a.strength } catch (e) { str = 0 }
            if (str <= 0) continue
            out.append({ a = a, str = str, x = ax2, y = ay2 })
        }
    }
    if (bystanders.len() == 0) return out
    local safe = []
    foreach (c in out) {
        local near = false
        foreach (b in bystanders) {
            local ddx = b.x - c.x, ddy = b.y - c.y
            if (ddx >= -2 && ddx <= 2 && ddy >= -2 && ddy <= 2) { near = true; break }
        }
        if (near) logAib("WAR|" + fn + "|hunt|skip|" + c.x + "," + c.y + "|bystander")
        else safe.append(c)
    }
    return safe
}

// v2.22 FIELD-ARMY-FIRST (Paul: "unless you can finish the siege quickly
// first target field armies in the cluster"): the roamers retake our towns
// while our stacks sit in sieges (Bobovac/Duvno fell exactly this way), so
// inside the active circle a beatable enemy field army jumps the settlement
// queue. Engage the NEAREST one our stack outnumbers; the walk away lifts
// a slow siege, which the caller resets. Returns true when an attack was
// ordered (or dry-logged) - the caller stops here for this pass.
function fieldHunt(fn, f, pol, stx, fist, refx, refy, haveRef, ax, ay, rad, dry, tag) {
    if (fist == null) return false
    local fs = 0
    try { fs = fist.strength } catch (e) { fs = 0 }
    if (fs <= 0) return false
    local cands = circleFieldTargets(fn, f, pol, ax, ay, rad)
    if (cands.len() == 0) return false
    local pick = null
    local pd = -1
    for (local i = 0; i < cands.len(); i++) {
        local c = cands[i]
        if (c.str > fs) continue
        local d2 = 0
        if (haveRef) { local dx = c.x - refx, dy = c.y - refy; d2 = dx * dx + dy * dy }
        if (pd < 0 || d2 < pd) { pd = d2; pick = c }
    }
    if (pick == null) return false
    local pfx = (tag == "L2") ? ("L2|" + fn) : fn
    if (dry) { logAib("WAR|DRY|" + pfx + "|hunt|" + pick.x + "," + pick.y + "|str=" + pick.str); return true }
    local ok = false
    try { ok = fist.attackArmy(pick.a) } catch (e) { ok = false }
    if (ok) {
        logAib("WAR|" + pfx + "|hunt|attack|" + pick.x + "," + pick.y
                 + "|str=" + pick.str + "|fist=" + fs + "|ok=1")
        stx.phase = "hunt"
        stx.stall = 0
        return true
    }
    logAib("WAR|" + pfx + "|hunt|refused|" + pick.x + "," + pick.y + "|str=" + pick.str)
    return false
}

// v2.22.1 helper: the strongest kill-list field army within DANGER_R=6
// tiles of (ax,ay) that OUTNUMBERS myStr - the stack that can destroy ours.
// Unlike circleFieldTargets this INCLUDES leaderless enemy stacks (a
// captain-led army can still intercept us even though attackArmy refuses
// it as a target) but still skips navies and armies garrisoning a
// settlement. Returns {a,str,x,y} or null.
function threatScan(fn, f, pol, ax, ay, myStr) {
    local out = null
    local nf = 0
    try { nf = ::game.factionCount() } catch (e) { return null }
    for (local fi = 0; fi < nf; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (e) { continue }
        if (of == null || !of.valid) continue
        local onm = ""
        try { onm = of.name } catch (e) { continue }
        if (onm == fn) continue
        if (!killHas(pol, onm) && onm != "slave") continue
        local na = 0
        try { na = of.armyCount } catch (e) { continue }
        for (local ai = 0; ai < na; ai++) {
            local a = null
            try { a = of.army(ai) } catch (e) { continue }
            if (a == null || !a.valid) continue
            local navy = false
            try { navy = a.isNavy } catch (e) { navy = false }
            if (navy) continue
            local ax2 = 0, ay2 = 0
            try { ax2 = a.tileX; ay2 = a.tileY } catch (e) { continue }
            local dx = ax2 - ax, dy = ay2 - ay
            if (dx * dx + dy * dy > 36) continue
            if (armyOnSettlement(ax2, ay2)) continue
            local str = 0
            try { str = a.strength } catch (e) { str = 0 }
            if (str <= myStr) continue
            if (out == null || str > out.str) out = { a = a, str = str, x = ax2, y = ay2 }
        }
    }
    return out
}

// v2.22.1 helper: nearest own settlement tile - the shelter a threatened
// stack garrisons. Returns {x,y} or null.
function shelterTile(f, ax, ay) {
    local best = null
    local bd = -1
    local ns = 0
    try { ns = f.settlementCount } catch (e) { return null }
    for (local si = 0; si < ns; si++) {
        local s = null
        try { s = f.settlement(si) } catch (e) { continue }
        if (s == null || !s.valid) continue
        local sx = 0, sy = 0
        try { sx = s.tileX; sy = s.tileY } catch (e) { continue }
        local dx = sx - ax, dy = sy - ay
        local d2 = dx * dx + dy * dy
        if (bd < 0 || d2 < bd) { bd = d2; best = { x = sx, y = sy } }
    }
    return best
}

// v2.22.1 THREAT DODGE (Paul: "you should be aware of the armies that can
// destroy yours to avoid them"): a stronger kill-list enemy field stack
// within one move of our army -> walk to the nearest own settlement and
// garrison there until it goes away. A garrisoned stack cannot be
// attackArmy'd, and a siege of the town buys turns for the guard/muster.
// Returns true when this army's pass ends here (shelter move ordered, or
// already sheltering in place); false when there is nothing to dodge.
function threatDodge(fn, f, pol, stx, army, pfx, dry) {
    if (army == null || !army.valid) return false
    local ax = 0, ay = 0, ms = 0
    try { ax = army.tileX; ay = army.tileY; ms = army.strength } catch (e) { return false }
    if (ms <= 0) return false
    local thr = threatScan(fn, f, pol, ax, ay, ms)
    if (thr == null) return false
    local sh = shelterTile(f, ax, ay)
    if (sh == null) {
        // nowhere to shelter: log the threat, caller carries on
        logAib("WAR|" + pfx + "|dodge|noshelter|threat=" + thr.str + "@" + thr.x + "," + thr.y)
        return false
    }
    if (sh.x == ax && sh.y == ay) {
        // already garrisoned in the nearest town: hold until it goes away
        logAib("WAR|" + pfx + "|dodge|hold|town|threat=" + thr.str + "@" + thr.x + "," + thr.y)
        return true
    }
    if (dry) {
        logAib("WAR|DRY|" + pfx + "|dodge|" + ax + "," + ay + "->" + sh.x + "," + sh.y
                 + "|threat=" + thr.str + "@" + thr.x + "," + thr.y)
        return true
    }
    local r = null
    try { r = army.moveTo(sh.x, sh.y, false) } catch (e) { r = null }
    logAib("WAR|" + pfx + "|dodge|" + ax + "," + ay + "->" + sh.x + "," + sh.y
             + "|threat=" + thr.str + "@" + thr.x + "," + thr.y + "|ok=" + (r != null ? 1 : 0))
    if (stx != null) { stx.stall = 0 }
    return true
}

// v2.24 helper: own settlements within REINF_R tiles of any kill-list/slave
// enemy settlement or enemy field army = FRONTLINE. Each row carries its
// garrison strength (0 when none readable).
function frontlineTowns(fn, f, pol) {
    local out = []
    local ns = 0
    try { ns = f.settlementCount } catch (e) { return out }
    if (ns == 0) return out
    local en = []
    local nf = 0
    try { nf = ::game.factionCount() } catch (e) { return out }
    for (local fi = 0; fi < nf; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (e) { continue }
        if (of == null || !of.valid) continue
        local onm = ""
        try { onm = of.name } catch (e) { continue }
        if (onm == fn) continue
        if (!killHas(pol, onm) && onm != "slave") continue
        local nse = 0
        try { nse = of.settlementCount } catch (e) { continue }
        for (local si = 0; si < nse; si++) {
            local s = null
            try { s = of.settlement(si) } catch (e) { continue }
            if (s == null || !s.valid) continue
            local sx = 0, sy = 0
            try { sx = s.tileX; sy = s.tileY } catch (e) { continue }
            en.append({ x = sx, y = sy })
        }
        local na = 0
        try { na = of.armyCount } catch (e) { continue }
        for (local ai = 0; ai < na; ai++) {
            local a = null
            try { a = of.army(ai) } catch (e) { continue }
            if (a == null || !a.valid) continue
            local nav = false
            try { nav = a.isNavy } catch (e) { nav = false }
            if (nav) continue
            local ax = 0, ay = 0
            try { ax = a.tileX; ay = a.tileY } catch (e) { continue }
            en.append({ x = ax, y = ay })
        }
    }
    if (en.len() == 0) return out
    for (local i = 0; i < ns; i++) {
        local s = null
        try { s = f.settlement(i) } catch (e) { continue }
        if (s == null || !s.valid) continue
        local sx = 0, sy = 0
        try { sx = s.tileX; sy = s.tileY } catch (e) { continue }
        local near = false
        for (local j = 0; j < en.len(); j++) {
            local dx = en[j].x - sx, dy = en[j].y - sy
            if (dx * dx + dy * dy <= 100) { near = true; break }   // REINF_R = 10
        }
        if (!near) continue
        local gs = 0
        try { local g = s.army; if (g != null && g.valid) gs = g.strength } catch (e) { gs = 0 }
        if (gs < 0) gs = 0
        local nm = ""
        try { nm = s.name } catch (e) { nm = "" }
        out.append({ x = sx, y = sy, gs = gs, name = nm })
    }
    return out
}

// v2.24 REINFORCE (Paul: "you also could move units from your other cities
// to the frontline towns. AI usually keeps skeleton crews"): campaign 17's
// bleed was ungarrisoned frontline towns falling to 2-8k stacks while 80+
// idle armies stood in the rear. Once per turn the weakest frontline town
// (enemy within 10 tiles, garrison below the 1500 skeleton line, not
// already covered by a standing stack) receives the nearest idle own field
// stack. Donor order: idle roamers first (never the fist or lane 2), then
// rear-city garrison stacks of 4000+ (safe interior, autoGarrison refills).
// A stack standing ON a town tile is garrisoned for attackArmy purposes and
// joins the siege defense. Never strips a FRONTLINE garrison.
function execReinforce(fn, f, pol) {
    if (pol == null || pol.exec != 1) return
    local ts = topStacks(f)
    local na = 0
    try { na = f.armyCount } catch (e) { return }
    if (na == 0) return
    local fld = []
    for (local i = 0; i < na; i++) {
        local a = null
        try { a = f.army(i) } catch (e) { continue }
        if (navReserved(f, a)) continue      // v2.32: the landing force is the naval lane's own
        if (a == null || !a.valid) continue
        local nav = false
        try { nav = a.isNavy } catch (e) { nav = false }
        if (nav) continue
        local ax = 0, ay = 0, str = 0
        try { ax = a.tileX; ay = a.tileY; str = a.strength } catch (e) { continue }
        if (str <= 0) continue
        fld.append({ a = a, x = ax, y = ay, str = str })
    }
    if (fld.len() == 0) return
    local towns = frontlineTowns(fn, f, pol)
    if (towns.len() == 0) return
    local pick = null
    for (local i = 0; i < towns.len(); i++) {
        local t = towns[i]
        if (t.gs >= 1500) continue
        local covered = false
        for (local j = 0; j < fld.len(); j++) {
            if (fld[j].x == t.x && fld[j].y == t.y) { covered = true; break }
        }
        if (covered) continue
        if (pick == null || t.gs < pick.gs) pick = t
    }
    if (pick == null) return
    local don = null
    local dd = -1
    for (local j = 0; j < fld.len(); j++) {
        local c = fld[j]
        if (c.a == ts.first || c.a == ts.second) continue
        // never strip a FRONTLINE garrison or pull a stack already
        // standing on a frontline tile - those are the defenders
        local onFront = false
        for (local k = 0; k < towns.len(); k++) {
            if (towns[k].x == c.x && towns[k].y == c.y) { onFront = true; break }
        }
        if (onFront) continue
        local dx = c.x - pick.x, dy = c.y - pick.y
        local d2 = dx * dx + dy * dy
        local roam = !armyOnSettlement(c.x, c.y)
        if (!roam && c.str < 4000) continue       // rear garrison donors only
        if (roam && c.str < 1000) continue        // too small to matter
        if (dd < 0 || d2 < dd) { dd = d2; don = c }
    }
    if (don == null) return
    local r = null
    try { r = don.a.moveTo(pick.x, pick.y, false) } catch (e) { r = null }
    logAib("WAR|" + fn + "|reinforce|from=" + don.x + "," + don.y
             + "|to=" + pick.name + "|str=" + don.str + "|gar=" + pick.gs
             + "|ok=" + (r != null ? 1 : 0))
}

// v2.26 tuning knobs (campaign-19 postmortem, Paul approved ALL FIVE plus
// the recruitment drive; doctrine ledger 2026-12-16). NOTE: top-level <-
// newslots DO NOT COMPILE in this Quirrel dialect (campaign-20 live
// failure: "Unknown variable [RELIEF_R2]", module failed to load) - use
// const like every other module constant.
const RELIEF_R2 = 64       // relief tripwire: the stack must be within 8 tiles
                           // of the besieger (also IS the fist's zone pinning -
                           // it can only leave its circle for a nearby siege)
const RELIEF_MIN = 2000    // besiegers below this are ping sieges - the garrison,
                           // autoGarrison and v2.24 reinforce handle them
const FIST_RELIEF_MIN = 15000 // v2.26 role split: L2 is the fire brigade, the
                              // fist only breaks BIG sieges (0 when L2 is dead)
const MUSTER_CAP = 60000   // stop merging idle stacks into the fist past this
const DRIVE_R2 = 36        // recruitment drive: own regions within 6 tiles of
                          // a besieged town flip to military production
// v2.27 knobs (campaign-20 postmortem, Paul ruled "build all" for A+B+M7)
const FIST_RECOVER_MIN = 15000 // v2.27 B recovery floor: the fist under this
                              // stands down ALL offense and remusters (it
                              // bled 65k->3k in campaign 20 with no floor)
const MERC_FRAC = 60       // v2.27 M7: hire budget = treasury * 60%
const MERC_RESERVE = 3000  // v2.27 M7: never spend the last 3k florins
const COMBINE_PCT = 115    // v2.27 A: fist+L2 must reach 115% of the besieger

// v2.27 M7 MERCENARY MUSTER REQUEST (Paul: "Can you recruit mercenaries
// from regional pools, outside the cities? Maybe the issue is that you
// can't quickly muster enough forces"): the Squirrel Army accessor cannot
// hire (mercenariesAvailable is a read-only bool), so this LOGS a request
// line and the Lua relay (ai_bridge_io.lua routeLine) executes the EOP
// hire from the stack tile's regional merc pool. One request per stack
// per turn (stx.mrc). Line format parsed by the relay:
//   WAR|<fac>|MERCREQ|x,y|budget=N|lane=fist|reason=relief|def=N
function mercReq(fn, f, stx, army, pfx, reason, deficit) {
    if (army == null || !army.valid) return false
    local ax = 0, ay = 0
    try { ax = army.tileX; ay = army.tileY } catch (eM0) { return false }
    local ctn = -1
    try { ctn = ::game.campaign().turnNumber } catch (eM1) { ctn = -1 }
    if (ctn >= 0) {
        if (!("mrc" in stx)) stx.mrc <- -1
        if (stx.mrc == ctn) return false
        stx.mrc = ctn
    }
    local money = -1
    try { money = f.money } catch (eM2) { money = -1 }
    if (money < 0) return false
    local bud = money * MERC_FRAC / 100 - MERC_RESERVE
    if (bud > money - MERC_RESERVE) bud = money - MERC_RESERVE
    if (bud < 500) return false        // nothing worth hiring with
    local lane = "fist"
    if (pfx.len() >= 3 && pfx.slice(0, 3) == "L2|") lane = "L2"
    logAib("WAR|" + fn + "|MERCREQ|" + ax + "," + ay + "|budget=" + bud
             + "|lane=" + lane + "|reason=" + reason + "|def=" + deficit)
    return true
}

// v2.25 helper: OUR settlements with a kill-list/slave enemy field stack at
// their walls (within 2 tiles - besiegers sit adjacent or on the town tile).
// This set was invisible to the executor before: zoneTarget only picks
// ENEMY-held settlements, so a besieged own town had no code path at all.
// Returns {a, str, x, y, name} rows (a = the besieger army).
function besiegedTowns(fn, f, pol) {
    local out = []
    local ns = 0
    try { ns = f.settlementCount } catch (e) { return out }
    if (ns == 0) return out
    local foes = []
    local nf = 0
    try { nf = ::game.factionCount() } catch (e) { return out }
    for (local fi = 0; fi < nf; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (e) { continue }
        if (of == null || !of.valid) continue
        local onm = ""
        try { onm = of.name } catch (e) { continue }
        if (onm == fn) continue
        if (!killHas(pol, onm) && onm != "slave") continue
        local na = 0
        try { na = of.armyCount } catch (e) { continue }
        for (local ai = 0; ai < na; ai++) {
            local a = null
            try { a = of.army(ai) } catch (e) { continue }
            if (a == null || !a.valid) continue
            local nav = false
            try { nav = a.isNavy } catch (e) { nav = false }
            if (nav) continue
            local ax = 0, ay = 0, str = 0
            try { ax = a.tileX; ay = a.tileY; str = a.strength } catch (e) { continue }
            if (str <= 0) continue
            foes.append({ a = a, x = ax, y = ay, str = str })
        }
    }
    if (foes.len() == 0) return out
    for (local i = 0; i < ns; i++) {
        local s = null
        try { s = f.settlement(i) } catch (e) { continue }
        if (s == null || !s.valid) continue
        local sx = 0, sy = 0
        try { sx = s.tileX; sy = s.tileY } catch (e) { continue }
        local nm = ""
        try { nm = s.name } catch (e) { nm = "" }
        for (local j = 0; j < foes.len(); j++) {
            local dx = foes[j].x - sx, dy = foes[j].y - sy
            if (dx * dx + dy * dy > 4) continue    // within 2 tiles = at the walls
            out.append({ a = foes[j].a, str = foes[j].str, x = foes[j].x, y = foes[j].y,
                         tx = sx, ty = sy, name = nm })
            break
        }
    }
    return out
}

// v2.25 SIEGE-BREAKER (Paul: "as bosnia you are real pushover, not at a
// single point you tried to break the siege"): relief jumps the cluster
// pick and the hunt. When one of our towns has an enemy at its walls and
// OUR stack outnumbers that besieger, attackArmy it; the won battle lifts
// the siege. Runs in BOTH lanes (the fist and lane 2 each engage besiegers
// THEY can beat; a besieger too strong for any single stack still falls
// through to the dodge - combined-arms relief remains a candidate, it
// would have to merge the lanes and break their structure).
// v2.26 (campaign-19 postmortem: the 135k ottoman fist spent the run as a
// fire brigade crushing 7.8k besiegers while conquest stalled): THREE new
// gates. (1) TRIPWIRE: only besiegers within RELIEF_R tiles of the stack -
// this also pins the fist to its current zone. (2) THREAT FLOOR: besiegers
// under RELIEF_MIN are ping sieges, garrison+reinforce handle them.
// (3) ROLE SPLIT + DEDUPE: bigMin is the minimum besieger strength THIS
// lane engages (fist: FIST_RELIEF_MIN, only big sieges; L2: 0, fire
// brigade); skipX/skipY drops the besieger the OTHER lane already claimed
// this turn (stx.rlx/rly/rlt) - one besieger, one stack, no dogpiling.
function siegeBreak(fn, f, pol, stx, army, pfx, dry, bigMin, skipX, skipY) {
    if (army == null || !army.valid) return false
    local ms = 0, mx = 0, my = 0
    try { ms = army.strength; mx = army.tileX; my = army.tileY } catch (e) { return false }
    if (ms <= 0) return false
    local bt = besiegedTowns(fn, f, pol)
    if (bt.len() == 0) return false
    local pick = null
    local pd = -1
    local weak = null      // v2.27 M7: nearest UNWINNABLE besieger in reach
    local wd = -1
    for (local i = 0; i < bt.len(); i++) {
        local t = bt[i]
        if (t.str < RELIEF_MIN) continue          // v2.26: ping siege, ignore
        if (t.str < bigMin) continue              // v2.26: other lane's job
        if (t.str > ms) {                         // unwinnable alone...
            local wx = t.x - mx, wy = t.y - my
            local w2 = wx * wx + wy * wy
            if (w2 <= RELIEF_R2 && (wd < 0 || w2 < wd)) { wd = w2; weak = t }
            continue                              // no suicide
        }
        if (skipX >= 0 && t.x == skipX && t.y == skipY) continue // claimed
        local dx = t.x - mx, dy = t.y - my
        local d2 = dx * dx + dy * dy
        if (d2 > RELIEF_R2) continue              // v2.26: tripwire/zone pin
        if (pd < 0 || d2 < pd) { pd = d2; pick = t }
    }
    if (pick == null) {
        // v2.27 M7: an unwinnable besieger inside the tripwire -> merc
        // request; the stack remusters from the regional pool this turn
        // and retries when it can win (or combinedRelief merges lanes).
        if (weak != null && !dry) mercReq(fn, f, stx, army, pfx, "relief", weak.str - ms)
        return false
    }
    // v2.26 dedupe handoff: claim the target so the other lane skips it
    local ctn = -1
    try { ctn = ::game.campaign().turnNumber } catch (eC) { ctn = -1 }
    if (!("rlx" in stx)) { stx.rlx <- -1; stx.rly <- -1; stx.rlt <- -2 }
    stx.rlx = pick.x
    stx.rly = pick.y
    stx.rlt = ctn
    if (dry) {
        logAib("WAR|DRY|" + pfx + "|relief|" + pick.name + "|str=" + pick.str + "|fist=" + ms)
        return true
    }
    local ok = false
    try { ok = army.attackArmy(pick.a) } catch (e) { ok = false }
    logAib("WAR|" + pfx + "|relief|attack|" + pick.x + "," + pick.y
             + "|town=" + pick.name + "|str=" + pick.str + "|fist=" + ms
             + "|ok=" + (ok ? 1 : 0))
    if (ok) {
        stx.phase = "relief"
        stx.stall = 0
        stx.dest = ""
    }
    return ok
}

// v2.27 A COMBINED-ARMS RELIEF (campaign-20 postmortem: bosnia watched
// Duvno/Jajce/Bobovac/Doboj fall because 30-46k besiegers beat any single
// stack; Paul approved "build all" including this): when a besieger is too
// strong for the fist ALONE but fist+L2 COMBINED reach COMBINE_PCT of it,
// and L2 is already on/next to the fist's tile (mergeInto donor rule
// d2<=4) with a unit count that fits (fist+L2 <= 18), merge L2 into the
// fist and attack. Lane 2 is spent by design - a one-time emergency move;
// the next-strongest stack becomes the new L2 on a later pass.
function combinedRelief(fn, f, pol, stx, ts, dry) {
    local fist = ts.first
    local l2 = ts.second
    if (fist == null || !fist.valid || l2 == null || !l2.valid) return false
    local fs = 0, fx = 0, fy = 0, fu = 0
    try { fs = fist.strength; fx = fist.tileX; fy = fist.tileY; fu = fist.unitCount } catch (eC0) { return false }
    local ls = 0, lx = 0, ly = 0, lu = 0
    try { ls = l2.strength; lx = l2.tileX; ly = l2.tileY; lu = l2.unitCount } catch (eC1) { return false }
    if (fs <= 0 || ls <= 0) return false
    if (fu + lu > 18) return false               // engine army cap headroom
    local ddx0 = lx - fx, ddy0 = ly - fy
    if (ddx0 * ddx0 + ddy0 * ddy0 > 4) return false // mergeInto: same/adjacent tile
    local bt = besiegedTowns(fn, f, pol)
    if (bt.len() == 0) return false
    local pick = null
    local pd = -1
    for (local i = 0; i < bt.len(); i++) {
        local t = bt[i]
        if (t.str < RELIEF_MIN) continue          // ping siege
        if (t.str <= fs) continue                 // fist alone wins -> siegeBreak
        if ((fs + ls) * 100 <= t.str * COMBINE_PCT) continue // no margin
        local dx = t.x - fx, dy = t.y - fy
        local d2 = dx * dx + dy * dy
        if (d2 > RELIEF_R2) continue              // tripwire/zone pin
        if (pd < 0 || d2 < pd) { pd = d2; pick = t }
    }
    if (pick == null) return false
    if (dry) {
        logAib("WAR|DRY|" + fn + "|relief|combine|" + pick.name + "|str=" + pick.str
                 + "|fist=" + fs + "|l2=" + ls)
        return true
    }
    local okM = false
    try { okM = l2.mergeInto(fist, false) } catch (eM) { okM = false }
    if (!okM) {
        logAib("WAR|" + fn + "|relief|combine|mergefailed|" + pick.name
                 + "|fist=" + fs + "|l2=" + ls)
        return false
    }
    local ok = false
    try { ok = fist.attackArmy(pick.a) } catch (eA) { ok = false }
    logAib("WAR|" + fn + "|relief|combined|attack|" + pick.x + "," + pick.y
             + "|town=" + pick.name + "|str=" + pick.str
             + "|fist=" + (fs + ls) + "|ok=" + (ok ? 1 : 0))
    if (ok) {
        stx.phase = "relief"
        stx.stall = 0
        stx.dest = ""
    }
    return true
}

// v2.26 (Paul: "a siege should result in recruitment drive around besieged
// region"): stateless reaction - while a REAL enemy stack (>= 1000 str)
// sits at the walls of one of our towns, flip the production of our regions
// within DRIVE_R tiles of that town to military (productionType 2). The
// drive lasts exactly as long as the siege does: relief lifts it (or the
// town falls) and the static prodType keys / native AI take over again.
// Runs from pushSteerTurn every steered turn, econ turns included -
// defence costs nothing.
function execDrive(fn, aif) {
    local f = null
    try { f = aif.faction } catch (eD0) { return }
    if (f == null || !f.valid) return
    local pol = polFor(fn)
    if (pol == null || !pol.on) return
    local bt = besiegedTowns(fn, f, pol)
    if (bt.len() == 0) return
    local spots = []
    foreach (t in bt) {
        if (t.str >= 1000) spots.append({ tx = t.tx, ty = t.ty, name = t.name })
    }
    if (spots.len() == 0) return
    local pa = null
    try { pa = aif.productionAi } catch (eD1) { return }
    if (pa == null || !pa.valid) return
    local rcc = 0
    try { rcc = pa.regionControllerCount } catch (eD2) { return }
    local hits = 0
    for (local r = 0; r < rcc; r++) {
        local rc = null
        try { rc = pa.regionController(r) } catch (eD3) { continue }
        if (rc == null || !rc.valid) continue
        local s = null
        try { s = rc.settlement } catch (eD4) { continue }
        if (s == null || !s.valid) continue
        local sx = 0, sy = 0
        try { sx = s.tileX; sy = s.tileY } catch (eD5) { continue }
        foreach (sp in spots) {
            local dx = sx - sp.tx, dy = sy - sp.ty
            if (dx * dx + dy * dy > DRIVE_R2) continue
            try { rc.productionType = 2 } catch (eD6) { continue }
            hits = hits + 1
            break
        }
    }
    if (hits > 0) {
        local nm = ""
        foreach (sp in spots) { nm = nm + ((nm == "") ? "" : "+") + sp.name }
        logAib("STEER|DRIVE|" + fn + "|siege=" + nm + "|milRegions=" + hits)
    }
}

// enemy-held settlements within zrad tiles of the anchor (circular,
// dx*dx+dy*dy <= zrad*zrad): owner not us, on the kill= list or rebel
// (v2.21.1: neutrals NEVER count - a circle is CLEAN once its enemies are
// gone, so the executor moves on instead of declaring wars on neutrals).
// clearing them is cluster consolidation too. Each entry carries the defence
// score the picker sorts on: real garrison strength when readable, else the
// M4 population estimate.
function zoneCluster(fn, f, pol, zname, zrad) {
    local out = []
    local at = anchorTile(zname)
    if (at == null) return out
    local ig = pol.ignore.split("+")
    local n = 0
    try { n = ::game.factionCount() } catch (e) { return out }
    for (local fi = 0; fi < n; fi++) {
        local of = null
        try { of = ::game.faction(fi) } catch (e) { continue }
        if (of == null || !of.valid) continue
        local onm = ""
        try { onm = of.name } catch (e) { continue }
        if (onm == fn) continue
        // v2.21.1: only kill-list enemies and rebels count as cluster targets
        if (!killHas(pol, onm) && onm != "slave") continue
        if (arrHas(ig, onm)) continue
        local on = 0
        try { on = of.settlementCount } catch (e) { continue }
        for (local si = 0; si < on; si++) {
            local s = null
            try { s = of.settlement(si) } catch (e) { continue }
            if (s == null || !s.valid) continue
            local sx = 0, sy = 0, sn = ""
            try { sx = s.tileX; sy = s.tileY; sn = s.name } catch (e) { continue }
            local adx = sx - at.x, ady = sy - at.y
            if (adx * adx + ady * ady > zrad * zrad) continue
            local gs = 0
            try { local g = s.army; if (g != null && g.valid) gs = g.strength } catch (e) {}
            if (gs <= 0) { try { gs = s.population / 50 + 300 } catch (e) { gs = 500 } }
            out.append({ s = s, name = sn, gs = gs })
        }
    }
    return out
}

// pick inside one circle: LEAST-DEFENDED first (Paul's rule for bosnia),
// tie-break nearest to the fist position. skipName lets lane 2 avoid the
// fist's target.
function clusterPick(cl, skipName, refx, refy, haveRef) {
    local pick = null
    foreach (c in cl) {
        if (skipName != "" && c.name == skipName) continue
        if (pick == null) { pick = c; continue }
        if (c.gs < pick.gs) { pick = c; continue }
        if (c.gs == pick.gs && haveRef) {
            local pn = pick.s
            local px = 0, py = 0
            try { px = pn.tileX; py = pn.tileY } catch (e) { continue }
            try {
                local nx = c.s.tileX, ny = c.s.tileY
                local ndx = nx - refx, ndy = ny - refy
                local pdx = px - refx, pdy = py - refy
                if (ndx * ndx + ndy * ndy < pdx * pdx + pdy * pdy) pick = c
            } catch (e) {}
        }
    }
    return pick
}

// v2.21 priority ladder: GUARD CIRCLES FIRST (Paul: "draw circles around key
// cities of high value that you want to defend" - an enemy settlement inside
// a guard circle jumps the whole offensive queue: lost ground near a key
// city is retaken first), then the staged offensive zones. Returns the pick
// plus {zname, guard, n} for logging, or null when every circle is clean.
// v2.35 THEATRE: the fist (haveRef = its tile) answers only guard circles within FIST_GUARD_REACH
// tiles; a guard circle in the other theatre is lane 2's and the reinforcement drive's job, so the
// fist is not dragged from the Balkans to the Anatolian coast and back. Lane 2 (haveRef false) and
// the zones are unaffected.
const FIST_GUARD_REACH = 30
function zoneTarget(fn, f, pol, skipName, refx, refy, haveRef) {
    local gl = []
    if (pol.guard != "") gl = pol.guard.split("+")
    for (local gi = 0; gi < gl.len(); gi++) {
        local gp = gl[gi].split(":")
        if (gp.len() < 1 || gp[0] == "") continue
        if (haveRef) {
            local gat = null
            try { gat = anchorTile(gp[0]) } catch (eGa) { gat = null }
            if (gat != null) {
                local gdx = gat.x - refx, gdy = gat.y - refy
                if (gdx * gdx + gdy * gdy > FIST_GUARD_REACH * FIST_GUARD_REACH) continue
            }
        }
        local zrad = (gp.len() > 1) ? gp[1].tointeger() : 8
        local cl = zoneCluster(fn, f, pol, gp[0], zrad)
        local pick = clusterPick(cl, skipName, refx, refy, haveRef)
        if (pick != null)
            return { s = pick.s, name = pick.name, gs = pick.gs, zname = gp[0],
                     guard = 1, n = cl.len() }
    }
    local zl = []
    if (pol.zone != "") zl = pol.zone.split("+")
    for (local zi = 0; zi < zl.len(); zi++) {
        local zp = zl[zi].split(":")
        if (zp.len() < 1 || zp[0] == "") continue
        local zrad = (zp.len() > 1) ? zp[1].tointeger() : 10
        local cl = zoneCluster(fn, f, pol, zp[0], zrad)
        local pick = clusterPick(cl, skipName, refx, refy, haveRef)
        if (pick != null)
            return { s = pick.s, name = pick.name, gs = pick.gs, zname = zp[0],
                     guard = 0, n = cl.len() }
    }
    return null
}

// M8 muster: merge nearby idle field stacks into the fist (donor.mergeInto).
// Same/adjacent tile donors only, max per turn, cap below ~20 units.
// v2.21: skipIdx protects the lane-2 stack - in cluster mode the second
// stack is a working lane, not a donor (otherwise the muster keeps eating
// it and "attack 2 at once" can never happen).
function tryMuster(fn, f, fist, dry, maxn, skipIdx) {
    local merged = 0
    local fx = 0, fy = 0
    try { fx = fist.tileX; fy = fist.tileY } catch (e) { return 0 }
    local un = 0
    try { un = fist.unitCount } catch (e) { return 0 }
    // v2.26 MUSTER_CAP (Paul, campaign-19 postmortem: the fist bloated to
    // 135k and spent the run crushing 8k besiegers): past the cap the
    // donors stay separate - local relief reserves and reinforce donors.
    local fstr = 0
    try { fstr = fist.strength } catch (e) { fstr = 0 }
    if (fstr >= MUSTER_CAP) {
        logAib("WAR|muster|" + fn + "|cap|fist=" + fstr)
        return 0
    }
    local na = 0
    try { na = f.armyCount } catch (e) { return 0 }
    for (local i = 0; i < na && merged < maxn && un < 18; i++) {
        if (skipIdx >= 0 && i == skipIdx) continue
        local a = null
        try { a = f.army(i) } catch (e) { continue }
        if (navReserved(f, a)) continue      // v2.32: the landing force is the naval lane's own
        if (a == null || !a.valid) continue
        local nav = false
        try { nav = a.isNavy } catch (e) { nav = true }
        if (nav) continue
        local au = 0
        try { au = a.unitCount } catch (e) { continue }
        if (au < 2) continue
        local bsiege = false
        try { bsiege = (a.besiegedSettlement != null) } catch (e) { bsiege = true }
        if (bsiege) continue
        local ax = 0, ay = 0
        try { ax = a.tileX; ay = a.tileY } catch (e) { continue }
        local ddx = ax - fx, ddy = ay - fy
        if (ddx * ddx + ddy * ddy > 4) continue
        if (dry) { logAib("WAR|DRY|" + fn + "|merge|from=" + ax + "," + ay + "|units=" + au); merged = merged + 1; continue }
        local r = null
        try { r = a.mergeInto(fist, false) } catch (e) { r = null }
        if (r != null) {
            merged = merged + 1
            logAib("WAR|muster|" + fn + "|merged=" + au + "u|fist=" + un + "->+" + au)
            try { un = fist.unitCount } catch (e) {}
        }
    }
    return merged
}

// M4 assault gate + siege clock. Garrison strength from the real garrison
// stack when readable, else a population-based estimate (est=1).
function siegePhase(fn, f, pol, stx, sieger, bs, bsn, dry) {
    local gs = 0
    local est = 0
    try { local g = bs.army; if (g != null && g.valid) gs = g.strength } catch (e) {}
    if (gs <= 0) {
        try { gs = bs.population / 50 + 300; est = 1 } catch (e) { gs = 500; est = 1 }
    }
    local fs = 0
    try { fs = sieger.strength } catch (e) {}
    local sturns = 0
    try { local t = sieger.siegeTurns; if (t != null) sturns = t } catch (e) {}
    if (fs >= gs * 2 || (sturns >= 4 && fs >= gs)) {
        local can = false
        try { can = sieger.canAssault(bs) } catch (e) { can = false }
        if (can) {
            if (dry) { logAib("WAR|DRY|" + fn + "|assault|" + bsn + "|fist=" + fs + "|gar=" + gs + "|est=" + est); return }
            local ok = false
            try { ok = sieger.besiegeSettlement(bs, true) } catch (e) {}
            stx.assaultN = stx.assaultN + 1
            logAib("WAR|" + fn + "|assault|" + bsn + "|fist=" + fs + "|gar=" + gs + "|est=" + est + "|ok=" + (ok ? 1 : 0) + "|n=" + stx.assaultN)
        } else {
            // v2.22.1: building gear next to a stronger roamer in reach =
            // sitting duck: lift and shelter instead
            if (threatDodge(fn, f, pol, stx, sieger, fn, dry)) {
                if (!dry) { try { sieger.siegeFinished = true } catch (e) {} }
                stx.dest = ""
                return
            }
            logAib("WAR|" + fn + "|siege|gear|" + bsn + "|turns=" + sturns)
        }
    } else if (fs * 10 < gs * 12) {
        // below 1.2x: lift and remuster (M4/M13-R2)
        if (dry) { logAib("WAR|DRY|" + fn + "|lift|" + bsn + "|fist=" + fs + "|gar=" + gs); return }
        try { sieger.siegeFinished = true } catch (e) {}
        logAib("WAR|" + fn + "|lift|" + bsn + "|fist=" + fs + "|gar=" + gs + "|remuster")
        stx.dest = ""
    } else {
        // v2.22.1: holding at 1.2-2x while a stronger stack lurks in reach:
        // lift and shelter instead of waiting to be relieved off
        if (threatDodge(fn, f, pol, stx, sieger, fn, dry)) {
            if (!dry) { try { sieger.siegeFinished = true } catch (e) {} }
            stx.dest = ""
            return
        }
        logAib("WAR|" + fn + "|siege|hold|" + bsn + "|turns=" + sturns + "|fist=" + fs + "|gar=" + gs)
    }
}

// v2.32 NAVAL LANDING (2026-12-17: the engine's own sea planner kept sailing to rebel coasts -
// Odesa, Rimini - since a script cannot take rebels off its list, while the Knights of Rhodes
// raided Milas and Mugla from islands no land army reaches). The executor runs the landing on
// the strategist's naval target (stratLive[fn].navalRegion) itself, as its own lane:
//   assemble  a free fleet with an admiral + a field stack that is neither the fist nor lane 2,
//             strong enough for the garrison (NAV_MIN_STR, 1.5x the garrison); the stack walks to a
//             land tile next to the fleet
//   board     within NAV_EMBARK_R tiles: Army.transportingNavy = fleet (the engine's embark path)
//   sail      the fleet is ordered to a sea tile off the target town (cached per target)
//   land      next to that tile: Army.transportedArmy = null puts the stack ashore
//   siege     the stack is ordered onto the town; once it besieges, siegePhase decides the assault
// Handles are never stored: each turn the state is read off the map by the landing general's
// name (st.navx[fn].gen), so a save/reload or a script_reload resumes it. Every other executor
// routine skips that stack (navReserved). pol.dryrun only logs.
const NAV_MIN_STR = 4000
const NAV_EMBARK_R = 3
const NAV_SEA_R = 8          // search radius for the landing sea tile around the target town
const NAV_LOST_TURNS = 3     // the landing general not found this many turns -> the landing is over

function navState(fn) {
    if (!("navx" in st)) st.navx <- {}
    if (!(fn in st.navx))
        st.navx[fn] <- { reg = -1, lx = -1, ly = -1, gx = -1, gy = -1, gen = "", phase = "idle",
                         lost = 0, since = -1, dest = "", lastd2 = -1, stall = 0, towns = [],
                         money = -1, assaultN = 0, zone = "", guard = "", rlx = -1, rly = -1, rlt = -2 }
    return st.navx[fn]
}

function cheb(ax, ay, bx, by) {
    local dx = iabs(ax - bx), dy = iabs(ay - by)
    return (dx > dy) ? dx : dy
}

// a sea tile off the target town with a free land tile of that region next to it
function navLandingTile(regId, sx, sy) {
    local best = null
    local bestD = 999
    for (local dy = -NAV_SEA_R; dy <= NAV_SEA_R; dy++) {
        for (local dx = -NAV_SEA_R; dx <= NAV_SEA_R; dx++) {
            local t = null
            try { t = ::stratMap.tile(sx + dx, sy + dy) } catch (e) { t = null }
            if (t == null) continue
            local isL = true
            try { isL = t.isLand } catch (e) { isL = true }
            if (isL) continue
            for (local ny = -1; ny <= 1; ny++) {
                for (local nx = -1; nx <= 1; nx++) {
                    if (nx == 0 && ny == 0) continue
                    local gx = sx + dx + nx, gy = sy + dy + ny
                    local g = null
                    try { g = ::stratMap.tile(gx, gy) } catch (e) { g = null }
                    if (g == null) continue
                    local ok = false
                    try { ok = g.isLand && !g.isImpassable && g.regionId == regId && !g.hasSettlement && !g.hasArmy } catch (e) { ok = false }
                    if (!ok) continue
                    local d = cheb(gx, gy, sx, sy)
                    if (d < bestD) { bestD = d; best = { lx = sx + dx, ly = sy + dy, gx = gx, gy = gy } }
                }
            }
        }
    }
    return best
}

// a free land tile next to the fleet, for the stack to walk to before boarding
function navShoreTile(fx, fy) {
    for (local ny = -1; ny <= 1; ny++) {
        for (local nx = -1; nx <= 1; nx++) {
            if (nx == 0 && ny == 0) continue
            local t = null
            try { t = ::stratMap.tile(fx + nx, fy + ny) } catch (e) { t = null }
            if (t == null) continue
            local ok = false
            try { ok = t.isLand && !t.isImpassable && !t.hasSettlement && !t.hasArmy } catch (e) { ok = false }
            if (ok) return { x = fx + nx, y = fy + ny }
        }
    }
    return null
}

function execNaval(fn, f, pol) {
    local nx = navState(fn)
    local dry = (pol.dryrun == 1)
    local lv = null
    try { if (("EX" in getroottable()) && ("stratLive" in ::EX) && (fn in ::EX.stratLive)) lv = ::EX.stratLive[fn] } catch (eL) { lv = null }
    local want = -1
    if (pol.auto == 1 && lv != null && ("navalRegion" in lv)) want = lv.navalRegion
    local myId = -1
    try { myId = f.index } catch (eI) { return }
    // read the map: our fleets, the loaded one, the landing stack
    local fleets = []
    local loaded = null
    local landArmy = null
    local naA = 0
    try { naA = f.armyCount } catch (eNa) { return }
    for (local i = 0; i < naA; i++) {
        local a = null
        try { a = f.army(i) } catch (eA) { continue }
        if (a == null || !a.valid) continue
        local isN = false
        try { isN = a.isNavy } catch (eN) { continue }
        if (isN) {
            local pass = null
            try { pass = a.transportedArmy } catch (eP) { pass = null }
            if (pass != null && pass.valid) {
                if (nx.gen != "" && genName(pass) == nx.gen) loaded = a
                continue
            }
            if (genName(a) == "") continue          // no admiral: cannot carry
            fleets.append(a)
            continue
        }
        if (nx.gen != "" && genName(a) == nx.gen) landArmy = a
    }
    // the landing general is gone (killed, merged away): drop the landing
    if (nx.gen != "" && loaded == null && landArmy == null) {
        nx.lost++
        if (nx.lost >= NAV_LOST_TURNS) {
            logAib("WAR|NAV|" + fn + "|end|lost|gen=" + nx.gen)
            nx.gen = ""; nx.phase = "idle"; nx.lost = 0
        }
        return
    }
    nx.lost = 0
    // target: the strategist's pick; a landing in progress keeps its own until it falls
    local reg = (nx.gen != "" && nx.reg >= 0) ? nx.reg : want
    if (reg < 0) return
    local rg = null
    try { rg = ::stratMap.region(reg) } catch (eR) { rg = null }
    local bs = null
    try { bs = rg.settlement } catch (eS) { bs = null }
    if (bs == null || !bs.valid) return
    local bsn = "", sx = 0, sy = 0, owner = -1
    try { bsn = bs.name; sx = bs.tileX; sy = bs.tileY; owner = bs.owner.index } catch (eB) { logAib("WAR|NAV|" + fn + "|err|target-read|" + eB); return }
    if (owner == myId) {
        logAib("WAR|NAV|" + fn + "|done|" + bsn + "|phase=" + nx.phase)
        nx.reg = -1; nx.gen = ""; nx.phase = "idle"; nx.lx = -1; nx.dest = ""; nx.assaultN = 0
        return
    }
    if (reg != nx.reg) {
        local lt = navLandingTile(reg, sx, sy)
        if (lt == null) { logAib("WAR|NAV|" + fn + "|nolanding|" + bsn); return }
        nx.reg = reg; nx.lx = lt.lx; nx.ly = lt.ly; nx.gx = lt.gx; nx.gy = lt.gy; nx.since = -1
        nx.dest = ""; nx.assaultN = 0
        logAib("WAR|NAV|" + fn + "|target|" + bsn + "|sea=" + nx.lx + "," + nx.ly + "|shore=" + nx.gx + "," + nx.gy)
    }
    // ---- siege / ashore
    if (landArmy != null) {
        local besg = null
        try { besg = landArmy.besiegedSettlement } catch (eBs) { besg = null }
        if (besg != null && besg.valid) {
            nx.phase = "siege"
            siegePhase(fn, f, pol, nx, landArmy, besg, bsn, dry)
            return
        }
        local ax = -1, ay = -1
        try { ax = landArmy.tileX; ay = landArmy.tileY } catch (eAx) { return }
        local onIsland = false
        try { onIsland = (::stratMap.tile(ax, ay).regionId == reg) } catch (eOi) { onIsland = false }
        if (onIsland) {
            nx.phase = "march"
            if (dry) { logAib("WAR|DRY|" + fn + "|NAV|siege|" + bsn); return }
            local r = null
            try { r = landArmy.moveTo(sx, sy, false) } catch (eMv) { r = null }
            logAib("WAR|NAV|" + fn + "|siege|" + bsn + "|from=" + ax + "," + ay + "|ok=" + (r != null ? 1 : 0))
            return
        }
        // ---- not aboard yet: board when near a free fleet, else walk to it
        if (fleets.len() == 0) { logAib("WAR|NAV|" + fn + "|nofleet|" + bsn); return }
        local fl = null, flD = 999
        foreach (fc in fleets) {
            local fx = 0, fy = 0
            try { fx = fc.tileX; fy = fc.tileY } catch (eF) { continue }
            local d = cheb(fx, fy, ax, ay)
            if (d < flD) { flD = d; fl = fc }
        }
        if (fl == null) return
        if (flD <= NAV_EMBARK_R) {
            nx.phase = "board"
            if (dry) { logAib("WAR|DRY|" + fn + "|NAV|board|" + nx.gen); return }
            local ok = false
            try { landArmy.transportingNavy = fl; ok = (landArmy.transportingNavy != null) } catch (eEm) { ok = false }
            logAib("WAR|NAV|" + fn + "|board|" + nx.gen + "|fleet=" + genName(fl) + "|ok=" + (ok ? 1 : 0))
            if (ok) {
                local r2 = null
                try { r2 = fl.moveTo(nx.lx, nx.ly, false) } catch (eSl) { r2 = null }
                logAib("WAR|NAV|" + fn + "|sail|" + bsn + "|to=" + nx.lx + "," + nx.ly + "|ok=" + (r2 != null ? 1 : 0))
            }
            return
        }
        local fx2 = 0, fy2 = 0
        try { fx2 = fl.tileX; fy2 = fl.tileY } catch (eF2) { return }
        local sh = navShoreTile(fx2, fy2)
        if (sh == null) { logAib("WAR|NAV|" + fn + "|noshore|fleet=" + fx2 + "," + fy2); return }
        nx.phase = "muster"
        if (dry) { logAib("WAR|DRY|" + fn + "|NAV|muster|to=" + sh.x + "," + sh.y); return }
        local r3 = null
        try { r3 = landArmy.moveTo(sh.x, sh.y, false) } catch (eM3) { r3 = null }
        logAib("WAR|NAV|" + fn + "|muster|" + nx.gen + "|to=" + sh.x + "," + sh.y + "|d=" + flD + "|ok=" + (r3 != null ? 1 : 0))
        return
    }
    // ---- aboard: sail, and land next to the target
    if (loaded != null) {
        local lx = 0, ly = 0
        try { lx = loaded.tileX; ly = loaded.tileY } catch (eLx) { return }
        if (cheb(lx, ly, nx.lx, nx.ly) <= 1 || cheb(lx, ly, nx.gx, nx.gy) <= 1) {
            nx.phase = "land"
            if (dry) { logAib("WAR|DRY|" + fn + "|NAV|land|" + bsn); return }
            local pass2 = null
            try { pass2 = loaded.transportedArmy } catch (eP2) { pass2 = null }
            local ok2 = false
            try { loaded.transportedArmy = null; ok2 = (pass2 != null && pass2.valid && pass2.transportingNavy == null) } catch (eDs) { ok2 = false }
            logAib("WAR|NAV|" + fn + "|land|" + bsn + "|at=" + lx + "," + ly + "|ok=" + (ok2 ? 1 : 0))
            if (ok2) {
                local r4 = null
                try { r4 = pass2.moveTo(sx, sy, false) } catch (eM4) { r4 = null }
                logAib("WAR|NAV|" + fn + "|siege|" + bsn + "|ok=" + (r4 != null ? 1 : 0))
            }
            return
        }
        nx.phase = "sail"
        if (dry) { logAib("WAR|DRY|" + fn + "|NAV|sail|" + bsn); return }
        local r5 = null
        try { r5 = loaded.moveTo(nx.lx, nx.ly, false) } catch (eM5) { r5 = null }
        logAib("WAR|NAV|" + fn + "|sail|" + bsn + "|at=" + lx + "," + ly + "|to=" + nx.lx + "," + nx.ly + "|ok=" + (r5 != null ? 1 : 0))
        return
    }
    // ---- no landing yet: pick the force
    if (fleets.len() == 0) { logAib("WAR|NAV|" + fn + "|nofleet|" + bsn); return }
    local gar = 0
    try { local g = bs.army; if (g != null && g.valid) gar = g.strength } catch (eG) {}
    if (gar <= 0) { try { gar = bs.population / 50 + 300 } catch (eGp) { gar = 500 } }
    local need = gar * 3 / 2
    if (need < NAV_MIN_STR) need = NAV_MIN_STR
    local ts = topStacks(f)
    local pick = null, pickD = 9999, pickS = 0
    for (local j = 0; j < naA; j++) {
        if (j == ts.fi || j == ts.si) continue
        local c = null
        try { c = f.army(j) } catch (eC) { continue }
        if (c == null || !c.valid) continue
        local cN = true
        try { cN = c.isNavy } catch (eCn) { cN = true }
        if (cN) continue
        local inS = true
        try { inS = c.inSettlement() } catch (eCi) { inS = true }
        if (inS) continue
        local cb = null
        try { cb = c.besiegedSettlement } catch (eCb) { cb = null }
        if (cb != null) continue
        local cs = 0, cu = 0
        try { cs = c.strength; cu = c.unitCount } catch (eCs) { continue }
        if (cs < need || cu < 4 || genName(c) == "") continue
        local cx = 0, cy = 0
        try { cx = c.tileX; cy = c.tileY } catch (eCx) { continue }
        local cd = 9999
        foreach (fc2 in fleets) {
            local qx = 0, qy = 0
            try { qx = fc2.tileX; qy = fc2.tileY } catch (eQ) { continue }
            local dd = cheb(qx, qy, cx, cy)
            if (dd < cd) cd = dd
        }
        if (cd < pickD) { pickD = cd; pick = c; pickS = cs }
    }
    if (pick == null) { logAib("WAR|NAV|" + fn + "|noforce|" + bsn + "|need=" + need + "|gar=" + gar); return }
    nx.gen = genName(pick)
    nx.phase = "assemble"
    logAib("WAR|NAV|" + fn + "|assemble|" + bsn + "|gen=" + nx.gen + "|str=" + pickS + "|need=" + need + "|fleetd=" + pickD)
}

// v2.34: is a tile inside one of the plan's circles (zones or guards)? A siege the fist laid
// for an older plan must not outlive it (2026-12-17: the fist sat 9 turns outside Constantinople,
// garrison too strong to storm, while the plan had moved on to Albania's last town, Ohrid).
function inPlanCircles(pol, tx, ty) {
    foreach (src in [pol.zone, pol.guard]) {
        if (src == "") continue
        foreach (ze in src.split("+")) {
            local zp = ze.split(":")
            local zr = 10
            if (zp.len() > 1) { try { zr = zp[1].tointeger() } catch (eZr) { zr = 10 } }
            local at = null
            try { at = anchorTile(zp[0]) } catch (eAt) { at = null }
            if (at == null) continue
            local dx = tx - at.x, dy = ty - at.y
            if (dx * dx + dy * dy <= zr * zr) return true
        }
    }
    return false
}

function execFront(fn, f, pol) {
    local stx = execState(fn)
    local dry = (pol.dryrun == 1)
    townDelta(fn, f, stx)
    local ts = topStacks(f)
    local fist = ts.first
    local refx = 0, refy = 0
    local haveRef = false
    if (fist != null) { try { refx = fist.tileX; refy = fist.tileY; haveRef = true } catch (e) {} }
    // v2.23 ECON-FIRST OPENING (Paul: "maybe make economic focus the
    // priority in first 2-3 turns so you can actually support your armies
    // later"): campaign turns below pol.econ stand the offensive lane down -
    // no marches, no sieges, no hunts; the econ steering (policy/spend) and
    // the native AI's construction build the base. The threat dodge stays
    // armed so a threatened stack still shelters.
    local ctnE = -1
    try { ctnE = ::game.campaign().turnNumber } catch (e) { ctnE = -1 }
    if (pol.econ > 0 && ctnE >= 0 && ctnE < pol.econ) {
        if (fist != null) {
            threatDodge(fn, f, pol, stx, fist, fn, dry)
            logAib("WAR|" + fn + "|econfirst|hold|t=" + ctnE + "/" + pol.econ)
        }
        return
    }
    // v2.27 B FIST RECOVERY FLOOR (campaign-20 postmortem: the fist bled
    // 65k->3k in hunt battles, then lost Konya with fist=3088 - no floor
    // existed): under FIST_RECOVER_MIN the fist stands down ALL offense -
    // no hunts, no sieges, no lone relief. It shelters (dodge stays armed),
    // pulls donors (tryMuster) and files a merc request (M7). Lane 2 stays
    // the fire brigade, garrison/reinforce/drive keep running.
    local fsR = 0
    if (fist != null) { try { fsR = fist.strength } catch (eR0) { fsR = 0 } }
    if (fist != null && fsR > 0 && fsR < FIST_RECOVER_MIN) {
        threatDodge(fn, f, pol, stx, fist, fn, dry)
        tryMuster(fn, f, fist, dry, 2, ((pol.zone != "" || pol.guard != "") ? ts.si : -1))
        if (!dry) mercReq(fn, f, stx, fist, fn, "recover", FIST_RECOVER_MIN - fsR)
        logAib("WAR|" + fn + "|recover|hold|str=" + fsR + "/" + FIST_RECOVER_MIN)
        return
    }
    // v2.25 siege-breaker: relief jumps the cluster pick and the hunt.
    // v2.26 role split: L2 is the fire brigade - the fist only breaks BIG
    // sieges, unless lane 2 is dead (then it takes everything winnable).
    // v2.27 A: combined-arms relief first - when the fist alone cannot win
    // but fist+L2 can (and L2 is adjacent), merge the lanes and attack.
    if (combinedRelief(fn, f, pol, stx, ts, dry)) return
    local bigF = FIST_RELIEF_MIN
    try { if (ts.second == null || !ts.second.valid) bigF = 0 } catch (eB) { bigF = 0 }
    if (siegeBreak(fn, f, pol, stx, fist, fn, dry, bigF, -1, -1)) return
    local bs = null
    local bsn = ""
    if (pol.zone != "" || pol.guard != "") {
        // v2.21 CLUSTER MODE (Paul's doctrine): guard circles first, then
        // staged offensive zones; least-defended target inside the circle.
        // A siege we already laid is FINISHED before any re-pick - the
        // picker must never abandon a live siege to chase a new circle.
        local naS = 0
        try { naS = f.armyCount } catch (e) { naS = 0 }
        local siegerS = null
        for (local i = 0; i < naS; i++) {
            local sa = null
            try { sa = f.army(i) } catch (e) { continue }
            if (navReserved(f, sa)) continue      // v2.32: the landing force is the naval lane's own
            if (sa == null || !sa.valid) continue
            local bset = null
            try { bset = sa.besiegedSettlement } catch (e) { bset = null }
            if (bset == null || !bset.valid) continue
            local bn = ""
            try { bn = bset.name } catch (e) { continue }
            if (stx.dest == bn) { bs = bset; bsn = bn; siegerS = sa; break }
        }
        // v2.22 quick-siege test: a siege is FINISHED (kept) when the gear is
        // ready or it has already been laid >= 3 turns; a SLOW one yields to
        // the field-army hunt (Paul: "unless you can finish the siege quickly
        // first target field armies in the cluster")
        // v2.34 OFF-PLAN SIEGE: the plan no longer covers this town -> lift it, unless the
        // assault is ready now with a clear edge (then finishing it costs one turn)
        if (bs != null && siegerS != null) {
            local bx = -1, by = -1
            try { bx = bs.tileX; by = bs.tileY } catch (eBx) { bx = -1 }
            if (bx >= 0 && !inPlanCircles(pol, bx, by)) {
                local canNow = false
                try { canNow = siegerS.canAssault(bs) } catch (eCa) { canNow = false }
                local fsO = 0, gsO = 0
                try { fsO = siegerS.strength } catch (eFs) { fsO = 0 }
                try { local gO = bs.army; if (gO != null && gO.valid) gsO = gO.strength } catch (eGs) { gsO = 0 }
                if (!(canNow && fsO >= gsO * 3 / 2)) {
                    if (dry) logAib("WAR|DRY|" + fn + "|siege|drop|" + bsn + "|why=off-plan")
                    else {
                        local lifted = false
                        try { lifted = siegerS.liftSiege() } catch (eLs) { lifted = false }
                        logAib("WAR|" + fn + "|siege|drop|" + bsn + "|why=off-plan|fist=" + fsO + "|gar=" + gsO + "|lifted=" + (lifted ? 1 : 0))
                    }
                    stx.dest = ""
                    bs = null
                    bsn = ""
                    siegerS = null
                }
            }
        }
        if (bs != null && siegerS != null) {
            local quick = false
            try { quick = siegerS.canAssault(bs) } catch (e) { quick = false }
            if (!quick) {
                local sturns = 0
                try { local t = siegerS.siegeTurns; if (t != null) sturns = t } catch (e) { sturns = 0 }
                if (sturns >= 3) quick = true
            }
            if (!quick && stx.zone != "") {
                local at = null
                try { at = anchorTile(stx.zone) } catch (e) { at = null }
                if (at != null) {
                    local rad = circleRad(pol, stx.zone, stx.guard)
                    // v2.22.1: a stronger roamer within one move makes this
                    // slow siege a sitting duck - lift it and shelter first
                    if (threatDodge(fn, f, pol, stx, fist, fn, dry)) { stx.dest = ""; return }
                    if (fieldHunt(fn, f, pol, stx, fist, refx, refy, haveRef, at.x, at.y, rad, dry, "")) {
                        // walking away lifts the slow siege: reset dest so a
                        // future pass re-picks cleanly instead of thinking
                        // the old siege still stands
                        stx.dest = ""
                        return
                    }
                }
            }
        }
        if (bs == null) {
            // v2.36: a target the fist could not get closer to is skipped for a few turns
            if (!("skipName" in stx)) { stx.skipName <- ""; stx.skipLeft <- 0; stx.stallRounds <- 0 }
            if (stx.skipLeft > 0) stx.skipLeft = stx.skipLeft - 1
            local zt = zoneTarget(fn, f, pol, (stx.skipLeft > 0 ? stx.skipName : ""), refx, refy, haveRef)
            if (zt == null && stx.skipLeft > 0) zt = zoneTarget(fn, f, pol, "", refx, refy, haveRef)
            if (zt == null) {
                if (stx.phase != "idle") { logAib("WAR|" + fn + "|circles|all-clear"); stx.phase = "idle"; stx.dest = "" }
                return
            }
            if (stx.zone != zt.zname || stx.guard != zt.guard) {
                stx.zone = zt.zname
                stx.guard = zt.guard
                logAib("WAR|" + fn + "|circle|active|"
                         + (zt.guard == 1 ? "guard" : "zone") + "|" + zt.zname + "|targs=" + zt.n)
            }
            bs = zt.s
            try { bsn = zt.name } catch (e) { bsn = "" }
            // v2.22: a beatable enemy field army inside the active circle
            // jumps the settlement queue
            local at2 = null
            try { at2 = anchorTile(stx.zone) } catch (e) { at2 = null }
            if (at2 != null) {
                local rad2 = circleRad(pol, stx.zone, stx.guard)
                // v2.22.1: hunt only after the dodge says the road is safe
                if (threatDodge(fn, f, pol, stx, fist, fn, dry)) return
                if (fieldHunt(fn, f, pol, stx, fist, refx, refy, haveRef, at2.x, at2.y, rad2, dry, "")) return
            }
        }
    } else {
        // legacy kill mode: first LIVE staged target (M1/M10-R3: no flapping)
        local kills = stageKills(fn, pol.kill.split("+"))
        if (kills.len() == 0) {
            if (stx.phase != "idle") { logAib("WAR|" + fn + "|idle|no live targets"); stx.phase = "idle"; stx.dest = "" }
            return
        }
        local target = kills[0].split(":")[0]
        local tf = fac(target)
        if (tf == null || !tf.valid) return
        // nearest settlement of the target - v2.20: no fog test (Paul's
        // "assume you can always see" ruling for neighbouring factions)
        local bd = -1
        local n = 0
        try { n = tf.settlementCount } catch (e) { return }
        for (local i = 0; i < n; i++) {
            local s = null
            try { s = tf.settlement(i) } catch (e) { continue }
            if (s == null || !s.valid) continue
            local sx = 0, sy = 0
            try { sx = s.tileX; sy = s.tileY } catch (e) { continue }
            local d2 = 0
            if (haveRef) { local dx = sx - refx, dy = sy - refy; d2 = dx * dx + dy * dy }
            else if (bd >= 0) { d2 = 1000000 }   // no fist yet: first wins
            if (bd < 0 || d2 < bd) { bd = d2; bs = s; try { bsn = s.name } catch (e) {} }
        }
        if (bs == null) {
            logAib("WAR|" + fn + "|novisible|" + target)
            return
        }
    }
    // already taken? (M13: owner check before anything)
    local onm = ""
    try { onm = bs.owner.name } catch (e) {}
    if (onm == fn) { logAib("WAR|" + fn + "|taken|" + bsn); stx.dest = ""; stx.stall = 0; return }
    // our siege already laid on it? -> siege phase
    local na = 0
    try { na = f.armyCount } catch (e) {}
    for (local i = 0; i < na; i++) {
        local a = null
        try { a = f.army(i) } catch (e) { continue }
        if (navReserved(f, a)) continue      // v2.32: the landing force is the naval lane's own
        if (a == null || !a.valid) continue
        local bset = null
        try { bset = a.besiegedSettlement } catch (e) { bset = null }
        if (bset != null && bset.valid) {
            local bn = ""
            try { bn = bset.name } catch (e) {}
            if (bn == bsn) {
                // v2.36 (2026-12-17 test: lane 2 sat at Zvecan for 7 turns while the 37k fist
                // idled on the coast): a far fist marches to the siege so the assault can happen
                if (fist != null && fist.valid && a != fist && !dry) {
                    local jx = 0, jy = 0, ax = 0, ay = 0
                    try { jx = fist.tileX; jy = fist.tileY; ax = a.tileX; ay = a.tileY } catch (eJ) { jx = ax; jy = ay }
                    local jdx = ax - jx, jdy = ay - jy
                    // v2.37: only a siege in the fist's own theatre - a 180-tile join (Greece -> Sinop)
                    // dragged the fist across the map in the 2026-12-17 run
                    local jd2 = jdx * jdx + jdy * jdy
                    if (jd2 > 9 && jd2 <= FIST_GUARD_REACH * FIST_GUARD_REACH) {
                        local jr = null
                        try { jr = fist.moveTo(ax, ay, false) } catch (eJm) { jr = null }
                        logAib("WAR|" + fn + "|join|" + bsn + "|from=" + jx + "," + jy + "|to=" + ax + "," + ay
                               + "|dist=" + distEst(jdx, jdy) + "|ok=" + (jr != null ? 1 : 0))
                    }
                }
                siegePhase(fn, f, pol, stx, a, bs, bsn, dry); return
            }
        }
    }
    if (fist == null) { logAib("WAR|" + fn + "|nofist|need >=3u field stack"); return }
    // M8 standing rule: fist below 12 units -> merge one adjacent donor
    // (v2.21: never the lane-2 stack - it is a working lane, not a donor)
    local fu = 0
    try { fu = fist.unitCount } catch (e) {}
    if (fu < 12) tryMuster(fn, f, fist, dry, 1, ((pol.zone != "" || pol.guard != "") ? ts.si : -1))
    local fx = 0, fy = 0, fs = 0
    try { fx = fist.tileX; fy = fist.tileY; fs = fist.strength } catch (e) { return }
    local sx = 0, sy = 0
    try { sx = bs.tileX; sy = bs.tileY } catch (e) { return }
    local ddx = sx - fx, ddy = sy - fy
    local d2 = ddx * ddx + ddy * ddy
    // v2.22.1: a stronger enemy within one move - shelter instead of
    // marching or laying a siege that would be relieved off
    if (threatDodge(fn, f, pol, stx, fist, fn, dry)) return
    // adjacent: lay siege (M9: assault comes from the siege phase next turn)
    if (d2 <= 2) {
        if (dry) { logAib("WAR|DRY|" + fn + "|besiege|" + bsn + "|fist=" + fs); return }
        local ok = false
        try { ok = fist.besiegeSettlement(bs, false) } catch (e) {}
        logAib("WAR|" + fn + "|siege|lay|" + bsn + "|fist=" + fs + "|ok=" + (ok ? 1 : 0))
        stx.dest = bsn
        return
    }
    // march (M10): new march gets an ETA; ongoing march gets progress/stall
    if (stx.dest != bsn) {
        stx.dest = bsn
        stx.lastd2 = d2
        stx.stall = 0
        stx.phase = "march"
        local dist = distEst(ddx, ddy)
        local emin = (dist + 5) / 6
        local emax = (dist + 2) / 3
        logAib("WAR|march|" + fn + "|dest=" + bsn + "|dist=" + dist + "|eta=" + emin + ".." + emax + "t")
    } else {
        if (d2 >= stx.lastd2) stx.stall = stx.stall + 1
        else stx.stall = 0
        stx.lastd2 = d2
        logAib("WAR|march|" + fn + "|to=" + bsn + "|dist_left=" + distEst(ddx, ddy) + "|stall=" + stx.stall)
    }
    if (dry) { logAib("WAR|DRY|" + fn + "|move|" + fx + "," + fy + "->" + sx + "," + sy); return }
    // M9-R3: a fist standing in an own settlement stalls on moveTo - exit via
    // relocate to one step toward the target first
    local inTown = false
    local nSet = 0
    try { nSet = f.settlementCount } catch (e) {}
    for (local i = 0; i < nSet; i++) {
        local s = null
        try { s = f.settlement(i) } catch (e) { continue }
        if (s == null || !s.valid) continue
        try { if (s.tileX == fx && s.tileY == fy) { inTown = true; break } } catch (e) {}
    }
    if (!("stallRounds" in stx)) { stx.skipName <- ""; stx.skipLeft <- 0; stx.stallRounds <- 0 }
    if (!("roundD2" in stx)) stx.roundD2 <- d2
    // the relocate step itself gains a tile: only real progress (several tiles) clears the count
    if (stx.stallRounds > 0 && d2 < stx.roundD2 - 64) stx.stallRounds = 0
    if (stx.stall >= 3 && !inTown) {
        stx.stallRounds = stx.stallRounds + 1
        stx.roundD2 = d2
        if (stx.stallRounds >= 2) {
            // v2.36 (2026-12-17 test: 9 turns "march to Constantinople, dist_left=55"): the fist
            // cannot get there - leave the target for 6 turns and take the next one in the circles
            logAib("WAR|" + fn + "|unreachable|" + bsn + "|stall=" + stx.stall + "|skip=6")
            stx.skipName = bsn; stx.skipLeft = 6
            stx.stallRounds = 0; stx.stall = 0; stx.dest = ""
            return
        }
    }
    if (inTown || stx.stall >= 3) {
        local rx = fx + (ddx != 0 ? (ddx > 0 ? 1 : -1) : 0)
        local ry = fy + (ddy != 0 ? (ddy > 0 ? 1 : -1) : 0)
        local ld = null
        try { ld = fist.leader } catch (e) {}
        if (ld != null && ld.valid) {
            local ok = false
            try { ok = ld.relocate(rx, ry) } catch (e) {}
            logAib("WAR|" + fn + "|relocate|" + fx + "," + fy + "->" + rx + "," + ry + "|ok=" + (ok ? 1 : 0) + (inTown ? "|townexit" : "|stall" + stx.stall))
            if (ok) stx.stall = 0
        } else {
            // v2.20 (2026-12-16, campaign 15): captain-led fist cannot relocate
            // (Character.relocate needs a character) - fall back to a plain
            // moveTo step toward the target instead of idling; if the engine
            // refuses that too, the stall ladder keeps counting and muster may
            // still merge a leadered donor over the fist next round.
            local mr = null
            try { mr = fist.moveTo(sx, sy, false) } catch (e) {}
            logAib("WAR|" + fn + "|leaderless|move|" + fx + "," + fy + "->" + sx + "," + sy
                     + "|ok=" + (mr != null ? 1 : 0) + (inTown ? "|town" : "|stall" + stx.stall))
            if (mr != null) stx.stall = 0
        }
        return
    }
    local r = null
    try { r = fist.moveTo(sx, sy, false) } catch (e) {}
    if (r == null) logAib("WAR|" + fn + "|move refused|" + bsn)
}

// v2.21 LANE 2 (Paul: "for Bosnia pick least defended provinces or try to
// attack 2 at once to have some chances"): the second stack works the
// SECOND-least-defended target of the active circle while the fist takes the
// first. Same shape as the fist's lane (march -> lay -> its own siege clock
// via siegePhase) but its own state lane and L2-tagged audit lines; it never
// touches the fist, and the muster never eats it (skipIdx).
function execLane2(fn, f, pol) {
    if (pol.exec != 1 || pol.dryrun == 1) return
    if (pol.zone == "" && pol.guard == "") return
    local ts = topStacks(f)
    local a = ts.second
    if (a == null || !a.valid) return
    local stx2 = execState2(fn)
    // v2.23 econ-first opening: stand the lane-2 offensive down too
    local ctn2 = -1
    try { ctn2 = ::game.campaign().turnNumber } catch (e) { ctn2 = -1 }
    if (pol.econ > 0 && ctn2 >= 0 && ctn2 < pol.econ) {
        threatDodge(fn, f, pol, stx2, a, "L2|" + fn, false)
        logAib("WAR|L2|" + fn + "|econfirst|hold|t=" + ctn2 + "/" + pol.econ)
        return
    }
    // v2.25 siege-breaker: lane-2 relief too.
    // v2.26: L2 IS the fire brigade (bigMin 0), but never pile onto a
    // besieger the fist already claimed this turn.
    local fsx = -1, fsy = -1
    try {
        local fstx = execState(fn)
        if ("rlx" in fstx && fstx.rlt == ctn2) { fsx = fstx.rlx; fsy = fstx.rly }
    } catch (eRl) {}
    if (siegeBreak(fn, f, pol, stx2, a, "L2|" + fn, false, 0, fsx, fsy)) return
    // never double the fist's target
    local skip = ""
    try { skip = execState(fn).dest } catch (e) {}
    // finish a siege lane 2 already laid - v2.22: only when it is QUICK
    // (gear ready or >= 3 turns laid); a slow one yields to the field hunt
    local na = 0
    try { na = f.armyCount } catch (e) { na = 0 }
    for (local i = 0; i < na; i++) {
        local sa = null
        try { sa = f.army(i) } catch (e) { continue }
        if (navReserved(f, sa)) continue      // v2.32: the landing force is the naval lane's own
        if (sa == null || !sa.valid) continue
        local bset = null
        try { bset = sa.besiegedSettlement } catch (e) { bset = null }
        if (bset == null || !bset.valid) continue
        local bn = ""
        try { bn = bset.name } catch (e) { continue }
        if (stx2.dest == bn) {
            local quick2 = false
            try { quick2 = sa.canAssault(bset) } catch (e) { quick2 = false }
            if (!quick2) {
                local st2 = 0
                try { local t = sa.siegeTurns; if (t != null) st2 = t } catch (e) { st2 = 0 }
                if (st2 >= 3) quick2 = true
            }
            if (!quick2 && stx2.zone != "") {
                local at3 = null
                try { at3 = anchorTile(stx2.zone) } catch (e) { at3 = null }
                if (at3 != null) {
                    local rad3 = circleRad(pol, stx2.zone, stx2.guard)
                    local f3x = 0, f3y = 0
                    try { f3x = a.tileX; f3y = a.tileY } catch (e) { f3x = 0; f3y = 0 }
                    // v2.22.1: a stronger roamer in reach - lift and shelter
                    if (threatDodge(fn, f, pol, stx2, a, "L2|" + fn, false)) { stx2.dest = ""; return }
                    if (fieldHunt(fn, f, pol, stx2, a, f3x, f3y, true, at3.x, at3.y, rad3, false, "L2")) {
                        stx2.dest = ""
                        return
                    }
                }
            }
            siegePhase(fn, f, pol, stx2, sa, bset, bn, false)
            return
        }
    }
    local zt = zoneTarget(fn, f, pol, skip, 0, 0, false)
    if (zt == null) return
    stx2.zone = zt.zname
    stx2.guard = zt.guard
    local bs = zt.s
    local bsn = zt.name
    // ours already (lane 0 took it this pass)? drop out silently
    local onm = ""
    try { onm = bs.owner.name } catch (e) {}
    if (onm == fn) return
    local fx = 0, fy = 0
    try { fx = a.tileX; fy = a.tileY } catch (e) { return }
    // v2.22 lane-2 hunt: a beatable enemy field army in this circle first
    local at2 = null
    try { at2 = anchorTile(zt.zname) } catch (e) { at2 = null }
    if (at2 != null) {
        local rad2 = circleRad(pol, zt.zname, zt.guard)
        // v2.22.1: hunt only after the dodge says the road is safe
        if (threatDodge(fn, f, pol, stx2, a, "L2|" + fn, false)) return
        if (fieldHunt(fn, f, pol, stx2, a, fx, fy, true, at2.x, at2.y, rad2, false, "L2")) return
    }
    local sx = 0, sy = 0
    try { sx = bs.tileX; sy = bs.tileY } catch (e) { return }
    local ddx = sx - fx, ddy = sy - fy
    local d2 = ddx * ddx + ddy * ddy
    // v2.22.1: a stronger enemy within one move - shelter instead of
    // marching or laying exposed
    if (threatDodge(fn, f, pol, stx2, a, "L2|" + fn, false)) return
    if (d2 <= 2) {
        local ok = false
        try { ok = a.besiegeSettlement(bs, false) } catch (e) {}
        logAib("WAR|L2|" + fn + "|siege|lay|" + bsn + "|gs=" + zt.gs + "|ok=" + (ok ? 1 : 0))
        stx2.dest = bsn
        stx2.stall = 0
        return
    }
    if (stx2.dest != bsn) {
        stx2.dest = bsn
        stx2.lastd2 = d2
        stx2.stall = 0
        local dist = distEst(ddx, ddy)
        logAib("WAR|L2|" + fn + "|march|dest=" + bsn + "|gs=" + zt.gs
                 + "|dist=" + dist + "|eta=" + ((dist + 5) / 6) + ".." + ((dist + 2) / 3) + "t")
    } else {
        if (d2 >= stx2.lastd2) stx2.stall = stx2.stall + 1
        else stx2.stall = 0
        stx2.lastd2 = d2
    }
    // town-exit / stall ladder, same as the fist's lane, tagged L2
    local inTown = false
    local nSet = 0
    try { nSet = f.settlementCount } catch (e) {}
    for (local i = 0; i < nSet; i++) {
        local s = null
        try { s = f.settlement(i) } catch (e) { continue }
        if (s == null || !s.valid) continue
        try { if (s.tileX == fx && s.tileY == fy) { inTown = true; break } } catch (e) {}
    }
    if (inTown || stx2.stall >= 3) {
        local rx = fx + (ddx != 0 ? (ddx > 0 ? 1 : -1) : 0)
        local ry = fy + (ddy != 0 ? (ddy > 0 ? 1 : -1) : 0)
        local ld = null
        try { ld = a.leader } catch (e) {}
        if (ld != null && ld.valid) {
            local ok = false
            try { ok = ld.relocate(rx, ry) } catch (e) {}
            logAib("WAR|L2|" + fn + "|relocate|" + fx + "," + fy + "->" + rx + "," + ry
                     + "|ok=" + (ok ? 1 : 0) + (inTown ? "|townexit" : "|stall" + stx2.stall))
            if (ok) stx2.stall = 0
        } else {
            local mr = null
            try { mr = a.moveTo(sx, sy, false) } catch (e) {}
            logAib("WAR|L2|" + fn + "|leaderless|move|" + fx + "," + fy + "->" + sx + "," + sy
                     + "|ok=" + (mr != null ? 1 : 0) + (inTown ? "|town" : "|stall" + stx2.stall))
            if (mr != null) stx2.stall = 0
        }
        return
    }
    local r = null
    try { r = a.moveTo(sx, sy, false) } catch (e) {}
    if (r == null) logAib("WAR|L2|" + fn + "|move refused|" + bsn)
}

// v2.8 steering hooks (Paul 2026-12-15): the LTGD hands each bridged
// faction's long-term goal director over as a borrowed WRITABLE view right
// after it reads its per-turn parameters and right before the strategy
// director and movement generators consume the attitudes
// (ai_long_term_goal_director.cpp:130). Writes here steer THIS turn.
// v2.17 (2026-12-16, campaign 10): the aiTurn hook only fires when the ENGINE
// owns the slot at turn start. Manual mode (live=0: the slot opens human,
// gets the AI|0 handover mid-slot) initialises no campaign AI that way, so
// the persona writes, autoGarrison and execFront all went silent (live
// evidence: LTGD kill lines + RESTAGE flowed, zero WAR lines). The aiTurn
// body therefore lives here as a function; it is pushed from aiTurn AND from
// manualSteerSweep on the bridge's own poll tick - NEVER from inside an
// engine callback (the first v2.17 draft pushed from calculateLtgd's
// borrowed writable view and the engine hung at the next slot start, 11:26
// campaign 10 shirvanshah freeze). steerPushTurn stamps the campaign turn so
// a faction is pushed at most once per turn however many hooks fire.
local steerPushTurn = {}
local manualNeed = {}
local sweepDbg = {}

function pushSteerTurn(aif) {
    local fn = ""
    try { fn = aif.faction.name } catch (eP0) { fn = "" }
    if (fn == "") return
    local ctn = -1
    try { ctn = ::game.campaign().turnNumber } catch (eP1) { ctn = -1 }
    if (ctn >= 0) {
        local last = (fn in steerPushTurn) ? steerPushTurn[fn] : -2
        if (last == ctn) return
        if (fn in steerPushTurn) steerPushTurn[fn] = ctn
        else steerPushTurn[fn] <- ctn
    }
    local pa = null
    try { pa = aif.productionAi; fn = aif.faction.name } catch (eF) { fn = "" }
    if (fn == "" || !inSet(aiFactions, fn)) return
    local pol = polFor(fn)
    if (pol == null || !pol.on) return
    if (pa != null && pa.valid) {
        try {
            if (pol.buildingPersona >= 0) pa.buildingPersona = pol.buildingPersona
            if (pol.troopPersona >= 0) pa.troopPersona = pol.troopPersona
            if (pol.milRegions >= 0) pa.militaryRegionCount = pol.milRegions
            if (pol.recBias != -999) {
                local ci = 0
                while (ci < 24) { if (!pa.setRecruitBias(ci, pol.recBias)) break; ci++ }
            }
            if (pol.prodType != "") {
                local rcc = 0
                try { rcc = pa.regionControllerCount } catch (eC) { rcc = 0 }
                foreach (pt in pol.prodType.split("+")) {
                    local pf = pt.split(":")
                    if (pf.len() < 2) continue
                    local hit = false
                    for (local r = 0; r < rcc; r++) {
                        local rc = null
                        try { rc = pa.regionController(r) } catch (eR) { rc = null }
                        if (rc == null || !rc.valid) continue
                        local sn = ""
                        try { sn = rc.settlement.name } catch (eS) { sn = "" }
                        if (sn != pf[0]) { try { sn = rc.settlement.displayName } catch (eS2) { sn = "" } }
                        if (sn != pf[0]) continue
                        try { rc.productionType = pf[1].tointeger() } catch (eP) {}
                        hit = true
                        break
                    }
                    if (!hit && pol.log) logAib("STEER|AITURN|" + fn + "|prodmiss|" + pf[0])
                }
            }
            try { execDrive(fn, aif) } catch (eDrv) { logAib("STEER|DRIVE|" + fn + "|err|" + eDrv) } // v2.26 siege -> recruitment drive
        } catch (eW) { logAib("STEER|AITURN|" + fn + "|err|" + eW); return }
        if (pol.log) logAib("STEER|AITURN|" + fn + "|bp=" + pol.buildingPersona
                                 + "|tp=" + pol.troopPersona
                                 + ((pol.recBias != -999) ? ("|rb=" + pol.recBias) : "")
                                 + ((pol.milRegions >= 0) ? ("|mil=" + pol.milRegions) : "")
                                 + ((pol.prodType != "") ? "|pt=ok" : ""))
    }
    // v2.15: LTGD doctrine + troop perception + free-strength/spending writes
    local gf15 = null
    try { gf15 = aif.faction } catch (eG15) { gf15 = null }
    if (gf15 != null && gf15.valid) {
        local lg15 = null
        try { lg15 = aif.ltgd } catch (eL15) { lg15 = null }
        if (lg15 != null && lg15.valid) {
            try {
                if (pol.policy >= 0) lg15.policy = pol.policy
                if (pol.troopStatus >= 0) lg15.troopStatus = pol.troopStatus
            } catch (eLW) { logAib("STEER|AITURN|" + fn + "|err|ltgd " + eLW) }
        }
        if (pol.freeStr >= 0 || pol.spend >= 0) {
            try {
                if (pol.freeStr >= 0) gf15.aiStats().freeArmyStrength = pol.freeStr
                if (pol.spend >= 0) gf15.spendingLimit = pol.spend
            } catch (eF) { logAib("STEER|AITURN|" + fn + "|err|fstats " + eF) }
        }
        if (pol.log && (pol.policy >= 0 || pol.troopStatus >= 0 || pol.freeStr >= 0 || pol.spend >= 0)) {
            logAib("STEER|AITURN|" + fn
                   + ((pol.policy >= 0) ? ("|lp=" + pol.policy) : "")
                   + ((pol.troopStatus >= 0) ? ("|ts=" + pol.troopStatus) : "")
                   + ((pol.freeStr >= 0) ? ("|fs=" + pol.freeStr) : "")
                   + ((pol.spend >= 0) ? ("|sp=" + pol.spend) : ""))
        }
    }
    if (pol.garrison == 1) {
        local gf = null
        try { gf = aif.faction } catch (eG) { gf = null }
        if (gf != null && gf.valid) autoGarrison(fn, gf)
    }
    if (pol.exec == 1) {
        local ef = null
        try { ef = aif.faction } catch (eE) { ef = null }
        if (ef != null && ef.valid) {
            try { execFront(fn, ef, pol) } catch (eX) { logAib("WAR|" + fn + "|err|" + eX) }
            try { execLane2(fn, ef, pol) } catch (eX2) { logAib("WAR|L2|" + fn + "|err|" + eX2) }
            try { execReinforce(fn, ef, pol) } catch (eX3) { logAib("WAR|" + fn + "|err|R " + eX3) }
            try { execNaval(fn, ef, pol) } catch (eX4) { logAib("WAR|NAV|" + fn + "|err|" + eX4) }
        }
    }
}

// v2.17 manual-mode carrier: FactionTurnStart flags the slot (manualNeed),
// this sweep runs on the bridge's own poll tick - outside every engine
// callback - and carries the same push aiTurn would have done.
function manualSteerSweep() {
    local c = null
    try { c = ::game.campaign() } catch (eS0) { return }
    local tn = -1
    try { tn = c.turnNumber } catch (eS1) { return }
    if (tn < 0) return
    foreach (mfn, mpol in steerPol) {
        if (!mpol.on) continue
        if (!inSet(aiFactions, mfn)) continue
        local flagged = (mfn in manualNeed) ? manualNeed[mfn] : -2
        local pushed = (mfn in steerPushTurn) ? steerPushTurn[mfn] : -2
        // v2.17 debug (2026-12-16): one line per state change, until the
        // manual-mode chain is proven live
        local dbg = mfn + "|flag=" + flagged + "|tn=" + tn + "|push=" + pushed
        if (!(mfn in sweepDbg) || sweepDbg[mfn] != dbg) {
            if (mfn in sweepDbg) sweepDbg[mfn] = dbg
            else sweepDbg[mfn] <- dbg
            logAib("SWEEP|" + dbg)
        }
        if (flagged != tn) continue
        if (pushed == tn) continue
        local mf = fac(mfn)
        if (mf == null || !mf.valid) continue
        // v2.17b (2026-12-16, 11:36 freeze): NEVER push while a HUMAN holds
        // the slot - executor move orders on a paused open slot popped a
        // modal scroll and the whole poll loop froze (campaign 10). Pushes
        // belong to AI-held slots only (aiTurn timing, or after an AI|0).
        if (facPc(mf) == 1) continue
        local aif3 = null
        try { aif3 = mf.ai } catch (eS2) { aif3 = null }
        if (aif3 == null) { logAib("STEER|AITURN|" + mfn + "|manual|no-ai-obj"); continue }
        try { pushSteerTurn(aif3) } catch (eS3) { logAib("STEER|AITURN|" + mfn + "|err|manual " + eS3) }
    }
}

safeOn("calculateLtgd", function(e) {
    rebindState()
    local ltgd = e
    local fn = ""
    try { fn = ltgd.faction.name } catch (eF) { fn = "" }
    if (fn == "") {
        if (!steerDumped) {
            steerDumped = true
            try { dumpKeys("STEERKEYS", e) } catch (eD) {}
        }
        return
    }
    // v2.9: PER-FACTION policy - only steer factions with an armed policy,
    // each with its own war plan (bosnia: kill sava; ottoman: staged
    // byzantium -> aydin(candar) -> karaman).
    local pol = polFor(fn)
    if (pol == null || !pol.on) return
    if (!inSet(aiFactions, fn)) return
    // v2.29 WAR GATE (2026-12-17 test campaign: the Ottoman AI declared a NEW war at almost every
    // turn start - karaman t1, gattilusi t2, wallachia t3 and serbia t4 (its own clients),
    // acciaiuoli + genoa t5 - and this hook itself pushed atWar=true onto gattilusi while it was
    // still neutral). While the faction already fights pol.maxwars real wars (default 2), nobody
    // new is attacked: kill-list targets we are not at war with are held back, and every other
    // non-war faction is set to no invasion / not at war. Allies and clients (stance 0) are never
    // attacked, busy or not. maxwars=-1 switches the gate off (native AI picks its wars).
    local myId = facId(fn)
    local gate = { on = (pol.maxwars >= 0 && myId >= 0), wars = 0, busy = false, st = {}, held = [] }
    if (gate.on) {
        local cmpG = null
        try { cmpG = ::game.campaign() } catch (eCg) { gate.on = false }
        local nfw = 0
        try { nfw = ::game.factionCount() } catch (eNf) { gate.on = false }
        for (local wi = 0; gate.on && wi < nfw; wi++) {
            if (wi == myId) continue
            local stw = -1
            try { stw = cmpG.diplomacyWith(myId, wi).state } catch (eSw) { continue }
            gate.st[wi] <- stw
            local wname = ""
            try { wname = ::game.faction(wi).name } catch (eWn) { wname = "" }
            if (stw >= 600 && wname != "" && wname != "slave" && facAlive(wname)) gate.wars++
        }
        gate.busy = gate.on && gate.wars >= pol.maxwars
    }
    // v2.11: stageKills filters dead targets and hands idx 0 (the must
    // slot) to the first LIVE staged target - the plan follows the war.
    local kills = (pol.kill == "") ? [] : stageKills(fn, pol.kill.split("+"))
    local idx = 0
    foreach (ke in kills) {
        local kp = ke.split(":")
        local kn = kp[0]
        local pr = pol.invadePriority
        if (kp.len() > 1) { try { pr = kp[1].tointeger() } catch (eN) {} }
        else if (idx > 0) pr = pol.invadePriority - 100 * idx
        local id = facId(kn)
        if (id < 0) { logAib("STEER|LTGD|" + fn + "|err|no faction " + kn); idx++; continue }
        local kst = (id in gate.st) ? gate.st[id] : 600
        if (gate.on && kst < 600 && (gate.busy || kst <= 0)) {
            gate.held.append(kn)            // not at war yet: no new war while busy / never on allies
            continue                        // the must slot moves on to a target we do fight
        }
        local a = null
        try { a = ltgd.attitudeTowards(id) } catch (eA) {}
        if (a == null || !a.valid) { logAib("STEER|LTGD|" + fn + "|err|no attitude row " + kn); idx++; continue }
        try {
            a.invadePriority = pr
            a.invasionType = 1          // immediate
            a.mustInvade = (idx == 0)   // the single attack slot goes to target #1
            a.atWar = true              // biases this pass; LTGD rewrites it next assessment
            a.wantsPeace = false
            if (pol.defendType >= 0) { a.defendType = pol.defendType; a.defendPriority = 400 }
        } catch (eW) { logAib("STEER|LTGD|" + fn + "|err|write " + kn + "|" + eW); idx++; continue }
        if (pol.log) {
            local rb = "?"
            try { rb = a.invadePriority } catch (eR) {}
            // v2.12: real stance to the target (0 allied, 100 suspicious, 200
            // neutral, 400 hostile, 600 at war) - must=1 with st<600 means the
            // war itself has not started yet; steering cannot declare it.
            local stv = -1
            try { stv = ::game.campaign().diplomacyWith(facId(fn), id).state } catch (eS) {}
            logAib("STEER|LTGD|" + fn + "|kill=" + kn + "|inv=" + rb + "|type=1|must=" + (idx == 0 ? 1 : 0) + "|def=" + pol.defendType + "|st=" + stv)
        }
        idx++
    }
    local igns = (pol.ignore == "") ? [] : pol.ignore.split("+")
    foreach (gn in igns) {
        local id = facId(gn)
        if (id < 0) continue
        local a = null
        try { a = ltgd.attitudeTowards(id) } catch (eA) { continue }
        if (a == null || !a.valid) continue
        try { a.invasionType = 5; a.invadePriority = 0; a.mustInvade = false } catch (eW) { continue }
        if (pol.log) logAib("STEER|LTGD|" + fn + "|ignore=" + gn + "|type=5|inv=0")
    }
    if (gate.on) {
        local peaceN = 0
        foreach (gid, gst in gate.st) {
            if (gst >= 600) continue                  // an existing war: LTGD keeps its own say
            if (!gate.busy && gst > 0) continue      // not busy: the native AI may still pick a war
            local ga = null
            try { ga = ltgd.attitudeTowards(gid) } catch (eGa) { continue }
            if (ga == null || !ga.valid) continue
            try {
                ga.atWar = false
                ga.invasionType = 5
                ga.invadePriority = 0
                ga.mustInvade = false
                peaceN++
            } catch (eGw) {}
        }
        if (pol.log) {
            local hs = ""
            foreach (hn in gate.held) hs += (hs == "" ? "" : "+") + hn
            logAib("STEER|LTGD|" + fn + "|wargate|wars=" + gate.wars + "|max=" + pol.maxwars
                   + "|busy=" + (gate.busy ? 1 : 0) + "|nowar=" + peaceN + (hs != "" ? "|held=" + hs : ""))
        }
    }
    // v2.31 NAVAL STEERING. The strategist names the island foes no land route reaches (Rhodes, the
    // Aegean lords) in pol.naval. This hook fires just before the LTGD picks its sea target
    // (pr_choose_naval_invasion_target), so: the director is told to plan a landing, and every
    // OTHER faction we are at war with gets mayForceInvade=false for this pass. In this engine that
    // flag only (a) drops the faction from the naval candidates and (b) blocks prepared (not yet
    // declared) land wars - an existing land war against it carries on. Factions set to "do not
    // invade" are left alone, since the flag would also cancel our fleets' attacks on them.
    // pr_clear_attitudes resets the flag every turn. Rebel-held islands stay eligible.
    local nav = ("naval" in pol) ? pol.naval : ""
    if (nav != "" && myId >= 0) {
        local navSet = {}
        foreach (nvn in nav.split("+")) navSet[nvn] <- true
        local prevT = -1
        local prevS = -1
        try { prevT = ltgd.navalTargetRegionId } catch (eNt) {}
        try { prevS = ltgd.navalStagingRegionId } catch (eNs) {}
        try { ltgd.planningNavalInvasion = true } catch (eNc) {}
        local offN = 0
        local stN = gate.st
        if (!gate.on) {
            stN = {}
            local nfn = 0
            try { nfn = ::game.factionCount() } catch (eNn) {}
            for (local ni = 0; ni < nfn; ni++) {
                if (ni == myId) continue
                try { stN[ni] <- ::game.campaign().diplomacyWith(myId, ni).state } catch (eNd) {}
            }
        }
        foreach (nid, nst in stN) {
            if (nst < 600) continue
            local nnm = ""
            try { nnm = ::game.faction(nid).name } catch (eNm) { continue }
            if (nnm == "" || nnm == "slave" || (nnm in navSet)) continue
            local na = null
            try { na = ltgd.attitudeTowards(nid) } catch (eNa) { continue }
            if (na == null || !na.valid) continue
            local nType = 5
            try { nType = na.invasionType } catch (eNy) {}
            if (nType == 5) continue
            try { na.mayForceInvade = false; offN++ } catch (eNw) {}
        }
        if (pol.log) {
            local tName = "-"
            local sName = "-"
            try { if (prevT >= 0) tName = ::stratMap.region(prevT).settlementName } catch (eTn) {}
            try { if (prevS >= 0) sName = ::stratMap.region(prevS).settlementName } catch (eSn) {}
            logAib("STEER|LTGD|" + fn + "|naval|want=" + nav + "|off=" + offN + "|last=" + tName + "|from=" + sName)
        }
    }
})

// aiTurn: a bridged faction's campaign AI has been initialised - push the
// production personas (7 fortified keeps garrisons strong) before it plans.
// v2.17: one-line relay - the body is pushSteerTurn above
safeOn("aiTurn", function(e) { rebindState(); pushSteerTurn(e) })

// retired v2.14-v2.16 aiTurn body, kept verbatim as reference; call pushSteerTurn
local function retiredAiTurnBody(aif) {
    local fn = ""
    local pa = null
    try { pa = aif.productionAi; fn = aif.faction.name } catch (eF) { fn = "" }
    if (fn == "" || !inSet(aiFactions, fn)) return
    local pol = polFor(fn)
    if (pol == null || !pol.on) return
    if (pa != null && pa.valid) {
        try {
            if (pol.buildingPersona >= 0) pa.buildingPersona = pol.buildingPersona
            if (pol.troopPersona >= 0) pa.troopPersona = pol.troopPersona
            if (pol.milRegions >= 0) pa.militaryRegionCount = pol.milRegions
            if (pol.recBias != -999) {
                // write the bias to every unit category; the setter returns
                // false past the last category index, so loop until refusal
                local ci = 0
                while (ci < 24) { if (!pa.setRecruitBias(ci, pol.recBias)) break; ci++ }
            }
            if (pol.prodType != "") {
                local rcc = 0
                try { rcc = pa.regionControllerCount } catch (eC) { rcc = 0 }
                foreach (pt in pol.prodType.split("+")) {
                    local pf = pt.split(":")
                    if (pf.len() < 2) continue
                    local hit = false
                    for (local r = 0; r < rcc; r++) {
                        local rc = null
                        try { rc = pa.regionController(r) } catch (eR) { rc = null }
                        if (rc == null || !rc.valid) continue
                        local sn = ""
                        try { sn = rc.settlement.name } catch (eS) { sn = "" }
                        if (sn != pf[0]) { try { sn = rc.settlement.displayName } catch (eS2) { sn = "" } }
                        if (sn != pf[0]) continue
                        try { rc.productionType = pf[1].tointeger() } catch (eP) {}
                        hit = true
                        break
                    }
                    if (!hit && pol.log) logAib("STEER|AITURN|" + fn + "|prodmiss|" + pf[0])
                }
            }
        } catch (eW) { logAib("STEER|AITURN|" + fn + "|err|" + eW); return }
        if (pol.log) logAib("STEER|AITURN|" + fn + "|bp=" + pol.buildingPersona
                                 + "|tp=" + pol.troopPersona
                                 + ((pol.recBias != -999) ? ("|rb=" + pol.recBias) : "")
                                 + ((pol.milRegions >= 0) ? ("|mil=" + pol.milRegions) : "")
                                 + ((pol.prodType != "") ? "|pt=ok" : ""))
    }
    // v2.15: LTGD doctrine + troop perception + free-strength/spending writes
    local gf15 = null
    try { gf15 = aif.faction } catch (eG15) { gf15 = null }
    if (gf15 != null && gf15.valid) {
        local lg15 = null
        try { lg15 = aif.ltgd } catch (eL15) { lg15 = null }
        if (lg15 != null && lg15.valid) {
            try {
                if (pol.policy >= 0) lg15.policy = pol.policy
                if (pol.troopStatus >= 0) lg15.troopStatus = pol.troopStatus
            } catch (eLW) { logAib("STEER|AITURN|" + fn + "|err|ltgd " + eLW) }
        }
        if (pol.freeStr >= 0 || pol.spend >= 0) {
            try {
                if (pol.freeStr >= 0) gf15.aiStats().freeArmyStrength = pol.freeStr
                if (pol.spend >= 0) gf15.spendingLimit = pol.spend
            } catch (eF15) { logAib("STEER|AITURN|" + fn + "|err|fstats " + eF15) }
        }
        if (pol.log && (pol.policy >= 0 || pol.troopStatus >= 0 || pol.freeStr >= 0 || pol.spend >= 0)) {
            logAib("STEER|AITURN|" + fn
                   + ((pol.policy >= 0) ? ("|lp=" + pol.policy) : "")
                   + ((pol.troopStatus >= 0) ? ("|ts=" + pol.troopStatus) : "")
                   + ((pol.freeStr >= 0) ? ("|fs=" + pol.freeStr) : "")
                   + ((pol.spend >= 0) ? ("|sp=" + pol.spend) : ""))
        }
    }
    if (pol.garrison == 1) {
        local gf = null
        try { gf = aif.faction } catch (eG) { gf = null }
        if (gf != null && gf.valid) autoGarrison(fn, gf)
    }
    if (pol.exec == 1) {
        local ef = null
        try { ef = aif.faction } catch (eE) { ef = null }
        if (ef != null && ef.valid) {
            try { execFront(fn, ef, pol) } catch (eX) { logAib("WAR|" + fn + "|err|" + eX) }
            try { execLane2(fn, ef, pol) } catch (eX2) { logAib("WAR|L2|" + fn + "|err|" + eX2) }
            try { execReinforce(fn, ef, pol) } catch (eX3) { logAib("WAR|" + fn + "|err|R " + eX3) }
            try { execNaval(fn, ef, pol) } catch (eX4) { logAib("WAR|NAV|" + fn + "|err|" + eX4) }
        }
    }
}

safeOn("campaignTick", function() {
    rebindState()
    tickN++
    if (tickN % POLL_EVERY == 0) { pollBus(); manualSteerSweep() }
    if (tickN % BEAT_EVERY == 0) sendBeat()
    if (tickN % POP_EVERY == 0) scanPopups()
})

// every faction slot, relayed: the live turn order, and the v2 reclaim point.
// PreFactionTurnStart fires BEFORE the slot starts, so flipping ownership here
// is race-free: the engine sees a human faction when it decides who plays the slot.
safeOn("PreFactionTurnStart", function(e) {
    rebindState()
    local pf = null
    try { pf = e.faction } catch (_x) {}
    if (pf == null || !pf.valid) {
        logAib("TURNPRE|?")
        dumpKeys("TURNPREKEYS", e)
        return
    }
    local pn = ""
    try { pn = pf.name } catch (_x) {}
    logAib("TURNPRE|" + pn)
    if (!inSet(aiFactions, pn)) return
    // v2.10: one contract - AI slots are flipped to the engine AI just before
    // their turn starts (steer-only: ottoman; live-only: poland; live-steered:
    // bosnia while its policy is on+live). Manual human slots get reclaimed.
    if (facWantsAiSlot(pn)) {
        if (facPc(pf) == 1) flipToAi(pf, pn, "pre-turn-ai")
    } else if (facPc(pf) == 0) {
        reclaimFromAi(pn, "pre-turn")
    }
    // v2.18 (2026-12-16, campaign 14): native-AI slots NEVER fire
    // FactionTurnStart in hotseat (TURN lines only appear for handover
    // slots: poland + ottoman), so manualNeed was never flagged for
    // bosnia/trinacria and the poll-tick sweep never pushed their steer
    // (ACKed kill lists sat dead: no SWEEP flag, no LTGD echo). TURNPRE
    // fires for EVERY faction, so flag steered factions here too - the
    // same map write the FactionTurnStart carrier does; all engine
    // writes still happen only in pushSteerTurn via the poll tick.
    if ((pn in steerPol) && steerPol[pn].on && inSet(aiFactions, pn)) {
        local tnP = -1
        try { tnP = ::game.campaign().turnNumber } catch (eTP) { tnP = -1 }
        if (tnP >= 0) {
            if (pn in manualNeed) manualNeed[pn] = tnP
            else manualNeed[pn] <- tnP
        }
    }
})

safeOn("FactionTurnStart", function(e) {
    rebindState()
    local f = null
    try { f = e.faction } catch (_x) {}
    if (f == null || !f.valid) return
    if (!inSet(aiFactions, f.name)) return
    // v2.10: symmetric safety net at slot start - AI slots flip to the engine
    // AI if they somehow sat human; manual human slots get reclaimed + frozen.
    if (facWantsAiSlot(f.name)) {
        if (facPc(f) == 1) flipToAi(f, f.name, "turn-start-net")
    } else {
        // safety net: if the AI still owns us when the slot starts (PreFactionTurnStart
        // missing or late), take it back now so at most a moment of the AI turn is lost.
        if (facPc(f) == 0) reclaimFromAi(f.name, "turn-start-net")
        try { f.aiFrozen = 1 } catch (_x) {}
        popSeen = {}
    }
    local year = 0
    try { year = ::game.campaign().year } catch (_x) {}
    logAib("TURN|" + f.name + "|year=" + year + "|pc=" + facPc(f))
    emitSnap(f.name)
    // v2.17: flag the slot for manualSteerSweep (the poll-tick push that
    // carries personas/garrison/executor when aiTurn never fires)
    if ((f.name in steerPol) && steerPol[f.name].on && inSet(aiFactions, f.name)) {
        local tn9 = -1
        try { tn9 = ::game.campaign().turnNumber } catch (eT9) { tn9 = -1 }
        if (tn9 >= 0) {
            if (f.name in manualNeed) manualNeed[f.name] = tn9
            else manualNeed[f.name] <- tn9
        }
    }
    // v2.6: sweep at our slot start - every new round announces what changed since
    // the last one (contacts in our detection zones, NEW/MOVED/LOST/GREW + threats)
    try { awSweep(f.name) } catch (eAw) { logAib("AWARE|ERR|turnstart|" + eAw) }
})

// v2.10 (Paul): right after a slot ends, re-assert AI control on AI-designated
// slots - the engine can re-mark roster slots human at handover points, and a
// human-flagged slot between turns queues AI diplomacy offers as answerable
// scrolls (the campaign-8 stall). "AI just before the turn starts, AI right
// after the turn ends."
safeOn("FactionTurnEnd", function(e) {
    rebindState()
    local f = null
    try { f = e.faction } catch (_x) {}
    if (f == null || !f.valid) return
    local fn = ""
    try { fn = f.name } catch (_x) {}
    if (fn == "" || !inSet(aiFactions, fn)) return
    if (facWantsAiSlot(fn) && facPc(f) == 1) flipToAi(f, fn, "turn-end")
})

safeOn("turnChanged", function(n) {
    rebindState()
    logAib("ROUND|turn=" + n)
    // v2.10: round-start sweep - AI slots start the round as AI, never as
    // lingering human roster slots.
    try { aiSlotSweep("round-start") } catch (eS) { logAib("EVT|ERR|sweep|" + eS) }
})

// a compact set of relays so the chat can follow the bridged factions between snapshots
function makeRelay(hookName) {
    return function(e) {
        local f = null
        try { f = e.faction } catch (_x) {}
        if (f == null || !f.valid || !inSet(aiFactions, f.name)) return
        local det = ""
        try {
            if ("settlement" in e && e.settlement != null && e.settlement.valid) det = e.settlement.displayName
            if (det == "" && "targetFaction" in e && e.targetFaction != null && e.targetFaction.valid)
                det = e.targetFaction.name
        } catch (_x) {}
        logAib("EVT|" + hookName + "|" + det)
    }
}

foreach (hookName in ["GeneralCaptureSettlement", "FactionWarDeclared", "BuildingCompleted",
                      "CityRebels", "CharacterMarries", "FactionDestroyed", "SettlementBesieged"]) {
    safeOn(hookName, makeRelay(hookName))
}

// -- battle scroll eyes: engine trigger events fire even while campaignTick is
// suspended by a pending battle (that is exactly when the bridge is blind).
// PreBattle dumps participants with strength; PostBattle the outcome;
// ScrollOpened/ScrollClosed name every scroll the game raises.
function dumpRef(tag, v) {
    if (v == null) { logAib(tag + "=null"); return }
    local d = ""
    try { if (v.valid == false) { logAib(tag + "=invalid"); return } } catch (_x) {}
    try { d = d + "tile=" + v.tileX + "," + v.tileY + " " } catch (_x) {}
    try { d = d + "str=" + v.strength + "/u" + v.unitCount + " " } catch (_x) {}
    try { d = d + "fac=" + v.faction.name + " " } catch (_x) {}
    try { d = d + "set=" + v.name + " " } catch (_x) {}
    try { d = d + "cnc=" + v.command + " " } catch (_x) {}
    try { d = d + "nm=" + v.displayName } catch (_x) {}
    logAib(tag + "=" + d)
}

function dumpEvent(prefix, e, fields) {
    foreach (fn in fields) {
        if (!(fn in e)) continue
        try { dumpRef(prefix + "|" + fn, e[fn]) } catch (_x) { logAib(prefix + "|" + fn + "=ERR") }
    }
}

safeOn("PreBattle", function(e) {
    logAib("PREBATTLE")
    dumpEvent("PB", e, ["army", "character", "faction", "settlement", "enemyUnit", "playerUnit",
                        "targetCharacterRecord", "targetFaction", "targetSettlement",
                        "inferAttackingUnit", "inferDefendingUnit"])
})

// v2.13 sensor (M1/M6): faction elimination - the restage will follow on the
// next LTGD pass, this line is the human-readable trigger for Paul.
safeOn("factionDied", function(e) {
    local nm = ""
    try { nm = e.name } catch (e1) { try { nm = "" + e } catch (e2) {} }
    logAib("DESTROYED|" + nm)
})

safeOn("PostBattle", function(e) {
    logAib("POSTBATTLE")
    dumpEvent("PSB", e, ["army", "character", "faction", "settlement", "enemyUnit", "playerUnit",
                         "targetCharacterRecord", "targetFaction", "targetSettlement"])
})

function scrollName(e) {
    // the payload's scroll-name field is still unidentified (live "?" 2026-12-14);
    // probe the candidates, and dump every payload key once when they all miss.
    try { if ("name" in e && e.name != null) return "" + e.name } catch (_x) {}
    try { if ("scrollName" in e && e.scrollName != null) return "" + e.scrollName } catch (_x) {}
    try { if ("elementName" in e && e.elementName != null) return "" + e.elementName } catch (_x) {}
    try { if ("uiName" in e && e.uiName != null) return "" + e.uiName } catch (_x) {}
    try { if ("id" in e && e.id != null) return "" + e.id } catch (_x) {}
    try { if ("page" in e && e.page != null) return "" + e.page } catch (_x) {}
    return "?"
}

// --- diplomacy scroll auto-accept (Paul ruling 2026-12-14) -------------------
// ScrollOpened fires while campaignTick is suspended by the open scroll, and
// event handlers still run then (orders do NOT: the poller is tick-bound).
// So the only channel that can act on a blocking diplomacy pop is this handler.
// Phase 1: dump the diplomacy_scroll element tree on every open (feed lines
// STREE|...) so we learn the real button names.
// Phase 2: if exactly one child name contains "accept", press it - alliance
// offers to bridged factions get auto-accepted. If 0 or 2+ matches, never press
// (Paul clicks manually); the dump tells us what to target next.

// v2.8 log hygiene (2026-12-15, Paul: log growth): the ScrollOpened handler
// used to dump ~400 STREE lines + a full diplomacy walk on EVERY scroll the
// player opens, and SCROLLKEYS on every unnamed close - thousands of lines
// per session of pure diagnostics. All of that is now behind SCROLLDBG
// (declared at the top of the file: runOrder writes it, so it must exist
// before the verb compiles).

function findAcceptButtons(el, path, matches) {
    if (el == null || !el.valid || matches.len() > 8) return
    local n = ""
    try { if (el.name != null) n = "" + el.name } catch (_x) {}
    local ln = n.tolower()
    if (ln.indexof("accept") != null)   // Quirrel: indexof, not find
        matches.append({ el = el, path = path, name = n })
    local cnt = 0
    try { cnt = el.childCount } catch (_x) {}
    if (cnt > 40) cnt = 40
    for (local i = 0; i < cnt; i++) {
        local ch = null
        try { ch = el.child(i) } catch (_x) {}
        findAcceptButtons(ch, path + "." + i, matches)
    }
}

safeOn("ScrollOpened", function(e) {
    local sn = scrollName(e)
    logAib("SCROLL|open|" + sn)
    if (sn == "?" && scrollDbg) dumpKeys("SCROLLKEYS", e)

    if (scrollDbg) {
        // full UI tree dump from inside the handler: the open scroll's real root
        // element name is somewhere in ::ui.dump() - orders can't run now (the
        // scroll suspends the tick/poller), but event handlers can.
        local t = ""
        try { t = ::ui.dump() } catch (_x) { logAib("STREE|dump-failed|" + _x) }
        if (t != null && t != "") {
            local ls = t.split("\n")
            local cap = ls.len()
            if (cap > 400) cap = 400
            for (local i = 0; i < cap; i++) logAib("STREE|" + ls[i])
            logAib("STREE|lines=" + ls.len())
        }

        // walk the known diplomacy scroll root; walkEl logs names + rect + paths
        local root = null
        try { root = ::ui.element("diplomacy_scroll") } catch (_x) {}
        if (root == null || !root.valid) {
            logAib("STREE|diplomacy_scroll|not-found")
        } else {
            local lines = []
            walkEl(root, 0, "0", lines)
            foreach (l in lines) logAib("STREE|diplomacy_scroll|" + l)
            logAib("STREE|diplomacy_scroll|nodes=" + lines.len())
        }
    }

    // auto-accept only on a unique accept-named button (functional, not debug)
    local root2 = null
    try { root2 = ::ui.element("diplomacy_scroll") } catch (_x) {}
    if (root2 == null || !root2.valid) return
    local matches = []
    findAcceptButtons(root2, "0", matches)
    if (matches.len() == 1) {
        local m = matches[0]
        local pressed = "no"
        try { m.el.press(); pressed = "yes" } catch (_x) { pressed = "err" }
        logAib("SCROLL|autoaccept|" + pressed + "|" + m.name + "|" + m.path)
    } else {
        logAib("SCROLL|autoaccept|skip|matches=" + matches.len())
    }
})
safeOn("ScrollClosed", function(e) {
    local sn = scrollName(e)
    logAib("SCROLL|close|" + sn)
    if (sn == "?" && scrollDbg) dumpKeys("SCROLLKEYS", e)
})

try { ::game.log("AIB:LOAD|stage=anchors|ok") } catch (eLa) {}

println("ai_bridge: module loaded (MCP AI bridge, log-bus v2.6, AI-handover mode + awareness layer)")
