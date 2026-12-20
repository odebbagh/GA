// ga_debitMemos: customer debit memos (job 1i).
//
// For someone new to accounting:
// - A credit memo says "the customer owes us 200 less". A DEBIT MEMO says the opposite: "the
//   customer owes us 500 MORE". It is used when something was forgotten on an invoice (extra
//   testing, a rush fee, freight not billed), for a price correction upward, or for a returned
//   check fee. It is a small extra invoice.
// - Its entry (ga_ledger.post, type "DebitMemo", dated the memo date):
//     Dr  Accounts receivable (customer on the line) ..... the total: the customer owes more
//     Cr  the account of each line (Sales by default) .... what is billed
//     Cr  Sales tax payable ............................... the tax billed (owed to the state)
// - A debit memo MADE FROM AN INVOICE is added to that invoice: the invoice's open balance goes up
//   by the memo total (ga_receivables.openBalance), so it is collected with the invoice, and the
//   customer PO of the invoice is billed the same amount (moreData.poBilled), as an invoice.
//   In Sales / Received Transactions such a memo shows "Applied", with nothing open of its own.
// - A STAND-ALONE debit memo (no invoice) is its own open item: the customer owes its total until
//   a payment collects it (the Debits grid of Receive payment, job 1h: collectedAmount).
//
// The life of a memo (DebitMemo.status): "" while new, "Posted" once saved (saved = posted; the
// entry is rewritten on each Save while its date is after the closing date), "Void" (the entry
// is voided, the invoice and the PO go back).
//
// A line row (panel and services): {UUID; description; quantity; unitPrice; amount; taxable;
// UUID_GLAccount; accountText}
singleton Class constructor
	This:C1470._noUUID:="0"*32
	This:C1470.money:="###,###,##0.00"


	// MARK: - State

Function isPosted($memo : cs:C1710.DebitMemoEntity)->$posted : Boolean
	$posted:=($memo#Null:C1517) && ($memo.status="Posted")

	// New, Posted, Applied (added to an invoice, or collected), Partially paid, Void
Function stateText($memo : cs:C1710.DebitMemoEntity)->$text : Text
	var $open : Real
	Case of
		: ($memo=Null:C1517)
		: ($memo.status="Void")
			$text:="Void"
		: ($memo.status="Posted")
			$open:=This:C1470.openAmount($memo)
			Case of
				: ($open<=0)
					$text:="Applied"
				: ($open<Round:C94($memo.postedTotal; 2))
					$text:="Partially paid"
				Else
					$text:="Open"
			End case
		Else
			$text:="New"
	End case

	// the date it is in the books on
Function accountingDate($memo : cs:C1710.DebitMemoEntity)->$date : Date
	$date:=$memo.debitMemoDate
	If ($date=!00-00-00!)
		$date:=Current date:C33
	End if

Function hasInvoice($memo : cs:C1710.DebitMemoEntity)->$has : Boolean
	$has:=($memo#Null:C1517) && Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID_JobInvoice)))

	// what posted payments collected on a stand-alone memo (the Debits grid of Receive payment:
	// CustomerPaymentLine.UUID_DebitMemo); $asOf: only payments dated on or before it;
	// $excludePaymentUUID: but that payment
Function collectedAmount($memo : cs:C1710.DebitMemoEntity; $asOf : Date; $excludePaymentUUID : Text)->$amount : Real
	var $lines : cs:C1710.CustomerPaymentLineSelection
	If ($memo=Null:C1517)
		return
	End if
	$lines:=ds:C1482.CustomerPaymentLine.query("UUID_DebitMemo = :1 AND payment.status = :2"; $memo.UUID; "Posted")
	If ($asOf#!00-00-00!)
		$lines:=$lines.query("payment.paymentStmp <= :1"; cs:C1710.sfw_stmp.me.build($asOf; ?23:59:59?))
	End if
	If ($excludePaymentUUID#"")
		$lines:=$lines.query("UUID_CustomerPayment # :1"; $excludePaymentUUID)
	End if
	$amount:=Round:C94($lines.sum("amountApplied")+$lines.sum("discountTaken"); 2)

	// what is still owed on the memo itself: 0 when it is added to an invoice (the invoice carries
	// it), else its total less what payments collected
Function openAmount($memo : cs:C1710.DebitMemoEntity; $asOf : Date; $excludePaymentUUID : Text)->$open : Real
	If (Not:C34(This:C1470.isPosted($memo))) || This:C1470.hasInvoice($memo)
		return
	End if
	$open:=Round:C94($memo.postedTotal-This:C1470.collectedAmount($memo; $asOf; $excludePaymentUUID); 2)

	// the posted debit memos added to an invoice ($excludeMemoUUID: but that one)
Function addedToInvoice($invoiceUUID : Text; $excludeMemoUUID : Text)->$memos : cs:C1710.DebitMemoSelection
	$memos:=ds:C1482.DebitMemo.query("UUID_JobInvoice = :1 AND status = :2"; $invoiceUUID; "Posted")
	If ($excludeMemoUUID#"")
		$memos:=$memos.query("UUID # :1"; $excludeMemoUUID)
	End if

	// what debit memos added to an invoice
Function debitsOnInvoice($invoiceUUID : Text; $excludeMemoUUID : Text)->$amount : Real
	$amount:=Round:C94(This:C1470.addedToInvoice($invoiceUUID; $excludeMemoUUID).sum("postedTotal"); 2)

	// what the customer owes on its stand-alone debit memos
Function customerOpenDebits($customerUUID : Text)->$amount : Real
	var $memo : cs:C1710.DebitMemoEntity
	For each ($memo; This:C1470.openMemosOf($customerUUID))
		$amount:=$amount+This:C1470.openAmount($memo)
	End for each
	$amount:=Round:C94($amount; 2)

	// the stand-alone memos of the customer still open, oldest first (the Debits grid, job 1h)
Function openMemosOf($customerUUID : Text)->$memos : Collection
	var $memo : cs:C1710.DebitMemoEntity
	$memos:=New collection:C1472
	For each ($memo; ds:C1482.DebitMemo.query("UUID_Customer = :1 AND status = :2"; $customerUUID; "Posted").orderBy("dmStmp asc, dmNum asc"))
		If (This:C1470.openAmount($memo)>0)
			$memos.push($memo)
		End if
	End for each


	// MARK: - Lines

Function newLine($description : Text; $quantity : Real; $unitPrice : Real; $taxable : Boolean; $accountUUID : Text)->$line : Object
	$line:=New object:C1471("UUID"; ""; "description"; $description; "quantity"; $quantity; "unitPrice"; Round:C94($unitPrice; 4); \
		"amount"; Round:C94($quantity*$unitPrice; 2); "taxable"; $taxable; "UUID_GLAccount"; ($accountUUID="") ? This:C1470._noUUID : $accountUUID; "accountText"; "")
	This:C1470.decorate($line)

	// the account label shown in the list
Function decorate($line : Object)
	var $account : cs:C1710.GLAccountEntity
	$account:=Null:C1517
	If (Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($line.UUID_GLAccount))))
		$account:=ds:C1482.GLAccount.get($line.UUID_GLAccount)
	End if
	$line.accountText:=($account=Null:C1517) ? "" : $account.label

	// the saved lines of the memo, as rows
Function linesOf($memo : cs:C1710.DebitMemoEntity)->$lines : Collection
	var $e : cs:C1710.DebitMemoLineEntity
	var $line : Object
	$lines:=New collection:C1472
	If ($memo=Null:C1517) || cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID))
		return
	End if
	For each ($e; ds:C1482.DebitMemoLine.query("UUID_DebitMemo = :1"; $memo.UUID).orderBy("lineNum asc"))
		$line:=New object:C1471("UUID"; $e.UUID; "description"; $e.description; "quantity"; $e.quantity; "unitPrice"; $e.unitPrice; \
			"amount"; $e.amount; "taxable"; $e.taxable; "UUID_GLAccount"; $e.UUID_GLAccount; "accountText"; "")
		This:C1470.decorate($line)
		$lines.push($line)
	End for each

	// the tax rate of the memo (%): the invoice's job rate, kept in moreData.taxRate
Function taxRateOf($memo : cs:C1710.DebitMemoEntity)->$rate : Real
	If ($memo.moreData#Null:C1517)
		$rate:=Num:C11($memo.moreData.taxRate)
	End if

	// the tax billed for the lines: the rate on the taxable lines
Function taxOf($memo : cs:C1710.DebitMemoEntity; $lines : Collection)->$tax : Real
	$tax:=Round:C94($lines.query("taxable = :1"; True:C214).sum("amount")*This:C1470.taxRateOf($memo)/100; 2)

	// subtotal (lines), tax and total
Function totals($memo : cs:C1710.DebitMemoEntity; $lines : Collection)->$totals : Object
	$totals:=New object:C1471("subtotal"; Round:C94($lines.sum("amount"); 2); "tax"; Round:C94($memo.salesTax; 2))
	$totals.total:=Round:C94($totals.subtotal+$totals.tax; 2)

	// Links the memo to an invoice: customer, division, tax rate. When the memo has no line yet,
	// the lines of the invoice are copied with an amount of 0 (as the mockup: the invoice's
	// description, account, qty and rate; type the amount to debit on the lines that need it;
	// lines left at 0 are not kept). $invoice Null: the memo becomes stand-alone. Not saved.
Function linkInvoice($memo : cs:C1710.DebitMemoEntity; $invoice : cs:C1710.JobInvoiceEntity; $lines : Collection)->$lines2 : Collection
	var $customer : cs:C1710.CustomerEntity
	$lines2:=$lines || New collection:C1472
	$memo.moreData:=$memo.moreData || New object:C1471
	If ($invoice=Null:C1517)
		$memo.UUID_JobInvoice:=This:C1470._noUUID
		return
	End if
	$customer:=$invoice.customer
	If ($customer=Null:C1517)
		$customer:=cs:C1710.ga_invoicePosting.me.customerOf($invoice)
	End if
	If ($customer#Null:C1517)
		$memo.UUID_Customer:=$customer.UUID
	End if
	$memo.UUID_JobInvoice:=$invoice.UUID
	$memo.moreData.taxRate:=0
	If ($invoice.job#Null:C1517)
		$memo.UUID_Division:=This:C1470._uuidOr($invoice.job.UUID_Division)
		If ($invoice.job.taxable) && ($invoice.job.salesTax#Null:C1517)
			$memo.moreData.taxRate:=Num:C11($invoice.job.salesTax.rate)
		End if
	End if
	If ($lines2.length=0)
		$lines2:=This:C1470.linesFromInvoice($memo; $invoice)
	End if
	If ($memo.reason="")
		$memo.reason:="Additional charge on invoice "+$invoice.invoiceNumber
	End if
	$memo.salesTax:=This:C1470.taxOf($memo; $lines2)

	// the lines of an invoice (ga_creditMemos.linesFromInvoice: lots, order items or PO items, misc,
	// freight), each on its income account, with nothing debited yet
Function linesFromInvoice($memo : cs:C1710.DebitMemoEntity; $invoice : cs:C1710.JobInvoiceEntity)->$lines : Collection
	var $one; $line : Object
	var $account : cs:C1710.GLAccountEntity
	var $division : Text
	$lines:=New collection:C1472
	$division:=This:C1470._uuidOr($memo.UUID_Division)
	For each ($one; cs:C1710.ga_creditMemos.me.linesFromInvoice($invoice))
		$account:=($one.kind="freight") ? cs:C1710.ga_ledger.me.defaultAccount("DefaultFreightIncome"; $division) : Null:C1517
		$line:=This:C1470.newLine($one.description; $one.quantity; $one.unitPrice; $one.taxable; ($account=Null:C1517) ? This:C1470._defaultLineAccountUUID($memo) : $account.UUID)
		$line.amount:=0
		$lines.push($line)
	End for each
	If ($lines.length=0)
		$lines.push(This:C1470.newLine("Additional charge on invoice "+$invoice.invoiceNumber; 1; 0; $memo.moreData.taxRate#0; This:C1470._defaultLineAccountUUID($memo)))
	End if

	// the invoices a debit memo can be added to: posted here or imported open from legacy, of the
	// customer when one is chosen, newest first
Function invoicesFor($memo : cs:C1710.DebitMemoEntity)->$invoices : cs:C1710.JobInvoiceSelection
	If (cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID_Customer)))
		$invoices:=ds:C1482.JobInvoice.query("status = :1"; "Posted")
	Else
		$invoices:=ds:C1482.JobInvoice.query("status = :1 AND UUID_Customer = :2"; "Posted"; $memo.UUID_Customer)
	End if
	$invoices:=$invoices.orderBy("invoiceStmp desc, invoiceNumber desc")


	// MARK: - Checks and saving

	// The problems of the memo with these lines ($result.errors: Save is refused), what only warns,
	// and the figures {subtotal; tax; total}.
Function checkMemo($memo : cs:C1710.DebitMemoEntity; $lines : Collection)->$result : Object
	var $errors; $warnings : Collection
	var $line; $totals; $po : Object
	var $date : Date
	var $division : Text
	var $old : cs:C1710.DebitMemoEntity
	var $invoice : cs:C1710.JobInvoiceEntity
	var $n : Integer

	$errors:=New collection:C1472
	$warnings:=New collection:C1472
	$lines:=$lines || New collection:C1472
	$division:=This:C1470._uuidOr($memo.UUID_Division)
	$date:=$memo.debitMemoDate

	If ($memo.status="Void")
		$errors.push("The debit memo is void.")
	End if
	If (cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID_Customer))) || ($memo.customer=Null:C1517)
		$errors.push("Choose the customer.")
	End if
	If ($date=!00-00-00!)
		$errors.push("The debit memo has no date.")
	Else
		If (Not:C34(cs:C1710.ga_ledger.me.isOpen($date)))
			$errors.push("The books are closed up to "+String:C10(cs:C1710.ga_ledger.me.closingDate())+": a debit memo dated "+String:C10($date)+" cannot be recorded or changed.")
		End if
	End if
	If (Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID))))
		$old:=ds:C1482.DebitMemo.get($memo.UUID)
		If ($old#Null:C1517) && This:C1470.isPosted($old) && Not:C34(cs:C1710.ga_ledger.me.isOpen($old.debitMemoDate))
			$errors.push("This debit memo is dated "+String:C10($old.debitMemoDate)+", in a closed period: it is locked.")
		End if
		If ($old#Null:C1517) && (This:C1470.collectedAmount($old)>0) && ($memo.UUID_JobInvoice#$old.UUID_JobInvoice)
			$errors.push("A payment already collected part of this debit memo: it cannot be moved to an invoice.")
		End if
	End if

	// the invoice
	$invoice:=$memo.invoice
	If (This:C1470.hasInvoice($memo))
		Case of
			: ($invoice=Null:C1517)
				$errors.push("The invoice of the debit memo no longer exists.")
			: ($invoice.status#"Posted")
				$errors.push("Invoice "+$invoice.invoiceNumber+" is not in the books: a debit memo is added only to a posted invoice.")
			: ($invoice.UUID_Customer#$memo.UUID_Customer) && Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($invoice.UUID_Customer)))
				$errors.push("Invoice "+$invoice.invoiceNumber+" belongs to another customer.")
		End case
	End if

	// the lines
	For each ($line; $lines)
		$n:=$n+1
		$line.amount:=Round:C94(Num:C11($line.amount); 2)
		If (String:C10($line.description)="") && ($line.amount#0)
			$errors.push("Line "+String:C10($n)+" has no description.")
		End if
		If ($line.amount#0) && cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($line.UUID_GLAccount)) && (This:C1470._defaultLineAccountUUID($memo)=This:C1470._noUUID)
			$errors.push("Line "+String:C10($n)+" has no account (and no account has the role Sales in the Chart of Accounts).")
		End if
	End for each
	$totals:=This:C1470.totals($memo; $lines)
	Case of
		: ($totals.total=0)
			$errors.push("The debit memo is 0: add a line (Actions) and type its amount.")
		: ($totals.total<0)
			$errors.push("The debit memo total is negative: a debit memo bills more. To give money back, make a credit memo.")
		: ($totals.tax<0)
			$errors.push("The tax billed is never negative.")
		: ($old#Null:C1517) && (This:C1470.collectedAmount($old)>$totals.total)
			$errors.push("Payments already collected "+String:C10(This:C1470.collectedAmount($old); "###,###,##0.00")+" of this debit memo: its total cannot be less.")
	End case
	If ($totals.tax>0) && ($lines.query("taxable = :1 AND amount # :2"; True:C214; 0).length=0)
		$warnings.push("Tax is billed but no line is taxable.")
	End if
	If ($lines.query("amount = :1"; 0).length>0) && ($totals.total>0)
		$warnings.push("Lines with an amount of 0 are not kept when you save.")
	End if

	// the customer PO of the invoice: as an invoice, never billed over its amount
	If ($invoice#Null:C1517) && ($totals.total>0)
		$po:=This:C1470._poCheck($memo; $invoice; $totals)
		$errors.combine($po.errors)
		$warnings.combine($po.warnings)
	End if
	If (Not:C34(This:C1470.hasInvoice($memo))) && ($totals.total>0)
		$warnings.push("No invoice: the debit memo is its own open item, collected with Receive payment.")
	End if

	// the accounts
	If (cs:C1710.ga_ledger.me.defaultAccount("DefaultA/R"; $division)=Null:C1517)
		$errors.push("No account has the role Accounts receivable (Chart of Accounts).")
	End if
	If ($totals.tax#0) && (cs:C1710.ga_ledger.me.defaultAccount("DefaultSalesTaxPayable"; $division)=Null:C1517)
		$errors.push("No account has the role Sales tax payable (Chart of Accounts).")
	End if

	$result:=New object:C1471("success"; $errors.length=0; "errors"; $errors; "warnings"; $warnings; \
		"subtotal"; $totals.subtotal; "tax"; $totals.tax; "total"; $totals.total)

	// Writes the memo (number, totals, status) and its lines, then its entry, the PO and the rows
	// of Sales / Received Transactions. Call it inside a transaction (the panel's, or your own),
	// after checkMemo. $previousInvoiceUUID: the invoice it was added to before this save.
Function writeMemo($memo : cs:C1710.DebitMemoEntity; $lines : Collection; $previousInvoiceUUID : Text)->$result : Object
	var $line; $save : Object
	var $e : cs:C1710.DebitMemoLineEntity
	var $keep : Collection
	var $n : Integer

	$result:=New object:C1471("success"; True:C214; "errors"; New collection:C1472)
	$lines:=$lines || New collection:C1472
	If ($memo.dmNum=0)
		$memo.dmNum:=This:C1470.nextNumber()
	End if
	$memo.dmTotal:=This:C1470.totals($memo; $lines).total
	$memo.status:="Posted"
	$memo.postedTotal:=$memo.dmTotal
	If ($memo.postedStmp=0)
		$memo.postedStmp:=cs:C1710.sfw_stmp.me.now()
		$memo.UUID_PostedBy:=cs:C1710.ga_ledger.me._currentUserUUID()
	End if
	If ($memo.enteredBy="")
		$memo.enteredBy:=cs:C1710.sfw_userManager.me.info.name
	End if
	$save:=$memo.save()
	If (Not:C34($save.success))
		$result.success:=False:C215
		$result.errors.push("The debit memo could not be saved: "+String:C10($save.statusText))
		return
	End if

	// the lines: rewritten in the order of the panel
	$keep:=New collection:C1472
	For each ($line; $lines)
		If (Round:C94(Num:C11($line.amount); 2)=0)
			continue  // a line of 0 (an invoice line copied and not debited) is not kept
		End if
		$e:=Null:C1517
		If (String:C10($line.UUID)#"")
			$e:=ds:C1482.DebitMemoLine.get($line.UUID)
		End if
		If ($e=Null:C1517)
			$e:=ds:C1482.DebitMemoLine.new()
			$e.UUID_DebitMemo:=$memo.UUID
			$e.moreData:=New object:C1471
		End if
		$n:=$n+1
		$e.lineNum:=$n
		$e.description:=String:C10($line.description)
		$e.quantity:=Num:C11($line.quantity)
		$e.unitPrice:=Num:C11($line.unitPrice)
		$e.amount:=Round:C94(Num:C11($line.amount); 2)
		$e.taxable:=Bool:C1537($line.taxable)
		$e.UUID_GLAccount:=cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($line.UUID_GLAccount)) ? This:C1470._defaultLineAccountUUID($memo) : $line.UUID_GLAccount
		$save:=$e.save()
		If (Not:C34($save.success))
			$result.success:=False:C215
			$result.errors.push("Line "+String:C10($n)+" could not be saved: "+String:C10($save.statusText))
		End if
		$line.UUID:=$e.UUID
		$keep.push($e.UUID)
	End for each
	For each ($e; ds:C1482.DebitMemoLine.query("UUID_DebitMemo = :1"; $memo.UUID))
		If ($keep.indexOf($e.UUID)<0)
			$e.drop()
		End if
	End for each
	If (Not:C34($result.success))
		return
	End if

	// the books, the PO, the lists
	$result:=cs:C1710.ga_ledger.me.post(This:C1470._spec($memo))
	If ($result.success)
		$result:=This:C1470._billPO($memo; This:C1470.hasInvoice($memo) ? $memo.dmTotal : 0; $result)
	End if
	If ($result.success)
		This:C1470._refreshRows($memo; $previousInvoiceUUID)
	End if

	// the next free debit memo number
Function nextNumber()->$number : Integer
	var $counter : cs:C1710.sfw_CounterEntity
	$number:=ds:C1482.sfw_Counter.getNextValue("DebitMemo")
	If (ds:C1482.DebitMemo.query("dmNum = :1"; $number).length>0)
		$number:=Num:C11(ds:C1482.DebitMemo.all().max("dmNum"))+1
		$counter:=ds:C1482.sfw_Counter.query("ident = :1"; "DebitMemo").first()
		If ($counter#Null:C1517)
			$counter.currentValue:=$number
			$counter.save()
		End if
	End if


	// MARK: - Void

	// Voids a saved memo in its own transaction: the entry is voided, the invoice loses the amount
	// and the PO is billed less. Refused in a closed period and once a payment collected it.
Function voidMemo($memo : cs:C1710.DebitMemoEntity)->$result : Object
	var $res; $save : Object
	$result:=New object:C1471("success"; False:C215; "errors"; This:C1470.checkVoid($memo))
	If ($result.errors.length>0)
		return
	End if
	ds:C1482.startTransaction()
	$res:=cs:C1710.ga_ledger.me.unpost("DebitMemo"; $memo.UUID)
	If ($res.success)
		$res:=This:C1470._billPO($memo; 0; $res)
	End if
	If ($res.success)
		$memo.status:="Void"
		$save:=$memo.save()
		If (Not:C34($save.success))
			$res.success:=False:C215
			$res.errors.push("The debit memo could not be saved: "+String:C10($save.statusText))
		Else
			This:C1470._refreshRows($memo; "")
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

Function checkVoid($memo : cs:C1710.DebitMemoEntity)->$errors : Collection
	var $invoice : cs:C1710.JobInvoiceEntity
	$errors:=New collection:C1472
	Case of
		: ($memo=Null:C1517)
			$errors.push("No debit memo.")
		: ($memo.status="Void")
			$errors.push("The debit memo is already void.")
		: ($memo.status#"Posted")
			$errors.push("The debit memo is not saved.")
		: (Not:C34(cs:C1710.ga_ledger.me.isOpen($memo.debitMemoDate)))
			$errors.push("The debit memo is dated "+String:C10($memo.debitMemoDate)+", in a closed period (books closed up to "+String:C10(cs:C1710.ga_ledger.me.closingDate())+").")
		: (This:C1470.collectedAmount($memo)>0)
			$errors.push("A payment collected part of this debit memo: void that payment first.")
		: (This:C1470.hasInvoice($memo))
			// the invoice must still be open by the memo amount, or a payment already took it
			$invoice:=$memo.invoice
			If ($invoice#Null:C1517) && (cs:C1710.ga_receivables.me.openBalance($invoice; "")<Round:C94($memo.postedTotal; 2))
				$errors.push("Invoice "+$invoice.invoiceNumber+" has been paid since: voiding the debit memo would leave it overpaid. Void or change the payment first.")
			End if
	End case


	// MARK: - Private

	// the account a line gets when none is chosen: Sales
Function _defaultLineAccountUUID($memo : cs:C1710.DebitMemoEntity)->$uuid : Text
	var $account : cs:C1710.GLAccountEntity
	$account:=cs:C1710.ga_ledger.me.defaultAccount("DefaultSales"; This:C1470._uuidOr($memo.UUID_Division))
	$uuid:=($account=Null:C1517) ? This:C1470._noUUID : $account.UUID

	// the PO of an invoice posted here, followed by the app (Null otherwise)
Function _poOf($invoice : cs:C1710.JobInvoiceEntity)->$po : cs:C1710.PurchaseOrderEntity
	Case of
		: ($invoice=Null:C1517) || ($invoice.job=Null:C1517)
		: ($invoice.isLegacy) || Not:C34(cs:C1710.ga_invoicePosting.me.isPosted($invoice))
			// the PO of an invoice posted in legacy is not followed here
		Else
			$po:=$invoice.job.purchaseOrder
	End case

	// the PO check of ga_invoicePosting: a closed PO refuses, a PO without money left refuses
	// (warns when the excess is less than the tax)
Function _poCheck($memo : cs:C1710.DebitMemoEntity; $invoice : cs:C1710.JobInvoiceEntity; $totals : Object)->$check : Object
	var $po : cs:C1710.PurchaseOrderEntity
	var $already; $over : Real
	$check:=New object:C1471("errors"; New collection:C1472; "warnings"; New collection:C1472)
	$po:=This:C1470._poOf($invoice)
	If ($po=Null:C1517)
		return
	End if
	// what this memo already billed the PO, when it is saved on the same PO
	If ($memo.moreData#Null:C1517) && (String:C10($memo.moreData.poUUID)=$po.UUID)
		$already:=Num:C11($memo.moreData.poBilled)
	End if
	Case of
		: ($po.closed)
			$check.errors.push("PO "+String:C10($po.poNumber)+" of invoice "+$invoice.invoiceNumber+" is closed.")
		: ($po.openPO)
		Else
			$over:=Round:C94($po.amountBilled-$already+$totals.total-$po.poAmount; 2)
			Case of
				: ($over>($totals.tax+1))
					$check.errors.push("PO "+String:C10($po.poNumber)+" has not enough money left: it would be over by "+String:C10($over; This:C1470.money)+" (PO "+String:C10($po.poAmount; This:C1470.money)+", already billed "+String:C10($po.amountBilled-$already; This:C1470.money)+").")
				: ($over>0.01)
					$check.warnings.push("PO "+String:C10($po.poNumber)+" goes over by "+String:C10($over; This:C1470.money)+" (less than the tax).")
			End case
	End case

	// the PO of the invoice is billed $target (what it already got is in moreData.poBilled, on
	// moreData.poUUID); a memo moved to another invoice gives the old PO its money back first
Function _billPO($memo : cs:C1710.DebitMemoEntity; $target : Real; $result : Object)->$out : Object
	var $po; $oldPO : cs:C1710.PurchaseOrderEntity
	var $delta : Real
	var $save : Object
	$out:=$result
	$memo.moreData:=$memo.moreData || New object:C1471
	$po:=($target=0) ? Null:C1517 : This:C1470._poOf($memo.invoice)
	// the PO billed before, if it is another one (or none now)
	If (String:C10($memo.moreData.poUUID)#"") && (Num:C11($memo.moreData.poBilled)#0)
		If ($po=Null:C1517) || ($po.UUID#$memo.moreData.poUUID)
			$oldPO:=ds:C1482.PurchaseOrder.get($memo.moreData.poUUID)
			If ($oldPO#Null:C1517)
				$oldPO.amountBilled:=Round:C94($oldPO.amountBilled-Num:C11($memo.moreData.poBilled); 2)
				$save:=$oldPO.save()
				If (Not:C34($save.success))
					$out.success:=False:C215
					$out.errors.push("PO "+String:C10($oldPO.poNumber)+" could not be saved: "+String:C10($save.statusText))
					return
				End if
			End if
			$memo.moreData.poBilled:=0
			$memo.moreData.poUUID:=""
		End if
	End if
	If ($po#Null:C1517)
		$delta:=Round:C94($target-Num:C11($memo.moreData.poBilled); 2)
		If ($delta#0)
			$po.amountBilled:=Round:C94($po.amountBilled+$delta; 2)
			$save:=$po.save()
			If (Not:C34($save.success))
				$out.success:=False:C215
				$out.errors.push("PO "+String:C10($po.poNumber)+" could not be saved: "+String:C10($save.statusText))
				return
			End if
		End if
		$memo.moreData.poBilled:=Round:C94($target; 2)
		$memo.moreData.poUUID:=$po.UUID
	End if
	$save:=$memo.save()
	If (Not:C34($save.success))
		$out.success:=False:C215
		$out.errors.push("The debit memo could not be saved: "+String:C10($save.statusText))
	End if

	// the rows of Sales / Received Transactions: the memo, its invoice and the one it left
Function _refreshRows($memo : cs:C1710.DebitMemoEntity; $previousInvoiceUUID : Text)
	cs:C1710.ga_customerTransactions.me.refreshDebitMemo($memo.UUID)
	If ($previousInvoiceUUID#"") && ($previousInvoiceUUID#$memo.UUID_JobInvoice)
		cs:C1710.ga_customerTransactions.me.refreshInvoice($previousInvoiceUUID)
	End if

	// the ga_ledger.post spec of a saved memo (lines read from the database)
Function _spec($memo : cs:C1710.DebitMemoEntity)->$spec : Object
	var $lines : Collection
	var $division; $customerUUID; $text; $accountUUID : Text
	var $byAccount : Object
	var $e : cs:C1710.DebitMemoLineEntity
	var $line : Object
	var $swap : Real
	var $account : cs:C1710.GLAccountEntity

	$division:=This:C1470._uuidOr($memo.UUID_Division)
	$customerUUID:=$memo.UUID_Customer
	$text:="Debit memo #"+String:C10($memo.dmNum)+(($memo.customer=Null:C1517) ? "" : " - "+$memo.customer.name)+(($memo.invoice=Null:C1517) ? "" : " - invoice "+$memo.invoice.invoiceNumber)

	$lines:=New collection:C1472
	$lines.push(New object:C1471("UUID_GLAccount"; cs:C1710.ga_ledger.me.defaultAccount("DefaultA/R"; $division).UUID; "debit"; Round:C94($memo.dmTotal; 2); "credit"; 0; \
		"memo"; $text; "UUID_Customer"; $customerUUID))
	// one credit per account (Sales, Freight billed...)
	$byAccount:=New object:C1471
	For each ($e; ds:C1482.DebitMemoLine.query("UUID_DebitMemo = :1"; $memo.UUID))
		$accountUUID:=$e.UUID_GLAccount
		If (cs:C1710.sfw_string.me.isAnEmptyUUID($accountUUID))
			$accountUUID:=This:C1470._defaultLineAccountUUID($memo)
		End if
		$byAccount[$accountUUID]:=Num:C11($byAccount[$accountUUID])+$e.amount
	End for each
	For each ($accountUUID; $byAccount)
		If (Round:C94($byAccount[$accountUUID]; 2)#0)
			$account:=ds:C1482.GLAccount.get($accountUUID)
			$lines.push(New object:C1471("UUID_GLAccount"; $accountUUID; "debit"; 0; "credit"; Round:C94($byAccount[$accountUUID]; 2); \
				"memo"; ($account=Null:C1517) ? "Billed" : $account.label+" billed"; "UUID_Customer"; $customerUUID))
		End if
	End for each
	If (Round:C94($memo.salesTax; 2)#0)
		$lines.push(New object:C1471("UUID_GLAccount"; cs:C1710.ga_ledger.me.defaultAccount("DefaultSalesTaxPayable"; $division).UUID; "debit"; 0; "credit"; Round:C94($memo.salesTax; 2); \
			"memo"; "Sales tax billed"; "UUID_Customer"; $customerUUID))
	End if
	// a negative line (a correction inside the memo) goes in the other column
	For each ($line; $lines)
		If ($line.debit<0) || ($line.credit<0)
			$swap:=-$line.debit
			$line.debit:=-$line.credit
			$line.credit:=$swap
		End if
	End for each
	$spec:=New object:C1471("type"; "DebitMemo"; "sourceDataclass"; "DebitMemo"; "sourceUUID"; $memo.UUID; \
		"date"; This:C1470.accountingDate($memo); "memo"; $text+(($memo.reason="") ? "" : " - "+$memo.reason); "divisionUUID"; $division; "lines"; $lines)

Function _uuidOr($value : Variant)->$uuid : Text
	$uuid:=String:C10($value)
	If (cs:C1710.sfw_string.me.isAnEmptyUUID($uuid))
		$uuid:=This:C1470._noUUID
	End if
