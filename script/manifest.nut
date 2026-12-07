// The mod's own script plugin. The base game's script/main.nut loads script/modules only when the
// campaign map opens, so after a script_reload in the middle of a campaign nothing in modules ran
// until the map was reopened. This entry loads them straight away when the map is already up.
return {
    name = "tsardoms"
    entry = "tsardoms_main"
    apiVersion = 1
}
