//%attributes = {}
// Disbursement_void: item action "Void the payment..." of Pay bills, Write checks, Customer
// refunds and Check register (Disbursement entries). Outside Modify: the payment and its entry
// change together in one transaction (ga_payables.voidPayment). Asks first.

var $payment : cs.DisbursementEntity
var $errors : Collection
var $result : Object
var $message; $money : Text

If (Form.current_item=Null)
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$payment:=ds.Disbursement.get(Form.current_item.UUID)  // as saved
If ($payment=Null)
	return
End if
$money:="###,###,##0.00"
$errors:=cs.ga_payables.me.checkVoid($payment)
If ($errors.length>0)
	cs.sfw_dialog.me.alert($payment.kindText+" #"+String($payment.number)+" cannot be voided:\r\r- "+$errors.join("\r- "))
	return
End if
$message:="Void "+Lowercase($payment.kindText)+" #"+String($payment.number)+" of "+String($payment.amount; $money)+" to "+$payment.payeeText+(($payment.checkNumber>0) ? " (check "+String($payment.checkNumber)+")" : "")+"?\r\r"
Case of
	: ($payment.kind="BillPayment")
		$message+="Its journal entry is voided: the bills it paid are open again, the supplier credits it used can be used again"
	: ($payment.kind="Refund")
		$message+="Its journal entry is voided: the customer has the credit again"
	Else
		$message+="Its journal entry is voided: the money is back in "+$payment.bankText
End case
$message+=". "+(($payment.checkNumber>0) ? "The check number stays used (destroy the paper check if it exists). " : "")+"The payment stays in the list (view Void). This cannot be undone."
If (Not(cs.sfw_dialog.me.confirm($message; "Void"; "Cancel")))
	return
End if
$result:=cs.ga_payables.me.voidPayment($payment)
If (Not($result.success))
	cs.sfw_dialog.me.alert("Nothing was changed:\r\r- "+$result.errors.join("\r- "))
	return
End if

Form.current_item.reload()
Form.current_clone:=Form.current_item.clone()
If (Form.subForm#Null)
	Form.subForm.previousItemUUID:=""
	Form.subForm:=Form.subForm
End if
cs.sfw_dialog.me.info($payment.kindText+" #"+String($payment.number)+" is void.")
