// panel_customerTransaction: the row of Sales / Received Transactions (CustomerTransaction),
// read-only, with a button to open the real document.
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
	OBJECT SET VISIBLE(*; "bOpenDocument"; $row#Null)
	If ($row=Null)
		return 
	End if 
	OBJECT SET TITLE(*; "bOpenDocument"; $row.openLabel)
	OBJECT SET VISIBLE(*; "@_dueDate"; $row.kind="Invoice")
	OBJECT SET VISIBLE(*; "@_daysPastDue"; $row.daysPastDue>0)
	OBJECT SET RGB COLORS(*; "field_daysPastDue"; "darkred"; Background color none)
	
	
Function bOpenDocument()
	If (Form.current_item#Null)
		Form.current_item.openSource()
	End if 
