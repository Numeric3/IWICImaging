#Region ; Ex_1_Info : read an image, print its structure, convert and re-save it.
;
; Usage:
;   AutoIt3.exe Ex_1_Info.au3
;   AutoIt3.exe Ex_1_Info.au3 C:\folder\photo.jpg C:\folder\copy.png
;
; Default: ../media/iwic_test.png (written by IWIC_SelfTest.au3) to ../media/ex1_copy.bmp.
#EndRegion

#include "../IWICImaging.au3"

Global $aArgs[2] = ["", ""], $nArgs = 0
For $i = 1 To $CmdLine[0]
	$nArgs += 1
	If $nArgs <= 2 Then $aArgs[$nArgs - 1] = $CmdLine[$i]
Next
Global Const $sInput = ($nArgs >= 1) ? $aArgs[0] : (@ScriptDir & "/../media/iwic_test.png")
Global Const $sOutput = ($nArgs >= 2) ? $aArgs[1] : (@ScriptDir & "/../media/ex1_copy.bmp")

_WIC_Startup()
Local $h = _WIC_Open($sInput)
If $h = 0 Then
	ConsoleWrite("Open failed: " & _WIC_LastErrorText() & @CRLF)
	_WIC_Shutdown()
	Exit 1
EndIf
Local $aInfo = _WIC_Info($h)
ConsoleWrite($sInput & @CRLF)
ConsoleWrite("  kind      : " & $aInfo[$WIC_INFO_KIND] & @CRLF)
ConsoleWrite("  frames    : " & $aInfo[$WIC_INFO_FRAMES] & @CRLF)
ConsoleWrite("  container : " & $aInfo[$WIC_INFO_CONTAINER] & @CRLF)
ConsoleWrite("  size      : " & $aInfo[$WIC_INFO_WIDTH] & "x" & $aInfo[$WIC_INFO_HEIGHT] & @CRLF)
ConsoleWrite("  format    : " & $aInfo[$WIC_INFO_FORMAT_NAME] & " (" & $aInfo[$WIC_INFO_FORMAT] & ")" & @CRLF)

; Convert to BGRA32, then save as BMP (the extension decides the container).
Local $hConv = _WIC_Convert($h, "BGRA32")
If $hConv = 0 Then
	ConsoleWrite("Convert failed: " & _WIC_LastErrorText() & @CRLF)
Else
	Local $bSave = _WIC_Save($hConv, $sOutput)
	ConsoleWrite("Saved " & $sOutput & ": " & $bSave & " (" & FileGetSize($sOutput) & " bytes)" & @CRLF)
	_WIC_Close($hConv)
EndIf
_WIC_Close($h)
_WIC_Shutdown()
