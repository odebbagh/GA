// panel_supplierTransaction: the row of Expense Transactions / Payables (SupplierTransaction),
// read-only, in a titled section; the document itself opens with the record action "Open the
// document" (bottom Actions button), the supplier with the arrow next to its name.
singleton Class constructor


Function formMethod()
	Form.sfw.panelFormMethod()
	If (Form.sfw.redrawAndSetVisibleInPanelNeeded())
		This.redrawAndSetVisible()
	End if


Function redrawAndSetVisible()
	var $row : cs.SupplierTransactionEntity
	$row:=Form.current_item
	OBJECT SET ENABLED(*; "btnOpenSupplier"; ($row#Null) && ($row.supplier#Null))
	If ($row=Null)
		return
	End if
	OBJECT SET VISIBLE(*; "@_dueDate"; ($row.kind="Bill"))
	OBJECT SET VISIBLE(*; "@_discountDate"; ($row.kind="Bill") && ($row.discountDate#!00-00-00!))
	OBJECT SET VISIBLE(*; "@_daysPastDue"; $row.daysPastDue>0)
	OBJECT SET RGB COLORS(*; "field_daysPastDue"; "darkred"; Background color none)


Function btnOpenSupplier()
	cs.ga_supplierPicker.me.open((Form.current_item=Null) ? Null : Form.current_item.supplier; "btnOpenSupplier")
