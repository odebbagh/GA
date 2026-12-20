//%attributes = {}
// CustomerTransaction_statement: list action "Customer statement..." of Sales / Received
// Transactions: the letter listing what one customer still owes (legacy "aging letter").
// The customer of the selected row is proposed. Print (print dialog), PDF (saved and opened) or
// E-mail (to the statement address of the customer card, through Microsoft 365, with the open
// invoices attached when ticked). See ga_arReports.

var $ask; $doc; $files; $status : Object
var $customer : cs.CustomerEntity
var $proposed : Text

If (Form.current_item#Null)
	$proposed:=Form.current_item.UUID_Customer
End if
$ask:=cs.ga_arReportDialog.me.ask("statement"; $proposed)
If ($ask.action="")
	return
End if
$customer:=ds.Customer.get($ask.customerUUID)
Case of
	: ($ask.action="print")
		$doc:=cs.ga_arReports.me.statementDocument($customer; $ask.asOf)
		If ($doc=Null)
			cs.sfw_dialog.me.alert($customer.name+" owed nothing on "+String($ask.asOf)+".")
			return
		End if
		PRINT SETTINGS(2)
		If (OK=1)
			WP PRINT($doc; *)
		End if
	: ($ask.action="pdf")
		$files:=cs.ga_arReports.me.statementFiles($customer; $ask.asOf; False)
		If ($files.statement=Null)
			cs.sfw_dialog.me.alert($customer.name+" owed nothing on "+String($ask.asOf)+".")
			return
		End if
		OPEN URL($files.statement.platformPath)
	: ($ask.action="email")
		If (String($customer.statementEmail)="")
			cs.sfw_dialog.me.alert($customer.name+" has no e-mail for statements: fill it on the customer card (Accounting tab), then try again.")
			return
		End if
		If (Not(cs.sfw_dialog.me.confirm("E-mail the statement of "+$customer.name+" as of "+String($ask.asOf)+" to "+$customer.statementEmail+(Bool($ask.withInvoices) ? ", with its open invoices" : "")+"?"; "Send"; "Cancel")))
			return
		End if
		$status:=cs.ga_arReports.me.mailStatement($customer; $ask.asOf; Bool($ask.withInvoices))
		If (Bool($status.success))
			cs.sfw_dialog.me.info("Statement sent to "+$customer.statementEmail+"."+(($status.skipped#Null) && ($status.skipped.length>0) ? "\rNot attached (legacy invoices without their job): "+$status.skipped.join(", ")+"." : ""))
		Else
			cs.sfw_dialog.me.alert("The statement was not sent: "+String($status.statusText))
		End if
End case
