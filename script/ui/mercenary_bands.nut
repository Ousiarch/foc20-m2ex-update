// Band logos + confirm box over the mercenary camp building's details card. Controller:
// modules/mercenary_camps.nut (BandLogos). Registered through ::uiTools; ui/tools.nut calls
// this with the controller once per scene.
//
// One logo per band on this year's roll of the settlement's region group rides the 48px
// parchment band flush under the rule at the bottom of the BUILDING PICTURE block, centred on
// the picture (the government integration circles' anchor, 12 Dec 2026 round 4) - drawn ONLY
// while that card is open about the settlement's own mercenary camp (a left click from the
// settlement panel or a bare right-click alike). The letter inside is the band's initial; the
// tooltip carries the composition and the price. A greyed logo stays hoverable and explains
// itself (mustered already this year, or the empty purse). Clicking opens a
// confirm box, centred on the card: Confirm hires the WHOLE band at once - the coin is charged
// at the hire and the band ARRIVES ONE TURN LATER, a mercenary captain mustering by the camp
// with every roster card (Paul, 12 Dec 2026 night: "delay arrival by 1 turn"; the bands hire
// all year round, rerolled each winter).

let { px, text, flex, Behaviors, Watched, hud, Picture, Fonts } = require("ui.lib")

// Placement, 1080p pixels; nudge these if the cells foul the scroll's own chrome.
const CARD_W = 54          // the unit card inside a cell (native card art is 48x64)
const CARD_H = 72
const CELL_W = 56          // the cell = the card + its 1px frame; cards glued together (2026-12-12 round 4: no names under cards)
const CELL_H = 74          // the card part of the cell
const NAME_H = 28          // 2026-12-12: the band name, two lines at 11px, under the card
const PURSE = 22           // the purse overlay on the card corner (art 21x24)
const CELL_GAP = 0
const BAG_W = 36           // the money-bag hire button (art 21x24)
const BAG_ICON_W = 26
const BAG_ICON_H = 30
const BAG = "ui_hd/money.png"
const BADGE_H = 18         // the framed unit-count box on a card's corner
const BOX_PAD = 5          // inside the framed box that holds arrows + cells
const ARROW_W = 44         // the steel arrow plaques (art 52x48)
const ARROW_H = 40
const ARROW_GAP = 12       // arrow to the nearest cell
const PAGE = 3             // cells shown at once; the arrows page through the rest
const RULE_MID = 1         // the rule is ~2px tall and stt.ry is its BOTTOM edge
const ARROW_L = "ui_hd/tsardoms/band_arrow_l.png"
const ARROW_R = "ui_hd/tsardoms/band_arrow_r.png"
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
let CELL_FILL = rgb(239, 230, 207)   // the recruitment grid's pale parchment cell
let CELL_EDGE = rgb(185, 165, 126)
let SELECT = rgb(232, 200, 96)       // the yellow of a selected unit card
let DIM_TINT = 0xFF6E6A64            // an unavailable band's card, darkened
let BADGE_FILL = 0xE8201810          // the count box: near-black, slightly see-through
let BADGE_EDGE = rgb(216, 192, 74)   // framed in the tooltip's yellow
let BOX_FILL = rgb(214, 198, 160)    // the band box: a shade darker than the scroll's parchment

let label = @(str, size, color) text(str, {
  fontSize = px(size)
  color = color
  fontFx = FFT_NONE
})

// A chip; `on` = the picked look, `dim` = the not-allowed look (still hoverable, so the tooltip
// can explain why the hire cannot pass - the button always explains itself).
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
        println("mercenary bands panel: " + e)
      }
    }
    onHover = @(h) hud.tooltip(h ? tip : "")
    halign = ALIGN_CENTER
    valign = ALIGN_CENTER
    children = label(caption, 15, INK)
  }
}

// 2026-12-12 (Paul: "instead of standards render the first unit of the band", cards moved up to
// "overlap with the bottom of the picture, centred on the black bar underneath it"): each band
// is its FIRST unit card in a parchment recruitment-style cell. ×N = cards in the band. Hover =
// the yellow selection glow of a picked unit card; a band that cannot be hired is darkened but
// stays hoverable so the engine tooltip explains why. The pre-roll placeholder has no card and
// shows its letter instead.
// 2026-12-12 (Paul: "mercenary money bag should be an overlay icon on/off on the mercenary band,
// and it would be cool if we could fit the name of the band"): the purse rides the card's top-left
// corner - gold and live when the band can be hired (one click hires it, no confirm box), grey
// when it cannot. The name sits under the card in two small lines.
// 2026-12-12 round 2 (Paul: "Money icon on the mercenary band should be singular on the middle,
// clicking it should 'lock' the cards behind it making them grayer or desaturated and overlaying
// backgroudless money icon"): one bare purse in the middle of the card. Live = a small gold purse
// that swells on hover; one click hires. Hired = the card goes grey and a large purse sits over
// it (locked). Cannot hire = a small grey purse on the darkened card.
const PURSE_LOCK = 40
function purse(ctl, a, cardTip) {
  let sf = Watched(0)
  let id = a.id
  let on = a.allowed
  let locked = ("hired" in a) && a.hired
  let tip = on ? "Hire the " + a.name + " band for " + a.price + " florins"
           : locked ? "Hired: this band is yours this year" : cardTip
  return @() {
    watch = sf
    hplace = ALIGN_CENTER
    vplace = ALIGN_CENTER
    size = locked ? [px(PURSE_LOCK - 6), px(PURSE_LOCK)]
         : (on && (sf.get() & S_HOVER)) ? [px(PURSE + 4), px(PURSE + 8)] : [px(PURSE - 2), px(PURSE)]
    rendObj = ROBJ_IMAGE
    image = Picture(BAG)
    keepAspect = KEEP_ASPECT_FIT
    color = (on || locked) ? 0xFFFFFFFF : 0xB0808080
    behavior = Behaviors.Button
    onElemState = @(s) sf.set(s)
    onHover = @(h) hud.tooltip(h ? tip : cardTip)
    onClick = function(_evt) {
      if (!on)
        return
      hud.tooltip("")
      try {
        ctl.begin(id)
        ctl.confirm()
      }
      catch (e) {
        println("mercenary bands panel: " + e)
      }
    }
  }
}

// One band: card (count box bottom-right, purse top-left) over its name. Hovering the card gives
// the full band tooltip; a band that cannot be hired is darkened but stays hoverable.
function bandCell(ctl, a) {
  let sf = Watched(0)
  let card = ("card" in a) ? a.card : ""
  let count = ("count" in a) ? a.count : 0
  let dim = !a.allowed
  let tip = a.tip
  let isBand = a.id != "_winter"
  let hired = ("hired" in a) && a.hired
  return @() {
    watch = sf
    rendObj = ROBJ_BOX
    size = [px(CELL_W), px(CELL_H + NAME_H)]
    fillColor = CELL_FILL
    borderColor = (sf.get() & S_HOVER) ? SELECT : CELL_EDGE
    borderWidth = (sf.get() & S_HOVER) ? px(2) : px(1)
    behavior = Behaviors.Button
    onElemState = @(s) sf.set(s)
    onHover = @(h) hud.tooltip(h ? tip : "")
    flow = FLOW_VERTICAL
    halign = ALIGN_CENTER
    children = [
      {
        size = [px(CELL_W), px(CELL_H)]
        halign = ALIGN_CENTER
        valign = ALIGN_CENTER
        children = [
          card == "" ? label(a.letter, 22, dim ? MUTED : INK) : {
            rendObj = ROBJ_IMAGE
            image = Picture(card)
            size = [px(CARD_W), px(CARD_H)]
            keepAspect = KEEP_ASPECT_FIT
            color = hired ? 0xFFA8A8A8 : dim ? DIM_TINT : (sf.get() & S_HOVER) ? 0xFFFFFFFF : 0xFFE8E8E8
          }
          // hired: the card is washed grey under the lock purse
          !hired || card == "" ? null : {
            rendObj = ROBJ_SOLID
            size = [px(CARD_W), px(CARD_H)]
            color = 0x60D8D8D8
          }
          // 2026-12-12: the count in its own dark framed box on the card's corner
          count <= 0 ? null : {
            rendObj = ROBJ_BOX
            hplace = ALIGN_RIGHT
            vplace = ALIGN_BOTTOM
            margin = [0, px(2), px(2), 0]
            size = [SIZE_TO_CONTENT, px(BADGE_H)]
            minWidth = px(BADGE_H)
            padding = [0, px(4)]
            fillColor = BADGE_FILL
            borderColor = BADGE_EDGE
            borderWidth = px(1)
            halign = ALIGN_CENTER
            valign = ALIGN_CENTER
            children = text("x" + count, { fontSize = px(15), color = 0xFFF2E6A6, fontFx = FFT_NONE })
          }
          isBand ? purse(ctl, a, tip) : null
        ]
      }
      {
        rendObj = ROBJ_TEXTAREA
        behavior = Behaviors.TextArea
        preformatted = FMT_IGNORE_TAGS
        text = a.name
        size = [px(CELL_W - 4), px(NAME_H)]
        halign = ALIGN_CENTER
        valign = ALIGN_CENTER
        font = Fonts?.lazarus_sml ?? (Fonts?.verdana_sml ?? 0)   // 2026-12-12: Lazarus, like the scroll
        fontSize = px(12)
        color = dim ? MUTED : INK
      }
    ]
  }
}

// A steel arrow plaque (art cropped from the settlement scroll's own arrows). Greyed and inert
// when there is nothing further that way.
// 2026-12-12 round 4 (Paul: "i want ONE money icon, treat entire band as one purchase. we can add
// hourglass and number one. no need for names of units to be displayed, only the name of the band"):
// the box shows ONE band at a time - its name, then every unit card of the band glued in a row
// (count box on each), and ONE purse over the middle of the row. Hired and on its way = the cards
// go grey under an hourglass and "1" (arrives next turn); hired and arrived = grey only. The steel
// arrows page from band to band.
const HOUR_W = 28
const HOUR_H = 34
let HOURGLASS = "ui_hd/tsardoms/band_hourglass.png"
let LAZ_SML = Fonts?.lazarus_sml ?? (Fonts?.verdana_sml ?? 0)
let LAZ_MED = Fonts?.lazarus_med ?? (Fonts?.verdana_sml ?? 0)

function unitCard(u, grey, dim) {
  return {
    rendObj = ROBJ_BOX
    size = [px(CELL_W), px(CELL_H)]
    fillColor = CELL_FILL
    borderColor = CELL_EDGE
    borderWidth = px(1)
    halign = ALIGN_CENTER
    valign = ALIGN_CENTER
    children = [
      u.card == "" ? null : {
        rendObj = ROBJ_IMAGE
        image = Picture(u.card)
        size = [px(CARD_W), px(CARD_H)]
        keepAspect = KEEP_ASPECT_FIT
        color = grey ? 0xFFA8A8A8 : dim ? DIM_TINT : 0xFFF0F0F0
      }
      !grey ? null : { rendObj = ROBJ_SOLID, size = [px(CARD_W), px(CARD_H)], color = 0x60D8D8D8 }
      u.count <= 0 ? null : {
        rendObj = ROBJ_BOX
        hplace = ALIGN_RIGHT
        vplace = ALIGN_BOTTOM
        margin = [0, px(2), px(2), 0]
        size = [SIZE_TO_CONTENT, px(BADGE_H)]
        minWidth = px(BADGE_H)
        padding = [0, px(4)]
        fillColor = BADGE_FILL
        borderColor = BADGE_EDGE
        borderWidth = px(1)
        halign = ALIGN_CENTER
        valign = ALIGN_CENTER
        children = text("x" + u.count, { fontSize = px(15), color = 0xFFF2E6A6, fontFx = FFT_NONE })
      }
    ]
  }
}

function bandPanel(ctl, a, slots) {
  let sf = Watched(0)
  let isBand = a.id != "_winter"
  let hired = ("hired" in a) && a.hired
  let arriving = ("arriving" in a) && a.arriving
  let on = a.allowed
  let dim = !on && !hired
  let tip = a.tip
  let buyTip = on ? "Hire the " + a.name + " band for " + a.price + " florins - every card, arriving next turn"
             : hired ? (arriving ? "Hired: the band arrives next turn" : "Hired: this band is yours this year")
             : tip
  local units = ("cards" in a) ? a.cards : []
  if (units.len() == 0)
    units = [{ card = ("card" in a) ? a.card : "", count = ("count" in a) ? a.count : 0, name = a.name }]
  let cards = units.map(@(u) unitCard(u, hired, dim))
  let rowW = px(slots * CELL_W).tointeger()
  return @() {
    watch = sf
    flow = FLOW_VERTICAL
    gap = px(3)
    halign = ALIGN_CENTER
    children = [
      text(a.name, { font = LAZ_MED, fontSize = px(17), color = dim ? MUTED : INK, fontFx = FFT_NONE })
      {
        size = [rowW, px(CELL_H)]
        halign = ALIGN_CENTER
        valign = ALIGN_CENTER
        behavior = Behaviors.Button          // hovering the cards gives the band's whole tooltip
        onHover = @(h) hud.tooltip(h ? tip : "")
        children = [
          { flow = FLOW_HORIZONTAL, children = cards }
          !isBand ? label(a.letter, 22, MUTED)
          : hired ? (!arriving ? null : {
              flow = FLOW_HORIZONTAL
              gap = px(4)
              valign = ALIGN_CENTER
              padding = [px(2), px(6)]
              rendObj = ROBJ_BOX
              fillColor = BADGE_FILL
              borderColor = BADGE_EDGE
              borderWidth = px(1)
              children = [
                { rendObj = ROBJ_IMAGE, image = Picture(HOURGLASS), size = [px(HOUR_W), px(HOUR_H)], keepAspect = KEEP_ASPECT_FIT }
                text("1", { font = LAZ_MED, fontSize = px(24), color = 0xFFF2E6A6, fontFx = FFT_NONE })
              ]
            })
          : {
              rendObj = ROBJ_IMAGE
              image = Picture(BAG)
              size = (on && (sf.get() & S_HOVER)) ? [px(PURSE_LOCK - 2), px(PURSE_LOCK + 4)] : [px(PURSE_LOCK - 8), px(PURSE_LOCK - 4)]
              keepAspect = KEEP_ASPECT_FIT
              color = on ? 0xFFFFFFFF : 0xB0808080
              behavior = Behaviors.Button
              onElemState = @(v) sf.set(v)
              onHover = @(h) hud.tooltip(h ? buyTip : tip)
              onClick = function(_evt) {
                if (!on)
                  return
                hud.tooltip("")
                try {
                  ctl.begin(a.id)
                  ctl.confirm()
                }
                catch (e) {
                  println("mercenary bands panel: " + e)
                }
              }
            }
        ]
      }
    ]
  }
}

// ==== 2026-12-12 round 5: the hidden "Bands" tab ======================================================
// Paul: "what if the bands was a hidden second 'tab'?" (faction-overview screenshot), then "Yes,
// build it". Two tabs ride the camp card's top edge, just above the building picture - "Camp" (the
// card as the engine draws it, nothing over the picture) and "Bands". The Bands page covers the
// picture and the text with a framed parchment list in the faction overview's manner: one row per
// band - its first card as the portrait, the band name and its unit cards (xN), a status column,
// the price, and ONE purse that hires the whole band (hourglass + 1 once hired and on its way).
// 2026-12-13 simplified: band slots in the picture's bottom-right corner
const SLOT_W = 64          // 2026-12-13: the native unit card size (48x64 logical = 64x85 at 1080p)
const SLOT_H = 85
const PLATE_H = 17         // the coin + price plate under a slot
const SLOT_GAP = 3
// 2026-12-13: the picture rect the walk finds includes its frame (and a little more), so the
// row is inset past the frame onto the image itself (measured on 1080p: ~26px right, ~22px bottom)
// 2026-12-13: equal ~10px gap to the image's inner edge on both sides (frame ~33 right, ~28 bottom)
const SLOT_INSET_X = 46   // 2026-12-13: +3 left (Paul)
const SLOT_INSET_Y = 38
let SLOT_EDGE = rgb(190, 168, 145)   // the recruitment grid's thin cell line
const BACK_PAD = 4         // 2026-12-13: the ochre backing round the slots
let BACKING = "ui_hd/tsardoms/band_backing.png"   // the governor panel's parchment, behind the cards
let BACK_EDGE = rgb(150, 120, 90)
let PALE_VEIL = 0x55555555 // 2026-12-13: a light white veil - lifts the darks, whites stay white   // 2026-12-13: daRg colours are premultiplied - 0x55FFFFFF added full white
let PLATE_FILL = 0xD0201810
// 2026-12-13 B2 strip
const STRIP_H = 108        // 2026-12-13 final: one card cell (78) + price line + padding
const STRIP_ARROW_W = 34   // the CYCLE highlight sprite (27x42) scaled with the arrow (24x31 -> 30x39)
const STRIP_ARROW_H = 52
let STRIP_FILL = 0xF0D6C6A0
const TAB_W = 150
const TAB_H = 32
const TAB_GAP = 2
const TAB_LIFT = 2         // tabs overlap the page top by this much
const PAGE_X = 30          // page inset from the card's left edge
const PAGE_RIGHT = 62      // page inset from the card's right edge (clears the card's scrollbar)
const PAGE_BOTTOM = 36     // page inset from the card's bottom
const ORN = 8              // the ornament frame round the page
const ROW_H = 86
const HEAD_H = 24
const COL_STATUS = 190
const COL_PRICE = 84
const COL_BUY = 60
const CHIP_CW = 27         // a unit chip in the row: half a card
const CHIP_CH = 36
let TAB_ON = "ui_hd/tsardoms/band_tab_on.png"
let TAB_OFF = "ui_hd/tsardoms/band_tab_off.png"
let ORN_H = "ui_hd/tsardoms/band_orn_h.png"
let ORN_V = "ui_hd/tsardoms/band_orn_v.png"
let PAGE_PARCH = "ui_hd/tsardoms/gov_parch.png"
let RULE = rgb(40, 28, 16)

let laz = @(str, size, color) text(str, { font = LAZ_MED, fontSize = px(size), color = color, fontFx = FFT_NONE })

function tabButton(caption, on, onClick) {
  let sf = Watched(0)
  return @() {
    watch = sf
    size = [px(TAB_W), px(TAB_H)]
    rendObj = ROBJ_IMAGE
    image = Picture(on ? TAB_ON : TAB_OFF)
    color = on || (sf.get() & S_HOVER) ? 0xFFFFFFFF : 0xFFD8D0C8
    behavior = Behaviors.Button
    onElemState = @(v) sf.set(v)
    onHover = @(h) hud.tooltip(h ? (caption == "Bands" ? "The mercenary bands mustered at this camp" : "The camp itself") : "")
    onClick = function(_evt) {
      hud.tooltip("")
      onClick()
    }
    halign = ALIGN_CENTER
    valign = ALIGN_CENTER
    padding = [px(6), 0, 0, 0]
    children = laz(caption, 17, on ? INK : rgb(70, 50, 34))
  }
}

function chipCard(u, grey, dim) {
  return {
    size = [px(CHIP_CW), px(CHIP_CH)]
    rendObj = ROBJ_BOX
    fillColor = CELL_FILL
    borderColor = CELL_EDGE
    borderWidth = px(1)
    children = [
      u.card == "" ? null : {
        rendObj = ROBJ_IMAGE
        image = Picture(u.card)
        size = flex()
        keepAspect = KEEP_ASPECT_FIT
        color = grey ? 0xFFA8A8A8 : dim ? DIM_TINT : 0xFFF0F0F0
      }
      u.count <= 1 ? null : {
        rendObj = ROBJ_BOX
        hplace = ALIGN_RIGHT
        vplace = ALIGN_BOTTOM
        fillColor = BADGE_FILL
        padding = [0, px(2)]
        children = text("x" + u.count, { fontSize = px(11), color = 0xFFF2E6A6, fontFx = FFT_NONE })
      }
    ]
  }
}

function bandRow(ctl, a, w) {
  let sf = Watched(0)
  let isBand = a.id != "_winter"
  let hired = ("hired" in a) && a.hired
  let arriving = ("arriving" in a) && a.arriving
  let on = a.allowed
  let dim = !on && !hired
  let tip = a.tip
  local units = ("cards" in a) ? a.cards : []
  local status = ""
  local sub = ""
  if (!isBand) {
    status = "Not mustered yet"
    sub = "The bands muster with the winter"
  }
  else if (hired && arriving) {
    status = "Hired"
    sub = "Arrives next turn"
  }
  else if (hired) {
    status = "Hired"
    sub = "Yours this year"
  }
  else if (on) {
    status = "Available"
    sub = "Arrives the turn after the hire"
  }
  else {
    status = "Unavailable"
    sub = a.price > 0 ? "The treasury cannot afford it" : "No roster"
  }
  let portrait = units.len() > 0 ? units[0].card : (("card" in a) ? a.card : "")
  let buyTip = on ? "Hire the " + a.name + " band for " + a.price + " florins - every card, arriving next turn" : tip
  let nameW = w - px(ROW_H - 10 + COL_STATUS + COL_PRICE + COL_BUY + 4 * 8).tointeger()
  let buy = @() !isBand ? null
    : hired ? (!arriving ? null : {
        flow = FLOW_HORIZONTAL
        gap = px(3)
        valign = ALIGN_CENTER
        children = [
          { rendObj = ROBJ_IMAGE, image = Picture(HOURGLASS), size = [px(HOUR_W - 6), px(HOUR_H - 6)], keepAspect = KEEP_ASPECT_FIT }
          laz("1", 22, INK)
        ]
      })
    : {
        rendObj = ROBJ_IMAGE
        image = Picture(BAG)
        size = (on && (sf.get() & S_HOVER)) ? [px(36), px(42)] : [px(30), px(35)]
        keepAspect = KEEP_ASPECT_FIT
        color = on ? 0xFFFFFFFF : 0xB0808080
        behavior = Behaviors.Button
        onElemState = @(v) sf.set(v)
        onHover = @(h) hud.tooltip(h ? buyTip : "")
        onClick = function(_evt) {
          if (!on)
            return
          hud.tooltip("")
          try {
            ctl.begin(a.id)
            ctl.confirm()
          }
          catch (e) {
            println("mercenary bands panel: " + e)
          }
        }
      }
  return @() {
    watch = sf
    size = [w, px(ROW_H)]
    flow = FLOW_HORIZONTAL
    gap = px(8)
    valign = ALIGN_CENTER
    rendObj = ROBJ_SOLID
    color = hired ? 0x30808080 : 0x00000000
    behavior = Behaviors.Button             // the whole row carries the band's full tooltip
    onHover = @(h) hud.tooltip(h ? tip : "")
    children = [
      {                                     // portrait: the band's first card
        size = [px(ROW_H - 10), px(ROW_H - 10)]
        rendObj = ROBJ_BOX
        fillColor = CELL_FILL
        borderColor = FRAME
        borderWidth = px(1)
        halign = ALIGN_CENTER
        valign = ALIGN_CENTER
        children = portrait == "" ? laz(a.letter, 24, MUTED) : {
          rendObj = ROBJ_IMAGE
          image = Picture(portrait)
          size = [px(CARD_W), px(CARD_H)]
          keepAspect = KEEP_ASPECT_FIT
          color = hired ? 0xFFA8A8A8 : dim ? DIM_TINT : 0xFFFFFFFF
        }
      }
      {                                     // name + the band's unit cards
        size = [nameW, SIZE_TO_CONTENT]
        flow = FLOW_VERTICAL
        gap = px(4)
        children = [
          laz(a.name + (isBand ? " band" : ""), 18, dim ? MUTED : INK)
          { flow = FLOW_HORIZONTAL, children = units.map(@(u) chipCard(u, hired, dim)) }
        ]
      }
      {                                     // status
        size = [px(COL_STATUS), SIZE_TO_CONTENT]
        flow = FLOW_VERTICAL
        gap = px(2)
        children = [laz(status, 17, INK), laz(sub, 14, MUTED)]
      }
      {                                     // price
        size = [px(COL_PRICE), SIZE_TO_CONTENT]
        children = !isBand ? null : laz("" + a.price + " fl.", 16, dim ? MUTED : INK)
      }
      {
        size = [px(COL_BUY), px(ROW_H)]
        halign = ALIGN_CENTER
        valign = ALIGN_CENTER
        children = buy()
      }
    ]
  }
}

function arrow(art, on, tip, onClick) {
  let sf = Watched(0)
  return @() {
    watch = sf
    rendObj = ROBJ_IMAGE
    image = Picture(art)
    size = [px(ARROW_W), px(ARROW_H)]
    color = !on ? 0x80909090 : (sf.get() & S_HOVER) ? 0xFFFFFFFF : 0xFFD8D8D8
    behavior = Behaviors.Button
    onElemState = @(s) sf.set(s)
    onClick = function(_evt) {
      if (on)
        onClick()
    }
    onHover = @(h) hud.tooltip(h && on ? tip : "")
  }
}

// The picked band, by id; null when the box is closed or the id went stale.
function findAction(actions, id) {
  foreach (a in actions)
    if (a.id == id)
      return a
  return null
}

return function(ctlScene) {
  // 2026-12-15 reload fix (Paul: the little recruitment boxes vanished after a mid-campaign script
  // reload): the controller captured at scene binding dies with its script world. Re-resolve the
  // LIVE controller from ::uiTools on every frame - each new world rewrites that entry - and fall
  // back to the scene-bound object when the table is not reachable from here.
  local ctl = ctlScene
  local rebind = function() {
    try {
      local ent = ::uiTools.mercBands
      if (ent != null && "ctl" in ent && ent.ctl != null) {
        if (ent.ctl != ctl) {
          println("mercenary bands panel: controller re-bound" + (ctl == ctlScene ? " after a script reload" : ""))
          ctl = ent.ctl
        }
        return ent.ctl
      }
    }
    catch (_e) {}
    return ctl
  }
  let state = Watched(null)
  let page = Watched(0)           // 2026-12-12: which PAGE of bands the arrows show
  let sel = Watched("")           // 2026-12-12: the picked band id the money bag hires
  let tab = Watched("camp")       // 2026-12-12 round 5: "camp" = the card as drawn, "bands" = the list
  local pageCity = ""
  local lastKey = ""

  let frameSync = {
    behavior = Behaviors.RtPropUpdate
    update = function() {
      rebind()
      local st = null
      try {
        st = ctl.frame()
      }
      catch (e) {
        println("mercenary bands panel: " + e)
      }
      let key = st == null ? "" : st.key
      if (key != lastKey) {
        lastKey = key
        // a different settlement's camp opens on the first page again
        let city = st == null ? "" : st.city
        if (city != pageCity) {
          pageCity = city
          page.set(0)
          sel.set("")
          tab.set("camp")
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
      // the confirm box: the band costs real money, so it never fires on a stray logo click.
      let body = []
      body.append(label("Hire the " + act.name + " Band", 20, INK))
      body.append(label("The band is hired now and arrives next turn by the camp at", 14, INK))
      body.append(label(st.city + " - a mercenary captain with:", 14, INK))
      foreach (line in act.compLines)
        body.append(label(line, 14, INK))
      body.append(label("Cost: " + act.price + " florins, charged at once.", 14, MUTED))
      body.append(label("One muster per band here per year; the hire is final.", 14, MUTED))
      body.append({
        flow = FLOW_HORIZONTAL
        gap = px(12)
        children = [
          chip("Confirm", "Hire the band now: the captain and every card arrive next turn", true, @() ctl.confirm())
          chip("Later", "Hide the box until a logo is clicked again", false, @() ctl.later())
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
    // 2026-12-13 simplified (Paul: "lets have the cards appear near bottom right corner of the
    // picture, and apart from desaturation of the card you should make it pale ... Hourglasses
    // to the top left like in classic recruitment. Depending on the tier ... 2 or 4 slots. When
    // nobody is to hire the empty slots are visible"): a row of slots in the picture's
    // bottom-right corner - 2 on the camp, 4 on the barracks (st.slots). A slot holds one band:
    // its first card on the culture's pale card ground (STRAT_CARD_SELECTED_BACKGROUND), with
    // the coin stack + price on a dark plate under it. Click = hire the whole band: the card goes
    // grey (picSaturate 0) and pale (a light veil lifts its blacks), the purse sits in its middle
    // as a marker, and the culture's hourglass + "1" rides its top-left until the band arrives.
    // Click again while it is on its way = cancel and refund. Empty slots show the bare ground.
    let cult = st?.cult ?? "eastern_european"
    let coinArt = "ui_hd/tsardoms/arrows/" + cult + "_cost.png"
    let timeArt = "ui_hd/tsardoms/arrows/" + cult + "_time.png"
    // 2026-12-13 (Paul): one generic slot ground for every culture - the recruitment panel's own cell
    let slotArt = "ui_hd/tsardoms/band_slot.png"
    let slots = st?.slots ?? 4
    let bands = []
    local winterTip = ""
    foreach (x in st.actions) {
      if (x.id == "_winter")
        winterTip = x.tip
      else
        bands.append(x)
    }
    let cw = px(SLOT_W).tointeger()
    let ch = px(SLOT_H).tointeger()
    let plateH = px(PLATE_H).tointeger()

    // 2026-12-13 (Paul: "add an inner shadow to the slots, to make the slots seem carved in"):
    // dark bands fading in from the top and left edges, a faint light line on the bottom and
    // right - the slot reads as sunk into the ochre backing.
    let carve = {
      size = flex()
      children = [
        { rendObj = ROBJ_SOLID, size = [flex(), px(1)], color = 0x70000000 }
        { rendObj = ROBJ_SOLID, size = [flex(), px(1)], pos = [0, px(1)], color = 0x40000000 }
        { rendObj = ROBJ_SOLID, size = [flex(), px(1)], pos = [0, px(2)], color = 0x20000000 }
        { rendObj = ROBJ_SOLID, size = [px(1), flex()], color = 0x70000000 }
        { rendObj = ROBJ_SOLID, size = [px(1), flex()], pos = [px(1), 0], color = 0x40000000 }
        { rendObj = ROBJ_SOLID, size = [px(1), flex()], pos = [px(2), 0], color = 0x20000000 }
        { rendObj = ROBJ_SOLID, size = [flex(), px(1)], vplace = ALIGN_BOTTOM, color = 0x50505050 }
        { rendObj = ROBJ_SOLID, size = [px(1), flex()], hplace = ALIGN_RIGHT, color = 0x50505050 }
      ]
    }

    let emptySlot = function() {
      let tip = "Empty band slot: the camp's slots refill each winter, when new mercenary bands muster here."
      return {
        rendObj = ROBJ_BOX
        size = [cw, ch]
        fillColor = 0
        borderColor = SLOT_EDGE
        borderWidth = px(1)
        children = [ { rendObj = ROBJ_IMAGE, image = Picture(slotArt), size = flex() }, carve ]
        behavior = Behaviors.Button
        onHover = @(h) hud.tooltip(h ? tip : "")
      }
    }

    let bandSlot = function(a) {
      let sf = Watched(0)
      let hired = (a?.hired ?? 0) == 1
      let arriving = (a?.arriving ?? 0) == 1
      let dim = !a.allowed && !hired
      return @() {
        watch = sf
        children = [
          {
            size = [cw, ch]
            rendObj = ROBJ_IMAGE
            image = Picture(slotArt)
            behavior = Behaviors.Button
            onElemState = @(v) sf.set(v)
            onHover = @(h) hud.tooltip(h ? a.tip : "")
            onClick = function(_evt) {
              hud.tooltip("")
              try {
                ctl.toggle(a.id)
              }
              catch (e) {
                println("mercenary bands panel: " + e)
              }
            }
            children = [
              a.card == "" ? null : {
                rendObj = ROBJ_IMAGE
                image = Picture(a.card)
                size = flex()
                keepAspect = KEEP_ASPECT_FIT
                picSaturate = hired ? 0.0 : 1.0
                color = dim ? DIM_TINT : 0xFFFFFFFF
              }
              !hired ? null : { rendObj = ROBJ_SOLID, size = flex(), color = PALE_VEIL }
              carve
              !hired ? null : {
                rendObj = ROBJ_IMAGE
                image = Picture(BAG)
                size = [px(30), px(35)]
                hplace = ALIGN_CENTER
                vplace = ALIGN_CENTER
              }
              !arriving ? null : {
                pos = [px(2), px(2)]
                flow = FLOW_HORIZONTAL
                valign = ALIGN_CENTER
                gap = px(1)
                children = [
                  { rendObj = ROBJ_IMAGE, image = Picture(timeArt), size = [px(16), px(17)] }
                  text("1", { fontSize = px(14), color = 0xFFFFFFFF, fontFx = FFT_GLOW, fontFxColor = 0xFF000000 })
                ]
              }
              !(sf.get() & S_HOVER) ? null : {
                rendObj = ROBJ_FRAME
                size = flex()
                color = SELECT
                borderWidth = px(2)
              }
            ]
          }
          {
            size = [cw, plateH]
            pos = [0, ch - plateH]
            rendObj = ROBJ_SOLID
            color = PLATE_FILL
            flow = FLOW_HORIZONTAL
            halign = ALIGN_CENTER
            valign = ALIGN_CENTER
            gap = px(2)
            children = [
              { rendObj = ROBJ_IMAGE, image = Picture(coinArt), size = [px(8), px(15)] }
              text("" + a.price, { fontSize = px(13), color = dim ? 0xFFB0A080 : 0xFFF2E6A6, fontFx = FFT_NONE })
            ]
          }
        ]
      }
    }

    let cells = []
    for (local i = 0; i < slots; i++)
      cells.append(i < bands.len() ? bandSlot(bands[i]) : emptySlot())
    let gap = px(SLOT_GAP).tointeger()
    let insetX = px(SLOT_INSET_X).tointeger()
    let insetY = px(SLOT_INSET_Y).tointeger()
    let rowW = slots * cw + (slots - 1) * gap
    let pad = px(BACK_PAD).tointeger()
    let row = {
      pos = [st.px + st.pw - rowW - insetX - pad, st.py + st.ph - ch - insetY - pad]
      size = [rowW + 2 * pad, ch + 2 * pad]
      children = [
        { rendObj = ROBJ_IMAGE, image = Picture(BACKING), size = flex() }
        { rendObj = ROBJ_FRAME, size = flex(), color = BACK_EDGE, borderWidth = px(1) }
        { pos = [pad, pad], flow = FLOW_HORIZONTAL, gap = gap, children = cells }
      ]
    }
    return { watch = state, size = flex(), children = [row] }
  }

  // the frame sync is the root, so its same-frame opacity hides everything under it
  frameSync.size <- flex()
  frameSync.children <- [overlay]
  return frameSync
}
