// Population transplant - controller and rules.
//
// Front-end: script/ui/transplant_toolbar.nut, a small bar at the bottom of the Rosters scroll on its
// Settlements tab. Select one of your cities in the list, then:
//   green arrow (up)   - bring MOVE people INTO the selected city; then pick the city they come from
//   red arrow (down)   - send MOVE people OUT of the selected city; then pick the city they go to
// "Pick" is selecting another of your settlements, in the list or on the map. Pressing the lit arrow
// again cancels; closing the scroll or leaving the Settlements tab cancels too.
//
// Rules: both cities yours and not under siege; a city sends settlers at most once per turn
// (receiving is unlimited); the sender cannot drop below its level's population floor. Both get
// turmoil; the receiving region's religion is blended by headcount.
//
// The once-per-turn record is kept in event counters (transplant_gave_<settlement>), which the
// engine writes into the save - reloading a save does not reset it.
//
// No wall clock: the datetime module is broken in the 2026-12-03 build (the stdlib logging wrapper
// calls its name string instead of the function: "attempt to call 'string'"), and the status line
// does not need it - it counts frames.

// ---- tuning -------------------------------------------------------------------------------------
const MOVE = 500             // people per transplant
const TURMOIL_SOURCE = 5     // add_settlement_turmoil turns added to the emptied city
const TURMOIL_DEST = 10      // ... and to the receiving one
const MIX_RELIGION = true    // blend the receiving region's religion by headcount
const RESELECT = true        // after a transfer, re-select the city the arrow was pressed for
const STATUS_FRAMES = 240    // how long a result or refusal stays up with nothing armed (~4 s)
const COUNTER_PREFIX = "transplant_gave_"

// ---- native elements the toolbar anchors to -----------------------------------------------------
const ROSTER_SCROLL = "combined_listview_scroll"
const FIRST_TAB = "combined_scroll_armies_tab"
const SETTLEMENTS_TAB = "combined_scroll_settlements_tab"
const LAST_TAB = "combined_scroll_agents_tab"

local Transplant = class {
    MOVE = MOVE

    mode = null          // null, "in" or "out"
    anchor = null        // Settlement the lit arrow was pressed for
    lastSelected = null  // internal name of the settlement selected last frame
    status = ""
    statusLeft = 0       // frames the status stays up once nothing is armed

    // ---- rules ----------------------------------------------------------------------------------
    function turnNow() {
        return ::game.campaign().turnNumber
    }

    function gaveThisTurn(s) {
        local v = ::game.eventCounter(COUNTER_PREFIX + s.name)
        return v != null && v == this.turnNow() + 1
    }

    function markGave(s) {
        ::game.setEventCounter(COUNTER_PREFIX + s.name, this.turnNow() + 1)
    }

    function isOwn(s) {
        if (s == null || !s.valid)
            return false
        local owner = s.owner
        return owner != null && owner.id == ::game.localFactionId()
    }

    // Why `dst` cannot receive people right now, or null.
    function receiveProblem(dst) {
        if (!this.isOwn(dst))
            return "Select one of your cities first."
        if (dst.siegeCount > 0)
            return dst.displayName + " is under siege."
        return null
    }

    // Why `src` cannot send people right now, or null.
    function sendProblem(src) {
        if (!this.isOwn(src))
            return "Select one of your cities first."
        if (src.siegeCount > 0)
            return src.displayName + " is under siege."
        if (this.gaveThisTurn(src))
            return src.displayName + " has already sent settlers this turn."
        if (src.population - MOVE < src.populationMin)
            return src.displayName + " cannot spare " + MOVE + " people (population "
                 + src.population + ", floor " + src.populationMin + ")."
        return null
    }

    // setReligion sets one slot and rescales the rest, so a whole histogram is written in
    // stick-breaking order: slot 1 to 1.0, then slot k to t_k / (t_1 + .. + t_k). Each later write
    // scales the earlier slots by (1 - w); the factors multiply out so every slot lands on target.
    function writeHistogram(s, target) {
        local slots = []
        local sum = 0.0
        foreach (i, v in target) {
            if (v > 0.00001) {
                slots.append(i)
                sum += v
            }
        }
        if (slots.len() == 0)
            return
        local acc = 0.0
        foreach (k, i in slots) {
            local v = target[i] / sum
            acc += v
            s.setReligion(i, k == 0 ? 1.0 : v / acc)
        }
    }

    // The destination becomes the headcount-weighted mix of both; the source keeps its shares.
    function mixReligion(src, dst, moved, dstBefore) {
        local n = ::game.religionCount()
        local total = (dstBefore + moved).tofloat()
        local target = []
        for (local i = 0; i < n; i++) {
            local a = dst.religion(i) ?? 0.0
            local b = src.religion(i) ?? 0.0
            target.append((a * dstBefore + b * moved) / total)
        }
        this.writeHistogram(dst, target)
    }

    function transplant(src, dst) {
        if (src.name == dst.name) {
            this.say("Pick a different city.")
            return false
        }
        local problem = this.sendProblem(src) ?? this.receiveProblem(dst)
        if (problem != null) {
            this.say(problem)
            return false
        }
        try {
            local dstBefore = dst.population
            this.markGave(src)       // first, so a failure below cannot leave the sender reusable
            if (MIX_RELIGION)
                this.mixReligion(src, dst, MOVE, dstBefore)   // reads src shares before anyone moves
            src.population = src.population - MOVE
            dst.population = dstBefore + MOVE
            src.turmoil = src.turmoil + TURMOIL_SOURCE
            dst.turmoil = dst.turmoil + TURMOIL_DEST
            this.say(MOVE + " people moved from " + src.displayName + " to " + dst.displayName + ".")
            println("transplant: " + src.name + " -> " + dst.name + ", " + MOVE
                    + "; dest now " + dst.population)
            return true
        }
        catch (e) {
            this.say("Transplant failed: " + e)
            println("transplant: FAILED " + e)
            return false
        }
    }

    // ---- status line ----------------------------------------------------------------------------
    function say(text) {
        this.status = text
        this.statusLeft = STATUS_FRAMES
    }

    // ---- arming ---------------------------------------------------------------------------------
    function cancel() {
        this.mode = null
        this.anchor = null
    }

    // An arrow was clicked. The city it acts on is the selected one (or the anchor while armed).
    function pressArrow(mode) {
        if (this.mode == mode) {
            this.cancel()
            this.say("Cancelled.")
            return
        }
        local sel = ::ui.cardManager().selectedSettlement
        if (this.mode != null)
            sel = this.anchor        // switching arrows keeps the same city
        local problem = mode == "in" ? this.receiveProblem(sel) : this.sendProblem(sel)
        if (problem != null) {
            this.say(problem)
            return
        }
        this.mode = mode
        this.anchor = sel
        this.lastSelected = sel.name
        this.say(mode == "in" ? "Select the city the settlers come from (list or map)."
                              : "Select the city the settlers go to (list or map).")
    }

    // While an arrow is lit, the next own settlement that becomes selected is the other end.
    function watchSelection() {
        local sel = ::ui.cardManager().selectedSettlement
        local name = (sel != null && sel.valid) ? sel.name : null
        local changed = name != this.lastSelected
        this.lastSelected = name
        if (this.mode == null || !changed || name == null || !this.isOwn(sel))
            return
        if (this.anchor == null || !this.anchor.valid) {
            this.cancel()
            return
        }
        if (name == this.anchor.name)
            return

        local anchor = this.anchor
        local ok = this.mode == "in" ? this.transplant(sel, anchor) : this.transplant(anchor, sel)
        if (!ok)
            return               // stay armed: pick another city
        this.cancel()
        if (RESELECT) {
            try {
                ::ui.cardManager().selectedSettlement = anchor
                this.lastSelected = anchor.name
            }
            catch (_e) {}
        }
    }

    // ---- native anchors -------------------------------------------------------------------------
    function element(name) {
        local e = ::ui.element(name)
        return (e != null && e.valid) ? e : null
    }

    function tabSelected(name) {
        local e = this.element(name)
        if (e == null)
            return null
        try {
            return e.selected
        }
        catch (_e) {
            return null
        }
    }

    // The roster scroll is open on its Settlements tab. A build whose tabs do not report the
    // selected flag cannot tell the tabs apart; the bar then shows on every tab.
    function rosterOnSettlements() {
        if (this.element(ROSTER_SCROLL) == null)
            return false
        local flags = [this.tabSelected(FIRST_TAB), this.tabSelected(SETTLEMENTS_TAB),
                       this.tabSelected(LAST_TAB)]
        local any = flags[0] == true || flags[1] == true || flags[2] == true
        return any ? flags[1] == true : true
    }

    // ---- per frame, called by the toolbar view --------------------------------------------------
    // Everything the toolbar draws, or null when it is hidden. `key` changes whenever anything
    // visible does, so the view rebuilds only then.
    function frame() {
        if (!::stratMap.isLoaded()) {
            this.cancel()
            return null
        }
        if (this.mode == null && this.statusLeft > 0) {
            this.statusLeft--
            if (this.statusLeft == 0)
                this.status = ""
        }
        local onRoster = this.rosterOnSettlements()
        if (!onRoster) {
            if (this.mode != null)
                this.cancel()
            this.lastSelected = null
            return null
        }
        this.watchSelection()

        local scroll = this.element(ROSTER_SCROLL)
        local tab = this.element(FIRST_TAB)
        if (scroll == null || tab == null)
            return null

        local sel = this.mode != null ? this.anchor : ::ui.cardManager().selectedSettlement
        local own = this.isOwn(sel)
        local city = own ? sel.displayName : "the selected city"

        local inLit = this.mode == "in"
        local outLit = this.mode == "out"
        local inProblem = inLit ? null : this.receiveProblem(sel)
        local outProblem = outLit ? null : this.sendProblem(sel)
        local inTip = inLit ? "Now select the city the settlers come from.\nClick again to cancel."
                            : "Bring " + MOVE + " settlers to " + city
        local outTip = outLit ? "Now select the city the settlers go to.\nClick again to cancel."
                              : "Send " + MOVE + " settlers away from " + city
        local line = this.status != "" ? this.status
                   : (own ? "Settlers: " + sel.displayName : "Settlers: select a city")

        local st = {
            tabX = tab.screenX, scrollY = scroll.screenY, scrollH = scroll.screenHeight,
            inLit = inLit, inProblem = inProblem, inTip = inTip,
            outLit = outLit, outProblem = outProblem, outTip = outTip,
            line = line, lineMuted = this.status == ""
        }
        st.key <- st.tabX + "," + st.scrollY + "," + st.scrollH + "|" + inLit + "|" + outLit + "|"
                + inProblem + "|" + outProblem + "|" + line
        return st
    }
}

local transplant = Transplant()
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.transplant <- transplant       // console handle

// ---- the view -----------------------------------------------------------------------------------
// ui/tools.nut builds the overlay from ::uiTools; in the classic UI its daRg scene runs only while a
// script keeps it (hud.keepScene). The old map button ("transplantRoster"/"transplant" keys) is gone.
if (!("uiTools" in getroottable()))
    ::uiTools <- {}
if ("transplantRoster" in ::uiTools)
    ::uiTools.$rawdelete("transplantRoster")
::uiTools.transplant <- { module = "ui.transplant_toolbar", ctl = transplant }

try {
    require("game.ui").hud.keepScene(true)
}
catch (e) {
    println("transplant: overlay scene could not be kept - " + e)
}

// A loaded save, a return from battle or a closed campaign must not inherit a lit arrow.
::events.on("campaignMapLoaded", @(...) transplant.cancel())
::events.on("unloadCampaign", @(...) transplant.cancel())

println("transplant: ready")
