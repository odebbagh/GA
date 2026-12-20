// ga_apReports: the A/P aging report (Phase 2), the supplier side of ga_arReports.
//
// For someone new to accounting:
// - A/P AGING sorts what we owe suppliers by how late it is: "Current" (not yet due), then 1-30,
//   31-60, 61-90 and over 90 days after the DUE DATE (the bill date + the supplier's terms). A bill
//   of Sept 1 on "Net 30" is due Oct 1; on Nov 15 it is 45 days late: column 31-60. Supplier
//   credits not used yet are shown as "Current", negative.
// - The aging can be asked for any past date ("as of"): what was open that day; payments made
//   after that day do not count.
// - The total must match the Accounts payable account of the books: every bill, credit and payment
//   recorded here moves both together. The report shows the comparison; a difference usually comes
//   from a journal entry typed by hand on that account, or from the legacy takeover (open bills
//   imported while the opening balance of A/P came from legacy's own figure).
// The layout helpers (Write Pro document, money format) are those of ga_arReports.
singleton Class constructor
	This._noUUID:="0"*32
	This.bucketNames:=New collection("Current"; "1-30"; "31-60"; "61-90"; "Over 90")


	// what was open on $asOf (today when empty), for every supplier or one, ordered by supplier,
	// due date, number: {kind; number; date; due; reference; supplierUUID; supplier; open; daysLate;
	// bucket (0 Current ... 4 Over 90)}
Function openItems($asOf : Date; $supplierUUID : Text)->$items : Collection
	var $row : Object
	$items:=New collection
	For each ($row; cs.ga_supplierTransactions.me.aging($asOf).rows)
		If ($supplierUUID#"") && Not(cs.sfw_string.me.isAnEmptyUUID($supplierUUID)) && ($row.supplierUUID#$supplierUUID)
			continue
		End if
		$items.push(New object("kind"; $row.kind; "number"; String($row.number); "date"; $row.docDate; "due"; $row.dueDate; \
			"reference"; $row.reference; "supplierUUID"; $row.supplierUUID; "supplier"; $row.supplierName; \
			"open"; $row.open; "daysLate"; $row.daysLate; "bucket"; This.bucketNames.indexOf($row.bucket)))
	End for each

	// one line per supplier: {supplier; buckets (5); total}
Function summary($items : Collection)->$lines : Collection
	var $uuid : Text
	var $some : Collection
	var $totals : Object
	$lines:=New collection
	For each ($uuid; $items.distinct("supplierUUID"))
		$some:=$items.query("supplierUUID = :1"; $uuid)
		$totals:=This.totals($some)
		$lines.push(New object("supplier"; $some[0].supplier; "buckets"; $totals.buckets; "total"; $totals.total))
	End for each
	$lines:=$lines.orderBy("supplier asc")

	// the five bucket totals, the total and what is past due
Function totals($items : Collection)->$totals : Object
	var $item : Object
	$totals:=New object("buckets"; New collection(0; 0; 0; 0; 0); "total"; 0; "pastDue"; 0)
	For each ($item; $items)
		$totals.buckets[$item.bucket]:=Round($totals.buckets[$item.bucket]+$item.open; 2)
		$totals.total:=Round($totals.total+$item.open; 2)
		If ($item.daysLate>0)
			$totals.pastDue:=Round($totals.pastDue+$item.open; 2)
		End if
	End for each

	// the comparison with the Accounts payable account on $asOf: {label; glac; books; list; difference}
Function booksCheck($items : Collection; $asOf : Date)->$check : Object
	var $account : cs.GLAccountEntity
	$account:=cs.ga_ledger.me.defaultAccount("DefaultA/P"; "")
	$check:=New object("label"; "Accounts payable"; "glac"; ($account=Null) ? "" : $account.glac; \
		"books"; ($account=Null) ? 0 : cs.ga_ledger.me.accountBalance($account; $asOf; ""); \
		"list"; Round($items.sum("open"); 2))
	$check.difference:=Round($check.books-$check.list; 2)

	// the A/P aging as a Write Pro document (landscape): itemized or summary, then the check with the books
Function agingDocument($items : Collection; $asOf : Date; $summary : Boolean)->$doc : Object
	var $ar : cs.ga_arReports
	var $range; $table; $row; $item; $line; $totals; $check : Object
	var $supplier : Text
	var $i : Integer
	var $some : Collection
	$ar:=cs.ga_arReports.me
	$doc:=$ar._newDocument(True)
	_wpLine($doc; "Golden Altos Corp. - A/P aging "+($summary ? "summary" : "detail")+" as of "+String($asOf); 14; True)
	_wpLine($doc; "What we owe suppliers, aged by due date. Supplier credits not used yet are shown as current. Printed "+String(Current date)+" "+String(Current time; HH MM); 8; False)
	_wpLine($doc; ""; 6; False)
	$range:=WP Text range($doc; wk end text; wk end text)
	$table:=WP Insert table($range; wk append; wk include in range)
	If ($summary)
		$row:=WP Table append row($table; "Supplier"; "Current"; "1-30"; "31-60"; "61-90"; "Over 90"; "Total")
		For each ($line; This.summary($items))
			$row:=WP Table append row($table; $line.supplier; $ar._m($line.buckets[0]); $ar._m($line.buckets[1]); $ar._m($line.buckets[2]); $ar._m($line.buckets[3]); $ar._m($line.buckets[4]); $ar._m($line.total))
			WP SET ATTRIBUTES($row; wk font bold; False)
		End for each
	Else
		$row:=WP Table append row($table; "Type"; "Num"; "Date"; "Due"; "Reference"; "Current"; "1-30"; "31-60"; "61-90"; "Over 90"; "Open")
		// by supplier name (distinct sorts its values)
		For each ($supplier; $items.distinct("supplier"))
			$some:=$items.query("supplier = :1"; $supplier)
			$row:=WP Table append row($table; $some[0].supplier; ""; ""; ""; ""; ""; ""; ""; ""; ""; "")
			WP SET ATTRIBUTES($row; wk font bold; True)
			WP SET ATTRIBUTES($row; wk background color; "#EEEEEE")
			For each ($item; $some)
				$row:=WP Table append row($table; $item.kind; $item.number; String($item.date); $ar._d($item.due); $item.reference; \
					$ar._b($item; 0); $ar._b($item; 1); $ar._b($item; 2); $ar._b($item; 3); $ar._b($item; 4); $ar._m($item.open))
				WP SET ATTRIBUTES($row; wk font bold; False)
				WP SET ATTRIBUTES($row; wk background color; "#FFFFFF")
			End for each
			$totals:=This.totals($some)
			$row:=WP Table append row($table; "Total "+$some[0].supplier; ""; ""; ""; ""; \
				$ar._m($totals.buckets[0]); $ar._m($totals.buckets[1]); $ar._m($totals.buckets[2]); $ar._m($totals.buckets[3]); $ar._m($totals.buckets[4]); $ar._m($totals.total))
			WP SET ATTRIBUTES($row; wk font bold; True)
			WP SET ATTRIBUTES($row; wk background color; "#FFFFFF")
		End for each
	End if
	$totals:=This.totals($items)
	If ($summary)
		$row:=WP Table append row($table; "TOTAL"; $ar._m($totals.buckets[0]); $ar._m($totals.buckets[1]); $ar._m($totals.buckets[2]); $ar._m($totals.buckets[3]); $ar._m($totals.buckets[4]); $ar._m($totals.total))
		_wpFitColumns($table; New collection(8; 2.6; 2.6; 2.6; 2.6; 2.6; 2.8); "#C0C0C0")
		For ($i; 2; 7)
			WP SET ATTRIBUTES(WP Table get columns($table; $i); wk text align; wk right)
		End for
	Else
		$row:=WP Table append row($table; "TOTAL"; ""; ""; ""; ""; $ar._m($totals.buckets[0]); $ar._m($totals.buckets[1]); $ar._m($totals.buckets[2]); $ar._m($totals.buckets[3]); $ar._m($totals.buckets[4]); $ar._m($totals.total))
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
	_wpLine($doc; $check.label+" account "+$check.glac+": "+String($check.books; $ar._money)+"   -   this report: "+String($check.list; $ar._money)+"   -   difference: "+String($check.difference; $ar._money); 9; False)
	If ($check.difference#0)
		_wpLine($doc; "A difference usually comes from entries posted by hand on the Accounts payable account (Journal Entries), or from the legacy opening balance."; 8; False)
	End if
	$ar._sameFont($doc)

	// the rows of the aging for Excel: itemized or summary
Function agingRows($items : Collection; $summary : Boolean)->$rows : Collection
	var $ar : cs.ga_arReports
	var $item; $line : Object
	$ar:=cs.ga_arReports.me
	$rows:=New collection
	If ($summary)
		For each ($line; This.summary($items))
			$rows.push(New object("supplier"; $line.supplier; "b0"; $line.buckets[0]; "b1"; $line.buckets[1]; "b2"; $line.buckets[2]; "b3"; $line.buckets[3]; "b4"; $line.buckets[4]; "total"; $line.total))
		End for each
	Else
		For each ($item; $items)
			$rows.push(New object("supplier"; $item.supplier; "kind"; $item.kind; "number"; $item.number; "date"; String($item.date); "due"; $ar._d($item.due); \
				"reference"; $item.reference; "daysLate"; $item.daysLate; \
				"b0"; $ar._bn($item; 0); "b1"; $ar._bn($item; 1); "b2"; $ar._bn($item; 2); "b3"; $ar._bn($item; 3); "b4"; $ar._bn($item; 4); "total"; $item.open))
		End for each
	End if
