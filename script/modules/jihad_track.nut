// Jihad tracker (2026-12-08): one line per jihad army per faction turn, for jihad_csv.py.
// Companion to economy_log.nut: same log stream, same session handling on the parsing side.
// With `level = script.* info` in the mod cfg (already set), println lands in system.log.txt;
// jihad_csv.py folds these lines into a CSV next to the economy one.
//
// What it logs, at the start of each faction's own turn, for every army of that faction whose
// general is on a jihad (character.crusadeType == -1; native jihads are off, so in this mod
// these are the Ottoman invasions of ottoman_campaigns.nut):
//   - the general, position and region, unit and mercenary counts, men on the rolls, siege
//     state, enemy-land flag;
//   - the treasury and the faction's last completed turn of mercenary spend
//     (recruitmentExpenseMercs = FET_RECRUITMENT_OTHER: merc hires and settlement retrain
//     both funnel there - this is the number the churn diagnosis ran on). Faction-level, so it
//     is logged on the FIRST army's row of the turn only (2026-12-08): repeating it on every
//     army row double-counted in any per-faction sum;
//   - the state of the standing region's mercenary pool restricted to the jihad-only entries
//     (crusadingOnly - the `religions { islam } crusading` rows added 2026-12-08): how many
//     entries, units available now, units the pool can hold. Watch mercs against pool drain:
//     the churn diagnosis was jihad re-hires folding back into the pools;
//   - the running jihad's target settlement and its owner (target=, targetOwner=, 2026-12-08):
//     the CSV analysis had to infer targets from march routes before this.
// Line format:  jihad|<turn>|<faction>|key=value|key=value|...

::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null || f.name == "slave")
            return
        local c = ::game.campaign()
        local turn = (c != null ? c.turnNumber : -1).tostring()

        // mercenary spend of the faction's last completed turn
        local mercSpend = ""
        try {
            local ec = f.economyAt(1)
            if (ec != null && "recruitmentExpenseMercs" in ec)
                mercSpend = ec["recruitmentExpenseMercs"].tostring()
        }
        catch (_e) {}

        // 2026-12-08: the running jihad's target and its owner, once per faction turn
        local tname = ""
        local towner = ""
        if (c != null) {
            try {
                local jt = c.jihad
                if (jt != null && jt.target != null) {
                    tname = jt.target.name
                    if (jt.target.owner != null)
                        towner = jt.target.owner.name
                }
            }
            catch (_e) {}
        }

        // 2026-12-08: mercSpend is a faction-level number - log it on the first army row only
        local spentLogged = false

        local seen = {}
        for (local i = 0; i < f.characterCount; i++) {
            local ch = null
            try { ch = f.character(i) } catch (_e) {}
            if (ch == null)
                continue
            local ct = 99
            try { ct = ch.crusadeType } catch (_e) {}
            if (ct != -1)
                continue
            local a = null
            try { a = ch.army } catch (_e) {}
            if (a == null || a.isNavy)
                continue
            if (a.index in seen)
                continue
            seen[a.index] <- true

            local gen = ""
            try { gen = ch.record.name } catch (_e) {}
            local kind = ""
            try { kind = ch.typeName } catch (_e) {}

            // army roll
            local units = 0
            local mercs = 0
            local men = 0
            local menMax = 0
            for (local u = 0; u < a.unitCount; u++) {
                local un = null
                try { un = a.unit(u) } catch (_e) {}
                if (un == null)
                    continue
                units++
                try { if (un.isMercenary) mercs++ } catch (_e) {}
                try { men += un.soldiers; menMax += un.soldiersMax } catch (_e) {}
            }

            // the standing region and its jihad-only pool entries
            local regionName = ""
            local poolEntries = 0
            local poolAvail = 0.0
            local poolMax = 0
            local reg = null
            try { reg = ::stratMap.region(a.regionId) } catch (_e) {}
            if (reg != null) {
                try { regionName = reg.name } catch (_e) {}
                local p = null
                try { p = reg.mercenaryPool } catch (_e) {}
                if (p != null) {
                    for (local k = 0; k < p.unitCount; k++) {
                        local mu = null
                        try { mu = p.unit(k) } catch (_e) {}
                        if (mu == null)
                            continue
                        local co = 0
                        try { co = mu.crusadingOnly } catch (_e) {}
                        if (co == null || co == 0)
                            continue
                        poolEntries++
                        try { poolAvail += mu.available } catch (_e) {}
                        try { poolMax += mu.maxUnits } catch (_e) {}
                    }
                }
            }

            local parts = ["jihad", turn, f.name,
                "gen=" + gen,
                "kind=" + kind,
                "x=" + ch.x.tostring(), "y=" + ch.y.tostring(),
                "region=" + regionName,
                "target=" + tname,
                "targetOwner=" + towner,
                "units=" + units.tostring(),
                "mercs=" + mercs.tostring(),
                "men=" + men.tostring() + "/" + menMax.tostring(),
                "enemyLand=" + (ch.inEnemyTerritory ? "1" : "0"),
                "siege=" + (a.siege != null ? "1" : "0"),
                "poolEntries=" + poolEntries.tostring(),
                "poolAvail=" + poolAvail.tostring(),
                "poolMax=" + poolMax.tostring(),
                "denari=" + f.money.tostring(),
                "mercSpend=" + (spentLogged ? "" : mercSpend)]
            local s = ""
            foreach (idx, part in parts)
                s += (idx == 0 ? "" : "|") + part
            println(s)
            spentLogged = true
        }
    }
    catch (err) {
        println("jihad track: FAILED - " + err)
    }
})
println("jihad track: ready")
