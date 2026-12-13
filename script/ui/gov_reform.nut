// Integration circles + confirm box over the government building's details card. Controller: modules/gov_reform.nut.
// Registered through ::uiTools; ui/tools.nut calls this with the controller once per scene.
//
// Three circles ride the left of the screen, in the 48px parchment band flush under the rule at
// the bottom of the BUILDING PICTURE block and centred on the picture, ONLY while that card is open about
// the settlement's own government seat (a left click from the settlement panel or a bare
// right-click alike), and
// whenever that government sits at the END of its tree branch (the controller gates
// that): Reform (R), Subjugate (S), Reassert power (P). Each tooltip is the whole story: can
// (with the price and the turmoil warning) or cannot (the ruler's actual attribute against the
// threshold, the empty purse, the busy queue - the button always explains itself). Clicking
// opens a confirm box, centred on the card, whose text is the circle's own; Confirm applies it at once.

let { px, text, flex, Behaviors, Watched, hud, Picture } = require("ui.lib")

// Placement, 1080p pixels; nudge these if the circles foul the scroll's own chrome.
const CIRCLE = 48          // button diameter
const CIRCLE_GAP = 12      // between the circles
const CARD_GAP = 0         // 2026-12-12 round 4: flush under the picture block's rule (Paul's arrow)
const CHIP_W = 140         // the confirm box's own Confirm/Later chips
const BOX_W = 520
const BOX_H = 340

let rgb = @(r, g, b) 0xFF000000 | (r << 16) | (g << 8) | b
let INK = rgb(40, 28, 16)
let MUTED = rgb(110, 90, 62)
let FRAME = rgb(58, 40, 22)
let GILT = rgb(184, 150, 84)
let PAPER = rgb(226, 210, 172)
let CHIP = rgb(206, 186, 140)
let CHIP_HOT = rgb(232, 214, 160)
let CHIP_ON = rgb(120, 150, 70)
let CHIP_OFF = rgb(150, 132, 100)

let label = @(str, size, color) text(str, {
  fontSize = px(size)
  color = color
  fontFx = FFT_NONE
})

// A chip; `on` = the picked look, `dim` = the not-allowed look (still hoverable, so the tooltip
// can explain why the move cannot pass - Paul's ruling: the button always explains itself).
function chip(caption, tip, on, onClick, dim = false) {
  let sf = Watched(0)
  return @() {
    watch = sf
    rendObj = ROBJ_BOX
    size = [SIZE_TO_CONTENT, px(30)]
    minWidth = px(CHIP_W)
    padding = [0, px(12)]
    fillColor = on ? CHIP_ON : dim ? CHIP_OFF : (sf.get() & S_HOVER) ? CHIP_HOT : CHIP
    borderColor = FRAME
    borderWidth = px(1)
    borderRadius = px(3)
    behavior = Behaviors.Button
    onElemState = @(s) sf.set(s)
    onClick = function(_evt) {
      hud.tooltip("")
      try {
        onClick()
      }
      catch (e) {
        println("gov reform panel: " + e)
      }
    }
    onHover = @(h) hud.tooltip(h ? tip : "")
    halign = ALIGN_CENTER
    valign = ALIGN_CENTER
    children = label(caption, 15, INK)
  }
}

// A circle button; `on` = the picked look, `dim` = the not-allowed look (still hoverable, so the
// tooltip can explain why the move cannot pass - Paul's ruling: the button always explains
// itself). The letter inside is the move's initial; the tooltip carries the full name.
function circle(letter, tip, on, onClick, dim = false) {
  let sf = Watched(0)
  return @() {
    watch = sf
    rendObj = ROBJ_BOX
    size = [px(CIRCLE), px(CIRCLE)]
    fillColor = on ? CHIP_ON : dim ? CHIP_OFF : (sf.get() & S_HOVER) ? CHIP_HOT : CHIP
    borderColor = FRAME
    borderWidth = px(2)
    borderRadius = px(CIRCLE / 2)
    behavior = Behaviors.Button
    onElemState = @(s) sf.set(s)
    onClick = function(_evt) {
      hud.tooltip("")
      try {
        onClick()
      }
      catch (e) {
        println("gov reform panel: " + e)
      }
    }
    onHover = @(h) hud.tooltip(h ? tip : "")
    halign = ALIGN_CENTER
    valign = ALIGN_CENTER
    children = label(letter, 22, INK)
  }
}

// 2026-12-12 (Paul: the reform/subjugation buttons in the game's own round-button language):
// painted round buttons on the game's iron ring - Reform = charter with seal, Subjugate = the
// homage hands (the game's own diplomacy art), Reassert power = crown. Hover = yellow ring; a
// move that cannot pass is darkened and still explains itself. Unknown ids keep the letter circle.
const BTN = 56
let ART = {
  reform = "ui_hd/tsardoms/gov_btn_reform.png"
  subjugate = "ui_hd/tsardoms/gov_btn_subjugate.png"
  reassert = "ui_hd/tsardoms/gov_btn_reassert.png"
}
let ART_BY_LETTER = { R = "reform", S = "subjugate", P = "reassert" }

function roundButton(art, tip, onClick, dim, on = false) {
  let sf = Watched(0)
  return @() {
    watch = sf
    size = [px(BTN), px(BTN)]
    rendObj = ROBJ_BOX
    fillColor = 0x00000000
    borderColor = (on || (!dim && (sf.get() & S_HOVER))) ? rgb(232, 200, 96) : 0x00000000
    borderWidth = on ? px(3) : px(2)
    borderRadius = px(BTN / 2)
    behavior = Behaviors.Button
    onElemState = @(s) sf.set(s)
    onClick = function(_evt) {
      hud.tooltip("")
      try {
        onClick()
      }
      catch (e) {
        println("gov reform panel: " + e)
      }
    }
    onHover = @(h) hud.tooltip(h ? tip : "")
    children = {
      rendObj = ROBJ_IMAGE
      image = Picture(art)
      size = flex()
      keepAspect = KEEP_ASPECT_FIT
      color = dim ? 0xFF6E6A64 : (on || (sf.get() & S_HOVER)) ? 0xFFFFFFFF : 0xFFE4E4E4
    }
  }
}

// One integration button, bound to its action id through the call frame so each closure owns its own.
// `after` runs once the move is picked (closes the popup).
function actionCircle(ctl, a, after = null) {
  let id = a.id
  let tip = a.tip
  let dim = !a.allowed
  let letter = a.letter
  let go = function() {
    ctl.begin(id)
    if (after != null)
      after()
  }
  local key = (id in ART) ? id : (letter in ART_BY_LETTER) ? ART_BY_LETTER[letter] : null
  if (key != null)
    return roundButton(ART[key], tip, go, dim)
  return circle(letter, tip, false, go, dim)
}

// 2026-12-12 (Paul: "just a simple round icon which popups 3 choice icons with 3 types of
// coercion"): one toggle on the picture rule - crossed sword and sceptre - opens a small dark
// strip above it holding the three move buttons; a pick (or a second click) folds it again.
let COERCE = "ui_hd/tsardoms/gov_btn_coerce.png"
const POP_PAD = 6
const POP_GAP = 8          // between the strip and the toggle

// 2026-12-12 (Paul: "you didnt redesign the confirmation box. maybe it should be just a one button
// with arrows"): the toggle + popup + confirm box are replaced by ONE framed box on the picture
// rule - [steel arrow] [the move's round button] [steel arrow]. The arrows cycle Reform /
// Subjugate / Reassert; the button's tooltip is the move's whole story (cost, turmoil, or why it
// cannot pass) and one click on a live button applies it. No confirm box.
const ARROW_W = 44
const ARROW_H = 40
const ARROW_GAP = 8
const BOX_PAD = 5
let ARROW_L = "ui_hd/tsardoms/band_arrow_l.png"
let ARROW_R = "ui_hd/tsardoms/band_arrow_r.png"
let BOX_FILL = rgb(214, 198, 160)

// 2026-12-13 final: the three icons on the destroy-panel spot
const ICON = 44
const ICON_GAP = 6
// 2026-12-12 round 3: the corner scroll (see the overlay)
const SCROLL = 64          // the scroll button, art 72x72
const SCROLL_INSET = 10    // from the picture's top-right corner
const BADGE = 34           // the ordered move's round badge on the scroll
let SCROLL_ART = "ui_hd/tsardoms/gov_scroll.png"
// 2026-12-12 round 4 (Paul: "You have a scroll, if you click it changes state to fist(coercion) or a
// crown. If you cant use it its grayed out"): the corner icon IS the move - scroll = Reform,
// fist = Subjugate, crown = Reassert power; no order = the scroll, muted and unringed.
let ORDER_ART = {
  reform = "ui_hd/tsardoms/gov_scroll.png"
  subjugate = "ui_hd/tsardoms/gov_fist.png"
  reassert = "ui_hd/tsardoms/gov_crown.png"
}

function arrow(art, tip, onClick) {
  let sf = Watched(0)
  return @() {
    watch = sf
    rendObj = ROBJ_IMAGE
    image = Picture(art)
    size = [px(ARROW_W), px(ARROW_H)]
    keepAspect = KEEP_ASPECT_FIT
    color = (sf.get() & S_HOVER) ? 0xFFFFFFFF : 0xFFD8D8D8
    behavior = Behaviors.Button
    onElemState = @(s) sf.set(s)
    onHover = @(h) hud.tooltip(h ? tip : "")
    onClick = function(_evt) {
      try {
        onClick()
      }
      catch (e) {
        println("gov reform panel: " + e)
      }
    }
  }
}

// The picked action, by id; null when the box is closed or the id went stale.
function findAction(actions, id) {
  foreach (a in actions)
    if (a.id == id)
      return a
  return null
}

return function(ctl) {
  let state = Watched(null)
  let open = Watched(false)
  let cur = Watched(-1)            // the move shown on the button; -1 = pick the first live one
  let scrollState = Watched(0)     // 2026-12-12 round 3: hover state of the corner scroll
  local lastKey = ""
  local openCity = ""

  let frameSync = {
    behavior = Behaviors.RtPropUpdate
    update = function() {
      local st = null
      try {
        st = ctl.frame()
      }
      catch (e) {
        println("gov reform panel: " + e)
      }
      let key = st == null ? "" : st.key
      if (key != lastKey) {
        lastKey = key
        let city = (st != null && "city" in st) ? st.city : ""
        if (city != openCity) {
          openCity = city
          open.set(false)            // another seat: the popup starts folded
          cur.set(-1)                // ... and the button starts on its first live move
        }
        state.set(st)
      }
      // 2026-12-13 (Paul: "it still lingers"): hide in the SAME frame the native scroll closes.
      // state.set() only rebuilds on the next frame, and End Turn then blocks while the turn-end
      // scripts run, so the stale overlay stayed on screen; the props returned here apply at once.
      return { opacity = st == null ? 0.0 : 1.0 }
    }
  }

  let overlay = function() {
    let st = state.get()
    if (st == null)
      return { watch = state }
    let act = st.pick != "" ? findAction(st.actions, st.pick) : null
    if (st.pick != "" && act != null) {
      // the confirm box: the move costs money and disorders the city, so it never fires on a
      // stray chip click. Lines are wrapped by hand; the box is 520 wide.
      let body = []
      if (act.id == "subjugate") {
        body.append(label("Subjugate " + st.city, 20, INK))
        body.append(label("The " + st.seat + " is revoked outright; the " + st.target, 14, INK))
        body.append(label("is imposed by force. No ruler's virtue is asked,", 14, INK))
        body.append(label("but the city will not forget it.", 14, INK))
        body.append(label("Cost: " + act.cost + " florins, charged at once.", 14, MUTED))
        body.append(label("Warning: the subjugation throws the city into", 14, INK))
        body.append(label("turmoil for " + act.turmoil + " turns - about -" + (act.turmoil * 5) + "%", 14, INK))
        body.append(label("public order, the harshest on a retained seat.", 14, INK))
      }
      else if (act.id == "reassert") {
        body.append(label("Reassert power in " + st.city, 20, INK))
        body.append(label("The " + st.seat + " is folded back into the crown", 14, INK))
        body.append(label("by the ruler's Chivalry: " + act.stat + " (needs " + act.need + ").", 14, INK))
        body.append(label("Cost: " + act.cost + " florins, charged at once.", 14, MUTED))
        body.append(label("Warning: the move will throw the city into turmoil", 14, INK))
        body.append(label("and disorder for " + act.turmoil + " turns - about -" + (act.turmoil * 5) + "%", 14, INK))
        body.append(label("public order, fading as the disorder settles.", 14, INK))
      }
      else {
        body.append(label("Reform " + st.city, 20, INK))
        body.append(label("The " + st.seat + " is reformed into the " + st.target + ",", 14, INK))
        body.append(label("imposed by the ruler's " + act.statName + ": " + act.stat + " (needs " + act.need + ").", 14, INK))
        body.append(label("Cost: " + act.cost + " florins, charged at once.", 14, MUTED))
        body.append(label("Warning: the reform will throw the city into turmoil and", 14, INK))
        body.append(label("disorder for " + act.turmoil + " turns - about -" + (act.turmoil * 5) + "% public", 14, INK))
        body.append(label("order, fading as the disorder settles. No governor needs to sit.", 14, INK))
      }
      body.append({
        flow = FLOW_HORIZONTAL
        gap = px(12)
        children = [
          chip("Confirm", "Apply the move now: the tier is imposed at once, and the turmoil begins", true, @() ctl.confirm())
          chip("Later", "Hide the box until a chip is clicked again", false, @() ctl.later())
        ]
      })
      let w = px(BOX_W).tointeger()
      let h = px(BOX_H).tointeger()
      return {
        watch = state
        pos = [st.x + (st.w - w) / 2, st.y + (st.h - h) / 2]
        size = [w, h]
        rendObj = ROBJ_SOLID
        color = FRAME
        stopMouse = true                 // the scroll underneath does not get the clicks
        children = {
          pos = [px(3), px(3)]
          size = [w - px(6), h - px(6)]
          rendObj = ROBJ_SOLID
          color = GILT
          children = {
            pos = [px(2), px(2)]
            size = [w - px(10), h - px(10)]
            rendObj = ROBJ_SOLID
            color = PAPER
            padding = px(24)
            flow = FLOW_VERTICAL
            gap = px(10)
            children = body
          }
        }
      }
    }
    // 2026-12-13 final (Paul: "For goverment Coercion lets just have the 3 icons next to each
    // other where normally would be the building destruction panel, at the bottom left of the
    // scroll"): Reform (scroll), Subjugate (fist), Reassert power (crown) side by side on the
    // destroy-panel spot. Each is its own toggle: click = order it for the end of the turn
    // (replacing another order here), click the ordered one = cancel. A move that cannot pass is
    // greyed and its tooltip says why.
    let n = st.actions.len()
    if (n == 0)
      return { watch = state }
    let order = ("order" in st) ? st.order : ""
    // 2026-12-13 (Paul: "reform icons need to be the same round icons and cover the old icon
    // precisely ... With a round frame too"): native round buttons - the destroy button's own
    // peach disc ground and the SMEDIUM_BUTTON_OUTER_RING frame, painted per culture into
    // ui_hd/tsardoms/arrows/<culture>_gov_<move>.png (41 logical: 31 disc + ring). The first
    // sits exactly on the destroy button; the others follow to its right.
    let cult = st?.cult ?? "eastern_european"
    let dsz = st?.dsz ?? 0
    let dw = st?.dw ?? 0
    // the element rect is either the bare 31px disc or the disc with its ring
    let discOnly = dsz > 0 && dsz < px(51)
    let sz = dsz <= 0 ? px(58).tointeger() : discOnly ? (dsz * 41 / 31) : dsz
    let disc = sz * 31 / 41
    let gap = px(2).tointeger()
    let cx = dsz > 0 ? st.dx + dw / 2 : st.x + px(28).tointeger() + sz / 2
    let cy = dsz > 0 ? st.dy + dsz / 2 : st.y + st.h - px(24).tointeger() - sz / 2
    let ox = cx - sz / 2
    let oy = cy - sz / 2
    let artOf = @(id) "ui_hd/tsardoms/arrows/" + cult + "_gov_" + id + ".png"
    let icons = st.actions.map(function(x) {
      let sf = Watched(0)
      let on = x.id == order
      let live = on || x.allowed
      let art = artOf(x.id)
      let tip = on ? "Ordered: " + x.caption + " - carried out at the end of this turn. Click again to cancel.\n\n" + x.tip
                   : x.allowed ? x.caption + ": click to order it for the end of this turn.\n\n" + x.tip
                   : x.caption + " (cannot pass now): " + x.tip
      return @() {
        watch = sf
        size = [sz, sz]
        behavior = Behaviors.Button
        onElemState = @(v) sf.set(v)
        onHover = @(h) hud.tooltip(h ? tip : "")
        onClick = function(_evt) {
          if (!live)
            return
          try {
            ctl.setOrder(x.id)
          }
          catch (e) {
            println("gov reform panel: " + e)
          }
        }
        children = [
          {
            rendObj = ROBJ_IMAGE
            image = Picture(art)
            size = flex()
            picSaturate = live ? 1.0 : 0.0
            color = !live ? 0xFFA8A8A8 : (on || (sf.get() & S_HOVER)) ? 0xFFFFFFFF : 0xFFE6E0D8
          }
          !on ? null : {
            rendObj = ROBJ_BOX
            size = [disc, disc]
            hplace = ALIGN_CENTER
            vplace = ALIGN_CENTER
            fillColor = 0
            borderColor = rgb(232, 200, 96)
            borderWidth = px(2)
            borderRadius = disc / 2
          }
        ]
      }
    })
    return {
      watch = state
      pos = [ox, oy]
      flow = FLOW_HORIZONTAL
      gap = gap
      children = icons
    }
  }

  // the frame sync is the root, so its same-frame opacity hides everything under it
  frameSync.size <- flex()
  frameSync.children <- [overlay]
  return frameSync
}
