// Native evaluator for the legacy script conditions the modules quote as strings.
//
// game.evaluateCondition is broken in the current engine build: the parser line it builds
// carries no leading keyword, so CONDITION_SET's first next_word() swallows the condition
// NAME itself and the parse dies on the first argument ("Condition parser doesn't recognise
// this token: <argument>" - roughly 800 system.log lines per session). Worse, the failed
// parse leaves an EMPTY condition set, and an empty set evaluates TRUE: every gate built on
// it was wide open (I_CharacterExists read true for dead men, I_IsFactionAIControlled read
// true for the human player, and so on).
//
// Until the engine side is fixed, every condition the modules actually use is evaluated
// here against the native API. Same strings, same legacy semantics:
//   I_CharacterExists <label>               alive character by script label
//   I_EventCounter <name> <op> <n>           event counter (missing reads 0)
//   I_CompareCounter <name> <op> <n>         same store, same reading
//   I_LocalFaction <faction>                 faction is the human player's
//   I_IsFactionAIControlled <faction>        faction is NOT the human player's
//   I_NumberOfSettlements <faction> <op> <n>
//   I_SettlementOwner <settlement> <op> <faction>
//   I_SettlementUnderSiege <settlement>
//   I_TurnNumber <op> <n>
//   RandomPercent <op> <n>                   fresh roll 0..99 off the script RNG stream
//   FactionIsLocal (no argument)             needs the faction passed in - the entry's own
//   not <any of the above>                   negation
// Operators: = == != > >= < <=. An unknown condition, settlement, faction or malformed
// string logs once and reads FALSE - never true-by-accident.

local function say(msg) {
    println("legacy cond: " + msg)
}

// whitespace tokenizer (Squirrel has no split)
local function tokens(s) {
    local t = []
    local cur = ""
    foreach (ch in s) {
        if (ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n') {
            if (cur.len() > 0) {
                t.append(cur)
                cur = ""
            }
        }
        else {
            cur += ch.tochar()
        }
    }
    if (cur.len() > 0)
        t.append(cur)
    return t
}

local function cmp(a, op, b) {
    if (op == "=" || op == "==") return a == b
    if (op == "!=") return a != b
    if (op == ">") return a > b
    if (op == ">=") return a >= b
    if (op == "<") return a < b
    if (op == "<=") return a <= b
    say("unknown operator '" + op + "'")
    return false
}

local function factionByName(c, name) {
    local f = null
    try { f = c.factionByName(name) } catch (_e) {}
    if (f == null || !f.valid)
        return null
    return f
}

local function aliveByLabel(c, label) {
    local rec = null
    try { rec = c.findCharacterByLabel(label) } catch (_e) {}
    if (rec == null || !rec.valid)
        return false
    return rec.deathType == 0            // 0 means alive (CharacterRecord.deathType)
}

// c: campaign handle; str: the legacy condition string; faction: optional faction name,
// the context FactionIsLocal needs when the string itself carries no argument.
local function cond(c, str, faction = null) {
    if (c == null) {
        say("no campaign - '" + str + "'")
        return false
    }
    try {
        local t = tokens(str)
        local i = 0
        local negate = false
        if (t.len() > 0 && t[0] == "not") {
            negate = true
            i = 1
        }
        if (i >= t.len()) {
            say("empty condition")
            return false
        }
        local name = t[i]
        local result = false

        if (name == "I_CharacterExists") {
            result = aliveByLabel(c, t[i + 1])
        }
        else if (name == "I_EventCounter" || name == "I_CompareCounter") {
            local v = null
            try { v = c.getEventCounter(t[i + 1]) } catch (_e) {}
            if (v == null)
                v = 0
            result = cmp(v, t[i + 2], t[i + 3].tointeger())
        }
        else if (name == "I_LocalFaction") {
            local f = factionByName(c, t[i + 1])
            result = f != null && c.isPlayerFaction(f.id)
        }
        else if (name == "I_IsFactionAIControlled") {
            local f = factionByName(c, t[i + 1])
            result = f != null && !c.isPlayerFaction(f.id)
        }
        else if (name == "I_NumberOfSettlements") {
            local f = factionByName(c, t[i + 1])
            result = f != null && cmp(f.settlementCount, t[i + 2], t[i + 3].tointeger())
        }
        else if (name == "I_SettlementOwner") {
            local s = null
            try { s = c.settlementByName(t[i + 1]) } catch (_e) {}
            if (s == null || !s.valid) {
                say("I_SettlementOwner: unknown settlement '" + t[i + 1] + "'")
            }
            else {
                local own = null
                try { own = s.owner } catch (_e) {}
                result = own != null && own.valid && cmp(own.name, t[i + 2], t[i + 3])
            }
        }
        else if (name == "I_SettlementUnderSiege") {
            local s = null
            try { s = c.settlementByName(t[i + 1]) } catch (_e) {}
            if (s == null || !s.valid)
                say("I_SettlementUnderSiege: unknown settlement '" + t[i + 1] + "'")
            result = s != null && s.valid && s.siegeCount > 0
        }
        else if (name == "I_TurnNumber") {
            result = cmp(c.turnNumber, t[i + 1], t[i + 2].tointeger())
        }
        else if (name == "RandomPercent") {
            result = cmp(::rand() % 100, t[i + 1], t[i + 2].tointeger())
        }
        else if (name == "FactionIsLocal") {
            if (faction != null) {
                local f = factionByName(c, faction)
                result = f != null && c.isPlayerFaction(f.id)
            }
            else {
                say("FactionIsLocal needs the entry faction passed in - reading false")
            }
        }
        else {
            say("no native form for '" + str + "' - reading false")
        }

        if (negate)
            result = !result
        return result
    }
    catch (err) {
        say("FAILED on '" + str + "' - " + err)
        return false
    }
}

::legacy <- {
    cond = cond
}

println("legacy cond: ready")
