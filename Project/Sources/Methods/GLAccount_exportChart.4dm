//%attributes = {}
// GLAccount_exportChart: list action "Export to Excel..." of Chart of Accounts.
// The accounts of the list as it is shown (its view and filters), sub-accounts indented under
// their parent, in an Excel file (ExcelDataExporter, Resources/exportedData/Accounting), which
// then opens: number, name, type, type detail, parent, balance today, active or inactive.

var $rows; $mapping : Collection
var $name : Text
var $offscreen : Object

$rows:=ds.GLAccount.chartRows(Form.sfw.lb_items)
If ($rows.length=0)
	cs.sfw_dialog.me.alert("No account in the list: nothing to export.")
	return
End if
$mapping:=New collection(\
	New object("header"; "Number"; "field"; "glac"; "footerOperation"; ""); \
	New object("header"; "Name"; "field"; "name"; "footerOperation"; ""); \
	New object("header"; "Type"; "field"; "accountType"; "footerOperation"; ""); \
	New object("header"; "Type detail"; "field"; "detail"; "footerOperation"; ""); \
	New object("header"; "Parent"; "field"; "parent"; "footerOperation"; ""); \
	New object("header"; "Balance"; "field"; "balance"; "footerOperation"; ""); \
	New object("header"; "Status"; "field"; "status"; "footerOperation"; ""))
$name:="ChartOfAccounts_"+Replace string(String(Current date; ISO date); "-"; "_")
$name:=Substring($name; 1; 26)
$offscreen:=cs.ExcelDataExporter.new(\
	Folder(fk resources folder).file("excelTemplates/excelExportTemplate.xlsx").platformPath; \
	$mapping; $rows; $name; \
	Get 4D folder(Current resources folder)+"exportedData"+Folder separator+"Accounting"; \
	"Chart of accounts on "+String(Current date); "Chart of accounts"; False)
VP Run offscreen area($offscreen)
