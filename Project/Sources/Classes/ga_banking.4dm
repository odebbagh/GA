// ga_banking: money going to the bank (QuickBooks "Make Deposits") and between banks
// (QuickBooks "Transfer"). Phase 1c.
//
// For someone new to accounting:
// - When a customer pays (Receive payment, ga_receivables), the check usually stays in the office
//   for a few days. Until someone takes it to the bank, the money is on UNDEPOSITED FUNDS (role
//   UndepositedFunds): an "in-tray" account, an asset like the bank, that says "we have the money,
//   but not at the bank yet".
// - A DEPOSIT (BankDeposit) is one trip to the bank: a bank account, a date, the payments taken
//   from the in-tray (BankDepositLine kind "Payment"), and possibly other money that did not come
//   through Receive payment (kind "Other": a supplier refund, interest, a cash sale...; the user
//   says which account it comes from). A line of other money with a NEGATIVE amount is money the
//   bank keeps or gives back in cash (a bank fee: account with the role DefaultBankFees).
//   Example: MACOM 3,400.00 + ISOLINK 950.00 taken to the bank on Tuesday, the bank keeps a 15.00
//   fee: the deposit is 4,335.00.
// - The entry of a deposit (ga_ledger.post, type "Deposit", dated the deposit date):
//     Dr  Bank ........................................ the deposit total (what the bank gets)
//     Cr  Undeposited funds (one line per payment) ..... each payment, with its customer
//     Cr  the account of each line of other money ..... its amount
//     Dr  the account of each negative line (fee) ...... its amount
//   So the in-tray goes down by the checks deposited and the bank goes up by the total.
// - A TRANSFER (BankTransfer) moves money from one bank account to another (savings to checking):
//     Dr  the bank the money goes to / Cr  the bank it leaves.
//   Nothing is earned or spent: the total of the banks does not change. Legacy wrote two deposit
//   slips through a clearing account; QuickBooks posts the two banks directly, as here.
//
// Saved = posted, as invoices and payments: the panel blocks Save while there is a problem, the
// entry is rewritten on each Save while the date is after the closing date, Void cancels it.
// A payment is in at most one deposit that is not void; while it is, it can neither be changed
// nor voided (void the deposit first).
singleton Class constructor
	This._noUUID:="0"*32
	This._money:="###,###,##0.00"


	// MARK: - Accounts

	// the in-tray account (role UndepositedFunds)
Function undepositedAccount()->$account : cs.GLAccountEntity
	$account:=cs.ga_ledger.me.defaultAccount("UndepositedFunds"; "")

	// the bank accounts a deposit or a transfer can use: active accounts of type Bank
Function bankAccounts()->$accounts : cs.GLAccountSelection
	$accounts:=ds.GLAccount.query("removed = :1 AND accountType = :2"; False; "Bank").orderBy("glac asc")

	// "Bank of America #12345678" from the bank details (_import_bankAccounts), or the account label
Function bankText($account : cs.GLAccountEntity)->$text : Text
	var $bank : Object
	If ($account=Null)
		return
	End if
	$bank:=($account.moreData=Null) ? Null : $account.moreData.bank
	If ($bank=Null) || (String($bank.bankName)="")
		$text:=$account.label
	Else
		$text:=String($bank.bankName)+((String($bank.accountNumber)="") ? "" : " #"+String($bank.accountNumber))
	End if

	// a menu of the bank accounts ($selectedUUID ticked); the chosen UUID, "" when nothing chosen
Function pickBank($selectedUUID : Text; $excludeUUID : Text)->$choice : Text
	var $menu : Text
	var $account : cs.GLAccountEntity
	$menu:=Create menu
	For each ($account; This.bankAccounts())
		If ($account.UUID=$excludeUUID)
			continue
		End if
		APPEND MENU ITEM($menu; $account.label+"  -  balance "+String($account.balanceToday; This._money); *)
		SET MENU ITEM PARAMETER($menu; -1; $account.UUID)
		If ($account.UUID=$selectedUUID)
			SET MENU ITEM MARK($menu; -1; Char(18))
		End if
	End for each
	If (Count menu items($menu)=0)
		APPEND MENU ITEM($menu; "No account of type Bank (Chart of Accounts)"; *)
		DISABLE MENU ITEM($menu; -1)
	End if
	$choice:=Dynamic pop up menu($menu)
	RELEASE MENU($menu)


	// MARK: - Payments waiting in Undeposited funds

	// The payments in the in-tray: posted, money received (not an "Apply credit" or a legacy
	// credit), put on an account with the role UndepositedFunds, and in no deposit that is not
	// void. $excludeDepositUUID: a deposit whose own payments count as waiting (the one edited).
Function waitingPayments($excludeDepositUUID : Text)->$payments : cs.CustomerPaymentSelection
	var $deposited : cs.BankDepositLineSelection
	$payments:=ds.CustomerPayment.query("status = :1 AND isLegacy = :2 AND amount > :3 AND depositAccount.defaultKey = :4"; "Posted"; False; 0; "UndepositedFunds")
	// "UUID_BankDeposit # :3" with the empty UUID returns nothing (4D treats "0"*32 as null for a UUID):
	// the lines of the excluded deposit are taken away afterwards
	$deposited:=ds.BankDepositLine.query("kind = :1 AND deposit.status # :2"; "Payment"; "Void")
	If (Not(cs.sfw_string.me.isAnEmptyUUID(String($excludeDepositUUID))))
		$deposited:=$deposited.minus($deposited.query("UUID_BankDeposit = :1"; $excludeDepositUUID))
	End if
	$payments:=$payments.minus($deposited.payment)

	// the deposit line that took $payment to the bank (in a deposit that is not void), or Null
Function depositLineOf($payment : cs.CustomerPaymentEntity)->$line : cs.BankDepositLineEntity
	If ($payment=Null)
		return
	End if
	$line:=ds.BankDepositLine.query("UUID_CustomerPayment = :1 AND deposit.status # :2"; $payment.UUID; "Void").first()

	// "Deposited on 12/11/2026 in 1010 Checking (deposit #12)", "Waiting to be deposited", or ""
Function depositText($payment : cs.CustomerPaymentEntity)->$text : Text
	var $line : cs.BankDepositLineEntity
	If ($payment=Null) || ($payment.status#"Posted") || ($payment.isLegacy) || ($payment.amount<=0)
		return
	End if
	$line:=This.depositLineOf($payment)
	Case of
		: ($line#Null)
			$text:="Deposited on "+String($line.deposit.depositDate)+" in "+(($line.deposit.bankAccount=Null) ? "?" : $line.deposit.bankAccount.label)+" (deposit #"+String($line.deposit.number)+")"
		: ($payment.depositAccount#Null) && ($payment.depositAccount.defaultKey="UndepositedFunds")
			$text:="Waiting to be deposited (in "+$payment.depositAccount.label+")"
	End case


	// MARK: - Deposit rows (panel)

	// The payment rows of the panel: those of the deposit (selected) and, when $all, the payments
	// still waiting. Row: {UUID_CustomerPayment; selected; number; paymentDate; customerName;
	// UUID_Customer; method; methodText; reference; amount; memo}
Function paymentRows($deposit : cs.BankDepositEntity; $all : Boolean)->$rows : Collection
	var $line : cs.BankDepositLineEntity
	var $payment : cs.CustomerPaymentEntity
	var $depositUUID : Text
	$rows:=New collection
	If ($deposit=Null)
		return
	End if
	$depositUUID:=This._uuidOr($deposit.UUID)
	For each ($line; ds.BankDepositLine.query("UUID_BankDeposit = :1 AND kind = :2"; $depositUUID; "Payment"))
		If ($line.payment#Null)
			$rows.push(This._paymentRow($line.payment; True))
		End if
	End for each
	If ($all)
		For each ($payment; This.waitingPayments($depositUUID))
			If ($rows.query("UUID_CustomerPayment = :1"; $payment.UUID).length=0)
				$rows.push(This._paymentRow($payment; False))
			End if
		End for each
	End if
	$rows:=$rows.orderBy("paymentDate asc, number asc")

	// the rows of other money: {UUID_GLAccount; accountLabel; memo; amount; payeeType ("",
	// "Customer" or "Supplier"); UUID_Payee; payeeName}. The payee is kept in the line's moreData
	// and given to the journal line (UUID_Customer / UUID_Supplier).
Function otherRows($deposit : cs.BankDepositEntity)->$rows : Collection
	var $line : cs.BankDepositLineEntity
	var $row : Object
	$rows:=New collection
	If ($deposit=Null)
		return
	End if
	For each ($line; ds.BankDepositLine.query("UUID_BankDeposit = :1 AND kind = :2"; This._uuidOr($deposit.UUID); "Other").orderBy("lineNum asc"))
		$row:=New object("UUID_GLAccount"; $line.UUID_GLAccount; "accountLabel"; ($line.account=Null) ? "" : $line.account.label; "memo"; $line.memo; "amount"; $line.amount; \
			"payeeType"; ""; "UUID_Payee"; This._noUUID; "payeeName"; "")
		If ($line.moreData#Null) && (String($line.moreData.payeeType)#"")
			This.setPayee($row; String($line.moreData.payeeType); String($line.moreData.payeeUUID))
		End if
		$rows.push($row)
	End for each

	// sets the payee of an other-money row: $type "Customer" or "Supplier" ("" : none)
Function setPayee($row : Object; $type : Text; $uuid : Text)
	var $payee : Object
	$row.payeeType:=$type
	$row.UUID_Payee:=This._uuidOr($uuid)
	$row.payeeName:=""
	If ($type="") || cs.sfw_string.me.isAnEmptyUUID($row.UUID_Payee)
		return
	End if
	$payee:=ds[$type].get($row.UUID_Payee)
	$row.payeeName:=($payee=Null) ? "?" : String($payee.name)

	// The cash back of a deposit: part of the money taken to the bank kept as cash (QuickBooks
	// "Cash back goes to"): {UUID_GLAccount; accountLabel; memo; amount}, a line of kind "CashBack"
Function cashBackRow($deposit : cs.BankDepositEntity)->$row : Object
	var $line : cs.BankDepositLineEntity
	$row:=New object("UUID_GLAccount"; This._noUUID; "accountLabel"; ""; "memo"; ""; "amount"; 0)
	If ($deposit=Null)
		return
	End if
	$line:=ds.BankDepositLine.query("UUID_BankDeposit = :1 AND kind = :2"; This._uuidOr($deposit.UUID); "CashBack").first()
	If ($line#Null)
		$row.UUID_GLAccount:=$line.UUID_GLAccount
		$row.accountLabel:=($line.account=Null) ? "" : $line.account.label
		$row.memo:=$line.memo
		$row.amount:=Round($line.amount; 2)
	End if

	// a new row of other money; $feeLine: a bank fee (the account with the role DefaultBankFees)
Function newOtherRow($feeLine : Boolean)->$row : Object
	var $account : cs.GLAccountEntity
	$row:=New object("UUID_GLAccount"; This._noUUID; "accountLabel"; ""; "memo"; ""; "amount"; 0; "payeeType"; ""; "UUID_Payee"; This._noUUID; "payeeName"; "")
	If ($feeLine)
		$account:=cs.ga_ledger.me.defaultAccount("DefaultBankFees"; "")
		If ($account#Null)
			$row.UUID_GLAccount:=$account.UUID
			$row.accountLabel:=$account.label
		End if
		$row.memo:="Bank fee"
	End if

	// the payment rows ticked, the other rows that are not blank, the cash back, and the totals
	// (total: what the bank receives)
Function totals($rows : Collection; $others : Collection; $cashBack : Object)->$totals : Object
	var $row : Object
	$totals:=New object("payments"; 0; "paymentCount"; 0; "other"; 0; "fees"; 0; "cashBack"; 0; "total"; 0)
	If ($cashBack#Null)
		$totals.cashBack:=Round(Num($cashBack.amount); 2)
	End if
	For each ($row; $rows || New collection)
		If (Bool($row.selected))
			$totals.payments:=$totals.payments+Num($row.amount)
			$totals.paymentCount:=$totals.paymentCount+1
		End if
	End for each
	For each ($row; $others || New collection)
		If (Num($row.amount)<0)
			$totals.fees:=$totals.fees-Num($row.amount)
		Else
			$totals.other:=$totals.other+Num($row.amount)
		End if
	End for each
	$totals.payments:=Round($totals.payments; 2)
	$totals.other:=Round($totals.other; 2)
	$totals.fees:=Round($totals.fees; 2)
	$totals.total:=Round($totals.payments+$totals.other-$totals.fees-$totals.cashBack; 2)


	// MARK: - Deposit: check, write, post, void

	// The problems of a deposit about to be saved with these rows. $result: {success; errors;
	// warnings; totals}
Function checkDeposit($deposit : cs.BankDepositEntity; $rows : Collection; $others : Collection; $cashBack : Object)->$result : Object
	var $errors; $warnings : Collection
	var $row : Object
	var $date : Date
	var $bank; $account : cs.GLAccountEntity
	var $payment : cs.CustomerPaymentEntity
	var $line : cs.BankDepositLineEntity
	var $inDeposits : cs.BankDepositLineSelection
	var $old : cs.BankDepositEntity
	var $totals : Object
	var $num : Integer
	var $depositUUID : Text

	$errors:=New collection
	$warnings:=New collection
	$rows:=$rows || New collection
	$others:=$others || New collection
	$totals:=This.totals($rows; $others; $cashBack)
	$depositUUID:=This._uuidOr($deposit.UUID)
	$date:=$deposit.depositDate

	Case of
		: ($deposit.status="Void")
			$errors.push("The deposit is void.")
	End case
	$bank:=$deposit.bankAccount
	Case of
		: ($bank=Null)
			$errors.push("Choose the bank account the money goes to.")
		: ($bank.removed)
			$errors.push("Account "+$bank.label+" is inactive.")
		: ($bank.accountType#"Bank")
			$errors.push("Account "+$bank.label+" is not a bank account (type "+$bank.accountType+").")
	End case
	If ($date=!00-00-00!)
		$errors.push("The deposit has no date.")
	Else
		If (Not(cs.ga_ledger.me.isOpen($date)))
			$errors.push("The books are closed up to "+String(cs.ga_ledger.me.closingDate())+": a deposit dated "+String($date)+" cannot be recorded or changed.")
		End if
	End if
	// a deposit already in the books, now dated in a closed period, is locked
	$old:=ds.BankDeposit.get($depositUUID)
	If ($old#Null) && ($old.status="Posted") && Not(cs.ga_ledger.me.isOpen($old.depositDate))
		$errors.push("This deposit is dated "+String($old.depositDate)+", in a closed period: it is locked.")
	End if

	// the payments ticked
	For each ($row; $rows)
		If (Not(Bool($row.selected)))
			continue
		End if
		$payment:=ds.CustomerPayment.get($row.UUID_CustomerPayment)
		Case of
			: ($payment=Null)
				$errors.push("Payment #"+String($row.number)+" does not exist any more.")
			: ($payment.status#"Posted")
				$errors.push("Payment #"+String($payment.number)+" is "+$payment.stateText+": it cannot be deposited.")
			: ($payment.depositAccount=Null) || ($payment.depositAccount.defaultKey#"UndepositedFunds")
				$errors.push("Payment #"+String($payment.number)+" did not go to Undeposited funds: it is already in a bank.")
			: ($date#!00-00-00!) && ($payment.paymentDate>$date)
				$errors.push("Payment #"+String($payment.number)+" was received on "+String($payment.paymentDate)+", after the deposit date.")
			Else
				// not "UUID_BankDeposit # :3": with a new deposit (empty UUID) it returns nothing
				$inDeposits:=ds.BankDepositLine.query("UUID_CustomerPayment = :1 AND deposit.status # :2"; $payment.UUID; "Void")
				$line:=$inDeposits.minus($inDeposits.query("UUID_BankDeposit = :1"; $depositUUID)).first()
				If ($line#Null)
					$errors.push("Payment #"+String($payment.number)+" is already in deposit #"+String($line.deposit.number)+".")
				End if
		End case
	End for each

	// the other money
	For each ($row; $others)
		$num:=$num+1
		$row.amount:=Round(Num($row.amount); 2)
		If (This._isBlankOther($row))
			continue
		End if
		$account:=Null
		If (Not(cs.sfw_string.me.isAnEmptyUUID(String($row.UUID_GLAccount))))
			$account:=ds.GLAccount.get($row.UUID_GLAccount)
		End if
		Case of
			: ($account=Null)
				$errors.push("Other money, line "+String($num)+": choose the account the money comes from (click the Account column).")
			: ($account.removed)
				$errors.push("Other money, line "+String($num)+": account "+$account.label+" is inactive.")
			: ($bank#Null) && ($account.UUID=$bank.UUID)
				$errors.push("Other money, line "+String($num)+": the account is the bank itself.")
			: ($account.defaultKey="UndepositedFunds")
				$errors.push("Other money, line "+String($num)+": payments waiting in "+$account.label+" are ticked in the list above, not typed here.")
			: ($row.amount=0)
				$errors.push("Other money, line "+String($num)+": type the amount (negative for a fee).")
		End case
		If (String($row.payeeType)#"") && cs.sfw_string.me.isAnEmptyUUID(String($row.UUID_Payee))
			$errors.push("Other money, line "+String($num)+": choose the "+Lowercase(String($row.payeeType))+" (click the Payee column), or set the payee type back to none.")
		End if
	End for each

	// the cash back
	If ($cashBack#Null)
		$cashBack.amount:=Round(Num($cashBack.amount); 2)
		$account:=Null
		If (Not(cs.sfw_string.me.isAnEmptyUUID(String($cashBack.UUID_GLAccount))))
			$account:=ds.GLAccount.get($cashBack.UUID_GLAccount)
		End if
		Case of
			: ($cashBack.amount<0)
				$errors.push("Cash back: the amount is never negative.")
			: ($cashBack.amount=0)
			: ($account=Null)
				$errors.push("Cash back: choose the account the cash goes to (e.g. Petty cash).")
			: ($account.removed)
				$errors.push("Cash back: account "+$account.label+" is inactive.")
			: ($bank#Null) && ($account.UUID=$bank.UUID)
				$errors.push("Cash back: the account is the bank itself.")
			: ($account.defaultKey="UndepositedFunds")
				$errors.push("Cash back: the cash cannot go back to "+$account.label+".")
		End case
	End if

	Case of
		: ($totals.paymentCount=0) && ($totals.other=0) && ($totals.fees=0) && ($totals.cashBack=0)
			$errors.push("Tick the payments taken to the bank, or add other money.")
		: ($totals.total<=0)
			$errors.push("The deposit total is "+String($totals.total; This._money)+": the bank must receive something. A fee larger than the money deposited is a journal entry.")
	End case
	If ($totals.fees>0)
		$warnings.push(String($totals.fees; This._money)+" kept by the bank (fees).")
	End if
	If ($totals.cashBack>0)
		$warnings.push(String($totals.cashBack; This._money)+" kept as cash: the bank receives "+String($totals.total; This._money)+".")
	End if

	$result:=New object("success"; $errors.length=0; "errors"; $errors; "warnings"; $warnings; "totals"; $totals)

	// Writes the lines of the deposit from the rows (ticked payments, other money that is not
	// blank), its total and status, saves it and posts it. Call it inside a transaction (the
	// panel's, or your own), after checkDeposit. $result: {success; errors}
Function writeDeposit($deposit : cs.BankDepositEntity; $rows : Collection; $others : Collection; $cashBack : Object)->$result : Object
	var $row : Object
	var $eLine : cs.BankDepositLineEntity
	var $existing : cs.BankDepositLineSelection
	var $save : Object
	var $num : Integer

	$result:=New object("success"; True; "errors"; New collection)
	$rows:=$rows || New collection
	$others:=$others || New collection
	If ($deposit.UUID=Null) || ($deposit.UUID="")
		$deposit.UUID:=Generate UUID
	End if
	If ($deposit.number=0)
		$deposit.number:=ds.sfw_Counter.getNextValue("BankDeposit")
	End if
	$deposit.total:=This.totals($rows; $others; $cashBack).total
	$deposit.status:="Posted"
	If ($deposit.postedStmp=0)
		$deposit.postedStmp:=cs.sfw_stmp.me.now()
		$deposit.UUID_PostedBy:=cs.ga_ledger.me._currentUserUUID()
	End if
	$save:=$deposit.save()
	If (Not($save.success))
		$result.success:=False
		$result.errors.push("The deposit could not be saved: "+String($save.statusText))
		return
	End if

	$existing:=ds.BankDepositLine.query("UUID_BankDeposit = :1"; $deposit.UUID)
	If ($existing.length>0)
		$existing.drop()
	End if
	For each ($row; $rows)
		If (Not(Bool($row.selected)))
			continue
		End if
		$num:=$num+1
		$eLine:=ds.BankDepositLine.new()
		$eLine.UUID_BankDeposit:=$deposit.UUID
		$eLine.kind:="Payment"
		$eLine.UUID_CustomerPayment:=$row.UUID_CustomerPayment
		$eLine.UUID_GLAccount:=This._noUUID
		$eLine.amount:=Round(Num($row.amount); 2)
		$eLine.memo:=String($row.reference)
		$eLine.lineNum:=$num
		$eLine.moreData:=New object
		$save:=$eLine.save()
		If (Not($save.success))
			$result.success:=False
			$result.errors.push("Payment #"+String($row.number)+": the line could not be saved: "+String($save.statusText))
		End if
	End for each
	For each ($row; $others)
		If (This._isBlankOther($row))
			continue
		End if
		$num:=$num+1
		$eLine:=ds.BankDepositLine.new()
		$eLine.UUID_BankDeposit:=$deposit.UUID
		$eLine.kind:="Other"
		$eLine.UUID_CustomerPayment:=This._noUUID
		$eLine.UUID_GLAccount:=This._uuidOr($row.UUID_GLAccount)
		$eLine.amount:=Round(Num($row.amount); 2)
		$eLine.memo:=String($row.memo)
		$eLine.lineNum:=$num
		$eLine.moreData:=New object
		If (String($row.payeeType)#"")
			$eLine.moreData.payeeType:=String($row.payeeType)
			$eLine.moreData.payeeUUID:=This._uuidOr($row.UUID_Payee)
		End if
		$save:=$eLine.save()
		If (Not($save.success))
			$result.success:=False
			$result.errors.push("Other money line "+String($num)+" could not be saved: "+String($save.statusText))
		End if
	End for each
	If ($cashBack#Null) && (Round(Num($cashBack.amount); 2)>0)
		$num:=$num+1
		$eLine:=ds.BankDepositLine.new()
		$eLine.UUID_BankDeposit:=$deposit.UUID
		$eLine.kind:="CashBack"
		$eLine.UUID_CustomerPayment:=This._noUUID
		$eLine.UUID_GLAccount:=This._uuidOr($cashBack.UUID_GLAccount)
		$eLine.amount:=Round(Num($cashBack.amount); 2)
		$eLine.memo:=String($cashBack.memo)
		$eLine.lineNum:=$num
		$eLine.moreData:=New object
		$save:=$eLine.save()
		If (Not($save.success))
			$result.success:=False
			$result.errors.push("The cash back line could not be saved: "+String($save.statusText))
		End if
	End if
	If ($result.success)
		$result:=This.postDeposit($deposit)
	End if

	// (re)writes the entry of a saved deposit from its lines
Function postDeposit($deposit : cs.BankDepositEntity)->$result : Object
	$result:=cs.ga_ledger.me.post(This._depositSpec($deposit))

	// Voids a saved deposit in its own transaction: its entry is voided, its payments go back to
	// the in-tray (waiting again), the lines stay (they no longer count). Refused in a closed period.
Function voidDeposit($deposit : cs.BankDepositEntity)->$result : Object
	var $res; $save : Object
	$result:=New object("success"; False; "errors"; This.checkVoidDeposit($deposit))
	If ($result.errors.length>0)
		return
	End if
	ds.startTransaction()
	$res:=cs.ga_ledger.me.unpost("BankDeposit"; $deposit.UUID)
	If ($res.success)
		$deposit.status:="Void"
		$save:=$deposit.save()
		If (Not($save.success))
			$res.success:=False
			$res.errors.push("The deposit could not be saved: "+String($save.statusText))
		End if
	End if
	If (Not($res.success))
		ds.cancelTransaction()
		$deposit.reload()
		$result.errors:=$res.errors
		return
	End if
	ds.validateTransaction()
	$result.success:=True

Function checkVoidDeposit($deposit : cs.BankDepositEntity)->$errors : Collection
	$errors:=New collection
	Case of
		: ($deposit=Null)
			$errors.push("No deposit.")
		: ($deposit.status="Void")
			$errors.push("The deposit is already void.")
		: ($deposit.status#"Posted")
			$errors.push("The deposit is not saved yet.")
		: (Not(cs.ga_ledger.me.isOpen($deposit.depositDate)))
			$errors.push("The deposit is dated "+String($deposit.depositDate)+", in a closed period (books closed up to "+String(cs.ga_ledger.me.closingDate())+").")
	End case


	// MARK: - Transfer between banks

Function checkTransfer($transfer : cs.BankTransferEntity)->$result : Object
	var $errors : Collection
	var $old : cs.BankTransferEntity
	var $date : Date
	$errors:=New collection
	$date:=$transfer.transferDate
	If ($transfer.status="Void")
		$errors.push("The transfer is void.")
	End if
	Case of
		: ($transfer.fromAccount=Null)
			$errors.push("Choose the bank the money leaves (From).")
		: ($transfer.fromAccount.removed)
			$errors.push("Account "+$transfer.fromAccount.label+" is inactive.")
		: ($transfer.fromAccount.accountType#"Bank")
			$errors.push("Account "+$transfer.fromAccount.label+" is not a bank account.")
	End case
	Case of
		: ($transfer.toAccount=Null)
			$errors.push("Choose the bank the money goes to (To).")
		: ($transfer.toAccount.removed)
			$errors.push("Account "+$transfer.toAccount.label+" is inactive.")
		: ($transfer.toAccount.accountType#"Bank")
			$errors.push("Account "+$transfer.toAccount.label+" is not a bank account.")
		: ($transfer.fromAccount#Null) && ($transfer.toAccount.UUID=$transfer.fromAccount.UUID)
			$errors.push("From and To are the same account.")
	End case
	If ($transfer.amount<=0)
		$errors.push("Type the amount moved (more than 0).")
	End if
	If ($date=!00-00-00!)
		$errors.push("The transfer has no date.")
	Else
		If (Not(cs.ga_ledger.me.isOpen($date)))
			$errors.push("The books are closed up to "+String(cs.ga_ledger.me.closingDate())+": a transfer dated "+String($date)+" cannot be recorded or changed.")
		End if
	End if
	$old:=ds.BankTransfer.get(This._uuidOr($transfer.UUID))
	If ($old#Null) && ($old.status="Posted") && Not(cs.ga_ledger.me.isOpen($old.transferDate))
		$errors.push("This transfer is dated "+String($old.transferDate)+", in a closed period: it is locked.")
	End if
	$result:=New object("success"; $errors.length=0; "errors"; $errors)

	// numbers, posts and saves a transfer (inside a transaction), after checkTransfer
Function writeTransfer($transfer : cs.BankTransferEntity)->$result : Object
	var $save : Object
	If ($transfer.UUID=Null) || ($transfer.UUID="")
		$transfer.UUID:=Generate UUID
	End if
	If ($transfer.number=0)
		$transfer.number:=ds.sfw_Counter.getNextValue("BankTransfer")
	End if
	$transfer.amount:=Round($transfer.amount; 2)
	$transfer.status:="Posted"
	If ($transfer.postedStmp=0)
		$transfer.postedStmp:=cs.sfw_stmp.me.now()
		$transfer.UUID_PostedBy:=cs.ga_ledger.me._currentUserUUID()
	End if
	$save:=$transfer.save()
	If (Not($save.success))
		$result:=New object("success"; False; "errors"; New collection("The transfer could not be saved: "+String($save.statusText)))
		return
	End if
	$result:=cs.ga_ledger.me.post(This._transferSpec($transfer))

Function voidTransfer($transfer : cs.BankTransferEntity)->$result : Object
	var $res; $save : Object
	$result:=New object("success"; False; "errors"; New collection)
	Case of
		: ($transfer=Null) || ($transfer.status#"Posted")
			$result.errors.push("Only a saved transfer can be voided.")
		: (Not(cs.ga_ledger.me.isOpen($transfer.transferDate)))
			$result.errors.push("The transfer is dated "+String($transfer.transferDate)+", in a closed period (books closed up to "+String(cs.ga_ledger.me.closingDate())+").")
	End case
	If ($result.errors.length>0)
		return
	End if
	ds.startTransaction()
	$res:=cs.ga_ledger.me.unpost("BankTransfer"; $transfer.UUID)
	If ($res.success)
		$transfer.status:="Void"
		$save:=$transfer.save()
		If (Not($save.success))
			$res.success:=False
			$res.errors.push("The transfer could not be saved: "+String($save.statusText))
		End if
	End if
	If (Not($res.success))
		ds.cancelTransaction()
		$transfer.reload()
		$result.errors:=$res.errors
		return
	End if
	ds.validateTransaction()
	$result.success:=True


	// MARK: - Printing

	// "One thousand two hundred thirty-four and 56/100" (checks, deposit and transfer slips)
Function amountInWords($amount : Real)->$text : Text
	var $dollars; $cents : Integer
	var $words : Text
	$amount:=Round(Abs($amount); 2)
	$dollars:=Int($amount)
	$cents:=Round(($amount-$dollars)*100; 0)
	If ($dollars=0)
		$words:="Zero"
	Else
		$words:=This._words($dollars)
		$words:=Uppercase(Substring($words; 1; 1))+Substring($words; 2)
	End if
	$text:=$words+" and "+String($cents; "00")+"/100"

Function _words($n : Integer)->$text : Text
	var $units; $tens : Collection
	$units:=New collection("zero"; "one"; "two"; "three"; "four"; "five"; "six"; "seven"; "eight"; "nine"; "ten"; \
		"eleven"; "twelve"; "thirteen"; "fourteen"; "fifteen"; "sixteen"; "seventeen"; "eighteen"; "nineteen")
	$tens:=New collection(""; ""; "twenty"; "thirty"; "forty"; "fifty"; "sixty"; "seventy"; "eighty"; "ninety")
	Case of
		: ($n>=1000000000)
			$text:=This._words($n\1000000000)+" billion"+(($n%1000000000=0) ? "" : " "+This._words($n%1000000000))
		: ($n>=1000000)
			$text:=This._words($n\1000000)+" million"+(($n%1000000=0) ? "" : " "+This._words($n%1000000))
		: ($n>=1000)
			$text:=This._words($n\1000)+" thousand"+(($n%1000=0) ? "" : " "+This._words($n%1000))
		: ($n>=100)
			$text:=$units[$n\100]+" hundred"+(($n%100=0) ? "" : " "+This._words($n%100))
		: ($n>=20)
			$text:=$tens[$n\10]+(($n%10=0) ? "" : "-"+$units[$n%10])
		Else
			$text:=$units[$n]
	End case


	// MARK: - Private

	// the ga_ledger.post spec of a saved deposit (lines read from the database)
Function _depositSpec($deposit : cs.BankDepositEntity)->$spec : Object
	var $jLine : Object
	var $lines : Collection
	var $line : cs.BankDepositLineEntity
	var $payment : cs.CustomerPaymentEntity
	var $division; $text; $customerName : Text
	var $total : Real

	$division:=This._uuidOr($deposit.UUID_Division)
	$text:="Deposit #"+String($deposit.number)+(($deposit.bankAccount=Null) ? "" : " - "+$deposit.bankAccount.label)
	$lines:=New collection
	For each ($line; ds.BankDepositLine.query("UUID_BankDeposit = :1"; $deposit.UUID).orderBy("lineNum asc"))
		If ($line.kind="CashBack")
			// kept as cash: Dr the cash account, the bank receives that much less
			$total:=$total-$line.amount
			$lines.push(New object("UUID_GLAccount"; $line.UUID_GLAccount; "debit"; Round($line.amount; 2); "credit"; 0; "memo"; "Cash back"+(($line.memo="") ? "" : " - "+$line.memo)))
			continue
		End if
		$total:=$total+$line.amount
		If ($line.kind="Payment")
			$payment:=$line.payment
			If ($payment=Null)
				continue
			End if
			$customerName:=($payment.customer=Null) ? "" : $payment.customer.name
			$lines.push(New object("UUID_GLAccount"; $payment.UUID_DepositAccount; "debit"; 0; "credit"; Round($line.amount; 2); \
				"memo"; "Payment #"+String($payment.number)+" - "+$customerName+(($payment.reference="") ? "" : " - "+$payment.reference); "UUID_Customer"; $payment.UUID_Customer))
		Else
			If ($line.amount>=0)
				$jLine:=New object("UUID_GLAccount"; $line.UUID_GLAccount; "debit"; 0; "credit"; Round($line.amount; 2); "memo"; $line.memo)
			Else
				$jLine:=New object("UUID_GLAccount"; $line.UUID_GLAccount; "debit"; Round(-$line.amount; 2); "credit"; 0; "memo"; $line.memo)
			End if
			// the payee (Customer / Supplier) follows the amount in the books
			If ($line.moreData#Null)
				Case of
					: (String($line.moreData.payeeType)="Customer")
						$jLine.UUID_Customer:=String($line.moreData.payeeUUID)
					: (String($line.moreData.payeeType)="Supplier")
						$jLine.UUID_Supplier:=String($line.moreData.payeeUUID)
				End case
			End if
			$lines.push($jLine)
		End if
	End for each
	If (Round($total; 2)#0)
		$lines.insert(0; New object("UUID_GLAccount"; $deposit.UUID_BankAccount; "debit"; Round($total; 2); "credit"; 0; "memo"; $text))
	End if
	$spec:=New object("type"; "Deposit"; "sourceDataclass"; "BankDeposit"; "sourceUUID"; $deposit.UUID; \
		"date"; $deposit.depositDate; "memo"; $text+(($deposit.memo="") ? "" : " - "+$deposit.memo); "divisionUUID"; $division; "lines"; $lines)

Function _transferSpec($transfer : cs.BankTransferEntity)->$spec : Object
	var $text : Text
	$text:="Transfer #"+String($transfer.number)+" - "+(($transfer.fromAccount=Null) ? "?" : $transfer.fromAccount.label)+" to "+(($transfer.toAccount=Null) ? "?" : $transfer.toAccount.label)
	$spec:=New object("type"; "Transfer"; "sourceDataclass"; "BankTransfer"; "sourceUUID"; $transfer.UUID; \
		"date"; $transfer.transferDate; "memo"; $text+(($transfer.memo="") ? "" : " - "+$transfer.memo); "divisionUUID"; This._uuidOr($transfer.UUID_Division); \
		"lines"; New collection(\
		New object("UUID_GLAccount"; $transfer.UUID_ToAccount; "debit"; Round($transfer.amount; 2); "credit"; 0; "memo"; $text); \
		New object("UUID_GLAccount"; $transfer.UUID_FromAccount; "debit"; 0; "credit"; Round($transfer.amount; 2); "memo"; $text)))

Function _paymentRow($payment : cs.CustomerPaymentEntity; $selected : Boolean)->$row : Object
	$row:=New object(\
		"UUID_CustomerPayment"; $payment.UUID; \
		"selected"; $selected; \
		"number"; $payment.number; \
		"paymentDate"; $payment.paymentDate; \
		"customerName"; ($payment.customer=Null) ? "" : $payment.customer.name; \
		"UUID_Customer"; $payment.UUID_Customer; \
		"method"; $payment.method; \
		"methodText"; $payment.methodText; \
		"reference"; $payment.reference; \
		"amount"; Round($payment.amount; 2); \
		"memo"; $payment.memo)

Function _isBlankOther($row : Object)->$blank : Boolean
	$blank:=cs.sfw_string.me.isAnEmptyUUID(String($row.UUID_GLAccount)) && (Round(Num($row.amount); 2)=0) && (String($row.memo)="") && (String($row.payeeType)="")

Function _uuidOr($value : Variant)->$uuid : Text
	$uuid:=String($value)
	If (cs.sfw_string.me.isAnEmptyUUID($uuid))
		$uuid:=This._noUUID
	End if
