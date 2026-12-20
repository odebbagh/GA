//%attributes = {}
// SupplierTransaction_payBill: item action "Pay bill..." of Expense Transactions and Payables:
// records the payment of the bill of the row (_ga_payBills).

If (Form.current_item=Null) || (Form.current_item.kind#"Bill")
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
_ga_payBills(New collection(ds.Bill.get(Form.current_item.sourceUUID)))
