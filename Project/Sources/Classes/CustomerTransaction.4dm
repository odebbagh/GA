// CustomerTransaction: one row per customer document in the books (invoice, credit memo, debit
// memo, payment), written by ga_customerTransactions. Two entries list it, as in the client's mockups:
// - Sales Transactions (salesTransactions): every document, with its status;
// - Received Transactions (receivedTransactions, declared in goldenAltos_definition): only what
//   is still open, with its open balance; a document fully paid or applied drops off.
// Rows are read-only: the panel shows the row and opens the real document.
// Amounts are signed as the customer's balance sees them: an invoice or a debit memo is +, a credit memo or a
// payment is -. The open balances of a customer added together give what it owes.
Class extends DataClass


local Function entryDefinition()->$entry : cs.sfw_definitionEntry
	$entry:=cs.sfw_definitionEntry.new("salesTransactions"; ["accounting"]; "Sales Transactions"; "Transaction")
	$entry.setDataclass("CustomerTransaction")
	$entry.setToolbarLabel("Sales Trans")
	$entry.setDisplayOrder(-152)
	$entry.setIcon("image/entry/invoice-white-50x50.png")
	This._common($entry)
	$entry.setLBItemsColumn("status"; "Status"; "width:80")
	$entry.setLBItemsColumn("openBalance"; "Open balance"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00;-###,###,##0.00;")
	This._moreColumns($entry)
	$entry.setMainViewLabel("All transactions")
	This._typeViews($entry; "")
	$entry.setItemAction("Receive payment..."; "CustomerTransaction_receivePay"; "activateIf:(Form.current_item#Null) && (Form.current_item.kind=\"Invoice\") && (Form.current_item.openBalance>0)")
	
	// the second entry on the same rows: what is still open
Function receivedEntry()->$entry : cs.sfw_definitionEntry
	$entry:=cs.sfw_definitionEntry.new("receivedTransactions"; ["accounting"]; "Received Transactions"; "Open item")
	$entry.setDataclass("CustomerTransaction")
	$entry.setToolbarLabel("Receivables")
	$entry.setDisplayOrder(-153)
	$entry.setIcon("image/entry/financialReport-white-50x50.png")
	This._common($entry)
	$entry.setLBItemsColumn("openBalance"; "Open balance"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00;-###,###,##0.00;")
	$entry.setLBItemsColumn("status"; "Status"; "width:90")
	This._moreColumns($entry)
	$entry.setSubset("openItems")
	$entry.setMainViewLabel("All open items")
	This._typeViews($entry; "open")
	$entry.setItemAction("Receive payment..."; "CustomerTransaction_receivePay"; "activateIf:(Form.current_item#Null) && (Form.current_item.kind=\"Invoice\") && (Form.current_item.openBalance>0)")
	
Function _common($entry : cs.sfw_definitionEntry)
	var $filter : cs.sfw_definitionFilter
	$entry.setPanel("panel_customerTransaction")
	$entry.setPanelPage(1; ""; "Transaction")
	$entry.setAddable(False)
	
	// the search box searches these (sfw_searchEngine uses searchfields, not searchbox fields)
	$entry.setSearchField("attribute:number"; "tag:Number"; "popupDescription:the document number")
	$entry.setSearchField("attribute:reference"; "tag:Reference"; "popupDescription:the PO / reference")
	$entry.setSearchField("path:customer.name"; "tag:Customer"; "placeholder:customerName"; "popupDescription:the customer name")
	
	// narrow columns first: the list pane is about 460 px wide
	$entry.setLBItemsColumn("kind"; "Type"; "width:70")
	$entry.setLBItemsColumn("number"; "Num"; "width:58"; "right"; "headerRight")
	$entry.setLBItemsColumn("docDate"; "Date"; "width:70"; "type:date")
	$entry.setLBItemsColumn("customerName"; "Customer"; "width:87")
	$entry.setLBItemsColumn("amount"; "Amount"; "width:75"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00;-###,###,##0.00;0.00")
	
	$entry.setLBItemsOrderBy("docDate desc")
	$entry.setLBItemsOrderBy("number desc")
	$entry.setLBItemsOrderBy("customer.name")
	$entry.setLBItemsCounter("###0###0##0 ^1;;"; "unit1:transaction"; "unitN:transactions")
	
	$filter:=cs.sfw_definitionFilter.new("filterTransactionCustomer")
	$filter.setDefaultTitle("Customer")
	$filter.setFilterByLinkedEntity("Customer"; "UUID_Customer"; ""; "customer")
	$filter.setOrderForItems("name")
	$filter.setAttributeLabelForItem("name")
	$entry.addFilter($filter)
	
	$entry.setItemAction("Open the document"; "CustomerTransaction_open"; "activateIf:(Form.current_item#Null)")
	// select several open invoices (Ctrl / Shift-click) to record one payment per customer
	$entry.allowMultiSelectionInLB("###,###,##0 ^1;;"; "unit1:row selected"; "unitN:rows selected"; "nbMinimum:2")  // sfw needs the counter (error without it)
	$entry.setItemListAction("Receive payment for the selected invoices..."; "_ga_receiveSelectedInvoices"; "scope:oneOrMoreListItemsSelected")
	$entry.setItemListAction("Receivables aging report..."; "CustomerTransaction_aging")  // no "/" or "(" in a menu label: 4D reads "/R" as Ctrl+R, "(" greys the item
	$entry.setItemListAction("Customer statement..."; "CustomerTransaction_statement")
	$entry.setItemListAction("E-mail statements to customers..."; "CustomerTransaction_mailAll")
	$entry.setItemListAction("Export to Excel..."; "CustomerTransaction_export")
	$entry.setItemListAction("Rebuild the list..."; "_fix_customerTransactions")
	$entry.activateFavorite()
	
Function _moreColumns($entry : cs.sfw_definitionEntry)
	$entry.setLBItemsColumn("dueDate"; "Due"; "width:72"; "type:date")
	$entry.setLBItemsColumn("daysPastDue"; "Days late"; "width:60"; "type:num"; "right"; "headerRight"; "format:###0;;")
	$entry.setLBItemsColumn("reference"; "PO / Reference"; "width:110")
	
	// the Type choice of the mockups, as views
Function _typeViews($entry : cs.sfw_definitionEntry; $prefix : Text)
	var $view : cs.sfw_definitionView
	var $kind : Text
	For each ($kind; ["Invoice"; "Credit memo"; "Debit memo"; "Payment"])
		$view:=cs.sfw_definitionView.new($prefix+Replace string($kind; " "; "")+"s"; $kind+"s"; "derivedFrom:main"; $entry)
		$view.setSubset((($prefix="open") ? "open" : "all")+Replace string($kind; " "; "")+"s")
		$entry.setView($view)
	End for each 
	
	
	// MARK: - Subsets
	
Function openItems()->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("isOpen = :1"; True)
	
Function allInvoices()->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("kind = :1"; "Invoice")
	
Function allCreditmemos()->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("kind = :1"; "Credit memo")
	
Function allDebitmemos()->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("kind = :1"; "Debit memo")
	
Function allPayments()->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("kind = :1"; "Payment")
	
Function openInvoices()->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("isOpen = :1 AND kind = :2"; True; "Invoice")
	
Function openCreditmemos()->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("isOpen = :1 AND kind = :2"; True; "Credit memo")
	
Function openDebitmemos()->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("isOpen = :1 AND kind = :2"; True; "Debit memo")
	
Function openPayments()->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("isOpen = :1 AND kind = :2"; True; "Payment")
	
	// the open items of one customer, oldest first (statements)
Function openOf($customerUUID : Text)->$rows : cs.CustomerTransactionSelection
	$rows:=This.query("isOpen = :1 AND UUID_Customer = :2"; True; $customerUUID).orderBy("docDate asc, number asc")
