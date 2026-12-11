// Invasions on the jihad engine. 2026-12-08: renamed from ottoman_campaigns.nut and generalised
// into two programs sharing the single global jihad slot; native jihads stay switched off and
// this module calls the jihad (renamed "Invasion" in the text tables) itself:
//
//   1. Ottoman campaigns - date-gated campaigns against Christian neighbours of the Ottoman
//      state, drawn bordering-first, randomly among the due ones. Alongside the historical
//      windows sit the situational campaigns (see header (e)): reconquest of the Muslim
//      heartland, the Christian holdings of Greece and the Aegean, and Vienna once the
//      frontier reaches it - so every Christian province in the Ottoman vicinity is a
//      potential target, whoever holds it.
//   2. Tatar raids - at random, against a random settlement of Moldova, Wallachia, Poland or
//      Kiev. Like the campaigns the draw is bordering-first: a candidate on the Tatar frontier
//      is drawn before any distant one, and the pick inside the tier is random. A raid that
//      takes its target does NOT keep the town: on the next Tatar turn the
//      settlement is handed to the slave faction with a fresh rebel garrison, and the sack pays
//      the horde per head of the town's people (the jihad reward adds its own). Raids burn out
//      the border rather than reshape it.
//
// The jihad machinery gives the marching armies doubled movement for the
// marching armies (descr_campaign_db movement_points_modifier), the AI crusade controller driving
// them at the target at top priority, crusading-only mercenaries (the `religions { islam }
// crusading` rows of descr_mercenaries.txt: the Ottoman block on the campaign route pools, the
// Tatar block in the northern pools), and the reward on success.
//
// Native paths closed (engine source, build 2026-12-03):
//   - AI imams (ai_priest_controller.cpp) and the player's imam "Call Jihad" button
//     (character_info_pieces.cpp) both need piety >= required_jihad_piety, now 99 in
//     descr_campaign_db; jihad_called_start_turn int="9999" is a second lock on the AI.
//   - Anything else (console, an old save): CrusadeCalled for a jihad this module did not start is
//     cancelled on the next frame.
//
// Keeping other Muslim factions out. Every islam AI faction joins a running jihad on its own
// (AI_GLOBAL_STRATEGY_DIRECTOR::pr_consider_crusade) and joining declares war on the target
// (CRUSADE_BASE::on_character_join). The only gate is CHARACTER::can_join_crusade's join window, so
// for an AI caller the window is closed the moment the invasion starts (joinWindow 0, startTurn one
// back) and the module joins the caller's own stacks itself: Character.joinJihad() skips
// can_join_crusade. Each caller turn it tops the force up. The per-general no-progress test runs
// from each general's own join turn and only penalises humans, so the closed window costs nothing.
// A human Ottoman or Tatar player gets an open window (JOIN_WINDOW_HUMAN), joins by hand, and no
// levy is made.
//
// Targets are NEVER Muslim-owned. The jihad is hard-wired as Muslims against infidels:
// AI_CRUSADE_CONTROLLER::pr_can_attack_army will not engage Muslim field armies, and the strat UI
// refuses a human jihad army's attack on a Muslim faction (TMT_JIHAD_CANNOT_ATTACK_MUSLIM). Karaman
// and the other beyliks are steered through ai_focus.nut (the Ottoman long-term goal director) instead.
//
// (f) War to the death (2026-12-09). The Ottomans historically ground their small neighbours down,
// but the AI sued for peace the moment the balance tipped and the loser rebuilt: the 2026-12-09
// run left karaman a one-settlement zombie for 60+ turns. The engine's forever-war mask
// (DIPLOMACY_MANAGER::setForeverWar, src/game/faction_diplomacy.cpp) blocks every path to peace,
// alliance and protectorate for a locked pair - AI missions (pr_mission_valid), script
// setDipStance, all of it - while the war itself stays a normal war that can still go quiet.
// Each Ottoman turn the warlock sweeps the locked set: factions that died or lost their last
// settlement are unlocked (a stale mask on a removed faction is inert), and every at-war
// neighbour that qualifies is locked. Qualifying = at war, not human, not slave, not the
// Ottomans' protectorate, not moldova (a scripted vassal answer), and either on WAR_TO_DEATH
// (rhodes, karaman, aydin, gattilusi, at any size) or small (at most WARLOCK_MAX_SETTLEMENTS
// settlements) AND bordering the Ottomans. Big peers like venice stay negotiable - wars
// between peers must be able to end. A campaign target's owner is locked the moment the
// campaign starts, under the same test. Serbia is deliberately NOT exempt: locked on first war.
// truce.nut needs no change: it already detects forever war and stands down.
//
// The slot is single and global: one invasion of either kind runs at a time. The global gap
// (MIN_GAP_TURNS after the last one ended) rests the slot for both programs; raids additionally
// wait RAID_GAP turns after the last raid. When a campaign and a raid are both ready in the same
// round, whichever faction's turn comes first wins the slot; campaign windows are years wide, so a
// preempted campaign simply fires a few rounds later.
//
// Engine rules worth knowing:
//   - Success: an army on the invasion takes the target.
//   - Cancelled: a Muslim army NOT on the invasion takes it (JIHAD::on_target_taken), e.g. an
//     unlevied stack of the caller. The campaign is spent either way (a repeating one goes on
//     cooldown); a cancelled raid simply yields no handover.
//   - Failed: after the window, no general left on it or too little army left.
//   - The crusade controller has no naval logic of its own: island and across-the-sea targets rely
//     on the general AI's fleets.
//
// State in event counters (saved by the engine; names are save-compatible, never rename them):
//   ottoman_evt_<id>            turn that campaign was last called (0 = never)        [name kept]
//   ottoman_jihad_active        1 while the running jihad was started by this module  [name kept]
//   ottoman_jihad_last_end      turn the last invasion of either kind ended           [name kept]
//   invasion_owner              which program owns the running jihad: 1 Ottoman, 2 Tatar
//                               (0 while jihad_active is 1 = old save: an Ottoman campaign)
//   tatar_raid_last             turn the last raid was called
//   raid_handover_region        region id of a sacked raid target waiting for handover (-1 = none)
//   raid_handover_due           turn the handover is due
//
// 2026-12-08 (b): keeping the wrong factions out, for real. The 165-turn run: 8 of the 10
// factions that fielded jihad armies were joiners the design never invited (mamluks, hafsids,
// banu_uqba, qara_qoyunlu, al_fadl, aydin, dabbab, horde) - they parked at home for 40+ turns,
// dragged a two-settlement zombie (al_fadl, ~1,000 denari in the bank) across the map, and only
// the mamluk march saved the Kruje campaign, after 47 turns. Three layers:
//   - The window closes at OPEN, not after the levy. The CrusadeCalled anchor fires inside
//     start() itself, and the handler slams joinWindow to 0 (startTurn one back) right there:
//     no gap for pr_consider_crusade, and no dependence on the post-levy writes surviving an
//     exception. The levy is untouched: Character.joinJihad() is the script path and skips
//     can_join_crusade by design ("a script is not a player"). The caller turn re-asserts the
//     closure afterwards, in case anything ever recomputes the fields.
//   - The join police. Whatever still slips through (some engine path the window does not
//     gate), every jihad army of a faction that is not the running program's caller is taken
//     off the jihad again on that faction's turn start (Character.leaveJihad, the engine's own
//     abandon path - the stack keeps its men and position, and the ordinary AI plus desertion
//     rules take it back from there). The war a join declared on the target cannot be undone;
//     the parking and the merc churn can. Skipped while the caller is human: an open window
//     (JOIN_WINDOW_HUMAN) is then the point.
//   - The no-progress kick. The engine counts stalled progress for every general
//     (crusadeNoProgressTurns - the number its own disband penalty is keyed on) but only
//     penalises humans. The caller's AI stacks now get the same test: NO_PROGRESS_KICK turns
//     without progress towards the target and not besieging, and the general is taken off the
//     jihad (the stack keeps its men; the levy tops up with a fresh one in range). The 39-turn
//     park at Arta that burned 287,940 denari of mercenary churn is the case this kills.
//
// 2026-12-08 (c): enforcement at PreFactionTurnStart. The window re-closure and the join police
//   run at the PRE-turn anchor of every faction now, not at the caller's turn: the AI join test
//   (pr_consider_crusade) runs inside the faction's own turn processing, so the pre-turn pass is
//   the last word before it reads the window - a reopening (round-boundary recompute, save/load,
//   an unknown path) cannot survive in front of the next faction's turn - and a wrong joiner is
//   stripped before its AI moves at all, so it never spends a turn on the doubled movement or the
//   crusade controller. The re-closure logs whenever it actually had to close an open window:
//   that line is the diagnostic for whatever reopened it.
//
// 2026-12-08 (d): the target draw is random and the drumbeat slower. The scripted order put
//   Constantinople first, so every campaign opened as a race to the Golden Horn and the conquests
//   read as one scripted westward march instead of the AI's own rhythm. Changes:
//   - The Constantinople campaign is gone. The Ottomans take the city when they are ready, with
//     no scripted incentive; the frontier pressure (any non-Muslim neighbour) can still pick it
//     up the ordinary way once it borders Ottoman land.
//   - The first jihad can fall on the Gattilusi isles, Serbia, Morea or Rhodes with equal odds:
//     all four open in 1449, and among the due campaigns the pick is a RANDOM one of the
//     bordering tier (failing that, of the distant tier) instead of the list's first entry.
//   - Cadence: MIN_GAP_TURNS 6 -> 12 (3 years between invasions) and the per-round chances
//     trimmed, so an invasion lands roughly every third year at best even in a busy decade.
//   - The first INVASIONS_FROM_TURN turns (20 = summer 1453) are invasion-free, campaigns and
//     raids alike: the Ottoman AI sets up its economy and priorities in tranquility before any
//     holy war redirects its treasury and its stacks.
//
// 2026-12-08 (e): the choice is situational, not only historical. Three campaigns were added so
//   the jihad answers the map as it actually stands, not just the script of 1448-1530:
//   - retake: the Muslim heartland of Anatolia, the beylik lands included. At the start every
//     region in its list is Muslim-owned and therefore ineligible (targets are never Muslim),
//     so the campaign sleeps - until Rhodes, a crusading player or anyone else takes one of
//     those regions; from that moment the Ottomans come back at the holding until the land is
//     recovered. A standing reconquest cause, not a date.
//   - greece: every Christian holding of mainland Greece and the Aegean outside the named
//     campaigns' windows - the Byzantine Morea, the Acciaioli duchy, Epirus, the Archipelago,
//     the Venetian stations, the Hospitallers' islands. Constantinople stays deliberately out.
//   - vienna: borderOnly - asleep until the Ottoman frontier actually touches a Habsburg town,
//     then the first of Wien / Wiener Neustadt / St. Polten / Sopron it borders is the target.
//   With the standing frontier pressure (any non-Muslim bordering neighbour) these cover every
//   Christian province in the Ottoman vicinity; which one is called still depends on who holds
//   what, checked anew every round the slot is free.

// ---- tuning -------------------------------------------------------------------------------------
const OTTOMAN = "ottoman"
const TATARS = "tatars"
const SLAVE = "slave"
const RAID_FACTIONS = ["moldova", "wallachia", "poland", "kiev"]   // whose towns get raided
const MIN_GAP_TURNS = 12         // turns between the end of one invasion and the next call (4 = a year; 2026-12-08 6 -> 12 = 3 years)
const INVASIONS_FROM_TURN = 20   // 2026-12-08: no scripted invasion before this turn - the Ottoman AI sets up
                                 // its economy and priorities in tranquility first (turn 20 = summer 1453)
const LEVY_ARMIES = 2            // Ottoman campaigns: 2026-12-07 3 -> 2, enough pressure without draining
const RAID_ARMIES = 3            // raids: massive hosts, three stacks
const LEVY_MIN_UNITS = 8         // smallest stack sent (the engine's own join rule is 8)
const LEVY_MAX_TILES = 70        // campaigns: ignore stacks farther than this from the target
const RAID_MAX_TILES = 80        // raids: a little wider, the steppe is big and the targets far
const RAID_FROM = 1450           // raid years, inclusive
const RAID_TO = 1530
const RAID_CHANCE = 25           // percent per round, once a candidate target exists
const RAID_GAP = 10              // turns between two raids
const RAID_SACK_PER_HEAD = 8     // the sack pays this per soul of the taken town (border_raids' captive price)
const RAID_SACK_MIN = 4000       // a village is worth the ride
const RAID_SACK_MAX = 20000      // a great city cannot break the treasury
const JOIN_WINDOW_HUMAN = 8      // join window when the invader is player-controlled
const NO_PROGRESS_KICK = 10     // 2026-12-08: caller AI stacks this many turns stalled are dismissed
const LOG = true

// War to the death (2026-12-09 f). The Ottomans never let a small neighbour off the table: while a
// qualifying faction is at war with them, the pair is locked in the engine's forever-war mask
// (faction_diplomacy.cpp): the AI can neither sue for peace nor accept it, the target cannot
// submit as a protectorate, and the engine re-opens the war if anything drags the pair apart. The
// mask is saved with the campaign; only the target's death lifts it (warlockSweep).
//   - the WAR_TO_DEATH list: locked the moment a war starts, whatever their size
//   - any other neighbour: borders Ottoman land and holds at most WARLOCK_MAX_SETTLEMENTS towns
//   - never locked: the slave faction, player factions, Ottoman protectorates (the vassalage
//     design stays open - wallachia) and WARLOCK_EXEMPT (moldova: the vassal answer)
//   - a big campaign target (venice over Smyrna) is NOT locked: wars with peers stay negotiable
const WAR_TO_DEATH = ["rhodes", "karaman", "aydin", "gattilusi"]
const WARLOCK_MAX_SETTLEMENTS = 8
const WARLOCK_EXEMPT = ["moldova"]

// Campaigns. 2026-12-08 (d): order in this list no longer matters - among the due, eligible ones
// the pick is a random campaign of the bordering tier, then of the distant tier (see the draw in
// considerCampaigns). Constantinople is deliberately absent (see header (d)): the frontier
// pressure can still target it once it borders Ottoman land, the ordinary way.
//   id        counter suffix, never rename after release (saves key on it)
//   from/to   campaign years, inclusive
//   chance    percent per round once the campaign is the one picked
//   targets   regions in priority order; the first eligible one is used
//   owners    no `targets`: any eligible settlement of these factions bordering Ottoman land, the one
//             closest to an Ottoman field stack. "*" = any non-Muslim owner (rebels included).
//   repeat    turns before the same campaign may be called again; absent = once only
//   borderOnly present: only a target bordering Ottoman land is eligible - the campaign
//             sleeps until the frontier actually reaches it (vienna)
local CAMPAIGNS = [
    // 2026-12-08 (d): the four openings, all live from 1449, the first jihad falls on one of them
    { id = "gattilusi",      from = 1449, to = 1480, chance = 20, targets = ["Mytilene_Region", "Ainos_Region", "Imbros_Region", "Samothrace_Region", "Molyvos_Region"] },
    { id = "serbia",         from = 1449, to = 1465, chance = 20, targets = ["Smederovo_Region", "Novo_Brdo_Region"] },
    { id = "morea",          from = 1449, to = 1466, chance = 20, targets = ["Mystras_Region", "Corinth_Region", "Athens_Region"] },
    { id = "rhodes",         from = 1453, to = 1490, chance = 20, targets = ["Petronium_Region", "Rhodes_Region"] },   // 2026-12-08: Petronium first - the Hospitallers' mainland castle, taking it blocks Rhodian incursions into Anatolia; Rhodes falls once the mainland footing is gone. Starts 20 turns in (1453), not with the 1449 openings
    { id = "belgrade",       from = 1455, to = 1475, chance = 15, targets = ["Nandorfehervar_Region"] },
    { id = "trebizond",      from = 1460, to = 1470, chance = 20, targets = ["Trebizond_Region"] },
    { id = "wallachia",      from = 1461, to = 1470, chance = 20, targets = ["Targoviste_Region"] },
    { id = "bosnia",         from = 1462, to = 1470, chance = 20, targets = ["Bobovac_Region", "Jajce_Region"] },
    { id = "negroponte",     from = 1469, to = 1476, chance = 20, targets = ["Negroponte_Region"] },
    { id = "albania",        from = 1466, to = 1480, chance = 20, targets = ["Kruje_Region"] },
    { id = "moldavia",       from = 1475, to = 1490, chance = 20, targets = ["Cetatea_Alba_Region", "Chilia_Region"] },
    { id = "otranto",        from = 1479, to = 1485, chance = 15, targets = ["Otranto_Region"] },
    // Standing frontier pressure once the named campaigns are spent or not yet due.
    { id = "frontier",       from = 1450, to = 1530, chance = 15, owners = ["*"], repeat = 16 },
    // 2026-12-08 (e): the situational campaigns. retake: every region below is Muslim-owned in
    // 1448, so the campaign has no target until somebody - Rhodes, a crusading player, anyone -
    // actually takes one of them; then it answers, and goes on answering until the land is back.
    { id = "retake",         from = 1449, to = 1530, chance = 25, repeat = 12, targets = [
        // the Ottoman west and south coast first, then the interior
        "Smyrna_Region", "Ephesus_Region", "Manisa_Region", "Bergama_Region", "Edremit_Region",
        "Edincik_Region", "Alasehir_Region", "Usak_Region", "Mugla_Region", "Milas_Region",
        "Marmaris_Region", "Adalia_Region", "Elmali_Region", "Finike_Region", "Mangavat_Region",
        "Isparta_Region", "Uluborlu_Region", "Beysehir_Region", "Seydisehir_Region",
        "Kutahya_Region", "Kisehir_Region", "Guzelhisar_Region", "Balik_Hisar_Region",
        "Kara_Hissar_Region", "Sivrihisar_Region", "Eskisehir_Region", "Angora_Region",
        "Bolu_Region", "Iznik_Region", "Iznikmid_Region", "Bursa_Region", "Corum_Region",
        "Amasya_Region", "Merzifon_Region", "Ladik_Region", "Tokat_Region", "Samsun_Region",
        "Pontoheraklea_Region", "Siwas_Region", "Sarkisla_Region",
        // the beylik lands: Karamanid and Candarid Anatolia
        "Alaiye_Region", "Silfike_Region", "Ermenak_Region", "Karaman_Region", "Konya_Region",
        "Aksehir_Region", "Aksaray_Region", "Nigde_Region", "Kayseri_Region", "Yozgat_Region",
        "Tarsus_Region", "Adana_Region", "Gulek_Region", "Daranda_Region", "Elbistan_Region",
        "Sinop_Region", "Kastamonu_Region", "Boyabat_Region", "Kangri_Region" ] },
    // greece: the Christian holdings of mainland Greece and the Aegean beyond the named windows
    // (Morea, Attica, Epirus, the Archipelago, the Venetian stations, the Hospitallers' islands).
    { id = "greece",         from = 1450, to = 1530, chance = 20, repeat = 16, targets = [
        "Mystras_Region", "Monemvasia_Region", "Corinth_Region", "Patras_Region",
        "Kalamata_Region", "Athens_Region", "Livadeia_Region", "Thiva_Region",
        "Negroponte_Region", "Arta_Region", "Angelokastro_Region", "Lepanto_Region",
        "Cephalonia_Region", "Lefkada_Region", "Zakynthos_Region", "Kythira_Region",
        "Modon_Region", "Napflio_Region", "Corfu_Region", "Durazzo_Region",
        "Nasso_Region", "Andros_Region", "Milos_Region", "Paros_Region", "Santorini_Region",
        "Skyros_Region", "Palaiokastro_Region", "Andreville_Region",
        "Rhodes_Region", "Petronium_Region", "Kos_Region", "Leros_Region" ] },
    // vienna: asleep until the Ottoman frontier touches a Habsburg town; Wien first, as history.
    { id = "vienna",         from = 1450, to = 1530, chance = 20, repeat = 24, borderOnly = true,
        targets = ["Wien_Region", "Wiener_Neustadt_Region", "Sankt_Polten_Region", "Sopron_Region"] },
]

// The two programs. id doubles as the invasion_owner counter value.
local PROGRAMS = {}
PROGRAMS[OTTOMAN] <- { id = 1, armies = LEVY_ARMIES, range = LEVY_MAX_TILES, label = "invasion" }
PROGRAMS[TATARS] <- { id = 2, armies = RAID_ARMIES, range = RAID_MAX_TILES, label = "raid" }

// ---- helpers ------------------------------------------------------------------------------------
local math = require("math")
local S = { cancel = false, regionIds = null, slave = null }

local function say(msg) {
    if (LOG)
        println("invasions: " + msg)
}

local function counter(name, dflt) {
    local v = ::game.eventCounter(name)
    return v == null ? dflt : v
}

local function regionIdByName(name) {
    if (S.regionIds == null) {
        S.regionIds = {}
        local n = ::stratMap.regionCount()
        for (local i = 0; i < n; i++) {
            local r = ::stratMap.region(i)
            if (r != null)
                S.regionIds[r.name] <- i
        }
    }
    return (name in S.regionIds) ? S.regionIds[name] : -1
}

local function isHuman(f) {
    return f.isPlayerControlled || f.id == ::game.localFactionId()
}

local function ours() {
    return counter("ottoman_jihad_active", 0) == 1
}

// Which program owns the running jihad. An old save has no invasion_owner counter set while a
// campaign from ottoman_campaigns.nut is still marching: that is the Ottoman program (id 1).
local function invasionOwner() {
    local o = counter("invasion_owner", 0)
    if (o == 0 && ours())
        return 1
    return o
}

// 2026-12-08: the faction whose program owns the running invasion (old saves: the Ottoman one).
local function ownerName() {
    return invasionOwner() == 2 ? TATARS : OTTOMAN
}

local function factionByName(name) {
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (f != null && f.name == name)
            return f
    }
    return null
}

// 2026-12-08 (c): the join window, re-closed at every faction's PRE-turn while our jihad runs.
// Already-closed means exactly what can_join_crusade tests: no turn from here on can join. When
// the window is actually open again, the closure is logged with the values found - that line is
// the diagnostic for whatever reopened it.
local function closeJoinWindow(c, jh) {
    if (jh.target == null || !ours())
        return
    local owner = factionByName(ownerName())
    if (owner != null && isHuman(owner))
        return
    if (c.turnNumber > jh.startTurn + jh.joinWindow)
        return                                  // nobody can join from this turn on: closed
    local had = jh.joinWindow
    local hadStart = jh.startTurn
    jh.joinWindow = 0
    jh.startTurn = c.turnNumber - 1
    say("join window was open again (window=" + had + ", startTurn=" + hadStart + ") - re-closed")
}

// 2026-12-08: whatever let a wrong faction onto the jihad, take its armies off again. The caller's
// own faction is exempt (its stacks are the levy), and so is any human caller's open window.
local function policeJoins(f, c, jh) {
    if (jh.target == null || !ours())
        return
    if (f.name == ownerName())
        return
    local owner = factionByName(ownerName())
    if (owner != null && isHuman(owner))
        return
    local kicked = 0
    for (local i = 0; i < f.characterCount; i++) {
        local ch = null
        try { ch = f.character(i) } catch (_e) {}
        if (ch == null)
            continue
        local ct = 99
        try { ct = ch.crusadeType } catch (_e) {}
        if (ct != -1)
            continue
        if (ch.leaveJihad(false))
            kicked++
    }
    if (kicked > 0)
        say("police: " + kicked + (kicked > 1 ? " armies" : " army") + " of " + f.name
            + " taken off the invasion of " + jh.target.name)
}

// 2026-12-08: a caller stack that stops making for the target is dismissed, not parked. The
// engine's own no-progress count is read straight off the general; a besieging stack is making
// progress by definition. Dismissed stacks keep their men - the levy replaces them in range.
local function noProgressKick(f, jh) {
    local kicked = 0
    for (local i = 0; i < f.characterCount; i++) {
        local ch = null
        try { ch = f.character(i) } catch (_e) {}
        if (ch == null)
            continue
        local ct = 99
        try { ct = ch.crusadeType } catch (_e) {}
        if (ct != -1)
            continue
        local np = 0
        try { np = ch.crusadeNoProgressTurns } catch (_e) {}
        if (np < NO_PROGRESS_KICK)
            continue
        local a = null
        try { a = ch.army } catch (_e) {}
        if (a != null && a.siege != null)
            continue
        if (ch.leaveJihad(false))
            kicked++
    }
    if (kicked > 0)
        say("invasion of " + jh.target.name + ": " + kicked + (kicked > 1 ? " armies" : " army")
            + " of " + f.name + " dismissed after " + NO_PROGRESS_KICK + " turns without progress")
}

local function listed(list, name) {
    foreach (o in list)
        if (o == "*" || o == name)
            return true
    return false
}

// A settlement the invasion may target: not ours, not Muslim (see header), not our protectorate.
local function eligibleOwner(c, owner, caller) {
    if (owner == null || !owner.valid || owner.id == caller.id)
        return false
    if (owner.name != "slave" && ::game.religionName(owner.religionId) == "islam")
        return false
    if (owner.name != "slave" && c.checkStance(::Enum.DiplomaticRelation.suzerain, owner, caller))
        return false
    return true
}

local function bordersFaction(regionId, f) {
    local r = ::stratMap.region(regionId)
    for (local i = 0; i < r.neighbourCount; i++) {
        local nb = r.neighbour(i)
        if (nb == null)
            continue
        local s = ::stratMap.region(nb.regionId)?.settlement
        if (s != null && s.owner != null && s.owner.id == f.id)
            return true
    }
    return false
}

// ---- war to the death (2026-12-09 f) -------------------------------------------------------------

local function isAliveF(f) {
    return f != null && f.valid && f.status == 0 && f.settlementCount > 0
}

// Does x hold any settlement in a region that borders Ottoman land?
local function bordersOttoman(x, otto) {
    local n = ::stratMap.regionCount()
    for (local rid = 0; rid < n; rid++) {
        local s = ::stratMap.region(rid)?.settlement
        if (s == null || s.owner == null || s.owner.id != x.id)
            continue
        if (bordersFaction(rid, otto))
            return true
    }
    return false
}

// A war the Ottomans may never end: the named exterminations at any size, any other small
// bordering neighbour otherwise. Protectorates, humans and the exempt list stay negotiable.
local function warlockCandidate(c, otto, x) {
    if (!isAliveF(x) || x.name == SLAVE || x.name == OTTOMAN)
        return false
    if (isHuman(x))
        return false
    foreach (n in WARLOCK_EXEMPT)
        if (n == x.name)
            return false
    if (!c.checkStance(::Enum.DiplomaticRelation.war, otto, x))
        return false
    if (c.checkStance(::Enum.DiplomaticRelation.suzerain, x, otto))
        return false                       // our protectorate: the vassalage path stays open
    foreach (n in WAR_TO_DEATH)
        if (n == x.name)
            return true
    return x.settlementCount <= WARLOCK_MAX_SETTLEMENTS && bordersOttoman(x, otto)
}

// Lock every qualifying war, once per Ottoman turn. Idempotent: the mask is the saved state.
local function warlockLatch(c, otto) {
    for (local i = 0; i < ::game.factionCount(); i++) {
        local x = ::game.faction(i)
        if (!warlockCandidate(c, otto, x))
            continue
        try {
            if (c.isForeverWar(otto, x))
                continue
            c.setForeverWar(otto, x, true)
            say("war to the death: " + x.name + " is locked - no peace while it stands")
        }
        catch (_e) {}
    }
}

// Lift the locks whose target has fallen. A faction removed from the world entirely can no longer
// be referenced: its mask is inert while it is gone and only a re-emergence would wake it.
local function warlockSweep(c, otto) {
    for (local i = 0; i < ::game.factionCount(); i++) {
        local x = ::game.faction(i)
        if (x == null || !x.valid)
            continue
        try {
            if (!c.isForeverWar(otto, x))
                continue
        }
        catch (_e) { continue }
        if (isAliveF(x) && x.settlementCount > 0)
            continue
        try {
            c.setForeverWar(otto, x, false)
            say("war to the death over: " + x.name + " has fallen, the mask is lifted")
        }
        catch (_e) {}
    }
}

// Field stacks eligible for a levy: led by a general, on land, not in a settlement or fort, big
// enough, not already marching. Each entry carries its tile for distance tests.
local function fieldStacks(f) {
    local out = []
    for (local i = 0; i < f.armyCount; i++) {
        local a = f.army(i)
        if (a == null || a.isNavy || a.unitCount < LEVY_MIN_UNITS || a.tileX == null)
            continue
        local g = a.leader
        if (g == null || g.isCrusading() || g.settlement != null || g.fort != null)
            continue
        out.append({ g = g, x = a.tileX, y = a.tileY })
    }
    return out
}

local function dist2(ax, ay, bx, by) {
    return (ax - bx) * (ax - bx) + (ay - by) * (ay - by)
}

// Squared distance from a settlement to the nearest stack, or -1 when none is within reach.
local function nearestStack(stacks, s, range) {
    local best = -1
    foreach (st in stacks) {
        local d = dist2(st.x, st.y, s.tileX, s.tileY)
        if (d <= range * range && (best < 0 || d < best))
            best = d
    }
    return best
}

// Reach test for a target. AI: a levy stack must be in range. Human: always reachable.
local function reachable(stacks, human, s, range) {
    return human || nearestStack(stacks, s, range) >= 0
}

// The target one campaign would use now, or null.
local function targetFor(c, ev, otto, stacks, human) {
    if ("targets" in ev) {
        local gate = ("borderOnly" in ev)
        foreach (rname in ev.targets) {
            local rid = regionIdByName(rname)
            if (rid < 0) {
                say("campaign '" + ev.id + "': unknown region " + rname)
                continue
            }
            if (gate && !bordersFaction(rid, otto))
                continue                   // borderOnly: asleep until the frontier touches it
            local s = ::stratMap.region(rid).settlement
            if (s != null && eligibleOwner(c, s.owner, otto) && reachable(stacks, human, s, LEVY_MAX_TILES))
                return { s = s, rid = rid }
        }
        return null
    }
    // owners mode: bordering settlements of the listed owners, closest to a stack (or the capital)
    local best = null
    local bestD = -1
    local cap = otto.capital
    local n = ::stratMap.regionCount()
    for (local rid = 0; rid < n; rid++) {
        local s = ::stratMap.region(rid)?.settlement
        if (s == null || s.owner == null || !listed(ev.owners, s.owner.name))
            continue
        if (!eligibleOwner(c, s.owner, otto) || !bordersFaction(rid, otto))
            continue
        local d = human ? (cap != null ? dist2(cap.tileX, cap.tileY, s.tileX, s.tileY) : 0)
                        : nearestStack(stacks, s, LEVY_MAX_TILES)
        if (d < 0)
            continue
        if (bestD < 0 || d < bestD) {
            best = { s = s, rid = rid }
            bestD = d
        }
    }
    return best
}

local function due(c, ev) {
    local last = counter("ottoman_evt_" + ev.id, 0)
    if (last == 0)
        return true
    return ("repeat" in ev) && c.turnNumber - last >= ev.repeat
}

local function marchingCount(f) {
    local n = 0
    for (local i = 0; i < f.armyCount; i++) {
        local a = f.army(i)
        if (a != null && !a.isNavy && a.leader != null && a.leader.isCrusading())
            n++
    }
    return n
}

// Join the nearest eligible stacks until maxArmies are marching.
local function levy(f, target, maxArmies, range) {
    local need = maxArmies - marchingCount(f)
    if (need <= 0)
        return 0
    local cands = []
    foreach (st in fieldStacks(f)) {
        local d = dist2(st.x, st.y, target.tileX, target.tileY)
        if (d <= range * range)
            cands.append({ g = st.g, d = d })
    }
    cands.sort(@(a, b) a.d <=> b.d)
    local joined = 0
    foreach (cd in cands) {
        if (joined >= need)
            break
        if (cd.g.joinJihad())
            joined++
    }
    return joined
}

local function considerCampaigns(c, otto, jh) {
    if (c.turnNumber < 1)
        return                                   // the window trick needs startTurn - 1
    if (c.turnNumber < INVASIONS_FROM_TURN)      // 2026-12-08: tranquility first
        return
    if (c.turnNumber - counter("ottoman_jihad_last_end", -1000) < MIN_GAP_TURNS)
        return
    local human = isHuman(otto)
    local stacks = human ? [] : fieldStacks(otto)
    if (!human && stacks.len() == 0)
        return                                   // nothing to send: the jihad would fail at once
    local year = c.year

    // collect, then neighbours first
    local near = []
    local far = []
    foreach (ev in CAMPAIGNS) {
        if (year < ev.from || year > ev.to || !due(c, ev))
            continue
        local t = targetFor(c, ev, otto, stacks, human)
        if (t == null)
            continue
        if (bordersFaction(t.rid, otto))
            near.append({ ev = ev, t = t })
        else
            far.append({ ev = ev, t = t })
    }
    // 2026-12-08 (d): random draw within the tier, not the list's first entry
    local pool = near.len() > 0 ? near : far
    local pick = pool.len() > 0 ? pool[math.rand() % pool.len()] : null
    if (pick == null)
        return
    local ev = pick.ev
    local target = pick.t.s
    if (math.rand() % 100 >= ev.chance)
        return                                   // the picked campaign failed its roll this round

    ::game.setEventCounter("ottoman_jihad_active", 1)   // before start: CrusadeCalled fires inside it
    ::game.setEventCounter("invasion_owner", 1)
    if (!jh.start(target, human ? JOIN_WINDOW_HUMAN : 1, null)) {
        ::game.setEventCounter("ottoman_jihad_active", 0)
        ::game.setEventCounter("invasion_owner", 0)
        say("campaign '" + ev.id + "': engine refused start against " + target.name)
        return
    }
    ::game.setEventCounter("ottoman_evt_" + ev.id, c.turnNumber)
    // 2026-12-09 (f): the campaign target's owner locks at once if it qualifies as a small
    // neighbour (or is on the WAR_TO_DEATH list); a big target (venice over Smyrna) stays
    // negotiable - wars with peers must be able to end.
    if (target.owner != null && warlockCandidate(c, otto, target.owner)) {
        try {
            if (!c.isForeverWar(otto, target.owner))
                c.setForeverWar(otto, target.owner, true)
            say("war to the death: campaign target owner " + target.owner.name + " is locked")
        }
        catch (err) {
            say("setForeverWar FAILED - " + err)
        }
    }
    local tier = near.len() > 0 ? "bordering" : "distant"
    if (!human) {
        local n = levy(otto, target, LEVY_ARMIES, LEVY_MAX_TILES)
        jh.joinWindow = 0                        // close it: no one else can join from here on
        jh.startTurn = c.turnNumber - 1
        say("invasion '" + ev.id + "' against " + target.name + " (" + target.owner.name + ", "
            + tier + "), year " + year + ", " + n + " armies sent")
    }
    else
        say("invasion '" + ev.id + "' against " + target.name + " (" + target.owner.name + ", "
            + tier + "), year " + year + ", player joins by hand")
}

// ---- tatar raids --------------------------------------------------------------------------------

// A raid is a jihad against one random settlement of the raid factions. Nothing is scripted about
// which town or when: every eligible, reachable candidate goes in, and the draw mirrors the
// campaign draw - bordering candidates first, then the distant tier, a random pick inside either.
// The whole thing only happens if the chance roll passes. The host is levied like a campaign host.
local function considerRaid(c, tat, jh) {
    if (c.turnNumber < 1)
        return                                   // the window trick needs startTurn - 1
    if (c.turnNumber < INVASIONS_FROM_TURN)      // 2026-12-08: the opening quiet applies to raids too
        return
    if (c.turnNumber - counter("ottoman_jihad_last_end", -1000) < MIN_GAP_TURNS)
        return                                   // the slot rests after any invasion
    if (c.turnNumber - counter("tatar_raid_last", -1000) < RAID_GAP)
        return                                   // and raids are not back-to-back either
    local year = c.year
    if (year < RAID_FROM || year > RAID_TO)
        return
    local human = isHuman(tat)
    local stacks = human ? [] : fieldStacks(tat)
    if (!human && stacks.len() == 0)
        return                                   // nothing to send: the jihad would fail at once

    // collect, bordering-first like the campaign draw
    local near = []
    local far = []
    local n = ::stratMap.regionCount()
    for (local rid = 0; rid < n; rid++) {
        local s = ::stratMap.region(rid)?.settlement
        if (s == null)
            continue
        local own = s.owner
        if (own == null || !listed(RAID_FACTIONS, own.name))
            continue
        if (!eligibleOwner(c, own, tat) || !reachable(stacks, human, s, RAID_MAX_TILES))
            continue
        if (bordersFaction(rid, tat))
            near.append({ s = s, rid = rid })
        else
            far.append({ s = s, rid = rid })
    }
    local cands = near.len() > 0 ? near : far
    if (cands.len() == 0)
        return
    if (math.rand() % 100 >= RAID_CHANCE)
        return                                   // no raid this round

    local pick = cands[math.rand() % cands.len()]
    local target = pick.s
    local tier = near.len() > 0 ? "bordering" : "distant"
    ::game.setEventCounter("ottoman_jihad_active", 1)   // before start: CrusadeCalled fires inside it
    ::game.setEventCounter("invasion_owner", 2)
    if (!jh.start(target, human ? JOIN_WINDOW_HUMAN : 1, null)) {
        ::game.setEventCounter("ottoman_jihad_active", 0)
        ::game.setEventCounter("invasion_owner", 0)
        say("raid: engine refused start against " + target.name)
        return
    }
    ::game.setEventCounter("tatar_raid_last", c.turnNumber)
    if (!human) {
        local n2 = levy(tat, target, RAID_ARMIES, RAID_MAX_TILES)
        jh.joinWindow = 0                        // close it: no one else can join from here on
        jh.startTurn = c.turnNumber - 1
        say("raid against " + target.name + " (" + target.owner.name + ", " + tier + "), year " + year
            + ", " + n2 + " armies sent")
    }
    else
        say("raid against " + target.name + " (" + target.owner.name + ", " + tier + "), year " + year
            + ", player joins by hand")
}

// The raid aftermath: the taken town goes to the slave faction, garrisoned, one turn after the
// capture. Capture happens on the Tatar turn; the handover runs at the start of the next one, so
// the sack resolves and the loot is banked first. Counters are consumed in one attempt: if the
// town changed hands again in between, the handover is skipped.
local function slaveFaction() {
    if (S.slave != null && S.slave.valid)
        return S.slave
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (f != null && f.name == SLAVE) {
            S.slave = f
            return f
        }
    }
    return null
}

local function tryHandover(c) {
    local rid = counter("raid_handover_region", -1)
    if (rid < 0)
        return
    if (c.turnNumber < counter("raid_handover_due", 999999))
        return
    ::game.setEventCounter("raid_handover_region", -1)
    ::game.setEventCounter("raid_handover_due", 0)
    local s = ::stratMap.region(rid)?.settlement
    if (s == null || !s.valid)
        return
    if (s.owner == null || s.owner.name != TATARS) {
        say("raid aftermath skipped: " + s.name + " is no longer tatar")
        return
    }
    local slave = slaveFaction()
    if (slave == null) {
        say("raid aftermath skipped: no slave faction found")
        return
    }

    // the sack pays: a taken town's captives and herds are worth the mod's per-head
    // captive price, floored and ceilinged so a village is worth the ride and a great
    // city cannot break the treasury. Historically the drives fed the slave markets
    // of the coast (Kaffa above all), which is why the horde leaves with money, not land.
    local pop = 0
    try { pop = s.population } catch (_e) {}
    local take = pop * RAID_SACK_PER_HEAD
    if (take < RAID_SACK_MIN) take = RAID_SACK_MIN
    if (take > RAID_SACK_MAX) take = RAID_SACK_MAX
    local tat = factionByName(TATARS)
    if (tat != null) {
        try {
            tat.money = tat.money + take
            say("raid aftermath: the sack of " + s.name + " pays the horde " + take + " florins")
        }
        catch (err) {
            println("invasions: FAILED (sack pay " + s.name + ") - " + err)
        }
    }

    s.owner = slave                              // real capture path: garrison evacuated, triggers fire
    try {
        s.createGarrisonArmy()
    }
    catch (err) {
        println("invasions: FAILED (createGarrisonArmy on " + s.name + ") - " + err)
    }
    say("raid aftermath: " + s.name + " sacked and left to the rebels")
}

// ---- triggers -----------------------------------------------------------------------------------

// 2026-12-08 (c): enforcement before each faction's turn. The AI join test runs inside the
// faction's own turn processing, so this is the last word before it reads the window; a wrong
// joiner is also stripped here, before its AI moves at all.
::events.on("PreFactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null)
            return
        local c = ::game.campaign()
        local jh = c.jihad
        if (jh == null)
            return
        closeJoinWindow(c, jh)
        policeJoins(f, c, jh)
    }
    catch (err) {
        println("invasions: FAILED (PreFactionTurnStart) - " + err)
    }
})

// Once per round, on each program's own faction turn: hand over a sacked raid target, top up the
// running invasion if it is this program's, or call the next one. Enforcement lives at
// PreFactionTurnStart (above); this handler is program logic only.
::events.on("FactionTurnStart", function(e) {
    try {
        local f = e.faction
        if (f == null)
            return
        local c = ::game.campaign()
        // 2026-12-09 (f): war to the death - lift the fallen, then lock the new wars. Runs before
        // the jihad guards: a war that starts between two invasions must be locked the same turn,
        // not at the next campaign. Only needs the Ottoman turn, not an active jihad.
        if (f.name == OTTOMAN && f.settlementCount > 0) {
            warlockSweep(c, f)
            warlockLatch(c, f)
        }
        local jh = c.jihad
        if (jh == null)
            return
        if (f.settlementCount <= 0)
            return
        if (!(f.name in PROGRAMS))
            return
        local prog = PROGRAMS[f.name]
        if (f.name == TATARS)
            tryHandover(c)
        if (jh.target != null) {
            if (ours() && invasionOwner() == prog.id && !isHuman(f)) {
                noProgressKick(f, jh)            // 2026-12-08: stalled stacks are dismissed first
                local n = levy(f, jh.target, prog.armies, prog.range)
                if (n > 0)
                    say("reinforced the " + prog.label + " of " + jh.target.name + " with " + n + " armies")
            }
            return
        }
        //2026-12-07 slot-clear end detection: CrusadeEnds only fires on success (outcome 1); failed
        // or cancelled invasions clear the slot silently, so the end is recorded here whenever the
        // active counter still claims ours but no jihad is running.
        if (ours()) {
            ::game.setEventCounter("ottoman_jihad_active", 0)
            ::game.setEventCounter("invasion_owner", 0)
            ::game.setEventCounter("ottoman_jihad_last_end", c.turnNumber)
            say("invasion ended (slot clear), turn " + c.turnNumber)
        }
        if (f.name == OTTOMAN)
            considerCampaigns(c, f, jh)
        else
            considerRaid(c, f, jh)
    }
    catch (err) {
        println("invasions: FAILED (FactionTurnStart) - " + err)
    }
})

// Fires for crusades AND jihads, from inside start(). For our own calls this is the instant the
// jihad opens: the window closes HERE (2026-12-08), before the levy runs and before any other
// faction's turn can consider joining. Foreign jihads are marked for cancelling as before.
::events.on("CrusadeCalled", function(e) {
    try {
        local c = ::game.campaign()
        local jh = c.jihad
        if (jh == null || jh.target == null)
            return
        if (ours()) {
            if (jh.startTurn == c.turnNumber) {          // our jihad, called this very turn
                local owner = factionByName(ownerName())
                if (owner == null || !isHuman(owner)) {
                    jh.joinWindow = 0                   // closed at open: nobody else can join
                    jh.startTurn = c.turnNumber - 1
                    say("join window closed at open (" + jh.target.name + ")")
                }
            }
            return
        }
        if (jh.startTurn != c.turnNumber)
            return                               // a crusade was called; the running jihad is older
        S.cancel = true
        say("native jihad against " + jh.target.name + " will be cancelled")
    }
    catch (err) {
        println("invasions: FAILED (CrusadeCalled) - " + err)
    }
})

// Fires for crusades AND jihads. Only act when the jihad slot is actually empty now.
::events.on("CrusadeEnds", function(e) {
    try {
        local c = ::game.campaign()
        local jh = c.jihad
        if (jh == null || jh.target != null || !ours())
            return
        ::game.setEventCounter("ottoman_jihad_active", 0)
        ::game.setEventCounter("invasion_owner", 0)
        ::game.setEventCounter("ottoman_jihad_last_end", c.turnNumber)
        say("invasion ended, outcome " + jh.outcome + " (1 success, 2 failure, 3 cancelled)")
    }
    catch (err) {
        println("invasions: FAILED (CrusadeEnds) - " + err)
    }
})

// 2026-12-08: a raid host took its target. Schedule the handover: on the next Tatar turn the town
// goes to the slave faction. Campaign captures (owner 1) keep the town, as before.
::events.on("ArmyTakesCrusadeTarget", function(e) {
    try {
        if (!ours() || invasionOwner() != 2)
            return
        local s = null
        if ("settlement" in e)
            s = e.settlement
        else if ("targetSettlement" in e)
            s = e.targetSettlement
        if (s == null || !s.valid)
            return
        local c = ::game.campaign()
        ::game.setEventCounter("raid_handover_region", s.regionId)
        ::game.setEventCounter("raid_handover_due", c.turnNumber + 1)
        say("raid took " + s.name + ": it will be left to the rebels")
    }
    catch (err) {
        println("invasions: FAILED (ArmyTakesCrusadeTarget) - " + err)
    }
})

// The cancel runs one frame later, so the engine finishes start() (and its message) first.
::events.on("campaignTick", function(...) {
    if (!S.cancel)
        return
    S.cancel = false
    try {
        local jh = ::game.campaign().jihad
        if (jh != null && jh.target != null && !ours()) {
            local name = jh.target.name
            jh.stop(3)
            say("cancelled native jihad against " + name)
        }
    }
    catch (err) {
        println("invasions: FAILED (cancel) - " + err)
    }
})

println("invasions: ready (" + CAMPAIGNS.len() + " ottoman campaigns, tatar raids "
    + RAID_FROM + "-" + RAID_TO + ", war to the death)")
