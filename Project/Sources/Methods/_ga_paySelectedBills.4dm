//%attributes = {}
// _ga_paySelectedBills: list action "Pay the selected bills..." of Expense Transactions and
// Payables (SupplierTransaction rows) and of Bills: one payment per supplier (_ga_payBills).
// Rows that are not open bills are skipped.

var $selected : Object
var $item : Object
var $bills : Collection

If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$selected:=Form.current_lb_item_selected
If ($selected=Null) || ($selected.length=0)
	cs.sfw_dialog.me.alert("Select the bills in the list first (Ctrl-click or Shift-click to select several).")
	return
End if
$bills:=New collection
For each ($item; $selected)
	Case of
		: (OB Instance of($item; cs.SupplierTransactionEntity))
			If ($item.kind="Bill")
				$bills.push(ds.Bill.get($item.sourceUUID))
			End if
		: (OB Instance of($item; cs.BillEntity))
			$bills.push($item)
	End case
End for each
_ga_payBills($bills)
