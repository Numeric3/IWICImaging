#Region ; Ex_2_Transform : scale, crop and rotate the same image, then save each result.
;
; Usage:
;   AutoIt3.exe Ex_2_Transform.au3
;   AutoIt3.exe Ex_2_Transform.au3 C:\folder\photo.jpg
;
; Default input: ../media/iwic_test.png (written by IWIC_SelfTest.au3).
#EndRegion

#include "../IWICImaging.au3"

Global Const $sInput = ($CmdLine[0] >= 1) ? $CmdLine[1] : (@ScriptDir & "/../media/iwic_test.png")
Global Const $sDir = @ScriptDir & "/../media"

_WIC_Startup()
Local $h = _WIC_Open($sInput)
If $h = 0 Then
	ConsoleWrite("Open failed: " & _WIC_LastErrorText() & @CRLF)
	_WIC_Shutdown()
	Exit 1
EndIf
Local $aSize = _WIC_Size($h)
ConsoleWrite("Source: " & $aSize[0] & "x" & $aSize[1] & @CRLF)

; Scale to half size.
Local $hScaled = _WIC_Scale($h, Int($aSize[0] / 2), Int($aSize[1] / 2))
Local $aScaled = _WIC_Size($hScaled)
ConsoleWrite("  scaled : " & $aScaled[0] & "x" & $aScaled[1] & @CRLF)
_WIC_Save($hScaled, $sDir & "/ex2_scaled.png")

; Crop the central quarter.
Local $hCropped = _WIC_Crop($h, Int($aSize[0] / 4), Int($aSize[1] / 4), Int($aSize[0] / 2), Int($aSize[1] / 2))
Local $aCropped = _WIC_Size($hCropped)
ConsoleWrite("  cropped: " & $aCropped[0] & "x" & $aCropped[1] & @CRLF)
_WIC_Save($hCropped, $sDir & "/ex2_cropped.png")

; Rotate 90 degrees.
Local $hRotated = _WIC_Rotate($h, $WIC_ROTATE_90)
Local $aRotated = _WIC_Size($hRotated)
ConsoleWrite("  rotated: " & $aRotated[0] & "x" & $aRotated[1] & @CRLF)
_WIC_Save($hRotated, $sDir & "/ex2_rotated.png")

_WIC_Close($hScaled)
_WIC_Close($hCropped)
_WIC_Close($hRotated)
_WIC_Close($h)
_WIC_Shutdown()
