//%attributes = {}
// _fix_payablesVision: the supplier side of accounting (Bills, Supplier credits, Pay bills, Write
// checks, Check register, Expense Transactions, Payables) moved to its own toolbar, "Accounts
// payable" (vision accountsPayable), because the Accounting toolbar was too long for the screen.
// Gives that vision to every user profile that has the Accounting one (moreData.allowedVisions).
// Safe to run again. Admins see it anyway. Report: Project/imports/payables_vision_fix.txt.
// $options (optional): {unattended: True} - no question, no message.
#DECLARE($options : Object)->$report : Text

var $unattended : Boolean
var $profile : cs.sfw_UserProfileEntity
var $changed : Collection
var $res; $more : Object

$unattended:=($options#Null) && Bool($options.unattended)
If (Not($unattended))
	If (Not(cs.sfw_dialog.me.confirm("Give the new \"Accounts payable\" toolbar to every profile that has \"Accounting\"?"; "Apply"; "Cancel")))
		return
	End if
End if

$changed:=New collection
For each ($profile; ds.sfw_UserProfile.all())
	If ($profile.moreData#Null) && ($profile.moreData.allowedVisions#Null)
		If ($profile.moreData.allowedVisions.indexOf("accounting")>=0) && ($profile.moreData.allowedVisions.indexOf("accountsPayable")<0)
			$more:=OB Copy($profile.moreData)
			$more.allowedVisions.push("accountsPayable")
			$profile.moreData:=$more  // a new object: the change is saved
			$res:=$profile.save()
			$changed.push(String($profile.ident)+" "+String($profile.name)+($res.success ? "" : " NOT SAVED"))
		End if
	End if
End for each

$report:="Accounts payable toolbar given to "+String($changed.length)+" profile(s)"+(($changed.length=0) ? "." : ":\r"+$changed.join("\r"))+"\rUsers see it after logging in again."
Folder(fk database folder).folder("Project/imports").file("payables_vision_fix.txt").setText($report)
If (Not($unattended))
	cs.sfw_dialog.me.info($report)
End if
