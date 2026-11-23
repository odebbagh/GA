# _import_accounting — taking the accounting over from legacy

Two scripts, one on each side. Both can be re-run as often as needed: nothing is deleted,
records are matched (account number, customer, invoice number, asset number).

## At go-live (production)

1. **Legacy, production:** post and close the last month (General Journal > Post, then Close).
2. **Legacy:** run `_export_accounting`. It asks for the month end the new books start from
   (it proposes the last closed one) and writes into `DataJson/`:

   | File | Content | Legacy method |
   |---|---|---|
   | `glAccounts_export.json` | chart of accounts and their roles | `_export_glAccounts` |
   | `openingBalances_export.json` | balance of every account at the month end, open invoices, open bills | `_export_openingBalances` |
   | `customerAR_export.json` | customers' terms, credit limit / hold, AR e-mail | `_export_customerAR` |
   | `customerCredits_export.json` | customer credits not applied to an invoice yet (account CusAdv) | `_export_customerCredits` |
   | `creditMemoCredits_export.json` | credit memo credits not applied to an invoice yet (orphan "CM" receivables) | `_export_creditMemoCredits` |
   | `bankAccounts_export.json` | bank accounts, next check number, last reconciliation | `_export_bankAccounts` |
   | `bankDeposits_export.json` | last deposit slip number, slips never posted, deposits in transit | `_export_bankDeposits` |
   | `assets_export.json` | fixed assets with their accumulated depreciation | `_export_assets` |
   | `accounting_export_manifest.json` | control totals checked by the import | `_export_accounting` |

3. Copy those files to `Project/imports/` of the new application.
4. **New application:** run `_import_accounting` (or `_import_all` on a new data file: its last
   block runs the same steps). It runs unattended and ends with a check against the control
   totals.
5. Read `Project/imports/accounting_import_check.txt` (ALL MATCH expected), then
   `open_receivables.txt` (the difference between the invoices still owed and the A/R
   account, to be explained by the accountant).

## What each import does to the data

| Step | Adapts legacy data to | Phase |
|---|---|---|
| `_import_glAccounts` | `GLAccount` (+ `defaultKey` roles), links buy orders / lines | 0 |
| `_import_paymentTerms` | the usual `PaymentTerm`s, Net 30 default | 1a |
| `_import_customerAR` | `Customer` terms ("Net N" from the legacy days), credit limit / hold, statement e-mail | 1a |
| `_import_bankAccounts` | `GLAccount.moreData.bank` on each bank account, role *Default bank* | 1c / 4 |
| `_import_bankDeposits` | the `BankDeposit` counter moved past the last legacy slip; deposits in transit in `GLAccount.moreData.bank.depositsInTransit`; slips never posted listed to check — nothing written to the books | 1c |
| `_import_openingBalances` | one *Opening balance* journal entry (balance sheet accounts only), books locked on that date | 0 |
| `_import_openReceivables` | the invoices still owed as `JobInvoice` *Posted in legacy* (with or without their job), amount due in `moreData.legacyAR` — nothing written to the books (already in the opening entry) | 1f |
| `_import_customerCredits` | one `CustomerPayment` *Posted*, `isLegacy`, per customer with a credit (amount = unapplied amount = the credit), details in `moreData.legacyCredit` — nothing written to the books (already in the opening entry, on CusAdv) | 1b |
| `_import_openCreditMemos` | one `CreditMemo` *Posted*, `isLegacy`, per orphan CM receivable (credit left = `moreData.legacyCredit.openBalance`) — nothing written to the books (already in the opening entry, inside A/R) | 1d |
| `_import_assets` | `Asset` (cost, life, dates, type, vendor), legacy accumulated depreciation in `moreData.legacy` | 3 |
| `_import_accountingCheck` | compares with the manifest: accounts, balance sheet totals, lock, open invoices, customer credits, credit memo credits, banks, deposit numbering and deposits in transit, assets | — |

### `_import_customerCredits` (Phase 1b, Receive payment)

A customer credit is money a customer paid in advance, or paid too much, that is not applied
to an invoice yet. Legacy keeps it on the account with the role *Customer advance* (CusAdv):
a deposit with no invoice credits that account, applying it to an invoice debits it.

- **Reads** `customerCredits_export.json`: for each customer, credits minus debits on CusAdv up
  to the month end, per division; and the CusAdv balance to check against.
- **Writes** one legacy payment per customer with a credit, ready to be applied to an invoice
  in *Receive payment*. **No journal entry**: the money is already in the opening entry, on CusAdv.
- **Needs** `_import_customerAR` (finds the customer) and `_import_openingBalances` (the CusAdv
  balance it compares with) first.
- **Re-runnable**: a credit is matched by its key and updated; one imported before that is no
  longer in the file (used in legacy since) is set to 0 and marked `closedByImportAt`.
- **Report**: `Project/imports/customer_credits.txt` (the credits found, and the comparison
  with the CusAdv balance).

### `_import_bankDeposits` (Phase 1c, Make deposit)

Here a payment received first waits in *Undeposited funds* (the checks still in the office), and
a deposit takes it to the bank. Legacy has no such waiting step: *Make Deposit Slip* records the
payment and its slip together, so at the start date every payment received is already in a bank
(in the opening balances). Nothing has to come over as "waiting to be deposited".

- **Reads** `bankDeposits_export.json`: the last `[Deposits]Slipnum`, the slips with lines never
  posted, and per bank account the deposits posted but not cleared by the bank at the month end.
- **Writes** the counter `BankDeposit` (the next deposit continues the legacy slip numbers) and,
  on each bank GL account, `moreData.bank.depositsInTransit` (count, total, oldest date) for the
  bank reconciliation of Phase 4. **No journal entry.**
- **Does not import** the slips never posted: they are listed under TO CHECK in the report. For
  each, look in legacy; if its checks never went to the bank, record them here with *Receive
  payment* (Undeposited funds) and *Make deposit*.
- **Needs** `_import_bankAccounts` first (matches the bank account number).
- **Re-runnable**: the counter only moves forward; the in-transit figures are replaced.
- **Report**: `Project/imports/bank_deposits.txt`.

### `_import_openCreditMemos` (Phase 1d, Credit memos)

A credit memo lowers what a customer owes. Legacy applies it to invoices the moment it is made;
what is not used stays as a "CM" row of the receivables (negative amount). While that row's
invoice is still open, the credit is already inside the invoice's NetDue, which
`_import_openReceivables` brings over: nothing more to do. When the invoice is no longer open
(paid, or removed from the aging), the row is an **orphan CM**: credit the customer can still
use on another invoice. Those are the ones imported here.

- **Reads** `creditMemoCredits_export.json`: per orphan CM row dated up to the month end, the
  customer, division, credit left, date, and the CM number and reason when legacy's
  `[CM_items]` lets us find them (the receivable row does not keep the CM number). Rows dated
  after the month end are listed apart (`afterPeriodEnd`), not imported.
- **Writes** one legacy credit memo per row (`CreditMemo` *Posted*, `isLegacy`, "From legacy"),
  numbered with the legacy CM number when it is free. Its credit is applied to invoices with the
  item action *Apply the credit left...* of Credit memos. **No journal entry**: the credit is
  already in the opening entry, inside Accounts receivable.
- **Needs** `_import_openReceivables` (the customers) first.
- **Re-runnable**: matched by the legacy row's UniqueID; one no longer in the file (used in
  legacy since) gets `openBalance` 0 and `closedByImportAt`.
- **Report**: `Project/imports/open_credit_memos.txt`.
- The old `__import_data_creditMemo` (QA module, not in `_import_all`) imports the legacy credit
  memo *history* into the same tables and **truncates** them: do not run it after go-live.

Still to come with their phase: `_import_openPayables` (the open bills, already in
`openingBalances_export.json`), Phase 2.

## Logs

- `Project/imports/import_accounting.txt` — the run (each step, done / skipped)
- `Project/imports/import_messages.txt` — what each step reported
- one report per step: `opening_balances.txt`, `customer_ar.txt`, `bank_accounts.txt`,
  `open_receivables.txt`, `customer_credits.txt`, `open_credit_memos.txt`, `bank_deposits.txt`,
  `assets_import.txt`, `accounting_import_check.txt`

## Testing it before go-live

Run the same two scripts on a copy of legacy and a test data file. A re-run replaces the
opening entry (the lock it set is lifted and set again) and updates the rest in place.
