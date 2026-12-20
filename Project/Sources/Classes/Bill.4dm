// Bill: a supplier bill (kind "Bill") or a supplier credit (kind "Credit"), Phase 2. See ga_bills
// for the accounting.
// - billNum: its number (counters "Bill" and "SupplierCredit"); supplierRef: the supplier's own
//   invoice (or credit) number; billStmp: its date; dueStmp / discountStmp: when it must be paid,
//   and paid by to get discountPercent off (from its terms, moreData.terms).
// - UUID_Supplier; UUID_BuyingOrder: the buy order it was filled from (none for rent, utilities...);
//   UUID_PaymentTerm: the supplier's term it took (empty when the terms came from the buy order).
// - lines (BillLine): what is billed, each on its account, tax on the line; billTotal, taxTotal.
// - status: "" new, Posted (saved = posted) or Void. postedTotal: the total of the entry.
// Two entries list it: Bills (here) and Supplier credits (creditsEntry, declared in
// goldenAltos_definition).
Class extends DataClass


local Function entryDefinition()->$entry : cs.sfw_definitionEntry
	var $view : cs.sfw_definitionView

	$entry:=cs.sfw_definitionEntry.new("bills"; ["accountsPayable"]; "Bills"; "Bill")
	$entry.setDataclass("Bill")
	$entry.setToolbarLabel("Bills")
	$entry.setDisplayOrder(-130)
	$entry.setIcon("image/entry/invoice-white-50x50.png")
	This._common($entry)
	$entry.setLBItemsColumn("dueDate"; "Due"; "width:70"; "type:date")
	$entry.setLBItemsColumn("stateText"; "Status"; "width:80")
	$entry.setLBItemsColumn("boNumberText"; "BO"; "width:55")
	$entry.setSubset("activeBills")
	$entry.setMainViewLabel("Bills")

	$entry.setItemAction("Pay this bill..."; "Bill_pay"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && (Form.current_item.kind=\"Bill\") && (Form.current_item.openAmount>0)")
	$entry.setItemAction("Void the bill..."; "Bill_void"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && Form.current_item.canVoid")
	$entry.allowMultiSelectionInLB("###,###,##0 ^1;;"; "unit1:bill selected"; "unitN:bills selected"; "nbMinimum:2")  // sfw needs the counter (error without it)
	$entry.setItemListAction("Pay the selected bills..."; "_ga_paySelectedBills"; "scope:oneOrMoreListItemsSelected")

	$view:=cs.sfw_definitionView.new("billsOpen"; "Unpaid bills"; "derivedFrom:main"; $entry)
	$view.setSubset("openBills")
	$entry.setView($view)
	$view:=cs.sfw_definitionView.new("billsVoid"; "Void bills"; "derivedFrom:main"; $entry)
	$view.setSubset("voidBills")
	$entry.setView($view)

	// the second entry on the same table: supplier credits
Function creditsEntry()->$entry : cs.sfw_definitionEntry
	var $view : cs.sfw_definitionView

	$entry:=cs.sfw_definitionEntry.new("supplierCredits"; ["accountsPayable"]; "Supplier credits"; "Supplier credit")
	$entry.setDataclass("Bill")
	$entry.setToolbarLabel("Supplier credits")
	$entry.setDisplayOrder(-131)
	$entry.setIcon("image/entry/invoice-white-50x50.png")
	This._common($entry)
	$entry.setLBItemsColumn("stateText"; "Status"; "width:90")
	$entry.setLBItemsColumn("openAmount"; "Left to use"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00;;")
	$entry.setSubset("activeCredits")
	$entry.setMainViewLabel("Supplier credits")

	$entry.setItemAction("Void the supplier credit..."; "Bill_void"; "activateIf:(Form.current_item#Null) && Not(Form.sfw.checkIsInModification()) && Form.current_item.canVoid")

	$view:=cs.sfw_definitionView.new("creditsOpen"; "Credits not used up"; "derivedFrom:main"; $entry)
	$view.setSubset("openCredits")
	$entry.setView($view)
	$view:=cs.sfw_definitionView.new("creditsVoid"; "Void supplier credits"; "derivedFrom:main"; $entry)
	$view.setSubset("voidCredits")
	$entry.setView($view)

Function _common($entry : cs.sfw_definitionEntry)
	var $filter : cs.sfw_definitionFilter

	$entry.setSearchField("attribute:billNum"; "tag:Number"; "popupDescription:the number")
	$entry.setSearchField("attribute:supplierRef"; "tag:Ref"; "placeholder:supplierRef"; "popupDescription:the supplier's invoice or credit number")
	$entry.setSearchField("path:supplier.name"; "tag:Supplier"; "placeholder:supplierName"; "popupDescription:the supplier name")
	$entry.setSearchField("path:buyingOrder.boNumber"; "tag:BO"; "placeholder:boNumber"; "popupDescription:the buy order")

	$entry.setPanel("panel_bill")
	$entry.setPanelPage(1; ""; "Main")

	// narrow columns: the list pane is about 460 px wide
	$entry.setLBItemsColumn("billNum"; "#"; "width:45"; "right"; "headerRight")
	$entry.setLBItemsColumn("billDate"; "Date"; "width:70"; "type:date")
	$entry.setLBItemsColumn("supplierName"; "Supplier"; "width:110")
	$entry.setLBItemsColumn("supplierRef"; "Ref"; "width:70")
	$entry.setLBItemsColumn("billTotal"; "Total"; "width:80"; "type:num"; "right"; "headerRight"; "format:###,###,##0.00")

	$entry.setLBItemsOrderBy("billStmp desc")
	$entry.setLBItemsOrderBy("billNum desc")
	$entry.setLBItemsOrderBy("supplier.name")
	$entry.setLBItemsCounter("###0###0##0 ^1;;"; "unit1:document"; "unitN:documents")

	$filter:=cs.sfw_definitionFilter.new("filterBillSupplier")
	$filter.setDefaultTitle("Supplier")
	$filter.setFilterByLinkedEntity("Supplier"; "UUID_Supplier"; ""; "supplier")
	$filter.setOrderForItems("name")
	$filter.setAttributeLabelForItem("name")
	$entry.addFilter($filter)

	$entry.enableTransaction()
	$entry.activateFavorite()


	// MARK: - Subsets

Function activeBills()->$bills : cs.BillSelection
	$bills:=This.query("kind = :1 AND status # :2"; "Bill"; "Void")

Function openBills()->$bills : cs.BillSelection
	var $bill : cs.BillEntity
	$bills:=This.newSelection()
	For each ($bill; This.query("kind = :1 AND status = :2"; "Bill"; "Posted"))
		If (cs.ga_bills.me.openAmount($bill)>0)
			$bills.add($bill)
		End if
	End for each

Function voidBills()->$bills : cs.BillSelection
	$bills:=This.query("kind = :1 AND status = :2"; "Bill"; "Void")

Function activeCredits()->$bills : cs.BillSelection
	$bills:=This.query("kind = :1 AND status # :2"; "Credit"; "Void")

Function openCredits()->$bills : cs.BillSelection
	var $bill : cs.BillEntity
	$bills:=This.newSelection()
	For each ($bill; This.query("kind = :1 AND status = :2"; "Credit"; "Posted"))
		If (cs.ga_bills.me.openAmount($bill)>0)
			$bills.add($bill)
		End if
	End for each

Function voidCredits()->$bills : cs.BillSelection
	$bills:=This.query("kind = :1 AND status = :2"; "Credit"; "Void")
