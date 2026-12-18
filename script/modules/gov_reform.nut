// Government integration buttons (Paul's rulings, 12 Dec 2026).
//
// Centralization of an independent government is scripted-only now: no regime level upgrades into
// the resident tier in the scroll any more (all ten EDB edges are commented out - only the state
// ladder gov_basic -> gov_resident keeps a scroll path, and a governor must sit). Three circles
// ride the government building's own details card instead, on the left, centred on the card's
// big building picture and flush on the picture's bottom border - drawn ONLY while that card is
// open, be it opened from the settlement panel or by a bare right-click (Paul, 12 Dec 2026
// evening), and
// only on a terminal branch of the government trees (the branch fully
// built, nothing left to construct in the chain; Paul, 12 Dec 2026) - one move each, all
// landing on the same tier, all charging the EDB cost of gov_resident:
//
//   Reform          the existing move: the ruler's Authority >= 6 (Management for the republics
//                   and signorie), 4 turns of turmoil.
//   Subjugate       no ruler's virtue is asked - the charter is revoked outright. The turmoil is
//                   harsher: 8 turns, 12 on a patrimony.
//   Reassert power  the same move as the Reform, but a different gate: the ruler's Chivalry >= 6 -
//                   the beloved king folds the seat back into the crown by grace, not by iron.
//                   4 turns of turmoil.
//
// A retained patrimony seat (lord/bey/march/prelate retain, the two commanderies - a variant of
// patrimony, item 79) is the hardest to pull off: both stat gates rise by 3, and the subjugation
// turmoil rises to 12 turns. The chips are drawn whether a move can pass or not - the tooltip
// always explains itself, with the ruler's actual attribute against the threshold, the empty
// purse, or the busy queue.
//
// Player: clicking a chip opens a small confirm box whose text is the chip's own (the move costs
// money and disorders the city; it must not fire on a stray click). Confirm applies it at once:
// the level is written directly and Settlement.turmoil is set - the engine's own unrest counter,
// -5% public order per remaining turn, one less each round.
//
// AI: the mirrored Reform only, one settlement per turn, on FactionTurnStart - an AI ruler
// strong enough reforms one city, pays the same cost, suffers the same turmoil, and respects the
// raised patrimony threshold. The AI never subjugates or reasserts: those are a ruler's choices.
//
// The view is ui/gov_reform.nut (registered through ::uiTools, like the regime panel).
// Lives at <mod>/script/modules/gov_reform.nut.

const GOV = "government"
const CARD = "building_info_scroll"
// 2026-12-12 the fallback card slot, 1080p physical pixels - used only when the live anchor
// (the biggest child of the building details scroll, see frame()) cannot be walked; the live
// card rect measured on 1920x1080 is x 82, y 46, 795 x 700. Nudge these only as a fallback.
const CARD_X = 82
const CARD_Y = 46
const CARD_W = 795
const CARD_H = 700
// 2026-12-12 evening round 3: the row rides the BUILDING PICTURE's bottom border, not the card's
// (Paul: "supposed to be on the bottom border of the building image"). The picture is the biggest
// child of the card; live rect measured on 1920x1080: x 198, y 82, 562 x 344 (bottom edge y 426).
const IMG_X = 198
const IMG_Y = 82
const IMG_W = 562
const IMG_H = 344
// 2026-12-12 evening round 4: the row does NOT straddle the picture's own bottom edge - Paul's
// arrow points at the band UNDER the card's picture block: the full-width 2px rule under the
// picture (live [82,435 795x2] on 1920x1080, bottom edge y 437), then a 48px band of parchment,
// then the first text line (ink at y 485). The row rides flush UNDER that rule, filling the band.
// The 11 is the engine's own gap from the picture's bottom edge (426) to the rule's bottom (437);
// it is the fallback only - the rule is walked live, see frame().
const RULE_GAP = 11
const TARGET = "gov_resident"   // the centralized tier every move imposes
const NEED = 6                  // Reform: the leader attribute threshold (Authority/Management)
const NEED_CHIVALRY = 6         // Reassert power: the same bar, a different currency
const PATRIMONY_NEED = 3         // added to both stat gates on a retained seat
const TURMOIL_REFORM = 4         // Paul's ruling: a year of unrest, -5% order per remaining turn
const TURMOIL_SUBJUGATE = 8      // the subjugation is a raw imposition
const TURMOIL_SUBJUGATE_PATRIMONY = 12  // and the worst on a patrimony
const AI_RESERVE = 3             // an AI reformer keeps this many times the cost in the treasury

// republics and signorie measure their ruler in Management (same table as rural_decay)
local MANAGEMENT_FACTIONS = { venice = 1, genoa = 1, ragusa = 1, florence = 1, siena = 1, milan = 1, ferrara = 1, papal_states = 1 }

// the retained seats: the hardest to integrate (Paul: "even patrimony, though this should be the
// hardest to pull off"). The commanderies are a variant of patrimony (item 79).
local PATRIMONY = { lord_retain = 1, bey_retain = 1, march_retain = 1, order_commandery = 1, order_grand_commandery = 1 } // 2026-12-18 prelate_retain cut (Paul, Item 107)

// 2026-12-12 Paul: the circles appear only on TERMINAL branches of the government trees - a seat
// whose branch is fully built, with no further EDB upgrade edge out of it. Derived from the live
// upgrade edges of the government chain (12 Dec 2026): charter_free_town, covenant_council,
// assize_burgesses, the four retains, order_grand_commandery, sworn_capitoli. A mid-tree
// government (gov_basic, sworn_commune, order_commandery...) must first grow its branch out;
// gov_core is terminal too but sits past the resident tier and never applies. IF THE TREES ARE
// RE-EDGED IN THE EDB, this set must be re-derived (the buildings API exposes no upgrade list).
// 2026-12-15 franchise fold (Paul): covenant_council and assize_burgesses are RETIRED levels (non-existent
// gate) but stay in this set - old-save towns still standing on them keep their integration chips. The royal
// town first tried an EDB edge gov_resident -> charter_free_town; the parser rejected it the same day (an
// upgrade target must sit ABOVE its source level in the levels list, and the order is frozen for old-save
// index stability - boot CTD, EDB line 8079). RULING (Paul, same day): the resident officer t2 is a FORK -
// either the state ladder or the free royal town - so a NEW level royal_town was appended AFTER gov_core
// (index 17, index-safe) with charter's gate and capabilities mirrored verbatim, and the legal scroll edge
// gov_resident -> royal_town carries the fork; charter_free_town stays the legacy level for the 26
// descr_strat pre-placements and old saves. royal_town sits past the resident tier, so reformable() below
// never offers integration chips on it (the same state-branch doctrine as gov_resident itself).
local TERMINAL = { charter_free_town = 1, covenant_council = 1, assize_burgesses = 1,
                   lord_retain = 1, bey_retain = 1, march_retain = 1,  // 2026-12-18 prelate_retain cut
                   order_grand_commandery = 1, sworn_capitoli = 1 }

// the moves, in draw order
local ACTIONS = ["reform", "subjugate", "reassert"]
local function actionCaption(id) {
    if (id == "reassert")
        return "Reassert power"
    if (id == "subjugate")
        return "Subjugate"
    return "Reform"
}

// the letter inside each circle; the tooltip carries the full name
local function actionLetter(id) {
    if (id == "reassert")
        return "P"
    if (id == "subjugate")
        return "S"
    return "R"
}

// ---- building database lookups (cached) -----------------------------------------------------------
local types = {}
local levelIdx = {}        // level name -> [chain, index]
local function chainType(name) {
    if (!(name in types)) {
        types[name] <- ::buildings.byName(name)
        local bt = types[name]
        if (bt != null)
            for (local i = 0; i < ::buildings.levelCount(bt); i++)
                levelIdx[::buildings.levelName(::buildings.level(bt, i))] <- [name, i]
    }
    return types[name]
}
chainType(GOV)

local function levelOf(name) {
    if (!(name in levelIdx))
        return null
    local e = levelIdx[name]
    return ::buildings.level(types[e[0]], e[1])
}

// the EDB cost of the target tier; a constant fallback for a lookups failure
local function cost() {
    local lv = levelOf(TARGET)
    if (lv == null)
        return 1500
    try {
        local c = ::buildings.levelCost(lv)
        if (c != null && c > 0)
            return c
    }
    catch (_e) {}
    return 1500
}

local function bigEnough(s) {
    local lv = levelOf(TARGET)
    if (lv == null)
        return false
    try {
        return s.level >= ::buildings.levelMinSettlement(lv)
    }
    catch (_e) {
        return false
    }
}

// kind: 0 name (faction -> culture -> generic text keys)
local function levelNameOf(name, s) {
    local lv = levelOf(name)
    if (lv == null)
        return name
    try {
        local t = ::buildings.levelText(lv, s.owner.id, 0)
        if (t != null && t != "")
            return t
    }
    catch (_e) {}
    return name
}

// True while the chain has an item in the construction queue (rural_decay's rule: a level write
// under a queued item of the same chain leaves the queue pointing at the old building, which the
// engine and the AI builder then reject - settlement_construction.cpp 2421).
local function queued(s, chain) {
    for (local i = 0; i < s.constructionQueueCount; i++) {
        local q = s.queuedConstruction(i)
        if (q != null && q.chainName == chain)
            return true
    }
    return false
}

// the ruler's stat in the faction's currency (rural_decay's rulerStat)
local function rulerStat(f) {
    local r = f.leader
    if (r == null)
        return 0
    local v = null
    try {
        v = (f.name in MANAGEMENT_FACTIONS) ? r.management : r.authority
    }
    catch (_e) {}
    return v == null ? 0 : v
}
local function statName(f) {
    return (f.name in MANAGEMENT_FACTIONS) ? "Management" : "Authority"
}

// the ruler's Chivalry - one signed value on the record: positive is chivalry, negative is dread
local function rulerChivalry(f) {
    local r = f.leader
    if (r == null)
        return 0
    local v = null
    try {
        v = r.chivalry
    }
    catch (_e) {}
    return v == null ? 0 : v
}

// the stat gate a move asks of the ruler on a given seat: the base threshold, raised on a patrimony
local function needFor(id, seatLevel) {
    local needBase = id == "reassert" ? NEED_CHIVALRY : NEED
    if (seatLevel in PATRIMONY)
        needBase = needBase + PATRIMONY_NEED
    return needBase
}

// the turmoil a move throws the city into
local function turmoilFor(id, seatLevel) {
    if (id != "subjugate")
        return TURMOIL_REFORM
    return (seatLevel in PATRIMONY) ? TURMOIL_SUBJUGATE_PATRIMONY : TURMOIL_SUBJUGATE
}

// The settlement's government building, when it can still be integrated: present, past the root
// placeholder, below the target tier, and AT THE END OF ITS BRANCH (terminal - no further EDB
// upgrade exists; the circles wait until the tree is grown out). Null when there is nothing to
// integrate. The AI sweep reads the same gate, so it too only reforms a finished branch.
local function reformable(s) {
    local b = s.buildingOfChain(GOV)
    if (b == null || !b.valid)
        return null
    if (b.levelName == "t0")
        return null            // no government yet: that is the regime panel's business
    if (!(TARGET in levelIdx) || !(b.levelName in levelIdx))
        return null
    if (levelIdx[b.levelName][1] >= levelIdx[TARGET][1])
        return null            // already at or past the resident tier
    if (!(b.levelName in TERMINAL))
        return null            // mid-tree: grow the branch out first
    if (!bigEnough(s))
        return null
    return b
}

// ---- the moves themselves ----------------------------------------------------------------------------
local function applyAction(f, s, b, id, why) {
    local c = cost()
    if (queued(s, GOV)) {
        println("gov reform: " + s.name + " skipped (" + why + ") - government chain is queued")
        return false
    }
    if (f.money < c) {
        println("gov reform: " + s.name + " skipped (" + why + ") - cannot afford " + c)
        return false
    }
    local from = b.levelName
    local turns = turmoilFor(id, from)
    f.money = f.money - c
    b.level = levelIdx[TARGET][1]
    // the engine's own unrest counter: -5% public order per remaining turn, one less each round
    local t = s.turmoil
    if (t != null && t > turns)
        turns = t
    s.turmoil = turns
    local verb = "reformed"
    if (id == "subjugate")
        verb = "subjugated"
    else if (id == "reassert")
        verb = "reasserted power over"
    println("gov reform: " + f.name + " " + verb + " " + s.name + " (" + from + " -> " + TARGET
            + ", " + why + ", " + actionCaption(id) + "): cost " + c + ", turmoil " + turns)
    return true
}

// ---- standing orders (2026-12-12, Paul: "a scroll in the top right corner of the building info
// image. Clicking it would cycle between different options. Keeping a given option 'on' would mean
// the choice") --------------------------------------------------------------------------------------
// settlement name -> move id. The player's scroll sets it; the move is carried out at the end of the
// player's turn if it still passes (stat, purse, queue), then the order is spent.
local persistent = require("game.persistent")
local function orders() {
    if (!("govReform" in persistent)) persistent.govReform <- {}
    local t = persistent.govReform
    if (!("orders" in t)) t.orders <- {}
    return t.orders
}

// Can this move pass in this settlement right now? Mirrors frame()'s gate.
local function movePasses(f, s, b, id) {
    if (f.money < cost() || queued(s, GOV))
        return false
    if (id == "subjugate")
        return true
    local stat = id == "reassert" ? rulerChivalry(f) : rulerStat(f)
    return stat >= needFor(id, b.levelName)
}

// ---- the buttons controller -------------------------------------------------------------------------
class GovReform {
    shownFor = null       // the settlement the confirm box belongs to
    pick = ""             // the confirm box is open for this action id ("" = closed)

    function current() {
        // 2026-12-12 the settlement comes from the building details scroll, not the settlement
        // panel: the card must also work on a bare right-click, with no panel open at all
        local bs = null
        try {
            bs = ::ui.buildingScroll()
        }
        catch (_e) {}
        if (bs == null || !bs.valid)
            return null
        local s = null
        try {
            s = bs.settlement
        }
        catch (_e) {}
        if (s == null || !s.valid)
            return null
        if (s.owner == null || s.owner.id != ::game.localFactionId())
            return null
        return s
    }

    // Everything the view draws, or null when hidden. `key` changes when anything visible does.
    function frame() {
        if (!::stratMap.isLoaded())
            return null
        // 2026-12-13 (Paul: the panels "linger briefly in space" after End Turn): hide the
        // moment the turn can no longer be ended - the native scroll is already closing, and the
        // script frame may not tick again until the AI turns are through.
        local turnOpen = true
        try {
            turnOpen = ::ui.canEndTurn()
        }
        catch (_e) {}
        if (!turnOpen)
            return null
        local s = this.current()
        if (s == null) {
            this.shownFor = null
            this.pick = ""
            return null
        }
        if (s.name != this.shownFor) {
            this.shownFor = s.name
            this.pick = ""
        }
        // the regime panel still owes this city its first picks and covers the whole scroll: step aside
        try {
            if ("EX" in getroottable() && "regimeChoice" in ::EX && ::EX.regimeChoice.frame() != null)
                return null
        }
        catch (_e) {}
        local b = reformable(s)
        if (b == null)
            return null
        // 2026-12-12 (Paul, evening round 2): the row is gated on the building details card
        // itself: ui.element(CARD) resolves only while the card is open, be it opened from the
        // settlement panel or by a bare right-click with no panel on screen. The content still
        // has to be THIS settlement's own government seat - a card for any other building or
        // any other settlement hides the row again.
        local e = ::ui.element(CARD)
        if (e == null || !e.valid)
            return null
        local seat = b.levelName
        local bs = null
        try {
            bs = ::ui.buildingScroll()
        }
        catch (_e) {}
        if (bs == null || !bs.valid)
            return null
        local cb = null
        try {
            cb = bs.building
        }
        catch (_e) {}
        if (cb == null || !cb.valid)
            return null
        if (cb.chainName != GOV || cb.levelName != seat)
            return null
        local f = s.owner
        local pat = (seat in PATRIMONY)
        local c = cost()
        local q = queued(s, GOV)
        local chiv = rulerChivalry(f)
        local auth = rulerStat(f)
        local seatName = levelNameOf(seat, s)
        local targetName = levelNameOf(TARGET, s)

        local actions = []
        foreach (id in ACTIONS) {
            local a = null
            local tur = turmoilFor(id, seat)
            if (id == "subjugate") {
                // no ruler's virtue is asked: the purse and the queue are the only obstacles
                local allowed = f.money >= c && !q
                local reason = ""
                if (f.money < c)
                    reason = "The subjugation costs " + c + " florins; the treasury cannot afford it."
                else if (q)
                    reason = "The government chain is in the construction queue here; wait for it to finish."
                local tip = ""
                if (allowed)
                    tip = "Subjugate: revoke the " + seatName + " outright and impose the " + targetName
                            + " by force. No ruler's virtue is asked; the cost is the same.\n"
                            + "Warning: a raw imposition - turmoil for " + tur + " turns (public order about -"
                            + (tur * 5) + "%, fading), the harshest on a retained seat."
                else
                    tip = reason
                a = { id = id, caption = actionCaption(id), letter = actionLetter(id), cost = c, turmoil = tur, patrimony = pat,
                      stat = null, statName = null, need = null,
                      allowed = allowed, tip = tip, key = id + (allowed ? "1" : "0") }
            }
            else {
                local stat = id == "reassert" ? chiv : auth
                local sname = id == "reassert" ? "Chivalry" : statName(f)
                local need = needFor(id, seat)
                local allowed = stat >= need && f.money >= c && !q
                local reason = ""
                if (stat < need) {
                    reason = "Your ruler's " + sname + " is " + stat + ", below the " + need + " needed"
                    if (pat)
                        reason = reason + " on a retained patrimony seat (the bar is raised by " + PATRIMONY_NEED + ")"
                    if (id == "reassert")
                        reason = reason + ": a dreaded or unloved ruler cannot fold this seat back into the crown."
                    else
                        reason = reason + ": the crown is not strong enough to reform this city's government yet."
                }
                else if (f.money < c)
                    reason = "The move costs " + c + " florins; the treasury cannot afford it."
                else if (q)
                    reason = "The government chain is in the construction queue here; wait for it to finish."
                local tip = ""
                if (allowed) {
                    if (id == "reassert")
                        tip = "Reassert power: fold the " + seatName + " back into the crown by your ruler's Chivalry ("
                                + stat + ", needs " + need + ") - the beloved king's grace, not his iron hand. Cost "
                                + c + " florins.\n"
                                + "Warning: the move will throw the city into turmoil and disorder for " + tur
                                + " turns (public order about -" + (tur * 5) + "%, fading)."
                    else
                        tip = "Reform: impose the " + targetName + " on this city by your ruler's own " + sname + " ("
                                + stat + ", needs " + need + "). Cost " + c + " florins.\n"
                                + "Warning: the reform will throw the city into turmoil and disorder for " + tur
                                + " turns (public order about -" + (tur * 5) + "%, fading)."
                }
                else
                    tip = reason
                a = { id = id, caption = actionCaption(id), letter = actionLetter(id), cost = c, turmoil = tur, patrimony = pat,
                      stat = stat, statName = sname, need = need,
                      allowed = allowed, tip = tip, key = id + (allowed ? "1" : "0") + stat }
            }
            actions.append(a)
        }

        // 2026-12-12 live anchor, round 4: two levels deep. The parchment card is the biggest
        // child of the building details scroll (795x700 measured on 1920x1080); the BUILDING
        // PICTURE is the biggest child of the card that is NOT a card-wide strip (562x344) -
        // round 3's plain biggest-child pick grabbed the TEXT BLOCK (795x299 > 562x344) and the
        // row rode the card's bottom again (Paul, round 4: "still wrong"). The row rides flush
        // under the card's picture-block RULE - the full-width ~2px line under the picture
        // (795x2, bottom edge y 437) - in the 48px band between the rule and the first text
        // line, centred on the picture (Paul's arrow, round 4); the confirm box stays centred on
        // the card itself. All rects are walked live, so no 1080p hardcoding; CARD_*/IMG_* are
        // only the fallback if a walk ever fails.
        local card = null
        local best = 0
        local n = 0
        try {
            n = e.childCount
        }
        catch (_e) {}
        for (local i = 0; i < n; i++) {
            local ch = null
            try {
                ch = e.child(i)
            }
            catch (_e) {}
            if (ch == null || !ch.valid)
                continue
            local cw = 0
            local cht = 0
            try {
                cw = ch.screenWidth
                cht = ch.screenHeight
            }
            catch (_e) {}
            if (cw * cht > best) {
                best = cw * cht
                card = ch
            }
        }
        local ax = CARD_X
        local ay = CARD_Y
        local aw = CARD_W
        local ah = CARD_H
        if (card != null) {
            try {
                ax = card.screenX
                ay = card.screenY
                aw = card.screenWidth
                ah = card.screenHeight
            }
            catch (_e) {}
        }
        // the building picture: the biggest child of the card that is NOT a card-wide strip.
        // The title bar, the rule and the text block all span the card's full width (795 on
        // 1080p); the picture is inset (562). Tiny children (rules, spacers) are skipped by the
        // height floor. Round 3 took the plain biggest child - the text block won - do not go back.
        local img = null
        local ibest = 0
        local inn = 0
        try {
            inn = card.childCount
        }
        catch (_e) {}
        for (local i = 0; i < inn; i++) {
            local ch = null
            try {
                ch = card.child(i)
            }
            catch (_e) {}
            if (ch == null || !ch.valid)
                continue
            local cw = 0
            local cht = 0
            try {
                cw = ch.screenWidth
                cht = ch.screenHeight
            }
            catch (_e) {}
            if (cw * cht > ibest && cht >= 24 && cw < aw - 8) {
                ibest = cw * cht
                img = ch
            }
        }
        // the rule under the picture block: the card-wide, ~2px-tall child (795x2 at 1080p),
        // the lowest such line in the card. The row rides flush under it - Paul's arrow points
        // at the band between the rule and the first text line, and that band is exactly one
        // circle tall (48px), so the row fills it.
        local rule = null
        local ruly = 0
        for (local i = 0; i < inn; i++) {
            local ch = null
            try {
                ch = card.child(i)
            }
            catch (_e) {}
            if (ch == null || !ch.valid)
                continue
            local cw = 0
            local cht = 0
            local cy = 0
            try {
                cw = ch.screenWidth
                cht = ch.screenHeight
                cy = ch.screenY
            }
            catch (_e) {}
            if (cht > 0 && cht <= 6 && cw >= aw - 8 && cy + cht > ruly) {
                ruly = cy + cht
                rule = ch
            }
        }
        local ix = IMG_X
        local iy = IMG_Y
        local iw = IMG_W
        local ih = IMG_H
        if (img != null) {
            try {
                ix = img.screenX
                iy = img.screenY
                iw = img.screenWidth
                ih = img.screenHeight
            }
            catch (_e) {}
        }
        // the row's y anchor: flush under the rule (the picture block's bottom line); the
        // fallback is the picture's own bottom edge plus the engine's rule gap
        local ry = iy + ih + RULE_GAP
        if (rule != null && ruly > 0) {
            ry = ruly
        }
        // 2026-12-13 final (Paul: "just have the 3 icons next to each other where normally would
        // be the building destruction panel, at the bottom left of the scroll"): the native
        // destroy_building_button's rect when the engine has one, else the details scroll's own
        // bottom-left corner.
        local sx = ax
        local sy = ay
        local sw = aw
        local sh = ah
        try {
            sx = e.screenX
            sy = e.screenY
            sw = e.screenWidth
            sh = e.screenHeight
        }
        catch (_e) {}
        local dx = sx + 28
        local dy = sy + sh - 74
        local dsz = 0
        local dw = 0
        try {
            local d = ::ui.element("destroy_building_button")
            if (d != null && d.valid && d.screenWidth > 0 && d.screenHeight > 0) {
                dx = d.screenX
                dy = d.screenY
                dsz = d.screenHeight
                dw = d.screenWidth
            }
        }
        catch (_e) {}
        local govCult = "eastern_european"   // 2026-12-13: picks the culture's round button art
        try {
            local ci = s.owner.cultureId
            local CULTS = ["slavic", "southern_european", "northern_european", "mediterranean",
                           "greek", "eastern_european", "middle_eastern", "north_african"]
            if (ci != null && ci >= 0 && ci < CULTS.len())
                govCult = CULTS[ci]
        }
        catch (_e) {}
        local st = {
            sx = sx, sy = sy, sw = sw, sh = sh,      // the details scroll
            dx = dx, dy = dy, dsz = dsz, dw = dw,    // the destroy button's rect (dsz 0 = fallback)
            cult = govCult,
            x = ax, y = ay, w = aw, h = ah,          // the card: the confirm box centres on it
            px = ix,
            py = iy,
            pw = iw,
            ph = ih,                                 // the picture: the row is centred on its width
            ry = ry,                                 // the rule's bottom edge: the row rides flush under it
            city = s.displayName, seat = seatName, target = targetName,
            actions = actions, pick = this.pick,
            order = (s.name in orders()) ? orders()[s.name] : ""
        }
        local key = st.x + "," + st.y + "," + st.w + "," + st.h + "|" + s.name + "|" + this.pick + "|" + st.order
                + "|" + f.money + "|" + chiv + "|" + auth + "|" + st.px + "," + st.py + "," + st.pw + "," + st.ph + "|" + st.ry
                + "|" + dx + "," + dy + "," + dsz + "," + dw + "|" + govCult
        foreach (a in actions)
            key = key + "|" + a.key
        st.key <- key
        return st
    }

    // The corner scroll: no order -> the next move that can pass -> ... -> no order again.
    function cycle() {
        local s = this.current()
        if (s == null)
            return
        local b = reformable(s)
        if (b == null)
            return
        local o = orders()
        local now = (s.name in o) ? o[s.name] : ""
        local seq = [""]
        foreach (id in ACTIONS)
            if (id == now || movePasses(s.owner, s, b, id))
                seq.append(id)
        local i = 0                       // no array.find() in this Squirrel (peters_pence note)
        for (local k = 0; k < seq.len(); k++)
            if (seq[k] == now) {
                i = k
                break
            }
        local next = seq[(i + 1) % seq.len()]
        if (next == "") {
            if (s.name in o)
                o.$rawdelete(s.name)
        }
        else
            o[s.name] <- next
    }

    // 2026-12-13 final: three icons, each its own toggle. A click orders that move for the
    // end of the turn (replacing any other order here); a click on the ordered one clears it.
    // A move that cannot pass now is refused (its icon is greyed and explains why).
    function setOrder(id) {
        local s = this.current()
        if (s == null)
            return
        local b = reformable(s)
        if (b == null)
            return
        local o = orders()
        local now = (s.name in o) ? o[s.name] : ""
        if (now == id) {
            o.$rawdelete(s.name)
            return
        }
        if (movePasses(s.owner, s, b, id))
            o[s.name] <- id
    }

    function begin(id) {
        // open the confirm box; the chips are only drawn when a target exists, but re-check
        local s = this.current()
        if (s != null && reformable(s) != null)
            this.pick = id
    }

    function later() {
        this.pick = ""
    }

    function confirm() {
        local s = this.current()
        local id = this.pick
        this.pick = ""
        if (s == null || id == "")
            return
        local b = reformable(s)
        if (b == null)
            return
        applyAction(s.owner, s, b, id, "the button")
    }
}

local govReform = GovReform()
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.govReform <- govReform

// ---- the player's standing orders, carried out as the turn ends ---------------------------------------
::events.on("FactionTurnEnd", function(e) {
    try {
        local f = e.faction
        if (f == null || !f.isPlayerControlled)
            return
        local o = orders()
        local done = []
        for (local i = 0; i < f.settlementCount; i++) {
            local s = f.settlement(i)
            if (s == null || !s.valid || !(s.name in o))
                continue
            local id = o[s.name]
            done.append(s.name)
            local b = reformable(s)
            if (b == null || !movePasses(f, s, b, id)) {
                println("gov reform: order " + id + " for " + s.name + " lapsed - it no longer passes")
                continue
            }
            applyAction(f, s, b, id, "standing order")
        }
        foreach (n in done)
            o.$rawdelete(n)
    }
    catch (err) {
        println("gov reform: standing orders FAILED - " + err)
    }
})

// ---- AI: the mirrored reform, one city per turn -------------------------------------------------------
::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null || f.name == "slave" || f.isPlayerControlled)
            return
        if (rulerStat(f) < NEED)
            return
        local c = cost()
        if (f.money < c * AI_RESERVE)
            return
        for (local i = 0; i < f.settlementCount; i++) {
            local s = f.settlement(i)
            if (s == null || !s.valid)
                continue
            local t = s.turmoil
            if (t != null && t > 0)
                continue              // already in disorder: let it settle first
            local b = reformable(s)
            if (b == null)
                continue
            if (rulerStat(f) < needFor("reform", b.levelName))
                continue              // a patrimony seat asks more of the ruler than they have
            applyAction(f, s, b, "reform", "AI sweep")
            break                      // one reform per turn, like a ruler's attention
        }
    }
    catch (err) {
        println("gov reform: AI sweep FAILED - " + err)
    }
})

// ---- the view -----------------------------------------------------------------------------------------
if (!("uiTools" in getroottable()))
    ::uiTools <- {}
::uiTools.govReform <- { module = "ui.gov_reform", ctl = govReform }
try {
    require("game.ui").hud.keepScene(true)
}
catch (e) {
    println("gov reform: overlay scene could not be kept - " + e)
}

println("gov reform: ready")
