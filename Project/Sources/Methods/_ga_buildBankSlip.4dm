//%attributes = {}
// _ga_buildBankSlip($kind) -> $doc
// Builds, in memory, the Write Pro layout of a bank slip, as the legacy printed them:
//   "DEPOSIT_SLIP"   legacy [Deposits] DS_slip_out (header: "Please deposit in the account of",
//                    slip number, date, bank account, total in figures and in words) plus, as
//                    QuickBooks and banks want, the list of the checks (marker paragraph Items@,
//                    replaced by BankDeposit_printSlip)
//   "TRANSFER_SLIP"  legacy [Bank] xfer_slip (date, from / to account, amount in figures and in
//                    words, employee)
// Used by _ga_installBankSlipModels (it saves them as sfw_DocumentModel records, to be edited in
// Document Management > Models) and by the print methods when no model exists yet.
// Values are {{token}} placeholders filled by _wpFill; the tokens are listed in the print methods.
// Same page setup and helpers as the buy-order receipt (_ga_buildReceiptTemplate).
#DECLARE($kind : Text)->$doc : Object

var $range; $table; $row; $column : Object

$doc:=WP New("")
WP SET ATTRIBUTES($doc; wk layout unit; wk unit cm)
WP SET ATTRIBUTES($doc; wk font family; "Arial")
WP SET ATTRIBUTES($doc; wk font size; 10)
WP SET ATTRIBUTES($doc; wk text color; "#000000")
WP SET ATTRIBUTES($doc; wk page width; "21.59cm")
WP SET ATTRIBUTES($doc; wk page height; "27.94cm")
WP SET ATTRIBUTES($doc; wk page orientation; wk portrait)
WP SET ATTRIBUTES($doc; wk page margin left; "1cm")
WP SET ATTRIBUTES($doc; wk page margin right; "1cm")
WP SET ATTRIBUTES($doc; wk page margin top; "1cm")
WP SET ATTRIBUTES($doc; wk page margin bottom; "1cm")

// letterhead - the same as the receipt
$range:=WP Text range($doc; wk end text; wk end text)
$table:=WP Insert table($range; wk append; wk include in range)
$row:=WP Table append row($table; \
	"[ LOGO HERE ]"+Char(Carriage return)\
	+"{{company}}"+Char(Carriage return)\
	+"44061 Old Warm Spring Blvd."+Char(Carriage return)\
	+"Fremont CA 94538"+Char(Carriage return)\
	+"Tel: 408-956-1010"; \
	"{{title}}"+Char(Carriage return)+"#{{number}}")
_wpFitColumns($table; New collection(11; 7.4); "#FFFFFF")
$column:=WP Table get columns($table; 2)
WP SET ATTRIBUTES($column; wk text align; wk right; wk font size; 14; wk font bold; True)

_wpLine($doc; ""; 10; False)

Case of
	: ($kind="DEPOSIT_SLIP")
		$range:=WP Text range($doc; wk end text; wk end text)
		$table:=WP Insert table($range; wk append; wk include in range)
		$row:=WP Table append row($table; "Please deposit in the account of:"; "{{company}}")
		$row:=WP Table append row($table; "Bank:"; "{{bankName}}")
		$row:=WP Table append row($table; "Account number:"; "{{accountNumber}}")
		$row:=WP Table append row($table; "Date:"; "{{date}}")
		$row:=WP Table append row($table; "Our account:"; "{{glAccount}}")
		_wpFitColumns($table; New collection(5.5; 12.9); "#FFFFFF")
		$column:=WP Table get columns($table; 2)
		WP SET ATTRIBUTES($column; wk font bold; True)

		_wpLine($doc; ""; 10; False)
		// the checks and the other money (BankDeposit_printSlip puts the table here)
		_wpLine($doc; "Items@"; 10; False)
		_wpLine($doc; ""; 10; False)

		$range:=WP Text range($doc; wk end text; wk end text)
		$table:=WP Insert table($range; wk append; wk include in range)
		$row:=WP Table append row($table; "TOTAL DEPOSITED"; "{{total}}")
		$row:=WP Table append row($table; "In words:"; "{{totalInWords}}")
		_wpFitColumns($table; New collection(5.5; 12.9); "#000000")
		WP SET ATTRIBUTES($table; wk font bold; True)

		_wpLine($doc; ""; 10; False)
		_wpLine($doc; "Memo: {{memo}}"; 10; False)
		_wpLine($doc; ""; 10; False)
		_wpLine($doc; "Prepared by: {{preparedBy}}          Signature: ______________________"; 10; False)

	: ($kind="TRANSFER_SLIP")
		$range:=WP Text range($doc; wk end text; wk end text)
		$table:=WP Insert table($range; wk append; wk include in range)
		$row:=WP Table append row($table; "Date:"; "{{date}}")
		$row:=WP Table append row($table; "From account:"; "{{fromBank}}"+Char(Carriage return)+"{{fromGl}}")
		$row:=WP Table append row($table; "To account:"; "{{toBank}}"+Char(Carriage return)+"{{toGl}}")
		$row:=WP Table append row($table; "Amount:"; "{{amount}}")
		$row:=WP Table append row($table; "In words:"; "{{amountInWords}}")
		$row:=WP Table append row($table; "Memo:"; "{{memo}}")
		$row:=WP Table append row($table; "Employee:"; "{{preparedBy}}")
		_wpFitColumns($table; New collection(5.5; 12.9); "#000000")
		$column:=WP Table get columns($table; 2)
		WP SET ATTRIBUTES($column; wk font bold; True)

		_wpLine($doc; ""; 10; False)
		_wpLine($doc; "Authorized by: ______________________          Signature: ______________________"; 10; False)
End case

_wpLine($doc; ""; 10; False)
_wpLine($doc; "{{pageFooter}}"; 7; False)
