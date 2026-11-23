//%attributes = {}
// BankTransfer_printSlip: item action "Print the transfer slip" of Transfer between banks (legacy
// [Bank] xfer_slip). Layout: the document model TRANSFER_SLIP (installed by
// _ga_installBankSlipModels); built on the fly by _ga_buildBankSlip when there is no model.
// Tokens: company, title, number, date, fromBank, fromGl, toBank, toGl, amount, amountInWords,
// memo, preparedBy, pageFooter.

var $transfer : cs.BankTransferEntity
var $model : cs.sfw_DocumentModelEntity
var $template; $context : Object

If (Form.current_item=Null)
	return
End if
$transfer:=ds.BankTransfer.get(Form.current_item.UUID)  // as saved
If ($transfer=Null) || ($transfer.status="")
	cs.sfw_dialog.me.alert("Save the transfer first.")
	return
End if

$model:=ds.sfw_DocumentModel.query("name = :1"; "TRANSFER_SLIP").first()
If ($model#Null)
	$template:=OB Copy($model.area)
Else
	$template:=_ga_buildBankSlip("TRANSFER_SLIP")
End if

$context:=New object
$context.company:="Golden Altos Corp."
$context.title:="TRANSFER SLIP"+(($transfer.status="Void") ? " - VOID" : "")
$context.number:=String($transfer.number)
$context.date:=$transfer.transferDate
$context.fromBank:=cs.ga_banking.me.bankText($transfer.fromAccount)
$context.fromGl:=$transfer.fromLabel
$context.toBank:=cs.ga_banking.me.bankText($transfer.toAccount)
$context.toGl:=$transfer.toLabel
$context.amount:=String($transfer.amount; "###,###,##0.00")
$context.amountInWords:=cs.ga_banking.me.amountInWords($transfer.amount)
$context.memo:=$transfer.memo
$context.preparedBy:=($transfer.postedBy=Null) ? "" : $transfer.postedBy.firstName+" "+$transfer.postedBy.lastName
$context.pageFooter:="Transfer #"+String($transfer.number)+" - printed "+String(Current date)+" "+String(Current time; HH MM)

_wpFill($template; $context)

PRINT SETTINGS(2)
If (OK=1)
	WP PRINT($template; *)
End if
