//%attributes = {}
/*
Method Name : _ga_printInvoice
Author : Medard /4D PS
Date : 01-December-2025
Purpose : Print Invoice
*/

If (Form:C1466.current_item#Null:C1517) && (Form:C1466.current_item.job=Null:C1517)
	cs:C1710.sfw_dialog.me.alert("Invoice "+String:C10(Form:C1466.current_item.invoiceNumber)+" was imported from legacy without its job (archived there): reprint it from legacy.")
	return 
End if 
If (Form:C1466.current_item#Null:C1517)
	
	$template:=_ga_invoiceDocument(Form:C1466.current_item)
	
	
	PRINT SETTINGS:C106(2)
	WP PRINT:C1343($template)
	
Else 
	cs:C1710.sfw_dialog.me.info(ds:C1482.sfw_readXliff("Info"; "Select an Invoice to print"))
	
End if 
