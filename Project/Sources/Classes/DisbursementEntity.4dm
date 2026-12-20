// DisbursementEntity: see Disbursement and ga_payables.
// The panel (panel_disbursement) keeps the rows in Form.dpBills / dpCredits / dpExpenses /
// dpRefunds while the payment is edited; after the save, writePayment writes the lines, the
// journal entry, the check number and the list rows (inside the sfw transaction: Cancel puts
// everything back).
Class extends Entity


local Function get payDate()->$date : Date
	$date:=(This.payStmp=0) ? !00-00-00! : cs.sfw_stmp.me.getDate(This.payStmp; True)

local Function set payDate($date : Date)
	This.payStmp:=($date=!00-00-00!) ? 0 : cs.sfw_stmp.me.build($date; ?00:00:00?)

local Function get stateText()->$text : Text
	$text:=cs.ga_payables.me.stateText(This)

local Function get kindText()->$text : Text
	$text:=cs.ga_payables.me.kindLabel(This.kind)

local Function get payeeText()->$text : Text
	$text:=cs.ga_payables.me.payeeText(This)

local Function get bankText()->$text : Text
	$text:=(This.bankAccount=Null) ? "" : This.bankAccount.label

local Function get nameInWindowTitle()->$name : Text
	$name:=This.kindText+" "+((This.number=0) ? "(new)" : "#"+String(This.number))+((This.payeeText="") ? "" : " - "+This.payeeText)

	// can be changed in the panel: new, or saved in an open period and, for a check, not printed
	// yet (a printed check is voided, never changed: the paper is out)
local Function get isEditable()->$editable : Boolean
	Case of
		: (This.status="Void")
		: (This.payStmp=0) || (This.status="")
			$editable:=True
		: (This.method="Check") && (This.printedStmp#0)
		Else
			$editable:=cs.ga_ledger.me.isOpen(This.payDate)
	End case

local Function get canVoid()->$can : Boolean
	$can:=(This.status="Posted") && (cs.ga_payables.me.checkVoid(This).length=0)

local Function get canPrint()->$can : Boolean
	$can:=(This.status="Posted") && (This.method="Check") && (This.amount>0)


	// MARK: - sfw callbacks

local Function loadAfterCreation()
	var $noUUID : Text:="0"*32
	var $ident : Text
	This.number:=0  // given at the save, so a cancelled payment leaves no hole
	$ident:=(Form.sfw=Null) ? "" : String(Form.sfw.entry.ident)
	Case of
		: ($ident="writeChecks")
			This.kind:="Check"
		: ($ident="customerRefunds")
			This.kind:="Refund"
		Else
			This.kind:="BillPayment"
	End case
	This.payDate:=Current date
	This.method:="Check"
	This.UUID_BankAccount:=cs.ga_payables.me.defaultAccountUUID("Check")
	This.checkNumber:=0
	This.payeeType:=(This.kind="Refund") ? "Customer" : "Supplier"
	This.UUID_Supplier:=$noUUID
	This.UUID_Customer:=$noUUID
	This.UUID_Division:=$noUUID
	This.UUID_PostedBy:=$noUUID
	This.payeeName:=""
	This.payeeAddress:=""
	This.amount:=0
	This.memo:=""
	This.status:=""
	This.printedStmp:=0
	This.postedStmp:=0
	This.isLegacy:=False
	This.moreData:=New object

local Function beforeSaveCreation()
	// a new number, never posted yet (a duplicated payment arrives with its original's)
	This.number:=cs.ga_payables.me.nextNumber()
	This.status:=""
	This.postedStmp:=0
	This.printedStmp:=0
	This.isLegacy:=False
	If (String(Form.situation.mode)="duplicate")
		This.checkNumber:=0
	End if

local Function afterCreation()
	This._writePanelRows()

local Function afterSave()
	If (Bool(Form.info.success))
		This._writePanelRows()
	End if

	// a payment is voided, never deleted
local Function isDeletable()->$isDeletable : Boolean
	$isDeletable:=False

local Function _panelForm()->$form : Object
	$form:=(Form.subForm#Null) ? Form.subForm : Form

local Function _writePanelRows()
	var $result : Object
	var $panel : Object:=This._panelForm()
	If ($panel.dpBills=Null)
		return
	End if
	$result:=cs.ga_payables.me.writePayment(This; $panel.dpBills; $panel.dpCredits; $panel.dpExpenses; $panel.dpRefunds)
	If (Not($result.success))
		// the panel blocks Save while the payment has a problem, so this is a safety net only
		cs.sfw_dialog.me.alert("The payment is saved but not in the books:\r"+$result.errors.join("\r")+"\r\rCancel your changes, or fix the problem and save again.")
	End if
