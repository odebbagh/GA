//%attributes = {}
// CustomerTransaction_export: list action "Export to Excel..." of Sales / Received Transactions:
// the rows of the list as shown (view, filter, search) in an Excel file
// (ExcelDataExporter, Resources/exportedData/Accounting), which then opens.

var $rows; $mapping : Collection
var $row : cs.CustomerTransactionEntity
var $name; $title : Text
var $offscreen : Object

$rows:=New collection
For each ($row; Form.sfw.lb_items)
	$rows.push(New object("kind"; $row.kind; "number"; $row.number; "date"; String($row.docDate); \
		"due"; ($row.dueDate=!00-00-00!) ? "" : String($row.dueDate); "customer"; $row.customerName; \
		"reference"; $row.reference; "amount"; $row.amount; "open"; $row.openBalance; "status"; $row.status; \
		"daysLate"; $row.daysPastDue))
End for each
If ($rows.length=0)
	cs.sfw_dialog.me.alert("No transaction in the list: nothing to export.")
	return
End if
$mapping:=New collection(\
	New object("header"; "Type"; "field"; "kind"; "footerOperation"; ""); \
	New object("header"; "Num"; "field"; "number"; "footerOperation"; ""); \
	New object("header"; "Date"; "field"; "date"; "footerOperation"; ""); \
	New object("header"; "Due"; "field"; "due"; "footerOperation"; ""); \
	New object("header"; "Customer"; "field"; "customer"; "footerOperation"; ""); \
	New object("header"; "PO / Reference"; "field"; "reference"; "footerOperation"; ""); \
	New object("header"; "Amount"; "field"; "amount"; "footerOperation"; "sum"); \
	New object("header"; "Open balance"; "field"; "open"; "footerOperation"; "sum"); \
	New object("header"; "Status"; "field"; "status"; "footerOperation"; ""); \
	New object("header"; "Days late"; "field"; "daysLate"; "footerOperation"; ""))
$title:=(String(Form.sfw.entry.ident)="receivedTransactions") ? "Received transactions" : "Sales transactions"
$name:=Replace string($title; " "; "")+"_"+Replace string(String(Current date; ISO date); "-"; "_")
$name:=Substring($name; 1; 31)
$offscreen:=cs.ExcelDataExporter.new(\
	Folder(fk resources folder).file("excelTemplates/excelExportTemplate.xlsx").platformPath; \
	$mapping; $rows; $name; \
	Get 4D folder(Current resources folder)+"exportedData"+Folder separator+"Accounting"; \
	$title+" on "+String(Current date); $title; False)
VP Run offscreen area($offscreen)
