// panel_customerPayment: one customer payment (CustomerPayment), QuickBooks "Receive Payment".
// - Header: customer, date (calendar button), amount received, method, reference (check #),
//   deposit to (Undeposited funds or a bank), memo.
// - Invoices tab, three titled sections (the client's mockup):
//   - Outstanding invoices (Form.cpRows): the customer's open invoices, with the amount to Apply
//     and the Discount taken on each;
//   - Credits (Form.cpCredits): its credit memos with credit left and its money credit (earlier
//     payments not fully used), with what this payment Uses of each to pay the invoices;
//   - Debit memos to collect (Form.cpDebits): its stand-alone debit memos still open, with what
//     the payment Collects.
//   The ribbon shows the totals, the problems and the Actions (auto-apply oldest first, use the
//   credits, pay in full, take the early payment discount, collect a debit memo, clear).
// - Saved = posted: Save stays disabled while the payment has a problem; after the save,
//   CustomerPaymentEntity writes the lines and the journal entry (ga_receivables.writePayment).
// - Void payments, legacy credits, payments dated in a closed period and payments already in a
//   deposit (BankDeposit) are read-only (Form.notEditable). While read-only, the tab shows only
//   the invoices the payment paid. The header shows where the money is (cp_depositInfo:
//   "Deposited on ... in ...", or "Waiting to be deposited").
singleton Class constructor


Function _activate_save_cancel_button()
	Form:C1466.current_item.UUID:=Form:C1466.current_item.UUID


Function formMethod()
	If (Form:C1466.cpRows=Null:C1517)
		Form:C1466.cpRows:=New collection:C1472
		Form:C1466.cpCredits:=New collection:C1472
		Form:C1466.cpDebits:=New collection:C1472
		Form:C1466.cpCreditsUsed:=0
		Form:C1466.cpDebitApplied:=0
		Form:C1466.cpRowsAll:=False:C215
		Form:C1466.cpOwed:=0
		Form:C1466.cpCredit:=0
		Form:C1466.cpApplied:=0
		Form:C1466.cpDiscounts:=0
		Form:C1466.cpUnapplied:=0
		Form:C1466.cpUnappliedLabel:="Credit left"
		Form:C1466.cpProblems:=""
		Form:C1466.cpHelp:=""
		Form:C1466.cpTitle:=""
	End if
	// before panelFormMethod, so sfw already sees the right editable state
	Form:C1466.notEditable:=(Form:C1466.current_item#Null:C1517) && (String:C10(Form:C1466.situation.mode)#"add") && (String:C10(Form:C1466.situation.mode)#"duplicate") && Not:C34(Form:C1466.current_item.isEditable)
	Form:C1466.sfw.panelFormMethod()
	// sfw sets canValidate to True on a data change: the panel's own checks decide again
	If (FORM Event:C1606.code=On Data Change:K2:15)
		This:C1470.updateTotals()
	End if 
	If (Form:C1466.sfw.updateOfPanelNeeded())
		This:C1470.loadRows()
	End if
	If (Form:C1466.sfw.recalculationOfPanelPageNeeded())
		This:C1470.updateTotals()
	End if
	If (Form:C1466.sfw.redrawAndSetVisibleInPanelNeeded())
		This:C1470.redrawAndSetVisible()
	End if


Function redrawAndSetVisible()
	var $editable : Boolean
	var $widthSubform; $heightSubform; $left; $top; $right; $bottom : Integer

	$editable:=This:C1470._editable()
	If ($editable#Bool:C1537(Form:C1466.cpRowsAll))
		// Modify / Cancel: all the open invoices while editing, only the paid ones otherwise
		This:C1470.loadRows()
	End if
	OBJECT SET ENTERABLE:C238(*; "Column_cpApply"; $editable)
	OBJECT SET ENTERABLE:C238(*; "Column_cpDiscount"; $editable)
	OBJECT SET ENTERABLE:C238(*; "Column_crUse"; $editable)
	OBJECT SET ENTERABLE:C238(*; "Column_dbApply"; $editable)
	OBJECT SET VISIBLE:C603(*; "btnDatePickerDate"; $editable)
	This:C1470.drawPup_customer()
	This:C1470.drawPup_method()
	This:C1470.drawPup_depositAccount()

	// the list-tab layout: the ribbon down the left side, Actions at the bottom, the list filling
	// the rest (as the Step tab of the planning panel)
	OBJECT GET SUBFORM CONTAINER SIZE:C1148($widthSubform; $heightSubform)
	OBJECT GET COORDINATES:C663(*; "rec_bkgd"; $left; $top; $right; $bottom)
	OBJECT SET COORDINATES:C1248(*; "rec_bkgd"; $left; $top; $right; $heightSubform)
	This:C1470._layoutSections($widthSubform; $heightSubform)
	OBJECT GET COORDINATES:C663(*; "bActionRows"; $left; $top; $right; $bottom)
	OBJECT SET COORDINATES:C1248(*; "bActionRows"; $left; $heightSubform-5-($bottom-$top); $right; $heightSubform-5)
	OBJECT GET COORDINATES:C663(*; "cp_help"; $left; $top; $right; $bottom)
	OBJECT SET COORDINATES:C1248(*; "cp_help"; $left; $top; $right; $heightSubform-35)


	// the three sections share the height on the right of the ribbon: invoices half, credits and
	// debit memos a quarter each (a section header is 24 px)
Function _layoutSections($width : Integer; $height : Integer)
	var $top; $free; $hInvoices; $hCredits; $hDebits : Integer
	$top:=91
	$free:=$height-$top-(3*24)-10
	If ($free<150)
		$free:=150
	End if
	$hInvoices:=$free\2
	$hCredits:=($free-$hInvoices)\2
	$hDebits:=$free-$hInvoices-$hCredits
	$top:=This:C1470._placeSection("invoices"; "lb_cpRows"; $top; $hInvoices; $width)
	$top:=This:C1470._placeSection("credits"; "lb_cpCredits"; $top+5; $hCredits; $width)
	$top:=This:C1470._placeSection("debits"; "lb_cpDebits"; $top+5; $hDebits; $width)

	// the band, its title and the list under it; returns the bottom of the list
Function _placeSection($prefix : Text; $list : Text; $top : Integer; $listHeight : Integer; $width : Integer)->$bottom : Integer
	var $left; $t; $right; $b : Integer
	OBJECT GET COORDINATES:C663(*; $prefix+"_header"; $left; $t; $right; $b)
	OBJECT SET COORDINATES:C1248(*; $prefix+"_header"; $left; $top; $width; $top+24)
	OBJECT GET COORDINATES:C663(*; "section_"+$prefix; $left; $t; $right; $b)
	OBJECT SET COORDINATES:C1248(*; "section_"+$prefix; $left; $top+4; $right; $top+21)
	OBJECT GET COORDINATES:C663(*; $list; $left; $t; $right; $b)
	$bottom:=$top+24+$listHeight
	OBJECT SET COORDINATES:C1248(*; $list; $left; $top+24; $width; $bottom)


	// MARK: - Invoice, credit and debit rows

Function loadRows()
	Form:C1466.cpRowsAll:=This:C1470._editable()
	If (Form:C1466.current_item=Null:C1517)
		Form:C1466.cpRows:=New collection:C1472
		Form:C1466.cpCredits:=New collection:C1472
		Form:C1466.cpDebits:=New collection:C1472
	Else
		Form:C1466.cpRows:=cs:C1710.ga_receivables.me.rowsForPayment(Form:C1466.current_item; Form:C1466.cpRowsAll)
		Form:C1466.cpCredits:=cs:C1710.ga_receivables.me.creditRowsForPayment(Form:C1466.current_item; Form:C1466.cpRowsAll)
		Form:C1466.cpDebits:=cs:C1710.ga_receivables.me.debitRowsForPayment(Form:C1466.current_item; Form:C1466.cpRowsAll)
	End if
	Form:C1466.current_cpRow:=Null:C1517
	Form:C1466.current_cpCredit:=Null:C1517
	Form:C1466.current_cpDebit:=Null:C1517
	This:C1470.updateTotals()

	// totals, problems, help and the Save button
Function updateTotals()
	var $check : Object
	var $canValidate : Boolean
	var $payment : cs:C1710.CustomerPaymentEntity
	var $customerUUID : Text

	$payment:=Form:C1466.current_item
	Form:C1466.cpProblems:=""
	Form:C1466.cpHelp:=""
	If ($payment=Null:C1517)
		return
	End if
	Form:C1466.cpTitle:=(($payment.number=0) ? "New payment" : "Payment #"+String:C10($payment.number))+"  "+$payment.stateText
	$customerUUID:=String:C10($payment.UUID_Customer)
	If (cs:C1710.sfw_string.me.isAnEmptyUUID($customerUUID))
		Form:C1466.cpOwed:=0
		Form:C1466.cpCredit:=0
	Else
		Form:C1466.cpOwed:=cs:C1710.ga_receivables.me.customerOwed($customerUUID)
		Form:C1466.cpCredit:=cs:C1710.ga_receivables.me.customerCredit($customerUUID; String:C10($payment.UUID))
	End if
	Form:C1466.cpApplied:=Round:C94(Form:C1466.cpRows.sum("apply"); 2)
	Form:C1466.cpDiscounts:=Round:C94(Form:C1466.cpRows.sum("discount"); 2)
	Form:C1466.cpCreditsUsed:=Round:C94(Form:C1466.cpCredits.sum("use"); 2)
	Form:C1466.cpDebitApplied:=Round:C94(Form:C1466.cpDebits.sum("apply"); 2)
	// what is left of the money and the credits used, once the invoices and debit memos got theirs
	Form:C1466.cpUnapplied:=Round:C94($payment.amount+Form:C1466.cpCreditsUsed-Form:C1466.cpApplied-Form:C1466.cpDebitApplied; 2)
	Form:C1466.cpUnappliedLabel:=(Form:C1466.cpUnapplied<0) ? "Still to pay (not covered)" : "Credit left (not applied)"
	OBJECT SET RGB COLORS:C628(*; "cp_unapplied"; Choose:C955(Form:C1466.cpUnapplied=0; 0x00007A00; 0x00B06000); Background color none:K23:10)

	If (This:C1470._editable())
		$check:=cs:C1710.ga_receivables.me.checkPayment($payment; Form:C1466.cpRows; Form:C1466.cpCredits; Form:C1466.cpDebits)
		Form:C1466.cpProblems:=$check.errors.copy().combine($check.warnings).join("\r")
		$canValidate:=$check.success
		If (Bool:C1537(Form:C1466.canValidate)#$canValidate)
			Form:C1466.canValidate:=$canValidate
			Form:C1466.validationRulesPassedWithSuccess:=$canValidate
			Form:C1466.validationRulesMessages:=$check.errors
			Form:C1466.sfw.drawButtons()
		End if
		Form:C1466.cpHelp:="Type the amount received, then what each invoice gets in Apply (Actions > Auto-apply oldest first fills it). "+\
			"A discount is money the customer may keep (early payment term). What is applied to nothing stays a credit of the customer. "+\
			"Credits the customer has (credit memos, money paid before) pay invoices too: type what to Use, or Actions > Use the credits."
	Else
		Case of
			: ($payment.status="Void")
				Form:C1466.cpProblems:="This payment is void: it no longer counts."
			: ($payment.isLegacy)
				Form:C1466.cpHelp:="A credit the customer had in the legacy application on the start date. Use it with a new payment of 0, method \"Apply credit\"."
			: ($payment.paymentStmp#0) && Not:C34(cs:C1710.ga_ledger.me.isOpen($payment.paymentDate))
				Form:C1466.cpProblems:="Dated on or before the closing date ("+String:C10(cs:C1710.ga_ledger.me.closingDate())+"): the payment is locked."
			: (cs:C1710.ga_banking.me.depositLineOf($payment)#Null:C1517)
				Form:C1466.cpHelp:="The money of this payment was taken to the bank ("+$payment.depositText+"). To change or void the payment, void that deposit first (Make deposit)."
		End case
	End if

Function lb_cpRows()
	var $row : Object
	$row:=Form:C1466.current_cpRow
	Case of
		: ($row=Null:C1517)
			return
		: (FORM Event:C1606.code=On Double Clicked:K2:5) && (FORM Event:C1606.columnName="Column_cpInvoice")
			This:C1470._openInvoice($row)
		: (Not:C34(This:C1470._editable()))
			return
		: (FORM Event:C1606.code=On Double Clicked:K2:5) && (FORM Event:C1606.columnName="Column_cpApply")
			This:C1470._payInFull($row)
			This:C1470._rowsChanged()
		: (FORM Event:C1606.code=On Data Change:K2:15)
			$row.apply:=Round:C94(Num:C11($row.apply); 2)
			$row.discount:=Round:C94(Num:C11($row.discount); 2)
			This:C1470._rowsChanged()
	End case

Function lb_cpCredits()
	var $row : Object
	$row:=Form:C1466.current_cpCredit
	Case of
		: ($row=Null:C1517)
			return
		: (FORM Event:C1606.code=On Double Clicked:K2:5) && (FORM Event:C1606.columnName="Column_crDescription")
			This:C1470._openCredit($row)
		: (Not:C34(This:C1470._editable()))
			return
		: (FORM Event:C1606.code=On Double Clicked:K2:5) && (FORM Event:C1606.columnName="Column_crUse")
			$row.use:=This:C1470._creditNeeded($row)
			This:C1470._rowsChanged()
		: (FORM Event:C1606.code=On Data Change:K2:15)
			$row.use:=Round:C94(Num:C11($row.use); 2)
			This:C1470._rowsChanged()
	End case

Function lb_cpDebits()
	var $row : Object
	$row:=Form:C1466.current_cpDebit
	Case of
		: ($row=Null:C1517)
			return
		: (FORM Event:C1606.code=On Double Clicked:K2:5) && (FORM Event:C1606.columnName="Column_dbDescription")
			This:C1470._openDebit($row)
		: (Not:C34(This:C1470._editable()))
			return
		: (FORM Event:C1606.code=On Double Clicked:K2:5) && (FORM Event:C1606.columnName="Column_dbApply")
			$row.apply:=$row.open
			This:C1470._rowsChanged()
		: (FORM Event:C1606.code=On Data Change:K2:15)
			$row.apply:=Round:C94(Num:C11($row.apply); 2)
			This:C1470._rowsChanged()
	End case

	// what a credit row can still cover: what the invoices and debit memos get, less the money
	// received and the other credits used; a credit memo pays invoices only; at most its available
Function _creditNeeded($row : Object)->$amount : Real
	var $covered; $toPay; $invoicesLeft : Real
	$covered:=Round:C94(Form:C1466.current_item.amount+Form:C1466.cpCredits.sum("use")-Num:C11($row.use); 2)
	$toPay:=Round:C94(Form:C1466.cpRows.sum("apply")+Form:C1466.cpDebits.sum("apply"); 2)
	$amount:=Round:C94($toPay-$covered; 2)
	If ($row.kind="Credit memo")
		$invoicesLeft:=Round:C94(Form:C1466.cpRows.sum("apply")-(Form:C1466.cpCredits.query("kind = :1"; "Credit memo").sum("use")-Num:C11($row.use)); 2)
		If ($invoicesLeft<$amount)
			$amount:=$invoicesLeft
		End if
	End if
	If ($amount>$row.open)
		$amount:=$row.open
	End if
	If ($amount<0)
		$amount:=0
	End if

	// Use the credits: what the money received does not cover is paid by the credits, credit
	// memos first (oldest first), then the money credit
Function _useCredits()
	var $row : Object
	For each ($row; Form:C1466.cpCredits)
		$row.use:=0
	End for each
	For each ($row; Form:C1466.cpCredits.query("kind = :1"; "Credit memo").combine(Form:C1466.cpCredits.query("kind = :1"; "Money credit")))
		$row.use:=This:C1470._creditNeeded($row)
	End for each

Function _openCredit($row : Object)
	var $memo : cs:C1710.CreditMemoEntity
	If ($row.kind#"Credit memo")
		return
	End if
	$memo:=ds:C1482.CreditMemo.get($row.sourceUUID)
	If ($memo#Null:C1517)
		Form:C1466.sfw.openInANewWindow($memo; "accounting"; "creditMemos")
	End if

Function _openDebit($row : Object)
	var $memo : cs:C1710.DebitMemoEntity
	$memo:=ds:C1482.DebitMemo.get($row.UUID_DebitMemo)
	If ($memo#Null:C1517)
		Form:C1466.sfw.openInANewWindow($memo; "accounting"; "debitMemos")
	End if

Function bActionRows()
	var $menu; $choice : Text
	var $row : Object
	var $editable : Boolean
	var $left : Real

	$row:=Form:C1466.current_cpRow
	$editable:=This:C1470._editable()
	$menu:=Create menu:C408
	APPEND MENU ITEM:C411($menu; "Auto-apply oldest first"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--auto")
	If (Not:C34($editable)) || (Form:C1466.cpRows.length=0)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Pay this invoice in full"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--full")
	If (Not:C34($editable)) || ($row=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Take the early payment discount"+(($row=Null:C1517) ? "" : " ("+String:C10(Num:C11($row.suggestedDiscount); "###,###,##0.00")+")"); *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--discount")
	If (Not:C34($editable)) || ($row=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	Else
		If (Num:C11($row.suggestedDiscount)=0)
			DISABLE MENU ITEM:C150($menu; -1)
		End if
	End if
	APPEND MENU ITEM:C411($menu; "Clear this invoice"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--clear")
	If (Not:C34($editable)) || ($row=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Clear all"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--clearAll")
	If (Not:C34($editable))
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "-")
	APPEND MENU ITEM:C411($menu; "Use the credits for what the money does not cover"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--useCredits")
	If (Not:C34($editable)) || (Form:C1466.cpCredits.length=0)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Clear the credits"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--clearCredits")
	If (Not:C34($editable)) || (Form:C1466.cpCredits.length=0)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Collect this debit memo in full"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--collect")
	If (Not:C34($editable)) || (Form:C1466.current_cpDebit=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "-")
	APPEND MENU ITEM:C411($menu; "Open the invoice"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--open")
	If ($row=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Open the credit memo"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--openCredit")
	If (Form:C1466.current_cpCredit=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	Else
		If (Form:C1466.current_cpCredit.kind#"Credit memo")
			DISABLE MENU ITEM:C150($menu; -1)
		End if
	End if
	APPEND MENU ITEM:C411($menu; "Open the debit memo"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--openDebit")
	If (Form:C1466.current_cpDebit=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	$choice:=Dynamic pop up menu:C1006($menu)
	RELEASE MENU:C978($menu)

	Case of
		: ($choice="--auto")
			$left:=cs:C1710.ga_receivables.me.autoApply(Form:C1466.current_item; Form:C1466.cpRows)
			This:C1470._rowsChanged()
		: ($choice="--full")
			This:C1470._payInFull($row)
			This:C1470._rowsChanged()
		: ($choice="--discount")
			$row.discount:=Num:C11($row.suggestedDiscount)
			If (Round:C94($row.apply+$row.discount; 2)>$row.open)
				$row.apply:=Round:C94($row.open-$row.discount; 2)
			End if
			This:C1470._rowsChanged()
		: ($choice="--clear")
			$row.apply:=0
			$row.discount:=0
			This:C1470._rowsChanged()
		: ($choice="--clearAll")
			For each ($row; Form:C1466.cpRows)
				$row.apply:=0
				$row.discount:=0
			End for each
			For each ($row; Form:C1466.cpCredits)
				$row.use:=0
			End for each
			For each ($row; Form:C1466.cpDebits)
				$row.apply:=0
			End for each
			This:C1470._rowsChanged()
		: ($choice="--useCredits")
			This:C1470._useCredits()
			This:C1470._rowsChanged()
		: ($choice="--clearCredits")
			For each ($row; Form:C1466.cpCredits)
				$row.use:=0
			End for each
			This:C1470._rowsChanged()
		: ($choice="--collect")
			Form:C1466.current_cpDebit.apply:=Form:C1466.current_cpDebit.open
			This:C1470._rowsChanged()
		: ($choice="--open")
			This:C1470._openInvoice($row)
		: ($choice="--openCredit")
			This:C1470._openCredit(Form:C1466.current_cpCredit)
		: ($choice="--openDebit")
			This:C1470._openDebit(Form:C1466.current_cpDebit)
	End case

	// what is open, less the discount on the row
Function _payInFull($row : Object)
	$row.apply:=Round:C94($row.open-$row.discount; 2)
	If ($row.apply<0)
		$row.apply:=0
	End if

Function _openInvoice($row : Object)
	var $invoice : cs:C1710.JobInvoiceEntity
	$invoice:=ds:C1482.JobInvoice.get($row.UUID_JobInvoice)
	If ($invoice#Null:C1517)
		Form:C1466.sfw.openInANewWindow($invoice; "customerService"; "JobInvoice")
	End if

Function _rowsChanged()
	Form:C1466.cpRows:=Form:C1466.cpRows
	Form:C1466.cpCredits:=Form:C1466.cpCredits
	Form:C1466.cpDebits:=Form:C1466.cpDebits
	This:C1470._activate_save_cancel_button()
	This:C1470.updateTotals()

	// the early payment discount depends on the payment date
Function _refreshSuggestions()
	var $row : Object
	var $invoice : cs:C1710.JobInvoiceEntity
	For each ($row; Form:C1466.cpRows)
		$invoice:=ds:C1482.JobInvoice.get($row.UUID_JobInvoice)
		$row.suggestedDiscount:=($invoice=Null:C1517) ? 0 : cs:C1710.ga_receivables.me.suggestedDiscount($invoice; Form:C1466.current_item.paymentDate; $row.open)
	End for each
	Form:C1466.cpRows:=Form:C1466.cpRows

Function _editable()->$editable : Boolean
	$editable:=(Form:C1466.current_item#Null:C1517) && Form:C1466.sfw.checkIsInModification() && Form:C1466.current_item.isEditable


	// MARK: - Header

Function entryField_amount()
	If (FORM Event:C1606.code=On Data Change:K2:15)
		Form:C1466.current_item.amount:=Round:C94(Form:C1466.current_item.amount; 2)
		If (Form:C1466.current_item.amount#0) && (Form:C1466.current_item.method="Credit")
			Form:C1466.current_item.method:="Check"
			This:C1470.drawPup_method()
		End if
		This:C1470.updateTotals()
	End if

Function entryField_date()
	If (FORM Event:C1606.code=On Data Change:K2:15)
		// the date is a computed attribute (a stamp behind it): tell sfw the record changed, or Accept stays off
		This:C1470._activate_save_cancel_button()
		This:C1470._refreshSuggestions()
		This:C1470.updateTotals()
	End if

	// the calendar next to the date (ga_datePicker); only while the payment can be changed
Function btnDatePickerDate()
	If (FORM Event:C1606.code=On Clicked:K2:4) && This:C1470._editable()
		If (cs:C1710.ga_datePicker.me.pickInto(Form:C1466.current_item; "paymentDate"; "entryField_date"))
			This:C1470._activate_save_cancel_button()
			This:C1470._refreshSuggestions()
			This:C1470.updateTotals()
		End if
	End if

Function drawPup_customer()
	// the customer is a read-only name (ga_customerPicker): only the open arrow follows it
	OBJECT SET ENABLED:C1123(*; "btnOpenCustomer"; (Form:C1466.current_item#Null:C1517) && (Form:C1466.current_item.customer#Null:C1517))

	// the customer: click the name in Modify to pick it (ga_customerPicker, as on purchase orders)
Function selectCustomer()
	var $customer : cs:C1710.CustomerEntity
	If (Not:C34(This:C1470._editable()))
		return
	End if
	$customer:=cs:C1710.ga_customerPicker.me.pick("Field_customerName")
	If ($customer#Null:C1517) && ($customer.UUID#Form:C1466.current_item.UUID_Customer)
		Form:C1466.current_item.UUID_Customer:=$customer.UUID
		This:C1470._activate_save_cancel_button()
		This:C1470.drawPup_customer()
		This:C1470.loadRows()
	End if

Function btnOpenCustomer()
	cs:C1710.ga_customerPicker.me.open((Form:C1466.current_item=Null:C1517) ? Null:C1517 : Form:C1466.current_item.customer; "btnOpenCustomer")


Function drawPup_method()
	If (Form:C1466.current_item=Null:C1517)
		return
	End if
	Form:C1466.sfw.drawButtonPup("pup_method"; (Form:C1466.current_item.methodText="") ? " " : Form:C1466.current_item.methodText; "sfw/image/skin/rainbow/icon/spacer-1x24.png"; False:C215)

Function pup_method()
	var $menu; $choice : Text
	var $method : Object
	If (Not:C34(This:C1470._editable()))
		return
	End if
	$menu:=Create menu:C408
	For each ($method; ds:C1482.CustomerPayment.methods())
		If ($method.method="Credit") && (Form:C1466.current_item.method#"Credit")
			continue  // replaced by the Credits section: a payment of 0 that uses credits
		End if
		APPEND MENU ITEM:C411($menu; $method.label; *)
		SET MENU ITEM PARAMETER:C1004($menu; -1; $method.method)
		If ($method.method=Form:C1466.current_item.method)
			SET MENU ITEM MARK:C208($menu; -1; Char:C90(18))
		End if
	End for each
	$choice:=Dynamic pop up menu:C1006($menu)
	RELEASE MENU:C978($menu)
	If ($choice#"") && ($choice#Form:C1466.current_item.method)
		Form:C1466.current_item.method:=$choice
		If ($choice="Credit")
			Form:C1466.current_item.amount:=0  // no money: the invoices get the customer's credit
		End if
		This:C1470._activate_save_cancel_button()
		This:C1470.drawPup_method()
		This:C1470.updateTotals()
	End if

Function drawPup_depositAccount()
	var $account : cs:C1710.GLAccountEntity
	If (Form:C1466.current_item=Null:C1517)
		return
	End if
	$account:=Form:C1466.current_item.depositAccount
	Form:C1466.sfw.drawButtonPup("pup_depositAccount"; ($account=Null:C1517) ? "Choose the account" : $account.label; "sfw/image/skin/rainbow/icon/spacer-1x24.png"; ($account=Null:C1517) && (Form:C1466.current_item.amount#0))

	// Undeposited funds (the money waits there for a deposit, Phase 1c), or a bank account
Function pup_depositAccount()
	var $menu; $choice : Text
	var $account; $undeposited : cs:C1710.GLAccountEntity
	If (Not:C34(This:C1470._editable()))
		return
	End if
	$menu:=Create menu:C408
	$undeposited:=cs:C1710.ga_ledger.me.defaultAccount("UndepositedFunds"; "")
	If ($undeposited#Null:C1517)
		APPEND MENU ITEM:C411($menu; $undeposited.label+"  (to deposit later)"; *)
		SET MENU ITEM PARAMETER:C1004($menu; -1; $undeposited.UUID)
		If ($undeposited.UUID=Form:C1466.current_item.UUID_DepositAccount)
			SET MENU ITEM MARK:C208($menu; -1; Char:C90(18))
		End if
		APPEND MENU ITEM:C411($menu; "-")
	End if
	For each ($account; ds:C1482.GLAccount.query("removed = :1 AND accountType = :2"; False:C215; "Bank").orderBy("glac asc"))
		APPEND MENU ITEM:C411($menu; $account.label; *)
		SET MENU ITEM PARAMETER:C1004($menu; -1; $account.UUID)
		If ($account.UUID=Form:C1466.current_item.UUID_DepositAccount)
			SET MENU ITEM MARK:C208($menu; -1; Char:C90(18))
		End if
	End for each
	$choice:=Dynamic pop up menu:C1006($menu)
	RELEASE MENU:C978($menu)
	If ($choice#"") && ($choice#Form:C1466.current_item.UUID_DepositAccount)
		Form:C1466.current_item.UUID_DepositAccount:=$choice
		This:C1470._activate_save_cancel_button()
		This:C1470.drawPup_depositAccount()
		This:C1470.updateTotals()
	End if
