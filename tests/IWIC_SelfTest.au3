#Region ; Self-test IWICImaging.au3 v0.1.0
;
; Goal: prove by EXECUTION, on this machine, the whole core of the UDF: in-memory bitmap, lock, encoding,
; decoding, conversion, scaling, cropping, rotation, pixel copy and the error contract.
;
; Output: iwic_selftest.txt, one line per check, then the SUMMARY. Exit code = number of failures.
#EndRegion

#include "..\IWICImaging.au3"

Global Const $sFolder = @ScriptDir
Global Const $sMedia = $sFolder & "\media"
Global Const $sOutput = $sFolder & "\iwic_selftest.txt"
Global Const $iWidth = 64
Global Const $iHeight = 48
Global Const $iStride = $iWidth * 4
Global Const $iBytes = $iStride * $iHeight

Global $iPass = 0, $iFail = 0, $iCount = 0

Func Trace($s)
	Local $h = FileOpen($sOutput, 1)
	If $h <> -1 Then
		FileWriteLine($h, $s)
		FileClose($h)
	EndIf
EndFunc

Func Check($sName, $bOk, $sDetail = "")
	$iCount += 1
	If $bOk Then
		$iPass += 1
		Trace(StringFormat("PASS %02d | %-45s | %s", $iCount, $sName, $sDetail))
	Else
		$iFail += 1
		Trace(StringFormat("FAIL %02d | %-45s | %s", $iCount, $sName, $sDetail))
	EndIf
EndFunc

FileDelete($sOutput)
DirCreate($sMedia)

; __ClosePixel: same B, G, R, A bytes within $iTolerance (JPEG is lossy).
Func __ClosePixel($a, $b, $iTolerance)
	For $shift = 0 To 24 Step 8
		If Abs(BitAND(BitShift($a, $shift), 0xFF) - BitAND(BitShift($b, $shift), 0xFF)) > $iTolerance Then Return False
	Next
	Return True
EndFunc
Trace("=== Self-test IWICImaging.au3 " & _WIC_Version() & " / AutoIt " & (@AutoItX64 ? "x64" : "x86") & " - build " & @OSBuild & " ===")

; 1. lifetime
Global $bStart = _WIC_Startup()
Check("_WIC_Startup", $bStart = 1, "ok=" & $bStart & " err=" & @error)
Check("_WIC_Version", _WIC_Version() = $WIC_VER_MAJOR & "." & $WIC_VER_MINOR & "." & $WIC_VER_BUILD, _WIC_Version())

; 2. a 64x48 bitmap in memory, BGRA, with a recognizable pattern
Global $tPixels = DllStructCreate("byte[" & $iBytes & "]")
For $y = 0 To $iHeight - 1
	For $x = 0 To $iWidth - 1
		Local $o = ($y * $iWidth + $x) * 4
		DllStructSetData($tPixels, 1, $x, $o + 1) ; B
		DllStructSetData($tPixels, 1, $y, $o + 2) ; G
		DllStructSetData($tPixels, 1, 128, $o + 3) ; R
		DllStructSetData($tPixels, 1, 255, $o + 4) ; A
	Next
Next
Global $hBmp = _WIC_FromMemory($tPixels, $iWidth, $iHeight, "BGRA32")
Check("_WIC_FromMemory", $hBmp > 0, "handle=" & $hBmp & " err=" & @error)
Global $aSize = _WIC_Size($hBmp)
Check("_WIC_Size = 64x48", IsArray($aSize) And $aSize[0] = $iWidth And $aSize[1] = $iHeight, IsArray($aSize) ? $aSize[0] & "x" & $aSize[1] : "none")
Check("_WIC_PixelFormat = BGRA32", _WIC_PixelFormat($hBmp) = "BGRA32", _WIC_PixelFormat($hBmp))

; 3. lock: the pointer sees the same first pixel
Global $aLock = _WIC_Lock($hBmp)
Check("_WIC_Lock stride/size", IsArray($aLock) And $aLock[$WIC_LOCK_STRIDE] = $iStride And $aLock[$WIC_LOCK_SIZE] = $iBytes, IsArray($aLock) ? $aLock[$WIC_LOCK_STRIDE] & " / " & $aLock[$WIC_LOCK_SIZE] : "none")
Global $iFirst = DllStructGetData(DllStructCreate("dword", $aLock[$WIC_LOCK_PTR]), 1)
Global $iExpected = DllStructGetData(DllStructCreate("dword", DllStructGetPtr($tPixels)), 1)
Check("locked pixels = source pixels", $iFirst = $iExpected, Hex($iFirst, 8) & " / " & Hex($iExpected, 8))
Global $bLockTwice = _WIC_Lock($hBmp)
Check("a second lock = $WIC_ERR_STATE", $bLockTwice = 0 And @error = $WIC_ERR_STATE, "err=" & @error)
Check("_WIC_Unlock", _WIC_Unlock($hBmp) = 1, "")

; 4. encode the same bitmap in four containers
Global $aFormats[4] = ["png", "bmp", "jpg", "tif"]
For $k = 0 To 3
	Local $sFile = $sMedia & "\iwic_test." & $aFormats[$k]
	FileDelete($sFile)
	Local $bSave = _WIC_Save($hBmp, $sFile)
	Check("_WIC_Save ." & $aFormats[$k], $bSave = 1 And FileGetSize($sFile) > 100, "ok=" & $bSave & " err=" & @error & " ext=" & Hex(@extended, 8) & " size=" & FileGetSize($sFile))
	If $aFormats[$k] = "png" Then
		Local $bGif = _WIC_Save($hBmp, $sMedia & "\iwic_test.gif")
		Local $hGif = $bGif ? _WIC_Open($sMedia & "\iwic_test.gif") : 0
		Local $aGif = $hGif ? _WIC_Info($hGif) : 0
		Check("_WIC_Save .gif (indexed)", $bGif = 1 And IsArray($aGif) And $aGif[$WIC_INFO_WIDTH] = $iWidth, IsArray($aGif) ? $aGif[$WIC_INFO_FORMAT_NAME] & " " & $aGif[$WIC_INFO_WIDTH] & "x" & $aGif[$WIC_INFO_HEIGHT] : "err=" & @error)
		If $hGif Then _WIC_Close($hGif)
	EndIf
		; resolution: set on the bitmap, read back exactly
		Local $aRes0 = _WIC_GetResolution($hBmp)
		Local $bSetRes = _WIC_SetResolution($hBmp, 300, 240)
		Local $aRes1 = _WIC_GetResolution($hBmp)
		Check("_WIC_Set/GetResolution", IsArray($aRes0) And $bSetRes = 1 And IsArray($aRes1) And $aRes1[0] = 300 And $aRes1[1] = 240, IsArray($aRes1) ? $aRes0[0] & "x" & $aRes0[1] & " -> " & $aRes1[0] & "x" & $aRes1[1] : "none")
		Local $aExp = _WIC_ExportPixels($hBmp, "BGR24")
		Local $sFirst = IsArray($aExp) ? Hex(DllStructGetData($aExp[$WIC_EXPORT_BUFFER], 1, 1), 2) & Hex(DllStructGetData($aExp[$WIC_EXPORT_BUFFER], 1, 2), 2) & Hex(DllStructGetData($aExp[$WIC_EXPORT_BUFFER], 1, 3), 2) : ""
		Check("_WIC_ExportPixels BGR24", IsArray($aExp) And $aExp[$WIC_EXPORT_BYTES] = $iWidth * $iHeight * 3 And $aExp[$WIC_EXPORT_STRIDE] = $iWidth * 3 And $sFirst = "000080", IsArray($aExp) ? $aExp[$WIC_EXPORT_STRIDE] & " stride, first=" & $sFirst : "none err=" & @error)
Next

; 5. decode each one, convert, copy the pixels back and compare
For $k = 0 To 3
	Local $sFile = $sMedia & "\iwic_test." & $aFormats[$k]
	Local $hDec = _WIC_Open($sFile)
	Check("_WIC_Open ." & $aFormats[$k], $hDec > 0, "handle=" & $hDec & " err=" & @error & " ext=" & Hex(@extended, 8))
	If $hDec = 0 Then ContinueLoop
	Local $aInfo = _WIC_Info($hDec)
	Check("  info ." & $aFormats[$k], IsArray($aInfo) And $aInfo[$WIC_INFO_FRAMES] = 1 And $aInfo[$WIC_INFO_WIDTH] = $iWidth And $aInfo[$WIC_INFO_HEIGHT] = $iHeight, IsArray($aInfo) ? $aInfo[$WIC_INFO_KIND] & " " & $aInfo[$WIC_INFO_WIDTH] & "x" & $aInfo[$WIC_INFO_HEIGHT] & " " & $aInfo[$WIC_INFO_FORMAT_NAME] : "none")
	Local $hFrame = _WIC_Frame($hDec, 0)
	Local $hConv = $hFrame ? _WIC_Convert($hFrame, "BGRA32") : 0
	Check("  convert to BGRA32 ." & $aFormats[$k], $hConv > 0, "frame=" & $hFrame & " conv=" & $hConv & " err=" & @error & " ext=" & Hex(@extended, 8))
	If $hConv Then
		Local $tBack = DllStructCreate("byte[" & $iBytes & "]")
		Local $iCopied = _WIC_CopyPixels($hConv, $tBack)
		Local $iPixel = ($iCopied = $iBytes) ? DllStructGetData(DllStructCreate("dword", DllStructGetPtr($tBack)), 1) : 0
		; JPEG is lossy: compare the channels with a tolerance, the other formats exactly
		Local $iTolerance = ($aFormats[$k] = "jpg") ? 16 : 0
		Check("  pixels round-trip ." & $aFormats[$k], $iCopied = $iBytes And __ClosePixel($iPixel, $iExpected, $iTolerance), "copied=" & $iCopied & " pixel=" & Hex($iPixel, 8) & " expected=" & Hex($iExpected, 8))
		_WIC_Close($hConv)
	EndIf
	If $hFrame Then _WIC_Close($hFrame)
	_WIC_Close($hDec)
Next

; 6. transformations on the bitmap
Global $hScale = _WIC_Scale($hBmp, 32, 24)
Global $aSS = _WIC_Size($hScale)
Check("_WIC_Scale 32x24", IsArray($aSS) And $aSS[0] = 32 And $aSS[1] = 24, IsArray($aSS) ? $aSS[0] & "x" & $aSS[1] : "none")
Global $hCrop = _WIC_Crop($hBmp, 8, 4, 16, 12)
Global $aCS = _WIC_Size($hCrop)
Check("_WIC_Crop 16x12", IsArray($aCS) And $aCS[0] = 16 And $aCS[1] = 12, IsArray($aCS) ? $aCS[0] & "x" & $aCS[1] : "none")
Global $hRot = _WIC_Rotate($hBmp, $WIC_ROTATE_90)
Global $aRS = _WIC_Size($hRot)
Check("_WIC_Rotate 90 = 48x64", IsArray($aRS) And $aRS[0] = $iHeight And $aRS[1] = $iWidth, IsArray($aRS) ? $aRS[0] & "x" & $aRS[1] : "none")
Global $hFlip = _WIC_Rotate($hBmp, $WIC_FLIP_HORIZONTAL)
Global $aFS = _WIC_Size($hFlip)
Check("_WIC_Rotate flip = same size", IsArray($aFS) And $aFS[0] = $iWidth And $aFS[1] = $iHeight, IsArray($aFS) ? $aFS[0] & "x" & $aFS[1] : "none")

; 7. a copied bitmap, then its lock
Global $hCopy = _WIC_ToBitmap($hRot)
Check("_WIC_ToBitmap", $hCopy > 0, "handle=" & $hCopy & " err=" & @error)
Global $aLock2 = _WIC_Lock($hCopy)
Check("lock of the copied bitmap = 48x64", IsArray($aLock2) And $aLock2[$WIC_LOCK_WIDTH] = $iHeight And $aLock2[$WIC_LOCK_HEIGHT] = $iWidth, IsArray($aLock2) ? $aLock2[$WIC_LOCK_WIDTH] & "x" & $aLock2[$WIC_LOCK_HEIGHT] : "none")
_WIC_Unlock($hCopy)
_WIC_Close($hCopy)

; 8. error contract
Global $hMissing = _WIC_Open($sFolder & "\no_such_file.png")
Check("_WIC_Open(missing) = $WIC_ERR_NOTFOUND", $hMissing = 0 And @error = $WIC_ERR_NOTFOUND, "err=" & @error)
Global $bBadExt = _WIC_Save($hBmp, $sMedia & "\test.xyz")
Check("_WIC_Save(.xyz) = $WIC_ERR_FORMAT", $bBadExt = 0 And @error = $WIC_ERR_FORMAT, "err=" & @error)
Global $bBadHandle = _WIC_Size(999999)
Check("_WIC_Size(bad handle) = $WIC_ERR_HANDLE", $bBadHandle = "" And @error = $WIC_ERR_HANDLE, "err=" & @error)

; 9. metadata and palette (0.2.0)
Local $hTifSrc = _WIC_Open($sMedia & "\iwic_test.tif")
Local $hTifFrame = $hTifSrc ? _WIC_Frame($hTifSrc) : 0
Local $aMeta[1][2] = [["/ifd/{ushort=270}", "IWIC metadata"]]
Local $bSaveMeta = $hTifFrame ? _WIC_Save($hTifFrame, $sMedia & "\iwic_meta.tif", $aMeta) : 0
Check("_WIC_Save with metadata", $bSaveMeta = 1, "ok=" & $bSaveMeta & " err=" & @error & " ext=" & Hex(@extended, 8))
If $hTifFrame Then _WIC_Close($hTifFrame)
If $hTifSrc Then _WIC_Close($hTifSrc)
Local $hMeta = _WIC_Open($sMedia & "\iwic_meta.tif")
Check("  reopen the tagged TIFF", $hMeta > 0, "handle=" & $hMeta & " err=" & @error)
If $hMeta Then
	Local $hMetaFrame = _WIC_Frame($hMeta)
	Local $vDesc = _WIC_GetMetadata($hMetaFrame, "/ifd/{ushort=270}")
	Local $eDesc = @error
	Check("  read back /ifd/{ushort=270}", $eDesc = 0 And $vDesc = "IWIC metadata", "value=" & $vDesc & " err=" & $eDesc)
	Local $aNames = _WIC_GetMetadata($hMetaFrame)
	Check("  metadata name enumeration", IsArray($aNames) And $aNames[0] >= 0, IsArray($aNames) ? "names=" & $aNames[0] : "none")
	_WIC_Close($hMetaFrame)
	_WIC_Close($hMeta)
EndIf

Local $tIdx = DllStructCreate("byte[64]")
For $k = 0 To 63
	DllStructSetData($tIdx, 1, Mod($k, 4), $k + 1)
Next
Local $hIdx = _WIC_FromMemory($tIdx, 8, 8, "INDEXED8")
Local $aPal[256]
For $k = 0 To 255
	$aPal[$k] = BitOR(0xFF000000, $k * 0x010101)
Next
Local $bSetPal = $hIdx ? _WIC_SetPalette($hIdx, $aPal) : 0
Check("_WIC_SetPalette on an indexed bitmap", $bSetPal = 1, "ok=" & $bSetPal & " err=" & @error & " ext=" & Hex(@extended, 8))
Local $aGotPal = $hIdx ? _WIC_GetPalette($hIdx) : 0
Local $bSamePal = IsArray($aGotPal) And $aGotPal[0] = 256
If $bSamePal Then
	For $k = 1 To 256
		If Hex($aGotPal[$k], 8) <> Hex($aPal[$k - 1], 8) Then $bSamePal = False
	Next
EndIf
Check("_WIC_GetPalette returns the same 256 colours", $bSamePal, IsArray($aGotPal) ? "count=" & $aGotPal[0] & " first=" & Hex($aGotPal[1], 8) : "none")
If $hIdx Then _WIC_Close($hIdx)

; 10. decoder on memory and component info (0.3.0)
Local $hFile = FileOpen($sMedia & "\iwic_test.png", 16)
Local $dBytes = FileRead($hFile)
FileClose($hFile)
Local $tBytes = DllStructCreate("byte[" & BinaryLen($dBytes) & "]")
DllStructSetData($tBytes, 1, $dBytes)
Local $hMem = _WIC_OpenFromMemory($tBytes)
Local $aMemInfo = $hMem ? _WIC_Info($hMem) : 0
Check("_WIC_OpenFromMemory on PNG bytes", IsArray($aMemInfo) And $aMemInfo[$WIC_INFO_WIDTH] = $iWidth And $aMemInfo[$WIC_INFO_HEIGHT] = $iHeight, IsArray($aMemInfo) ? $aMemInfo[$WIC_INFO_WIDTH] & "x" & $aMemInfo[$WIC_INFO_HEIGHT] : "none err=" & @error)
If $hMem Then _WIC_Close($hMem)

; 11. component info (0.3.0)

; 12. component info (0.3.0)
Local $aComp = _WIC_ComponentInfo("{27949969-876A-41D7-9447-568F6A35A4DC}")
Check("_WIC_ComponentInfo(PNG encoder)", IsArray($aComp) And StringInStr($aComp[$WIC_COMP_FRIENDLY_NAME], "PNG") > 0, IsArray($aComp) ? $aComp[$WIC_COMP_FRIENDLY_NAME] & " by " & $aComp[$WIC_COMP_AUTHOR] & " v" & $aComp[$WIC_COMP_VERSION] : "none err=" & @error)
	Local $hIcc = _WIC_Open($sMedia & "\iwic_icc.jpg")
	Local $bIcc = $hIcc ? _WIC_GetColorProfile($hIcc) : ""
	Check("_WIC_GetColorProfile (sRGB)", IsArray(0) = False And BinaryLen($bIcc) = 3144, BinaryLen($bIcc) & " bytes")
	If $hIcc Then _WIC_Close($hIcc)

	; ICC write: a TIFF keeps the profile (read back through the metadata tag)
	Local $sIccTif = $sMedia & "\iwic_icc_out.tif"
	FileDelete($sIccTif)
	Local $hIccSrc = _WIC_Open($sMedia & "\iwic_test.png")
	Local $hIccEnc = $hIccSrc ? _WIC_EncoderOpen($sIccTif) : 0
	Check("  ICC : encoder ouvert", $hIccEnc > 0, "h=" & $hIccEnc & " err=" & @error)
	Local $bIccW = $hIccEnc ? _WIC_EncoderWriteFrame($hIccEnc, $hIccSrc, 0, -1, $sMedia & "\sRGB.icm") : 0
	Check("  ICC : frame ecrite avec profil", $bIccW = 1, "ok=" & $bIccW & " err=" & @error & " ext=" & Hex(@extended))
	Local $bIccC = $hIccEnc ? _WIC_EncoderCommit($hIccEnc) : 0
	Check("  ICC : commit", $bIccC = 1, "ok=" & $bIccC & " err=" & @error)
	If $hIccSrc Then _WIC_Close($hIccSrc)
	Local $hIccBack = _WIC_Open($sIccTif)
	Local $bIcc2 = $hIccBack ? _WIC_GetColorProfile($hIccBack) : ""
	Check("_WIC_EncoderWriteFrame + ICC ecrit et relu", $bIccW = 1 And $bIccC = 1 And BinaryLen($bIcc2) = FileGetSize($sMedia & "\sRGB.icm"), $bIccW & "/" & $bIccC & " read=" & BinaryLen($bIcc2) & " attendu=" & FileGetSize($sMedia & "\sRGB.icm") & " err=" & @error)
	If $hIccBack Then _WIC_Close($hIccBack)

	; thumbnail / preview : present or cleanly absent, never a crash
	Local $hTb = _WIC_Open($sMedia & "\iwic_icc.jpg")
	If $hTb Then
		Local $hTh = _WIC_GetThumbnail($hTb)
		Local $eTh = @error
		Local $aThSize = $hTh ? _WIC_Size($hTh) : 0
		Check("_WIC_GetThumbnail (present ou NOTFOUND propre)", ($hTh > 0 And IsArray($aThSize)) Or $eTh = $WIC_ERR_NOTFOUND, $hTh ? "handle " & $hTh & " " & $aThSize[0] & "x" & $aThSize[1] : "err=" & $eTh)
		If $hTh Then _WIC_Close($hTh)
		Local $hFr = _WIC_Frame($hTb)
		Local $hTh2 = $hFr ? _WIC_GetThumbnail($hFr) : 0
		Local $eTh2 = @error
		Check("_WIC_GetThumbnail on a frame", $hTh2 > 0 Or $eTh2 = $WIC_ERR_NOTFOUND, $hTh2 ? "handle " & $hTh2 : "err=" & $eTh2)
		If $hTh2 Then _WIC_Close($hTh2)
		If $hFr Then _WIC_Close($hFr)
		Local $hPv = _WIC_GetPreview($hTb)
		Local $ePv = @error
		Check("_WIC_GetPreview (present ou NOTFOUND propre)", $hPv > 0 Or $ePv = $WIC_ERR_NOTFOUND, $hPv ? "handle " & $hPv : "err=" & $ePv)
		If $hPv Then _WIC_Close($hPv)
		_WIC_Close($hTb)
	EndIf
	; a PNG we wrote has neither thumbnail nor preview: NOTFOUND guaranteed
	Local $hPng = _WIC_Open($sMedia & "\iwic_test.png")
	If $hPng Then
		Local $hNone = _WIC_GetThumbnail($hPng)
		Local $eNone = @error
		Check("PNG without thumbnail : NOTFOUND", $hNone = 0 And $eNone = $WIC_ERR_NOTFOUND, "err=" & $eNone)
		Local $hNone2 = _WIC_GetPreview($hPng)
		Local $eNone2 = @error
		Check("PNG without preview : NOTFOUND", $hNone2 = 0 And $eNone2 = $WIC_ERR_NOTFOUND, "err=" & $eNone2)
		_WIC_Close($hPng)
	EndIf

	; encode to MEMORY then decode from memory : the loop closes without a file
	Local $hSrcMem = _WIC_Open($sMedia & "\iwic_test.png")
	If $hSrcMem Then
		Local $aSzMem = _WIC_Size($hSrcMem)
		Local $vBytes = 0
		Local $iEncBytes = _WIC_SaveToMemory($hSrcMem, "png", $vBytes)
		Check("_WIC_SaveToMemory (PNG)", $iEncBytes > 0 And BinaryLen($vBytes) = $iEncBytes, $iEncBytes & " bytes err=" & @error & " hr=" & Hex(@extended))
		If $iEncBytes > 0 Then
			Local $tEnc = DllStructCreate("byte[" & BinaryLen($vBytes) & "]")
			DllStructSetData($tEnc, 1, $vBytes)
			Local $hDecMem = _WIC_OpenFromMemory($tEnc)
			Local $aSz2 = $hDecMem ? _WIC_Size($hDecMem) : 0
			Check("  relu en memoire : meme taille", IsArray($aSz2) And $aSz2[0] = $aSzMem[0] And $aSz2[1] = $aSzMem[1], IsArray($aSz2) ? $aSz2[0] & "x" & $aSz2[1] : "none")
			If $hDecMem Then _WIC_Close($hDecMem)
		EndIf
		_WIC_Close($hSrcMem)
	EndIf

	; compare / histogram / one pixel
	Local $hCmpA = _WIC_Open($sMedia & "\iwic_test.png")
	Local $hCmpB = _WIC_Open($sMedia & "\iwic_test.png")
	Local $hCmpC = _WIC_Open($sMedia & "\iwic_icc.jpg")
	Check("_WIC_Compare : deux ouvertures identiques", _WIC_Compare($hCmpA, $hCmpB) = 1, "res=" & _WIC_Compare($hCmpA, $hCmpB))
	Check("_WIC_Compare : deux images differentes", _WIC_Compare($hCmpA, $hCmpC) = 0, "res=" & _WIC_Compare($hCmpA, $hCmpC))
	If $hCmpB Then _WIC_Close($hCmpB)
	If $hCmpC Then _WIC_Close($hCmpC)
	Local $aHist = _WIC_Histogram($hCmpA)
	Local $aSzH = _WIC_Size($hCmpA)
	Local $iSumR = 0
	If IsArray($aHist) Then
		For $k = 0 To 255
			$iSumR += $aHist[0][$k]
		Next
	EndIf
	Check("_WIC_Histogram : somme = nombre de pixels", IsArray($aHist) And $iSumR = $aSzH[0] * $aSzH[1], $iSumR & " / " & ($aSzH[0] * $aSzH[1]))
	; a solid red 2x2 bitmap built from raw BGRA bytes
	Local $tSolid = DllStructCreate("byte[16]")
	For $k = 0 To 3
		DllStructSetData($tSolid, 1, 0, $k * 4 + 1)     ; B
		DllStructSetData($tSolid, 1, 0, $k * 4 + 2)     ; G
		DllStructSetData($tSolid, 1, 255, $k * 4 + 3)   ; R
		DllStructSetData($tSolid, 1, 255, $k * 4 + 4)   ; A
	Next
	Local $hSolid = _WIC_FromMemory($tSolid, 2, 2, "BGRA32")
	Local $iPix = $hSolid ? _WIC_GetPixel($hSolid, 1, 1) : 0
	Check("_WIC_GetPixel : rouge opaque partout", $iPix = -65536, "pixel=" & Hex($iPix, 8))
	Local $iOut = $hSolid ? _WIC_GetPixel($hSolid, 9, 9) : 0
	Local $eOut = @error
	Check("_WIC_GetPixel : hors image -> erreur", $iOut = -1 And $eOut = $WIC_ERR_ARG, "err=" & $eOut)
	If $hSolid Then _WIC_Close($hSolid)
	If $hCmpA Then _WIC_Close($hCmpA)

	; encoder quality through _WIC_Save : q90 must be larger than q20
	Local $hQSrc = _WIC_Open($sMedia & "\iwic_test.png")
	If $hQSrc Then
		Local $sQ20 = $sMedia & "\iwic_save_q20.jpg", $sQ90 = $sMedia & "\iwic_save_q90.jpg"
		FileDelete($sQ20)
		FileDelete($sQ90)
		Local $bQ20 = _WIC_Save($hQSrc, $sQ20, 0, 20)
		Local $bQ90 = _WIC_Save($hQSrc, $sQ90, 0, 90)
		Local $iS20 = FileGetSize($sQ20), $iS90 = FileGetSize($sQ90)
		Check("_WIC_Save qualite : q90 > q20", $bQ20 = 1 And $bQ90 = 1 And $iS90 > $iS20, $iS20 & " vs " & $iS90 & " octets")
		Local $hQBack = _WIC_Open($sQ90)
		Check("  le JPEG q90 se relit", $hQBack > 0, $hQBack ? "ok" : "err=" & @error)
		If $hQBack Then _WIC_Close($hQBack)
		_WIC_Close($hQSrc)
	EndIf

	; lock writes persist only on a WRITABLE bitmap (CacheOnLoad)
	Local $hWL = _WIC_Open($sMedia & "\iwic_test.png")
	If $hWL Then
		Local $hConvWL = _WIC_Convert($hWL, "BGRA32")
		Local $hRO = _WIC_ToBitmap($hConvWL)        ; NoCache: the lock is a staging copy
		Local $hRW = _WIC_ToBitmap($hConvWL, True)  ; CacheOnLoad: real pixels
		Local $aL1 = _WIC_Lock($hRO)
		DllStructSetData(DllStructCreate("dword", $aL1[$WIC_LOCK_PTR]), 1, 0xFFFF0000)
		_WIC_Unlock($hRO)
		Local $aL2 = _WIC_Lock($hRW)
		DllStructSetData(DllStructCreate("dword", $aL2[$WIC_LOCK_PTR]), 1, 0xFFFF0000)
		_WIC_Unlock($hRW)
		Check("Lock NoCache : ecriture NON conservee", _WIC_GetPixel($hRO, 0, 0) <> -65536, Hex(_WIC_GetPixel($hRO, 0, 0), 8))
		Check("Lock bitmap inscriptible : ecriture conservee", _WIC_GetPixel($hRW, 0, 0) = -65536, Hex(_WIC_GetPixel($hRW, 0, 0), 8))
		_WIC_Close($hRO)
		_WIC_Close($hRW)
		_WIC_Close($hConvWL)
		_WIC_Close($hWL)
	EndIf

	; set pixel (writable bitmap) and HBITMAP interop with GDI
	Local $hW2 = _WIC_FromMemory($tSolid, 2, 2, "BGRA32")
	Local $hBw = _WIC_ToBitmap($hW2, True)
	Local $bSet = _WIC_SetPixel($hBw, 0, 0, 0xFF00FF00) ; opaque green, ARGB
	Local $iRead = _WIC_GetPixel($hBw, 0, 0)
	Check("_WIC_SetPixel", $bSet = 1 And $iRead = 0xFF00FF00, Hex($iRead, 8))
	Local $hHb = _WIC_ToHBITMAP($hBw)
	Local $aDc = DllCall("user32.dll", "handle", "GetDC", "hwnd", 0)
	Local $aMem = DllCall("gdi32.dll", "handle", "CreateCompatibleDC", "handle", $aDc[0])
	Local $aOld = DllCall("gdi32.dll", "handle", "SelectObject", "handle", $aMem[0], "handle", $hHb)
	Local $aCol = DllCall("gdi32.dll", "dword", "GetPixel", "handle", $aMem[0], "int", 0, "int", 0)
	DllCall("gdi32.dll", "handle", "SelectObject", "handle", $aMem[0], "handle", $aOld[0])
	DllCall("gdi32.dll", "bool", "DeleteDC", "handle", $aMem[0])
	DllCall("user32.dll", "int", "ReleaseDC", "hwnd", 0, "handle", $aDc[0])
	DllCall("gdi32.dll", "bool", "DeleteObject", "handle", $hHb)
	; COLORREF = 0x00BBGGRR : green (0,255,0) reads 0x0000FF00
	Check("_WIC_ToHBITMAP : pixel relu par GDI", $hHb <> 0 And $aCol[0] = 0x0000FF00, "COLORREF=0x" & Hex($aCol[0], 8))
	_WIC_Close($hBw)
	_WIC_Close($hW2)

; 13. multi-frame encoder (0.4.0)
Local $hMultiSrc = _WIC_Open($sMedia & "\iwic_test.png")
Local $hMultiFrame = $hMultiSrc ? _WIC_Frame($hMultiSrc) : 0
Local $sMulti = $sMedia & "\iwic_multi.tif"
FileDelete($sMulti)
Local $hEnc = $hMultiFrame ? _WIC_EncoderOpen($sMulti) : 0
Check("_WIC_EncoderOpen", $hEnc > 0, "handle=" & $hEnc & " err=" & @error)
Local $bF1 = $hEnc ? _WIC_EncoderWriteFrame($hEnc, $hMultiFrame) : 0
Local $bF2 = $hEnc ? _WIC_EncoderWriteFrame($hEnc, $hMultiFrame) : 0
Check("_WIC_EncoderWriteFrame twice", $bF1 = 1 And $bF2 = 1, $bF1 & "/" & $bF2 & " err=" & @error)
Local $bCommit = $hEnc ? _WIC_EncoderCommit($hEnc) : 0
Check("_WIC_EncoderCommit", $bCommit = 1, "ok=" & $bCommit & " err=" & @error)
Local $hMulti = _WIC_Open($sMulti)
Local $aMultiInfo = $hMulti ? _WIC_Info($hMulti) : 0
Check("  multi-frame TIFF has 2 frames", IsArray($aMultiInfo) And $aMultiInfo[$WIC_INFO_FRAMES] = 2, IsArray($aMultiInfo) ? "frames=" & $aMultiInfo[$WIC_INFO_FRAMES] : "none")
If $hMulti Then
	Local $hSecond = _WIC_Frame($hMulti, 1)
	Local $aSecond = $hSecond ? _WIC_Size($hSecond) : 0
	Check("  frame 1 readable", IsArray($aSecond) And $aSecond[0] = 64, IsArray($aSecond) ? $aSecond[0] & "x" & $aSecond[1] : "none")
	Local $hGifEnc = _WIC_EncoderOpen($sMedia & "\iwic_anim.gif")
	Local $bG1 = $hGifEnc ? _WIC_EncoderWriteFrame($hGifEnc, $hMultiFrame) : 0
	Local $bG2 = $hGifEnc ? _WIC_EncoderWriteFrame($hGifEnc, $hMultiFrame) : 0
	Local $bGifCommit = $hGifEnc ? _WIC_EncoderCommit($hGifEnc) : 0
	Local $hAnim = _WIC_Open($sMedia & "\iwic_anim.gif")
	Local $aAnim = $hAnim ? _WIC_Info($hAnim) : 0
	Check("  animated GIF has 2 frames", $bG1 = 1 And $bG2 = 1 And $bGifCommit = 1 And IsArray($aAnim) And $aAnim[$WIC_INFO_FRAMES] = 2, IsArray($aAnim) ? "frames=" & $aAnim[$WIC_INFO_FRAMES] & " " & $aAnim[$WIC_INFO_FORMAT_NAME] : "none")
	; encoder quality: a high quality JPEG is larger
	Local $sQ20 = $sMedia & "\iwic_q20.jpg", $sQ90 = $sMedia & "\iwic_q90.jpg"
	Local $hEq1 = _WIC_EncoderOpen($sQ20)
	Local $bQ1 = $hEq1 ? _WIC_EncoderWriteFrame($hEq1, $hMultiFrame, 0, 20) : 0
	Local $bQC1 = $hEq1 ? _WIC_EncoderCommit($hEq1) : 0
	Local $hEq2 = _WIC_EncoderOpen($sQ90)
	Local $bQ2 = $hEq2 ? _WIC_EncoderWriteFrame($hEq2, $hMultiFrame, 0, 90) : 0
	Local $bQC2 = $hEq2 ? _WIC_EncoderCommit($hEq2) : 0
	Check("encoder quality q90 > q20", $bQ1 = 1 And $bQC1 = 1 And $bQ2 = 1 And $bQC2 = 1 And FileGetSize($sQ90) > FileGetSize($sQ20), FileGetSize($sQ20) & " -> " & FileGetSize($sQ90) & " bytes")
	If $hAnim Then _WIC_Close($hAnim)
	Local $bSaveFrame = _WIC_SaveFrame($hMulti, $sMedia & "\iwic_frame1.png", 1)
	Local $hSavedFrame = $bSaveFrame ? _WIC_Open($sMedia & "\iwic_frame1.png") : 0
	Local $aSavedFrame = $hSavedFrame ? _WIC_Size($hSavedFrame) : 0
	Check("_WIC_SaveFrame(index 1)", IsArray($aSavedFrame) And $aSavedFrame[0] = 64 And $aSavedFrame[1] = 48, IsArray($aSavedFrame) ? $aSavedFrame[0] & "x" & $aSavedFrame[1] : "none err=" & @error)
	If $hSavedFrame Then _WIC_Close($hSavedFrame)
	If $hSecond Then _WIC_Close($hSecond)
	_WIC_Close($hMulti)
EndIf
If $hMultiFrame Then _WIC_Close($hMultiFrame)
If $hMultiSrc Then _WIC_Close($hMultiSrc)

; 14. icon interop (0.4.0)
Local $hIcon = DllCall("user32.dll", "handle", "LoadIconW", "ptr", 0, "ptr", 32512)
Local $hWicIcon = _WIC_FromHICON($hIcon[0])
Local $aIconSize = $hWicIcon ? _WIC_Size($hWicIcon) : 0
Check("_WIC_FromHICON", IsArray($aIconSize) And $aIconSize[0] > 0, IsArray($aIconSize) ? $aIconSize[0] & "x" & $aIconSize[1] : "none err=" & @error)
If $hWicIcon Then _WIC_Close($hWicIcon)

; 16. GDI bitmap interop (0.4.0)
Local $hDc = DllCall("user32.dll", "handle", "GetDC", "hwnd", 0)
Local $hGdi = DllCall("gdi32.dll", "handle", "CreateCompatibleBitmap", "handle", $hDc[0], "int", 64, "int", 48)
Local $hWicGdi = _WIC_FromHBITMAP($hGdi[0])
Local $aGdiSize = $hWicGdi ? _WIC_Size($hWicGdi) : 0
Check("_WIC_FromHBITMAP", IsArray($aGdiSize) And $aGdiSize[0] = 64 And $aGdiSize[1] = 48, IsArray($aGdiSize) ? $aGdiSize[0] & "x" & $aGdiSize[1] : "none err=" & @error)
DllCall("gdi32.dll", "bool", "DeleteObject", "handle", $hGdi[0])
DllCall("user32.dll", "int", "ReleaseDC", "hwnd", 0, "handle", $hDc[0])
If $hWicGdi Then _WIC_Close($hWicGdi)

; 17. component enumeration and raw pointer (0.7.0)
Local $aDec = _WIC_EnumComponents($WIC_COMPONENT_DECODER)
Local $bDecOk = IsArray($aDec) And $aDec[0] > 0
Local $iDecType = 0, $iDecName = 0, $bPng = False
If $bDecOk Then
	For $k = 1 To $aDec[0]
		Local $aOne = $aDec[$k]
		If $aOne[$WIC_COMP_TYPE] = $WIC_COMPONENT_DECODER Then $iDecType += 1
		If $aOne[$WIC_COMP_CLSID] <> "" And $aOne[$WIC_COMP_FRIENDLY_NAME] <> "" Then $iDecName += 1
		If StringInStr($aOne[$WIC_COMP_FRIENDLY_NAME], "PNG") Then $bPng = True
	Next
EndIf
Check("_WIC_EnumComponents decodeurs", $bDecOk And $iDecType = $aDec[0] And $iDecName = $aDec[0], IsArray($aDec) ? $aDec[0] & " decodeurs, " & $iDecName & " nommes" : "err=" & @error)
Check("  un decodeur PNG est liste", $bPng, "")
Local $aEnc = _WIC_EnumComponents($WIC_COMPONENT_ENCODER)
Local $bEncOk = IsArray($aEnc) And $aEnc[0] > 0
If $bEncOk Then
	Local $aEncOne = $aEnc[1]
	$bEncOk = ($aEncOne[$WIC_COMP_TYPE] = $WIC_COMPONENT_ENCODER)
EndIf
Check("_WIC_EnumComponents encodeurs", $bEncOk, IsArray($aEnc) ? $aEnc[0] & " encodeurs" : "err=" & @error)
Local $aAll = _WIC_EnumComponents()
Check("_WIC_EnumComponents tous > decodeurs", IsArray($aAll) And IsArray($aDec) And $aAll[0] > $aDec[0], IsArray($aAll) ? $aAll[0] & " composants" : "err=" & @error)
Local $aBad = _WIC_EnumComponents(0)
Check("_WIC_EnumComponents type 0 refuse", $aBad = "" And @error = $WIC_ERR_ARG, "err=" & @error)
Local $aBad2 = _WIC_EnumComponents(64)
Check("_WIC_EnumComponents type inconnu refuse", $aBad2 = "" And @error = $WIC_ERR_ARG, "err=" & @error)
Local $pBmp = _WIC_Ptr($hBmp)
Check("_WIC_Ptr rend un pointeur", $pBmp <> 0, "0x" & Hex($pBmp, 8))
Local $pDead = _WIC_Ptr(999999)
Check("_WIC_Ptr handle inconnu refuse", $pDead = 0 And @error = $WIC_ERR_HANDLE, "err=" & @error)

; 16. close everything, twice
Global $cBmp = _WIC_Close($hBmp)
Global $cBmp2 = _WIC_Close($hBmp)
Check("_WIC_Close idempotent", $cBmp = 1 And $cBmp2 = 0, "1st=" & $cBmp & " 2nd=" & $cBmp2)
_WIC_Close($hScale)
_WIC_Close($hCrop)
_WIC_Close($hRot)
_WIC_Close($hFlip)

Global $bShut = _WIC_Shutdown()
Check("_WIC_Shutdown", $bShut = 1, "ok=" & $bShut)

Trace("")
Trace("=== SUMMARY: " & $iPass & " PASS / " & $iFail & " FAIL on " & $iCount & " checks ===")
Exit $iFail
