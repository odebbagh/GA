//%attributes = {}
// SupplierTransaction_open: item action "Open the document" of Expense Transactions / Payables:
// opens the bill, supplier credit or payment of the row in its own window.

If (Form.current_item#Null)
	Form.current_item.openSource()
End if
