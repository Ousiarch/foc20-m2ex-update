// Population transplant - the Rosters scroll toolbar. Registered by modules/transplant.nut through
// ::uiTools; ui/tools.nut calls this with the controller once per scene.
//
// A framed bar at the bottom of the Rosters scroll (Settlements tab), under the list: green up
// arrow (bring settlers in), red down arrow (send them out), divider, status line. The controller
// owns all state and rules; this file draws what ctl.frame() returns and passes clicks back.

let { px, text, flex, Behaviors, Watched, hud } = require("ui.lib")

// Placement, 1080p pixels, calibrated on the 1920x1080 roster scroll.
const BAR_DX = -118          // from the Military Forces tab's left edge to the bar's left edge
const BAR_FROM_BOTTOM = 86   // from the scroll's bottom edge up to the bar's top edge
const BAR_W = 560
const BAR_H = 36
const BAR_PAD = 7
const ARROW_W = 18
const ARROW_H = 22
const ARROW_GAP = 8
const FONT_SIZE = 16

let rgb = @(r, g, b) 0xFF000000 | (r << 16) | (g << 8) | b
let OUTLINE = rgb(40, 28, 16)

let solid = @(x, y, w, h, color) {
  rendObj = ROBJ_SOLID
  pos = [x, y]
  size = [w, h]
  color = color
}

// A block arrow (shaft and head) with a dark outline pass under it, in physical pixels.
function arrowShape(w, h, up, ink) {
  let cx = w / 2
  let headH = h * 2 / 5
  let shaft = w / 3
  let neck = up ? headH : h - headH
  let out = []
  foreach (pass in [[shaft + 3, OUTLINE], [shaft, ink]]) {
    let t = pass[0]
    let c = pass[1]
    let grow = t - shaft
    let top = up ? neck : 0
    let bottom = up ? h : neck
    out.append(solid(cx - t / 2, top, t, bottom - top, c))
    for (local i = 0; i <= headH; i++) {
      let yy = up ? neck - i : neck + i
      let half = (w / 2 + grow / 2) * (headH - i) / headH
      if (half > 0)
        out.append(solid(cx - half, yy, half * 2, 1, c))
    }
  }
  return out
}

function inkFor(up, problem, lit, hovered) {
  if (up)
    return problem != null ? rgb(120, 140, 110) : lit ? rgb(120, 255, 120) : hovered ? rgb(70, 210, 70) : rgb(40, 160, 40)
  return problem != null ? rgb(150, 120, 110) : lit ? rgb(255, 110, 90) : hovered ? rgb(230, 70, 50) : rgb(180, 40, 30)
}

return function(ctl) {
  let state = Watched(null)    // ctl.frame() as of the last visible change, or null = hidden
  local lastKey = ""

  let frameSync = {
    behavior = Behaviors.RtPropUpdate
    update = function() {
      local st = null
      try {
        st = ctl.frame()
      }
      catch (e) {
        println("transplant toolbar: " + e)
        ctl.cancel()
      }
      let key = st == null ? "" : st.key
      if (key != lastKey) {
        lastKey = key
        state.set(st)
      }
      return {}
    }
  }

  // `up` picks the green (in) or red (out) arrow; it reads the latest snapshot when drawn/hovered.
  let arrow = function(x, y, up) {
    let sf = Watched(0)
    let w = px(ARROW_W).tointeger()
    let h = px(ARROW_H).tointeger()
    let cur = function() {
      let st = state.get()
      if (st == null)
        return { lit = false, problem = null, tip = "" }
      return up ? { lit = st.inLit, problem = st.inProblem, tip = st.inTip }
                : { lit = st.outLit, problem = st.outProblem, tip = st.outTip }
    }
    return function() {
      let a = cur()
      return {
        watch = [sf, state]
        pos = [x, y]
        size = [w, h]
        behavior = Behaviors.Button
        onElemState = @(s) sf.set(s)
        onClick = function(_evt) {
          hud.tooltip("")
          try {
            ctl.pressArrow(up ? "in" : "out")
          }
          catch (e) {
            println("transplant toolbar: click failed - " + e)
          }
        }
        onHover = function(on) {
          let c = cur()
          hud.tooltip(!on ? "" : c.problem != null ? c.tip + "\n" + c.problem : c.tip)
        }
        children = arrowShape(w, h, up, inkFor(up, a.problem, a.lit, (sf.get() & S_HOVER) != 0))
      }
    }
  }

  let pad = px(BAR_PAD).tointeger()
  let barH = px(BAR_H).tointeger()
  let aw = px(ARROW_W).tointeger()
  let ay = (barH - px(ARROW_H).tointeger()) / 2
  let x1 = pad
  let x2 = x1 + aw + px(ARROW_GAP).tointeger()
  let divX = x2 + aw + pad
  let upArrow = arrow(x1, ay, true)
  let downArrow = arrow(x2, ay, false)

  let bar = function() {
    let st = state.get()
    if (st == null)
      return { watch = state }
    let w = px(BAR_W).tointeger()
    let tx = divX + pad + 2
    return {
      watch = state
      pos = [st.tabX + px(BAR_DX), st.scrollY + st.scrollH - px(BAR_FROM_BOTTOM)]
      size = [w, barH]
      children = [
        // recessed panel in the scroll's colours: braid-brown frame, gilt line, darker parchment
        solid(0, 0, w, barH, rgb(58, 40, 22))
        solid(2, 2, w - 4, barH - 4, rgb(184, 150, 84))
        solid(3, 3, w - 6, barH - 6, rgb(214, 196, 156))
        solid(3, 3, w - 6, 2, rgb(150, 124, 84))
        upArrow
        downArrow
        solid(divX, 7, 1, barH - 14, rgb(150, 124, 84))
        text(st.line, {
          pos = [tx, 0]
          size = [w - tx - pad, barH]
          valign = ALIGN_CENTER
          fontSize = px(FONT_SIZE)
          color = st.lineMuted ? rgb(120, 100, 72) : rgb(40, 28, 16)
          fontFx = FFT_NONE
        })
      ]
    }
  }

  return {
    size = flex()
    children = [frameSync, bar]
  }
}
