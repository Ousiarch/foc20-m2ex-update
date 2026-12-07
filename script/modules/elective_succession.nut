// Elective succession for the republics and the sultanate (6 Dec 2026).
//
// The oligarchic republics and the Mamluks now keep real family trees (descr_sm_factions
// has_family_tree yes; the houses are rooted in descr_strat - the parser flags every
// rootless male family member a family head), but the faction leader is NOT the heir.
// When the engine promotes its own fallback candidate (heir -> eldest son -> house
// ranking), this module runs the faction's historical selection over the eligible
// candidates and installs the winner. Player and AI factions run the same flow.
// The republics also name the runner-up of each draw heir designate - the engine
// re-picks its heir dynastically after every promotion, and left alone the heir line
// and the interim promotions calcify onto one blood family. The winner is invested
// with the faction's office ancillary at once; the turn roll keeps it on the leader.
//
// Methods, each from the historical record:
//   venice   la sorte: a single draw over the patriciate, one candidate per house, the
//            previous doge's house barred from the next draw, candidacy from 55 - the
//            doges were elders, very often very senile.
//   ragusa   the Major Council elects the Rector from the nobles over fifty; the two-year
//            re-election cooldown is the previous rector's house barred.
//   florence the tratte: names from the borse drawn for the gonfalonieriate; any
//            patrician from thirty, no house barred - the office rotated through all the
//            houses.
//   genoa    the council acclaims a doge for life: the draw weighted by influence, the
//            faction strength of the great houses, and no house barred - the dogeship
//            oscillated between the same families for a century.
//   swiss    the Tagsatzung of the eight old cantons elects a presiding Schultheiss:
//            candidacy from twenty, the previous magistrate's house barred - no Swiss
//            office was hereditary, the same men returned to office again and again, and
//            the confederal chair moved between the cantons. The runner-up is named
//            heir designate like the republics.
//   mamluks  the majlis of the emirs: candidacy is the house heads themselves (the
//            emirs) plus the departed sultan's own household, weighted by command and
//            authority so the strongest emir is usually acclaimed - the way a son or a
//            khushdash of the dead sultan was pushed first and pushed aside only when
//            outmatched.
//
// The draw uses math.rand() - the saved campaign-seeded stream - so it never perturbs the
// engine's own RNG and replays identically from a reloaded save.
//
// Lives at <mod>/script/modules/elective_succession.nut.

// ---- tuning -------------------------------------------------------------------------------------

// per faction:
//   minAge / fallbackAge   candidacy floor, and the floor when the bench is empty
//   barPrevHouse           the incumbent's house barred from the next draw (Venetian
//                          no-house-succeeds-itself, the Ragusan cooldown)
//   favorPrevHouse         weight multiplier for the departed leader's own household
//                          (the Mamluk son-or-khushdash bonus; 1 = none)
//   emirsOnly              candidacy is the house heads themselves plus the departed
//                          leader's household (the Mamluk majlis)
//   designateHeir          after each election name the runner-up of the draw heir
//                          designate, and keep the engine's dynastic re-picks out of
//                          the line: left alone the engine re-designates its heir by
//                          blood after every promotion, and the heir line calcifies
//                          on the ruling house. The sultanate keeps its dynastic heir.
//   officeAncillary        the office ancillary the winner is invested with at once -
//                          not at the next turn start, where the ancillary triggers
//                          put it. The turn roll keeps it on whoever stands, so a
//                          faction whose office had no grant trigger at all is covered.
//   weightBy               equal | influence | might
//   noun                   how the candidates are called in the notice
//   office / picture       the notice title and event picture (falls back to
//                          historic_event.tga when the culture folder lacks it)
//   council / acclaim      the notice body, opening and close
local FACTIONS = {
    venice = {
        minAge = 55, fallbackAge = 40, barPrevHouse = true, favorPrevHouse = 1, emirsOnly = false, onePerHouse = true,
        designateHeir = true,
        officeAncillary = "doge_of_venice",
        weightBy = "equal", noun = "patricians",
        office = "Doge of Venice", picture = "council_succeess",
        council = "The Great Council of the Republic assembled in all its numbers to choose a successor.",
        acclaim = "By the acclaim of the Council he is raised to the ducal throne.",
    },
    ragusa = {
        minAge = 50, fallbackAge = 35, barPrevHouse = true, favorPrevHouse = 1, emirsOnly = false, onePerHouse = true,
        designateHeir = true,
        officeAncillary = "rector_of_ragusa",
        weightBy = "equal", noun = "patricians",
        office = "Rector of Ragusa", picture = "council_succeess",
        council = "The Major Council convened in the Rector's Palace to choose a new Rector.",
        acclaim = "The keys of the Republic are placed in his hands for his term.",
    },
    florence = {
        minAge = 30, fallbackAge = 20, barPrevHouse = false, favorPrevHouse = 1, emirsOnly = false, onePerHouse = true,
        designateHeir = true,
        officeAncillary = "citizen_of_florence",
        weightBy = "equal", noun = "patricians",
        office = "Gonfaloniere of Justice", picture = "council_succeess",
        council = "The names in the leather borse were drawn for the gonfalonieriate - the tratte of the Signoria.",
        acclaim = "The standard of Justice is placed in his hands before the assembled Signoria.",
    },
    genoa = {
        minAge = 35, fallbackAge = 25, barPrevHouse = false, favorPrevHouse = 1, emirsOnly = false, onePerHouse = true,
        designateHeir = true,
        officeAncillary = "doge_of_genoa",
        weightBy = "influence", noun = "patricians",
        office = "Doge of Genoa", picture = "council_succeess",
        council = "The councils of Genoa chose a doge for life, the factions of the city counting their strength.",
        acclaim = "Before the cathedral of San Lorenzo he is proclaimed doge.",
    },
    switzerland = {
        minAge = 20, fallbackAge = 16, barPrevHouse = true, favorPrevHouse = 1, emirsOnly = false, onePerHouse = true,
        designateHeir = true,
        officeAncillary = "schultheiss_of_switzerland",
        weightBy = "equal", noun = "Confederates",
        office = "Schultheiss of Switzerland", picture = "council_succeess",
        council = "The delegates of the eight old cantons met in the Tagsatzung to choose a presiding magistrate for the Confederacy.",
        acclaim = "By the voices of the cantons he is raised to the Schultheissiate.",
    },
    mamluks = {
        minAge = 35, fallbackAge = 20, barPrevHouse = false, favorPrevHouse = 3, emirsOnly = true, onePerHouse = true,
        designateHeir = false,
        officeAncillary = "mamluk_sultan",
        weightBy = "might", noun = "emirs",
        office = "Sultan", picture = "familyevent_newleader",
        council = "The emirs of the realm convened in the citadel of Cairo, and the bay'ah was asked of the strongest.",
        acclaim = "The emirs swear the oath of loyalty, and the new sultan takes the throne in Egypt.",
    },
}

// ---- state and helpers --------------------------------------------------------------------------

local math = require("math")
local persistent = require("game.persistent")
local campaign = ::game.campaign()

local function log(line) {
    println("[elections] " + line)
}

// per faction: elections held, the record this module installed last, the incumbent's
// house key. Saved with the campaign.
local function state(faction) {
    if (!("electiveSuccession" in persistent)) persistent.electiveSuccession <- {}
    local all = persistent.electiveSuccession
    if (!(faction.name in all)) all[faction.name] <- { elections = 0, leaderLabel = "", lastHouse = "", heirLabel = "" }
    local st = all[faction.name]
    if (!("heirLabel" in st)) st.heirLabel <- "" // a save from before the heir designation
    return st
}

local function labelOf(rec) {
    if (rec == null || !rec.valid) return ""
    local lbl = rec.label
    if (lbl == null || lbl == "") lbl = rec.ensureLabel()
    return lbl
}

local function nameOf(rec) {
    if (rec == null || !rec.valid) return "(nobody)"
    return rec.displayName
}

// walk up the paternal line to the family head, mirroring the engine's own house_of():
// a man who married in follows his wife's line instead
local function houseHeadOf(rec) {
    local cur = rec
    local steps = 0
    while (cur != null && !cur.isFamilyHead && steps < 32) {
        if (cur.parent != null)
            cur = cur.parent
        else if (cur.spouse != null && cur.spouse.parent != null)
            cur = cur.spouse.parent
        else if (cur.spouse != null && cur.spouse.isFamilyHead)
            cur = cur.spouse
        else
            return null
        steps = steps + 1
    }
    if (cur != null && cur.isFamilyHead) return cur
    return null
}

local function houseKeyOf(rec) {
    local head = houseHeadOf(rec)
    if (head == null) return "nohouse"
    return "house_" + labelOf(head)
}

local function houseNameOf(rec) {
    local head = houseHeadOf(rec)
    if (head == null || !head.valid) return "the patriciate"
    return head.lastName
}

local function isEligible(rec, faction, minAge) {
    if (rec == null || !rec.valid) return false
    if (rec.faction != faction) return false
    if (!rec.isFamilyMember) return false
    if (!rec.isMale) return false
    if (rec.isChild) return false
    if (!rec.isAlive) return false
    if (rec.isOffMap()) return false // the incumbent must stand in the state
    if (rec.isLeader()) return false // the departed incumbent is never a candidate
    if (rec.age < minAge) return false
    return true
}

local function gather(faction, minAge) {
    local out = []
    local n = faction.characterRecordCount
    for (local i = 0; i < n; i++) {
        local rec = faction.characterRecord(i)
        if (isEligible(rec, faction, minAge)) out.append(rec)
    }
    return out
}

// the sorte falls on houses, not men: one candidate per house per draw
local function onePerHouse(cands) {
    local seen = {}
    local out = []
    foreach (c in cands) {
        local key = houseKeyOf(c)
        if (!(key in seen)) {
            seen[key] <- true
            out.append(c)
        }
    }
    return out
}

local function weightOf(rec, cfg, st) {
    local w = 1
    if (cfg.weightBy == "influence") {
        if (rec.influence > 0) w = 1 + rec.influence
    }
    else if (cfg.weightBy == "might") {
        if (rec.command > 0 || rec.authority > 0) w = 1 + 2 * (rec.command + rec.authority)
    }
    if (st.lastHouse != "" && houseKeyOf(rec) == st.lastHouse) w = w * cfg.favorPrevHouse
    return w
}

// one draw from the saved stream: reproducible across reloads, and it never perturbs
// the engine's own RNG. rand() is non-negative.
local function drawFrom(pool, cfg, st) {
    local total = 0
    foreach (c in pool) total = total + weightOf(c, cfg, st)
    if (total < 1) total = pool.len()
    local pick = math.rand() % total
    foreach (c in pool) {
        pick = pick - weightOf(c, cfg, st)
        if (pick < 0) return c
    }
    return pool[pool.len() - 1]
}

// ---- the heir designate --------------------------------------------------------------------------

// The engine re-designates its heir dynastically after every promotion: the departed
// leader's sons first, then the ruling house, then house seniority - so in a republic
// the heir line calcifies onto whichever family the engine keeps adopting into, and
// the interim promotion on the doge's death is another son of the same house. The
// republics instead keep an heir designate of their own: the runner-up of the last
// draw. With one candidate per house he is of another house by construction, he was
// eligible this year, and the engine's interim promotion lands on a patrician.
local function designateHeir(faction, cfg, pool, winner, st) {
    if (!cfg.designateHeir) return // the Mamluk sultanate keeps its dynastic heir
    if (pool == null || pool.len() < 2) return // nobody but the winner stood
    local winnerLabel = labelOf(winner)
    local runner = null
    local runnerW = -1
    foreach (c in pool) {
        if (labelOf(c) == winnerLabel) continue // boxed records compare by label, not identity
        local w = weightOf(c, cfg, st)
        if (w > runnerW) { runner = c; runnerW = w }
    }
    if (runner == null || !runner.valid) return
    try {
        faction.heir = runner
        st.heirLabel = labelOf(runner)
        log(faction.name + ": " + nameOf(runner) + " of " + houseNameOf(runner) + " named heir designate")
    }
    catch (err) {
        log(faction.name + ": heir designation FAILED - " + err)
    }
}

// On the turn roll, whatever the engine did to the heir in between - its dynastic
// re-designation under an interim promotee, an adoption, a death - is brought back
// in line. The recorded designate is restored while he still stands; otherwise the
// choice is drawn again from the patriciate, and never from the doge's own house.
// An heir of another house with no designate on record stands: the descr_strat
// heirs (Malipiero, Goze) are the historical next incumbents, and are not touched.
local function maintainHeir(faction, cfg) {
    if (!cfg.designateHeir) return
    local st = state(faction)
    local cur = faction.heir
    if (cur != null && cur.valid && st.heirLabel != "" && labelOf(cur) == st.heirLabel)
        return // the designate still stands

    local leader = faction.leader
    local leaderKey = (leader != null && leader.valid) ? houseKeyOf(leader) : ""

    if (st.heirLabel != "") {
        // the recorded designate: restore him while he stands
        local n = faction.characterRecordCount
        for (local i = 0; i < n; i++) {
            local rec = faction.characterRecord(i)
            if (rec != null && rec.valid && rec.isAlive && !rec.isLeader() && labelOf(rec) == st.heirLabel) {
                try { faction.heir = rec }
                catch (err) { log(faction.name + ": heir restore FAILED - " + err) }
                return
            }
        }
    }
    else if (cur != null && cur.valid && leaderKey != "" && houseKeyOf(cur) != leaderKey)
        return // a sound pre-election heir of another house

    // no sound designate stands: draw the choice from the patriciate, never the
    // doge's own house - that is the calcification this exists to break
    local bench = gather(faction, cfg.minAge)
    if (bench.len() == 0) bench = gather(faction, cfg.fallbackAge)
    local best = null
    local bestW = -1
    foreach (c in bench) {
        if (c.isLeader()) continue
        if (leaderKey != "" && houseKeyOf(c) == leaderKey) continue
        local w = weightOf(c, cfg, st)
        if (w > bestW) { best = c; bestW = w }
    }
    if (best == null || !best.valid) return
    try {
        faction.heir = best
        st.heirLabel = labelOf(best)
        log(faction.name + ": heir designate " + nameOf(best) + " of " + houseNameOf(best))
    }
    catch (err) {
        log(faction.name + ": heir maintenance FAILED - " + err)
    }
}

// The office ancillary: the election's spoils. The departed holder is dead, so the
// winner takes it at once - not at the next turn start, where the descr_ancillaries
// triggers put it - and the turn roll keeps it on whoever stands. Factions whose
// office had no grant trigger at all (the Mamluk sultanate) are covered by the same
// sweep, so an incumbent is never left without his office.
local function grantOffice(faction, cfg, rec) {
    if (cfg.officeAncillary == "") return
    if (rec == null || !rec.valid || !rec.isAlive) return
    try {
        if (rec.hasAncillary(cfg.officeAncillary)) return
        if (rec.acquireAncillary(cfg.officeAncillary, true))
            log(faction.name + ": " + nameOf(rec) + " invested with " + cfg.officeAncillary)
    }
    catch (err) {
        log(faction.name + ": office ancillary FAILED - " + err)
    }
}

// ---- the election --------------------------------------------------------------------------------

local function elect(faction, cfg, enginePick) {
    local st = state(faction)

    // the candidacy ladder: at the age floor, the emirsOnly factions elect from the house
    // heads (the emirs) plus the departed leader's own household; everyone else from the
    // whole patriciate. If the bench is empty the fallback age opens.
    local cands = []
    local bench = gather(faction, cfg.minAge)
    if (cfg.emirsOnly) {
        foreach (c in bench)
            if (c.isFamilyHead || (st.lastHouse != "" && houseKeyOf(c) == st.lastHouse))
                cands.append(c)
    }
    else {
        cands = bench
    }
    if (cands.len() == 0) cands = gather(faction, cfg.fallbackAge)

    if (cands.len() == 0) {
        log(faction.name + ": no eligible candidate; keeping the engine's choice (" + nameOf(enginePick) + ")")
        st.leaderLabel = labelOf(enginePick)
        grantOffice(faction, cfg, enginePick)
        return
    }

    if (cfg.onePerHouse) cands = onePerHouse(cands)

    local pool = cands
    if (cfg.barPrevHouse && st.lastHouse != "") {
        pool = []
        foreach (c in cands)
            if (houseKeyOf(c) != st.lastHouse) pool.append(c)
        if (pool.len() == 0) {
            // a one-house state is still better off with a head than without
            pool = cands
            log(faction.name + ": only the incumbent's house is eligible; the bar is lifted")
        }
    }

    local winner = drawFrom(pool, cfg, st)
    if (winner == null || !winner.valid) {
        log(faction.name + ": the draw came up empty; keeping the engine's choice")
        st.leaderLabel = labelOf(enginePick)
        grantOffice(faction, cfg, enginePick)
        return
    }

    st.elections = st.elections + 1

    // install him, unless the engine already promoted this very man
    if (!winner.isLeader()) {
        local ok = faction.setLeader(winner, true)
        if (!ok) {
            log(faction.name + ": setLeader refused, retrying through the leader property")
            faction.leader = winner // same accessor, full promotion path
        }
    }
    st.leaderLabel = labelOf(winner)
    st.lastHouse = houseKeyOf(winner)
    grantOffice(faction, cfg, winner)
    designateHeir(faction, cfg, pool, winner, st)

    // the notice: raised for the electing faction only; isChoice is off - the Republic
    // does not take questions. The picture name also bumps its event counter.
    local body = cfg.council + "\n\n" + pool.len() + " " + cfg.noun + " stood for the succession, and the choice fell on " +
        nameOf(winner) + " of " + houseNameOf(winner) + ".\n\n" + cfg.acclaim
    try {
        campaign.raiseEvent(cfg.picture, "A New " + cfg.office, body, false, -1, -1, [faction.id])
    }
    catch (err) {
        log(faction.name + ": notice FAILED - " + err)
    }

    log(faction.name + ": election " + st.elections + " - " + nameOf(winner) + " of " +
        houseNameOf(winner) + " chosen from " + pool.len() + " candidates")
}

// ---- wiring --------------------------------------------------------------------------------------

// The engine has just promoted its own fallback candidate. Let that stand, then hold the
// election. The leaderLabel guard swallows the echo: our own promotion re-fires
// BecomesFactionLeader (engine events queue on the world's pending list), and the record
// we installed is the one that arrives in that echo.
local busy = false

::events.on("BecomesFactionLeader", function(e) {
    if (busy) return // synchronous re-entry, should not happen: queued

    local rec = e.characterRecord
    local faction = e.faction
    if (faction == null && rec != null) faction = rec.faction
    if (faction == null || !faction.valid) return
    if (!(faction.name in FACTIONS)) return

    local st = state(faction)
    if (rec != null && rec.valid && st.leaderLabel != "" && labelOf(rec) == st.leaderLabel)
        return // our own promotion echoing back
    if (rec == null || !rec.valid) return

    busy = true
    try { elect(faction, FACTIONS[faction.name], rec) }
    catch (err) { log(faction.name + ": the election threw - " + err) }
    busy = false
})

// Safety net: a departed leader with nobody the engine would promote leaves the state
// headless - the one situation these systems exist to fix.
::events.on("turnChanged", function(turn) {
    foreach (name, cfg in FACTIONS) {
        local faction = campaign.factionByName(name)
        if (faction == null || !faction.valid) continue
        if (faction.status != 0) continue // 0 alive
        if (faction.leader == null) {
            log(name + " is leaderless on turn " + turn + "; convening the electors")
            busy = true
            try { elect(faction, cfg, null) }
            catch (err) { log(name + ": the election threw - " + err) }
            busy = false
        }
        maintainHeir(faction, cfg)
        grantOffice(faction, cfg, faction.leader)
    }
})

log("loaded: elective succession for " + FACTIONS.len() + " factions")
