// Fief reform chip + confirm box over the own-settlement scroll. Controller: modules/fief_reform.nut.
// Registered through ::uiTools; ui/tools.nut calls this with the controller once per scene.
//
// The chip rides the bottom of the settlement scroll (above the gov reform chip) whenever the
// countryside is held as magnate fiefs by a magnate crown. Its tooltip is the whole story: can
// (with the price and the turmoil warning) or cannot (the ruler's actual Authority against the
// threshold, the empty purse, the busy queue). Clicking opens a confirm box; Confirm applies the
// recovery at once.

let { px, text, flex, Behaviors, Watched, hud } = require("ui.lib")

// Placement, 1080p pixels; nudge these if the chip fouls the scroll's own chrome.
const CHIP_DY = 90       // above the gov reform chip (52), so both can show at once
const CHIP_W = 140
const BOX_W = 520
const BOX_H = 330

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
// can explain why the recovery cannot pass - Paul's ruling: the button always explains itself).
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
        println("fief reform panel: " + e)
      }
    }
    onHover = @(h) hud.tooltip(h ? tip : "")
    halign = ALIGN_CENTER
    valign = ALIGN_CENTER
    children = label(caption, 15, INK)
  }
}

return function(ctl) {
  let state = Watched(null)
  local lastKey = ""

  let frameSync = {
    behavior = Behaviors.RtPropUpdate
    update = function() {
      local st = null
      try {
        st = ctl.frame()
      }
      catch (e) {
        println("fief reform panel: " + e)
      }
      let key = st == null ? "" : st.key
      if (key != lastKey) {
        lastKey = key
        state.set(st)
      }
      return {}
    }
  }

  let overlay = function() {
    let st = state.get()
    if (st == null)
      return { watch = state }
    if (st.pick) {
      // the confirm box: the recovery costs money and disorders the countryside, so it never fires
      // on a stray chip click. Lines are wrapped by hand; the box is 520 wide.
      let body = []
      body.append(label("Recover " + st.city, 20, INK))
      body.append(label("The " + st.seat + " are recovered into the " + st.target + ",", 14, INK))
      body.append(label("imposed by the ruler's Authority: " + st.stat + " (needs " + st.need + ").", 14, INK))
      body.append(label("Cost: " + st.cost + " florins, charged at once.", 14, MUTED))
      body.append(label("Warning: the recovery will throw the countryside into", 14, INK))
      body.append(label("turmoil and disorder for " + st.turmoil + " turns - about -" + (st.turmoil * 5) + "%", 14, INK))
      body.append(label("public order, fading as the disorder settles.", 14, INK))
      body.append({
        flow = FLOW_HORIZONTAL
        gap = px(12)
        children = [
          chip("Confirm", "Recover the fiefs now: the estate is taken back at once, and the turmoil begins", true, @() ctl.confirm())
          chip("Later", "Hide the box until Fief reform is clicked again", false, @() ctl.later())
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
    // the idle chip: drawn whether the recovery can pass or not, so the tooltip can say why
    let cw = px(CHIP_W).tointeger()
    return {
      watch = state
      pos = [st.x + (st.w - cw) / 2, st.y + st.h - px(CHIP_DY)]
      size = [cw, px(32)]
      halign = ALIGN_CENTER
      valign = ALIGN_CENTER
      children = [chip("Fief reform", st.tip, false, @() ctl.reform(), !st.allowed)]
    }
  }

  return {
    size = flex()
    children = [frameSync, overlay]
  }
}
