// quarter_settlers.nut - one-time settler grants for the quarter and colony category.
//
// Rework, LIVE 2026-12-09: the permanent population_growth_bonus pips came off levels 1-2
// of every settler tree (the last level keeps a single pip) and are replaced by a one-time
// arrival of settlers, granted once per completed level, with the region religion
// recalculated as if the newcomers were all of the tree's faith:
//     new_share = old_share + (1 - old_share) * settlers / (population + settlers)
// (Settlement.setReligion rescales the rest of the histogram, so the shares stay normalised.)
//
// The stradiot_trade tree itself is gated in export_descr_buildings by event counter
// `stradiot_diaspora`, which this module sets when albania, byzantium or epirus is
// destroyed (FactionDestroyed below), and re-asserts on map load for factions that died
// before the module existed (saves made before 2026-12-09).
// 2026-12-12: epirus added to the death triggers, and cyprus joined the gated builder
// set in the EDB (Paul). Backup: quarter_settlers.nut.bak-20261212-pre_epirus_diaspora
//
// Save-safety: grants are tracked in the persistent store per settlement name and chain,
// so a completed level never grants twice - not across BuildingCompleted plus the turn
// sweep, not across save/load. On first installation in an ongoing campaign a baseline
// pass records quarters that already exist WITHOUT granting anything, so loading an old
// save does not fire a burst of retroactive settlers.

local persistent = require("game.persistent")

// Trees covered by the one-time settler mechanic, with the settlers' faith and the
// level names in build order (level identity is resolved by levelName, not by number).
local CHAINS = [
    { chain = "stradiot_trade",  faith = "orthodox", levels = ["stradiot_camp", "stradiot_colony", "stradiot_quarter"] },
    // 2026-12-09: venetian/genoese/ragusan_trade folded into the republics-only latin_trade chain
    // (EDB, export_buildings.txt and descr_strat updated to match).
    // 2026-12-09 REVERT: fold undone - the three republic trade chains are back in the EDB,
    // export_buildings.txt and descr_strat, so the sweep table follows the restored trees.
    // { chain = "latin_trade",     faith = "catholic", levels = ["latin_trading_post", "latin_warehouse", "latin_quarter"] },
    { chain = "venetian_trade",  faith = "catholic", levels = ["venetian_trading_post", "venetian_warehouse", "venetian_quarter"] },
    { chain = "genoese_trade",   faith = "catholic", levels = ["genoese_trading_post", "genoese_warehouse", "genoese_quarter"] },
    { chain = "ragusan_trade",   faith = "catholic", levels = ["ragusan_trading_post", "ragusan_warehouse", "ragusan_quarter"] },
    { chain = "jewish_trade",    faith = "judaism",  levels = ["jewish_suburb", "jewish_ghetto", "jewish_quarter"] },
    { chain = "armenian_trade",  faith = "armenian", levels = ["armenian_village", "armenian_neighbourhood", "armenian_quarter"] },
    { chain = "frankish_trade",  faith = "catholic", levels = ["frankish_village", "frankish_neighbourhood", "frankish_quarter"] },
    { chain = "saxon_trade",     faith = "catholic", levels = ["saxon_village", "saxon_neighbourhood", "saxon_quarter"] },
    { chain = "venetian_colony", faith = "catholic", levels = ["venetian_outpost", "venetian_colony"] },
    { chain = "genoese_colony",  faith = "catholic", levels = ["genoese_outpost", "genoese_colony"] },
    { chain = "ragusan_colony",  faith = "catholic", levels = ["ragusan_outpost", "ragusan_colony"] },
]

// Settlers per completed level: level 1 = 250, level 2 = 500, level 3 = 750.
local GRANTS = [250, 500, 750]

local DIASPORA_COUNTER = "stradiot_diaspora"
local DIASPORA_SOURCES = ["albania", "byzantium", "epirus"] // 2026-12-12 epirus added

local faithIds = {}

local function faithId(name) {
    if (name in faithIds) return faithIds[name]
    local id = -1
    try { id = ::game.religionId(name) } catch (_e) {}
    faithIds[name] <- id
    return id
}

local function state() {
    if (!("quarterSettlers" in persistent)) {
        persistent.quarterSettlers <- { granted = {}, baseline = true }
        println("quarter_settlers: first run in this campaign - existing quarters will be recorded without grants")
    }
    return persistent.quarterSettlers
}

local function grant(settlement, amount, chainName, levelName, faithName) {
    local pop = 0
    try { pop = settlement.population } catch (_e) {}
    if (pop <= 0) pop = 1

    local rel = faithId(faithName)
    if (rel >= 0) {
        local share = 0.0
        try { local sh = settlement.religion(rel); if (sh != null) share = sh } catch (_e) {}
        local frac = amount.tofloat() / (pop + amount).tofloat()
        local target = share + (1.0 - share) * frac
        if (target > 1.0) target = 1.0
        try { settlement.setReligion(rel, target) } catch (_e) {}
    }

    try { settlement.population = pop + amount } catch (_e) {}
    println("quarter_settlers: " + amount + " settlers arrive at " + settlement.name + " (" + chainName + " " + levelName + ")")
}

// Bring one settlement's records up to date with what is actually built there.
// baselineOnly = record levels without granting (first run in an ongoing campaign).
local function reconcileSettlement(st, settlement, baselineOnly) {
    if (settlement == null || !settlement.valid) return
    local key = settlement.name
    if (!(key in st.granted)) st.granted[key] <- {}
    local rec = st.granted[key]

    foreach (c in CHAINS) {
        local lvl = 0
        local lvlName = ""
        local b = null
        try { b = settlement.buildingOfChain(c.chain) } catch (_e) {}
        if (b != null && b.valid) {
            try { lvlName = b.levelName } catch (_e) {}
            local idx = 0
            foreach (i, ln in c.levels)
                if (ln == lvlName) { idx = i + 1; break }
            if (idx == 0) { try { idx = b.level } catch (_e) {} }
            lvl = idx
        }

        local was = (c.chain in rec) ? rec[c.chain] : 0
        if (lvl == was) continue
        if (lvl > was && !baselineOnly)
            for (local i = was + 1; i <= lvl; i++)
                grant(settlement, GRANTS[i - 1], c.chain, c.levels[i - 1], c.faith)
        // lvl < was: the building is gone; record the reset so a rebuild grants again.
        rec[c.chain] <- lvl
    }
}

local function sweep(baselineOnly) {
    local st = state()
    local count = 0
    try { count = ::stratMap.regionCount() } catch (_e) { return }
    for (local i = 0; i < count; i++) {
        local r = null
        try { r = ::stratMap.region(i) } catch (_e) {}
        if (r == null || !r.valid) continue
        local sc = 0
        try { sc = r.settlementCount } catch (_e) {}
        if (sc <= 0) sc = 4   // property read failed: probe main + secondaries, null-guarded
        for (local j = 0; j < sc; j++) {
            local s = null
            try { s = r.settlementAt(j) } catch (_e) {}
            reconcileSettlement(st, s, baselineOnly)
        }
    }
}

// Unlock event counter: live destruction of albania or byzantium.
::events.on("FactionDestroyed", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        local n = ""
        try { n = f.name } catch (_e) {}
        foreach (src in DIASPORA_SOURCES)
            if (n == src) {
                local c = ::game.campaign()
                if (c != null) try { c.setEventCounter(DIASPORA_COUNTER, 1) } catch (_e) {}
                println("quarter_settlers: " + n + " destroyed - stradiot settlements unlocked")
            }
    } catch (e) { println("quarter_settlers: FactionDestroyed error: " + e) }
})

// Immediate grant when the player (or an AI the trigger reaches) completes a level.
::events.on("BuildingCompleted", function(ev) {
    try {
        local s = ev.settlement
        if (s == null || !s.valid) return
        reconcileSettlement(state(), s, false)
    } catch (e) { println("quarter_settlers: BuildingCompleted error: " + e) }
})

// On every map open: re-assert the unlock counter for pre-module deaths, and on the
// very first run take the no-grant baseline of quarters that already exist.
::events.on("campaignMapLoaded", function(...) {
    try {
        local c = ::game.campaign()
        if (c != null) {
            foreach (n in DIASPORA_SOURCES) {
                local f = null
                try { f = c.factionByName(n) } catch (_e) {}
                if (f == null || !f.valid) continue
                local dead = 0
                try { dead = f.deadStatus } catch (_e) {}
                if (dead > 0) {
                    try { c.setEventCounter(DIASPORA_COUNTER, 1) } catch (_e) {}
                    println("quarter_settlers: " + n + " is destroyed - stradiot settlements unlocked")
                }
            }
        }
        local st = state()
        if (st.baseline) {
            sweep(true)
            st.baseline = false
            println("quarter_settlers: baseline recorded - settler grants active from now on")
        }
    } catch (e) { println("quarter_settlers: map load error: " + e) }
})

// Safety net: catches anything the trigger event does not reach (AI builds, script
// spawns, conquests) once per turn. Records make it idempotent.
::events.on("turnChanged", function(_turn) {
    try { sweep(false) } catch (e) { println("quarter_settlers: turn sweep error: " + e) }
})

println("quarter_settlers: ready")
