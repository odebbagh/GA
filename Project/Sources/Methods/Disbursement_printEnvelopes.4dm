//%attributes = {}
// Disbursement_printEnvelopes: list action "Print envelopes for the selected payments..." of the
// Disbursement entries: one US #10 envelope per payment, the name and address printed on the
// check (ga_checkPrinting.printEnvelopes).

var $selected : Object
var $item : cs.DisbursementEntity
var $payments : Collection

$selected:=Form.current_lb_item_selected
If ($selected=Null) || ($selected.length=0)
	cs.sfw_dialog.me.alert("Select the payments in the list first.")
	return
End if
$payments:=New collection
For each ($item; $selected)
	If ($item.status="Posted") && ($item.payeeName#"")
		$payments.push($item)
	End if
End for each
If ($payments.length=0)
	cs.sfw_dialog.me.alert("None of the selected payments is saved with a payee name.")
	return
End if
cs.ga_checkPrinting.me.printEnvelopes($payments)
