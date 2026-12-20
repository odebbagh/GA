// SupplierTransaction: one row per supplier document in the books (bill, supplier credit, bill
// payment, check, credit-card expense), written by ga_supplierTransactions. Two entries list it, as
// in the client's mockups:
// - Expense Transactions (expenseTransactions): every document, with its total before tax and with
//   tax, and its status; action "Pay bill...";
// - Payables (payables, declared in goldenAltos_definition): only what is still open, with its open
//   balance, due date and days past due; a bill fully paid or a credit used up drops off.
// Rows are read-only: the panel shows the row and opens the real document.
// Amounts are signed as what we owe: a bill is +, a supplier credit or a payment is -. The open
// balances of a supplier added together give what we owe it.
Class extends DataClass


local Function entryDefinition()->$entry : cs.sfw_definitionEntry
	$entry:=cs.sfw_definitionEntry.new("expenseTransactions"; ["accountsPayable"]; "Expense Transactions"; "Transaction")
	$entry.setDataclass("SupplierTransaction")
	$entry.setToolbarLabel("Expense Trans")
	$entry.setDisplayOrder(-142)
	$entry.setIcon("image/entry/invoice-white-50x50.png")
	This._common($entry)
	$entry.setLBItemsColumn("amountBeforeTax"; "Before tax"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00;-###,###,##0.00;0.00")
	$entry.setLBItemsColumn("status"; "Status"; "width:85")
	$entry.setLBItemsColumn("openBalance"; "Open balance"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00;-###,###,##0.00;")
	This._moreColumns($entry)
	$entry.setMainViewLabel("All transactions")
	This._typeViews($entry; "")

	// the second entry on the same rows: what is still open
Function payablesEntry()->$entry : cs.sfw_definitionEntry
	var $view : cs.sfw_definitionView
	$entry:=cs.sfw_definitionEntry.new("payables"; ["accountsPayable"]; "Payables"; "Open item")
	$entry.setDataclass("SupplierTransaction")
	$entry.setToolbarLabel("Payables")
	$entry.setDisplayOrder(-143)
	$entry.setIcon("image/entry/financialReport-white-50x50.png")
	This._common($entry)
	$entry.setLBItemsColumn("openBalance"; "Open balance"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00;-###,###,##0.00;")
	$entry.setLBItemsColumn("status"; "Status"; "width:90")
	This._moreColumns($entry)
	$entry.setLBItemsColumn("discountText"; "Discount"; "width:110")
	$entry.setSubset("openItems")
	$entry.setMainViewLabel("All open items")
	This._typeViews($entry; "open")
	$view:=cs.sfw_definitionView.new("payablesPastDue"; "Past due bills"; "derivedFrom:main"; $entry)
	$view.setSubset("pastDueBills")
	$entry.setView($view)
	$view:=cs.sfw_definitionView.new("payablesDiscounts"; "Discounts about to expire"; "derivedFrom:main"; $entry)
	$view.setSubset("discountBills")
	$entry.setView($view)

Function _common($entry : cs.sfw_definitionEntry)
	var $filter : cs.sfw_definitionFilter
	$entry.setPanel("panel_supplierTransaction")
	$entry.setPanelPage(1; ""; "Transaction")
	$entry.setAddable(False)

	// the search box searches these (sfw_searchEngine uses searchfields, not searchbox fields)
	$entry.setSearchField("attribute:number"; "tag:Number"; "popupDescription:the document number")
	$entry.setSearchField("attribute:reference"; "tag:Reference"; "popupDescription:the supplier's invoice number, the buy order or the check number")
	$entry.setSearchField("path:supplier.name"; "tag:Supplier"; "placeholder:supplierName"; "popupDescription:the supplier name")

	// narrow columns first: the list pane is about 460 px wide
	$entry.setLBItemsColumn("docDate"; "Date"; "width:70"; "type:date")
	$entry.setLBItemsColumn("kind"; "Type"; "width:75")
	$entry.setLBItemsColumn("number"; "No."; "width:50"; "right"; "headerRight")
	$entry.setLBItemsColumn("supplierName"; "Payee"; "width:100")
	$entry.setLBItemsColumn("amount"; "Total"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00;-###,###,##0.00;0.00")

	$entry.setLBItemsOrderBy("docDate desc")
	$entry.setLBItemsOrderBy("number desc")
	$entry.setLBItemsOrderBy("supplier.name")
	$entry.setLBItemsCounter("###0###0##0 ^1;;"; "unit1:transaction"; "unitN:transactions")

	$filter:=cs.sfw_definitionFilter.new("filterTransactionSupplier")
	$filter.setDefaultTitle("Supplier")
	$filter.setFilterByLinkedEntity("Supplier"; "UUID_Supplier"; ""; "supplier")
	$filter.setOrderForItems("name")
	$filter.setAttributeLabelForItem("name")
	$entry.addFilter($filter)

	$entry.setItemAction("Open the document"; "SupplierTransaction_open"; "activateIf:(Form.current_item#Null)")
	$entry.setItemAction("Pay bill..."; "SupplierTransaction_payBill"; "activateIf:(Form.current_item#Null) && (Form.current_item.kind=\"Bill\") && (Form.current_item.openBalance>0)")
	// select several open bills (Ctrl / Shift-click) to pay them: one payment per supplier
	$entry.allowMultiSelectionInLB("###,###,##0 ^1;;"; "unit1:row selected"; "unitN:rows selected"; "nbMinimum:2")  // sfw needs the counter (error without it)
	$entry.setItemListAction("Pay the selected bills..."; "_ga_paySelectedBills"; "scope:oneOrMoreListItemsSelected")
	$entry.setItemListAction("Payables aging report..."; "SupplierTransaction_aging")  // no "/" or "(" in a menu label
	$entry.setItemListAction("Export to Excel..."; "SupplierTransaction_export")
	$entry.setItemListAction("Rebuild the list..."; "_fix_supplierTransactions")
	$entry.activateFavorite()

Function _moreColumns($entry : cs.sfw_definitionEntry)
	$entry.setLBItemsColumn("dueDate"; "Due"; "width:72"; "type:date")
	$entry.setLBItemsColumn("daysPastDue"; "Days late"; "width:60"; "type:num"; "right"; "headerRight"; "format:###0;;")
	$entry.setLBItemsColumn("reference"; "Reference"; "width:110")

	// the Type choice of the mockups, as views
Function _typeViews($entry : cs.sfw_definitionEntry; $prefix : Text)
	var $view : cs.sfw_definitionView
	var $kind : Text
	var $kinds : Collection
	$kinds:=($prefix="open") ? ["Bill"; "Supplier credit"] : ["Bill"; "Supplier credit"; "Bill payment"; "Check"; "Credit card"]
	For each ($kind; $kinds)
		$view:=cs.sfw_definitionView.new($prefix+"Sup"+Replace string($kind; " "; "")+"s"; $kind+"s"; "derivedFrom:main"; $entry)
		$view.setSubset((($prefix="open") ? "open" : "all")+Replace string($kind; " "; "")+"s")
		$entry.setView($view)
	End for each


	// MARK: - Subsets

Function openItems()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("isOpen = :1"; True)

Function allBills()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("kind = :1"; "Bill")

Function allSuppliercredits()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("kind = :1"; "Supplier credit")

Function allBillpayments()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("kind = :1"; "Bill payment")

Function allChecks()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("kind = :1"; "Check")

Function allCreditcards()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("kind = :1"; "Credit card")

Function openBills()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("isOpen = :1 AND kind = :2"; True; "Bill")

Function openSuppliercredits()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("isOpen = :1 AND kind = :2"; True; "Supplier credit")

Function pastDueBills()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("isOpen = :1 AND kind = :2 AND dueDate < :3 AND dueDate # :4"; True; "Bill"; Current date; !00-00-00!)

	// open bills whose early-payment discount can still be taken, within the next 10 days
	// (legacy's "discounts about to expire" list, which never matched anything because of a
	// sign error in its query)
Function discountBills()->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("isOpen = :1 AND kind = :2 AND discountDate >= :3 AND discountDate <= :4"; True; "Bill"; Current date; Add to date(Current date; 0; 0; 10)).orderBy("discountDate asc")

	// the open items of one supplier, oldest first
Function openOf($supplierUUID : Text)->$rows : cs.SupplierTransactionSelection
	$rows:=This.query("isOpen = :1 AND UUID_Supplier = :2"; True; $supplierUUID).orderBy("dueDate asc, number asc")
