//%attributes = {}
// _import_openPayables($options)
// Phase 2: the bills still to pay in legacy, as bills of the new application (Accounting > Bills,
// Payables), so they can be paid here (Pay bills). Reads openPayables from
// Project/imports/openingBalances_export.json (legacy _export_openingBalances: [BUY_ITEMS] with an
// invoice number and no paid date).
//
// For someone new to accounting: the opening entry already put the TOTAL we owe suppliers on the
// accounts payable account. This import brings the DETAIL behind that total - which supplier, which
// invoice, due when, how much is left - so the bills can be paid from here. Nothing is written to
// the books: the amount is already in the opening balance (counting it again would double it).
// Paying one of these bills later posts as any bill payment (Dr Accounts payable / Cr bank).
//
// In legacy a bill is a buy-order line with the supplier's invoice number; one supplier invoice
// can cover several lines. Here the rows with the same vendor and invoice number become ONE Bill:
//   isLegacy, status Posted, read-only; number: the next bill number; supplierRef: Invoice_num
//   supplier: the one of the buy order, else by name; buy order: when all its lines are on one
//   date: Invoice_date (else BillRecognitionDate); terms: the buy order's or the supplier's
//   (_import_supplierTerms), the legacy discount (Discount_rate %, Ddays) when there is one
//   lines: one per buy-order line (amount Line_total - TAX, tax TAX, on its Glac account, linked
//          to the line by Seq_Number), plus Freight on a line of its own
//   billTotal: what legacy billed (lines + freight); postedTotal: what is still owed
//          (Amt_outstanding: legacy partial payments and vendor debit memos are already off it)
//   moreData.legacyAP: every legacy value (paid, outstanding, OK to pay, disputed...)
// Legacy supplier credits (vendor debit memos, [CM_items] Tovendor) were always taken off one
// bill at once: they are inside Amt_outstanding, so there are no unused ones to bring over.
// A bill imported before and no longer open in the file is closed (paid in legacy since).
// Report: Project/imports/open_payables.txt, compared with the accounts payable balance.
// Re-runnable (bills matched on vendor + invoice number). Step of _import_accounting / _import_all
// after _import_openingBalances and _import_supplierTerms. $options (optional): {unattended: True}.
#DECLARE($options : Object)

var $file : 4D.File
var $data; $row; $group; $groups; $legacy; $save; $bySupplier : Object
var $rows; $keys; $problems; $report; $seen; $lines : Collection
var $bill : cs.BillEntity
var $line : cs.BillLineEntity
var $boLine : cs.BuyingOrderLineEntity
var $bo : cs.BuyingOrderEntity
var $supplier : cs.SupplierEntity
var $account; $ap : cs.GLAccountEntity
var $key; $name; $text : Text
var $periodEnd; $date : Date
var $created; $updated; $closed; $noSupplier; $n : Integer
var $open; $openTotal; $apBalance; $total : Real
var $supplierByName : Object
var $s : cs.SupplierEntity
var $sameBO : Boolean

$file:=Folder(fk database folder).folder("Project/imports").file("openingBalances_export.json")
If (Not($file.exists))
	_import_notify($options; "Import file not found: "+$file.platformPath+"\r\rRun _export_openingBalances (or _export_accounting) in the legacy application and copy the file here.")
	return
End if
$data:=JSON Parse($file.getText())
$periodEnd:=Date(Substring(String($data.periodEnd); 1; 10))
$rows:=($data.openPayables=Null) ? [] : $data.openPayables
$problems:=[]
$seen:=[]
$bySupplier:={}

// the suppliers by name, folded as _import_buyOrders does
$supplierByName:={}
For each ($s; ds.Supplier.all())
	$supplierByName[_import_foldName($s.name)]:=$s.UUID
	If (String($s.code)#"")
		$supplierByName["code:"+Lowercase($s.code)]:=$s.UUID
	End if
End for each

// the rows by vendor + invoice number
$groups:={}
$keys:=[]
For each ($row; $rows)
	$key:=_import_foldName(String($row.Vendor))+"|"+Uppercase(String($row.Invoice_num))
	If ($groups[$key]=Null)
		$groups[$key]:={rows: []; vendor: String($row.Vendor); invoice: String($row.Invoice_num)}
		$keys.push($key)
	End if
	$groups[$key].rows.push($row)
End for each

ds.startTransaction()
For each ($key; $keys)
	$group:=$groups[$key]
	// the buy-order lines, by their legacy sequence number
	$bo:=Null
	$sameBO:=True
	For each ($row; $group.rows)
		$boLine:=ds.BuyingOrderLine.query("legacySeqNum = :1"; Num($row.Seq_Number)).first()
		$row._boLineUUID:=($boLine=Null) ? "" : $boLine.UUID
		$row._divisionUUID:=($boLine=Null) ? "" : String($boLine.UUID_Division)
		If ($boLine#Null) && ($boLine.buyingOrder#Null)
			If ($bo=Null)
				$bo:=$boLine.buyingOrder
			Else
				$sameBO:=$sameBO && ($bo.UUID=$boLine.buyingOrder.UUID)
			End if
		End if
	End for each
	// the supplier: the buy order's, else by name or code
	$supplier:=Null
	If ($bo#Null) && ($bo.supplier#Null)
		$supplier:=$bo.supplier
	Else
		$name:=_import_foldName($group.vendor)
		Case of
			: ($supplierByName[$name]#Null)
				$supplier:=ds.Supplier.get($supplierByName[$name])
			: ($supplierByName["code:"+Lowercase($group.vendor)]#Null)
				$supplier:=ds.Supplier.get($supplierByName["code:"+Lowercase($group.vendor)])
		End case
	End if
	If ($supplier=Null)
		$noSupplier+=1
		$problems.push("Invoice "+$group.invoice+": supplier \""+$group.vendor+"\" not found - not imported ("+String($group.rows.sum("Amt_outstanding"); "###,###,##0.00")+" outstanding)")
		continue
	End if

	$bill:=ds.Bill.query("isLegacy = :1 AND moreData.legacyAP.key = :2"; True; $key).first()
	If ($bill=Null)
		$bill:=ds.Bill.new()
		$bill.kind:="Bill"
		$bill.billNum:=cs.ga_bills.me.nextNumber("Bill")
		$bill.UUID_PostedBy:="0"*32
		$bill.enteredBy:="legacy import"
		$created+=1
	Else
		$updated+=1
	End if
	$row:=$group.rows[0]
	$date:=Date(String($row.Invoice_date))
	If ($date=!00-00-00!)
		$date:=Date(String($row.BillRecognitionDate))
	End if
	$bill.UUID_Supplier:=$supplier.UUID
	$bill.UUID_BuyingOrder:=(($bo#Null) && $sameBO) ? $bo.UUID : ("0"*32)
	$bill.UUID_Division:=($row._divisionUUID="") ? ("0"*32) : $row._divisionUUID
	$bill.supplierRef:=$group.invoice
	$bill.billDate:=$date
	$bill.status:="Posted"
	$bill.isLegacy:=True
	$bill.memo:=Bool($row.Disputed_inv) ? "Disputed in legacy" : ""
	cs.ga_bills.me.setTerms($bill)
	If (Num($row.Discount_rate)>0)
		$bill.moreData.terms.discountPercent:=Num($row.Discount_rate)
		$bill.moreData.terms.discountDays:=Num($row.Ddays)
		$bill.moreData.terms.name:=cs.ga_bills.me.termsText($bill.moreData.terms)
		$bill.discountPercent:=Num($row.Discount_rate)
		cs.ga_bills.me.applyTerms($bill)
	End if
	$total:=Round($group.rows.sum("Line_total")+$group.rows.sum("Freight"); 2)
	$open:=Round($group.rows.sum("Amt_outstanding"); 2)
	$bill.billTotal:=$total
	$bill.taxTotal:=Round($group.rows.sum("TAX"); 2)
	$bill.postedTotal:=$open
	$bill.postedStmp:=0  // no journal entry here: the amount is in the opening balance
	$bill.moreData.legacyAP:={key: $key; vendor: $group.vendor; invoice: $group.invoice; \
		rows: $group.rows.copy(); \
		lineTotal: Round($group.rows.sum("Line_total"); 2); freight: Round($group.rows.sum("Freight"); 2); \
		paid: Round($group.rows.sum("T_paid"); 2); outstanding: $open; openBalance: $open; \
		okToPay: ($group.rows.query("OK_to_Pay = :1"; True).length>0); disputed: ($group.rows.query("Disputed_inv = :1"; True).length>0); \
		periodEnd: String($data.periodEnd); importedAt: cs.sfw_stmp.me.now()}
	$save:=$bill.save()
	If (Not($save.success))
		$problems.push("Invoice "+$group.invoice+" ("+$supplier.name+") could not be saved: "+String($save.statusText))
		continue
	End if

	// the lines, rewritten
	ds.BillLine.query("UUID_Bill = :1"; $bill.UUID).drop()
	$n:=0
	For each ($row; $group.rows)
		$account:=ds.GLAccount.query("glac = :1"; String($row.Glac)).first()
		If ($account=Null)
			$account:=cs.ga_ledger.me.defaultAccount("DefaultPurchases"; "")
			$problems.push("Invoice "+$group.invoice+": account \""+String($row.Glac)+"\" not found - Purchases used")
		End if
		$n+=1
		$line:=ds.BillLine.new()
		$line.UUID_Bill:=$bill.UUID
		$line.lineNum:=$n
		$line.description:="BO "+String($row.PO_NUM)+" (legacy line "+String($row.Seq_Number)+")"
		$line.quantity:=1
		$line.amount:=Round(Num($row.Line_total)-Num($row.TAX); 2)
		$line.unitPrice:=$line.amount
		$line.tax:=Round(Num($row.TAX); 2)
		$line.UUID_GLAccount:=($account=Null) ? ("0"*32) : $account.UUID
		$line.UUID_BuyingOrderLine:=($row._boLineUUID="") ? ("0"*32) : $row._boLineUUID
		$line.moreData:={}
		$line.save()
		If (Num($row.Freight)#0)
			$n+=1
			$line:=ds.BillLine.new()
			$line.UUID_Bill:=$bill.UUID
			$line.lineNum:=$n
			$line.description:="Freight - BO "+String($row.PO_NUM)
			$line.quantity:=1
			$line.amount:=Round(Num($row.Freight); 2)
			$line.unitPrice:=$line.amount
			$line.tax:=0
			$line.UUID_GLAccount:=($account=Null) ? ("0"*32) : $account.UUID
			$line.UUID_BuyingOrderLine:="0"*32
			$line.moreData:={}
			$line.save()
		End if
	End for each
	$seen.push($bill.UUID)
	$bySupplier[$supplier.name]:=Round(Num($bySupplier[$supplier.name])+$open; 2)
	$openTotal+=$open
End for each

// imported before, no longer open in legacy: paid there since
For each ($bill; ds.Bill.query("isLegacy = :1 AND moreData.legacyAP.openBalance # :2"; True; 0))
	If ($seen.indexOf($bill.UUID)=-1)
		$bill.moreData.legacyAP.openBalance:=0
		$bill.moreData.legacyAP.closedByImportAt:=cs.sfw_stmp.me.now()
		$bill.postedTotal:=cs.ga_bills.me.paidAmount($bill)  // nothing left to pay
		$bill.save()
		$closed+=1
	End if
End for each
ds.validateTransaction()
// the rows of Expense Transactions / Payables
cs.ga_supplierTransactions.me.rebuildAll()

// the reconciliation with the books
$ap:=cs.ga_ledger.me.defaultAccount("DefaultA/P"; "")
$apBalance:=($ap=Null) ? 0 : cs.ga_ledger.me.accountBalance($ap; $periodEnd; "")
$report:=[]
$report.push("OPEN PAYABLES (legacy bills still to pay) - "+String(Current date)+" "+String(Current time; HH MM))
$report.push("File: "+$file.platformPath+" - balances at the end of "+String($periodEnd))
$report.push("Bills: "+String($created+$updated)+" ("+String($created)+" created, "+String($updated)+" updated) from "+String($rows.length)+" legacy lines - supplier not found: "+String($noSupplier)+" - no longer open: "+String($closed))
$report.push("Still owed on the bills: "+String($openTotal; "###,###,##0.00")+" - accounts payable in the books ("+(($ap=Null) ? "no A/P account" : $ap.label)+") at "+String($periodEnd)+": "+String($apBalance; "###,###,##0.00")+"")
$report.push("Difference to explain: "+String(Round($apBalance-$openTotal; 2); "###,###,##0.00;-###,###,##0.00;0.00"))
$report.push("")
$report.push("PER SUPPLIER (still owed)")
For each ($key; OB Keys($bySupplier).orderBy(ck ascending))
	$report.push("  "+Substring($key+(" "*45); 1; 45)+String($bySupplier[$key]; "###,###,##0.00"))
End for each
If ($problems.length>0)
	$report.push("")
	$report.push("TO CHECK")
	For each ($text; $problems)
		$report.push("  "+$text)
	End for each
End if
$file.parent.file("open_payables.txt").setText($report.join("\r\n"))
_import_notify($options; $report.slice(2; 5).join("\r")+"\rReport: Project/imports/open_payables.txt")
