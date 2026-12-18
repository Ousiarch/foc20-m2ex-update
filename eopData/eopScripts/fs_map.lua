-- Tsardoms: faction-select screen, layout v6 (dossier left, map centre, parchment scroll right).
--
-- Pure script, no engine changes. The native page (mtw2.lnt, ImpCam_choose_faction) keeps only what the
-- engine must own: the menu frame and logo, the difficulty / advice dropdowns, the tick boxes and the
-- Back / Start arrows.
--   * the page art (_M2_FS_PANELS.tga) already holds the whole-map view in its silver frame and the options
--     outline, so the page opens complete; the dossier box and the scroll appear once a faction is chosen
--   * no emblems on the map: the chosen faction's emblem is large in the dossier, its diplomacy shows the
--     others as small emblems (hover one: name + it lights on the map)
--   * map: choosing a realm zooms in gently (10%), centred on it as far as the map edge allows; hover, choose
--   * nothing is chosen when the page opens; hovering lifts a realm; choosing one keeps it and its vassals /
--     clients (descr_strat protect / protectorate_of / client_of) at full colour inside ONE outline in its
--     descr_sm_factions colour, everyone else 15% desaturated; swords mark the cities its victory needs
--     (long or short campaign, following the toggle)
--   * non-playable factions are shown in full colour like the rest, never lift on hover and cannot be chosen; clicking
--     one shows its emblem and name over its capital until the next click (hovering it in diplomacy does too)
--   * victory targets: hovering the dossier's Victory section raises the target regions on the map and puts a
--     banner in the faction's own colour on each city (hover one: its region outlined)
--   * dossier: portrait, faction name, capital, settlements, religion, outlive, victory + long/short toggle, diplomacy
--     (hovering a name lights that realm on the map), strengths / weaknesses
--   * scroll: emblem, leader portrait + name, official and native name, history (mouse wheel scrolls it)
-- The choice goes to M2TWEOP.getOptions2().playerFactionID (what the native faction buttons write); the
-- toggle to M2TWEOP.getOptions1().uiWinConditions (true = short).
-- Layout numbers are 1920x1080 design pixels; they scale with the screen like the stretched menu.
--
-- HOTSEAT (page ImpCam_choose_faction_hotseat): only the map. No zoom, no side panels. Clicking a realm adds or
-- removes it; once anything is picked everyone else is greyed (50% desaturated, faded). Left: the same dossier as
-- the single-player page, for the hovered realm (else the last pick). Right: the picked factions as striped rows,
-- Player 1, 2, ... (hover lights the realm, click drops it). Each pick is written straight into the engine's
-- hotseat player list (options2:setHotseatPlayer, the same list the native faction buttons tick), so the game
-- starts with exactly those factions human. Humans-first turn order: world.open() moves the hotseat factions to the
-- front of the turn list, but only while the `closeAfterSave` preference is on - so it is switched on just for the
-- campaign start (onNewGameStart) and put back the moment the map is up, before any handover save could read it.
-- Each row also carries an AI badge (right edge): clicking it marks that faction for the MCP AI bridge
-- (ai_bridge.nut) - a red wax seal with "AI" means the bridge plays it, a faint circle means a human does. The
-- marked set is written to ai_bridge/config.txt (factions = internal names) on every toggle and at campaign start.
--
-- PAGE DETECTION. No script event says which front-end page is open, so this follows the menu: every
-- navigating button's rectangle from mtw2.lnt is baked into fs_map_data.nav; left-button releases and Esc
-- drive a page stack. Reset points: onGameInit / onExitToMenu, onNewGameStart / onLoadSaveFile.

local D = require("fs_map_data")
local M = {}

-- ---------------------------------------------------------------- tuning
local ZOOM      = 2.6      -- fixed zoom for small realms / empty clicks
local FLY_TIME  = 0.7
local DATE_TEXT = (D.date and D.date ~= "") and D.date or "1448 AD"
local DEBUG     = false
-- the click that opens the page comes before the engine has built it (it loads the campaign's faction
-- data first, in one long frame). Draw only after that hitch, or after a fallback delay.
local LOAD_HITCH   = 0.15  -- a frame this long (s) = the page being built
local LOAD_FALLBACK = 0.8  -- s: show anyway if no hitch was seen (the page art already shows the framed map meanwhile)

-- design-space layout (1920x1080)
local L = {
    dossier = { 70, 268, 450, 548 },
    frame   = { 550, 268, 820, 548 },
    box     = { 566, 284, 788, 516 },    -- map, inside a 16 px silver frame
    scroll  = { 1400, 268, 450, 548 },
    options = { 550, 860, 820, 126 },    -- outline only: the native dropdowns sit inside it
    date    = { 1890, 100 },             -- right-aligned
}

-- ---------------------------------------------------------------- helpers
local MW, MH, CELL = D.mapW, D.mapH, D.cell
local BOX_AR = L.box[3] / L.box[4]
local function col(r, g, b, a)
    local v = ((a * 256 + b) * 256 + g) * 256 + r
    if v >= 2147483648 then v = v - 4294967296 end
    return v
end
local C = {
    gold = col(217, 182, 94, 255), light = col(232, 220, 192, 255), muted = col(195, 180, 142, 255),
    line = col(127, 144, 127, 204), panel = col(12, 16, 12, 214), well = col(15, 20, 15, 230), wellHot = col(48, 60, 48, 240),
    wellOn = col(60, 74, 60, 255), edgeOn = col(185, 199, 168, 230), off = col(143, 154, 134, 255), shade = col(0, 0, 0, 160),
    ink = col(43, 29, 18, 255), red = col(114, 33, 22, 255), brown = col(90, 58, 28, 255),
    ring = col(20, 12, 7, 255), ringSel = col(217, 182, 94, 255), ringHov = col(255, 246, 220, 255), ringNP = col(70, 64, 56, 255),
    halo = col(243, 231, 204, 235), dark = col(29, 18, 12, 255), shadowSoft = col(0, 0, 0, 70), shadowCore = col(0, 0, 0, 110),
    silverHi = col(214, 218, 222, 255), silverLo = col(118, 122, 128, 255), silverLine = col(236, 239, 242, 255), silverDark = col(38, 40, 44, 255),
    sword = col(226, 210, 150, 255), swordEdge = col(25, 16, 10, 255),
}
local function log(msg) if DEBUG then print("fs_map: " .. msg) end end

local root = M2TWEOP.getModPath():gsub("\\", "/")
local tex = {}
local function texture(rel)
    if not rel or rel == "" then return nil end
    local t = tex[rel]
    if t == nil then
        local ok, w, h, img = pcall(M2TWEOP.loadTexture, root .. "/" .. rel)
        t = (ok and img) or false
        if not t then print("fs_map: could not load " .. rel) end
        tex[rel] = t
    end
    return t or nil
end
local function dropTexture(rel) local t = tex[rel]; if t then pcall(M2TWEOP.unloadTexture, t) end; tex[rel] = nil end

local byKey, bySlot, byId = {}, {}, {}
for _, o in ipairs(D.owners) do byKey[o.key] = o; bySlot[o.slot] = o; if o.playable then byId[o.id] = o end end
local function nameOf(k) local o = byKey[k]; return o and o.name or k end

-- ---------------------------------------------------------------- fonts (Lazarus, the mod's UI face)
local FONT = {}
function M.onLoadingFonts()
    local io = ImGui.GetIO()
    local dir = root .. "/data/fonts/"
    local function add(name, file, size)
        local ok, f = pcall(function() return io.Fonts:AddFontFromFileTTF(dir .. file, size) end)
        if ok and f then FONT[name] = f else print("fs_map: font " .. file .. " not loaded") end
    end
    add("label", "Lazarus-Regular.ttf", 22)
    add("body", "Lazarus-Regular.ttf", 19)
    add("small", "Lazarus-Regular.ttf", 17)
    add("italic", "Lazarus-Italic.ttf", 17)
    add("title", "Lazarus-Regular.ttf", 26)
end
local function font(name) local f = FONT[name]; if f then ImGui.PushFont(f) end; return f ~= nil end
local function unfont(pushed) if pushed then ImGui.PopFont() end end

-- ---------------------------------------------------------------- page tracking
local stack = {}
local function top() return stack[#stack] end
local function setRoot(p) stack = { p }; log("page = " .. tostring(p)) end
local function push(p) stack[#stack + 1] = p; log("page -> " .. p) end
local function pop() if #stack > 1 then stack[#stack] = nil end; log("page <- " .. tostring(top())) end
setRoot("main_menu")
local function onFactionPage() return D.factionPages[top()] == true end
local function inside(px, py, r) return px >= r[1] and py >= r[2] and px < r[1] + r[3] and py < r[2] + r[4] end
local function trackNav(mx, my, overMap)
    if ImGui.IsKeyPressed(ImGuiKey.Escape, false) then if top() ~= "main_menu" then pop() end; return end
    if not ImGui.IsMouseReleased(0) or overMap then return end
    local io = ImGui.GetIO()
    local vx, vy = mx * 1024 / io.DisplaySize.x, my * 768 / io.DisplaySize.y   -- menu is stretched from 1024x768
    local pieces = D.nav[top()]
    if not pieces then return end
    for _, r in ipairs(pieces) do
        if inside(vx, vy, r) then if r[5] == "<back>" then pop() else push(r[5]) end; return end
    end
end

-- ---------------------------------------------------------------- view / zoom (map px)
local HOME = { 0, 0, MW, math.min(MH, MW / BOX_AR) }     -- full width; the empty Sahara strip is cropped
local vb = { HOME[1], HOME[2], HOME[3], HOME[4] }
local fly, zoomed = nil, false
local function clampView(x, y, w, h)
    if w > MW then w = MW; h = MW / BOX_AR end
    if h > MH then h = MH; w = MH * BOX_AR end
    return { math.max(0, math.min(x, MW - w)), math.max(0, math.min(y, MH - h)), w, h }
end
local function flyTo(t) fly = { from = { vb[1], vb[2], vb[3], vb[4] }, to = t, t = 0 } end
local function zoomAt(cx, cy) local w = MW / ZOOM; zoomed = true; flyTo(clampView(cx - w / 2, cy - w / BOX_AR / 2, w, w / BOX_AR)) end
local function zoomOut() zoomed = false; flyTo({ HOME[1], HOME[2], HOME[3], HOME[4] }) end
local REALM_ZOOM = 1.1     -- choosing a faction: a gentle zoom, centred on its realm as far as the map edge allows
local function zoomRealm(o)
    local e = o.ext
    local w = HOME[3] / REALM_ZOOM
    local h = w / BOX_AR
    zoomed = true
    flyTo(clampView(e[1] + e[3] / 2 - w / 2, e[2] + e[4] / 2 - h / 2, w, h))
end
local function ease(t) if t < 0.5 then return 4 * t * t * t end local u = -2 * t + 2; return 1 - u * u * u / 2 end
local function stepFly(dt)
    if not fly then return end
    fly.t = math.min(1, fly.t + dt / FLY_TIME)
    local e = ease(fly.t)
    for i = 1, 4 do vb[i] = fly.from[i] + (fly.to[i] - fly.from[i]) * e end
    if fly.t >= 1 then fly = nil end
end
local function ownerAt(mx, my)
    local row = D.hit[math.floor(my / CELL) + 1]
    if not row then return nil end
    local x = math.floor(mx / CELL)
    for i = 1, #row, 3 do
        if x < row[i] then return nil end
        if x < row[i + 1] then return bySlot[row[i + 2]] end
    end
    return nil
end
local function drawLayer(img, r, ox, oy, k)
    local x0, y0 = math.max(r[1], vb[1]), math.max(r[2], vb[2])
    local x1, y1 = math.min(r[1] + r[3], vb[1] + vb[3]), math.min(r[2] + r[4], vb[2] + vb[4])
    if x1 <= x0 or y1 <= y0 then return end
    ImGui.SetCursorScreenPos(ox + (x0 - vb[1]) * k, oy + (y0 - vb[2]) * k)
    ImGui.Image(img, (x1 - x0) * k, (y1 - y0) * k, (x0 - r[1]) / r[3], (y0 - r[2]) / r[4], (x1 - r[1]) / r[3], (y1 - r[2]) / r[4])
end

-- ---------------------------------------------------------------- text helpers (current font)
local function textW(s) local w = ImGui.CalcTextSize(s); return w end
local wrapCache, wrapCount = {}, 0
local function wrapRaw(s, width)
    local out, line = {}, ""
    for para in (s .. "\n"):gmatch("(.-)\n") do
        for word in para:gmatch("%S+") do
            local try = line == "" and word or (line .. " " .. word)
            if textW(try) > width and line ~= "" then out[#out + 1] = line; line = word else line = try end
        end
        out[#out + 1] = line; line = ""
    end
    while #out > 0 and out[#out] == "" do out[#out] = nil end
    return out
end
local function wrap(s, width)
    local key = s .. "\0" .. math.floor(width) .. "\0" .. ImGui.GetFontSize()
    local hit = wrapCache[key]
    if hit then return hit end
    if wrapCount > 400 then wrapCache, wrapCount = {}, 0 end  -- bounded: a few factions' worth of text
    hit = wrapRaw(s, width); wrapCache[key] = hit; wrapCount = wrapCount + 1
    return hit
end
local function textBlock(dl, s, x, y, width, colr, lh, shadow)
    local lines = wrap(s, width)
    for i, l in ipairs(lines) do
        if shadow then dl:AddText(x + 1, y + (i - 1) * lh + 1, C.shade, l) end
        dl:AddText(x, y + (i - 1) * lh, colr, l)
    end
    return y + #lines * lh
end
local function shadowText(dl, x, y, colr, s) dl:AddText(x + 1, y + 1, C.shade, s); dl:AddText(x, y, colr, s) end
local function haloText(dl, x, y, s)
    for _, o in ipairs({ { -2, 0 }, { 2, 0 }, { 0, -2 }, { 0, 2 }, { -1, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 } }) do dl:AddText(x + o[1], y + o[2], C.halo, s) end
    dl:AddText(x, y, C.dark, s)
end

-- ---------------------------------------------------------------- state
local chosen = nil            -- nothing chosen when the page opens
local hoverMap, hoverPanel = nil, nil
local peek = nil              -- the non-playable realm last clicked: its emblem + name stay over its capital
local victoryHot = false      -- mouse over the dossier's Victory section: only then are the target banners drawn
local wasOnPage, curLayers = false, nil
local pageClock, pageReady = 0, false
local winRect, chipRects = nil, {}
local histScroll, histMax = 0, 0
local HS_PAGE = "ImpCam_choose_faction_hotseat"
local picks = {}             -- hotseat: chosen faction keys, in the order they were picked
local aiMarks = {}           -- hotseat: picked keys marked for the MCP AI bridge (key = true)
local hsSynced = false       -- hotseat: the engine's player list has been cleared for this visit
local CAS_FILE = root .. "/eopData/eopScripts/fs_hotseat_cas.txt"   -- closeAfterSave value to put back
local hsScroll, hsCount = 0, 0   -- hotseat players list: scroll offset (px) and the pick count last frame

local function resetPage()
    chosen, hoverMap, hoverPanel, peek = nil, nil, nil, nil
    zoomed, fly = false, nil
    vb = { HOME[1], HOME[2], HOME[3], HOME[4] }
    histScroll = 0
    pageClock, pageReady = 0, false
    picks = {}
    aiMarks = {}
    hsScroll, hsCount = 0, 0
    hsSynced = false
end

-- ---------------------------------------------------------------- panels
local function drawFrames(dl, sx, sy, withSides)
    local d = L.dossier
    if withSides then                                        -- side views only once a faction is chosen
        dl:AddRectFilled(d[1] * sx, d[2] * sy, (d[1] + d[3]) * sx, (d[2] + d[4]) * sy, C.panel, 0, 0)
        dl:AddRect(d[1] * sx, d[2] * sy, (d[1] + d[3]) * sx, (d[2] + d[4]) * sy, C.line, 0, 0, 1)
    end
    -- the silver map frame and the options outline are in the page art (_M2_FS_PANELS.tga)
    local s = L.scroll
    local sc = withSides and texture("eopData/eopScripts/fs_map/scroll.png") or nil
    if sc then ImGui.SetCursorScreenPos(s[1] * sx, s[2] * sy); ImGui.Image(sc, s[3] * sx, s[4] * sy, 0, 0, 1, 1) end
end

local tip = nil              -- name shown beside the cursor when an emblem chip is hovered
-- a diplomacy entry as a small framed emblem (text tag only when a realm has no emblem art)
local function chip(dl, x, y, maxX, x0, size, key, sx, sy, mx, my)
    local o = byKey[key]
    local em = o and texture(o.emblem)
    local w = em and size or (textW(nameOf(key)) + 14 * sx)
    if x + w > maxX and x > x0 then x = x0; y = y + size + 6 * sy end
    local hot = mx >= x and my >= y and mx < x + w and my < y + size
    if hot then hoverPanel = o; tip = { mx, my, nameOf(key) } end
    if em then
        local r = size / 2
        dl:AddCircleFilled(x + r + 1.5 * sy, y + r + 2.5 * sy, r + 1 * sy, C.shadowSoft, 24)   -- subtle shadow
        dl:AddCircleFilled(x + r + 1 * sy, y + r + 1.5 * sy, r - 1 * sy, C.shadowCore, 24)
        local g = hot and 2 * sy or 0                                                     -- hovered: a touch larger
        ImGui.SetCursorScreenPos(x - g, y - g); ImGui.Image(em, size + 2 * g, size + 2 * g, 0, 0, 1, 1)
    else
        dl:AddRectFilled(x, y, x + w, y + size, hot and C.wellHot or C.well, 0, 0)
        dl:AddRect(x, y, x + w, y + size, hot and C.edgeOn or C.line, 0, 0, 1)
        dl:AddText(x + 7 * sx, y + (size - ImGui.GetFontSize()) / 2, C.light, nameOf(key))
    end
    return x + w + 6 * sx, y
end

local function drawDossier(dl, o, sx, sy, mx, my)
    local ox, oy = L.dossier[1] * sx, L.dossier[2] * sy
    local X = function(v) return ox + v * sx end
    local Y = function(v) return oy + v * sy end
    victoryHot = false
    if not o then return end
    -- portrait + unit (left)
    local pic = texture(o.unitPic)
    dl:AddRectFilled(X(18) - 2, Y(18) - 2, X(106) + 2, Y(130) + 2, C.line, 0, 0)
    if pic then ImGui.SetCursorScreenPos(X(18), Y(18)); ImGui.Image(pic, 88 * sx, 112 * sy, 0, 0, 1, 1) end
    local it = font("italic"); local yUnit = 130
    for i, l in ipairs(wrap(o.unit, 108 * sx)) do local w = textW(l); shadowText(dl, X(62) - w / 2, Y(136) + (i - 1) * 19 * sy, C.muted, l); yUnit = 136 + i * 19 end
    unfont(it)
    -- facts (middle column x 122..300)
    local function fact(y, k, v)
        local a = font("small"); shadowText(dl, X(122), Y(y + 2), C.gold, k); unfont(a)
        local b = font("body"); shadowText(dl, X(212), Y(y), C.light, v); unfont(b)
    end
    -- the faction's (English) name heads the column; a long one steps down a font size to stay clear of the emblem
    for _, fn in ipairs({ "label", "body", "small" }) do
        local f = font(fn)
        if fn == "small" or textW(o.name) <= 188 * sx then shadowText(dl, X(122), Y(14), C.light, o.name); unfont(f); break end
        unfont(f)
    end
    fact(50, "Capital", o.capital); fact(78, "Settlements", tostring(o.settlements)); fact(106, "Religion", o.religion)
    local yFacts = 136
    -- the faction's emblem, large (right column)
    local em = texture(o.emblem)
    if em then
        local r = 58 * sy
        local ecx, ecy = X(372), Y(78)
        dl:AddCircleFilled(ecx + 3 * sy, ecy + 5 * sy, r + 2 * sy, C.shadowSoft, 40)   -- subtle shadow, no ring
        dl:AddCircleFilled(ecx + 2 * sy, ecy + 3 * sy, r - 2 * sy, C.shadowCore, 40)
        ImGui.SetCursorScreenPos(ecx - r, ecy - r); ImGui.Image(em, 2 * r, 2 * r, 0, 0, 1, 1)
    end
    local function section(title, x, y, w)
        local s = font("label"); shadowText(dl, X(x), Y(y), C.gold, title); unfont(s)
        dl:AddLine(X(x), Y(y + 27), X(x + w), Y(y + 27), C.line, 1)
        return y + 34
    end
    -- diplomacy: emblems; hover one for its name, and it lights up on the map
    local y = math.max(yUnit, yFacts, 140) + 10
    local rows = {}                                          -- empty relations are folded away, not written "none"
    for _, rw in ipairs({ { "Suzerain", o.overlordK }, { "Allies", o.allyK }, { "At war", o.warK }, { "Vassals", o.vassalK } }) do
        if #rw[2] > 0 then rows[#rows + 1] = rw end
    end
    if #rows > 0 then
        y = section("Diplomacy", 18, y, 414)
        local s = font("small")
        local size = 34 * sy
        for _, rw in ipairs(rows) do
            shadowText(dl, X(20), Y(y + 7), C.gold, rw[1])
            local cx, cy = X(104), Y(y)
            for _, key in ipairs(rw[2]) do cx, cy = chip(dl, cx, cy, X(432), X(104), size, key, sx, sy, mx, my) end
            y = (cy + size - oy) / sy + 6
        end
        unfont(s)
    end
    -- strengths | weaknesses
    y = y + 4
    local cw = (414 - 16) / 2
    local y1, y2 = section("Strengths", 18, y, cw), section("Weaknesses", 18 + cw + 16, y, cw)
    local t = font("small")
    local e1 = textBlock(dl, o.str, X(20), Y(y1), cw * sx, C.light, 20 * sy, true)
    local e2 = textBlock(dl, o.weak, X(20 + cw + 16), Y(y2), cw * sx, C.light, 20 * sy, true)
    unfont(t)
    -- victory follows the content: heading + long/short switch on one line, requirement and outlive below
    local vy = (math.max(e1, e2) - oy) / sy + 12
    local a = font("label"); shadowText(dl, X(18), Y(vy), C.gold, "Victory"); unfont(a)
    dl:AddLine(X(18), Y(vy + 27), X(432), Y(vy + 27), C.line, 1)
    local short = M2TWEOP.getOptions1().uiWinConditions == true
    winRect = {}
    for i, lbl in ipairs({ "Long", "Short" }) do
        local x0, y0, x1, y1 = X(300 + (i - 1) * 66), Y(vy - 2), X(366 + (i - 1) * 66), Y(vy + 22)
        local on = (i == 1) ~= short
        dl:AddRectFilled(x0, y0, x1, y1, on and C.wellOn or C.well, 2, 0)
        dl:AddRect(x0, y0, x1, y1, on and C.edgeOn or C.line, 2, 0, 1)
        local b = font("small"); local w = textW(lbl); dl:AddText((x0 + x1) / 2 - w / 2, y0 + 2 * sy, on and C.light or C.off, lbl); unfont(b)
        winRect[i] = { x0, y0, x1 - x0, y1 - y0 }
    end
    local cond = short and o.short or o.long
    -- requirement on the left, outlive in its own column on the right, both starting on the same line
    local hasOut = #o.outlive > 0
    local b3 = font("small")
    local tw0, ty0 = (hasOut and 266 or 412) * sx, Y(vy + 34)
    -- name every city while the sentence fits in 3 lines; longer lists (the Ottomans) name 3 + "and N more"
    local function phrase(names, more)
        local wt = "Hold " .. tostring(cond.take) .. " regions"
        if #names == 0 then return wt end
        if more > 0 then return wt .. ", including " .. table.concat(names, ", ") .. " and " .. more .. " more" end
        if #names == 1 then return wt .. ", including " .. names[1] end
        return wt .. ", including " .. table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
    end
    local wt, useMore = phrase(cond.hold, 0), false
    if #cond.hold > 4 and #wrap(wt, tw0) > 3 then
        wt, useMore = phrase({ cond.hold[1], cond.hold[2], cond.hold[3] }, #cond.hold - 3), true
    end
    local vEnd = textBlock(dl, wt, X(20), ty0, tw0, C.light, 20 * sy, true)
    if useMore then                                          -- "... and N more": underlined, hover lists the rest
        local lines = wrap(wt, tw0)
        local lw, mw = textW(lines[#lines]), textW("more")
        local ux, uy = X(20) + lw - mw, ty0 + (#lines - 1) * 20 * sy
        local hot = mx >= ux and mx < ux + mw and my >= uy and my < uy + ImGui.GetFontSize() + 3 * sy
        dl:AddLine(ux, uy + ImGui.GetFontSize() + 1 * sy, ux + mw, uy + ImGui.GetFontSize() + 1 * sy, hot and C.gold or C.muted, 1)
        if hot then
            local rest = {}
            for i = 4, #cond.hold do rest[#rest + 1] = cond.hold[i] end
            tip = { mx, my, rest }
        end
    end
    unfont(b3)
    if hasOut then
        local a2 = font("small"); shadowText(dl, X(300), Y(vy + 34), C.gold, "Outlive"); unfont(a2)
        local a3 = font("italic"); vEnd = math.max(vEnd, textBlock(dl, table.concat(o.outlive, ", "), X(300), Y(vy + 54), 132 * sx, C.muted, 20 * sy, true)); unfont(a3)
    end
    -- the whole Victory section (heading, switch, requirement, outlive) shows the target banners on the map
    victoryHot = mx >= X(14) and mx < X(436) and my >= Y(vy - 6) and my < vEnd + 6 * sy
end

local function drawScroll(dl, o, sx, sy, mx, my)
    if not o then return end
    local s = L.scroll
    local ox, oy, w = s[1] * sx, s[2] * sy, s[3] * sx
    local cx = ox + w / 2
    local lp = texture(o.leaderPic)
    -- leader portrait (centred); the emblem lives in the dossier
    if lp then
        local px, py, pw, ph = cx - 38 * sx, oy + 50 * sy, 76 * sx, 96 * sy
        dl:AddRectFilled(px - 2, py - 2, px + pw + 2, py + ph + 2, C.brown, 0, 0)
        ImGui.SetCursorScreenPos(px, py); ImGui.Image(lp, pw, ph, 0, 0, 1, 1)
    end
    local i = font("italic")
    if o.leader ~= "" then
        local lw = textW(o.leader); local lx = cx
        dl:AddText(lx - lw / 2, oy + 150 * sy, C.brown, o.leader)
    end
    unfont(i)
    local t = font("title"); local name = string.upper(o.name); local nw = textW(name); dl:AddText(cx - nw / 2, oy + 172 * sy, C.red, name); unfont(t)
    if o.native ~= "" then local n = font("italic"); local tw = textW(o.native); dl:AddText(cx - tw / 2, oy + 200 * sy, C.brown, o.native); unfont(n) end
    local ry = oy + 226 * sy
    dl:AddLine(cx - 115 * sx, ry, cx - 14 * sx, ry, C.brown, 1); dl:AddLine(cx + 14 * sx, ry, cx + 115 * sx, ry, C.brown, 1)
    dl:AddCircleFilled(cx - 6 * sx, ry, 3 * sy, C.red, 4); dl:AddCircleFilled(cx + 6 * sx, ry, 3 * sy, C.red, 4)
    -- history, clipped to the sheet; the wheel scrolls it
    local hx0, hy0, hx1, hy1 = ox + 42 * sx, oy + 240 * sy, ox + (s[3] - 46) * sx, oy + (s[4] - 40) * sy
    if mx >= hx0 and mx < hx1 and my >= hy0 and my < hy1 then
        histScroll = math.max(0, math.min(histMax, histScroll - ImGui.GetIO().MouseWheel * 40 * sy))
    end
    local b = font("small")
    dl:PushClipRect(hx0, hy0, hx1, hy1, true)
    local endY = textBlock(dl, o.hist ~= "" and o.hist or "(no history text for this faction yet)", hx0, hy0 - histScroll, hx1 - hx0, C.ink, 22 * sy)
    dl:PopClipRect()
    unfont(b)
    histMax = math.max(0, endY + histScroll - hy1)
    if histMax > 0 then
        local trackH = hy1 - hy0
        local barH = math.max(20 * sy, trackH * trackH / (trackH + histMax))
        local barY = hy0 + (trackH - barH) * (histScroll / histMax)
        dl:AddRectFilled(hx1 + 8 * sx, barY, hx1 + 11 * sx, barY + barH, C.brown, 2, 0)
    end
end

-- ---------------------------------------------------------------- map overlay bits
-- victory targets: a banner in the chosen faction's colour (baked fs_map/flags/<key>.png, white rebel banner if
-- that is missing), its pole foot on the settlement
local FLAG_AR = 53 / 160                                     -- trimmed banner art, width / height
local function flagRect(x, y, h) local w = h * FLAG_AR; return x - w / 2, y - h, w, h end
local FLAG_PAD = 14 / 160                                   -- baked halo/glow margin, as a share of the art height
local function drawFlag(owner, x, y, h)
    local img = texture("eopData/eopScripts/fs_map/flags/" .. tostring(owner) .. ".png")
        or texture("eopData/eopScripts/fs_map/flags/slave.png")
    if not img then return end
    local fx, fy, fw, fh = flagRect(x, y, h)                 -- the banner itself; the image carries a margin round it
    local p = h * FLAG_PAD
    ImGui.SetCursorScreenPos(fx - p, fy - p); ImGui.Image(img, fw + 2 * p, fh + 2 * p, 0, 0, 1, 1)
end
-- a non-playable realm under the cursor: no lift, just its emblem and name over its capital
local function drawOtherTag(dl, o, bx, by, k, sy)
    local px, py = bx + (o.cx - vb[1]) * k, by + (o.cy - vb[2]) * k
    local em = texture(o.emblem)
    local size = 40 * sy
    if em then
        local r = size / 2
        dl:AddCircleFilled(px + 1.5 * sy, py + 2.5 * sy, r + 1 * sy, C.shadowSoft, 24)
        dl:AddCircleFilled(px + 1 * sy, py + 1.5 * sy, r - 1 * sy, C.shadowCore, 24)
        ImGui.SetCursorScreenPos(px - r, py - r); ImGui.Image(em, size, size, 0, 0, 1, 1)
    end
    local f = font("label"); local w = textW(o.name)
    haloText(dl, px - w / 2, py + (em and size / 2 + 3 * sy or -ImGui.GetFontSize() / 2), o.name); unfont(f)
end

-- ---------------------------------------------------------------- windows
local FLAGS = ImGuiWindowFlags.NoTitleBar + ImGuiWindowFlags.NoResize + ImGuiWindowFlags.NoMove
    + ImGuiWindowFlags.NoScrollbar + ImGuiWindowFlags.NoScrollWithMouse + ImGuiWindowFlags.NoSavedSettings
    + ImGuiWindowFlags.NoBackground + ImGuiWindowFlags.NoNav + ImGuiWindowFlags.NoFocusOnAppearing
local PANEL_FLAGS = FLAGS + ImGuiWindowFlags.NoInputs + ImGuiWindowFlags.NoBringToFrontOnFocus
local function beginWindow(name, x, y, w, h, flags)
    ImGui.SetNextWindowPos(x, y); ImGui.SetNextWindowSize(w, h)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, 0, 0)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowBorderSize, 0)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowRounding, 0)
    ImGui.Begin(name, true, flags)
end
local function endWindow() ImGui.End(); ImGui.PopStyleVar(3) end

-- ---------------------------------------------------------------- hotseat page
local function picked(k) for i, p in ipairs(picks) do if p == k then return i end end return nil end
-- write the picks into the engine's own hotseat player list (and the local faction = Player 1)
local function syncPlayersRaw()
    local o2 = M2TWEOP.getOptions2()
    local want = {}
    for _, k in ipairs(picks) do want[k] = true end
    for k, o in pairs(byKey) do
        if o.id and o.id >= 0 then o2:setHotseatPlayer(o.id, want[k] == true) end
    end
    local first = picks[1] and byKey[picks[1]]
    if first then o2.playerFactionID = first.id end
end
local function syncPlayers()
    local ok, err = pcall(syncPlayersRaw)
    if not ok then print("fs_map: hotseat player list FAILED - " .. tostring(err)) end
end
-- MCP AI bridge: the AI badge on a players-list row marks that faction for ai_bridge; the set is
-- written to ai_bridge/config.txt (factions = comma-separated internal names), the file the
-- ai_bridge.nut module reads at campaign load. Other lines in the file are preserved.
local AI_FILE = root .. "/ai_bridge/config.txt"
local function writeAiConfigRaw()
    local marked = {}
    for _, k in ipairs(picks) do if aiMarks[k] then marked[#marked + 1] = k end end
    local kept = {}
    local f = io.open(AI_FILE, "r")
    if f then
        for l in f:lines() do
            if not l:match("^%s*factions%s*=") and not l:match("^%s*-- ai_bridge config") then kept[#kept + 1] = l end
        end
        f:close()
    end
    f = io.open(AI_FILE, "w")
    if not f then print("fs_map: ai_bridge config write FAILED") return end
    f:write("-- ai_bridge config (factions = comma-separated internal names; written by the hotseat screen)\r\n")
    for _, l in ipairs(kept) do f:write(l:gsub("\r$", "") .. "\r\n") end
    f:write("factions = " .. table.concat(marked, ", ") .. "\r\n")
    f:close()
end
local function writeAiConfig()
    local ok, err = pcall(writeAiConfigRaw)
    if not ok then print("fs_map: ai_bridge config FAILED - " .. tostring(err)) end
end
local function toggleAi(key) aiMarks[key] = (not aiMarks[key]) or nil; writeAiConfig() end
local function togglePick(o)
    local i = picked(o.key)
    if i then
        table.remove(picks, i)
        if aiMarks[o.key] then aiMarks[o.key] = nil; writeAiConfig() end
    else picks[#picks + 1] = o.key end
    syncPlayers()
end

local function drawHotseat(W, H, sx, sy, mx, my, bx, by, bw, bh, overMap)
    local k = bw / vb[3]
    if not hsSynced then hsSynced = true; syncPlayers() end   -- nothing picked on entry: clear old ticks
    -- right panel: the picked factions, one striped row each, in the order they were picked
    local P = L.scroll
    local px, py, pw = P[1] * sx, P[2] * sy, P[3] * sx
    local rowH, headH = 46 * sy, 44 * sy
    -- the panel grows with the list down to the bottom margin, then the list scrolls inside it
    local maxH = P[4] * sy
    local listTop, listBot = py + headH, py + maxH - 10 * sy
    local contentH = #picks * rowH
    local scrollMax = math.max(0, contentH - (listBot - listTop))
    if #picks > hsCount then hsScroll = scrollMax end       -- a new pick: show it
    hsCount = #picks
    if mx >= px and mx < px + pw and my >= listTop and my < listBot then
        hsScroll = hsScroll - ImGui.GetIO().MouseWheel * rowH
    end
    hsScroll = math.max(0, math.min(scrollMax, hsScroll))
    local rowHot, aiHot = nil, nil
    local aiBs = 30 * sy                                   -- AI badge size (design px)
    local aiX = px + pw - 16 * sx - aiBs                   -- badge left edge (clear of the scroll bar)
    for i = 1, #picks do
        local ry = listTop + (i - 1) * rowH - hsScroll
        if mx >= px and mx < px + pw and my >= math.max(ry, listTop) and my < math.min(ry + rowH, listBot) then rowHot = byKey[picks[i]] end
        if mx >= aiX and mx < aiX + aiBs and my >= math.max(ry, listTop) and my < math.min(ry + rowH, listBot) then aiHot = picks[i] end
    end
    hoverMap = nil
    if overMap then hoverMap = ownerAt(vb[1] + (mx - bx) / k, vb[2] + (my - by) / k) end
    local mapPlayable = hoverMap and hoverMap.playable and hoverMap or nil
    if ImGui.IsMouseClicked(0, false) then
        if aiHot then toggleAi(aiHot)
        elseif rowHot then togglePick(rowHot)
        elseif mapPlayable then togglePick(mapPlayable); peek = nil
        elseif overMap then peek = (hoverMap and hoverMap ~= peek) and hoverMap or nil end   -- non-playable: tag on / off
    end
    -- left panel follows the cursor: hovered row / realm, else the last pick
    local focus = rowHot or mapPlayable or (picks[#picks] and byKey[picks[#picks]]) or nil

    hoverPanel, tip = nil, nil
    if aiHot then tip = { mx, my, aiMarks[aiHot] and "The MCP AI bridge plays this faction - click to take it over" or "Click: the MCP AI bridge plays this faction" } end
    beginWindow("##fs_hs", 0, 0, W, H, PANEL_FLAGS)
    local dl = ImGui.GetWindowDrawList()
    ImGui.SetWindowFontScale(sy)
    -- left: the same dossier as the single-player page
    if focus then
        local d = L.dossier
        dl:AddRectFilled(d[1] * sx, d[2] * sy, (d[1] + d[3]) * sx, (d[2] + d[4]) * sy, C.panel, 0, 0)
        dl:AddRect(d[1] * sx, d[2] * sy, (d[1] + d[3]) * sx, (d[2] + d[4]) * sy, C.line, 0, 0, 1)
        drawDossier(dl, focus, sx, sy, mx, my)
    end
    -- right: players list
    if #picks > 0 then
        local ph = math.min(headH + contentH + 10 * sy, maxH)
        dl:AddRectFilled(px, py, px + pw, py + ph, C.panel, 0, 0)
        dl:AddRect(px, py, px + pw, py + ph, C.line, 0, 0, 1)
        local a = font("label"); shadowText(dl, px + 18 * sx, py + 10 * sy, C.gold, "Players"); unfont(a)
        dl:AddLine(px + 18 * sx, py + 37 * sy, px + pw - 18 * sx, py + 37 * sy, C.line, 1)
        dl:PushClipRect(px, listTop, px + pw, listBot, true)
        for i, key in ipairs(picks) do
            local o = byKey[key]
            local ry = listTop + (i - 1) * rowH - hsScroll
            local fill = (o == rowHot) and C.wellHot or ((i % 2 == 0) and C.wellOn or C.well)   -- alternating stripes
            dl:AddRectFilled(px + 8 * sx, ry, px + pw - 12 * sx, ry + rowH - 2 * sy, fill, 0, 0)
            -- MCP AI bridge badge: wax seal when the AI plays this faction, faint circle when a human does
            local bcx, bcy, br = aiX + aiBs / 2, ry + (rowH - 2 * sy) / 2, aiBs / 2
            if aiMarks[key] then
                dl:AddCircleFilled(bcx + 1.5 * sy, bcy + 2 * sy, br, C.shadowSoft, 18)
                dl:AddCircleFilled(bcx, bcy, br, C.red, 18)
                dl:AddCircle(bcx, bcy, br, C.ring, 18, 2)
            else
                dl:AddCircle(bcx, bcy, br, C.line, 18, 1.5)
            end
            local fa = font("small")
            shadowText(dl, bcx - textW("AI") / 2, bcy - 8.5 * sy, aiMarks[key] and C.halo or C.muted, "AI")
            unfont(fa)
            local em = o and texture(o.emblem)
            local es = 36 * sy
            if em then
                dl:AddCircleFilled(px + 22 * sx + es / 2 + 1.5 * sy, ry + 4 * sy + es / 2 + 2.5 * sy, es / 2 + 1 * sy, C.shadowSoft, 24)
                ImGui.SetCursorScreenPos(px + 22 * sx, ry + 4 * sy); ImGui.Image(em, es, es, 0, 0, 1, 1)
            end
            local f = font("small"); shadowText(dl, px + 22 * sx + es + 12 * sx, ry + 6 * sy, C.muted, "Player " .. i); unfont(f)
            local b = font("body"); shadowText(dl, px + 22 * sx + es + 12 * sx, ry + 22 * sy, C.light, o and o.name or key); unfont(b)
        end
        dl:PopClipRect()
        if scrollMax > 0 then                                -- thin scroll bar on the right edge
            local trackH = listBot - listTop
            local barH = math.max(24 * sy, trackH * trackH / (trackH + scrollMax))
            local barY = listTop + (trackH - barH) * (hsScroll / scrollMax)
            dl:AddRectFilled(px + pw - 6 * sx, listTop, px + pw - 3 * sx, listBot, C.well, 2, 0)
            dl:AddRectFilled(px + pw - 6 * sx, barY, px + pw - 3 * sx, barY + barH, C.edgeOn, 2, 0)
        end
    end
    -- the map: unpicked land greyed once anything is picked, picks at full colour
    local hover = hoverPanel or rowHot or mapPlayable
    local map = texture("eopData/eopScripts/fs_map/map.png")
    if map then drawLayer(map, { 0, 0, MW, MH }, bx, by, k) end
    if #picks > 0 then
        local dim = texture("eopData/eopScripts/fs_map/dim_all.png")
        if dim then drawLayer(dim, { 0, 0, MW, MH }, bx, by, k) end
        for _, key in ipairs(picks) do
            local o = byKey[key]
            local pt = o and texture("eopData/eopScripts/fs_map/patch/" .. key .. ".png")
            if pt then drawLayer(pt, o.patch or o.hover, bx, by, k) end
        end
    end
    if hover and hover.playable then
        local m = texture("eopData/eopScripts/fs_map/hover/" .. hover.key .. ".png")
        if m then drawLayer(m, hover.hover, bx, by, k) end
    end
    local other = (hoverPanel and not hoverPanel.playable and hoverPanel) or peek
    if other then dl:PushClipRect(bx, by, bx + bw, by + bh, true); drawOtherTag(dl, other, bx, by, k, sy); dl:PopClipRect() end
    if tip then                                              -- dossier tooltips (diplomacy emblems, "more")
        local f = font("small")
        local items = type(tip[3]) == "table" and tip[3] or { tip[3] }
        local lh = ImGui.GetFontSize() + 3 * sy
        local cols = math.max(1, math.ceil(#items / 12)); local rows = math.ceil(#items / cols)
        local cw = 0
        for _, it in ipairs(items) do cw = math.max(cw, textW(it)) end
        cw = cw + 16 * sx
        local bwid, bhei = cols * cw - 10 * sx, rows * lh
        local tx, ty = tip[1] + 16 * sx, tip[2] - (#items > 1 and bhei + 10 * sy or 30 * sy)
        tx = math.min(tx, W - bwid - 12 * sx); ty = math.max(ty, 8 * sy)
        dl:AddRectFilled(tx - 7 * sx, ty - 5 * sy, tx + bwid + 7 * sx, ty + bhei + 4 * sy, C.panel, 2, 0)
        dl:AddRect(tx - 7 * sx, ty - 5 * sy, tx + bwid + 7 * sx, ty + bhei + 4 * sy, C.edgeOn, 2, 0, 1)
        for i, it in ipairs(items) do
            local c, r = math.floor((i - 1) / rows), (i - 1) % rows
            dl:AddText(tx + c * cw, ty + r * lh, C.light, it)
        end
        unfont(f)
    end
    local d = font("title"); local dw = textW(DATE_TEXT); shadowText(dl, L.date[1] * sx - dw, L.date[2] * sy, C.light, DATE_TEXT); unfont(d)
    endWindow()
    if focus and winRect and ImGui.IsMouseReleased(0) then   -- the dossier's long / short switch
        for i, r in ipairs(winRect) do if inside(mx, my, r) then M2TWEOP.getOptions1().uiWinConditions = (i == 2) end end
    end
end

function M.draw()
    local io = ImGui.GetIO()
    local W, H = io.DisplaySize.x, io.DisplaySize.y
    if W <= 0 or H <= 0 then return end
    local sx, sy = W / 1920, H / 1080
    local mx, my = ImGui.GetMousePos()
    local bx, by, bw, bh = L.box[1] * sx, L.box[2] * sy, L.box[3] * sx, L.box[4] * sy
    local overMap = onFactionPage() and mx >= bx and my >= by and mx < bx + bw and my < by + bh
    trackNav(mx, my, overMap)
    local on = onFactionPage()
    if on and not wasOnPage then resetPage() end
    wasOnPage = on
    if not on then return end
    if not pageReady then                                    -- wait for the page to actually be on screen
        pageClock = pageClock + io.DeltaTime
        if (pageClock > 0 and io.DeltaTime >= LOAD_HITCH) or pageClock >= LOAD_FALLBACK then pageReady = true end
        return
    end
    if top() == HS_PAGE then return drawHotseat(W, H, sx, sy, mx, my, bx, by, bw, bh, overMap) end
    stepFly(io.DeltaTime)

    if chosen ~= curLayers then                              -- only the chosen realm's layers stay in memory
        if curLayers then dropTexture("eopData/eopScripts/fs_map/sel/" .. curLayers.key .. "_dim.png"); dropTexture("eopData/eopScripts/fs_map/sel/" .. curLayers.key .. "_out.png") end
        curLayers = chosen
    end

    -- ---- panels (no inputs): frames, dossier, scroll, date
    hoverPanel, tip = nil, nil
    beginWindow("##fs_panels", 0, 0, W, H, PANEL_FLAGS)
    local pdl = ImGui.GetWindowDrawList()
    ImGui.SetWindowFontScale(sy)
    drawFrames(pdl, sx, sy, chosen ~= nil)
    drawDossier(pdl, chosen, sx, sy, mx, my)
    drawScroll(pdl, chosen, sx, sy, mx, my)
    if tip then
        local f = font("small")
        local items = type(tip[3]) == "table" and tip[3] or { tip[3] }
        local lh = ImGui.GetFontSize() + 3 * sy
        local cols = math.max(1, math.ceil(#items / 12))     -- long lists go into columns of 12
        local rows = math.ceil(#items / cols)
        local cw = 0
        for _, it in ipairs(items) do cw = math.max(cw, textW(it)) end
        cw = cw + 16 * sx
        local bwid, bhei = cols * cw - 10 * sx, rows * lh
        local tx, ty = tip[1] + 16 * sx, tip[2] - (#items > 1 and bhei + 10 * sy or 30 * sy)
        tx = math.min(tx, W - bwid - 12 * sx); ty = math.max(ty, 8 * sy)
        pdl:AddRectFilled(tx - 7 * sx, ty - 5 * sy, tx + bwid + 7 * sx, ty + bhei + 4 * sy, C.panel, 2, 0)
        pdl:AddRect(tx - 7 * sx, ty - 5 * sy, tx + bwid + 7 * sx, ty + bhei + 4 * sy, C.edgeOn, 2, 0, 1)
        for i, it in ipairs(items) do
            local c, r = math.floor((i - 1) / rows), (i - 1) % rows
            pdl:AddText(tx + c * cw, ty + r * lh, C.light, it)
        end
        unfont(f)
    end
    local d = font("title"); local dw = textW(DATE_TEXT); shadowText(pdl, L.date[1] * sx - dw, L.date[2] * sy, C.light, DATE_TEXT); unfont(d)
    endWindow()
    if chosen and winRect and ImGui.IsMouseReleased(0) then
        for i, r in ipairs(winRect) do if inside(mx, my, r) then M2TWEOP.getOptions1().uiWinConditions = (i == 2) end end
    end

    -- ---- map
    local k = bw / vb[3]
    hoverMap = nil
    local mapX, mapY
    if overMap then
        mapX, mapY = vb[1] + (mx - bx) / k, vb[2] + (my - by) / k
        hoverMap = ownerAt(mapX, mapY)
    end
    local hover = hoverPanel or hoverMap
    if mapX and ImGui.IsMouseClicked(0, false) then
        if hoverMap and hoverMap.playable then
            peek = nil
            chosen = hoverMap; histScroll = 0
            M2TWEOP.getOptions2().playerFactionID = chosen.id
            zoomRealm(chosen)
        else
            peek = (hoverMap and hoverMap ~= peek) and hoverMap or nil   -- non-playable land: its tag on / off
            if not hoverMap then zoomAt(mapX, mapY) end      -- sea: look closer; non-playable land: no zoom
        end
    elseif ImGui.IsMouseClicked(1, false) and (not mapX or not zoomed) then
        chosen = nil; histScroll = 0; peek = nil; zoomOut()              -- right-click off the map, or on the unzoomed map: deselect
    elseif mapX and ImGui.IsMouseClicked(1, false) then
        zoomOut()                                            -- right-click on a zoomed map: back to the whole map
    end

    beginWindow("##fs_map", bx, by, bw, bh, PANEL_FLAGS)   -- NoInputs: the game keeps its own cursor over the map
    local dl = ImGui.GetWindowDrawList()
    ImGui.SetWindowFontScale(sy)
    local map = texture("eopData/eopScripts/fs_map/map.png")
    if map then drawLayer(map, { 0, 0, MW, MH }, bx, by, k) end
    if chosen then
        local dim = texture("eopData/eopScripts/fs_map/sel/" .. chosen.key .. "_dim.png")
        if dim then drawLayer(dim, { 0, 0, MW, MH }, bx, by, k) end
        local out = (#chosen.realm == 4) and texture("eopData/eopScripts/fs_map/sel/" .. chosen.key .. "_out.png") or nil
        if out then drawLayer(out, chosen.realm, bx, by, k) end
    end
    if hover and hover.playable and hover ~= chosen then     -- non-playable realms never lift
        local m = texture("eopData/eopScripts/fs_map/hover/" .. hover.key .. ".png")
        if m then drawLayer(m, hover.hover, bx, by, k) end
    end
    dl:PushClipRect(bx, by, bx + bw, by + bh, true)
    if chosen then                                           -- the chosen victory's cities: regions + banners, only
                                                             -- while its Victory section is hovered
        local cond = (M2TWEOP.getOptions1().uiWinConditions == true) and chosen.short or chosen.long
        local pts = cond.pts
        local sHot, sx0, sy0 = nil, 0, 0
        local fh = sy * 48 * math.min(HOME[3] / vb[3], 1.35)   -- grows a little with the zoom
        for i = 1, (victoryHot and #pts or 0) - 1, 2 do
            local px, py = bx + (pts[i] - vb[1]) * k, by + (pts[i + 1] - vb[2]) * k
            local fx, fy, fw = flagRect(px, py, fh)
            if overMap and mx >= fx - 2 * sy and mx < fx + fw + 2 * sy and my >= fy and my < py then sHot, sx0, sy0 = (i + 1) / 2, px, py end
        end
        -- while Victory is inspected: every target region raised (shadow, dark stroke, bright rim) under the flags
        for j, rk in ipairs(victoryHot and cond.rg or {}) do
            local rg = j ~= sHot and D.regions and D.regions[rk]
            if rg then
                local rt = texture("eopData/eopScripts/fs_map/regions/" .. rk .. "_dim.png")
                if rt then drawLayer(rt, rg.box, bx, by, k) end
            end
        end
        -- hovered flag: outline its region first, so the flags stay on top of it
        local rkey = sHot and cond.rg and cond.rg[sHot]
        local reg = rkey and D.regions and D.regions[rkey]
        if reg then
            local rt = texture("eopData/eopScripts/fs_map/regions/" .. rkey .. ".png")
            if rt then drawLayer(rt, reg.box, bx, by, k) end
        end
        for i = 1, (victoryHot and #pts or 0) - 1, 2 do
            local j = (i + 1) / 2
            if j ~= sHot then drawFlag(chosen.key, bx + (pts[i] - vb[1]) * k, by + (pts[i + 1] - vb[2]) * k, fh) end
        end
        if sHot then drawFlag(chosen.key, sx0, sy0, fh * 1.25) end   -- hovered one larger, on top
    end
    local other = (hoverPanel and not hoverPanel.playable and hoverPanel) or peek   -- diplomacy hover, or clicked
    if other then drawOtherTag(dl, other, bx, by, k, sy) end
    -- playable realms carry no emblem or name on the map: the side panels show the chosen one's
    dl:PopClipRect()
    endWindow()
end

-- humans-first turn order: world.open() sorts the hotseat players to the front only while closeAfterSave is on
local function casRestore()
    local f = io.open(CAS_FILE, "r")
    if not f then return end
    local v = f:read("*l"); f:close()
    pcall(os.remove, CAS_FILE)
    pcall(function() M2TWEOP.getOptions1().closeAfterSave = (v == "1") end)
end
-- ---------------------------------------------------------------- lifecycle
function M.onGameInit() casRestore(); setRoot("main_menu") end
function M.onExitToMenu() setRoot("main_menu") end
function M.onLeaveFrontend() setRoot("<game>"); resetPage() end
function M.onNewGameStart()
    -- M2EX rebuilds a missing/stale map.rwm at startup by opening the campaign behind the scenes
    -- (romans.cpp), which fires onNewGameStart with no menu page visited. Leaving the front end here
    -- would set the root to <game> and the faction page could never be tracked; onCampaignMapLoaded
    -- covers the real starts that never touch the menu (command-line bypass).
    if top() == "main_menu" then return end
    if top() == HS_PAGE and #picks > 0 then
        syncPlayers()
        writeAiConfig()
        local o1 = M2TWEOP.getOptions1()
        if not o1.closeAfterSave then
            local f = io.open(CAS_FILE, "w")
            if f then f:write("0"); f:close(); o1.closeAfterSave = true end
        end
    end
    M.onLeaveFrontend()
end
function M.onLoadSaveFile() casRestore(); M.onLeaveFrontend() end
function M.onCampaignMapLoaded() casRestore(); M.onLeaveFrontend() end   -- every real entry to the strat map
function M.onFactionSymbolSelect()
    if not onFactionPage() then
        if top() ~= "new_game" then setRoot("main_menu"); push("new_game") end
        push("ImpCam_choose_faction")
    end
end

return M
