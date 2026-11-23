//%attributes = {}
// _ga_installBankSlipModels
// Puts the bank slips into [sfw_DocumentModel] (Document Management > Models), so they can be
// edited there with the Write Pro editor (drop in the logo, move things): DEPOSIT_SLIP and
// TRANSFER_SLIP, built by _ga_buildBankSlip. The prints (BankDeposit_printSlip,
// BankTransfer_printSlip) read the model, and build the layout on the fly when there is none.
// A model that already exists is replaced only if you confirm (what was edited in it is lost).
// Same folder rule as _ga_installBuyOrderModel.

var $folder : cs.sfw_DocumentFolderEntity
var $folders : cs.sfw_DocumentFolderSelection
var $model : cs.sfw_DocumentModelEntity
var $name : Text
var $done : Collection
var $save : Object

$folder:=ds.sfw_DocumentFolder.query("name = :1"; "Documents management").first()
If ($folder=Null)
	$folders:=ds.sfw_DocumentFolder.all().orderBy("name asc")
	If ($folders.length>0)
		$folder:=$folders.first()
	End if
End if
If ($folder=Null)
	cs.sfw_dialog.me.alert("There is no document folder to put the models in. Create one in Document Management first.")
	return
End if

$done:=New collection
For each ($name; New collection("DEPOSIT_SLIP"; "TRANSFER_SLIP"))
	$model:=ds.sfw_DocumentModel.query("name = :1"; $name).first()
	If ($model=Null)
		$model:=ds.sfw_DocumentModel.new()
		$model.name:=$name
		$model.type:=2  // 4D Write Pro
		$model.UUID_DocumentFolder:=$folder.UUID
	Else
		If (Not(cs.sfw_dialog.me.confirm("The model \""+$name+"\" already exists. Replace its layout? Anything edited in it will be lost."; "Replace"; "Skip")))
			continue
		End if
	End if
	$model.area:=_ga_buildBankSlip($name)
	$save:=$model.save()
	$done.push($name+(($save.success) ? " installed" : " NOT saved: "+String($save.statusText)))
End for each

If ($done.length>0)
	cs.sfw_dialog.me.info($done.join("\r")+"\r\rFolder: "+$folder.name+"\rEdit them in Document Management > Models (add the logo there).")
End if
