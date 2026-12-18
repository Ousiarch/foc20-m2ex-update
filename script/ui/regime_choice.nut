// Regime choice panel - drawn over the own-settlement scroll. Controller: modules/regime_choice.nut
// (ctl.frame() returns what to draw, or null). In one Government list, choose the resident
// administration (or, at the faction capital, the top tier) or one of the basic regimes offered to
// your faction type, and the countryside branch, then Confirm; the government chain holds one level
// per settlement (one-chain trim, 6 Dec 2026), so the administration and regime picks are mutually
// exclusive. One round only (2026-12-15, Paul): the occupation root (Transition) is never a pick.
// Variants and integration are scroll upgrades, not panel actions; centralization is the Reform
// button (modules/gov_reform.nut, 12 Dec 2026 - subjugation retired).
// "Later" hides the panel until the scroll is reopened.
//
// 2026-12-12 compact rebuild (Paul's mock-up: "the goverment selection box is too big. You can fold
// it as there will rarely be more than 3 types available"; "On the middle of the screen or on the
// side, with wax which leaves a cross imprint when we click on it"): a small parchment box centred
// on the settlement scroll. Title plaque, then per part a header plaque, a strip of building-card
// cells (three to a row; the picked one in full colour with the yellow frame, the others washed
// out) and the picked option's description under it. A red wax seal hangs half over the bottom
// edge: clicking it presses a cross into the wax, and the choice is sealed a moment later.

let { px, text, flex, Behaviors, Watched, hud, Picture, Fonts } = require("ui.lib")
let { gui_scene } = require("daRg")

let rgb = @(r, g, b) 0xFF000000 | (r << 16) | (g << 8) | b
let INK = rgb(40, 28, 16)
let MUTED = rgb(110, 90, 62)
let FRAME = rgb(58, 40, 22)
let EDGE = rgb(150, 118, 70)
let PLAQUE = rgb(236, 226, 200)
let CELL_FILL = rgb(239, 230, 207)
let CELL_EDGE = rgb(185, 165, 126)
let SELECT = rgb(232, 200, 96)

// Placement, 1080p pixels.
const PANEL_W = 500
const PANEL_H = 540        // 2026-12-12 (Paul: "it should have fixed size")
const DESC_H = 48          // the picked option's description: three lines at 13px, clipped
const PANEL_TOP = 96       // below the scroll's own title
const PAD = 22
const ROW_MAX = 3          // three to a row; a fourth option starts a second row
const ICON_W = 86
const ICON_H = 70
const SEAL = 98            // wax seal art 100x100
const SEAL_DROP = 46       // how far the seal hangs below the box
const STAMP_DELAY = 0.45   // seconds the cross shows before the choice is sealed
const SEAL_SMALL = 84      // 2026-12-13: the seal on the governor overlay

let PARCH = "ui_hd/tsardoms/gov_parch.png"
let WAX = "ui_hd/tsardoms/gov_wax.png"
let WAX_CROSS = "ui_hd/tsardoms/gov_wax_cross.png"

// 2026-12-12 round 2 (Paul: "use lazarus regular like the rest of the texts, and frame it"): the
// mod's data/descr_font_db_ex.txt registers Lazarus-Regular for the HD layer as lazarus_sml/_med/
// lazarus; verdana stands in if an older build lacks the entry.
let LAZ = Fonts?.lazarus_med ?? (Fonts?.verdana_sml ?? 0)
const WOVEN_W = 14         // the scroll's red ornament band framing the panel
let WOVEN = "ui_hd/tsardoms/woven_h.png"
let WOVEN_V = "ui_hd/tsardoms/woven_v.png"
let WASH = 0x8CF2ECDD      // the whitening laid over the construction grid + queue (like auto-managed)

let label = @(str, size, color, extra = {}) text(str, {
  font = LAZ
  fontSize = px(size)
  color = color
  fontFx = FFT_NONE
}.__update(extra))

let para = @(str, size, color) {
  rendObj = ROBJ_TEXTAREA
  behavior = Behaviors.TextArea
  preformatted = FMT_IGNORE_TAGS
  text = str
  size = [flex(), SIZE_TO_CONTENT]
  halign = ALIGN_LEFT
  font = LAZ
  fontSize = px(size)
  color = color
}

// a framed name plaque, like the scroll's own title cartouches
let plaque = @(str, size) {
  rendObj = ROBJ_BOX
  hplace = ALIGN_CENTER
  fillColor = PLAQUE
  borderColor = FRAME
  borderWidth = px(1)
  padding = [px(3), px(26)]
  children = label(str, size, INK)
}

function findLevel(opts, level) {
  if (level == null)
    return null
  foreach (o in opts)
    if (o.level == level)
      return o
  return null
}

// ---- 2026-12-13 governor-panel overlay, round 2 ---------------------------------------------------
// (Paul: "Use exact same visual language as the governor panel and the same sizes of the windows. use
// the same texture loaded from the same culture UI files ... use the same frame" + his mockup: the
// governor panel with two empty portrait frames.) The overlay is the governor panel itself, rebuilt
// from the owner's culture sheet (sharedpage_00: FRAME_BORDER_* + TILEABLE_FRAME_BG, composed at the
// native 815x174 into <cult>_govpanel.png) and laid exactly on own_settlement_governor_info_panel.
// The two slots are the panel's own PORTRAIT_FRAME (<cult>_portrait.png), at the native portrait's
// place and size. Text as the vacant-governor panel words it. Clicking a slot opens a second panel of
// the same kind right under it with the options in portrait frames; the seal confirms.
// 2026-12-13 round 3 (Paul: "you were sloppy when cutting the frame ... it has to be a faithful
// reproduction anchored in the precise area"): measured on the native panel at 1080p. Its element
// rect is 836x182 and the engine draws the sheet sprites at 1.5x (border band 8 -> 12 px). The main
// overlay no longer draws a frame at all: the native panel's own frame and shadow stay visible, and
// only the inner parchment (25/17/22/21 px in from the rect) is covered with the culture's
// TILEABLE_FRAME_BG at the same 1.5x (<cult>_govbg.png). The option panel under it is a whole panel
// composed at the native rect size (<cult>_govpanel.png, 557x121 sprite px = 836x182 at 1.5x).
// Layout numbers below are 1080p px inside the element rect, scaled to the live rect.
const DW = 836.0
const DH = 182.0
const IN_L = 25.0
const IN_T = 17.0
const IN_R = 22.0
const IN_B = 21.0
const SLOT_X = 30.0        // the native portrait frame: 127x131 at (30, 21)
const SLOT_Y = 21.0
const SLOT_W = 127.0
const SLOT_H = 131.0
const SLOT_GAP = 14.0
const TEXT_GAP = 25.0      // portrait -> text, as natively
const TEXT_Y = 22.0
const TEXT_R = 34.0        // right margin of the text column
const FONT = 16.0
const BTN_W = 150.0
const BTN_H = 40.0
const LOCK_W = 26.0
const LOCK_H = 32.0
const SHADOW_LEN = 300.0   // px at 1080p
const SHADOW_STEPS = 40
const SHADOW_ALPHA = 165   // darkest, right under the panel
// daRg colours are PREMULTIPLIED: a white veil is 0xAAAAAAAA-style, never 0x18FFFFFF (that adds full
// white - the white box Paul saw). BRIGHT = 10% white over the frame's content.
let BRIGHT = 0x1A1A1A1A
let INK_N = rgb(30, 24, 18)  // the governor panel's text

let artOf = @(cult, level) "ui/" + cult + "/buildings/#" + cult + "_" + level + ".tga"

// the option's first sentence - the tooltips stay short
function shortDesc(d) {
  if (d == null)
    return ""
  let i = d.indexof(". ")
  return (i == null || i < 0) ? d : d.slice(0, i + 1)
}

let ntext = @(str, fsz, extra = {}) {
  rendObj = ROBJ_TEXTAREA
  behavior = Behaviors.TextArea
  preformatted = FMT_IGNORE_TAGS
  text = str
  size = [flex(), SIZE_TO_CONTENT]
  halign = ALIGN_LEFT
  font = LAZ
  fontSize = fsz
  color = INK_N
}.__update(extra)

// one portrait-frame slot. content: building art (picked), a faint hint icon (empty), or nothing
function frameSlot(cult, w, h, art, hint, lit, dim, tip, onClick, onHov = null, locked = false) {
  let sf = Watched(0)
  let m = (w * 0.11).tointeger()
  return @() {
    watch = sf
    size = [w, h]
    behavior = Behaviors.Button
    onElemState = @(v) sf.set(v)
    onHover = function(hv) {
      hud.tooltip(hv ? tip : "")
      if (onHov != null)
        onHov(hv)
    }
    onClick = function(_evt) {
      hud.tooltip("")
      try {
        onClick()
      }
      catch (e) {
        println("regime choice panel: " + e)
      }
    }
    children = [
      art == null ? null : {
        rendObj = ROBJ_IMAGE
        image = Picture(art)
        size = flex()
        margin = m
        keepAspect = KEEP_ASPECT_FIT
        picSaturate = dim ? 0.0 : 1.0
        color = dim ? 0xFFB8B8B8 : 0xFFFFFFFF
      }
      hint == null ? null : {
        rendObj = ROBJ_IMAGE
        image = Picture(hint)
        size = [w * 0.6, h * 0.45]
        hplace = ALIGN_CENTER
        vplace = ALIGN_CENTER
        keepAspect = KEEP_ASPECT_FIT
        color = (sf.get() & S_HOVER) ? 0xC0C0C0C0 : 0x70707070
      }
      // never start an array line with "(": Squirrel reads it as a call on the line above
      // 2026-12-13 (Paul: "only brighten the selected/hovered box, dont make it white")
      !(lit || (!locked && (sf.get() & S_HOVER))) ? null : { rendObj = ROBJ_SOLID, size = flex(), margin = m, color = BRIGHT }
      { rendObj = ROBJ_IMAGE, image = Picture("ui_hd/tsardoms/arrows/" + cult + "_portrait.png"), size = flex() }
      // 2026-12-13 (Paul: "the already selected (previously) needs some lock icon")
      !locked ? null : {
        rendObj = ROBJ_IMAGE
        image = Picture("ui_hd/tsardoms/gov_lock.png")
        size = [(LOCK_W * h / SLOT_H).tointeger(), (LOCK_H * h / SLOT_H).tointeger()]
        hplace = ALIGN_RIGHT
        vplace = ALIGN_BOTTOM
        pos = [-(m / 2), -(m / 2)]
      }
    ]
  }
}

// 2026-12-13 (Paul: 'replace the seal with "confirm" text with some gray background, maybe you
// will find something fitting in the existing UI'): the native text button - sharedpage_00
// TEXT_BUTTON_BG_L_END/MID/R_END (and the _DOWN_ set while pressed), composed per culture into
// <cult>_btn.png / <cult>_btn_down.png. Dead and greyed until every frame is filled.
function confirmButton(ctl, cult, ready, missing, w, h, fsz) {
  let sf = Watched(0)
  return @() {
    watch = sf
    size = [w, h]
    behavior = Behaviors.Button
    onElemState = @(v) sf.set(v)
    onHover = @(hv) hud.tooltip(hv ? (ready ? "Confirm the choice: the chosen buildings are founded at once, free of charge."
                                            : "Fill the frames first: choose " + missing + ".") : "")
    onClick = function(_evt) {
      if (!ready)
        return
      hud.tooltip("")
      try {
        ctl.confirm()
      }
      catch (e) {
        println("regime choice panel: " + e)
      }
    }
    halign = ALIGN_CENTER
    valign = ALIGN_CENTER
    children = [
      {
        rendObj = ROBJ_IMAGE
        image = Picture("ui_hd/tsardoms/arrows/" + cult + (ready && (sf.get() & S_ACTIVE) ? "_btn_down.png" : "_btn.png"))
        size = flex()
        color = ready && (sf.get() & S_HOVER) ? 0xFFFFFFFF : 0xFFEEEEEE
      }
      {
        rendObj = ROBJ_TEXT
        text = "Confirm"
        font = LAZ
        fontSize = fsz
        // 2026-12-13 (Paul: "Confirm should have the same color always ... only invert the colors of
        // the confirm letter when its impossible to confirm yet"): pale letters with a dark rim
        color = ready ? INK_N : rgb(246, 240, 228)
        fontFx = ready ? FFT_NONE : FFT_GLOW
        fontFxColor = 0xC0000000
        pos = [0, -(h / 10)]
      }
    ]
  }
}

return function(ctl) {
  let state = Watched(null)
  let stamped = Watched(false)
  let open = Watched("")          // "cities" / "land" / "" - which slot's option panel shows
  let hov = Watched(null)         // the option hovered in the option panel
  local lastKey = ""
  local lastCity = ""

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
        let city = st == null ? "" : st.city
        if (city != lastCity) {
          lastCity = city
          open.set("")
          hov.set(null)
        }
        state.set(st)
      }
      // 2026-12-13 (Paul: "it still lingers"): hide in the SAME frame the native scroll closes.
      // state.set() only rebuilds on the next frame, and End Turn then blocks while the turn-end
      // scripts run, so the stale overlay stayed on screen; the props returned here apply at once.
      return { opacity = st == null ? 0.0 : 1.0 }
    }
  }

  let panel = function() {
    let st = state.get()
    if (st == null)
      return { watch = [state, open, hov] }
    let cult = st?.cult ?? "eastern_european"
    let ic = st?.iconCult ?? cult
    let gw = st.gw
    let gh = st.gh > 0 ? st.gh : (st.gw * DH / DW).tointeger()
    let sx = gw / DW
    let sy = gh / DH
    let fs = (FONT * sy).tointeger()
    let panelArt = "ui_hd/tsardoms/arrows/" + cult + "_govpanel.png"

    let needCities = st.gov || st.urbanNeeded
    let needLand = st.ruralNeeded
    let cityOpts = []
    foreach (o in st.stateOptions)
      cityOpts.append({ o = o, picked = st.statePick == o.level, pick = @() ctl.pickState(o.level) })
    foreach (o in st.urbanOptions)
      cityOpts.append({ o = o, picked = st.urbanPick == o.level, pick = @() ctl.pickUrban(o.level) })
    let landOpts = st.ruralOptions.map(@(o) { o = o, picked = st.ruralPick == o.level, pick = @() ctl.pickRural(o.level) })
    local cityPicked = findLevel(st.stateOptions, st.statePick)
    if (cityPicked == null)
      cityPicked = findLevel(st.urbanOptions, st.urbanPick)
    let landPicked = findLevel(st.ruralOptions, st.ruralPick)
    let landLocked = needLand && landOpts.len() == 0
    local missing = ""
    if (needCities && cityPicked == null)
      missing = "how the cities are ruled"
    if (needLand && !landLocked && landPicked == null)
      missing = missing == "" ? "how the land is held" : missing + " and how the land is held"

    let sw = (SLOT_W * sx).tointeger()
    let sh = (SLOT_H * sy).tointeger()
    let toggle = @(which) open.set(open.get() == which ? "" : which)
    let slots = []
    local i = 0
    foreach (g in [
        { id = "cities", need = needCities, picked = cityPicked, have = st?.cityHave, locked = false,
          hint = artOf(ic, "stone_wall"), name = "The cities", empty = "How the town and its burghers are ruled." }
        { id = "land", need = needLand, picked = landPicked, have = st?.landHave, locked = landLocked,
          hint = artOf(ic, "communal_farming"), name = "The land", empty = "Who holds and works the estates of the countryside." }]) {
      let gg = g
      if (!gg.need && gg.have == null)
        continue
      local art = null
      local hint = null
      local dim = false
      local tip = ""
      local click = null
      if (!gg.need) {
        // decided before: its building, greyed, not clickable
        art = artOf(cult, gg.have.level)
        dim = true
        tip = gg.name + ": " + gg.have.name + "\nDecided already - it cannot be changed now."
      }
      else if (gg.locked) {
        dim = true
        tip = "The land: a retained lord holds it - no countryside regime while he does."
      }
      else {
        if (gg.picked == null) {
          hint = gg.hint
          tip = gg.name + ": not yet decided - click to choose.\n" + gg.empty
        }
        else {
          art = artOf(cult, gg.picked.level)
          tip = gg.name + ": " + gg.picked.name + "\n" + shortDesc(gg.picked.desc) + "\nClick to change."
        }
        click = @() toggle(gg.id)
      }
      slots.append({
        pos = [((SLOT_X + i * (SLOT_W + SLOT_GAP)) * sx).tointeger(), (SLOT_Y * sy).tointeger()]
        children = frameSlot(cult, sw, sh, art, hint, open.get() == gg.id, dim, tip,
                             click == null ? @() null : click, null, dim)
      })
      i++
    }

    let bw = (BTN_W * sx).tointeger()
    let bh = (BTN_H * sy).tointeger()
    let textX = SLOT_X + i * (SLOT_W + SLOT_GAP) - SLOT_GAP + TEXT_GAP
    // only the inner parchment is ours: the native frame and its shadow show round it
    let inner = {
      rendObj = ROBJ_IMAGE
      image = Picture("ui_hd/tsardoms/arrows/" + cult + "_govbg.png")
      pos = [(IN_L * sx).tointeger(), (IN_T * sy).tointeger()]
      size = [((DW - IN_L - IN_R) * sx).tointeger(), ((DH - IN_T - IN_B) * sy).tointeger()]
    }
    let over = {
      pos = [st.gx, st.gy]
      size = [gw, gh]
      stopMouse = true
      children = [inner].extend(slots).extend([
        {
          pos = [(textX * sx).tointeger(), (TEXT_Y * sy).tointeger()]
          size = [((DW - textX - TEXT_R) * sx).tointeger(), ((DH - 2 * TEXT_Y) * sy).tointeger()]
          flow = FLOW_VERTICAL
          gap = (fs * 1.9).tointeger()
          children = [
            ntext("No regime", fs)
            ntext("This settlement currently awaits a decision about its future. Will you recognize the laws of the people, or negotiate a different arrangement?", fs)
          ]
        }
        {
          pos = [((DW - IN_R - 12.0 - BTN_W) * sx).tointeger(), ((DH - IN_B - 8.0 - BTN_H) * sy).tointeger()]
          children = confirmButton(ctl, cult, st.ready, missing, bw, bh, fs)
        }
      ])
    }

    // the option panel: the same governor panel, right under the first, the options in portrait frames
    let which = open.get()
    let opts = which == "cities" ? cityOpts : which == "land" ? landOpts : []
    local pop = null
    if (opts.len() > 0) {
      let room = 300.0                  // the text column keeps at least this; frames fill the rest
      local ow = SLOT_W
      if (opts.len() * (SLOT_W + SLOT_GAP) > DW - room)
        ow = (DW - room) / opts.len() - SLOT_GAP
      let ow2 = (ow * sx).tointeger()
      let oh2 = (SLOT_H * sy).tointeger()
      let frames = []
      local j = 0
      foreach (x in opts) {
        let xx = x
        frames.append({
          pos = [((SLOT_X + j * (ow + SLOT_GAP)) * sx).tointeger(), (SLOT_Y * sy).tointeger()]
          children = frameSlot(cult, ow2, oh2, artOf(cult, xx.o.level), null, xx.picked, false,
                               xx.o.name + "\n" + shortDesc(xx.o.desc),
                               function() {
                                 xx.pick()
                                 open.set("")
                                 hov.set(null)
                               },
                               @(on) hov.set(on ? xx.o : null))
        })
        j++
      }
      let popTextX = ((SLOT_X + opts.len() * (ow + SLOT_GAP) - SLOT_GAP + TEXT_GAP) * sx).tointeger()
      let h = hov.get()
      pop = {
        pos = [st.gx, st.gy + gh - (8 * sy).tointeger()]
        size = [gw, gh]
        rendObj = ROBJ_IMAGE
        image = Picture(panelArt)
        stopMouse = true
        children = frames.extend([{
          pos = [popTextX, (TEXT_Y * sy).tointeger()]
          size = [gw - popTextX - (TEXT_R * sx).tointeger(), ((DH - 2 * TEXT_Y) * sy).tointeger()]
          flow = FLOW_VERTICAL
          gap = (fs * 1.9).tointeger()
          children = [
            ntext(which == "cities" ? "How shall the cities be ruled?" : "How shall the land be held?", fs)
            ntext(h == null ? "Point at a frame to read it; click to choose." : h.name + ": " + shortDesc(h.desc), fs)
          ]
        }])
      }
    }

    // a clear rectangle over the whole settlement scroll: nothing in the settlement can be touched
    // until the choice is sealed; a click on it only folds an open option panel
    let blocker = {
      pos = [st.x, st.y]
      size = [st.w, st.h]
      rendObj = ROBJ_SOLID
      color = 0x00000000
      stopMouse = true
      behavior = Behaviors.Button
      onClick = @(_evt) open.set("")
    }
    // 2026-12-13 (Paul: "some subtle but long shadow under it to communicate lower panels are
    // blocked"): a soft dark fade below the lowest panel, over the blocked scroll
    let shadowTop = st.gy + (pop == null ? gh : 2 * gh - (8 * sy).tointeger())
    let strips = []
    let n = SHADOW_STEPS
    local stepH = (SHADOW_LEN * sy / n).tointeger()
    if (stepH < 1)
      stepH = 1
    for (local k = 0; k < n; k++) {
      let t = 1.0 - k.tofloat() / n
      let a = (SHADOW_ALPHA * t * t).tointeger()
      strips.append({ rendObj = ROBJ_SOLID, pos = [0, k * stepH], size = [gw, stepH], color = a << 24 })
    }
    let shadow = { pos = [st.gx, shadowTop], size = [gw, n * stepH], children = strips }
    return {
      watch = [state, open, hov]
      size = flex()
      children = [blocker, shadow, over, pop]
    }
  }

  // the frame sync is the root, so its same-frame opacity hides everything under it
  frameSync.size <- flex()
  frameSync.children <- [panel]
  return frameSync
}
