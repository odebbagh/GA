// CustomerTransactionEntity: see CustomerTransaction and ga_customerTransactions.
Class extends Entity


local Function get customerName()->$name : Text
	$name:=(This.customer=Null) ? "" : This.customer.name
	
local Function get nameInWindowTitle()->$name : Text
	$name:=This.kind+" "+This.number
	
	// days after the due date, for an invoice still open (0 otherwise)
local Function get daysPastDue()->$days : Integer
	If ((This.kind="Invoice") || (This.kind="Debit memo")) && (This.openBalance>0) && (This.dueDate#!00-00-00!) && (This.dueDate<Current date)
		$days:=Current date-This.dueDate
	End if 
	
	// the document the row stands for
Function source()->$source : 4D.Entity
	Case of 
		: (This.kind="Invoice")
			$source:=ds.JobInvoice.get(This.sourceUUID)
		: (This.kind="Credit memo")
			$source:=ds.CreditMemo.get(This.sourceUUID)
		: (This.kind="Debit memo")
			$source:=ds.DebitMemo.get(This.sourceUUID)
		: (This.kind="Payment")
			$source:=ds.CustomerPayment.get(This.sourceUUID)
		: (This.kind="Refund")
			$source:=ds.Disbursement.get(This.sourceUUID)
	End case 
	
	// opens the document in its own window (its own entry)
Function openSource()
	var $source : 4D.Entity
	$source:=This.source()
	If ($source=Null)
		cs.sfw_dialog.me.alert("This "+Lowercase(This.kind)+" no longer exists. Use \"Rebuild the list...\" to refresh the list.")
		return 
	End if 
	Case of 
		: (This.kind="Invoice")
			Form.sfw.openInANewWindow($source; "customerService"; "JobInvoice")
		: (This.kind="Credit memo")
			Form.sfw.openInANewWindow($source; "accounting"; "creditMemos")
		: (This.kind="Debit memo")
			Form.sfw.openInANewWindow($source; "accounting"; "debitMemos")
		: (This.kind="Payment")
			Form.sfw.openInANewWindow($source; "accounting"; "receivePayment")
		: (This.kind="Refund")
			Form.sfw.openInANewWindow($source; "accounting"; "customerRefunds")
	End case 
	
local Function get openLabel()->$label : Text
	$label:="Open the "+Lowercase(This.kind)
