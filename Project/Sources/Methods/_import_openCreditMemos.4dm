//%attributes = {}
// _import_openCreditMemos($options)
// Phase 1d: the credit memo credits still open in legacy at the start date, as credit memos of
// the new application, so they can be applied to invoices (Credit memos > Apply the credit left).
// Reads Project/imports/creditMemoCredits_export.json (legacy _export_creditMemoCredits: the
// "orphan" CM receivables - what was left of a credit memo whose invoice was no longer open).
//
// For someone new to accounting: a credit memo lowers what a customer owes (Accounts receivable).
// The opening entry already has these credits inside the A/R total. The credits still attached
// to an open invoice came over with that invoice (its open balance is legacy's NetDue, credit
// already taken off). Only the credits with no open invoice are missing: this import brings them,
// one CreditMemo each, and writes nothing to the books (counting them again would double them).
//
// Each credit becomes, or updates, a CreditMemo: isLegacy (read-only, "From legacy"), status
// Posted, dated the legacy date, cmTotal = the credit, moreData.legacyCredit.openBalance = the
// credit (what can still be applied), number = the legacy CM number when it is free, else a new
// one. A credit imported before and no longer in the file gets openBalance 0 (used in legacy
// since). Credits of a customer not found are reported, not imported.
// Report: Project/imports/open_credit_memos.txt. Re-runnable. Step of _import_accounting /
// _import_all, after _import_openReceivables. $options (optional): {unattended: True}.
#DECLARE($options : Object)

var $file : 4D.File
var $data; $row; $save : Object
var $rows; $report; $problems; $seen : Collection
var $memo : cs.CreditMemoEntity
var $customer : cs.CustomerEntity
var $division : cs.DivisionEntity
var $date; $periodEnd : Date
var $key; $line : Text
var $created; $updated; $closed; $skipped : Integer
var $total : Real

$file:=Folder(fk database folder).folder("Project/imports").file("creditMemoCredits_export.json")
If (Not($file.exists))
	_import_notify($options; "Import file not found: "+$file.platformPath+"\r\rRun _export_creditMemoCredits (or _export_accounting) in the legacy application and copy the file here.")
	return
End if
$data:=JSON Parse($file.getText())
$periodEnd:=Date(Substring(String($data.periodEnd); 1; 10))
$rows:=($data.credits=Null) ? [] : $data.credits
$problems:=[]
$seen:=[]

ds.startTransaction()
For each ($row; $rows)
	$customer:=_import_openReceivablesCust({Customer: String($row.customer); custid: String($row.custid)})
	If ($customer=Null)
		$skipped+=1
		$problems.push("Credit of "+String(Num($row.credit); "###,###,##0.00")+" (invoice "+String($row.invoice)+"): customer \""+String($row.customer)+"\" not found - not imported")
		continue
	End if
	If (Num($row.credit)<=0)
		$skipped+=1
		$problems.push($customer.name+": CM row of invoice "+String($row.invoice)+" is "+String(-Num($row.credit); "###,###,##0.00")+" owed, not a credit - not imported, check it in legacy")
		continue
	End if

	$key:=(String($row.uniqueID)#"") ? String($row.uniqueID) : (String($row.custid)+"|"+String($row.invoice)+"|"+String($row.date)+"|"+String($row.credit))
	$memo:=ds.CreditMemo.query("isLegacy = :1 AND moreData.legacyCredit.key = :2"; True; $key).first()
	If ($memo=Null)
		$memo:=ds.CreditMemo.new()
		$memo.loadAfterCreation()
		If (Num($row.cmNum)#0) && (ds.CreditMemo.query("cmNum = :1"; Num($row.cmNum)).length=0)
			$memo.cmNum:=Num($row.cmNum)
		Else
			$memo.cmNum:=cs.ga_creditMemos.me.nextNumber()
		End if
		$created+=1
	Else
		$updated+=1
	End if
	$date:=Date(String($row.date))
	$division:=ds.Division.query("name = :1"; String($row.division)).first()
	$memo.UUID_Customer:=$customer.UUID
	$memo.UUID_Division:=($division=Null) ? ("0"*32) : $division.UUID
	$memo.creditMemoDate:=($date=!00-00-00!) ? $periodEnd : $date
	$memo.reason:=(String($row.reason)#"") ? String($row.reason) : "Credit left in legacy"
	$memo.description:="Legacy CM"+((Num($row.cmNum)=0) ? "" : " #"+String($row.cmNum))+" on invoice "+String($row.invoice)
	$memo.cmTotal:=Round(Num($row.credit); 2)
	$memo.salesTax:=0
	$memo.postedTotal:=0
	$memo.status:="Posted"
	$memo.isLegacy:=True
	$memo.postedStmp:=cs.sfw_stmp.me.now()
	$memo.enteredBy:="legacy"
	$memo.moreData:=$memo.moreData || {}
	$memo.moreData.legacyCredit:={\
		key: $key; \
		openBalance: Round(Num($row.credit); 2); \
		cmNum: Num($row.cmNum); \
		invoice: Num($row.invoice); \
		custid: String($row.custid); \
		customer: String($row.customer); \
		division: String($row.division); \
		currency: String($row.currency); \
		date: String($row.date); \
		memo: String($row.memo); \
		periodEnd: String($data.periodEnd); \
		importedAt: cs.sfw_stmp.me.now()}
	$save:=$memo.save()
	If (Not($save.success))
		$problems.push($customer.name+": the credit could not be saved: "+String($save.statusText))
		continue
	End if
	$seen.push($memo.UUID)
	$total+=$memo.moreData.legacyCredit.openBalance
End for each

// imported before, no longer in the file: used in legacy since
For each ($memo; ds.CreditMemo.query("isLegacy = :1 AND moreData.legacyCredit.openBalance # :2"; True; 0))
	If ($seen.indexOf($memo.UUID)=-1)
		$memo.moreData.legacyCredit.openBalance:=0
		$memo.moreData.legacyCredit.closedByImportAt:=cs.sfw_stmp.me.now()
		$memo.save()
		$closed+=1
	End if
End for each
ds.validateTransaction()

$report:=[]
$report.push("CREDIT MEMO CREDITS (legacy credit memos with credit left, no open invoice) - "+String(Current date)+" "+String(Current time; HH MM))
$report.push("File: "+$file.platformPath+" - credits at the end of "+String($periodEnd))
$report.push("Credits: "+String($created+$updated)+" ("+String($created)+" created, "+String($updated)+" updated) - not imported: "+String($skipped)+" - no longer open: "+String($closed))
$report.push("Total imported: "+String($total; "###,###,##0.00")+" - in the export: "+String(Num($data.total); "###,###,##0.00")+" (inside the Accounts receivable total of the opening entry)")
If ($data.afterPeriodEnd#Null) && ($data.afterPeriodEnd.length>0)
	$report.push("Left out, dated after "+String($periodEnd)+": "+String($data.afterPeriodEnd.length)+" (not in the opening balance: enter them here as new credit memos)")
End if
$report.push("")
$report.push("PER CUSTOMER")
For each ($memo; ds.CreditMemo.query("isLegacy = :1 AND moreData.legacyCredit.openBalance # :2"; True; 0).orderBy("customer.name asc"))
	$report.push("  "+Substring($memo.customer.name+(" "*45); 1; 45)+"#"+String($memo.cmNum)+"  "+String($memo.moreData.legacyCredit.openBalance; "###,###,##0.00"))
End for each
If ($problems.length>0)
	$report.push("")
	$report.push("TO CHECK")
	For each ($line; $problems)
		$report.push("  "+$line)
	End for each
End if
$file.parent.file("open_credit_memos.txt").setText($report.join("\r\n"))
_import_notify($options; $report.slice(2; 4).join("\r")+"\rReport: Project/imports/open_credit_memos.txt")
