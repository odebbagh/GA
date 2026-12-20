//%attributes = {}
// _fix_supplierTransactions: rewrites the rows of Expense Transactions / Payables
// (SupplierTransaction) from the bills, supplier credits and payments (ga_supplierTransactions).
// The rows are kept up to date by themselves when a document is saved; this is for after a legacy
// import (_import_accounting calls it), or if the list ever looks wrong. Also the list action
// "Rebuild the list...". Report: Project/imports/supplier_transactions_fix.txt.
// $options (optional): {unattended: True} - no question, no message.
#DECLARE($options : Object)->$report : Text

var $unattended : Boolean

$unattended:=($options#Null) && Bool($options.unattended)
If (Not($unattended))
	If (Not(cs.sfw_dialog.me.confirm("Rebuild Expense Transactions / Payables from the bills, supplier credits and payments?\r\rNothing else changes."; "Rebuild"; "Cancel")))
		return
	End if
End if

$report:=cs.ga_supplierTransactions.me.rebuildAll()
Folder(fk database folder).folder("Project/imports").file("supplier_transactions_fix.txt").setText($report)

If (Not($unattended))
	If (Form#Null) && (Form.sfw#Null) && (Form.sfw.lb_items#Null)
		Form.sfw.lb_items_search()
	End if
	cs.sfw_dialog.me.info($report)
End if
