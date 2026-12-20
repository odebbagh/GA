# Accounting test plan: one month in the lab

Covers what is built: the ledger (Phase 0), invoices (1a), payments (1b), deposits and transfers
(1c), credit memos (1d) and the takeover from legacy.

The plan tells one story, **October 2026 at the lab, for one customer**, in the order things
happen in real life: work is shipped, it is invoiced, the customer disputes a line, pays, the money
goes to the bank, and the month is closed. Run Acts 1 to 3 in order, without detours: each step
starts from where the last one left off, and the figures you check depend on it. Corrections,
mistakes and refusals are kept apart in Act 4, and the bookkeeping tools in Act 5.

Use any past month after the legacy lock (30/04/2024) if October is not convenient: only the day
numbers matter. The amounts are examples; if your invoices carry tax or other totals, write your
own figures in the results sheet: the rules stay the same.

**Words used everywhere**
- **Debit / credit**: every money event is written as two sides that must be equal. A *debit*
  adds to what we own (bank, money owed to us) or to a cost; a *credit* adds to what we owe, to
  what we earned, or takes from what we own. Example: a customer pays $100 → debit Bank 100,
  credit Accounts receivable 100 (they owe $100 less).
- **Accounts receivable (A/R)**: the money customers owe us.
- **Undeposited funds**: the in-tray. A check received but not yet taken to the bank.
- **Role**: the tag that tells the app which account to use by itself.

---

# Act 1. Go-live: before the month starts (30 min)

### 1.1 Open the right application
Open the project from
`C:\Users\omar.debbagh\Desktop\Projects\GA\.claude\worktrees\feature-accounting` (branch
`feature/accounting`, all phases merged). Restart 4D (the structure changed), compile.
**Expected:** no compile error.

### 1.2 Take the books over from legacy
1. Make sure `Project/imports/` holds the legacy export files, including the newest ones:
   `customerCredits_export.json`, `bankDeposits_export.json`, `creditMemoCredits_export.json`.
   If not, run `_export_accounting` in legacy and copy its files.
2. Run `_import_accounting`. Read `Project/imports/accounting_import_check.txt`.
   **Expected:** `ALL MATCH`.
3. **Invoices** > view *Open invoices from legacy*: 151 invoices, *Posted in legacy*, read-only.
4. Run `_import_accounting` again. **Expected:** still ALL MATCH, nothing doubled.

*What happened: legacy's balances on 30/04/2024 became one opening entry, the books are locked
up to that date, and what customers still owed or had as credit came over.*

### 1.3 The self-check
Run `_demo_check`; read `Project/imports/demo_check.txt`. **Expected:** six accounting lines
PASS (Ledger data, Ledger, Invoice posting, Receive payment, Make deposit and transfer, Credit
memos). It cancels everything it creates. If one fails, stop and report it.

### 1.4 Account roles
**Chart of Accounts** > view *Accounts with a role*. Each role below must be on one account;
create the missing ones and give them the role:

| Role | Used when | Typical account |
|---|---|---|
| Accounts receivable | invoices, payments, credit memos | A/R (Asset) |
| Sales | invoices | Sales (Income) |
| Sales tax payable | taxed invoices / memos | (Liability) |
| Undeposited funds | checks waiting for the bank | (Asset) |
| Default bank account | deposits | 1010-0 (Asset) |
| Sales discounts | early-payment discounts | Sales Discounts (Income) |
| Customer advances | money paid too much / in advance | CusAdv (Liability) |
| Bank fees | fees the bank keeps | Bank Service Charges (Expense) |
| Credit memos | credit memos | Sales Returns and Allowances (Income) |

Also check there is a second bank account (for the transfer) and an income account for small
cash receipts (e.g. *Other income*).

### 1.5 The customer and the work
1. Pick one test customer (example: Microchip). Customers > page 1 > Accounts receivable:
   terms **2% 10 Net 30** (*2% off if paid within 10 days, otherwise due in 30*), no credit hold,
   credit limit 0 (no limit).
2. Have **five jobs** for that customer, with a valid PO, ready to ship: they become invoices
   **A** $1,000, **B** $500, **C** $300, **D** $400, **E** $200 (no tax if possible).

---

# Act 2. October in the lab

Write today's figures in the results sheet as you go.

### Oct 1 · The work ships, accounting invoices it
1. Ship the jobs for A, B, C, D (production side, as usual).
2. **Invoices**: create invoice **A** from its job; invoice date **01/10** (date picker).
   **Expected:** *Draft*, terms 2% 10 Net 30, due date **31/10**.
3. Status menu > **Post the invoice...**
   **Expected:** *Posted*. Journal Entries: debit A/R 1,000 / credit the job's income account 1,000.
   *Posting is the moment the invoice counts: the customer now owes it, and we earned it.*
4. Same for **B**, **C**, **D**.
5. Customers > the customer: **Owes 2,200.00**.

### Oct 3 · The customer disputes invoice D
*"10 of the parts on D were damaged in burn-in, we won't pay for them."* We agree to $100 off.
1. Invoice D > **Credit this invoice...**, amount 100, date **03/10** (if the memo opens dated
   today: Modify, set 03/10 with the picker, Save).
   **Expected:** a credit memo, posted and applied to D. Entry: debit Credit memos 100 / credit
   A/R 100. D: balance due **300**, *Partially paid*. Customer: **Owes 2,100.00**.
   *A credit memo is an invoice backwards: it lowers what the customer owes.*

### Oct 5 · Two payments arrive
1. **Check #1001, $1,300, for A and B.** Receive payment > New: date **05/10**, amount 1,300,
   method Check, reference 1001, Deposit to: *Undeposited funds* (the default). Tab Invoices >
   Actions > **Auto-apply oldest first**; make sure A gets 1,000 and B 300 (*Clear this invoice*
   on the others). Save.
   **Expected:** debit Undeposited funds 1,300 / credit A/R 1,300. A *Paid*, B balance due 200.
   *The check is in the office, not at the bank yet: it waits in the in-tray.*
2. **Wire, $294, for C.** New payment: date **05/10**, amount 294, method Wire, Deposit to:
   **1010-0** (a wire is already at the bank). Apply to C, then Actions > **Take the early
   payment discount (6.00)**. Save.
   **Expected:** debit 1010-0 294, debit Sales discounts 6 / credit A/R 300. C *Paid*.
   *They paid within 10 days of 01/10, so they could keep 2% of 300. That $6 is a cost to us.*
3. Customer: **Owes 500.00** (B 200 + D 300).

### Oct 6 · Trip to the bank
1. Receive payment > view **Waiting to be deposited**: only check #1001. (The wire is not
   there: it never was in the office.)
2. **Make deposit** > New: bank 1010-0, date **06/10**. Tab Payments to deposit > Actions >
   **Select all shown** (1,300). Actions > **Add other money**: 20.00, account *Other income*,
   memo "scrap sold for cash". Actions > **Add a bank fee**: 5.00. Save.
   **Expected:** deposit total **1,315.00**. Entry: debit 1010-0 1,315, debit Bank fees 5 /
   credit Undeposited funds 1,300, credit Other income 20. The payment now says "Deposited on
   06/10 in 1010-0". *Waiting to be deposited* is empty.
3. Item action **Print the deposit slip**: what the bank teller gets.

### Oct 20 · B is paid late, and a bit too much
1. **Check #1002, $250, for B.** New payment, date **20/10**, Deposit to Undeposited funds.
   Apply 200 to B. Open Actions: the discount item reads **(0.00)**.
   *The 10 days after 01/10 are over: no discount any more.*
   Leave the other 50 unapplied. Save.
   **Expected:** debit Undeposited funds 250 / credit A/R 200, credit Customer advances 50.
   B *Paid*. Customer: **Owes 300.00 – credit 50.00**.
   *The 50 is the customer's money we keep for them: a debt of ours until it is used.*

### Oct 22 · More work ships; the customer uses the credit
1. Ship job E; create invoice **E** dated **22/10**, post it. **Expected:** A/R +200.
   Customer: **Owes 500.00 – credit 50.00**.
2. The customer asks to use the 50 on E. Receive payment > New, date **22/10**, amount **0**,
   method **Apply credit (no money)**, apply 50 to E. Save.
   **Expected:** debit Customer advances 50 / credit A/R 50. E balance due 150.
   Customer: **Owes 450.00**, no credit.

### Oct 24 · A goodwill gesture
Sales gives $80 of goodwill for a late delivery.
1. **Credit memos** > New: customer, date **24/10**, Lines tab > Add a line 80.00 "goodwill".
   Tab Apply to invoices > Actions > **Clear all (keep it all as a credit)**. Save.
   **Expected:** debit Credit memos 80 / credit A/R 80. Customer: **Owes 450.00 – credit 80.00**.
   View *With credit left* lists it.
2. Item action **Apply the credit left...** → invoice D.
   **Expected:** D balance due **220**. No new entry (*the 80 is already off what they owe;
   applying only says which invoice it closes*). Customer: **Owes 370.00**, no credit.
3. **Print the credit memo**.

### Oct 25 · Move money between banks
1. **Transfer between banks** > New: date **25/10**, from 1010-0 to the second bank, 1,000.00.
   Save. **Expected:** debit second bank 1,000 / credit 1010-0 1,000. Print the transfer slip.

---

# Act 3. Month end: Oct 31

The routine an accountant runs before closing a month.

### 3.1 Nothing left in the office
Receive payment > *Waiting to be deposited*: check #1002 (250) is still there: it was never taken
to the bank. Make deposit, date **31/10**, select it, save. **Expected:** the list is empty, and
Chart of Accounts > *Undeposited funds* > Register for October ends at **0**.

### 3.2 The trial balance
Chart of Accounts > list action **Trial balance...** as of **31/10/2026**. **Expected:**
balanced. October's movement (compare with the same report as of 30/09):

| Account | October | Why |
|---|---|---|
| Accounts receivable | +370 debit | D 220 + E 150 still owed |
| 1010-0 | +859 debit | 294 wire + 1,315 deposit + 250 deposit − 1,000 transfer |
| Second bank | +1,000 debit | transfer |
| Undeposited funds | 0 | +1,300 +250 in, −1,300 −250 out |
| Customer advances | 0 | +50 kept, −50 used |
| Sales (job income accounts) | +2,400 credit | A + B + C + D + E |
| Other income | +20 credit | scrap |
| Sales discounts | +6 debit | C paid early |
| Bank fees | +5 debit | kept by the bank |
| Credit memos | +180 debit | 100 dispute + 80 goodwill |

Debits 2,420 = credits 2,420.

### 3.3 Who owes what
- Customer: **Owes 370.00**, no credit.
- Invoices > *Unpaid invoices*: D (220) and E (150), plus the legacy ones.
- Journal Entries for October: each entry names its source (invoice, payment, deposit,
  transfer, memo) and opens it.

### 3.4 Close October
1. Chart of Accounts > list action **Closing date...** → **31/10/2026**.
2. Try to change invoice E, the 06/10 deposit, the 20/10 payment. **Expected:** read-only or
   refused: October is closed.
3. Start a payment dated **02/11**. **Expected:** allowed (November is open). Cancel it.

*Closing a month freezes it: the figures given to the owner or the accountant can no longer move.*

---

# Act 4. What if…: corrections and refusals (November, 40 min)

Each case stands alone. Date everything in November (October is closed). For the invoice
cases, use one more shipped job **F** and one job **not shipped yet**.

| # | Situation | Do | Expected |
|---|---|---|---|
| 4.1 | Wrong amount on a posted invoice | Post F; edit a line, Save | the same journal entry follows the new amount |
| 4.2 | Invoice posted by mistake | F > **Unpost (back to draft)...** | Draft; its entry voided; can be posted again |
| 4.3 | Invoice that should never exist | Post F, then **Void the invoice...** | *Void*, number kept, entry cancelled, Delete not offered |
| 4.4 | Job not shipped yet | Post an invoice for it | refused, with the reason |
| 4.5 | Invoice above what's left on the PO | Post | refused |
| 4.6 | Customer on credit hold | Put the hold on, post an invoice | warning with the hold reason; take the hold off |
| 4.7 | Unpost an invoice that has payments | Post F again, receive a November payment on it, then Unpost F (not D: October's lock would refuse it for another reason) | refused: void the payment or memo first |
| 4.8 | More applied than received | Payment 100, apply 150 | Save refused |
| 4.9 | Starting from the invoice | Invoice > **Receive payment...** | a payment opens for that invoice; Cancel |
| 4.10 | Bounced check | Payment (Undeposited), deposit it, then try **Void the payment...** | refused (it is in a deposit). **Void the deposit...** → the payment is back in *Waiting to be deposited* → void the payment → its invoice is open again |
| 4.11 | Credit bigger than the invoice | **Credit this invoice...** for more than its total | refused |
| 4.12 | Goodwill memo given by mistake | Memo kept as credit, apply it, then **Void the credit memo...** | entry cancelled; the invoice owes again |
| 4.13 | Customer pays an old legacy invoice | *Open invoices from legacy* > one > Receive payment... 10.00 | its balance due drops by 10 from the legacy amount; then void the payment |
| 4.14 | Transfer to the same account | Transfer from 1010-0 to 1010-0 | refused |
| 4.15 | A document in the closed month | Payment dated 15/10 | refused: the month is closed |

---

# Act 5. The bookkeeping tools (15 min)

1. **Register**: Chart of Accounts > 1010-0 > tab Register. Actions: *This month*, *Last month*,
   *Since start*, the two date pickers, Excel. **Expected:** opening + debits − credits = closing;
   October's lines are the ones from Act 2.
2. **Manual entry** (the accountant's correction tool): Journal Entries > New, dated November:
   debit Bank Service Charges 15, credit 1010-0 10 → difference red, Save refused. Make it 15 →
   green, Save. Then **Void the entry**.
3. **Trial balance** in Excel.
4. **Reopening a month** (only for this test file): Closing date... → 30/09/2026 if you want to
   replay Act 2; leave it at 31/10/2026 otherwise.

---

## Results sheet

| # | When | Check | Expected | Yours | OK? |
|---|---|---|---|---|---|
| 1 | Act 1 | import check | ALL MATCH | | |
| 2 | Act 1 | `_demo_check` accounting | 6 × PASS | | |
| 3 | Oct 1 | after A–D posted | owes 2,200 | | |
| 4 | Oct 3 | after the dispute memo | owes 2,100; D 300 | | |
| 5 | Oct 5 | discount offered on C | 6.00 | | |
| 6 | Oct 5 | after two payments | owes 500 | | |
| 7 | Oct 6 | deposit total | 1,315 | | |
| 8 | Oct 20 | discount offered on B | 0.00 | | |
| 9 | Oct 20 | after check #1002 | owes 300, credit 50 | | |
| 10 | Oct 22 | after E + credit used | owes 450, no credit | | |
| 11 | Oct 24 | after goodwill applied | owes 370; D 220 | | |
| 12 | Oct 31 | Undeposited funds | 0 | | |
| 13 | Oct 31 | October debits = credits | 2,420 | | |
| 14 | Oct 31 | change in a closed month | refused | | |
| 15 | Act 4 | 15 what-ifs | as in the table | | |
| 16 | Act 5 | unbalanced entry | refused | | |

When something differs: note the step, the figure you got, and a screenshot of the journal entry
(Journal Entries > the entry > lines).

## Not covered (not built yet)

Supplier bills and checks (Phase 2), stock cost and depreciation (3), bank reconciliation (4),
balance sheet / P&L (5), A/R aging and customer statements (1e), emailing invoices, refunds by
check, the RMA → credit memo link (QA module, needs its owners' OK).
