// DebitMemo: a customer debit memo (job 1i): the customer owes MORE (something forgotten on an
// invoice, a price correction upward, a fee). See ga_debitMemos for the accounting.
// - dmNum: its number (the "DebitMemo" counter); dmStmp: its date; reason: why; memo: free notes.
// - UUID_Customer; UUID_JobInvoice: the invoice it is added to (its open balance goes up, its PO is
//   billed), empty for a stand-alone memo (its own open item, collected with Receive payment).
// - lines (DebitMemoLine, table 224): what is billed, each on its account (Sales by default);
//   salesTax: the tax billed; dmTotal: lines + tax.
// - status: "" new, Posted (saved = posted) or Void. postedTotal: the total of the entry.
Class extends DataClass


local Function entryDefinition()->$entry : cs:C1710.sfw_definitionEntry
	var $view : cs:C1710.sfw_definitionView
	var $filter : cs:C1710.sfw_definitionFilter

	$entry:=cs:C1710.sfw_definitionEntry.new("debitMemos"; ["accounting"]; "Debit memos"; "Debit memo")
	$entry.setDataclass("DebitMemo")
	$entry.setToolbarLabel("Debit Memo")
	$entry.setDisplayOrder(-149)
	$entry.setIcon("image/entry/invoice-white-50x50.png")

	$entry.setSearchField("attribute:dmNum"; "tag:Number"; "popupDescription:the debit memo number")
	$entry.setSearchField("attribute:reason"; "tag:Reason"; "popupDescription:the reason")
	$entry.setSearchField("path:customer.name"; "tag:Customer"; "placeholder:customerName"; "popupDescription:the customer name")
	$entry.setSearchField("path:invoice.invoiceNumber"; "tag:Invoice"; "placeholder:invoiceNumber"; "popupDescription:the invoice it is added to")

	$entry.setPanel("panel_debitMemo")
	$entry.setPanelPage(1; ""; "Main")

	// narrow columns: the list pane is about 460 px wide
	$entry.setLBItemsColumn("dmNum"; "#"; "width:50"; "right"; "headerRight")
	$entry.setLBItemsColumn("debitMemoDate"; "Date"; "width:70"; "type:date")
	$entry.setLBItemsColumn("customerName"; "Customer"; "width:110")
	$entry.setLBItemsColumn("dmTotal"; "Total"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00")
	$entry.setLBItemsColumn("stateText"; "Status"; "width:80")
	$entry.setLBItemsColumn("invoiceNumberText"; "Invoice"; "width:70")
	$entry.setLBItemsColumn("reason"; "Reason"; "width:200")

	$entry.setLBItemsOrderBy("dmNum desc")
	$entry.setLBItemsOrderBy("dmStmp desc")
	$entry.setLBItemsCounter("###0###0##0 ^1;;"; "unit1:debit memo"; "unitN:debit memos")

	$filter:=cs:C1710.sfw_definitionFilter.new("filterDebitMemoCustomer")
	$filter.setDefaultTitle("Customer")
	$filter.setFilterByLinkedEntity("Customer"; "UUID_Customer"; ""; "customer")
	$filter.setOrderForItems("name")
	$filter.setAttributeLabelForItem("name")
	$entry.addFilter($filter)

	$entry.setSubset("activeMemos")
	$entry.setMainViewLabel("Debit memos")

	$entry.setItemAction("Print the debit memo"; "_ga_printDebitMemo"; "activateIf:(Form.current_item#Null) && (Form.current_item.status#\"\")")
	$entry.setItemAction("Void the debit memo..."; "DebitMemo_void"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && Form.current_item.canVoid")

	$entry.enableTransaction()
	$entry.activateFavorite()

	// MARK: -Views
	$view:=cs:C1710.sfw_definitionView.new("debitMemosOpen"; "Open (not collected)"; "derivedFrom:main"; $entry)
	$view.setSubset("openMemos")
	$entry.setView($view)

	$view:=cs:C1710.sfw_definitionView.new("debitMemosVoid"; "Void debit memos"; "derivedFrom:main"; $entry)
	$view.setSubset("voidMemos")
	$entry.setView($view)


Function activeMemos()->$memos : cs:C1710.DebitMemoSelection
	$memos:=This:C1470.query("status = :1"; "Posted")

	// stand-alone memos still owed
Function openMemos()->$memos : cs:C1710.DebitMemoSelection
	var $memo : cs:C1710.DebitMemoEntity
	$memos:=This:C1470.newSelection()
	For each ($memo; This:C1470.query("status = :1"; "Posted"))
		If (cs:C1710.ga_debitMemos.me.openAmount($memo)>0)
			$memos.add($memo)
		End if
	End for each

Function voidMemos()->$memos : cs:C1710.DebitMemoSelection
	$memos:=This:C1470.query("status = :1"; "Void")
