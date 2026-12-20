//%attributes = {}
// CustomerTransaction_open: item action "Open the document" of Sales / Received Transactions:
// opens the invoice, credit memo or payment of the row in its own window.

If (Form.current_item#Null)
	Form.current_item.openSource()
End if
