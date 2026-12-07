// Mod entry (see manifest.nut). Loads every module under script/modules at once if the campaign
// map is already up - the script_reload case. On a normal campaign load the base main.nut does it
// when the map opens; require() loads each module once per script world, so the two never double up.

// M2EX 2026-12-03 removed the ::UI overlay (and UI.context); stratMap.isLoaded is the campaign test.
local function mapUp() {
    try {
        return ::stratMap.isLoaded()
    }
    catch (_e) {
        return false
    }
}

if (mapUp()) {
    try {
        foreach (name in ::scripting.listModules("modules")) {
            try {
                require(name)
                println("tsardoms: module loaded [" + name + "]")
            }
            catch (e) {
                println("tsardoms: MODULE FAILED [" + name + "] " + e)
            }
        }
    }
    catch (e) {
        println("tsardoms: module scan unavailable - " + e)
    }
}
