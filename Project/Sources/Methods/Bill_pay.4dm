//%attributes = {}
// Bill_pay: item action "Pay this bill..." of Bills: records its payment (_ga_payBills).

If (Form.current_item=Null)
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
_ga_payBills(New collection(ds.Bill.get(Form.current_item.UUID)))
