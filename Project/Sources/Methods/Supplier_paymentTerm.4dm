//%attributes = {}
// Supplier_paymentTerm: item action "Payment terms..." of Buying > Suppliers (goldenAltos_definition).
// Chooses the supplier's payment term (Supplier.UUID_PaymentTerm): new bills of the supplier take
// their due date and early-payment discount from it, unless their buy order has terms of its own
// (ga_bills.setTerms). An action rather than a field, so panel_supplier (QA module) is not changed.

var $supplier : cs.SupplierEntity
var $term : cs.PaymentTermEntity
var $save : Object
var $menu; $choice : Text

If (Form.current_item=Null)
	return
End if
If (Form.sfw.checkIsInModification())
	cs.sfw_dialog.me.alert("Save or cancel the changes first.")
	return
End if
$supplier:=ds.Supplier.get(Form.current_item.UUID)
If ($supplier=Null)
	return
End if
// a pop-up menu of the active terms, the current one ticked
$menu:=Create menu
APPEND MENU ITEM($menu; "(none: use the default term)"; *)
SET MENU ITEM PARAMETER($menu; -1; "--none")
If ($supplier.paymentTerm=Null)
	SET MENU ITEM MARK($menu; -1; Char(18))
End if 
APPEND MENU ITEM($menu; "-")
For each ($term; ds.PaymentTerm.activeTerms())
	APPEND MENU ITEM($menu; $term.name+"  ("+$term.code+")"; *)
	SET MENU ITEM PARAMETER($menu; -1; $term.UUID)
	If ($term.UUID=$supplier.UUID_PaymentTerm)
		SET MENU ITEM MARK($menu; -1; Char(18))
	End if 
End for each 
$choice:=Dynamic pop up menu($menu)
RELEASE MENU($menu)
If ($choice="")
	return 
End if 
$supplier.UUID_PaymentTerm:=($choice="--none") ? "0"*32 : $choice
$save:=$supplier.save()
If (Not($save.success))
	cs.sfw_dialog.me.alert("The supplier could not be saved: "+String($save.statusText))
	return
End if
Form.current_item.reload()
cs.sfw_dialog.me.info("Payment terms of "+$supplier.name+": "+(($supplier.paymentTerm=Null) ? "the default term" : $supplier.paymentTerm.name)+".\r\rBills already recorded keep their due dates.")
