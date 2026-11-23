//%attributes = {}
// BankDeposit_void: item action "Void the deposit..." of Make deposit (BankDeposit.entryDefinition).
// Outside Modify: the deposit and its entry change together in one transaction
// (ga_banking.voidDeposit); its payments go back to Undeposited funds, waiting for another
// deposit. Asks first.

var $deposit : cs.BankDepositEntity
var $errors : Collection
var $result : Object
var $message : Text
var $count : Integer

If (Form.current_item=Null)
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$deposit:=ds.BankDeposit.get(Form.current_item.UUID)  // as saved
If ($deposit=Null)
	return
End if
$errors:=cs.ga_banking.me.checkVoidDeposit($deposit)
If ($errors.length>0)
	cs.sfw_dialog.me.alert("Deposit #"+String($deposit.number)+" cannot be voided:\r\r- "+$errors.join("\r- "))
	return
End if
$count:=$deposit.lines.query("kind = :1"; "Payment").length
$message:="Void deposit #"+String($deposit.number)+" of "+String($deposit.total; "###,###,##0.00")+" in "+$deposit.bankLabel+"?\r\r"
$message+="Its journal entry is voided: the bank no longer counts this money"
If ($count>0)
	$message+=" and its "+String($count)+" payment(s) are back in Undeposited funds, waiting for a deposit"
End if
$message+=". Do this for a deposit typed by mistake or refused by the bank. The deposit stays in the list (view Void deposits) with its number. This cannot be undone."
If (Not(cs.sfw_dialog.me.confirm($message; "Void"; "Cancel")))
	return
End if
$result:=cs.ga_banking.me.voidDeposit($deposit)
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
cs.sfw_dialog.me.info("Deposit #"+String($deposit.number)+" is void.")
