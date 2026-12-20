//%attributes = {}
// CustomerTransaction_receivePay: item action "Receive payment..." of Sales / Received
// Transactions, on an open invoice: the quick payment of the invoice panel
// (JobInvoice_receivePayment), then the row shows the new open balance.

var $row : cs.CustomerTransactionEntity

$row:=Form.current_item
If ($row=Null) || ($row.kind#"Invoice") || ($row.openBalance<=0)
	cs.sfw_dialog.me.alert("Choose an invoice that is still open.\r\rMoney received for no open invoice is recorded in Accounting > Receive payment.")
	return
End if
JobInvoice_receivePayment($row.sourceUUID)
