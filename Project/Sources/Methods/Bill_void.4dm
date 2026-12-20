//%attributes = {}
// Bill_void: item action "Void the bill..." of Bills and "Void the supplier credit..." of Supplier
// credits (Bill.entryDefinition / creditsEntry). Outside Modify: the bill and its entry change
// together in one transaction (ga_bills.voidBill). Asks first.

var $bill : cs.BillEntity
var $errors : Collection
var $result : Object
var $message; $money; $kind : Text

If (Form.current_item=Null)
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$bill:=ds.Bill.get(Form.current_item.UUID)  // as saved
If ($bill=Null)
	return
End if
$money:="###,###,##0.00"
$kind:=cs.ga_bills.me.kindText($bill)
$errors:=cs.ga_bills.me.checkVoid($bill)
If ($errors.length>0)
	cs.sfw_dialog.me.alert($kind+" #"+String($bill.billNum)+" cannot be voided:\r\r- "+$errors.join("\r- "))
	return
End if
$message:="Void "+Lowercase($kind)+" #"+String($bill.billNum)+" of "+String($bill.billTotal; $money)+" from "+$bill.supplierName+"?\r\r"
If (cs.ga_bills.me.isCredit($bill))
	$message+="Its journal entry is voided: we owe the supplier the "+String($bill.billTotal; $money)+" again"
Else
	$message+="Its journal entry is voided: we no longer owe the "+String($bill.billTotal; $money)
End if
$message+=". It stays in the list (view Void) with its number. This cannot be undone."
If (Not(cs.sfw_dialog.me.confirm($message; "Void"; "Cancel")))
	return
End if
$result:=cs.ga_bills.me.voidBill($bill)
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
cs.sfw_dialog.me.info($kind+" #"+String($bill.billNum)+" is void.")
