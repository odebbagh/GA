Class extends Entity

	// Legacy [CHART_OF_AC]FullAccountName turned out to hold the account CODE, not a
	// name - it is identical to GLAC on all 404 rows, and the readable part lives in
	// Description. So neither column on its own is usable as a picker label, and this
	// builds the one people actually recognise: "1036-0 - INVENTORIES".
Function get label()->$label : Text
	var $description : Text
	$label:=String:C10(This:C1470.glac)
	$description:=String:C10(This:C1470.description)
	If ($description#"")
		$label:=($label="") ? $description : $label+" - "+$description
	End if

local Function get nameInWindowTitle()->$nameInWindowTitle : Text
	$nameInWindowTitle:=This:C1470.label

	// Asset, Liability, Equity, Income or Expense (ga_ledger)
local Function get familyName()->$name : Text
	$name:=cs:C1710.ga_ledger.me.familyName(This:C1470.accountTypeCode)

	// the balance at the end of today, on the account's normal side (ga_ledger.accountBalance)
local Function get balanceToday()->$balance : Real
	$balance:=cs:C1710.ga_ledger.me.accountBalance(This:C1470; Current date:C33; "")

local Function get defaultKeyLabel()->$label : Text
	$label:=(This:C1470.defaultKey="") ? "" : cs:C1710.ga_ledger.me.defaultKeyLabel(This:C1470.defaultKey)

	// a plain explanation of what the account is, for the panel
local Function get familyHelp()->$help : Text
	Case of
		: (This:C1470.accountTypeCode=1)
			$help:="Asset: something the company owns or will receive. Grows with a debit. Its balance adds up since the start."
		: (This:C1470.accountTypeCode=2)
			$help:="Liability: something the company owes. Grows with a credit. Its balance adds up since the start."
		: (This:C1470.accountTypeCode=4)
			$help:="Equity: what belongs to the owners. Grows with a credit. Its balance adds up since the start."
		: (This:C1470.accountTypeCode=8)
			$help:="Income: money earned by the work. Grows with a credit. Starts again at 0 each fiscal year (the profit goes to retained earnings)."
		: (This:C1470.accountTypeCode=16)
			$help:="Expense: money spent to run the business. Grows with a debit. Starts again at 0 each fiscal year."
		Else
			$help:="Choose a type: it decides the family of the account."
	End case

	// used by a journal line or a buy order (line): then it can only be made inactive
Function isUsed()->$used : Boolean
	$used:=(ds:C1482.JournalLine.query("UUID_GLAccount = :1"; This:C1470.UUID).length>0)
	$used:=$used || (ds:C1482.BuyingOrderLine.query("UUID_GLAccount = :1"; This:C1470.UUID).length>0)
	$used:=$used || (ds:C1482.BuyingOrder.query("UUID_GLAccount = :1"; This:C1470.UUID).length>0)


	// MARK: - sfw callbacks

local Function loadAfterCreation()
	var $detail : cs:C1710.GLDetailTypeEntity
	This:C1470.accountType:="Expense"
	This:C1470.accountTypeCode:=16
	This:C1470.UUID_Division:="0"*32
	This:C1470.defaultKey:=""
	This:C1470.removed:=False:C215
	This:C1470.buyItemType:="consumable"
	This:C1470.allowsConsumable:=True:C214
	This:C1470.subAccount:=False:C215
	This:C1470.parentAccountName:=""
	$detail:=ds:C1482.GLDetailType.defaultOf(This:C1470.accountType)
	This:C1470.UUID_GLDetailType:=($detail=Null:C1517) ? "0"*32 : $detail.UUID

local Function beforeSaveCreation()
	This:C1470.syncDerived()

local Function beforeSave()
	var $stored : cs:C1710.GLAccountEntity
	$stored:=ds:C1482.GLAccount.get(This:C1470.UUID)  // the account as it is stored, before this save
	This:C1470.syncDerived()
	If ($stored#Null:C1517)
		This:C1470._followParentChanges($stored.glac; $stored.fullAccountName)
	End if

local Function isDeletable()->$isDeletable : Boolean
	$isDeletable:=Not:C34(This:C1470.isUsed()) && (This:C1470.subAccounts().length=0)

	// What follows from the other fields, set before every save (panel callbacks) and by the
	// services and imports that save accounts themselves (a plain .save() runs no callback):
	// - the family follows the type;
	// - the type detail belongs to the type (else the type's default, ga_ledger.detailTypes);
	// - a sub-account has a parent account (parentAccountName is the parent's number, glac);
	//   fullAccountName is the path "parent:child" (QuickBooks' "full name"), which sorts each
	//   sub-account under its parent in the list; subLevel is its depth (0 for a main account).
Function syncDerived()
	var $detail : cs:C1710.GLDetailTypeEntity

	This:C1470.accountTypeCode:=cs:C1710.ga_ledger.me.typeCode(This:C1470.accountType)
	If (cs:C1710.sfw_string.me.isAnEmptyUUID(This:C1470.UUID_Division))
		This:C1470.UUID_Division:="0"*32
	End if

	$detail:=This:C1470.detailType
	If ($detail=Null:C1517) || ($detail.accountType#This:C1470.accountType)
		$detail:=ds:C1482.GLDetailType.defaultOf(This:C1470.accountType)
		This:C1470.UUID_GLDetailType:=($detail=Null:C1517) ? "0"*32 : $detail.UUID
	End if

	If (Not:C34(This:C1470.subAccount)) || (This:C1470.parentAccountName="") || (This:C1470.parentAccountName=This:C1470.glac)
		This:C1470.subAccount:=False:C215
		This:C1470.parentAccountName:=""
	End if
	This:C1470.fullAccountName:=This:C1470.hierarchyName()
	This:C1470.subLevel:=Split string:C1554(This:C1470.fullAccountName; ":").length-1

	// "4001-0:Sales10GA": the numbers of the parents, then this one (a parent not found ends the path)
Function hierarchyName()->$name : Text
	var $glac : Text
	var $parent : cs:C1710.GLAccountEntity
	var $guard : Integer

	$name:=This:C1470.glac
	$glac:=This:C1470.subAccount ? This:C1470.parentAccountName : ""
	While ($glac#"") && ($guard<10)  // 10: protects against a loop of parents
		$name:=$glac+":"+$name
		$parent:=ds:C1482.GLAccount.query("glac = :1"; $glac).first()
		$glac:=(($parent=Null:C1517) || Not:C34($parent.subAccount)) ? "" : $parent.parentAccountName
		$guard+=1
	End while

	// the parent account (Null for a main account)
Function get parentAccount()->$parent : cs:C1710.GLAccountEntity
	If (This:C1470.subAccount) && (This:C1470.parentAccountName#"")
		$parent:=ds:C1482.GLAccount.query("glac = :1"; This:C1470.parentAccountName).first()
	End if

	// the accounts directly under this one
Function subAccounts()->$children : cs:C1710.GLAccountSelection
	$children:=ds:C1482.GLAccount.query("subAccount = :1 AND parentAccountName = :2 AND UUID # :3"; True:C214; This:C1470.glac; This:C1470.UUID)

	// the name indented by its depth, for the Name column of the list (sub-accounts under their parent)
local Function get nameInList()->$name : Text
	$name:=(" "*(4*This:C1470.subLevel))+This:C1470.description

	// the parent's number, for the list
local Function get parentGlac()->$glac : Text
	$glac:=This:C1470.subAccount ? This:C1470.parentAccountName : ""

	// the type detail's name, for the list and the print
local Function get detailTypeName()->$name : Text
	$name:=(This:C1470.detailType=Null:C1517) ? "" : This:C1470.detailType.name

	// When this account's number or place changes, its sub-accounts follow: they keep pointing to
	// it (parentAccountName) and their path starts with its new path. Saved inside the panel
	// transaction: Cancel puts them back.
Function _followParentChanges($oldGlac : Text; $oldFullName : Text)
	var $child : cs:C1710.GLAccountEntity
	If ($oldGlac#"") && ($oldGlac#This:C1470.glac)
		For each ($child; ds:C1482.GLAccount.query("subAccount = :1 AND parentAccountName = :2 AND UUID # :3"; True:C214; $oldGlac; This:C1470.UUID))
			$child.parentAccountName:=This:C1470.glac
			$child.save()
		End for each
	End if
	If ($oldFullName#"") && ($oldFullName#This:C1470.fullAccountName)
		For each ($child; ds:C1482.GLAccount.query("fullAccountName = :1 AND UUID # :2"; $oldFullName+":@"; This:C1470.UUID))
			$child.fullAccountName:=This:C1470.fullAccountName+Substring:C12($child.fullAccountName; Length:C16($oldFullName)+1)
			$child.subLevel:=Split string:C1554($child.fullAccountName; ":").length-1
			$child.save()
		End for each
	End if
