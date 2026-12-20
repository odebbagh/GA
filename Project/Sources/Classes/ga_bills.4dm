// ga_bills: supplier bills and supplier credits (Phase 2).
//
// For someone new to accounting:
// - A BILL is the supplier's invoice: "you owe us 1,200 for the 400 sockets we shipped". We record
//   it when it arrives, and pay it later (by its DUE DATE). Until it is paid, the 1,200 sits in
//   ACCOUNTS PAYABLE (A/P), the account of what we owe suppliers.
// - Its entry (ga_ledger.post, type "Bill", dated the bill date):
//     Dr  the account of each line (an expense such as Test supplies, Inventory for stock we keep,
//         Fixed assets for a machine) ....... what we bought, tax and freight included
//     Cr  Accounts payable (supplier on the line) ..... the total: we owe it
// - A SUPPLIER CREDIT is the other way: "we take 150 off what you owe us" (parts sent back, a price
//   correction, a discount given after the bill was paid). Its entry:
//     Dr  Accounts payable ...... we owe less
//     Cr  the account of each line (Vendor credits by default, or the account the bill used)
//   It is used up when a bill payment takes it off the bills it pays (ga_payables).
// - TERMS ("Net 30", "2% 10 Net 30") give the DUE DATE (bill date + net days) and, with a discount,
//   the DISCOUNT DATE (bill date + discount days): paying by then, we may pay 2% less.
//
// A bill is its own record (Bill, kind "Bill"); a supplier credit is the same table with kind
// "Credit". A bill can be filled from a buy order: its lines then come from the buy-order lines
// received (or ordered, for a service never received) and not billed yet, each line keeping the
// link to its buy-order line (BillLine.UUID_BuyingOrderLine), so a line is never billed twice.
//
// The life of a bill (Bill.status): "" while new, "Posted" once saved (saved = posted; the entry is
// rewritten on each Save while its date is after the closing date), "Void" (its entry is voided).
// A bill with a payment cannot be voided or lowered below what was paid: void the payment first.
//
// A line row (panel and services): {UUID; description; quantity; unitPrice; amount; tax;
// UUID_GLAccount; accountText; UUID_BuyingOrderLine; boText}. amount is before tax.
singleton Class constructor
	This._noUUID:="0"*32
	This.money:="###,###,##0.00"


	// MARK: - State

Function isPosted($bill : cs.BillEntity)->$posted : Boolean
	$posted:=($bill#Null) && ($bill.status="Posted")

Function isCredit($bill : cs.BillEntity)->$credit : Boolean
	$credit:=($bill#Null) && ($bill.kind="Credit")

	// "Bill" / "Supplier credit", for the messages
Function kindText($bill : cs.BillEntity)->$text : Text
	$text:=This.isCredit($bill) ? "Supplier credit" : "Bill"

	// a bill: New, Open, Partially paid, Paid, Void; a credit: New, Unapplied, Partially applied, Applied, Void
Function stateText($bill : cs.BillEntity)->$text : Text
	var $open : Real
	Case of
		: ($bill=Null)
		: ($bill.status="Void")
			$text:="Void"
		: ($bill.status="Posted")
			$open:=This.openAmount($bill)
			Case of
				: ($open<=0)
					$text:=This.isCredit($bill) ? "Applied" : "Paid"
				: ($open<Round($bill.postedTotal; 2))
					$text:=This.isCredit($bill) ? "Partially applied" : "Partially paid"
				Else
					$text:=This.isCredit($bill) ? "Unapplied" : "Open"
			End case
		Else
			$text:="New"
	End case

	// the date it is in the books on
Function accountingDate($bill : cs.BillEntity)->$date : Date
	$date:=$bill.billDate
	If ($date=!00-00-00!)
		$date:=Current date
	End if

	// What posted payments took off the bill (paid, discount included) or used of the credit.
	// $asOf: only payments dated on or before it; $excludeDisbursementUUID: but that payment.
Function paidAmount($bill : cs.BillEntity; $asOf : Date; $excludeDisbursementUUID : Text)->$amount : Real
	var $lines : cs.DisbursementLineSelection
	If ($bill=Null) || This._isEmpty(String($bill.UUID))
		return
	End if
	$lines:=ds.DisbursementLine.query("UUID_Bill = :1 AND disbursement.status = :2"; $bill.UUID; "Posted")
	If ($asOf#!00-00-00!)
		$lines:=$lines.query("disbursement.payStmp <= :1"; cs.sfw_stmp.me.build($asOf; ?23:59:59?))
	End if
	If ($excludeDisbursementUUID#"")
		$lines:=$lines.query("UUID_Disbursement # :1"; $excludeDisbursementUUID)
	End if
	$amount:=Round($lines.sum("amount")+$lines.sum("discountTaken"); 2)

	// what is still owed on a bill (or left to use on a credit)
Function openAmount($bill : cs.BillEntity; $asOf : Date; $excludeDisbursementUUID : Text)->$open : Real
	If (Not(This.isPosted($bill)))
		return
	End if
	If ($asOf#!00-00-00!) && ($bill.billDate>$asOf)
		return
	End if
	$open:=Round($bill.postedTotal-This.paidAmount($bill; $asOf; $excludeDisbursementUUID); 2)

	// the posted bills (or credits) of a supplier still open, oldest due first
Function openOf($supplierUUID : Text; $kind : Text)->$bills : Collection
	var $bill : cs.BillEntity
	$bills:=New collection
	For each ($bill; ds.Bill.query("UUID_Supplier = :1 AND kind = :2 AND status = :3"; $supplierUUID; $kind; "Posted").orderBy("dueStmp asc, billStmp asc, billNum asc"))
		If (This.openAmount($bill)>0)
			$bills.push($bill)
		End if
	End for each

	// what we owe the supplier: open bills less unused credits
Function supplierBalance($supplierUUID : Text)->$balance : Real
	var $bill : cs.BillEntity
	For each ($bill; This.openOf($supplierUUID; "Bill"))
		$balance:=$balance+This.openAmount($bill)
	End for each
	For each ($bill; This.openOf($supplierUUID; "Credit"))
		$balance:=$balance-This.openAmount($bill)
	End for each
	$balance:=Round($balance; 2)

	// the early-payment discount still offered on $date (0 after the discount date)
Function discountOffered($bill : cs.BillEntity; $date : Date)->$discount : Real
	If (This.isCredit($bill)) || ($bill.discountPercent<=0) || ($bill.discountStmp=0)
		return
	End if
	If ($date>$bill.discountDate)
		return
	End if
	$discount:=Round($bill.postedTotal*$bill.discountPercent/100; 2)


	// MARK: - Terms and due date

	// The term a new bill of the supplier gets: the supplier's (Buying > Suppliers > Payment
	// terms...), else the default term.
Function termOf($supplier : cs.SupplierEntity)->$term : cs.PaymentTermEntity
	If ($supplier#Null)
		$term:=$supplier.paymentTerm
	End if
	If ($term=Null)
		$term:=ds.PaymentTerm.defaultTerm()
	End if

	// Sets the terms of the bill (kept in moreData.terms {name; netDays; discountDays}) and its
	// dates. From the buy order when it has terms of its own (discount, discount days, net days),
	// else from the supplier's term. Not saved.
Function setTerms($bill : cs.BillEntity)
	var $bo : cs.BuyingOrderEntity
	var $term : cs.PaymentTermEntity
	var $terms : Object
	$bill.moreData:=$bill.moreData || New object
	$bo:=$bill.buyingOrder
	If ($bo#Null) && ((Num($bo.netDays)#0) || (Num($bo.discount)#0))
		$terms:=New object("name"; "Buy order "+String($bo.boNumber)+" terms"; "netDays"; Num($bo.netDays); "discountDays"; Num($bo.discountDays); "discountPercent"; Num($bo.discount))
		If ($terms.netDays=0)
			$term:=This.termOf($bill.supplier)
			$terms.netDays:=($term=Null) ? 30 : $term.netDays
		End if
		$terms.name:=This.termsText($terms)
		$bill.UUID_PaymentTerm:=This._noUUID
	Else
		$term:=This.termOf($bill.supplier)
		If ($term=Null)
			$terms:=New object("name"; "Net 30"; "netDays"; 30; "discountDays"; 0; "discountPercent"; 0)
			$bill.UUID_PaymentTerm:=This._noUUID
		Else
			$terms:=New object("name"; $term.name; "netDays"; $term.netDays; "discountDays"; $term.discountDays; "discountPercent"; $term.discountPercent)
			$bill.UUID_PaymentTerm:=$term.UUID
		End if
	End if
	$bill.moreData.terms:=$terms
	$bill.discountPercent:=Num($terms.discountPercent)
	This.applyTerms($bill)

	// Due date and discount date from the bill date and its terms (after a change of date). Not saved.
Function applyTerms($bill : cs.BillEntity)
	var $terms : Object
	var $date : Date
	If (This.isCredit($bill))
		$bill.dueStmp:=0
		$bill.discountStmp:=0
		return
	End if
	$terms:=($bill.moreData=Null) ? Null : $bill.moreData.terms
	If ($terms=Null)
		$terms:=New object("netDays"; 30; "discountDays"; 0)
	End if
	$date:=$bill.billDate
	If ($date=!00-00-00!)
		return
	End if
	$bill.dueDate:=Add to date($date; 0; 0; Num($terms.netDays))
	If ($bill.discountPercent>0) && (Num($terms.discountDays)>0)
		$bill.discountDate:=Add to date($date; 0; 0; Num($terms.discountDays))
	Else
		$bill.discountStmp:=0
	End if

	// "2% 10 Net 30" / "Net 30"
Function termsText($terms : Object)->$text : Text
	If ($terms=Null)
		return
	End if
	$text:=(Num($terms.discountPercent)>0) ? String(Num($terms.discountPercent))+"% "+String(Num($terms.discountDays))+" " : ""
	$text+=(Num($terms.netDays)=0) ? "Due on receipt" : "Net "+String(Num($terms.netDays))


	// MARK: - Lines

Function newLine($description : Text; $quantity : Real; $unitPrice : Real; $tax : Real; $accountUUID : Text)->$line : Object
	$line:=New object("UUID"; ""; "description"; $description; "quantity"; $quantity; "unitPrice"; Round($unitPrice; 4); \
		"amount"; Round($quantity*$unitPrice; 2); "tax"; Round($tax; 2); "UUID_GLAccount"; ($accountUUID="") ? This._noUUID : $accountUUID; \
		"accountText"; ""; "UUID_BuyingOrderLine"; This._noUUID; "boText"; "")
	This.decorate($line)

	// the labels shown in the list: account, buy order / line
Function decorate($line : Object)
	var $account : cs.GLAccountEntity
	var $boLine : cs.BuyingOrderLineEntity
	$account:=Null
	$boLine:=Null
	If (Not(This._isEmpty(String($line.UUID_GLAccount))))
		$account:=ds.GLAccount.get($line.UUID_GLAccount)
	End if
	$line.accountText:=($account=Null) ? "" : $account.label
	If (Not(This._isEmpty(String($line.UUID_BuyingOrderLine))))
		$boLine:=ds.BuyingOrderLine.get($line.UUID_BuyingOrderLine)
	End if
	$line.boText:=($boLine=Null) ? "" : String($boLine.boNumber)+"-"+String($boLine.number)
	$line.total:=Round(Num($line.amount)+Num($line.tax); 2)

	// the saved lines of the bill, as rows
Function linesOf($bill : cs.BillEntity)->$lines : Collection
	var $e : cs.BillLineEntity
	var $line : Object
	$lines:=New collection
	If ($bill=Null) || This._isEmpty(String($bill.UUID))
		return
	End if
	For each ($e; ds.BillLine.query("UUID_Bill = :1"; $bill.UUID).orderBy("lineNum asc"))
		$line:=New object("UUID"; $e.UUID; "description"; $e.description; "quantity"; $e.quantity; "unitPrice"; $e.unitPrice; \
			"amount"; $e.amount; "tax"; $e.tax; "UUID_GLAccount"; $e.UUID_GLAccount; "accountText"; ""; \
			"UUID_BuyingOrderLine"; $e.UUID_BuyingOrderLine; "boText"; "")
		This.decorate($line)
		$lines.push($line)
	End for each

	// subtotal (before tax), tax and total
Function totals($lines : Collection)->$totals : Object
	$lines:=$lines || New collection
	$totals:=New object("subtotal"; Round($lines.sum("amount"); 2); "tax"; Round($lines.sum("tax"); 2))
	$totals.total:=Round($totals.subtotal+$totals.tax; 2)


	// MARK: - From a buy order

	// What of a buy-order line is already on posted bills ($excludeBillUUID: but that bill):
	// {quantity; amount}
Function billedOf($boLine : cs.BuyingOrderLineEntity; $excludeBillUUID : Text)->$billed : Object
	var $lines : cs.BillLineSelection
	$lines:=ds.BillLine.query("UUID_BuyingOrderLine = :1 AND bill.status = :2 AND bill.kind = :3"; $boLine.UUID; "Posted"; "Bill")
	If ($excludeBillUUID#"")
		$lines:=$lines.query("UUID_Bill # :1"; $excludeBillUUID)
	End if
	$billed:=New object("quantity"; $lines.sum("quantity"); "amount"; Round($lines.sum("amount"); 2))

	// True when the line was billed (and paid) in legacy: those are not billed again here
Function billedInLegacy($boLine : cs.BuyingOrderLineEntity)->$billed : Boolean
	var $legacy : Object
	$legacy:=($boLine.moreData=Null) ? Null : $boLine.moreData.legacy
	Case of
		: ($boLine.paidDate#!00-00-00!)
			$billed:=True
		: ($legacy#Null) && (String($legacy.invoiceNumber)#"")
			$billed:=True  // an open legacy bill comes in with _import_openPayables, linked to the line
	End case

	// The lines of the buy order still to bill: the quantity received (or ordered, when nothing
	// was received: a service) less what posted bills already took; price, tax share and account
	// of the line. Freight of a line comes once, on its own line, with the first bill of the line.
Function linesFromBuyOrder($bill : cs.BillEntity; $bo : cs.BuyingOrderEntity)->$lines : Collection
	var $boLine : cs.BuyingOrderLineEntity
	var $billed : Object
	var $qty; $base; $tax; $rate : Real
	var $line : Object
	var $accountUUID : Text
	$lines:=New collection
	If ($bo=Null)
		return
	End if
	For each ($boLine; $bo.boLines.orderBy("number asc"))
		If (This.billedInLegacy($boLine))
			continue
		End if
		$billed:=This.billedOf($boLine; String($bill.UUID))
		$qty:=(Num($boLine.qtyReceived)>0) ? Num($boLine.qtyReceived) : Num($boLine.qtyOrdered)
		If ($qty=0)
			$qty:=Num($boLine.qty)
		End if
		$qty:=$qty-$billed.quantity
		$accountUUID:=This.boLineAccountUUID($boLine)
		If ($qty>0)
			$base:=Round($qty*Num($boLine.unitPrice); 2)
			$rate:=(Num($boLine.qtyOrdered)*Num($boLine.unitPrice)=0) ? 0 : Num($boLine.tax)/(Num($boLine.qtyOrdered)*Num($boLine.unitPrice))
			$tax:=Bool($boLine.taxable) ? Round($base*$rate; 2) : 0
			$line:=This.newLine(String($boLine.description); $qty; Num($boLine.unitPrice); $tax; $accountUUID)
			$line.amount:=$base
			$line.UUID_BuyingOrderLine:=$boLine.UUID
			This.decorate($line)
			$lines.push($line)
		End if
		If (Num($boLine.freight)#0) && ($billed.quantity=0) && ($qty>0)
			$line:=This.newLine("Freight - "+String($boLine.description); 1; Num($boLine.freight); 0; $accountUUID)
			$line.UUID_BuyingOrderLine:=$boLine.UUID
			$line.quantity:=0  // freight does not count in the quantity billed
			$line.amount:=Round(Num($boLine.freight); 2)
			This.decorate($line)
			$lines.push($line)
		End if
	End for each

	// the account a buy-order line is bought on: its own, else the order's, else Purchases
Function boLineAccountUUID($boLine : cs.BuyingOrderLineEntity)->$uuid : Text
	Case of
		: (Not(This._isEmpty(String($boLine.UUID_GLAccount)))) && ($boLine.account#Null)
			$uuid:=$boLine.UUID_GLAccount
		: ($boLine.buyingOrder#Null) && Not(This._isEmpty(String($boLine.buyingOrder.UUID_GLAccount))) && ($boLine.buyingOrder.account#Null)
			$uuid:=$boLine.buyingOrder.UUID_GLAccount
		Else
			$uuid:=This._defaultAccountUUID("Bill"; String($boLine.UUID_Division))
	End case

	// The buy orders of the supplier with something left to bill (all suppliers when none is
	// chosen; 300 most recent), newest first: [{UUID; label}]
Function buyOrdersFor($bill : cs.BillEntity)->$rows : Collection
	var $orders : cs.BuyingOrderSelection
	var $bo : cs.BuyingOrderEntity
	var $left : Collection
	$rows:=New collection
	If (This._isEmpty(String($bill.UUID_Supplier)))
		$orders:=ds.BuyingOrder.query("requisitionOnly = :1"; False)
	Else
		$orders:=ds.BuyingOrder.query("UUID_Supplier = :1 AND requisitionOnly = :2"; $bill.UUID_Supplier; False)
	End if
	For each ($bo; $orders.orderBy("boNumber desc"))
		If ($rows.length>=300)
			break
		End if
		$left:=This.linesFromBuyOrder($bill; $bo)
		If ($left.length>0) || ($bo.UUID=$bill.UUID_BuyingOrder)
			$rows.push(New object("UUID"; $bo.UUID; "label"; String($bo.boNumber)+"  -  "+String(($bo.supplier=Null) ? "" : $bo.supplier.name)+"  -  "+String($left.length)+" line(s) to bill, "+String(Round($left.sum("amount")+$left.sum("tax"); 2); This.money)))
		End if
	End for each

	// Links the bill to a buy order: supplier, division, terms, and its lines to bill (added after
	// the lines already there that do not come from that order). $bo Null: no buy order. Not saved.
Function linkBuyOrder($bill : cs.BillEntity; $bo : cs.BuyingOrderEntity; $lines : Collection)->$lines2 : Collection
	If ($lines=Null)
		$lines:=New collection
	End if
	$lines2:=$lines.query("UUID_BuyingOrderLine = :1 OR UUID_BuyingOrderLine = :2"; This._noUUID; "")
	If ($bo=Null)
		$bill.UUID_BuyingOrder:=This._noUUID
		This.setTerms($bill)
		return
	End if
	$bill.UUID_BuyingOrder:=$bo.UUID
	If (Not(This._isEmpty(String($bo.UUID_Supplier))))
		$bill.UUID_Supplier:=$bo.UUID_Supplier
	End if
	// the order keeps its division as text only: the division of its lines
	If ($bo.boLines.length>0)
		$bill.UUID_Division:=This._uuidOr($bo.boLines.first().UUID_Division)
	End if
	This.setTerms($bill)
	$lines2.combine(This.linesFromBuyOrder($bill; $bo))


	// MARK: - Checks and saving

	// The problems of the bill with these lines ($result.errors: Save is refused), what only
	// warns, and the figures {subtotal; tax; total}.
Function checkBill($bill : cs.BillEntity; $lines : Collection)->$result : Object
	var $errors; $warnings : Collection
	var $line; $totals; $billed : Object
	var $date : Date
	var $old; $other : cs.BillEntity
	var $boLine : cs.BuyingOrderLineEntity
	var $n : Integer
	var $paid; $max : Real
	var $kind : Text

	$errors:=New collection
	$warnings:=New collection
	$lines:=$lines || New collection
	$kind:=Lowercase(This.kindText($bill))
	$date:=$bill.billDate

	If ($bill.status="Void")
		$errors.push("The "+$kind+" is void.")
	End if
	If (This._isEmpty(String($bill.UUID_Supplier))) || ($bill.supplier=Null)
		$errors.push("Choose the supplier.")
	End if
	If ($date=!00-00-00!)
		$errors.push("The "+$kind+" has no date.")
	Else
		If (Not(cs.ga_ledger.me.isOpen($date)))
			$errors.push("The books are closed up to "+String(cs.ga_ledger.me.closingDate())+": a "+$kind+" dated "+String($date)+" cannot be recorded or changed.")
		End if
	End if
	If (Not(This.isCredit($bill)))
		If (String($bill.supplierRef)="")
			$errors.push("Type the supplier's invoice number.")
		Else
			$other:=ds.Bill.query("kind = :1 AND UUID_Supplier = :2 AND supplierRef = :3 AND status # :4 AND UUID # :5"; "Bill"; $bill.UUID_Supplier; $bill.supplierRef; "Void"; String($bill.UUID)).first()
			If ($other#Null)
				$errors.push("Invoice "+$bill.supplierRef+" of this supplier is already recorded (bill #"+String($other.billNum)+").")
			End if
		End if
		If ($bill.dueDate=!00-00-00!)
			$errors.push("The bill has no due date.")
		Else
			If ($date#!00-00-00!) && ($bill.dueDate<$date)
				$errors.push("The due date is before the bill date.")
			End if
		End if
		If ($bill.discountPercent<0) || ($bill.discountPercent>=100)
			$errors.push("The early-payment discount is a percentage between 0 and 100.")
		End if
		If ($bill.discountPercent>0) && ($bill.discountStmp=0)
			$errors.push("A discount needs the date it must be paid by (discount date).")
		End if
	End if
	If (Not(This._isEmpty(String($bill.UUID))))
		$old:=ds.Bill.get($bill.UUID)
		If ($old#Null) && This.isPosted($old) && Not(cs.ga_ledger.me.isOpen($old.billDate))
			$errors.push("This "+$kind+" is dated "+String($old.billDate)+", in a closed period: it is locked.")
		End if
		If ($old#Null) && This.isPosted($old) && ($old.UUID_Supplier#$bill.UUID_Supplier) && (This.paidAmount($old)>0)
			$errors.push("A payment already uses this "+$kind+": its supplier cannot change.")
		End if
	End if

	// the lines
	For each ($line; $lines)
		$n:=$n+1
		$line.amount:=Round(Num($line.amount); 2)
		$line.tax:=Round(Num($line.tax); 2)
		If (String($line.description)="") && ($line.amount#0)
			$errors.push("Line "+String($n)+" has no description.")
		End if
		If ($line.amount#0) && This._isEmpty(String($line.UUID_GLAccount)) && This._isEmpty(This._defaultAccountUUID($bill.kind; $bill.UUID_Division))
			$errors.push("Line "+String($n)+" has no account.")
		End if
		If ($line.tax<0) && ($line.amount>=0)
			$errors.push("Line "+String($n)+": the tax is never negative.")
		End if
		// a buy-order line is never billed over what is left of it
		If (Not(This._isEmpty(String($line.UUID_BuyingOrderLine)))) && Not(This.isCredit($bill)) && (Num($line.quantity)>0)
			$boLine:=ds.BuyingOrderLine.get($line.UUID_BuyingOrderLine)
			If ($boLine#Null)
				$billed:=This.billedOf($boLine; String($bill.UUID))
				$max:=(Num($boLine.qtyOrdered)>Num($boLine.qtyReceived)) ? Num($boLine.qtyOrdered) : Num($boLine.qtyReceived)
				$billed.quantity:=$billed.quantity+$lines.query("UUID_BuyingOrderLine = :1"; $boLine.UUID).sum("quantity")
				If ($billed.quantity>$max) && ($max>0)
					$errors.push("Line "+String($n)+": buy-order line "+String($boLine.boNumber)+"-"+String($boLine.number)+" would be billed "+String($billed.quantity)+" for "+String($max)+" ordered.")
				End if
				If (Num($boLine.qtyReceived)>0) && ($billed.quantity>Num($boLine.qtyReceived))
					$warnings.push("Line "+String($n)+": more is billed than was received ("+String($boLine.qtyReceived)+").")
				End if
			End if
		End if
	End for each
	$totals:=This.totals($lines)
	$paid:=($old=Null) ? 0 : This.paidAmount($old)
	Case of
		: ($totals.total=0)
			$errors.push("The "+$kind+" is 0: add a line (Actions) and type its amount.")
		: ($totals.total<0)
			$errors.push(This.isCredit($bill) ? "The credit total is negative: to owe more, record a bill." : "The bill total is negative: to owe less, record a supplier credit.")
		: ($paid>$totals.total)
			$errors.push("Payments already took "+String($paid; This.money)+" of this "+$kind+": its total cannot be less.")
	End case
	If ($lines.query("amount = :1 AND tax = :1"; 0).length>0) && ($totals.total>0)
		$warnings.push("Lines with an amount of 0 are not kept when you save.")
	End if

	// the accounts
	If (cs.ga_ledger.me.defaultAccount("DefaultA/P"; This._uuidOr($bill.UUID_Division))=Null)
		$errors.push("No account has the role Accounts payable (Chart of Accounts).")
	End if

	$result:=New object("success"; $errors.length=0; "errors"; $errors; "warnings"; $warnings; \
		"subtotal"; $totals.subtotal; "tax"; $totals.tax; "total"; $totals.total)

	// Writes the bill (number, totals, status) and its lines, then its entry and the rows of
	// Expense Transactions / Payables. Call it inside a transaction (the panel's, or your own),
	// after checkBill.
Function writeBill($bill : cs.BillEntity; $lines : Collection)->$result : Object
	var $line; $save; $totals : Object
	var $e : cs.BillLineEntity
	var $keep : Collection
	var $n : Integer

	$result:=New object("success"; True; "errors"; New collection)
	$lines:=$lines || New collection
	If ($bill.billNum=0)
		$bill.billNum:=This.nextNumber($bill.kind)
	End if
	$totals:=This.totals($lines)
	$bill.billTotal:=$totals.total
	$bill.taxTotal:=$totals.tax
	$bill.status:="Posted"
	$bill.postedTotal:=$bill.billTotal
	If ($bill.postedStmp=0)
		$bill.postedStmp:=cs.sfw_stmp.me.now()
		$bill.UUID_PostedBy:=cs.ga_ledger.me._currentUserUUID()
	End if
	If ($bill.enteredBy="")
		$bill.enteredBy:=cs.sfw_userManager.me.info.name
	End if
	$save:=$bill.save()
	If (Not($save.success))
		$result.success:=False
		$result.errors.push("The "+Lowercase(This.kindText($bill))+" could not be saved: "+String($save.statusText))
		return
	End if

	// the lines: rewritten in the order of the panel
	$keep:=New collection
	For each ($line; $lines)
		If (Round(Num($line.amount); 2)=0) && (Round(Num($line.tax); 2)=0)
			continue
		End if
		$e:=Null
		If (String($line.UUID)#"")
			$e:=ds.BillLine.get($line.UUID)
		End if
		If ($e=Null)
			$e:=ds.BillLine.new()
			$e.UUID_Bill:=$bill.UUID
			$e.moreData:=New object
		End if
		$n:=$n+1
		$e.lineNum:=$n
		$e.description:=String($line.description)
		$e.quantity:=Num($line.quantity)
		$e.unitPrice:=Num($line.unitPrice)
		$e.amount:=Round(Num($line.amount); 2)
		$e.tax:=Round(Num($line.tax); 2)
		$e.UUID_GLAccount:=This._isEmpty(String($line.UUID_GLAccount)) ? This._defaultAccountUUID($bill.kind; $bill.UUID_Division) : $line.UUID_GLAccount
		$e.UUID_BuyingOrderLine:=This._uuidOr($line.UUID_BuyingOrderLine)
		$save:=$e.save()
		If (Not($save.success))
			$result.success:=False
			$result.errors.push("Line "+String($n)+" could not be saved: "+String($save.statusText))
		End if
		$line.UUID:=$e.UUID
		$keep.push($e.UUID)
	End for each
	For each ($e; ds.BillLine.query("UUID_Bill = :1"; $bill.UUID))
		If ($keep.indexOf($e.UUID)<0)
			$e.drop()
		End if
	End for each
	If (Not($result.success))
		return
	End if

	$result:=cs.ga_ledger.me.post(This._spec($bill))
	If ($result.success)
		cs.ga_supplierTransactions.me.refreshBill($bill.UUID)
	End if

	// the next free number: one counter for bills ("Bill"), one for supplier credits ("SupplierCredit")
Function nextNumber($kind : Text)->$number : Integer
	var $counter : cs.sfw_CounterEntity
	var $ident : Text
	$ident:=($kind="Credit") ? "SupplierCredit" : "Bill"
	$number:=ds.sfw_Counter.getNextValue($ident)
	If (ds.Bill.query("kind = :1 AND billNum = :2"; $kind; $number).length>0)
		$number:=Num(ds.Bill.query("kind = :1"; $kind).max("billNum"))+1
		$counter:=ds.sfw_Counter.query("ident = :1"; $ident).first()
		If ($counter#Null)
			$counter.currentValue:=$number
			$counter.save()
		End if
	End if


	// MARK: - Void

	// Voids a saved bill or credit in its own transaction: the entry is voided, the row says Void.
	// Refused in a closed period and once a payment uses it.
Function voidBill($bill : cs.BillEntity)->$result : Object
	var $res; $save : Object
	$result:=New object("success"; False; "errors"; This.checkVoid($bill))
	If ($result.errors.length>0)
		return
	End if
	ds.startTransaction()
	$res:=cs.ga_ledger.me.unpost("Bill"; $bill.UUID)
	If ($res.success)
		$bill.status:="Void"
		$save:=$bill.save()
		If (Not($save.success))
			$res.success:=False
			$res.errors.push("The "+Lowercase(This.kindText($bill))+" could not be saved: "+String($save.statusText))
		Else
			cs.ga_supplierTransactions.me.refreshBill($bill.UUID)
		End if
	End if
	If (Not($res.success))
		ds.cancelTransaction()
		$bill.reload()
		$result.errors:=$res.errors
		return
	End if
	ds.validateTransaction()
	$result.success:=True

Function checkVoid($bill : cs.BillEntity)->$errors : Collection
	var $kind : Text
	$errors:=New collection
	$kind:=Lowercase(This.kindText($bill))
	Case of
		: ($bill=Null)
			$errors.push("No bill.")
		: ($bill.status="Void")
			$errors.push("The "+$kind+" is already void.")
		: ($bill.status#"Posted")
			$errors.push("The "+$kind+" is not saved.")
		: ($bill.isLegacy)
			$errors.push("A bill imported from legacy is in the opening balance: correct it with a journal entry.")
		: (Not(cs.ga_ledger.me.isOpen($bill.billDate)))
			$errors.push("The "+$kind+" is dated "+String($bill.billDate)+", in a closed period (books closed up to "+String(cs.ga_ledger.me.closingDate())+").")
		: (This.paidAmount($bill)>0)
			$errors.push("A payment uses this "+$kind+": void that payment first (Accounting > Check register).")
	End case


	// MARK: - Private

	// the account a line gets when none is chosen: Purchases for a bill, Vendor credits for a credit
Function _defaultAccountUUID($kind : Text; $divisionUUID : Text)->$uuid : Text
	var $account : cs.GLAccountEntity
	If ($kind="Credit")
		$account:=cs.ga_ledger.me.defaultAccount("DefaultBillCredits"; This._uuidOr($divisionUUID))
	End if
	If ($account=Null)
		$account:=cs.ga_ledger.me.defaultAccount("DefaultPurchases"; This._uuidOr($divisionUUID))
	End if
	$uuid:=($account=Null) ? This._noUUID : $account.UUID

	// the ga_ledger.post spec of a saved bill or credit (lines read from the database)
Function _spec($bill : cs.BillEntity)->$spec : Object
	var $lines : Collection
	var $division; $supplierUUID; $text; $accountUUID : Text
	var $byAccount : Object
	var $e : cs.BillLineEntity
	var $line : Object
	var $swap; $amount : Real
	var $account : cs.GLAccountEntity
	var $credit : Boolean

	$credit:=This.isCredit($bill)
	$division:=This._uuidOr($bill.UUID_Division)
	$supplierUUID:=$bill.UUID_Supplier
	$text:=This.kindText($bill)+" #"+String($bill.billNum)+(($bill.supplier=Null) ? "" : " - "+$bill.supplier.name)+((String($bill.supplierRef)="") ? "" : " - ref "+$bill.supplierRef)

	$lines:=New collection
	// A/P: credit for a bill (we owe), debit for a supplier credit (we owe less)
	$amount:=Round($bill.billTotal; 2)
	$lines.push(New object("UUID_GLAccount"; cs.ga_ledger.me.defaultAccount("DefaultA/P"; $division).UUID; \
		"debit"; $credit ? $amount : 0; "credit"; $credit ? 0 : $amount; "memo"; $text; "UUID_Supplier"; $supplierUUID))
	// one line per account (tax goes with the line it is on, as in legacy)
	$byAccount:=New object
	For each ($e; ds.BillLine.query("UUID_Bill = :1"; $bill.UUID))
		$accountUUID:=$e.UUID_GLAccount
		If (This._isEmpty($accountUUID))
			$accountUUID:=This._defaultAccountUUID($bill.kind; $division)
		End if
		$byAccount[$accountUUID]:=Num($byAccount[$accountUUID])+$e.amount+$e.tax
	End for each
	For each ($accountUUID; $byAccount)
		$amount:=Round($byAccount[$accountUUID]; 2)
		If ($amount#0)
			$account:=ds.GLAccount.get($accountUUID)
			$lines.push(New object("UUID_GLAccount"; $accountUUID; "debit"; $credit ? 0 : $amount; "credit"; $credit ? $amount : 0; \
				"memo"; ($account=Null) ? $text : $account.label+" - "+$text; "UUID_Supplier"; $supplierUUID))
		End if
	End for each
	// a negative line (a correction inside the bill) goes in the other column
	For each ($line; $lines)
		If ($line.debit<0) || ($line.credit<0)
			$swap:=-$line.debit
			$line.debit:=-$line.credit
			$line.credit:=$swap
		End if
	End for each
	$spec:=New object("type"; "Bill"; "sourceDataclass"; "Bill"; "sourceUUID"; $bill.UUID; \
		"date"; This.accountingDate($bill); "memo"; $text+((String($bill.memo)="") ? "" : " - "+Substring($bill.memo; 1; 120)); "divisionUUID"; $division; "lines"; $lines)

Function _isEmpty($uuid : Text)->$empty : Boolean
	$empty:=($uuid="") || ($uuid=This._noUUID)

	// a UUID or an entity (its UUID); the empty link when none
Function _uuidOr($value : Variant)->$uuid : Text
	Case of
		: (Value type($value)=Is object) && ($value#Null)
			$uuid:=String($value.UUID)
		: (Value type($value)=Is text)
			$uuid:=$value
	End case
	If (This._isEmpty($uuid))
		$uuid:=This._noUUID
	End if
