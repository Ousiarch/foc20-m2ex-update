// Regime choice panel - drawn over the own-settlement scroll. Controller: modules/regime_choice.nut
// (ctl.frame() returns what to draw, or null). In one Government list, choose the state's first tier
// (or, at the faction capital, the top tier) or one of the basic regimes offered to your faction
// type, and the countryside branch, then Confirm; the government chain holds one level per settlement
// (one-chain trim, 6 Dec 2026), so the administration and regime picks are mutually exclusive.
// Variants and integration are manual construction upgrades, not panel actions.
// "Later" hides the panel until the scroll is reopened.

let { px, text, flex, Behaviors, Watched, hud } = require("ui.lib")

let rgb = @(r, g, b) 0xFF000000 | (r << 16) | (g << 8) | b
let INK = rgb(40, 28, 16)
let MUTED = rgb(110, 90, 62)
let FRAME = rgb(58, 40, 22)
let GILT = rgb(184, 150, 84)
let PAPER = rgb(226, 210, 172)
let CHIP = rgb(206, 186, 140)
let CHIP_HOT = rgb(232, 214, 160)
let CHIP_ON = rgb(120, 150, 70)
const ROW_MAX = 4

let label = @(str, size, color, extra = {}) text(str, {
  fontSize = px(size)
  color = color
  fontFx = FFT_NONE
}.__update(extra))

// A selectable chip. `on` = currently picked.
function chip(caption, tip, on, onClick) {
  let sf = Watched(0)
  return @() {
    watch = sf
    rendObj = ROBJ_BOX
    size = [SIZE_TO_CONTENT, px(30)]
    minWidth = px(120)
    padding = [0, px(12)]
    fillColor = on ? CHIP_ON : (sf.get() & S_HOVER) ? CHIP_HOT : CHIP
    borderColor = on ? rgb(60, 80, 30) : FRAME
    borderWidth = px(on ? 2 : 1)
    borderRadius = px(3)
    behavior = Behaviors.Button
    onElemState = @(s) sf.set(s)
    onClick = function(_evt) {
      hud.tooltip("")
      try {
        onClick()
      }
      catch (e) {
        println("regime choice panel: " + e)
      }
    }
    onHover = @(h) hud.tooltip(h ? tip : "")
    halign = ALIGN_CENTER
    valign = ALIGN_CENTER
    children = label(caption, 15, on ? rgb(250, 245, 230) : INK)
  }
}

function rows(items) {
  let out = []
  local row = []
  foreach (it in items) {
    row.append(it)
    if (row.len() == ROW_MAX) {
      out.append({ flow = FLOW_HORIZONTAL, gap = px(8), children = row })
      row = []
    }
  }
  if (row.len() > 0)
    out.append({ flow = FLOW_HORIZONTAL, gap = px(8), children = row })
  return out
}

function section(title, body) {
  return {
    flow = FLOW_VERTICAL
    gap = px(6)
    children = [label(title, 17, INK)].extend(body)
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
        println("regime choice panel: " + e)
      }
      let key = st == null ? "" : st.key
      if (key != lastKey) {
        lastKey = key
        state.set(st)
      }
      return {}
    }
  }

  let panel = function() {
    let st = state.get()
    if (st == null)
      return { watch = state }
    let body = []
    body.append(label("Govern " + st.city, 22, INK))
    body.append(label("Choose your paths now; the first level of each choice is founded at once, free of charge.", 14, MUTED))
    if (st.gov || st.urbanNeeded) {
      // one category (Paul's ruling 6 Dec 2026): the state tiers and the urban regimes are picked
      // from a single Government list, never stacked (the controller keeps the picks exclusive)
      let chips = []
      chips.extend(st.stateOptions.map(@(o) chip(o.name, o.label + "\n\n" + o.desc, st.statePick == o.level,
                                               @() ctl.pickState(o.level))))
      chips.extend(st.urbanOptions.map(@(o) chip(o.name, o.label + "\n\n" + o.desc, st.urbanPick == o.level,
                                                @() ctl.pickUrban(o.level))))
      body.append(section("Government", chips.len() > 0 ? rows(chips)
                                                       : [label("No government is available here.", 15, MUTED)]))
    }
    if (st.ruralNeeded) {
      let chips = st.ruralOptions.map(@(o) chip(o.name, o.label + "\n\n" + o.desc, st.ruralPick == o.level,
                                                @() ctl.pickRural(o.level)))
      body.append(section("Countryside", chips.len() > 0 ? rows(chips)
                                                         : [label("A retained lord holds the land: no countryside regime while he does.", 15, MUTED)]))
    }
    body.append({
      flow = FLOW_HORIZONTAL
      gap = px(12)
      children = [
        chip("Confirm", "Found the chosen buildings now", false, @() ctl.confirm())
        chip("Later", "Hide until this scroll is opened again", false, @() ctl.later())
      ]
    })
    return {
      watch = state
      pos = [st.x, st.y]
      size = [st.w, st.h]
      rendObj = ROBJ_SOLID
      color = FRAME
      stopMouse = true                 // the scroll underneath does not get the clicks
      children = {
        pos = [px(3), px(3)]
        size = [st.w - px(6), st.h - px(6)]
        rendObj = ROBJ_SOLID
        color = GILT
        children = {
          pos = [px(2), px(2)]
          size = [st.w - px(10), st.h - px(10)]
          rendObj = ROBJ_SOLID
          color = PAPER
          padding = px(24)
          flow = FLOW_VERTICAL
          gap = px(16)
          children = body
        }
      }
    }
  }

  return {
    size = flex()
    children = [frameSync, panel]
  }
}
