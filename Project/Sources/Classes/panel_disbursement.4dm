// panel_disbursement: one payment made (Disbursement, Phase 2). Entries Pay bills, Write checks,
// Customer refunds and Check register; the kind of the payment decides what the panel shows.
// - Header: number and status, date (calendar button), payee (click the name to pick it: a
//   supplier for a bill payment, a customer for a refund, either or a typed name for a check; the
//   arrow opens it), method (check, credit card, ACH, wire) and the account the money comes from.
// - Main tab, in titled sections:
//   - Payment: check number (given at the save when left 0), amount, name and address printed on
//     the check, memo, the totals, and the Actions button;
//   - Bill payment: Bills to pay (Form.dpBills: what each bill gets in Pay, and the early payment
//     Discount) and Supplier credits (Form.dpCredits: what is Used of each);
//   - Check: the lines (Form.dpExpenses: account, description, amount);
//   - Refund: the customer's credits (Form.dpRefunds: what is given back of each).
// - Saved = posted: Save stays disabled while the payment has a problem; after the save,
//   DisbursementEntity writes the lines, the entry and the check number (ga_payables.writePayment).
//   Void payments, printed checks and payments dated in a closed period are read-only.
// Record actions (void, print) are in the Actions button of the bottom bar (Disbursement entries).
singleton Class constructor


Function _activate_save_cancel_button()
	Form.current_item.UUID:=Form.current_item.UUID


Function formMethod()
	If (Form.dpBills=Null)
		Form.dpBills:=New collection
		Form.dpCredits:=New collection
		Form.dpExpenses:=New collection
		Form.dpRefunds:=New collection
		Form.dpRowsAll:=False
		Form.dpAmount:=0
		Form.dpBillsPaid:=0
		Form.dpDiscounts:=0
		Form.dpCreditsUsed:=0
		Form.dpProblems:=""
		Form.dpCheckHint:=""
		Form.dpBalance:=""
		Form.dpTitle:=""
	End if
	// before panelFormMethod, so sfw already sees the right editable state
	Form.notEditable:=(Form.current_item#Null) && (String(Form.situation.mode)#"add") && (String(Form.situation.mode)#"duplicate") && Not(Form.current_item.isEditable)
	Form.sfw.panelFormMethod()
	If (FORM Event.code=On Data Change)
		This.updateTotals()
	End if
	If (Form.sfw.updateOfPanelNeeded())
		This.loadRows()
	End if
	If (Form.sfw.recalculationOfPanelPageNeeded())
		This.updateTotals()
	End if
	If (Form.sfw.redrawAndSetVisibleInPanelNeeded())
		This.redrawAndSetVisible()
	End if


Function redrawAndSetVisible()
	var $editable; $isBills; $isCheck; $isRefund : Boolean
	var $name : Text
	var $payment : cs.DisbursementEntity
	var $l; $t; $r; $b : Integer
	$payment:=Form.current_item
	$editable:=This._editable()
	If ($editable#Bool(Form.dpRowsAll))
		// Modify / Cancel: all the open bills or credits while editing, only the paid ones otherwise
		This.loadRows()
	End if
	$isBills:=($payment#Null) && ($payment.kind="BillPayment")
	$isCheck:=($payment#Null) && ($payment.kind="Check")
	$isRefund:=($payment#Null) && ($payment.kind="Refund")

	For each ($name; New collection("Column_dpPay"; "Column_dpDiscount"; "Column_crUse"; "Column_exDescription"; "Column_exAmount"; "Column_rfRefund"))
		OBJECT SET ENTERABLE(*; $name; $editable)
	End for each
	OBJECT SET VISIBLE(*; "btnDatePickerDate"; $editable)

	// the sections of the kind
	OBJECT SET VISIBLE(*; "lb_dpBills"; $isBills)
	OBJECT SET VISIBLE(*; "credits_@"; $isBills)
	OBJECT SET VISIBLE(*; "section_credits"; $isBills)
	OBJECT SET VISIBLE(*; "lb_dpCredits"; $isBills)
	OBJECT SET VISIBLE(*; "lb_dpExpenses"; $isCheck)
	OBJECT SET VISIBLE(*; "lb_dpRefunds"; $isRefund)
	For each ($name; New collection("label_dpBillsPaid"; "dp_billsPaid"; "label_dpDiscounts"; "dp_discounts"; "label_dpCreditsUsed"; "dp_creditsUsed"))
		OBJECT SET VISIBLE(*; $name; $isBills)
	End for each
	Case of
		: ($isBills)
			OBJECT SET TITLE(*; "section_rows"; "Bills to pay")
		: ($isCheck)
			OBJECT SET TITLE(*; "section_rows"; "What the check pays (one line per account)")
		: ($isRefund)
			OBJECT SET TITLE(*; "section_rows"; "Credits of the customer to give back")
	End case
	OBJECT SET TITLE(*; "label_number"; ($payment=Null) ? "Payment #" : $payment.kindText+" #")

	// check number: only for a check
	For each ($name; New collection("label_checkNumber"; "entryField_checkNumber"; "dp_checkHint"))
		OBJECT SET VISIBLE(*; $name; ($payment#Null) && ($payment.method="Check"))
	End for each
	OBJECT SET TITLE(*; "label_bankAccount"; (($payment#Null) && ($payment.method="Credit card")) ? "Card" : "From")
	OBJECT SET ENABLED(*; "btnOpenPayee"; ($payment#Null) && (($payment.supplier#Null) || ($payment.customer#Null)))
	This.drawPup_method()
	This.drawPup_bankAccount()

	// the list of a check or a refund takes the whole section
	OBJECT GET COORDINATES(*; "lb_dpBills"; $l; $t; $r; $b)
	OBJECT GET COORDINATES(*; "lb_dpCredits"; $l; $t; $r; $b)
	OBJECT SET COORDINATES(*; "lb_dpExpenses"; $l; 124; $r; $b)
	OBJECT SET COORDINATES(*; "lb_dpRefunds"; $l; 124; $r; $b)


	// MARK: - Rows

Function loadRows()
	var $payment : cs.DisbursementEntity
	$payment:=Form.current_item
	Form.dpRowsAll:=This._editable()
	If ($payment=Null)
		Form.dpBills:=New collection
		Form.dpCredits:=New collection
		Form.dpExpenses:=New collection
		Form.dpRefunds:=New collection
	Else
		Form.dpBills:=cs.ga_payables.me.billRows($payment; Form.dpRowsAll)
		Form.dpCredits:=cs.ga_payables.me.creditRows($payment; Form.dpRowsAll)
		Form.dpExpenses:=cs.ga_payables.me.expenseRows($payment)
		Form.dpRefunds:=cs.ga_payables.me.refundRows($payment; Form.dpRowsAll)
	End if
	Form.current_dpBill:=Null
	Form.current_dpCredit:=Null
	Form.current_dpExpense:=Null
	Form.current_dpRefund:=Null
	This.updateTotals()

	// totals, problems, help and the Save button
Function updateTotals()
	var $check : Object
	var $canValidate : Boolean
	var $payment : cs.DisbursementEntity
	var $p : cs.ga_payables
	var $amount : Real

	$payment:=Form.current_item
	$p:=cs.ga_payables.me
	Form.dpProblems:=""
	Form.dpCheckHint:=""
	Form.dpBalance:=""
	If ($payment=Null)
		return
	End if
	Form.dpTitle:=($payment.number=0) ? "(new)" : String($payment.number)
	Form.dpBillsPaid:=Round(Form.dpBills.sum("apply"); 2)
	Form.dpDiscounts:=Round(Form.dpBills.sum("discount"); 2)
	Form.dpCreditsUsed:=Round(Form.dpCredits.sum("use"); 2)
	$amount:=$p.amountOf($payment; Form.dpBills; Form.dpCredits; Form.dpExpenses; Form.dpRefunds)
	Form.dpAmount:=$amount
	Case of
		: ($payment.kind="BillPayment") && ($payment.supplier#Null)
			Form.dpBalance:="We owe "+$payment.supplier.name+" "+String(cs.ga_bills.me.supplierBalance($payment.UUID_Supplier); $p.money)+" in all (open bills less unused credits)."
		: ($payment.kind="Refund") && ($payment.customer#Null)
			Form.dpBalance:=$payment.customer.name+" has "+String(Form.dpRefunds.sum("open"); $p.money)+" of credit that can be given back."
	End case

	If (This._editable())
		If ($payment.amount#$amount)
			$payment.amount:=$amount
		End if
		If ($payment.method="Check") && ($payment.checkNumber=0) && ($payment.bankAccount#Null)
			Form.dpCheckHint:="Next check of the bank: "+String($p.nextCheckNumber($payment.UUID_BankAccount))+" (given at the save; type another to change it)"
		End if
		$check:=$p.checkPayment($payment; Form.dpBills; Form.dpCredits; Form.dpExpenses; Form.dpRefunds)
		Form.dpProblems:=$check.errors.copy().combine($check.warnings).join("\r")
		$canValidate:=$check.success
		If (Bool(Form.canValidate)#$canValidate)
			Form.canValidate:=$canValidate
			Form.validationRulesPassedWithSuccess:=$canValidate
			Form.validationRulesMessages:=$check.errors
			Form.sfw.drawButtons()
		End if
	Else
		Case of
			: ($payment.status="Void")
				Form.dpProblems:="This payment is void: it no longer counts. Its check number stays used."
			: ($payment.method="Check") && ($payment.printedStmp#0)
				Form.dpCheckHint:="Printed on "+String(cs.sfw_stmp.me.getDate($payment.printedStmp; True))+": to change it, void it and write a new one."
			: ($payment.payStmp#0) && Not(cs.ga_ledger.me.isOpen($payment.payDate))
				Form.dpProblems:="Dated on or before the closing date ("+String(cs.ga_ledger.me.closingDate())+"): the payment is locked."
		End case
	End if

Function _rowsChanged()
	Form.dpBills:=Form.dpBills
	Form.dpCredits:=Form.dpCredits
	Form.dpExpenses:=Form.dpExpenses
	Form.dpRefunds:=Form.dpRefunds
	This._activate_save_cancel_button()
	This.updateTotals()

Function _editable()->$editable : Boolean
	$editable:=(Form.current_item#Null) && Form.sfw.checkIsInModification() && Form.current_item.isEditable


	// MARK: - Lists

Function lb_dpBills()
	var $row : Object
	$row:=Form.current_dpBill
	Case of
		: ($row=Null)
		: (FORM Event.code=On Double Clicked) && ((FORM Event.columnName="Column_dpNumber") || Not(This._editable()))
			This._openBill($row.UUID_Bill)
		: (Not(This._editable()))
		: (FORM Event.code=On Double Clicked) && (FORM Event.columnName="Column_dpPay")
			This._payInFull($row)
			This._rowsChanged()
		: (FORM Event.code=On Data Change)
			$row.apply:=Round(Num($row.apply); 2)
			$row.discount:=Round(Num($row.discount); 2)
			This._rowsChanged()
	End case

Function lb_dpCredits()
	var $row : Object
	$row:=Form.current_dpCredit
	Case of
		: ($row=Null)
		: (FORM Event.code=On Double Clicked) && ((FORM Event.columnName="Column_crNumber") || Not(This._editable()))
			This._openBill($row.UUID_Bill)
		: (Not(This._editable()))
		: (FORM Event.code=On Double Clicked) && (FORM Event.columnName="Column_crUse")
			$row.use:=$row.open
			This._rowsChanged()
		: (FORM Event.code=On Data Change)
			$row.use:=Round(Num($row.use); 2)
			This._rowsChanged()
	End case

Function lb_dpExpenses()
	var $row : Object
	$row:=Form.current_dpExpense
	Case of
		: ($row=Null)
		: (Not(This._editable()))
		: ((FORM Event.code=On Clicked) || (FORM Event.code=On Double Clicked)) && (FORM Event.columnName="Column_exAccount")
			This._pickAccount($row)
		: (FORM Event.code=On Data Change)
			$row.amount:=Round(Num($row.amount); 2)
			This._rowsChanged()
	End case

Function lb_dpRefunds()
	var $row : Object
	$row:=Form.current_dpRefund
	Case of
		: ($row=Null)
		: (Not(This._editable()))
		: (FORM Event.code=On Double Clicked) && (FORM Event.columnName="Column_rfRefund")
			$row.refund:=$row.open
			This._rowsChanged()
		: (FORM Event.code=On Data Change)
			$row.refund:=Round(Num($row.refund); 2)
			This._rowsChanged()
	End case

	// a bill paid in full: its open amount, less the discount still offered when taken
Function _payInFull($row : Object)
	$row.apply:=Round($row.open-Num($row.discount); 2)

Function _openBill($uuid : Text)
	var $bill : cs.BillEntity
	$bill:=ds.Bill.get($uuid)
	If ($bill#Null)
		Form.sfw.openInANewWindow($bill; "accountsPayable"; ($bill.kind="Credit") ? "supplierCredits" : "bills")
	End if

	// the account of a check line: the selectNto1 list of the active accounts, under the cell
	// (Accounts payable is not offered: a bill is paid with Pay bills)
Function _pickAccount($row : Object)
	var $form : Object
	var $accounts : Collection
	var $account; $ap : cs.GLAccountEntity
	var $l; $t; $r; $b; $winRef : Integer
	$ap:=cs.ga_ledger.me.defaultAccount("DefaultA/P"; "")
	$accounts:=New collection
	For each ($account; ds.GLAccount.query("removed = :1"; False).orderBy("glac asc"))
		If ($ap=Null) || ($account.UUID#$ap.UUID)
			$accounts.push(New object("UUID"; $account.UUID; "label"; $account.label))
		End if
	End for each
	LISTBOX GET CELL COORDINATES(*; "lb_dpExpenses"; 1; Form.dpExpenses.indexOf($row)+1; $l; $t; $r; $b)
	CONVERT COORDINATES($l; $b; XY Current form; XY Main window)
	$form:=New object("colName"; "label"; "allData"; $accounts; "dataclass"; "GLAccount")
	$winRef:=Open form window("selectNto1"; Pop up form window; $l; $b)
	DIALOG("selectNto1"; $form)
	CLOSE WINDOW($winRef)
	If (OK=1) && ($form.item#Null)
		$row.UUID_GLAccount:=$form.item.UUID
		cs.ga_payables.me.decorate($row)
		This._rowsChanged()
	End if

Function bActionRows()
	var $menu; $choice : Text
	var $editable : Boolean
	var $payment : cs.DisbursementEntity
	var $row : Object
	$payment:=Form.current_item
	If ($payment=Null)
		return
	End if
	$editable:=This._editable()
	$menu:=Create menu
	Case of
		: ($payment.kind="BillPayment")
			This._menuItem($menu; "Pay all the bills (discounts taken, credits used)"; "--all"; $editable && (Form.dpBills.length>0))
			This._menuItem($menu; "Pay this bill in full"; "--full"; $editable && (Form.current_dpBill#Null))
			This._menuItem($menu; "Take the early payment discount on this bill"; "--discount"; $editable && (Form.current_dpBill#Null) && (Num(Form.current_dpBill.discountOffered)>0))
			This._menuItem($menu; "Use the supplier credits"; "--credits"; $editable && (Form.dpCredits.length>0))
			This._menuItem($menu; "Clear (pay nothing)"; "--clear"; $editable)
			APPEND MENU ITEM($menu; "-")
			This._menuItem($menu; "Open this bill"; "--open"; (Form.current_dpBill#Null))
		: ($payment.kind="Check")
			This._menuItem($menu; "Add a line"; "--add"; $editable)
			This._menuItem($menu; "Delete this line"; "--delete"; $editable && (Form.current_dpExpense#Null))
			This._menuItem($menu; "Change the account of this line..."; "--account"; $editable && (Form.current_dpExpense#Null))
			APPEND MENU ITEM($menu; "-")
			This._menuItem($menu; "Pay this supplier's bills instead"; "--toBills"; $editable && (String(Form.situation.mode)="add") && ($payment.supplier#Null))
		: ($payment.kind="Refund")
			This._menuItem($menu; "Give back all the credit"; "--refundAll"; $editable && (Form.dpRefunds.length>0))
			This._menuItem($menu; "Clear"; "--clear"; $editable)
	End case
	$choice:=Dynamic pop up menu($menu)
	RELEASE MENU($menu)

	Case of
		: ($choice="")
			return
		: ($choice="--all")
			cs.ga_payables.me.autoApply(Form.dpBills; Form.dpCredits; True)
		: ($choice="--full")
			This._payInFull(Form.current_dpBill)
		: ($choice="--discount")
			Form.current_dpBill.discount:=Num(Form.current_dpBill.discountOffered)
			This._payInFull(Form.current_dpBill)
		: ($choice="--credits")
			cs.ga_payables.me.useCredits(Form.dpBills; Form.dpCredits)
		: ($choice="--clear")
			For each ($row; Form.dpBills)
				$row.apply:=0
				$row.discount:=0
			End for each
			For each ($row; Form.dpCredits)
				$row.use:=0
			End for each
			For each ($row; Form.dpRefunds)
				$row.refund:=0
			End for each
		: ($choice="--open")
			This._openBill(Form.current_dpBill.UUID_Bill)
			return
		: ($choice="--add")
			Form.dpExpenses.push(cs.ga_payables.me.newExpenseRow())
		: ($choice="--delete")
			Form.dpExpenses.remove(Form.dpExpenses.indexOf(Form.current_dpExpense))
			Form.current_dpExpense:=Null
		: ($choice="--account")
			This._pickAccount(Form.current_dpExpense)
			return
		: ($choice="--toBills")
			// a new check to a supplier with bills becomes a bill payment (the lines typed are dropped)
			$payment.kind:="BillPayment"
			Form.dpExpenses:=New collection
			This.loadRows()
			This.redrawAndSetVisible()
		: ($choice="--refundAll")
			For each ($row; Form.dpRefunds)
				$row.refund:=$row.open
			End for each
	End case
	This._rowsChanged()

Function _menuItem($menu : Text; $label : Text; $param : Text; $enabled : Boolean)
	APPEND MENU ITEM($menu; $label; *)
	SET MENU ITEM PARAMETER($menu; -1; $param)
	If (Not($enabled))
		DISABLE MENU ITEM($menu; -1)
	End if


	// MARK: - Header

	// the payee: a read-only name; clicking it in Modify picks it (selectNto1 lists, as on POs)
Function selectPayee()
	var $payment : cs.DisbursementEntity
	var $menu; $choice : Text
	$payment:=Form.current_item
	If (Not(This._editable()))
		return
	End if
	Case of
		: (FORM Event.code=On Mouse Move)
			SET CURSOR(9000)
			return
		: (FORM Event.code#On Clicked) && (FORM Event.code#On Getting Focus)
			return
	End case
	Case of
		: ($payment.kind="BillPayment")
			$choice:="--supplier"
		: ($payment.kind="Refund")
			$choice:="--customer"
		Else
			$menu:=Create menu
			This._menuItem($menu; "A supplier..."; "--supplier"; True)
			This._menuItem($menu; "A customer..."; "--customer"; True)
			This._menuItem($menu; "Someone else (type the name on the check)"; "--other"; True)
			$choice:=Dynamic pop up menu($menu)
			RELEASE MENU($menu)
	End case
	Case of
		: ($choice="--supplier")
			This._setSupplier(cs.ga_supplierPicker.me.pick("Field_payeeName"))
		: ($choice="--customer")
			This._setCustomer(cs.ga_customerPicker.me.pick("Field_payeeName"))
		: ($choice="--other")
			$payment.UUID_Supplier:="0"*32
			$payment.UUID_Customer:="0"*32
			$payment.payeeType:="Other"
			$payment.payeeName:=""
			$payment.payeeAddress:=""
			This._payeeChanged()
			GOTO OBJECT(*; "entryField_payeeName")
	End case

Function _setSupplier($supplier : cs.SupplierEntity)
	var $payment : cs.DisbursementEntity:=Form.current_item
	If ($supplier=Null) || ($supplier.UUID=$payment.UUID_Supplier)
		return
	End if
	$payment.UUID_Supplier:=$supplier.UUID
	$payment.UUID_Customer:="0"*32
	$payment.payeeType:="Supplier"
	$payment.payeeName:=$supplier.name
	$payment.payeeAddress:=cs.ga_payables.me.addressOf($supplier)
	This._payeeChanged()

Function _setCustomer($customer : cs.CustomerEntity)
	var $payment : cs.DisbursementEntity:=Form.current_item
	If ($customer=Null) || ($customer.UUID=$payment.UUID_Customer)
		return
	End if
	$payment.UUID_Customer:=$customer.UUID
	$payment.UUID_Supplier:="0"*32
	$payment.payeeType:="Customer"
	$payment.payeeName:=$customer.name
	$payment.payeeAddress:=cs.ga_payables.me.addressOf($customer)
	This._payeeChanged()

Function _payeeChanged()
	This._activate_save_cancel_button()
	If (Form.current_item.kind#"Check")
		This.loadRows()
	End if
	This.redrawAndSetVisible()
	This._rowsChanged()

Function btnOpenPayee()
	var $payment : cs.DisbursementEntity:=Form.current_item
	Case of
		: ($payment=Null)
		: ($payment.supplier#Null)
			cs.ga_supplierPicker.me.open($payment.supplier; "btnOpenPayee")
		: ($payment.customer#Null)
			cs.ga_customerPicker.me.open($payment.customer; "btnOpenPayee")
	End case

Function drawPup_method()
	var $o : Object
	If (Form.current_item=Null)
		return
	End if
	$o:=cs.ga_payables.me.methods().query("method = :1"; Form.current_item.method).first()
	Form.sfw.drawButtonPup("pup_method"; ($o=Null) ? " " : $o.label; "sfw/image/skin/rainbow/icon/spacer-1x24.png"; False)

Function pup_method()
	var $menu; $choice : Text
	var $method : Object
	var $payment : cs.DisbursementEntity:=Form.current_item
	If (Not(This._editable()))
		return
	End if
	$menu:=Create menu
	For each ($method; cs.ga_payables.me.methods())
		APPEND MENU ITEM($menu; $method.label; *)
		SET MENU ITEM PARAMETER($menu; -1; $method.method)
		If ($method.method=$payment.method)
			SET MENU ITEM MARK($menu; -1; Char(18))
		End if
	End for each
	$choice:=Dynamic pop up menu($menu)
	RELEASE MENU($menu)
	If ($choice="") || ($choice=$payment.method)
		return
	End if
	// a card payment comes from a credit-card account, the others from a bank
	If (($choice="Credit card")#($payment.method="Credit card"))
		$payment.UUID_BankAccount:=cs.ga_payables.me.defaultAccountUUID($choice)
	End if
	$payment.method:=$choice
	If ($choice#"Check")
		$payment.checkNumber:=0
	End if
	This._activate_save_cancel_button()
	This.redrawAndSetVisible()
	This.updateTotals()

Function drawPup_bankAccount()
	var $account : cs.GLAccountEntity
	If (Form.current_item=Null)
		return
	End if
	$account:=Form.current_item.bankAccount
	Form.sfw.drawButtonPup("pup_bankAccount"; ($account=Null) ? "Choose the account" : $account.label; "sfw/image/skin/rainbow/icon/spacer-1x24.png"; ($account=Null))

Function pup_bankAccount()
	var $menu; $choice : Text
	var $account : cs.GLAccountEntity
	var $payment : cs.DisbursementEntity:=Form.current_item
	If (Not(This._editable()))
		return
	End if
	$menu:=Create menu
	For each ($account; cs.ga_payables.me.payingAccounts($payment.method))
		APPEND MENU ITEM($menu; $account.label; *)
		SET MENU ITEM PARAMETER($menu; -1; $account.UUID)
		If ($account.UUID=$payment.UUID_BankAccount)
			SET MENU ITEM MARK($menu; -1; Char(18))
		End if
	End for each
	If (Count menu items($menu)=0)
		APPEND MENU ITEM($menu; "(no account of type "+(($payment.method="Credit card") ? "Credit Card" : "Bank")+" in the Chart of Accounts)")
		DISABLE MENU ITEM($menu; -1)
	End if
	$choice:=Dynamic pop up menu($menu)
	RELEASE MENU($menu)
	If ($choice#"") && ($choice#$payment.UUID_BankAccount)
		$payment.UUID_BankAccount:=$choice
		If ($payment.status="")
			$payment.checkNumber:=0  // the next number of the new bank
		End if
		This._activate_save_cancel_button()
		This.drawPup_bankAccount()
		This.updateTotals()
	End if

Function entryField_date()
	If (FORM Event.code=On Data Change)
		// a computed attribute (a stamp behind it): tell sfw the record changed; the discounts
		// offered depend on the date
		This._datesChanged()
	End if

Function btnDatePickerDate()
	If (FORM Event.code=On Clicked) && This._editable()
		If (cs.ga_datePicker.me.pickInto(Form.current_item; "payDate"; "entryField_date"))
			This._datesChanged()
		End if
	End if

Function _datesChanged()
	var $row : Object
	var $bill : cs.BillEntity
	For each ($row; Form.dpBills)
		$bill:=ds.Bill.get($row.UUID_Bill)
		$row.discountOffered:=cs.ga_bills.me.discountOffered($bill; cs.ga_payables.me.accountingDate(Form.current_item))
	End for each
	This._rowsChanged()

Function entryField_checkNumber()
	If (FORM Event.code=On Data Change)
		This.updateTotals()
	End if

Function entryField_payeeName()
	If (FORM Event.code=On Data Change)
		This.updateTotals()
	End if
