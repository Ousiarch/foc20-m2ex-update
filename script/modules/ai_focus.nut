// Directed expansion: point chosen AI factions at chosen enemies, in stages.
//
// When it runs - the calculateLtgd hook (ai_long_term_goal_director.cpp, update()):
//   pr_clear_attitudes -> defend + invasion decisions (descr_campaign_ai_db) -> calculateLtgd HOOK
//   -> naval invasion target choice -> pr_assess_policy (standing modifier, clamp, pick ONE new war)
//   -> the strategy director turns invade priorities into region desire for the army auction.
// So a write here sees the XML's verdict and is what everything downstream reads. The hook fires on
// every AI turn start AND on every diplomacy change (update_for_diplomacy_change re-runs update()),
// so the override is never stale. Do not use aiTurn: it fires before pr_clear_attitudes wipes it.
//
// What a write does:
//   - Target NOT yet at war: invadePriority competes for the single new-war slot. pr_assess_policy
//     adds standing * invade_priority_fs_modifier (-400) and clamps to [50, 1500] (Tsardoms'
//     descr_campaign_ai_db), then only the highest survives. Equal priorities are settled by
//     invasionPoints (the easier target), and a tied rebel target still wins.
//   - Target already at war: the priority is added straight onto the desire of every land-border
//     region that faction holds (CAI_REWORK injection in pr_update_region_neighbour_list), which
//     pulls armies to that front.
//   - Overseas targets (Trinacria -> Hafsids, Genoa, Milan are all non-adjacent): the naval planner
//     does NOT read priority. It only accepts factions we are at war with or whose invasionType is
//     not 0-none/4-plan. Suppressing every other faction is what steers the fleet.
//
// invasionType: 0 build up, 1 immediate, 2 raids, 3 opportunistic, 4 start planning, 5 do not invade.

// ---- tuning -------------------------------------------------------------------------------------
const PRIORITY_MIN = 50          // descr_campaign_ai_db <invade_priority_min>
const LOG = true

// Per faction: ordered stages. The ACTIVE stage is the first one whose year window holds and that
// still has a living target. A later stage takes over when every target of the earlier ones is gone,
// or when an earlier stage's `until` year passes.
//   targets         faction names
//   priority        invade priority for every target (1500 = the clamp ceiling)
//   from / until    optional campaign years
//   insist          true: if the XML said "do not invade" a target, switch it to build-up anyway
//                   (never against a trusted ally). false: only raise the priority of a target the
//                   XML already allows - the faction waits until it judges itself strong enough.
//   suppressOthers  per plan: every other faction we are NOT at war with gets "do not invade" and
//                   the minimum priority, so no new war (land or naval) opens elsewhere. Rebels and
//                   existing wars are never touched.
local PLANS = {
    trinacria = {
        suppressOthers = true,
        stages = [
            { targets = ["hafsids", "genoa"], priority = 1500, insist = false },
            { targets = ["milan"], priority = 1500, insist = false },
        ]
    },
    // Karaman first, before it can strike the Ottomans in the back - and it stays first until it is
    // dead: the stage carries no `until`, so it dies only with the beylik, and the goal director
    // keeps the 1500 priority and the insist on Karaman every pass until not one settlement holds.
    // Then the Anatolian line walks the historical order: Candar (the "aydin" slot, Kastamonu and
    // Sinop, 1461), then the Aq Qoyunlu (Otlukbeli, 1473) - each stage waits its turn, so the
    // Ottomans never open the next Anatolian war before the last one is finished. The Christian
    // fronts run through ottoman_campaigns.nut (the jihad engine cannot fight Muslim factions),
    // so nothing is suppressed here: those invasions declare their wars themselves, outside the
    // goal director.
    ottoman = {
        suppressOthers = false,
        stages = [
            { targets = ["karaman"], priority = 1500, insist = true },
            { targets = ["aydin"], priority = 1500, insist = true },
            { targets = ["aq_qoyunlu"], priority = 1500, insist = true },
        ]
    },
    // The League of Lezhe (2026-12-06): Skanderbeg does not sit in Kruje. At war from turn 0, the
    // XML alone reads the frontline balance (2 castle-towns against the Sultan) and says build up or
    // do not invade; insist flips that to build-up anyway and the 1500 priority (the clamp ceiling)
    // puts every Ottoman border region at the top of the army auction, so the league camps on the
    // frontier, devastates the march and presses sieges when the balance allows. Nothing is
    // suppressed: the XML opportunism toward Epirus and the rest stays, which is where a raider
    // actually earns plunder (the Ottoman is a raider himself and raids him back for nothing but
    // devastation). If the Sultan is ever finished, the stage dies with him and the XML rules again.
    albania = {
        suppressOthers = false,
        stages = [
            { targets = ["ottoman"], priority = 1500, insist = true },
        ]
    },
    // Rene of Anjou (2026-12-07): the Angevin claim on Naples is not a strength judgement - nine
    // regions against Trinacria twenty-six will never pass an XML gate - so insist forces the
    // build-up and the 1500 priority wins the single new-war slot. The anjou label keeps the war
    // alive once declared (no separate peace while the claim stands, distant wars fall through to
    // the at-war rows) and the naval planner accepts at-war targets, so the fleet musters at
    // Marseille and sails for Naples. The claim dies with Rene in 1480 (until = 1480): after that
    // the label turn-128 gate lets any war still running wind down, and no new one is declared.
    anjou = {
        suppressOthers = false,
        stages = [
            { targets = ["trinacria"], priority = 1500, insist = true, until = 1480 },
        ]
    },
    // The steppe front (2026-12-07): Moldova's wars are the Tatars and the rebels - the XML eyes
    // Poland and Wallachia instead. Both targets are at war from turn 0, so the 1500 priority
    // lands straight on the desire of every Tatar and rebel border region (the army auction),
    // insist keeps the build-up verdict when the XML flinches, and suppressOthers parks Poland,
    // Wallachia and everyone else we are not at war with at "do not invade", so no new war opens
    // there while the plan stands. The slave target never dies while any rebel region holds, so
    // the plan holds for the campaign; give the stage an `until` year to free Moldova later.
    moldova = {
        suppressOthers = true,
        stages = [
            { targets = ["slave", "tatars"], priority = 1500, insist = true },
        ]
    },
    // The horde's own soil first: the rebels between the pastures and Moldova, not the Genoese
    // coast. Same shape - the rebels never run out, so the Tatars stay on them and Genoa keeps its
    // Crimean colonies in peace. To hand the coast over later, give this stage an `until` year and
    // add a genoa stage behind it; the stage list is walked in order, so the second only wakes then.
    tatars = {
        suppressOthers = true,
        stages = [
            { targets = ["slave", "moldova"], priority = 1500, insist = true },
        ]
    },
    // The Cilician feud (2026-12-08): the Dulkadirs sat passive for a reason no budget could fix -
    // pr_set_invasion_targets returns before the XML ladder is ever read for a protectorate
    // (ai_long_term_goal_director.cpp: a vassal "sits on ALI_NONE", defend decisions only, unless
    // descr_ex protectorate_invasions_enable hands every vassal on the map its ladder at once).
    // This hook fires AFTER that early return, so the plan arms exactly one vassal and no one
    // else: Mehmed Bey bullied the Ramadanids over Tarsus and Adana for decades, both Mamluk
    // clients. 2026-12-08 (b): the Dulkadirs are no longer a Mamluk protectorate (allied_to with
    // standing -0.4 both ways in descr_strat), so the ladder runs for them again - suppressed
    // here to keep the feud their only war. With Elbistan out of Cairo's orbit, vassal_wars no
    // longer keeps the Sultan out: if the Dulkadirs attack the Ramadanids, Cairo (regard 0.6 for
    // its vassal, well over SUZERAIN_MIN) declares on the attacker, so the feud can now pull
    // the Mamluks in against Elbistan. insist on: 19 units against 12 never clears the
    // default ladder's 1.5-3x frontline gates from bad standing, but the 1500 priority wins
    // the single new-war slot once the build-up has the strength. Karaman stays Ottoman prey.
    dulkadirs = {
        suppressOthers = true,
        stages = [
            { targets = ["ramadanids"], priority = 1500, insist = true },
        ]
    },
    // The steppe war (2026-12-08): Circassia starts behind a belt of rebel ground - Kopa, Kizlyar
    // and Manych toward the Volga, Sokhumi and Poti down the coast - so nobody the chronicles have
    // them fighting is on their border at turn 0: the Horde holds the Volga mouth seventy tiles
    // east, the Georgian kingdoms and Trebizond sit beyond the coastal rebels, and from neutral
    // standing the default ladder's gates never open. The plan walks the arc in order. First the
    // belt and the Horde: the slave target never dies, so the rebel regions fall to the 1500
    // at-war desire until Circassian armies stand on the Manych, and the Horde war is insisted on
    // from turn 0 even while it is still cold - it goes hot the day the border reaches Astrakhan,
    // and the raid country starts paying (border_raids.nut: Circassia rides as a slaver). From
    // 1453 the south joins: Georgia over the Darial pass, Samtskhe with it (a vassal joins its
    // lord's war and the lord defends the vassal, so the Georgian kingdoms come as one war either
    // way), Trebizond at the end of the coast road. If the 1460 Ottoman campaign takes Trebizond
    // first, Circassia keeps fighting the empire's remaining coastal holds and never turns on the
    // new owner: Ottoman-held ground is not this faction's target and the Ottomans stay parked.
    // The Genoese colonies stay parked too - Anapa is a border region, but Kaffa buys Circassian
    // captives, it is not to be sacked - and everything else holds at do-not-invade.
    circassia = {
        suppressOthers = true,
        stages = [
            { targets = ["slave", "horde"], priority = 1500, insist = true, until = 1452 },
            { targets = ["slave", "horde", "georgia", "samtskhe", "trebizond"], priority = 1500, insist = true },
        ]
    },
    // Poland (2026-12-08): the crown's wars are the rebel duchies and the Black Sea march, not
    // Bohemia or Hungary. Stage 1, until 1460: the slave target is at war from turn 0, so the 1500
    // priority lands straight on the desire of every rebel border region (the army auction), and
    // the nearest rebel ground is Silesia - Oswiecim, Cieszyn, Ratibor and Nysa all sit on the
    // frontier (Oswiecim was bought from its Piast duke in 1457). Stage 2: the Black Sea drive.
    // The slave target never dies, so the same at-war desire walks the Wild Fields - Bratzlav,
    // Krzemieniec, Chortyca, Odesa, Ozu-Cale - to the coast, while Moldova (the 1455 homage paid
    // to Casimir) and the Crimean Tatars are insisted on from the day the stage wakes: those wars
    // go hot when Polish borders reach them. suppressOthers parks Hungary, Bohemia and everyone
    // else we are not at war with at "do not invade", so no new war opens west or south while
    // the crown looks east.
    poland = {
        suppressOthers = true,
        stages = [
            { targets = ["slave"], priority = 1500, insist = true, until = 1460 },
            { targets = ["slave", "moldova", "tatars"], priority = 1500, insist = true },
        ]
    },
    // The Tyrolean patrimony (2026-12-09): Sigismund the Rich's wars are the Habsburg and the
    // Swiss, not the Terraferma - but the XML opportunist reads rich Venice across the pass every
    // pass, and the armies ride south instead. The plan pins the goal director to the German
    // sphere: Austria (at war from turn 0, the inheritance feud over the Further Austrian lands),
    // the Swiss (the win condition to outlive them) and the rebels (Salzburg and Chur both sit
    // rebel-held on Tyrol's borders and feed the same drive). suppressOthers parks Venice, Milan
    // and everyone else at do-not-invade, so no new war opens over the Brenner while Sigismund
    // settles his own house.
    tyrol = {
        suppressOthers = true,
        stages = [
            { targets = ["slave", "austria", "switzerland"], priority = 1500, insist = true },
        ]
    },
    // The Habsburg regency (2026-12-09): Frederick V rules for Ladislaus Postumus, whose crowns
    // are Bohemia and Hungary - but his own house comes first. Stage 1 to 1452: the splinter war,
    // Tyrol and Freiburg (both at war from turn 0, the Further Austria inheritance feud) plus the
    // rebel prince-bishoprics (Salzburg). From 1452 the dynastic claims wake - Bohemia (Ladislaus
    // was crowned there in 1453) and Hungary (Frederick's 1452 campaign for the regency), with the
    // splinter targets kept in the list so any front still running stays hot. Bavaria, the Swiss,
    // Venice and the rest stay parked at do-not-invade, which is what keeps the armies off the
    // Terraferma and leaves Hungary free for the Ottoman front until the claim comes due.
    austria = {
        suppressOthers = true,
        stages = [
            { targets = ["slave", "tyrol", "freiburg"], priority = 1500, insist = true, until = 1452 },
            { targets = ["slave", "tyrol", "freiburg", "bohemia", "hungary"], priority = 1500, insist = true },
        ]
    },
    // The steppe war (2026-12-09): the Great Horde's real enemy is the breakaway Crimea
    // (-1.0 both ways, the khanate the Horde never stopped claiming), and the rebel belt
    // between the Volga and the Dnieper feeds the same drive. Left to the XML opportunist,
    // Kuchuk Muhammad rides west instead and eats Kiev off the map before 1452 - which
    // cancels the Polish-Lithuanian union (poland_lithuania.nut waits for a living kiev at
    // turn 16). The plan pins the Horde to its own civil war: the tatars are insisted on
    // from turn 0, the slave target never dies, and everyone else - Kiev's Ruthenian lands
    // included - stays parked at do-not-invade, so the principality stands to hand its
    // towns to the crown at the union.
    horde = {
        suppressOthers = true,
        stages = [
            { targets = ["slave", "tatars"], priority = 1500, insist = true },
        ]
    },
    // The Ruthenian patrimony (2026-12-09): Kiev's war is the rebel Grand Duchy belt
    // (Cherkasy sits on its own border), not a Jagiellon feud or a Hungarian adventure.
    // The plan keeps the principality quiet until the union: everything it holds at turn
    // 16 passes to the crown of Poland (poland_lithuania.nut), so a Kiev that spends the
    // 1440s taking its own rebel towns strengthens the union instead of dying first.
    kiev = {
        suppressOthers = true,
        stages = [
            { targets = ["slave"], priority = 1500, insist = true },
        ]
    },
    // The merchant republic's ledger (2026-12-09): Ragusa's business is the salt trade
    // and the Balkan caravan tolls, not the Dalmatian hills. Left to the XML ladder, the
    // -1.0 Venetian grudge reads as an expansion licence and the republic rides out of its
    // walls. The plan parks everyone - Venice included - at do-not-invade: the republic
    // clears the rebel camps on its own marches, keeps the trade fleets sailing, and lets
    // the Hungarian guarantee carry the walls. A turtle with a ledger.
    ragusa = {
        suppressOthers = true,
        stages = [
            { targets = ["slave"], priority = 1500, insist = true },
        ]
    },
    // The other empire of Trebizond (2026-12-09): Trebizond's war is Aydin, the Jandarid
    // corsair coast across the water (at_war_with both ways at turn 0, -0.6 standing,
    // Black Sea piracy vs Pontic commerce). Left alone the AI ignores it and wanders into
    // the Crimea instead, where the Perateia marches (Theodoro) touch the Tatar khanate
    // and the Genoese concessions: it breaks its own Genoese alliance (genoa allied_to
    // trebizond at turn 0) and dies sieging Qirim or Caffa. The plan parks the tatars,
    // Genoa and everyone else at do-not-invade and points the naval planner at the rebel
    // camps and at Aydin. The Black Sheep clientage (client_of qara_qoyunlu) is untouched:
    // vassal_wars.nut carries the lord's wars.
    trebizond = {
        suppressOthers = true,
        stages = [
            { targets = ["slave", "aydin"], priority = 1500, insist = true },
        ]
    },
}

// ---- helpers ------------------------------------------------------------------------------------
local S = { lastStage = {} }     // faction name -> active stage index, only to log changes

local function say(msg) {
    if (LOG)
        println("ai_focus: " + msg)
}

local function isAlive(f) {
    return f != null && f.valid && f.settlementCount > 0
}

local function activeStage(plan, year) {
    foreach (i, st in plan.stages) {
        if ("from" in st && year < st.from)
            continue
        if ("until" in st && year > st.until)
            continue
        local live = []
        foreach (name in st.targets) {
            local t = ::game.campaign().factionByName(name)
            if (isAlive(t))
                live.append(t)
        }
        if (live.len() > 0)
            return { index = i, stage = st, live = live }
    }
    return null
}

local function apply(ltgd, me, plan) {
    local act = activeStage(plan, ::game.campaign().year)
    local prev = (me.name in S.lastStage) ? S.lastStage[me.name] : -2
    local cur = act == null ? -1 : act.index
    if (cur != prev) {
        S.lastStage[me.name] <- cur
        local names = ""
        if (act != null)
            foreach (t in act.live)
                names += (names == "" ? "" : ", ") + t.name
        say(me.name + ": " + (act == null ? "no active stage" : "stage " + cur + " -> " + names))
    }
    if (act == null)
        return

    local targetIds = {}
    foreach (t in act.live) {
        targetIds[t.id] <- true
        local att = ltgd.attitudeTowards(t.id)
        if (att == null)
            continue
        if (att.invasionType == 5) {
            if (!act.stage.insist || ltgd.isTrustedAlly(t.id))
                continue                         // the XML said no and we respect it
            att.invasionType = 0                 // build up, then strike
        }
        if (att.invadePriority < act.stage.priority)
            att.invadePriority = act.stage.priority
    }

    if (!("suppressOthers" in plan) || !plan.suppressOthers)
        return
    for (local i = 0; i < ::game.factionCount(); i++) {
        local f = ::game.faction(i)
        if (!isAlive(f) || f.id == me.id || f.name == "slave" || (f.id in targetIds))
            continue
        local att = ltgd.attitudeTowards(f.id)
        if (att == null || att.atWar)
            continue                             // never weaken a war already being fought
        att.invasionType = 5
        att.invadePriority = PRIORITY_MIN
    }
}

// ---- trigger ------------------------------------------------------------------------------------
::events.on("calculateLtgd", function(ltgd) {
    try {
        if (ltgd == null || !ltgd.valid)
            return
        local me = ltgd.faction
        if (me == null || !(me.name in PLANS) || me.isPlayerControlled)
            return
        apply(ltgd, me, PLANS[me.name])
    }
    catch (err) {
        println("ai_focus: FAILED (calculateLtgd) - " + err)
    }
})

println("ai_focus: ready (" + PLANS.len() + " plans)")
