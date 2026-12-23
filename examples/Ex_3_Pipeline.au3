#Region ; Ex_3_Pipeline : one image through the whole chain - transform, pixels, metadata, animation.
;
; Usage:
;   AutoIt3.exe Ex_3_Pipeline.au3
;   AutoIt3.exe Ex_3_Pipeline.au3 C:\folder\photo.jpg
;
; Default input: ../media/iwic_test.png (written by IWIC_SelfTest.au3).
; Outputs, in ../media: ex3_tagged.png, ex3_small.png, ex3_anim.gif
#EndRegion

#include "../IWICImaging.au3"

Global Const $sInput = ($CmdLine[0] >= 1) ? $CmdLine[1] : (@ScriptDir & "/../media/iwic_test.png")
Global Const $sDir = @ScriptDir & "/../media"

_WIC_Startup()
Local $hSrc = _WIC_Open($sInput)
If $hSrc = 0 Then
	ConsoleWrite("Open failed: " & _WIC_LastErrorText() & @CRLF)
	_WIC_Shutdown()
	Exit 1
EndIf
Local $aInfo = _WIC_Info($hSrc)
ConsoleWrite($sInput & " : " & $aInfo[$WIC_INFO_WIDTH] & "x" & $aInfo[$WIC_INFO_HEIGHT] & " " & $aInfo[$WIC_INFO_FORMAT_NAME] & @CRLF)

; 1. Transform: half size, 180 degrees.
Local $hHalf = _WIC_Scale($hSrc, Int($aInfo[$WIC_INFO_WIDTH] / 2), Int($aInfo[$WIC_INFO_HEIGHT] / 2))
Local $hTurn = _WIC_Rotate($hHalf, $WIC_ROTATE_180)
Local $aHalfInfo = _WIC_Info($hTurn)
ConsoleWrite("  transformed : " & $aHalfInfo[$WIC_INFO_WIDTH] & "x" & $aHalfInfo[$WIC_INFO_HEIGHT] & @CRLF)
_WIC_Save($hTurn, $sDir & "/ex3_small.png")

; 2. Pixels: export as BGR24 and report the stride.
Local $aPixels = _WIC_ExportPixels($hTurn, "BGR24")
ConsoleWrite("  pixels      : " & $aPixels[$WIC_EXPORT_BYTES] & " bytes, stride " & $aPixels[$WIC_EXPORT_STRIDE] & @CRLF)

; 3. Metadata: save a PNG with a text chunk.
Local $aMeta[1][2] = [["/tEXt/{str=Comment}", "Made by IWICImaging.au3"]]
Local $bMeta = _WIC_Save($hTurn, $sDir & "/ex3_tagged.png", $aMeta)
Local $hMeta = $bMeta ? _WIC_Open($sDir & "/ex3_tagged.png") : 0
Local $vComment = $hMeta ? _WIC_GetMetadata(_WIC_Frame($hMeta), "/tEXt/{str=Comment}") : 0
ConsoleWrite("  metadata    : saved=" & $bMeta & " comment=[" & $vComment & "]" & @CRLF)
If $hMeta Then _WIC_Close($hMeta)

; 4. Animation: two frames in a GIF (indexed automatically).
Local $hEnc = _WIC_EncoderOpen($sDir & "/ex3_anim.gif")
If $hEnc Then
	_WIC_EncoderWriteFrame($hEnc, $hSrc)
	_WIC_EncoderWriteFrame($hEnc, $hTurn)
	Local $bCommit = _WIC_EncoderCommit($hEnc)
	Local $hAnim = _WIC_Open($sDir & "/ex3_anim.gif")
	Local $aAnim = $hAnim ? _WIC_Info($hAnim) : 0
	ConsoleWrite("  animation   : commit=" & $bCommit & " frames=" & (IsArray($aAnim) ? $aAnim[$WIC_INFO_FRAMES] : -1) & @CRLF)
	If $hAnim Then _WIC_Close($hAnim)
EndIf

_WIC_Close($hTurn)
_WIC_Close($hHalf)
_WIC_Close($hSrc)
_WIC_Shutdown()
