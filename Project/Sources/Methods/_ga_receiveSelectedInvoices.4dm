//%attributes = {}
// _ga_receiveSelectedInvoices: list action "Receive payment for the selected invoices..." of
// Invoices (JobInvoice) and Sales / Received Transactions (CustomerTransaction). The invoices
// selected in the list (Ctrl / Shift-click) may belong to several customers: one payment is
// recorded per customer, dated today, into Undeposited funds, each invoice paid in full (its
// balance due). The payments open next, so the amount, the method or the check number can be
// changed there. Rows that are not open invoices are skipped.

var $selected : Object
var $item : Object
var $invoice : cs.JobInvoiceEntity
var $payment : cs.CustomerPaymentEntity
var $account : cs.GLAccountEntity
var $byCustomer; $group; $check; $result : Object
var $customers; $lines; $payments; $problems; $rows : Collection
var $row : Object
var $customerUUID; $invoiceUUID; $money; $text : Text
var $total; $grand : Real
var $skipped : Integer

If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$selected:=Form.current_lb_item_selected
If ($selected=Null) || ($selected.length=0)
	cs.sfw_dialog.me.alert("Select the invoices in the list first (Ctrl-click or Shift-click to select several).")
	return
End if
$account:=cs.ga_ledger.me.defaultAccount("UndepositedFunds"; "")
If ($account=Null)
	cs.sfw_dialog.me.alert("No account has the role Undeposited funds (Chart of Accounts): record the payments one by one in Accounting > Receive payment.")
	return
End if
$money:="###,###,##0.00"

// the open invoices of the selection, by customer
$byCustomer:=New object
$customers:=New collection
For each ($item; $selected)
	$invoice:=Null
	Case of
		: (OB Instance of($item; cs.CustomerTransactionEntity))
			If ($item.kind="Invoice")
				$invoice:=ds.JobInvoice.get($item.sourceUUID)
			End if
		: (OB Instance of($item; cs.JobInvoiceEntity))
			$invoice:=$item
	End case
	If ($invoice=Null)
		$skipped:=$skipped+1
		continue
	End if
	If (Not($invoice.canReceivePayment))
		$skipped:=$skipped+1
		continue
	End if
	$customerUUID:=$invoice.UUID_Customer
	If ($byCustomer[$customerUUID]=Null)
		$byCustomer[$customerUUID]:=New object("name"; $invoice.customer.name; "invoices"; New collection; "total"; 0)
		$customers.push($customerUUID)
	End if
	If ($byCustomer[$customerUUID].invoices.indexOf($invoice.UUID)<0)
		$byCustomer[$customerUUID].invoices.push($invoice.UUID)
		$byCustomer[$customerUUID].total:=Round($byCustomer[$customerUUID].total+$invoice.balanceDue; 2)
	End if
End for each
If ($customers.length=0)
	cs.sfw_dialog.me.alert("None of the selected rows is an invoice with a balance due.")
	return
End if

// the payments, checked before anything is recorded
$payments:=New collection
$problems:=New collection
$lines:=New collection
For each ($customerUUID; $customers)
	$group:=$byCustomer[$customerUUID]
	$payment:=ds.CustomerPayment.new()
	$payment.loadAfterCreation()
	$payment.UUID_Customer:=$customerUUID
	$payment.amount:=$group.total
	$rows:=cs.ga_receivables.me.rowsForPayment($payment; True)
	For each ($row; $rows)
		If ($group.invoices.indexOf($row.UUID_JobInvoice)>=0)
			$row.apply:=$row.open
		End if
	End for each
	$check:=cs.ga_receivables.me.checkPayment($payment; $rows)
	If (Not($check.success))
		$problems.push($group.name+":\r  - "+$check.errors.join("\r  - "))
		continue
	End if
	$payments.push(New object("payment"; $payment; "rows"; $rows; "group"; $group))
	$lines.push($group.name+": "+String($group.total; $money)+" ("+String($group.invoices.length)+" invoice"+(($group.invoices.length>1) ? "s" : "")+")")
	$grand:=Round($grand+$group.total; 2)
End for each
If ($problems.length>0)
	cs.sfw_dialog.me.alert("Nothing was recorded:\r\r"+$problems.join("\r\r"))
	return
End if

$text:="Record "+String($payments.length)+" payment"+(($payments.length>1) ? "s" : "")+", dated today, into "+$account.label+", each invoice paid in full:\r\r"+$lines.join("\r")+\
(($payments.length>1) ? "\r\rTotal: "+String($grand; $money) : "")+\
(($skipped>0) ? "\r\r"+String($skipped)+" selected row(s) skipped: not an invoice with a balance due." : "")+\
"\r\rThe payments open next: change the amount, the method or the check number there if needed."
If (Not(cs.sfw_dialog.me.confirm($text; "Record"; "Cancel")))
	return
End if

ds.startTransaction()
For each ($item; $payments)
	$result:=cs.ga_receivables.me.writePayment($item.payment; $item.rows)
	If (Not($result.success))
		ds.cancelTransaction()
		cs.sfw_dialog.me.alert("Nothing was recorded ("+$item.group.name+"):\r\r- "+$result.errors.join("\r- "))
		return
	End if
End for each
ds.validateTransaction()

// the list shows the new balances (Sales / Received Transactions rows were rewritten)
If (Form.current_item#Null)
	Form.current_item.reload()
	Form.current_clone:=Form.current_item.clone()
End if
Form.sfw.lb_items:=Form.sfw.lb_items
If (Form.subForm#Null)
	Form.subForm.previousItemUUID:=""
	Form.subForm:=Form.subForm
End if
If ($payments.length<=5)
	For each ($item; $payments)
		Form.sfw.openInANewWindow($item.payment; "accounting"; "receivePayment")
	End for each
Else
	cs.sfw_dialog.me.info(String($payments.length)+" payments recorded: #"+$payments.extract("payment.number").join(", #")+".\r\rThey are in Accounting > Receive payment.")
End if
