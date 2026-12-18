-- ai_bridge_io.lua  (EOP Lua side of the ai_bridge MCP plugin)
--
-- Squirrel (the executor, script/modules/ai_bridge.nut) has no general file IO.
-- This relay gives it two channels, both through M2TWEOP.logGame(), because the
-- Squirrel syslog tap (syslog.start(false) / syslog.poll()) only sees lines the
-- engine itself writes - external appends to system.log.txt are invisible to it:
--   1. ai_bridge/orders.txt  -> every line relayed exactly once (byte offset
--      tracked in ai_bridge/io_offset.txt, so lines are never replayed after a
--      restart; partial trailing lines are held back until fully written).
--   2. ai_bridge/config.txt  -> re-relayed every 10 s while a campaign is open
--      until the Squirrel side acknowledges with the "aib_cfg" event counter
--      (= 1). The counter is cleared on menu/exit so a fresh campaign re-syncs.
--
-- "Campaign open" is asked LIVE from M2TW.campaign.isLoaded on every frame, NOT
-- tracked from events: a console script_reload re-instantiates this whole Lua
-- module mid-campaign without firing any campaign event, and an event-tracked
-- flag would stay false forever after that (hit live 2026-12-14).
--
-- The faction list itself is marked with the AI badge on the hotseat screen
-- (fs_map.lua), which writes config.txt.
--
-- Wire-up: luaPluginScript.lua requires this file and hooks the callbacks
-- (draw / onCampaignMapLoaded / onExitToMenu / onGameInit / onNewGameStart).

local M = {}

local root = M2TWEOP.getModPath():gsub("\\", "/")
local AI_DIR     = root .. "/ai_bridge"
local ORDERS     = AI_DIR .. "/orders.txt"
local OFFSET     = AI_DIR .. "/io_offset.txt"
local CONFIG     = AI_DIR .. "/config.txt"

local ORDERS_POLL_FRAMES = 30      -- ~0.5 s at 60 fps
local CFG_POLL_FRAMES   = 600      -- ~10 s
local CFG_MAX_RELAYS     = 60      -- give up after ~10 min without ack

local frame   = 0
local cfgRelays = 0
local wasOpen = false

local function fileExists(path)
    local f = io.open(path, "rb")
    if not f then return false end
    f:close()
    return true
end

-- byte offset persistence (plain decimal number)
local function readOffset()
    local f = io.open(OFFSET, "r")
    if not f then return 0 end
    local n = tonumber(f:read("*l") or "") or 0
    f:close()
    return n
end

local function writeOffset(n)
    local f = io.open(OFFSET, "w")
    if f then f:write(tostring(n)); f:close() end
end

-- parse config.txt into the canonical single-line form "AIB:CFG|factions=a,b"
local function readConfigLine()
    local f = io.open(CONFIG, "r")
    if not f then return nil end
    local list = nil
    for l in f:lines() do
        local v = l:match("^%s*factions%s*=%s*(.-)%s*$")
        if v and v ~= "" then
            local parts = {}
            for name in v:gmatch("[^,%s]+") do parts[#parts + 1] = name end
            if #parts > 0 then list = table.concat(parts, ",") end
        end
    end
    f:close()
    if list then return "AIB:CFG|factions=" .. list end
    return nil
end

local function cfgAcked()
    local ok, v = pcall(M2TWEOP.getScriptCounter, "aib_cfg")
    if not ok then return false end
    return tonumber(v) == 1
end

-- clear the ack flag when leaving a campaign; EOP builds have exposed the
-- setter under slightly different names, so try the known candidates.
local function clearCfgAck()
    local names = { "setScriptCounter", "setEventCounter", "set_script_counter" }
    for _, n in ipairs(names) do
        local fn = M2TWEOP[n]
        if fn then pcall(fn, "aib_cfg", 0); return end
    end
end

-- the honest live "is a campaign open" test (see header)
local function campaignOpen()
    local ok, v = pcall(function() return M2TW.campaign.isLoaded end)
    if not ok then return false end
    return v == true
end

-- == hotseat pick-list auto-unpick ==========================================
-- ROOT CAUSE (engine source, faction_diplomacy.cpp proposition dispatch,
-- hit live 2026-12-15): in hotseat mode the engine routes incoming diplomatic
-- propositions by the PICK LIST (MENU_BASE::pref_factions_get(), the same mask
-- options2:setHotseatPlayer writes), NOT by faction owner. A proposition sent
-- to a faction that is IN the pick list is stored as a "pending proposition"
-- (recipient->pending_proposition_set) and raises a diplomacy_scroll that
-- stalls the round - even when the faction was long since flipped to the AI
-- with isPlayerControlled=0 (that flip sets m_owner, which this code path
-- never consults). Only factions NOT in the pick list get the clean
-- faction_ai_get()->receive_proposition() AI evaluation. This is why native
-- "hand over to AI" campaigns show no diplo popups: those factions are not
-- in the human pick list.
-- FIX: every bridged faction must be REMOVED from the pick list as soon as a
-- campaign is open. setHotseatPlayer(id,false) edits the same live mask the
-- gate reads, so this heals the routing immediately, mid-campaign, and it is
-- idempotent. Bridged set = config.txt factions (the AI badges) UNION the
-- module's permanent steer/live slots (bosnia, ottoman, poland), so an empty
-- config (zero picks on the hotseat screen) is covered too.
-- 2026-12-17: emptied - the hotseat AI badges (config.txt) are the one source of
-- the bridged set. The old hard-coded campaign list pulled bosnia/ottoman/poland/
-- cyprus out of the pick list even when the player picked them as human slots.
local UNPICK_ALWAYS = {}
local unpickIds = nil
local function unpickIdOf(name)
    if not unpickIds then
        unpickIds = {}
        -- ids from the hotseat screen's own data table (same eopScripts dir)
        local ok, D = pcall(require, "fs_map_data")
        if ok and type(D) == "table" and type(D.owners) == "table" then
            for _, o in ipairs(D.owners) do
                if o.key and o.id and o.id >= 0 then unpickIds[o.key] = o.id end
            end
        end
        -- fallback if fs_map_data is unavailable: the three permanent slots
        if unpickIds.bosnia == nil then unpickIds.bosnia = 28 end
        if unpickIds.ottoman == nil then unpickIds.ottoman = 45 end
        if unpickIds.poland == nil then unpickIds.poland = 0 end
        if unpickIds.cyprus == nil then unpickIds.cyprus = 42 end
    end
    return unpickIds[name]
end

local function unpickBridged()
    local names = {}
    for _, n in ipairs(UNPICK_ALWAYS) do names[#names + 1] = n end
    local f = io.open(CONFIG, "r")
    if f then
        for l in f:lines() do
            local v = l:match("^%s*factions%s*=%s*(.-)%s*$")
            if v then
                for name in v:gmatch("[^,%s]+") do names[#names + 1] = name end
            end
        end
        f:close()
    end
    local o2 = nil
    for _, name in ipairs(names) do
        local id = unpickIdOf(name)
        if id then
            if not o2 then
                local ok, o = pcall(M2TWEOP.getOptions2)
                if not ok then return end
                o2 = o
            end
            local picked = false
            pcall(function() picked = o2:isHotseatPlayer(id) end)
            if picked then
                local done = false
                pcall(function() done = o2:setHotseatPlayer(id, false) end)
                -- luiLog is declared further down this file and is not in
                -- scope here; log through logGame directly.
                pcall(M2TWEOP.logGame, "AIB:UNPICK|" .. name .. "|id=" .. tostring(id)
                    .. "|" .. (done and "removed from hotseat pick list (diplomacy routes to AI)"
                               or "setHotseatPlayer refused"))
            end
        end
    end
end

-- == Lua-side UI remote control (AIB:LUI|...) =============================
-- The Squirrel executor sleeps while a UI PAGE that is not a campaign-map
-- overlay is open (diplomacy screen, hit live 2026-12-14: Austria's alliance
-- offer to hungary froze every AIB:ACK and the beat, while this Lua draw
-- hook kept relaying). gameSTDUI + the draw hook reach those pages, so
-- orders of the form
--   AIB:LUI|<seq>|PROBE|name1,name2,...   report open/closed per name
--   AIB:LUI|<seq>|WALK|<name>|<maxDepth>  recursive child dump, root = "0",
--                                         children "0.i" (AIB:LWALKE| lines)
--   AIB:LUI|<seq>|PRESS|<name>            press a NAMED element (execute())
--   AIB:LUI|<seq>|CLICK|<root>|<i.i.i>    press an unnamed child; the path
--                                         is RELATIVE TO THE ROOT, i.e. drop
--                                         the leading "0" of the walk output
--                                         (Squirrel-side CLICK semantics)
--   AIB:LUI|<seq>|RELOAD                  run the script_reload dev console
--                                         verb (same as typing it in console)
-- are executed HERE (never relayed to Squirrel) and acknowledged with
-- AIB:LACK|seq=...|ok/err|detail lines. Works in every UI mode, including
-- the diplomacy screen, pre/post-battle scrolls and the hotseat handover.

local function luiLog(msg) pcall(M2TWEOP.logGame, msg) end

local function luiNamespace()
    if gameSTDUI then return gameSTDUI end
    if M2TW and M2TW.gameSTDUI then return M2TW.gameSTDUI end
    if M2TWEOP and M2TWEOP.gameSTDUI then return M2TWEOP.gameSTDUI end
    return nil
end

local function luiGet(ns, name)
    local el = nil
    pcall(function() el = ns.getUiElement(name) end)
    return el
end

local function luiWalk(ns, seq, rootName, maxDepth)
    local el = luiGet(ns, rootName)
    if not el then
        luiLog("AIB:LACK|seq=" .. seq .. "|err|walk root not open: " .. rootName)
        return
    end
    local count = 0
    local function rec(e, path, depth)
        if not e or count > 400 or depth > maxDepth then return end
        local name, x, y, w, h = "", "?", "?", "?", "?"
        pcall(function()
            if not e.valid then return end
            name = e.elementName or ""
            x, y = tostring(e.xPos), tostring(e.yPos)
            w, h = tostring(e.xSize), tostring(e.ySize)
        end)
        count = count + 1
        luiLog("AIB:LWALKE|" .. path .. " " .. (name ~= "" and name or "(unnamed)")
               .. " [" .. x .. "," .. y .. " " .. w .. "x" .. h .. "]")
        local n = 0
        pcall(function() n = e.subElementsNum or 0 end)
        if n > 40 then n = 40 end
        for i = 0, n - 1 do
            local ch = nil
            pcall(function() ch = e:getSubElement(i) end)
            rec(ch, path .. "." .. i, depth + 1)
        end
    end
    rec(el, "0", 0)
    luiLog("AIB:LACK|seq=" .. seq .. "|ok|walked " .. rootName .. ": " .. count .. " nodes")
end

local function luiPress(ns, seq, name)
    local el = luiGet(ns, name)
    if not el then
        luiLog("AIB:LACK|seq=" .. seq .. "|err|element not open: " .. name)
        return
    end
    local ok, pressed = pcall(function() return el:execute() end)
    if ok and pressed then
        luiLog("AIB:LACK|seq=" .. seq .. "|ok|pressed " .. name)
    else
        luiLog("AIB:LACK|seq=" .. seq .. (ok and "|err|press refused (not taking input): " or "|err|press threw: ")
               .. name)
    end
end

local function luiClick(ns, seq, rootName, pathStr)
    local el = luiGet(ns, rootName)
    if not el then
        luiLog("AIB:LACK|seq=" .. seq .. "|err|click root not open: " .. rootName)
        return
    end
    local track = ""
    for idx in pathStr:gmatch("%d+") do
        local i = tonumber(idx)
        local n = 0
        pcall(function() n = el.subElementsNum or 0 end)
        if not i or i >= n then
            luiLog("AIB:LACK|seq=" .. seq .. "|err|bad index " .. tostring(idx) .. " at " .. track)
            return
        end
        local ch = nil
        pcall(function() ch = el:getSubElement(i) end)
        if not ch then
            luiLog("AIB:LACK|seq=" .. seq .. "|err|null child at " .. track)
            return
        end
        el = ch
        track = track == "" and tostring(i) or track .. "." .. i
    end
    local ok, pressed = pcall(function() return el:execute() end)
    if ok and pressed then
        luiLog("AIB:LACK|seq=" .. seq .. "|ok|clicked " .. rootName .. " path " .. track)
    else
        luiLog("AIB:LACK|seq=" .. seq .. (ok and "|err|click refused (not taking input): " or "|err|click threw: ")
               .. rootName .. " path " .. track)
    end
end

local function handleLui(line)
    -- AIB:LUI|<seq>|<CMD>|<args...>
    local seq, cmd = line:match("^AIB:LUI|([^|]+)|([^|]+)")
    seq = seq or "?"
    local ns = luiNamespace()
    if not ns then
        luiLog("AIB:LACK|seq=" .. seq .. "|err|gameSTDUI namespace not found")
        return
    end
    if cmd == "PROBE" then
        local list = line:match("^AIB:LUI|[^|]+|PROBE|([^|]+)") or ""
        for name in list:gmatch("[^,%s]+") do
            local el = luiGet(ns, name)
            luiLog("AIB:LACK|seq=" .. seq .. "|ok|probe " .. name .. " -> " .. (el and "OPEN" or "closed"))
        end
    elseif cmd == "WALK" then
        local name, depth = line:match("^AIB:LUI|[^|]+|WALK|([^|]+)|(%d*)")
        luiWalk(ns, seq, name or "", tonumber(depth or "") or 6)
    elseif cmd == "PRESS" then
        local name = line:match("^AIB:LUI|[^|]+|PRESS|([^|]+)")
        if name then luiPress(ns, seq, name)
        else luiLog("AIB:LACK|seq=" .. seq .. "|err|PRESS needs a name") end
    elseif cmd == "CLICK" then
        local name, path = line:match("^AIB:LUI|[^|]+|CLICK|([^|]+)|([^|]+)")
        if name and path then luiClick(ns, seq, name, path)
        else luiLog("AIB:LACK|seq=" .. seq .. "|err|CLICK needs root and path") end
    elseif cmd == "RELOAD" then
        -- trigger a full script reload from chat. callConsole runs DEV console
        -- verbs; script_reload is one (the same one typing it in the console
        -- runs). Both Lua and Squirrel modules re-instantiate; the config
        -- self-heal re-syncs the faction list.
        if M2TWEOP.callConsole then
            local ok, res = pcall(M2TWEOP.callConsole, "script_reload", "")
            luiLog("AIB:LACK|seq=" .. seq .. "|ok|reload issued: " .. tostring(res))
        else
            luiLog("AIB:LACK|seq=" .. seq .. "|err|callConsole not available")
        end
    elseif cmd == "ENV" then
        -- inventory the EOP Lua runtime; EVERY piece individually pcall'd
        -- (an uncaught throw here kills the whole draw frame silently - hit live
        -- 2026-12-15: the first ENV order vanished without any output)
        local function safeKeys(name, t)
            local ok, res = pcall(function()
                local ks = {}
                if type(t) == "table" then for k in pairs(t) do ks[#ks + 1] = tostring(k) end end
                table.sort(ks)
                return table.concat(ks, ",")
            end)
            luiLog("AIB:LENV|" .. name .. "=" .. (ok and (res or "") or ("THREW: " .. tostring(res))))
        end
        safeKeys("M2TWEOP", M2TWEOP)
        safeKeys("M2TW", M2TW)
        safeKeys("gameSTDUI", gameSTDUI)
        local osbits = {}
        for _, f in ipairs({ "clock", "date", "time", "execute", "getenv", "remove", "rename" }) do
            local ok, v = pcall(function() return type(os) == "table" and type(os[f]) or "no-os" end)
            osbits[#osbits + 1] = f .. "=" .. tostring((ok and v) or "err")
        end
        luiLog("AIB:LENV|os " .. table.concat(osbits, " "))
        local iobits = {}
        for _, f in ipairs({ "open", "popen", "tmpfile", "lines" }) do
            local ok, v = pcall(function() return type(io[f]) end)
            iobits[#iobits + 1] = f .. "=" .. tostring((ok and v) or "err")
        end
        luiLog("AIB:LENV|io " .. table.concat(iobits, " "))
        safeKeys("loaded", (type(package) == "table") and package.loaded or nil)
        luiLog("AIB:LACK|seq=" .. seq .. "|ok|env dumped")
    elseif cmd == "SHOT" then
        -- capture the screen to ai_bridge/shots/<n>.png via PowerShell (blocks ~1s).
        -- os.execute presence is checked, never assumed (ENV shows it).
        local ok, errmsg = pcall(function()
            if type(os) ~= "table" or type(os.execute) ~= "function" then
                error("os.execute unavailable")
            end
            local dest = AI_DIR .. "/shots"
            local name = "shot_" .. tostring((os.time and os.time()) or "0") .. ".png"
            local ps = "Add-Type -AssemblyName System.Drawing; Add-Type -AssemblyName System.Windows.Forms;"
                   .. "New-Item -ItemType Directory -Force -Path '" .. dest .. "' | Out-Null;"
                   .. "$b=[System.Windows.Forms.SystemInformation]::VirtualScreen;"
                   .. "$bmp=New-Object System.Drawing.Bitmap($b.Width,$b.Height);"
                   .. "$g=[System.Drawing.Graphics]::FromImage($bmp);"
                   .. "$g.CopyFromScreen($b.X,$b.Y,0,0,$bmp.Size);"
                   .. "$bmp.Save('" .. dest .. "/" .. name .. "'); $g.Dispose(); $bmp.Dispose()"
            local rc = os.execute('powershell -NoProfile -STA -Command "' .. ps .. '"')
            luiLog("AIB:LACK|seq=" .. seq .. (rc and ("|ok|captured shots/" .. name) or "|err|capture command failed"))
        end)
        if not ok then
            luiLog("AIB:LACK|seq=" .. seq .. "|err|shot threw: " .. tostring(errmsg))
        end
    elseif cmd == "GRAB" then
        -- INTERNAL engine capture: activate the game window, press PrintScreen,
        -- the engine screen_grab shortcut dumps tgas/NNNN.tga from the renderer
        -- (captures the real game frame even under overlay windows; CopyFromScreen
        -- grabs whatever panel is composited on top - live fact 2026-12-15).
        -- The game processes the injected key only AFTER os.execute returns.
        local ok, errmsg = pcall(function()
            if type(os) ~= "table" or type(os.execute) ~= "function" then
                error("os.execute unavailable")
            end
            local ps = "$w=new-object -comobject wscript.shell;"
                   .. "$p=Get-Process|?{$_.MainWindowTitle -ne '' -and $_.MainWindowTitle -match 'Medieval|Constantinople|Tsardoms'}|select -first 1;"
                   .. "if($p -ne $null -and $w.AppActivate($p.Id)){"
                   .. "Start-Sleep -m 400;"
                   .. "$w.SendKeys('{PRTSC}');"
                   .. "'activated: ' + $p.MainWindowTitle"
                   .. "}else{'game window not found'}"
            local rc = os.execute('powershell -NoProfile -Command "' .. ps .. '"')
            luiLog("AIB:LACK|seq=" .. seq .. (rc and "|ok|grab keystroke dispatched (check tgas/)" or "|err|grab command failed"))
        end)
        if not ok then
            luiLog("AIB:LACK|seq=" .. seq .. "|err|grab threw: " .. tostring(errmsg))
        end
    elseif cmd == "KEY" then
        -- KEY|<token> - activate the game window and send one keystroke token
        -- via PowerShell SendKeys (e.g. {ENTER}, {ESC}, {TAB}). Same activation
        -- path as GRAB: the game processes the injected key only AFTER
        -- os.execute returns. Default button on the open scroll fires on ENTER.
        local key = line:match("^AIB:LUI|[^|]+|KEY|([^|]+)")
        if key then
            local ok, errmsg = pcall(function()
                if type(os) ~= "table" or type(os.execute) ~= "function" then
                    error("os.execute unavailable")
                end
                -- sanitize: allow only {NAME} tokens and single printable chars
                if not key:match("^{%u+}$") and not key:match("^%w$") then
                    error("bad key token: " .. key)
                end
                local ps = "$w=new-object -comobject wscript.shell;"
                       .. "$p=Get-Process|?{$_.MainWindowTitle -ne '' -and $_.MainWindowTitle -match 'Medieval|Constantinople|Tsardoms'}|select -first 1;"
                       .. "if($p -ne $null -and $w.AppActivate($p.Id)){"
                       .. "Start-Sleep -m 400;"
                       .. "$w.SendKeys('" .. key .. "');"
                       .. "'activated: ' + $p.MainWindowTitle"
                       .. "}else{'game window not found'}"
                local rc = os.execute('powershell -NoProfile -Command "' .. ps .. '"')
                luiLog("AIB:LACK|seq=" .. seq .. (rc and ("|ok|key " .. key .. " sent") or "|err|key command failed"))
            end)
            if not ok then
                luiLog("AIB:LACK|seq=" .. seq .. "|err|key threw: " .. tostring(errmsg))
            end
        else
            luiLog("AIB:LACK|seq=" .. seq .. "|err|KEY needs a token like {ENTER}")
        end
    else
        luiLog("AIB:LACK|seq=" .. seq .. "|err|unknown LUI command " .. tostring(cmd))
    end
end

-- relay new complete lines of orders.txt
local function pumpOrders()
    if not fileExists(ORDERS) then return end
    local f = io.open(ORDERS, "rb")
    if not f then return end
    local offset = readOffset()
    local size = f:seek("end")
    -- orders.txt was replaced by a smaller file: the stale offset would swallow
    -- every new line (hit live 2026-12-14), so rewind and replay from the top.
    if size < offset then offset = 0; writeOffset(0) end
    if size <= offset then f:close(); return end          -- nothing new
    f:seek("set", offset)
    local chunk = f:read("*a") or ""
    f:close()
    -- hold back a trailing partial line: rewind to after the last \n
    local last = chunk:find("\n[^\n]*$")
    if last then
        local complete = chunk:sub(1, last)
        writeOffset(offset + last)
        for line in complete:gmatch("[^\r\n]+") do
            line = line:gsub("%s+$", "")
            if line ~= "" then
                if line:sub(1, 8) == "AIB:LUI|" then
                    handleLui(line)
                else
                    local ok, err = pcall(M2TWEOP.logGame, line)
                    if not ok then print("ai_bridge_io: logGame FAILED - " .. tostring(err)) end
                end
            end
        end
    else
        -- no newline yet: keep waiting, do not advance the offset
    end
end

-- == ack feed tailer ========================================================
-- system.log.txt is ~200 MB of FrameStats trace spam, so the chat host's
-- greps take up to 30 s and often time out. This tailer appends every new
-- AIB: line (except the once-a-second BEAT heartbeat) to a tiny
-- ai_bridge/bridge_feed.txt the host can tail instantly (2-3 s polls).
-- Byte offset persists in ai_bridge/feed_offset.txt; on first run, after a
-- script_reload, or if the log shrinks (rotation), we start at EOF so
-- history is never replayed.
local GAMELOG = root:gsub("/mods/[^/]+$", "") .. "/system.log.txt"
local FEED    = AI_DIR .. "/bridge_feed.txt"
local FEEDOFF = AI_DIR .. "/feed_offset.txt"

local function readFeedOff()
    local f = io.open(FEEDOFF, "r")
    if not f then return nil end
    local n = tonumber(f:read("*l") or "")
    f:close()
    return n
end

local function writeFeedOff(n)
    local f = io.open(FEEDOFF, "w")
    if f then f:write(tostring(n)); f:close() end
end

-- == per-turn report files ==================================================
-- Paul's idea (2026-12-15): every AIB: line is ALSO written to a small
-- ai_bridge/turns/turn_<year>.txt that rotates at each AIB:TURN| line, so the
-- host reads the CURRENT round in one tiny tail instead of grepping the huge
-- engine log (full-log greps saturate D: - hit live 2026-12-15). Cyprus economy
-- lines (money/tribute breakdown) go into the turn file too. The current year
-- persists in ai_bridge/turn_state.txt so a reload mid-round keeps appending to
-- the same turn file instead of waiting for the next TURN line.
local TURN_DIR   = AI_DIR .. "/turns"
local TURN_STATE = AI_DIR .. "/turn_state.txt"
local curTurn = nil

local function readTurnState()
    local f = io.open(TURN_STATE, "r")
    if not f then return nil end
    local y = f:read("*l") or ""
    y = y:gsub("%s+", "")
    f:close()
    if y == "" then return nil end
    return y
end

local function writeTurnState(y)
    local f = io.open(TURN_STATE, "w")
    if f then f:write(y); f:close() end
end

-- feed rotation (2026-12-15, Paul: log growth): bridge_feed.txt grew unbounded
-- (4.5 MB in one day). Once it passes FEED_CAP, keep only the most recent
-- FEED_KEEP bytes, cut to a line boundary. The chat host tails it by grep, so
-- a shrink is harmless; the per-turn files in ai_bridge/turns/ keep history.
local FEED_CAP  = 6 * 1024 * 1024
local FEED_KEEP = 1024 * 1024

local function trimFeed()
    local ok, err = pcall(function()
        local f = io.open(FEED, "rb")
        if not f then return end
        local size = f:seek("end")
        if size <= FEED_CAP then f:close() return end
        f:seek("set", size - FEED_KEEP)
        local tail = f:read("*a") or ""
        f:close()
        local nl = tail:find("\n")
        if nl then tail = tail:sub(nl + 1) end
        local w = io.open(FEED, "wb")
        if w then w:write(tail); w:close() end
    end)
    if not ok then print("ai_bridge_io: trimFeed failed: " .. tostring(err)) end
end

local function pumpFeed()
    local f = io.open(GAMELOG, "rb")
    if not f then return end
    local size = f:seek("end")
    local off = readFeedOff()
    if off == nil or off > size then     -- fresh start or rotated/shrunk log
        writeFeedOff(size)
        f:close()
        return
    end
    if size <= off then f:close(); return end   -- nothing new yet
    f:seek("set", off)
    local chunk = f:read("*a") or ""
    f:close()
    -- hold back a trailing partial line, same pattern as pumpOrders
    local last = chunk:find("\n[^\n]*$")
    if not last then return end
    local complete = chunk:sub(1, last)
    writeFeedOff(off + last)
    local out = io.open(FEED, "a")
    if curTurn == nil then curTurn = readTurnState() end
    local tf = nil
    if curTurn then
        tf = io.open(TURN_DIR .. "/turn_" .. curTurn:gsub("%.", "_") .. ".txt", "a")
    end
    for line in complete:gmatch("[^\r\n]+") do
        local y = line:match("AIB:TURN|[^|]+|year=([%d%.]+)")
        if y and y ~= curTurn then
            if tf then tf:close() end
            curTurn = y
            writeTurnState(y)
            tf = io.open(TURN_DIR .. "/turn_" .. y:gsub("%.", "_") .. ".txt", "a")
        end
        if line:find("AIB:SGRAPH|", 1, true) then
            -- strategist region-graph dump (~700 lines per campaign load): only
            -- ai_bridge/map_graph.txt, kept out of the feed and the turn files
            routeLine(line)
        elseif line:find("AIB:", 1, true) and not line:find("AIB:BEAT|", 1, true) then
            if out then out:write(line, "\n") end
            if tf then tf:write(line, "\n") end
            routeLine(line)
        elseif tf and line:find("economy|", 1, true) and line:find("|cyprus|", 1, true) then
            tf:write(line, "\n")
        end
    end
    if tf then tf:close() end
    if out then out:close() end
    trimFeed()
end

-- re-send the config until Squirrel acknowledges via the event counter
local function pumpConfig()
    if cfgRelays >= CFG_MAX_RELAYS then return end
    if cfgAcked() then cfgRelays = 0; return end
    local line = readConfigLine()
    if line then
        cfgRelays = cfgRelays + 1
        pcall(M2TWEOP.logGame, line)
        if cfgRelays == CFG_MAX_RELAYS then
            print("ai_bridge_io: config relay gave up (no aib_cfg ack)")
        end
    end
end

-- == callbacks wired from luaPluginScript.lua ==============================

-- --- auto-battle watchdog (Paul ruling 2026-12-15) --------------------------
-- Between-turn enemy assaults pop a prebattle scroll while the Squirrel side
-- starves: a modal pause stops campaign ticks, so ORD commands queue up and the
-- bridge goes dead exactly when a decision is needed. The relay is frame-based,
-- so IT answers, under Paul's standing "go with autoresolve" ruling. Every
-- WATCHDOG_FRAMES (~1 s at 60 fps):
--   1. prebattle_scroll open   -> press prebattle_auto_resolve_button
--   2. post_battle_scroll open -> click path 3.0 (proven live close combo)
-- A first sighting only arms (grace pass, so a scroll that appears for a frame
-- is not answered blind); action fires on the next sweep; a short cooldown
-- stops double-handles while the engine switches scrolls.
local WATCHDOG_FRAMES = 60

-- 2026-12-15 (Paul): hands-off hotseat - AI diplomacy offers raise a
-- diplomacy_scroll that stalls the whole round until answered. The Squirrel
-- side CANNOT see it (its ui accessor returns null while the scroll is open,
-- proven live: the ScrollOpened autoaccept ran but found no root), but this
-- draw hook sees every UI page. Auto-DECLINE incoming offers: the decline
-- button only exists in the pending-offer layout, so manual diplomacy without
-- a pending offer is never touched. Grace pass like the battle watchdog: the
-- first sighting only arms, the second presses (scrolls ignore input while
-- opening).
-- 2026-12-17 fix (Paul, found live): both watchdogs were UNCONDITIONAL - they
-- auto-declined diplomacy and auto-resolved battles in EVERY campaign, also in
-- normal (non-hotseat) campaigns and on the human player's own scrolls. Gate:
-- they may only act while the CURRENT turn's faction (tracked from AIB:TURN/
-- TURNPRE lines) is a bridged AI - i.e. in config.txt's badge set. During any
-- other faction's turn (a human slot, or an unbridged faction) they stay idle;
-- in a normal campaign where TURN lines never arrive they never act at all.
local wdTurnFac = nil
local function bridgedSet()
    local s = {}
    local f = io.open(CONFIG, "r")
    if f then
        for l in f:lines() do
            local v = l:match("^%s*factions%s*=%s*(.-)%s*$")
            if v then for name in v:gmatch("[^,%s]+") do s[name] = true end end
        end
        f:close()
    end
    return s
end
local function wdBridgedTurn()
    if not wdTurnFac then return false end
    return bridgedSet()[wdTurnFac] == true
end
local wdSawDiplomacy  = 0
local wdDiplomacyCd   = 0
local function diplomacyWatchdog()
    if not wdBridgedTurn() then wdSawDiplomacy = 0; return end
    local ns = luiNamespace()
    if not ns then return end
    if wdDiplomacyCd > 0 then wdDiplomacyCd = wdDiplomacyCd - 1; return end
    local d = luiGet(ns, "diplomacy_scroll")
    if d then
        local dec = luiGet(ns, "diplomacy_decline_offer_button")
        if dec then
            if wdSawDiplomacy == 0 then wdSawDiplomacy = 1; return end  -- grace pass
            luiPress(ns, "dip", "diplomacy_decline_offer_button")
            luiLog("AIB:DIPL|auto-declined|pending offer dismissed")
            wdSawDiplomacy = 0
            wdDiplomacyCd = 3
            return
        end
    end
    wdSawDiplomacy = 0
end
local wdSawPrebattle  = 0
local wdSawPostBattle = 0
local wdCooldown      = 0

local function battleWatchdog()
    if not wdBridgedTurn() then wdSawPrebattle, wdSawPostBattle = 0, 0; return end
    if wdCooldown > 0 then wdCooldown = wdCooldown - 1; return end
    local ns = luiNamespace()
    if not ns then return end
    local pb = luiGet(ns, "prebattle_scroll")
    if pb then
        if wdSawPrebattle == 0 then wdSawPrebattle = 1; return end  -- grace pass
        luiPress(ns, "wd", "prebattle_auto_resolve_button")
        wdSawPrebattle = 0
        wdCooldown = 3
        return
    end
    wdSawPrebattle = 0
    local ps = luiGet(ns, "post_battle_scroll")
    if ps then
        if wdSawPostBattle == 0 then wdSawPostBattle = 1; return end -- grace pass
        luiClick(ns, "wd", "post_battle_scroll", "3.0")
        wdSawPostBattle = 0
        wdCooldown = 3
        return
    end
    wdSawPostBattle = 0
end

-- == policy pump (M7) ========================================================
-- ai_bridge/policy.txt holds the durable per-faction steering plans, one
-- <faction>|k=v,k=v line each (same keys as the STEER verb). Pumped to the
-- Squirrel module as AIB:ORD|polN|... orders whenever: the content changed,
-- the campaign map (re)loaded, or this Lua module re-instantiated (its
-- polPumped state reset) - which covers script_reload, since that reloads
-- BOTH sides and the Squirrel side forgets order-armed policies.
local POLICY = AI_DIR .. "/policy.txt"
local polPumped = nil
local polSeq = 0
-- 2026-12-17 fix: polSeq restarts at 0 whenever this module re-instantiates
-- (script_reload), but the Squirrel dedup list (persistent.aiBridge.done)
-- survives it, so pol1..polN were ACKed "duplicate" and the policy was NOT
-- re-armed (seen live: ACK|seq=pol2|ok|duplicate). A per-run stamp makes every
-- module instance use fresh seqs: pol<run>_<n>.
local polRun = 0
do
    local ok, t = pcall(function() return os.time() end)
    if ok and t then polRun = t
    else polRun = math.floor((os and os.clock and os.clock() or 0) * 1000) + math.random(100000, 999999) end
end

local function pumpPolicy(force)
    if not fileExists(POLICY) then return end
    local f = io.open(POLICY, "r")
    if not f then return end
    local content = f:read("*a") or ""
    f:close()
    if content == polPumped and not force then return end
    polPumped = content
    -- 2026-12-16 fix (found live): the old pump sent every line under ONE
    -- seq - the Squirrel side dedups by seq, so lines 2+ were ACKed
    -- "duplicate" and dropped - and it never inserted the STEER verb, so
    -- line 1 parsed as "unknown command <kvs>". Pump each line as its own
    -- AIB:ORD|polN|<faction>|STEER|<kvs> order.
    for line in content:gmatch("[^\r\n]+") do
        line = line:gsub("%s+$", "")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local pipe = line:find("|", 1, true)
            if pipe then
                local fac = line:sub(1, pipe - 1)
                local kvs = line:sub(pipe + 1)
                polSeq = polSeq + 1
                local ok, err = pcall(M2TWEOP.logGame,
                    "AIB:ORD|pol" .. polRun .. "_" .. polSeq .. "|" .. fac .. "|STEER|" .. kvs)
                if not ok then print("ai_bridge_io: policy pump FAILED - " .. tostring(err)) end
            end
        end
    end
end

-- ai_bridge/directives.txt: the LLM review loop's expiring knobs for strategist.nut,
-- written ONLY by the MCP server (aib_directive), one line each:
--   <faction>|<kind>=<value>|until=<turn>|set=<turn>      ('#' lines are server notes)
-- Pumped whole on every content change / map load / CFGREQ as AIB:DIR|CLEAR followed
-- by AIB:DIR|<line> - idempotent, so no seq/dedup is needed; the strategist expires
-- them by turn itself.
local DIRECTIVES = AI_DIR .. "/directives.txt"
local dirPumped = nil

local function pumpDirectives(force)
    local content = ""
    if fileExists(DIRECTIVES) then
        local f = io.open(DIRECTIVES, "r")
        if f then content = f:read("*a") or ""; f:close() end
    end
    if content == dirPumped and not force then return end
    if dirPumped == nil and content == "" and not force then dirPumped = ""; return end
    dirPumped = content
    pcall(M2TWEOP.logGame, "AIB:DIR|CLEAR")
    for line in content:gmatch("[^\r\n]+") do
        line = line:gsub("%s+$", "")
        if line ~= "" and line:sub(1, 1) ~= "#" and line:find("|", 1, true) then
            local ok, err = pcall(M2TWEOP.logGame, "AIB:DIR|" .. line)
            if not ok then print("ai_bridge_io: directive pump FAILED - " .. tostring(err)) end
        end
    end
end

-- ai_bridge/strat_hist_<faction>.txt: rolling history of the strategist's per-turn
-- summary lines (BEGIN/GOAL/FOCUS/PLAN/ECON/DIR/REVIEW/LOST/GAINED), so the 5-turn
-- review (MCP aib_review) can show trends: plan switches, losses, treasury.
local HIST_KEEP = { BEGIN = true, GOAL = true, FOCUS = true, PLAN = true, ECON = true,
                    DIR = true, REVIEW = true, LOST = true, GAINED = true }
local histCount = {}
local function appendHist(fn, body)
    local path = AI_DIR .. "/strat_hist_" .. fn .. ".txt"
    local hf = io.open(path, "a")
    if not hf then return end
    hf:write(body, "\n")
    hf:close()
    histCount[fn] = (histCount[fn] or 0) + 1
    if histCount[fn] % 100 ~= 0 then return end
    -- every 100 appends: keep the newest 400 lines (~40 turns)
    local rf = io.open(path, "r")
    if not rf then return end
    local all = {}
    for l in rf:lines() do all[#all + 1] = l end
    rf:close()
    if #all <= 400 then return end
    local wf = io.open(path, "w")
    if not wf then return end
    for i = #all - 399, #all do wf:write(all[i], "\n") end
    wf:close()
end

-- == log routing (M12) =======================================================
-- Purpose-split projections of the AIB stream (the feed stays the source of
-- truth): fronts_<faction>.txt = WAR/STEER war story per faction; alerts.txt
-- = ALERT/CAPTURE/DESTROYED anomalies (capped); brief.txt = rewritten on
-- every AIB:TURN line with the latest per-faction snapshot + last WAR line.
local briefFacs = {}
local alertLines = 0

local function trimAlerts()
    local af = io.open(AI_DIR .. "/alerts.txt", "r")
    if not af then return end
    local keep = {}
    for l in af:lines() do keep[#keep + 1] = l end
    af:close()
    if #keep <= 200 then alertLines = #keep; return end
    local wf = io.open(AI_DIR .. "/alerts.txt", "w")
    if not wf then return end
    for i = #keep - 99, #keep do wf:write(keep[i], "\n") end
    wf:close()
    alertLines = 100
end

local function writeBrief(year)
    local bf = io.open(AI_DIR .. "/brief.txt", "w")
    if not bf then return end
    bf:write("== ROUND " .. (year or "?") .. " ==\n")
    for f, d in pairs(briefFacs) do
        if d.snap or d.war then
            bf:write(f .. ": " .. (d.snap or "no snap") .. "\n  war: " .. (d.war or "-") .. "\n")
            if d.plan or d.focus then
                bf:write("  strat: " .. (d.focus or "-") .. "\n  plan: " .. (d.plan or "-") .. "\n")
            end
            if d.review then bf:write("  review: DUE (" .. d.review .. ") -> MCP aib_review / aib_directive\n") end
        end
    end
    bf:write("alerts (session): " .. alertLines .. "\n")
    bf:close()
end

-- --- v2.27 M7 mercenary muster executor -------------------------------------
-- The Squirrel bridge cannot hire (its Army accessor only exposes the
-- read-only mercenariesAvailable bool), so it logs
-- AIB:WAR|<fac>|MERCREQ|x,y|budget=N|... and THIS side executes the EOP
-- hire: find the faction stack standing on that tile, read the tile's
-- REGION merc pool (descr_mercenaries.txt), hire the affordable entries
-- into the stack (armyStruct:createUnit), charge faction.money and
-- decrement mercPoolUnit.currentPool. Everything pcall-wrapped: a failed
-- hire must never break the relay. Result lines (AIB:WAR|<fac>|MERC|...)
-- go through logGame and land back in the feed the Squirrel side reads.
local function mercHire(facName, tileTok, budTok)
    local ok, err = pcall(function()
        local xs, ys = tostring(tileTok or ""):match("^(%-?%d+),(%-?%d+)$")
        if not xs then return end
        local x, y = tonumber(xs), tonumber(ys)
        local budget = tonumber(tostring(budTok or ""):match("budget=(%-?%d+)")) or 0
        if budget <= 0 then return end
        local camp = M2TW.campaign
        if not camp then return end
        local fac = camp:getFaction(facName)
        if not fac then return end
        local army = nil
        for i = 0, fac.armiesNum - 1 do
            local a = fac:getArmy(i)
            if a and a.xCoord == x and a.yCoord == y and not a.isAdmiral then
                army = a
                break
            end
        end
        if not army then
            M2TWEOP.logGame("AIB:WAR|" .. tostring(facName) .. "|MERC|nostack|" .. tostring(tileTok))
            return
        end
        local tile = M2TW.stratMap:getTile(x, y)
        if not tile then return end
        local reg = M2TW.stratMap:getRegion(tile.regionID)
        if not reg then return end
        local pool = reg.mercPool
        if not pool then
            M2TWEOP.logGame("AIB:WAR|" .. tostring(facName) .. "|MERC|nopool|tile=" .. tostring(tileTok))
            return
        end
        local year = tonumber(camp.currentDate) or 0
        local cands = {}
        local n = pool:getMercUnitNum()
        for i = 0, n - 1 do
            local mu = pool:getMercUnit(i)
            if mu and mu.currentPool >= 1 and mu.crusading == 0
               and mu.cost > 0 and mu.cost <= budget then
                local sy, ey = mu.startYear or 0, mu.endYear or 0
                if (sy == 0 or year >= sy) and (ey == 0 or year <= ey) then
                    local edu = mu.eduEntry
                    if edu then
                        cands[#cands + 1] = { mu = mu, name = edu.eduType,
                                              cost = mu.cost, exp = mu.experience or 0 }
                    end
                end
            end
        end
        if #cands == 0 then
            M2TWEOP.logGame("AIB:WAR|" .. tostring(facName) .. "|MERC|empty|tile=" .. tostring(tileTok))
            return
        end
        -- cheapest first: maximize bodies per florin for a quick muster
        table.sort(cands, function(a, b) return a.cost < b.cost end)
        local spent, hired = 0, 0
        for _, c in ipairs(cands) do
            local avail = math.floor(c.mu.currentPool)
            if avail > 4 then avail = 4 end    -- per entry per request
            for _k = 1, avail do
                if budget - c.cost < 0 then break end
                if army.numOfUnits >= 20 then break end
                local u = army:createUnit(c.name, c.exp, 0, 0)
                if u then
                    fac.money = fac.money - c.cost
                    c.mu.currentPool = c.mu.currentPool - 1
                    budget = budget - c.cost
                    spent = spent + c.cost
                    hired = hired + 1
                    M2TWEOP.logGame("AIB:WAR|" .. tostring(facName) .. "|MERC|hire|unit=" .. tostring(c.name)
                        .. "|cost=" .. tostring(c.cost) .. "|exp=" .. tostring(c.exp)
                        .. "|tile=" .. tostring(tileTok))
                end
            end
        end
        M2TWEOP.logGame("AIB:WAR|" .. tostring(facName) .. "|MERC|done|hired=" .. tostring(hired)
            .. "|spent=" .. tostring(spent) .. "|tile=" .. tostring(tileTok))
    end)
    if not ok then
        pcall(M2TWEOP.logGame, "AIB:WAR|mercerr|" .. tostring(err))
    end
end

-- routeLine is assigned global: pumpFeed (defined above) calls it at runtime,
-- after this chunk has fully loaded - a local here would be out of pumpFeed's
-- lexical scope and resolve to nil.
routeLine = function(line)
    local p = line:find("AIB:", 1, true)
    if not p then return end
    local body = line:sub(p + 4)
    local toks = {}
    for t in body:gmatch("[^|]+") do toks[#toks + 1] = t end
    local k = toks[1]
    -- v2.27 M7: Squirrel merc request -> execute the EOP regional hire.
    -- WAR|<fac>|MERCREQ|x,y|budget=N|... (before the fronts-file branch so
    -- the request also lands in fronts_<fac>.txt for the audit trail).
    if k == "WAR" and toks[2] and toks[3] == "MERCREQ" and toks[4] then
        mercHire(toks[2], toks[4], toks[5])
    end
    if k == "WAR" or k == "STEER" then
        local fn = (k == "WAR") and toks[2] or toks[3]
        if fn then
            local ff = io.open(AI_DIR .. "/fronts_" .. fn .. ".txt", "a")
            if ff then ff:write(line, "\n"); ff:close() end
            if k == "WAR" then
                briefFacs[fn] = briefFacs[fn] or {}
                briefFacs[fn].war = body
            end
        end
    elseif k == "ALERT" or k == "CAPTURE" or k == "DESTROYED" then
        local af = io.open(AI_DIR .. "/alerts.txt", "a")
        if af then af:write(line, "\n"); af:close() end
        alertLines = alertLines + 1
        if alertLines % 100 == 0 then trimAlerts() end
    elseif k == "CFGREQ" then
        -- 2026-12-17 badge handshake: ai_bridge.nut asks once its syslog tap is live,
        -- so the answer cannot be missed the way the blind 10 s push was (campaigns
        -- 14-15). Answer with the hotseat AI-badge set, then re-pump policy.txt so
        -- the war plans land after the factions they steer.
        local cl = readConfigLine()
        pcall(M2TWEOP.logGame, cl or "AIB:CFGNONE")
        pumpPolicy(true)
        pumpDirectives(true)
    elseif k == "SGRAPH" then
        -- strategist.nut static region graph -> ai_bridge/map_graph.txt
        -- (rewritten on every BEGIN, i.e. once per campaign load / script_reload)
        local gf = io.open(AI_DIR .. "/map_graph.txt", (toks[2] == "BEGIN") and "w" or "a")
        if gf then
            if toks[2] == "BEGIN" then
                gf:write("# Region graph from the live engine (strategist.nut), one line per land region:\n",
                         "# R|<settlement>|<region>|id=<regionId>|xy=<x>,<y>|nb=<settlement>:<moveCost>:<crossings>+...|sea=<settlement>:<distance in tiles>+...|shown=<name shown in game>\n",
                         "# moveCost = movement points between the two settlements (roads included); crossings = passable border tiles.\n")
            end
            gf:write(body:sub(8), "\n")      -- drop the "SGRAPH|" prefix
            gf:close()
        end
    elseif k == "STRAT" and toks[3] then
        -- strategist.nut per-turn analysis -> ai_bridge/strat_<faction>.txt
        -- (rewritten at each BEGIN, so the file always holds the latest turn)
        local fn = toks[3]
        if fn:match("^[%w_]+$") then
            local sf = io.open(AI_DIR .. "/strat_" .. fn .. ".txt", (toks[2] == "BEGIN") and "w" or "a")
            if sf then sf:write(body, "\n"); sf:close() end
            if HIST_KEEP[toks[2]] then appendHist(fn, body) end
            if toks[2] == "BEGIN" and briefFacs[fn] then briefFacs[fn].review = nil end
            if toks[2] == "REVIEW" then
                briefFacs[fn] = briefFacs[fn] or {}
                briefFacs[fn].review = body
            end
            if toks[2] == "PLAN" or toks[2] == "FOCUS" then
                briefFacs[fn] = briefFacs[fn] or {}
                briefFacs[fn][toks[2] == "PLAN" and "plan" or "focus"] = body
            end
        end
    elseif k == "SNAP" and toks[2] == "BEGIN" and toks[3] then
        briefFacs[toks[3]] = briefFacs[toks[3]] or {}
        briefFacs[toks[3]].snap = body
    elseif k == "TURN" or k == "TURNPRE" then
        -- watchdog turn gate (2026-12-17): track whose round-slot is current
        if toks[2] then wdTurnFac = toks[2] end
        if k == "TURN" then writeBrief(toks[3]) end
    end
end

function M.draw()
    frame = frame + 1
    local open = campaignOpen()
    if open and not wasOpen then           -- campaign just became visible to us
        cfgRelays = 0
        pumpConfig()                        -- don't wait the full 10 s
        pumpPolicy(true)                     -- durable plans: arm immediately
        pumpDirectives(true)
        unpickBridged()                     -- close the picked-seat diplo window immediately
    end
    wasOpen = open
    if not open then return end
    if frame % ORDERS_POLL_FRAMES == 0 then pumpOrders() end
    if frame % ORDERS_POLL_FRAMES == 0 then pumpFeed()   end
    if frame % CFG_POLL_FRAMES  == 0 then pumpConfig()  end
    if frame % CFG_POLL_FRAMES  == 0 then pumpPolicy(false) end
    if frame % CFG_POLL_FRAMES  == 0 then pumpDirectives(false) end
    if frame % CFG_POLL_FRAMES  == 0 then unpickBridged() end
    if frame % WATCHDOG_FRAMES  == 0 then battleWatchdog() end
    if frame % WATCHDOG_FRAMES  == 0 then diplomacyWatchdog() end
end

function M.onCampaignMapLoaded()
    wasOpen = true
    cfgRelays = 0
    pumpConfig()
    pumpPolicy(true)
    pumpDirectives(true)
    briefFacs = {}
    unpickBridged()
end

function M.onExitToMenu()
    wasOpen = false
    clearCfgAck()
end

function M.onGameInit()
    wasOpen = false
    clearCfgAck()
end

function M.onNewGameStart()
    wasOpen = true
    cfgRelays = 0
    pumpConfig()
end

return M
