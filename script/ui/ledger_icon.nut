// The Turcoman ledger icon - drawn over the faction summary scroll. Controller:
// modules/turcoman_hegemony.nut (ctl.frame() returns what to draw, or null).
// A wax seal at the scroll's top-right corner with an unread badge; clicking opens the
// ledger panel and clears the badge. The panel pages through the annals, newest first.
// Only an interested local faction ever sees any of it - the controller decides, this
// file draws what it is given. The missions icon (ui/missions_icon.nut) sits left of it.

let { px, text, flex, Behaviors, Watched, hud } = require("ui.lib")

let rgb = @(r, g, b) 0xFF000000 | (r << 16) | (g << 8) | b
let INK = rgb(40, 28, 16)
let BODY_INK = rgb(64, 48, 28)
let MUTED = rgb(110, 90, 62)
let FRAME = rgb(58, 40, 22)
let GILT = rgb(184, 150, 84)
let PAPER = rgb(226, 210, 172)
let SEAL = rgb(150, 120, 50)
let SEAL_HOT = rgb(172, 140, 60)
let SEAL_RIM = rgb(96, 74, 30)
let SEAL_INK = rgb(58, 42, 18)
let BADGE = rgb(168, 40, 26)

const SEAL_SIZE = 40         // virtual px, wax seal at the scroll's top-right
const SEAL_DX = -10          // from the scroll's right edge
const SEAL_DY = 10           // from the scroll's top edge
const BADGE_SIZE = 19
const PANEL_W = 540
const PANEL_H = 680
const LINE_CHARS = 62        // body wrap width at the 14pt parchment text

let label = @(str, size, color, extra = {}) text(str, {
  fontSize = px(size)
  color = color
  fontFx = FFT_NONE
}.__update(extra))

// The ui lib does not wrap: bodies are broken at word boundaries by hand.
function wrap(str, maxChars) {
  let lines = []
  local line = ""
  local i = 0
  local n = str.len()
  while (i < n) {
    // 2026-12-12 M2EX strings have indexof (miss = -1), not find (miss = null) - the
    // 2026-12-12 log error "the index 'find' (type='string') does not exist" hit this too.
    local j = str.indexof(" ", i)
    local word = j < 0 ? str.slice(i) : str.slice(i, j)
    if (line.len() == 0)
      line = word
    else if (line.len() + 1 + word.len() <= maxChars)
      line = line + " " + word
    else {
      lines.append(line)
      line = word
    }
    i = j < 0 ? n : j + 1
  }
  if (line.len() > 0)
    lines.append(line)
  return lines
}

function chip(caption, tip, onClick) {
  let sf = Watched(0)
  return @() {
    watch = sf
    rendObj = ROBJ_BOX
    size = [SIZE_TO_CONTENT, px(28)]
    minWidth = px(96)
    padding = [0, px(12)]
    fillColor = (sf.get() & S_HOVER) ? rgb(232, 214, 160) : rgb(206, 186, 140)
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
        println("ledger icon: " + e)
      }
    }
    onHover = @(h) hud.tooltip(h ? tip : "")
    halign = ALIGN_CENTER
    valign = ALIGN_CENTER
    children = label(caption, 14, INK)
  }
}

function entry(e) {
  let children = [
    label(e.label, 13, MUTED)
    label(e.title, 17, INK)
  ]
  foreach (l in wrap(e.body, LINE_CHARS))
    children.append(label(l, 14, BODY_INK))
  children.append({ size = [flex(), px(12)] })
  return {
    flow = FLOW_VERTICAL
    gap = px(2)
    children = children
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
        println("ledger icon: " + e)
      }
      let key = st == null ? "" : st.key
      if (key != lastKey) {
        lastKey = key
        state.set(st)
      }
      return {}
    }
  }

  let seal = function() {
    let st = state.get()
    if (st == null)
      return { watch = state }
    let sf = Watched(0)
    let s = px(SEAL_SIZE).tointeger()
    return function() {
      let hot = (sf.get() & S_HOVER) != 0
      let children = [{
        rendObj = ROBJ_BOX
        size = [s, s]
        fillColor = hot ? SEAL_HOT : SEAL
        borderColor = SEAL_RIM
        borderWidth = px(2)
        borderRadius = s / 2
        halign = ALIGN_CENTER
        valign = ALIGN_CENTER
        children = label("TL", 15, SEAL_INK)
      }]
      if (st.unread > 0) {
        let b = px(BADGE_SIZE).tointeger()
        children.append({
          rendObj = ROBJ_BOX
          pos = [s - b, 0]
          size = [b, b]
          fillColor = BADGE
          borderColor = rgb(60, 16, 10)
          borderWidth = px(1)
          borderRadius = b / 2
          halign = ALIGN_CENTER
          valign = ALIGN_CENTER
          children = label(st.unread > 9 ? "9+" : "" + st.unread, 12, rgb(250, 245, 230))
        })
      }
      return {
        watch = sf
        pos = [st.sx + st.sw - s + px(SEAL_DX), st.sy + px(SEAL_DY)]
        size = [s, s]
        behavior = Behaviors.Button
        onElemState = @(v) sf.set(v)
        onClick = function(_evt) {
          hud.tooltip("")
          try {
            ctl.toggle()
          }
          catch (e) {
            println("ledger icon: " + e)
          }
        }
        onHover = @(h) hud.tooltip(h ? "The Ledger of the Sheep\nThe chronicle of the Turkoman east" : "")
        children = children
      }
    }
  }

  let panel = function() {
    let st = state.get()
    if (st == null || !st.open)
      return { watch = state }
    let w = px(PANEL_W).tointeger()
    let h = px(PANEL_H).tointeger()
    let body = []
    body.append(label("The Ledger of the Sheep", 21, INK))
    body.append(label("the chronicle of the Turkoman hegemony, newest first", 13, MUTED))
    if (st.entries.len() == 0)
      body.append(label("The ledger has nothing to tell yet.", 14, MUTED))
    foreach (e in st.entries)
      body.append(entry(e))
    let footer = []
    footer.append(label("page " + (st.page + 1) + " of " + st.pages, 13, MUTED))
    if (st.page < st.pages - 1)
      footer.append(chip("Older", "Turn the page back", @() ctl.turnPage(1)))
    if (st.page > 0)
      footer.append(chip("Newer", "Turn the page forward", @() ctl.turnPage(-1)))
    footer.append(chip("Close", "Put the ledger away", @() ctl.toggle()))
    body.append({
      flow = FLOW_HORIZONTAL
      gap = px(10)
      valign = ALIGN_CENTER
      children = footer
    })
    return {
      watch = state
      pos = [st.sx + (st.sw - w) / 2, st.sy + (st.sh - h) / 2]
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
          gap = px(8)
          children = body
        }
      }
    }
  }

  return {
    size = flex()
    children = [frameSync, seal, panel]
  }
}
