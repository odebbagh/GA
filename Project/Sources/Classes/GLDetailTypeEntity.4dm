Class extends Entity

	// "Fixed Asset: Machinery & Equipment", the item of the filter menu of the chart of accounts
	// list ("&" doubled: a Windows menu would hide it)
Function get label()->$label : Text
	$label:=cs:C1710.ga_ledger.me.menuText(This:C1470.accountType+": "+This:C1470.name)
