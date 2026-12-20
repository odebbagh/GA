// SupplierTransactionEntity: see SupplierTransaction and ga_supplierTransactions.
Class extends Entity


local Function get supplierName()->$name : Text
	$name:=(This.supplier=Null) ? "" : This.supplier.name

local Function get nameInWindowTitle()->$name : Text
	$name:=This.kind+" "+This.number

	// days after the due date, for a bill still open (0 otherwise)
local Function get daysPastDue()->$days : Integer
	If (This.kind="Bill") && (This.openBalance>0) && (This.dueDate#!00-00-00!) && (This.dueDate<Current date)
		$days:=Current date-This.dueDate
	End if

	// "2% by 12/03/2026" while the early-payment discount can still be taken
local Function get discountText()->$text : Text
	var $bill : cs.BillEntity
	If (This.kind="Bill") && (This.openBalance>0) && (This.discountDate#!00-00-00!) && (This.discountDate>=Current date)
		$bill:=ds.Bill.get(This.sourceUUID)
		If ($bill#Null) && ($bill.discountPercent>0)
			$text:=String($bill.discountPercent)+"% by "+String(This.discountDate)
		End if
	End if

	// the document the row stands for
Function source()->$source : 4D.Entity
	Case of
		: (This.kind="Bill") || (This.kind="Supplier credit")
			$source:=ds.Bill.get(This.sourceUUID)
		Else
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
		: (This.kind="Bill")
			Form.sfw.openInANewWindow($source; "accountsPayable"; "bills")
		: (This.kind="Supplier credit")
			Form.sfw.openInANewWindow($source; "accountsPayable"; "supplierCredits")
		Else
			Form.sfw.openInANewWindow($source; "accountsPayable"; "checkRegister")
	End case
