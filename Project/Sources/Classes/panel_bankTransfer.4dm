// panel_bankTransfer: one transfer between two bank accounts (BankTransfer), QuickBooks "Transfer".
// - Header: date (calendar button), amount, memo. Transfer tab: From / To bank accounts with their
//   bank details and balance, the amount in words (as the slip prints it), the problems.
// - Saved = posted: Save stays disabled while the transfer has a problem; after the save,
//   BankTransferEntity writes the journal entry (ga_banking.writeTransfer).
// - Void transfers and transfers dated in a closed period are read-only (Form.notEditable).
singleton Class constructor


Function _activate_save_cancel_button()
	Form.current_item.UUID:=Form.current_item.UUID


Function formMethod()
	If (Form.btProblems=Null)
		Form.btProblems:=""
		Form.btHelp:=""
		Form.btWords:=""
		Form.btFromInfo:=""
		Form.btToInfo:=""
	End if
	Form.notEditable:=(Form.current_item#Null) && (String(Form.situation.mode)#"add") && (String(Form.situation.mode)#"duplicate") && Not(Form.current_item.isEditable)
	Form.sfw.panelFormMethod()
	// sfw sets canValidate to True on a data change: the panel's own checks decide again
	If (FORM Event.code=On Data Change)
		This.update()
	End if
	If (Form.sfw.updateOfPanelNeeded())
		This.update()
	End if
	If (Form.sfw.recalculationOfPanelPageNeeded())
		This.update()
	End if
	If (Form.sfw.redrawAndSetVisibleInPanelNeeded())
		This.redrawAndSetVisible()
	End if


Function redrawAndSetVisible()
	OBJECT SET VISIBLE(*; "btnDatePickerDate"; This._editable())
	This.drawPup("pup_from"; "fromAccount"; "Choose the bank the money leaves")
	This.drawPup("pup_to"; "toAccount"; "Choose the bank the money goes to")
	This.update()

	// the bank details, the amount in words, the problems and the Save button
Function update()
	var $transfer : cs.BankTransferEntity
	var $check : Object
	var $canValidate : Boolean
	$transfer:=Form.current_item
	Form.btProblems:=""
	Form.btHelp:=""
	If ($transfer=Null)
		return
	End if
	Form.btFromInfo:=This._info($transfer.fromAccount)
	Form.btToInfo:=This._info($transfer.toAccount)
	Form.btWords:=cs.ga_banking.me.amountInWords($transfer.amount)
	If (This._editable())
		$check:=cs.ga_banking.me.checkTransfer($transfer)
		Form.btProblems:=$check.errors.join("\r")
		$canValidate:=$check.success
		If (Bool(Form.canValidate)#$canValidate)
			Form.canValidate:=$canValidate
			Form.validationRulesPassedWithSuccess:=$canValidate
			Form.validationRulesMessages:=$check.errors
			Form.sfw.drawButtons()
		End if
		Form.btHelp:="A transfer moves money between two of our bank accounts (savings to checking, for example): "+\
			"the bank it leaves goes down, the other goes up by the same amount, nothing is earned or spent. "+\
			"Money from a customer is a payment and a deposit, not a transfer."
	Else
		Case of
			: ($transfer.status="Void")
				Form.btProblems:="This transfer is void: it no longer counts."
			: ($transfer.transferStmp#0) && Not(cs.ga_ledger.me.isOpen($transfer.transferDate))
				Form.btProblems:="Dated on or before the closing date ("+String(cs.ga_ledger.me.closingDate())+"): the transfer is locked."
		End case
	End if

Function _info($account : cs.GLAccountEntity)->$text : Text
	If ($account=Null)
		return
	End if
	$text:=cs.ga_banking.me.bankText($account)+"  -  balance today "+String($account.balanceToday; "###,###,##0.00")

Function _editable()->$editable : Boolean
	$editable:=(Form.current_item#Null) && Form.sfw.checkIsInModification() && Form.current_item.isEditable

Function drawPup($name : Text; $relation : Text; $empty : Text)
	var $account : cs.GLAccountEntity
	If (Form.current_item=Null)
		return
	End if
	$account:=Form.current_item[$relation]
	Form.sfw.drawButtonPup($name; ($account=Null) ? $empty : $account.label; "sfw/image/skin/rainbow/icon/spacer-1x24.png"; ($account=Null))

Function pup_from()
	This._pick("UUID_FromAccount"; "UUID_ToAccount")

Function pup_to()
	This._pick("UUID_ToAccount"; "UUID_FromAccount")

Function _pick($attribute : Text; $other : Text)
	var $choice : Text
	If (Not(This._editable()))
		return
	End if
	$choice:=cs.ga_banking.me.pickBank(Form.current_item[$attribute]; Form.current_item[$other])
	If ($choice#"") && ($choice#Form.current_item[$attribute])
		Form.current_item[$attribute]:=$choice
		This._activate_save_cancel_button()
		This.redrawAndSetVisible()
	End if

Function entryField_amount()
	If (FORM Event.code=On Data Change)
		Form.current_item.amount:=Round(Form.current_item.amount; 2)
		This.update()
	End if

Function entryField_date()
	If (FORM Event.code=On Data Change)
		// the date is a computed attribute (a stamp behind it): tell sfw the record changed, or Accept stays off
		This._activate_save_cancel_button()
		This.update()
	End if

Function btnDatePickerDate()
	If (FORM Event.code=On Clicked) && This._editable()
		If (cs.ga_datePicker.me.pickInto(Form.current_item; "transferDate"; "entryField_date"))
			This._activate_save_cancel_button()
			This.update()
		End if
	End if
