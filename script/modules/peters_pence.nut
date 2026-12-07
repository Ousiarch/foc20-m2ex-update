// Peter's Pence: the harvest tenth of Catholic Europe, collected by Rome and spent on the frontier.
//
// COLLECTION. At every Catholic faction's turn start the Church takes TITHE_RATE of that faction's
// last completed turn's farming income (economyAt(1).farmingIncome, the same figure the economy CSV
// logs - the tithe of the harvest, so it pulses with the seasons: winter turns collect ~40% of a
// summer turn). A payer under PAYER_FLOOR pays nothing (the Church does not squeeze the destitute:
// in the 2026-12-04 test run 19 of 32 Catholics sat under the floor most turns), and Rome stops
// collecting once its treasury holds FUND_CAP - the chest is full, the tithe holiday begins. The
// money moves payer -> papal treasury at once, so the papal treasury is the fund, and its float
// smooths the seasonal pulse.
//
// DISTRIBUTION, at the papal turn start, in this order:
//   1. EMERGENCY. A Catholic at war with the infidel and under EMERGENCY_FLOOR has first claim,
//      up to EMERGENCY_GRANT, before anyone else is paid. This replaces, for the frontier, the
//      tier-3 loan the debt script never delivers (deep-negative factions never reach the tier-0
//      window - see the 2026-12-05 economy analysis).
//   2. THE ANCHORS. Albania, Rhodes and Hungary. At war with any INFIDEL faction they take their
//      ANCHORS share of the distributable fund; at peace they keep a RETAINERS share - Skanderbeg's
//      pension did not stop when the Sultan did. Hungary is the exception: RETAINERS 0.0, no
//      peacetime pension, the sword is sheathed in peace (2026-12-07).
//   3. THE FIELD. Every other Catholic at war with the infidel splits FIELD_SHARE evenly, so
//      Cyprus or Venice joining the war widens the rolls instead of starving the anchors.
//   Grants are capped per recipient (GRANT_CAP / DEFAULT_CAP) and skipped for the rich
//   (RICH_CAP). Whatever is left stays in Rome as the war chest. PAPAL_FLOAT is never paid out.
//
// SELF-SUFFICIENCY (2026-12-07, the Hungary request). A recipient at war with the infidel is
// taken off the subsidy rolls for that payout if it is solvent on both measures at once: treasury
// >= SELF_TREASURY and last completed turn's net income >= SELF_INCOME. Rome does not bankroll
// the consistent earner; the moment either measure slips the grants resume. Calibrated on the
// 2026-12-07 -ai run: Hungary would have been subsidized through its whole turn 1-16 debt
// crunch (bottom -29,290) and gated off during its fat late game (17 of 48 turns).
//
// CRUSADING PRIVILEGE (2026-12-07). A Catholic at war with the infidel pays no tithe that turn -
// the Church suspended the harvest tenth for realms doing its fighting (as it did for Hungary's
// crusade-era kings). Without this the frontier bankrolls its own subsidy: Hungary the payer
// was also Hungary the anchor.
//
// The war gate is campaign.diplomacyWith(...).state >= AT_WAR (600), the same read border_raids
// uses. Like corruption and the trade levies, the money is written straight to the treasury: the
// economy CSV sees it in the money column, not the income columns. Log lines carry the prefix
// "peters pence:" so _claude_tools\economy_csv.py can parse them into a column, the way it reads
// the plunder and kharaj lines.
//
// Lives at <mod>/script/modules/peters_pence.nut.
//
// ACTIVE (2026-12-06): activated from script/peters_pence_draft.nut. Sizing from the 2026-12-04
// -ai run: ~5-6k collected per turn in practice (9.9k if every Catholic were solvent), against a
// maximum payout of ~4.7k, with the winter collection floor (~4.7k) still above the anchor payout
// alone (~3.3k). Pair this with the same date's border_raids change (Albania added to RAIDERS):
// the pence is the passive lifeline, the raids the active one, and neither alone closes the
// run-4 gap (Albania real income 72/turn against ~3,300 of army and court).

// ---- tuning: the flock and the infidels ------------------------------------------------------------
// Catholics per data/descr_sm_factions.txt (religion catholic), minus the collector. Bohemia
// (hussite) and the Bratrici (taborite) are not of the flock; the Orthodox and Georgians keep
// their own treasuries.
local CATHOLICS = [
    "acciaiuoli", "albania", "anjou", "archipelago", "austria", "bavaria", "bosnia", "burgundy",
    "croatia", "cyprus", "epirus", "ferrara", "florence", "france", "frankopans", "freiburg",
    "gattilusi", "genoa", "hungary", "landshut", "milan", "poland", "ragusa", "rhodes", "sava",
    "savoy", "siena", "switzerland", "trinacria", "tyrol", "venice", "wurttemberg"
]
// Islam per data/descr_sm_factions.txt: the crusade's targets.
local INFIDELS = [
    "al_fadl", "al_mughamis", "alaiye", "aq_qoyunlu", "awlad_sulaym", "aydin", "banu_uqba",
    "bejaia", "bitlis", "dabbab", "dulkadirs", "hafsids", "hawwara", "horde", "karaman",
    "mamluks", "ottoman", "qara_qoyunlu", "ramadanids", "tatars", "touggourt"
]
const COLLECTOR = "papal_states"

const TITHE_RATE = 0.10       // of the payer's last completed turn's farming income
const TITHE_MIN = 50          // below this nothing is collected or paid out (bookkeeping noise)
const PAYER_FLOOR = 3000      // a Catholic under this treasury pays nothing that turn
const FUND_CAP = 25000        // Rome stops collecting above this: a full war chest is enough
const PAPAL_FLOAT = 4000      // Rome keeps this much undistributed: the running reserve

const EMERGENCY_FLOOR = -2000 // a recipient under this has first claim...
const EMERGENCY_GRANT = 1000  // ...up to this much, before the shares

local ANCHORS = { albania = 0.35, rhodes = 0.15, hungary = 0.30 }  // wartime share of the distributable fund
local RETAINERS = { albania = 0.15, rhodes = 0.10, hungary = 0.0 } // peacetime share; Hungary: no pension in peace
const FIELD_SHARE = 0.35                            // other Catholics at war split this evenly
local GRANT_CAP = { albania = 2500, hungary = 3000 }  // per-recipient per-payout ceiling
const DEFAULT_CAP = 1200
const RICH_CAP = 10000        // a recipient this rich needs no subsidy that turn
const SELF_TREASURY = 8000    // self-sufficiency gate: solvent on both measures, off the rolls
const SELF_INCOME = 3000      // last completed turn's net income at or above this counts as consistent

const AT_WAR = 600            // diplomacy state for war (as border_raids)

// ---- session caches ---------------------------------------------------------------------------------
// M2EX Squirrel has no array.find() (2026-12-06 log: "the index 'find' does not exist"), so the
// flock is also kept as a table for the `in` membership test the hook uses.
local S = { flock = null, flockIds = null, infidels = null, rome = null }   // rebuilt once per session

local function byIds(names) {
    local wanted = {}
    foreach (n in names)
        wanted[n] <- true
    local ids = []
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (f != null && (f.name in wanted))
            ids.append(f.id)
    }
    return ids
}

local function resolve() {
    if (S.flock == null) {
        S.flock = byIds(CATHOLICS)
        S.flockIds = {}
        foreach (id in S.flock)
            S.flockIds[id] <- true
        S.infidels = byIds(INFIDELS)
        for (local i = 0; i < ::game.factionCount(); i++) {
            local f = ::game.faction(i)
            if (f != null && f.name == COLLECTOR)
                S.rome = f
        }
    }
    return S.rome
}

local function atWarWithInfidel(f, campaign) {
    foreach (id in S.infidels) {
        local d = null
        try { d = campaign.diplomacyWith(f.id, id) } catch (_e) {}
        if (d != null && d.state >= AT_WAR)
            return true
    }
    return false
}

// ---- self-sufficiency -------------------------------------------------------------------------------
// Off the subsidy rolls when solvent on both measures at once: a full treasury AND a last
// completed turn that netted SELF_INCOME. A realm that is rich but bleeding (war spending
// outrunning income) stays on the rolls; a realm with one good turn against a near-empty
// treasury does not get gated off.
local function selfSufficient(f) {
    local net = null
    try { net = f.netIncome } catch (_e) {}
    return (f.money >= SELF_TREASURY && net != null && net >= SELF_INCOME)
}

// ---- collection -------------------------------------------------------------------------------------
local function collect(f, rome, campaign) {
    local e = null
    try { e = f.economyAt(1) } catch (_e) {}
    if (e == null || !("farmingIncome" in e))
        return
    local farming = e.farmingIncome
    if (farming == null)
        return
    local tithe = (farming * TITHE_RATE).tointeger()
    if (tithe < TITHE_MIN)
        return
    if (f.money < PAYER_FLOOR)
        return                                  // the destitute pay nothing
    if (atWarWithInfidel(f, campaign))
        return                                  // crusading privilege: no tithe from a realm at war with the infidel
    if (rome.money >= FUND_CAP)
        return                                  // the tithe holiday
    f.money = f.money - tithe
    rome.money = rome.money + tithe
    println("peters pence: tithe " + tithe + " from " + f.name + " (farming " + farming
        + ") to " + rome.name + " (fund " + rome.money + ")")
}

// ---- distribution -----------------------------------------------------------------------------------
local function grant(rome, f, amount, kind, remaining) {
    if (amount > remaining)
        amount = remaining
    local cap = (f.name in GRANT_CAP) ? GRANT_CAP[f.name] : DEFAULT_CAP
    if (amount > cap)
        amount = cap
    if (amount < TITHE_MIN)
        return 0
    rome.money = rome.money - amount
    f.money = f.money + amount
    println("peters pence: " + kind + " grant " + amount + " to " + f.name
        + " (treasury " + f.money + ", fund left " + rome.money + ")")
    return amount
}

local function payOut(rome, campaign) {
    local distributable = rome.money - PAPAL_FLOAT
    if (distributable < TITHE_MIN)
        return

    // the rolls: living, not-rich Catholics; anchors are gathered with their war and
    // self-sufficiency flags. The self-sufficient stay eligible for emergency (deep red
    // treasury cannot coexist with the gate) but not for shares.
    local anchors = []      // { f, war, self }
    local field = []        // factions
    local flock = {}
    foreach (id in S.flock)
        flock[id] <- true
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (f == null || !(f.id in flock) || f.id == rome.id)
            continue
        if (f.settlementCount <= 0 || f.money > RICH_CAP)
            continue
        local war = atWarWithInfidel(f, campaign)
        if (f.name in ANCHORS)
            anchors.append({ f = f, war = war, self = selfSufficient(f) })
        else if (war) {
            if (selfSufficient(f))
                println("peters pence: " + f.name + " skipped - self-sufficient (treasury " + f.money + ")")
            else
                field.append(f)
        }
    }

    // 1. emergency first: any Catholic on the rolls at war and deep in the red
    local remaining = distributable
    foreach (a in anchors)
        if (a.war && a.f.money < EMERGENCY_FLOOR)
            remaining -= grant(rome, a.f, EMERGENCY_GRANT, "emergency", remaining)
    foreach (f in field)
        if (f.money < EMERGENCY_FLOOR)
            remaining -= grant(rome, f, EMERGENCY_GRANT, "emergency", remaining)
    if (remaining < TITHE_MIN)
        return

    // 2. the anchors: full shares at war, retainers at peace; the self-sufficient get nothing
    foreach (a in anchors) {
        if (a.self) {
            if (a.war)
                println("peters pence: " + a.f.name + " skipped - self-sufficient (treasury " + a.f.money + ")")
            continue
        }
        local share = a.war ? ANCHORS[a.f.name] : RETAINERS[a.f.name]
        local kind = a.war ? "anchor" : "retainer"
        remaining -= grant(rome, a.f, (distributable * share).tointeger(), kind, remaining)
    }

    // 3. the field: the remaining war Catholics split the field share evenly
    if (field.len() > 0) {
        local each = (distributable * FIELD_SHARE / field.len()).tointeger()
        foreach (f in field)
            remaining -= grant(rome, f, each, "field", remaining)
    }
}

// ---- the turn hook ----------------------------------------------------------------------------------
::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null)
            return
        local rome = resolve()
        if (rome == null || rome.settlementCount <= 0)
            return                              // Rome has fallen: no tithe, no payouts
        local c = ::game.campaign()
        if (c == null)
            return
        if (f.id == rome.id)
            payOut(rome, c)                     // Rome pays at its own turn start
        else if (f.id in S.flockIds)
            collect(f, rome, c)                 // the flock pays at theirs
    }
    catch (err) {
        println("peters pence: FAILED - " + err)
    }
})

println("peters pence: ready")
