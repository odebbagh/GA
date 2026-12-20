// ga_creditMemos: customer credit memos (QuickBooks "Credit Memo"), Phase 1d.
//
// For someone new to accounting:
// - An invoice says "the customer owes us 1,000". A CREDIT MEMO says the opposite: "the customer
//   now owes us 200 less". It is used when 10 parts were damaged in test, for a price correction,
//   for parts sent back, or as a goodwill gesture. It is an invoice backwards.
// - Its entry (ga_ledger.post, type "CreditMemo", dated the memo date):
//     Dr  Credit memos (role DefaultCreditMemos) ........ the work and misc lines given back
//     Dr  Freight billed (role DefaultFreightIncome) ..... the freight lines given back
//     Dr  Sales tax payable ............................... the tax given back (we no longer owe it
//                                                           to the state)
//     Cr  Accounts receivable (customer on the line) ..... the total: the customer owes less
//   "Credit memos" is a CONTRA-INCOME account: it sits next to Sales and lowers it, so the reports
//   still show what was billed, and, apart, what was given back (legacy CreditMemosToAccounts did
//   the same with the same role).
// - APPLYING a memo to an invoice (CMItem rows, "this memo takes 200 off invoice 5123") writes
//   NOTHING in the books: the 200 is already off A/R for that customer, it only says WHICH invoice
//   it closes. The open balance of an invoice (ga_receivables.openBalance) subtracts them.
// - What is not applied stays on the memo: the CREDIT LEFT, which the customer can use later on
//   another invoice (apply it from the memo). It is part of what the customer is owed
//   (ga_receivables.customerBalance), apart from the money credits of payments (Customer advances).
//
// The life of a memo (CreditMemo.status): "" while new, "Posted" once saved (saved = posted, as
// a payment; the entry is rewritten on each Save while its date is after the closing date), "Void"
// (the entry is voided, its applications no longer count, the invoices are open again).
// isLegacy: a credit memo credit still open in legacy at the start date (_import_openCreditMemos):
// no entry here, its amount is in the opening balance (moreData.legacyCredit.openBalance).
// A memo made from an invoice (UUID_JobInvoice) also gives the money back to the customer PO
// (amountBilled lowered, as legacy SubrAdjustPO "PostCreditMemo"): moreData.poCredited.
//
// Rows used by the panel and the services (plain objects, written to the tables on Save):
//   line  {UUID; kind ("work", "misc", "freight"); description; quantity; unitPrice; amount;
//          taxable; UUID_GLAccount; source}
//   apply {UUID_JobInvoice; invoiceNumber; invoiceDate; dueDate; jobNumber; billed; open; apply}
// A memo can also be used inside a payment (the Credits grid of Receive payment, job 1h): those
// applications are CMItem rows with moreData.paymentUUID; the payment writes and removes them
// (ga_receivables.writePayment / voidPayment), the memo panel leaves them as they are.
singleton Class constructor
	This:C1470._noUUID:="0"*32
	This:C1470.money:="###,###,##0.00"


	// MARK: - State

Function isPosted($memo : cs:C1710.CreditMemoEntity)->$posted : Boolean
	$posted:=($memo#Null:C1517) && ($memo.status="Posted") && Not:C34($memo.isLegacy)

	// New, Posted, Applied (nothing left), From legacy, Void
Function stateText($memo : cs:C1710.CreditMemoEntity)->$text : Text
	Case of
		: ($memo=Null:C1517)
		: ($memo.status="Void")
			$text:="Void"
		: ($memo.isLegacy)
			$text:="From legacy"
		: ($memo.status="Posted")
			$text:=(This:C1470.creditLeft($memo)<=0) ? "Applied" : "Posted"
		: ($memo.status="") && ($memo.cmNum=0)
			$text:="New"
		Else
			// a credit memo imported by the old import (__import_data_creditMemo), before Phase 1d:
			// it has a number but no status, and does not count
			$text:="Legacy history"
	End case

	// the date it is in the books on
Function accountingDate($memo : cs:C1710.CreditMemoEntity)->$date : Date
	$date:=$memo.creditMemoDate
	If ($date=!00-00-00!)
		$date:=Current date:C33
	End if

	// what the memo gives the customer: its posted total, or what legacy said was left
Function startingCredit($memo : cs:C1710.CreditMemoEntity)->$amount : Real
	Case of
		: ($memo=Null:C1517)
		: ($memo.status="Void")
		: ($memo.isLegacy)
			If ($memo.moreData#Null:C1517) && ($memo.moreData.legacyCredit#Null:C1517)
				$amount:=Round:C94(Num:C11($memo.moreData.legacyCredit.openBalance); 2)
			End if
		: ($memo.status="Posted")
			$amount:=Round:C94($memo.postedTotal; 2)
	End case

	// the applications of the memo to invoices (the old legacy rows have no UUID_JobInvoice)
Function applicationsOf($memoUUID : Text)->$items : cs:C1710.CMItemSelection
	// "UUID_JobInvoice # :2" with the empty UUID returns nothing (4D treats "0"*32 as null for a UUID
	// link): take the memo's rows, then remove those with no invoice
	var $all : cs:C1710.CMItemSelection
	$all:=ds:C1482.CMItem.query("UUID_CreditMemo = :1"; $memoUUID)
	$items:=$all.minus($all.query("UUID_JobInvoice = :1 OR UUID_JobInvoice = null"; This:C1470._noUUID))

	// the applications made from the memo itself (not by a payment's Credits grid)
Function ownApplicationsOf($memoUUID : Text)->$items : cs:C1710.CMItemSelection
	$items:=This:C1470.applicationsOf($memoUUID)
	$items:=$items.minus(This:C1470._byPayment($items))

	// the applications a payment made with credit memos ($paymentUUID)
Function paymentApplicationsOf($paymentUUID : Text)->$items : cs:C1710.CMItemSelection
	$items:=ds:C1482.CMItem.query("moreData.paymentUUID = :1"; $paymentUUID)

	// what payments applied of the memo ($excludePaymentUUID: but that payment)
Function appliedByPayments($memoUUID : Text; $excludePaymentUUID : Text)->$amount : Real
	var $items : cs:C1710.CMItemSelection
	$items:=This:C1470._byPayment(This:C1470.applicationsOf($memoUUID))
	If ($excludePaymentUUID#"")
		$items:=$items.minus(This:C1470.paymentApplicationsOf($excludePaymentUUID))
	End if
	$amount:=Round:C94($items.sum("amount"); 2)

	// what is applied to invoices
Function appliedAmount($memo : cs:C1710.CreditMemoEntity)->$amount : Real
	If ($memo=Null:C1517) || ($memo.status="Void")
		return
	End if
	$amount:=Round:C94(This:C1470.applicationsOf($memo.UUID).sum("amount"); 2)

	// the credit left on the memo, not applied to an invoice yet nor given back by a refund check
	// (Phase 2, ga_payables)
Function creditLeft($memo : cs:C1710.CreditMemoEntity)->$left : Real
	If ($memo=Null:C1517) || ($memo.status="Void")
		return
	End if
	$left:=Round:C94(This:C1470.startingCredit($memo)-This:C1470.appliedAmount($memo)-cs:C1710.ga_payables.me.refundedOnMemo($memo.UUID; !00-00-00!); 2)

	// the applications of posted (or legacy) memos to one invoice ($excludeMemoUUID: but the
	// memo's own ones; $excludePaymentUUID: but the ones that payment made)
Function appliedToInvoice($invoiceUUID : Text; $excludeMemoUUID : Text; $excludePaymentUUID : Text)->$items : cs:C1710.CMItemSelection
	$items:=ds:C1482.CMItem.query("UUID_JobInvoice = :1 AND creditMemo.status = :2"; $invoiceUUID; "Posted")
	If ($excludeMemoUUID#"")
		$items:=$items.minus(This:C1470.ownApplicationsOf($excludeMemoUUID))
	End if
	If ($excludePaymentUUID#"")
		$items:=$items.minus(This:C1470.paymentApplicationsOf($excludePaymentUUID))
	End if

	// the credit memo credit a customer has, not used yet ($excludeMemoUUID: but that memo)
Function customerMemoCredit($customerUUID : Text; $excludeMemoUUID : Text)->$credit : Real
	var $memo : cs:C1710.CreditMemoEntity
	For each ($memo; This:C1470.openMemosOf($customerUUID; $excludeMemoUUID))
		$credit:=$credit+This:C1470.creditLeft($memo)
	End for each
	$credit:=Round:C94($credit; 2)

	// the memos of the customer with credit left, oldest first
Function openMemosOf($customerUUID : Text; $excludeMemoUUID : Text)->$memos : Collection
	var $memo : cs:C1710.CreditMemoEntity
	var $all : cs:C1710.CreditMemoSelection
	$memos:=New collection:C1472
	$all:=ds:C1482.CreditMemo.query("UUID_Customer = :1 AND status = :2"; $customerUUID; "Posted").orderBy("cmStmp asc, cmNum asc")
	For each ($memo; $all)
		If ($memo.UUID=$excludeMemoUUID)
			continue
		End if
		If (This:C1470.creditLeft($memo)>0)
			$memos.push($memo)
		End if
	End for each


	// MARK: - Lines

	// The lines of an invoice, to credit them: its lots (or order items, or PO items), the misc
	// charges and the freight. Tax is not a line: see taxOf. When the lines found do not add up
	// to what the invoice billed (an invoice whose detail was changed by hand), one line with the
	// work billed replaces them, so the memo never gives back more than the invoice.
Function linesFromInvoice($invoice : cs:C1710.JobInvoiceEntity)->$lines : Collection
	var $job : cs:C1710.JobEntity
	var $amounts : Object
	var $work; $found : Real
	var $one : Object
	var $e : 4D:C1709.Entity

	$lines:=New collection:C1472
	If ($invoice=Null:C1517)
		return
	End if
	$amounts:=cs:C1710.ga_invoicePosting.me.amounts($invoice)
	$job:=$invoice.job
	If ($job=Null:C1517)
		// an invoice imported from legacy without its job: one line
		$lines.push(This:C1470.newLine("work"; "Invoice "+$invoice.invoiceNumber; 1; $amounts.income; False:C215))
		return
	End if
	$work:=Round:C94($amounts.income-$job.miscCharges; 2)

	Case of
		: ($invoice.poBasedCharges#0)
			For each ($e; ds:C1482.PurchaseOrderLine.query("UUID_Job = :1"; $job.UUID))
				$one:=This:C1470.newLine("work"; String:C10($e.description); $e.qtyOrdered; $e.unitPrice; $e.taxable)
				$one.amount:=Round:C94($e.total-$e.saleTax; 2)
				$one.source:=New object:C1471("dataclass"; "PurchaseOrderLine"; "UUID"; $e.UUID; "itemNum"; $e.itemNum)
				$lines.push($one)
			End for each
		: ($job.lineItem)
			For each ($e; $job.lineItems)
				$one:=This:C1470.newLine("work"; String:C10($e.description); $e.quantity; $e.unitPrice; $e.taxable)
				$one.amount:=Round:C94($e.lineTotal; 2)
				$one.source:=New object:C1471("dataclass"; "JobLineItem"; "UUID"; $e.UUID)
				$lines.push($one)
			End for each
		Else
			For each ($e; $job.lots.orderBy("number asc"))
				If ($e.totalCharge=0)
					continue
				End if
				$one:=This:C1470.newLine("work"; "Lot "+String:C10($e.lotNumber)+" - "+String:C10($e.device); Num:C11($e.progressive); $e.unitCost; $job.taxable)
				$one.amount:=Round:C94($e.totalCharge; 2)
				If ($one.quantity=0)
					$one.quantity:=1
					$one.unitPrice:=$one.amount
				End if
				$one.source:=New object:C1471("dataclass"; "Lot"; "UUID"; $e.UUID; "lotNumber"; $e.lotNumber)
				$lines.push($one)
			End for each
	End case
	$found:=Round:C94($lines.sum("amount"); 2)
	If ($found#$work)
		$lines:=New collection:C1472
		If ($work#0)
			$lines.push(This:C1470.newLine("work"; "Work billed on invoice "+$invoice.invoiceNumber+" (job "+String:C10($job.jobNumber)+")"; 1; $work; $job.taxable))
		End if
	End if
	If ($job.miscCharges#0)
		$lines.push(This:C1470.newLine("misc"; (String:C10($job.miscNote)="") ? "Miscellaneous charges" : $job.miscNote; 1; Round:C94($job.miscCharges; 2); $job.taxable))
	End if
	If ($amounts.freight#0)
		$lines.push(This:C1470.newLine("freight"; "Freight"; 1; $amounts.freight; False:C215))
	End if

Function newLine($kind : Text; $description : Text; $quantity : Real; $unitPrice : Real; $taxable : Boolean)->$line : Object
	$line:=New object:C1471("UUID"; ""; "kind"; $kind; "description"; $description; "quantity"; $quantity; "unitPrice"; Round:C94($unitPrice; 4); \
		"amount"; Round:C94($quantity*$unitPrice; 2); "taxable"; $taxable; "UUID_GLAccount"; This:C1470._noUUID; "source"; Null:C1517)

	// the saved lines of the memo, as rows
Function linesOf($memo : cs:C1710.CreditMemoEntity)->$lines : Collection
	var $e : cs:C1710.CreditMemoLineEntity
	$lines:=New collection:C1472
	If ($memo=Null:C1517) || cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID))
		return
	End if
	For each ($e; ds:C1482.CreditMemoLine.query("UUID_CreditMemo = :1"; $memo.UUID).orderBy("lineNum asc"))
		$lines.push(New object:C1471("UUID"; $e.UUID; "kind"; $e.kind; "description"; $e.description; "quantity"; $e.quantity; "unitPrice"; $e.unitPrice; \
			"amount"; $e.amount; "taxable"; $e.taxable; "UUID_GLAccount"; $e.UUID_GLAccount; "source"; ($e.moreData=Null:C1517) ? Null:C1517 : $e.moreData.source))
	End for each

	// the tax rate of the memo (%): the invoice's job rate, kept in moreData.taxRate
Function taxRateOf($memo : cs:C1710.CreditMemoEntity)->$rate : Real
	If ($memo.moreData#Null:C1517)
		$rate:=Num:C11($memo.moreData.taxRate)
	End if

	// the tax given back for the lines: the rate on the taxable lines, never more than the tax
	// the invoice had (legacy rule: the tax credited never goes above the original tax)
Function taxOf($memo : cs:C1710.CreditMemoEntity; $lines : Collection)->$tax : Real
	var $invoice : cs:C1710.JobInvoiceEntity
	var $max : Real
	$tax:=Round:C94($lines.query("taxable = :1"; True:C214).sum("amount")*This:C1470.taxRateOf($memo)/100; 2)
	$invoice:=$memo.invoice
	If ($invoice#Null:C1517)
		$max:=cs:C1710.ga_invoicePosting.me.amounts($invoice).tax
		If ($tax>$max)
			$tax:=$max
		End if
	End if

	// subtotal (lines), tax and total
Function totals($memo : cs:C1710.CreditMemoEntity; $lines : Collection)->$totals : Object
	$totals:=New object:C1471("subtotal"; Round:C94($lines.sum("amount"); 2); "tax"; Round:C94($memo.salesTax; 2))
	$totals.total:=Round:C94($totals.subtotal+$totals.tax; 2)

	// Fills a new memo from an invoice: customer, division, tax rate, lines. Not saved.
Function fillFromInvoice($memo : cs:C1710.CreditMemoEntity; $invoice : cs:C1710.JobInvoiceEntity)->$lines : Collection
	var $customer : cs:C1710.CustomerEntity
	var $amounts : Object
	$amounts:=cs:C1710.ga_invoicePosting.me.amounts($invoice)
	$customer:=$invoice.customer
	If ($customer=Null:C1517)
		$customer:=cs:C1710.ga_invoicePosting.me.customerOf($invoice)
	End if
	$memo.UUID_Customer:=($customer=Null:C1517) ? This:C1470._noUUID : $customer.UUID
	$memo.UUID_JobInvoice:=$invoice.UUID
	If ($invoice.job#Null:C1517)
		$memo.UUID_Division:=This:C1470._uuidOr($invoice.job.UUID_Division)
	End if
	$memo.moreData:=$memo.moreData || New object:C1471
	$memo.moreData.taxRate:=0
	If ($invoice.job#Null:C1517) && ($invoice.job.taxable) && ($invoice.job.salesTax#Null:C1517)
		$memo.moreData.taxRate:=Num:C11($invoice.job.salesTax.rate)
	End if
	$lines:=This:C1470.linesFromInvoice($invoice)
	$memo.salesTax:=$amounts.tax  // the whole invoice credited: all its tax
	If ($memo.reason="")
		$memo.reason:="Credit on invoice "+$invoice.invoiceNumber
	End if


	// MARK: - Applying to invoices

	// The rows of the "Apply to invoices" tab: the customer's open invoices (as if this memo did
	// not exist) and the ones the memo is applied to. $all False: only the ones it is applied to.
Function rowsToApply($memo : cs:C1710.CreditMemoEntity; $all : Boolean)->$rows : Collection
	var $invoice : cs:C1710.JobInvoiceEntity
	var $item : cs:C1710.CMItemEntity
	var $mine : Object
	var $open : Real
	var $memoUUID : Text

	$rows:=New collection:C1472
	If ($memo=Null:C1517) || cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID_Customer))
		return
	End if
	$memoUUID:=String:C10($memo.UUID)
	$mine:=New object:C1471
	If (Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID($memoUUID)))
		For each ($item; This:C1470.ownApplicationsOf($memoUUID))
			$mine[$item.UUID_JobInvoice]:=Num:C11($mine[$item.UUID_JobInvoice])+$item.amount
		End for each
	End if
	For each ($invoice; cs:C1710.ga_receivables.me.postedInvoicesOf($memo.UUID_Customer))
		$open:=cs:C1710.ga_receivables.me.openBalance($invoice; ""; $memoUUID)
		If ($mine[$invoice.UUID]=Null:C1517) && (($open<=0) || Not:C34($all))
			continue
		End if
		$rows.push(New object:C1471(\
			"UUID_JobInvoice"; $invoice.UUID; \
			"invoiceNumber"; $invoice.invoiceNumber; \
			"invoiceDate"; $invoice.invoiceDate; \
			"dueDate"; $invoice.dueDate; \
			"jobNumber"; ($invoice.job=Null:C1517) ? "" : String:C10($invoice.job.jobNumber); \
			"billed"; ($invoice.isLegacy) ? Round:C94($invoice.total; 2) : Round:C94($invoice.postedTotal; 2); \
			"open"; $open; \
			"apply"; Round:C94(Num:C11($mine[$invoice.UUID]); 2)))
	End for each
	// the invoice the memo was made from first
	If (Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID_JobInvoice))))
		$rows:=$rows.query("UUID_JobInvoice = :1"; $memo.UUID_JobInvoice).combine($rows.query("UUID_JobInvoice # :1"; $memo.UUID_JobInvoice))
	End if

	// Fills "apply" with $amount: the source invoice first, then the oldest due. Returns what is left.
Function autoApply($rows : Collection; $amount : Real)->$left : Real
	var $row : Object
	var $take : Real
	$left:=Round:C94($amount; 2)
	For each ($row; $rows)
		$take:=Round:C94($row.open; 2)
		If ($take>$left)
			$take:=$left
		End if
		If ($take<0)
			$take:=0
		End if
		$row.apply:=$take
		$left:=Round:C94($left-$take; 2)
	End for each


	// MARK: - Checks and saving

	// The problems of the memo with these lines and applications ($result.errors: Save is
	// refused), what only warns, and the figures {subtotal; tax; total; applied; left}.
Function checkMemo($memo : cs:C1710.CreditMemoEntity; $lines : Collection; $rows : Collection)->$result : Object
	var $errors; $warnings : Collection
	var $line; $row; $totals : Object
	var $applied : Real
	var $date : Date
	var $division : Text
	var $old : cs:C1710.CreditMemoEntity
	var $invoice : cs:C1710.JobInvoiceEntity

	$errors:=New collection:C1472
	$warnings:=New collection:C1472
	$lines:=$lines || New collection:C1472
	$rows:=$rows || New collection:C1472
	$division:=This:C1470._uuidOr($memo.UUID_Division)
	$date:=$memo.creditMemoDate

	Case of
		: ($memo.status="Void")
			$errors.push("The credit memo is void.")
		: ($memo.isLegacy)
			$errors.push("A credit memo imported from legacy cannot be changed: only its applications can.")
	End case
	If (cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID_Customer))) || ($memo.customer=Null:C1517)
		$errors.push("Choose the customer.")
	End if
	If ($date=!00-00-00!)
		$errors.push("The credit memo has no date.")
	Else
		If (Not:C34(cs:C1710.ga_ledger.me.isOpen($date))) && Not:C34($memo.isLegacy)
			$errors.push("The books are closed up to "+String:C10(cs:C1710.ga_ledger.me.closingDate())+": a credit memo dated "+String:C10($date)+" cannot be recorded or changed.")
		End if
	End if
	If (Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID))))
		$old:=ds:C1482.CreditMemo.get($memo.UUID)
		If ($old#Null:C1517) && This:C1470.isPosted($old) && Not:C34(cs:C1710.ga_ledger.me.isOpen($old.creditMemoDate))
			$errors.push("This credit memo is dated "+String:C10($old.creditMemoDate)+", in a closed period: it is locked.")
		End if
	End if

	// the lines
	For each ($line; $lines)
		$line.amount:=Round:C94(Num:C11($line.amount); 2)
		If (String:C10($line.description)="") && ($line.amount#0)
			$errors.push("Line "+String:C10($lines.indexOf($line)+1)+" has no description.")
		End if
	End for each
	$totals:=This:C1470.totals($memo; $lines)
	If ($memo.isLegacy)
		$totals.total:=This:C1470.startingCredit($memo)
	Else
		Case of
			: ($totals.total=0)
				$errors.push("The credit memo is 0: add a line (Actions) or type an amount.")
			: ($totals.total<0)
				$errors.push("The credit memo total is negative: a credit memo gives money back. To bill more, make an invoice.")
			: ($totals.tax<0)
				$errors.push("The tax given back is never negative.")
		End case
		If ($totals.tax>0) && ($lines.query("taxable = :1"; True:C214).length=0)
			$warnings.push("Tax is given back but no line is taxable.")
		End if
		$invoice:=$memo.invoice
		If ($invoice#Null:C1517)
			If ($totals.total>Round:C94(This:C1470._billed($invoice); 2))
				$errors.push("The credit memo ("+String:C10($totals.total; This:C1470.money)+") is more than invoice "+$invoice.invoiceNumber+" billed ("+String:C10(This:C1470._billed($invoice); This:C1470.money)+").")
			End if
			If ($totals.tax>cs:C1710.ga_invoicePosting.me.amounts($invoice).tax)
				$errors.push("The tax given back is more than the tax of invoice "+$invoice.invoiceNumber+" ("+String:C10(cs:C1710.ga_invoicePosting.me.amounts($invoice).tax; This:C1470.money)+").")
			End if
		End if
	End if

	// the applications
	For each ($row; $rows)
		$row.apply:=Round:C94(Num:C11($row.apply); 2)
		Case of
			: ($row.apply<0)
				$errors.push("Invoice "+String:C10($row.invoiceNumber)+": the amount applied is never negative.")
			: (Round:C94($row.apply-$row.open; 2)>0)
				$errors.push("Invoice "+String:C10($row.invoiceNumber)+": "+String:C10($row.apply; This:C1470.money)+" applied, but only "+String:C10($row.open; This:C1470.money)+" is open.")
		End case
		$applied:=$applied+$row.apply
	End for each
	// what payments already used of the memo (Credits grid) counts too
	If (Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID))))
		$applied:=$applied+This:C1470.appliedByPayments($memo.UUID; "")
	End if
	$applied:=Round:C94($applied; 2)
	If ($applied>$totals.total)
		$errors.push("The invoices get "+String:C10($applied; This:C1470.money)+" (payments included) but the credit memo is "+String:C10($totals.total; This:C1470.money)+".")
	End if
	If ($applied<$totals.total) && ($totals.total>0)
		$warnings.push(String:C10($totals.total-$applied; This:C1470.money)+" is applied to no invoice: it stays a credit of the customer.")
	End if

	// the accounts
	If (Not:C34($memo.isLegacy))
		If (cs:C1710.ga_ledger.me.defaultAccount("DefaultA/R"; $division)=Null:C1517)
			$errors.push("No account has the role Accounts receivable (Chart of Accounts).")
		End if
		If ($lines.query("kind # :1 AND amount # :2"; "freight"; 0).length>0) && (cs:C1710.ga_ledger.me.defaultAccount("DefaultCreditMemos"; $division)=Null:C1517)
			$errors.push("No account has the role Credit memos (Chart of Accounts: create e.g. \"Sales Returns and Allowances\", type Income, and give it that role).")
		End if
		If ($totals.tax#0) && (cs:C1710.ga_ledger.me.defaultAccount("DefaultSalesTaxPayable"; $division)=Null:C1517)
			$errors.push("No account has the role Sales tax payable (Chart of Accounts).")
		End if
	End if

	$result:=New object:C1471("success"; $errors.length=0; "errors"; $errors; "warnings"; $warnings; \
		"subtotal"; $totals.subtotal; "tax"; $totals.tax; "total"; $totals.total; "applied"; $applied; "left"; Round:C94($totals.total-$applied; 2))

	// Writes the memo (number, totals, status), its lines and its applications, then its entry
	// and the PO. Call it inside a transaction (the panel's, or your own), after checkMemo.
	// $lines Null: the lines are left as they are (a legacy memo). $result: {success; errors}
Function writeMemo($memo : cs:C1710.CreditMemoEntity; $lines : Collection; $rows : Collection)->$result : Object
	var $line; $row; $save : Object
	var $e : cs:C1710.CreditMemoLineEntity
	var $item : cs:C1710.CMItemEntity
	var $keep : Collection
	var $n : Integer
	var $customer : cs:C1710.CustomerEntity

	$result:=New object:C1471("success"; True:C214; "errors"; New collection:C1472)
	$rows:=$rows || New collection:C1472
	If ($memo.UUID=Null:C1517) || ($memo.UUID="")
		$memo.UUID:=Generate UUID:C1066
	End if
	If ($memo.cmNum=0)
		$memo.cmNum:=This:C1470.nextNumber()
	End if
	If ($lines#Null:C1517)
		$memo.cmTotal:=This:C1470.totals($memo; $lines).total
	End if
	If (Not:C34($memo.isLegacy))
		$memo.status:="Posted"
		$memo.postedTotal:=$memo.cmTotal
		If ($memo.postedStmp=0)
			$memo.postedStmp:=cs:C1710.sfw_stmp.me.now()
			$memo.UUID_PostedBy:=cs:C1710.ga_ledger.me._currentUserUUID()
		End if
	End if
	If ($memo.enteredBy="")
		$memo.enteredBy:=cs:C1710.sfw_userManager.me.info.name
	End if
	$customer:=$memo.customer
	$save:=$memo.save()
	If (Not:C34($save.success))
		$result.success:=False:C215
		$result.errors.push("The credit memo could not be saved: "+String:C10($save.statusText))
		return
	End if

	// the lines: rewritten in the order of the panel
	If ($lines#Null:C1517)
		$keep:=New collection:C1472
		For each ($line; $lines)
			If (Round:C94(Num:C11($line.amount); 2)=0) && (String:C10($line.description)="")
				continue
			End if
			$e:=Null:C1517
			If (String:C10($line.UUID)#"")
				$e:=ds:C1482.CreditMemoLine.get($line.UUID)
			End if
			If ($e=Null:C1517)
				$e:=ds:C1482.CreditMemoLine.new()
				$e.UUID_CreditMemo:=$memo.UUID
				$e.moreData:=New object:C1471
			End if
			$n:=$n+1
			$e.lineNum:=$n
			$e.kind:=(String:C10($line.kind)="") ? "work" : $line.kind
			$e.description:=String:C10($line.description)
			$e.quantity:=Num:C11($line.quantity)
			$e.unitPrice:=Num:C11($line.unitPrice)
			$e.amount:=Round:C94(Num:C11($line.amount); 2)
			$e.taxable:=Bool:C1537($line.taxable)
			$e.UUID_GLAccount:=This:C1470._lineAccountUUID($memo; $e.kind; String:C10($line.UUID_GLAccount))
			$e.moreData:=$e.moreData || New object:C1471
			$e.moreData.source:=$line.source
			$save:=$e.save()
			If (Not:C34($save.success))
				$result.success:=False:C215
				$result.errors.push("Line "+String:C10($n)+" could not be saved: "+String:C10($save.statusText))
			End if
			$line.UUID:=$e.UUID
			$keep.push($e.UUID)
		End for each
		For each ($e; ds:C1482.CreditMemoLine.query("UUID_CreditMemo = :1"; $memo.UUID))
			If ($keep.indexOf($e.UUID)<0)
				$e.drop()
			End if
		End for each
	End if

	// the applications
	$result:=This:C1470._writeApplications($memo; $rows; $result)
	If (Not:C34($result.success))
		return
	End if

	// the books and the PO
	If (This:C1470.isPosted($memo))
		$result:=cs:C1710.ga_ledger.me.post(This:C1470._spec($memo))
		If ($result.success)
			$result:=This:C1470._creditPO($memo; $memo.cmTotal; $result)
		End if
	End if

	// Saves only the applications of a memo (a legacy memo, or a memo dated in a closed period
	// whose credit left is applied later): no entry, nothing else changes. Own transaction.
Function applyOnly($memo : cs:C1710.CreditMemoEntity; $rows : Collection)->$result : Object
	ds:C1482.startTransaction()
	$result:=This:C1470._writeApplications($memo; $rows; New object:C1471("success"; True:C214; "errors"; New collection:C1472))
	If ($result.success)
		ds:C1482.validateTransaction()
	Else
		ds:C1482.cancelTransaction()
	End if

	// the problems of the applications alone (applyOnly)
Function checkApplications($memo : cs:C1710.CreditMemoEntity; $rows : Collection)->$errors : Collection
	var $row : Object
	var $applied : Real
	$errors:=New collection:C1472
	If ($memo.status#"Posted")
		$errors.push("Only a saved credit memo can be applied.")
		return
	End if
	For each ($row; $rows)
		$row.apply:=Round:C94(Num:C11($row.apply); 2)
		Case of
			: ($row.apply<0)
				$errors.push("Invoice "+String:C10($row.invoiceNumber)+": the amount applied is never negative.")
			: (Round:C94($row.apply-$row.open; 2)>0)
				$errors.push("Invoice "+String:C10($row.invoiceNumber)+": "+String:C10($row.apply; This:C1470.money)+" applied, but only "+String:C10($row.open; This:C1470.money)+" is open.")
		End case
		$applied:=$applied+$row.apply
	End for each
	$applied:=$applied+This:C1470.appliedByPayments($memo.UUID; "")
	If (Round:C94($applied; 2)>This:C1470.startingCredit($memo))
		$errors.push("The invoices get "+String:C10($applied; This:C1470.money)+" but the credit memo gives "+String:C10(This:C1470.startingCredit($memo); This:C1470.money)+".")
	End if

	// the next free credit memo number (the legacy numbers are imported: never reuse one)
Function nextNumber()->$number : Integer
	var $counter : cs:C1710.sfw_CounterEntity
	$number:=ds:C1482.sfw_Counter.getNextValue("CreditMemo")
	If (ds:C1482.CreditMemo.query("cmNum = :1"; $number).length>0)
		// the counter is behind the imported legacy numbers: it jumps after the highest one (as
		// _fix_sequences does for the quote and lead counters)
		$number:=Num:C11(ds:C1482.CreditMemo.all().max("cmNum"))+1
		$counter:=ds:C1482.sfw_Counter.query("ident = :1"; "CreditMemo").first()
		If ($counter#Null:C1517)
			$counter.currentValue:=$number
			$counter.save()
		End if
	End if


	// MARK: - Void

	// Voids a saved memo in its own transaction: the entry is voided, its applications no longer
	// count (the invoices are open again), the PO is billed again. Refused in a closed period and
	// for a legacy memo.
Function voidMemo($memo : cs:C1710.CreditMemoEntity)->$result : Object
	var $res; $save : Object
	$result:=New object:C1471("success"; False:C215; "errors"; This:C1470.checkVoid($memo))
	If ($result.errors.length>0)
		return
	End if
	ds:C1482.startTransaction()
	$res:=cs:C1710.ga_ledger.me.unpost("CreditMemo"; $memo.UUID)
	If ($res.success)
		$res:=This:C1470._creditPO($memo; 0; $res)
	End if
	If ($res.success)
		$memo.status:="Void"
		$save:=$memo.save()
		If (Not:C34($save.success))
			$res.success:=False:C215
			$res.errors.push("The credit memo could not be saved: "+String:C10($save.statusText))
		Else
			cs:C1710.ga_customerTransactions.me.refreshMemo($memo.UUID)  // Sales / Received Transactions
		End if
	End if
	If (Not:C34($res.success))
		ds:C1482.cancelTransaction()
		$memo.reload()
		$result.errors:=$res.errors
		return
	End if
	ds:C1482.validateTransaction()
	$result.success:=True:C214

Function checkVoid($memo : cs:C1710.CreditMemoEntity)->$errors : Collection
	$errors:=New collection:C1472
	Case of
		: ($memo=Null:C1517)
			$errors.push("No credit memo.")
		: ($memo.status="Void")
			$errors.push("The credit memo is already void.")
		: ($memo.isLegacy)
			$errors.push("A credit memo imported from legacy is in the opening balance: correct it with a journal entry.")
		: ($memo.status#"Posted")
			$errors.push("The credit memo is not saved.")
		: (Not:C34(cs:C1710.ga_ledger.me.isOpen($memo.creditMemoDate)))
			$errors.push("The credit memo is dated "+String:C10($memo.creditMemoDate)+", in a closed period (books closed up to "+String:C10(cs:C1710.ga_ledger.me.closingDate())+").")
		: (This:C1470.appliedByPayments($memo.UUID; "")>0)
			$errors.push("Payments used this credit memo (Receive payment, Credits): void "+This:C1470._paymentsUsing($memo.UUID)+" first.")
		: (cs:C1710.ga_payables.me.refundedOnMemo($memo.UUID; !00-00-00!)>0)
			$errors.push("The credit of this memo was given back to the customer by a refund check: void the refund first (Accounting > Check register).")
	End case


	// MARK: - Private

	// "payment #12, #15": the posted payments that used the memo
Function _paymentsUsing($memoUUID : Text)->$text : Text
	var $item : cs:C1710.CMItemEntity
	var $payment : cs:C1710.CustomerPaymentEntity
	var $numbers : Collection
	$numbers:=New collection:C1472
	For each ($item; This:C1470._byPayment(This:C1470.applicationsOf($memoUUID)))
		$payment:=ds:C1482.CustomerPayment.get(String:C10($item.moreData.paymentUUID))
		If ($payment#Null:C1517) && ($numbers.indexOf("#"+String:C10($payment.number))<0)
			$numbers.push("#"+String:C10($payment.number))
		End if
	End for each
	$text:="payment"+(($numbers.length>1) ? "s " : " ")+$numbers.join(", ")

	// what the invoice billed (posted total, or the legacy total)
Function _billed($invoice : cs:C1710.JobInvoiceEntity)->$amount : Real
	$amount:=($invoice.isLegacy) ? $invoice.total : $invoice.postedTotal
	If ($amount=0)
		$amount:=$invoice.total
	End if

	// the account of a line: the one chosen, else freight to Freight billed (else Credit memos),
	// the rest to Credit memos
Function _lineAccountUUID($memo : cs:C1710.CreditMemoEntity; $kind : Text; $chosen : Text)->$uuid : Text
	var $account : cs:C1710.GLAccountEntity
	var $division : Text
	If (Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID($chosen)))
		$uuid:=$chosen
		return
	End if
	$division:=This:C1470._uuidOr($memo.UUID_Division)
	If ($kind="freight")
		$account:=cs:C1710.ga_ledger.me.defaultAccount("DefaultFreightIncome"; $division)
	End if
	If ($account=Null:C1517)
		$account:=cs:C1710.ga_ledger.me.defaultAccount("DefaultCreditMemos"; $division)
	End if
	$uuid:=($account=Null:C1517) ? This:C1470._noUUID : $account.UUID

	// (re)writes the CMItem rows of the memo from the rows (rows of 0 are not kept)
Function _writeApplications($memo : cs:C1710.CreditMemoEntity; $rows : Collection; $result : Object)->$out : Object
	var $row; $save : Object
	var $item : cs:C1710.CMItemEntity
	var $existing : cs:C1710.CMItemSelection
	var $old : Object
	var $invoice : cs:C1710.JobInvoiceEntity
	var $rate : Real
	var $invoiceUUID : Text

	$out:=$result
	$existing:=This:C1470.ownApplicationsOf($memo.UUID)  // what payments applied stays
	$old:=New object:C1471
	For each ($item; $existing)
		$old[$item.UUID_JobInvoice]:=$item.appliedStmp
	End for each
	If ($existing.length>0)
		$existing.drop()
	End if
	// the tax part of each application, in the proportion of the memo (legacy SalesTaxPortion)
	$rate:=($memo.cmTotal=0) ? 0 : Round:C94($memo.salesTax; 2)/$memo.cmTotal
	For each ($row; $rows)
		If (Round:C94(Num:C11($row.apply); 2)=0)
			continue
		End if
		$invoice:=ds:C1482.JobInvoice.get($row.UUID_JobInvoice)
		$item:=ds:C1482.CMItem.new()
		$item.UUID_CreditMemo:=$memo.UUID
		$item.UUID_JobInvoice:=$row.UUID_JobInvoice
		$item.UUID_Invoice:=This:C1470._noUUID
		$item.UUID_Customer:=This:C1470._uuidOr($memo.UUID_Customer)
		$item.amount:=Round:C94(Num:C11($row.apply); 2)
		$item.salesTaxPortion:=Round:C94($item.amount*$rate; 2)
		$item.currency:=(($invoice#Null:C1517) && ($invoice.job#Null:C1517)) ? String:C10($invoice.job.currency) : ""
		$item.appliedStmp:=($old[$row.UUID_JobInvoice]=Null:C1517) ? cs:C1710.sfw_stmp.me.now() : $old[$row.UUID_JobInvoice]
		$item.moreData:=New object:C1471
		$save:=$item.save()
		If (Not:C34($save.success))
			$out.success:=False:C215
			$out.errors.push("Invoice "+String:C10($row.invoiceNumber)+": the application could not be saved: "+String:C10($save.statusText))
		End if
	End for each
	// the rows of Sales / Received Transactions: the memo, the invoices it is applied to, and
	// those it no longer is
	cs:C1710.ga_customerTransactions.me.refreshMemo($memo.UUID)
	For each ($invoiceUUID; OB Keys:C1719($old))
		cs:C1710.ga_customerTransactions.me.refreshInvoice($invoiceUUID)
	End for each

	// the customer PO of the source invoice gets $target back (what it already got is in
	// moreData.poCredited): legacy SubrAdjustPO "PostCreditMemo"
Function _creditPO($memo : cs:C1710.CreditMemoEntity; $target : Real; $result : Object)->$out : Object
	var $po : cs:C1710.PurchaseOrderEntity
	var $invoice : cs:C1710.JobInvoiceEntity
	var $delta : Real
	var $save : Object
	$out:=$result
	$invoice:=$memo.invoice
	If ($invoice=Null:C1517) || ($invoice.job=Null:C1517)
		return
	End if
	If ($invoice.isLegacy) || Not:C34(cs:C1710.ga_invoicePosting.me.isPosted($invoice))
		return  // the PO of an invoice posted in legacy is not followed here
	End if
	$po:=$invoice.job.purchaseOrder
	If ($po=Null:C1517)
		return
	End if
	$memo.moreData:=$memo.moreData || New object:C1471
	$delta:=Round:C94($target-Num:C11($memo.moreData.poCredited); 2)
	If ($delta=0)
		return
	End if
	$po.amountBilled:=Round:C94($po.amountBilled-$delta; 2)
	$save:=$po.save()
	If (Not:C34($save.success))
		$out.success:=False:C215
		$out.errors.push("PO "+String:C10($po.poNumber)+" could not be saved: "+String:C10($save.statusText))
		return
	End if
	$memo.moreData.poCredited:=Round:C94($target; 2)
	$memo.moreData.poUUID:=$po.UUID
	$save:=$memo.save()
	If (Not:C34($save.success))
		$out.success:=False:C215
		$out.errors.push("The credit memo could not be saved: "+String:C10($save.statusText))
	End if

	// the ga_ledger.post spec of a saved memo (lines read from the database)
Function _spec($memo : cs:C1710.CreditMemoEntity)->$spec : Object
	var $lines : Collection
	var $division; $customerUUID; $text; $accountUUID : Text
	var $byAccount : Object
	var $e : cs:C1710.CreditMemoLineEntity
	var $line : Object
	var $swap : Real
	var $account : cs:C1710.GLAccountEntity

	$division:=This:C1470._uuidOr($memo.UUID_Division)
	$customerUUID:=$memo.UUID_Customer
	$text:="Credit memo #"+String:C10($memo.cmNum)+(($memo.customer=Null:C1517) ? "" : " - "+$memo.customer.name)+(($memo.invoice=Null:C1517) ? "" : " - invoice "+$memo.invoice.invoiceNumber)

	// one debit per account (Credit memos, Freight billed...)
	$byAccount:=New object:C1471
	For each ($e; ds:C1482.CreditMemoLine.query("UUID_CreditMemo = :1"; $memo.UUID))
		$accountUUID:=$e.UUID_GLAccount
		If (cs:C1710.sfw_string.me.isAnEmptyUUID($accountUUID))
			$accountUUID:=This:C1470._lineAccountUUID($memo; $e.kind; "")
		End if
		$byAccount[$accountUUID]:=Num:C11($byAccount[$accountUUID])+$e.amount
	End for each
	$lines:=New collection:C1472
	For each ($accountUUID; $byAccount)
		If (Round:C94($byAccount[$accountUUID]; 2)#0)
			$account:=ds:C1482.GLAccount.get($accountUUID)
			$lines.push(New object:C1471("UUID_GLAccount"; $accountUUID; "debit"; Round:C94($byAccount[$accountUUID]; 2); "credit"; 0; \
				"memo"; ($account=Null:C1517) ? "Given back" : $account.label+" given back"; "UUID_Customer"; $customerUUID))
		End if
	End for each
	If (Round:C94($memo.salesTax; 2)#0)
		$lines.push(New object:C1471("UUID_GLAccount"; cs:C1710.ga_ledger.me.defaultAccount("DefaultSalesTaxPayable"; $division).UUID; "debit"; Round:C94($memo.salesTax; 2); "credit"; 0; \
			"memo"; "Sales tax given back"; "UUID_Customer"; $customerUUID))
	End if
	$lines.push(New object:C1471("UUID_GLAccount"; cs:C1710.ga_ledger.me.defaultAccount("DefaultA/R"; $division).UUID; "debit"; 0; "credit"; Round:C94($memo.cmTotal; 2); \
		"memo"; $text; "UUID_Customer"; $customerUUID))
	// a negative line (a correction inside the memo) goes in the other column
	For each ($line; $lines)
		If ($line.debit<0) || ($line.credit<0)
			$swap:=-$line.debit
			$line.debit:=-$line.credit
			$line.credit:=$swap
		End if
	End for each
	$spec:=New object:C1471("type"; "CreditMemo"; "sourceDataclass"; "CreditMemo"; "sourceUUID"; $memo.UUID; \
		"date"; This:C1470.accountingDate($memo); "memo"; $text+(($memo.reason="") ? "" : " - "+$memo.reason); "divisionUUID"; $division; "lines"; $lines)

	// the items of $items made by a payment (moreData.paymentUUID)
Function _byPayment($items : cs:C1710.CMItemSelection)->$made : cs:C1710.CMItemSelection
	var $item : cs:C1710.CMItemEntity
	$made:=ds:C1482.CMItem.newSelection()
	For each ($item; $items)
		If ($item.moreData#Null:C1517) && (String:C10($item.moreData.paymentUUID)#"")
			$made.add($item)
		End if
	End for each

Function _uuidOr($value : Variant)->$uuid : Text
	$uuid:=String:C10($value)
	If (cs:C1710.sfw_string.me.isAnEmptyUUID($uuid))
		$uuid:=This:C1470._noUUID
	End if
