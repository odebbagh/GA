//%attributes = {}
// _ga_printDebitMemo: item action "Print the debit memo" of Debit memos (job 1i).
// The layout is the DEBIT_MEMO document model (Document Management > Models) when one is
// installed, else _ga_debitMemoTemplate builds it. {{token}} values are filled by _wpFill; the
// paragraph "[[LINES]]" is replaced by the table of the lines.

var $memo : cs.DebitMemoEntity
var $model : cs.sfw_DocumentModelEntity
var $template; $context; $range; $table; $row; $paragraph; $line; $column : Object
var $info : cs.DivisionInfoEntity
var $lines : Collection
var $money : Text
var $n : Integer

If (Form.current_item=Null)
	cs.sfw_dialog.me.info("Select a debit memo to print.")
	return
End if
$memo:=ds.DebitMemo.get(Form.current_item.UUID)  // as saved
If ($memo=Null) || ($memo.status="")
	cs.sfw_dialog.me.info("Save the debit memo before printing it.")
	return
End if
$money:="###,###,##0.00"

$model:=ds.sfw_DocumentModel.query("name = :1"; "DEBIT_MEMO").first()
If ($model#Null)
	$template:=OB Copy($model.area)
Else
	$template:=_ga_debitMemoTemplate
End if

// the values
$context:=New object
$info:=ds.DivisionInfo.query("UUID_Division = :1"; String($memo.UUID_Division)).first()
If ($info=Null)
	$info:=ds.DivisionInfo.all().first()
End if
$context.companyName:=(($info=Null) || (Value type($info.payTo)#Is text)) ? "" : $info.payTo
$context.remitAddress:=($info=Null) ? "" : _contactDetailsAddress($info.contactDetails; "remit")
$context.number:=String($memo.dmNum)
$context.date:=$memo.debitMemoDate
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
$context.memo:=$memo.memo
$context.subtotal:=String($memo.dmTotal-$memo.salesTax; $money)
$context.tax:=String($memo.salesTax; $money)
$context.total:=String($memo.dmTotal; $money)
$context.enteredBy:=$memo.enteredBy
$context.pageFooter:="Debit memo #"+String($memo.dmNum)+(($memo.status="Void") ? " - VOID" : "")+" - printed "+String(Current date)

// the lines
$lines:=cs.ga_debitMemos.me.linesOf($memo)
$range:=Null
For each ($paragraph; WP Get elements($template; wk type paragraph))
	If (Position("[[LINES]]"; WP Get text($paragraph))>0)
		$range:=WP Paragraph range($paragraph)
	End if
End for each
If ($range#Null)
	$table:=WP Insert table($range; wk replace; wk include in range)
	$row:=WP Table append row($table; "#"; "Description"; "Qty"; "Unit price"; "Amount")
	WP SET ATTRIBUTES($row; wk font bold; True)
	For each ($line; $lines)
		$n:=$n+1
		$row:=WP Table append row($table; String($n); String($line.description)+(Bool($line.taxable) ? "  (T)" : ""); String(Num($line.quantity); "###,###,##0.##"); String(Num($line.unitPrice); "###,###,##0.00##"); String(Num($line.amount); $money))
		WP SET ATTRIBUTES($row; wk font bold; False)
	End for each
	_wpFitColumns($table; New collection(0.8; 10; 2; 2.7; 3); "#000000")
	For each ($column; New collection(WP Table get columns($table; 3); WP Table get columns($table; 4); WP Table get columns($table; 5)))
		WP SET ATTRIBUTES($column; wk text align; wk right)
	End for each
End if

_wpFill($template; $context)

PRINT SETTINGS(2)
If (OK=1)
	WP PRINT($template; *)
End if
