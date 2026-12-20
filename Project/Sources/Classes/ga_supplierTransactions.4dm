// ga_supplierTransactions: one row per supplier document in the books (SupplierTransaction), for
// the lists Expense Transactions (every document) and Payables (what is still open), and the A/P
// aging (QuickBooks "Vendor Center" lists). The supplier side of ga_customerTransactions.
//
// For someone new to accounting:
// - A BILL says "we owe the supplier 1,200". Its OPEN BALANCE is what is still unpaid.
// - A SUPPLIER CREDIT says "the supplier takes 150 off": shown negative; the part not used yet by
//   a bill payment is its open balance (negative too).
// - A BILL PAYMENT is money paid for bills (by check, credit card or transfer); a CHECK (Write
//   check) is money paid with no bill, straight to an expense. Both are shown negative and are
//   never open.
// So the open balances of one supplier added together give what we owe it.
//
// The rows are a summary: the documents stay the truth. ga_bills.writeBill / voidBill and
// ga_payables.writePayment / voidPayment rewrite their rows inside their own transaction.
// rebuildAll() rewrites the whole table (_fix_supplierTransactions, the end of _import_accounting,
// the list action "Rebuild the list..."). A customer refund (Disbursement kind "Refund") is a
// customer document: it has no row here (see ga_customerTransactions).
singleton Class constructor
	This._noUUID:="0"*32


	// MARK: - Refresh one document

Function refreshBill($uuid : Text)
	var $bill : cs.BillEntity
	If (This._isEmpty($uuid))
		return
	End if
	$bill:=ds.Bill.get($uuid)
	This._write((($bill#Null) && ($bill.kind="Credit")) ? "Supplier credit" : "Bill"; $uuid; This.billRow($bill))

	// the payment, and the bills and credits it uses
Function refreshDisbursement($uuid : Text)
	var $payment : cs.DisbursementEntity
	var $billUUID : Text
	If (This._isEmpty($uuid))
		return
	End if
	$payment:=ds.Disbursement.get($uuid)
	This._write(This.paymentKind($payment); $uuid; This.paymentRow($payment))
	For each ($billUUID; ds.DisbursementLine.query("UUID_Disbursement = :1"; $uuid).distinct("UUID_Bill"))
		This.refreshBill($billUUID)
	End for each


	// MARK: - Rows (Null: no row for this document)

Function billRow($bill : cs.BillEntity)->$row : Object
	var $total; $open : Real
	var $sign : Integer
	If ($bill=Null)
		return
	End if
	Case of
		: ($bill.status="Void")
			If ($bill.postedStmp=0)
				return
			End if
		: (Not(cs.ga_bills.me.isPosted($bill)))
			return
	End case
	$sign:=($bill.kind="Credit") ? -1 : 1
	// a legacy bill shows what legacy billed; what it still owes is in its open balance
	$total:=Round($bill.isLegacy ? $bill.billTotal : $bill.postedTotal; 2)
	$row:=This._row(String($bill.billNum); $bill.billDate; $bill.dueDate; $bill.UUID_Supplier; $sign*$total)
	$row.amountBeforeTax:=$sign*Round($total-$bill.taxTotal; 2)
	$row.reference:=$bill.supplierRef
	If ($bill.buyingOrder#Null)
		$row.reference:=$row.reference+(($row.reference="") ? "" : " / ")+"BO "+String($bill.buyingOrder.boNumber)
	End if
	$row.discountDate:=$bill.discountDate
	$row.status:=cs.ga_bills.me.stateText($bill)
	If ($bill.status="Void")
		return
	End if
	$open:=cs.ga_bills.me.openAmount($bill)
	$row.openBalance:=$sign*$open

	// "Bill payment", "Check", "Credit card", "Refund"
Function paymentKind($payment : cs.DisbursementEntity)->$kind : Text
	Case of
		: ($payment=Null)
			$kind:="Bill payment"
		: ($payment.kind="Refund")
			$kind:="Refund"
		: ($payment.kind="BillPayment")
			$kind:="Bill payment"
		: ($payment.method="Credit card")
			$kind:="Credit card"
		Else
			$kind:="Check"
	End case

Function paymentRow($payment : cs.DisbursementEntity)->$row : Object
	If ($payment=Null) || ($payment.kind="Refund")
		return
	End if
	Case of
		: ($payment.status="Void")
			If ($payment.postedStmp=0)
				return
			End if
		: ($payment.status#"Posted")
			return
	End case
	$row:=This._row(String($payment.number); $payment.payDate; !00-00-00!; $payment.UUID_Supplier; -Round($payment.amount; 2))
	$row.amountBeforeTax:=$row.amount
	$row.reference:=($payment.checkNumber#0) ? "Check "+String($payment.checkNumber) : $payment.method
	$row.status:=($payment.status="Void") ? "Void" : "Paid"


	// MARK: - Aging

	// The open items on $asOf (no date: today), aged by due date. $rows: one row per open item
	// {kind; number; reference; docDate; dueDate; supplierUUID; supplierName; open; daysLate; bucket}.
	// Buckets: "Current", "1-30", "31-60", "61-90", "Over 90" (credits are "Current").
	// $result: {rows; buckets: {Current; 1-30; ...; total}; bySupplier: [{supplierName; Current...; total}]}
Function aging($asOf : Date)->$result : Object
	var $bill : cs.BillEntity
	var $open : Real
	var $days : Integer
	var $row; $sum : Object
	var $bucket; $name : Text
	var $rows; $names : Collection
	var $by : Object
	If ($asOf=!00-00-00!)
		$asOf:=Current date
	End if
	$rows:=New collection
	$by:=New object
	$result:=New object("asOf"; $asOf; "rows"; $rows; "buckets"; This._buckets(); "bySupplier"; New collection)
	For each ($bill; ds.Bill.query("status = :1 AND billStmp <= :2"; "Posted"; cs.sfw_stmp.me.build($asOf; ?23:59:59?)))
		$open:=cs.ga_bills.me.openAmount($bill; $asOf)
		If ($open=0)
			continue
		End if
		If ($bill.kind="Credit")
			$open:=-$open
			$days:=0
		Else
			$days:=($bill.dueDate=!00-00-00!) ? 0 : $asOf-$bill.dueDate
		End if
		Case of
			: ($days<=0)
				$bucket:="Current"
			: ($days<=30)
				$bucket:="1-30"
			: ($days<=60)
				$bucket:="31-60"
			: ($days<=90)
				$bucket:="61-90"
			Else
				$bucket:="Over 90"
		End case
		$name:=($bill.supplier=Null) ? "(no supplier)" : $bill.supplier.name
		$row:=New object("kind"; ($bill.kind="Credit") ? "Supplier credit" : "Bill"; "number"; $bill.billNum; "reference"; $bill.supplierRef; \
			"docDate"; $bill.billDate; "dueDate"; $bill.dueDate; "supplierUUID"; $bill.UUID_Supplier; "supplierName"; $name; \
			"open"; $open; "daysLate"; ($days>0) ? $days : 0; "bucket"; $bucket)
		$rows.push($row)
		$result.buckets[$bucket]:=Round($result.buckets[$bucket]+$open; 2)
		$result.buckets.total:=Round($result.buckets.total+$open; 2)
		If ($by[$name]=Null)
			$by[$name]:=This._buckets()
			$by[$name].supplierName:=$name
		End if
		$by[$name][$bucket]:=Round($by[$name][$bucket]+$open; 2)
		$by[$name].total:=Round($by[$name].total+$open; 2)
	End for each
	$result.rows:=$rows.orderBy("supplierName asc, dueDate asc, number asc")
	$names:=OB Keys($by).sort()
	For each ($name; $names)
		$result.bySupplier.push($by[$name])
	End for each


	// MARK: - Whole table

	// rewrites every row; returns a short report
Function rebuildAll()->$report : Text
	var $e : 4D.Entity
	var $n : Integer
	var $start : Integer
	$start:=Milliseconds
	ds.SupplierTransaction.all().drop()
	For each ($e; ds.Bill.query("status = :1 OR status = :2"; "Posted"; "Void"))
		$n+=Num(This._write(($e.kind="Credit") ? "Supplier credit" : "Bill"; $e.UUID; This.billRow($e)))
	End for each
	For each ($e; ds.Disbursement.query("kind # :1 AND (status = :2 OR status = :3)"; "Refund"; "Posted"; "Void"))
		$n+=Num(This._write(This.paymentKind($e); $e.UUID; This.paymentRow($e)))
	End for each
	$report:="Supplier transactions rebuilt: "+String($n)+" rows ("+\
		String(ds.SupplierTransaction.query("kind = :1"; "Bill").length)+" bills, "+\
		String(ds.SupplierTransaction.query("kind = :1"; "Supplier credit").length)+" supplier credits, "+\
		String(ds.SupplierTransaction.query("kind # :1 AND kind # :2"; "Bill"; "Supplier credit").length)+" payments and checks), "+\
		String(ds.SupplierTransaction.query("isOpen = :1"; True).length)+" open, total open "+\
		String(ds.SupplierTransaction.query("isOpen = :1"; True).sum("openBalance"); "###,###,##0.00")+\
		" ("+String(Milliseconds-$start)+" ms)"


	// MARK: - Private

Function _buckets()->$buckets : Object
	$buckets:=New object("Current"; 0; "1-30"; 0; "31-60"; 0; "61-90"; 0; "Over 90"; 0; "total"; 0)

Function _row($number : Text; $date : Date; $due : Date; $supplierUUID : Text; $amount : Real)->$row : Object
	$row:=New object("number"; $number; "docDate"; $date; "dueDate"; $due; "discountDate"; !00-00-00!; "UUID_Supplier"; \
		This._isEmpty($supplierUUID) ? This._noUUID : $supplierUUID; \
		"amount"; Round($amount; 2); "amountBeforeTax"; Round($amount; 2); "openBalance"; 0; "status"; ""; "reference"; "")

	// creates, updates or drops the row of a document; True when a row is kept
Function _write($kind : Text; $sourceUUID : Text; $row : Object)->$kept : Boolean
	var $e : cs.SupplierTransactionEntity
	var $save : Object
	$e:=ds.SupplierTransaction.query("sourceUUID = :1"; $sourceUUID).first()
	If ($row=Null)
		If ($e#Null)
			$e.drop()
		End if
		return
	End if
	If ($e=Null)
		$e:=ds.SupplierTransaction.new()
		$e.sourceUUID:=$sourceUUID
		$e.moreData:=New object
	End if
	$e.kind:=$kind
	$e.number:=String($row.number)
	$e.docDate:=$row.docDate
	$e.dueDate:=$row.dueDate
	$e.discountDate:=$row.discountDate
	$e.UUID_Supplier:=$row.UUID_Supplier
	$e.amount:=$row.amount
	$e.amountBeforeTax:=Round($row.amountBeforeTax; 2)
	$e.openBalance:=Round($row.openBalance; 2)
	$e.status:=$row.status
	$e.isOpen:=($e.openBalance#0)
	$e.reference:=String($row.reference)
	$save:=$e.save()
	$kept:=$save.success

Function _isEmpty($uuid : Text)->$empty : Boolean
	$empty:=($uuid="") || ($uuid=This._noUUID)
