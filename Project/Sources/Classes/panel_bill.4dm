// panel_bill: one supplier bill or supplier credit (Bill, Phase 2). Entries Bills and Supplier credits.
// - Header: number and status, date (calendar button), supplier (click the name to pick it, the
//   arrow opens the supplier, as on purchase orders), the buy order it is filled from (same picker;
//   picking one adds its lines still to bill; none = a bill with no buy order: rent, utilities...).
// - Main tab, in titled sections: Lines (Form.blLines: description, account, buy-order line, qty,
//   rate, amount, tax, total; Actions to add / delete lines), Details (the supplier's number, terms,
//   due date, discount, memo) and Totals (subtotal, tax, total, paid, open).
// - Saved = posted: Save stays disabled while the bill has a problem; after the save, BillEntity
//   writes the lines, the journal entry and the transaction rows (ga_bills.writeBill). Void bills
//   and bills dated in a closed period are read-only.
// Record actions (pay, void) are in the Actions button of the bottom bar (Bill.entryDefinition).
singleton Class constructor


Function _activate_save_cancel_button()
	Form.current_item.UUID:=Form.current_item.UUID


Function formMethod()
	If (Form.blLines=Null)
		Form.blLines:=New collection
		Form.blSubtotal:=0
		Form.blTax:=0
		Form.blTotal:=0
		Form.blPaid:=0
		Form.blOpen:=0
		Form.blProblems:=""
		Form.blTitle:=""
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
	var $editable; $isBill : Boolean
	var $name : Text
	var $bill : cs.BillEntity
	$bill:=Form.current_item
	$editable:=This._editable()
	$isBill:=($bill#Null) && ($bill.kind#"Credit")
	For each ($name; New collection("Column_lnDescription"; "Column_lnQuantity"; "Column_lnUnitPrice"; "Column_lnAmount"; "Column_lnTax"))
		OBJECT SET ENTERABLE(*; $name; $editable)
	End for each
	OBJECT SET VISIBLE(*; "btnDatePicker@"; $editable)
	OBJECT SET VISIBLE(*; "btnDatePickerDue"; $editable && $isBill)
	OBJECT SET VISIBLE(*; "btnDatePickerDiscount"; $editable && $isBill)
	// a supplier credit has no due date nor discount
	For each ($name; New collection("label_terms"; "bl_terms"; "label_dueDate"; "entryField_dueDate"; "label_discountPercent"; "entryField_discountPercent"; "label_discountDate"; "entryField_discountDate"))
		OBJECT SET VISIBLE(*; $name; $isBill)
	End for each
	OBJECT SET TITLE(*; "label_number"; $isBill ? "Bill #" : "Credit #")
	OBJECT SET TITLE(*; "label_supplierRef"; $isBill ? "Supplier's invoice #" : "Supplier's credit #")
	OBJECT SET TITLE(*; "label_bl_paid"; $isBill ? "Paid" : "Used")
	OBJECT SET TITLE(*; "label_bl_open"; $isBill ? "Open balance" : "Credit left")
	OBJECT SET ENABLED(*; "btnOpenSupplier"; ($bill#Null) && ($bill.supplier#Null))
	OBJECT SET ENABLED(*; "btnOpenBuyOrder"; ($bill#Null) && ($bill.buyingOrder#Null))


	// MARK: - Rows

Function loadRows()
	If (Form.current_item=Null)
		Form.blLines:=New collection
	Else
		Form.blLines:=cs.ga_bills.me.linesOf(Form.current_item)
	End if
	Form.current_blLine:=Null
	This.updateTotals()

	// totals, problems and the Save button
Function updateTotals()
	var $check; $totals : Object
	var $canValidate : Boolean
	var $bill : cs.BillEntity

	$bill:=Form.current_item
	Form.blProblems:=""
	If ($bill=Null)
		return
	End if
	Form.blTitle:=($bill.billNum=0) ? "(new)" : String($bill.billNum)
	$totals:=cs.ga_bills.me.totals(Form.blLines)
	Form.blSubtotal:=$totals.subtotal
	Form.blTax:=$totals.tax
	Form.blTotal:=$totals.total
	Form.blPaid:=($bill.status="Posted") ? cs.ga_bills.me.paidAmount($bill) : 0
	If ($bill.isLegacy)
		// paid in legacy before the start date (partial payments, vendor debit memos)
		Form.blPaid:=Round(Form.blPaid+$bill.billTotal-$bill.postedTotal; 2)
	End if
	Form.blOpen:=Round(Form.blTotal-Form.blPaid; 2)
	Form.blTerms:=$bill.termsText
	OBJECT SET RGB COLORS(*; "bl_open"; Choose(Form.blOpen=0; 0x00007A00; 0x00B06000); Background color none)

	If (This._editable())
		$check:=cs.ga_bills.me.checkBill($bill; Form.blLines)
		Form.blProblems:=$check.errors.copy().combine($check.warnings).join("\r")
		$canValidate:=$check.success
		If (Bool(Form.canValidate)#$canValidate)
			Form.canValidate:=$canValidate
			Form.validationRulesPassedWithSuccess:=$canValidate
			Form.validationRulesMessages:=$check.errors
			Form.sfw.drawButtons()
		End if
	Else
		Case of
			: ($bill.status="Void")
				Form.blProblems:="This "+Lowercase(cs.ga_bills.me.kindText($bill))+" is void: it no longer counts."
			: ($bill.isLegacy)
				Form.blProblems:="A bill still owed in legacy on the start date (imported): read-only. Pay it with Pay this bill... (Actions)."
			: ($bill.billStmp#0) && Not(cs.ga_ledger.me.isOpen($bill.billDate))
				Form.blProblems:="Dated on or before the closing date ("+String(cs.ga_ledger.me.closingDate())+"): it is locked."
			: ($bill.status="Posted") && ($bill.kind="Bill") && (Form.blOpen>0) && ($bill.dueDate#!00-00-00!) && ($bill.dueDate<Current date)
				Form.blProblems:="Past due by "+String(Current date-$bill.dueDate)+" day(s)."
		End case
	End if

Function _linesChanged()
	var $line : Object
	For each ($line; Form.blLines)
		cs.ga_bills.me.decorate($line)
	End for each
	Form.blLines:=Form.blLines
	This._activate_save_cancel_button()
	This.updateTotals()

Function _editable()->$editable : Boolean
	$editable:=(Form.current_item#Null) && Form.sfw.checkIsInModification() && Form.current_item.isEditable


	// MARK: - Lines section

Function lb_blLines()
	var $line : Object
	$line:=Form.current_blLine
	Case of
		: ($line=Null)
			return
		: (Not(This._editable()))
			return
		: ((FORM Event.code=On Clicked) || (FORM Event.code=On Double Clicked)) && (FORM Event.columnName="Column_lnAccount")
			This._pickAccount($line)
		: (FORM Event.code=On Data Change)
			$line.quantity:=Num($line.quantity)
			$line.unitPrice:=Round(Num($line.unitPrice); 4)
			$line.tax:=Round(Num($line.tax); 2)
			Case of
				: (FORM Event.columnName="Column_lnAmount")
					$line.amount:=Round(Num($line.amount); 2)
					If ($line.quantity#0)
						$line.unitPrice:=Round($line.amount/$line.quantity; 4)
					End if
				: (FORM Event.columnName="Column_lnTax")
				Else
					$line.amount:=Round($line.quantity*$line.unitPrice; 2)
			End case
			This._linesChanged()
	End case

	// the account of a line: the selectNto1 list of the active accounts, under the cell
Function _pickAccount($line : Object)
	var $form : Object
	var $accounts : Collection
	var $account : cs.GLAccountEntity
	var $l; $t; $r; $b; $winRef : Integer
	$accounts:=New collection
	For each ($account; ds.GLAccount.query("removed = :1"; False).orderBy("glac asc"))
		$accounts.push(New object("UUID"; $account.UUID; "label"; $account.label))
	End for each
	LISTBOX GET CELL COORDINATES(*; "lb_blLines"; 2; Form.blLines.indexOf($line)+1; $l; $t; $r; $b)
	CONVERT COORDINATES($l; $b; XY Current form; XY Main window)
	$form:=New object("colName"; "label"; "allData"; $accounts; "dataclass"; "GLAccount")
	$winRef:=Open form window("selectNto1"; Pop up form window; $l; $b)
	DIALOG("selectNto1"; $form)
	CLOSE WINDOW($winRef)
	If (OK=1) && ($form.item#Null)
		$line.UUID_GLAccount:=$form.item.UUID
		This._linesChanged()
	End if

Function bActionLines()
	var $menu; $choice : Text
	var $line : Object
	var $editable : Boolean
	var $bill : cs.BillEntity

	$bill:=Form.current_item
	$line:=Form.current_blLine
	$editable:=This._editable()
	$menu:=Create menu
	APPEND MENU ITEM($menu; "Add a line"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--add")
	If (Not($editable))
		DISABLE MENU ITEM($menu; -1)
	End if
	APPEND MENU ITEM($menu; "Delete this line"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--delete")
	If (Not($editable)) || ($line=Null)
		DISABLE MENU ITEM($menu; -1)
	End if
	APPEND MENU ITEM($menu; "Change the account of this line..."; *)
	SET MENU ITEM PARAMETER($menu; -1; "--account")
	If (Not($editable)) || ($line=Null)
		DISABLE MENU ITEM($menu; -1)
	End if
	APPEND MENU ITEM($menu; "-")
	APPEND MENU ITEM($menu; "Add the lines still to bill of the buy order"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--boLines")
	If (Not($editable)) || ($bill=Null) || ($bill.buyingOrder=Null) || ($bill.kind="Credit")
		DISABLE MENU ITEM($menu; -1)
	End if
	APPEND MENU ITEM($menu; "Take the terms again (supplier or buy order)"; *)
	SET MENU ITEM PARAMETER($menu; -1; "--terms")
	If (Not($editable)) || ($bill=Null) || ($bill.kind="Credit")
		DISABLE MENU ITEM($menu; -1)
	End if
	$choice:=Dynamic pop up menu($menu)
	RELEASE MENU($menu)

	Case of
		: ($choice="--add")
			Form.blLines.push(cs.ga_bills.me.newLine(""; 1; 0; 0; ""))
			This._linesChanged()
		: ($choice="--delete")
			Form.blLines.remove(Form.blLines.indexOf($line))
			Form.current_blLine:=Null
			This._linesChanged()
		: ($choice="--account")
			This._pickAccount($line)
		: ($choice="--boLines")
			This._setBuyOrder($bill.buyingOrder)
		: ($choice="--terms")
			cs.ga_bills.me.setTerms($bill)
			This._activate_save_cancel_button()
			This.updateTotals()
	End case


	// MARK: - Header

	// the supplier: a read-only name; clicking it in Modify opens the selectNto1 list (as on POs)
Function selectSupplier()
	var $supplier : cs.SupplierEntity
	If (Not(This._editable()))
		return
	End if
	$supplier:=cs.ga_supplierPicker.me.pick("Field_supplierName")
	If ($supplier#Null) && ($supplier.UUID#Form.current_item.UUID_Supplier)
		Form.current_item.UUID_Supplier:=$supplier.UUID
		// a buy order of another supplier no longer fits
		If (Form.current_item.buyingOrder#Null) && (Form.current_item.buyingOrder.UUID_Supplier#$supplier.UUID)
			Form.blLines:=cs.ga_bills.me.linkBuyOrder(Form.current_item; Null; Form.blLines)
		Else
			cs.ga_bills.me.setTerms(Form.current_item)
		End if
		This._activate_save_cancel_button()
		This.redrawAndSetVisible()
		This._linesChanged()
	End if

Function btnOpenSupplier()
	cs.ga_supplierPicker.me.open((Form.current_item=Null) ? Null : Form.current_item.supplier; "btnOpenSupplier")

	// the buy order: same picker, on the buy orders of the supplier with something left to bill;
	// the first row: no buy order
Function selectBuyOrder()
	var $form : Object
	var $rows : Collection
	var $l; $t; $r; $b; $winRef : Integer
	If (Not(This._editable())) || (Form.current_item.kind="Credit")
		return
	End if
	Case of
		: (FORM Event.code=On Getting Focus) | (FORM Event.code=On Clicked)
			$rows:=New collection(New object("UUID"; ""; "label"; "(none: a bill with no buy order)"))
			$rows.combine(cs.ga_bills.me.buyOrdersFor(Form.current_item))
			OBJECT GET COORDINATES(*; "Field_boNumber"; $l; $t; $r; $b)
			CONVERT COORDINATES($l; $b; XY Current form; XY Main window)
			$form:=New object("colName"; "label"; "allData"; $rows; "dataclass"; "BuyingOrder")
			$winRef:=Open form window("selectNto1"; Pop up form window; $l; $b-20)
			DIALOG("selectNto1"; $form)
			CLOSE WINDOW($winRef)
			If (OK=1) && ($form.item#Null)
				This._setBuyOrder(($form.item.UUID="") ? Null : ds.BuyingOrder.get($form.item.UUID))
			End if
		: (FORM Event.code=On Mouse Move)
			SET CURSOR(9000)
	End case

Function _setBuyOrder($bo : cs.BuyingOrderEntity)
	Form.blLines:=cs.ga_bills.me.linkBuyOrder(Form.current_item; $bo; Form.blLines)
	This._activate_save_cancel_button()
	This.redrawAndSetVisible()
	This._linesChanged()

Function btnOpenBuyOrder()
	Case of
		: (FORM Event.code=On Clicked)
			If (Form.current_item#Null) && (Form.current_item.buyingOrder#Null)
				Form.sfw.openInANewWindow(Form.current_item.buyingOrder; "buying"; "buyingOrders")
			End if
		: (FORM Event.code=On Mouse Enter)
			SET CURSOR(Choose(OBJECT Get enabled(*; "btnOpenBuyOrder"); 9000; 9019))
		: (FORM Event.code=On Mouse Leave)
			SET CURSOR()
	End case

Function entryField_date()
	If (FORM Event.code=On Data Change)
		// the date is a computed attribute (a stamp behind it): tell sfw the record changed;
		// the due date and the discount date follow it
		cs.ga_bills.me.applyTerms(Form.current_item)
		This._activate_save_cancel_button()
		This.updateTotals()
	End if

Function entryField_dueDate()
	If (FORM Event.code=On Data Change)
		This._activate_save_cancel_button()
		This.updateTotals()
	End if

Function entryField_discountDate()
	If (FORM Event.code=On Data Change)
		This._activate_save_cancel_button()
		This.updateTotals()
	End if

Function entryField_discountPercent()
	If (FORM Event.code=On Data Change)
		Form.current_item.discountPercent:=Round(Form.current_item.discountPercent; 2)
		If (Form.current_item.discountPercent=0)
			Form.current_item.discountStmp:=0
		End if
		This.updateTotals()
	End if

	// the calendars (ga_datePicker); only while the bill can be changed
Function btnDatePickerDate()
	If (FORM Event.code=On Clicked) && This._editable()
		If (cs.ga_datePicker.me.pickInto(Form.current_item; "billDate"; "entryField_date"))
			cs.ga_bills.me.applyTerms(Form.current_item)
			This._activate_save_cancel_button()
			This.updateTotals()
		End if
	End if

Function btnDatePickerDue()
	If (FORM Event.code=On Clicked) && This._editable()
		If (cs.ga_datePicker.me.pickInto(Form.current_item; "dueDate"; "entryField_dueDate"))
			This._activate_save_cancel_button()
			This.updateTotals()
		End if
	End if

Function btnDatePickerDiscount()
	If (FORM Event.code=On Clicked) && This._editable()
		If (cs.ga_datePicker.me.pickInto(Form.current_item; "discountDate"; "entryField_discountDate"))
			This._activate_save_cancel_button()
			This.updateTotals()
		End if
	End if
