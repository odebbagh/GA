// BankTransferEntity: see BankTransfer and ga_banking. Saved = posted: afterCreation / afterSave
// write the journal entry inside the sfw transaction (Cancel puts everything back).
Class extends Entity

local Function get transferDate()->$date : Date
	$date:=(This.transferStmp=0) ? !00-00-00! : cs.sfw_stmp.me.getDate(This.transferStmp)

local Function set transferDate($date : Date)
	This.transferStmp:=($date=!00-00-00!) ? 0 : cs.sfw_stmp.me.build($date; ?00:00:00?)

local Function get stateText()->$text : Text
	Case of
		: (This.status="Void")
			$text:="Void"
		: (This.status="Posted")
			$text:="Posted"
		Else
			$text:="New"
	End case

local Function get fromLabel()->$text : Text
	$text:=(This.fromAccount=Null) ? "" : This.fromAccount.label

local Function get toLabel()->$text : Text
	$text:=(This.toAccount=Null) ? "" : This.toAccount.label

local Function get nameInWindowTitle()->$name : Text
	$name:="Transfer "+((This.number=0) ? "(new)" : "#"+String(This.number))

local Function get isEditable()->$editable : Boolean
	Case of
		: (This.status="Void")
		: (This.transferStmp=0) || (This.status="")  // not recorded yet: the panel checks it (a closed-period date is refused there)
			$editable:=True
		Else
			$editable:=cs.ga_ledger.me.isOpen(This.transferDate)
	End case

local Function get canVoid()->$can : Boolean
	$can:=(This.status="Posted") && cs.ga_ledger.me.isOpen(This.transferDate)


	// MARK: - sfw callbacks

local Function loadAfterCreation()
	This.number:=0
	This.transferDate:=Current date
	This.status:=""
	This.amount:=0
	This.memo:=""
	This.postedStmp:=0
	This.UUID_FromAccount:="0"*32
	This.UUID_ToAccount:="0"*32
	This.UUID_PostedBy:="0"*32
	This.UUID_Division:="0"*32
	This.moreData:=New object

local Function beforeSaveCreation()
	This.number:=ds.sfw_Counter.getNextValue("BankTransfer")
	This.postedStmp:=0
	This.status:=""

local Function afterCreation()
	This._post()

local Function afterSave()
	If (Bool(Form.info.success))
		This._post()
	End if

local Function isDeletable()->$isDeletable : Boolean
	$isDeletable:=False

local Function _post()
	var $result : Object
	$result:=cs.ga_banking.me.writeTransfer(This)
	If (Not($result.success))
		cs.sfw_dialog.me.alert("The transfer is saved but not in the books:\r"+$result.errors.join("\r")+"\r\rCancel your changes, or fix the problem and save again.")
	End if
