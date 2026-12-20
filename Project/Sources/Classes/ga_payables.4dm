// ga_payables: money paid out (Disbursement, Phase 2): bill payments, checks written without a
// bill, customer refunds; their check numbers and voids.
//
// For someone new to accounting:
// - A BILL PAYMENT pays one supplier's open bills (QuickBooks "Pay Bills"). We may also use the
//   SUPPLIER CREDITS it gave us: they are taken off, so the money paid is bills - credits. Paid
//   by the DISCOUNT DATE, a bill on "2% 10 Net 30" may be paid 2% less: that 2% is a DISCOUNT
//   EARNED (income). Its entry (ga_ledger.post, type "Payment", dated the payment date):
//     Dr  Accounts payable (supplier) ... what the bills get, less the credits used: we owe less
//     Cr  the bank (or the credit card) .. the money paid
//     Cr  Discounts earned ............... the discounts taken
// - A CHECK (QuickBooks "Write Checks") pays something with no bill: a one-time repair, a fee.
//     Dr  the account of each line (an expense, an asset) / Cr the bank
//   A bill is never paid with a plain check (it would stay open in Payables): a check line cannot
//   use the Accounts payable account, and a supplier with open bills is sent to Pay bills.
// - A CUSTOMER REFUND gives back by check a credit a customer has with us: what is left of a
//   credit memo (Dr Accounts receivable) or money it paid and we did not use (Dr Customer
//   advances) / Cr the bank.
// - The METHOD: Check (a number from the bank's check book, printed on check paper), Credit card
//   (the money comes from a credit-card account, a debt we pay later: Cr that account), ACH or
//   wire transfer (straight from the bank, no check).
// - A CHECK NUMBER is given at the save: the next number of the bank account
//   (GLAccount.moreData.bank.nextCheckNumber, which legacy kept per bank), or the one typed. A
//   number used once on a bank, void checks included, is never used again on it.
// - VOID: a payment is voided, never deleted: its entry is voided, the bills and credits it used
//   are open again, the check keeps its number and shows Void in the check register (legacy had
//   no void, it zeroed the check).
//
// Disbursement.kind: "BillPayment", "Check", "Refund". Lines (DisbursementLine.kind):
// "Bill" (UUID_Bill, amount taken off the bill, discountTaken), "Credit" (UUID_Bill of a supplier
// credit, amount used), "Expense" (UUID_GLAccount, description, amount), "CreditMemo"
// (UUID_CreditMemo, amount refunded), "Advance" (money credit refunded; UUID_CustomerPayment: the
// payment the credit came from, for information).
// Status: "" new, "Posted" (saved = posted), "Void".
singleton Class constructor
	This._noUUID:="0"*32
	This.money:="###,###,##0.00"


	// MARK: - Reference lists

Function kinds()->$kinds : Collection
	$kinds:=New collection(\
		New object("kind"; "BillPayment"; "label"; "Bill payment"); \
		New object("kind"; "Check"; "label"; "Check (no bill)"); \
		New object("kind"; "Refund"; "label"; "Customer refund"))

Function kindLabel($kind : Text)->$label : Text
	var $o : Object
	$o:=This.kinds().query("kind = :1"; $kind).first()
	$label:=($o=Null) ? $kind : $o.label

Function methods()->$methods : Collection
	$methods:=New collection(\
		New object("method"; "Check"; "label"; "Check"); \
		New object("method"; "Credit card"; "label"; "Credit card"); \
		New object("method"; "ACH"; "label"; "ACH transfer"); \
		New object("method"; "Wire"; "label"; "Wire transfer"))

	// the accounts the money can come from: credit-card accounts for a card, else bank accounts
Function payingAccounts($method : Text)->$accounts : cs.GLAccountSelection
	$accounts:=ds.GLAccount.query("removed = :1 AND accountType = :2"; False; ($method="Credit card") ? "Credit Card" : "Bank").orderBy("glac asc")

	// the account a new payment takes: the default bank (role DefaultBank), else the first bank
Function defaultAccountUUID($method : Text)->$uuid : Text
	var $account : cs.GLAccountEntity
	If ($method#"Credit card")
		$account:=cs.ga_ledger.me.defaultAccount("DefaultBank"; "")
	End if
	If ($account=Null)
		$account:=This.payingAccounts($method).first()
	End if
	$uuid:=($account=Null) ? This._noUUID : $account.UUID


	// MARK: - State

Function isPosted($payment : cs.DisbursementEntity)->$posted : Boolean
	$posted:=($payment#Null) && ($payment.status="Posted")

Function stateText($payment : cs.DisbursementEntity)->$text : Text
	Case of
		: ($payment=Null)
		: ($payment.status="Void")
			$text:="Void"
		: ($payment.status="Posted")
			$text:=(($payment.method="Check") && ($payment.printedStmp=0)) ? "To print" : "Posted"
		Else
			$text:="New"
	End case

Function accountingDate($payment : cs.DisbursementEntity)->$date : Date
	$date:=$payment.payDate
	If ($date=!00-00-00!)
		$date:=Current date
	End if

	// the name printed on the check: the payee typed, else the supplier's or the customer's
Function payeeText($payment : cs.DisbursementEntity)->$text : Text
	Case of
		: (String($payment.payeeName)#"")
			$text:=$payment.payeeName
		: ($payment.supplier#Null)
			$text:=$payment.supplier.name
		: ($payment.customer#Null)
			$text:=$payment.customer.name
	End case

	// the address printed under the payee: the remit-to address of a supplier (else its main one),
	// the main address of a customer
Function addressOf($entity : 4D.Entity)->$text : Text
	var $addresses : Collection
	var $address; $d : Object
	var $lines : Collection
	If ($entity=Null) || ($entity.contactDetails=Null) || ($entity.contactDetails.addresses=Null)
		return
	End if
	$addresses:=$entity.contactDetails.addresses
	$address:=$addresses.query("type = :1"; "remit").first()
	If ($address=Null) || ($address.detail=Null) || ((String($address.detail.street_1)="") && (String($address.detail.city)=""))
		$address:=$addresses.query("type = :1"; "main").first()
	End if
	If ($address=Null) || ($address.detail=Null)
		return
	End if
	$d:=$address.detail
	$lines:=New collection
	If (String($d.street_1)#"")
		$lines.push(String($d.street_1))
	End if
	If (String($d.street_2)#"")
		$lines.push(String($d.street_2))
	End if
	If ((String($d.city)+String($d.state)+String($d.postcode))#"")
		$lines.push(String($d.city)+((String($d.state)="") ? "" : ", "+String($d.state))+((String($d.postcode)="") ? "" : " "+String($d.postcode)))
	End if
	$text:=$lines.join("\r")


	// MARK: - Rows of the panel

	// The bills of the supplier still open (as if this payment did not exist), with what it pays
	// of each. $all False: only the ones it pays. Row: {UUID_Bill; number; reference; date; due;
	// discountDate; original; open; discountOffered; apply; discount}
Function billRows($payment : cs.DisbursementEntity; $all : Boolean)->$rows : Collection
	$rows:=This._billLikeRows($payment; "Bill"; $all)

	// the supplier credits not used up, with what this payment uses ({...; use})
Function creditRows($payment : cs.DisbursementEntity; $all : Boolean)->$rows : Collection
	$rows:=This._billLikeRows($payment; "Credit"; $all)

Function _billLikeRows($payment : cs.DisbursementEntity; $kind : Text; $all : Boolean)->$rows : Collection
	var $bill : cs.BillEntity
	var $mine : Object
	var $line : cs.DisbursementLineEntity
	var $paymentUUID : Text
	var $open : Real
	var $row : Object
	var $bills : cs.BillSelection
	$rows:=New collection
	If ($payment=Null) || This._isEmpty(String($payment.UUID_Supplier)) || ($payment.kind#"BillPayment")
		return
	End if
	$paymentUUID:=String($payment.UUID)
	$mine:=New object
	If (Not(This._isEmpty($paymentUUID)))
		For each ($line; ds.DisbursementLine.query("UUID_Disbursement = :1 AND kind = :2"; $paymentUUID; $kind))
			$mine[$line.UUID_Bill]:=New object("amount"; $line.amount; "discount"; $line.discountTaken)
		End for each
	End if
	$bills:=ds.Bill.query("UUID_Supplier = :1 AND kind = :2 AND status = :3"; $payment.UUID_Supplier; $kind; "Posted").orderBy("dueStmp asc, billStmp asc, billNum asc")
	For each ($bill; $bills)
		// open as if this payment did not exist (a saved payment is in the books)
		$open:=Round($bill.postedTotal-cs.ga_bills.me.paidAmount($bill; !00-00-00!; $paymentUUID); 2)
		If ($mine[$bill.UUID]=Null) && (($open<=0) || Not($all))
			continue
		End if
		$row:=New object("UUID_Bill"; $bill.UUID; "number"; String($bill.billNum); "reference"; $bill.supplierRef; \
			"date"; $bill.billDate; "due"; $bill.dueDate; "discountDate"; $bill.discountDate; "original"; Round($bill.postedTotal; 2); \
			"open"; $open; "discountOffered"; cs.ga_bills.me.discountOffered($bill; This.accountingDate($payment)))
		If ($kind="Bill")
			$row.apply:=($mine[$bill.UUID]=Null) ? 0 : Round($mine[$bill.UUID].amount; 2)
			$row.discount:=($mine[$bill.UUID]=Null) ? 0 : Round($mine[$bill.UUID].discount; 2)
		Else
			$row.use:=($mine[$bill.UUID]=Null) ? 0 : Round($mine[$bill.UUID].amount; 2)
		End if
		$rows.push($row)
	End for each

	// the expense lines of a check: {UUID; UUID_GLAccount; accountText; description; amount}
Function expenseRows($payment : cs.DisbursementEntity)->$rows : Collection
	var $line : cs.DisbursementLineEntity
	var $row : Object
	$rows:=New collection
	If ($payment=Null) || This._isEmpty(String($payment.UUID))
		return
	End if
	For each ($line; ds.DisbursementLine.query("UUID_Disbursement = :1 AND kind = :2"; $payment.UUID; "Expense").orderBy("lineNum asc"))
		$row:=New object("UUID"; $line.UUID; "UUID_GLAccount"; $line.UUID_GLAccount; "accountText"; ""; "description"; $line.description; "amount"; $line.amount)
		This.decorate($row)
		$rows.push($row)
	End for each

Function newExpenseRow()->$row : Object
	$row:=New object("UUID"; ""; "UUID_GLAccount"; This._noUUID; "accountText"; ""; "description"; ""; "amount"; 0)

Function decorate($row : Object)
	var $account : cs.GLAccountEntity
	If (Not(This._isEmpty(String($row.UUID_GLAccount))))
		$account:=ds.GLAccount.get($row.UUID_GLAccount)
	End if
	$row.accountText:=($account=Null) ? "" : $account.label

	// The credits of the customer that can be refunded (as if this refund did not exist), with
	// what it refunds: its credit memos with credit left, and its money credit (payments not used).
	// Row: {kind "CreditMemo" | "Advance"; sourceUUID; number; date; description; open; refund}
Function refundRows($payment : cs.DisbursementEntity; $all : Boolean)->$rows : Collection
	var $memo : cs.CreditMemoEntity
	var $line : cs.DisbursementLineEntity
	var $mine : Object
	var $paymentUUID : Text
	var $open; $money; $moneyMine : Real
	$rows:=New collection
	If ($payment=Null) || This._isEmpty(String($payment.UUID_Customer)) || ($payment.kind#"Refund")
		return
	End if
	$paymentUUID:=String($payment.UUID)
	$mine:=New object
	If (Not(This._isEmpty($paymentUUID)))
		For each ($line; ds.DisbursementLine.query("UUID_Disbursement = :1"; $paymentUUID))
			Case of
				: ($line.kind="CreditMemo")
					$mine[$line.UUID_CreditMemo]:=Num($mine[$line.UUID_CreditMemo])+$line.amount
				: ($line.kind="Advance")
					$moneyMine:=$moneyMine+$line.amount
			End case
		End for each
	End if
	For each ($memo; ds.CreditMemo.query("UUID_Customer = :1 AND status = :2"; $payment.UUID_Customer; "Posted").orderBy("cmStmp asc, cmNum asc"))
		$open:=Round(cs.ga_creditMemos.me.creditLeft($memo)+((This.isPosted($payment)) ? Num($mine[$memo.UUID]) : 0); 2)
		If ($mine[$memo.UUID]=Null) && (($open<=0) || Not($all))
			continue
		End if
		$rows.push(New object("kind"; "CreditMemo"; "sourceUUID"; $memo.UUID; "number"; String($memo.cmNum); "date"; $memo.creditMemoDate; \
			"description"; "Credit memo "+String($memo.cmNum)+(($memo.reason="") ? "" : " - "+$memo.reason); "open"; $open; "refund"; Round(Num($mine[$memo.UUID]); 2)))
	End for each
	$money:=Round(cs.ga_receivables.me.customerCredit($payment.UUID_Customer; "")+(This.isPosted($payment) ? $moneyMine : 0); 2)
	If (($money>0) && $all) || ($moneyMine>0)
		$rows.push(New object("kind"; "Advance"; "sourceUUID"; ""; "number"; ""; "date"; !00-00-00!; \
			"description"; "Money received earlier and not used (customer credit)"; "open"; $money; "refund"; Round($moneyMine; 2)))
	End if

	// Fills Apply on the bills, oldest due first, with what is open (less the discount still
	// offered when $takeDiscounts), then uses the supplier credits.
Function autoApply($bills : Collection; $credits : Collection; $takeDiscounts : Boolean)
	var $row : Object
	For each ($row; $bills)
		$row.discount:=$takeDiscounts ? Num($row.discountOffered) : 0
		If ($row.discount>$row.open)
			$row.discount:=$row.open
		End if
		$row.apply:=Round($row.open-$row.discount; 2)
	End for each
	This.useCredits($bills; $credits)

	// uses the supplier credits, oldest first, up to what the bills get
Function useCredits($bills : Collection; $credits : Collection)
	var $row : Object
	var $left; $take : Real
	$left:=Round($bills.sum("apply"); 2)
	For each ($row; $credits)
		$take:=($row.open<$left) ? $row.open : $left
		$row.use:=Round(($take>0) ? $take : 0; 2)
		$left:=Round($left-$row.use; 2)
	End for each

	// the money paid by the payment with these rows
Function amountOf($payment : cs.DisbursementEntity; $bills : Collection; $credits : Collection; $expenses : Collection; $refunds : Collection)->$amount : Real
	$bills:=$bills || New collection
	$credits:=$credits || New collection
	$expenses:=$expenses || New collection
	$refunds:=$refunds || New collection
	Case of
		: ($payment.kind="BillPayment")
			$amount:=Round($bills.sum("apply")-$credits.sum("use"); 2)
		: ($payment.kind="Check")
			$amount:=Round($expenses.sum("amount"); 2)
		: ($payment.kind="Refund")
			$amount:=Round($refunds.sum("refund"); 2)
	End case


	// MARK: - Check numbers

	// the next check number of a bank: after its counter and after every number used on it
Function nextCheckNumber($bankUUID : Text)->$number : Integer
	var $bank : cs.GLAccountEntity
	var $used : Integer
	$bank:=ds.GLAccount.get($bankUUID)
	If ($bank#Null) && ($bank.moreData#Null) && ($bank.moreData.bank#Null)
		$number:=Num($bank.moreData.bank.nextCheckNumber)
	End if
	$used:=Num(ds.Disbursement.query("UUID_BankAccount = :1 AND method = :2"; $bankUUID; "Check").max("checkNumber"))
	If ($used>=$number)
		$number:=$used+1
	End if
	If ($number<=0)
		$number:=1001
	End if

	// the check of the same bank with that number (Null: free)
Function checkWithNumber($bankUUID : Text; $number : Integer; $excludeUUID : Text)->$other : cs.DisbursementEntity
	$other:=ds.Disbursement.query("UUID_BankAccount = :1 AND method = :2 AND checkNumber = :3 AND UUID # :4"; $bankUUID; "Check"; $number; $excludeUUID).first()

	// the bank's counter goes past $number (legacy RecordLastCheckNumber)
Function _recordCheckNumber($bankUUID : Text; $number : Integer; $date : Date)->$result : Object
	var $bank : cs.GLAccountEntity
	$result:=New object("success"; True)
	$bank:=ds.GLAccount.get($bankUUID)
	If ($bank=Null)
		return
	End if
	$bank.moreData:=$bank.moreData || New object
	$bank.moreData.bank:=$bank.moreData.bank || New object
	If (Num($bank.moreData.bank.nextCheckNumber)<=$number)
		$bank.moreData.bank.nextCheckNumber:=$number+1
		$bank.moreData.bank.lastCheckDate:=String($date; ISO date)
		$result:=$bank.save()
	End if


	// MARK: - Checks and saving

	// The problems of the payment with these rows ($result.errors: Save is refused), what only
	// warns, and the amount.
Function checkPayment($payment : cs.DisbursementEntity; $bills : Collection; $credits : Collection; $expenses : Collection; $refunds : Collection)->$result : Object
	var $errors; $warnings : Collection
	var $row : Object
	var $date : Date
	var $old; $other : cs.DisbursementEntity
	var $account; $ap : cs.GLAccountEntity
	var $amount; $max : Real
	var $n : Integer
	var $bill : cs.BillEntity

	$errors:=New collection
	$warnings:=New collection
	$bills:=$bills || New collection
	$credits:=$credits || New collection
	$expenses:=$expenses || New collection
	$refunds:=$refunds || New collection
	$date:=$payment.payDate

	If ($payment.status="Void")
		$errors.push("The payment is void.")
	End if
	If ($date=!00-00-00!)
		$errors.push("The payment has no date.")
	Else
		If (Not(cs.ga_ledger.me.isOpen($date)))
			$errors.push("The books are closed up to "+String(cs.ga_ledger.me.closingDate())+": a payment dated "+String($date)+" cannot be recorded or changed.")
		End if
	End if
	If (Not(This._isEmpty(String($payment.UUID))))
		$old:=ds.Disbursement.get($payment.UUID)
		If ($old#Null) && This.isPosted($old) && Not(cs.ga_ledger.me.isOpen($old.payDate))
			$errors.push("This payment is dated "+String($old.payDate)+", in a closed period: it is locked.")
		End if
	End if

	// the payee
	Case of
		: ($payment.kind="BillPayment")
			If (This._isEmpty(String($payment.UUID_Supplier))) || ($payment.supplier=Null)
				$errors.push("Choose the supplier.")
			End if
		: ($payment.kind="Refund")
			If (This._isEmpty(String($payment.UUID_Customer))) || ($payment.customer=Null)
				$errors.push("Choose the customer.")
			End if
		: ($payment.kind="Check")
			If (This.payeeText($payment)="")
				$errors.push("Choose the payee (a supplier, a customer, or type a name).")
			End if
	End case

	// the account the money comes from
	$account:=$payment.bankAccount
	Case of
		: ($account=Null)
			$errors.push(($payment.method="Credit card") ? "Choose the credit card account." : "Choose the bank account.")
		: ($account.removed)
			$errors.push("Account "+$account.label+" is inactive.")
		: ($payment.method="Credit card") && ($account.accountType#"Credit Card")
			$errors.push("A credit card payment comes from an account of type Credit Card.")
		: ($payment.method#"Credit card") && ($account.accountType#"Bank")
			$errors.push("The money comes from an account of type Bank.")
	End case
	If ($payment.method="Check")
		Case of
			: ($payment.checkNumber<0)
				$errors.push("A check number is never negative.")
			: ($payment.checkNumber>0) && ($account#Null)
				$other:=This.checkWithNumber($account.UUID; $payment.checkNumber; String($payment.UUID))
				If ($other#Null)
					$errors.push("Check "+String($payment.checkNumber)+" of "+$account.label+" is already used (payment #"+String($other.number)+((String($other.status)="Void") ? ", void" : "")+").")
				End if
		End case
	End if

	// the rows
	Case of
		: ($payment.kind="BillPayment")
			For each ($row; $bills)
				$row.apply:=Round(Num($row.apply); 2)
				$row.discount:=Round(Num($row.discount); 2)
				Case of
					: ($row.apply<0) || ($row.discount<0)
						$errors.push("Bill "+String($row.number)+": amounts are never negative.")
					: (Round($row.apply+$row.discount; 2)>$row.open)
						$errors.push("Bill "+String($row.number)+": "+String($row.apply+$row.discount; This.money)+" paid, but only "+String($row.open; This.money)+" is open.")
				End case
				If ($row.discount>0) && ($row.discount>Num($row.discountOffered))
					$warnings.push("Bill "+String($row.number)+": the discount ("+String($row.discount; This.money)+") is more than its terms offer on the payment date ("+String(Num($row.discountOffered); This.money)+").")
				End if
			End for each
			For each ($row; $credits)
				$row.use:=Round(Num($row.use); 2)
				Case of
					: ($row.use<0)
						$errors.push("Credit "+String($row.number)+": the amount used is never negative.")
					: ($row.use>$row.open)
						$errors.push("Credit "+String($row.number)+": "+String($row.use; This.money)+" used, but only "+String($row.open; This.money)+" is left.")
				End case
			End for each
			If ($bills.query("apply > :1 OR discount > :1"; 0).length=0)
				$errors.push("Pay at least one bill: type what it gets in Pay (or Actions > Pay all the bills).")
			End if
			If (($bills.sum("discount")>0) || (Round($bills.sum("apply")-$credits.sum("use"); 2)>0))
				$ap:=cs.ga_ledger.me.defaultAccount("DefaultA/P"; "")
				If ($ap=Null)
					$errors.push("No account has the role Accounts payable (Chart of Accounts).")
				End if
			End if
			If ($bills.sum("discount")>0) && (cs.ga_ledger.me.defaultAccount("DefaultDisountIncome"; "")=Null)
				$errors.push("No account has the role Discounts earned (Chart of Accounts): needed for the discounts taken.")
			End if
		: ($payment.kind="Check")
			$ap:=cs.ga_ledger.me.defaultAccount("DefaultA/P"; "")
			For each ($row; $expenses)
				$n:=$n+1
				$row.amount:=Round(Num($row.amount); 2)
				If ($row.amount=0)
					continue
				End if
				Case of
					: (This._isEmpty(String($row.UUID_GLAccount)))
						$errors.push("Line "+String($n)+" has no account.")
					: ($ap#Null) && ($row.UUID_GLAccount=$ap.UUID)
						$errors.push("Line "+String($n)+" is on Accounts payable: a bill is paid with Pay bills, never with a check (it would stay open). Use Actions > Pay this supplier's bills instead.")
				End case
			End for each
			If ($payment.supplier#Null) && (cs.ga_bills.me.openOf($payment.UUID_Supplier; "Bill").length>0)
				$warnings.push($payment.supplier.name+" has open bills: to pay them, use Actions > Pay this supplier's bills instead (a check does not close a bill).")
			End if
		: ($payment.kind="Refund")
			For each ($row; $refunds)
				$row.refund:=Round(Num($row.refund); 2)
				Case of
					: ($row.refund<0)
						$errors.push(String($row.description)+": the amount refunded is never negative.")
					: ($row.refund>$row.open)
						$errors.push(String($row.description)+": "+String($row.refund; This.money)+" refunded, but only "+String($row.open; This.money)+" is left.")
				End case
			End for each
			If ($refunds.query("refund > :1 AND kind = :2"; 0; "CreditMemo").length>0) && (cs.ga_ledger.me.defaultAccount("DefaultA/R"; "")=Null)
				$errors.push("No account has the role Accounts receivable (Chart of Accounts).")
			End if
			If ($refunds.query("refund > :1 AND kind = :2"; 0; "Advance").length>0) && (cs.ga_ledger.me.defaultAccount("DefaultCustomerAdvance"; "")=Null)
				$errors.push("No account has the role Customer advances (Chart of Accounts).")
			End if
	End case
	$amount:=This.amountOf($payment; $bills; $credits; $expenses; $refunds)
	Case of
		: ($amount<0)
			$errors.push("The credits used ("+String($credits.sum("use"); This.money)+") are more than what the bills get ("+String($bills.sum("apply"); This.money)+").")
		: ($amount=0) && ($payment.kind#"BillPayment")
			$errors.push("The payment is 0: "+(($payment.kind="Check") ? "add a line (Actions) and type its amount." : "type what is refunded."))
		: ($amount=0) && ($payment.method="Check")
			$warnings.push("No money is paid (the credits cover the bills): no check is printed.")
	End case
	$result:=New object("success"; $errors.length=0; "errors"; $errors; "warnings"; $warnings; "amount"; $amount)

	// Writes the payment (number, amount, check number, payee, status) and its lines, then its
	// entry, the bank's check counter, the buy-order lines it pays and the transaction rows.
	// Call it inside a transaction (the panel's, or your own), after checkPayment.
Function writePayment($payment : cs.DisbursementEntity; $bills : Collection; $credits : Collection; $expenses : Collection; $refunds : Collection)->$result : Object
	var $row; $save : Object
	var $line : cs.DisbursementLineEntity
	var $touched; $previous : Collection
	var $n : Integer

	$result:=New object("success"; True; "errors"; New collection)
	$bills:=$bills || New collection
	$credits:=$credits || New collection
	$expenses:=$expenses || New collection
	$refunds:=$refunds || New collection
	If ($payment.number=0)
		$payment.number:=This.nextNumber()
	End if
	$payment.amount:=This.amountOf($payment; $bills; $credits; $expenses; $refunds)
	If ($payment.method="Check") && ($payment.amount>0) && ($payment.checkNumber=0)
		$payment.checkNumber:=This.nextCheckNumber($payment.UUID_BankAccount)
	End if
	If ($payment.method#"Check")
		$payment.checkNumber:=0
	End if
	If (String($payment.payeeName)="")
		$payment.payeeName:=This.payeeText($payment)
	End if
	If (String($payment.payeeAddress)="")
		$payment.payeeAddress:=This.addressOf(($payment.supplier#Null) ? $payment.supplier : $payment.customer)
	End if
	$payment.status:="Posted"
	If ($payment.postedStmp=0)
		$payment.postedStmp:=cs.sfw_stmp.me.now()
		$payment.UUID_PostedBy:=cs.ga_ledger.me._currentUserUUID()
	End if
	$save:=$payment.save()
	If (Not($save.success))
		$result.success:=False
		$result.errors.push("The payment could not be saved: "+String($save.statusText))
		return
	End if

	// the lines: rewritten (what they touched before is refreshed too)
	$previous:=ds.DisbursementLine.query("UUID_Disbursement = :1"; $payment.UUID).distinct("UUID_Bill")
	ds.DisbursementLine.query("UUID_Disbursement = :1"; $payment.UUID).drop()
	Case of
		: ($payment.kind="BillPayment")
			For each ($row; $bills)
				If (Round(Num($row.apply)+Num($row.discount); 2)#0)
					$n:=$n+1
					$result:=This._newLine($payment; $n; "Bill"; New object("UUID_Bill"; $row.UUID_Bill; "amount"; $row.apply; "discountTaken"; $row.discount; "description"; "Bill "+String($row.number)+" "+String($row.reference)); $result)
				End if
			End for each
			For each ($row; $credits)
				If (Round(Num($row.use); 2)#0)
					$n:=$n+1
					$result:=This._newLine($payment; $n; "Credit"; New object("UUID_Bill"; $row.UUID_Bill; "amount"; $row.use; "description"; "Supplier credit "+String($row.number)+" "+String($row.reference)); $result)
				End if
			End for each
		: ($payment.kind="Check")
			For each ($row; $expenses)
				If (Round(Num($row.amount); 2)#0)
					$n:=$n+1
					$result:=This._newLine($payment; $n; "Expense"; New object("UUID_GLAccount"; $row.UUID_GLAccount; "amount"; $row.amount; "description"; String($row.description)); $result)
					$row.UUID:=String($result.lineUUID)
				End if
			End for each
		: ($payment.kind="Refund")
			For each ($row; $refunds)
				If (Round(Num($row.refund); 2)#0)
					$n:=$n+1
					If ($row.kind="CreditMemo")
						$result:=This._newLine($payment; $n; "CreditMemo"; New object("UUID_CreditMemo"; $row.sourceUUID; "amount"; $row.refund; "description"; String($row.description)); $result)
					Else
						$result:=This._newLine($payment; $n; "Advance"; New object("UUID_CustomerPayment"; This._lastCreditPaymentUUID($payment.UUID_Customer); "amount"; $row.refund; "description"; String($row.description)); $result)
					End if
				End if
			End for each
	End case
	If (Not($result.success))
		return
	End if

	// the books, the check counter, the buy orders, the lists
	$result:=cs.ga_ledger.me.post(This._spec($payment))
	If ($result.success) && ($payment.method="Check") && ($payment.checkNumber>0)
		$save:=This._recordCheckNumber($payment.UUID_BankAccount; $payment.checkNumber; $payment.payDate)
		If (Not($save.success))
			$result.success:=False
			$result.errors.push("The check number of the bank could not be saved: "+String($save.statusText))
		End if
	End if
	If ($result.success)
		$touched:=ds.DisbursementLine.query("UUID_Disbursement = :1"; $payment.UUID).distinct("UUID_Bill")
		$touched.combine($previous)
		This._syncBuyLines($touched.distinct())
		This._refreshRows($payment; $previous)
	End if

Function _newLine($payment : cs.DisbursementEntity; $n : Integer; $kind : Text; $values : Object; $result : Object)->$out : Object
	var $line : cs.DisbursementLineEntity
	var $save : Object
	$out:=$result
	$line:=ds.DisbursementLine.new()
	$line.UUID_Disbursement:=$payment.UUID
	$line.lineNum:=$n
	$line.kind:=$kind
	$line.UUID_Bill:=This._uuidOr($values.UUID_Bill)
	$line.UUID_GLAccount:=This._uuidOr($values.UUID_GLAccount)
	$line.UUID_CreditMemo:=This._uuidOr($values.UUID_CreditMemo)
	$line.UUID_CustomerPayment:=This._uuidOr($values.UUID_CustomerPayment)
	$line.description:=String($values.description)
	$line.amount:=Round(Num($values.amount); 2)
	$line.discountTaken:=Round(Num($values.discountTaken); 2)
	$line.moreData:=New object
	$save:=$line.save()
	If (Not($save.success))
		$out.success:=False
		$out.errors.push("Line "+String($n)+" could not be saved: "+String($save.statusText))
	End if
	$out.lineUUID:=$line.UUID

	// the next free payment number (counter "Disbursement")
Function nextNumber()->$number : Integer
	var $counter : cs.sfw_CounterEntity
	$number:=ds.sfw_Counter.getNextValue("Disbursement")
	If (ds.Disbursement.query("number = :1"; $number).length>0)
		$number:=Num(ds.Disbursement.all().max("number"))+1
		$counter:=ds.sfw_Counter.query("ident = :1"; "Disbursement").first()
		If ($counter#Null)
			$counter.currentValue:=$number
			$counter.save()
		End if
	End if


	// MARK: - Customer refunds (used by ga_receivables, ga_creditMemos, ga_customerTransactions)

	// what posted refunds gave back of a credit memo ($asOf: refunds dated on or before it)
Function refundedOnMemo($memoUUID : Text; $asOf : Date)->$amount : Real
	var $lines : cs.DisbursementLineSelection
	$lines:=ds.DisbursementLine.query("UUID_CreditMemo = :1 AND kind = :2 AND disbursement.status = :3"; $memoUUID; "CreditMemo"; "Posted")
	If ($asOf#!00-00-00!)
		$lines:=$lines.query("disbursement.payStmp <= :1"; cs.sfw_stmp.me.build($asOf; ?23:59:59?))
	End if
	$amount:=Round($lines.sum("amount"); 2)

	// what posted refunds gave back of the customer's money credit ($asOf: refunds dated on or before it)
Function refundedMoney($customerUUID : Text; $asOf : Date)->$amount : Real
	var $lines : cs.DisbursementLineSelection
	$lines:=ds.DisbursementLine.query("kind = :1 AND disbursement.UUID_Customer = :2 AND disbursement.status = :3"; "Advance"; $customerUUID; "Posted")
	If ($asOf#!00-00-00!)
		$lines:=$lines.query("disbursement.payStmp <= :1"; cs.sfw_stmp.me.build($asOf; ?23:59:59?))
	End if
	$amount:=Round($lines.sum("amount"); 2)

Function _lastCreditPaymentUUID($customerUUID : Text)->$uuid : Text
	var $p : cs.CustomerPaymentEntity
	$p:=ds.CustomerPayment.query("UUID_Customer = :1 AND status = :2 AND unappliedAmount > :3"; $customerUUID; "Posted"; 0).orderBy("paymentStmp desc").first()
	$uuid:=($p=Null) ? This._noUUID : $p.UUID


	// MARK: - Void

	// Voids a saved payment in its own transaction: the entry is voided, the bills and credits
	// are open again, the check keeps its number. Refused in a closed period.
Function voidPayment($payment : cs.DisbursementEntity)->$result : Object
	var $res; $save : Object
	var $bills : Collection
	$result:=New object("success"; False; "errors"; This.checkVoid($payment))
	If ($result.errors.length>0)
		return
	End if
	$bills:=ds.DisbursementLine.query("UUID_Disbursement = :1"; $payment.UUID).distinct("UUID_Bill")
	ds.startTransaction()
	$res:=cs.ga_ledger.me.unpost("Disbursement"; $payment.UUID)
	If ($res.success)
		$payment.status:="Void"
		$payment.moreData:=$payment.moreData || New object
		$payment.moreData.voidedAt:=cs.sfw_stmp.me.now()
		$payment.moreData.voidedBy:=String(cs.sfw_userManager.me.info.name)
		$save:=$payment.save()
		If (Not($save.success))
			$res.success:=False
			$res.errors.push("The payment could not be saved: "+String($save.statusText))
		Else
			This._syncBuyLines($bills)
			This._refreshRows($payment; New collection)
		End if
	End if
	If (Not($res.success))
		ds.cancelTransaction()
		$payment.reload()
		$result.errors:=$res.errors
		return
	End if
	ds.validateTransaction()
	$result.success:=True

Function checkVoid($payment : cs.DisbursementEntity)->$errors : Collection
	$errors:=New collection
	Case of
		: ($payment=Null)
			$errors.push("No payment.")
		: ($payment.status="Void")
			$errors.push("The payment is already void.")
		: ($payment.status#"Posted")
			$errors.push("The payment is not saved.")
		: (Not(cs.ga_ledger.me.isOpen($payment.payDate)))
			$errors.push("The payment is dated "+String($payment.payDate)+", in a closed period (books closed up to "+String(cs.ga_ledger.me.closingDate())+").")
	End case


	// MARK: - Private

	// The buy-order lines of the bills: paid date, check number and amount paid follow the
	// payments, as legacy showed them on the buy order (paymentBlock, amountHeld), so a buy order
	// can be closed once its lines are paid. The amount imported from legacy (T_paid) is kept in
	// moreData.ap.legacyPaid the first time.
Function _syncBuyLines($billUUIDs : Collection)
	var $billUUID : Text
	var $boLine : cs.BuyingOrderLineEntity
	var $bLine : cs.BillLineEntity
	var $bill : cs.BillEntity
	var $boLineUUIDs : Collection
	var $paid; $share; $open : Real
	var $last : cs.DisbursementEntity
	var $allPaid : Boolean
	var $lastDate : Date
	$boLineUUIDs:=New collection
	For each ($billUUID; $billUUIDs)
		If (This._isEmpty($billUUID))
			continue
		End if
		$boLineUUIDs.combine(ds.BillLine.query("UUID_Bill = :1"; $billUUID).distinct("UUID_BuyingOrderLine"))
	End for each
	For each ($billUUID; $boLineUUIDs.distinct())
		If (This._isEmpty($billUUID))
			continue
		End if
		$boLine:=ds.BuyingOrderLine.get($billUUID)
		If ($boLine=Null)
			continue
		End if
		$boLine.moreData:=$boLine.moreData || New object
		If ($boLine.moreData.ap=Null)
			$boLine.moreData.ap:=New object("legacyPaid"; Num($boLine.amountPaid); "legacyPaidDate"; String($boLine.paidDate; ISO date); "legacyCheck"; Num($boLine.checkNumber))
		End if
		$paid:=Num($boLine.moreData.ap.legacyPaid)
		$allPaid:=True
		$lastDate:=!00-00-00!
		$last:=Null
		For each ($bLine; ds.BillLine.query("UUID_BuyingOrderLine = :1 AND bill.status = :2 AND bill.kind = :3"; $boLine.UUID; "Posted"; "Bill"))
			$bill:=$bLine.bill
			// the line's share of what was paid on its bill
			$share:=($bill.postedTotal=0) ? 0 : ($bLine.amount+$bLine.tax)/$bill.postedTotal
			$paid:=$paid+(cs.ga_bills.me.paidAmount($bill)*$share)
			$open:=cs.ga_bills.me.openAmount($bill)
			If ($open>0)
				$allPaid:=False
			End if
			For each ($last; ds.Disbursement.query("lines.UUID_Bill = :1 AND status = :2"; $bill.UUID; "Posted").orderBy("payStmp desc").slice(0; 1))
				If ($last.payDate>$lastDate)
					$lastDate:=$last.payDate
					$boLine.checkNumber:=$last.checkNumber
				End if
			End for each
		End for each
		$boLine.amountPaid:=Round($paid; 2)
		If ($allPaid) && ($lastDate#!00-00-00!)
			$boLine.paidDate:=$lastDate
		Else
			If ($lastDate=!00-00-00!)
				$boLine.checkNumber:=Num($boLine.moreData.ap.legacyCheck)
			End if
			$boLine.paidDate:=Date(String($boLine.moreData.ap.legacyPaidDate))
		End if
		$boLine.save()
	End for each

	// the rows of Expense Transactions (payment, bills, credits) and, for a refund, of Sales
	// Transactions (the refund, the memos and the customer's payments)
Function _refreshRows($payment : cs.DisbursementEntity; $previousBills : Collection)
	var $uuid : Text
	cs.ga_supplierTransactions.me.refreshDisbursement($payment.UUID)
	For each ($uuid; $previousBills || New collection)
		cs.ga_supplierTransactions.me.refreshBill($uuid)
	End for each
	If ($payment.kind="Refund")
		cs.ga_customerTransactions.me.refreshRefund($payment.UUID)
	End if

	// the ga_ledger.post spec of a saved payment (lines read from the database)
Function _spec($payment : cs.DisbursementEntity)->$spec : Object
	var $lines : Collection
	var $text; $division; $supplierUUID; $customerUUID; $accountUUID : Text
	var $line : cs.DisbursementLineEntity
	var $ap; $discounts; $cash; $amount : Real
	var $byAccount : Object
	var $account : cs.GLAccountEntity

	$division:=This._uuidOr($payment.UUID_Division)
	$supplierUUID:=This._uuidOr($payment.UUID_Supplier)
	$customerUUID:=This._uuidOr($payment.UUID_Customer)
	$text:=This.kindLabel($payment.kind)+" #"+String($payment.number)+" - "+This.payeeText($payment)+(($payment.checkNumber>0) ? " - check "+String($payment.checkNumber) : " - "+$payment.method)
	$lines:=New collection
	$cash:=Round($payment.amount; 2)
	Case of
		: ($payment.kind="BillPayment")
			For each ($line; $payment.lines)
				Case of
					: ($line.kind="Bill")
						$ap:=$ap+$line.amount+$line.discountTaken
						$discounts:=$discounts+$line.discountTaken
					: ($line.kind="Credit")
						$ap:=$ap-$line.amount  // the credit already lowered A/P when it was recorded
				End case
			End for each
			$ap:=Round($ap; 2)
			$discounts:=Round($discounts; 2)
			If ($ap#0)
				$lines.push(New object("UUID_GLAccount"; cs.ga_ledger.me.defaultAccount("DefaultA/P"; $division).UUID; "debit"; $ap; "credit"; 0; "memo"; $text; "UUID_Supplier"; $supplierUUID))
			End if
			If ($discounts#0)
				$lines.push(New object("UUID_GLAccount"; cs.ga_ledger.me.defaultAccount("DefaultDisountIncome"; $division).UUID; "debit"; 0; "credit"; $discounts; "memo"; "Early payment discounts - "+$text; "UUID_Supplier"; $supplierUUID))
			End if
		: ($payment.kind="Check")
			$byAccount:=New object
			For each ($line; $payment.lines.query("kind = :1"; "Expense"))
				$byAccount[$line.UUID_GLAccount]:=Num($byAccount[$line.UUID_GLAccount])+$line.amount
			End for each
			For each ($accountUUID; $byAccount)
				$amount:=Round($byAccount[$accountUUID]; 2)
				If ($amount#0)
					$account:=ds.GLAccount.get($accountUUID)
					$lines.push(New object("UUID_GLAccount"; $accountUUID; "debit"; ($amount>0) ? $amount : 0; "credit"; ($amount<0) ? -$amount : 0; \
						"memo"; (($account=Null) ? "" : $account.label+" - ")+$text; "UUID_Supplier"; $supplierUUID; "UUID_Customer"; $customerUUID))
				End if
			End for each
		: ($payment.kind="Refund")
			$amount:=Round($payment.lines.query("kind = :1"; "CreditMemo").sum("amount"); 2)
			If ($amount#0)
				$lines.push(New object("UUID_GLAccount"; cs.ga_ledger.me.defaultAccount("DefaultA/R"; $division).UUID; "debit"; $amount; "credit"; 0; "memo"; "Credit memo refunded - "+$text; "UUID_Customer"; $customerUUID))
			End if
			$amount:=Round($payment.lines.query("kind = :1"; "Advance").sum("amount"); 2)
			If ($amount#0)
				$lines.push(New object("UUID_GLAccount"; cs.ga_ledger.me.defaultAccount("DefaultCustomerAdvance"; $division).UUID; "debit"; $amount; "credit"; 0; "memo"; "Customer credit refunded - "+$text; "UUID_Customer"; $customerUUID))
			End if
	End case
	If ($cash#0)
		$lines.push(New object("UUID_GLAccount"; $payment.UUID_BankAccount; "debit"; 0; "credit"; $cash; "memo"; $text; "UUID_Supplier"; $supplierUUID; "UUID_Customer"; $customerUUID))
	End if
	$spec:=New object("type"; "Payment"; "sourceDataclass"; "Disbursement"; "sourceUUID"; $payment.UUID; \
		"date"; This.accountingDate($payment); "memo"; $text+((String($payment.memo)="") ? "" : " - "+Substring($payment.memo; 1; 120)); "divisionUUID"; $division; "lines"; $lines)

Function _isEmpty($uuid : Text)->$empty : Boolean
	$empty:=($uuid="") || ($uuid=This._noUUID)

Function _uuidOr($value : Variant)->$uuid : Text
	$uuid:=String($value)
	If (This._isEmpty($uuid))
		$uuid:=This._noUUID
	End if
