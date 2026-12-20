//%attributes = {}
// _import_foldName($name) -> the name lowercased without spaces, dots, commas, dashes, underscores
// and quotes: how _import_buyOrders matches a legacy vendor name with a Supplier. Used by
// _import_openPayables and _import_supplierTerms.
#DECLARE($name : Text)->$folded : Text
var $char : Text
$folded:=Lowercase($name)
For each ($char; [" "; "."; ","; "-"; "_"; "'"])
	$folded:=Replace string($folded; $char; "")
End for each
