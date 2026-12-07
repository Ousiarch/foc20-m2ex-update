// Trade rights that follow politics and the old merchant routes.
//
// 1. Neighbouring allies and vassals trade. Two factions that share a border and are allied, or where
//    one is the other's protectorate, get trade rights.
// 2. Long-distance trade of the merchant republics. The pairs in ROUTES get trade rights whenever
//    they are not at war, wherever their borders are (Venice-Mamluks, Venice-Hafsids ...).
//
// The script only grants. A war cancels trade rights as usual; the next check after peace returns
// grants them again. It runs at the start of every faction's turn for the pairs that include that
// faction, so a new alliance or a peace takes effect within one round.
//
// Engine note: Campaign.setStance(trade, ...) TOGGLES (EOP bug-compat), so it is only called after
// checkStance(trade, ...) reads false, and the result is checked again afterwards. Both read the same
// engine flag (diplomacy.has_trade_rights), so a pair that already trades is never toggled off.

// ---- tuning -------------------------------------------------------------------------------------
const ALLIES = true              // rule 1 for alliances
const VASSALS = true             // rule 1 for protectorates (either direction)
const NEIGHBOURS_ONLY = true     // rule 1 only across a shared border
const INCLUDE_PLAYER = true      // false: never touch a pair with a human-controlled faction
const LOG = true                 // one mod-log line per grant

// Long-distance routes, c. 1448. Edit freely: unknown or dead factions are skipped.
//   [republic, partner]                  - why
local ROUTES = [
    // Venice: the state galley lines (mude) and the Levant/Black Sea stations
    ["venice", "mamluks"],                 // muda di Alessandria / Beirut
    ["venice", "hafsids"],                 // muda di Barbaria, Tunis
    ["venice", "byzantium"],               // Venetian quarter and bailo in Constantinople
    ["venice", "trebizond"],               // muda di Romania to Trebizond
    ["venice", "cyprus"],                  // sugar and cotton; Venetian factors at Famagusta/Nicosia
    ["venice", "rhodes"],                  // Hospitaller Rhodes, galley stop to the Levant
    ["venice", "ottoman"],                 // Adrianople/Gallipoli trade under the 1446 treaty
    ["venice", "karaman"],                 // Venice's Anatolian partner against the Ottomans
    ["venice", "horde"],                   // Tana on the Don
    ["venice", "archipelago"],             // Naxos, Venetian client duchy
    // Genoa: Pera, Chios, the Black Sea and Tunis
    ["genoa", "byzantium"],                // Pera
    ["genoa", "ottoman"],                  // alum of Phocaea, Pera's trade with the Turks
    ["genoa", "gattilusi"],                // Genoese lords of Lesbos and Ainos
    ["genoa", "trebizond"],                // Genoese at Trebizond
    ["genoa", "tatars"],                   // Caffa and the Crimean khans
    ["genoa", "cyprus"],                   // Famagusta is Genoese
    ["genoa", "hafsids"],                  // Genoese fondaco at Tunis
    ["genoa", "mamluks"],                  // Alexandria
    ["genoa", "aydin"],                    // Chios Maona and the Anatolian coast
    // Ragusa: the Balkan hinterland and the Levant
    ["ragusa", "ottoman"],                 // trade privileges against tribute
    ["ragusa", "serbia"],                  // Novo Brdo and the Serbian silver mines
    ["ragusa", "bosnia"],                  // Srebrenica silver, caravan routes
    ["ragusa", "mamluks"],                 // Alexandria
    ["ragusa", "trinacria"],               // Sicilian grain
    // Florence: Porto Pisano galleys and the Medici bank
    ["florence", "mamluks"],               // Florentine galleys to Alexandria from 1422
    ["florence", "byzantium"],             // Constantinople
    ["florence", "ottoman"],               // Florentine merchants in Pera and Bursa
    ["florence", "hafsids"],               // Tunis
	["hafsids", "trinacria"],				// Tunis
    ["florence", "burgundy"],              // the Medici branch in Bruges
    ["gattilusi", "tatars"],                // Lesbos wool and Caffa grain
    ["tatars", "ottoman"],                  // Black Sea slave and grain routes
]

// Aegean Christians: the Greek and Latin lordlings of the Aegean all trade with
// each other, whoever owns the islands this week.
local AEGEAN = ["byzantium", "epirus", "trebizond", "acciaiuoli", "gattilusi",
                "archipelago", "rhodes", "cyprus"]
for (local i = 0; i < AEGEAN.len(); i++)
    for (local j = i + 1; j < AEGEAN.len(); j++)
        ROUTES.append([AEGEAN[i], AEGEAN[j]])

// ---- engine shorthands --------------------------------------------------------------------------
local R = ::Enum.DiplomaticRelation

local function isAlive(f) {
    return f != null && f.valid && f.name != "slave" && f.settlementCount > 0
}

local function isHuman(f) {
    return f.isPlayerControlled || f.id == ::game.localFactionId()
}

// Factions by internal name, rebuilt each pass (cheap, and survives factions dying).
local function liveFactions() {
    local out = {}
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (isAlive(f))
            out[f.name] <- f
    }
    return out
}

// Grant trade rights to a pair that does not have them. Returns true when it granted.
local function grant(c, a, b, why) {
    if (!INCLUDE_PLAYER && (isHuman(a) || isHuman(b)))
        return false
    if (c.checkStance(R.trade, a, b))
        return false
    if (c.checkStance(R.war, a, b) || c.isForeverWar(a, b))
        return false
    c.setStance(R.trade, a, b)            // toggles: safe, it reads false above
    local ok = c.checkStance(R.trade, a, b)
    if (LOG)
        println("trade_rights: " + a.name + " - " + b.name + " (" + why + ") "
                + (ok ? "granted" : "REFUSED by the engine"))
    return ok
}

local function politicalReason(c, a, b) {
    if (ALLIES && c.checkStance(R.alliance, a, b))
        return "allies"
    if (VASSALS && (c.checkStance(R.suzerain, a, b) || c.checkStance(R.suzerain, b, a)))
        return "vassal"
    return null
}

// Every pair that includes `f`.
local function checkFaction(f) {
    local c = ::game.campaign()
    local all = liveFactions()
    if (!(f.name in all))
        return

    // rule 1. The neighbour test is a cheap map read and filters almost every pair, so it runs
    // before politicalReason's alliance/suzerain stance probes (2-3 checkStance calls).
    foreach (_name, other in all) {
        if (other.id == f.id)
            continue
        if (NEIGHBOURS_ONLY && !f.isNeighbourFaction(other))
            continue
        local why = politicalReason(c, f, other)
        if (why == null)
            continue
        grant(c, f, other, why)
    }

    // rule 2
    foreach (route in ROUTES) {
        local other = null
        if (route[0] == f.name)
            other = route[1]
        else if (route[1] == f.name)
            other = route[0]
        if (other == null || !(other in all))
            continue
        grant(c, f, all[other], "route")
    }
}

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f != null && f.valid)
            checkFaction(f)
    }
    catch (err) {
        println("trade_rights: FAILED - " + err)
    }
})

// Console handle: EX.tradeRights.checkAll() runs every faction now (e.g. right after a new campaign).
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.tradeRights <- {
    checkAll = function() {
        foreach (_n, f in liveFactions())
            checkFaction(f)
    }
    routes = ROUTES
}

// Names in ROUTES that this campaign does not know - a typo shows up in the log once.
local routesChecked = false
::events.on("campaignMapLoaded", function(...) {
    if (routesChecked)
        return
    routesChecked = true
    try {
        local c = ::game.campaign()
        foreach (route in ROUTES)
            foreach (n in route)
                if (c.factionByName(n) == null)
                    println("trade_rights: unknown faction in ROUTES: " + n)
    }
    catch (err) {
        println("trade_rights: route check failed - " + err)
    }
})

println("trade_rights: ready, " + ROUTES.len() + " routes")
