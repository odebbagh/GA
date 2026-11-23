// CreditMemo: a customer credit memo (QuickBooks "Credit Memo"): the customer owes less. See
// ga_creditMemos for the accounting.
// - cmNum: its number (legacy CMnum for the imported ones, then the "CreditMemo" counter);
//   cmStmp: its date; reason: why (damaged parts, price correction, return...).
// - UUID_Customer; UUID_JobInvoice: the invoice it was made from ("Credit this invoice..."),
//   empty for a stand-alone memo; UUID_RMA: the return it comes from (not filled yet: the RMA
//   panel belongs to the QA module).
// - lines (CreditMemoLine, table 220): what is given back; salesTax: the tax given back;
//   cmTotal: lines + tax. cmItems (CMItem): the invoices it is applied to (amount, tax part).
// - status: "" new, Posted (in the books: saved = posted) or Void. postedTotal: the total of the
//   entry. isLegacy: credit left on a legacy credit memo at the start date (no entry here).
// - The records imported by the old __import_data_creditMemo (QA) have no status: they are the
//   legacy history, shown in their own view, and do not count. Running that import again would
//   TRUNCATE this table and CMItem, credit memos made here included.
Class extends DataClass


local Function entryDefinition()->$entry : cs:C1710.sfw_definitionEntry
	var $view : cs:C1710.sfw_definitionView

	$entry:=cs:C1710.sfw_definitionEntry.new("creditMemos"; ["accounting"]; "Credit memos"; "Credit memo")
	$entry.setDataclass("CreditMemo")
	$entry.setDisplayOrder(-148)
	$entry.setIcon("image/entry/creditMemo-white-50x50.png")

	$entry.setSearchboxField("reason")
	$entry.setSearchField("attribute:cmNum"; "tag:Number"; "placeholder:cmNum"; "popupDescription:the credit memo number")
	$entry.setSearchField("path:customer.name"; "tag:Customer"; "placeholder:customerName"; "popupDescription:the customer name")
	$entry.setSearchField("path:invoice.invoiceNumber"; "tag:Invoice"; "placeholder:invoiceNumber"; "popupDescription:the invoice it credits")

	$entry.setPanel("panel_CreditMemo")
	$entry.setPanelPage(1; ""; "Lines")
	$entry.setPanelPage(2; ""; "Apply to invoices")

	$entry.setLBItemsColumn("cmNum"; "#"; "width:60"; "right"; "headerRight")
	$entry.setLBItemsColumn("creditMemoDate"; "Date"; "width:90"; "type:date")
	$entry.setLBItemsColumn("customerName"; "Customer"; "width:220")
	$entry.setLBItemsColumn("invoiceNumberText"; "Invoice"; "width:80")
	$entry.setLBItemsColumn("reason"; "Reason"; "width:200")
	$entry.setLBItemsColumn("cmTotal"; "Total"; "width:110"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00")
	$entry.setLBItemsColumn("creditLeftAmount"; "Credit left"; "width:100"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00;-###,###,##0.00;")
	$entry.setLBItemsColumn("stateText"; "Status"; "width:80")

	$entry.setLBItemsOrderBy("cmNum desc")
	$entry.setLBItemsOrderBy("cmStmp desc")
	$entry.setLBItemsCounter("###0###0##0 ^1;;"; "unit1:credit memo"; "unitN:credit memos")

	$entry.setSubset("activeMemos")
	$entry.setMainViewLabel("Credit memos")

	$entry.setItemAction("Print the credit memo"; "_ga_printCreditNote"; "activateIf:(Form.current_item#Null) && (Form.current_item.status#\"\")")
	$entry.setItemAction("Apply the credit left..."; "CreditMemo_applyCredit"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && Form.current_item.canApplyCredit")
	$entry.setItemAction("Void the credit memo..."; "CreditMemo_void"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && Form.current_item.canVoid")

	$entry.enableTransaction()
	$entry.activateFavorite()

	// MARK: -Views
	$view:=cs:C1710.sfw_definitionView.new("creditMemosOpen"; "With credit left"; "derivedFrom:main"; $entry)
	$view.setSubset("openMemos")
	$entry.setView($view)

	$view:=cs:C1710.sfw_definitionView.new("creditMemosLegacyCredit"; "Credits from legacy"; "derivedFrom:main"; $entry)
	$view.setSubset("legacyCredits")
	$entry.setView($view)

	$view:=cs:C1710.sfw_definitionView.new("creditMemosVoid"; "Void credit memos"; "derivedFrom:main"; $entry)
	$view.setSubset("voidMemos")
	$entry.setView($view)

	$view:=cs:C1710.sfw_definitionView.new("creditMemosHistory"; "Legacy history (before go-live)"; "derivedFrom:main"; $entry)
	$view.setSubset("legacyHistory")
	$entry.setView($view)


	// posted here or open from legacy
Function activeMemos()->$memos : cs:C1710.CreditMemoSelection
	$memos:=This:C1470.query("status = :1"; "Posted")

Function openMemos()->$memos : cs:C1710.CreditMemoSelection
	var $memo : cs:C1710.CreditMemoEntity
	$memos:=This:C1470.newSelection()
	For each ($memo; This:C1470.query("status = :1"; "Posted"))
		If (cs:C1710.ga_creditMemos.me.creditLeft($memo)>0)
			$memos.add($memo)
		End if
	End for each

Function legacyCredits()->$memos : cs:C1710.CreditMemoSelection
	$memos:=This:C1470.query("isLegacy = :1"; True:C214)

Function voidMemos()->$memos : cs:C1710.CreditMemoSelection
	$memos:=This:C1470.query("status = :1"; "Void")

	// the credit memos imported by the old QA import, before Phase 1d (no status)
Function legacyHistory()->$memos : cs:C1710.CreditMemoSelection
	$memos:=This:C1470.query("status = :1"; "")
