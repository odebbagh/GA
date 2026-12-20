// Disbursement: money paid out (Phase 2), see ga_payables for the accounting.
// - kind: "BillPayment" (pays a supplier's bills, its credits taken off), "Check" (Write checks:
//   no bill, each line on an account), "Refund" (gives a customer's credit back).
// - number: the payment number (counter "Disbursement"); payStmp: its date; method: Check, Credit
//   card, ACH, Wire; UUID_BankAccount: the bank (or the credit-card account) the money comes from;
//   checkNumber: given at the save from the bank's check book (GLAccount.moreData.bank).
// - payee: UUID_Supplier or UUID_Customer, payeeName / payeeAddress as printed on the check.
// - amount: the money paid; lines (DisbursementLine): the bills paid, credits used, expense lines,
//   credits refunded. status: "" new, Posted (saved = posted), Void. printedStmp: when the check
//   was printed (a printed check is changed only by voiding it).
// Four entries: Pay bills (here), Write checks, Customer refunds and Check register (declared in
// goldenAltos_definition).
Class extends DataClass


local Function entryDefinition()->$entry : cs.sfw_definitionEntry
	var $view : cs.sfw_definitionView
	$entry:=cs.sfw_definitionEntry.new("payBills"; ["accountsPayable"]; "Pay bills"; "Bill payment")
	$entry.setDataclass("Disbursement")
	$entry.setToolbarLabel("Pay bills")
	$entry.setDisplayOrder(-132)
	$entry.setIcon("image/entry/invoice-white-50x50.png")
	This._common($entry; True)
	$entry.setSubset("activeBillPayments")
	$entry.setMainViewLabel("Bill payments")
	$view:=cs.sfw_definitionView.new("billPaymentsVoid"; "Void bill payments"; "derivedFrom:main"; $entry)
	$view.setSubset("voidBillPayments")
	$entry.setView($view)

Function writeChecksEntry()->$entry : cs.sfw_definitionEntry
	var $view : cs.sfw_definitionView
	$entry:=cs.sfw_definitionEntry.new("writeChecks"; ["accountsPayable"]; "Write checks"; "Check")
	$entry.setDataclass("Disbursement")
	$entry.setToolbarLabel("Write checks")
	$entry.setDisplayOrder(-133)
	$entry.setIcon("image/entry/invoice-white-50x50.png")
	This._common($entry; True)
	$entry.setSubset("activeChecks")
	$entry.setMainViewLabel("Checks")
	$view:=cs.sfw_definitionView.new("checksVoid"; "Void checks"; "derivedFrom:main"; $entry)
	$view.setSubset("voidChecks")
	$entry.setView($view)

Function refundsEntry()->$entry : cs.sfw_definitionEntry
	var $view : cs.sfw_definitionView
	$entry:=cs.sfw_definitionEntry.new("customerRefunds"; ["accounting"]; "Customer refunds"; "Refund")
	$entry.setDataclass("Disbursement")
	$entry.setToolbarLabel("Refunds")
	$entry.setDisplayOrder(-136)
	$entry.setIcon("image/entry/invoice-white-50x50.png")
	This._common($entry; True)
	$entry.setSubset("activeRefunds")
	$entry.setMainViewLabel("Customer refunds")
	$view:=cs.sfw_definitionView.new("refundsVoid"; "Void refunds"; "derivedFrom:main"; $entry)
	$view.setSubset("voidRefunds")
	$entry.setView($view)

	// every payment, by bank and check number: where checks are printed and voided
Function checkRegisterEntry()->$entry : cs.sfw_definitionEntry
	var $view : cs.sfw_definitionView
	$entry:=cs.sfw_definitionEntry.new("checkRegister"; ["accountsPayable"]; "Check register"; "Payment")
	$entry.setDataclass("Disbursement")
	$entry.setToolbarLabel("Check register")
	$entry.setDisplayOrder(-134)
	$entry.setIcon("image/entry/financialReport-white-50x50.png")
	This._common($entry; False)
	$entry.setLBItemsColumn("kindText"; "Type"; "width:75")
	$entry.setSubset("postedPayments")
	$entry.setMainViewLabel("All payments")
	$view:=cs.sfw_definitionView.new("checksToPrint"; "Checks to print"; "derivedFrom:main"; $entry)
	$view.setSubset("checksToPrint")
	$entry.setView($view)
	$view:=cs.sfw_definitionView.new("paymentsVoid"; "Void payments"; "derivedFrom:main"; $entry)
	$view.setSubset("voidPayments")
	$entry.setView($view)
	$entry.setSearchField("path:bankAccount.label"; "tag:Bank"; "placeholder:bankName"; "popupDescription:the bank account (or credit card)")

Function _common($entry : cs.sfw_definitionEntry; $addable : Boolean)
	var $filter : cs.sfw_definitionFilter
	$entry.setSearchField("attribute:number"; "tag:Number"; "popupDescription:the payment number")
	$entry.setSearchField("attribute:checkNumber"; "tag:Check"; "popupDescription:the check number")
	$entry.setSearchField("attribute:payeeName"; "tag:Payee"; "placeholder:payeeName"; "popupDescription:the name on the check")
	$entry.setSearchboxField("payeeName")
	$entry.setSearchboxField("memo")

	$entry.setPanel("panel_disbursement")
	$entry.setPanelPage(1; ""; "Main")
	If (Not($addable))
		$entry.setAddable(False)
	End if

	// narrow columns: the list pane is about 460 px wide
	$entry.setLBItemsColumn("number"; "#"; "width:45"; "right"; "headerRight")
	$entry.setLBItemsColumn("payDate"; "Date"; "width:70"; "type:date")
	$entry.setLBItemsColumn("checkNumber"; "Check"; "width:55"; "right"; "headerRight"; "format:###0;;")
	$entry.setLBItemsColumn("payeeName"; "Payee"; "width:120")
	$entry.setLBItemsColumn("amount"; "Amount"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00")
	$entry.setLBItemsColumn("stateText"; "Status"; "width:65")

	$entry.setLBItemsOrderBy("payStmp desc")
	$entry.setLBItemsOrderBy("number desc")
	$entry.setLBItemsOrderBy("checkNumber desc")
	$entry.setLBItemsCounter("###0###0##0 ^1;;"; "unit1:payment"; "unitN:payments")

	$filter:=cs.sfw_definitionFilter.new("filterDisbursementSupplier")
	$filter.setDefaultTitle("Supplier")
	$filter.setFilterByLinkedEntity("Supplier"; "UUID_Supplier"; ""; "supplier")
	$filter.setOrderForItems("name")
	$filter.setAttributeLabelForItem("name")
	$entry.addFilter($filter)

	$entry.setItemAction("Print the check..."; "Disbursement_printCheck"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && Form.current_item.canPrint")
	$entry.setItemAction("Void the payment..."; "Disbursement_void"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && Form.current_item.canVoid")
	$entry.allowMultiSelectionInLB("###,###,##0 ^1;;"; "unit1:payment selected"; "unitN:payments selected"; "nbMinimum:2")  // sfw needs the counter (error without it)
	$entry.setItemListAction("Print the selected checks..."; "Disbursement_printChecks"; "scope:oneOrMoreListItemsSelected")
	$entry.setItemListAction("Print envelopes for the selected payments..."; "Disbursement_printEnvelopes"; "scope:oneOrMoreListItemsSelected")
	$entry.setItemListAction("Print a test check for alignment..."; "Disbursement_printTestCheck")
	$entry.enableTransaction()
	$entry.activateFavorite()


	// MARK: - Subsets

Function activeBillPayments()->$rows : cs.DisbursementSelection
	$rows:=This.query("kind = :1 AND status # :2"; "BillPayment"; "Void")

Function voidBillPayments()->$rows : cs.DisbursementSelection
	$rows:=This.query("kind = :1 AND status = :2"; "BillPayment"; "Void")

Function activeChecks()->$rows : cs.DisbursementSelection
	$rows:=This.query("kind = :1 AND status # :2"; "Check"; "Void")

Function voidChecks()->$rows : cs.DisbursementSelection
	$rows:=This.query("kind = :1 AND status = :2"; "Check"; "Void")

Function activeRefunds()->$rows : cs.DisbursementSelection
	$rows:=This.query("kind = :1 AND status # :2"; "Refund"; "Void")

Function voidRefunds()->$rows : cs.DisbursementSelection
	$rows:=This.query("kind = :1 AND status = :2"; "Refund"; "Void")

Function postedPayments()->$rows : cs.DisbursementSelection
	$rows:=This.query("status = :1 OR status = :2"; "Posted"; "Void")

	// the saved checks with money, not printed yet
Function checksToPrint()->$rows : cs.DisbursementSelection
	$rows:=This.query("status = :1 AND method = :2 AND printedStmp = :3 AND amount > :4"; "Posted"; "Check"; 0; 0)

Function voidPayments()->$rows : cs.DisbursementSelection
	$rows:=This.query("status = :1"; "Void")
