// BankDeposit: one trip to the bank (QuickBooks "Make Deposits"): the payments taken out of
// Undeposited funds and other money, put on one bank account. See ga_banking for the accounting.
// - UUID_BankAccount: the bank (a GLAccount of type Bank; its bank name and number are in
//   moreData.bank, _import_bankAccounts).
// - depositStmp: the date the money went to the bank; total: what the bank received (payments +
//   other money - fees).
// - status: Posted (in the books: saved = posted) or Void ("" while new).
// - lines (BankDepositLine): kind "Payment" (UUID_CustomerPayment) or "Other" (UUID_GLAccount,
//   the account the money comes from; a negative amount is a fee or cash back).
// The deposit slip is printed with BankDeposit_printSlip (model DEPOSIT_SLIP).
Class extends DataClass

local Function entryDefinition()->$entry : cs.sfw_definitionEntry
	var $view : cs.sfw_definitionView

	$entry:=cs.sfw_definitionEntry.new("makeDeposit"; ["accounting"]; "Make deposit"; "Deposit")
	$entry.setDataclass("BankDeposit")
	$entry.setDisplayOrder(-148)
	$entry.setIcon("image/entry/invoice-white-50x50.png")

	$entry.setSearchboxField("memo")
	$entry.setSearchField("path:lines.payment.customer.name"; "tag:Customer"; "placeholder:customerName"; "popupDescription:a customer whose payment is in the deposit")
	$entry.setSearchField("path:lines.payment.reference"; "tag:Check"; "placeholder:checkNumber"; "popupDescription:the reference (check number) of a payment in the deposit")

	$entry.setPanel("panel_bankDeposit")
	$entry.setPanelPage(1; ""; "Payments")

	$entry.setLBItemsColumn("number"; "#"; "width:60"; "right"; "headerRight")
	$entry.setLBItemsColumn("depositDate"; "Date"; "width:90"; "type:date")
	$entry.setLBItemsColumn("bankLabel"; "Bank account"; "width:220")
	$entry.setLBItemsColumn("paymentCount"; "Payments"; "width:70"; "type:num"; "right"; "headerRight")
	$entry.setLBItemsColumn("total"; "Total"; "width:110"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00")
	$entry.setLBItemsColumn("memo"; "Memo"; "width:200")
	$entry.setLBItemsColumn("stateText"; "Status"; "width:70")

	$entry.setLBItemsOrderBy("number desc")
	$entry.setLBItemsOrderBy("depositStmp desc")
	$entry.setLBItemsCounter("###0###0##0 ^1;;"; "unit1:deposit"; "unitN:deposits")

	$entry.setSubset("activeDeposits")
	$entry.setMainViewLabel("Deposits")

	$entry.setItemAction("Print the deposit slip"; "BankDeposit_printSlip"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && (Form.current_item.status#\"\")")
	$entry.setItemAction("Void the deposit..."; "BankDeposit_void"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && Form.current_item.canVoid")

	$entry.enableTransaction()
	$entry.activateFavorite()

	// MARK: -Views
	$view:=cs.sfw_definitionView.new("voidBankDeposits"; "Void deposits"; "derivedFrom:main"; $entry)
	$view.setSubset("voidDeposits")
	$entry.setView($view)


Function activeDeposits()->$deposits : cs.BankDepositSelection
	$deposits:=This.query("status # :1"; "Void")

Function voidDeposits()->$deposits : cs.BankDepositSelection
	$deposits:=This.query("status = :1"; "Void")
