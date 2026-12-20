// ga_customerPicker: the customer picker of the accounting screens, as on purchase orders
// (panel_purchaseOrder.selectCustomer / btnOpenCustomer): a read-only customer name; clicking it
// in Modify opens the selectNto1 list of the customers under the name; a small arrow next to it
// opens the customer in its own window.
// Form objects: an input "Field_customerName" (events onClick, onGettingFocus, onMouseMove) and a
// button "btnOpenCustomer" (forward-16x16.png; events onClick, onMouseEnter, onMouseLeave).
singleton Class constructor


	// the customer picked under $objectName (Null: cancelled). Call it from the name's object
	// method only while the record can be changed; it handles the events itself.
Function pick($objectName : Text)->$customer : cs.CustomerEntity
	var $form : Object
	var $l; $t; $r; $b; $winRef : Integer
	Case of 
		: (FORM Event.code=On Getting Focus) || (FORM Event.code=On Clicked)
			OBJECT GET COORDINATES(*; $objectName; $l; $t; $r; $b)
			CONVERT COORDINATES($l; $b; XY Current form; XY Main window)
			$form:=New object("colName"; "name"; "allData"; ds.Customer.all().orderBy("name asc"); "dataclass"; "Customer")
			$winRef:=Open form window("selectNto1"; Pop up form window; $l; $b-20)
			DIALOG("selectNto1"; $form)
			CLOSE WINDOW($winRef)
			If (OK=1) && ($form.item#Null)
				$customer:=$form.item
			End if 
		: (FORM Event.code=On Mouse Move)
			SET CURSOR(9000)
	End case 
	
	// the open arrow: opens $customer in its own window
Function open($customer : cs.CustomerEntity; $buttonName : Text)
	Case of 
		: (FORM Event.code=On Clicked)
			If ($customer#Null)
				Form.sfw.openInANewWindow($customer; "customerService"; "customer")
			End if 
		: (FORM Event.code=On Mouse Enter)
			SET CURSOR(Choose(OBJECT Get enabled(*; $buttonName); 9000; 9019))
		: (FORM Event.code=On Mouse Leave)
			SET CURSOR()
	End case 
	
