// DebitMemoEntity: see DebitMemo and ga_debitMemos.
// The panel (panel_debitMemo) keeps the lines in Form.dmLines while the memo is edited; after the
// save, writeMemo writes them, the entry, the PO and the rows of Sales / Received Transactions
// (inside the sfw transaction: Cancel puts everything back).
Class extends Entity


local Function get nameInWindowTitle()->$name : Text
	$name:="Debit memo "+((This:C1470.dmNum=0) ? "(new)" : "#"+String:C10(This:C1470.dmNum))+((This:C1470.customer=Null:C1517) ? "" : " - "+This:C1470.customer.name)

local Function get debitMemoDate()->$date : Date
	$date:=This:C1470.dmStmp=0 ? !00-00-00! : cs:C1710.sfw_stmp.me.getDate(This:C1470.dmStmp; True:C214)

local Function set debitMemoDate($date : Date)
	This:C1470.dmStmp:=$date=!00-00-00! ? 0 : cs:C1710.sfw_stmp.me.build($date; ?00:00:00?)

local Function get stateText()->$text : Text
	$text:=cs:C1710.ga_debitMemos.me.stateText(This:C1470)

local Function get invoiceNumberText()->$text : Text
	$text:=(This:C1470.invoice=Null:C1517) ? "" : This:C1470.invoice.invoiceNumber

local Function get customerName()->$text : Text
	$text:=(This:C1470.customer=Null:C1517) ? "" : This:C1470.customer.name

	// what is applied: the whole memo when it is added to an invoice, else what payments collected
local Function get appliedAmount()->$amount : Real
	If (This:C1470.status="Posted")
		$amount:=Round:C94(This:C1470.postedTotal-cs:C1710.ga_debitMemos.me.openAmount(This:C1470); 2)
	End if

local Function get remainingAmount()->$amount : Real
	$amount:=cs:C1710.ga_debitMemos.me.openAmount(This:C1470)

	// can be changed in the panel: new, or posted and dated after the closing date
local Function get isEditable()->$editable : Boolean
	Case of
		: (This:C1470.status="Void")
		: (This:C1470.dmStmp=0) || (This:C1470.status="")  // not recorded yet: the panel checks it (a closed-period date is refused there)
			$editable:=True:C214
		Else
			$editable:=cs:C1710.ga_ledger.me.isOpen(This:C1470.debitMemoDate)
	End case

local Function get canVoid()->$can : Boolean
	$can:=(This:C1470.status="Posted") && (cs:C1710.ga_debitMemos.me.checkVoid(This:C1470).length=0)


	// MARK: - sfw callbacks

local Function loadAfterCreation()
	This:C1470.dmNum:=0  // given at the save, so a cancelled memo leaves no hole
	This:C1470.debitMemoDate:=Current date:C33
	This:C1470.UUID_Customer:="0"*32
	This:C1470.UUID_JobInvoice:="0"*32
	This:C1470.UUID_PostedBy:="0"*32
	This:C1470.UUID_Division:="0"*32
	This:C1470.status:=""
	This:C1470.salesTax:=0
	This:C1470.dmTotal:=0
	This:C1470.postedTotal:=0
	This:C1470.postedStmp:=0
	This:C1470.reason:=""
	This:C1470.memo:=""
	This:C1470.enteredBy:=cs:C1710.sfw_userManager.me.info.name
	This:C1470.moreData:=New object:C1471("taxRate"; 0)

local Function beforeSaveCreation()
	// a new number, never posted yet (a duplicated memo arrives with its original's)
	This:C1470.dmNum:=0
	This:C1470.postedStmp:=0
	This:C1470.postedTotal:=0
	This:C1470.status:=""
	This:C1470.moreData:=This:C1470.moreData || New object:C1471
	This:C1470.moreData.poBilled:=0
	This:C1470.moreData.poUUID:=""

local Function beforeSave()
	var $panel : Object:=This:C1470._panelForm()
	If ($panel.dmLines#Null:C1517)
		This:C1470.dmTotal:=cs:C1710.ga_debitMemos.me.totals(This:C1470; $panel.dmLines).total
	End if

local Function afterCreation()
	This:C1470._writePanelRows()

local Function afterSave()
	If (Bool:C1537(Form:C1466.info.success))
		This:C1470._writePanelRows()
	End if

	// a debit memo is voided, never deleted
local Function isDeletable()->$isDeletable : Boolean
	$isDeletable:=False:C215

	// the panel's Form: the sfw save callbacks run in the main form, where the panel is the subform
	// bound to Form.subForm; from the panel itself, Form is already it
local Function _panelForm()->$form : Object
	$form:=(Form:C1466.subForm#Null:C1517) ? Form:C1466.subForm : Form:C1466

local Function _writePanelRows()
	var $result : Object
	var $panel : Object:=This:C1470._panelForm()
	If ($panel.dmLines=Null:C1517)
		return
	End if
	$result:=cs:C1710.ga_debitMemos.me.writeMemo(This:C1470; $panel.dmLines; String:C10($panel.dmPreviousInvoice))
	If (Not:C34($result.success))
		// the panel blocks Save while the memo has a problem, so this is a safety net only
		cs:C1710.sfw_dialog.me.alert("The debit memo is saved but not in the books:\r"+$result.errors.join("\r")+"\r\rCancel your changes, or fix the problem and save again.")
	End if
