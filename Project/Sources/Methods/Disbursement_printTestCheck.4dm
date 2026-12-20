//%attributes = {}
// Disbursement_printTestCheck: list action "Print a test check for alignment..." of the Check
// register: a sample check on plain paper, laid over the check paper against the light, to see
// whether the printer puts the values in the boxes (legacy PrintTestCheck, check #999). Nothing is
// recorded. If it is off, the bank account can shift its checks:
// GLAccount.moreData.bank.checkOffsetX / checkOffsetY, in points (1/72 inch), asked here.

var $menu; $choice : Text
var $bank : cs.GLAccountEntity
var $answer : Object
var $save : Object

$menu:=Create menu
For each ($bank; cs.ga_payables.me.payingAccounts("Check"))
	APPEND MENU ITEM($menu; $bank.label; *)
	SET MENU ITEM PARAMETER($menu; -1; $bank.UUID)
End for each
$choice:=Dynamic pop up menu($menu)
RELEASE MENU($menu)
If ($choice="")
	return
End if
$bank:=ds.GLAccount.get($choice)
cs.ga_checkPrinting.me.printTestCheck($bank)

$bank.moreData:=$bank.moreData || New object
$bank.moreData.bank:=$bank.moreData.bank || New object
$answer:=cs.sfw_dialog.me.request("If the values were not in the boxes of the check paper, move them for "+$bank.label+":\r"+\
	"right and down, in points (72 points = 1 inch; negative: left and up), as \"x;y\"."; \
	String(Num($bank.moreData.bank.checkOffsetX))+";"+String(Num($bank.moreData.bank.checkOffsetY)); "Save"; "Cancel")
If ($answer.ok) && (Position(";"; $answer.answer)>0)
	$bank.moreData.bank.checkOffsetX:=Num(Substring($answer.answer; 1; Position(";"; $answer.answer)-1))
	$bank.moreData.bank.checkOffsetY:=Num(Substring($answer.answer; Position(";"; $answer.answer)+1))
	$save:=$bank.save()
	If (Not($save.success))
		cs.sfw_dialog.me.alert("Not saved: "+String($save.statusText))
	End if
End if
