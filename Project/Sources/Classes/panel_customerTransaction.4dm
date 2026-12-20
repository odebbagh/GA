// panel_customerTransaction: the row of Sales / Received Transactions (CustomerTransaction),
// read-only, in a titled section; the document itself opens with the record action "Open the
// document" (bottom Actions button), the customer with the arrow next to its name.
singleton Class constructor
	
	
Function formMethod()
	Form.sfw.panelFormMethod()
	If (Form.sfw.updateOfPanelNeeded())
		
	End if 
	If (Form.sfw.redrawAndSetVisibleInPanelNeeded())
		This.redrawAndSetVisible()
	End if 
	
	
Function redrawAndSetVisible()
	var $row : cs.CustomerTransactionEntity
	$row:=Form.current_item
	OBJECT SET ENABLED(*; "btnOpenCustomer"; ($row#Null) && ($row.customer#Null))
	If ($row=Null)
		return 
	End if 
	OBJECT SET VISIBLE(*; "@_dueDate"; ($row.kind="Invoice") || ($row.kind="Debit memo"))
	OBJECT SET VISIBLE(*; "@_daysPastDue"; $row.daysPastDue>0)
	OBJECT SET RGB COLORS(*; "field_daysPastDue"; "darkred"; Background color none)
	
	
Function btnOpenCustomer()
	cs.ga_customerPicker.me.open((Form.current_item=Null) ? Null : Form.current_item.customer; "btnOpenCustomer") 
