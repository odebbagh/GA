//%attributes = {}
// _ga_printCreditNote: item action "Print the credit memo" of Credit memos (legacy: the
// [Credit_Memo] Input form, printed when the memo is committed and with its Print button).
// The layout is the CREDIT_MEMO document model (Document Management > Models, installed by
// _ga_buildCreditMemoTemplate); while it is not installed, _ga_creditMemoTemplate builds it.
// {{token}} values are filled by _wpFill; the paragraphs "[[LINES]]" and "[[APPLIED]]" are replaced
// by the table of the lines and the table of the invoices the memo is applied to.

var $memo : cs.CreditMemoEntity
var $model : cs.sfw_DocumentModelEntity
var $template; $context; $range; $table; $row; $paragraph; $line; $column : Object
var $info : cs.DivisionInfoEntity
var $item : cs.CMItemEntity
var $items : cs.CMItemSelection
var $lines : Collection
var $money; $text; $marker : Text
var $linesRange; $appliedRange : Object
var $n : Integer

If (Form.current_item=Null)
	cs.sfw_dialog.me.info("Select a credit memo to print.")
	return
End if
$memo:=ds.CreditMemo.get(Form.current_item.UUID)  // as saved
If ($memo=Null) || ($memo.status="")
	cs.sfw_dialog.me.info("Save the credit memo before printing it.")
	return
End if
$money:="###,###,##0.00"

$model:=ds.sfw_DocumentModel.query("name = :1"; "CREDIT_MEMO").first()
If ($model#Null)
	$template:=OB Copy($model.area)
Else
	$template:=_ga_creditMemoTemplate
End if

// the values
$context:=New object
$info:=ds.DivisionInfo.query("UUID_Division = :1"; String($memo.UUID_Division)).first()
If ($info=Null)
	$info:=ds.DivisionInfo.all().first()
End if
$context.companyName:=(($info=Null) || (Value type($info.payTo)#Is text)) ? "" : $info.payTo
$context.remitAddress:=($info=Null) ? "" : _contactDetailsAddress($info.contactDetails; "remit")
$context.number:=String($memo.cmNum)
$context.date:=$memo.creditMemoDate
$context.customer:=$memo.customerName
$context.customerAddress:=($memo.customer=Null) ? "" : _contactDetailsAddress($memo.customer.contactDetails; "billing")
$context.invoiceNumber:=($memo.invoice=Null) ? "-" : $memo.invoice.invoiceNumber
$context.jobNumber:="-"
$context.poNumber:="-"
If ($memo.invoice#Null) && ($memo.invoice.job#Null)
	$context.jobNumber:=String($memo.invoice.job.jobNumber)
	$context.poNumber:=String($memo.invoice.job.poNumber)
End if
$context.reason:=$memo.reason
$context.subtotal:=String($memo.cmTotal-$memo.salesTax; $money)
$context.tax:=String($memo.salesTax; $money)
$context.total:=String($memo.cmTotal; $money)
If ($memo.isLegacy)
	$context.subtotal:=String(cs.ga_creditMemos.me.startingCredit($memo); $money)
	$context.total:=$context.subtotal
End if
$context.creditLeft:=String($memo.creditLeftAmount; $money)
$context.enteredBy:=$memo.enteredBy
$context.approvedBy:=$memo.approvedBy
$context.pageFooter:="Credit memo #"+String($memo.cmNum)+(($memo.status="Void") ? " - VOID" : "")+" - printed "+String(Current date)

// the two tables
$lines:=cs.ga_creditMemos.me.linesOf($memo)
$items:=cs.ga_creditMemos.me.applicationsOf($memo.UUID)
// the markers are found first, then replaced from the end of the document up (a replacement
// changes what follows it)
$linesRange:=Null
$appliedRange:=Null
For each ($paragraph; WP Get elements($template; wk type paragraph))
	$text:=WP Get text($paragraph)
	Case of
		: (Position("[[LINES]]"; $text)>0)
			$linesRange:=WP Paragraph range($paragraph)
		: (Position("[[APPLIED]]"; $text)>0)
			$appliedRange:=WP Paragraph range($paragraph)
	End case
End for each
For each ($marker; New collection("[[APPLIED]]"; "[[LINES]]"))
	$range:=($marker="[[LINES]]") ? $linesRange : $appliedRange
	Case of
		: ($range=Null)
		: ($marker="[[LINES]]")
			$table:=WP Insert table($range; wk replace; wk include in range)
			$row:=WP Table append row($table; "#"; "Description"; "Qty"; "Unit price"; "Amount")
			WP SET ATTRIBUTES($row; wk font bold; True)
			$n:=0
			For each ($line; $lines)
				$n:=$n+1
				$row:=WP Table append row($table; String($n); String($line.description)+(Bool($line.taxable) ? "  (T)" : ""); String(Num($line.quantity); "###,###,##0.##"); String(Num($line.unitPrice); "###,###,##0.00##"); String(Num($line.amount); $money))
			End for each
			If ($lines.length=0)
				$row:=WP Table append row($table; ""; "Credit"; ""; ""; $context.subtotal)
			End if
			_wpFitColumns($table; New collection(0.8; 10; 2; 2.7; 3); "#000000")
			For each ($column; New collection(WP Table get columns($table; 3); WP Table get columns($table; 4); WP Table get columns($table; 5)))
				WP SET ATTRIBUTES($column; wk text align; wk right)
			End for each
		: ($marker="[[APPLIED]]")
			$table:=WP Insert table($range; wk replace; wk include in range)
			$row:=WP Table append row($table; "Invoice #"; "Invoice date"; "Amount applied"; "of which sales tax")
			WP SET ATTRIBUTES($row; wk font bold; True)
			For each ($item; $items)
				$row:=WP Table append row($table; ($item.jobInvoice=Null) ? "" : $item.jobInvoice.invoiceNumber; ($item.jobInvoice=Null) ? "" : String($item.jobInvoice.invoiceDate); String($item.amount; $money); String($item.salesTaxPortion; $money))
			End for each
			If ($items.length=0)
				$row:=WP Table append row($table; "(none yet)"; ""; ""; "")
			End if
			_wpFitColumns($table; New collection(3; 3; 3; 3); "#000000")
			For each ($column; New collection(WP Table get columns($table; 3); WP Table get columns($table; 4)))
				WP SET ATTRIBUTES($column; wk text align; wk right)
			End for each
	End case
End for each

_wpFill($template; $context)

PRINT SETTINGS(2)
If (OK=1)
	WP PRINT($template; *)
End if
