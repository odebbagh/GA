// CreditMemoEntity: see CreditMemo and ga_creditMemos.
// The panel (panel_CreditMemo) keeps the lines in Form.cmLines and the invoices it applies to in
// Form.cmRows while the memo is edited; after the save, writeMemo writes them, the entry and the
// PO (inside the sfw transaction: Cancel puts everything back).
Class extends Entity


local Function get nameInWindowTitle()->$name : Text
	$name:="Credit memo "+((This:C1470.cmNum=0) ? "(new)" : "#"+String:C10(This:C1470.cmNum))+((This:C1470.customer=Null:C1517) ? "" : " - "+This:C1470.customer.name)

local Function get creditMemoDate()->$date : Date
	$date:=This:C1470.cmStmp=0 ? !00-00-00! : cs:C1710.sfw_stmp.me.getDate(This:C1470.cmStmp; True:C214)

local Function set creditMemoDate($date : Date)
	This:C1470.cmStmp:=$date=!00-00-00! ? 0 : cs:C1710.sfw_stmp.me.build($date; ?00:00:00?)


	// MARK: - Accounting (ga_creditMemos)

local Function get stateText()->$text : Text
	$text:=cs:C1710.ga_creditMemos.me.stateText(This:C1470)

local Function get invoiceNumberText()->$text : Text
	$text:=(This:C1470.invoice=Null:C1517) ? "" : This:C1470.invoice.invoiceNumber

local Function get customerName()->$text : Text
	$text:=(This:C1470.customer=Null:C1517) ? "" : This:C1470.customer.name

local Function get appliedTotal()->$amount : Real
	$amount:=cs:C1710.ga_creditMemos.me.appliedAmount(This:C1470)

local Function get creditLeftAmount()->$amount : Real
	$amount:=cs:C1710.ga_creditMemos.me.creditLeft(This:C1470)

	// "11/15/2026 by Omar" once posted
local Function get postedText()->$text : Text
	If (This:C1470.postedStmp#0)
		$text:=String:C10(cs:C1710.sfw_stmp.me.getDate(This:C1470.postedStmp))+((This:C1470.postedBy=Null:C1517) ? "" : " by "+This:C1470.postedBy.fullName)
	End if

	// can be changed in the panel: new, or posted here and dated after the closing date
local Function get isEditable()->$editable : Boolean
	Case of
		: (This:C1470.status="Void")
		: (This:C1470.isLegacy)
		: (This:C1470.status="") && (This:C1470.cmNum=0)  // new
			$editable:=True:C214
		: (This:C1470.status#"Posted")  // the old legacy history (__import_data_creditMemo)
		: (This:C1470.cmStmp=0)
			$editable:=True:C214
		Else
			$editable:=cs:C1710.ga_ledger.me.isOpen(This:C1470.creditMemoDate)
	End case

local Function get canVoid()->$can : Boolean
	$can:=(This:C1470.status="Posted") && (cs:C1710.ga_creditMemos.me.checkVoid(This:C1470).length=0)

	// a memo that cannot be modified (legacy, closed period) but still has credit left
local Function get canApplyCredit()->$can : Boolean
	$can:=(This:C1470.status="Posted") && (This:C1470.creditLeftAmount>0)


	// MARK: - sfw callbacks

local Function loadAfterCreation()
	This:C1470.cmNum:=0  // given at the save, so a cancelled memo leaves no hole
	This:C1470.creditMemoDate:=Current date:C33
	This:C1470.UUID_Customer:="0"*32
	This:C1470.UUID_JobInvoice:="0"*32
	This:C1470.UUID_PostedBy:="0"*32
	This:C1470.UUID_Division:="0"*32
	This:C1470.UUID_RMA:="0"*32
	This:C1470.status:=""
	This:C1470.isLegacy:=False:C215
	This:C1470.salesTax:=0
	This:C1470.cmTotal:=0
	This:C1470.postedTotal:=0
	This:C1470.reason:=""
	This:C1470.description:=""
	This:C1470.enteredBy:=cs:C1710.sfw_userManager.me.info.name
	This:C1470.approvedBy:=""
	This:C1470.moreData:=New object:C1471("taxRate"; 0)

local Function beforeSaveCreation()
	// a new number, never posted yet (a duplicated memo arrives with its original's)
	This:C1470.cmNum:=0
	This:C1470.postedStmp:=0
	This:C1470.postedTotal:=0
	This:C1470.status:=""
	This:C1470.isLegacy:=False:C215
	If (This:C1470.moreData#Null:C1517)
		This:C1470.moreData.poCredited:=0
	End if

local Function beforeSave()
	var $panel : Object:=This:C1470._panelForm()
	If ($panel.cmLines#Null:C1517)
		This:C1470.cmTotal:=cs:C1710.ga_creditMemos.me.totals(This:C1470; $panel.cmLines).total
	End if

local Function afterCreation()
	This:C1470._writePanelRows()

local Function afterSave()
	If (Bool:C1537(Form:C1466.info.success))
		This:C1470._writePanelRows()
	End if

	// a credit memo is voided, never deleted
local Function isDeletable()->$isDeletable : Boolean
	$isDeletable:=False:C215

	// the panel's Form: the sfw save callbacks run in the main form, where the panel is the subform
	// bound to Form.subForm (its rows are there); from the panel itself, Form is already it
local Function _panelForm()->$form : Object
	$form:=(Form:C1466.subForm#Null:C1517) ? Form:C1466.subForm : Form:C1466

local Function _writePanelRows()
	var $result : Object
	var $panel : Object:=This:C1470._panelForm()
	If ($panel.cmLines=Null:C1517)
		return
	End if
	$result:=cs:C1710.ga_creditMemos.me.writeMemo(This:C1470; $panel.cmLines; $panel.cmRows)
	If (Not:C34($result.success))
		// the panel blocks Save while the memo has a problem, so this is a safety net only
		cs:C1710.sfw_dialog.me.alert("The credit memo is saved but not in the books:\r"+$result.errors.join("\r")+"\r\rCancel your changes, or fix the problem and save again.")
	End if
