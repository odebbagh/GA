//%attributes = {}
// SupplierTransaction_aging: list action "Payables aging report..." of Expense Transactions /
// Payables. Asks the date (as of), itemized or summary (the window of the A/R aging, mode
// "apAging"), then prints it (Windows print dialog: a printer, or "Microsoft Print to PDF") or
// exports it to Excel. Every supplier; see ga_apReports.

var $ask; $doc; $offscreen : Object
var $items; $rows; $mapping : Collection
var $name; $title : Text

$ask:=cs.ga_arReportDialog.me.ask("apAging"; "")
If ($ask.action="")
	return
End if
$items:=cs.ga_apReports.me.openItems($ask.asOf; "")
If ($items.length=0)
	cs.sfw_dialog.me.alert("Nothing was owed to suppliers on "+String($ask.asOf)+".")
	return
End if
Case of
	: ($ask.action="print")
		$doc:=cs.ga_apReports.me.agingDocument($items; $ask.asOf; $ask.summary)
		PRINT SETTINGS(2)
		If (OK=1)
			WP PRINT($doc; *)
		End if
	: ($ask.action="excel")
		$rows:=cs.ga_apReports.me.agingRows($items; $ask.summary)
		$mapping:=New collection(New object("header"; "Supplier"; "field"; "supplier"; "footerOperation"; ""))
		If (Not($ask.summary))
			$mapping.push(New object("header"; "Type"; "field"; "kind"; "footerOperation"; ""))
			$mapping.push(New object("header"; "Num"; "field"; "number"; "footerOperation"; ""))
			$mapping.push(New object("header"; "Date"; "field"; "date"; "footerOperation"; ""))
			$mapping.push(New object("header"; "Due"; "field"; "due"; "footerOperation"; ""))
			$mapping.push(New object("header"; "Reference"; "field"; "reference"; "footerOperation"; ""))
			$mapping.push(New object("header"; "Days late"; "field"; "daysLate"; "footerOperation"; ""))
		End if
		$mapping.push(New object("header"; "Current"; "field"; "b0"; "footerOperation"; "sum"))
		$mapping.push(New object("header"; "1-30"; "field"; "b1"; "footerOperation"; "sum"))
		$mapping.push(New object("header"; "31-60"; "field"; "b2"; "footerOperation"; "sum"))
		$mapping.push(New object("header"; "61-90"; "field"; "b3"; "footerOperation"; "sum"))
		$mapping.push(New object("header"; "Over 90"; "field"; "b4"; "footerOperation"; "sum"))
		$mapping.push(New object("header"; "Total"; "field"; "total"; "footerOperation"; "sum"))
		$title:="A/P aging "+($ask.summary ? "summary" : "detail")+" as of "+String($ask.asOf)
		$name:="APAging_"+Replace string(Substring(String($ask.asOf; ISO date); 1; 10); "-"; "_")
		$offscreen:=cs.ExcelDataExporter.new(\
			Folder(fk resources folder).file("excelTemplates/excelExportTemplate.xlsx").platformPath; \
			$mapping; $rows; $name; \
			Get 4D folder(Current resources folder)+"exportedData"+Folder separator+"Accounting"; \
			$title; "A/P aging"; False)
		VP Run offscreen area($offscreen)
End case
