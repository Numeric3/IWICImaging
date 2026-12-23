; ===============================================================================================================================
; Ex_4_Gui.au3 - everything observable in one window
;
; Open an image, then every button shows its measurable effect: the picture,
; the info panel (size, format, frames, resolution, profile bytes, thumbnail),
; the histogram, the comparison with the original, and the log of each call.
; Move the mouse over the picture to read the pixel under it.
;
; Usage: AutoIt3.exe Ex_4_Gui.au3 [image]
;        AutoIt3.exe Ex_4_Gui.au3 -auto     (runs every action once, exit = failures)
; ===============================================================================================

#include "../IWICImaging.au3"
#include <GUIConstantsEx.au3>
#include <WindowsConstants.au3>
#include <EditConstants.au3>
#include <StaticConstants.au3>

Global $g_hImg = 0, $g_hOriginal = 0, $g_sTemp = @TempDir & "\iwic_ex4.png"
Global $g_idPic, $g_idInfo, $g_idLog, $g_idStatus
Global $g_iFails = 0, $g_bAuto = False, $g_hAutoLog = 0

If $CmdLine[0] >= 1 And $CmdLine[1] = "-auto" Then $g_bAuto = True

_WIC_Startup()
Local $sDefault = @ScriptDir & "\..\media\iwic_test.png"
If $CmdLine[0] >= 1 And $CmdLine[1] <> "-auto" Then $sDefault = $CmdLine[1]

; --- the window ----------------------------------------------------------------------------------
Local $hGui = GUICreate("IWICImaging - observable", 920, 660)
GUICtrlSetDefBkColor(0x10141D, $hGui)
$g_idPic = GUICtrlCreatePic("", 10, 10, 512, 384)
GUICtrlSetBkColor(-1, 0x090B11)
$g_idInfo = GUICtrlCreateEdit("", 10, 404, 512, 130, BitOR($ES_MULTILINE, $ES_READONLY, $WS_VSCROLL))
GUICtrlSetColor(-1, 0xE9EDF5)
GUICtrlSetBkColor(-1, 0x171C28)
$g_idStatus = GUICtrlCreateLabel("", 10, 632, 900, 20)
GUICtrlSetColor(-1, 0x2DE2C4)
$g_idLog = GUICtrlCreateEdit("", 530, 380, 380, 240, BitOR($ES_MULTILINE, $ES_READONLY, $WS_VSCROLL))
GUICtrlSetColor(-1, 0x7B869C)
GUICtrlSetBkColor(-1, 0x171C28)

Local $aNames[9] = ["Ouvrir une image", "Echelle 50%", "Rogner au centre", "Pivoter", "Convertir BGRA32", "Histogramme", "Vignette", "Comparer a l'original", "Enregistrer en PNG"]
Local $aIds[9]
For $k = 0 To 8
	$aIds[$k] = GUICtrlCreateButton($aNames[$k], 530, 10 + $k * 40, 380, 34)
Next
Local $idQuit = GUICtrlCreateButton("Quitter", 530, 370, 380, 4)
If Not $g_bAuto Then GUISetState(@SW_SHOW, $hGui)

; --- actions ---------------------------------------------------------------------------------------
Func LogLine($s)
	GUICtrlSetData($g_idLog, GUICtrlRead($g_idLog) & $s & @CRLF)
	If $g_bAuto Then FileWriteLine($g_hAutoLog, $s)
EndFunc

Func ShowImage()
	If $g_hImg = 0 Then Return
	_WIC_Save($g_hImg, $g_sTemp)
	GUICtrlSetImage($g_idPic, $g_sTemp)
	Local $aInfo = _WIC_Info($g_hImg), $aSize = _WIC_Size($g_hImg)
	Local $aRes = _WIC_GetResolution($g_hImg)
	Local $bProf = _WIC_GetColorProfile($g_hImg)
	Local $s = "Taille ......: " & $aSize[0] & " x " & $aSize[1] & @CRLF
	$s &= "Format .....: " & $aInfo[$WIC_INFO_FORMAT_NAME] & @CRLF
	$s &= "Frames .....: " & $aInfo[$WIC_INFO_FRAMES] & @CRLF
	$s &= "Resolution .: " & Round($aRes[0], 1) & " x " & Round($aRes[1], 1) & " dpi" & @CRLF
	$s &= "Profil ICC .: " & BinaryLen($bProf) & " octets" & @CRLF
	Local $hTh = _WIC_GetThumbnail($g_hImg)
	Local $aTh = $hTh ? _WIC_Size($hTh) : 0
	$s &= "Vignette ...: " & (IsArray($aTh) ? $aTh[0] & " x " & $aTh[1] : "absente (err " & @error & ")")
	If $hTh Then _WIC_Close($hTh)
	GUICtrlSetData($g_idInfo, $s)
EndFunc

Func OpenImage($sFile)
	If $g_hImg Then _WIC_Close($g_hImg)
	If $g_hOriginal Then _WIC_Close($g_hOriginal)
	$g_hImg = _WIC_Open($sFile)
	If $g_hImg = 0 Then
		LogLine("! _WIC_Open a echoue : " & _WIC_LastErrorText())
		Return
	EndIf
	$g_hOriginal = _WIC_Open($sFile)
	LogLine("ouvert : " & $sFile)
	ShowImage()
EndFunc

Func Action($iAct)
	Local $hNew = 0
	Switch $iAct
		Case 0 ; open
			Local $sFile = FileOpenDialog("Image", @ScriptDir & "\..\media", "Images (*.png;*.jpg;*.bmp;*.gif;*.tif)", 3, "", $hGui)
			If @error Then Return
			OpenImage($sFile)
		Case 1 ; scale 50%
			Local $aSize = _WIC_Size($g_hImg)
			$hNew = _WIC_Scale($g_hImg, Int($aSize[0] / 2), Int($aSize[1] / 2))
		Case 2 ; crop centre
			Local $aSize = _WIC_Size($g_hImg)
			$hNew = _WIC_Crop($g_hImg, Int($aSize[0] / 4), Int($aSize[1] / 4), Int($aSize[0] / 2), Int($aSize[1] / 2))
		Case 3 ; rotate
			$hNew = _WIC_Rotate($g_hImg)
		Case 4 ; convert
			$hNew = _WIC_Convert($g_hImg, "BGRA32")
		Case 5 ; histogram
			Local $aHist = _WIC_Histogram($g_hImg)
			If IsArray($aHist) Then
				Local $aSz = _WIC_Size($g_hImg), $iTot = $aSz[0] * $aSz[1]
				Local $sTop = ""
				For $k = 0 To 255
					If $aHist[0][$k] > $iTot / 4 Then $sTop &= " R" & $k & ":" & $aHist[0][$k]
				Next
				LogLine("histogramme : " & $iTot & " pixels, pics" & ($sTop = "" ? " aucun" : $sTop))
			Else
				LogLine("! histogramme impossible (err " & @error & ")")
			EndIf
		Case 6 ; thumbnail
			$hNew = _WIC_GetThumbnail($g_hImg)
			If $hNew = 0 Then LogLine("vignette : absente (err " & @error & ")")
		Case 7 ; compare with the original
			Local $iCmp = _WIC_Compare($g_hImg, $g_hOriginal)
			LogLine("comparer a l'original : " & ($iCmp = 1 ? "IDENTIQUE" : "DIFFERENT"))
		Case 8 ; save
			Local $sOut = FileSaveDialog("Enregistrer", @ScriptDir & "\..\media", "PNG (*.png)", 16, "ex4_result.png", $hGui)
			If @error Then Return
			Local $bSaved = _WIC_Save($g_hImg, $sOut, 0, 90)
			LogLine("enregistre (" & $bSaved & ") : " & $sOut & " " & FileGetSize($sOut) & " octets")
	EndSwitch
	If $hNew Then
		Local $aNew = _WIC_Size($hNew)
		LogLine("action " & $iAct & " : nouveau " & $aNew[0] & "x" & $aNew[1])
		_WIC_Close($g_hImg)
		$g_hImg = $hNew
		ShowImage()
	EndIf
EndFunc

; --- mouse: the pixel under the cursor -------------------------------------------------------------
GUIRegisterMsg($WM_MOUSEMOVE, "WM_MOUSEMOVE")
Func WM_MOUSEMOVE($hWnd, $iMsg, $wParam, $lParam)
	If $g_hImg = 0 Or $g_bAuto Then Return
	Local $iX = BitAND($lParam, 0xFFFF), $iY = BitShift($lParam, 16)
	If $iX < 10 Or $iX >= 522 Or $iY < 10 Or $iY >= 394 Then Return
	Local $aSize = _WIC_Size($g_hImg)
	Local $iImgX = Int(($iX - 10) * $aSize[0] / 512), $iImgY = Int(($iY - 10) * $aSize[1] / 384)
	Local $iPix = _WIC_GetPixel($g_hImg, $iImgX, $iImgY)
	Local $sCol = "hors cadre"
	If $iPix >= 0 Or $iPix < 0 Then $sCol = "#" & Hex($iPix, 8)
	GUICtrlSetData($g_idStatus, "pixel (" & $iImgX & ", " & $iImgY & ") = " & $sCol)
	Return 0
EndFunc

; --- the loop ---------------------------------------------------------------------------------------
OpenImage($sDefault)
If $g_bAuto Then
	$g_hAutoLog = FileOpen(@ScriptDir & "\ex4_auto.log", 2)
	For $k = 0 To 8
		If $k = 0 Then ContinueLoop ; no dialog in auto mode
		Action($k)
	Next
	FileClose($g_hAutoLog)
	If $g_hImg Then _WIC_Close($g_hImg)
	If $g_hOriginal Then _WIC_Close($g_hOriginal)
	_WIC_Shutdown()
	Exit $g_iFails
EndIf
While 1
	Local $iMsg = GUIGetMsg()
	Switch $iMsg
		Case $GUI_EVENT_CLOSE, $idQuit
			ExitLoop
		Case Else
			For $k = 0 To 8
				If $iMsg = $aIds[$k] Then Action($k)
			Next
	EndSwitch
WEnd
If $g_hImg Then _WIC_Close($g_hImg)
If $g_hOriginal Then _WIC_Close($g_hOriginal)
_WIC_Shutdown()
