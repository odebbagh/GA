// ga_supplierPicker: the supplier picker of the accounting screens, the supplier version of
// ga_customerPicker (as on purchase orders): a read-only supplier name; clicking it in Modify opens
// the selectNto1 list of the suppliers under the name; a small arrow next to it opens the supplier
// in its own window (Buying > Suppliers).
// Form objects: an input "Field_supplierName" (events onClick, onGettingFocus, onMouseMove) and a
// button "btnOpenSupplier" (forward-16x16.png; events onClick, onMouseEnter, onMouseLeave).
singleton Class constructor


	// the supplier picked under $objectName (Null: cancelled). Call it from the name's object
	// method only while the record can be changed; it handles the events itself. Deactivated
	// suppliers are not offered.
Function pick($objectName : Text)->$supplier : cs.SupplierEntity
	var $form : Object
	var $l; $t; $r; $b; $winRef : Integer
	Case of
		: (FORM Event.code=On Getting Focus) || (FORM Event.code=On Clicked)
			OBJECT GET COORDINATES(*; $objectName; $l; $t; $r; $b)
			CONVERT COORDINATES($l; $b; XY Current form; XY Main window)
			$form:=New object("colName"; "name"; "allData"; ds.Supplier.query("deactivated = :1"; False).orderBy("name asc"); "dataclass"; "Supplier")
			$winRef:=Open form window("selectNto1"; Pop up form window; $l; $b-20)
			DIALOG("selectNto1"; $form)
			CLOSE WINDOW($winRef)
			If (OK=1) && ($form.item#Null)
				$supplier:=$form.item
			End if
		: (FORM Event.code=On Mouse Move)
			SET CURSOR(9000)
	End case

	// the open arrow: opens $supplier in its own window
Function open($supplier : cs.SupplierEntity; $buttonName : Text)
	Case of
		: (FORM Event.code=On Clicked)
			If ($supplier#Null)
				Form.sfw.openInANewWindow($supplier; "buying"; "supplierBuying")
			End if
		: (FORM Event.code=On Mouse Enter)
			SET CURSOR(Choose(OBJECT Get enabled(*; $buttonName); 9000; 9019))
		: (FORM Event.code=On Mouse Leave)
			SET CURSOR()
	End case
