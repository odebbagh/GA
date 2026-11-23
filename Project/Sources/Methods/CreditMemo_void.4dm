//%attributes = {}
// CreditMemo_void: item action "Void the credit memo..." of Credit memos
// (CreditMemo.entryDefinition). Outside Modify: the memo, its entry, its applications and the PO
// change together in one transaction (ga_creditMemos.voidMemo). Asks first.

var $memo : cs.CreditMemoEntity
var $errors : Collection
var $result : Object
var $message; $money; $invoices : Text

If (Form.current_item=Null)
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$memo:=ds.CreditMemo.get(Form.current_item.UUID)  // as saved
If ($memo=Null)
	return
End if
$money:="###,###,##0.00"
$errors:=cs.ga_creditMemos.me.checkVoid($memo)
If ($errors.length>0)
	cs.sfw_dialog.me.alert("Credit memo #"+String($memo.cmNum)+" cannot be voided:\r\r- "+$errors.join("\r- "))
	return
End if
$invoices:=cs.ga_creditMemos.me.applicationsOf($memo.UUID).extract("jobInvoice.invoiceNumber").join(", ")
$message:="Void credit memo #"+String($memo.cmNum)+" of "+String($memo.cmTotal; $money)+" for "+$memo.customerName+"?\r\r"
$message+="Its journal entry is voided: the customer owes the "+String($memo.cmTotal; $money)+" again"
If ($invoices#"")
	$message+=", and the invoices it was applied to ("+$invoices+") are open again"
End if
$message+=". The memo stays in the list (view Void credit memos) with its number. This cannot be undone."
If (Not(cs.sfw_dialog.me.confirm($message; "Void"; "Cancel")))
	return
End if
$result:=cs.ga_creditMemos.me.voidMemo($memo)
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
cs.sfw_dialog.me.info("Credit memo #"+String($memo.cmNum)+" is void.")
