//%attributes = {}
// _ga_buildCreditMemoTemplate
// Writes Resources/4DWriteProPrintTemplates/creditMemoPrintTemplate.4wp from
// _ga_creditMemoTemplate and installs it as the CREDIT_MEMO document model (Document Management
// > Models), the same way _ga_buildReceiptTemplate does for BUY_RECEIPT. Run it once; then edit
// the model there (drop in the logo). _ga_printCreditNote reads the model, and builds the layout
// itself while no model is installed.

var $doc : Object
var $folder : 4D.Folder
var $file : 4D.File
var $modelFolder : cs.sfw_DocumentFolderEntity
var $modelFolders : cs.sfw_DocumentFolderSelection
var $installed : Collection

$folder:=Folder(fk resources folder).folder("4DWriteProPrintTemplates")
If (Not($folder.exists))
	$folder.create()
End if
$file:=$folder.file("creditMemoPrintTemplate.4wp")
If ($file.exists)
	If (Not(cs.sfw_dialog.me.confirm("creditMemoPrintTemplate.4wp exists. Overwrite it?\rThe CREDIT_MEMO model is only replaced if you confirm that separately."; "Overwrite"; "Cancel")))
		return
	End if
End if
$doc:=_ga_creditMemoTemplate
WP EXPORT DOCUMENT($doc; $file.platformPath; wk 4wp)

$modelFolder:=ds.sfw_DocumentFolder.query("name = :1"; "Documents management").first()
If ($modelFolder=Null)
	$modelFolders:=ds.sfw_DocumentFolder.all().orderBy("name asc")
	If ($modelFolders.length>0)
		$modelFolder:=$modelFolders.first()
	End if
End if
If ($modelFolder=Null)
	cs.sfw_dialog.me.alert("Template written to:\r"+$file.platformPath+"\r\rbut there is no document folder to put the CREDIT_MEMO model in. Create one in Document Management, then run this method again.")
	return
End if
$installed:=New collection
_ga_installOneWPModel("CREDIT_MEMO"; "creditMemoPrintTemplate.4wp"; $modelFolder; $installed)
cs.sfw_dialog.me.info("Template written to:\r"+$file.platformPath+"\r\r"+(($installed.length>0) ? $installed.join("\r") : "The CREDIT_MEMO model was left as it was.")+\
	"\r\rFinish it in Document Management > Models > CREDIT_MEMO: drop in the logo.")
