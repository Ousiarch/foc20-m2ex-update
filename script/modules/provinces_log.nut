// Province ownership log (2026-12-09): one line per land province on every ownership change, plus a
// full baseline dump whenever the script world loads, for the map-ownership animation pipeline.
// Line formats (pipe-delimited; grep "provinces|" from system.log.txt):
//   provinces|baseline|<turn>|<regionId>|<regionName>|<settlementName>|<r>|<g>|<b>|<owner>
//   provinces|change|<turn>|<regionId>|<regionName>|<settlementName>|<r>|<g>|<b>|<oldOwner>|<newOwner>|<reason>
//   provinces|town|<regionId>|<regionName>|<r>|<g>|<b>|<main>|<name>|<displayName>|<tileX>|<tileY>|<isCastle>|<owner>
// The town dump fires once per script load (campaign start / save load / script_reload): every land
// province with the strat tile coordinates of every town in it, the region's main settlement flagged
// main=1 (region ownership follows that one), secondaries main=0, plus castle flag and town owner
// (a secondary can belong to a different faction than the region owner). Coordinates are the exact
// descr_strat/map tile (Settlement.tileX/tileY), so the animation needs no map_regions.tga scan.
// Ownership = the region's main settlement owner (::game.regionOwner). The RGB triple is the
// region's map_regions.tga colour, so the animation can join log lines to map pixels directly;
// regionName is the descr_regions key, settlementName joins to the campaign files.
// A full diff runs on every hand-over event the engine offers (OccupySettlement, GiveSettlement,
// GeneralCaptureSettlement, CityRebels, GovernorCityRebels) and once per turn as a safety net,
// so anything the events miss still lands within one turn. The baseline fires at script load
// (new campaign, save load, script_reload), which also re-syncs the animation after a reload.
// Needs `level = script.* info` in the mod cfg (already set).

local owners = {}                // regionId -> owner name last seen

local function turnNow() {
    try {
        local c = ::game.campaign()
        return c != null ? c.turnNumber : -1
    } catch (_e) { return -1 }
}

local function ownerOf(id) {
    local f = null
    try { f = ::game.regionOwner(id) } catch (_e) {}
    return f == null ? "none" : f.name
}

local function remember(id, name) {
    if (id in owners)
        owners[id] = name
    else
        owners[id] <- name
}

local function emit(kind, r, old, nu, reason) {
    local rn = "", sn = "", cr = -1, cg = -1, cb = -1
    try { rn = r.name } catch (_e) {}
    try { sn = r.settlementName } catch (_e) {}
    try { cr = r.colourRed; cg = r.colourGreen; cb = r.colourBlue } catch (_e) {}
    local s = "provinces|" + kind + "|" + turnNow() + "|" + r.id + "|" + rn + "|" + sn + "|" + cr + "|" + cg + "|" + cb
    if (kind == "change")
        s += "|" + old + "|" + nu + "|" + reason
    else
        s += "|" + nu
    println(s)
}

local function sweep(kind, reason) {
    local n = ::stratMap.regionCount()
    local hit = 0
    for (local id = 0; id < n; id++) {
        local r = ::stratMap.region(id)
        if (r == null || r.isSea)
            continue
        local nu = ownerOf(id)
        if (kind == "baseline") {
            emit("baseline", r, "", nu, "")
            remember(id, nu)
            hit++
        }
        else {
            local was = (id in owners) ? owners[id] : null
            if (was == null || was != nu) {
                emit("change", r, was == null ? "none" : was, nu, reason)
                remember(id, nu)
                hit++
            }
        }
    }
    return hit
}

local function safeSweep(kind, reason) {
    try {
        local hit = sweep(kind, reason)
        if (kind != "baseline" && hit > 0)
            println("provinces log: " + hit + " ownership change(s) via " + reason)
    }
    catch (err) {
        println("provinces log: FAILED (" + reason + ") - " + err)
    }
}

local function dumpTowns() {
    local hit = 0
    local n = ::stratMap.regionCount()
    for (local id = 0; id < n; id++) {
        local r = ::stratMap.region(id)
        if (r == null || r.isSea)
            continue
        local sc = 0
        try { sc = r.settlementCount } catch (_e) { continue }
        for (local i = 0; i < sc; i++) {
            local s = null
            try { s = r.settlementAt(i) } catch (_e) {}
            if (s == null)
                continue
            local rn = "", cr = -1, cg = -1, cb = -1
            try { rn = r.name } catch (_e) {}
            try { cr = r.colourRed; cg = r.colourGreen; cb = r.colourBlue } catch (_e) {}
            local nm = "", dn = "", tx = -1, ty = -1, cas = 0, own = "none"
            try { nm = s.name } catch (_e) {}
            try { dn = s.displayName } catch (_e) {}
            try { tx = s.tileX; ty = s.tileY } catch (_e) {}
            try { cas = s.isCastle ? 1 : 0 } catch (_e) {}
            try { local f = s.owner; if (f != null) own = f.name } catch (_e) {}
            println("provinces|town|" + id + "|" + rn + "|" + cr + "|" + cg + "|" + cb + "|"
                + (i == 0 ? 1 : 0) + "|" + nm + "|" + dn + "|" + tx + "|" + ty + "|" + cas + "|" + own)
            hit++
        }
    }
    return hit
}

local function safeDumpTowns() {
    try {
        local hit = dumpTowns()
        println("provinces log: " + hit + " town sites dumped")
    }
    catch (err) {
        println("provinces log: town dump FAILED - " + err)
    }
}

foreach (ev in ["OccupySettlement", "GiveSettlement", "GeneralCaptureSettlement", "CityRebels", "GovernorCityRebels"]) {
    local name = ev
    ::events.on(name, function(_e) { safeSweep("change", name) })
}
::events.on("turnChanged", function(_t) { safeSweep("change", "turnDiff") })
::events.on("GameReloaded", function(_e) { safeSweep("change", "GameReloaded") })

safeSweep("baseline", "load")
safeDumpTowns()
println("provinces log: ready")
