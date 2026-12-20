// panel_bankDeposit: one deposit (BankDeposit), QuickBooks "Make Deposits".
// - Header: bank account, date (calendar button), memo; the bank details and the total.
// - Payments tab: the payments waiting in Undeposited funds (Form.bdRows), ticked when they go
//   to the bank; the ribbon filters the list (method, customer, received up to a date: a filter
//   only hides rows, a ticked row stays ticked), shows the totals, the problems and the Actions
//   (select all shown, clear, add other money / a bank fee, remove a line, open the payment).
//   Under it, the other money (Form.bdOther): account, memo, amount (negative: kept by the bank).
// - Saved = posted: Save stays disabled while the deposit has a problem; after the save,
//   BankDepositEntity writes the lines and the journal entry (ga_banking.writeDeposit).
// - Void deposits and deposits dated in a closed period are read-only (Form.notEditable).
//   While read-only, the list shows only the payments of the deposit.
singleton Class constructor


Function _activate_save_cancel_button()
	Form.current_item.UUID:=Form.current_item.UUID


Function formMethod()
	If (Form.bdRows=Null)
		Form.bdRows:=New collection
		Form.bdShown:=New collection
		Form.bdOther:=New collection
		Form.bdRowsAll:=False
		Form.bdFilterMethod:=""
		Form.bdFilterCustomer:=""
		Form.bdFilterUpTo:=!00-00-00!
		Form.bdPayments:=0
		Form.bdPaymentsLabel:="Payments ticked"
		Form.bdOtherTotal:=0
		Form.bdFees:=0
		Form.bdTotal:=0
		Form.bdProblems:=""
		Form.bdHelp:=""
		Form.bdTitle:=""
		Form.bdBankInfo:=""
	End if
	// before panelFormMethod, so sfw already sees the right editable state
	Form.notEditable:=(Form.current_item#Null) && (String(Form.situation.mode)#"add") && (String(Form.situation.mode)#"duplicate") && Not(Form.current_item.isEditable)
	Form.sfw.panelFormMethod()
	// sfw sets canValidate to True on a data change: the panel's own checks decide again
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
	var $editable : Boolean
	var $widthSubform; $heightSubform; $left; $top; $right; $bottom; $otherHeight : Integer

	$editable:=This._editable()
	If ($editable#Bool(Form.bdRowsAll))
		// Modify / Cancel: every waiting payment while editing, only the deposited ones otherwise
		This.loadRows()
	End if
	OBJECT SET ENTERABLE(*; "Column_bdSelected"; $editable)
	OBJECT SET ENTERABLE(*; "Column_boMemo"; $editable)
	OBJECT SET ENTERABLE(*; "Column_boAmount"; $editable)
	OBJECT SET VISIBLE(*; "btnDatePickerDate"; $editable)
	This.drawPup_bank()
	This.drawPup_filterMethod()

	// the list-tab layout: the ribbon down the left side, Actions at the bottom, the payment list
	// filling the rest above the other-money list (as the Step tab of the planning panel)
	OBJECT GET SUBFORM CONTAINER SIZE($widthSubform; $heightSubform)
	OBJECT GET COORDINATES(*; "rec_bkgd"; $left; $top; $right; $bottom)
	OBJECT SET COORDINATES(*; "rec_bkgd"; $left; $top; $right; $heightSubform)
	OBJECT GET COORDINATES(*; "lb_boRows"; $left; $top; $right; $bottom)
	$otherHeight:=$bottom-$top
	OBJECT SET COORDINATES(*; "lb_boRows"; $left; $heightSubform-$otherHeight; $widthSubform; $heightSubform)
	OBJECT GET COORDINATES(*; "Text_other"; $left; $top; $right; $bottom)
	OBJECT SET COORDINATES(*; "Text_other"; $left; $heightSubform-$otherHeight-($bottom-$top)-4; $widthSubform; $heightSubform-$otherHeight-4)
	OBJECT GET COORDINATES(*; "lb_bdRows"; $left; $top; $right; $bottom)
	OBJECT SET COORDINATES(*; "lb_bdRows"; $left; $top; $widthSubform; $heightSubform-$otherHeight-26)
	OBJECT GET COORDINATES(*; "bActionRows"; $left; $top; $right; $bottom)
	OBJECT SET COORDINATES(*; "bActionRows"; $left; $heightSubform-5-($bottom-$top); $right; $heightSubform-5)
	OBJECT GET COORDINATES(*; "bd_help"; $left; $top; $right; $bottom)
	OBJECT SET COORDINATES(*; "bd_help"; $left; $top; $right; $heightSubform-35)


	// MARK: - Rows

Function loadRows()
	Form.bdRowsAll:=This._editable()
	If (Form.current_item=Null)
		Form.bdRows:=New collection
		Form.bdOther:=New collection
	Else
		Form.bdRows:=cs.ga_banking.me.paymentRows(Form.current_item; Form.bdRowsAll)
		Form.bdOther:=cs.ga_banking.me.otherRows(Form.current_item)
	End if
	Form.current_bdRow:=Null
	Form.current_boRow:=Null
	This.applyFilter()

	// the rows shown: the filters of the ribbon (a hidden row keeps its tick)
Function applyFilter()
	var $rows : Collection
	var $customer : Text
	$rows:=Form.bdRows
	If (Form.bdFilterMethod#"")
		$rows:=$rows.query("method = :1"; Form.bdFilterMethod)
	End if
	$customer:=Form.bdFilterCustomer
	If ($customer#"")
		$rows:=$rows.query("customerName = :1"; "@"+$customer+"@")
	End if
	If (Form.bdFilterUpTo#!00-00-00!)
		$rows:=$rows.query("paymentDate <= :1"; Form.bdFilterUpTo)
	End if
	Form.bdShown:=$rows
	This.updateTotals()

	// totals, problems, help and the Save button
Function updateTotals()
	var $check; $totals : Object
	var $canValidate : Boolean
	var $deposit : cs.BankDepositEntity
	var $hidden : Integer

	$deposit:=Form.current_item
	Form.bdProblems:=""
	Form.bdHelp:=""
	If ($deposit=Null)
		return
	End if
	Form.bdTitle:=(($deposit.number=0) ? "New deposit" : "Deposit #"+String($deposit.number))+"  "+$deposit.stateText
	Form.bdBankInfo:=cs.ga_banking.me.bankText($deposit.bankAccount)
	$totals:=cs.ga_banking.me.totals(Form.bdRows; Form.bdOther)
	Form.bdPayments:=$totals.payments
	Form.bdOtherTotal:=$totals.other
	Form.bdFees:=$totals.fees
	Form.bdTotal:=$totals.total
	$hidden:=Form.bdRows.query("selected = :1"; True).length-Form.bdShown.query("selected = :1"; True).length
	Form.bdPaymentsLabel:="Payments ticked: "+String($totals.paymentCount)+(($hidden>0) ? " ("+String($hidden)+" hidden by the filters)" : "")

	If (This._editable())
		$deposit.total:=$totals.total
		$check:=cs.ga_banking.me.checkDeposit($deposit; Form.bdRows; Form.bdOther)
		Form.bdProblems:=$check.errors.copy().combine($check.warnings).join("\r")
		$canValidate:=$check.success
		If (Bool(Form.canValidate)#$canValidate)
			Form.canValidate:=$canValidate
			Form.validationRulesPassedWithSuccess:=$canValidate
			Form.validationRulesMessages:=$check.errors
			Form.sfw.drawButtons()
		End if
		Form.bdHelp:="Tick the payments you take to the bank (Actions > Select all shown ticks the list). "+\
			"Money that did not come through Receive payment (a refund, interest) goes under Other money, with the account it comes from; "+\
			"a fee the bank keeps is a line with a negative amount (Actions > Add a bank fee)."
	Else
		Case of
			: ($deposit.status="Void")
				Form.bdProblems:="This deposit is void: it no longer counts, its payments are waiting again."
			: ($deposit.depositStmp#0) && Not(cs.ga_ledger.me.isOpen($deposit.depositDate))
				Form.bdProblems:="Dated on or before the closing date ("+String(cs.ga_ledger.me.closingDate())+"): the deposit is locked."
		End case
	End if

Function lb_bdRows()
	var $row : Object
	$row:=Form.current_bdRow
	Case of
		: ($row=Null)
			return
		: (FORM Event.code=On Double Clicked) && (FORM Event.columnName#"Column_bdSelected")
			This._openPayment($row)
		: (Not(This._editable()))
			return
		: (FORM Event.code=On Data Change)
			This._rowsChanged()
	End case

Function lb_boRows()
	var $row : Object
	var $menu; $choice : Text
	var $account : cs.GLAccountEntity
	$row:=Form.current_boRow
	Case of
		: ($row=Null)
			return
		: (Not(This._editable()))
			return
		: (FORM Event.code=On Clicked) && (FORM Event.columnName="Column_boAccount")
			$menu:=ds.GLAccount.accountMenu(String($row.UUID_GLAccount))
			$choice:=Dynamic pop up menu($menu)
			RELEASE MENU($menu)
			If ($choice#"")
				$account:=ds.GLAccount.get($choice)
				$row.UUID_GLAccount:=$choice
				$row.accountLabel:=($account=Null) ? "" : $account.label
				This._rowsChanged()
			End if
		: (FORM Event.code=On Data Change)
			$row.amount:=Round(Num($row.amount); 2)
			This._rowsChanged()
	End case

Function bActionRows()
	var $menu; $choice : Text
	var $row : Object
	var $editable : Boolean

	$editable:=This._editable()
	$menu:=Create menu
	APPEND MENU ITEM($menu; "Select all shown"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--all")
	If (Not($editable)) || (Form.bdShown.length=0)
		DISABLE MENU ITEM($menu; -1)
	End if
	APPEND MENU ITEM($menu; "Clear all"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--none")
	If (Not($editable))
		DISABLE MENU ITEM($menu; -1)
	End if
	APPEND MENU ITEM($menu; "-")
	APPEND MENU ITEM($menu; "Add other money"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--other")
	If (Not($editable))
		DISABLE MENU ITEM($menu; -1)
	End if
	APPEND MENU ITEM($menu; "Add a bank fee"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--fee")
	If (Not($editable))
		DISABLE MENU ITEM($menu; -1)
	End if
	APPEND MENU ITEM($menu; "Remove this other-money line"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--remove")
	If (Not($editable)) || (Form.current_boRow=Null)
		DISABLE MENU ITEM($menu; -1)
	End if
	APPEND MENU ITEM($menu; "-")
	APPEND MENU ITEM($menu; "Clear the filters"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--clearFilters")
	APPEND MENU ITEM($menu; "Open the payment"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--open")
	If (Form.current_bdRow=Null)
		DISABLE MENU ITEM($menu; -1)
	End if
	$choice:=Dynamic pop up menu($menu)
	RELEASE MENU($menu)

	Case of
		: ($choice="--all")
			For each ($row; Form.bdShown)
				$row.selected:=True
			End for each
			This._rowsChanged()
		: ($choice="--none")
			For each ($row; Form.bdRows)
				$row.selected:=False
			End for each
			This._rowsChanged()
		: ($choice="--other") || ($choice="--fee")
			$row:=cs.ga_banking.me.newOtherRow($choice="--fee")
			Form.bdOther.push($row)
			Form.current_boRow:=$row
			This._rowsChanged()
		: ($choice="--remove")
			Form.bdOther.remove(Form.bdOther.indexOf(Form.current_boRow))
			Form.current_boRow:=Null
			This._rowsChanged()
		: ($choice="--clearFilters")
			Form.bdFilterMethod:=""
			Form.bdFilterCustomer:=""
			Form.bdFilterUpTo:=!00-00-00!
			This.drawPup_filterMethod()
			This.applyFilter()
		: ($choice="--open")
			This._openPayment(Form.current_bdRow)
	End case

Function _openPayment($row : Object)
	var $payment : cs.CustomerPaymentEntity
	If ($row=Null)
		return
	End if
	$payment:=ds.CustomerPayment.get($row.UUID_CustomerPayment)
	If ($payment#Null)
		Form.sfw.openInANewWindow($payment; "accounting"; "receivePayment")
	End if

Function _rowsChanged()
	Form.bdRows:=Form.bdRows
	Form.bdShown:=Form.bdShown
	Form.bdOther:=Form.bdOther
	This._activate_save_cancel_button()
	This.updateTotals()

Function _editable()->$editable : Boolean
	$editable:=(Form.current_item#Null) && Form.sfw.checkIsInModification() && Form.current_item.isEditable


	// MARK: - Filters (ribbon; they work while reading too)

Function drawPup_filterMethod()
	var $o : Object
	var $title : Text
	$title:="All methods"
	If (Form.bdFilterMethod#"")
		$o:=ds.CustomerPayment.methods().query("method = :1"; Form.bdFilterMethod).first()
		$title:=($o=Null) ? Form.bdFilterMethod : $o.label
	End if
	Form.sfw.drawButtonPup("pup_filterMethod"; $title; "sfw/image/skin/rainbow/icon/spacer-1x24.png"; False)

Function pup_filterMethod()
	var $menu; $choice : Text
	var $method : Object
	$menu:=Create menu
	APPEND MENU ITEM($menu; "All methods"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--all")
	APPEND MENU ITEM($menu; "-")
	For each ($method; ds.CustomerPayment.methods())
		If ($method.method="Credit")
			continue
		End if
		APPEND MENU ITEM($menu; $method.label; *)
		SET MENU ITEM PARAMETER($menu; -1; $method.method)
		If ($method.method=Form.bdFilterMethod)
			SET MENU ITEM MARK($menu; -1; Char(18))
		End if
	End for each
	$choice:=Dynamic pop up menu($menu)
	RELEASE MENU($menu)
	If ($choice#"")
		Form.bdFilterMethod:=($choice="--all") ? "" : $choice
		This.drawPup_filterMethod()
		This.applyFilter()
	End if

Function bd_filterCustomer()
	If (FORM Event.code=On After Edit)
		Form.bdFilterCustomer:=Get edited text
		This.applyFilter()
	End if

Function bd_filterUpTo()
	If (FORM Event.code=On Data Change)
		This.applyFilter()
	End if

Function btnDatePickerUpTo()
	If (FORM Event.code=On Clicked)
		If (cs.ga_datePicker.me.pickInto(Form; "bdFilterUpTo"; "bd_filterUpTo"))
			This.applyFilter()
		End if
	End if


	// MARK: - Header

Function entryField_date()
	If (FORM Event.code=On Data Change)
		// the date is a computed attribute (a stamp behind it): tell sfw the record changed, or Accept stays off
		This._activate_save_cancel_button()
		This.updateTotals()
	End if

	// the calendar next to the date (ga_datePicker); only while the deposit can be changed
Function btnDatePickerDate()
	If (FORM Event.code=On Clicked) && This._editable()
		If (cs.ga_datePicker.me.pickInto(Form.current_item; "depositDate"; "entryField_date"))
			This._activate_save_cancel_button()
			This.updateTotals()
		End if
	End if

Function drawPup_bank()
	var $account : cs.GLAccountEntity
	If (Form.current_item=Null)
		return
	End if
	$account:=Form.current_item.bankAccount
	Form.sfw.drawButtonPup("pup_bank"; ($account=Null) ? "Choose the bank account" : $account.label; "sfw/image/skin/rainbow/icon/spacer-1x24.png"; ($account=Null))

Function pup_bank()
	var $choice : Text
	If (Not(This._editable()))
		return
	End if
	$choice:=cs.ga_banking.me.pickBank(Form.current_item.UUID_BankAccount; "")
	If ($choice#"") && ($choice#Form.current_item.UUID_BankAccount)
		Form.current_item.UUID_BankAccount:=$choice
		This._activate_save_cancel_button()
		This.drawPup_bank()
		This.updateTotals()
	End if
