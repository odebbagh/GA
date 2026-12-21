// BillEntity: see Bill and ga_bills.
// The panel (panel_bill) keeps the lines in Form.blLines while the bill is edited; after the save,
// writeBill writes them, the entry and the rows of Expense Transactions / Payables (inside the sfw
// transaction: Cancel puts everything back).
Class extends Entity


local Function get nameInWindowTitle()->$name : Text
	$name:=cs.ga_bills.me.kindText(This)+" "+((This.billNum=0) ? "(new)" : "#"+String(This.billNum))+((This.supplier=Null) ? "" : " - "+This.supplier.name)

local Function get billDate()->$date : Date
	$date:=This.billStmp=0 ? !00-00-00! : cs.sfw_stmp.me.getDate(This.billStmp; True)

local Function set billDate($date : Date)
	This.billStmp:=$date=!00-00-00! ? 0 : cs.sfw_stmp.me.build($date; ?00:00:00?)

local Function get dueDate()->$date : Date
	$date:=This.dueStmp=0 ? !00-00-00! : cs.sfw_stmp.me.getDate(This.dueStmp; True)

local Function set dueDate($date : Date)
	This.dueStmp:=$date=!00-00-00! ? 0 : cs.sfw_stmp.me.build($date; ?00:00:00?)

local Function get discountDate()->$date : Date
	$date:=This.discountStmp=0 ? !00-00-00! : cs.sfw_stmp.me.getDate(This.discountStmp; True)

local Function set discountDate($date : Date)
	This.discountStmp:=$date=!00-00-00! ? 0 : cs.sfw_stmp.me.build($date; ?00:00:00?)

local Function get stateText()->$text : Text
	$text:=cs.ga_bills.me.stateText(This)

local Function get supplierName()->$text : Text
	$text:=(This.supplier=Null) ? "" : This.supplier.name

local Function get boNumberText()->$text : Text
	$text:=(This.buyingOrder=Null) ? "" : String(This.buyingOrder.boNumber)

local Function get termsText()->$text : Text
	$text:=(This.moreData=Null) ? "" : cs.ga_bills.me.termsText(This.moreData.terms)

	// still owed on a bill, or left to use on a credit
local Function get openAmount()->$amount : Real
	$amount:=cs.ga_bills.me.openAmount(This)

local Function get paidAmount()->$amount : Real
	If (This.status="Posted")
		$amount:=cs.ga_bills.me.paidAmount(This)
	End if

	// can be changed in the panel: new, or posted and dated after the closing date
local Function get isEditable()->$editable : Boolean
	Case of
		: (This.status="Void")
		: (This.isLegacy)  // a bill still owed in legacy on the start date (_import_openPayables)
		: (This.billStmp=0) || (This.status="")  // not recorded yet: the panel checks it (a closed-period date is refused there)
			$editable:=True
		Else
			$editable:=cs.ga_ledger.me.isOpen(This.billDate)
	End case

local Function get canVoid()->$can : Boolean
	$can:=(This.status="Posted") && (cs.ga_bills.me.checkVoid(This).length=0)


	// MARK: - sfw callbacks

local Function loadAfterCreation()
	var $noUUID : Text:="0"*32
	This.billNum:=0  // given at the save, so a cancelled bill leaves no hole
	// the entry tells which kind: Supplier credits makes credits
	This.kind:=((Form.sfw#Null) && (String(Form.sfw.entry.ident)="supplierCredits")) ? "Credit" : "Bill"
	This.billDate:=Current date
	This.UUID_Supplier:=$noUUID
	This.UUID_BuyingOrder:=$noUUID
	This.UUID_PaymentTerm:=$noUUID
	This.UUID_PostedBy:=$noUUID
	This.UUID_Division:=$noUUID
	This.supplierRef:=""
	This.status:=""
	This.memo:=""
	This.billTotal:=0
	This.taxTotal:=0
	This.postedTotal:=0
	This.postedStmp:=0
	This.discountPercent:=0
	This.isLegacy:=False
	This.enteredBy:=cs.sfw_userManager.me.info.name
	This.moreData:=New object
	cs.ga_bills.me.setTerms(This)

local Function beforeSaveCreation()
	// a new number, never posted yet (a duplicated bill arrives with its original's)
	This.billNum:=0
	This.postedStmp:=0
	This.postedTotal:=0
	This.status:=""
	This.isLegacy:=False

local Function beforeSave()
	var $panel : Object:=This._panelForm()
	If ($panel.blLines#Null)
		This.billTotal:=cs.ga_bills.me.totals($panel.blLines).total
	End if

local Function afterCreation()
	This._writePanelRows()

local Function afterSave()
	If (Bool(Form.info.success))
		This._writePanelRows()
	End if

	// a bill is voided, never deleted
local Function isDeletable()->$isDeletable : Boolean
	$isDeletable:=False

	// the panel's Form: the sfw save callbacks run in the main form, where the panel is the subform
	// bound to Form.subForm; from the panel itself, Form is already it
local Function _panelForm()->$form : Object
	$form:=(Form.subForm#Null) ? Form.subForm : Form

local Function _writePanelRows()
	var $result : Object
	var $panel : Object:=This._panelForm()
	If ($panel.blLines=Null)
		return
	End if
	$result:=cs.ga_bills.me.writeBill(This; $panel.blLines)
	If (Not($result.success))
		// the panel blocks Save while the bill has a problem, so this is a safety net only
		cs.sfw_dialog.me.alert("The "+Lowercase(cs.ga_bills.me.kindText(This))+" is saved but not in the books:\r"+$result.errors.join("\r")+"\r\rCancel your changes, or fix the problem and save again.")
	End if
