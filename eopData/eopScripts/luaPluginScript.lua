-- Tsardoms EOP-Lua entry (loaded by M2EX from eopData/eopScripts/luaPluginScript.lua).
-- Runs beside the Squirrel plugin in script/. The only campaign change: hotseat picks made on the map are
-- applied when a new hotseat campaign opens (console `control` verb).

local fsMap = require("fs_map")

-- 2026-12-14 ai_bridge: relay between the Squirrel executor (script/modules/ai_bridge.nut)
-- and the MCP server on the PC. Squirrel has no file IO and its syslog tap only sees lines
-- the engine itself writes, so this side re-posts ai_bridge/orders.txt and ai_bridge/
-- config.txt into the log via M2TWEOP.logGame. See mcp/README-ai-bridge.txt.
local aiIo = require("ai_bridge_io")

-- 2026-12-11 retreat fix: fled stacks no longer lose their movement. Root cause of the
-- "retreating generals lose all movement in the next turn" bug: FLEE::end (common_actions.cpp)
-- zeroes the general AND every unit in his army, but units only regain movement at round
-- (year) boundaries - the general alone is restored at faction turn start, and an army's
-- usable movement is the minimum over all its units, so a retreated army stood at 0 for a
-- full turn after the flee. With this flag set, FLEE::end grants full per-turn movement
-- instead of zeroing (a fled stack can still act this turn; that is the EOP-documented
-- behaviour of this switch). Re-applied on every campaign load since it is a runtime global.
local function setNoMovementResetOnFlee()
    local ok, err = pcall(function() M2TWEOP.noMovementResetOnFlee(true) end)
    if not ok then print("noMovementResetOnFlee FAILED - " .. tostring(err)) end
end
setNoMovementResetOnFlee()

local function guarded(name, fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then print("fs_map: " .. name .. " FAILED - " .. tostring(err)) end
    end
end

-- once per rendered frame, inside the ImGui frame
draw = guarded("draw", function(...) fsMap.draw(...); aiIo.draw(...) end)

-- front-end page tracking reset points (fs_map) + ai_bridge campaign-open/cfg sync
onGameInit            = guarded("onGameInit", function(...) fsMap.onGameInit(...); aiIo.onGameInit(...) end)
onExitToMenu          = guarded("onExitToMenu", function(...) fsMap.onExitToMenu(...); aiIo.onExitToMenu(...) end)
onNewGameStart        = guarded("onNewGameStart", function(...) fsMap.onNewGameStart(...); aiIo.onNewGameStart(...) end)       -- also carries hotseat picks into the campaign
onLoadSaveFile        = guarded("onLoadSaveFile", fsMap.onLoadSaveFile)
onCampaignMapLoaded   = guarded("onCampaignMapLoaded", function(...) setNoMovementResetOnFlee(); fsMap.onCampaignMapLoaded(...); aiIo.onCampaignMapLoaded(...) end)   -- applies hotseat picks once; re-arms the flee flag; arms the ai_bridge relay
onFactionSymbolSelect = guarded("onFactionSymbolSelect", fsMap.onFactionSymbolSelect)

-- the ImGui font atlas is (re)built: add the Lazarus faces the faction-select screen uses
onLoadingFonts        = guarded("onLoadingFonts", fsMap.onLoadingFonts)

print("fs_map: faction-select map loaded")
print("ai_bridge_io: relay loaded")
