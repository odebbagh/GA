//%attributes = {}
// CreditMemo_applyCredit: item action "Apply the credit left..." of Credit memos.
// For a memo that cannot be modified any more (a credit from legacy, or a memo dated in a closed
// period) but still has credit left: applies that credit to the customer's open invoices, oldest
// due first, after showing what each one gets. No journal entry (the credit is already off the
// customer's receivable); only the applications are saved (ga_creditMemos.applyOnly).
// A memo that can still be modified is applied in its "Apply to invoices" tab instead.

var $memo : cs.CreditMemoEntity
var $rows; $errors; $lines : Collection
var $row; $result : Object
var $left; $credit : Real
var $money : Text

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
$credit:=$memo.creditLeftAmount
If ($credit<=0)
	cs.sfw_dialog.me.alert("Credit memo #"+String($memo.cmNum)+" has no credit left.")
	return
End if

// what it already applies, then the credit left on the other open invoices, oldest first
$rows:=cs.ga_creditMemos.me.rowsToApply($memo; True)
$left:=$credit
$lines:=New collection
For each ($row; $rows)
	If ($left<=0)
		break
	End if
	If (Round($row.open-$row.apply; 2)<=0)
		continue
	End if
	If (Round($row.open-$row.apply; 2)<$left)
		$lines.push("  Invoice "+$row.invoiceNumber+"  "+String(Round($row.open-$row.apply; 2); $money))
		$left:=Round($left-($row.open-$row.apply); 2)
		$row.apply:=$row.open
	Else
		$lines.push("  Invoice "+$row.invoiceNumber+"  "+String($left; $money))
		$row.apply:=Round($row.apply+$left; 2)
		$left:=0
	End if
End for each
If ($lines.length=0)
	cs.sfw_dialog.me.alert($memo.customerName+" has no open invoice to apply the credit of "+String($credit; $money)+" to.")
	return
End if
$errors:=cs.ga_creditMemos.me.checkApplications($memo; $rows)
If ($errors.length>0)
	cs.sfw_dialog.me.alert("The credit cannot be applied:\r\r- "+$errors.join("\r- "))
	return
End if
If (Not(cs.sfw_dialog.me.confirm("Apply the credit left on credit memo #"+String($memo.cmNum)+" ("+String($credit; $money)+") to the open invoices of "+$memo.customerName+"?\r\r"+$lines.join("\r")+\
	(($left>0) ? "\r\r"+String($left; $money)+" stays a credit of the customer." : "")+"\r\rNothing is written in the books: the credit only closes these invoices."; "Apply"; "Cancel")))
	return
End if
$result:=cs.ga_creditMemos.me.applyOnly($memo; $rows)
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
