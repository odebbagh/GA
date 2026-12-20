//%attributes = {}
// DebitMemo_void: item action "Void the debit memo..." of Debit memos (DebitMemo.entryDefinition).
// Outside Modify: the memo, its entry, the invoice it was added to and the PO change together in
// one transaction (ga_debitMemos.voidMemo). Asks first.

var $memo : cs.DebitMemoEntity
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
$memo:=ds.DebitMemo.get(Form.current_item.UUID)  // as saved
If ($memo=Null)
	return
End if
$money:="###,###,##0.00"
$errors:=cs.ga_debitMemos.me.checkVoid($memo)
If ($errors.length>0)
	cs.sfw_dialog.me.alert("Debit memo #"+String($memo.dmNum)+" cannot be voided:\r\r- "+$errors.join("\r- "))
	return
End if
$message:="Void debit memo #"+String($memo.dmNum)+" of "+String($memo.dmTotal; $money)+" for "+$memo.customerName+"?\r\r"
$message+="Its journal entry is voided: the customer no longer owes the "+String($memo.dmTotal; $money)
If ($memo.invoice#Null)
	$message+=", and invoice "+$memo.invoice.invoiceNumber+" goes back to its own amount"
End if
$message+=". The memo stays in the list (view Void debit memos) with its number. This cannot be undone."
If (Not(cs.sfw_dialog.me.confirm($message; "Void"; "Cancel")))
	return
End if
$result:=cs.ga_debitMemos.me.voidMemo($memo)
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
cs.sfw_dialog.me.info("Debit memo #"+String($memo.dmNum)+" is void.")
