// Hire Official chip + retinue box over the own-settlement scroll. Controller: modules/gov_officials.nut.
// Registered through ::uiTools; ui/tools.nut calls this with the controller once per scene.
//
// The chip sits inside the engine's own empty-governor frame (the controller anchors it to the
// own_settlement_governor_info_panel element when that resolves, else to the scroll's corner).
// Its tooltip is the whole story: can (with the price and the cooldown) or cannot (cooldown
// counting, no retinue the land can field, empty purse). Clicking opens the retinue box: one
// chip per kind - heavy cavalry, light cavalry, heavy infantry - with the unit each would bring;
// Confirm sends for the official, Later hides the box until the chip is clicked again.

let { px, text, flex, Behaviors, Watched, hud } = require("ui.lib")

const CHIP_W = 150
const RETINUE_W = 330
const BOX_W = 560
const BOX_H = 420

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
// can explain why the hire cannot pass - the button always explains itself).
function chip(caption, tip, on, onClick, dim = false, width = CHIP_W) {
  let sf = Watched(0)
  return @() {
    watch = sf
    rendObj = ROBJ_BOX
    size = [SIZE_TO_CONTENT, px(30)]
    minWidth = px(width)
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
        println("gov officials panel: " + e)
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
        println("gov officials panel: " + e)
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
      // the retinue box: a hire costs money and seats a man, so it never fires on a stray chip
      // click. Lines are wrapped by hand; the box is 560 wide.
      let body = []
      body.append(label("Hire an official for " + st.city, 20, INK))
      body.append(label("An appointed captain-general with his own retinue, drawn from what", 14, MUTED))
      body.append(label("this region fields. He walks in and takes the governor's seat;", 14, MUTED))
      body.append(label("no family blood is spent, and no household guard is pledged.", 14, MUTED))
      body.append(label("Choose his retinue:", 15, INK))
      if (st.options.len() > 0) {
        body.append({
          flow = FLOW_VERTICAL
          gap = px(6)
          children = st.options.map(@(o) chip(o.label + " - " + o.name,
              "The retinue he rides in with: " + o.name + ", the pick of what this region fields.",
              st.retinue == o.idx, @() ctl.pickRetinue(o.idx), false, RETINUE_W))
        })
      }
      else
        body.append(label("No retinue can be raised here right now.", 14, MUTED))
      body.append(label("Cost: " + st.cost + " florins, charged at once. One hire per city every", 14, MUTED))
      body.append(label(st.cooldown + " turns; there is no cap on how many cities may be so governed.", 14, MUTED))
      body.append({
        flow = FLOW_HORIZONTAL
        gap = px(12)
        children = [
          chip("Confirm", "Send for the official now: he spawns by the town and takes the seat on arrival",
               st.retinue >= 0 && st.allowed, @() ctl.confirm())
          chip("Later", "Hide the box until Hire Official is clicked again", false, @() ctl.later())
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
    // the idle chip: drawn whether the hire can pass or not, so the tooltip can say why
    let cw = px(CHIP_W).tointeger()
    return {
      watch = state
      pos = [st.px + (st.pw - cw) / 2, st.py + st.ph - px(38)]
      size = [cw, px(32)]
      halign = ALIGN_CENTER
      valign = ALIGN_CENTER
      children = [chip("Hire Official", st.tip, false, @() ctl.open(), !st.allowed)]
    }
  }

  return {
    size = flex()
    children = [frameSync, overlay]
  }
}
