// BankTransfer: money moved from one bank account to another (QuickBooks "Transfer"), e.g. from
// savings to checking. Entry: Dr the bank it goes to / Cr the bank it leaves (ga_banking).
// - UUID_FromAccount / UUID_ToAccount: GLAccounts of type Bank; amount; transferStmp: the date.
// - status: Posted (saved = posted) or Void ("" while new).
// The transfer slip is printed with BankTransfer_printSlip (model TRANSFER_SLIP), as legacy
// inter_account_xfer did.
Class extends DataClass

local Function entryDefinition()->$entry : cs.sfw_definitionEntry
	var $view : cs.sfw_definitionView

	$entry:=cs.sfw_definitionEntry.new("bankTransfer"; ["accounting"]; "Transfer between banks"; "Transfer")
	$entry.setDataclass("BankTransfer")
	$entry.setDisplayOrder(-147)
	$entry.setIcon("image/entry/invoice-white-50x50.png")

	$entry.setSearchboxField("memo")

	$entry.setPanel("panel_bankTransfer")
	$entry.setPanelPage(1; ""; "Transfer")

	$entry.setLBItemsColumn("number"; "#"; "width:60"; "right"; "headerRight")
	$entry.setLBItemsColumn("transferDate"; "Date"; "width:90"; "type:date")
	$entry.setLBItemsColumn("fromLabel"; "From"; "width:200")
	$entry.setLBItemsColumn("toLabel"; "To"; "width:200")
	$entry.setLBItemsColumn("amount"; "Amount"; "width:110"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00")
	$entry.setLBItemsColumn("memo"; "Memo"; "width:200")
	$entry.setLBItemsColumn("stateText"; "Status"; "width:70")

	$entry.setLBItemsOrderBy("number desc")
	$entry.setLBItemsOrderBy("transferStmp desc")
	$entry.setLBItemsCounter("###0###0##0 ^1;;"; "unit1:transfer"; "unitN:transfers")

	$entry.setSubset("activeTransfers")
	$entry.setMainViewLabel("Transfers")

	$entry.setItemAction("Print the transfer slip"; "BankTransfer_printSlip"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && (Form.current_item.status#\"\")")
	$entry.setItemAction("Void the transfer..."; "BankTransfer_void"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && Form.current_item.canVoid")

	$entry.enableTransaction()
	$entry.activateFavorite()

	$view:=cs.sfw_definitionView.new("voidBankTransfers"; "Void transfers"; "derivedFrom:main"; $entry)
	$view.setSubset("voidTransfers")
	$entry.setView($view)


Function activeTransfers()->$transfers : cs.BankTransferSelection
	$transfers:=This.query("status # :1"; "Void")

Function voidTransfers()->$transfers : cs.BankTransferSelection
	$transfers:=This.query("status = :1"; "Void")
