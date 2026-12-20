//%attributes = {}
// _import_supplierTerms($options)
// Phase 2: the payment terms of the suppliers in legacy ([Suppliers] Discount %, DDays, NetDays),
// as the supplier's payment term here (Supplier.UUID_PaymentTerm, the "Payment terms..." action of
// Buying > Suppliers). A new bill takes them when its buy order has no terms of its own
// (ga_bills.setTerms). Reads Project/imports/supplierTerms_export.json (legacy
// _export_supplierTerms, called by _export_accounting).
// For someone new to accounting: "2% 10 Net 30" means the bill is due 30 days after its date, and
// 2% may be kept if it is paid within 10 days.
// Suppliers are matched by name (as _import_buyOrders does), else by code. A term with the same
// days and discount is reused, else created. Suppliers with no terms in legacy are left alone.
// Re-runnable. Step of _import_accounting / _import_all. $options (optional): {unattended: True}.
#DECLARE($options : Object)

var $file : 4D.File
var $rows; $problems; $report : Collection
var $row; $save : Object
var $supplier; $s : cs.SupplierEntity
var $term : cs.PaymentTermEntity
var $byName : Object
var $net; $days; $set; $noSupplier : Integer
var $percent : Real
var $text : Text

$file:=Folder(fk database folder).folder("Project/imports").file("supplierTerms_export.json")
If (Not($file.exists))
	_import_notify($options; "Import file not found: "+$file.platformPath+"\r\rRun _export_supplierTerms (or _export_accounting) in the legacy application and copy the file here.")
	return
End if
$rows:=JSON Parse($file.getText())
$problems:=[]
$byName:={}
For each ($s; ds.Supplier.all())
	$byName[_import_foldName($s.name)]:=$s.UUID
	If (String($s.code)#"")
		$byName["code:"+Lowercase($s.code)]:=$s.UUID
	End if
End for each
ds.PaymentTerm.seed()

ds.startTransaction()
For each ($row; $rows)
	$net:=Num($row.NetDays)
	$percent:=Round(Num($row.Discount); 2)
	$days:=Num($row.DDays)
	If ($net=0) && ($percent=0)
		continue
	End if
	$supplier:=Null
	Case of
		: ($byName[_import_foldName(String($row.Supplier))]#Null)
			$supplier:=ds.Supplier.get($byName[_import_foldName(String($row.Supplier))])
		: (String($row.code)#"") && ($byName["code:"+Lowercase(String($row.code))]#Null)
			$supplier:=ds.Supplier.get($byName["code:"+Lowercase(String($row.code))])
	End case
	If ($supplier=Null)
		$noSupplier+=1
		$problems.push("\""+String($row.Supplier)+"\" ("+String($row.code)+") not found")
		continue
	End if
	If ($net=0)
		$net:=30
	End if
	If ($percent=0)
		$days:=0
	End if
	$term:=ds.PaymentTerm.query("netDays = :1 AND discountPercent = :2 AND discountDays = :3"; $net; $percent; $days).first()
	If ($term=Null)
		$term:=ds.PaymentTerm.new()
		$term.netDays:=$net
		$term.discountPercent:=$percent
		$term.discountDays:=$days
		$term.name:=(($percent>0) ? String($percent)+"% "+String($days)+" " : "")+"Net "+String($net)
		$term.code:=Uppercase(Replace string(Replace string($term.name; " "; ""); "%"; "P"))
		$term.active:=True
		$term.isDefault:=False
		$term.moreData:={createdBy: "_import_supplierTerms"}
		$term.save()
	End if
	$supplier.UUID_PaymentTerm:=$term.UUID
	$save:=$supplier.save()
	If ($save.success)
		$set+=1
	Else
		$problems.push($supplier.name+": not saved ("+String($save.statusText)+")")
	End if
End for each
ds.validateTransaction()

$report:=[]
$report.push("SUPPLIER PAYMENT TERMS - "+String(Current date)+" "+String(Current time; HH MM))
$report.push("Legacy suppliers: "+String($rows.length)+" - terms set: "+String($set)+" - not found here: "+String($noSupplier))
If ($problems.length>0)
	$report.push("")
	$report.push("TO CHECK")
	For each ($text; $problems)
		$report.push("  "+$text)
	End for each
End if
$file.parent.file("supplier_terms.txt").setText($report.join("\r\n"))
_import_notify($options; $report[1]+"\rReport: Project/imports/supplier_terms.txt")
