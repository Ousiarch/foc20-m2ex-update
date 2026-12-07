// Bank loans and the debt tiers (7 Dec 2026).
//
// The EDB half of this system has been waiting since the bank guilds were built: every bank
// building carries debt-tier faction penalties gated on the event counter player_debt_tier
// (-5, -12, -20 to training, construction, farm income and order at tiers 1-3, plus baseline
// law, corruption and tax penalties for any holder at treasury < 0). But no script ever set
// those counters, and no monitor ever delivered the tier-3 loan the design promised; the
// peters_pence module worked around its absence for the frontier (see its header, the
// 2026-12-05 economy analysis). This module is the missing script half:
//   - at the player's turn start the treasury depth sets player_debt_tier 0..3, lighting up
//     the EDB penalty blocks in every bank the player holds;
//   - at tier 3 the bank delivers the emergency loan at last: the principal is credited, the
//     ledger opens at principal plus a one-time interest, and repayment is skimmed from the
//     treasury each turn until the debt is clear. One loan at a time, banked factions only -
//     the bank enforces, and the bank lends;
//   - other modules impose loans on AI factions through ::bankLoans.extend() (the mercenary
//     market will use this to finance AI companies): the same repayment skim does the rest,
//     and the EDB's baseline treasury<0 penalties already punish any AI bank holder in debt.
//
// Lives at <mod>/script/modules/bank_loans.nut; auto-loads with tsardoms_main.

local persistent = require("game.persistent")
local campaign = ::game.campaign()

// ---- tuning ----------------------------------------------------------------------------------------

local TIER1 = -2000             // treasury depth at which player_debt_tier 1 applies
local TIER2 = -5000             // ... tier 2
local TIER3 = -8000             // ... tier 3: deepest misery, and the loan is offered
local LOAN_PRINCIPAL = 8000     // the emergency loan, about enough to climb out of tier 2
local LOAN_INTEREST = 15        // percent on top of the principal, once
local REPAY_SKIM = 25           // percent of the treasury above the floor, taken each turn
local REPAY_FLOOR = 1000        // the borrower always keeps this much while repaying

// the chains a settlement may hold a bank of: the folded home-bank chain and the five guilds
local CHAINS = ["bank", "guild_fugger_bank", "guild_medici_bank", "guild_san_giorgio_bank",
               "guild_boromei_bank", "guild_imprestiti_bank"]

// ---- helpers ---------------------------------------------------------------------------------------

local function log(line) {
    println("[bank] " + line)
}

// saved with the campaign: the debt ledger, faction id -> { owed, granted }
local function state() {
    if (!("bankLoans" in persistent)) persistent.bankLoans <- {}
    local st = persistent.bankLoans
    if (!("debts" in st)) st.debts <- {}
    return st
}

local function counter(name) {
    local v = campaign.getEventCounter(name)
    return v == null ? 0 : v
}

// any bank of the six chains in any settlement the faction holds
local function holdsBank(f) {
    for (local i = 0; i < f.settlementCount; i++) {
        local s = f.settlement(i)
        if (s == null) continue
        foreach (chain in CHAINS) {
            local b = null
            try { b = s.buildingOfChain(chain) } catch (_e) { b = null }
            if (b != null) return true
        }
    }
    return false
}

local function tierOf(money) {
    if (money <= TIER3) return 3
    if (money <= TIER2) return 2
    if (money <= TIER1) return 1
    return 0
}

local function owedOf(f) {
    local st = state()
    return f.id in st.debts ? st.debts[f.id].owed : 0
}

// ---- the loan --------------------------------------------------------------------------------------

// Extend a loan to a faction: the principal is credited, the ledger opens at principal plus
// the one-time interest, and repayment is skimmed at every turn start until it is clear. One
// loan at a time per faction. The AI market imposes its loans here with its own principal
// and rate; no bank is required - imposition is the lender's choice, not the borrower's.
local function extendLoan(f, principal, rate) {
    if (f == null || !f.valid || f.status != 0) return false
    local st = state()
    if (f.id in st.debts) return false
    f.money = f.money + principal
    st.debts[f.id] <- { owed = principal * (100 + rate) / 100, granted = campaign.turnNumber }
    log("loan of " + principal + " to " + f.name + " at " + rate + "% (repay " + st.debts[f.id].owed + ")")
    return true
}

// The skim: a slice of whatever sits above the floor, never more than the debt. A dead
// faction's ledger is written off.
local function repayment(f, st) {
    local d = st.debts[f.id]
    if (d == null) return
    if (!f.valid || f.status != 0) {
        st.debts.$rawdelete(f.id)
        log("ledger of " + f.name + " written off, the faction is gone")
        return
    }
    if (f.money <= REPAY_FLOOR) return
    local pay = (f.money - REPAY_FLOOR) * REPAY_SKIM / 100
    if (pay > d.owed) pay = d.owed
    if (pay <= 0) return
    f.money = f.money - pay
    d.owed = d.owed - pay
    if (d.owed <= 0) {
        st.debts.$rawdelete(f.id)
        log(f.name + " has cleared its debt")
        if (f.id == ::game.localFactionId())
            campaign.raiseEvent("BANK_LOAN_CLEARED", "The Debt Is Cleared",
                "The last instalment is paid and the ledger is closed. The bankers drink to your " +
                "credit, and keep the quill sharpened for next time.",
                false, -1, -1, [f.id])
    }
    else
        log(f.name + " repaid " + pay + " (" + d.owed + " still owed)")
}

// ---- wiring ----------------------------------------------------------------------------------------

// every faction with an open ledger is skimmed at its turn start; the player's turn also
// sets the debt tier and checks whether tier 3 has earned the bankers' loan
::events.on("FactionTurnStart", function(e) {
    local f = e.faction
    if (f == null || !f.valid) return
    try {
        local st = state()
        if (f.id in st.debts)
            repayment(f, st)
        if (f.id != ::game.localFactionId()) return
        local tier = tierOf(f.money)
        campaign.setEventCounter("player_debt_tier", tier)
        if (tier < 3) return
        if (f.id in st.debts) return   // one rope at a time: no second loan while one is open
        if (counter("scripted_events_disabled") > 0) return
        if (!holdsBank(f)) {
            log("tier 3, but the player holds no bank: no penalties, and no rope either")
            return
        }
        if (extendLoan(f, LOAN_PRINCIPAL, LOAN_INTEREST))
            campaign.raiseEvent("BANK_LOAN_GRANTED", "The Bankers' Loan",
                "Deep in debt and held in the bankers' books, your credit is good for one more " +
                "throw: " + LOAN_PRINCIPAL + " florins of the banks' silver is delivered, the ledger " +
                "marked at " + (LOAN_PRINCIPAL * (100 + LOAN_INTEREST) / 100) + " florins due. A " +
                "quarter of whatever your treasury holds above " + REPAY_FLOOR + " goes to them each " +
                "turn until the debt is paid. Spend it better than the last.",
                false, -1, -1, [f.id])
    }
    catch (err) {
        log("FAILED (FactionTurnStart) - " + err)
    }
})

// the module API: ::bankLoans.extend(faction, principal, ratePercent) -> bool,
// ::bankLoans.owed(faction) -> int. The mercenary market imposes its AI loans here.
::bankLoans <- { extend = extendLoan, owed = owedOf }

log("loaded: debt tiers " + TIER1 + "/" + TIER2 + "/" + TIER3 + ", loan " + LOAN_PRINCIPAL + " at " + LOAN_INTEREST + "%")
