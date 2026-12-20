//%attributes = {}
// _fix_customerTransactions: rewrites the rows of Sales / Received Transactions
// (CustomerTransaction) from the invoices, credit memos and payments (ga_customerTransactions).
// The rows are kept up to date by themselves when a document is saved; this is for the first
// time (the table is new, Dec 2026), after a legacy import (_import_accounting calls it), or if
// the list ever looks wrong. Also the list action "Rebuild the list...".
// Report: Project/imports/customer_transactions_fix.txt.
// The first time, or with recordGap (an import: _import_accounting), it also records the
// difference between the A/R account and the open items as the legacy gap
// (ga_arReports.recordLegacyGap), which the self-check and the aging report then set apart.
// $options (optional): {unattended: True} - no question, no message; {recordGap: True}.
#DECLARE($options : Object)->$report : Text

var $unattended : Boolean

$unattended:=($options#Null) && Bool($options.unattended)
If (Not($unattended))
	If (Not(cs.sfw_dialog.me.confirm("Rebuild Sales / Received Transactions from the invoices, credit memos and payments?\r\rNothing else changes."; "Rebuild"; "Cancel")))
		return
	End if
End if

$report:=cs.ga_customerTransactions.me.rebuildAll()
If (($options#Null) && Bool($options.recordGap)) || Not(cs.ga_arReports.me.legacyGap().recorded)
	$report:=$report+"\rA/R account minus the open items recorded as the legacy gap: "+String(cs.ga_arReports.me.recordLegacyGap(); "###,###,##0.00")
End if
Folder(fk database folder).folder("Project/imports").file("customer_transactions_fix.txt").setText($report)

If (Not($unattended))
	If (Form#Null) && (Form.sfw#Null) && (Form.sfw.lb_items#Null)
		Form.sfw.lb_items_search()
	End if
	cs.sfw_dialog.me.info($report)
End if
