// Economy log (2026-12-04): one line per faction per turn with the treasury and the full income and
// expenditure breakdown of the faction's last completed turn, for _claude_tools\economy_csv.py.
// Written at each faction's turn start from economyAt(1) - turn 0 is the one still being booked.
// Line format:  economy|<turn>|<faction>|key=value|key=value|...
// Needs `level = script.* info` in the mod cfg (already set).

local KEYS = [
    // income
    "farmingIncome", "taxesIncome", "miningIncome", "tradeIncome", "merchantIncome", "constructionIncome",
    "lootingIncome", "missionIncome", "diplomacyIncome", "tributesIncome", "adminIncome", "kingsPurseIncome",
    // expenditure
    "wagesExpense", "upkeepExpense", "constructionExpenseBuildings", "constructionExpenseField",
    "recruitmentExpenseBuildings", "recruitmentExpenseMercs", "corruptionExpense", "diplomacyExpense",
    "tributesExpense", "disasterExpense", "entertainmentExpense", "devastationExpense"
]

local function line(f, turn) {
    local parts = ["economy", turn.tostring(), f.name]
    local function add(k, v) { parts.append(k + "=" + (v == null ? "" : v.tostring())) }
    try { add("money", f.money) } catch (_e) {}
    try { add("netIncome", f.netIncome) } catch (_e) {}
    try { add("kingsPurse", f.kingsPurse) } catch (_e) {}
    try { add("settlements", f.settlementCount) } catch (_e) {}
    local e = null
    try { e = f.economyAt(1) } catch (_e) {}
    if (e != null)
        foreach (k in KEYS)
            add(k, (k in e) ? e[k] : null)
    local s = ""
    foreach (i, p in parts)
        s += (i == 0 ? "" : "|") + p
    return s
}

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null || f.name == "slave")
            return
        local c = ::game.campaign()
        println(line(f, c != null ? c.turnNumber : -1))
    }
    catch (err) {
        println("economy log: FAILED - " + err)
    }
})
println("economy log: ready")
