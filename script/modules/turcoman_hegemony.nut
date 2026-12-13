// The Turcoman hegemony ledger (9 Dec 2026).
//
// The two Sheep are not scripted through their history; they are weighed against each other
// every season, and the consequences follow the weighing. What happened between 1448 and the
// 1470s - the White Sheep's rise under Uzun Hasan, the Black Sheep's collapse after Chapakchur,
// the folding of the small Turcoman clans into one confederation, Trebizond's marriage-pact
// protection, Venice buying an eastern front, Cairo bankrolling the loser - is the natural
// run of this system when the map cooperates, not a sequence of dated beats. A campaign where
// Jahan Shah wins his wars instead simply produces a Black Sheep hegemony, and the same
// machinery crowns it instead.
//
// THE LEDGER. Every spring (turn % 4 == 3; turn 0 = summer 1448) each confederation is scored
// from live state, nothing dated:
//   territory  weighted settlements (the weights below are the 1448 map's worth: Tabriz and
//              Amida outweigh steppe forts; unknown names weigh 1)
//   force      armies fielded + a capped treasury band
//   blood      named stars alive (the descr_strat cast), the star king himself, minus the
//              idle-court rot (see below)
//   clients    the hegemon's flat ring bonus + every confederated clan
//   momentum   the season's settlement swing, capped both ways
// The score pair is stored (persistent) and drives everything else as a ratio.
//
// HEGEMONY. A 1.25x lead held for two springs proclaims the hegemon (chronicle, leader title
// stamp: "<name>, Hegemon of the Sheep", re-applied every hegemon turn start and map load,
// the hcw stampHungary pattern - displayName is not saved). The hegemon's rivals fall behind,
// not to a script: the calculateLtgd hook raises the hegemon's invade priority toward the
// other Sheep (the ai_focus mechanism, additive with its own plans; ai_focus owns the Ottoman
// staging, this module owns the Sheep-vs-Sheep nudge), and while the two are at war the
// trailing side's field generals roll defection each round (below). Hegemony is lost the
// moment the other Sheep's score passes it.
//
// IDLE KINGS. A leader who fights no battle rots: PostBattle marks the last turn each
// confederation's LEADER personally fought, and every idle year beyond the first cuts the
// blood score by one and adds +4 to the defection chances of his field generals (capped).
// The chronicle names the idle court at two and five years. A king who campaigns resets
// himself; the engine's PostBattle is the only witness used.
//
// DEFECTION. While the Sheep are at war and the ledger ratio is >= 1.25, every round each
// field army of the trailing side (never garrisons - switching a garrisoned character
// evicts him from the slot, the jiskra lesson; never the leader or heir - the engine refuses
// faction switches for them; never a human's men) rolls once:
//   chance = 10 + (ratio-1)*15 [cap 25] + wavering loyalty * 8 + idle years * 4 [cap 12]
// Loyalty is traitLevel(Loyal) - traitLevel(Disloyal), wavering below 2. Success rides over
// through record.faction - the engine's full factionSwitch, stack and bodyguard included -
// with a chronicle notice. One defection per round: emirs leave one at a time, as they did.
//
// COLLAPSE. A 2.5x ratio for two springs, against a wounded loser (a named star dead, a big
// season loss, or a leader lost within the last 8 turns - tracked from characterDied and the
// ledger itself), opens the dissolution crisis, once per confederation. It resolves on the
// men in place, never on the clock:
//   - a garrison commander rolls his loyalty (Loyal minus Disloyal, plus a -2..2 dither on
//     the saved RNG stream): at -2 or worse he defects and his settlement pledges with him
//     (changeOwner + the shilling, the hcw handover order: residents read first, then the
//     town changes hands, then the garrison takes the new master's colours); at -1..1 the
//     town turmoils (add_settlement_turmoil) but holds; at 2+ it holds quiet;
//   - an ungarrisoned town rolls blind: pledge, turmoil or hold;
//   - the loser's field armies get one forced pass with a +20 crisis bonus.
// A player-held loser is never carved: the crisis skips played hands entirely (the ledger
// still ticks; the player fights their own way out of the numbers).
//
// THE RING. Trebizond, Georgia and Samtskhe pay the hegemon yearly tribute (the
// mamluk_tribute pattern, at the payer's own spring turn start; war suspends the payment,
// peace resumes it - the payer's way out is the war). The small Turcoman clans - dulkadirs,
// bitlis, ramadanids, alaiye, never the established beyliks - fold when a hegemon has them
// at war and down to FOLD_SIZE settlements: they become confederation clients (tribute, and
// they join the hegemon's new wars, this module's own bond table - vassal_wars owns generic
// obligations, these bonds are named and live here). A client whose regard for its lord
// falls below -0.2, or whose lord loses the hegemony, walks: the Shah Suwar path, arriving
// from the system.
//
// THE ADAPTERS (undated, they react to whoever the hegemon is):
//   - a Komnenoi bride: at each hegemony proclamation Trebizond is offered the marriage pact
//     (a player Trebizond gets the ask, default accept; AI Trebizond marries at once): the
//     standings rise both ways and the pact is remembered. Whichever Sheep rises, a
//     Komnenoi marries it - as Trebizond did with the Black Sheep (1420) and then the White
//     (1458, Despina Khatun). While the pact stands and the Ottomans declare on Trebizond,
//     the chronicle carries the hegemon's mother to the Sultan's camp (the Sara Khatun
//     intercession); history records the Sultan granted the hegemon peace and refused
//     Trebizond hers, so no war is forced;
//   - Venice's bargain: when Venice is at war with the Ottomans and the hegemon is not, the
//     Signoria buys an eastern front - 4000 florins for the attack. An AI hegemon takes the
//     coin and declares; a player hegemon gets the ask (decline is the default - Venice's
//     gold is not free). A year later, whichever way it went, the chronicle notes the famous
//     truth: the promised cannons never came;
//   - Cairo's balance: a Sheep trailing by 1.6x-2.5x draws a yearly Mamluk subsidy, so Cairo
//     can delay the consolidation it cannot prevent.
// The end state is emergent: when one confederation dies (factionDied), the chronicle names
// the one Sheep that remains. Nothing forces it; the pressure design makes it the likely end.
//
// House conventions: no blocking waits; done flags are event counters (th_done_<key>) or the
// persistent state below; popups respect the mod-wide scripted_events_disabled kill switch;
// a played hand is never carved, never force-joined (vassal_wars' INCLUDE_PLAYER rule holds
// here too). RNG is the saved math.rand() stream, replayable across reload.
//
// Bindings used here are all engine-verified this session (docs/scripting/generated/m2 +
// the modules that already use them: hungarian_civil_war's shilling and handover,
// vassal_wars' stances, ai_focus' ltgd writes, mamluk_tribute's cadence).
//
// Lives at <mod>/script/modules/turcoman_hegemony.nut; auto-loads with tsardoms_main.
//
// 2026-12-12 THE CHRONICLE GOES TO THE ANNALS. Ambient beats no longer raise popups at all
// (Paul: "the pop-up is the annoying part"); each is appended to a persistent annals list and
// shown through the ledger icon drawn on the faction summary scroll (ui/ledger_icon.nut, the
// ::uiTools mechanism), with an unread badge. The icon exists only for an INTERESTED local
// faction: a direct party (a Sheep, the tribute ring, a foldable clan, a client in bonds,
// the Ottoman and Mamluk courts) or the owner of a settlement within VICINITY_TILES of a
// living Sheep settlement. Distant factions - Cyprus was the case that started this - hear
// nothing. The two asks (the Komnenoi bride, Venice's bargain) stay choice popups: they want
// answers, and they are aimed at their addressee, not ambient.

// ---- tuning ---------------------------------------------------------------------------------------

const SPRING = 3                    // turn % 4: 0 summer, 1 autumn, 2 winter, 3 spring (1448 summer start)
const HEGEMONY_RATIO = 1.25         // score lead that proclaims the hegemon
const HEGEMONY_HOLD = 2             // ... held for this many consecutive springs
const COLLAPSE_RATIO = 2.5          // score lead that can open the dissolution crisis
const CRISIS_HOLD = 2              // ... held for this many consecutive springs
const WOUND_WINDOW = 8             // turns a wound (star dead / big loss / leader lost) stays fresh
const FOLD_SIZE = 2                // ring clan at/below this many settlements can fold into the confederation
const DEFECT_BASE = 10             // wartime defection base chance, in percent
const DEFECT_CAP = 25              // the ratio term's cap
const IDLE_CAP = 4                 // idle years that still count (score and defection both)
const CRISIS_DEFECT_BONUS = 20    // the crisis pass' bonus on the defection chance
const PATIENCE = 3                 // turns an unanswered ask waits before its default fires
// 2026-12-12 the ledger icon and its annals
const VICINITY_TILES = 30          // a settlement this close to a living Sheep's makes the local faction interested
const ANNALS_CAP = 60              // ledger panel history, oldest dropped
const LEDGER_PAGE = 3              // annals entries per panel page (the panel fits three wrapped beats)
const LEDGER_SCROLL = "faction_summary_scroll"  // the native anchor the icon rides on

local PREFIX = "th_done_"
local PENDING = "th_pending_"
local ASKTURN = "th_askturn_"
const POPUPS_OFF = "scripted_events_disabled"

const MAMLUK_SUBSIDY = 1500
const VENICE_SUBSIDY = 4000
const RING_TRIBUTE = 500

// the two confederations
local SHEEP = ["aq_qoyunlu", "qara_qoyunlu"]

// the named stars, by first name (descr_strat spells them "Uzun_Hasan Bayandur" etc; no script
// labels exist on the cast, so displayFirstName is the match)
local STARS = {
    aq_qoyunlu = ["Uzun_Hasan", "Jahangir", "Husayn", "Uways", "Nur_Ali", "Khalil_Beg", "Umar_Beg"],
    qara_qoyunlu = ["Jahan", "Pir_Budaq", "Hasan_Ali", "Muhammedi", "Rustem"],
}
local LEADER_STAR = {
    aq_qoyunlu = "Uzun_Hasan",
    qara_qoyunlu = "Jahan",
}

// settlement weights: the 1448 map's worth. Names not listed weigh 1.
local WEIGHTS = {
    Tabriz = 6, Baghdad = 5, Amida = 6, Mardin = 4, Urfa = 3, Mosul = 3, Erzurum = 3,
    Van = 3, Erzincan = 2, Harput = 2, Kars = 2, Erevan = 2, Erbil = 2, Kirkuk = 2,
    Hillah = 2, Maragha = 2, Urmia = 2, Khoy = 2, Nakhichivan = 2, Ganja = 2, Ercis = 2,
    Kapan = 1, Salmas = 1, Hit = 1, Samarra = 1, Tikrit = 1, Siverek = 1, Ergani = 1,
    Nusaybin = 1, Ceyanpinar = 1,
}

// the paying ring: the buffer states whose tribute follows the hegemon
local TRIBUTE = {
    trebizond = 600,
    georgia = 400,
    samtskhe = 300,
}

// the clans that can fold into a confederation. The established beyliks (karaman, aydin)
// are states, not clans: they are conquered or allied with, never folded.
local RING = ["dulkadirs", "bitlis", "ramadanids", "alaiye"]

// 2026-12-09 renown: the prestige ledger. Conquests and battle wins feed a fame counter per
// Sheep; fame fades a little each spring, and the gap between the two lords' fame weighs on
// every change of sides: emirs defect toward the famous lord, towns in a dissolution crisis
// pledge the more readily to him, beaten clans fold a town sooner, and the ledger itself
// counts a point of score for every four of prestige.
local PRESTIGE_BATTLE        = 2     // any battle won
local PRESTIGE_SHEEP_BATTLE  = 2     // extra when the win is against the rival Sheep itself
local PRESTIGE_CAPTURE_RIVAL = 2     // extra when the town taken was the rival Sheep's
local PRESTIGE_FADE          = 0.75  // each spring renown loses a quarter
local PRESTIGE_CAP           = 60
local PRESTIGE_SEED          = 12    // the 1448 fame of Jahan Shah: Baghdad taken the year before
local PRESTIGE_DEFECT_MAX    = 15    // cap of the fame term in the defection roll, both ways
local PRESTIGE_CRISIS_STEP   = 8     // fame gap that swings a garrison commander's loyalty by 1
local PRESTIGE_FOLD          = 20    // hegemon fame at which beaten clans fold a town larger
local PRESTIGE_NOTABLE       = 20    // first chronicle threshold, told once
local PRESTIGE_LEGEND        = 40    // second chronicle threshold, told once

// ---- state ----------------------------------------------------------------------------------------

local persistent = require("game.persistent")
local math = require("math")           // math.rand() below: bare math is not a known variable at compile time
local campaign = ::game.campaign()

local function log(line) {
    println("turcoman hegemony: " + line)
}

// the ledger state. Saved with the campaign; plain data only (names, turns, numbers), so a
// save/load never reads a dead reference back.
local function th() {
    if (!("turcomanHegemony" in persistent)) persistent.turcomanHegemony <- {}
    local st = persistent.turcomanHegemony
    if (!("scores" in st)) st.scores <- {}
    if (!("hegemon" in st)) st.hegemon <- ""
    if (!("stamp" in st)) st.stamp <- ""
    if (!("seeded" in st)) st.seeded <- false
    if (!("hegeStreak" in st)) st.hegeStreak <- 0
    if (!("crisisStreak" in st)) st.crisisStreak <- 0
    if (!("crisisDone" in st)) st.crisisDone <- {}
    if (!("lastWound" in st)) st.lastWound <- {}
    if (!("lastLeadBattle" in st)) st.lastLeadBattle <- {}
    if (!("prevRegions" in st)) st.prevRegions <- {}
    if (!("idleTold" in st)) st.idleTold <- {}
    if (!("married" in st)) st.married <- {}
    if (!("bonds" in st)) st.bonds <- {}
    if (!("venicePaid" in st)) st.venicePaid <- {}
    if (!("cannonsTold" in st)) st.cannonsTold <- {}
    if (!("mamlukTold" in st)) st.mamlukTold <- false
    if (!("sheepWarTold" in st)) st.sheepWarTold <- false
    if (!("saraTold" in st)) st.saraTold <- false          // 2026-12-12 the mother rides once
    if (!("converged" in st)) st.converged <- false
    if (!("ratio" in st)) st.ratio <- 0.0
    if (!("stronger" in st)) st.stronger <- ""
    if (!("weaker" in st)) st.weaker <- ""
    if (!("defections" in st)) st.defections <- 0
    if (!("prestige" in st)) st.prestige <- {}          // 2026-12-09 fame per Sheep, plain numbers
    if (!("prestigeSeen" in st)) st.prestigeSeen <- {}  // last-seen battlesWon, so deltas credit once
    if (!("prestigeVs" in st)) st.prestigeVs <- {}      // last-seen battlesWon against the rival Sheep
    if (!("renownTold" in st)) st.renownTold <- {}      // chronicle thresholds already told, per Sheep
    if (!("annals" in st)) st.annals <- []              // 2026-12-12 ledger panel history: { turn, title, body }
    if (!("unread" in st)) st.unread <- 0               // 2026-12-12 badge, cleared when the panel opens
    if (!("vicinity" in st)) st.vicinity <- { turn = -1, val = false }  // 2026-12-12 interested() cache
    return st
}

// ---- machinery (the hcw/vassal_wars patterns) -----------------------------------------------------

local function counter(c, name) {
    local v = c.getEventCounter(name)
    return v == null ? 0 : v
}

local function faction(c, name) {
    local f = null
    try { f = c.factionByName(name) } catch (_e) {}
    if (f == null || !f.valid) return null
    return f
}

local function localName() {
    local f = null
    try { f = ::game.localFaction() } catch (_e) {}
    if (f == null || !f.valid) return ""
    return f.name
}

local function cmd(c, command, args) {
    if (!::game.runScriptCommand(command, args))
        log("script command refused - " + command + " " + args)
}

local function isHuman(f) {
    return f.isPlayerControlled || f.id == ::game.localFactionId()
}

local R = ::Enum.DiplomaticRelation

local function atWar(c, a, b) {
    if (a == null || b == null) return false
    local war = false
    try { war = c.checkStance(R.war, a, b) } catch (_e) {}
    return war == true
}

// M2EX has no array.find(); the lists are walked (the vassal_wars rule).
local function inList(list, v) {
    foreach (n in list)
        if (n == v) return true
    return false
}

local function setSlot(tbl, key, val) {
    if (key in tbl) tbl[key] = val
    else tbl[key] <- val
}

// 2026-12-09 renown readers: plain numbers per Sheep, save-safe, no dead references
local function prestigeOf(name) {
    local st = th()
    return (name in st.prestige) ? st.prestige[name] : 0
}

local function prestigeGap(strongName, weakName) {
    return prestigeOf(strongName) - prestigeOf(weakName)
}

// a popup. Returns true when it was actually raised; suppressed or unseen, the counter still
// sets and false comes back (the hcw raise contract).
local function raise(c, ev, choice) {
    local ids = []
    if (ev.factions != null) {
        foreach (n in ev.factions) {
            local f = faction(c, n)
            if (f != null) ids.append(f.id)
        }
    }
    else {
        ids.append(::game.localFactionId())
    }
    if (ids.len() == 0) {
        c.setEventCounter(ev.name, 1)
        return false
    }
    if (counter(c, POPUPS_OFF) > 0) {
        c.setEventCounter(ev.name, 1)
        return false
    }
    c.raiseEvent(ev.name, ev.title, ev.body, choice, -1, -1, ids)
    return true
}

// ---- the hegemon's title stamp --------------------------------------------------------------------

local function stampHegemon(c) {
    local st = th()
    if (st.hegemon == "" || st.stamp == "") return
    local f = faction(c, st.hegemon)
    if (f == null) return
    local lead = null
    try { lead = f.leader } catch (_e) {}
    if (lead == null || !lead.valid || !lead.isAlive) return
    if (lead.displayName != st.stamp) {
        lead.displayName = st.stamp
        log("titles: " + st.hegemon + " stamped as " + st.stamp)
    }
}

// ---- the ledger -----------------------------------------------------------------------------------

local function firstNameOf(rec) {
    local n = ""
    try { n = rec.displayFirstName } catch (_e) {}
    return n
}

local function scoreOf(c, f, turn) {
    local st = th()
    local name = f.name

    // territory
    local terr = 0
    for (local i = 0; i < f.settlementCount; i++) {
        local s = f.settlement(i)
        if (s == null || !s.valid) continue
        terr += (s.name in WEIGHTS) ? WEIGHTS[s.name] : 1
    }

    // force: armies fielded, plus a capped treasury band (one good year cannot buy hegemony)
    local force = f.armyCount * 2
    local band = f.money / 4000
    if (band < 0) band = 0
    if (band > 12) band = 12
    force += band

    // blood: the named stars alive, the star king, minus the idle rot
    local blood = 0
    for (local i = 0; i < f.characterCount; i++) {
        local ch = null
        try { ch = f.character(i) } catch (_e) {}
        local rec = (ch != null) ? ch.record : null
        if (rec == null || !rec.valid || !rec.isAlive) continue
        if (inList(STARS[name], firstNameOf(rec))) blood += 2
    }
    local lead = null
    try { lead = f.leader } catch (_e) {}
    if (lead != null && lead.valid && lead.isAlive && firstNameOf(lead) == LEADER_STAR[name])
        blood += 4
    if (blood > 14) blood = 14
    local lastBattle = (name in st.lastLeadBattle) ? st.lastLeadBattle[name] : 0
    if (turn - lastBattle > IDLE_CAP * 4) {
        local idle = (turn - lastBattle) / 4
        if (idle > IDLE_CAP) idle = IDLE_CAP
        blood -= idle
    }

    // clients: the ring follows the hegemon
    local clients = 0
    if (st.hegemon == name) {
        clients += 3
        foreach (m, lord in st.bonds)
            if (lord == name) clients += 2
    }

    // momentum: the season's settlement swing, capped both ways
    local prev = (name in st.prevRegions) ? st.prevRegions[name] : f.settlementCount
    local mom = f.settlementCount - prev
    if (mom > 4) mom = 4
    if (mom < -4) mom = -4

    // 2026-12-09 renown: fame weighs in the ledger too, a point of score for every four of prestige
    local ren = prestigeOf(name) / 4
    if (ren > 12) ren = 12

    return terr + force + blood + clients + mom * 2 + ren
}

// ---- chronicle helpers ----------------------------------------------------------------------------

local function sheepLabel(name) {
    return name == "aq_qoyunlu" ? "the White Sheep" : "the Black Sheep"
}

// 2026-12-12 who is interested in the ledger: a direct party (a Sheep, the tribute ring, a
// foldable clan, a client in bonds, the Ottoman or Mamluk courts), or the owner of any
// settlement within VICINITY_TILES of a living Sheep settlement. Cached per turn.
local function interested(c) {
    local st = th()
    local turn = -1
    try { turn = c.turnNumber } catch (_e) { return false }
    if (st.vicinity.turn == turn)
        return st.vicinity.val
    local name = localName()
    local val = inList(SHEEP, name) || (name in TRIBUTE) || inList(RING, name)
        || name == "ottoman" || name == "mamluks"
    foreach (m, lord in st.bonds)
        if (lord != null && m == name)
            val = true
    if (!val) {
        // dynamic: any owned settlement within VICINITY_TILES of a living Sheep settlement
        local sheepTiles = []
        foreach (n in SHEEP) {
            local f = faction(c, n)
            if (f == null || f.settlementCount == 0) continue
            for (local i = 0; i < f.settlementCount; i++) {
                local s = null
                try { s = f.settlement(i) } catch (_e) {}
                if (s == null || !s.valid) continue
                local ok = false
                local tx = 0
                local ty = 0
                try { tx = s.tileX; ty = s.tileY; ok = true } catch (_e) {}
                if (ok)
                    sheepTiles.append([tx, ty])
            }
        }
        if (sheepTiles.len() > 0) {
            local me = null
            try { me = c.factionByName(name) } catch (_e) {}
            if (me != null && me.valid && me.settlementCount > 0) {
                local r2 = VICINITY_TILES * VICINITY_TILES
                for (local i = 0; i < me.settlementCount && !val; i++) {
                    local s = null
                    try { s = me.settlement(i) } catch (_e) {}
                    if (s == null || !s.valid) continue
                    local ok = false
                    local tx = 0
                    local ty = 0
                    try { tx = s.tileX; ty = s.tileY; ok = true } catch (_e) {}
                    if (!ok) continue
                    foreach (t in sheepTiles) {
                        local dx = tx - t[0]
                        local dy = ty - t[1]
                        if (dx * dx + dy * dy <= r2) {
                            val = true
                            break
                        }
                    }
                }
            }
        }
    }
    st.vicinity.turn = turn
    st.vicinity.val = val
    return val
}

// 2026-12-12 the chronicle no longer pops. Every beat is appended to the persistent annals
// (capped, oldest dropped) and reaches an interested player through the ledger icon on the
// faction summary scroll, with an unread badge. A distant player hears nothing at all.
local function chronicle(c, name, title, body) {
    local st = th()
    st.annals.append({ turn = c.turnNumber, title = title, body = body })
    while (st.annals.len() > ANNALS_CAP)
        st.annals.remove(0)
    if (!interested(c)) return
    st.unread = st.unread + 1
}

// ---- renown (the prestige ledger) ------------------------------------------------------------------

// 2026-12-09 fame per Sheep: capped, logged, and told in the chronicle at its height,
// once per threshold. Called from the battle poll, the conquest handler and the 1448 seed.
local function addPrestige(c, name, amount) {
    if (amount == 0) return
    local st = th()
    local cur = (name in st.prestige) ? st.prestige[name] : 0
    local v = cur + amount
    if (v > PRESTIGE_CAP) v = PRESTIGE_CAP
    if (v < 0) v = 0
    setSlot(st.prestige, name, v)
    log("prestige: " + name + " " + (amount > 0 ? "+" : "") + amount + " -> " + v)
    local told = (name in st.renownTold) ? st.renownTold[name] : 0
    if (v >= PRESTIGE_NOTABLE && told < 1) {
        setSlot(st.renownTold, name, 1)
        chronicle(c, "TURCOMAN_RENOWN", "The name on every tongue",
            "Victories and conquests have made the lord of " + sheepLabel(name) +
            " the name the emirs, the merchants and the envoys repeat by every fire. Fame is a coin the confederation pays in.")
        log("prestige: " + name + " renowned")
    }
    if (v >= PRESTIGE_LEGEND && told < 2) {
        setSlot(st.renownTold, name, 2)
        chronicle(c, "TURCOMAN_LEGEND", "A name for the ages",
            "Chroniclers and court poets now measure other men against the lord of " +
            sheepLabel(name) + ". Such names outlive the men who carry them, and the emirs know it.")
        log("prestige: " + name + " legendary")
    }
}

// the fame of victories: battles won move the counter once each, between turns. The engine
// keeps cumulative faction stats (battlesWon, and per-opponent records via battleStatsVs),
// so the deltas are read, not guessed. First sight is the baseline: no retroactive credit.
local function prestigePoll(c, turn) {
    foreach (n in SHEEP) {
        local f = faction(c, n)
        if (f == null || f.settlementCount == 0) continue
        local won = 0
        try { won = f.battlesWon } catch (_e) { continue }
        local st = th()
        if (n in st.prestigeSeen) {
            local delta = won - st.prestigeSeen[n]
            if (delta != 0)
                setSlot(st.prestigeSeen, n, won)
            if (delta > 0)
                addPrestige(c, n, PRESTIGE_BATTLE * delta)
        }
        else
            setSlot(st.prestigeSeen, n, won)
        // the wins that count double: against the rival Sheep itself
        local other = (n == SHEEP[0]) ? SHEEP[1] : SHEEP[0]
        local of = faction(c, other)
        if (of == null || !of.valid) continue
        local rec = null
        try { rec = f.battleStatsVs(of.id) } catch (_e) { continue }
        if (rec == null) continue
        local rWon = 0
        try { rWon = rec.battlesWon } catch (_e) { continue }
        if (n in st.prestigeVs) {
            local rDelta = rWon - st.prestigeVs[n]
            if (rDelta != 0)
                setSlot(st.prestigeVs, n, rWon)
            if (rDelta > 0)
                addPrestige(c, n, PRESTIGE_SHEEP_BATTLE * rDelta)
        }
        else
            setSlot(st.prestigeVs, n, rWon)
    }
}

// ---- the marriage pact ----------------------------------------------------------------------------

local function applyMarriage(c, accepted) {
    local st = th()
    local hegeName = st.hegemon
    if (hegeName == "") return
    if (!accepted) {
        setSlot(st.married, hegeName, "refused")
        log("marriage: Trebizond refuses the hegemon's bed")
        return
    }
    setSlot(st.married, hegeName, true)
    local tr = faction(c, "trebizond")
    local hege = faction(c, hegeName)
    if (tr != null && hege != null) {
        try { tr.setStandingTowards(hege, 0.5) } catch (_e) {}
        try { hege.setStandingTowards(tr, 0.4) } catch (_e) {}
    }
    local bride = hegeName == "aq_qoyunlu"
        ? "Theodora Megale Komnene - Despina Khatun, as the chronicles will call her -"
        : "a daughter of the house of Komnenos, as her aunt was to the Black Sheep a generation before -"
    chronicle(c, "TURCOMAN_DESPINA", "A Komnenoi bride",
        "The Emperor of Trebizond has married " + bride + " to the lord of " + sheepLabel(hegeName) +
        ". In return for her hand the hegemon pledges his men, his money and his person to the protection of the city on the Black Sea.")
    log("marriage: Trebizond weds " + hegeName)
}

// ---- asks (the hcw ask machinery, two asks) --------------------------------------------------------

local ASKS = [
    { key = "marriage", name = "TURCOMAN_MARRIAGE", def = true },
    { key = "venice",   name = "TURCOMAN_VENICE",   def = false },
]

local function askOf(key) {
    foreach (a in ASKS)
        if (a.key == key) return a
    return null
}

local function applyAsk(c, key, accepted) {
    if (key == "marriage")
        applyMarriage(c, accepted)
    else if (key == "venice") {
        local st = th()
        if (st.hegemon == "") return
        if (!accepted) {
            setSlot(st.venicePaid, st.hegemon, "refused")
            log("venice: the Signoria's gold refused, no eastern front bought")
            return
        }
        cmd(c, "add_money", "venice -" + VENICE_SUBSIDY)
        cmd(c, "add_money", st.hegemon + " " + VENICE_SUBSIDY)
        setSlot(st.venicePaid, st.hegemon, ::game.campaign().turnNumber)
        // 2026-12-09 the bought front: the coin buys the declaration, whichever side was asked
        // (the chronicle has been saying "marched on the Sultan" since the ask existed; now
        // it is true of the hegemon-side ask as well)
        local hegeF = faction(c, st.hegemon)
        local ottF = faction(c, "ottoman")
        if (hegeF != null && ottF != null && hegeF.settlementCount > 0 && ottF.settlementCount > 0 && !atWar(c, hegeF, ottF)) {
            try { c.setStance(R.war, hegeF, ottF) } catch (_e) { log("venice: the declaration on the Ottomans refused") }
        }
        chronicle(c, "TURCOMAN_VENICE_PAID", "Venice's gold",
            "The Most Serene Signoria has paid the lord of " + sheepLabel(st.hegemon) +
            " " + VENICE_SUBSIDY + " florins, and promised besides the great bombards of the Arsenal. The Serenissima expects her eastern front.")
        log("venice: " + VENICE_SUBSIDY + " florins to " + st.hegemon)
    }
}

local function ask(c, key, title, body, factions, turn) {
    local a = askOf(key)
    if (a == null) { log("ask: unknown key " + key); return }
    c.setEventCounter(PENDING + key, 1)
    c.setEventCounter(ASKTURN + key, turn)
    local shown = raise(c, { name = a.name, title = title, body = body, factions = factions }, true)
    if (!shown) {
        log("ask " + key + ": popup suppressed, defaulting (" + (a.def ? "accepted" : "declined") + ")")
        applyAsk(c, key, a.def)
        c.setEventCounter(PENDING + key, 0)
    }
}

local function resolvePending(c, turn) {
    foreach (a in ASKS) {
        if (counter(c, PENDING + a.key) == 0) continue
        local acc = counter(c, a.name + "_accepted")
        local dec = counter(c, a.name + "_declined")
        if (acc == 0 && dec == 0 && turn - counter(c, ASKTURN + a.key) < PATIENCE) continue
        local accepted
        if (acc > 0) accepted = true
        else if (dec > 0) accepted = false
        else accepted = a.def
        if (acc == 0 && dec == 0)
            log("ask " + a.key + ": no answer in " + PATIENCE + " turns, defaulting")
        applyAsk(c, a.key, accepted)
        c.setEventCounter(PENDING + a.key, 0)
        stampHegemon(c)
    }
}

// ---- the ring -------------------------------------------------------------------------------------

local function payTribute(c, f, turn) {
    local st = th()
    if (turn % 4 != SPRING) return
    local lord = null
    local amount = 0
    if (f.name in TRIBUTE) {
        lord = st.hegemon
        amount = TRIBUTE[f.name]
    }
    else if (f.name in st.bonds && st.bonds[f.name] != null) {
        lord = st.bonds[f.name]
        amount = RING_TRIBUTE
    }
    if (lord == null || lord == "" || amount <= 0) return
    local lf = faction(c, lord)
    if (lf == null || lf.settlementCount == 0) return
    if (atWar(c, f, lf)) return                 // war suspends the payment; peace resumes it
    if (f.money < amount) {
        log("tribute: " + f.name + " cannot pay this spring (missed)")
        return
    }
    cmd(c, "add_money", f.name + " -" + amount)
    cmd(c, "add_money", lord + " " + amount)
    log("tribute: " + f.name + " pays " + amount + " to " + lord)
}

local function ringFold(c, turn) {
    local st = th()
    if (st.hegemon == "") return
    local hege = faction(c, st.hegemon)
    if (hege == null) return

    // the fold: a clan at war with the hegemon and down to FOLD_SIZE settlements bends the knee
    foreach (m in RING) {
        if (m in st.bonds && st.bonds[m] != null) continue
        local f = faction(c, m)
        if (f == null || f.settlementCount == 0) continue
        if (isHuman(f)) continue
        if (!atWar(c, f, hege)) continue
        // 2026-12-09 a famous hegemon bends knees a town larger: renown is part of the fold
        local foldSize = FOLD_SIZE
        if (prestigeOf(st.hegemon) >= PRESTIGE_FOLD)
            foldSize = FOLD_SIZE + 1
        if (f.settlementCount > foldSize) continue
        setSlot(st.bonds, m, st.hegemon)
        try { f.setStandingTowards(hege, 0.3) } catch (_e) {}
        try { hege.setStandingTowards(f, 0.2) } catch (_e) {}
        chronicle(c, "TURCOMAN_FOLD", "The clan bends the knee",
            "Beaten to its last towns, " + f.displayName + " has folded itself into the confederation of " + sheepLabel(st.hegemon) +
            ": tribute and swords in the hegemon's wars, its own captains kept. The war itself the engines will end.")
        log("fold: " + m + " joins " + st.hegemon)
    }

    // the walk: a client whose lord fell from hegemony, or whose regard sank, rides alone again
    foreach (m, lord in st.bonds) {
        if (lord == null) continue
        local f = faction(c, m)
        local lf = faction(c, lord)
        if (f == null || f.settlementCount == 0 || lf == null || lf.settlementCount == 0) {
            setSlot(st.bonds, m, null)
            continue
        }
        if (st.hegemon != lord) {
            setSlot(st.bonds, m, null)
            chronicle(c, "TURCOMAN_BOND_BREAK", "The clan rides alone",
                f.displayName + " no longer answers to a hegemon of the Sheep. The confederation holds only what it can keep.")
            log("bond: " + m + " walks (the hegemony moved)")
            continue
        }
        local s = 0.0
        try { s = f.standingTowards(lf) } catch (_e) {}
        if (s < -0.2) {
            setSlot(st.bonds, m, null)
            chronicle(c, "TURCOMAN_BOND_BREAK", "The clan revolts",
                f.displayName + " has thrown off its bond to " + sheepLabel(lord) + ", as the Dulkadir did to Cairo in the chronicles.")
            log("bond: " + m + " revolts (standing " + s + ")")
        }
    }
}

// ---- the adapters ---------------------------------------------------------------------------------

local function mamlukSubsidy(c, turn) {
    local st = th()
    if (st.stronger == "" || st.weaker == "") return
    if (st.ratio < 1.6 || st.ratio >= COLLAPSE_RATIO) return       // Cairo delays, it cannot prevent
    local mam = faction(c, "mamluks")
    local weak = faction(c, st.weaker)
    if (mam == null || weak == null || mam.settlementCount == 0 || weak.settlementCount == 0) return
    if (isHuman(mam)) return                                        // a player Cairo spends its own coin
    if (mam.money < MAMLUK_SUBSIDY) return
    cmd(c, "add_money", "mamluks -" + MAMLUK_SUBSIDY)
    cmd(c, "add_money", weak.name + " " + MAMLUK_SUBSIDY)
    if (!st.mamlukTold) {
        st.mamlukTold = true
        chronicle(c, "TURCOMAN_MAMLUK", "Cairo's balance",
            "The Sultan of Egypt has sent " + MAMLUK_SUBSIDY + " florins to " + sheepLabel(weak.name) +
            ". Cairo has always bankrolled the weaker of the two Sheep: the balance of the east is bought yearly, and never lasts.")
    }
    log("mamluk subsidy: " + MAMLUK_SUBSIDY + " florins to " + weak.name)
}

local function veniceBargain(c, turn) {
    local st = th()
    if (st.hegemon == "") return
    if (st.hegemon in st.venicePaid) {
        // the famous follow-up: a year on, the cannons never came
        local paid = st.venicePaid[st.hegemon]
        if (typeof(paid) == "integer" && !(st.hegemon in st.cannonsTold) && turn - paid >= 4) {
            setSlot(st.cannonsTold, st.hegemon, true)
            chronicle(c, "TURCOMAN_CANNONS", "The cannons never came",
                "A year has passed since the Serenissima's gold reached " + sheepLabel(st.hegemon) +
                ". The great bombards of the Arsenal, promised with it, have not. Venice buys fronts; she does not ship them.")
        }
        return
    }
    local ven = faction(c, "venice")
    local ott = faction(c, "ottoman")
    local hege = faction(c, st.hegemon)
    if (ven == null || ott == null || hege == null) return
    if (ven.settlementCount == 0 || ott.settlementCount == 0 || hege.settlementCount == 0) return
    if (!atWar(c, ven, ott)) return                 // Venice only buys what she is fighting
    if (atWar(c, hege, ott)) return                 // the hegemon already fights; no need to buy him
    if (isHuman(hege)) {
        ask(c, "venice", "Venice's bargain",
            "The Most Serene Signoria, at war with the Ottoman, offers " + VENICE_SUBSIDY +
            " florins and the promise of bombards, if the lord of " + sheepLabel(st.hegemon) +
            " opens a front against the Sultan.",
            [st.hegemon], turn)
        return
    }
    // 2026-12-09 the Signoria's side of the bargain: a played Venice is asked before her gold
    // moves; decline is the default, the coin is not free
    if (isHuman(ven)) {
        if (ven.money < VENICE_SUBSIDY) return          // she waits until she can pay
        ask(c, "venice", "Venice's bargain",
            "The Signoria is at war with the Sultan, and the lord of " + sheepLabel(st.hegemon) +
            " stands at peace with them both. " + VENICE_SUBSIDY + " florins will buy the hegemon's sword: he declares on the Ottoman, and the east has a second front. The promised bombards, as ever, are a promise.",
            ["venice"], turn)
        return
    }
    // AI hegemon: takes the coin and strikes
    if (ven.money < VENICE_SUBSIDY) return
    cmd(c, "add_money", "venice -" + VENICE_SUBSIDY)
    cmd(c, "add_money", st.hegemon + " " + VENICE_SUBSIDY)
    setSlot(st.venicePaid, st.hegemon, turn)
    try { c.setStance(R.war, hege, ott) } catch (_e) { log("venice: the declaration on the Ottomans refused") }
    chronicle(c, "TURCOMAN_VENICE_PAID", "Venice's gold",
        "The Most Serene Signoria has paid the lord of " + sheepLabel(st.hegemon) + " " + VENICE_SUBSIDY +
        " florins, and promised besides the great bombards of the Arsenal. The hegemon has taken the coin and marched on the Sultan.")
    log("venice: " + VENICE_SUBSIDY + " florins to " + st.hegemon + ", war on the Ottomans")
}

// ---- defection ------------------------------------------------------------------------------------

// one pass over the trailing side's field armies. Returns the number of defections.
local function defectionPass(c, turn, crisisBonus) {
    local st = th()
    if (st.weaker == "" || st.stronger == "") return 0
    local loser = faction(c, st.weaker)
    local hege = faction(c, st.stronger)
    if (loser == null || hege == null) return 0
    if (loser.settlementCount == 0 || hege.settlementCount == 0) return 0
    if (isHuman(loser)) return 0                    // a played hand keeps its men
    if (st.ratio < HEGEMONY_RATIO) return 0

    // his court's idleness feeds the roll
    local idle = 0
    local lb = (st.weaker in st.lastLeadBattle) ? st.lastLeadBattle[st.weaker] : 0
    idle = (turn - lb).tofloat() / 4
    if (idle < 0) idle = 0
    if (idle > IDLE_CAP) idle = IDLE_CAP

    local armies = []
    for (local i = 0; i < loser.armyCount; i++) {
        local a = null
        try { a = loser.army(i) } catch (_e) {}
        if (a == null) continue
        armies.append(a)
    }
    foreach (a in armies) {
        local lead = null
        try { lead = a.leader } catch (_e) {}
        if (lead == null || !lead.valid) continue
        local garrisoned = false
        try { garrisoned = a.inSettlement() != null } catch (_e) {}
        if (garrisoned) continue                    // garrisons pledge with their towns, or hold
        local rec = null
        try { rec = lead.record } catch (_e) {}
        if (rec == null) rec = lead
        if (rec == null || !rec.valid || !rec.isAlive) continue
        local skip = false
        try { skip = rec.isLeader() || rec.isHeir() } catch (_e) {}
        if (skip) continue                          // the engine refuses switches for leader and heir
        local cur = null
        try { cur = rec.faction } catch (_e) {}
        if (cur == null || cur.id != loser.id) continue
        local loyalty = 0
        try { loyalty = rec.traitLevel("Loyal") - rec.traitLevel("Disloyal") } catch (_e) {}
        local chance = DEFECT_BASE + crisisBonus
        local term = ((st.ratio - 1.0) * 15.0).tointeger()
        if (term > DEFECT_CAP) term = DEFECT_CAP
        if (term < 0) term = 0
        chance += term
        // 2026-12-09 the fame term: emirs ride toward the famous lord, and stay for one
        local fame = prestigeGap(hege.name, loser.name)
        if (fame > PRESTIGE_DEFECT_MAX) fame = PRESTIGE_DEFECT_MAX
        if (fame < -PRESTIGE_DEFECT_MAX) fame = -PRESTIGE_DEFECT_MAX
        chance += fame
        if (loyalty < 2) chance += (2 - loyalty) * 8
        chance += idle * 4
        if (chance > 90) chance = 90
        if (math.rand() % 100 >= chance) continue
        try { rec.faction = hege } catch (_e) { continue }
        local nf = null
        try { nf = rec.faction } catch (_e) {}
        if (nf == null || nf.id != hege.id) continue
        st.defections = st.defections + 1
        local hisName = "an emir"
        try { hisName = rec.displayName } catch (_e) {}
        chronicle(c, "TURCOMAN_DEFECTION", "An emir rides over",
            hisName + " has led his host out of " + sheepLabel(loser.name) +
            " and taken service with " + sheepLabel(hege.name) + ". While the ledger tilts, the emirs read it.")
        log("defection: " + hisName + " from " + loser.name + " to " + hege.name +
            " (chance " + chance + ", loyalty " + loyalty + ")")
        return 1                                    // one per pass: emirs leave one at a time
    }
    return 0
}

// ---- the dissolution crisis ----------------------------------------------------------------------

local function freshWound(name, turn) {
    local st = th()
    if (!(name in st.lastWound)) return false
    return turn - st.lastWound[name] <= WOUND_WINDOW
}

local function crisisResolve(c, loser, hege, turn) {
    local st = th()
    setSlot(st.crisisDone, loser.name, true)
    st.crisisStreak = 0

    // the field armies bleed first
    local wasWeaker = st.weaker
    local wasStronger = st.stronger
    st.weaker = loser.name
    st.stronger = hege.name
    defectionPass(c, turn, CRISIS_DEFECT_BONUS)
    st.weaker = wasWeaker
    st.stronger = wasStronger

    // then the towns, on the men in place
    local toMove = []
    for (local i = 0; i < loser.settlementCount; i++) {
        local s = loser.settlement(i)
        if (s == null || !s.valid) continue
        toMove.append(s)
    }
    local pledged = 0
    local turmoiled = 0
    local held = 0
    foreach (s in toMove) {
        local cmdr = null
        local garrison = null
        try { garrison = s.army } catch (_e) {}
        if (garrison != null) {
            try { cmdr = garrison.leader } catch (_e) {}
        }
        local resolved = false
        if (cmdr != null && cmdr.valid) {
            local rec = null
            try { rec = cmdr.record } catch (_e) {}
            if (rec == null) rec = cmdr
            if (rec != null && rec.valid && rec.isAlive) {
                local cur = null
                try { cur = rec.faction } catch (_e) {}
                local isOurs = cur != null && cur.id == loser.id
                local skip = false
                try { skip = rec.isLeader() || rec.isHeir() } catch (_e) {}
                if (isOurs && !skip) {
                    local loyalty = 0
                    try { loyalty = rec.traitLevel("Loyal") - rec.traitLevel("Disloyal") } catch (_e) {}
                    loyalty += (math.rand() % 5) - 2          // the dither, on the saved stream
                    // 2026-12-09 the fame of the coming lord sways the men on the walls:
                    // every PRESTIGE_CRISIS_STEP of gap swings the roll one point, capped at two
                    local fameStep = prestigeGap(hege.name, loser.name) / PRESTIGE_CRISIS_STEP
                    if (fameStep > 2) fameStep = 2
                    if (fameStep < -2) fameStep = -2
                    loyalty -= fameStep
                    if (loyalty <= -2) {
                        // he defects and the town pledges with him: the hcw handover order
                        local residents = []
                        try {
                            local n = s.characterCount
                            for (local i = 0; i < n; i++) {
                                local ch = null
                                try { ch = s.character(i) } catch (_e) {}
                                if (ch != null) residents.append(ch)
                            }
                        } catch (_e) {}
                        if (s.changeOwner(hege, false)) {
                            foreach (ch in residents) {
                                local rrec = null
                                try { rrec = ch.record } catch (_e) {}
                                if (rrec == null) rrec = ch
                                if (rrec == null) continue
                                local alive = false
                                try { alive = rrec.valid && rrec.isAlive } catch (_e) {}
                                if (!alive) continue
                                local rc = null
                                try { rc = rrec.faction } catch (_e) {}
                                if (rc == null || rc.id != loser.id) continue
                                try { rrec.faction = hege } catch (_e) {}
                            }
                            pledged++
                            log("crisis: " + s.name + " pledges with its commander to " + hege.name)
                        }
                        else {
                            turmoiled++
                            log("crisis: " + s.name + " refused the handover, turmoil instead")
                            cmd(c, "add_settlement_turmoil", s.name + " 8")
                        }
                        resolved = true
                    }
                    else if (loyalty <= 1) {
                        cmd(c, "add_settlement_turmoil", s.name + " 8")
                        turmoiled++
                        resolved = true
                        log("crisis: " + s.name + " turmoils but holds (loyalty " + loyalty + ")")
                    }
                    else {
                        held++
                        resolved = true
                        log("crisis: " + s.name + " holds for its commander (loyalty " + loyalty + ")")
                    }
                }
            }
        }
        if (!resolved) {
            // no commander of its own: the town rolls blind, and fame opens gates
            // 2026-12-09 the pledge threshold leans with the fame gap, clamped both ways
            local shift = prestigeGap(hege.name, loser.name) / 2
            if (shift > 15) shift = 15
            if (shift < -10) shift = -10
            local roll = math.rand() % 100
            if (roll < 45 + shift) {
                if (s.changeOwner(hege, false)) {
                    pledged++
                    log("crisis: " + s.name + " opens its gates to " + hege.name + " (blind roll)")
                }
                else {
                    cmd(c, "add_settlement_turmoil", s.name + " 8")
                    turmoiled++
                }
            }
            else if (roll < 75 + shift) {
                cmd(c, "add_settlement_turmoil", s.name + " 8")
                turmoiled++
            }
            else held++
        }
    }
    chronicle(c, "TURCOMAN_CRISIS", "The confederation cracks",
        "The emirs of " + sheepLabel(loser.name) + " have read the ledger and made their peace with it: " +
        pledged + " towns have passed to " + sheepLabel(hege.name) + ", " + turmoiled +
        " burn with unrest, and " + held + " hold out for the old banner. History calls this a battle by a river; it was a bookkeeping.")
    log("crisis: " + loser.name + " resolved - pledged " + pledged + ", turmoil " + turmoiled + ", held " + held)
}

// ---- the spring ledger pass ----------------------------------------------------------------------

local function springLedger(c, turn) {
    local st = th()

    local sheep = {}
    foreach (n in SHEEP) {
        local f = faction(c, n)
        if (f != null && f.settlementCount > 0)
            sheep[n] <- f
    }
    if (sheep.len() == 0) return

    // 2026-12-09 renown fades: each spring a quarter of the fame slips away, so the counter
    // follows the recent years, not the whole campaign. The chronicle thresholds were told
    // at the fame's height, when it was credited; they are never told twice.
    foreach (n, p in st.prestige) {
        if (p <= 0) continue
        local faded = (p * PRESTIGE_FADE).tointeger()
        if (faded != p) {
            setSlot(st.prestige, n, faded)
            log("prestige: " + n + " fades " + p + " -> " + faded)
        }
    }

    // the scores
    foreach (n, f in sheep)
        setSlot(st.scores, n, scoreOf(c, f, turn))

    if (sheep.len() == 2) {
        local first = SHEEP[0]
        local second = SHEEP[1]
        local s1 = (first in st.scores) ? st.scores[first] : 0
        local s2 = (second in st.scores) ? st.scores[second] : 0
        local hegeName = s1 >= s2 ? first : second
        local trailName = s1 >= s2 ? second : first
        local hegeScore = s1 >= s2 ? s1 : s2
        local trailScore = s1 >= s2 ? s2 : s1
        local ratio = trailScore > 0 ? hegeScore.tofloat() / trailScore : 99.0
        st.ratio = ratio
        st.stronger = hegeName
        st.weaker = trailName
        local hege = sheep[hegeName]
        local trail = sheep[trailName]

        // the idle court, named
        foreach (n, f in sheep) {
            local lastBattle = (n in st.lastLeadBattle) ? st.lastLeadBattle[n] : 0
            local idle = (turn - lastBattle) / 4
            if (idle < 0) idle = 0
            if ((idle == 2 || idle == 5) && !(n in st.idleTold)) {
                setSlot(st.idleTold, n, true)
                chronicle(c, "TURCOMAN_IDLE", "The court grows idle",
                    "It has been " + idle + " years since the lord of " + sheepLabel(n) +
                    " led a host in the field. The emirs count the seasons, and the seasons count against him.")
                log("idle: " + n + " at " + idle + " years")
            }
            else if (idle < 2 && (n in st.idleTold) && st.idleTold[n] == true) {
                // he campaigned again: the court may be named idle a second life
                setSlot(st.idleTold, n, false)
            }
        }

        // hegemony
        if (st.hegemon == "") {
            if (ratio >= HEGEMONY_RATIO) st.hegeStreak = st.hegeStreak + 1
            else st.hegeStreak = 0
            if (st.hegeStreak >= HEGEMONY_HOLD) {
                st.hegeStreak = 0
                st.hegemon = hegeName
                local lead = null
                try { lead = hege.leader } catch (_e) {}
                local target = ""
                if (lead != null && lead.valid) {
                    local first2 = firstNameOf(lead)
                    local last2 = ""
                    try { last2 = lead.displayLastName } catch (_e) {}
                    target = first2
                    if (last2 != "") target = target + " " + last2
                    target = target + ", Hegemon of the Sheep"
                    lead.displayName = target
                }
                st.stamp = target
                chronicle(c, "TURCOMAN_HEGEMON", "The Hegemon of the Sheep",
                    "Two seasons of the ledger have spoken: " + sheepLabel(hegeName) +
                    " stands above its rival, and the emirs, the merchants and the envoys have all begun to say the word - hegemon.")
                log("hegemony: " + hegeName + " proclaimed (score " + hegeScore + " vs " + trailScore + ")")

                // 2026-12-09 the client follows the crown: Trebizond's engine client tie
                // (descr_strat client_of the 1448 hegemon) transfers to the new hegemon,
                // as the allegiance moved to the White Sheep when the ledger crowned them.
                // A human Trebizond keeps its own council (the vassal_wars rule); the ring
                // keeps paying whoever holds the word hegemon either way.
                local tr2 = faction(c, "trebizond")
                if (tr2 != null && tr2.settlementCount > 0 && !isHuman(tr2)) {
                    local newLord = faction(c, hegeName)
                    if (newLord != null && newLord.valid) {
                        local held = false
                        try { held = c.checkStance(R.suzerain, tr2, newLord) } catch (_e) {}
                        if (!held) {
                            local ok = false
                            try { ok = c.setStance(R.suzerain, tr2, newLord) } catch (_e) {}
                            if (ok) {
                                local heldNow = false
                                try { heldNow = c.checkStance(R.suzerain, tr2, newLord) } catch (_e) {}
                                if (heldNow) {
                                    chronicle(c, "TURCOMAN_CLIENT_FOLLOWS", "The client follows the crown",
                                        "The yearly tribute Trebizond pays its Turkoman overlord follows the word hegemon: " +
                                        "the lord of " + sheepLabel(hegeName) +
                                        " now counts the Empire of Trebizond among his clients.")
                                    log("client: Trebizond follows the hegemony to " + hegeName)
                                }
                                else
                                    log("client: the transfer to " + hegeName + " did not hold; the ring still pays")
                            }
                            else
                                log("client: setStance to " + hegeName + " refused; the ring still pays")
                        }
                    }
                }

                // a Komnenoi bride for the new hegemon
                if (!(hegeName in st.married)) {
                    local tr = faction(c, "trebizond")
                    if (tr != null && tr.settlementCount > 0 && !atWar(c, tr, hege)) {
                        if (isHuman(tr)) {
                            ask(c, "marriage", "A Komnenoi bride",
                                "The lord of " + sheepLabel(hegeName) +
                                " asks for a daughter of the house of Komnenos, and pledges in return his men, his money and his person for the protection of Trebizond.",
                                ["trebizond"], turn)
                        }
                        else
                            applyMarriage(c, true)
                    }
                    else
                        setSlot(st.married, hegeName, "impossible")
                }
            }
        }
        else if (st.hegemon != hegeName) {
            // the other Sheep has passed it: the hegemony breaks
            chronicle(c, "TURCOMAN_HEGEMONY_BREAK", "The hegemony breaks",
                "The ledger has turned: " + sheepLabel(hegeName) +
                " now outweighs the hegemon. The word is cheap when the balance is gone.")
            log("hegemony: " + st.hegemon + " loses the hegemony to " + hegeName)
            st.hegemon = ""
            st.stamp = ""
        }

        // the dissolution crisis
        if (st.hegemon != "" && !(trailName in st.crisisDone)) {
            if (ratio >= COLLAPSE_RATIO && freshWound(trailName, turn))
                st.crisisStreak = st.crisisStreak + 1
            else
                st.crisisStreak = 0
            if (st.crisisStreak >= CRISIS_HOLD && !isHuman(trail))
                crisisResolve(c, trail, faction(c, st.hegemon), turn)
        }
        else
            st.crisisStreak = 0

        // the war chronicle resets with the peace
        if (!atWar(c, hege, trail))
            st.sheepWarTold = false
    }

    // momentum bookkeeping
    foreach (n, f in sheep)
        setSlot(st.prevRegions, n, f.settlementCount)

    // the adapters
    ringFold(c, turn)
    mamlukSubsidy(c, turn)
    veniceBargain(c, turn)

    local s1r = (SHEEP[0] in st.scores) ? st.scores[SHEEP[0]] : 0
    local s2r = (SHEEP[1] in st.scores) ? st.scores[SHEEP[1]] : 0
    log("ledger: scores " + s1r + " / " + s2r +
        ", ratio " + st.ratio + ", hegemon " + (st.hegemon == "" ? "none" : st.hegemon) +
        ", prestige " + prestigeOf(SHEEP[0]) + " / " + prestigeOf(SHEEP[1]))
}

// ---- the war nudge (the ai_focus mechanism, this module's own front) ------------------------------

::events.on("calculateLtgd", function(ltgd) {
    try {
        local st = th()
        if (st.stronger == "") return
        if (ltgd == null || !ltgd.valid) return
        local me = ltgd.faction
        if (me == null || me.isPlayerControlled || me.name != st.stronger) return
        local other = (me.name == SHEEP[0]) ? SHEEP[1] : SHEEP[0]
        local of = ::game.campaign().factionByName(other)
        if (of == null || !of.valid || of.settlementCount == 0) return
        local att = ltgd.attitudeTowards(of.id)
        if (att == null) return
        if (att.atWar) {
            // at war: pull the armies to the Sheep front
            if (att.invadePriority < 1500)
                att.invadePriority = 1500
            return
        }
        if (st.ratio < HEGEMONY_RATIO) return
        // not at war: the hegemon's claim competes for the single new-war slot
        local priority = 900 + ((st.ratio - HEGEMONY_RATIO) * 800.0).tointeger()
        if (priority > 1500) priority = 1500
        if (att.invasionType == 5) {
            if (ltgd.isTrustedAlly(of.id)) return      // the XML's truce is respected
            att.invasionType = 0                        // build up, then strike
        }
        if (att.invadePriority < priority)
            att.invadePriority = priority
    }
    catch (err) {
        log("FAILED (calculateLtgd) - " + err)
    }
})

// ---- events --------------------------------------------------------------------------------------

::events.on("turnChanged", function(turn) {
    try {
        local c = campaign
        if (c == null || c.turnNumber < 0) return
        local st = th()
        // 2026-12-09 the sitting hegemony of 1448: since Shah Rukh died (1447) the word
        // hegemon has belonged to the Black Sheep, and Trebizond, Georgia and Samtskhe
        // already pay the Qara Qoyunlu the tribute they once paid Tamerlane. Seat it once,
        // first turn; from here the ledger owns it, and the White Sheep can still take the
        // word by weight, as it did at Chapakchur. The 1420 Komnenoi marriage is
        // pre-campaign history, so the pact asks only a NEW hegemon (the Despina path).
        if (!st.seeded) {
            st.seeded = true
            local q = faction(c, "qara_qoyunlu")
            if (q != null && q.settlementCount > 0) {
                st.hegemon = "qara_qoyunlu"
                local target = ""
                local lead = null
                try { lead = q.leader } catch (_e) {}
                if (lead != null && lead.valid) {
                    local last2 = ""
                    try { last2 = lead.displayLastName } catch (_e) {}
                    target = firstNameOf(lead)
                    if (last2 != "") target = target + " " + last2
                    target = target + ", Hegemon of the Sheep"
                }
                st.stamp = target
                setSlot(st.married, "qara_qoyunlu", true)
                // 2026-12-09 the fame the ledger starts from: Baghdad taken in 1447, the
                // emirs already saying Jahan Shah's name. The White Sheep must earn its own.
                addPrestige(c, "qara_qoyunlu", PRESTIGE_SEED)
                chronicle(c, "TURCOMAN_HEGEMONY_SEED", "The Hegemon of the Sheep",
                    "Since Shah Rukh died the word hegemon has belonged to the Black Sheep: the lord of the Qara Qoyunlu " +
                    "stands above every Turkoman chief, and Trebizond, Georgia and Samtskhe pay him the yearly tribute " +
                    "they once paid Tamerlane. The ledger will say whether he keeps it.")
                log("hegemony: qara_qoyunlu seated as the 1448 hegemon")
            }
        }
        // 2026-12-09 the fame of victories: battles won since the last turn
        prestigePoll(c, turn)

        // the defection window: every round the Sheep are at war
        if (st.stronger != "" && st.weaker != "") {
            local a = faction(c, st.stronger)
            local b = faction(c, st.weaker)
            if (a != null && b != null && a.settlementCount > 0 && b.settlementCount > 0 && atWar(c, a, b))
                defectionPass(c, turn, 0)
        }
        // the ledger itself: once a season
        if (turn % 4 == SPRING)
            springLedger(c, turn)
    }
    catch (err) {
        log("FAILED (turnChanged) - " + err)
    }
})

::events.on("FactionTurnStart", function(ev) {
    try {
        local f = ev.faction
        if (f == null || !f.valid) return
        local c = campaign
        if (c == null || c.turnNumber < 0) return
        local turn = c.turnNumber

        resolvePending(c, turn)

        local st = th()
        if (st.hegemon == f.name)
            stampHegemon(c)

        // the ring pays at its own spring turn start
        payTribute(c, f, turn)
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

::events.on("PostBattle", function(ev) {
    try {
        local c = campaign
        if (c == null) return
        local rec = ev.characterRecord
        if (rec == null || !rec.valid || !rec.isAlive) return
        local fac = null
        try { fac = rec.faction } catch (_e) {}
        if (fac == null) return
        if (!inList(SHEEP, fac.name)) return
        local isLead = false
        try { isLead = rec.isLeader() } catch (_e) {}
        if (!isLead) return
        local st = th()
        setSlot(st.lastLeadBattle, fac.name, c.turnNumber)
    }
    catch (err) {
        log("FAILED (PostBattle) - " + err)
    }
})

// 2026-12-09 conquests feed the fame ledger: a town taken is renown at its WEIGHTS worth,
// and the rival Sheep's own towns are worth the telling twice over (PRESTIGE_CAPTURE_RIVAL).
// The event carries the taker, the loser and the region; the settlement is read the
// regime_choice way. A played Sheep earns its fame the same as an AI one.
::events.on("OccupySettlement", function(ev) {
    try {
        local c = campaign
        if (c == null) return
        local fac = null
        try { fac = ev.faction } catch (_e) {}
        local rec = null
        try { rec = ev.characterRecord } catch (_e) {}
        if (fac == null && rec != null) {
            try { fac = rec.faction } catch (_e) {}
        }
        if (fac == null || !inList(SHEEP, fac.name)) return
        local sname = ""
        try {
            local r = ev.regionId != null ? ::stratMap.region(ev.regionId) : null
            local s = r != null ? r.settlementAt(0) : null
            if (s != null) sname = s.name
        } catch (_e) {}
        local amount = (sname != "" && sname in WEIGHTS) ? WEIGHTS[sname] : 1
        local tname = ""
        local tf = null
        try { tf = ev.targetFaction } catch (_e) {}
        if (tf != null) {
            try { tname = tf.name } catch (_e) {}
        }
        if (tname != "" && inList(SHEEP, tname))
            amount += PRESTIGE_CAPTURE_RIVAL
        addPrestige(c, fac.name, amount)
        log("prestige: " + fac.name + " took " + (sname != "" ? sname : "a town") +
            (tname != "" ? " from " + tname : ""))
    }
    catch (err) {
        log("FAILED (OccupySettlement) - " + err)
    }
})

::events.on("characterDied", function(ch) {
    try {
        local c = campaign
        if (c == null) return
        local rec = null
        try { rec = ch.record } catch (_e) {}
        if (rec == null) rec = ch
        if (rec == null) return
        local fac = null
        try { fac = rec.faction } catch (_e) {}
        if (fac == null || !inList(SHEEP, fac.name)) return
        local first = firstNameOf(rec)
        if (!inList(STARS[fac.name], first)) return
        local st = th()
        setSlot(st.lastWound, fac.name, c.turnNumber)
        log("wound: " + first + " of " + fac.name + " is dead; the wound is fresh for " + WOUND_WINDOW + " turns")
    }
    catch (err) {
        log("FAILED (characterDied) - " + err)
    }
})

::events.on("factionDied", function(f) {
    try {
        local c = campaign
        if (c == null) return
        local name = ""
        try { name = f.name } catch (_e) {}
        if (!inList(SHEEP, name)) return
        local st = th()
        if (st.hegemon == name) {
            st.hegemon = ""
            st.stamp = ""
        }
        local other = (name == SHEEP[0]) ? SHEEP[1] : SHEEP[0]
        local of = faction(c, other)
        if (of != null && of.settlementCount > 0 && !st.converged) {
            st.converged = true
            chronicle(c, "TURCOMAN_ONE_SHEEP", "One Sheep remains",
                "The confederation of " + sheepLabel(name) + " is no more. Of the two Sheep that divided the east when the campaign began, only " +
                sheepLabel(other) + " remains: the ledger's end state, reached by the sword.")
            log("converged: " + name + " is dead, " + other + " remains")
        }
    }
    catch (err) {
        log("FAILED (factionDied) - " + err)
    }
})

::events.on("FactionWarDeclared", function(ev) {
    try {
        local c = campaign
        if (c == null) return
        local st = th()
        local a = ev.faction
        local b = ev.targetFaction
        if (a == null || b == null) return
        local an = a.name
        local bn = b.name

        // the Sheep are at war: the chronicle says it once
        if (inList(SHEEP, an) && inList(SHEEP, bn) && !st.sheepWarTold) {
            st.sheepWarTold = true
            chronicle(c, "TURCOMAN_SHEEP_WAR", "The Sheep are at war",
                sheepLabel(an) + " and " + sheepLabel(bn) +
                " have gone to war. The east has one too many confederations, and both know it.")
            log("war: " + an + " and " + bn + " have at it")
            return
        }

        // the Sara Khatun intercession: the Ottomans declare on a married Trebizond
        // 2026-12-12 told once per campaign: the war was declared twice in a row and the beat
        // fired twice, once per declaration (Paul's report of the double popup)
        if (st.hegemon != "" && (st.hegemon in st.married) && st.married[st.hegemon] == true && !st.saraTold) {
            if ((an == "ottoman" && bn == "trebizond") || (an == "trebizond" && bn == "ottoman")) {
                local hege = faction(c, st.hegemon)
                if (hege != null && hege.settlementCount > 0) {
                    st.saraTold = true
                    chronicle(c, "TURCOMAN_SARA", "The mother rides to the Sultan's camp",
                        "The Sultan has declared war on Trebizond, and the hegemon's mother has ridden to his camp to plead for the city of her son's bride. " +
                        "The chronicles say the Sultan granted the hegemon his peace, and refused it to Trebizond.")
                    log("war: the Ottomans on Trebizond; the intercession carried (hegemon " + st.hegemon + ")")
                }
            }
        }

        // the confederation joins its hegemon's new wars (vassal_wars' rules, for our bonds only)
        if (st.hegemon == "" || st.hegemon != an && st.hegemon != bn) return
        local enemyName = (st.hegemon == an) ? bn : an
        if (enemyName == "slave") return
        local hegeF = faction(c, st.hegemon)
        local enemyF = faction(c, enemyName)
        if (hegeF == null || enemyF == null) return
        foreach (m, lord in st.bonds) {
            if (lord != st.hegemon) continue
            local mf = faction(c, m)
            if (mf == null || mf.settlementCount == 0) continue
            if (isHuman(mf)) continue
            if (atWar(c, mf, enemyF)) continue
            local regard = 0.0
            try { regard = mf.standingTowards(hegeF) } catch (_e) {}
            if (regard < -0.2) continue
            if (!c.setStance(R.war, mf, enemyF)) {
                log("bond: " + m + " could not join the war on " + enemyName)
                continue
            }
            chronicle(c, "TURCOMAN_BOND_WAR", "The confederation marches",
                mf.displayName + " rides with " + sheepLabel(st.hegemon) + " against " + enemyName + ": the bond bought with the fold.")
            log("bond: " + m + " joins the war on " + enemyName)
        }
    }
    catch (err) {
        log("FAILED (FactionWarDeclared) - " + err)
    }
})

::events.on("campaignMapLoaded", function() {
    try {
        stampHegemon(campaign)
    }
    catch (err) {
        log("FAILED (campaignMapLoaded) - " + err)
    }
})

// Console handle: EX.turcoman.report() prints the ledger, the fame and the defection maths.
if (!("EX" in getroottable()))
    ::EX <- {}
::EX.turcoman <- {
    report = function() {
        local c = ::game.campaign()
        if (c == null) {
            println("turcoman hegemony: no campaign open")
            return
        }
        local st = th()
        println("  turcoman hegemony: hegemon " + (st.hegemon == "" ? "none" : st.hegemon) +
            ", ratio " + st.ratio + ", defections " + st.defections +
            ", fold size " + (prestigeOf(st.hegemon != "" ? st.hegemon : "") >= PRESTIGE_FOLD ? FOLD_SIZE + 1 : FOLD_SIZE))
        foreach (n in SHEEP) {
            local f = faction(c, n)
            if (f == null || f.settlementCount == 0) {
                println("  " + n + ": prestige " + prestigeOf(n) + ", dead")
                continue
            }
            local won = 0
            try { won = f.battlesWon } catch (_e) {}
            println("  " + n + ": score " + ((n in st.scores) ? st.scores[n] : 0) +
                ", prestige " + prestigeOf(n) + ", settlements " + f.settlementCount +
                ", battlesWon " + won + " (seen " + ((n in st.prestigeSeen) ? st.prestigeSeen[n] : won) + ")")
        }
    },
}

// ---- the ledger icon (2026-12-12) -----------------------------------------------------------------
//
// ::uiTools (ui/tools.nut) calls frame() every frame while the overlay scene lives; null
// hides icon and panel. The icon rides the faction summary scroll's top-right corner and
// carries the unread badge; toggle() opens the panel, clears the badge and pages back to
// the newest entries. The panel pages backwards through the annals, newest first.

local function seasonLabel(turn) {
    local seasons = ["summer", "autumn", "winter", "spring"]
    return seasons[turn % 4] + " " + (1448 + turn / 4)
}

local Ledger = {
    open = false
    page = 0        // 0 = the newest entries

    function frame() {
        local c = campaign
        if (c == null || c.turnNumber < 0) return null
        local st = th()
        if (!interested(c)) return null
        local scroll = null
        try {
            local e = ::ui.element(LEDGER_SCROLL)
            if (e != null && e.valid) scroll = e
        }
        catch (_e) {}
        if (scroll == null) return null
        local n = st.annals.len()
        local pages = n == 0 ? 1 : (n + LEDGER_PAGE - 1) / LEDGER_PAGE
        if (this.page >= pages) this.page = pages - 1
        if (this.page < 0) this.page = 0
        local from = n - 1 - this.page * LEDGER_PAGE
        local entries = []
        for (local i = from; i > from - LEDGER_PAGE && i >= 0; i--)
            entries.append({ label = seasonLabel(st.annals[i].turn), title = st.annals[i].title, body = st.annals[i].body })
        return {
            key = (this.open ? "open" : "shut") + "|" + st.unread + "|" + n + "|" + this.page +
                  "|" + scroll.screenX + "," + scroll.screenY + "," + scroll.screenWidth + "," + scroll.screenHeight,
            sx = scroll.screenX, sy = scroll.screenY, sw = scroll.screenWidth, sh = scroll.screenHeight,
            unread = st.unread,
            open = this.open,
            page = this.page, pages = pages,
            entries = entries
        }
    }

    function toggle() {
        this.open = !this.open
        this.page = 0
        if (this.open)
            th().unread = 0
    }

    function turnPage(d) {
        this.page = this.page + d
    }
}

if (!("uiTools" in getroottable()))
    ::uiTools <- {}
::uiTools.turcomanLedger <- { module = "ui.ledger_icon", ctl = Ledger }

try {
    require("game.ui").hud.keepScene(true)
}
catch (e) {
    log("the ui scene could not be kept - " + e)
}

println("turcoman hegemony: ready (the ledger weighs " + SHEEP[0] + " and " + SHEEP[1] + " each spring, and renown pulls the emirs)")
