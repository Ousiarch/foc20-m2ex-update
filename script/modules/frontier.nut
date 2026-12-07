// Frontier tracking.
//
// Keeps the hidden resource "frontier" on every land region that borders a region held by another
// faction, so EDB can gate on `hidden_resource frontier` (frontier lord seat, military colony,
// march estates). Hidden resources set from script are NOT saved (rebuilt from descr_regions on
// load), so the whole map is recomputed:
//   - when this module loads (campaign map opens, new game or loaded save),
//   - on GameReloaded,
//   - after any change of hands: OccupySettlement, GiveSettlement, GeneralCaptureSettlement,
//     CityRebels, GovernorCityRebels.
// A full pass is ~700 regions x ~6 frontiers and only touches regions whose flag changes.
//
// "frontier" must be declared in the hidden_resources line of export_descr_buildings.txt,
// otherwise setHiddenResource refuses it (reported once in the log).
//
// Lives at <mod>/script/modules/frontier.nut.

// ---- tuning -------------------------------------------------------------------------------------
const RESOURCE = "frontier"
const COUNT_REBELS = true       // a region next to rebel-held land is a frontier too
const COUNT_ALLIES = false      // a region next to an ally is NOT a frontier

local warned = false
local neighbours = {}           // region id -> [neighbour region ids], read once per session

local function neighboursOf(r, id) {
    if (id in neighbours)
        return neighbours[id]
    local list = []
    for (local i = 0; i < r.neighbourCount; i++) {
        local nb = r.neighbour(i)
        if (nb != null && nb.regionId != null)
            list.append(nb.regionId)
    }
    neighbours[id] <- list
    return list
}

local function allied(a, b) {
    if (COUNT_ALLIES)
        return false
    try {
        return ::game.campaign().checkStance(::Enum.DiplomaticRelation.alliance, a, b)
    }
    catch (_e) {
        return false
    }
}

local function isFrontier(r, id, owner) {
    foreach (nid in neighboursOf(r, id)) {
        local other = ::game.regionOwner(nid)
        if (other == null || other.id == owner.id)
            continue
        if (!COUNT_REBELS && other.name == "slave")
            continue
        if (allied(owner.id, other.id))
            continue
        return true
    }
    return false
}

local function rebuild(reason) {
    local n = ::stratMap.regionCount()
    local on = 0
    local changed = 0
    for (local id = 0; id < n; id++) {
        local r = ::stratMap.region(id)
        if (r == null || r.isSea)
            continue
        local owner = ::game.regionOwner(id)
        local want = owner != null && isFrontier(r, id, owner)
        if (want)
            on++
        if (r.hasHiddenResource(RESOURCE) == want)
            continue
        if (r.setHiddenResource(RESOURCE, want))
            changed++
        else if (!warned) {
            warned = true
            println("frontier: setHiddenResource('" + RESOURCE + "') refused - is it declared in the EDB hidden_resources line?")
        }
    }
    println("frontier: " + reason + " - " + on + " frontier regions, " + changed + " changed")
}

local function safeRebuild(reason) {
    try {
        rebuild(reason)
    }
    catch (err) {
        println("frontier: FAILED (" + reason + ") - " + err)
    }
}

foreach (ev in ["OccupySettlement", "GiveSettlement", "GeneralCaptureSettlement", "CityRebels", "GovernorCityRebels"]) {
    local name = ev
    ::events.on(name, function(_e) { safeRebuild(name) })
}
::events.on("GameReloaded", function(_e) { safeRebuild("GameReloaded") })

safeRebuild("load")
println("frontier: ready")
