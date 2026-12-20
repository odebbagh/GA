// panel_CreditMemo: one customer credit memo (CreditMemo), QuickBooks "Credit Memo".
// - Header: customer, date (calendar button), the invoice it was made from (open it), the tax
//   given back, the reason.
// - Lines tab: what is given back (Form.cmLines: description, qty, unit price, amount, taxable);
//   the ribbon shows the totals, the problems and the Actions (add, delete, copy the lines of an
//   invoice, recalculate the tax).
// - Apply to invoices tab: the customer's open invoices (Form.cmRows) with what the memo takes off
//   each; what is applied to no invoice stays a credit of the customer.
// - Saved = posted: Save stays disabled while the memo has a problem; after the save,
//   CreditMemoEntity writes the lines, the applications and the journal entry
//   (ga_creditMemos.writeMemo). Void memos, legacy credits and memos dated in a closed period are
//   read-only (Form.notEditable): their credit left is applied with the item action "Apply the
//   credit left...".
singleton Class constructor


Function _activate_save_cancel_button()
	Form:C1466.current_item.UUID:=Form:C1466.current_item.UUID


Function formMethod()
	If (Form:C1466.cmLines=Null:C1517)
		Form:C1466.cmLines:=New collection:C1472
		Form:C1466.cmRows:=New collection:C1472
		Form:C1466.cmRowsAll:=False:C215
		Form:C1466.cmSubtotal:=0
		Form:C1466.cmTax:=0
		Form:C1466.cmTotal:=0
		Form:C1466.cmApplied:=0
		Form:C1466.cmLeft:=0
		Form:C1466.cmOwed:=0
		Form:C1466.cmProblems:=""
		Form:C1466.cmHelp:=""
		Form:C1466.cmTitle:=""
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
	var $name : Text

	$editable:=This:C1470._editable()
	If ($editable#Bool:C1537(Form:C1466.cmRowsAll))
		// Modify / Cancel: all the open invoices while editing, only the applied ones otherwise
		This:C1470.loadRows()
	End if
	For each ($name; New collection:C1472("Column_lnDescription"; "Column_lnQuantity"; "Column_lnUnitPrice"; "Column_lnAmount"; "Column_lnTaxable"; "Column_apApply"))
		OBJECT SET ENTERABLE:C238(*; $name; $editable)
	End for each
	OBJECT SET VISIBLE:C603(*; "btnDatePickerDate"; $editable)
	OBJECT SET ENABLED:C1123(*; "btnOpenInvoice"; (Form:C1466.current_item#Null:C1517) && (Form:C1466.current_item.invoice#Null:C1517))
	This:C1470.drawPup_customer()

	// the list-tab layout, on both tabs: the ribbon down the left side, Actions at the bottom, the
	// list filling the rest (as the Step tab of the planning panel)
	OBJECT GET SUBFORM CONTAINER SIZE:C1148($widthSubform; $heightSubform)
	For each ($name; New collection:C1472("rec_bkgd"; "rec_bkgd2"))
		OBJECT GET COORDINATES:C663(*; $name; $left; $top; $right; $bottom)
		OBJECT SET COORDINATES:C1248(*; $name; $left; $top; $right; $heightSubform)
	End for each
	For each ($name; New collection:C1472("lb_cmLines"; "lb_cmRows"))
		OBJECT GET COORDINATES:C663(*; $name; $left; $top; $right; $bottom)
		OBJECT SET COORDINATES:C1248(*; $name; $left; $top; $widthSubform; $heightSubform)
	End for each
	For each ($name; New collection:C1472("bActionLines"; "bActionRows"))
		OBJECT GET COORDINATES:C663(*; $name; $left; $top; $right; $bottom)
		OBJECT SET COORDINATES:C1248(*; $name; $left; $heightSubform-5-($bottom-$top); $right; $heightSubform-5)
	End for each
	For each ($name; New collection:C1472("cm_help"; "cm_help2"))
		OBJECT GET COORDINATES:C663(*; $name; $left; $top; $right; $bottom)
		OBJECT SET COORDINATES:C1248(*; $name; $left; $top; $right; $heightSubform-35)
	End for each


	// MARK: - Rows

Function loadRows()
	Form:C1466.cmRowsAll:=This:C1470._editable()
	If (Form:C1466.current_item=Null:C1517)
		Form:C1466.cmLines:=New collection:C1472
		Form:C1466.cmRows:=New collection:C1472
	Else
		Form:C1466.cmLines:=cs:C1710.ga_creditMemos.me.linesOf(Form:C1466.current_item)
		Form:C1466.cmRows:=cs:C1710.ga_creditMemos.me.rowsToApply(Form:C1466.current_item; Form:C1466.cmRowsAll)
	End if
	This:C1470._decorateLines()
	Form:C1466.current_cmLine:=Null:C1517
	Form:C1466.current_cmRow:=Null:C1517
	This:C1470.updateTotals()

	// totals, problems, help and the Save button
Function updateTotals()
	var $check; $totals : Object
	var $canValidate : Boolean
	var $memo : cs:C1710.CreditMemoEntity

	$memo:=Form:C1466.current_item
	Form:C1466.cmProblems:=""
	Form:C1466.cmHelp:=""
	If ($memo=Null:C1517)
		return
	End if
	Form:C1466.cmTitle:=(($memo.cmNum=0) ? "New credit memo" : "Credit memo #"+String:C10($memo.cmNum))+"  "+$memo.stateText
	If ($memo.isLegacy)
		Form:C1466.cmSubtotal:=0
		Form:C1466.cmTax:=0
		Form:C1466.cmTotal:=cs:C1710.ga_creditMemos.me.startingCredit($memo)
	Else
		$totals:=cs:C1710.ga_creditMemos.me.totals($memo; Form:C1466.cmLines)
		Form:C1466.cmSubtotal:=$totals.subtotal
		Form:C1466.cmTax:=$totals.tax
		Form:C1466.cmTotal:=$totals.total
	End if
	Form:C1466.cmApplied:=Round:C94(Form:C1466.cmRows.sum("apply"); 2)
	Form:C1466.cmLeft:=Round:C94(Form:C1466.cmTotal-Form:C1466.cmApplied; 2)
	Form:C1466.cmOwed:=cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($memo.UUID_Customer)) ? 0 : cs:C1710.ga_receivables.me.customerOwed($memo.UUID_Customer)
	OBJECT SET RGB COLORS:C628(*; "cm_left@"; Choose:C955(Form:C1466.cmLeft=0; 0x00007A00; 0x00B06000); Background color none:K23:10)

	If (This:C1470._editable())
		$check:=cs:C1710.ga_creditMemos.me.checkMemo($memo; Form:C1466.cmLines; Form:C1466.cmRows)
		Form:C1466.cmProblems:=$check.errors.copy().combine($check.warnings).join("\r")
		$canValidate:=$check.success
		If (Bool:C1537(Form:C1466.canValidate)#$canValidate)
			Form:C1466.canValidate:=$canValidate
			Form:C1466.validationRulesPassedWithSuccess:=$canValidate
			Form:C1466.validationRulesMessages:=$check.errors
			Form:C1466.sfw.drawButtons()
		End if
		Form:C1466.cmHelp:="Lines: what is given back (Actions > Copy the lines of an invoice fills them; lower a quantity or a price to credit only part). "+\
			"Tax: the tax given back. Apply to invoices: what the memo takes off each open invoice; the rest stays a credit of the customer, applied later from here."
	Else
		Case of
			: ($memo.status="Void")
				Form:C1466.cmProblems:="This credit memo is void: it no longer counts."
			: ($memo.isLegacy)
				Form:C1466.cmHelp:="Credit the customer had on a legacy credit memo on the start date. Use it with the item action \"Apply the credit left...\"."
			: ($memo.status="") && ($memo.cmNum#0)
				Form:C1466.cmHelp:="A credit memo of the legacy history (before go-live): it does not count here."
			: ($memo.cmStmp#0) && Not:C34(cs:C1710.ga_ledger.me.isOpen($memo.creditMemoDate))
				Form:C1466.cmProblems:="Dated on or before the closing date ("+String:C10(cs:C1710.ga_ledger.me.closingDate())+"): the credit memo is locked. Its credit left is applied with the item action \"Apply the credit left...\"."
		End case
	End if
	Form:C1466.cmProblems2:=Form:C1466.cmProblems
	Form:C1466.cmHelp2:=Form:C1466.cmHelp

	// the label of the kind and of the account of each line (for the list)
Function _decorateLines()
	var $line : Object
	For each ($line; Form:C1466.cmLines)
		$line.kindText:=($line.kind="freight") ? "Freight" : (($line.kind="misc") ? "Misc" : "Work")
	End for each

Function _linesChanged()
	var $memo : cs:C1710.CreditMemoEntity
	$memo:=Form:C1466.current_item
	This:C1470._decorateLines()
	// a memo with a tax rate (made from a taxable invoice) follows the taxable lines
	If (cs:C1710.ga_creditMemos.me.taxRateOf($memo)#0)
		$memo.salesTax:=cs:C1710.ga_creditMemos.me.taxOf($memo; Form:C1466.cmLines)
	End if
	Form:C1466.cmLines:=Form:C1466.cmLines
	This:C1470._fitApplications()
	This:C1470._activate_save_cancel_button()
	This:C1470.updateTotals()

	// the memo got smaller than what it applies: the last invoices give back the difference
Function _fitApplications()
	var $over; $take : Real
	var $i : Integer
	$over:=Round:C94(Form:C1466.cmRows.sum("apply")-cs:C1710.ga_creditMemos.me.totals(Form:C1466.current_item; Form:C1466.cmLines).total; 2)
	For ($i; Form:C1466.cmRows.length-1; 0; -1)
		If ($over<=0)
			break
		End if
		$take:=(Form:C1466.cmRows[$i].apply<$over) ? Form:C1466.cmRows[$i].apply : $over
		Form:C1466.cmRows[$i].apply:=Round:C94(Form:C1466.cmRows[$i].apply-$take; 2)
		$over:=Round:C94($over-$take; 2)
	End for
	Form:C1466.cmRows:=Form:C1466.cmRows

Function _rowsChanged()
	Form:C1466.cmRows:=Form:C1466.cmRows
	This:C1470._activate_save_cancel_button()
	This:C1470.updateTotals()

Function _editable()->$editable : Boolean
	$editable:=(Form:C1466.current_item#Null:C1517) && Form:C1466.sfw.checkIsInModification() && Form:C1466.current_item.isEditable


	// MARK: - Lines tab

Function lb_cmLines()
	var $line : Object
	$line:=Form:C1466.current_cmLine
	Case of
		: ($line=Null:C1517)
			return
		: (Not:C34(This:C1470._editable()))
			return
		: (FORM Event:C1606.code=On Data Change:K2:15)
			$line.quantity:=Num:C11($line.quantity)
			$line.unitPrice:=Round:C94(Num:C11($line.unitPrice); 4)
			If (FORM Event:C1606.columnName="Column_lnAmount")
				$line.amount:=Round:C94(Num:C11($line.amount); 2)
				If ($line.quantity#0)
					$line.unitPrice:=Round:C94($line.amount/$line.quantity; 4)
				End if
			Else
				$line.amount:=Round:C94($line.quantity*$line.unitPrice; 2)
			End if
			This:C1470._linesChanged()
	End case

Function bActionLines()
	var $menu; $choice : Text
	var $line : Object
	var $editable : Boolean

	$line:=Form:C1466.current_cmLine
	$editable:=This:C1470._editable()
	$menu:=Create menu:C408
	APPEND MENU ITEM:C411($menu; "Add a line"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--add")
	If (Not:C34($editable))
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Add a freight line"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--freight")
	If (Not:C34($editable))
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Delete this line"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--delete")
	If (Not:C34($editable)) || ($line=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "-")
	APPEND MENU ITEM:C411($menu; "Copy the lines of an invoice..."; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--copy")
	If (Not:C34($editable)) || cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10(Form:C1466.current_item.UUID_Customer))
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Recalculate the tax ("+String:C10(cs:C1710.ga_creditMemos.me.taxRateOf(Form:C1466.current_item))+"% of the taxable lines)"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--tax")
	If (Not:C34($editable)) || (cs:C1710.ga_creditMemos.me.taxRateOf(Form:C1466.current_item)=0)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "-")
	APPEND MENU ITEM:C411($menu; "Open the invoice"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--open")
	If (Form:C1466.current_item.invoice=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	$choice:=Dynamic pop up menu:C1006($menu)
	RELEASE MENU:C978($menu)

	Case of
		: ($choice="--add")
			Form:C1466.cmLines.push(cs:C1710.ga_creditMemos.me.newLine("work"; ""; 1; 0; cs:C1710.ga_creditMemos.me.taxRateOf(Form:C1466.current_item)#0))
			This:C1470._linesChanged()
		: ($choice="--freight")
			Form:C1466.cmLines.push(cs:C1710.ga_creditMemos.me.newLine("freight"; "Freight"; 1; 0; False:C215))
			This:C1470._linesChanged()
		: ($choice="--delete")
			Form:C1466.cmLines.remove(Form:C1466.cmLines.indexOf($line))
			Form:C1466.current_cmLine:=Null:C1517
			This:C1470._linesChanged()
		: ($choice="--copy")
			This:C1470._copyInvoiceLines()
		: ($choice="--tax")
			Form:C1466.current_item.salesTax:=cs:C1710.ga_creditMemos.me.taxOf(Form:C1466.current_item; Form:C1466.cmLines)
			This:C1470._linesChanged()
		: ($choice="--open")
			This:C1470.btnOpenInvoice()
	End case

	// a menu of the customer's invoices; the lines of the one chosen replace the lines, and the
	// memo is applied to it
Function _copyInvoiceLines()
	var $menu; $choice : Text
	var $invoice : cs:C1710.JobInvoiceEntity
	var $row : Object
	var $memo : cs:C1710.CreditMemoEntity

	$memo:=Form:C1466.current_item
	$menu:=Create menu:C408
	For each ($invoice; ds:C1482.JobInvoice.query("UUID_Customer = :1 AND status = :2"; $memo.UUID_Customer; "Posted").orderBy("invoiceStmp desc").slice(0; 40))
		APPEND MENU ITEM:C411($menu; "Invoice "+$invoice.invoiceNumber+"  -  "+String:C10($invoice.invoiceDate)+"  -  "+String:C10(cs:C1710.ga_creditMemos.me._billed($invoice); "###,###,##0.00"); *)
		SET MENU ITEM PARAMETER:C1004($menu; -1; $invoice.UUID)
	End for each
	If (Count menu items:C405($menu)=0)
		APPEND MENU ITEM:C411($menu; "(no posted invoice for this customer)"; *)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	$choice:=Dynamic pop up menu:C1006($menu)
	RELEASE MENU:C978($menu)
	If ($choice="")
		return
	End if
	If (Form:C1466.cmLines.length>0)
		If (Not:C34(cs:C1710.sfw_dialog.me.confirm("Replace the lines of the credit memo with the lines of this invoice?"; "Replace"; "Cancel")))
			return
		End if
	End if
	$invoice:=ds:C1482.JobInvoice.get($choice)
	Form:C1466.cmLines:=cs:C1710.ga_creditMemos.me.fillFromInvoice($memo; $invoice)
	This:C1470._decorateLines()
	// apply it to that invoice first
	Form:C1466.cmRows:=cs:C1710.ga_creditMemos.me.rowsToApply($memo; True:C214)
	For each ($row; Form:C1466.cmRows)
		$row.apply:=0
	End for each
	cs:C1710.ga_creditMemos.me.autoApply(Form:C1466.cmRows.query("UUID_JobInvoice = :1"; $invoice.UUID); cs:C1710.ga_creditMemos.me.totals($memo; Form:C1466.cmLines).total)
	This:C1470.drawPup_customer()
	OBJECT SET ENABLED:C1123(*; "btnOpenInvoice"; True:C214)
	This:C1470._linesChanged()
	This:C1470._rowsChanged()


	// MARK: - Apply to invoices tab

Function lb_cmRows()
	var $row : Object
	$row:=Form:C1466.current_cmRow
	Case of
		: ($row=Null:C1517)
			return
		: (FORM Event:C1606.code=On Double Clicked:K2:5) && (FORM Event:C1606.columnName="Column_apInvoice")
			This:C1470._openInvoice($row.UUID_JobInvoice)
		: (Not:C34(This:C1470._editable()))
			return
		: (FORM Event:C1606.code=On Double Clicked:K2:5) && (FORM Event:C1606.columnName="Column_apApply")
			This:C1470._applyInFull($row)
			This:C1470._rowsChanged()
		: (FORM Event:C1606.code=On Data Change:K2:15)
			$row.apply:=Round:C94(Num:C11($row.apply); 2)
			This:C1470._rowsChanged()
	End case

Function bActionRows()
	var $menu; $choice : Text
	var $row : Object
	var $editable : Boolean
	var $left : Real

	$row:=Form:C1466.current_cmRow
	$editable:=This:C1470._editable()
	$menu:=Create menu:C408
	APPEND MENU ITEM:C411($menu; "Auto-apply (the invoice credited, then oldest first)"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--auto")
	If (Not:C34($editable)) || (Form:C1466.cmRows.length=0)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Apply to this invoice in full"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--full")
	If (Not:C34($editable)) || ($row=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Clear this invoice"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--clear")
	If (Not:C34($editable)) || ($row=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Clear all (keep it all as a credit)"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--clearAll")
	If (Not:C34($editable))
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "-")
	APPEND MENU ITEM:C411($menu; "Open the invoice"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--open")
	If ($row=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	$choice:=Dynamic pop up menu:C1006($menu)
	RELEASE MENU:C978($menu)

	Case of
		: ($choice="--auto")
			$left:=cs:C1710.ga_creditMemos.me.autoApply(Form:C1466.cmRows; Form:C1466.cmTotal)
			This:C1470._rowsChanged()
		: ($choice="--full")
			This:C1470._applyInFull($row)
			This:C1470._rowsChanged()
		: ($choice="--clear")
			$row.apply:=0
			This:C1470._rowsChanged()
		: ($choice="--clearAll")
			For each ($row; Form:C1466.cmRows)
				$row.apply:=0
			End for each
			This:C1470._rowsChanged()
		: ($choice="--open")
			This:C1470._openInvoice($row.UUID_JobInvoice)
	End case

	// what is open, within what the memo still has
Function _applyInFull($row : Object)
	var $free : Real
	$free:=Round:C94(Form:C1466.cmTotal-Form:C1466.cmRows.sum("apply")+$row.apply; 2)
	$row.apply:=($row.open<$free) ? $row.open : $free
	If ($row.apply<0)
		$row.apply:=0
	End if

Function _openInvoice($invoiceUUID : Text)
	var $invoice : cs:C1710.JobInvoiceEntity
	$invoice:=ds:C1482.JobInvoice.get($invoiceUUID)
	If ($invoice#Null:C1517)
		Form:C1466.sfw.openInANewWindow($invoice; "customerService"; "JobInvoice")
	End if


	// MARK: - Header

Function entryField_date()
	If (FORM Event:C1606.code=On Data Change:K2:15)
		// the date is a computed attribute (a stamp behind it): tell sfw the record changed, or Accept stays off
		This:C1470._activate_save_cancel_button()
		This:C1470.updateTotals()
	End if

	// the calendar next to the date (ga_datePicker); only while the memo can be changed
Function btnDatePickerDate()
	If (FORM Event:C1606.code=On Clicked:K2:4) && This:C1470._editable()
		If (cs:C1710.ga_datePicker.me.pickInto(Form:C1466.current_item; "creditMemoDate"; "entryField_date"))
			This:C1470._activate_save_cancel_button()
			This:C1470.updateTotals()
		End if
	End if

Function entryField_salesTax()
	If (FORM Event:C1606.code=On Data Change:K2:15)
		Form:C1466.current_item.salesTax:=Round:C94(Form:C1466.current_item.salesTax; 2)
		This:C1470._fitApplications()
		This:C1470.updateTotals()
	End if

Function btnOpenInvoice()
	If (Form:C1466.current_item#Null:C1517) && (Form:C1466.current_item.invoice#Null:C1517)
		This:C1470._openInvoice(Form:C1466.current_item.UUID_JobInvoice)
	End if

Function drawPup_customer()
	var $customer : cs:C1710.CustomerEntity
	If (Form:C1466.current_item=Null:C1517)
		return
	End if
	$customer:=Form:C1466.current_item.customer
	Form:C1466.sfw.drawButtonPup("pup_customer"; ($customer=Null:C1517) ? "Choose the customer" : $customer.name; "sfw/image/skin/rainbow/icon/spacer-1x24.png"; ($customer=Null:C1517))

	// the customers that owe something or have a credit, then "Other customer..." (search by name)
Function pup_customer()
	var $menu; $choice; $name : Text
	var $customer : Object
	var $found : cs:C1710.CustomerSelection
	var $one : cs:C1710.CustomerEntity
	var $answer : Object
	If (Not:C34(This:C1470._editable()))
		return
	End if
	$menu:=Create menu:C408
	For each ($customer; cs:C1710.ga_receivables.me.customersWithBalance())
		APPEND MENU ITEM:C411($menu; $customer.name+"  -  owes "+String:C10($customer.owed; "###,###,##0.00"); *)
		SET MENU ITEM PARAMETER:C1004($menu; -1; $customer.UUID)
		If ($customer.UUID=Form:C1466.current_item.UUID_Customer)
			SET MENU ITEM MARK:C208($menu; -1; Char:C90(18))
		End if
	End for each
	APPEND MENU ITEM:C411($menu; "-")
	APPEND MENU ITEM:C411($menu; "Other customer..."; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--other")
	$choice:=Dynamic pop up menu:C1006($menu)
	RELEASE MENU:C978($menu)

	If ($choice="--other")
		$answer:=cs:C1710.sfw_dialog.me.request("Customer name (or its beginning):"; ""; "Find"; "Cancel"; "trimSpace"; "notEmpty")
		$choice:=""
		$name:=String:C10($answer.answer)
		If (Bool:C1537($answer.ok)) && ($name#"")
			$found:=ds:C1482.Customer.query("name = :1"; $name+"@").orderBy("name asc")
			Case of
				: ($found.length=0)
					cs:C1710.sfw_dialog.me.alert("No customer named \""+$name+"...\".")
				: ($found.length=1)
					$choice:=$found.first().UUID
				Else
					$menu:=Create menu:C408
					For each ($one; $found.slice(0; 40))
						APPEND MENU ITEM:C411($menu; $one.name; *)
						SET MENU ITEM PARAMETER:C1004($menu; -1; $one.UUID)
					End for each
					$choice:=Dynamic pop up menu:C1006($menu)
					RELEASE MENU:C978($menu)
			End case
		End if
	End if
	If ($choice#"") && ($choice#Form:C1466.current_item.UUID_Customer)
		Form:C1466.current_item.UUID_Customer:=$choice
		// an invoice of another customer no longer fits
		If (Form:C1466.current_item.invoice#Null:C1517) && (Form:C1466.current_item.invoice.UUID_Customer#$choice)
			Form:C1466.current_item.UUID_JobInvoice:="0"*32
		End if
		This:C1470._activate_save_cancel_button()
		This:C1470.drawPup_customer()
		Form:C1466.cmRows:=cs:C1710.ga_creditMemos.me.rowsToApply(Form:C1466.current_item; True:C214)
		This:C1470.redrawAndSetVisible()
		This:C1470.updateTotals()
	End if
