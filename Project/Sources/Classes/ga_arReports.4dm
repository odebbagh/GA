// ga_arReports: the A/R aging report and the customer statements (Phase 1e), from the rows of
// Sales / Received Transactions (CustomerTransaction, ga_customerTransactions).
//
// For someone new to accounting:
// - AGING sorts what customers owe by how late it is: "Current" (not yet due), then 1-30, 31-60,
//   61-90 and over 90 days after the DUE DATE (the invoice date + the customer's payment term).
//   An invoice of Sept 1 on "Net 30" is due Oct 1; on Nov 15 it is 45 days late: column 31-60.
//   Credits (credit memos, money received and not used yet) are aged by their own date.
// - The aging can be asked for any past date ("as of"): what was open that day. Payments and
//   credit memo applications made after that day do not count.
// - A STATEMENT is the letter sent to one customer listing what it still owes, with the same
//   aging. As in legacy (PrintAging / ARagingMessages), it ends with a reminder when something is
//   past due, else with a thank-you.
// - The aging total must match the books: the open invoices and credit memos are the balance of
//   the Accounts receivable account; the money not used yet is on Customer advances (see
//   ga_receivables). The report shows both comparisons.
singleton Class constructor
	This._money:="###,###,##0.00;-###,###,##0.00;0.00"
	This._noUUID:="0"*32
	This.bucketLabels:=New collection("Current"; "1-30"; "31-60"; "61-90"; "Over 90")
	
	
	// MARK: - Open items
	
	// what was open on $asOf (today when empty), for every customer or one, ordered by customer,
	// date, number: {kind; number; date; due; reference; customerUUID; customer; amount; open;
	// daysLate; bucket (0 Current ... 4 Over 90)}
Function openItems($asOf : Date; $customerUUID : Text)->$items : Collection
	var $rows : cs.CustomerTransactionSelection
	var $row : cs.CustomerTransactionEntity
	var $open : Real
	var $today : Boolean
	$items:=New collection
	If ($asOf=!00-00-00!)
		$asOf:=Current date
	End if 
	$today:=($asOf>=Current date)
	$rows:=ds.CustomerTransaction.query("docDate <= :1 AND status # :2"; $asOf; "Void")
	If ($customerUUID#"") && ($customerUUID#This._noUUID)
		$rows:=$rows.query("UUID_Customer = :1"; $customerUUID)
	End if 
	If ($today)
		$rows:=$rows.query("isOpen = :1"; True)
	End if 
	For each ($row; $rows.orderBy("customer.name asc, docDate asc, number asc"))
		$open:=($today) ? $row.openBalance : This.openOn($row; $asOf)
		If ($open#0)
			$items.push(This._item($row; $open; $asOf))
		End if 
	End for each 
	
	// the open balance of a row on a past date (signed as the row)
Function openOn($row : cs.CustomerTransactionEntity; $asOf : Date)->$open : Real
	var $end : Integer
	var $invoice : cs.JobInvoiceEntity
	var $memo : cs.CreditMemoEntity
	var $debit : cs.DebitMemoEntity
	var $lines : cs.CustomerPaymentLineSelection
	var $items : cs.CMItemSelection
	$end:=cs.sfw_stmp.me.build($asOf; ?23:59:59?)
	Case of 
		: ($row.kind="Invoice")
			$invoice:=ds.JobInvoice.get($row.sourceUUID)
			If ($invoice=Null)
				return 
			End if 
			$lines:=cs.ga_receivables.me.linesOf($invoice.UUID; "").query("payment.paymentStmp <= :1"; $end)
			$items:=cs.ga_creditMemos.me.appliedToInvoice($invoice.UUID; "")
			$open:=cs.ga_receivables.me.startingBalance($invoice)+This._debitsBy($invoice.UUID; $asOf)-$lines.sum("amountApplied")-$lines.sum("discountTaken")-This._appliedBy($items; $end)
		: ($row.kind="Debit memo")
			// a stand-alone memo: its total less what payments dated by then collected
			$debit:=ds.DebitMemo.get($row.sourceUUID)
			$open:=cs.ga_debitMemos.me.openAmount($debit; $asOf)
		: ($row.kind="Credit memo")
			$memo:=ds.CreditMemo.get($row.sourceUUID)
			If ($memo=Null)
				return 
			End if 
			$items:=cs.ga_creditMemos.me.applicationsOf($memo.UUID)
			$open:=-(cs.ga_creditMemos.me.startingCredit($memo)-This._appliedBy($items; $end)-cs.ga_payables.me.refundedOnMemo($memo.UUID; $asOf))
		: ($row.kind="Payment")
			$open:=-cs.ga_customerTransactions.me.paymentCreditLeft(ds.CustomerPayment.get($row.sourceUUID); $asOf)
	End case 
	$open:=Round($open; 2)
	
	// one line per customer: {customerUUID; customer; buckets (5 amounts); total}
Function summary($items : Collection)->$lines : Collection
	var $item; $line : Object
	$lines:=New collection
	For each ($item; $items)
		$line:=$lines.query("customerUUID = :1"; $item.customerUUID).first()
		If ($line=Null)
			$line:=New object("customerUUID"; $item.customerUUID; "customer"; $item.customer; "buckets"; New collection(0; 0; 0; 0; 0); "total"; 0)
			$lines.push($line)
		End if 
		$line.buckets[$item.bucket]:=Round($line.buckets[$item.bucket]+$item.open; 2)
		$line.total:=Round($line.total+$item.open; 2)
	End for each 
	
	// the five bucket totals and the total of a list of items
Function totals($items : Collection)->$totals : Object
	var $item : Object
	$totals:=New object("buckets"; New collection(0; 0; 0; 0; 0); "total"; 0; "pastDue"; 0)
	For each ($item; $items)
		$totals.buckets[$item.bucket]:=Round($totals.buckets[$item.bucket]+$item.open; 2)
		$totals.total:=Round($totals.total+$item.open; 2)
		If (($item.kind="Invoice") || ($item.kind="Debit memo")) && ($item.daysLate>0)
			$totals.pastDue:=Round($totals.pastDue+$item.open; 2)
		End if 
	End for each 
	
	// the comparison with the books on $asOf: {ar: {glac; books; list; difference}; advances: {...}}
Function booksCheck($items : Collection; $asOf : Date)->$check : Object
	var $account : cs.GLAccountEntity
	$check:=New object
	$account:=cs.ga_ledger.me.defaultAccount("DefaultA/R"; "")
	$check.ar:=New object("label"; "Accounts receivable"; "glac"; ($account=Null) ? "" : $account.glac; \
		"books"; ($account=Null) ? 0 : cs.ga_ledger.me.accountBalance($account; $asOf; ""); \
		"list"; Round($items.query("kind # :1"; "Payment").sum("open"); 2))
	$check.ar.difference:=Round($check.ar.books-$check.ar.list; 2)
	// the part of it already there at the migration (recordLegacyGap): only the rest is new
	$check.ar.legacyGap:=This.legacyGap()
	$check.ar.unexplained:=Round($check.ar.difference-$check.ar.legacyGap.amount; 2)
	$account:=cs.ga_ledger.me.defaultAccount("DefaultCustomerAdvance"; "")
	// Customer advances is a liability: its balance is positive when we hold money; the list
	// shows that money as negative open balances
	$check.advances:=New object("label"; "Customer advances"; "glac"; ($account=Null) ? "" : $account.glac; \
		"books"; ($account=Null) ? 0 : cs.ga_ledger.me.accountBalance($account; $asOf; ""); \
		"list"; -Round($items.query("kind = :1"; "Payment").sum("open"); 2))
	$check.advances.difference:=Round($check.advances.books-$check.advances.list; 2)
	
	
	// MARK: - The legacy gap
	
	// The A/R account and the legacy open invoices did not agree at the migration (decision #3 of
	// Documentation/accounting_plan.md, for the accountant). That difference is recorded once
	// (sfw_Setting "ARLegacyGap", data {amount; at; by}), by _fix_customerTransactions after an
	// import, so the self-check (ga_demoCheck.checkReceivablesData) and the aging report can tell
	// it from a new difference: every document posted in the app moves the account and the list
	// together, so the difference must stay the same.
Function legacyGap()->$gap : Object
	var $setting : cs.sfw_SettingEntity
	$setting:=ds.sfw_Setting.query("ident = :1"; "ARLegacyGap").first()
	If ($setting=Null) || ($setting.data=Null)
		$gap:=New object("recorded"; False; "amount"; 0; "at"; ""; "by"; "")
	Else 
		$gap:=New object("recorded"; True; "amount"; Round(Num($setting.data.amount); 2); "at"; String($setting.data.at); "by"; String($setting.data.by))
	End if 
	
	// records today's difference between the A/R account and the open items as the legacy gap
Function recordLegacyGap()->$amount : Real
	var $setting : cs.sfw_SettingEntity
	var $check : Object
	$check:=This.booksCheck(This.openItems(Current date; ""); Current date)
	$amount:=$check.ar.difference
	$setting:=ds.sfw_Setting.query("ident = :1"; "ARLegacyGap").first()
	If ($setting=Null)
		$setting:=ds.sfw_Setting.new()
		$setting.ident:="ARLegacyGap"
		$setting.name:="A/R gap found at the migration"
	End if 
	$setting.data:=New object("amount"; $amount; "at"; String(Current date)+" "+String(Current time; HH MM); "by"; String(cs.sfw_userManager.me.info.name))
	$setting.stmpLastModif:=cs.sfw_stmp.me.now()
	$setting.save()
	
	
	// MARK: - Aging report
	
	// the A/R aging as a Write Pro document (landscape): itemized (every open item under its
	// customer) or summary (one line per customer), then the comparison with the books
Function agingDocument($items : Collection; $asOf : Date; $summary : Boolean)->$doc : Object
	var $range; $table; $row; $item; $line; $totals; $check : Object
	var $lines : Collection
	var $customer : Text
	var $n; $i : Integer
	var $customerItems : Collection
	$doc:=This._newDocument(True)
	_wpLine($doc; "Golden Altos Corp. - A/R aging "+($summary ? "summary" : "detail")+" as of "+String($asOf); 14; True)
	_wpLine($doc; "Aged by due date. Credits (credit memos, money not used yet) aged by their date. Printed "+String(Current date)+" "+String(Current time; HH MM); 8; False)
	_wpLine($doc; ""; 6; False)
	$range:=WP Text range($doc; wk end text; wk end text)
	$table:=WP Insert table($range; wk append; wk include in range)
	If ($summary)
		$row:=WP Table append row($table; "Customer"; "Current"; "1-30"; "31-60"; "61-90"; "Over 90"; "Total")
		$n:=1
		For each ($line; This.summary($items))
			$row:=WP Table append row($table; $line.customer; This._m($line.buckets[0]); This._m($line.buckets[1]); This._m($line.buckets[2]); This._m($line.buckets[3]); This._m($line.buckets[4]); This._m($line.total))
			WP SET ATTRIBUTES($row; wk font bold; False)
			$n+=1
		End for each 
	Else 
		$row:=WP Table append row($table; "Type"; "Num"; "Date"; "Due"; "PO / Ref"; "Current"; "1-30"; "31-60"; "61-90"; "Over 90"; "Open")
		$n:=1
		For each ($customer; $items.distinct("customerUUID"))
			$customerItems:=$items.query("customerUUID = :1"; $customer)
			$row:=WP Table append row($table; $customerItems[0].customer; ""; ""; ""; ""; ""; ""; ""; ""; ""; "")
			WP SET ATTRIBUTES($row; wk font bold; True)
			WP SET ATTRIBUTES($row; wk background color; "#EEEEEE")
			$n+=1
			For each ($item; $customerItems)
				$row:=WP Table append row($table; $item.kind; $item.number; String($item.date); This._d($item.due); $item.reference; \
					This._b($item; 0); This._b($item; 1); This._b($item; 2); This._b($item; 3); This._b($item; 4); This._m($item.open))
				WP SET ATTRIBUTES($row; wk font bold; False)
				WP SET ATTRIBUTES($row; wk background color; "#FFFFFF")
				$n+=1
			End for each 
			$totals:=This.totals($customerItems)
			$row:=WP Table append row($table; "Total "+$customerItems[0].customer; ""; ""; ""; ""; \
				This._m($totals.buckets[0]); This._m($totals.buckets[1]); This._m($totals.buckets[2]); This._m($totals.buckets[3]); This._m($totals.buckets[4]); This._m($totals.total))
			WP SET ATTRIBUTES($row; wk font bold; True)
			WP SET ATTRIBUTES($row; wk background color; "#FFFFFF")
			$n+=1
		End for each 
	End if 
	$totals:=This.totals($items)
	If ($summary)
		$row:=WP Table append row($table; "TOTAL"; This._m($totals.buckets[0]); This._m($totals.buckets[1]); This._m($totals.buckets[2]); This._m($totals.buckets[3]); This._m($totals.buckets[4]); This._m($totals.total))
		_wpFitColumns($table; New collection(8; 2.6; 2.6; 2.6; 2.6; 2.6; 2.8); "#C0C0C0")
		For ($i; 2; 7)
			WP SET ATTRIBUTES(WP Table get columns($table; $i); wk text align; wk right)
		End for 
	Else 
		$row:=WP Table append row($table; "TOTAL"; ""; ""; ""; ""; This._m($totals.buckets[0]); This._m($totals.buckets[1]); This._m($totals.buckets[2]); This._m($totals.buckets[3]); This._m($totals.buckets[4]); This._m($totals.total))
		_wpFitColumns($table; New collection(2.2; 1.4; 1.9; 1.9; 2.6; 2.2; 2.2; 2.2; 2.2; 2.2; 2.4); "#C0C0C0")
		For ($i; 6; 11)
			WP SET ATTRIBUTES(WP Table get columns($table; $i); wk text align; wk right)
		End for 
	End if 
	WP SET ATTRIBUTES($row; wk font bold; True)
	WP SET ATTRIBUTES(WP Table get rows($table; 1); wk font bold; True)
	WP SET ATTRIBUTES($table; wk header row count; 1)
	
	_wpLine($doc; ""; 6; False)
	$check:=This.booksCheck($items; $asOf)
	_wpLine($doc; "Check with the books on "+String($asOf); 10; True)
	For each ($line; New collection($check.ar; $check.advances))
		_wpLine($doc; $line.label+" account "+$line.glac+": "+String($line.books; This._money)+"   -   this report: "+String($line.list; This._money)+"   -   difference: "+String($line.difference; This._money); 9; False)
	End for each 
	If ($check.ar.legacyGap.recorded) && ($check.ar.legacyGap.amount#0)
		_wpLine($doc; "Of the Accounts receivable difference, "+String($check.ar.legacyGap.amount; This._money)+" was already there at the migration (legacy figures, recorded "+$check.ar.legacyGap.at+"); new difference: "+String($check.ar.unexplained; This._money)+"."; 8; False)
	End if 
	If ($check.ar.unexplained#0)
		_wpLine($doc; "A new difference on Accounts receivable usually comes from entries posted by hand on that account (Journal Entries)."; 8; False)
	End if 
	This._sameFont($doc)
	
	// the rows of the aging for Excel: itemized or summary
Function agingRows($items : Collection; $summary : Boolean)->$rows : Collection
	var $item; $line : Object
	$rows:=New collection
	If ($summary)
		For each ($line; This.summary($items))
			$rows.push(New object("customer"; $line.customer; "b0"; $line.buckets[0]; "b1"; $line.buckets[1]; "b2"; $line.buckets[2]; "b3"; $line.buckets[3]; "b4"; $line.buckets[4]; "total"; $line.total))
		End for each 
	Else 
		For each ($item; $items)
			$rows.push(New object("customer"; $item.customer; "kind"; $item.kind; "number"; $item.number; "date"; String($item.date); "due"; This._d($item.due); \
				"reference"; $item.reference; "daysLate"; $item.daysLate; \
				"b0"; This._bn($item; 0); "b1"; This._bn($item; 1); "b2"; This._bn($item; 2); "b3"; This._bn($item; 3); "b4"; This._bn($item; 4); "total"; $item.open))
		End for each 
	End if 
	
	
	// MARK: - Statements
	
	// the customers to send a statement to: an open balance above 0, an e-mail address for
	// statements, and not turned off in legacy (EmailARNotice): {customer; email; total}
Function statementRecipients($asOf : Date)->$list : Collection
	var $line : Object
	var $customer : cs.CustomerEntity
	var $legacy : Object
	$list:=New collection
	For each ($line; This.summary(This.openItems($asOf; "")))
		If ($line.total<=0)
			continue
		End if 
		$customer:=ds.Customer.get($line.customerUUID)
		If ($customer=Null) || (String($customer.statementEmail)="")
			continue
		End if 
		$legacy:=($customer.moreData=Null) ? Null : $customer.moreData.legacyAR
		If ($legacy#Null) && ($legacy.EmailARNotice#Null) && Not(Bool($legacy.EmailARNotice))
			continue
		End if 
		$list.push(New object("customer"; $customer; "email"; $customer.statementEmail; "total"; $line.total))
	End for each 
	
	// the statement letter of one customer on $asOf (Write Pro, portrait); Null when nothing is open
Function statementDocument($customer : cs.CustomerEntity; $asOf : Date)->$doc : Object
	var $items : Collection
	var $item; $totals; $range; $table; $row; $contact : Object
	var $i; $n : Integer
	var $addressLine : Text
	If ($customer=Null)
		return 
	End if 
	If ($asOf=!00-00-00!)
		$asOf:=Current date
	End if 
	$items:=This.openItems($asOf; $customer.UUID)
	If ($items.length=0)
		return 
	End if 
	$totals:=This.totals($items)
	$contact:=This.contactOf($customer)
	$doc:=This._newDocument(False)
	_wpLine($doc; "Golden Altos Corp."; 16; True)
	_wpLine($doc; "Accounts Receivable"; 11; True)
	_wpLine($doc; "Dated: "+String($asOf); 10; False)
	_wpLine($doc; ""; 8; False)
	_wpLine($doc; "To: "+(($contact.name="") ? "Accounts Payable," : $contact.name); 10; False)
	_wpLine($doc; $customer.name; 10; True)
	For each ($addressLine; $contact.address)
		_wpLine($doc; $addressLine; 10; False)
	End for each 
	_wpLine($doc; ""; 8; False)
	If ($contact.firstName#"")
		_wpLine($doc; "Dear "+$contact.firstName+","; 10; False)
		_wpLine($doc; ""; 6; False)
	End if 
	_wpLine($doc; "Please find below a statement of aging of your payables to us."; 10; False)
	_wpLine($doc; ""; 6; False)
	
	$range:=WP Text range($doc; wk end text; wk end text)
	$table:=WP Insert table($range; wk append; wk include in range)
	$row:=WP Table append row($table; "Type"; "Num"; "Date"; "Due"; "Your PO / Ref"; "Amount"; "Open balance"; "Days late")
	$n:=1
	For each ($item; $items)
		$row:=WP Table append row($table; $item.kind; $item.number; String($item.date); This._d($item.due); $item.reference; This._m($item.amount); This._m($item.open); ($item.daysLate>0) ? String($item.daysLate) : "")
		WP SET ATTRIBUTES($row; wk font bold; False)
		If ($item.daysLate>0)
			WP SET ATTRIBUTES($row; wk text color; "#A00000")
		End if 
		$n+=1
	End for each 
	$row:=WP Table append row($table; "Total due"; ""; ""; ""; ""; ""; This._m($totals.total); "")
	WP SET ATTRIBUTES($row; wk font bold; True)
	WP SET ATTRIBUTES($row; wk text color; "#000000")
	WP SET ATTRIBUTES(WP Table get rows($table; 1); wk font bold; True)
	_wpFitColumns($table; New collection(2.3; 1.4; 2; 2; 3; 2.6; 2.8; 1.7); "#C0C0C0")
	For ($i; 6; 8)
		WP SET ATTRIBUTES(WP Table get columns($table; $i); wk text align; wk right)
	End for 
	WP SET ATTRIBUTES($table; wk header row count; 1)
	
	_wpLine($doc; ""; 6; False)
	$range:=WP Text range($doc; wk end text; wk end text)
	$table:=WP Insert table($range; wk append; wk include in range)
	$row:=WP Table append row($table; "Current"; "1-30 days late"; "31-60"; "61-90"; "Over 90"; "Total due")
	$row:=WP Table append row($table; This._m($totals.buckets[0]); This._m($totals.buckets[1]); This._m($totals.buckets[2]); This._m($totals.buckets[3]); This._m($totals.buckets[4]); This._m($totals.total))
	WP SET ATTRIBUTES($row; wk font bold; False; wk font family; "Arial"; wk font size; 8)  // else this last row keeps the default serif font
	WP SET ATTRIBUTES(WP Table get rows($table; 1); wk font bold; True)
	_wpFitColumns($table; New collection(1; 1; 1; 1; 1; 1); "#C0C0C0")
	WP SET ATTRIBUTES($table; wk text align; wk right)
	_wpLine($doc; "Terms: "+$contact.terms; 9; False)
	_wpLine($doc; ""; 8; False)
	
	_wpLine($doc; This.closingText($totals.pastDue); 10; False)
	_wpLine($doc; ""; 8; False)
	_wpLine($doc; "Sincerely,"; 10; False)
	_wpLine($doc; ""; 10; False)
	_wpLine($doc; String(cs.sfw_userManager.me.info.name); 10; False)
	_wpLine($doc; "Accounts Receivable - Golden Altos Corp."; 10; False)
	This._sameFont($doc)
	
	// the closing paragraph (legacy ARagingMessages): a reminder when invoices are past due
Function closingText($pastDue : Real)->$text : Text
	If ($pastDue>0)
		$text:="According to our records, "+This._m($pastDue)+" is past due. Perhaps there has been an oversight in the payment of the past-due invoices. "+\
			"To prevent the accrual of finance charges, please bring your account current at your earliest convenience. "+\
			"We thank you in advance for your prompt attention. Please call me if I can be of any assistance."
	Else 
		$text:="Your account is current: thank you for your business. Please call me if I can be of any assistance."
	End if 
	
	// the A/P contact of the customer (Contact titled "AP"), its billing address and its term:
	// {name; firstName; address (lines); terms}
Function contactOf($customer : cs.CustomerEntity)->$contact : Object
	var $ap : cs.ContactEntity
	var $address; $detail : Object
	var $line : Text
	$contact:=New object("name"; ""; "firstName"; ""; "address"; New collection; "terms"; "")
	$ap:=ds.Contact.query("UUID_Company = :1 AND title = :2"; $customer.UUID; "AP").first()
	If ($ap#Null)
		$contact.firstName:=Split string(String($ap.firstName); ";"; sk ignore empty strings+sk trim spaces).first() || ""
		$contact.name:=cs.sfw_string.me.trimSpace($contact.firstName+" "+(Split string(String($ap.lastName); ";"; sk ignore empty strings+sk trim spaces).first() || ""))
	End if 
	If ($customer.contactDetails#Null) && ($customer.contactDetails.addresses#Null)
		$address:=$customer.contactDetails.addresses.query("type = :1"; "billing").first() || $customer.contactDetails.addresses.query("type = :1"; "main").first()
		If ($address#Null) && ($address.detail#Null)
			$detail:=$address.detail
			$line:=String($detail.street_1 || $detail.street)
			If ($line#"")
				$contact.address.push($line)
			End if 
			If (String($detail.street_2)#"")
				$contact.address.push(String($detail.street_2))
			End if 
			$line:=cs.sfw_string.me.trimSpace(String($detail.city)+" "+String($detail.state)+" "+String($detail.postcode || $detail.zipCode))
			If ($line#"")
				$contact.address.push($line)
			End if 
			If (String($detail.country)#"")
				$contact.address.push(String($detail.country))
			End if 
		End if 
	End if 
	$contact.terms:=(cs.ga_invoicePosting.me.termOf($customer)=Null) ? "Net 30" : cs.ga_invoicePosting.me.termOf($customer).label
	
	// the statement as a PDF file (temporary folder), with the PDFs of its open invoices when
	// $withInvoices: {statement: 4D.File; invoices: collection of 4D.File; skipped: collection of numbers}
Function statementFiles($customer : cs.CustomerEntity; $asOf : Date; $withInvoices : Boolean)->$files : Object
	var $doc; $item : Object
	var $file : 4D.File
	var $invoice : cs.JobInvoiceEntity
	var $row : cs.CustomerTransactionEntity
	$files:=New object("statement"; Null; "invoices"; New collection; "skipped"; New collection)
	$doc:=This.statementDocument($customer; $asOf)
	If ($doc=Null)
		return 
	End if 
	$file:=This._tempPdf("Statement_"+This._safe(String($customer.code || $customer.name))+"_"+Replace string(Substring(String($asOf; ISO date); 1; 10); "-"; ""))
	WP EXPORT DOCUMENT($doc; $file.platformPath; wk pdf)
	$files.statement:=$file
	If (Not($withInvoices))
		return 
	End if 
	For each ($item; This.openItems($asOf; $customer.UUID).query("kind = :1"; "Invoice"))
		$row:=ds.CustomerTransaction.query("kind = :1 AND number = :2 AND UUID_Customer = :3"; "Invoice"; $item.number; $customer.UUID).first()
		$invoice:=($row=Null) ? Null : ds.JobInvoice.get($row.sourceUUID)
		If ($invoice=Null) || ($invoice.job=Null)
			$files.skipped.push($item.number)  // legacy invoice imported without its job: no layout here
			continue
		End if 
		$file:=This._tempPdf("Invoice_"+This._safe($invoice.invoiceNumber))
		WP EXPORT DOCUMENT(_ga_invoiceDocument($invoice); $file.platformPath; wk pdf)
		If ($file.exists)
			$files.invoices.push($file)
		Else 
			$files.skipped.push($item.number)
		End if 
	End for each 
	
	// e-mails the statement (and the open invoices) to the customer (ga_mail, Microsoft 365)
	// {success; statusText; skipped}
Function mailStatement($customer : cs.CustomerEntity; $asOf : Date; $withInvoices : Boolean)->$status : Object
	var $files; $mail : Object
	var $file : 4D.File
	var $contact : Object
	var $html : Text
	If (String($customer.statementEmail)="")
		return New object("success"; False; "statusText"; $customer.name+" has no e-mail for statements (customer card, Accounting tab).")
	End if 
	$files:=This.statementFiles($customer; $asOf; $withInvoices)
	If ($files.statement=Null)
		return New object("success"; False; "statusText"; $customer.name+" owes nothing on "+String($asOf)+".")
	End if 
	$contact:=This.contactOf($customer)
	$html:="<p>Dear "+(($contact.firstName="") ? "customer" : $contact.firstName)+",</p>"+\
		"<p>Please find attached our A/R aging statement as of "+String($asOf)+(($files.invoices.length>0) ? ", with the open invoices" : "")+".</p>"+\
		"<p>With best regards,<br>"+String(cs.sfw_userManager.me.info.name)+"<br>Accounts Receivable - Golden Altos Corp.</p>"
	$mail:=cs.ga_mail.me.newMail(Split string($customer.statementEmail; ";"; sk ignore empty strings+sk trim spaces); "Aging Statement - "+$customer.name; $html; New collection)
	cs.ga_mail.me.attachFile($mail; $files.statement)
	For each ($file; $files.invoices)
		cs.ga_mail.me.attachFile($mail; $file)
	End for each 
	$status:=cs.ga_mail.me.send($mail; New object("statement"; $customer.name; "asOf"; String($asOf)))
	$status.skipped:=$files.skipped
	
	
	// MARK: - Private
	
	// what debit memos dated on or before $asOf added to an invoice
Function _debitsBy($invoiceUUID : Text; $asOf : Date)->$amount : Real
	var $memo : cs.DebitMemoEntity
	For each ($memo; cs.ga_debitMemos.me.addedToInvoice($invoiceUUID; ""))
		If ($memo.debitMemoDate<=$asOf)
			$amount:=$amount+$memo.postedTotal
		End if 
	End for each 
	$amount:=Round($amount; 2)
	
Function _item($row : cs.CustomerTransactionEntity; $open : Real; $asOf : Date)->$item : Object
	var $days : Integer
	$item:=New object("kind"; $row.kind; "number"; $row.number; "date"; $row.docDate; "due"; $row.dueDate; "reference"; $row.reference; \
		"customerUUID"; $row.UUID_Customer; "customer"; $row.customerName; "amount"; $row.amount; "open"; $open; "daysLate"; 0; "bucket"; 0)
	If ($row.kind="Invoice") || ($row.kind="Debit memo")
		$days:=$asOf-(($row.dueDate=!00-00-00!) ? Add to date($row.docDate; 0; 0; 30) : $row.dueDate)
		$item.daysLate:=($days>0) ? $days : 0
	Else 
		$days:=$asOf-$row.docDate  // a credit: aged by its own date
	End if 
	Case of 
		: ($days<=0)
			$item.bucket:=0
		: ($days<=30)
			$item.bucket:=1
		: ($days<=60)
			$item.bucket:=2
		: ($days<=90)
			$item.bucket:=3
		Else 
			$item.bucket:=4
	End case 
	
	// what applications (CMItem) took off before the end of $end (no date: the memo's date)
Function _appliedBy($items : cs.CMItemSelection; $end : Integer)->$amount : Real
	var $item : cs.CMItemEntity
	For each ($item; $items)
		If ((($item.appliedStmp#0) ? $item.appliedStmp : $item.creditMemo.cmStmp)<=$end)
			$amount+=$item.amount
		End if 
	End for each 
	
Function _newDocument($landscape : Boolean)->$doc : Object
	$doc:=WP New("")
	WP SET ATTRIBUTES($doc; wk layout unit; wk unit cm)
	WP SET ATTRIBUTES($doc; wk font family; "Arial")
	WP SET ATTRIBUTES($doc; wk font size; 9)
	WP SET ATTRIBUTES($doc; wk text color; "#000000")
	// US Letter; landscape turns the page (Write Pro swaps width and height itself)
	WP SET ATTRIBUTES($doc; wk page width; "21.59cm")
	WP SET ATTRIBUTES($doc; wk page height; "27.94cm")
	WP SET ATTRIBUTES($doc; wk page orientation; $landscape ? wk landscape : wk portrait)
	WP SET ATTRIBUTES($doc; wk page margin left; "1.5cm")
	WP SET ATTRIBUTES($doc; wk page margin right; "1.5cm")
	WP SET ATTRIBUTES($doc; wk page margin top; "1.2cm")
	WP SET ATTRIBUTES($doc; wk page margin bottom; "1.2cm")
	
	// the paragraphs added after a table do not take the document font: set it on everything
Function _sameFont($doc : Object)
	WP SET ATTRIBUTES(WP Text range($doc; wk start text; wk end text); wk font family; "Arial")
	
Function _tempPdf($name : Text)->$file : 4D.File
	$file:=Folder(Temporary folder; fk platform path).folder("ga_statements").file($name+".pdf")
	$file.parent.create()
	If ($file.exists)
		$file.delete()
	End if 
	
Function _safe($text : Text)->$safe : Text
	var $i : Integer
	For ($i; 1; Length($text))
		If (Position($text[[$i]]; "/\\:*?\"<>| ")>0)
			$text[[$i]]:="-"
		End if 
	End for 
	$safe:=Substring($text; 1; 40)
	
Function _m($amount : Real)->$text : Text
	$text:=($amount=0) ? "" : String($amount; This._money)
	
Function _d($date : Date)->$text : Text
	$text:=($date=!00-00-00!) ? "" : String($date)
	
	// the amount of an item in bucket $i (text), else ""
Function _b($item : Object; $i : Integer)->$text : Text
	$text:=($item.bucket=$i) ? This._m($item.open) : ""
	
Function _bn($item : Object; $i : Integer)->$amount : Real
	$amount:=($item.bucket=$i) ? $item.open : 0
