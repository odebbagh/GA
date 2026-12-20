//%attributes = {}
// BankDeposit_printSlip: item action "Print the deposit slip" of Make deposit. The slip taken to
// the bank with the checks (legacy [Deposits] DS_slip_out, plus the list of the checks).
// Layout: the document model DEPOSIT_SLIP (Document Management > Models, installed by
// _ga_installBankSlipModels); built on the fly by _ga_buildBankSlip when there is no model.
// Tokens: company, title, number, bankName, accountNumber, date, glAccount, total, totalInWords,
// memo, preparedBy, pageFooter. The paragraph "Items@" is replaced by the table of the lines:
// #, received from, method, reference (check #), amount; then the other money (memo, account).
// A void deposit prints with VOID in the title.

var $deposit : cs.BankDepositEntity
var $model : cs.sfw_DocumentModelEntity
var $line : cs.BankDepositLineEntity
var $template; $context; $paragraph; $range; $table; $row; $bank : Object
var $money : Text
var $num : Integer

If (Form.current_item=Null)
	return
End if
$deposit:=ds.BankDeposit.get(Form.current_item.UUID)  // as saved
If ($deposit=Null) || ($deposit.status="")
	cs.sfw_dialog.me.alert("Save the deposit first.")
	return
End if
$money:="###,###,##0.00"

$model:=ds.sfw_DocumentModel.query("name = :1"; "DEPOSIT_SLIP").first()
If ($model#Null)
	$template:=OB Copy($model.area)  // a copy: filling it cannot touch the stored model
Else
	$template:=_ga_buildBankSlip("DEPOSIT_SLIP")
End if

$bank:=($deposit.bankAccount=Null) || ($deposit.bankAccount.moreData=Null) ? Null : $deposit.bankAccount.moreData.bank
$context:=New object
$context.company:="Golden Altos Corp."
$context.title:="DEPOSIT SLIP"+(($deposit.status="Void") ? " - VOID" : "")
$context.number:=String($deposit.number)
$context.bankName:=($bank=Null) ? "" : String($bank.bankName)
$context.accountNumber:=($bank=Null) ? "" : String($bank.accountNumber)
$context.date:=$deposit.depositDate
$context.glAccount:=$deposit.bankLabel
$context.total:=String($deposit.total; $money)
$context.totalInWords:=cs.ga_banking.me.amountInWords($deposit.total)
$context.memo:=$deposit.memo
$context.preparedBy:=($deposit.postedBy=Null) ? "" : $deposit.postedBy.firstName+" "+$deposit.postedBy.lastName
$context.pageFooter:="Deposit #"+String($deposit.number)+" - printed "+String(Current date)+" "+String(Current time; HH MM)

// the lines, at the Items@ paragraph
$range:=Null
For each ($paragraph; WP Get elements($template; wk type paragraph))
	If (WP Get text($paragraph)="Items@")
		$range:=WP Paragraph range($paragraph)
	End if
End for each
If ($range#Null)
	$table:=WP Insert table($range; wk replace; wk include in range)
	$row:=WP Table append row($table; "#"; "Received from"; "Method"; "Reference / check #"; "Amount")
	WP SET ATTRIBUTES($row; wk font bold; True)
	For each ($line; $deposit.lines.orderBy("lineNum asc"))
		$num+=1
		If ($line.kind="Payment") && ($line.payment#Null)
			$row:=WP Table append row($table; String($num); \
				($line.payment.customer=Null) ? "" : $line.payment.customer.name; \
				$line.payment.methodText; \
				$line.payment.reference; \
				String($line.amount; $money))
		Else
			$row:=WP Table append row($table; String($num); \
				$line.memo; \
				($line.kind="CashBack") ? "Cash back" : "Other"; \
				($line.account=Null) ? "" : $line.account.label; \
				String((($line.kind="CashBack") ? -1 : 1)*$line.amount; $money+";-"+$money))
		End if
	End for each
	_wpFitColumns($table; New collection(1; 6.5; 2.5; 5.4; 3); "#000000")
	WP SET ATTRIBUTES(WP Table get columns($table; 5); wk text align; wk right)
End if

_wpFill($template; $context)

PRINT SETTINGS(2)
If (OK=1)
	WP PRINT($template; *)
End if
