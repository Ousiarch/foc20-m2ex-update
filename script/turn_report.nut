// One event message per player turn for the turn-start mechanics.
//
// Modules that tell the player something at the start of their turn (border raids, desertion and
// attrition) do not raise their own event: they declare a section here when they load and hand in
// their lines from their FactionTurnStart handler for the local faction - an empty list when there
// is nothing to say. When every declared section has reported for the turn, the non-empty ones go
// out as a single native event message. If a section never reports (its handler failed), the turn's
// message goes out when the next turn's first report arrives, so nothing is lost silently.
//
// Lives at <mod>/script/turn_report.nut, outside modules/ so the module scan does not load it on its
// own; each module that uses it does require("turn_report"), which loads it once per script world.

const TITLE = "Reports from the provinces"

local sections = {}     // key -> { heading, order, picture }
local turn = null       // the turn the collected lines belong to
local got = {}          // key -> lines handed in for `turn`

local function send() {
    local lines = got
    got = {}
    turn = null
    local keys = []
    foreach (k, l in lines)
        if (l.len() > 0 && (k in sections))
            keys.append(k)
    if (keys.len() == 0)
        return
    keys.sort(@(a, b) sections[a].order <=> sections[b].order)

    local body = ""
    foreach (n, k in keys) {
        body += (n > 0 ? "\n\n" : "") + sections[k].heading + ":"
        foreach (l in lines[k])
            body += "\n" + l
    }
    try {
        ::game.campaign().raiseEvent(sections[keys[0]].picture, TITLE, body, false, -1, -1,
                                     [::game.localFactionId()])
    }
    catch (err) {
        println("turn report: event FAILED - " + err)
    }
}

// Declares a section. `order` sorts the sections in the message; the first non-empty section's
// `picture` is the message's event picture (ui/<culture>/eventpics/<picture>.tga).
local function expect(key, heading, order, picture) {
    sections[key] <- { heading = heading, order = order, picture = picture }
}

// Hands in one section's lines for the local faction's current turn.
local function report(key, lines) {
    local now = ::game.campaign().turnNumber
    if (turn != null && turn != now)
        send()          // a section from the previous turn never reported: send what there was
    turn = now
    got[key] <- lines != null ? lines : []
    foreach (k, _ in sections)
        if (!(k in got))
            return
    send()
}

return { expect = expect, report = report }
