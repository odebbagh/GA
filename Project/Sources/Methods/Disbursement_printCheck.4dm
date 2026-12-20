//%attributes = {}
// Disbursement_printCheck: item action "Print the check..." of Pay bills, Write checks, Customer
// refunds and Check register: prints the check of the payment on the check paper
// (ga_checkPrinting), then asks whether it printed right to mark it printed.

var $payment : cs.DisbursementEntity

If (Form.current_item=Null)
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save the payment first.")
	return
End if
$payment:=ds.Disbursement.get(Form.current_item.UUID)  // as saved
If ($payment=Null) || Not($payment.canPrint)
	cs.sfw_dialog.me.alert("Only a saved payment by check, with money, is printed.")
	return
End if
If ($payment.printedStmp#0)
	If (Not(cs.sfw_dialog.me.confirm("Check "+String($payment.checkNumber)+" was already printed on "+String(cs.sfw_stmp.me.getDate($payment.printedStmp; True))+".\r\rPrint it again with the same number (the first paper check was lost or spoiled: destroy it)?"; "Print again"; "Cancel")))
		return
	End if
End if
cs.ga_checkPrinting.me.printChecks(New collection($payment); True)

Form.current_item.reload()
Form.current_clone:=Form.current_item.clone()
If (Form.subForm#Null)
	Form.subForm.previousItemUUID:=""
	Form.subForm:=Form.subForm
End if
