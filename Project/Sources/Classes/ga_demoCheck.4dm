// ga_demoCheck
// Pre-demo self test, run by _demo_check. Each check returns {ok; detail; fix}; a check that
// raises a 4D error is caught (Try) and reported as failed with the error text, and the
// other checks still run.
// - Data checks only read.
// - Logic checks build throwaway records inside a transaction that is always cancelled, so
//   nothing they create stays in the database (only the lot sequence number moves on).
// Nothing here writes an event, a comment or an NCMN number.
Class constructor
	This:C1470.results:=New collection:C1472
	This:C1470.inTransaction:=False:C215
	This:C1470.d6Steps:=New collection:C1472
	This:C1470.step:=""
	
Function run()->$report : Collection
	var $check : Object
	var $r : Variant
	var $errors : Collection
	var $checks : Collection
	
	$checks:=New collection:C1472(\
		New object:C1471("name"; "checkSequences"; "label"; "Lot, job and inventory numbers: a new record gets a free number"); \
		New object:C1471("name"; "checkStaff"; "label"; "Demo people and their profiles"); \
		New object:C1471("name"; "checkStepFile"; "label"; "Customer Microchip + step file Microchip - Group D6"); \
		New object:C1471("name"; "checkReference"; "label"; "Hold code, step properties, bins"); \
		New object:C1471("name"; "checkTravellers"; "label"; "Traveller print templates"); \
		New object:C1471("name"; "checkGafFile"; "label"; "GAF-1022 file opens (Document Control > View)"); \
		New object:C1471("name"; "checkFormsAndSpecs"; "label"; "Forms & Specs: each step lists its own documents"); \
		New object:C1471("name"; "checkTools"; "label"; "Tools: step 1 asks for a microscope, expired ones hidden"); \
		New object:C1471("name"; "checkQASignoff"; "label"; "QA sign-off required when QSR is ticked in Planning"); \
		New object:C1471("name"; "checkHistory"; "label"; "History lines (punch in, QA, tools, interruptions, holds, SN)"); \
		New object:C1471("name"; "checkMerge"; "label"; "Merge Lot (whole lot, SN, bins, date codes, closing the merged lot)"); \
		New object:C1471("name"; "checkMergeBlocked"; "label"; "Merge Lot refuses a held lot and lots of another job"); \
		New object:C1471("name"; "checkSplit"; "label"; "Split Lot"); \
		New object:C1471("name"; "checkQuoteRevision"; "label"; "Quote New revision: frozen copy kept when the quote and its terms change"); \
		New object:C1471("name"; "checkQuoteLines"; "label"; "Quote lines: minimum lot charge, move up / down with renumbering"); \
		New object:C1471("name"; "checkQuotePriceFloor"; "label"; "Quote line unit price below its floor, or a missing zero"); \
		New object:C1471("name"; "checkQuoteMinCharge"; "label"; "Quote line minimum lot charge from the price list, force and block modes"); \
		New object:C1471("name"; "checkDefaultAssumptions"; "label"; "New quote: only the default assumptions attached"); \
		New object:C1471("name"; "checkSalesLifecycle"; "label"; "Lead to quote: create quote, sent, PO and job on the lead, won, reopen, void, follow-ups"); \
		New object:C1471("name"; "checkSalesViews"; "label"; "Lead columns (pipeline, next follow-up, open) and the lead / quote views"); \
		New object:C1471("name"; "checkJobCosts"; "label"; "Job costs (subcon, actual, markup), roll-up and the To Ship view"); \
		New object:C1471("name"; "checkProcessTime"; "label"; "Standard processing time: process value, step override, time per unit"); \
		New object:C1471("name"; "checkProjectedCompletion"; "label"; "Estimated completion: remaining hours from now or from the punch-in, late flag"); \
		New object:C1471("name"; "checkLedgerData"; "label"; "Ledger data: every journal entry balanced, accounts exist, accounts with the main roles"); \
		New object:C1471("name"; "checkLedger"; "label"; "Ledger: post, balances, unbalanced entry refused, trial balance, closing date, void"); \
		New object:C1471("name"; "checkInvoicePosting"; "label"; "Invoice posting: post, edit, unpost, void, not shipped / PO over refused"); \
		New object:C1471("name"; "checkReceivePayment"; "label"; "Receive payment: discount, partial / full, credit kept and applied, void, refusals"); \
		New object:C1471("name"; "checkBankDeposit"; "label"; "Make deposit and transfer: payments out of Undeposited funds, other money, fee, void, refusals"); \
		New object:C1471("name"; "checkCreditMemo"; "label"; "Credit memos: from an invoice (entry, PO, balance), stand-alone credit applied later, refusals, void"); \
		New object:C1471("name"; "checkReceivablesData"; "label"; "Receivables: A/R account = open invoices - open credits (apart from the legacy gap), lists up to date"); \
		New object:C1471("name"; "checkReceivablesList"; "label"; "Sales / Received Transactions follow invoices, payments, credit memos and voids, with the A/R account"))
	
	For each ($check; $checks)
		This:C1470.step:=""  // a check may name where it is, for the error line
		$r:=Try(This:C1470[$check.name].call(This:C1470))
		If (This:C1470.inTransaction)
			ds:C1482.cancelTransaction()
			This:C1470.inTransaction:=False:C215
		End if 
		cs:C1710.ga_quoteMinCharge.me._testMode:=""  // a check that stopped on an error leaves no test mode
		If (Value type:C1509($r)#Is object:K8:27)
			$errors:=Last errors:C1799
			$r:=This:C1470._r(False:C215; "4D error"+Choose:C955(String:C10(This:C1470.step)=""; ""; " ("+This:C1470.step+")")+": "+Choose:C955($errors.length=0; "unknown"; This:C1470._errorStack($errors)); "Send this line to Claude.")
		End if 
		$r.label:=$check.label
		This:C1470.results.push($r)
	End for each 
	$report:=This:C1470.results
	
	
	// ---------------------------------------------------------------------------------
	// data
	// ---------------------------------------------------------------------------------
	
Function checkSequences()->$r : Object
	var $res : Object
	var $t : Object
	var $lines : Collection
	var $ok : Boolean
	
	// the only check that changes something: it repairs the counters (see _fix_sequences)
	$res:=_fix_sequences
	$ok:=True:C214
	$lines:=New collection:C1472
	For each ($t; $res.tables)
		Case of 
			: (Num:C11($t.after)<=Num:C11($t.highest))
				$ok:=False:C215
				$lines.push($t.table+": counter "+String:C10($t.after)+", highest number "+String:C10($t.highest)+" - new records would fail to save")
			: (Bool:C1537($t.changed))
				$lines.push($t.table+" REPAIRED: the counter was "+String:C10($t.before)+" while numbers go up to "+String:C10($t.highest)+" - every new record failed to save (duplicated key). Now "+String:C10($t.after))
			Else 
				$lines.push($t.table+": counter "+String:C10($t.after)+", highest number "+String:C10($t.highest))
		End case 
	End for each 
	$r:=This:C1470._r($ok; $lines.join(" | "); "Send this line to Claude.")
	
Function checkStaff()->$r : Object
	var $expect : Collection
	var $e : Object
	var $ident : Text
	var $res : Object
	var $problems : Collection
	
	$problems:=New collection:C1472
	$expect:=New collection:C1472(\
		New object:C1471("code"; "001730"; "yes"; New collection:C1472("rc"; "pr"); "no"; New collection:C1472("qa")); \
		New object:C1471("code"; "001492"; "yes"; New collection:C1472("cs"); "no"; New collection:C1472("rc")); \
		New object:C1471("code"; "001695"; "yes"; New collection:C1472("qa"); "no"; New collection:C1472); \
		New object:C1471("code"; "001571"; "yes"; New collection:C1472("en"); "no"; New collection:C1472))
	For each ($e; $expect)
		For each ($ident; $e.yes)
			$res:=Staff_isInUserProfile($e.code; $ident)
			If (Not:C34(Bool:C1537($res.success)))
				$problems.push($e.code+": "+String:C10($res.failureReason))
			Else 
				If (Not:C34(Bool:C1537($res.isInProfile)))
					$problems.push($e.code+" is not in profile "+$ident)
				End if 
			End if 
		End for each 
		For each ($ident; $e.no)
			$res:=Staff_isInUserProfile($e.code; $ident)
			If (Bool:C1537($res.isInProfile))
				$problems.push($e.code+" is in profile "+$ident+" (the demo expects a refusal)")
			End if 
		End for each 
	End for each 
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "001730 rc+pr, 001492 cs, 001695 qa, 001571 en - and the refusals work"; $problems.join("; ")); "Run _demo_prepare, then restart 4D.")
	
Function checkStepFile()->$r : Object
	var $customer : 4D:C1709.Entity
	var $stepFile : 4D:C1709.Entity
	var $item : Object
	var $step : 4D:C1709.Entity
	var $template : 4D:C1709.Entity
	var $missing : Integer
	var $names : Collection
	
	$customer:=ds:C1482.Customer.query("name = :1 AND vendor = :2"; "Microchip Technology Inc"; False:C215).first()
	If ($customer=Null:C1517)
		return This:C1470._r(False:C215; "No customer named exactly \"Microchip Technology Inc\""; "Run _demo_prepare.")
	End if 
	$stepFile:=ds:C1482.StepFile.query("name = :1 AND UUID_Customer = :2"; "Microchip - Group D6"; $customer.UUID).first()
	If ($stepFile=Null:C1517)
		return This:C1470._r(False:C215; "Step file \"Microchip - Group D6\" is not linked to the customer"; "Run _import_steps_files.")
	End if 
	$missing:=0
	$names:=New collection:C1472
	This:C1470.d6Steps:=New collection:C1472
	This:C1470.step:=""
	If ($stepFile.stepsDefinition#Null:C1517) && ($stepFile.stepsDefinition.items#Null:C1517)
		For each ($item; $stepFile.stepsDefinition.items)
			// the same lookup as Planning > Add Step from Step File (panel_planning)
			$step:=Null:C1517
			If (Not:C34(cs:C1710.sfw_string.me.isAnEmptyUUID(String:C10($item.UUID_Step))))
				$step:=ds:C1482.Step.query("UUID = :1"; String:C10($item.UUID_Step)).first()
			End if 
			If ($step=Null:C1517) && (Num:C11($item.step_template)>0)
				$template:=ds:C1482.StepTemplate.query("templateNumber = :1"; Num:C11($item.step_template)).first()
				If ($template#Null:C1517)
					$step:=ds:C1482.Step.query("UUID_StepTemplate = :1"; $template.UUID).first()
				End if 
			End if 
			If ($step=Null:C1517)
				$missing+=1
			Else 
				This:C1470.d6Steps.push($step)
				$names.push(This:C1470._firstLine($step.description))
			End if 
		End for each 
	End if 
	Case of 
		: (This:C1470.d6Steps.length=0)
			$r:=This:C1470._r(False:C215; Choose:C955($missing=0; "The step file has no step"; "None of its "+String:C10($missing)+" steps could be found (by step or by template number)"); "Run _import_steps, then _import_steps_files.")
		: ($missing>0)
			$r:=This:C1470._r(False:C215; String:C10($missing)+" step(s) of the file point at no Step"; "Run _import_steps, then _import_steps_files.")
		Else 
			$r:=This:C1470._r(True:C214; String:C10(This:C1470.d6Steps.length)+" steps: "+$names.join(" / "); "")
	End case 
	
Function checkReference()->$r : Object
	var $problems : Collection
	var $name : Text
	var $noBarcode : Integer
	var $bin : 4D:C1709.Entity
	
	$problems:=New collection:C1472
	If (ds:C1482.HoldCode.query("Code = :1"; "3rd Optical").length=0)
		$problems.push("hold code \"3rd Optical\" missing")
	End if 
	For each ($name; New collection:C1472("QSR"; "OCR"; "SNA"; "NSP"))
		If (ds:C1482.StepProperty.query("name = :1"; $name).length=0)
			$problems.push("step property "+$name+" missing")
		End if 
	End for each 
	If (ds:C1482.Bin.query("binLocationPath = :1"; "@CBNT1@").length=0)
		$problems.push("no bin under CBNT1")
	End if 
	$noBarcode:=0
	For each ($bin; ds:C1482.Bin.all())
		If ($bin.moreData=Null:C1517)
			$noBarcode+=1
		Else 
			If (String:C10($bin.moreData.barcodeData)="")
				$noBarcode+=1
			End if 
		End if 
	End for each 
	If ($noBarcode>0)
		$problems.push(String:C10($noBarcode)+" bin(s) without a barcode")
	End if 
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "3rd Optical, QSR / OCR / SNA / NSP, CBNT1 bins with barcodes"; $problems.join("; ")); "Run _demo_prepare.")
	
Function checkTravellers()->$r : Object
	var $problems : Collection
	var $name : Text
	
	$problems:=New collection:C1472
	For each ($name; New collection:C1472("Lot Traveller"; "Production Lot Traveller"))
		If (ds:C1482.dfd_Template.query("name = :1"; $name).length=0)
			$problems.push("\""+$name+"\" missing")
		End if 
	End for each 
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "Lot Traveller and Production Lot Traveller found"; $problems.join("; ")); "Lot Traveller: run _import_lotTraveller. Production Lot Traveller: run _demo_prepare.")
	
Function checkGafFile()->$r : Object
	var $spec : 4D:C1709.Entity
	var $doc : 4D:C1709.Entity
	var $file : 4D:C1709.File
	
	$spec:=ds:C1482.Specification.query("spec = :1 AND suppress = :2"; "GAF-1022"; False:C215).first()
	If ($spec=Null:C1517)
		return This:C1470._r(False:C215; "GAF-1022 not in Document Control"; "Run _import_specControl, then _import_specFiles.")
	End if 
	$doc:=ds:C1482.sfw_Document.query("UUID_target = :1"; $spec.UUID).orderBy("stmp desc").first()
	If ($doc=Null:C1517)
		return This:C1470._r(False:C215; "GAF-1022 has no file attached"; "Run _import_specFiles (not as a dry run).")
	End if 
	$file:=cs:C1710.ga_stepDocuments.me.localFile($doc.UUID)
	Case of 
		: ($file=Null:C1517)
			$r:=This:C1470._r(False:C215; "The file of GAF-1022 is missing on the server (DocumentData)"; "Run _import_specFiles again.")
		: ($file.size=0)
			$r:=This:C1470._r(False:C215; "The file of GAF-1022 is empty"; "Run _import_specFiles again.")
		Else 
			$r:=This:C1470._r(True:C214; "GAF-1022 rev "+String:C10($spec.revision)+": "+String:C10($file.size)+" bytes, "+$file.extension; "")
	End case 
	
Function checkFormsAndSpecs()->$r : Object
	var $step : 4D:C1709.Entity
	var $lotStep : 4D:C1709.Entity
	var $rows : Collection
	var $lists : Collection
	var $lines : Collection
	var $first : Collection
	var $res : Object
	var $i : Integer
	
	If (This:C1470.d6Steps.length=0)
		return This:C1470._r(False:C215; "No step to test (see the step file check)"; "Fix the step file check first.")
	End if 
	// a throwaway lot step per D6 step, saved inside a transaction that run() cancels
	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$lists:=New collection:C1472
	$lines:=New collection:C1472
	$i:=0
	For each ($step; This:C1470.d6Steps)
		$i+=1
		$lotStep:=ds:C1482.LotStep.new()
		$lotStep.UUID:=Generate UUID:C1066
		$lotStep.UUID_Step:=$step.UUID
		$lotStep.order:=$i
		$res:=$lotStep.save()
		$rows:=cs:C1710.ga_stepDocuments.me.listFor($lotStep)
		$lists.push($rows.extract("spec").join(","))
		$lines.push("step "+String:C10($i)+": "+Choose:C955($rows.length=0; "(none)"; $rows.extract("spec").join(" ")))
	End for each 
	$first:=Split string:C1554($lists[0]; ",")
	Case of 
		: ($lists[0]="")
			$r:=This:C1470._r(False:C215; "Step 1 (Incoming QC) lists no document. "+$lines.join(" | "); "Run _import_gafLinks with Apply.")
		: ($first.indexOf("GAF-1022")=-1)
			$r:=This:C1470._r(False:C215; "GAF-1022 is not on step 1. "+$lines.join(" | "); "Run _import_gafLinks with Apply.")
		: ($lists.distinct().length=1) && ($lists.length>1)
			$r:=This:C1470._r(False:C215; "Every step lists the same documents. "+$lines.join(" | "); "Send this line to Claude.")
		Else 
			$r:=This:C1470._r(True:C214; $lines.join(" | "); "")
	End case 
	
Function checkTools()->$r : Object
	var $template : 4D:C1709.Entity
	var $microscope : 4D:C1709.Entity
	var $offered : 4D:C1709.EntitySelection
	var $expired : 4D:C1709.EntitySelection
	var $offeredDated : 4D:C1709.EntitySelection
	var $types : Collection
	
	If (This:C1470.d6Steps.length=0)
		return This:C1470._r(False:C215; "No step to test (see the step file check)"; "Fix the step file check first.")
	End if 
	$template:=This:C1470.d6Steps[0].stepTemplate
	If ($template=Null:C1517)
		return This:C1470._r(False:C215; "Step 1 has no step template"; "Run _import_stepTemplates, then _import_steps.")
	End if 
	$types:=$template.stepTemplateToolTypes.orderBy("order asc").extract("toolType.name")
	$microscope:=ds:C1482.ToolType.query("name = :1"; "Microscope").first()
	Case of 
		: ($types.indexOf("Microscope")=-1)
			return This:C1470._r(False:C215; "Template "+String:C10($template.name)+" asks for: "+Choose:C955($types.length=0; "no tool"; $types.join(", ")); "Housekeeping > Step Templates > "+String:C10($template.name)+": add the Microscope tool type.")
		: ($microscope=Null:C1517)
			return This:C1470._r(False:C215; "No tool type named Microscope"; "Run _demo_prepare.")
	End case 
	// the same query as the tool picker (lb_tools)
	$offered:=ds:C1482.Tool.query("UUID_ToolType = :1 AND (date >= :2 OR date = :3)"; $microscope.UUID; Current date:C33; !00-00-00!)
	$expired:=ds:C1482.Tool.query("UUID_ToolType = :1 AND date < :2 AND date # :3"; $microscope.UUID; Current date:C33; !00-00-00!)
	$offeredDated:=$offered.query("date # :1"; !00-00-00!)
	Case of 
		: ($offeredDated.length=0)
			$r:=This:C1470._r(False:C215; "No microscope with a valid date would be offered ("+String:C10($offered.length)+" offered, all without a date)"; "Run _demo_toolDates.")
		: ($expired.length=0)
			$r:=This:C1470._r(False:C215; "No microscope is expired, so the filter shows nothing"; "Run _demo_toolDates.")
		Else 
			$r:=This:C1470._r(True:C214; "Template "+String:C10($template.name)+" -> Microscope. Offered: "+String:C10($offered.length)+" (e.g. "+cs:C1710.sfw_string.me.trimSpace(String:C10($offeredDated.orderBy("name asc").first().name))+" valid until "+String:C10($offeredDated.orderBy("name asc").first().date)+"), hidden: "+String:C10($expired.length)+" (e.g. "+cs:C1710.sfw_string.me.trimSpace(String:C10($expired.orderBy("name asc").first().name))+")"; "")
	End case 
	
	
	// ---------------------------------------------------------------------------------
	// logic, on throwaway records
	// ---------------------------------------------------------------------------------
	
Function checkQASignoff()->$r : Object
	var $lotStep : 4D:C1709.Entity
	var $on : Boolean
	var $off : Boolean
	
	// Planning ticks write "enabled"; the import writes "enable"
	$lotStep:=ds:C1482.LotStep.new()
	$lotStep.properties:=New object:C1471("items"; New collection:C1472(New object:C1471("name"; "QSR"; "enable"; False:C215; "enabled"; True:C214)))
	$on:=LotStep_hasQASignoff($lotStep)
	$lotStep.properties:=New object:C1471("items"; New collection:C1472(New object:C1471("name"; "QSR"; "enable"; False:C215; "enabled"; False:C215)))
	$off:=LotStep_hasQASignoff($lotStep)
	$r:=This:C1470._r($on & Not:C34($off); "QSR ticked -> sign-off required: "+Choose:C955($on; "yes"; "NO")+"; not ticked -> required: "+Choose:C955($off; "YES"; "no"); "Send this line to Claude.")
	
Function checkHistory()->$r : Object
	var $step : 4D:C1709.Entity
	var $lot : 4D:C1709.Entity
	var $lines : Collection
	var $problems : Collection
	var $text : Text
	var $word : Text
	
	$problems:=New collection:C1472
	$step:=ds:C1482.LotStep.new()
	$step.order:=1
	$step.description:="INCOMING QC INSPECTION"
	$step.dateIn:=Current date:C33
	$step.qtyIn:=80
	$step.inOperator:="001730"
	$step.approvedBy:="001695"
	$step.tools:=New object:C1471("items"; New collection:C1472(New object:C1471("order"; 1; "toolType"; "Microscope"; "toolName"; "LP-2"; "toolDate"; Current date:C33+30)))
	$step.stepInterruptions:=New object:C1471("items"; New collection:C1472(New object:C1471("start_date"; Current date:C33; "start_time"; "09:00:00"; "end_date"; Current date:C33; "end_time"; "09:15:00"; "engineer"; "001571"; "description"; "Microscope recalibration")))
	$lines:=cs:C1710.ga_events.me.stepChanges(New object:C1471; $step).extract("text")
	$text:=$lines.join(" | ")
	For each ($word; New collection:C1472("punched in"; "QA sign-off"; "tool Microscope"; "interruption"))
		If (Position:C15($word; $text)=0)
			$problems.push("no \""+$word+"\" line")
		End if 
	End for each 
	
	$lot:=ds:C1482.Lot.new()
	$lot.lotHold:=New object:C1471("items"; New collection:C1472(New object:C1471("UUID"; Generate UUID:C1066; "action"; "on"; "hold_code"; "3rd Optical"; "hold_reason"; "chipped lid"; "performedBy"; "001730")))
	$lot.snTable:=New object:C1471("items"; New collection:C1472(New object:C1471("id"; 1; "pass"; True:C214); New object:C1471("id"; 2; "pass"; True:C214)))
	$lot.snRangeMin:=1
	$lot.snRangeMax:=2
	$lines:=cs:C1710.ga_events.me.lotChanges(New object:C1471; $lot).extract("text")
	For each ($word; New collection:C1472("Hold ON - 3rd Optical"; "SN table generated"))
		If (Position:C15($word; $lines.join(" | "))=0)
			$problems.push("no \""+$word+"\" line")
		End if 
	End for each 
	$text:=$text+" | "+$lines.join(" | ")
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; Substring:C12($text; 1; 300); $problems.join("; ")+". Got: "+Substring:C12($text; 1; 300)); "Send this line to Claude.")
	
Function checkMerge()->$r : Object
	var $t : Object
	var $res : Object
	var $child : 4D:C1709.Entity
	var $step : 4D:C1709.Entity
	var $problems : Collection
	var $rows : Collection
	var $sn : Collection
	
	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472
	$t:=This:C1470._testLots()
	
	$rows:=cs:C1710.LotMergeService.me.candidates($t.mother)
	If ($rows.query("UUID = :1 AND allowed = :2"; $t.child.UUID; True:C214).length=0)
		$problems.push("the sublot is not offered as an allowed candidate ("+$rows.extract("message").join("; ")+")")
	End if 
	
	$res:=cs:C1710.LotMergeService.me.executeMerge($t.mother; $t.child.UUID)
	If (Not:C34(Bool:C1537($res.success)))
		return This:C1470._r(False:C215; "Merge refused: "+String:C10($res.message); "Send this line to Claude.")
	End if 
	$res:=$t.mother.save()  // what the panel Save does
	
	If ($t.mother.ourCount#5)
		$problems.push("count "+String:C10($t.mother.ourCount)+" instead of 5")
	End if 
	If (String:C10($t.mother.dateCode)#"2440,2441")
		$problems.push("date codes \""+String:C10($t.mother.dateCode)+"\" instead of 2440,2441")
	End if 
	$sn:=$t.mother.snTable.items.query("split_out = :1"; True:C214)
	If ($sn.length>0)
		$problems.push("SN "+$sn.extract("id").join(",")+" still split out")
	End if 
	$step:=ds:C1482.LotStep.query("UUID_Lot = :1 AND order = :2"; $t.mother.UUID; 2).first()
	If ($step.qtyIn#5)
		$problems.push("current step qty in "+String:C10($step.qtyIn)+" instead of 5")
	End if 
	If (Num:C11($step.bins.items.query("num = :1"; 1).first().quantity)#5)
		$problems.push("bin 1 holds "+String:C10($step.bins.items.query("num = :1"; 1).first().quantity)+" instead of 5")
	End if 
	If ($step.snTable.items.query("id = :1"; 5).length=0)
		$problems.push("SN 5 not back on the current step")
	End if 
	$child:=ds:C1482.Lot.get($t.child.UUID)
	If ($child.ourCount#0) || ($child.location#"merged") || ($child.dateOut#Current date:C33)
		$problems.push("merged lot not closed (count "+String:C10($child.ourCount)+", location "+String:C10($child.location)+", date out "+String:C10($child.dateOut)+")")
	End if 
	If (Position:C15("Acquired by lot#"; String:C10($child.comment))=0)
		$problems.push("merged lot has no \"Acquired by\" comment")
	End if 
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "count 3+2=5, date codes 2440,2441, SN 4-5 back, bins and qty in summed, merged lot closed"; $problems.join("; ")); "Send this line to Claude.")
	
Function checkMergeBlocked()->$r : Object
	var $t : Object
	var $check : Object
	var $other : 4D:C1709.Entity
	var $job : 4D:C1709.Entity
	var $problems : Collection
	var $res : Object
	
	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472
	$t:=This:C1470._testLots()
	
	$t.child.onHold:=True:C214
	$res:=$t.child.save()
	$check:=cs:C1710.LotMergeService.me.checkMerge($t.mother; $t.child)
	If ($check.allowed)
		$problems.push("a held lot was allowed")
	End if 
	
	$job:=ds:C1482.Job.new()
	$job.UUID:=Generate UUID:C1066
	$res:=$job.save()
	$other:=ds:C1482.Lot.new()
	$other.UUID:=Generate UUID:C1066
	$other.UUID_Job:=$job.UUID
	$other.lotNumber:="DEMOCHECK-OTHER"
	$other.dateIn:=Current date:C33
	$other.ourCount:=10
	$res:=$other.save()
	If (cs:C1710.LotMergeService.me.candidates($t.mother).query("UUID = :1"; $other.UUID).length>0)
		$problems.push("a lot of another job was offered")
	End if 
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "held lot: \""+String:C10($check.message)+"\"; other job: not listed"; $problems.join("; ")); "Send this line to Claude.")
	
Function checkSplit()->$r : Object
	var $t : Object
	var $gate : Object
	var $res : Object
	var $step : 4D:C1709.Entity
	var $problems : Collection
	
	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472
	$t:=This:C1470._testLots()
	
	$gate:=cs:C1710.LotSplitService.me.canSplitAtCurrentStep($t.mother; New object:C1471("inModification"; True:C214))
	If (Not:C34($gate.allowed))
		return This:C1470._r(False:C215; "Split refused: "+String:C10($gate.message); "Send this line to Claude.")
	End if 
	$res:=cs:C1710.LotSplitService.me.executeSplit($t.mother; New object:C1471("quantity"; 1; "selectedSnIds"; New collection:C1472(1)))
	If (Not:C34(Bool:C1537($res.success)))
		return This:C1470._r(False:C215; "Split failed: "+String:C10($res.message); "Send this line to Claude.")
	End if 
	$step:=ds:C1482.LotStep.query("UUID_Lot = :1 AND order = :2"; $t.mother.UUID; 2).first()
	If ($step.qtyIn#2)
		$problems.push("mother step qty in "+String:C10($step.qtyIn)+" instead of 2")
	End if 
	If ($t.mother.ourCount#2)
		$problems.push("mother count "+String:C10($t.mother.ourCount)+" instead of 2")
	End if 
	If ($res.child.ourCount#1)
		$problems.push("sublot count "+String:C10($res.child.ourCount)+" instead of 1")
	End if 
	If (ds:C1482.LotStep.query("UUID_Lot = :1"; $res.child.UUID).length=0)
		$problems.push("sublot has no steps")
	End if 
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "1 unit (SN 1) moved to a sublot with its steps; mother count and step qty reduced"; $problems.join("; ")); "Send this line to Claude.")
	
	
	// A quote with one line and one assumption is frozen by QuoteEntity.newRevision, then the line,
	// the Assumption record and the quote change: the revision must still hold the old values, and
	// the quote must be at the next revision level. Uses the Revision levels of the data file (two
	// test ones when there are fewer than two).
Function checkQuoteRevision()->$r : Object
	var $levels : 4D:C1709.EntitySelection
	var $level; $assumption; $line : 4D:C1709.Entity
	var $quote : cs:C1710.QuoteEntity
	var $revision : cs:C1710.QuoteRevisionEntity
	var $res : Object
	var $problems : Collection
	var $i : Integer

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472

	This:C1470.step:="revision levels"
	$levels:=ds:C1482.Revision.all().orderBy("levelID asc")
	If ($levels.length<2)
		For ($i; 1; 2)
			$level:=ds:C1482.Revision.new()
			$level.levelID:=Num:C11(ds:C1482.Revision.all().max("levelID"))+1
			$level.code:="DC"+String:C10($i)
			$level.name:="DEMOCHECK "+String:C10($i)
			$res:=$level.save()
		End for
		$levels:=ds:C1482.Revision.all().orderBy("levelID asc")
	End if

	This:C1470.step:="test quote"
	$assumption:=ds:C1482.Assumption.new()
	$assumption.code:="DEMOCHECK"
	$assumption.value:="Original assumption text"
	$res:=$assumption.save()

	$quote:=ds:C1482.Quote.new()
	$quote.code:="DEMOCHECK"
	$quote.subject:="Demo check quote"
	$quote.UUID_Revision:=$levels[0].UUID
	$quote.assumptions:=New object:C1471("UUIDs"; New collection:C1472($assumption.UUID))
	$quote.termsConditions:=New object:C1471("UUIDs"; New collection:C1472)
	$res:=$quote.save()

	$line:=ds:C1482.QuoteLine.new()
	$line.UUID_Quote:=$quote.UUID
	$line.num:=1
	$line.description:="Electrical test"
	$line.quantity:=10
	$line.unitPrice:=5
	$res:=$line.save()

	This:C1470.step:="newRevision"
	$res:=$quote.newRevision($levels[0].UUID; $levels[1].UUID; "demo check")
	If (Not:C34(Bool:C1537($res.success)))
		return This:C1470._r(False:C215; "New revision failed: "+String:C10($res.message); "Send this line to Claude.")
	End if

	This:C1470.step:="changes after the revision"
	// later changes, which the frozen copy must not see
	$assumption.value:="Changed assumption text"
	$res:=$assumption.save()
	$line.quantity:=20
	$res:=$line.save()
	$quote.reload()
	$quote.subject:="Changed subject"
	$res:=$quote.save()

	This:C1470.step:="reading the revision"
	$revision:=ds:C1482.QuoteRevision.query("UUID_Quote = :1"; $quote.UUID).first()
	Case of
		: ($revision=Null:C1517)
			$problems.push("no QuoteRevision record")
		Else
			If ($revision.num#1)
				$problems.push("revision # "+String:C10($revision.num)+" instead of 1")
			End if
			If (String:C10($revision.snapshot.assumptions[0].value)#"Original assumption text")
				$problems.push("frozen assumption \""+String:C10($revision.snapshot.assumptions[0].value)+"\"")
			End if
			If (Num:C11($revision.snapshot.quoteLines[0].amount)#50)
				$problems.push("frozen line amount "+String:C10($revision.snapshot.quoteLines[0].amount)+" instead of 50")
			End if
			If (String:C10($revision.snapshot.quoteSubject)#"Demo check quote")
				$problems.push("frozen subject \""+String:C10($revision.snapshot.quoteSubject)+"\"")
			End if
			If (String:C10($revision.snapshot.quoteRevision)#String:C10($levels[0].name))
				$problems.push("frozen as \""+String:C10($revision.snapshot.quoteRevision)+"\" instead of \""+String:C10($levels[0].name)+"\"")
			End if
	End case
	If ($quote.UUID_Revision#$levels[1].UUID)
		$problems.push("the quote did not move to the next revision")
	End if
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "revision "+String:C10($levels[0].name)+" kept with its line, subject and assumption text after they changed; quote moved to "+String:C10($levels[1].name); $problems.join("; ")); "Send this line to Claude.")


	// A quote with three lines: the amount is quantity x unit price, or the minimum lot charge when
	// it is higher; Move up / down swaps two lines and leaves them numbered 1..n (QuoteEntity.moveLine).
Function checkQuoteLines()->$r : Object
	var $quote : cs:C1710.QuoteEntity
	var $line : cs:C1710.QuoteLineEntity
	var $res : Object
	var $problems : Collection
	var $i : Integer
	var $order : Text

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472

	This:C1470.step:="test quote"
	$quote:=ds:C1482.Quote.new()
	$quote.code:="DEMOCHECK"
	$quote.subject:="Demo check quote lines"
	$res:=$quote.save()
	// numbered 1, 3, 7 as after deletes or a legacy import
	For ($i; 1; 3)
		$line:=ds:C1482.QuoteLine.new()
		$line.UUID_Quote:=$quote.UUID
		$line.num:=Choose:C955($i-1; 1; 3; 7)
		$line.description:="L"+String:C10($i)
		$line.quantity:=10
		$line.unitPrice:=5
		$line.minLotCharge:=Choose:C955($i-1; 0; 200; 20)  // above, then below quantity x unit price
		$res:=$line.save()
	End for

	This:C1470.step:="amounts"
	cs:C1710.ga_quoteMinCharge.me._testMode:="force"  // whatever the QuoteMinLotChargeMode setting
	If ($quote.amountNumber#(50+200+50))
		$problems.push("quote total "+String:C10($quote.amountNumber)+" instead of 300 (50 + minimum 200 + 50)")
	End if
	cs:C1710.ga_quoteMinCharge.me._testMode:=""

	This:C1470.step:="move"
	$line:=$quote.lines.query("description = :1"; "L3").first()
	If (Not:C34($quote.moveLine($line.UUID; -1)))
		$problems.push("L3 not moved up")
	End if
	$line:=$quote.lines.query("description = :1"; "L1").first()
	If ($quote.moveLine($line.UUID; -1))
		$problems.push("the first line moved up")
	End if
	$order:=""
	For each ($line; $quote.lines.orderBy("num asc"))
		$line.reload()  // 4D Remote: the client may still hold a line as it was first loaded
		$order+=$line.description+"="+String:C10($line.num)+" "
	End for each
	If ($order#"L1=1 L3=2 L2=3 ")
		$problems.push("order after the moves \""+$order+"\" instead of \"L1=1 L3=2 L2=3\"")
	End if
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "minimum lot charge applied only when higher; lines moved and renumbered 1..n"; $problems.join("; ")); "Send this line to Claude.")


	// ga_quoteMinCharge on lines that are never saved: force and block amounts, an imported minimum
	// kept, then (in a cancelled transaction) a price list row for a step's process filling the
	// minimum of a line built from that step. No dialog.
Function checkQuoteMinCharge()->$r : Object
	var $min : cs:C1710.ga_quoteMinCharge
	var $line : cs:C1710.QuoteLineEntity
	var $step : cs:C1710.StepEntity
	var $item : cs:C1710.PriceListItemEntity
	var $problems : Collection
	var $res : Object
	var $detail : Text

	$problems:=New collection:C1472
	$min:=cs:C1710.ga_quoteMinCharge.me
	$line:=ds:C1482.QuoteLine.new()
	$line.num:=1
	$line.quantity:=10
	$line.unitPrice:=5
	$line.minLotCharge:=200

	This:C1470.step:="modes"
	$min._testMode:="force"
	If ($line.amount#200)
		$problems.push("force: amount "+String:C10($line.amount)+" instead of 200")
	End if
	$min._testMode:="block"
	If ($line.amount#50)
		$problems.push("block: amount "+String:C10($line.amount)+" instead of 50 (10 x 5)")
	End if
	If (Not:C34($min.isUnder($line)))
		$problems.push("10 x 5 under 200 not flagged")
	End if
	$min._testMode:=""

	This:C1470.step:="legacy kept"
	If ($min.sourceOf($line)#"legacy")
		$problems.push("a minimum without a source is \""+$min.sourceOf($line)+"\" instead of \"legacy\"")
	End if
	If ($min.applyDefault($line)) || ($line.minLotCharge#200)
		$problems.push("an imported minimum was replaced by "+String:C10($line.minLotCharge))
	End if

	This:C1470.step:="price list"
	$detail:="force raises the amount, block flags it; an imported minimum is kept"
	$step:=ds:C1482.Step.query("UUID_StepProcess # :1"; "0"*32).first()
	If ($step=Null:C1517) || ($step.stepProcess=Null:C1517)
		$detail+="; price list not tested: no step has a process"
	Else
		ds:C1482.startTransaction()
		This:C1470.inTransaction:=True:C214
		$item:=ds:C1482.PriceListItem.new()
		$item.code:="DEMOCHECK"
		$item.description:="Demo check minimum lot charge"
		$item.UUID_StepProcess:=$step.UUID_StepProcess
		$item.UUID_Customer:="0"*32
		$item.minLotCharge:=987654
		$item.active:=True:C214
		$res:=$item.save()
		$line:=ds:C1482.QuoteLine.new()
		$line.num:=1
		$line.quantity:=10
		$line.unitPrice:=5
		$line.moreData:=New object:C1471("build"; New object:C1471("steps"; New collection:C1472(New object:C1471("UUID"; $step.UUID))))
		If (Not:C34($min.applyDefault($line))) || ($line.minLotCharge#987654) || ($min.sourceOf($line)#"priceList")
			$problems.push("built line: minimum "+String:C10($line.minLotCharge)+" ("+$min.sourceOf($line)+") instead of 987654 from the price list")
		End if
		If ($line.moreData.build=Null:C1517)
			$problems.push("applyDefault dropped moreData.build")
		End if
		$detail+="; a line built from "+$step.stepProcess.name+" gets the price list minimum"
	End if
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; $detail; $problems.join("; ")); "Send this line to Claude.")


	// ga_quotePriceFloor.check on a line that is never saved: a test floor of 100, then no floor
	// (the typo check). No dialog, nothing written.
Function checkQuotePriceFloor()->$r : Object
	var $floor : cs:C1710.ga_quotePriceFloor
	var $line : cs:C1710.QuoteLineEntity
	var $problems : Collection
	var $test : Object
	var $detail : Text

	$problems:=New collection:C1472
	$floor:=cs:C1710.ga_quotePriceFloor.me
	$line:=ds:C1482.QuoteLine.new()
	$line.num:=1
	$line.quantity:=10

	This:C1470.step:="floor 100"
	$floor._testFloor:=100
	For each ($test; New collection:C1472(\
		New object:C1471("price"; 0; "kind"; ""); \
		New object:C1471("price"; 120; "kind"; ""); \
		New object:C1471("price"; 100; "kind"; ""); \
		New object:C1471("price"; 90; "kind"; "floor")))
		$line.unitPrice:=$test.price
		If ($floor.check($line; 0).kind#$test.kind)
			$problems.push(String:C10($test.price)+" with a floor of 100: \""+$floor.check($line; 0).kind+"\" instead of \""+$test.kind+"\"")
		End if
	End for each
	$line.moreData:=New object:C1471("priceFloor"; New object:C1471("price"; 90; "floor"; 100))
	If (Not:C34($floor.isKept($line; $floor.check($line; 0))))
		$problems.push("90 kept below 100 not recognised as kept")
	End if
	$line.clearPriceFloorNote()
	If ($line.moreData.priceFloor#Null:C1517)
		$problems.push("clearPriceFloorNote left the note")
	End if
	$floor._testFloor:=0

	This:C1470.step:="no floor"
	$detail:="below the floor flagged, kept price recognised"
	If ($floor.floorFor($line).value>0)
		$detail+="; typo check not tested: the QuotePriceFloorDemo setting gives every line a floor"
	Else
		For each ($test; New collection:C1472(\
			New object:C1471("price"; 10; "previous"; 100; "kind"; "typo"); \
			New object:C1471("price"; 30; "previous"; 100; "kind"; ""); \
			New object:C1471("price"; 10; "previous"; 0; "kind"; "")))
			$line.unitPrice:=$test.price
			If ($floor.check($line; $test.previous).kind#$test.kind)
				$problems.push(String:C10($test.price)+" after "+String:C10($test.previous)+": \""+$floor.check($line; $test.previous).kind+"\" instead of \""+$test.kind+"\"")
			End if
		End for each
		$detail+=", a price under a fifth of the previous one flagged"
	End if
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; $detail; $problems.join("; ")); "Send this line to Claude.")


	// Assumption.isDefault: some are marked, and a new quote gets exactly those (QuoteEntity.addAssumptions,
	// run by initDefaults). The quote is not saved, so nothing is written.
Function checkDefaultAssumptions()->$r : Object
	var $quote : cs:C1710.QuoteEntity
	var $defaults : Collection
	var $nbAll : Integer
	var $same : Boolean
	var $uuid : Text

	$nbAll:=ds:C1482.Assumption.all().length
	$defaults:=ds:C1482.Assumption.query("isDefault = :1"; True:C214).distinct("UUID")
	If ($defaults.length=0)
		$r:=This:C1470._r(False:C215; "no default assumption among "+String:C10($nbAll)+": a new quote gets none"; "Run _fix_assumptionDefaults (Apply), or tick Default in Administration > Assumptions.")
		return
	End if

	This:C1470.step:="new quote"
	$quote:=ds:C1482.Quote.new()
	$quote.addAssumptions()
	$same:=($quote.assumptions.UUIDs.length=$defaults.length)
	For each ($uuid; $quote.assumptions.UUIDs)
		$same:=$same && ($defaults.indexOf($uuid)#-1)
	End for each
	If ($same)
		$r:=This:C1470._r(True:C214; String:C10($defaults.length)+" of "+String:C10($nbAll)+" assumptions are default, and a new quote gets those"; "")
	Else
		$r:=This:C1470._r(False:C215; "a new quote gets "+String:C10($quote.assumptions.UUIDs.length)+" assumptions instead of the "+String:C10($defaults.length)+" default ones"; "Send this line to Claude.")
	End if


	// The sales lifecycle (ga_sales, ga_followUps, QuoteEntity "Lifecycle") on a throwaway customer,
	// lead and quote: a secondary contact made main; "Create quote" (customer, contacts, 30 days'
	// validity, the lead linked); a quote follow-up listed on the lead; "Mark as sent" (UCR, lead at
	// "Quote Sent"); a PO and its job filling the lead; the PO closing the quote as won
	// (ga_quoteStatus), a second PO changing nothing, the message when the quote loses its PO;
	// "Close as won" (RO, lead won with the reason, follow-up cancelled); "Reopen"; "Void".
	// Inside a cancelled transaction (the lifecycle
	// history lines go with it; a new event type may stay, as at first real use)
Function checkSalesLifecycle()->$r : Object
	var $customer; $contact1; $contact2; $po; $po2; $job : 4D:C1709.Entity
	var $lead : cs:C1710.LeadEntity
	var $quote : cs:C1710.QuoteEntity
	var $followUp : cs:C1710.InteractionEntity
	var $stage : cs:C1710.LeadStageEntity
	var $res; $statusChange : Object
	var $problems : Collection

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472

	This:C1470.step:="test customer and lead"
	$customer:=ds:C1482.Customer.new()
	$customer.name:="DEMOCHECK customer"
	$res:=$customer.save()
	$contact1:=ds:C1482.Contact.new()
	$contact1.UUID_Company:=$customer.UUID
	$contact1.lastName:="DEMOCHECK one"
	$res:=$contact1.save()
	$contact2:=ds:C1482.Contact.new()
	$contact2.UUID_Company:=$customer.UUID
	$contact2.lastName:="DEMOCHECK two"
	$res:=$contact2.save()
	$lead:=ds:C1482.Lead.new()
	$lead.leadCode:="DEMOCHECK"
	$lead.UUID_Customer:=$customer.UUID
	$stage:=ds:C1482.LeadStage.query("code == :1"; "NE").first()
	$lead.currentStageID:=($stage=Null:C1517) ? 0 : $stage.stageID
	$lead.moreData:=New object:C1471("mainContact"; New object:C1471("UUID"; $contact1.UUID); "secondaryContacts"; New collection:C1472($contact2.UUID))
	$res:=$lead.save()

	This:C1470.step:="make main contact"
	If (Not:C34(cs:C1710.ga_sales.me.makeMainContact($lead; $contact2.UUID)))
		$problems.push("Make main contact refused")
	End if
	$res:=$lead.save()
	If (String:C10($lead.moreData.mainContact.UUID)#$contact2.UUID) || ($lead.moreData.secondaryContacts.join(",")#$contact1.UUID)
		$problems.push("contacts not swapped")
	End if

	This:C1470.step:="create quote"
	$res:=cs:C1710.ga_sales.me.createQuoteFromLead($lead)
	If (Not:C34(Bool:C1537($res.success)))
		return This:C1470._r(False:C215; "Create quote failed: "+String:C10($res.message); "Send this line to Claude.")
	End if
	$quote:=$res.quote
	$lead.reload()
	If ($lead.UUID_Quote#$quote.UUID)
		$problems.push("the lead is not linked to its new quote")
	End if
	If ($quote.UUID_Customer#$customer.UUID) || (String:C10($quote.moreData.mainContact.UUID)#$contact2.UUID)
		$problems.push("the quote did not get the lead's customer and main contact")
	End if
	If ($quote.validUntil#Add to date:C393(Current date:C33; 0; 0; $quote.defaultValidityDays()))
		$problems.push("valid until "+String:C10($quote.validUntil)+" instead of today + "+String:C10($quote.defaultValidityDays())+" days")
	End if
	If (String:C10($quote.status.code)#"A")
		$problems.push("new quote status "+String:C10($quote.status.code)+" instead of A")
	End if

	This:C1470.step:="quote follow-up"
	$followUp:=cs:C1710.ga_followUps.me._new(cs:C1710.ga_followUps.me.context($quote); "SCHEDULED")
	$followUp.stmpCreation:=cs:C1710.sfw_stmp.me.now()
	$followUp.stmpFollowUp:=cs:C1710.sfw_stmp.me.build(Current date:C33+7)
	$res:=$followUp.save()
	If (cs:C1710.ga_followUps.me.list($lead).query("UUID = :1"; $followUp.UUID).length#1)
		$problems.push("the quote's follow-up is not listed on its lead")
	End if

	This:C1470.step:="mark as sent"
	$res:=$quote.markAsSent()
	$lead.reload()
	$stage:=cs:C1710.ga_sales.me.stageFor("sent")
	Case of
		: (Not:C34(Bool:C1537($res.success)))
			$problems.push("Mark as sent: "+String:C10($res.message))
		: (String:C10($quote.status.code)#"UCR") || ($quote.stmpSent=0)
			$problems.push("sent quote status "+String:C10($quote.status.code)+", sent stamp "+String:C10($quote.stmpSent))
		: ($stage#Null:C1517) && ($lead.currentStageID#$stage.stageID)
			$problems.push("the lead did not move to Quote Sent")
	End case

	This:C1470.step:="PO and job"
	$po:=ds:C1482.PurchaseOrder.new()
	$po.UUID_Customer:=$customer.UUID
	$po.UUID_Quote:=$quote.UUID
	$po.poNum:="DEMOCHECK"
	$res:=$po.save()
	$job:=ds:C1482.Job.new()
	$job.UUID:=Generate UUID:C1066
	$job.UUID_PurchaseOrder:=$po.UUID
	$res:=$job.save()
	cs:C1710.ga_sales.me.syncLeadsFromPurchaseOrder($po)
	$lead.reload()
	If ($lead.UUID_PurchaseOrder#$po.UUID) || ($lead.UUID_Job#$job.UUID)
		$problems.push("the PO did not fill the lead's PO and job")
	End if

	This:C1470.step:="PO closes the quote"
	$statusChange:=cs:C1710.ga_quoteStatus.me.onPurchaseOrderSaved($po; "0"*32)
	$quote.reload()
	$lead.reload()
	$followUp.reload()
	$stage:=cs:C1710.ga_sales.me.stageFor("won")
	Case of
		: (Not:C34($statusChange.changed))
			$problems.push("the PO did not close the quote: "+$statusChange.messages.join(" "))
		: ($quote.outcome#"won") || ($quote.stmpClosed=0)
			$problems.push("quote status "+String:C10($quote.status.code)+" after its PO instead of RO")
		: ($stage#Null:C1517) && ($lead.currentStageID#$stage.stageID)
			$problems.push("the PO did not close the lead as won")
		: (cs:C1710.ga_followUps.me.isScheduled($followUp))
			$problems.push("the PO did not cancel the pending follow-up")
	End case
	$po2:=ds:C1482.PurchaseOrder.new()
	$po2.UUID_Customer:=$customer.UUID
	$po2.UUID_Quote:=$quote.UUID
	$po2.poNum:="DEMOCHECK2"
	$res:=$po2.save()
	$statusChange:=cs:C1710.ga_quoteStatus.me.onPurchaseOrderSaved($po2; "0"*32)
	If ($statusChange.changed) || ($statusChange.messages.length>0)
		$problems.push("a second PO on the won quote did something: "+$statusChange.messages.join(" "))
	End if
	If (cs:C1710.ga_quoteStatus.me.onPurchaseOrderRemoved($quote.UUID; $po.UUID).messages.length>0)
		$problems.push("PO removed: a message although another PO is left")
	End if
	$res:=$po2.drop()
	If (cs:C1710.ga_quoteStatus.me.onPurchaseOrderRemoved($quote.UUID; $po.UUID).messages.length=0)
		$problems.push("PO removed: no message for a won quote left without a PO")
	End if
	$res:=$quote.reopen()  // for the manual "Close as won" below
	If (Not:C34(Bool:C1537($res.success)))
		$problems.push("Reopen after the PO: "+String:C10($res.message))
	End if

	This:C1470.step:="close as won"
	$res:=$quote.close(True:C214; "DEMOCHECK reason")
	$lead.reload()
	$followUp.reload()
	$stage:=cs:C1710.ga_sales.me.stageFor("won")
	Case of
		: (Not:C34(Bool:C1537($res.success)))
			$problems.push("Close as won: "+String:C10($res.message))
		: ($quote.outcome#"won") || ($quote.stmpClosed=0)
			$problems.push("won quote status "+String:C10($quote.status.code))
		: ($stage#Null:C1517) && ($lead.currentStageID#$stage.stageID)
			$problems.push("the lead was not closed as won")
		: ($lead.reasonWL#"DEMOCHECK reason")
			$problems.push("the lead's W/L reason is \""+$lead.reasonWL+"\"")
		: (cs:C1710.ga_followUps.me.isScheduled($followUp))
			$problems.push("the pending follow-up was not cancelled")
	End case

	This:C1470.step:="reopen and void"
	$res:=$quote.reopen()
	If (Not:C34(Bool:C1537($res.success))) || ($quote.isClosed)
		$problems.push("Reopen: "+String:C10($res.message))
	End if
	$res:=$quote.setVoided(True:C214; "demo check")
	If (Not:C34(Bool:C1537($res.success))) || ($quote.isOpen)
		$problems.push("Void: "+String:C10($res.message))
	End if

	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "contact made main, quote created from the lead, sent, PO and job on the lead, PO closed the quote as won, won with the reason, reopened, voided"; $problems.join("; ")); "Send this line to Claude.")

	// A lead with two follow-ups (one overdue) and two quotes (one expiring, one not): the list
	// columns of Leads and the saved views of Leads and Quotes (Lead.4dm, Quote.4dm)
Function checkSalesViews()->$r : Object
	var $customer : 4D:C1709.Entity
	var $lead : cs:C1710.LeadEntity
	var $quote; $later : cs:C1710.QuoteEntity
	var $followUp : cs:C1710.InteractionEntity
	var $stage; $won : cs:C1710.LeadStageEntity
	var $status : cs:C1710.QuoteStatusEntity
	var $res : Object
	var $problems : Collection
	var $staffUUID : Text

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472

	This:C1470.step:="test lead and follow-ups"
	$customer:=ds:C1482.Customer.new()
	$customer.name:="DEMOCHECK customer"
	$res:=$customer.save()
	$lead:=ds:C1482.Lead.new()
	$lead.leadCode:="DEMOCHECK"
	$lead.UUID_Customer:=$customer.UUID
	$stage:=ds:C1482.LeadStage.query("code == :1"; "NE").first()
	$lead.currentStageID:=($stage=Null:C1517) ? 0 : $stage.stageID
	$lead.amount:=10000
	$lead.probabilityPC:=40
	$staffUUID:=String:C10(cs:C1710.sfw_userManager.me.info.UUID_Staff)
	If ($staffUUID#"")
		$lead.UUID_Staff:=$staffUUID
	End if
	$res:=$lead.save()
	$followUp:=ds:C1482.Interaction.new()
	$followUp.UUID_Lead:=$lead.UUID
	$followUp.UUID_Type:=cs:C1710.ga_followUps.me.typeUUID("SCHEDULED")
	$followUp.stmpCreation:=cs:C1710.sfw_stmp.me.now()
	$followUp.stmpFollowUp:=cs:C1710.sfw_stmp.me.build(Current date:C33-2)
	$res:=$followUp.save()
	$followUp:=ds:C1482.Interaction.new()
	$followUp.UUID_Lead:=$lead.UUID
	$followUp.UUID_Type:=cs:C1710.ga_followUps.me.typeUUID("SCHEDULED")
	$followUp.stmpCreation:=cs:C1710.sfw_stmp.me.now()
	$followUp.stmpFollowUp:=cs:C1710.sfw_stmp.me.build(Current date:C33+5)
	$res:=$followUp.save()
	$followUp:=ds:C1482.Interaction.new()  // done: not open
	$followUp.UUID_Lead:=$lead.UUID
	$followUp.UUID_Type:=cs:C1710.ga_followUps.me.typeUUID("COMPLETED")
	$followUp.stmpCreation:=cs:C1710.sfw_stmp.me.now()
	$followUp.stmpFollowUp:=cs:C1710.sfw_stmp.me.build(Current date:C33-10)
	$res:=$followUp.save()

	This:C1470.step:="lead columns"
	// computed on the server when the lead is loaded: read again now that it has follow-ups
	$lead.reload()
	If ($lead.pipelineValue#4000)
		$problems.push("pipeline "+String:C10($lead.pipelineValue)+" instead of 4000")
	End if
	If ($lead.openInteractions#2)
		$problems.push(String:C10($lead.openInteractions)+" open follow-ups instead of 2")
	End if
	If ($lead.nextFollowUp#(Current date:C33-2))
		$problems.push("next follow-up "+String:C10($lead.nextFollowUp)+" instead of "+String:C10(Current date:C33-2))
	End if

	This:C1470.step:="lead views"
	If (ds:C1482.Lead.openLeads().query("UUID = :1"; $lead.UUID).length#1)
		$problems.push("a New lead is not in Open leads")
	End if
	Case of
		: ($staffUUID="")
			// a user without a staff record: My leads is empty for them, nothing to test
		: (ds:C1482.Lead.myLeads().query("UUID = :1"; $lead.UUID).length#1)
			$problems.push("the user's own lead is not in My leads")
	End case
	$won:=cs:C1710.ga_sales.me.stageFor("won")
	If ($won#Null:C1517)
		$lead.currentStageID:=$won.stageID
		$res:=$lead.save()
		If (ds:C1482.Lead.openLeads().query("UUID = :1"; $lead.UUID).length#0)
			$problems.push("a Won lead is still in Open leads")
		End if
	End if

	This:C1470.step:="test quotes"
	$status:=ds:C1482.QuoteStatus.query("code == :1"; "A").first()
	If ($status=Null:C1517)
		return This:C1470._r(False:C215; "no quote status A (Active)"; "Run __import_quote_param, then this check again.")
	End if
	$quote:=ds:C1482.Quote.new()
	$quote.code:="DEMOCHECK1"
	$quote.UUID_Customer:=$customer.UUID
	$quote.UUID_Status:=$status.UUID
	$quote.stmpCreation:=cs:C1710.sfw_stmp.me.now()
	$quote.stmpValidUntil:=cs:C1710.sfw_stmp.me.build(Current date:C33+10)
	$res:=$quote.save()
	$later:=ds:C1482.Quote.new()
	$later.code:="DEMOCHECK2"
	$later.UUID_Customer:=$customer.UUID
	$later.UUID_Status:=$status.UUID
	$later.stmpCreation:=cs:C1710.sfw_stmp.me.now()
	$later.stmpValidUntil:=cs:C1710.sfw_stmp.me.build(Current date:C33+60)
	$res:=$later.save()

	This:C1470.step:="quote views"
	If (ds:C1482.Quote.pendingQuotes().query("UUID in :1"; New collection:C1472($quote.UUID; $later.UUID)).length#2)
		$problems.push("Active quotes missing from Pending quotes")
	End if
	If (ds:C1482.Quote.expiringQuotes().query("UUID = :1"; $quote.UUID).length#1)
		$problems.push("a quote valid 10 more days is not in Expiring quotes")
	End if
	If (ds:C1482.Quote.expiringQuotes().query("UUID = :1"; $later.UUID).length#0)
		$problems.push("a quote valid 60 more days is in Expiring quotes")
	End if
	If (ds:C1482.Quote.quotesToFollowUp().query("UUID = :1"; $quote.UUID).length#0)
		$problems.push("a quote without a due follow-up is in Quotes to follow up")
	End if
	$followUp:=ds:C1482.Interaction.new()  // due today, on the quote
	$followUp.UUID_Quote:=$quote.UUID
	$followUp.UUID_Type:=cs:C1710.ga_followUps.me.typeUUID("SCHEDULED")
	$followUp.stmpCreation:=cs:C1710.sfw_stmp.me.now()
	$followUp.stmpFollowUp:=cs:C1710.sfw_stmp.me.build(Current date:C33)
	$res:=$followUp.save()
	If (ds:C1482.Quote.quotesToFollowUp().query("UUID = :1"; $quote.UUID).length#1)
		$problems.push("a quote with a follow-up due today is not in Quotes to follow up")
	End if
	$lead.UUID_Quote:=$later.UUID  // the lead's overdue follow-up counts for its quote
	$res:=$lead.save()
	If (ds:C1482.Quote.quotesToFollowUp().query("UUID = :1"; $later.UUID).length#1)
		$problems.push("a quote whose lead has an overdue follow-up is not in Quotes to follow up")
	End if
	$quote.voided:=True:C214
	$res:=$quote.save()
	If (ds:C1482.Quote.pendingQuotes().query("UUID = :1"; $quote.UUID).length#0)
		$problems.push("a voided quote is still in Pending quotes")
	End if

	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "pipeline, next follow-up and open count right; Open / My leads; Pending, Expiring and To follow up quotes"+Choose:C955($staffUUID=""; " (My leads not tested: this user has no staff record)"; ""); $problems.join("; ")); "Send this line to Claude.")

	// A job with two purchase lines, a pull and a put back: its cost columns (JobEntity.jobsRow),
	// the roll-up line and the To Ship view (Job.4dm)
Function checkJobCosts()->$r : Object
	var $job : cs:C1710.JobEntity
	var $buyLine : 4D:C1709.Entity
	var $pull : 4D:C1709.Entity
	var $row; $res : Object
	var $problems : Collection
	var $text : Text

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472

	This:C1470.step:="test job"
	$job:=ds:C1482.Job.new()
	$job.UUID:=Generate UUID:C1066
	$job.jobNumber:=Num:C11(ds:C1482.Job.all().max("jobNumber"))+1000  // a number no pull uses
	$job.totalCharge:=1000
	$job.directCost:=999  // imported figures: ignored once there are lines and pulls
	$job.inventoryCost:=999
	$res:=$job.save()

	This:C1470.step:="imported costs"
	If ($job.subconCost#999) || ($job.materialCost#999)
		$problems.push("without lines or pulls the imported costs are not used")
	End if

	This:C1470.step:="purchase lines and pulls"
	$buyLine:=ds:C1482.BuyingOrderLine.new()
	$buyLine.UUID_Job:=$job.UUID
	$buyLine.lineTotal:=300
	$res:=$buyLine.save()
	$buyLine:=ds:C1482.BuyingOrderLine.new()
	$buyLine.UUID_Job:=$job.UUID
	$buyLine.lineTotal:=100
	$res:=$buyLine.save()
	$pull:=ds:C1482.InventoryPull.new()
	$pull.jobNumber:=$job.jobNumber
	$pull.type:="Pull"
	$pull.cost:=150
	$res:=$pull.save()
	$pull:=ds:C1482.InventoryPull.new()
	$pull.jobNumber:=$job.jobNumber
	$pull.type:="Put Back"
	$pull.cost:=50
	$res:=$pull.save()
	$job.reload()

	This:C1470.step:="cost columns"
	$row:=$job.jobsRow()
	Case of
		: ($row.subcon#400)
			$problems.push("subcon "+String:C10($row.subcon)+" instead of 400")
		: ($row.actual#500)
			$problems.push("actual cost "+String:C10($row.actual)+" instead of 500 (400 bought + 150 pulled - 50 put back)")
		: ($row.markup#500)
			$problems.push("markup "+String:C10($row.markup)+" instead of 500")
		: ($row.markupPCText#"100%")
			$problems.push("markup % \""+$row.markupPCText+"\" instead of 100%")
	End case

	This:C1470.step:="roll-up"
	$text:=ds:C1482.Job.rollupText(New collection:C1472($row))
	If (Position:C15("Actual cost "+_ga_usdText(500); $text)=0) || (Position:C15("(100%"; $text)=0)
		$problems.push("roll-up line \""+$text+"\"")
	End if

	This:C1470.step:="To Ship view"
	If (ds:C1482.Job.jobsToShip().query("UUID = :1"; $job.UUID).length#1)
		$problems.push("an unshipped job is not in To Ship")
	End if
	$job.shipped:=True:C214
	$res:=$job.save()
	If (ds:C1482.Job.jobsToShip().query("UUID = :1"; $job.UUID).length#0)
		$problems.push("a shipped job is still in To Ship")
	End if

	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "subcon 400, actual 500, markup 500 (100%), roll-up line, To Ship in and out"; $problems.join("; ")); "Send this line to Claude.")
	
	
	// ga_processTime on a throwaway Operation Process (2 h + 3.6 s / unit) and two steps, one
	// inheriting it and one with its own 5 h, plus a step with no process. Inside a cancelled
	// transaction.
Function checkProcessTime()->$r : Object
	var $process; $inherit; $own; $none : 4D:C1709.Entity
	var $problems : Collection
	var $std : Object
	var $h : Real

	$problems:=New collection:C1472
	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214

	This:C1470.step:="throwaway process and steps"
	$process:=ds:C1482.StepProcess.new()
	$process.name:="zz demo check process"
	$process.standardHours:=2
	$process.secondsPerUnit:=3.6
	$process.save()
	$inherit:=ds:C1482.Step.new()
	$inherit.description:="zz demo check step (inherits)"
	$inherit.UUID_StepProcess:=$process.UUID
	$own:=ds:C1482.Step.new()
	$own.description:="zz demo check step (own time)"
	$own.UUID_StepProcess:=$process.UUID
	$own.standardHours:=5
	$none:=ds:C1482.Step.new()
	$none.description:="zz demo check step (no process)"
	$none.UUID_StepProcess:="00"*16

	This:C1470.step:="ga_processTime"
	$std:=cs:C1710.ga_processTime.me.standardFor($inherit)
	$h:=cs:C1710.ga_processTime.me.plannedHoursFor($inherit; 1000)
	If ($std.source#"process") || ($h#3)
		$problems.push("inheriting step: "+$std.source+", "+String:C10($h)+" h for 1000 units instead of process, 3 h")
	End if
	$std:=cs:C1710.ga_processTime.me.standardFor($own)
	$h:=cs:C1710.ga_processTime.me.plannedHoursFor($own; 1000)
	If ($std.source#"step") || ($h#5)
		$problems.push("step with its own 5 h: "+$std.source+", "+String:C10($h)+" h instead of step, 5 h")
	End if
	$std:=cs:C1710.ga_processTime.me.standardFor($none)
	If ($std.source#"none") || (cs:C1710.ga_processTime.me.plannedHoursFor($none; 1000)#0)
		$problems.push("step with no process: "+$std.source+" instead of none, 0 h")
	End if

	ds:C1482.cancelTransaction()
	This:C1470.inTransaction:=False:C215
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "process 2 h + 3.6 s / unit gives 3 h for 1000 units; a step's own 5 h wins; no process gives 0"; $problems.join("; ")); "Send this line to Claude.")


	// ga_processTime.projectedCompletion on a throwaway lot of 1000 units, at a fixed "now"
	// (5 Jan 2026 08:00), committed for 4 Jan: step 1 done, step 2 current with 4 planned hours,
	// step 3 with no planned hours on a step whose process gives 3 h. Not started: 15:00, late
	// 1 day; step 2 punched in at 06:00: 13:00. Inside a cancelled transaction.
Function checkProjectedCompletion()->$r : Object
	var $process; $step; $lot; $ls : 4D:C1709.Entity
	var $problems : Collection
	var $p : Object

	$problems:=New collection:C1472
	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214

	This:C1470.step:="throwaway lot"
	$process:=ds:C1482.StepProcess.new()
	$process.name:="zz demo check process"
	$process.standardHours:=2
	$process.secondsPerUnit:=3.6
	$process.save()
	$step:=ds:C1482.Step.new()
	$step.description:="zz demo check step"
	$step.UUID_StepProcess:=$process.UUID
	$step.save()
	$lot:=ds:C1482.Lot.new()
	$lot.ourCount:=1000
	$lot.commit:=!2026-01-04!
	$lot.save()
	$ls:=ds:C1482.LotStep.new()
	$ls.UUID_Lot:=$lot.UUID
	$ls.order:=1
	$ls.qtyIn:=1000
	$ls.qtyOut:=1000
	$ls.dateIn:=!2026-01-02!
	$ls.dateOut:=!2026-01-02!
	$ls.plannedHours:=1
	$ls.save()
	$ls:=ds:C1482.LotStep.new()
	$ls.UUID_Lot:=$lot.UUID
	$ls.order:=2
	$ls.plannedHours:=4
	$ls.save()
	$ls:=ds:C1482.LotStep.new()
	$ls.UUID_Lot:=$lot.UUID
	$ls.order:=3
	$ls.UUID_Step:=$step.UUID
	$ls.save()

	This:C1470.step:="not started"
	$p:=cs:C1710.ga_processTime.me.projectedCompletion($lot; !2026-01-05!; ?08:00:00?)
	If (Date:C102($p.date)#!2026-01-05!) || (Time:C179($p.time)#?15:00:00?) || ($p.hoursLeft#7) || ($p.hoursTotal#8) || (Not:C34($p.late)) || ($p.daysLate#1)
		$problems.push("not started: "+String:C10(Date:C102($p.date))+" "+String:C10(Time:C179($p.time))+", "+String:C10($p.hoursLeft)+" h left of "+String:C10($p.hoursTotal)+", late "+String:C10($p.daysLate)+" day(s) instead of 05/01/2026 15:00, 7 of 8 h, late 1 day")
	End if

	This:C1470.step:="punched in"
	$ls:=ds:C1482.LotStep.query("UUID_Lot = :1 AND order = 2"; $lot.UUID).first()
	$ls.qtyIn:=1000
	$ls.dateIn:=!2026-01-05!
	$ls.timeIn:=?06:00:00?
	$ls.save()
	$p:=cs:C1710.ga_processTime.me.projectedCompletion($lot; !2026-01-05!; ?08:00:00?)
	If (Date:C102($p.date)#!2026-01-05!) || (Time:C179($p.time)#?13:00:00?) || ($p.hoursLeft#5)
		$problems.push("punched in at 06:00: "+String:C10(Date:C102($p.date))+" "+String:C10(Time:C179($p.time))+", "+String:C10($p.hoursLeft)+" h left instead of 05/01/2026 13:00, 5 h")
	End if

	ds:C1482.cancelTransaction()
	This:C1470.inTransaction:=False:C215
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "7 h left from 08:00 gives 15:00, 1 day after the commit; punched in at 06:00 gives 13:00"; $problems.join("; ")); "Send this line to Claude.")


	// The journal as it is: each entry's debits = its credits, no line on a missing account or
	// on a void entry, and the main roles (A/R, A/P, sales, retained earnings) given to an
	// account. Read only.
Function checkLedgerData()->$r : Object
	var $entry : cs:C1710.JournalEntryEntity
	var $problems; $missingRoles : Collection
	var $key : Text
	var $unbalanced; $orphans; $onVoid : Integer

	$problems:=New collection:C1472
	This:C1470.step:="entries balanced"
	For each ($entry; ds:C1482.JournalEntry.query("isVoid = :1"; False:C215))
		If (Round:C94($entry.lines.sum("debit")-$entry.lines.sum("credit"); 2)#0)
			$unbalanced:=$unbalanced+1
		End if
	End for each
	If ($unbalanced>0)
		$problems.push(String:C10($unbalanced)+" entr(y/ies) with debits # credits")
	End if

	This:C1470.step:="lines"
	$orphans:=ds:C1482.JournalLine.query("account = null").length
	If ($orphans>0)
		$problems.push(String:C10($orphans)+" line(s) on an account that does not exist")
	End if
	$onVoid:=ds:C1482.JournalLine.query("journalEntry.isVoid = :1"; True:C214).length
	If ($onVoid>0)
		$problems.push(String:C10($onVoid)+" line(s) left on void entries")
	End if

	This:C1470.step:="roles"
	$missingRoles:=New collection:C1472
	For each ($key; New collection:C1472("DefaultA/R"; "DefaultA/P"; "DefaultSales"; "DefaultSalesTaxPayable"; "DefaultRetainedEarnings"; "DefaultEquity"))
		If (cs:C1710.ga_ledger.me.defaultAccount($key; "")=Null:C1517)
			$missingRoles.push(cs:C1710.ga_ledger.me.defaultKeyLabel($key))
		End if
	End for each
	If ($missingRoles.length>0)
		$problems.push("no account has the role: "+$missingRoles.join(", "))
	End if

	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; String:C10(ds:C1482.JournalEntry.all().length)+" entries, "+String:C10(ds:C1482.JournalLine.all().length)+" lines, all balanced; main roles set"; $problems.join("; ")); \
		"Roles: re-run _import_glAccounts (it reads the legacy DefaultKey) or set them in Chart of Accounts. Unbalanced or orphan lines: send this line to Claude.")


	// ga_ledger on two throwaway accounts (a bank and an income account), inside a cancelled
	// transaction: post 100 (Dr bank / Cr income) -> both balances 100 on their normal side; an
	// unbalanced entry is refused; the trial balance balances; a closing date on today locks the
	// entry; void -> both balances back to 0.
Function checkLedger()->$r : Object
	var $bank; $income : cs:C1710.GLAccountEntity
	var $spec; $res; $tb : Object
	var $entry : cs:C1710.JournalEntryEntity
	var $problems : Collection
	var $source : Text

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472

	This:C1470.step:="test accounts"
	$bank:=ds:C1482.GLAccount.new()
	$bank.glac:="ZZTEST-BANK"
	$bank.description:="Demo check bank"
	$bank.accountType:="Bank"
	$bank.accountTypeCode:=1
	$bank.UUID_Division:="0"*32
	$res:=$bank.save()
	$income:=ds:C1482.GLAccount.new()
	$income.glac:="ZZTEST-INC"
	$income.description:="Demo check income"
	$income.accountType:="Income"
	$income.accountTypeCode:=8
	$income.UUID_Division:="0"*32
	$res:=$income.save()

	This:C1470.step:="post"
	cs:C1710.ga_ledger.me.setClosingDate(!00-00-00!)
	$source:=Generate UUID:C1066
	$spec:=New object:C1471("type"; "Test"; "sourceDataclass"; "ga_demoCheck"; "sourceUUID"; $source; "date"; Current date:C33; "memo"; "demo check"; \
		"lines"; New collection:C1472(\
		New object:C1471("UUID_GLAccount"; $bank.UUID; "debit"; 100; "credit"; 0); \
		New object:C1471("UUID_GLAccount"; $income.UUID; "debit"; 0; "credit"; 100)))
	$res:=cs:C1710.ga_ledger.me.post($spec)
	If (Not:C34($res.success))
		$problems.push("post refused: "+$res.errors.join(" "))
	End if
	If (cs:C1710.ga_ledger.me.accountBalance($bank; Current date:C33; "")#100)
		$problems.push("bank balance "+String:C10(cs:C1710.ga_ledger.me.accountBalance($bank; Current date:C33; ""))+" instead of 100")
	End if
	If (cs:C1710.ga_ledger.me.accountBalance($income; Current date:C33; "")#100)
		$problems.push("income balance "+String:C10(cs:C1710.ga_ledger.me.accountBalance($income; Current date:C33; ""))+" instead of 100 (credit account)")
	End if

	This:C1470.step:="re-post replaces"
	$spec.lines[0].debit:=120
	$spec.lines[1].credit:=120
	$res:=cs:C1710.ga_ledger.me.post($spec)
	If (cs:C1710.ga_ledger.me.entriesOf("ga_demoCheck"; $source).length#1) || (cs:C1710.ga_ledger.me.accountBalance($bank; Current date:C33; "")#120)
		$problems.push("posting the same document again did not replace its entry")
	End if

	This:C1470.step:="unbalanced"
	$spec.lines[1].credit:=90
	$res:=cs:C1710.ga_ledger.me.post($spec)
	If ($res.success)
		$problems.push("an entry with debits 120 / credits 90 was accepted")
	End if
	If (cs:C1710.ga_ledger.me.accountBalance($bank; Current date:C33; "")#120)
		$problems.push("a refused entry changed the balance")
	End if

	This:C1470.step:="trial balance"
	$tb:=cs:C1710.ga_ledger.me.trialBalance(Current date:C33; "")
	If (Not:C34($tb.balanced))
		$problems.push("trial balance not balanced: "+String:C10($tb.totalDebit)+" / "+String:C10($tb.totalCredit))
	End if
	If ($tb.rows.query("UUID_GLAccount = :1 AND debit = :2"; $bank.UUID; 120).length#1)
		$problems.push("the bank is not on the debit side of the trial balance")
	End if

	This:C1470.step:="closing date"
	cs:C1710.ga_ledger.me.setClosingDate(Current date:C33)
	$entry:=cs:C1710.ga_ledger.me.entriesOf("ga_demoCheck"; $source).first()
	$res:=cs:C1710.ga_ledger.me.voidEntry($entry)
	If ($res.success)
		$problems.push("an entry dated on the closing date was voided")
	End if
	cs:C1710.ga_ledger.me.setClosingDate(!00-00-00!)

	This:C1470.step:="void"
	$res:=cs:C1710.ga_ledger.me.unpost("ga_demoCheck"; $source)
	If (Not:C34($res.success)) || (cs:C1710.ga_ledger.me.accountBalance($bank; Current date:C33; "")#0) || (cs:C1710.ga_ledger.me.accountBalance($income; Current date:C33; "")#0)
		$problems.push("after the void the balances are not 0")
	End if
	$entry.reload()
	If (Not:C34($entry.isVoid)) || ($entry.number=0)
		$problems.push("the void entry is not kept with its number")
	End if

	ds:C1482.cancelTransaction()
	This:C1470.inTransaction:=False:C215
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "Dr bank / Cr income 100: both balances 100; re-post replaces; 120/90 refused; trial balance balanced; closed date locks; void back to 0"; $problems.join("; ")); "Send this line to Claude.")


	// ga_invoicePosting on a throwaway customer / PO (2,000) / shipped job / invoice (1,100 =
	// 1,000 work + 20 freight + 80 tax), inside a cancelled transaction: post -> the customer owes
	// 1,100, PO billed 1,100, job invoiced; edit to 1,210 -> entry and PO follow; unpost -> back
	// to 0; post + void -> 0 and Void; a job not shipped and a PO without money are refused.
Function checkInvoicePosting()->$r : Object
	var $customer : cs:C1710.CustomerEntity
	var $po : cs:C1710.PurchaseOrderEntity
	var $job : cs:C1710.JobEntity
	var $invoice : cs:C1710.JobInvoiceEntity
	var $res; $tb : Object
	var $problems : Collection
	var $p : cs:C1710.ga_invoicePosting

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472
	$p:=cs:C1710.ga_invoicePosting.me

	This:C1470.step:="test records"
	cs:C1710.ga_ledger.me.setClosingDate(!00-00-00!)
	$customer:=ds:C1482.Customer.new()
	$customer.name:="ZZ demo check customer"
	$customer.code:="ZZTEST"
	$res:=$customer.save()
	$po:=ds:C1482.PurchaseOrder.new()
	$po.poNumber:=Num:C11(ds:C1482.PurchaseOrder.all().max("poNumber"))+1000
	$po.poAmount:=2000
	$po.amountBilled:=0
	$po.UUID_Customer:=$customer.UUID
	$res:=$po.save()
	$job:=ds:C1482.Job.new()
	$job.jobNumber:=Num:C11(ds:C1482.Job.all().max("jobNumber"))+1000
	$job.UUID_PurchaseOrder:=$po.UUID
	$job.UUID_Customer:=$customer.UUID
	$job.UUID_Division:="0"*32
	$job.shipped:=True:C214
	$job.totalTax:=80
	$job.freight:=20
	$job.process:=""
	$job.glAcc:=""
	$res:=$job.save()
	$invoice:=ds:C1482.JobInvoice.new()
	$invoice.UUID_Job:=$job.UUID
	$invoice.invoiceNumber:="ZZTEST1"
	$invoice.total:=1100
	$invoice.invoiceDate:=Current date:C33
	$res:=$invoice.save()

	This:C1470.step:="post"
	$res:=$p.post($invoice; Current date:C33)
	If (Not:C34($res.success))
		$problems.push("post refused: "+$res.errors.join(" "))
	End if
	$po.reload()
	$job.reload()
	$invoice.reload()
	If ($p.customerBalance($customer.UUID)#1100)
		$problems.push("the customer owes "+String:C10($p.customerBalance($customer.UUID))+" instead of 1100")
	End if
	If ($po.amountBilled#1100)
		$problems.push("PO billed "+String:C10($po.amountBilled)+" instead of 1100")
	End if
	If (Not:C34($job.postToPO)) || ($invoice.stateText#"Posted") || ($invoice.dueDate=!00-00-00!)
		$problems.push("after posting: job invoiced "+String:C10($job.postToPO)+", status "+$invoice.stateText+", due "+String:C10($invoice.dueDate))
	End if
	$tb:=cs:C1710.ga_ledger.me.trialBalance(Current date:C33; "")
	If (Not:C34($tb.balanced))
		$problems.push("trial balance not balanced after posting")
	End if

	This:C1470.step:="edit a posted invoice"
	$invoice.total:=1210
	$job.totalTax:=90
	$res:=$job.save()
	$res:=$invoice.save()
	$res:=$p.repost($invoice)
	$po.reload()
	If (Not:C34($res.success)) || ($p.customerBalance($customer.UUID)#1210) || ($po.amountBilled#1210)
		$problems.push("after editing to 1210: owes "+String:C10($p.customerBalance($customer.UUID))+", PO billed "+String:C10($po.amountBilled))
	End if

	This:C1470.step:="unpost"
	$res:=$p.unpost($invoice; "Draft")
	$po.reload()
	$job.reload()
	If (Not:C34($res.success)) || ($p.customerBalance($customer.UUID)#0) || ($po.amountBilled#0) || ($job.postToPO) || ($invoice.stateText#"Draft")
		$problems.push("after unpost: owes "+String:C10($p.customerBalance($customer.UUID))+", PO billed "+String:C10($po.amountBilled)+", status "+$invoice.stateText)
	End if

	This:C1470.step:="void"
	$res:=$p.post($invoice; Current date:C33)
	$res:=$p.unpost($invoice; "Void")
	$po.reload()
	If (Not:C34($res.success)) || ($p.customerBalance($customer.UUID)#0) || ($po.amountBilled#0) || ($invoice.stateText#"Void")
		$problems.push("after void: owes "+String:C10($p.customerBalance($customer.UUID))+", PO billed "+String:C10($po.amountBilled)+", status "+$invoice.stateText)
	End if
	If (cs:C1710.ga_ledger.me.entriesOf("JobInvoice"; $invoice.UUID).query("isVoid = :1"; False:C215).length#0)
		$problems.push("a void invoice still has an entry in the books")
	End if

	This:C1470.step:="refusals"
	$job.reload()
	$invoice.reload()
	$invoice.status:="Draft"
	$job.shipped:=False:C215
	$res:=$job.save()
	$res:=$invoice.save()
	If ($p.checkPost($invoice; Current date:C33).errors.length=0)
		$problems.push("a job not shipped can be posted")
	End if
	$job.shipped:=True:C214
	$res:=$job.save()
	$invoice.total:=5000
	$res:=$invoice.save()
	If ($p.checkPost($invoice; Current date:C33).errors.length=0)
		$problems.push("an invoice of 5000 on a PO of 2000 can be posted")
	End if

	ds:C1482.cancelTransaction()
	This:C1470.inTransaction:=False:C215
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "1100 posted (customer owes it, PO billed, job invoiced, due date), edited to 1210, unposted to 0, voided; not shipped and PO over refused"; $problems.join("; ")); "Send this line to Claude.")


Function checkReceivePayment()->$r : Object
	var $customer : cs:C1710.CustomerEntity
	var $po : cs:C1710.PurchaseOrderEntity
	var $invA; $invB : cs:C1710.JobInvoiceEntity
	var $term : cs:C1710.PaymentTermEntity
	var $p1; $p2; $p4; $p5 : cs:C1710.CustomerPaymentEntity
	var $res; $tb : Object
	var $rows; $problems : Collection
	var $rc : cs:C1710.ga_receivables
	var $key : Text
	var $account; $adv : cs:C1710.GLAccountEntity
	var $lines : cs:C1710.JournalLineSelection
	var $rowA : Object

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472
	$rc:=cs:C1710.ga_receivables.me

	This:C1470.step:="test records"
	cs:C1710.ga_ledger.me.setClosingDate(!00-00-00!)
	// the roles a payment needs, created here (and rolled back) when the chart has none yet
	For each ($key; New collection:C1472("DefaultA/R"; "UndepositedFunds"; "DefaultCustomerAdvance"; "DefaultSalesDiscounts"; "DefaultSales"))
		If (cs:C1710.ga_ledger.me.defaultAccount($key; "")=Null:C1517)
			$account:=ds:C1482.GLAccount.new()
			$account.glac:="ZZ"+$key
			$account.fullAccountName:=$account.glac
			$account.description:="ZZ demo check "+$key
			Case of
				: ($key="DefaultCustomerAdvance")
					$account.accountType:="Other Current Liability"
				: ($key="DefaultSalesDiscounts") || ($key="DefaultSales")
					$account.accountType:="Income"
				Else
					$account.accountType:="Other Current Asset"
			End case
			$account.accountTypeCode:=cs:C1710.ga_ledger.me.typeCode($account.accountType)
			$account.defaultKey:=$key
			$account.UUID_Division:="0"*32
			$res:=$account.save()
		End if
	End for each
	$adv:=cs:C1710.ga_ledger.me.defaultAccount("DefaultCustomerAdvance"; "")
	$term:=ds:C1482.PaymentTerm.new()
	$term.code:="ZZ2/10"
	$term.name:="ZZ 2% 10 Net 30"
	$term.netDays:=30
	$term.discountPercent:=2
	$term.discountDays:=10
	$term.active:=True:C214
	$res:=$term.save()
	$customer:=ds:C1482.Customer.new()
	$customer.name:="ZZ demo check payer"
	$customer.code:="ZZPAY"
	$customer.UUID_PaymentTerm:=$term.UUID
	$res:=$customer.save()
	$po:=ds:C1482.PurchaseOrder.new()
	$po.poNumber:=Num:C11(ds:C1482.PurchaseOrder.all().max("poNumber"))+1001
	$po.poAmount:=2000
	$po.amountBilled:=0
	$po.UUID_Customer:=$customer.UUID
	$res:=$po.save()
	$invA:=This:C1470._paymentTestInvoice($po; $customer; "ZZPAYA"; 1100; 1001)
	$invB:=This:C1470._paymentTestInvoice($po; $customer; "ZZPAYB"; 500; 1002)
	$res:=cs:C1710.ga_invoicePosting.me.post($invA; Current date:C33)
	If (Not:C34($res.success))
		$problems.push("invoice A not posted: "+$res.errors.join(" "))
	End if
	$res:=cs:C1710.ga_invoicePosting.me.post($invB; Current date:C33)
	If (Not:C34($res.success))
		$problems.push("invoice B not posted: "+$res.errors.join(" "))
	End if
	If ($rc.customerBalance($customer.UUID)#1600)
		$problems.push("before payments the customer owes "+String:C10($rc.customerBalance($customer.UUID))+" instead of 1600")
	End if

	This:C1470.step:="payment 1: discount + auto-apply"
	$p1:=This:C1470._paymentTestNew($customer; 1300)
	$rows:=$rc.rowsForPayment($p1; True:C214)
	If ($rows.length#2)
		$problems.push(String:C10($rows.length)+" open invoices offered instead of 2")
	Else
		$rowA:=$rows.query("UUID_JobInvoice = :1"; $invA.UUID).first()
		$rowA.discount:=$rowA.suggestedDiscount  // 2% of 1100 = 22
		$rc.autoApply($p1; $rows)
		$res:=This:C1470._paymentTestWrite($p1; $rows; $problems)
		$invA.reload()
		$invB.reload()
		If ($invA.balanceDue#0) || ($invA.stateText#"Paid") || ($invB.balanceDue#278) || ($invB.stateText#"Partially paid")
			$problems.push("after 1300 + 22 discount: A owes "+String:C10($invA.balanceDue)+" ("+$invA.stateText+"), B owes "+String:C10($invB.balanceDue)+" ("+$invB.stateText+") instead of 0 Paid / 278 Partially paid")
		End if
		If ($rc.customerBalance($customer.UUID)#278)
			$problems.push("after payment 1 the customer owes "+String:C10($rc.customerBalance($customer.UUID))+" instead of 278")
		End if
	End if

	This:C1470.step:="refusals"
	If (cs:C1710.ga_invoicePosting.me.unpost($invB; "Draft").success)
		$problems.push("an invoice with a payment could be unposted")
	End if
	$p2:=This:C1470._paymentTestNew($customer; 100)
	$rows:=$rc.rowsForPayment($p2; True:C214)
	If ($rows.length#1)
		$problems.push(String:C10($rows.length)+" open invoices offered after payment 1 instead of 1")
	Else
		$rows[0].apply:=Round:C94($rows[0].open+1; 2)
		If ($rc.checkPayment($p2; $rows).success)
			$problems.push("more than the open balance could be applied")
		End if
		$rows[0].apply:=200
		If ($rc.checkPayment($p2; $rows).success)
			$problems.push("200 applied with 100 received and no credit was accepted")
		End if

		This:C1470.step:="payment 2: overpayment kept as a credit"
		$p2.amount:=400
		$rows[0].apply:=278
		$res:=This:C1470._paymentTestWrite($p2; $rows; $problems)
		$invB.reload()
		$lines:=cs:C1710.ga_ledger.me.entriesOf("CustomerPayment"; $p2.UUID).first().lines.query("UUID_GLAccount = :1"; $adv.UUID)
		If ($invB.stateText#"Paid") || ($rc.customerCredit($customer.UUID; "")#122) || ($rc.customerBalance($customer.UUID)#-122) || ($lines.sum("credit")#122)
			$problems.push("after 400 on 278: B "+$invB.stateText+", credit "+String:C10($rc.customerCredit($customer.UUID; ""))+", balance "+String:C10($rc.customerBalance($customer.UUID))+", customer advances credited "+String:C10($lines.sum("credit")))
		End if

		This:C1470.step:="void payment 2"
		$res:=$rc.voidPayment($p2)
		$invB.reload()
		If (Not:C34($res.success)) || ($invB.balanceDue#278) || ($rc.customerCredit($customer.UUID; "")#0)
			$problems.push("after voiding payment 2: "+$res.errors.join(" ")+" B owes "+String:C10($invB.balanceDue)+", credit "+String:C10($rc.customerCredit($customer.UUID; "")))
		End if
		If (cs:C1710.ga_ledger.me.entriesOf("CustomerPayment"; $p2.UUID).query("isVoid = :1"; False:C215).length#0)
			$problems.push("a void payment still has an entry")
		End if
	End if

	This:C1470.step:="payment 4 (prepayment) and 5 (apply credit)"
	$p4:=This:C1470._paymentTestNew($customer; 400)
	$res:=This:C1470._paymentTestWrite($p4; New collection:C1472; $problems)
	$p5:=This:C1470._paymentTestNew($customer; 0)
	$p5.method:="Credit"
	$rows:=$rc.rowsForPayment($p5; True:C214)
	$rc.autoApply($p5; $rows)
	$res:=This:C1470._paymentTestWrite($p5; $rows; $problems)
	$invB.reload()
	$lines:=cs:C1710.ga_ledger.me.entriesOf("CustomerPayment"; $p5.UUID).first().lines.query("UUID_GLAccount = :1"; $adv.UUID)
	If ($invB.balanceDue#0) || ($rc.customerCredit($customer.UUID; "")#122) || ($lines.sum("debit")#278)
		$problems.push("after applying the credit: B owes "+String:C10($invB.balanceDue)+", credit "+String:C10($rc.customerCredit($customer.UUID; ""))+" instead of 122, customer advances debited "+String:C10($lines.sum("debit"))+" instead of 278")
	End if
	If ($rc.checkVoid($p4).length=0)
		$problems.push("a prepayment whose credit was used could be voided")
	End if

	This:C1470.step:="closed period"
	cs:C1710.ga_ledger.me.setClosingDate(Current date:C33)
	$p2:=This:C1470._paymentTestNew($customer; 10)
	If ($rc.checkPayment($p2; New collection:C1472).success)
		$problems.push("a payment dated on the closing date was accepted")
	End if
	If ($rc.checkVoid($p1).length=0)
		$problems.push("a payment in a closed period could be voided")
	End if
	cs:C1710.ga_ledger.me.setClosingDate(!00-00-00!)

	$tb:=cs:C1710.ga_ledger.me.trialBalance(Current date:C33; "")
	If (Not:C34($tb.balanced))
		$problems.push("trial balance not balanced after the payments")
	End if

	ds:C1482.cancelTransaction()
	This:C1470.inTransaction:=False:C215
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "1100 + 500 invoiced; 1300 received with a 22 discount (A paid, B 278 left); 400 on 278 kept 122 as credit, then voided; prepayment 400 applied to B with an Apply credit payment; over-apply, unpost a paid invoice, void a used credit and the closed month refused; trial balance balanced"; $problems.join("; ")); "Send this line to Claude.")

	// Phase 1d (ga_creditMemos). Throwaway records in a cancelled transaction:
	// invoice A 1000 + 80 tax and invoice B 500 are posted; memo 1 is made from A (200 + 16 tax),
	// applied to A; memo 2 (300) is stand-alone, kept as a credit, then applied to B; refusals;
	// memo 1 voided; closed period.
Function checkCreditMemo()->$r : Object
	var $customer : cs:C1710.CustomerEntity
	var $po : cs:C1710.PurchaseOrderEntity
	var $invA; $invB; $inv : cs:C1710.JobInvoiceEntity
	var $row : Object
	var $m1; $m2; $m3 : cs:C1710.CreditMemoEntity
	var $res; $tb; $check : Object
	var $lines; $rows; $problems : Collection
	var $cm : cs:C1710.ga_creditMemos
	var $rc : cs:C1710.ga_receivables
	var $key : Text
	var $account; $cmAccount; $taxAccount; $arAccount : cs:C1710.GLAccountEntity
	var $jl : cs:C1710.JournalLineSelection
	var $billed : Real

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472
	$cm:=cs:C1710.ga_creditMemos.me
	$rc:=cs:C1710.ga_receivables.me

	This:C1470.step:="test records"
	cs:C1710.ga_ledger.me.setClosingDate(!00-00-00!)
	For each ($key; New collection:C1472("DefaultA/R"; "DefaultSales"; "DefaultSalesTaxPayable"; "DefaultCreditMemos"))
		If (cs:C1710.ga_ledger.me.defaultAccount($key; "")=Null:C1517)
			$account:=ds:C1482.GLAccount.new()
			$account.glac:="ZZ"+$key
			$account.fullAccountName:=$account.glac
			$account.description:="ZZ demo check "+$key
			Case of
				: ($key="DefaultSalesTaxPayable")
					$account.accountType:="Other Current Liability"
				: ($key="DefaultSales") || ($key="DefaultCreditMemos")
					$account.accountType:="Income"
				Else
					$account.accountType:="Other Current Asset"
			End case
			$account.accountTypeCode:=cs:C1710.ga_ledger.me.typeCode($account.accountType)
			$account.defaultKey:=$key
			$account.UUID_Division:="0"*32
			$res:=$account.save()
		End if
	End for each
	$cmAccount:=cs:C1710.ga_ledger.me.defaultAccount("DefaultCreditMemos"; "")
	$taxAccount:=cs:C1710.ga_ledger.me.defaultAccount("DefaultSalesTaxPayable"; "")
	$arAccount:=cs:C1710.ga_ledger.me.defaultAccount("DefaultA/R"; "")
	$customer:=ds:C1482.Customer.new()
	$customer.name:="ZZ demo check credited"
	$customer.code:="ZZCRM"
	$res:=$customer.save()
	$po:=ds:C1482.PurchaseOrder.new()
	$po.poNumber:=Num:C11(ds:C1482.PurchaseOrder.all().max("poNumber"))+1003
	$po.poAmount:=3000
	$po.amountBilled:=0
	$po.UUID_Customer:=$customer.UUID
	$res:=$po.save()
	$invA:=This:C1470._paymentTestInvoice($po; $customer; "ZZCRMA"; 1080; 1003)
	$invA.job.totalTax:=80
	$res:=$invA.job.save()
	$invB:=This:C1470._paymentTestInvoice($po; $customer; "ZZCRMB"; 500; 1004)
	For each ($inv; New collection:C1472($invA; $invB))
		$res:=cs:C1710.ga_invoicePosting.me.post($inv; Current date:C33)
		If (Not:C34($res.success))
			$problems.push("invoice "+$inv.invoiceNumber+" not posted: "+$res.errors.join(" "))
		End if
	End for each
	$invA.reload()
	$invB.reload()
	$po.reload()
	$billed:=$po.amountBilled

	This:C1470.step:="memo 1 from invoice A"
	$m1:=ds:C1482.CreditMemo.new()
	$m1.loadAfterCreation()
	$lines:=$cm.fillFromInvoice($m1; $invA)
	If ($lines.length#1) || ($lines.sum("amount")#1000) || ($m1.salesTax#80)
		$problems.push("lines copied from A: "+String:C10($lines.length)+" for "+String:C10($lines.sum("amount"))+", tax "+String:C10($m1.salesTax)+" instead of 1 line of 1000, tax 80")
	End if
	$lines[0].quantity:=1
	$lines[0].unitPrice:=200
	$lines[0].amount:=200
	$m1.salesTax:=16
	$m1.reason:="ZZ 10 parts damaged in test"
	$rows:=$cm.rowsToApply($m1; True:C214)
	$cm.autoApply($rows; 216)
	$res:=This:C1470._creditTestWrite($m1; $lines; $rows; $problems)
	$invA.reload()
	$po.reload()
	$jl:=cs:C1710.ga_ledger.me.entriesOf("CreditMemo"; $m1.UUID).query("isVoid = :1"; False:C215).first().lines
	If ($invA.balanceDue#864)
		$problems.push("A owes "+String:C10($invA.balanceDue)+" after memo 1 instead of 864")
	End if
	If ($jl.query("UUID_GLAccount = :1"; $cmAccount.UUID).sum("debit")#200) || ($jl.query("UUID_GLAccount = :1"; $taxAccount.UUID).sum("debit")#16) || ($jl.query("UUID_GLAccount = :1"; $arAccount.UUID).sum("credit")#216)
		$problems.push("memo 1 entry is not Dr credit memos 200 / Dr tax 16 / Cr A/R 216")
	End if
	If (Round:C94($billed-$po.amountBilled; 2)#216)
		$problems.push("the PO got "+String:C10(Round:C94($billed-$po.amountBilled; 2))+" back instead of 216")
	End if
	If ($rc.customerBalance($customer.UUID)#1364)
		$problems.push("the customer owes "+String:C10($rc.customerBalance($customer.UUID))+" after memo 1 instead of 1364")
	End if
	If (cs:C1710.ga_invoicePosting.me.unpost($invA; "Draft").success)
		$problems.push("an invoice with a credit memo applied could be unposted")
	End if

	This:C1470.step:="refusals"
	$m3:=ds:C1482.CreditMemo.new()
	$m3.loadAfterCreation()
	$m3.UUID_Customer:=$customer.UUID
	$lines:=New collection:C1472($cm.newLine("work"; "ZZ too much"; 1; 50; False:C215))
	$rows:=$cm.rowsToApply($m3; True:C214)
	$row:=$rows.query("UUID_JobInvoice = :1"; $invB.UUID).first()
	$row.apply:=60
	If ($cm.checkMemo($m3; $lines; $rows).success)
		$problems.push("a memo of 50 applying 60 was accepted")
	End if
	$m3.UUID_JobInvoice:=$invB.UUID
	$lines:=New collection:C1472($cm.newLine("work"; "ZZ more than billed"; 1; 600; False:C215))
	If ($cm.checkMemo($m3; $lines; New collection:C1472).success)
		$problems.push("a memo of 600 on an invoice of 500 was accepted")
	End if
	$lines:=New collection:C1472($cm.newLine("work"; "ZZ negative"; 1; -10; False:C215))
	$m3.UUID_JobInvoice:="0"*32
	If ($cm.checkMemo($m3; $lines; New collection:C1472).success)
		$problems.push("a negative memo was accepted")
	End if

	This:C1470.step:="memo 2 stand-alone, kept as a credit, applied later"
	$m2:=ds:C1482.CreditMemo.new()
	$m2.loadAfterCreation()
	$m2.UUID_Customer:=$customer.UUID
	$m2.reason:="ZZ goodwill"
	$res:=This:C1470._creditTestWrite($m2; New collection:C1472($cm.newLine("work"; "ZZ goodwill credit"; 1; 300; False:C215)); New collection:C1472; $problems)
	If ($rc.customerMemoCredit($customer.UUID)#300) || ($rc.customerBalance($customer.UUID)#1064) || ($m2.stateText#"Posted")
		$problems.push("after memo 2: memo credit "+String:C10($rc.customerMemoCredit($customer.UUID))+", balance "+String:C10($rc.customerBalance($customer.UUID))+", "+$m2.stateText+" instead of 300 / 1064 / Posted")
	End if
	$rows:=$cm.rowsToApply($m2; True:C214)
	$row:=$rows.query("UUID_JobInvoice = :1"; $invB.UUID).first()
	$row.apply:=300
	If ($cm.checkApplications($m2; $rows).length>0)
		$problems.push("applying memo 2: "+$cm.checkApplications($m2; $rows).join(" "))
	Else
		$res:=$cm.applyOnly($m2; $rows)  // its own transaction, nested in the check's
		$invB.reload()
		$m2.reload()
		If (Not:C34($res.success)) || ($invB.balanceDue#200) || ($m2.creditLeftAmount#0) || ($m2.stateText#"Applied") || ($rc.customerBalance($customer.UUID)#1064)
			$problems.push("after applying memo 2 to B: B owes "+String:C10($invB.balanceDue)+", memo left "+String:C10($m2.creditLeftAmount)+" ("+$m2.stateText+"), balance "+String:C10($rc.customerBalance($customer.UUID))+" instead of 200 / 0 Applied / 1064")
		End if
		If (cs:C1710.ga_ledger.me.entriesOf("CreditMemo"; $m2.UUID).query("isVoid = :1"; False:C215).length#1)
			$problems.push("applying a memo changed its entries")
		End if
	End if

	This:C1470.step:="void memo 1"
	$m1.reload()
	$res:=$cm.voidMemo($m1)
	$invA.reload()
	$po.reload()
	If (Not:C34($res.success)) || ($invA.balanceDue#1080) || ($po.amountBilled#$billed)
		$problems.push("after voiding memo 1: "+$res.errors.join(" ")+" A owes "+String:C10($invA.balanceDue)+" (1080), PO billed "+String:C10($po.amountBilled)+" ("+String:C10($billed)+")")
	End if
	If (cs:C1710.ga_ledger.me.entriesOf("CreditMemo"; $m1.UUID).query("isVoid = :1"; False:C215).length#0)
		$problems.push("a void memo still has an entry")
	End if

	This:C1470.step:="closed period"
	cs:C1710.ga_ledger.me.setClosingDate(Current date:C33)
	If ($cm.checkVoid($m2).length=0)
		$problems.push("a memo in a closed period could be voided")
	End if
	$m3.UUID_JobInvoice:="0"*32
	If ($cm.checkMemo($m3; New collection:C1472($cm.newLine("work"; "ZZ closed"; 1; 10; False:C215)); New collection:C1472).success)
		$problems.push("a memo dated on the closing date was accepted")
	End if
	cs:C1710.ga_ledger.me.setClosingDate(!00-00-00!)

	$tb:=cs:C1710.ga_ledger.me.trialBalance(Current date:C33; "")
	If (Not:C34($tb.balanced))
		$problems.push("trial balance not balanced after the credit memos")
	End if

	ds:C1482.cancelTransaction()
	This:C1470.inTransaction:=False:C215
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "A 1000+80 tax and B 500 posted; memo 1 from A (200 + 16 tax) applied to A: A owes 864, Dr credit memos / Dr tax / Cr A/R, PO gets 216 back, unpost A refused; over-apply, more than billed, negative refused; memo 2 (300) kept as credit then applied to B with no entry; memo 1 voided (A owes 1080 again, PO back); closed month refused; trial balance balanced"; $problems.join("; ")); "Send this line to Claude.")

	// checks then writes a credit memo, as the panel does; a problem is added to $problems
	// Phase 1g. Data: the A/R account against what the customers owe (open invoices minus open
	// credit memos, ga_arReports.booksCheck); only the legacy gap recorded at the migration may
	// stay between them. Customer advances against the money received and not used yet. The rows
	// of Sales / Received Transactions against the documents: a posted document without its row,
	// a customer whose list total is not what Receive payment says (ga_receivables.customerBalance).
Function checkReceivablesData()->$r : Object
	var $items; $problems; $wrong : Collection
	var $check; $gap; $line : Object
	var $missing; $stale : Integer
	var $ar : cs:C1710.ga_arReports
	var $tx : cs:C1710.ga_customerTransactions
	var $docs : Collection
	var $doc : Object
	var $e : 4D:C1709.Entity
	var $stored : cs:C1710.CustomerTransactionEntity

	$problems:=New collection:C1472
	$ar:=cs:C1710.ga_arReports.me
	This:C1470.step:="rows of the documents"
	// each document's row as ga_customerTransactions would write it now, against the stored one
	$tx:=cs:C1710.ga_customerTransactions.me
	$docs:=New collection:C1472
	For each ($e; ds:C1482.JobInvoice.query("status = :1 OR status = :2 OR isLegacy = :3"; "Posted"; "Void"; True:C214))
		$docs.push(New object:C1471("uuid"; $e.UUID; "row"; $tx.invoiceRow($e)))
	End for each
	For each ($e; ds:C1482.CreditMemo.query("status = :1 OR status = :2 OR isLegacy = :3"; "Posted"; "Void"; True:C214))
		$docs.push(New object:C1471("uuid"; $e.UUID; "row"; $tx.memoRow($e)))
	End for each
	For each ($e; ds:C1482.CustomerPayment.all())
		$docs.push(New object:C1471("uuid"; $e.UUID; "row"; $tx.paymentRow($e)))
	End for each
	For each ($doc; $docs)
		$stored:=ds:C1482.CustomerTransaction.query("sourceUUID = :1"; $doc.uuid).first()
		Case of
			: ($doc.row=Null:C1517) && ($stored#Null:C1517)
				$stale+=1
			: ($doc.row=Null:C1517)
			: ($stored=Null:C1517)
				$missing+=1
			: (Round:C94($stored.openBalance-Num:C11($doc.row.openBalance); 2)#0) || ($stored.status#String:C10($doc.row.status))
				$stale+=1
		End case
	End for each
	If ($missing>0)
		$problems.push(String:C10($missing)+" document(s) missing from Sales Transactions")
	End if
	If ($stale>0)
		$problems.push(String:C10($stale)+" row(s) of Sales Transactions not up to date (open balance or status)")
	End if

	This:C1470.step:="customer totals"
	$items:=$ar.openItems(Current date:C33; "")
	$wrong:=New collection:C1472
	For each ($line; $ar.summary($items))
		If (Abs:C99($line.total-cs:C1710.ga_receivables.me.customerBalance($line.customerUUID))>0.01)
			$wrong.push($line.customer)
		End if
	End for each
	If ($wrong.length>0)
		$problems.push(String:C10($wrong.length)+" customer(s) whose list total is not their balance in Receive payment: "+$wrong.slice(0; 5).join(", "))
	End if

	This:C1470.step:="books"
	$check:=$ar.booksCheck($items; Current date:C33)
	$gap:=$check.ar.legacyGap
	If (Not:C34($gap.recorded))
		$problems.push("the legacy A/R gap was never recorded (A/R account "+String:C10($check.ar.books; "###,###,##0.00")+", open items "+String:C10($check.ar.list; "###,###,##0.00")+")")
	Else
		If ($check.ar.unexplained#0)
			$problems.push("A/R account "+String:C10($check.ar.books; "###,###,##0.00")+" - open items "+String:C10($check.ar.list; "###,###,##0.00")+" = "+String:C10($check.ar.difference; "###,###,##0.00")+", the legacy gap is "+String:C10($gap.amount; "###,###,##0.00")+": "+String:C10($check.ar.unexplained; "###,###,##0.00")+" is new")
		End if
	End if
	If ($check.advances.difference#0)
		$problems.push("Customer advances account "+String:C10($check.advances.books; "###,###,##0.00")+" but money received and not used "+String:C10($check.advances.list; "###,###,##0.00"))
	End if

	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; \
		String:C10($items.length)+" open items, "+String:C10($check.ar.list; "###,###,##0.00")+" owed = A/R account "+String:C10($check.ar.books; "###,###,##0.00")+" minus the legacy gap "+String:C10($gap.amount; "###,###,##0.00")+"; advances "+String:C10($check.advances.books; "###,###,##0.00")+"; every posted document listed"; \
		$problems.join("; ")); \
		"Gap never recorded, rows missing or not up to date: run _fix_customerTransactions (it rebuilds the lists and records the gap the first time). A new A/R difference: look for journal entries posted by hand on the A/R account (Chart of Accounts > the account > its lines), or send this line to Claude.")

	// Phase 1g. On throwaway records, in a cancelled transaction: two invoices posted, a partial
	// payment, a credit memo, a void; after each step the rows of Sales / Received Transactions
	// (status, open balance) and the change of the A/R account must match.
Function checkReceivablesList()->$r : Object
	var $customer : cs:C1710.CustomerEntity
	var $po : cs:C1710.PurchaseOrderEntity
	var $invA; $invB : cs:C1710.JobInvoiceEntity
	var $pay : cs:C1710.CustomerPaymentEntity
	var $memo : cs:C1710.CreditMemoEntity
	var $res : Object
	var $rows; $lines; $problems : Collection
	var $key : Text
	var $account; $arAccount : cs:C1710.GLAccountEntity
	var $arStart : Real
	var $cm : cs:C1710.ga_creditMemos
	var $invoice : cs:C1710.JobInvoiceEntity

	ds:C1482.startTransaction()
	This:C1470.inTransaction:=True:C214
	$problems:=New collection:C1472
	$cm:=cs:C1710.ga_creditMemos.me

	This:C1470.step:="test records"
	cs:C1710.ga_ledger.me.setClosingDate(!00-00-00!)
	For each ($key; New collection:C1472("DefaultA/R"; "UndepositedFunds"; "DefaultCustomerAdvance"; "DefaultSalesDiscounts"; "DefaultSales"; "DefaultSalesTaxPayable"; "DefaultCreditMemos"))
		If (cs:C1710.ga_ledger.me.defaultAccount($key; "")=Null:C1517)
			$account:=ds:C1482.GLAccount.new()
			$account.glac:="ZZ"+$key
			$account.fullAccountName:=$account.glac
			$account.description:="ZZ demo check "+$key
			Case of
				: ($key="DefaultCustomerAdvance") || ($key="DefaultSalesTaxPayable")
					$account.accountType:="Other Current Liability"
				: ($key="DefaultSalesDiscounts") || ($key="DefaultSales") || ($key="DefaultCreditMemos")
					$account.accountType:="Income"
				Else
					$account.accountType:="Other Current Asset"
			End case
			$account.accountTypeCode:=cs:C1710.ga_ledger.me.typeCode($account.accountType)
			$account.defaultKey:=$key
			$account.UUID_Division:="0"*32
			$res:=$account.save()
		End if
	End for each
	$arAccount:=cs:C1710.ga_ledger.me.defaultAccount("DefaultA/R"; "")
	$arStart:=cs:C1710.ga_ledger.me.accountBalance($arAccount; Current date:C33; "")
	$customer:=ds:C1482.Customer.new()
	$customer.name:="ZZ demo check receivables"
	$customer.code:="ZZREC"
	$res:=$customer.save()
	$po:=ds:C1482.PurchaseOrder.new()
	$po.poNumber:=Num:C11(ds:C1482.PurchaseOrder.all().max("poNumber"))+1005
	$po.poAmount:=3000
	$po.amountBilled:=0
	$po.UUID_Customer:=$customer.UUID
	$res:=$po.save()
	$invA:=This:C1470._paymentTestInvoice($po; $customer; "ZZRECA"; 1000; 1005)
	$invB:=This:C1470._paymentTestInvoice($po; $customer; "ZZRECB"; 400; 1006)

	This:C1470.step:="post"
	For each ($invoice; New collection:C1472($invA; $invB))
		$res:=cs:C1710.ga_invoicePosting.me.post($invoice; Current date:C33)
		If (Not:C34($res.success))
			$problems.push("invoice "+$invoice.invoiceNumber+" not posted: "+$res.errors.join(" "))
		End if
	End for each
	This:C1470._listStep("after posting A 1000 and B 400"; $customer; New collection:C1472("A Open 1000"; "B Open 400"); 1400; $arStart; $arAccount; $invA; $invB; $problems)

	This:C1470.step:="partial payment"
	$pay:=This:C1470._paymentTestNew($customer; 600)
	$rows:=cs:C1710.ga_receivables.me.rowsForPayment($pay; True:C214)
	$rows.query("UUID_JobInvoice = :1"; $invA.UUID).first().apply:=600
	This:C1470._paymentTestWrite($pay; $rows; $problems)
	This:C1470._listStep("after a payment of 600 on A"; $customer; New collection:C1472("A Partially paid 400"; "B Open 400"; "payment Closed"); 800; $arStart; $arAccount; $invA; $invB; $problems)

	This:C1470.step:="credit memo"
	$memo:=ds:C1482.CreditMemo.new()
	$memo.loadAfterCreation()
	$lines:=$cm.fillFromInvoice($memo; $invB)
	$lines[0].quantity:=1
	$lines[0].unitPrice:=400
	$lines[0].amount:=400
	$memo.salesTax:=0
	$memo.reason:="ZZ demo check: B credited in full"
	$rows:=$cm.rowsToApply($memo; True:C214)
	$rows.query("UUID_JobInvoice = :1"; $invB.UUID).first().apply:=400
	This:C1470._creditTestWrite($memo; $lines; $rows; $problems)
	This:C1470._listStep("after a credit memo of 400 applied to B"; $customer; New collection:C1472("A Partially paid 400"; "B Paid 0"; "memo Applied"); 400; $arStart; $arAccount; $invA; $invB; $problems)

	This:C1470.step:="void the payment"
	$pay.reload()
	$res:=cs:C1710.ga_receivables.me.voidPayment($pay)
	If (Not:C34($res.success))
		$problems.push("payment not voided: "+$res.errors.join(" "))
	End if
	This:C1470._listStep("after voiding the payment"; $customer; New collection:C1472("A Open 1000"; "B Paid 0"; "payment Void"); 1000; $arStart; $arAccount; $invA; $invB; $problems)

	ds:C1482.cancelTransaction()
	This:C1470.inTransaction:=False:C215
	$r:=This:C1470._r($problems.length=0; Choose:C955($problems.length=0; "post, partial payment, credit memo and void: the rows and the A/R account moved together at each step"; $problems.join("; ")); \
		"Send this line to Claude.")

	// one step of checkReceivablesList: $expected like "A Partially paid 400", "payment Closed",
	// "memo Applied"; $owed: what the customer owes in Received Transactions, which is also how
	// much the A/R account moved since $arStart
Function _listStep($when : Text; $customer : cs:C1710.CustomerEntity; $expected : Collection; $owed : Real; $arStart : Real; $arAccount : cs:C1710.GLAccountEntity; $invA : cs:C1710.JobInvoiceEntity; $invB : cs:C1710.JobInvoiceEntity; $problems : Collection)
	var $want; $got : Text
	var $row : cs:C1710.CustomerTransactionEntity
	var $parts : Collection
	var $open; $moved : Real
	For each ($want; $expected)
		$parts:=Split string:C1554($want; " ")
		Case of
			: ($parts[0]="A") || ($parts[0]="B")
				$row:=ds:C1482.CustomerTransaction.query("sourceUUID = :1"; ($parts[0]="A") ? $invA.UUID : $invB.UUID).first()
				$got:=($row=Null:C1517) ? "no row" : $parts[0]+" "+$row.status+" "+String:C10($row.openBalance)
			: ($parts[0]="payment")
				$row:=ds:C1482.CustomerTransaction.query("UUID_Customer = :1 AND kind = :2"; $customer.UUID; "Payment").first()
				$got:=($row=Null:C1517) ? "no row" : "payment "+$row.status
			Else
				$row:=ds:C1482.CustomerTransaction.query("UUID_Customer = :1 AND kind = :2"; $customer.UUID; "Credit memo").first()
				$got:=($row=Null:C1517) ? "no row" : "memo "+$row.status
		End case
		If ($got#$want)
			$problems.push($when+": "+$got+" instead of "+$want)
		End if
	End for each
	$open:=Round:C94(ds:C1482.CustomerTransaction.query("UUID_Customer = :1 AND isOpen = :2"; $customer.UUID; True:C214).sum("openBalance"); 2)
	$moved:=Round:C94(cs:C1710.ga_ledger.me.accountBalance($arAccount; Current date:C33; "")-$arStart; 2)
	If ($open#$owed) || ($moved#$owed)
		$problems.push($when+": Received Transactions shows "+String:C10($open)+" and the A/R account moved "+String:C10($moved)+" instead of "+String:C10($owed))
	End if

Function _creditTestWrite($memo : cs:C1710.CreditMemoEntity; $lines : Collection; $rows : Collection; $problems : Collection)->$res : Object
	var $check : Object
	$check:=cs:C1710.ga_creditMemos.me.checkMemo($memo; $lines; $rows)
	If (Not:C34($check.success))
		$problems.push("memo "+$memo.reason+" refused: "+$check.errors.join(" "))
		$res:=$check
		return
	End if
	$res:=cs:C1710.ga_creditMemos.me.writeMemo($memo; $lines; $rows)
	If (Not:C34($res.success))
		$problems.push("memo "+$memo.reason+" not written: "+$res.errors.join(" "))
	End if

	// a shipped job on $po with a draft invoice of $total, for checkReceivePayment
Function _paymentTestInvoice($po : cs:C1710.PurchaseOrderEntity; $customer : cs:C1710.CustomerEntity; $number : Text; $total : Real; $offset : Integer)->$invoice : cs:C1710.JobInvoiceEntity
	var $job : cs:C1710.JobEntity
	var $res : Object
	$job:=ds:C1482.Job.new()
	$job.jobNumber:=Num:C11(ds:C1482.Job.all().max("jobNumber"))+$offset
	$job.UUID_PurchaseOrder:=$po.UUID
	$job.UUID_Customer:=$customer.UUID
	$job.UUID_Division:="0"*32
	$job.shipped:=True:C214
	$job.totalTax:=0
	$job.freight:=0
	$job.process:=""
	$job.glAcc:=""
	$res:=$job.save()
	$invoice:=ds:C1482.JobInvoice.new()
	$invoice.UUID_Job:=$job.UUID
	$invoice.invoiceNumber:=$number
	$invoice.total:=$total
	$invoice.invoiceDate:=Current date:C33
	$res:=$invoice.save()

	// a new payment of $amount from $customer, today, into Undeposited funds (not saved)
Function _paymentTestNew($customer : cs:C1710.CustomerEntity; $amount : Real)->$payment : cs:C1710.CustomerPaymentEntity
	$payment:=ds:C1482.CustomerPayment.new()
	$payment.loadAfterCreation()
	$payment.UUID_Customer:=$customer.UUID
	$payment.amount:=$amount

	// checks then writes the payment, as the panel does; a problem is added to $problems
Function _paymentTestWrite($payment : cs:C1710.CustomerPaymentEntity; $rows : Collection; $problems : Collection)->$res : Object
	var $check : Object
	$check:=cs:C1710.ga_receivables.me.checkPayment($payment; $rows)
	If (Not:C34($check.success))
		$problems.push("payment of "+String:C10($payment.amount)+" refused: "+$check.errors.join(" "))
		$res:=$check
		return
	End if
	$res:=cs:C1710.ga_receivables.me.writePayment($payment; $rows)
	If (Not:C34($res.success))
		$problems.push("payment of "+String:C10($payment.amount)+" not written: "+$res.errors.join(" "))
	End if


	// Phase 1c: two checks received into Undeposited funds go to the bank with a deposit, plus
	// other money and a bank fee; then the refusals, the void, a transfer between two banks.
Function checkBankDeposit()->$r : Object
	var $customer : cs.CustomerEntity
	var $p1; $p2; $p3 : cs.CustomerPaymentEntity
	var $d1; $d2 : cs.BankDepositEntity
	var $t1 : cs.BankTransferEntity
	var $bank1; $bank2; $undeposited; $account; $income : cs.GLAccountEntity
	var $res; $check; $row; $fee; $other; $tb : Object
	var $rows; $others; $problems; $ours : Collection
	var $bk : cs.ga_banking
	var $key; $words : Text
	var $undepositedBefore : Real
	var $i : Integer

	ds.startTransaction()
	This.inTransaction:=True
	$problems:=New collection
	$bk:=cs.ga_banking.me

	This.step:="test records"
	cs.ga_ledger.me.setClosingDate(!00-00-00!)
	For each ($key; New collection("UndepositedFunds"; "DefaultCustomerAdvance"; "DefaultSales"; "DefaultBankFees"))
		If (cs.ga_ledger.me.defaultAccount($key; "")=Null)
			$account:=ds.GLAccount.new()
			$account.glac:="ZZ"+$key
			$account.fullAccountName:=$account.glac
			$account.description:="ZZ demo check "+$key
			Case of
				: ($key="DefaultCustomerAdvance")
					$account.accountType:="Other Current Liability"
				: ($key="DefaultSales")
					$account.accountType:="Income"
				: ($key="DefaultBankFees")
					$account.accountType:="Expense"
				Else
					$account.accountType:="Other Current Asset"
			End case
			$account.accountTypeCode:=cs.ga_ledger.me.typeCode($account.accountType)
			$account.defaultKey:=$key
			$account.UUID_Division:="0"*32
			$res:=$account.save()
		End if
	End for each
	For ($i; 1; 2)
		$account:=ds.GLAccount.new()
		$account.glac:="ZZBANK"+String($i)
		$account.fullAccountName:=$account.glac
		$account.description:="ZZ demo check bank "+String($i)
		$account.accountType:="Bank"
		$account.accountTypeCode:=cs.ga_ledger.me.typeCode("Bank")
		$account.defaultKey:=""
		$account.UUID_Division:="0"*32
		$account.moreData:=New object("bank"; New object("bankName"; "ZZ Bank"; "accountNumber"; "000"+String($i)))
		$res:=$account.save()
		If ($i=1)
			$bank1:=$account
		Else
			$bank2:=$account
		End if
	End for
	$undeposited:=$bk.undepositedAccount()
	$income:=cs.ga_ledger.me.defaultAccount("DefaultSales"; "")
	$undepositedBefore:=cs.ga_ledger.me.accountBalance($undeposited; Current date; "")
	$customer:=ds.Customer.new()
	$customer.name:="ZZ demo check depositor"
	$customer.code:="ZZDEP"
	$res:=$customer.save()

	This.step:="payments received"
	// prepayments (no invoice): the money is kept as a credit of the customer, which is enough here
	$p1:=This._paymentTestNew($customer; 400)
	$p1.reference:="ZZ1001"
	$res:=This._paymentTestWrite($p1; New collection; $problems)
	$p2:=This._paymentTestNew($customer; 250)
	$p2.reference:="ZZ1002"
	$res:=This._paymentTestWrite($p2; New collection; $problems)
	$p3:=This._paymentTestNew($customer; 100)
	$p3.UUID_DepositAccount:=$bank1.UUID  // straight to the bank: never waiting
	$res:=This._paymentTestWrite($p3; New collection; $problems)
	$ours:=New collection($p1.UUID; $p2.UUID; $p3.UUID)
	If ($bk.waitingPayments("").query("UUID in :1"; $ours).length#2)
		$problems.push("waiting payments: "+String($bk.waitingPayments("").query("UUID in :1"; $ours).length)+" of ours instead of 2 (the one paid straight to a bank must not wait)")
	End if

	This.step:="deposit 1"
	$d1:=ds.BankDeposit.new()
	$d1.loadAfterCreation()
	$d1.UUID_BankAccount:=$bank1.UUID
	$rows:=$bk.paymentRows($d1; True)
	For each ($row; $rows)
		$row.selected:=($row.UUID_CustomerPayment=$p1.UUID) || ($row.UUID_CustomerPayment=$p2.UUID)
	End for each
	$fee:=$bk.newOtherRow(True)
	$fee.amount:=-15
	$other:=$bk.newOtherRow(False)
	$other.UUID_GLAccount:=$income.UUID
	$other.memo:="ZZ cash sale"
	$other.amount:=50
	$others:=New collection($fee; $other)
	$check:=$bk.checkDeposit($d1; $rows; $others)
	If (Not($check.success)) || ($check.totals.total#685)
		$problems.push("deposit 1 refused or wrong total ("+String($check.totals.total)+" instead of 685): "+$check.errors.join(" "))
	Else
		$res:=$bk.writeDeposit($d1; $rows; $others)
		If (Not($res.success))
			$problems.push("deposit 1 not written: "+$res.errors.join(" "))
		End if
	End if
	If (cs.ga_ledger.me.accountBalance($bank1; Current date; "")#785)
		$problems.push("bank 1 holds "+String(cs.ga_ledger.me.accountBalance($bank1; Current date; ""))+" instead of 785 (100 paid straight + 685 deposited)")
	End if
	If (Round(cs.ga_ledger.me.accountBalance($undeposited; Current date; "")-$undepositedBefore; 2)#0)
		$problems.push("Undeposited funds moved by "+String(cs.ga_ledger.me.accountBalance($undeposited; Current date; "")-$undepositedBefore)+" instead of 0 after the deposit")
	End if
	If ($p1.isEditable) || (Position("Deposited on"; $p1.depositText)#1) || (cs.ga_receivables.me.checkVoid($p1).length=0)
		$problems.push("a deposited payment: editable "+String($p1.isEditable)+", text \""+$p1.depositText+"\", void allowed "+String(cs.ga_receivables.me.checkVoid($p1).length=0))
	End if

	This.step:="refusals"
	$d2:=ds.BankDeposit.new()
	$d2.loadAfterCreation()
	$d2.UUID_BankAccount:=$bank1.UUID
	$rows:=New collection(New object("UUID_CustomerPayment"; $p1.UUID; "selected"; True; "number"; $p1.number; "amount"; $p1.amount))
	If ($bk.checkDeposit($d2; $rows; New collection).success)
		$problems.push("a payment already deposited could be deposited again")
	End if
	If ($bk.checkDeposit($d2; New collection; New collection($bk.newOtherRow(True))).success)
		$problems.push("a deposit with only a fee line of 0 was accepted")
	End if
	$fee:=$bk.newOtherRow(True)
	$fee.amount:=-10
	If ($bk.checkDeposit($d2; New collection; New collection($fee)).success)
		$problems.push("a deposit with a negative total was accepted")
	End if
	If ($bk.paymentRows($d2; True).query("UUID_CustomerPayment = :1"; $p2.UUID).length#0)
		$problems.push("payment 2, deposited, is still offered as waiting")
	End if

	This.step:="void deposit 1"
	$res:=$bk.voidDeposit($d1)
	If (Not($res.success)) || (cs.ga_ledger.me.accountBalance($bank1; Current date; "")#100) || ($bk.waitingPayments("").query("UUID = :1"; $p1.UUID).length#1) || (cs.ga_receivables.me.checkVoid($p1).length#0)
		$problems.push("after voiding deposit 1: "+$res.errors.join(" ")+" bank 1 holds "+String(cs.ga_ledger.me.accountBalance($bank1; Current date; ""))+" (100 expected), payment 1 waiting "+String($bk.waitingPayments("").query("UUID = :1"; $p1.UUID).length=1)+", can be voided "+String(cs.ga_receivables.me.checkVoid($p1).length=0))
	End if

	This.step:="transfer"
	$t1:=ds.BankTransfer.new()
	$t1.loadAfterCreation()
	$t1.UUID_FromAccount:=$bank1.UUID
	$t1.UUID_ToAccount:=$bank1.UUID
	$t1.amount:=60
	If ($bk.checkTransfer($t1).success)
		$problems.push("a transfer from a bank to itself was accepted")
	End if
	$t1.UUID_ToAccount:=$bank2.UUID
	$check:=$bk.checkTransfer($t1)
	If (Not($check.success))
		$problems.push("transfer refused: "+$check.errors.join(" "))
	Else
		$res:=$bk.writeTransfer($t1)
		If (Not($res.success)) || (cs.ga_ledger.me.accountBalance($bank1; Current date; "")#40) || (cs.ga_ledger.me.accountBalance($bank2; Current date; "")#60)
			$problems.push("after the transfer of 60: "+$res.errors.join(" ")+" bank 1 "+String(cs.ga_ledger.me.accountBalance($bank1; Current date; ""))+" (40), bank 2 "+String(cs.ga_ledger.me.accountBalance($bank2; Current date; ""))+" (60)")
		End if
		$res:=$bk.voidTransfer($t1)
		If (Not($res.success)) || (cs.ga_ledger.me.accountBalance($bank2; Current date; "")#0)
			$problems.push("after voiding the transfer: "+$res.errors.join(" ")+" bank 2 holds "+String(cs.ga_ledger.me.accountBalance($bank2; Current date; "")))
		End if
	End if

	This.step:="closed period"
	cs.ga_ledger.me.setClosingDate(Current date)
	$d2:=ds.BankDeposit.new()
	$d2.loadAfterCreation()
	$d2.UUID_BankAccount:=$bank1.UUID
	$rows:=$bk.paymentRows($d2; True)
	For each ($row; $rows)
		$row.selected:=($row.UUID_CustomerPayment=$p1.UUID)
	End for each
	If ($bk.checkDeposit($d2; $rows; New collection).success)
		$problems.push("a deposit dated on the closing date was accepted")
	End if
	cs.ga_ledger.me.setClosingDate(!00-00-00!)

	$words:=$bk.amountInWords(1234.56)
	If ($words#"One thousand two hundred thirty-four and 56/100")
		$problems.push("1234.56 in words: \""+$words+"\"")
	End if
	$tb:=cs.ga_ledger.me.trialBalance(Current date; "")
	If (Not($tb.balanced))
		$problems.push("trial balance not balanced after the deposits")
	End if

	ds.cancelTransaction()
	This.inTransaction:=False
	$r:=This._r($problems.length=0; Choose($problems.length=0; "400 + 250 received into Undeposited funds, 100 straight to a bank; deposit of both + 50 other money - 15 fee = 685 (bank 785, Undeposited funds back to its balance); the deposited payment locked; double deposit, fee-only, negative total and closed month refused; deposit voided (payment waiting again); transfer of 60 between two banks and its void; trial balance balanced"; $problems.join("; ")); "Send this line to Claude.")

	// ---------------------------------------------------------------------------------
	// helpers
	// ---------------------------------------------------------------------------------

	// A job with a mother lot (SN 1-3 active, 4-5 split out) and its sublot (SN 4-5), each with
	// step 1 punched out and step 2 current, with bins. Call inside a transaction.
Function _testLots()->$t : Object
	var $job : 4D:C1709.Entity
	var $res : Object
	
	$job:=ds:C1482.Job.new()
	$job.UUID:=Generate UUID:C1066
	$res:=$job.save()
	$t:=New object:C1471("job"; $job)
	$t.mother:=This:C1470._testLot($job; Null:C1517; 3; "2440"; New collection:C1472(1; 2; 3); New collection:C1472(4; 5))
	$t.child:=This:C1470._testLot($job; $t.mother; 2; "2441"; New collection:C1472(4; 5); New collection:C1472)
	
Function _testLot($job : 4D:C1709.Entity; $parent : 4D:C1709.Entity; $count : Integer; $dateCode : Text; $active : Collection; $splitOut : Collection)->$lot : 4D:C1709.Entity
	var $items : Collection
	var $id : Integer
	var $order : Integer
	var $step : 4D:C1709.Entity
	var $res : Object
	
	$items:=New collection:C1472
	For each ($id; $active)
		$items.push(New object:C1471("id"; $id; "serial_number"; "SN"+String:C10($id); "pass"; True:C214; "split_out"; False:C215))
	End for each 
	For each ($id; $splitOut)
		$items.push(New object:C1471("id"; $id; "serial_number"; "SN"+String:C10($id); "pass"; True:C214; "split_out"; True:C214))
	End for each 
	
	$lot:=ds:C1482.Lot.new()
	$lot.UUID:=Generate UUID:C1066
	$lot.UUID_Job:=$job.UUID
	$lot.lotNumber:="DEMOCHECK"
	$lot.subSequence:=($parent=Null:C1517) ? 0 : 1
	$lot.UUID_LotParent:=($parent=Null:C1517) ? "" : $parent.UUID
	$lot.dateIn:=Current date:C33
	$lot.ourCount:=$count
	$lot.device:="DEMO-DEVICE"
	$lot.dateCode:=$dateCode
	$lot.serialization:=True:C214
	$lot.snTable:=New object:C1471("items"; $items.orderBy("id asc"))
	$res:=$lot.save()
	
	For ($order; 1; 2)
		$step:=ds:C1482.LotStep.new()
		$step.UUID:=Generate UUID:C1066
		$step.UUID_Lot:=$lot.UUID
		$step.order:=$order
		$step.description:="DEMO CHECK STEP "+String:C10($order)
		// SNA: a serial-number step (ga_serialization), so merged units come back on it
		$step.properties:=New object:C1471("items"; New collection:C1472(New object:C1471("name"; "SNA"; "enabled"; True:C214)))
		$step.qtyIn:=$count
		$step.dateIn:=Current date:C33
		If ($order=1)
			$step.qtyOut:=$count
			$step.dateOut:=Current date:C33
		End if 
		$step.bins:=New object:C1471("items"; New collection:C1472(\
			New object:C1471("num"; 1; "definition"; "Pass"; "type"; ""; "quantity"; Choose:C955($order=2; $count; 0)); \
			New object:C1471("num"; 2; "definition"; "Fail"; "type"; ""; "quantity"; 0)))
		$step.snTable:=New object:C1471("items"; $items.query("split_out = :1"; False:C215).copy())
		$res:=$step.save()
	End for 
	
Function _r($ok : Boolean; $detail : Text; $fix : Text)->$r : Object
	$r:=New object:C1471("ok"; $ok; "detail"; $detail; "fix"; Choose:C955($ok; ""; $fix))
	
	// every error of the stack, not just the last one (the first raised is usually the cause), with the
	// method and line when 4D gives them
Function _errorStack($errors : Collection)->$text : Text
	var $e : Object
	var $parts : Collection
	$parts:=New collection:C1472
	For each ($e; $errors)
		$parts.push(String:C10($e.message)+" (code "+String:C10($e.errCode)+Choose:C955(String:C10($e.method)=""; ""; ", "+String:C10($e.method)+" line "+String:C10($e.line))+")")
	End for each
	$text:=$parts.join(" | ")

Function _firstLine($text : Text)->$line : Text
	$line:=Split string:C1554(Replace string:C233($text; "\n"; "\r"); "\r").first() || ""
