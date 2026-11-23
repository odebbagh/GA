//%attributes = {}
// BankTransfer_void: item action "Void the transfer..." of Transfer between banks
// (BankTransfer.entryDefinition). The transfer and its entry change together in one transaction
// (ga_banking.voidTransfer). Asks first.

var $transfer : cs.BankTransferEntity
var $result : Object

If (Form.current_item=Null)
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$transfer:=ds.BankTransfer.get(Form.current_item.UUID)  // as saved
If ($transfer=Null)
	return
End if
If (Not(cs.sfw_dialog.me.confirm("Void transfer #"+String($transfer.number)+" of "+String($transfer.amount; "###,###,##0.00")+" from "+$transfer.fromLabel+" to "+$transfer.toLabel+"?\r\r"+\
	"Its journal entry is voided: both bank balances go back to what they were. The transfer stays in the list (view Void transfers). This cannot be undone."; "Void"; "Cancel")))
	return
End if
$result:=cs.ga_banking.me.voidTransfer($transfer)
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
cs.sfw_dialog.me.info("Transfer #"+String($transfer.number)+" is void.")
