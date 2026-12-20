// GLDetailType: the type details of the chart of accounts, a finer label inside each account
// type (Bank -> Checking / Savings, Fixed Asset -> Machinery & Equipment / Accumulated
// Depreciation...). The list itself is ga_ledger.detailTypes(); the records exist so the chart
// of accounts list can filter on them (sfw filters need a linked dataclass) and so that a detail
// can later be added without a code change. levelID is the order of the list.
Class extends DataClass

	// creates the details of ga_ledger.detailTypes() that are missing and puts the list in order;
	// returns how many were created. Safe to run again (GLAccount entry, _fix_glAccountDetails).
Function ensureList()->$created : Integer
	var $detail : Object
	var $eDetail : cs:C1710.GLDetailTypeEntity
	var $level : Integer
	var $isNew : Boolean

	For each ($detail; cs:C1710.ga_ledger.me.detailTypes())
		$level+=1
		$eDetail:=This:C1470.query("accountType = :1 AND name = :2"; $detail.accountType; $detail.name).first()
		$isNew:=($eDetail=Null:C1517)
		If ($isNew)
			$eDetail:=This:C1470.new()
			$eDetail.accountType:=$detail.accountType
			$eDetail.name:=$detail.name
			$eDetail.moreData:=New object:C1471
			$created+=1
		End if
		If ($isNew) || ($eDetail.levelID#$level)
			$eDetail.levelID:=$level
			$eDetail.save()
		End if
	End for each

	// the details of a type, in the order of the list
Function ofType($accountType : Text)->$details : cs:C1710.GLDetailTypeSelection
	$details:=This:C1470.query("accountType = :1"; $accountType).orderBy("levelID asc")

	// one detail of a type by its name (Null if there is none)
Function find($accountType : Text; $name : Text)->$eDetail : cs:C1710.GLDetailTypeEntity
	$eDetail:=This:C1470.query("accountType = :1 AND name = :2"; $accountType; $name).first()

	// the default detail of a type: the first of its list
Function defaultOf($accountType : Text)->$eDetail : cs:C1710.GLDetailTypeEntity
	If (This:C1470.getCount()=0)
		This:C1470.ensureList()
	End if
	$eDetail:=This:C1470.ofType($accountType).first()
