# Accounting plan

The accounting module follows the way **QuickBooks** works (its workflows, documents and reports),
applied to GoldenAltos' own data. The client does not use QuickBooks: there is no sync, export or
import with it. The legacy app (`erp2020v18`) is the reference for what must not be lost.

This plan merges three sources:
- **[plan]** the phases agreed in November 2026;
- **[legacy]** features the legacy app has (inventory of its accounting code, December 2026);
- **[mockup]** the client's mockups (`GAC- Accounting MockupsNew.pptx`, 26 slides).

Status: ✅ built · 🔧 built, needs a change · ⬜ to build · ❓ decision needed first.

---

## Done

| Phase | Content | Status |
|---|---|---|
| 0 Ledger | Chart of accounts (`GLAccount`, roles by `defaultKey`), journal entries (manual and automatic, posted when a document is saved), register, trial balance, closing date, opening balance from legacy | ✅ |
| 1a Invoices | Payment terms, post / unpost / void, credit hold (warning) | ✅ |
| 1b Receive payment | Payments, partial payments, early-payment discount, leftover kept as customer credit, Undeposited Funds or straight to a bank | ✅ |
| 1c Deposits | Make deposit (undeposited payments + other funds − bank fee), deposit slip, transfer between banks | ✅ |
| 1d Credit memos | From an invoice or stand-alone, applied or kept as credit, print | ✅ |
| 1f Legacy takeover | Export / import of open invoices, credits, payments, deposits, credit memos, with a check report | ✅ |

**Carry-over (do first):** the end-to-end test on branch `test/qaas-pilot` found and fixed bugs
(payments and deposits saved but not posted, risk of depositing twice, date edits, ...). Move those
fixes to `feature/accounting` without the QAAS test scaffolding.

---

## Phase 0+ : chart of accounts additions [mockup]

| Item | Notes | Status |
|---|---|---|
| **Type Details** under each type (Bank → Checking / Savings, Fixed Asset → Machinery & Equipment, Accumulated Depreciation, ...) | a second level of classification, used by reports and depreciation; list and mapping of the legacy accounts in `accounting_type_details.md` (table GLDetailType, list filter, `_fix_glAccountDetails`) | ✅ |
| **Balance** column in the list | balance from the journal on today's date | ✅ |
| **Inactive accounts** hidden by default, with an "Inactive accounts" view | uses the existing `removed` flag | ✅ |
| Sub-account checkbox with Parent account shown only when ticked | parent of the same type; `fullAccountName` "parent:child" puts sub-accounts under their parent, name indented | ✅ |
| Print and Export the chart of accounts | list actions; they follow the list as shown (view, filter, search) | ✅ |

## Phase 1, customers: what is left

| Step | Item | Source | Status |
|---|---|---|---|
| 1e | **Received Transactions** (open items): every customer document still open (invoices, credit memos, debit memos) with its open balance; filters Type and Customer; paid items drop off | [mockup] [legacy] | ✅ Accounting > Receivables. Rows come from the summary table `CustomerTransaction` (debit memos added in 1i). Type is offered as views (sfw filters cannot filter a text) |
| 1e | **Sales Transactions**: every customer document including payments, with a status (Open, Partially paid, Paid, Applied, Unapplied, Closed); action "Receive payment" | [mockup] | ✅ Accounting > Sales Trans. "Receive payment..." on an open invoice runs the invoice's quick payment |
| 1e | **A/R aging** by due date (current, 1–30, 31–60, 61–90, 90+), itemized and summary, compared with the A/R account | [plan] [legacy] | ✅ List action "Receivables aging report...": any date, print or Excel; the check lines show the known legacy gap on 1030-0 (decision #3) |
| 1e | **Customer statements**: print / PDF per customer, and e-mail them with the open invoices attached ("Auto AR") | [plan] [legacy] | ✅ Legacy aging letter. "Customer statement..." (print, PDF, e-mail) and "E-mail statements to customers..." (customer by customer, Send / Skip). E-mail goes through ga_mail (Microsoft 365); not sent during testing |
| 1e | **Credit check**: automatic hold when over the credit limit or the overdue limit; warn before shipping | [plan] [legacy] | ❓ warn or block |
| 1g | Self-checks in `_demo_check`: A/R account = open invoices − open credits | [plan] | ✅ Two checks. Receivables data: the A/R account against the open items, the advances, every list row up to date. Receivables lists: post, pay, credit memo and void on throwaway records. The legacy gap (decision #3) is recorded once by `_fix_customerTransactions` (sfw_Setting ARLegacyGap); the check and the aging report report only a new difference |
| 1h | **Receive payment, Credits grid**: apply credit memos inside the payment (received = invoices − credits). Replaces the "Apply credit (no money)" method | [mockup] | ✅ Receive payment, section "Credits": the customer's credit memos with credit left and its money credit (earlier payments not fully used), with what the payment Uses of each (Actions > Use the credits). A credit memo used is written as `CMItem` rows on the invoices paid (`moreData.paymentUUID`, no journal entry: the credit is already off A/R); voiding the payment gives the credit back. "Apply credit" is no longer offered (old payments stay readable). Not tested yet |
| 1h | **Receive payment, Debits grid**: debit memos to collect | [mockup] | ✅ Receive payment, section "Debit memos to collect": the customer's stand-alone debit memos still open, with what the payment Collects (new field `CustomerPaymentLine.UUID_DebitMemo`, Cr A/R like an invoice). A collected debit memo cannot be voided, moved to an invoice or lowered below what was collected. Not tested yet |
| 1h | Selecting invoices of **several customers** creates one payment per customer | [mockup] | ✅ Invoices and Sales / Received Transactions allow several rows to be selected; list action "Receive payment for the selected invoices..." records one payment per customer (today, Undeposited funds, each invoice in full) and opens them. Not tested yet |
| 1i | **Customer debit memo**: own number, from an invoice (lines filled in) or stand-alone, account per line, Dr A/R / Cr account, Applied status, print | [mockup] [legacy] | ✅ Accounting > Debit memos (tables `DebitMemo` / `DebitMemoLine`, service `ga_debitMemos`); also "Add a debit memo to this invoice..." on Invoices. One added to an invoice raises its balance due and bills its PO; a stand-alone one is its own open item (collected by 1h). Legacy had no customer debit memo (only vendor ones). Not tested yet |
| 1j | **Deposit**: optional Customer filter on the payments to select; payee type (Customer / Supplier) and payee on other-funds lines | [mockup] | ✅ Make deposit: the Customer filter is picked from the customer list (Actions > Clear the filters shows all); the Other money lines have Payee type and Payee columns (kept in the line's `moreData`, given to the journal line as its customer or supplier). The screen is in three titled sections. Not tested yet |
| 1j | **Deposit cash back**: part of the deposit kept as cash (account, memo, amount) | [mockup] | ✅ Make deposit, section "Cash back": account, memo, amount; a line of kind `CashBack`. The bank receives that much less (Dr cash account, Dr bank for the rest); shown on the deposit slip. Not tested yet |

## Phase 2, suppliers (bill to pay)

Built on `test/qaas-pilot` (commits 5cb688c to a2a1591), **not compiled or tested yet**: the catalog
change (tables `Bill`, `BillLine`, `Disbursement`, `DisbursementLine`, `SupplierTransaction`,
`Supplier.UUID_PaymentTerm`) needs 4D to be restarted. ✅ below means built, waiting for that test.

| Item | Source | Status |
|---|---|---|
| **Bills**: supplier invoices (legacy: buy-order lines with a supplier invoice number), posted Dr expense or stock / Cr A/P, due date from terms. Accounting > Bills (`Bill`, `ga_bills`, `panel_bill`), filled from a buy order's lines still to bill or on their own | [plan] [legacy] | ✅ |
| **Expense Transactions**: every supplier document with totals before tax and with tax; action "Pay bill" (`SupplierTransaction`, `ga_supplierTransactions`) | [mockup] | ✅ |
| **Payables** (open items): open bills and supplier credits with open balance and "past due" | [mockup] [legacy] | ✅ |
| **Supplier credit** (supplier memo): numbered, lines with account, e.g. a discount received after payment. Accounting > Supplier credits, Dr A/P / Cr Vendor credits | [mockup] [legacy] | ✅ |
| **Bill payment**: pick a supplier's open bills, apply its supplier credits (amount = bills − credits), Dr A/P / Cr bank; several suppliers selected → one payment each. Accounting > Pay bills (`Disbursement`, `ga_payables`, `panel_disbursement`), "Pay the selected bills..." | [mockup] [legacy] | ✅ |
| Payment methods: check (number per bank, given at the save, stored and printed, still a bill payment), credit card (Cr a Credit Card account), ACH, wire | [mockup] [legacy] | ✅ |
| **Check printing**: one check per supplier, batch printing, envelope. Stub / check / stub on pre-printed paper as legacy, test check for alignment (`ga_checkPrinting`) | [mockup] [legacy] | ✅ |
| **Write check** for an expense without a bill (Dr expense or asset / Cr bank). Rule: a bill is never paid with a plain check; a check line on A/P is refused and "Pay this supplier's bills instead" turns a new check into a bill payment | [mockup] [legacy] | ✅ |
| Check register, void a check (legacy has no void): Accounting > Check register, views Checks to print / Void | [legacy] | ✅ |
| Early-payment discount on bills (taken in Pay bills, Cr Discounts earned), list of discounts about to expire (Payables view) | [legacy] | ✅ |
| **Customer refunds** by check (left out of 1d): Accounting > Customer refunds, gives back credit memo credit (Dr A/R) or money credit (Dr Customer advances) | [plan] | ✅ |
| **A/P aging**: Payables > "Payables aging report..." (`ga_apReports`), with the check against the A/P account | [plan] [legacy] | ✅ |
| **1099**: yearly total paid per 1099 supplier | [legacy] | ❓ still needed? (not built; the federal ID is not exported) |
| Legacy import of open bills and supplier terms, with a check line (`_import_openPayables`, `_import_supplierTerms`; legacy `_export_supplierTerms`). Legacy supplier credits are always inside a bill's outstanding amount: none to import separately | [plan] | ✅ |

## Phase 3, fixed assets and inventory

| Item | Source | Status |
|---|---|---|
| **Fixed asset card**: Asset #, Type, Supplier, Description, PO #, Purchase date, Original cost, Salvage, Life (tax life), Months in service, Book value, Current month depreciation, Accumulated depreciation, Scrapped, Divest date | [mockup] [legacy] | ⬜ |
| **Depreciation**: straight line by month (cost ÷ life in months); Dr Depreciation expense <type> / Cr Accumulated depreciation <type>; automatic or manual, with a switch | [mockup] [legacy] | ❓ cost or cost − salvage |
| Depreciation stops at the end of life or at the divest date; an asset fully depreciated but still in use stays active; archived only after disposal | [mockup] | ⬜ |
| Depreciation history per asset; fixed asset list "as of" a month (replaces the Excel sheet, tag ranges allowed) | [mockup] | ⬜ |
| **Asset sale or write-off** with the gain or loss; asset reconciliation with the GL | [legacy] | ⬜ |
| Turning a purchase into an asset | [legacy] | ⬜ |
| No tax depreciation | [mockup] | — |
| **COGS** from inventory pulls; fabless WIP → finished goods | [plan] [legacy] | ⬜ |
| **Inventory valuation** report at standard cost, and reconciliation with the GL | [legacy] | ⬜ |

## Phase 4, banking

| Item | Source | Status |
|---|---|---|
| **Bank reconciliation**: tick the statement lines against the books, adjusting entries, monthly status. Only the checking account is reconciled | [plan] [legacy] [mockup] | ⬜ |

## Phase 5, reports

A **Reporting** entry: list of reports, a preview tab, print and export [mockup]. Periods by month,
quarter or year, accrual basis [legacy].

| Report | Status |
|---|---|
| Journal entries, General ledger (by account, with split account and running balance), Trial balance | ✅ (as register / trial balance; GL report layout 🔧) |
| Chart of accounts | ⬜ |
| Balance sheet, Profit and Loss | ⬜ [plan] |
| Statement of cash flows | ⬜ [mockup] [legacy] |
| Audit log | ⬜ [mockup] |
| A/R aging, Collections report, Customer balance summary, Invoice list, Sales by customer summary, Deposit detail | ⬜ [mockup] |
| A/P aging summary, Bills and applied payments, Bill payment list, Unpaid bills, Vendor balance summary, Expenses by vendor summary, Check detail | ⬜ [mockup] |
| Sales tax report | ⬜ [legacy] (see phase 6) |
| Saved monthly and year-end statements | ⬜ [legacy] |
| Account trends, days receivable / days payable | ⬜ [legacy] |
| Year-end: retained earnings computed automatically (QuickBooks), replacing the legacy rollover | ⬜ [legacy] |
| Consolidated statements across divisions | ❓ [legacy] still used? |
| Cash-basis P&L | ❓ [legacy] (Designer-only experiment) |

## Phase 6, other legacy features (new)

| Item | What it is | Status |
|---|---|---|
| **Sales tax** | rates, tax collected per period, "pay sales tax", audit export | ❓ how much is needed |
| **Recurring invoices**, hourly billing | invoices repeated every month (QuickBooks: recurring transactions) | ⬜ |
| **Loans** | loan account, interest, statement (was "out of scope") | ❓ still used? |
| **Multi-currency** | bank accounts and payments in another currency | ❓ still used? |
| **Estimated income tax entries** | monthly federal and state tax entries | ❓ still used? |

## Out of scope

Payroll, budgets (legacy only has a sales forecast), bank feeds, any QuickBooks link,
re-importing the legacy journal history.

## Decisions waiting

1. Credit hold: warn or block?
2. Account for freight billed to customers.
3. The A/R gap of 244,283.88 between legacy invoices and the A/R account: for the accountant.
4. RMA → credit memo link: needs the QA module owners' OK.
5. Receive payment: replace "Apply credit (no money)" by the mockup's Credits grid?
6. Depreciation base: cost (mockup formula) or cost − salvage (the card has a Salvage field)?
7. Which phase 6 items and which ❓ legacy reports are still used by the client.
