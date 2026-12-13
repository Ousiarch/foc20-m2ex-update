// Guild missions, scripted half (2026-12-06; the Rhodes donation reworked 2026-12-09).
// The native half lives in data/descr_missions.txt: recruit merchant/priest/imam,
// acquisitions, trade agreements, the four resource wars (gold / slaves / sugar /
// paper) and the monopoly war (assassinate_general with bank guild handles).
// Native random missions are only offered to the human faction, and the engine's
// give_settlement mission cannot be parameterised with a settlement name, so the
// one mission the engine cannot express lives here:
//
//   The Rhodes donation. Every OFFER_EVERY turns, if the local (human) faction
//   holds the Malta settlement and Rhodes is alive, does not hold it and can
//   cover the price, Rhodes asks outright: sell the island for REWARD florins,
//   yes or no (the epirus_fate ask machinery: a choice popup, the engine sets
//   EARTHQUAKE_ON_RHODES_accepted / _declined when the buttons are pressed, and
//   the ask's own state lives in the saved counters gm_askturn / gm_closed so a
//   reload cannot resurrect a declined offer). Accept, and the island passes
//   to the Order and the gold to the player in the same breath; decline, or
//   let the ask sit unanswered past PATIENCE turns, and it lapses quietly, to
//   be made again OFFER_EVERY turns later. Nothing is forced: popups respect
//   the mod-wide scripted_events_disabled kill switch, the Order only asks
//   when her treasury covers the full price, and a sale whose ground has
//   moved (Malta lost, Rhodes gone) closes without a word. 2026-12-09
//   rework: the old offer was a plain notice with no yes/no at 2500 florins,
//   and acceptance meant gifting the island through the diplomacy screen;
//   the ask is a real choice now and the price honest.
//
// The message art is ui/<culture>/eventpics/EARTHQUAKE_ON_RHODES.tga, which
// ships in every culture folder (the only Rhodes-themed eventpic in the mod).
// Everything is logged with the "guild_missions:" prefix and nothing a single
// API call can break is allowed to stop a turn.
//
// 2026-12-12 THE ANNALS. Every MissionFinished of the local faction is recorded (mission
// name, outcome) into a persistent annals, and the guild icon on the faction summary scroll
// (ui/missions_icon.nut, the ::uiTools mechanism) shows the ongoing mission count, the
// standing Rhodes ask and the recent outcomes, with an unread badge. Native random missions
// are offered to the human only, so all of this is local-faction business; the icon is not
// vicinity-gated the way the Turkoman ledger is.

const LOG = true
const RHODES = "rhodes"
const REGION = "Malta_Region"
const PREFIX = "gm_"        // saved counters: gm_askturn (0 = no standing ask), gm_closed
const REWARD = 10000       // florins offered for the island (2026-12-09: 2500 read as far too cheap)
const OFFER_EVERY = 24     // turns between offers (6 years), and the cooldown after a sale, a decline or a lapse
const MIN_TURN = 16        // no offers in the opening years
const PATIENCE = 3         // turns an unanswered ask waits before it lapses (the epirus_fate idiom)
const POPUPS_OFF = "scripted_events_disabled"
const ASK_EVENT = "EARTHQUAKE_ON_RHODES"  // the ask's event: the engine sets ASK_EVENT_accepted / ASK_EVENT_declined

local malta = null           // cached settlement, re-resolved if it goes stale

local regionIds = null       // region name -> id, built once (the crusades.nut idiom)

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

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

local function notice(title, body) {
    try {
        local c = ::game.campaign()
        if (c != null && counter(c, POPUPS_OFF) == 0)
            ::game.campaign().raiseEvent(ASK_EVENT, title, body, false, -1, -1,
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

// ---- the annals (2026-12-12) ----------------------------------------------------------------------

local persistent = require("game.persistent")
const ANNALS_CAP = 30

local function gstate() {
    if (!("guildAnnals" in persistent)) {
        persistent.guildAnnals <- { entries = [], unread = 0 }
        println("guild_missions: annals opened")
    }
    return persistent.guildAnnals
}

local function successLabel(level) {
    try {
        local E = ::Enum.MissionSuccessLevel
        if (level == E.highlySuccessful) return "highly successful"
        if (level == E.notSuccessful) return "failed"
        if (level == E.partlySuccessful) return "partly successful"
        if (level == E.slightlySuccessful) return "slightly successful"
    }
    catch (_e) {}
    return "settled"
}

::events.on("MissionFinished", function(ev) {
    try {
        local c = ::game.campaign()
        if (c == null || c.turnNumber < 0) return
        local f = null
        try { f = ev.faction } catch (_e) {}
        if (f == null || !f.valid || f.id != ::game.localFactionId()) return
        local md = null
        try { md = ev.missionDetails } catch (_e) {}
        local name = ""
        if (md != null) {
            try { name = md.missionName } catch (_e) {}
        }
        local level = -1
        try { level = ev.missionSuccessLevel } catch (_e) {}
        local st = gstate()
        st.entries.append({ turn = c.turnNumber, name = (name != "" ? name : "a mission"), level = successLabel(level) })
        while (st.entries.len() > ANNALS_CAP)
            st.entries.remove(0)
        st.unread = st.unread + 1
        println("guild_missions: mission finished - " + name + " (" + successLabel(level) + ")")
    }
    catch (err) {
        println("guild_missions: MissionFinished FAILED - " + err)
    }
})

// The sale: Malta passes to the Order and the Order pays, in the same breath.
// The caller has checked the ground; the pay is still capped at what the Order
// holds, belt and braces.
local function settle(c) {
    local player = null
    try {
        player = c.factionById(::game.localFactionId())
    }
    catch (_e) {}
    if (player == null || !player.valid)
        return false
    local order = rhodes()
    if (order == null)
        return false
    local moved = false
    try {
        moved = malta.changeOwner(order, false)
    }
    catch (_e) {}
    if (!moved) {
        println("guild_missions: malta refused the handover")
        return false
    }
    local pay = REWARD
    if (order.money < pay)
        pay = order.money
    if (pay < 0)
        pay = 0
    order.money = order.money - pay
    player.money = player.money + pay
    if (LOG)
        println("guild_missions: malta sold - " + pay + " florins to " + player.name)
    notice("A gift for the Order",
           "Malta now flies the cross of the Order of St John.\n"
         + "The Hospitallers pay " + pay + " florins into your treasury, with their thanks and their promise of protection for your shipping.")
    return true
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
        local askTurn = counter(c, PREFIX + "askturn")

        // 1. the standing ask resolves on any faction's turn
        if (askTurn > 0) {
            local accepted = counter(c, ASK_EVENT + "_accepted") > 0
            local declined = counter(c, ASK_EVENT + "_declined") > 0
            if (accepted || declined) {
                // the engine's counters are consumed, not left stale for a later ask
                c.setEventCounter(ASK_EVENT + "_accepted", 0)
                c.setEventCounter(ASK_EVENT + "_declined", 0)
                c.setEventCounter(PREFIX + "askturn", 0)
                c.setEventCounter(PREFIX + "closed", turn)
                if (accepted) {
                    // the ground may have moved under the ask: the player must still
                    // hold Malta and the Order must still stand
                    local player = null
                    try { player = c.factionById(::game.localFactionId()) } catch (_e) {}
                    local still = (owner != null && owner.valid && player != null
                                   && owner.id == player.id && rhodes() != null)
                    if (!still || !settle(c))
                        println("guild_missions: the ask was accepted, but the ground moved - no sale")
                }
                else if (LOG) {
                    println("guild_missions: the ask declined; it will be made again in time")
                }
            }
            else if (turn - askTurn >= PATIENCE) {
                c.setEventCounter(PREFIX + "askturn", 0)
                c.setEventCounter(PREFIX + "closed", turn)
                if (LOG)
                    println("guild_missions: the ask lapsed unanswered; it will be made again in time")
            }
        }

        // 2. the ask: only on the local (human) faction's own turn
        if (askTurn > 0)
            return
        if (f.id != ::game.localFactionId())
            return
        if (owner == null || !owner.valid || owner.id != f.id)
            return
        if (turn < MIN_TURN)
            return
        if (turn - counter(c, PREFIX + "closed") < OFFER_EVERY)
            return
        if (counter(c, POPUPS_OFF) > 0)
            return                      // no asks while popups are off; never a forced sale
        local order = rhodes()
        if (order == null)
            return
        if (order.money < REWARD)
            return                      // the Order asks only when she can pay in full

        c.setEventCounter(PREFIX + "askturn", turn)
        if (LOG)
            println("guild_missions: rhodes asks " + REWARD + " for malta (turn " + turn + ")")
        c.raiseEvent(ASK_EVENT, "An offer from Rhodes",
           "The Knights Hospitaller have long counted Malta among the islands that guard Christendom's sea.\n"
         + "The Order offers " + REWARD + " florins for the island, paid into your treasury the moment the cross of St John is raised over its walls.\n"
         + "Will you sell?",
           true, -1, -1, [f.id])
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
        println("guild_missions: malta owner " + o + ", ask raised turn " + (c != null ? counter(c, PREFIX + "askturn") : "?")
            + ", last closed turn " + (c != null ? counter(c, PREFIX + "closed") : "?")
            + ", current turn " + (c != null ? c.turnNumber : "?"))
    },
    reset = function() {
        local c = ::game.campaign()
        if (c != null) {
            c.setEventCounter(PREFIX + "askturn", 0)
            c.setEventCounter(PREFIX + "closed", 0)
        }
        println("guild_missions: ask state reset")
    }
}

// ---- the guild icon (2026-12-12) -------------------------------------------------------------------
//
// ::uiTools (ui/tools.nut) calls frame() every frame; null hides icon and panel. The icon
// sits on the faction summary scroll, left of the Turkoman ledger seal, and shows the
// ongoing mission count, the standing Rhodes ask and the recent outcomes, newest first.
// The engine exposes missionCount only - the NAMES of ongoing missions need the prepared
// engine accessor (SqFaction mission reader) before the panel can list them.

const MISSIONS_SCROLL = "faction_summary_scroll"
const MISSIONS_PAGE = 4

local function seasonLabel(turn) {
    local seasons = ["summer", "autumn", "winter", "spring"]
    return seasons[turn % 4] + " " + (1448 + turn / 4)
}

local MissionsCtl = {
    open = false
    page = 0        // 0 = the newest outcomes

    function frame() {
        local c = null
        try { c = ::game.campaign() } catch (_e) {}
        if (c == null || c.turnNumber < 0) return null
        local scroll = null
        try {
            local e = ::ui.element(MISSIONS_SCROLL)
            if (e != null && e.valid) scroll = e
        }
        catch (_e) {}
        if (scroll == null) return null
        local st = gstate()
        local player = null
        try { player = c.factionById(::game.localFactionId()) } catch (_e) {}
        local ongoing = 0
        if (player != null && player.valid) {
            try { ongoing = player.missionCount } catch (_e) {}
        }
        local askPending = counter(c, PREFIX + "askturn") > 0
        local n = st.entries.len()
        local pages = n == 0 ? 1 : (n + MISSIONS_PAGE - 1) / MISSIONS_PAGE
        if (this.page >= pages) this.page = pages - 1
        if (this.page < 0) this.page = 0
        local from = n - 1 - this.page * MISSIONS_PAGE
        local entries = []
        for (local i = from; i > from - MISSIONS_PAGE && i >= 0; i--)
            entries.append({ label = seasonLabel(st.entries[i].turn), title = st.entries[i].name,
                            body = "The mission was " + st.entries[i].level + "." })
        return {
            key = (this.open ? "open" : "shut") + "|" + st.unread + "|" + n + "|" + this.page +
                  "|" + ongoing + "|" + (askPending ? 1 : 0) +
                  "|" + scroll.screenX + "," + scroll.screenY + "," + scroll.screenWidth + "," + scroll.screenHeight,
            sx = scroll.screenX, sy = scroll.screenY, sw = scroll.screenWidth, sh = scroll.screenHeight,
            unread = st.unread,
            open = this.open,
            page = this.page, pages = pages,
            ongoing = ongoing,
            askPending = askPending,
            reward = REWARD,
            entries = entries
        }
    }

    function toggle() {
        this.open = !this.open
        this.page = 0
        if (this.open)
            gstate().unread = 0
    }

    function turnPage(d) {
        this.page = this.page + d
    }
}

if (!("uiTools" in getroottable()))
    ::uiTools <- {}
::uiTools.guildMissions <- { module = "ui.missions_icon", ctl = MissionsCtl }

try {
    require("game.ui").hud.keepScene(true)
}
catch (e) {
    println("guild_missions: the ui scene could not be kept - " + e)
}

println("guild_missions: module ready (rhodes donation as a yes/no ask; native missions in descr_missions.txt)")
