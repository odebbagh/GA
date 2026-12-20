//%attributes = {}
// JobInvoice_debitMemo: item action "Add a debit memo to this invoice..." of Invoices (job 1i).
// Asks what is billed more and how much (before tax). The debit memo is recorded (and posted)
// dated today, added to this invoice (its balance due goes up, its customer PO is billed), then it
// opens: change the lines, the accounts, the reason or the date there (Modify).

var $invoice : cs.JobInvoiceEntity
var $memo : cs.DebitMemoEntity
var $answer; $check; $result : Object
var $lines : Collection
var $amount : Real
var $money; $text; $description : Text

If (Form.current_item=Null)
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$invoice:=ds.JobInvoice.get(Form.current_item.UUID)
If ($invoice=Null)
	return
End if
If (Not($invoice.canDebitMemo))
	cs.sfw_dialog.me.alert("A debit memo cannot be added to invoice "+$invoice.invoiceNumber+": it must be posted (here or in legacy), with a customer.")
	return
End if
$money:="###,###,##0.00"
$answer:=cs.sfw_dialog.me.request("Debit memo on invoice "+$invoice.invoiceNumber+" ("+$invoice.customer.name+"): what is billed more?"; "Additional charge on invoice "+$invoice.invoiceNumber; "Next"; "Cancel"; "trimSpace"; "notEmpty")
If (Not(Bool($answer.ok)))
	return
End if
$description:=String($answer.answer)
$answer:=cs.sfw_dialog.me.request("Amount billed more, before tax (the tax of the invoice is added when it is taxable):"; ""; "Next"; "Cancel"; "trimSpace"; "notEmpty")
If (Not(Bool($answer.ok)))
	return
End if
// "400,00" (decimal comma) or "1,250.50": the last , or . is the decimals
$text:=Replace string(Replace string(String($answer.answer); " "; ""); Char(160); "")
If (Position(","; $text)>0) && (Position("."; $text)=0)
	$text:=Replace string($text; ","; ".")
Else 
	$text:=Replace string($text; ","; "")
End if 
$amount:=Round(Num($text; "."); 2)
If ($amount<=0)
	cs.sfw_dialog.me.alert("The amount must be more than 0.")
	return
End if

$memo:=ds.DebitMemo.new()
$memo.loadAfterCreation()
$memo.reason:=$description
// one line on the Sales account (given before linking, so the invoice lines are not copied)
$lines:=New collection(cs.ga_debitMemos.me.newLine($description; 1; $amount; False; ""))
$lines:=cs.ga_debitMemos.me.linkInvoice($memo; $invoice; $lines)
$lines[0].taxable:=(cs.ga_debitMemos.me.taxRateOf($memo)#0)
$lines[0].UUID_GLAccount:=cs.ga_debitMemos.me._defaultLineAccountUUID($memo)
cs.ga_debitMemos.me.decorate($lines[0])
$memo.salesTax:=cs.ga_debitMemos.me.taxOf($memo; $lines)
$check:=cs.ga_debitMemos.me.checkMemo($memo; $lines)
If (Not($check.success))
	cs.sfw_dialog.me.alert("The debit memo cannot be recorded:\r\r- "+$check.errors.join("\r- "))
	return
End if
If (Not(cs.sfw_dialog.me.confirm("Record a debit memo of "+String($check.total; $money)+" for "+$invoice.customer.name+", dated today?\r\r"+\
	"Entry: the customer owes "+String($check.total; $money)+" more (Accounts receivable debit), "+String($check.subtotal; $money)+" on the Sales account"+\
	(($check.tax#0) ? " and "+String($check.tax; $money)+" of sales tax" : "")+".\r"+\
	"The balance due of invoice "+$invoice.invoiceNumber+" goes up by "+String($check.total; $money)+"."+\
	(($check.warnings.length>0) ? "\r\r"+$check.warnings.join("\r") : "")+\
	"\r\rThe debit memo opens next: change the lines, the accounts, the reason or the date there if needed."; "Record"; "Cancel")))
	return
End if

ds.startTransaction()
$result:=cs.ga_debitMemos.me.writeMemo($memo; $lines; "")
If (Not($result.success))
	ds.cancelTransaction()
	cs.sfw_dialog.me.alert("Nothing was recorded:\r\r- "+$result.errors.join("\r- "))
	return
End if
ds.validateTransaction()

Form.current_item.reload()
Form.current_clone:=Form.current_item.clone()
If (Form.subForm#Null)
	Form.subForm.previousItemUUID:=""
	Form.subForm:=Form.subForm
Else
	Form.previousItemUUID:=""
	cs.panel_jobInvoice.me.formMethod()
End if
Form.sfw.openInANewWindow($memo; "accounting"; "debitMemos")
