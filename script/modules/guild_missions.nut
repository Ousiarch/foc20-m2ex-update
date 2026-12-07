// Guild missions, scripted half (2026-12-06). The native half lives in
// data/descr_missions.txt: recruit merchant/priest/imam, acquisitions, trade
// agreements, the four resource wars (gold / slaves / sugar / paper) and the
// monopoly war (assassinate_general with bank guild handles). Native random
// missions are only offered to the human faction, and the engine's
// give_settlement mission cannot be parameterised with a settlement name,
// so the one mission the engine cannot express lives here:
//
//   The Rhodes donation. Every OFFER_EVERY turns, if the local (human) faction
//   holds the Malta settlement and Rhodes is alive and does not hold it,
//   Rhodes sends an event message offering REWARD florins for the island.
//   Acceptance is the gift itself: hand the settlement to Rhodes through
//   diplomacy (offer settlement) within OFFER_WINDOW turns. While the offer
//   stands the module polls the owner at every faction turn start; the moment
//   Malta passes to Rhodes it pays the player from Rhodes' treasury (capped
//   at what Rhodes can afford) and the offer closes. If the window lapses or
//   the player loses Malta, the offer silently expires.
//
// The message art is ui/<culture>/eventpics/EARTHQUAKE_ON_RHODES.tga, which
// ships in every culture folder (the only Rhodes-themed eventpic in the mod).
// Everything is logged with the "guild_missions:" prefix and nothing a single
// API call can break is allowed to stop a turn.

const LOG = true
const RHODES = "rhodes"
const REGION = "Malta_Region"
const REWARD = 2500          // florins offered for the island
const OFFER_EVERY = 24       // turns between offer windows (6 years)
const OFFER_WINDOW = 12      // the offer stands for this many turns
const MIN_TURN = 16          // no offers in the opening years

local malta = null           // cached settlement, re-resolved if it goes stale
local offeredAt = -100000    // turn the standing offer was made
local paidFor = -100000       // turn the last completed donation paid out

local regionIds = null   // region name -> id, built once (the crusades.nut idiom)

local function findMalta() {
    try {
        if (regionIds == null) {
            regionIds = {}
            local n = ::stratMap.regionCount()
            for (local i = 0; i < n; i++) {
                local r = null
                try { r = ::stratMap.region(i) } catch (_e) {}
                if (r != null)
                    regionIds[r.name] <- i
            }
        }
        if (!(REGION in regionIds))
            return null
        local r = null
        try { r = ::stratMap.region(regionIds[REGION]) } catch (_e) {}
        if (r == null)
            return null
        local s = null
        try { s = r.settlement } catch (_e) {}
        if (s != null && s.valid)
            return s
    }
    catch (err) {
        println("guild_missions: findMalta FAILED - " + err)
    }
    return null
}

local function notice(title, body) {
    try {
        ::game.campaign().raiseEvent("EARTHQUAKE_ON_RHODES", title, body, false, -1, -1,
                                     [::game.localFactionId()])
    }
    catch (err) {
        println("guild_missions: notice FAILED - " + err)
    }
}

local function rhodes() {
    local f = null
    try {
        f = ::game.campaign().factionByName(RHODES)
    }
    catch (_e) {}
    return (f != null && f.valid) ? f : null
}

// The payoff: Malta has passed to Rhodes while the offer stood. Pay the
// player from the Order's treasury, capped at what the Order can afford.
local function settle(c) {
    local player = null
    try {
        player = c.factionById(::game.localFactionId())
    }
    catch (_e) {}
    if (player == null || !player.valid)
        return
    local order = rhodes()
    if (order == null)
        return
    local pay = REWARD
    if (order.money < pay)
        pay = order.money
    if (pay < 0)
        pay = 0
    order.money = order.money - pay
    player.money = player.money + pay
    paidFor = c.turnNumber
    offeredAt = -100000
    if (LOG)
        println("guild_missions: malta donation settled - " + pay + " to " + player.name)
    notice("A gift for the Order",
           "Malta now flies the cross of the Order of St John.\\n"
         + "The Hospitallers pay " + pay + " florins into your treasury, with their thanks and their promise of protection for your shipping.")
}

// ---- wiring ---------------------------------------------------------------------------------------

::events.on("PreFactionTurnStart", function(e) {
    try {
        if (e == null || e.faction == null)
            return
        local f = e.faction
        if (!f.valid)
            return
        local c = ::game.campaign()
        if (c == null)
            return
        local turn = c.turnNumber

        if (malta == null || !malta.valid)
            malta = findMalta()
        if (malta == null)
            return
        local owner = null
        try {
            owner = malta.owner
        }
        catch (_e) {}

        // 1. the payoff check: any faction's turn, while an offer stands
        if (offeredAt >= 0 && turn - offeredAt <= OFFER_WINDOW
            && owner != null && owner.valid && owner.name == RHODES) {
            settle(c)
            return
        }

        // 2. the offer: only on the local (human) faction's own turn
        if (f.id != ::game.localFactionId())
            return
        if (owner == null || !owner.valid || owner.id != f.id)
            return
        if (turn < MIN_TURN)
            return
        if (turn - paidFor < OFFER_EVERY)
            return
        if (offeredAt >= 0 && turn - offeredAt <= OFFER_WINDOW)
            return
        local order = rhodes()
        if (order == null)
            return

        offeredAt = turn
        if (LOG)
            println("guild_missions: rhodes offers " + REWARD + " for malta (turn " + turn + ")")
        notice("An offer from Rhodes",
           "The Knights Hospitaller have long counted Malta among the islands that guard Christendom's sea.\\n"
         + "The Order offers " + REWARD + " florins for the island: gift the settlement to Rhodes through diplomacy within "
         + OFFER_WINDOW + " turns, and the gold is yours.\\n"
         + "There is no obligation; the offer lapses quietly if the island is not theirs by then.")
    }
    catch (err) {
        println("guild_missions: turn handler FAILED - " + err)
    }
})

// Console handle: EX.guildMissions.status() / .reset()
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.guildMissions <- {
    status = function() {
        local c = ::game.campaign()
        local s = (malta != null && malta.valid) ? malta : findMalta()
        local o = (s != null && s.owner != null) ? s.owner.name : "?"
        println("guild_missions: malta owner " + o + ", offer made turn " + offeredAt
            + ", current turn " + (c != null ? c.turnNumber : "?"))
    },
    reset = function() {
        offeredAt = -100000
        println("guild_missions: offer state reset")
    }
}

println("guild_missions: module ready (rhodes donation; native missions in descr_missions.txt)")
