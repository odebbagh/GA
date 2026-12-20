// ga_customerTransactions: one row per customer document in the books (CustomerTransaction), for
// the lists Sales Transactions (every document) and Received Transactions (what is still open),
// the A/R aging and the customer statements (QuickBooks "Customer Center" lists).
//
// For someone new to accounting:
// - An INVOICE says "the customer owes us 1,000". Its OPEN BALANCE is what is still unpaid.
// - A CREDIT MEMO says "we owe the customer 200" (damaged parts credited back). It is shown as a
//   negative amount; the part not yet taken off an invoice is its open balance (negative too).
// - A DEBIT MEMO says "the customer owes us 500 more". Added to an invoice, it raises the open
//   balance of that invoice and shows "Applied"; on its own, its total is open until collected.
// - A PAYMENT is money received. The part not applied to an invoice is a credit of the customer
//   (negative open balance) until it is used.
// So the open balances of one customer added together give what the customer owes (or, when
// negative, what we owe it).
//
// The rows are a summary: the documents stay the truth. The services that put documents in or
// out of the books rewrite their rows, inside their own transaction: ga_invoicePosting._save
// (post, repost, unpost, void), ga_receivables.writePayment / voidPayment, ga_creditMemos
// ._writeApplications / voidMemo, ga_debitMemos.writeMemo / voidMemo. (ORDA afterSave events would be simpler, but 4D 20 R10 does
// not run them.) rebuildAll() rewrites the whole table (_fix_customerTransactions, the end of
// _import_accounting, and the list action "Rebuild the list...").
//
// Which documents get a row: invoices posted here, legacy invoices imported open
// (moreData.legacyAR), posted credit memos and legacy memo credits, posted debit memos, posted
// payments and legacy
// credits; a void one keeps its row with the status Void when it had been posted. Drafts and
// the older legacy invoices (paid in legacy) have none.
singleton Class constructor
	This._noUUID:="0"*32
	
	
	// MARK: - Refresh one document
	
Function refreshInvoice($uuid : Text)
	If (This._isEmpty($uuid))
		return 
	End if 
	This._write("Invoice"; $uuid; This.invoiceRow(ds.JobInvoice.get($uuid)))
	
	// the memo and the invoices it is applied to
Function refreshMemo($uuid : Text)
	var $item : cs.CMItemEntity
	If (This._isEmpty($uuid))
		return 
	End if 
	This._write("Credit memo"; $uuid; This.memoRow(ds.CreditMemo.get($uuid)))
	For each ($item; ds.CMItem.query("UUID_CreditMemo = :1"; $uuid))
		This.refreshInvoice($item.UUID_JobInvoice)
	End for each 
	
	// the debit memo and the invoice it is added to
Function refreshDebitMemo($uuid : Text)
	var $memo : cs.DebitMemoEntity
	If (This._isEmpty($uuid))
		return 
	End if 
	$memo:=ds.DebitMemo.get($uuid)
	This._write("Debit memo"; $uuid; This.debitMemoRow($memo))
	If ($memo#Null)
		This.refreshInvoice($memo.UUID_JobInvoice)
	End if 
	
	// the payment, the invoices and debit memos it pays, the credit memos it uses
Function refreshPayment($uuid : Text)
	var $line : cs.CustomerPaymentLineEntity
	var $memoUUID : Text
	If (This._isEmpty($uuid))
		return 
	End if 
	var $payment; $other : cs.CustomerPaymentEntity
	$payment:=ds.CustomerPayment.get($uuid)
	This._write("Payment"; $uuid; This.paymentRow($payment))
	For each ($line; ds.CustomerPaymentLine.query("UUID_CustomerPayment = :1"; $uuid))
		If (Not(This._isEmpty($line.UUID_JobInvoice)))
			This.refreshInvoice($line.UUID_JobInvoice)
		End if 
		If (Not(This._isEmpty($line.UUID_DebitMemo)))
			This.refreshDebitMemo($line.UUID_DebitMemo)
		End if 
	End for each 
	// refreshMemo also rewrites the invoices the memo pays
	For each ($memoUUID; cs.ga_creditMemos.me.paymentApplicationsOf($uuid).distinct("UUID_CreditMemo"))
		This.refreshMemo($memoUUID)
	End for each 
	// the credits of a customer are used oldest first (paymentCreditLeft): its other payments
	// with a credit may change too
	If ($payment#Null)
		For each ($other; ds.CustomerPayment.query("UUID_Customer = :1 AND unappliedAmount > :2 AND UUID # :3"; $payment.UUID_Customer; 0; $uuid))
			This._write("Payment"; $other.UUID; This.paymentRow($other))
		End for each 
	End if 
	
	
	// a refund check (Disbursement of kind Refund, ga_payables), the credit memos it gives back and
	// the customer's payments (their credit left changes)
Function refreshRefund($uuid : Text)
	var $refund : cs.DisbursementEntity
	var $memoUUID : Text
	var $other : cs.CustomerPaymentEntity
	If (This._isEmpty($uuid))
		return 
	End if 
	$refund:=ds.Disbursement.get($uuid)
	This._write("Refund"; $uuid; This.refundRow($refund))
	For each ($memoUUID; ds.DisbursementLine.query("UUID_Disbursement = :1 AND kind = :2"; $uuid; "CreditMemo").distinct("UUID_CreditMemo"))
		This._write("Credit memo"; $memoUUID; This.memoRow(ds.CreditMemo.get($memoUUID)))
	End for each 
	If ($refund#Null)
		For each ($other; ds.CustomerPayment.query("UUID_Customer = :1 AND unappliedAmount > :2"; $refund.UUID_Customer; 0))
			This._write("Payment"; $other.UUID; This.paymentRow($other))
		End for each 
	End if 
	
	
	// MARK: - Rows (Null: no row for this document)
	
	// a refund check: money we gave back, so it adds to what the customer "owes" (+), never open
Function refundRow($refund : cs.DisbursementEntity)->$row : Object
	If ($refund=Null) || ($refund.kind#"Refund") || (($refund.status#"Posted") && ($refund.status#"Void"))
		return 
	End if 
	$row:=This._row(String($refund.number); $refund.payDate; !00-00-00!; $refund.UUID_Customer; $refund.amount)
	$row.reference:=($refund.checkNumber>0) ? "Check "+String($refund.checkNumber) : $refund.method
	$row.status:=($refund.status="Void") ? "Void" : "Paid"
	
Function invoiceRow($invoice : cs.JobInvoiceEntity)->$row : Object
	var $billed; $open : Real
	var $listed : Boolean
	var $legacyAR : Boolean
	If ($invoice=Null)
		return 
	End if 
	$legacyAR:=$invoice.isLegacy && ($invoice.moreData#Null) && ($invoice.moreData.legacyAR#Null)
	Case of 
		: ($invoice.status="Void")
			$listed:=($invoice.postedStmp#0) || $legacyAR
		: ($invoice.isLegacy)
			$listed:=$legacyAR
		Else 
			$listed:=cs.ga_invoicePosting.me.isPosted($invoice)
	End case 
	If (Not($listed))
		return 
	End if 
	$billed:=($invoice.isLegacy) ? Round($invoice.total; 2) : Round($invoice.postedTotal; 2)
	$row:=This._row($invoice.invoiceNumber; $invoice.invoiceDate; $invoice.dueDate; This._invoiceCustomer($invoice); $billed)
	If ($invoice.job#Null)
		$row.reference:=$invoice.job.poLabel  // the customer's PO
	End if 
	If ($invoice.status="Void")
		$row.status:="Void"
		return 
	End if 
	$open:=cs.ga_receivables.me.openBalance($invoice; "")
	$row.openBalance:=$open
	Case of 
		: ($open<=0)
			$row.status:="Paid"
		: ($open<$billed)
			$row.status:="Partially paid"
		Else 
			$row.status:="Open"
	End case 
	
Function memoRow($memo : cs.CreditMemoEntity)->$row : Object
	var $credit; $left : Real
	var $listed : Boolean
	If ($memo=Null)
		return 
	End if 
	Case of 
		: ($memo.status="Void")
			$listed:=($memo.postedStmp#0)
		: ($memo.isLegacy)
			$listed:=($memo.moreData#Null) && ($memo.moreData.legacyCredit#Null)
		Else 
			$listed:=cs.ga_creditMemos.me.isPosted($memo)
	End case 
	If (Not($listed))
		return 
	End if 
	$credit:=($memo.status="Void") ? Round($memo.postedTotal; 2) : cs.ga_creditMemos.me.startingCredit($memo)
	$row:=This._row(String($memo.cmNum); $memo.creditMemoDate; !00-00-00!; $memo.UUID_Customer; -$credit)
	$row.reference:=$memo.invoiceNumberText
	If ($memo.status="Void")
		$row.status:="Void"
		return 
	End if 
	$left:=cs.ga_creditMemos.me.creditLeft($memo)
	$row.openBalance:=-$left
	Case of 
		: ($left<=0)
			$row.status:="Applied"
		: ($left<$credit)
			$row.status:="Partially applied"
		Else 
			$row.status:="Unapplied"
	End case 
	
Function debitMemoRow($memo : cs.DebitMemoEntity)->$row : Object
	var $open : Real
	var $due : Date
	If ($memo=Null)
		return 
	End if 
	Case of 
		: ($memo.status="Void")
			If ($memo.postedStmp=0)
				return 
			End if 
		: (Not(cs.ga_debitMemos.me.isPosted($memo)))
			return 
	End case 
	// due as its invoice, else 30 days after its date
	$due:=($memo.invoice#Null) ? $memo.invoice.dueDate : !00-00-00!
	If ($due=!00-00-00!)
		$due:=Add to date($memo.debitMemoDate; 0; 0; 30)
	End if 
	$row:=This._row(String($memo.dmNum); $memo.debitMemoDate; $due; $memo.UUID_Customer; Round($memo.postedTotal; 2))
	$row.reference:=$memo.invoiceNumberText
	If ($memo.status="Void")
		$row.status:="Void"
		return 
	End if 
	$open:=cs.ga_debitMemos.me.openAmount($memo)
	$row.openBalance:=$open
	$row.status:=cs.ga_debitMemos.me.stateText($memo)
	
Function paymentRow($payment : cs.CustomerPaymentEntity)->$row : Object
	var $amount; $left : Real
	If ($payment=Null)
		return 
	End if 
	Case of 
		: ($payment.status="Void") && ($payment.postedStmp=0) && Not($payment.isLegacy)
			return 
		: ($payment.status#"Posted") && ($payment.status#"Void") && Not($payment.isLegacy)
			return 
	End case 
	$amount:=Round($payment.amount; 2)
	If ($amount=0) && ($payment.isLegacy)
		$amount:=Round($payment.unappliedAmount; 2)  // a legacy credit: what was left on it
	End if 
	$row:=This._row(String($payment.number); $payment.paymentDate; !00-00-00!; $payment.UUID_Customer; -$amount)
	$row.reference:=$payment.reference
	If ($payment.status="Void")
		$row.status:="Void"
		return 
	End if 
	$left:=This.paymentCreditLeft($payment; !00-00-00!)
	Case of 
		: ($payment.method="Credit")
			$row.status:="Credit applied"  // an "Apply credit" payment: no money, uses an earlier credit
		: ($left<=0)
			$row.status:="Closed"  // every cent applied to invoices (or its credit used since)
		: ($left<$amount)
			$row.status:="Partially applied"
		Else 
			$row.status:="Unapplied"
	End case 
	If ($left>0)
		$row.openBalance:=-$left
	End if 
	
	
	// The credit still unused on a payment, on $asOf (no date: now). A customer's credit is the sum
	// of the unapplied amounts of its posted payments (ga_receivables.customerCredit); an "Apply
	// credit" payment has a negative one: it uses credit, the oldest first. So the credit left is
	// given to the newest payments first.
Function paymentCreditLeft($payment : cs.CustomerPaymentEntity; $asOf : Date)->$left : Real
	var $all : cs.CustomerPaymentSelection
	var $p : cs.CustomerPaymentEntity
	var $remaining; $take : Real
	If ($payment=Null) || ($payment.unappliedAmount<=0) || (($payment.status#"Posted") && Not($payment.isLegacy))
		return 
	End if 
	$all:=ds.CustomerPayment.query("UUID_Customer = :1 AND status = :2"; $payment.UUID_Customer; "Posted")
	If ($asOf#!00-00-00!)
		$all:=$all.query("paymentStmp <= :1"; cs.sfw_stmp.me.build($asOf; ?23:59:59?))
	End if 
	// refund checks give back the credit too (ga_payables), the newest credit first as well
	$remaining:=Round($all.sum("unappliedAmount")-cs.ga_payables.me.refundedMoney($payment.UUID_Customer; $asOf); 2)
	For each ($p; $all.query("unappliedAmount > :1"; 0).orderBy("paymentStmp desc, number desc"))
		If ($remaining<=0)
			return 
		End if 
		$take:=($p.unappliedAmount<$remaining) ? $p.unappliedAmount : $remaining
		If ($p.UUID=$payment.UUID)
			return Round($take; 2)
		End if 
		$remaining:=Round($remaining-$take; 2)
	End for each 
	
	
	// MARK: - Whole table
	
	// rewrites every row; returns a short report
Function rebuildAll()->$report : Text
	var $e : 4D.Entity
	var $n : Integer
	var $start : Integer
	$start:=Milliseconds
	ds.CustomerTransaction.all().drop()
	For each ($e; ds.JobInvoice.query("status = :1 OR status = :2 OR isLegacy = :3"; "Posted"; "Void"; True))
		$n+=Num(This._write("Invoice"; $e.UUID; This.invoiceRow($e)))
	End for each 
	For each ($e; ds.CreditMemo.query("status = :1 OR status = :2 OR isLegacy = :3"; "Posted"; "Void"; True))
		$n+=Num(This._write("Credit memo"; $e.UUID; This.memoRow($e)))
	End for each 
	For each ($e; ds.DebitMemo.query("status = :1 OR status = :2"; "Posted"; "Void"))
		$n+=Num(This._write("Debit memo"; $e.UUID; This.debitMemoRow($e)))
	End for each 
	For each ($e; ds.CustomerPayment.all())
		$n+=Num(This._write("Payment"; $e.UUID; This.paymentRow($e)))
	End for each 
	For each ($e; ds.Disbursement.query("kind = :1"; "Refund"))
		$n+=Num(This._write("Refund"; $e.UUID; This.refundRow($e)))
	End for each 
	$report:="Customer transactions rebuilt: "+String($n)+" rows ("+\
		String(ds.CustomerTransaction.query("kind = :1"; "Invoice").length)+" invoices, "+\
		String(ds.CustomerTransaction.query("kind = :1"; "Credit memo").length)+" credit memos, "+\
		String(ds.CustomerTransaction.query("kind = :1"; "Debit memo").length)+" debit memos, "+\
		String(ds.CustomerTransaction.query("kind = :1"; "Payment").length)+" payments), "+\
		String(ds.CustomerTransaction.query("isOpen = :1"; True).length)+" open, total open "+\
		String(ds.CustomerTransaction.query("isOpen = :1"; True).sum("openBalance"); "###,###,##0.00")+\
		" ("+String(Milliseconds-$start)+" ms)"
	
	
	// MARK: - Private
	
Function _row($number : Text; $date : Date; $due : Date; $customerUUID : Text; $amount : Real)->$row : Object
	$row:=New object("number"; $number; "docDate"; $date; "dueDate"; $due; "UUID_Customer"; \
		This._isEmpty($customerUUID) ? This._noUUID : $customerUUID; \
		"amount"; Round($amount; 2); "openBalance"; 0; "status"; ""; "reference"; "")
	
Function _invoiceCustomer($invoice : cs.JobInvoiceEntity)->$uuid : Text
	var $customer : cs.CustomerEntity
	If (Not(This._isEmpty($invoice.UUID_Customer)))
		return $invoice.UUID_Customer
	End if 
	$customer:=cs.ga_invoicePosting.me.customerOf($invoice)
	$uuid:=($customer=Null) ? This._noUUID : $customer.UUID
	
	// creates, updates or drops the row of a document; True when a row is kept
Function _write($kind : Text; $sourceUUID : Text; $row : Object)->$kept : Boolean
	var $e : cs.CustomerTransactionEntity
	var $save : Object
	$e:=ds.CustomerTransaction.query("sourceUUID = :1"; $sourceUUID).first()
	If ($row=Null)
		If ($e#Null)
			$e.drop()
		End if 
		return 
	End if 
	If ($e=Null)
		$e:=ds.CustomerTransaction.new()
		$e.sourceUUID:=$sourceUUID
		$e.moreData:=New object
	End if 
	$e.kind:=$kind
	$e.number:=String($row.number)
	$e.docDate:=$row.docDate
	$e.dueDate:=$row.dueDate
	$e.UUID_Customer:=$row.UUID_Customer
	$e.amount:=$row.amount
	$e.openBalance:=Round($row.openBalance; 2)
	$e.status:=$row.status
	$e.isOpen:=($e.openBalance#0)
	$e.reference:=String($row.reference)
	$save:=$e.save()
	$kept:=$save.success
	
Function _isEmpty($uuid : Text)->$empty : Boolean
	$empty:=($uuid="") || ($uuid=This._noUUID)
