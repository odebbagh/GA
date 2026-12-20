//%attributes = {}
// GLAccount_printChart: list action "Print the chart of accounts..." of Chart of Accounts.
// Prints the accounts of the list as it is shown (its view and filters), sub-accounts indented
// under their parent: number, name, type, type detail, balance today. Opens the Windows print
// dialog: a paper printer, or "Microsoft Print to PDF" for a file. Built in memory with
// 4D Write Pro (same page setup as the bank slips), so there is no model to install.

var $rows : Collection
var $doc; $range; $table; $row : Object
var $line : Object
var $money; $title : Text

$rows:=ds.GLAccount.chartRows(Form.sfw.lb_items)
If ($rows.length=0)
	cs.sfw_dialog.me.alert("No account in the list: nothing to print.")
	return
End if
$money:="###,###,##0.00;-###,###,##0.00;0.00"
$title:="Chart of accounts"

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

_wpLine($doc; "Golden Altos Corp. - "+$title; 14; True)
_wpLine($doc; String($rows.length)+" account(s) - balances on "+String(Current date)+" - printed "+String(Current date)+" "+String(Current time; HH MM); 9; False)
_wpLine($doc; ""; 6; False)

$range:=WP Text range($doc; wk end text; wk end text)
$table:=WP Insert table($range; wk append; wk include in range)
$row:=WP Table append row($table; "Number"; "Name"; "Type"; "Type detail"; "Balance")
WP SET ATTRIBUTES($row; wk font bold; True)
For each ($line; $rows)
	$row:=WP Table append row($table; $line.glac; $line.name; $line.accountType; $line.detail; String($line.balance; $money))
End for each
WP SET ATTRIBUTES(WP Table get rows($table; 2; $rows.length); wk font bold; False)  // a new row copies the bold of the header row
_wpFitColumns($table; New collection(2.4; 6.6; 3.6; 4.4; 2.6); "#C0C0C0")
WP SET ATTRIBUTES(WP Table get columns($table; 5); wk text align; wk right)
WP SET ATTRIBUTES($table; wk header row count; 1)  // the header row repeats on every page

PRINT SETTINGS(2)
If (OK=1)
	WP PRINT($doc; *)
End if
