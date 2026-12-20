//%attributes = {}
// CustomerTransaction_mailAll: list action "E-mail statements to customers..." of Sales /
// Received Transactions (legacy "Auto AR"): the statement of every customer that owes something,
// has an e-mail for statements and was not turned off in legacy (EmailARNotice), with its open
// invoices attached. Shows the list first, then asks customer by customer (Send / Skip), as
// legacy did. Sent through Microsoft 365 (ga_mail). Date: today.

var $list; $sent; $failed : Collection
var $line; $status : Object
var $i : Integer
var $names : Text

$list:=cs.ga_arReports.me.statementRecipients(Current date)
If ($list.length=0)
	cs.sfw_dialog.me.alert("No customer to send a statement to: nobody owes anything, or the customers who owe have no e-mail for statements (customer card, Accounting tab).")
	return
End if
$names:=$list.extract("customer.name").slice(0; 25).join("\r")+(($list.length>25) ? "\r..." : "")
If (Not(cs.sfw_dialog.me.confirm(String($list.length)+" customer(s) can get their statement as of "+String(Current date)+", with their open invoices:\r\r"+$names+"\r\rYou will confirm each one."; "Start"; "Cancel")))
	return
End if
$sent:=New collection
$failed:=New collection
For each ($line; $list)
	$i+=1
	If (Not(cs.sfw_dialog.me.confirm("Send the statement of "+$line.customer.name+" ("+String($line.total; "###,###,##0.00")+") to "+$line.email+"?\r\r"+String($i)+" of "+String($list.length); "Send"; "Skip")))
		continue
	End if
	$status:=cs.ga_arReports.me.mailStatement($line.customer; Current date; True)
	If (Bool($status.success))
		$sent.push($line.customer.name)
	Else
		$failed.push($line.customer.name+": "+String($status.statusText))
	End if
End for each
cs.sfw_dialog.me.info(String($sent.length)+" statement(s) sent."+(($failed.length>0) ? "\r\rNot sent:\r"+$failed.join("\r") : ""))
