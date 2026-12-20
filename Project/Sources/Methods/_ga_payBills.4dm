//%attributes = {}
// _ga_payBills($bills): records the payment of supplier bills (QuickBooks "Pay Bills" from a
// selection), used by "Pay this bill..." (Bills), "Pay bill..." and "Pay the selected bills..."
// (Expense Transactions, Payables). The bills may belong to several suppliers: one payment per
// supplier, dated today, by check from the default bank, each bill paid in full, the early payment
// discount taken when still offered, and the supplier's unused credits taken off. Asks first, then
// opens the payments, so the bank, the method or the check number can be changed there before
// the checks are printed.
#DECLARE($bills : Collection)

var $bill : cs.BillEntity
var $payment : cs.DisbursementEntity
var $p : cs.ga_payables
var $bySupplier; $group; $check; $result; $item : Object
var $suppliers; $lines; $payments; $problems; $rows; $credits : Collection
var $row : Object
var $supplierUUID; $text; $money : Text
var $grand : Real
var $skipped : Integer

$p:=cs.ga_payables.me
$money:=$p.money
If ($bills=Null) || ($bills.length=0)
	cs.sfw_dialog.me.alert("Select the bills to pay first (Ctrl-click or Shift-click to select several).")
	return
End if

// the open bills, by supplier
$bySupplier:=New object
$suppliers:=New collection
For each ($bill; $bills)
	If ($bill=Null) || ($bill.kind#"Bill") || (cs.ga_bills.me.openAmount($bill)<=0)
		$skipped:=$skipped+1
		continue
	End if
	$supplierUUID:=$bill.UUID_Supplier
	If ($bySupplier[$supplierUUID]=Null)
		$bySupplier[$supplierUUID]:=New object("name"; $bill.supplierName; "bills"; New collection)
		$suppliers.push($supplierUUID)
	End if
	If ($bySupplier[$supplierUUID].bills.indexOf($bill.UUID)<0)
		$bySupplier[$supplierUUID].bills.push($bill.UUID)
	End if
End for each
If ($suppliers.length=0)
	cs.sfw_dialog.me.alert("None of the selected rows is a bill still to pay.")
	return
End if

// the payments, checked before anything is recorded
$payments:=New collection
$problems:=New collection
$lines:=New collection
For each ($supplierUUID; $suppliers)
	$group:=$bySupplier[$supplierUUID]
	$payment:=ds.Disbursement.new()
	$payment.loadAfterCreation()
	$payment.kind:="BillPayment"
	$payment.UUID_Supplier:=$supplierUUID
	$payment.payeeName:=$group.name
	$payment.payeeAddress:=$p.addressOf($payment.supplier)
	$rows:=$p.billRows($payment; True).query("UUID_Bill in :1"; $group.bills)
	$credits:=$p.creditRows($payment; True)
	$p.autoApply($rows; $credits; True)
	$check:=$p.checkPayment($payment; $rows; $credits)
	If (Not($check.success))
		$problems.push($group.name+":\r  - "+$check.errors.join("\r  - "))
		continue
	End if
	$payments.push(New object("payment"; $payment; "rows"; $rows; "credits"; $credits; "group"; $group))
	$lines.push($group.name+": "+String($check.amount; $money)+" ("+String($rows.length)+" bill"+(($rows.length>1) ? "s" : "")+\
		(($rows.sum("discount")>0) ? ", discounts "+String($rows.sum("discount"); $money) : "")+\
		(($credits.sum("use")>0) ? ", credits used "+String($credits.sum("use"); $money) : "")+")")
	$grand:=Round($grand+$check.amount; 2)
End for each
If ($problems.length>0)
	cs.sfw_dialog.me.alert("Nothing was recorded:\r\r"+$problems.join("\r\r"))
	return
End if

$payment:=$payments[0].payment
$text:="Record "+String($payments.length)+" bill payment"+(($payments.length>1) ? "s" : "")+", dated today, by check from "+(($payment.bankAccount=Null) ? "?" : $payment.bankAccount.label)+\
	", each bill paid in full (early payment discounts taken, the supplier's credits used):\r\r"+$lines.join("\r")+\
	(($payments.length>1) ? "\r\rTotal: "+String($grand; $money) : "")+\
	(($skipped>0) ? "\r\r"+String($skipped)+" selected row(s) skipped: not a bill still to pay." : "")+\
	"\r\rThe check numbers are the next ones of the bank. The payments open next: change the bank, the method or the check number there before printing."
If (Not(cs.sfw_dialog.me.confirm($text; "Record"; "Cancel")))
	return
End if

ds.startTransaction()
For each ($item; $payments)
	$item.payment.number:=$p.nextNumber()
	$result:=$p.writePayment($item.payment; $item.rows; $item.credits)
	If (Not($result.success))
		ds.cancelTransaction()
		cs.sfw_dialog.me.alert("Nothing was recorded ("+$item.group.name+"):\r\r- "+$result.errors.join("\r- "))
		return
	End if
End for each
ds.validateTransaction()

// the list shows the new balances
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
		Form.sfw.openInANewWindow($item.payment; "accountsPayable"; "payBills")
	End for each
Else
	cs.sfw_dialog.me.info(String($payments.length)+" bill payments recorded: #"+$payments.extract("payment.number").join(", #")+".\r\rThey are in Accounting > Pay bills; print the checks from Accounting > Check register.")
End if
