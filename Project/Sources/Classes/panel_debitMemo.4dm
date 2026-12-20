// panel_debitMemo: one customer debit memo (DebitMemo, job 1i): the customer owes more.
// - Header: number and status, date (calendar button), customer (click the name to pick it, the
//   arrow opens the customer, as on purchase orders), the invoice it is added to (same picker; none
//   = a stand-alone debit memo).
// - Main tab, in titled sections: Lines (Form.dmLines: description, account, qty, rate, amount,
//   taxable; Actions to add / delete lines), Details (reason, memo) and Totals (subtotal, tax,
//   total, applied, remaining).
// - Saved = posted: Save stays disabled while the memo has a problem; after the save,
//   DebitMemoEntity writes the lines, the journal entry, the PO and the transaction rows
//   (ga_debitMemos.writeMemo). Void memos and memos dated in a closed period are read-only.
// Record actions (print, void) are in the Actions button of the bottom bar (DebitMemo.entryDefinition).
singleton Class constructor


Function _activate_save_cancel_button()
	Form:C1466.current_item.UUID:=Form:C1466.current_item.UUID


Function formMethod()
	If (Form:C1466.dmLines=Null:C1517)
		Form:C1466.dmLines:=New collection:C1472
		Form:C1466.dmSubtotal:=0
		Form:C1466.dmTax:=0
		Form:C1466.dmTotal:=0
		Form:C1466.dmApplied:=0
		Form:C1466.dmRemaining:=0
		Form:C1466.dmProblems:=""
		Form:C1466.dmTitle:=""
		Form:C1466.dmPreviousInvoice:=""
	End if
	// before panelFormMethod, so sfw already sees the right editable state
	Form:C1466.notEditable:=(Form:C1466.current_item#Null:C1517) && (String:C10(Form:C1466.situation.mode)#"add") && (String:C10(Form:C1466.situation.mode)#"duplicate") && Not:C34(Form:C1466.current_item.isEditable)
	Form:C1466.sfw.panelFormMethod()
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
	var $name : Text
	$editable:=This:C1470._editable()
	For each ($name; New collection:C1472("Column_lnDescription"; "Column_lnQuantity"; "Column_lnUnitPrice"; "Column_lnAmount"; "Column_lnTaxable"))
		OBJECT SET ENTERABLE:C238(*; $name; $editable)
	End for each
	OBJECT SET VISIBLE:C603(*; "btnDatePickerDate"; $editable)
	OBJECT SET ENABLED:C1123(*; "btnOpenCustomer"; (Form:C1466.current_item#Null:C1517) && (Form:C1466.current_item.customer#Null:C1517))
	OBJECT SET ENABLED:C1123(*; "btnOpenInvoice"; (Form:C1466.current_item#Null:C1517) && (Form:C1466.current_item.invoice#Null:C1517))


	// MARK: - Rows

Function loadRows()
	If (Form:C1466.current_item=Null:C1517)
		Form:C1466.dmLines:=New collection:C1472
		Form:C1466.dmPreviousInvoice:=""
	Else
		Form:C1466.dmLines:=cs:C1710.ga_debitMemos.me.linesOf(Form:C1466.current_item)
		// the invoice it was added to as saved: writeMemo refreshes it when the memo moves
		Form:C1466.dmPreviousInvoice:=String:C10(Form:C1466.current_item.UUID_JobInvoice)
	End if
	Form:C1466.current_dmLine:=Null:C1517
	This:C1470.updateTotals()

	// totals, problems and the Save button
Function updateTotals()
	var $check; $totals : Object
	var $canValidate : Boolean
	var $memo : cs:C1710.DebitMemoEntity

	$memo:=Form:C1466.current_item
	Form:C1466.dmProblems:=""
	If ($memo=Null:C1517)
		return
	End if
	Form:C1466.dmTitle:=($memo.dmNum=0) ? "(new)" : String:C10($memo.dmNum)
	$totals:=cs:C1710.ga_debitMemos.me.totals($memo; Form:C1466.dmLines)
	Form:C1466.dmSubtotal:=$totals.subtotal
	Form:C1466.dmTax:=$totals.tax
	Form:C1466.dmTotal:=$totals.total
	// added to an invoice: all of it is applied (the invoice carries it); stand-alone: what payments collected
	If (cs:C1710.ga_debitMemos.me.hasInvoice($memo))
		Form:C1466.dmApplied:=$totals.total
	Else
		Form:C1466.dmApplied:=($memo.status="Posted") ? cs:C1710.ga_debitMemos.me.collectedAmount($memo) : 0
	End if
	Form:C1466.dmRemaining:=Round:C94(Form:C1466.dmTotal-Form:C1466.dmApplied; 2)
	OBJECT SET RGB COLORS:C628(*; "dm_remaining"; Choose:C955(Form:C1466.dmRemaining=0; 0x00007A00; 0x00B06000); Background color none:K23:10)

	If (This:C1470._editable())
		$check:=cs:C1710.ga_debitMemos.me.checkMemo($memo; Form:C1466.dmLines)
		Form:C1466.dmProblems:=$check.errors.copy().combine($check.warnings).join("\r")
		$canValidate:=$check.success
		If (Bool:C1537(Form:C1466.canValidate)#$canValidate)
			Form:C1466.canValidate:=$canValidate
			Form:C1466.validationRulesPassedWithSuccess:=$canValidate
			Form:C1466.validationRulesMessages:=$check.errors
			Form:C1466.sfw.drawButtons()
		End if
	Else
		Case of
			: ($memo.status="Void")
				Form:C1466.dmProblems:="This debit memo is void: it no longer counts."
			: ($memo.dmStmp#0) && Not:C34(cs:C1710.ga_ledger.me.isOpen($memo.debitMemoDate))
				Form:C1466.dmProblems:="Dated on or before the closing date ("+String:C10(cs:C1710.ga_ledger.me.closingDate())+"): the debit memo is locked."
		End case
	End if

Function _linesChanged()
	var $memo : cs:C1710.DebitMemoEntity
	$memo:=Form:C1466.current_item
	// a memo with a tax rate (added to a taxable invoice) follows the taxable lines
	If (cs:C1710.ga_debitMemos.me.taxRateOf($memo)#0)
		$memo.salesTax:=cs:C1710.ga_debitMemos.me.taxOf($memo; Form:C1466.dmLines)
	End if
	Form:C1466.dmLines:=Form:C1466.dmLines
	This:C1470._activate_save_cancel_button()
	This:C1470.updateTotals()

Function _editable()->$editable : Boolean
	$editable:=(Form:C1466.current_item#Null:C1517) && Form:C1466.sfw.checkIsInModification() && Form:C1466.current_item.isEditable


	// MARK: - Lines section

Function lb_dmLines()
	var $line : Object
	$line:=Form:C1466.current_dmLine
	Case of
		: ($line=Null:C1517)
			return
		: (Not:C34(This:C1470._editable()))
			return
		: ((FORM Event:C1606.code=On Clicked:K2:4) || (FORM Event:C1606.code=On Double Clicked:K2:5)) && (FORM Event:C1606.columnName="Column_lnAccount")
			This:C1470._pickAccount($line)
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

	// the account of a line: the selectNto1 list of the active accounts, under the cell
Function _pickAccount($line : Object)
	var $form : Object
	var $accounts : Collection
	var $account : cs:C1710.GLAccountEntity
	var $l; $t; $r; $b; $winRef : Integer
	$accounts:=New collection:C1472
	For each ($account; ds:C1482.GLAccount.query("removed = :1"; False:C215).orderBy("glac asc"))
		$accounts.push(New object:C1471("UUID"; $account.UUID; "label"; $account.label))
	End for each
	LISTBOX GET CELL COORDINATES(*; "lb_dmLines"; 2; Form:C1466.dmLines.indexOf($line)+1; $l; $t; $r; $b)
	CONVERT COORDINATES:C1365($l; $b; XY Current form:K27:5; XY Main window:K27:8)
	$form:=New object:C1471("colName"; "label"; "allData"; $accounts; "dataclass"; "GLAccount")
	$winRef:=Open form window:C675("selectNto1"; Pop up form window:K39:11; $l; $b)
	DIALOG:C40("selectNto1"; $form)
	CLOSE WINDOW:C154($winRef)
	If (ok=1) && ($form.item#Null:C1517)
		$line.UUID_GLAccount:=$form.item.UUID
		cs:C1710.ga_debitMemos.me.decorate($line)
		This:C1470._linesChanged()
	End if

Function bActionLines()
	var $menu; $choice : Text
	var $line : Object
	var $editable : Boolean
	var $memo : cs:C1710.DebitMemoEntity

	$memo:=Form:C1466.current_item
	$line:=Form:C1466.current_dmLine
	$editable:=This:C1470._editable()
	$menu:=Create menu:C408
	APPEND MENU ITEM:C411($menu; "Add a line"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--add")
	If (Not:C34($editable))
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Delete this line"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--delete")
	If (Not:C34($editable)) || ($line=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "Change the account of this line..."; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--account")
	If (Not:C34($editable)) || ($line=Null:C1517)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "-")
	APPEND MENU ITEM:C411($menu; "Recalculate the tax ("+String:C10(cs:C1710.ga_debitMemos.me.taxRateOf($memo))+"% of the taxable lines)"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--tax")
	If (Not:C34($editable)) || (cs:C1710.ga_debitMemos.me.taxRateOf($memo)=0)
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	APPEND MENU ITEM:C411($menu; "No invoice: a stand-alone debit memo"; *)
	SET MENU ITEM PARAMETER:C1004($menu; -1; "--noInvoice")
	If (Not:C34($editable)) || Not:C34(cs:C1710.ga_debitMemos.me.hasInvoice($memo))
		DISABLE MENU ITEM:C150($menu; -1)
	End if
	$choice:=Dynamic pop up menu:C1006($menu)
	RELEASE MENU:C978($menu)

	Case of
		: ($choice="--add")
			Form:C1466.dmLines.push(cs:C1710.ga_debitMemos.me.newLine(""; 1; 0; cs:C1710.ga_debitMemos.me.taxRateOf($memo)#0; ""))
			This:C1470._linesChanged()
		: ($choice="--delete")
			Form:C1466.dmLines.remove(Form:C1466.dmLines.indexOf($line))
			Form:C1466.current_dmLine:=Null:C1517
			This:C1470._linesChanged()
		: ($choice="--account")
			This:C1470._pickAccount($line)
		: ($choice="--tax")
			$memo.salesTax:=cs:C1710.ga_debitMemos.me.taxOf($memo; Form:C1466.dmLines)
			This:C1470._linesChanged()
		: ($choice="--noInvoice")
			This:C1470._setInvoice(Null:C1517)
	End case


	// MARK: - Header

	// the customer: a read-only name; clicking it in Modify opens the selectNto1 list (as on POs)
Function selectCustomer()
	var $form : Object
	var $l; $t; $r; $b; $winRef : Integer
	If (Not:C34(This:C1470._editable()))
		return
	End if
	Case of
		: (FORM Event:C1606.code=On Getting Focus:K2:7) | (FORM Event:C1606.code=On Clicked:K2:4)
			OBJECT GET COORDINATES:C663(*; "Field_customerName"; $l; $t; $r; $b)
			CONVERT COORDINATES:C1365($l; $b; XY Current form:K27:5; XY Main window:K27:8)
			$form:=New object:C1471("colName"; "name"; "allData"; ds:C1482.Customer.all(); "dataclass"; "Customer")
			$winRef:=Open form window:C675("selectNto1"; Pop up form window:K39:11; $l; $b-20)
			DIALOG:C40("selectNto1"; $form)
			CLOSE WINDOW:C154($winRef)
			If (ok=1) && ($form.item#Null:C1517) && ($form.item.UUID#Form:C1466.current_item.UUID_Customer)
				Form:C1466.current_item.UUID_Customer:=$form.item.UUID
				// an invoice of another customer no longer fits
				If (Form:C1466.current_item.invoice#Null:C1517) && (Form:C1466.current_item.invoice.UUID_Customer#$form.item.UUID)
					Form:C1466.current_item.UUID_JobInvoice:="0"*32
				End if
				This:C1470._activate_save_cancel_button()
				This:C1470.redrawAndSetVisible()
				This:C1470.updateTotals()
			End if
		: (FORM Event:C1606.code=On Mouse Move:K2:35)
			SET CURSOR:C469(9000)
	End case

Function btnOpenCustomer()
	Case of
		: (FORM Event:C1606.code=On Clicked:K2:4)
			If (Form:C1466.current_item#Null:C1517) && (Form:C1466.current_item.customer#Null:C1517)
				Form:C1466.sfw.openInANewWindow(Form:C1466.current_item.customer; "customerService"; "customer")
			End if
		: (FORM Event:C1606.code=On Mouse Enter:K2:33)
			SET CURSOR:C469(Choose:C955(OBJECT Get enabled:C1079(*; "btnOpenCustomer"); 9000; 9019))
		: (FORM Event:C1606.code=On Mouse Leave:K2:34)
			SET CURSOR:C469()
	End case

	// the invoice: same picker, on the posted invoices of the customer (all of them while no
	// customer is chosen); the first row makes it a stand-alone memo
Function selectInvoice()
	var $form : Object
	var $rows : Collection
	var $invoice : cs:C1710.JobInvoiceEntity
	var $l; $t; $r; $b; $winRef : Integer
	If (Not:C34(This:C1470._editable()))
		return
	End if
	Case of
		: (FORM Event:C1606.code=On Getting Focus:K2:7) | (FORM Event:C1606.code=On Clicked:K2:4)
			$rows:=New collection:C1472(New object:C1471("UUID"; ""; "label"; "(none: a stand-alone debit memo)"))
			For each ($invoice; cs:C1710.ga_debitMemos.me.invoicesFor(Form:C1466.current_item).slice(0; 500))
				$rows.push(New object:C1471("UUID"; $invoice.UUID; "label"; $invoice.invoiceNumber+"  -  "+String:C10($invoice.invoiceDate)+"  -  "+String:C10(($invoice.customer=Null:C1517) ? "" : $invoice.customer.name)+"  -  open "+String:C10($invoice.balanceDue; "###,###,##0.00")))
			End for each
			OBJECT GET COORDINATES:C663(*; "Field_invoiceNumber"; $l; $t; $r; $b)
			CONVERT COORDINATES:C1365($l; $b; XY Current form:K27:5; XY Main window:K27:8)
			$form:=New object:C1471("colName"; "label"; "allData"; $rows; "dataclass"; "JobInvoice")
			$winRef:=Open form window:C675("selectNto1"; Pop up form window:K39:11; $l; $b-20)
			DIALOG:C40("selectNto1"; $form)
			CLOSE WINDOW:C154($winRef)
			If (ok=1) && ($form.item#Null:C1517)
				This:C1470._setInvoice(($form.item.UUID="") ? Null:C1517 : ds:C1482.JobInvoice.get($form.item.UUID))
			End if
		: (FORM Event:C1606.code=On Mouse Move:K2:35)
			SET CURSOR:C469(9000)
	End case

Function _setInvoice($invoice : cs:C1710.JobInvoiceEntity)
	Form:C1466.dmLines:=cs:C1710.ga_debitMemos.me.linkInvoice(Form:C1466.current_item; $invoice; Form:C1466.dmLines)
	This:C1470._activate_save_cancel_button()
	This:C1470.redrawAndSetVisible()
	This:C1470._linesChanged()

Function btnOpenInvoice()
	var $invoice : cs:C1710.JobInvoiceEntity
	Case of
		: (FORM Event:C1606.code=On Clicked:K2:4)
			If (Form:C1466.current_item#Null:C1517)
				$invoice:=Form:C1466.current_item.invoice
				If ($invoice#Null:C1517)
					Form:C1466.sfw.openInANewWindow($invoice; "customerService"; "JobInvoice")
				End if
			End if
		: (FORM Event:C1606.code=On Mouse Enter:K2:33)
			SET CURSOR:C469(Choose:C955(OBJECT Get enabled:C1079(*; "btnOpenInvoice"); 9000; 9019))
		: (FORM Event:C1606.code=On Mouse Leave:K2:34)
			SET CURSOR:C469()
	End case

Function entryField_date()
	If (FORM Event:C1606.code=On Data Change:K2:15)
		// the date is a computed attribute (a stamp behind it): tell sfw the record changed
		This:C1470._activate_save_cancel_button()
		This:C1470.updateTotals()
	End if

	// the calendar next to the date (ga_datePicker); only while the memo can be changed
Function btnDatePickerDate()
	If (FORM Event:C1606.code=On Clicked:K2:4) && This:C1470._editable()
		If (cs:C1710.ga_datePicker.me.pickInto(Form:C1466.current_item; "debitMemoDate"; "entryField_date"))
			This:C1470._activate_save_cancel_button()
			This:C1470.updateTotals()
		End if
	End if

Function entryField_salesTax()
	If (FORM Event:C1606.code=On Data Change:K2:15)
		Form:C1466.current_item.salesTax:=Round:C94(Form:C1466.current_item.salesTax; 2)
		This:C1470.updateTotals()
	End if
