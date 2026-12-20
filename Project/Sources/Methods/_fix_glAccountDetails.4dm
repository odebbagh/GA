//%attributes = {}
// _fix_glAccountDetails
// One-time setup of the chart of accounts additions (Dec 2026, Documentation/accounting_type_details.md):
// - creates the type details (GLDetailType, from ga_ledger.detailTypes);
// - gives each account without a detail (or with a detail of another type) the detail found from
//   words in its name, else its type's default (ga_ledger.guessDetailName). The legacy app has no
//   type detail, so there is nothing to import. A detail someone already chose is kept;
// - recomputes the sub-account path fullAccountName "parent:child" and subLevel (syncDerived),
//   which put each sub-account under its parent in the list.
// Asks first: "Report only" changes nothing and writes Project/imports/glaccount_details_fix.txt
// (one line per account: number, type, detail, path); "Apply" does the same and saves.
// $options (optional): {apply: True; unattended: True} - no question, no message (_import_glAccounts).
// Safe to run again.
#DECLARE($options : Object)->$report : Text

var $apply; $unattended; $changed : Boolean
var $account : cs:C1710.GLAccountEntity
var $detail : cs:C1710.GLDetailTypeEntity
var $lines; $failed : Collection
var $before : Text
var $info : Object
var $created; $set; $paths : Integer

$unattended:=($options#Null:C1517) && Bool:C1537($options.unattended)
If ($unattended)
	$apply:=Bool:C1537($options.apply)
Else
	$apply:=cs:C1710.sfw_dialog.me.confirm("Give the accounts their type detail?\r\r"+\
		"Report only: writes Project/imports/glaccount_details_fix.txt and changes nothing.\r"+\
		"Apply: does the same and saves the accounts (a detail already chosen is kept)."; "Apply"; "Report only")
End if

If ($apply)
	$created:=ds:C1482.GLDetailType.ensureList()
End if

$lines:=New collection:C1472
$failed:=New collection:C1472
For each ($account; ds:C1482.GLAccount.all().orderBy("glac asc"))
	$changed:=False:C215
	$detail:=$account.detailType
	If ($detail=Null:C1517) || ($detail.accountType#$account.accountType)
		$detail:=ds:C1482.GLDetailType.find($account.accountType; cs:C1710.ga_ledger.me.guessDetailName($account.accountType; $account.description))
		$set+=1
		$changed:=True:C214
		If ($detail#Null:C1517)
			$account.UUID_GLDetailType:=$detail.UUID
		End if
	End if
	$before:=$account.fullAccountName+"/"+String:C10($account.subLevel)
	$account.fullAccountName:=$account.hierarchyName()
	$account.subLevel:=Split string:C1554($account.fullAccountName; ":").length-1
	If ($before#($account.fullAccountName+"/"+String:C10($account.subLevel)))
		$paths+=1
		$changed:=True:C214
	End if
	$lines.push($account.glac+"\t"+$account.accountType+"\t"+(($detail=Null:C1517) ? cs:C1710.ga_ledger.me.guessDetailName($account.accountType; $account.description)+" (list not created yet)" : $detail.name)+"\t"+$account.fullAccountName+"\t"+$account.description)
	If ($apply) && ($changed)
		$account.syncDerived()
		$info:=$account.save()
		If (Not:C34($info.success))
			$failed.push($account.glac+" ("+String:C10($info.statusText)+")")
		End if
	End if
End for each

$report:="Type details "+($apply ? "" : "(report only) ")+"- details created: "+String:C10($created)+" | accounts given a detail: "+String:C10($set)+" | sub-account paths updated: "+String:C10($paths)+" | failed: "+String:C10($failed.length)
$lines.unshift("")
$lines.unshift("Number\tType\tType detail\tPath\tName")
$lines.unshift("Failed: "+$failed.join(", "))
$lines.unshift($report)
$lines.unshift("GL account details fix - "+String:C10(Current date:C33)+" "+String:C10(Current time:C178)+" - "+($apply ? "APPLIED" : "report only"))
Folder:C1567(fk database folder:K87:14).folder("Project/imports").file("glaccount_details_fix.txt").setText($lines.join("\r\n"))
If (Not:C34($unattended))
	cs:C1710.sfw_dialog.me.info($report+"\rDetails in Project/imports/glaccount_details_fix.txt")
End if
