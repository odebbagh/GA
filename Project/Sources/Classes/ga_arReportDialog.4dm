// ga_arReportDialog: the small window before the A/R aging report and the customer statements
// (form ga_arReportDialog, opened by ask()): the date "as of", then for the aging itemized or
// summary and Print / Excel, for a statement the customer and Print / PDF / E-mail. Mode "apAging"
// is the same window for the A/P aging report (SupplierTransaction_aging).
// Form: {mode: "aging" | "apAging" | "statement"; asOf; itemized; summary; customerUUID; customerName;
// withInvoices; action: "print" | "excel" | "pdf" | "email"}
singleton Class constructor
	
	
	// opens the window; returns its Form object, with action "" when cancelled
Function ask($mode : Text; $customerUUID : Text)->$form : Object
	var $window : Integer
	var $customer : cs.CustomerEntity
	$form:=New object("mode"; $mode; "asOf"; Current date; "itemized"; True; "summary"; False; \
		"customerUUID"; ""; "customerName"; ""; "withInvoices"; True; "action"; "")
	If ($customerUUID#"") && Not(cs.sfw_string.me.isAnEmptyUUID($customerUUID))
		$customer:=ds.Customer.get($customerUUID)
		If ($customer#Null)
			$form.customerUUID:=$customer.UUID
			$form.customerName:=$customer.name
		End if 
	End if 
	$window:=Open form window("ga_arReportDialog"; Movable form dialog box; Horizontally centered; Vertically centered)
	DIALOG("ga_arReportDialog"; $form)
	CLOSE WINDOW($window)
	If (OK=0)
		$form.action:=""
	End if 
	
Function formMethod()
	If (Form event code=On Load)
		This.redraw()
	End if 
	
Function redraw()
	var $aging : Boolean
	$aging:=(Form.mode="aging") || (Form.mode="apAging")
	Case of 
		: (Form.mode="apAging")
			OBJECT SET TITLE(*; "title"; "A/P aging report")
			OBJECT SET TITLE(*; "note"; "What we owe suppliers on the date, sorted by how late it is (days after the due date).")
		: ($aging)
			OBJECT SET TITLE(*; "title"; "A/R aging report")
			OBJECT SET TITLE(*; "note"; "What customers owe on the date, sorted by how late it is (days after the due date).")
		Else 
			OBJECT SET TITLE(*; "title"; "Customer statement")
			OBJECT SET TITLE(*; "note"; "The letter listing what the customer still owes on the date, with the aging and a reminder when something is past due.")
	End case 
	OBJECT SET TITLE(*; "pup_asOf"; String(Form.asOf))
	OBJECT SET VISIBLE(*; "rItemized"; $aging)
	OBJECT SET VISIBLE(*; "rSummary"; $aging)
	OBJECT SET VISIBLE(*; "bExcel"; $aging)
	OBJECT SET VISIBLE(*; "@_customer"; Not($aging))
	OBJECT SET VISIBLE(*; "Field_customerName"; Not($aging))
	OBJECT SET VISIBLE(*; "chkInvoices"; Not($aging))
	OBJECT SET VISIBLE(*; "bPdf"; Not($aging))
	OBJECT SET VISIBLE(*; "bEmail"; Not($aging))
	
Function pup_asOf()
	var $date : Date
	$date:=cs.ga_datePicker.me.pick(Form.asOf; "pup_asOf")
	If ($date#!00-00-00!)
		Form.asOf:=$date
		This.redraw()
	End if 
	
	// the customer: click the name to pick it in the selectNto1 list (ga_customerPicker)
Function selectCustomer()
	var $customer : cs.CustomerEntity
	$customer:=cs.ga_customerPicker.me.pick("Field_customerName")
	If ($customer#Null)
		Form.customerUUID:=$customer.UUID
		Form.customerName:=$customer.name
		This.redraw()
	End if 
	
Function choose($action : Text)
	If (Form.mode="statement") && ((Form.customerUUID="") || cs.sfw_string.me.isAnEmptyUUID(Form.customerUUID))
		cs.sfw_dialog.me.alert("Choose the customer first.")
		return 
	End if 
	Form.action:=$action
	ACCEPT
