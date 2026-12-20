// ga_checkPrinting: prints the checks of Disbursement (Phase 2) on pre-printed check paper, and
// their envelopes. The paper is US Letter in three parts of 250 points (about 3.5 inches), as the
// legacy forms Check_Register CheckTable / CheckDetails printed it:
//   - top: a stub the supplier keeps (payee, check number, date, what is paid);
//   - middle: the check itself (date, amount, amount in words, payee name and address);
//   - bottom: the same stub, which we keep.
// The bank, its account number and the signature line are already printed on the paper (no MICR
// line is printed). Positions are points from the top-left of the paper; a bank account can shift
// them for its printer: GLAccount.moreData.bank.checkOffsetX / checkOffsetY (points, may be
// negative), found with "Print a test check for alignment...".
// A check is marked printed (printedStmp) only once the user says the paper came out right; a
// printed check is changed only by voiding it.
singleton Class constructor
	This.money:="###,###,##0.00"
	This.part:=250  // the height of a part, in points
	This.maxStubRows:=14
	This.company:="Golden Altos Corp."


	// MARK: - Printing

	// Prints the checks (a collection of DisbursementEntity) in one print job, then asks whether
	// they came out right to mark them printed. Returns the number marked.
Function printChecks($payments : Collection; $askSettings : Boolean)->$marked : Integer
	var $payment : cs.DisbursementEntity
	var $doc : Object
	var $numbers : Collection
	If ($payments.length=0)
		return
	End if
	If ($askSettings)
		PRINT SETTINGS(2)
		If (OK=0)
			return
		End if
	End if
	OPEN PRINTING JOB
	If (OK=0)
		return
	End if
	For each ($payment; $payments)
		$doc:=This.checkDocument($payment)
		WP PRINT($doc)
	End for each
	CLOSE PRINTING JOB
	$numbers:=$payments.extract("checkNumber")
	If (cs.sfw_dialog.me.confirm("Did the "+(($payments.length>1) ? String($payments.length)+" checks" : "check")+" ("+$numbers.join(", ")+") print correctly?\r\r"+\
		"Answer Yes to mark them printed: they can no longer be changed, only voided. Answer No to leave them to print again (Check register, view Checks to print)."; "Yes, printed"; "No"))
		$marked:=This.markPrinted($payments)
	End if

Function markPrinted($payments : Collection)->$marked : Integer
	var $payment : cs.DisbursementEntity
	var $save : Object
	For each ($payment; $payments)
		$payment.reload()
		If ($payment.status="Posted")
			$payment.printedStmp:=cs.sfw_stmp.me.now()
			$payment.moreData:=$payment.moreData || New object
			$payment.moreData.printedBy:=String(cs.sfw_userManager.me.info.name)
			$save:=$payment.save()
			$marked+=Num($save.success)
		End if
	End for each

	// a sample check on plain paper, to see where the paper's boxes are (nothing is recorded)
Function printTestCheck($bank : cs.GLAccountEntity)
	var $doc : Object
	PRINT SETTINGS(2)
	If (OK=0)
		return
	End if
	$doc:=This._document($bank; New object("payee"; "PAYEE NAME"; "address"; "Street\rCity, ST 00000"; "date"; Current date; \
		"amount"; 1234.56; "checkNumber"; 999; "memo"; "TEST - DO NOT DEPOSIT"; "rows"; New collection(\
		New object("cells"; New collection("INV-TEST"; "BO 1"; String(Current date); "1,234.56"; ""; ""; "1,234.56")))))
	WP PRINT($doc; *)

	// the envelopes (US #10, 9.5 x 4.125 inches, landscape): the company top left, the payee
	// name and address in the window place
Function printEnvelopes($payments : Collection)
	var $payment : cs.DisbursementEntity
	var $doc : Object
	If ($payments.length=0)
		return
	End if
	PRINT SETTINGS(2)
	If (OK=0)
		return
	End if
	OPEN PRINTING JOB
	If (OK=0)
		return
	End if
	For each ($payment; $payments)
		$doc:=WP New("")
		WP SET ATTRIBUTES($doc; wk layout unit; wk unit cm)
		WP SET ATTRIBUTES($doc; wk page width; "24.13cm")
		WP SET ATTRIBUTES($doc; wk page height; "10.48cm")
		WP SET ATTRIBUTES($doc; wk page margin; "0cm")
		This._text($doc; 24; 20; 250; This.company; 10; True; ""; 0)
		This._text($doc; 300; 140; 330; $payment.payeeName+"\r"+$payment.payeeAddress; 11; False; ""; 70)
		WP PRINT($doc)
	End for each
	CLOSE PRINTING JOB


	// MARK: - The document

	// the Write Pro document of one check (three parts)
Function checkDocument($payment : cs.DisbursementEntity)->$doc : Object
	$doc:=This._document($payment.bankAccount; This.dataOf($payment))

	// what is printed: {payee; address; date; amount; checkNumber; memo; rows: [{cells}]; void}
Function dataOf($payment : cs.DisbursementEntity)->$data : Object
	var $rows : Collection
	var $line : cs.DisbursementLineEntity
	var $bill : cs.BillEntity
	var $net; $credit : Real
	$rows:=New collection
	For each ($line; $payment.lines.orderBy("lineNum asc"))
		Case of
			: ($line.kind="Bill")
				$bill:=$line.bill
				$net:=$line.amount
				$rows.push(New object("cells"; New collection(\
					($bill=Null) ? "" : $bill.supplierRef; \
					(($bill=Null) || ($bill.buyingOrder=Null)) ? "" : String($bill.buyingOrder.boNumber); \
					($bill=Null) ? "" : String($bill.billDate; Internal date short); \
					($bill=Null) ? "" : String($bill.postedTotal; This.money); \
					String($line.discountTaken; This.money+";;"); \
					""; \
					String($net; This.money))))
			: ($line.kind="Credit")
				$bill:=$line.bill
				$credit:=$line.amount
				$rows.push(New object("cells"; New collection(\
					"Credit "+(($bill=Null) ? "" : $bill.supplierRef); ""; \
					($bill=Null) ? "" : String($bill.billDate; Internal date short); ""; ""; \
					String($credit; This.money); String(-$credit; This.money))))
			Else
				// a check line, a refund line: what it is for and its amount
				$rows.push(New object("cells"; New collection(\
					Substring(String($line.description); 1; 40); ""; ""; ""; ""; ""; String($line.amount; This.money))))
		End case
	End for each
	$data:=New object("payee"; $payment.payeeName; "address"; $payment.payeeAddress; "date"; $payment.payDate; \
		"amount"; $payment.amount; "checkNumber"; $payment.checkNumber; "memo"; $payment.memo; "rows"; $rows; \
		"void"; ($payment.status="Void"))

Function _document($bank : cs.GLAccountEntity; $data : Object)->$doc : Object
	var $dx; $dy : Real
	var $info : Object
	$doc:=cs.ga_arReports.me._newDocument(False)
	$info:=(($bank=Null) || ($bank.moreData=Null)) ? Null : $bank.moreData.bank
	If ($info#Null)
		$dx:=Num($info.checkOffsetX)
		$dy:=Num($info.checkOffsetY)
	End if
	This._stub($doc; $data; 18+$dx; 18+$dy)
	This._check($doc; $data; 18+$dx; 18+This.part+$dy)
	This._stub($doc; $data; 18+$dx; 18+(2*This.part)+$dy)

	// the check face (legacy CheckDetails): date and amount on one line, the amount in words
	// under it, the payee name and address in the window
Function _check($doc : Object; $data : Object; $x : Real; $y : Real)
	var $words : Text
	var $pad : Integer
	If (Bool($data.void))
		This._text($doc; $x+150; $y+60; 300; "VOID - DO NOT DEPOSIT"; 16; True; "center"; 0)
		return
	End if
	This._text($doc; $x+283; $y+121; 166; String($data.date; Internal date short); 10; False; ""; 0)
	This._text($doc; $x+461; $y+121; 97; "**"+String($data.amount; This.money); 10; True; "right"; 0)
	$words:=cs.ga_banking.me.amountInWords($data.amount)
	$pad:=90-Length($words)  // stars fill the line, so nothing can be added by hand
	This._text($doc; $x+11; $y+137; 551; $words+" "+(($pad>0) ? ("*"*$pad) : ""); 9; False; ""; 0)
	This._text($doc; $x+89; $y+154; 430; String($data.payee)+"\r"+String($data.address); 10; False; ""; 74)
	If (String($data.memo)#"")
		This._text($doc; $x+11; $y+232; 260; "Memo: "+Substring(String($data.memo); 1; 50); 8; False; ""; 0)
	End if

	// a stub (legacy CheckTable): payee, check number and date; the bills paid with their
	// discount, credit and net; the totals
Function _stub($doc : Object; $data : Object; $x : Real; $y : Real)
	var $titles; $lefts; $widths; $aligns : Collection
	var $row : Object
	var $i; $n : Integer
	var $top : Real
	This._text($doc; $x+10; $y+26; 359; String($data.payee); 9; True; ""; 0)
	This._text($doc; $x+371; $y+26; 37; "Check #"; 8; False; ""; 0)
	This._text($doc; $x+409; $y+26; 55; String($data.checkNumber); 9; True; ""; 0)
	This._text($doc; $x+465; $y+26; 71; String($data.date; Internal date short); 9; False; ""; 0)
	$titles:=New collection("Invoice #"; "Buy order"; "Inv. date"; "Bill total"; "Discount"; "Credit"; "Net amount")
	$lefts:=New collection(10; 106; 166; 220; 292; 393; 449)
	$widths:=New collection(92; 56; 50; 68; 49; 52; 83)
	$aligns:=New collection(""; ""; ""; "right"; "right"; "right"; "right")
	For ($i; 0; 6)
		This._text($doc; $x+$lefts[$i]; $y+41; $widths[$i]; $titles[$i]; 7; True; $aligns[$i]; 0)
	End for
	$top:=$y+54
	For each ($row; $data.rows)
		$n+=1
		If ($n>This.maxStubRows)
			This._text($doc; $x+10; $top; 400; "... and "+String($data.rows.length-This.maxStubRows)+" more line(s): see payment"; 7; False; ""; 0)
			break
		End if
		For ($i; 0; 6)
			If (String($row.cells[$i])#"")
				This._text($doc; $x+$lefts[$i]; $top; $widths[$i]; String($row.cells[$i]); 7; False; $aligns[$i]; 0)
			End if
		End for
		$top+=11
	End for each
	If (Bool($data.void))
		This._text($doc; $x+10; $y+226; 251; "VOID"; 9; True; ""; 0)
	End if
	This._text($doc; $x+264; $y+226; 31; "Total"; 8; True; ""; 0)
	This._text($doc; $x+450; $y+226; 84; String($data.amount; This.money); 9; True; "right"; 0)

	// a line (or a block, $height > 0) of text whose top is at $top points
Function _text($doc : Object; $x : Real; $top : Real; $width : Real; $text : Text; $size : Real; $bold : Boolean; $align : Text; $height : Real)
	var $style : Object
	$style:=New object("font"; "Arial"; "size"; $size; "bold"; $bold; "align"; $align)
	If ($height>0)
		$style.height:=$height
	End if
	_wpGafText($doc; $x; $top+(0.9*$size); $width; $text; $style)
