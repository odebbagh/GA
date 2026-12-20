//%attributes = {}
// JobInvoice_creditMemo: item action "Credit this invoice..." of Invoices (QuickBooks: a credit
// memo made from an invoice). Asks how much to give back, tax included:
// - the whole invoice: the memo copies its lines (lots, order items or PO items, misc charges,
//   freight) and its tax;
// - less: one line "Credit on invoice N" with the tax in the proportion of the invoice (legacy
//   split the amount the same way).
// The memo is recorded (and posted) dated today, applied to this invoice up to what is still open
// (the rest stays a credit of the customer), then it opens: change the lines, the reason or the
// date there (Modify).

var $invoice : cs.JobInvoiceEntity
var $memo : cs.CreditMemoEntity
var $answer; $check; $result; $amounts; $row : Object
var $lines; $rows : Collection
var $amount; $tax; $billed; $open : Real
var $money; $text : Text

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
If (Not($invoice.canCreditMemo))
	cs.sfw_dialog.me.alert("Invoice "+$invoice.invoiceNumber+" cannot be credited: it must be posted (here or in legacy), with a customer.")
	return
End if
$money:="###,###,##0.00"
$billed:=Round(cs.ga_creditMemos.me._billed($invoice); 2)
$open:=$invoice.balanceDue
$amounts:=cs.ga_invoicePosting.me.amounts($invoice)
$answer:=cs.sfw_dialog.me.request("Credit memo on invoice "+$invoice.invoiceNumber+" ("+$invoice.customer.name+"): billed "+String($billed; $money)+", still open "+String($open; $money)+".\r\r"+\
	"Amount to give back, tax included (the whole invoice: "+String($billed; "#########0.00")+"):"; String($billed; "#########0.00"); "Next"; "Cancel"; "trimSpace"; "notEmpty")
If (Not(Bool($answer.ok)))
	return
End if
// "400,00" (decimal comma, as String() writes it on a French PC) or "1,250.50": the last , or . is the decimals
$text:=Replace string(Replace string(String($answer.answer); " "; ""); Char(160); "")
If (Position(","; $text)>0) && (Position("."; $text)=0)
	$text:=Replace string($text; ","; ".")
Else 
	$text:=Replace string($text; ","; "")
End if 
$amount:=Round(Num($text; "."); 2)
Case of
	: ($amount<=0)
		cs.sfw_dialog.me.alert("The amount must be more than 0.")
		return
	: ($amount>$billed)
		cs.sfw_dialog.me.alert("A credit memo cannot give back more than the invoice billed ("+String($billed; $money)+").")
		return
End case

$memo:=ds.CreditMemo.new()
$memo.loadAfterCreation()
$lines:=cs.ga_creditMemos.me.fillFromInvoice($memo; $invoice)
If ($amount<$billed)
	// part of the invoice: one line, the tax in the invoice's proportion
	$tax:=($billed=0) ? 0 : Round($amount*$amounts.tax/$billed; 2)
	$memo.salesTax:=$tax
	$lines:=New collection(cs.ga_creditMemos.me.newLine("work"; "Credit on invoice "+$invoice.invoiceNumber; 1; Round($amount-$tax; 2); $tax#0))
End if
$rows:=cs.ga_creditMemos.me.rowsToApply($memo; True)
$row:=$rows.query("UUID_JobInvoice = :1"; $invoice.UUID).first()
If ($row#Null)
	$row.apply:=($amount>$row.open) ? $row.open : $amount
End if
$check:=cs.ga_creditMemos.me.checkMemo($memo; $lines; $rows)
If (Not($check.success))
	cs.sfw_dialog.me.alert("The credit memo cannot be recorded:\r\r- "+$check.errors.join("\r- "))
	return
End if
If (Not(cs.sfw_dialog.me.confirm("Record a credit memo of "+String($check.total; $money)+" for "+$invoice.customer.name+", dated today?\r\r"+\
	"Entry: the customer owes "+String($check.total; $money)+" less (Accounts receivable credit), "+String($check.subtotal; $money)+" is given back on the Credit memos account"+\
	(($check.tax#0) ? " and "+String($check.tax; $money)+" of sales tax" : "")+".\r"+\
	"Invoice "+$invoice.invoiceNumber+" gets "+String(($row=Null) ? 0 : $row.apply; $money)+(($check.left>0) ? "; "+String($check.left; $money)+" stays a credit of the customer." : ".")+\
	"\r\rThe credit memo opens next: change the lines, the reason or the date there if needed."; "Record"; "Cancel")))
	return
End if

ds.startTransaction()
$result:=cs.ga_creditMemos.me.writeMemo($memo; $lines; $rows)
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
Form.sfw.openInANewWindow($memo; "accounting"; "creditMemos")
