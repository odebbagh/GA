//%attributes = {}
// Disbursement_printChecks: list action "Print the selected checks..." of the Disbursement entries
// (Check register, view Checks to print: select all, then this). Prints the saved payments by
// check with money of the selection, by bank then check number, in one print job
// (ga_checkPrinting); the ones already printed are left out.

var $selected : Object
var $item : cs.DisbursementEntity
var $payments : Collection
var $skipped : Integer

If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$selected:=Form.current_lb_item_selected
If ($selected=Null) || ($selected.length=0)
	cs.sfw_dialog.me.alert("Select the payments in the list first (view Checks to print, then Ctrl-A or Shift-click).")
	return
End if
$payments:=New collection
For each ($item; $selected)
	$item.reload()
	If ($item.canPrint) && ($item.printedStmp=0)
		$payments.push($item)
	Else
		$skipped+=1
	End if
End for each
If ($payments.length=0)
	cs.sfw_dialog.me.alert("None of the selected payments is a check still to print (saved, by check, with money, not printed yet). To print a check again, use Print the check... on it.")
	return
End if
$payments:=$payments.orderBy("UUID_BankAccount asc, checkNumber asc")
If (Not(cs.sfw_dialog.me.confirm("Print "+String($payments.length)+" check"+(($payments.length>1) ? "s" : "")+" (numbers "+$payments.extract("checkNumber").join(", ")+")?"+\
	(($skipped>0) ? "\r\r"+String($skipped)+" selected payment(s) left out: not a check to print." : "")+\
	"\r\rPut the check paper in the printer, in this number order."; "Print"; "Cancel")))
	return
End if
cs.ga_checkPrinting.me.printChecks($payments; True)
Form.sfw.lb_items:=Form.sfw.lb_items
If (Form.subForm#Null)
	Form.subForm.previousItemUUID:=""
	Form.subForm:=Form.subForm
End if
