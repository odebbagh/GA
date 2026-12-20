//%attributes = {}
// _ga_debitMemoTemplate -> $doc
// Builds the debit memo print layout (a 4D Write Pro document) in memory, in the layout of the
// credit memo print (_ga_creditMemoTemplate). _ga_printDebitMemo uses the DEBIT_MEMO document
// model when one is installed (Document Management > Models), else this layout.
//   letterhead   our remit address on the left, "DEBIT MEMO", its number and date on the right
//   customer     the customer and its billing address; the invoice it is added to, its job and PO
//   reason
//   [[LINES]]     replaced by the table of the lines (description, qty, unit price, amount)
//   totals       lines total, sales tax, total billed; then the memo
// Values are {{token}} placeholders filled by _wpFill (the keys of _ga_printDebitMemo).

#DECLARE()->$doc : Object

var $range; $table; $row; $column : Object

$doc:=WP New("")
WP SET ATTRIBUTES($doc; wk layout unit; wk unit cm)
WP SET ATTRIBUTES($doc; wk font family; "Arial")
WP SET ATTRIBUTES($doc; wk font size; 9)
WP SET ATTRIBUTES($doc; wk text color; "#000000")
WP SET ATTRIBUTES($doc; wk page width; "21.59cm")
WP SET ATTRIBUTES($doc; wk page height; "27.94cm")
WP SET ATTRIBUTES($doc; wk page orientation; wk portrait)
WP SET ATTRIBUTES($doc; wk page margin left; "1cm")
WP SET ATTRIBUTES($doc; wk page margin right; "1cm")
WP SET ATTRIBUTES($doc; wk page margin top; "1cm")
WP SET ATTRIBUTES($doc; wk page margin bottom; "1cm")

// letterhead
$range:=WP Text range($doc; wk end text; wk end text)
$table:=WP Insert table($range; wk append; wk include in range)
$row:=WP Table append row($table; \
	"{{companyName}}"+Char(Carriage return)+"{{remitAddress}}"; \
	"DEBIT MEMO"+Char(Carriage return)+"No. {{number}}"+Char(Carriage return)+"Date: {{date}}")
_wpFitColumns($table; New collection(11; 7.4); "#FFFFFF")
$column:=WP Table get columns($table; 2)
WP SET ATTRIBUTES($column; wk text align; wk right)
WP SET ATTRIBUTES($column; wk font size; 12; wk font bold; True)
_wpLine($doc; ""; 9; False)

// the customer and the invoice
$range:=WP Text range($doc; wk end text; wk end text)
$table:=WP Insert table($range; wk append; wk include in range)
$row:=WP Table append row($table; "Bill to:"; "Added to invoice:")
WP SET ATTRIBUTES($row; wk font bold; True)
$row:=WP Table append row($table; \
	"{{customer}}"+Char(Carriage return)+"{{customerAddress}}"; \
	"Invoice {{invoiceNumber}}"+Char(Carriage return)+"Job {{jobNumber}}"+Char(Carriage return)+"PO {{poNumber}}")
_wpFitColumns($table; New collection(11; 7.4); "#000000")
_wpLine($doc; ""; 9; False)
_wpLine($doc; "Reason: {{reason}}"; 10; False)
_wpLine($doc; ""; 9; False)

// the lines
_wpLine($doc; "[[LINES]]"; 9; False)
_wpLine($doc; ""; 9; False)

// the totals
$range:=WP Text range($doc; wk end text; wk end text)
$table:=WP Insert table($range; wk append; wk include in range)
$row:=WP Table append row($table; ""; "Lines total"; "{{subtotal}}")
$row:=WP Table append row($table; ""; "Sales tax"; "{{tax}}")
$row:=WP Table append row($table; ""; "Total amount billed"; "{{total}}")
WP SET ATTRIBUTES($row; wk font bold; True)
_wpFitColumns($table; New collection(10; 5; 3.4); "#FFFFFF")
$column:=WP Table get columns($table; 3)
WP SET ATTRIBUTES($column; wk text align; wk right)
_wpLine($doc; ""; 9; False)
_wpLine($doc; "{{memo}}"; 9; False)
_wpLine($doc; ""; 9; False)
_wpLine($doc; "Entered by: {{enteredBy}}"; 9; False)
_wpLine($doc; ""; 9; False)
_wpLine($doc; "{{pageFooter}}"; 7; False)
