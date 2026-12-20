# Chart of accounts: Type Details (proposal, job 1)

**What a "type detail" is.** Every account already has a *type* (Bank, Fixed Asset, Expense...), which decides
whether it is an asset, a liability, equity, income or an expense. The *type detail* is a second, finer label
inside that type. Example: two accounts are both type "Fixed Asset", but one is the machine itself
("Machinery & Equipment") and the other is the wear already counted on it ("Accumulated Depreciation").
Reports and the future depreciation module need to tell them apart; the type alone cannot.

The list below is QuickBooks' standard list, trimmed to what a test lab uses. Items marked (+) are not in
QuickBooks but match accounts GoldenAltos already has. The first item of each type is the default given to a
new account of that type (and when the type is changed).

| Type | Type details (first = default) |
|---|---|
| Bank | Checking, Savings, Money Market, Cash on hand |
| Accounts Receivable | Accounts Receivable (A/R), Allowance for Bad Debts (+) |
| Other Current Asset | Other Current Assets, Inventory, Prepaid Expenses, Undeposited Funds, Employee Cash Advances, Loans to Others, Investments |
| Fixed Asset | Machinery & Equipment, Furniture & Fixtures, Vehicles, Leasehold Improvements, Buildings, Land, Software (+), Accumulated Depreciation, Accumulated Amortization, Other Fixed Assets |
| Other Asset | Other Long-term Assets, Security Deposits, Organizational Costs, Accumulated Amortization of Other Assets, Investments, Intangible Assets |
| Accounts Payable | Accounts Payable (A/P) |
| Credit Card | Credit Card |
| Other Current Liability | Other Current Liabilities, Accrued Liabilities, Payroll Liabilities, Sales Tax Payable, Income Tax Payable, Customer Deposits, Loan Payable |
| Long Term Liability | Other Long Term Liabilities, Notes Payable, Shareholder Notes Payable |
| Equity | Other Equity, Common Stock, Preferred Stock, Treasury Stock, Distributions, Retained Earnings, Opening Balance Equity |
| Income | Service/Fee Income, Sales of Product Income, Discounts/Refunds Given, Other Primary Income |
| Other Income | Other Miscellaneous Income, Interest Earned, Gain/Loss on Sale of Assets |
| Cost Of Goods Sold | Other Costs of Services - COS, Cost of Labor - COS, Supplies & Materials - COGS, Equipment Rental - COS, Shipping, Freight & Delivery - COS, Depreciation (+) |
| Expense | Office/General Administrative Expenses, Payroll Expenses, Rent or Lease of Buildings, Utilities, Insurance, Repair & Maintenance, Legal & Professional Fees, Advertising/Promotional, Auto, Travel, Meals, Bank Charges, Taxes Paid, Bad Debts, Charitable Contributions, Interest Paid, Depreciation (+), Amortization (+), Other Miscellaneous Service Cost |
| Other Expense | Other Miscellaneous Expense, Depreciation, Amortization, Penalties & Settlements |

## How the existing accounts get their detail

The legacy app has no type detail, so nothing can be imported. `_fix_glAccountDetails` gives each account a
detail from words in its name, and the type's default otherwise. It shows a report first and asks before
changing anything; it is also run at the end of the legacy import (`_import_glAccounts`). Anyone can change a
detail on the account card afterwards.

| Type | Words in the name → detail |
|---|---|
| Bank | SAVING → Savings; CD, INVESTMENT → Money Market; PETTY → Cash on hand; else Checking |
| Accounts Receivable | ALLOWANCE, BAD DEBT → Allowance for Bad Debts |
| Other Current Asset | INVENTOR, WIP → Inventory; PREPAID, PREPAYMENT → Prepaid Expenses; UNDEPOSITED → Undeposited Funds |
| Fixed Asset | ACCUM AMORT → Accumulated Amortization; ACCUM → Accumulated Depreciation; EQUIPMENT (not office) → Machinery & Equipment; FURNITURE → Furniture & Fixtures; VEHICLE → Vehicles; LEASEHOLD → Leasehold Improvements; REAL ESTATE, BUILDING → Buildings; SOFTWARE → Software; else Other Fixed Assets |
| Other Asset | DEPOSIT → Security Deposits; ACCUM → Accumulated Amortization of Other Assets; ORGANIZATION → Organizational Costs; INVESTMENT → Investments |
| Other Current Liability | PAYROLL, 401K, GARNISHMENT → Payroll Liabilities; SALES TAX → Sales Tax Payable; INCOME TAX, FRANCHISE → Income Tax Payable; ACCRUED → Accrued Liabilities; CUSTOMER DEPOSIT, CUSTOMER ADVANCE → Customer Deposits; LOAN → Loan Payable |
| Long Term Liability | NOTES, LOAN → Notes Payable |
| Equity | COMMON → Common Stock; PREFERRED → Preferred Stock; TREASURY → Treasury Stock; DISTRIBUTION → Distributions; RETAIN → Retained Earnings |
| Income | DISCOUNT, RETURN, CREDIT MEMO → Discounts/Refunds Given; else Service/Fee Income |
| Other Income | INTEREST → Interest Earned; GAIN, LOSS → Gain/Loss on Sale of Assets |
| Cost Of Goods Sold | LABOR, PAYROLL, WORKMEN, MEDICAL, VACATION, BONUS, COMMISSION, 401K → Cost of Labor; MATERIAL, INVENTORY, TOOL → Supplies & Materials; EQUIPMENT RENTAL → Equipment Rental; FREIGHT → Shipping...; DEPRECIATION → Depreciation |
| Expense | DEPRECIATION → Depreciation; AMORTIZATION → Amortization; SALAR, PAYROLL, 401K, BONUS, VACATION, OFFICER, WORKMEN, MEDICAL → Payroll Expenses; RENT → Rent or Lease; UTILIT, PHONE → Utilities; INSURANCE → Insurance; REPAIR, MAINTENANCE → Repair & Maintenance; LEGAL, ACCOUNTING, PROFESSIONAL, CONSULTING → Legal & Professional Fees; ADVERTIS, MARKETING → Advertising; AUTO → Auto; TRAVEL → Travel; MEALS → Meals; BANK, CREDIT CARD FEE → Bank Charges; TAX → Taxes Paid; BAD DEBT → Bad Debts; DONATION → Charitable Contributions; INTEREST → Interest Paid |
| Other Expense | DEPRECIATION → Depreciation; AMORTIZATION → Amortization; PENALT → Penalties & Settlements |

The details are records of a small table (GLDetailType), so the list filter can offer them and a new detail can
be added later without a code change.
