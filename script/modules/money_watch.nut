// Money watchdog (7 Dec 2026, the -193M treasury corruption hunt).
//
// The 2026-12-07 economy CSV shows ~-193.27M florins struck from the Tatars' treasury on every
// spring round of turns 71-83 and from the Mamluks' on turns 87 and 91: a direct treasury write
// that no engine economy line carries (no income/expense key moves, no counterpart gains it) and
// no Squirrel module can produce (every f.money write in the tree is a small guarded constant).
// So the write happens somewhere between hooks. This module pins the window:
//   - at every PreFactionTurnStart / FactionTurnStart it snapshots EVERY faction's treasury and
//     prints every change since the last snapshot, tagged with the window it happened in
//     ("pre|before X" = during the faction before X, "start|before X" = inside X's turn start);
//   - the same snapshot is taken on turnChanged, OccupySettlement, GiveSettlement,
//     BuildingCompleted, CrusadeCalled, CrusadeEnds, FactionWarDeclared, so a write tied to one
//     of those events lands in its own tagged window;
//   - in a clean round only the faction whose turn just closed moves money (its engine booking);
//     any other line is a direct write, and changes beyond +/-100,000 are flagged BIG.
//
// Repair guard (9 Dec 2026, georgia -193,265,953 at the turn 79 boundary of the 09f054d3 run):
// the hunt is over and the verdict is exe-side - no income/expense key carries the write, no
// Squirrel module can produce it, and the magnitude sits at the int32 overflow signature
// (~193.27M = 2^31 x 0.09) on the spring/annual cadence. Since the exe cannot be patched, the
// boundary snapshot doubles as a repair source: after the turnChanged snapshot is logged, any
// faction whose treasury has fallen below CORRUPT_FLOOR (-1,000,000 - the deepest legitimate
// scripted or engine debt ever observed is around -250,000, florence) is written back to its
// value at the last per-faction snapshot of the closing round, and the repair is logged loudly.
// A mid-round write below the floor is caught at the same boundary, one round late at worst.
// One baseline snapshot is taken at campaign load and re-taken on GameReloaded, so a save/load
// never looks like a write or a repair. Refined 9 Dec 2026: the strike is a constant
// (-(int)(2^31 * 0.09) = -193,273,528, verified on the georgia hit and the old CSV deltas), so the
// repair now strips that constant and keeps the round's legitimate booking instead of restoring
// the whole snapshot, and covers the positive-direction edge (an eight-digit jump up).
// The three capture/completion events additionally log the faction, settlement and full
// constructed-building list (the arming hunt: every struck faction completed a building in the
// end-of-round window of its first strike).
//
// Lives at <mod>/script/modules/money_watch.nut; auto-loads with tsardoms_main.

local S = { last = null, names = null }   // last: faction id -> money at the previous snapshot

const CORRUPT_FLOOR = -1000000           // no legitimate path in this mod goes below -250k
const HIT_CONST      = 193273528         // (int)(2^31 * 0.09): the exe's int32-overflow strike
const HIT_BAND       = 200000            // legit end-of-round booking stays within this of the snapshot
const BIG_PLUS       = 50000000         // no legitimate engine move adds eight digits in one round

local function snapshot(tag, whose) {
    try {
        local c = ::game.campaign()
        local turn = (c != null) ? c.turnNumber : -1
        local n = ::game.factionCount()
        local cur = {}
        S.names = {}
        for (local i = 0; i < n; i++) {
            local f = ::game.faction(i)
            if (f == null || !f.valid || f.name == "slave")
                continue
            cur[f.id] <- f.money
            S.names[f.id] <- f.name
        }
        if (S.last != null) {
            local parts = ""
            foreach (id, m in cur) {
                local old = (id in S.last) ? S.last[id] : null
                if (old == null || old == m)
                    continue
                local d = m - old
                local line = S.names[id] + "=" + old + ">" + m + " (d" + d + ")"
                parts = (parts == "" ? "" : parts + "; ") + line
                if (d < -100000 || d > 100000)
                    println("[moneywatch] BIG " + tag + " turn " + turn + ": " + line)
            }
            if (parts != "")
                println("[moneywatch] " + tag + "|turn " + turn + "|before " + whose + "|" + parts)
        }
        S.last = cur
    }
    catch (err) {
        println("[moneywatch] FAILED " + tag + " - " + err)
    }
}

::events.on("PreFactionTurnStart", function(e) {
    local f = (e != null && e?.faction != null) ? e.faction : null
    snapshot("pre", (f != null && f?.name != null) ? f.name : "?")
})
::events.on("FactionTurnStart", function(e) {
    local f = (e != null && e?.faction != null) ? e.faction : null
    snapshot("start", (f != null && f?.name != null) ? f.name : "?")
})

// The repair pass: runs right after the turnChanged snapshot (which has already logged the BIG
// change), so the log shows both the corruption and the repair. prev is the closing round's last
// per-faction snapshot. The strike is a constant: every observed hit is exactly
// -(int)(2^31 * 0.09) = -193,273,528 on top of the round's own engine booking (the observed
// deltas differ from the constant only by the faction's normal winter income, up to ~25k for the
// mamluks). So the preferred repair strips the constant and keeps the round's legitimate booking;
// if the constant ever fails to reconcile the round (within HIT_BAND), it falls back to the
// closing snapshot, and if that is itself below the floor, to 0. The reverse edge is covered too:
// an eight-digit jump UP (the same overflow landing positive) is stripped the same way.
local function repair(prev) {
    try {
        local c = ::game.campaign()
        local turn = (c != null) ? c.turnNumber : -1
        local n = ::game.factionCount()
        for (local i = 0; i < n; i++) {
            local f = ::game.faction(i)
            if (f == null || !f.valid || f.name == "slave")
                continue
            local bad = f.money
            local old = (prev != null && (f.id in prev)) ? prev[f.id] : null
            if (old == null)
                continue
            if (bad >= CORRUPT_FLOOR && bad - old < BIG_PLUS)
                continue
            local target = null
            local how = ""
            if (bad < CORRUPT_FLOOR) {
                local cand = bad + HIT_CONST          // strip the negative strike
                if (cand >= old - HIT_BAND && cand <= old + HIT_BAND) {
                    target = cand
                    how = "stripped the -" + HIT_CONST + " exe strike, kept the round's booking"
                }
            } else if (bad - old >= BIG_PLUS) {
                local cand = bad - HIT_CONST          // strip the positive strike
                if (cand >= old - HIT_BAND && cand <= old + HIT_BAND) {
                    target = cand
                    how = "stripped a +" + HIT_CONST + " exe strike, kept the round's booking"
                }
            }
            if (target == null) {
                target = (old >= CORRUPT_FLOOR) ? old : 0
                how = "the strike constant did not reconcile this round (restored the closing snapshot)"
            }
            try {
                f.money = target
                println("[moneywatch] REPAIRED turn " + turn + ": " + f.name + " " + old
                        + " -> " + bad + " -> " + target + " (" + how + ")")
            }
            catch (err) {
                println("[moneywatch] REPAIR FAILED turn " + turn + ": " + f.name + " " + bad + " - " + err)
            }
        }
    }
    catch (err) {
        println("[moneywatch] repair pass FAILED - " + err)
    }
}

::events.on("turnChanged", function(_e) {
    local prev = S.last   // the closing round's last per-faction snapshot
    snapshot("turnChanged", "")
    repair(prev)
})

// Event-detail logging (the arming hunt): every faction struck so far (tatars, mamluks, georgia)
// completed a building in the end-of-round window of its FIRST strike, and georgia had also just
// taken a settlement during the same winter round without an OccupySettlement event (likely a
// GeneralCaptureSettlement path). So the three capture/completion events now also log the
// faction, the settlement and the settlement's FULL constructed-building list: the one entry that
// appears between the previous snapshot and the first strike is the arming building.
local function detail(ev, e) {
    try {
        local c = ::game.campaign()
        local turn = (c != null) ? c.turnNumber : -1
        local s = (e != null && e?.settlement != null) ? e.settlement : null
        if (s == null && e != null && e?.regionId != null)
            s = ::stratMap.region(e.regionId).settlementAt(0)
        local f = (e != null && e?.faction != null) ? e.faction : ((s != null) ? s.owner : null)
        local fname = (f != null && f?.name != null) ? f.name : "?"
        local sname = "?"
        if (s != null && s?.name != null)
            sname = s.name
        else if (e != null && e?.regionId != null)
            sname = "region " + e.regionId
        local bparts = ""
        if (s != null) {
            for (local i = 0; i < s.buildingCount; i++) {
                local b = null
                try { b = s.building(i) } catch (_e) {}
                if (b == null)
                    continue
                local ch = null
                local lv = null
                try { ch = b.chainName } catch (_e) {}
                try { lv = b.levelName } catch (_e) {}
                bparts += ((bparts == "") ? "" : "; ") + ((ch != null) ? ch : "?") + "/"
                        + ((lv != null) ? lv : "?")
            }
        }
        println("[moneywatch] " + ev + "|turn " + turn + "|" + fname + "|" + sname
                + "|buildings: " + bparts)
    }
    catch (err) {
        println("[moneywatch] " + ev + " detail FAILED - " + err)
    }
}

foreach (ev in ["BuildingCompleted", "OccupySettlement", "GeneralCaptureSettlement"]) {
    local name = ev   // fresh binding per iteration: closures must not share the loop slot
    try {
        ::events.on(name, function(e) { detail(name, e); snapshot(name, "") })
    }
    catch (_e) {}
}

foreach (ev in ["GiveSettlement", "CrusadeCalled", "CrusadeEnds", "FactionWarDeclared"]) {
    local name = ev   // fresh binding per iteration: closures must not share the loop slot
    try {
        ::events.on(name, function(_e) { snapshot(name, "") })
    }
    catch (_e) {}
}

::events.on("GameReloaded", function(_e) { S.last = null })

snapshot("load", "")
println("[moneywatch] ready: treasury grid snapshotted at every turn boundary, changes logged per window, "
        + "exe-side strikes (" + HIT_CONST + ") stripped at the boundary, capture/completion events detail-logged")
