// ga_arReportDialog: the small window before the A/R aging report and the customer statements
// (form ga_arReportDialog, opened by ask()): the date "as of", then for the aging itemized or
// summary and Print / Excel, for a statement the customer and Print / PDF / E-mail.
// Form: {mode: "aging" | "statement"; asOf; itemized; summary; customerUUID; customerName;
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
	$aging:=(Form.mode="aging")
	OBJECT SET TITLE(*; "title"; $aging ? "A/R aging report" : "Customer statement")
	OBJECT SET TITLE(*; "note"; $aging ? "What customers owe on the date, sorted by how late it is (days after the due date)." : \
		"The letter listing what the customer still owes on the date, with the aging and a reminder when something is past due.")
	OBJECT SET TITLE(*; "pup_asOf"; String(Form.asOf))
	OBJECT SET VISIBLE(*; "rItemized"; $aging)
	OBJECT SET VISIBLE(*; "rSummary"; $aging)
	OBJECT SET VISIBLE(*; "bExcel"; $aging)
	OBJECT SET VISIBLE(*; "@_customer"; Not($aging))
	OBJECT SET VISIBLE(*; "pup_customer"; Not($aging))
	OBJECT SET VISIBLE(*; "chkInvoices"; Not($aging))
	OBJECT SET VISIBLE(*; "bPdf"; Not($aging))
	OBJECT SET VISIBLE(*; "bEmail"; Not($aging))
	OBJECT SET TITLE(*; "pup_customer"; (Form.customerName="") ? "Choose the customer" : cs.ga_ledger.me.menuText(Form.customerName))
	
Function pup_asOf()
	var $date : Date
	$date:=cs.ga_datePicker.me.pick(Form.asOf; "pup_asOf")
	If ($date#!00-00-00!)
		Form.asOf:=$date
		This.redraw()
	End if 
	
	// the customers with something open on the date, with what they owe
Function pup_customer()
	var $menu; $choice : Text
	var $line : Object
	$menu:=Create menu
	For each ($line; cs.ga_arReports.me.summary(cs.ga_arReports.me.openItems(Form.asOf; "")).orderBy("customer asc"))
		APPEND MENU ITEM($menu; cs.ga_ledger.me.menuText($line.customer+"   "+String($line.total; "###,###,##0.00;-###,###,##0.00")); *)
		SET MENU ITEM PARAMETER($menu; -1; $line.customerUUID)
		If ($line.customerUUID=Form.customerUUID)
			SET MENU ITEM MARK($menu; -1; Char(18))
		End if 
	End for each 
	If (Count menu items($menu)=0)
		APPEND MENU ITEM($menu; "(nobody owes anything on this date)"; *)
		DISABLE MENU ITEM($menu; -1)
	End if 
	$choice:=Dynamic pop up menu($menu)
	RELEASE MENU($menu)
	If ($choice#"")
		Form.customerUUID:=$choice
		Form.customerName:=ds.Customer.get($choice).name
		This.redraw()
	End if 
	
Function choose($action : Text)
	If (Form.mode="statement") && ((Form.customerUUID="") || cs.sfw_string.me.isAnEmptyUUID(Form.customerUUID))
		cs.sfw_dialog.me.alert("Choose the customer first.")
		return 
	End if 
	Form.action:=$action
	ACCEPT
