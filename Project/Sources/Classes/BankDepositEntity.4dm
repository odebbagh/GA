// BankDepositEntity: see BankDeposit and ga_banking.
// The panel (panel_bankDeposit) keeps the payment rows in Form.bdRows and the other money in
// Form.bdOther while the deposit is edited; after the save, ga_banking.writeDeposit writes the
// lines and the journal entry (inside the sfw transaction: Cancel puts everything back).
Class extends Entity

local Function get depositDate()->$date : Date
	$date:=(This.depositStmp=0) ? !00-00-00! : cs.sfw_stmp.me.getDate(This.depositStmp)

local Function set depositDate($date : Date)
	This.depositStmp:=($date=!00-00-00!) ? 0 : cs.sfw_stmp.me.build($date; ?00:00:00?)

local Function get stateText()->$text : Text
	Case of
		: (This.status="Void")
			$text:="Void"
		: (This.status="Posted")
			$text:="Posted"
		Else
			$text:="New"
	End case

local Function get bankLabel()->$text : Text
	$text:=(This.bankAccount=Null) ? "" : This.bankAccount.label

local Function get paymentCount()->$count : Integer
	$count:=This.lines.query("kind = :1"; "Payment").length

local Function get nameInWindowTitle()->$name : Text
	$name:="Deposit "+((This.number=0) ? "(new)" : "#"+String(This.number))+((This.bankAccount=Null) ? "" : " - "+This.bankAccount.label)

	// can be changed in the panel: not void, dated after the closing date
local Function get isEditable()->$editable : Boolean
	Case of
		: (This.status="Void")
		: (This.depositStmp=0) || (This.status="")  // not recorded yet: the panel checks it (a closed-period date is refused there)
			$editable:=True
		Else
			$editable:=cs.ga_ledger.me.isOpen(This.depositDate)
	End case

local Function get canVoid()->$can : Boolean
	$can:=(This.status="Posted") && (cs.ga_banking.me.checkVoidDeposit(This).length=0)


	// MARK: - sfw callbacks

local Function loadAfterCreation()
	var $bank : cs.GLAccountEntity
	This.number:=0  // given at the save, so a cancelled deposit leaves no hole
	This.depositDate:=Current date
	This.status:=""
	This.total:=0
	This.memo:=""
	This.postedStmp:=0
	This.UUID_PostedBy:="0"*32
	This.UUID_Division:="0"*32
	$bank:=cs.ga_ledger.me.defaultAccount("DefaultBank"; "")
	If ($bank=Null) || ($bank.accountType#"Bank") || ($bank.removed)
		$bank:=cs.ga_banking.me.bankAccounts().first()
	End if
	This.UUID_BankAccount:=($bank=Null) ? ("0"*32) : $bank.UUID
	This.moreData:=New object

local Function beforeSaveCreation()
	// a new number, never posted yet (a duplicated deposit arrives with its original's)
	This.number:=ds.sfw_Counter.getNextValue("BankDeposit")
	This.postedStmp:=0
	This.status:=""

local Function afterCreation()
	This._writePanelRows()

local Function afterSave()
	If (Bool(Form.info.success))
		This._writePanelRows()
	End if

	// a deposit is voided, never deleted
local Function isDeletable()->$isDeletable : Boolean
	$isDeletable:=False

	// the panel's Form: the sfw save callbacks run in the main form, where the panel is the subform
	// bound to Form.subForm (its rows are there); from the panel itself, Form is already it
local Function _panelForm()->$form : Object
	$form:=(Form:C1466.subForm#Null:C1517) ? Form:C1466.subForm : Form:C1466

local Function _writePanelRows()
	var $result : Object
	var $panel : Object:=This._panelForm()
	If ($panel.bdRows=Null)
		return
	End if
	$result:=cs.ga_banking.me.writeDeposit(This; $panel.bdRows; $panel.bdOther; $panel.bdCashBack)
	If (Not($result.success))
		// the panel blocks Save while the deposit has a problem, so this is a safety net only
		cs.sfw_dialog.me.alert("The deposit is saved but not in the books:\r"+$result.errors.join("\r")+"\r\rCancel your changes, or fix the problem and save again.")
	End if
