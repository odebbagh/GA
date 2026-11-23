//%attributes = {}
// _import_bankDeposits($options)
// Phase 1c (bank deposits): what the new deposits need from legacy. Reads
// Project/imports/bankDeposits_export.json (legacy _export_bankDeposits).
//
// For someone new to accounting: here a payment received first waits in Undeposited funds (the
// checks in the office) and a deposit takes it to the bank. Legacy has no such waiting step: a
// payment and its deposit slip are made together, so at the start date every payment received
// is already in a bank, inside the opening balances. Nothing has to come over as "waiting".
// What this step does:
// - Deposit numbers: the counter "BankDeposit" is moved past the last legacy slip number, so the
//   bank sees the slip numbers go on (legacy slip 18452, then deposit 18453 here).
// - Slips never posted in legacy (money recorded but the slip not finished): listed in the report
//   under TO CHECK, NOT imported. Each one must be looked at in legacy: if its checks never went
//   to the bank, record them here with Receive payment (Undeposited funds) and a deposit.
// - Deposits in transit (posted in legacy, not yet cleared by the bank at the start date): kept
//   on the bank's GL account, moreData.bank.depositsInTransit {count; total; oldest; periodEnd},
//   for the bank reconciliation (Phase 4). No journal entry (already in the opening balances).
// Report: Project/imports/bank_deposits.txt. Re-runnable. Step of _import_accounting /
// _import_all, after _import_bankAccounts. $options (optional): {unattended: True}.
#DECLARE($options : Object)

var $file : 4D.File
var $data; $slip; $item; $row; $save : Object
var $report; $problems : Collection
var $counter : cs.sfw_CounterEntity
var $account : cs.GLAccountEntity
var $last; $before : Integer
var $line : Text

$file:=Folder(fk database folder).folder("Project/imports").file("bankDeposits_export.json")
If (Not($file.exists))
	_import_notify($options; "Import file not found: "+$file.platformPath+"\r\rRun _export_bankDeposits (or _export_accounting) in the legacy application and copy the file here.")
	return
End if
$data:=JSON Parse($file.getText())
$problems:=[]
$report:=[]

// the deposit numbers go on from the last legacy slip
$last:=Num($data.lastSlipNumber)
$counter:=ds.sfw_Counter.query("ident = :1"; "BankDeposit").first()
$before:=($counter=Null) ? 0 : $counter.currentValue
If ($before<$last)
	If ($counter=Null)
		$counter:=ds.sfw_Counter.new()
		$counter.ident:="BankDeposit"
	End if
	$counter.currentValue:=$last
	$save:=$counter.save()
	If (Not($save.success))
		$problems.push("The deposit counter could not be saved: "+String($save.statusText))
	End if
End if

// deposits in transit, on the bank's GL account (matched by the bank account number)
For each ($row; ($data.inTransit=Null) ? [] : $data.inTransit)
	$account:=ds.GLAccount.query("moreData.bank.accountNumber = :1"; String($row.account)).first()
	If ($account=Null)
		$problems.push("Deposits in transit on legacy bank account \""+String($row.account)+"\" ("+String(Num($row.count))+", "+String(Num($row.total); "###,###,##0.00")+"): no GL account has this bank account number (run _import_bankAccounts first)")
		continue
	End if
	$account.moreData.bank.depositsInTransit:={\
		count: Num($row.count); \
		total: Num($row.total); \
		oldest: String($row.oldest); \
		periodEnd: String($data.periodEnd); \
		importedAt: cs.sfw_stmp.me.now()}
	$save:=$account.save()
	$report.push("  "+$account.label+": "+String(Num($row.count))+" deposit(s) in transit, "+String(Num($row.total); "###,###,##0.00")+" (oldest "+String($row.oldest)+")")
End for each

// slips never posted: to check by hand
For each ($slip; ($data.unposted=Null) ? [] : $data.unposted)
	$line:="Legacy slip #"+String($slip.slipNumber)+" of "+String($slip.date)+", account "+String($slip.account)+", total "+String(Num($slip.total); "###,###,##0.00")+" - never posted:"
	For each ($item; $slip.items)
		$line+="\r\n      "+Choose(Num($item.invoice)>0; "invoice "+String($item.invoice); "no invoice")+" - "+String($item.customer)+" - "+String(Num($item.amount); "###,###,##0.00")+(String($item.memo)="" ? "" : " - "+String($item.memo))
	End for each
	$problems.push($line)
End for each

$report.insert(0; "BANK DEPOSITS - "+String(Current date)+" "+String(Current time; HH MM))
$report.insert(1; "File: "+$file.platformPath+" - legacy at the end of "+String($data.periodEnd))
$report.insert(2; "Last legacy slip #"+String($last)+" - deposit counter "+String($before)+" -> "+String(Num(($counter=Null) ? 0 : $counter.currentValue))+" (next deposit #"+String(Num(($counter=Null) ? 0 : $counter.currentValue)+1)+")")
$report.insert(3; "Slips never posted in legacy: "+String(($data.unposted=Null) ? 0 : $data.unposted.length)+" ("+String(Num($data.unpostedTotal); "###,###,##0.00")+") - not imported, see TO CHECK")
$report.insert(4; "Deposits in transit (not cleared by the bank yet): "+String(Num($data.inTransitTotal); "###,###,##0.00"))
If ($problems.length>0)
	$report.push("")
	$report.push("TO CHECK")
	For each ($line; $problems)
		$report.push("  "+$line)
	End for each
End if
$file.parent.file("bank_deposits.txt").setText($report.join("\r\n"))
_import_notify($options; $report.slice(2; 5).join("\r")+"\rReport: Project/imports/bank_deposits.txt")
