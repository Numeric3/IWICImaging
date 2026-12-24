#AutoIt3Wrapper_Au3Check_Parameters=-d -w 1 -w 2 -w 3 -w 4 -w 5 -w 6
; #INDEX# =======================================================================================================================
; Title .........: IWICImaging UDF
; AutoIt Version : 3.3.16+
; Language .......: English (ASCII code, English comments)
; Version ........: 0.7.0
; Modified .......: 2026-12-24
; Description ...: Read, transform and write images with the Windows Imaging Component (WIC), in pure AutoIt.
;                  Every call goes through the COM vtables of windowscodecs.dll with DllCallAddress: no
;                  ObjCreate, no SDK, no binary to ship, nothing to register. Only DLLs already present in
;                  Windows are used (windowscodecs, ole32, kernel32).
; Author ........: Numeric1
; Link ..........: https://www.autoitscript.com/forum/
; License .......: MIT, Copyright (c) 2026 Numeric1. Keep this header and the LICENSE file in any copy or
;                  redistribution. Interface identifiers and vtable layout follow the Microsoft Windows SDK
;                  headers (wincodec.h); no Microsoft code is reproduced here.
; ===============================================================================================================================
; FUNCTION INDEX (alphabetical inside each group; the full header of each one is in the file)
;   Lifetime and diagnostics
;     _WIC_ErrorText($hr)                                          : readable name of an HRESULT
;     _WIC_LastError()                                             : last signed HRESULT
;     _WIC_LastErrorText()                                         : last error on one readable line
;     _WIC_Ptr($h)                                                 : raw COM pointer behind a handle (interop)
;     _WIC_Shutdown()                                              : releases the factory and COM (idempotent)
;     _WIC_Startup()                                               : initializes COM and WIC (nested calls allowed)
;     _WIC_Version()                                               : the version, "major.minor.build"
;   Decoding
;     _WIC_Close($h)                                               : closes a handle (idempotent)
;     _WIC_Frame($h[, $index])                                     : frame of a decoder as a new handle
;     _WIC_GetPreview($h)                                         : embedded preview as a source
;     _WIC_GetThumbnail($h)                                       : embedded thumbnail as a source
;     _WIC_Info($h)                                                : [kind, frames, container, W, H, format, name]
;     _WIC_ComponentInfo($guid)                                   : codec name, author and version
;     _WIC_EnumComponents([$types])                                : installed codecs, formats, metadata handlers
;     _WIC_EncoderOpen($file)                                      : multi-frame encoder handle
;     _WIC_EncoderWriteFrame($hEnc, $hSource[, $metadata])         : appends one frame
;     _WIC_EncoderCommit($hEnc)                                    : closes the file
;     _WIC_Open($file)                                             : decoder handle for an image file
;     _WIC_OpenFromMemory($tBuffer)                                : decoder handle on image bytes
;     _WIC_PixelFormat($h)                                         : short name of the pixel format
;     _WIC_Size($h)                                                : [width, height]
;   Transformations
;     _WIC_Convert($h[, $format])                                  : format converter (default BGRA32)
;     _WIC_Crop($h, $x, $y, $w, $h)                                 : rectangle clipper
;     _WIC_Rotate($h[, $mode])                                      : flip / rotate
;     _WIC_Scale($h, $w, $h[, $mode])                               : scaler
;   Pixels
;     _WIC_CopyPixels($h, $tBuffer)                                 : bytes copied
;     _WIC_FromHBITMAP($hBitmap[, $hPalette])                        : bitmap from a GDI bitmap
;     _WIC_ToHBITMAP($h)                                          : GDI bitmap for a GUI, no temp file
;     _WIC_SetPixel($h, $x, $y, $iArgb)                             : writes one pixel
;     _WIC_FromHICON($hIcon)                                       : bitmap from an icon
;     _WIC_FromMemory($tBuffer, $w, $h[, $format])                  : bitmap from raw pixels
;     _WIC_Lock($h)                                                : [data pointer, stride, size, W, H]
;     _WIC_ToBitmap($h[, $bWritable])                              : IWICBitmap from any source
;     _WIC_Unlock($h)                                              : releases the lock
;   Metadata and palette
;     _WIC_GetColorProfile($h)                                    : embedded ICC profile bytes
;     _WIC_GetMetadata($h[, $query])                               : one metadata value, or the names
;     _WIC_ExportPixels($h[, $format])                              : pixels in a DllStruct
;     _WIC_GetPixel($h, $x, $y)                                     : one pixel as ARGB
;     _WIC_Histogram($h)                                          : [3][256] R, G, B counts
;     _WIC_Compare($h1, $h2)                                       : 1 identical pixels, 0 different
;     _WIC_GetResolution($h)                                      : [dpi X, dpi Y]
;     _WIC_SetResolution($h, $dpiX, $dpiY)                          : resolution of a bitmap
;     _WIC_GetPalette($h)                                          : colours of the source palette
;     _WIC_SetPalette($h, $aColors)                                : palette of a bitmap
;   Encoding
;     _WIC_Save($h, $file[, $metadata, $quality])                  : BMP, PNG, JPEG, GIF or TIFF by extension
;     _WIC_SaveToMemory($h, $format, ByRef $vBytes)                : the same, into memory bytes
;     _WIC_SaveFrame($h, $file[, $index])                          : saves one frame of a multi-frame file
; ===============================================================================================================================

#include-once

; #CONSTANTS# ===================================================================================================================
; -------------------------------------------------------------------------------------------------------------------------------
; Version
; -------------------------------------------------------------------------------------------------------------------------------
Global Const $WIC_VER_MAJOR = 0
Global Const $WIC_VER_MINOR = 7
Global Const $WIC_VER_BUILD = 0

; -------------------------------------------------------------------------------------------------------------------------------
; SINGLE error model returned through @error. @extended carries the raw HRESULT when there is one, 0 otherwise.
; -------------------------------------------------------------------------------------------------------------------------------
Global Const $WIC_ERR_NONE = 0
Global Const $WIC_ERR_HANDLE = 1 ; unknown, closed or wrong-kind handle
Global Const $WIC_ERR_ARG = 2 ; invalid argument for THIS call
Global Const $WIC_ERR_DLL = 3 ; the DLL or export is missing on the system (DllCall @error 1)
Global Const $WIC_ERR_CALL = 4 ; DllCall/DllCallAddress could not be done
Global Const $WIC_ERR_HRESULT = 5 ; COM returned a failure HRESULT: see @extended
Global Const $WIC_ERR_NOTFOUND = 6 ; requested file, frame or attribute is absent
Global Const $WIC_ERR_FORMAT = 7 ; format refused or incompatible
Global Const $WIC_ERR_FILE = 8 ; disk read/write impossible
Global Const $WIC_ERR_FULL = 10 ; handle table full
Global Const $WIC_ERR_STATE = 11 ; object not in the state that allows the call
Global Const $WIC_ERR_THREAD = 12 ; the handle belongs to another thread
Global Const $WIC_ERR_NOT_SUPPORTED = 13 ; the system does not provide this service

; -------------------------------------------------------------------------------------------------------------------------------
; GUIDs. Stored as 32 hexadecimal digits; the usual {8-4-4-4-12} text is accepted by the public functions too.
; -------------------------------------------------------------------------------------------------------------------------------
Global Const $sCLSID_WICImagingFactory = "CACAF26293704615A13B9F5539DA4C0A" ; {cacaf262-9370-4615-a13b-9f5539da4c0a}
Global Const $sIID_IWICImagingFactory = "EC5EC8A9C39543149C7754D7A935FF70" ; {ec5ec8a9-c395-4314-9c77-54d7a935ff70}
Global Const $WIC_IID_COMPONENT_INFO = "23BC3F0A698B4357886BF24D50671334" ; {23bc3f0a-698b-4357-886b-f24d50671334}

; Pixel formats
Global Const $WIC_FMT_INDEXED1 = "6FDDC3244E034BFEB1853D77768DC901"
Global Const $WIC_FMT_INDEXED8 = "6FDDC3244E034BFEB1853D77768DC904"
Global Const $WIC_FMT_BLACKWHITE = "6FDDC3244E034BFEB1853D77768DC905"
Global Const $WIC_FMT_GRAY16 = "6FDDC3244E034BFEB1853D77768DC90B"
Global Const $WIC_FMT_BGR24 = "6FDDC3244E034BFEB1853D77768DC90C"
Global Const $WIC_FMT_BGR32 = "6FDDC3244E034BFEB1853D77768DC90E"
Global Const $WIC_FMT_BGRA32 = "6FDDC3244E034BFEB1853D77768DC90F"
Global Const $WIC_FMT_PBGRA32 = "6FDDC3244E034BFEB1853D77768DC910"
Global Const $WIC_FMT_GRAY32FLOAT = "6FDDC3244E034BFEB1853D77768DC911"
Global Const $WIC_FMT_RGB48 = "6FDDC3244E034BFEB1853D77768DC915"
Global Const $WIC_FMT_RGBA64 = "6FDDC3244E034BFEB1853D77768DC916"
Global Const $WIC_FMT_RGBA128FLOAT = "6FDDC3244E034BFEB1853D77768DC919"
Global Const $WIC_FMT_RGBA32 = "F5C7AD2D6A8D43DDA7A8A29935261AE9"

; Container formats
Global Const $WIC_CONTAINER_BMP = "0AF1D87EFCFE4188BDEBA7906471CBE3"
Global Const $WIC_CONTAINER_PNG = "1B7CFAF4713F473CBBCD6137425FAEAF"
Global Const $WIC_CONTAINER_JPEG = "19E4A5AA56624FC5A0C01758028E1057"
Global Const $WIC_CONTAINER_GIF = "1F8A56017D4D4CBD9C821BC8D4EEB9A5"
Global Const $WIC_CONTAINER_TIFF = "163BCC30E2E94F0B961DA3E9FDB788A3"

; -------------------------------------------------------------------------------------------------------------------------------
; Vtable slots, read method by method from wincodec.h (QueryInterface = 0, AddRef = 1, Release = 2)
; -------------------------------------------------------------------------------------------------------------------------------
; IWICImagingFactory
Global Const $F_CreateDecoderFromFilename = 3
Global Const $F_CreateDecoderFromStream = 4
Global Const $F_CreateComponentInfo = 6
Global Const $F_CreateEncoder = 8
Global Const $F_CreatePalette = 9
Global Const $F_CreateFormatConverter = 10
Global Const $F_CreateColorContext = 15
Global Const $F_CreateBitmapScaler = 11
Global Const $F_CreateBitmapClipper = 12
Global Const $F_CreateBitmapFlipRotator = 13
Global Const $F_CreateStream = 14
Global Const $F_CreateBitmapFromSource = 18
Global Const $F_CreateBitmapFromSourceRect = 19
Global Const $F_CreateBitmapFromHBITMAP = 21
Global Const $F_CreateBitmapFromHICON = 22
Global Const $F_CreateBitmapFromMemory = 20
Global Const $F_CreateComponentEnumerator = 23
; IWICBitmapSource
Global Const $S_GetSize = 3
Global Const $S_GetPixelFormat = 4
Global Const $S_GetResolution = 5
Global Const $S_CopyPalette = 6
Global Const $S_CopyPixels = 7
; IWICBitmap : IWICBitmapSource + Lock
Global Const $B_Lock = 8
; IWICBitmapLock
Global Const $L_GetSize = 3
Global Const $L_GetStride = 4
Global Const $L_GetDataPointer = 5
; IWICBitmapDecoder
Global Const $D_GetContainerFormat = 5
Global Const $D_GetFrameCount = 12
Global Const $D_GetFrame = 13
; IWICFormatConverter
Global Const $C_Initialize = 8
; IWICBitmapScaler / Clipper / FlipRotator share the same Initialize slot
Global Const $T_Initialize = 8
; IWICStream
Global Const $ST_InitializeFromFilename = 15
Global Const $ST_InitializeFromMemory = 16
; IWICBitmapEncoder
Global Const $E_Initialize = 3
Global Const $E_CreateNewFrame = 10
Global Const $E_Commit = 11
; IWICBitmapFrameEncode
Global Const $FE_Initialize = 3
Global Const $FE_SetSize = 4
Global Const $FE_SetPixelFormat = 6
Global Const $FE_WriteSource = 11
Global Const $FE_Commit = 12
Global Const $FE_GetMetadataQueryWriter = 13
; IPropertyBag2 (encoder options)
Global Const $PB2_Read = 3
Global Const $PB2_Write = 4
; IWICMetadataQueryReader / IWICMetadataQueryWriter
Global Const $MDQR_GetMetadataByName = 5
Global Const $MDQR_GetEnumerator = 6
Global Const $MDQW_SetMetadataByName = 7
Global Const $MDQW_RemoveMetadataByName = 8
; IEnumString
Global Const $IENUM_Next = 3
; IWICPalette
Global Const $PAL_InitializeCustom = 4
Global Const $PAL_GetColorCount = 8
Global Const $PAL_GetColors = 9
; IWICComponentInfo
Global Const $CI_GetComponentType = 3
Global Const $CI_GetCLSID = 4
Global Const $CI_GetAuthor = 6
Global Const $CI_GetVersion = 8
Global Const $CI_GetSpecVersion = 9
Global Const $CI_GetFriendlyName = 10

; -------------------------------------------------------------------------------------------------------------------------------
; Handle table: 64 simultaneous objects
; -------------------------------------------------------------------------------------------------------------------------------
Global Const $WIC_MAX_HANDLES = 64
Global Const $WIC_KIND_NONE = 0
Global Const $WIC_KIND_DECODER = 1
Global Const $WIC_KIND_FRAME = 2
Global Const $WIC_KIND_SOURCE = 3 ; converter, scaler, clipper, flip rotator
Global Const $WIC_KIND_BITMAP = 4
Global Const $WIC_KIND_ENCODER = 5

Global Const $WIC_H_OBJECT = 0 ; IUnknown* of the object
Global Const $WIC_H_KIND = 1
Global Const $WIC_H_GENERATION = 2
Global Const $WIC_H_THREAD = 3
Global Const $WIC_H_LOCK = 4 ; IWICBitmapLock* kept while locked
Global Const $WIC_H_LOCK_PTR = 5
Global Const $WIC_H_LOCK_STRIDE = 6
Global Const $WIC_H_LOCK_SIZE = 7
Global Const $WIC_H_FILE = 8
Global Const $WIC_H_STREAM = 9 ; secondary object kept alive with the main one (memory stream of a decoder)
Global Const $WIC_H_TEMP = 10 ; temporary file of an open encoder
Global Const $WIC_H_COLS = 11

; Component types for _WIC_EnumComponents (WICComponentType bit flags)
Global Const $WIC_COMPONENT_DECODER = 1
Global Const $WIC_COMPONENT_ENCODER = 2
Global Const $WIC_COMPONENT_FORMAT_CONVERTER = 4
Global Const $WIC_COMPONENT_METADATA_READER = 8
Global Const $WIC_COMPONENT_METADATA_WRITER = 16
Global Const $WIC_COMPONENT_PIXEL_FORMAT = 32
Global Const $WIC_COMPONENT_ALL = 63

; Columns returned by _WIC_ComponentInfo
Global Const $WIC_COMP_TYPE = 0 ; WICComponentType value (1 decoder, 2 encoder, 3 pixel format...)
Global Const $WIC_COMP_CLSID = 1 ; CLSID text
Global Const $WIC_COMP_AUTHOR = 2
Global Const $WIC_COMP_VERSION = 3 ; component version
Global Const $WIC_COMP_SPEC_VERSION = 4 ; specification version
Global Const $WIC_COMP_FRIENDLY_NAME = 5
Global Const $WIC_COMP_COLS = 6

; Columns returned by _WIC_Info
Global Const $WIC_INFO_KIND = 0 ; "Decoder", "Frame", "Source", "Bitmap"
Global Const $WIC_INFO_FRAMES = 1 ; frame count of a decoder, 1 otherwise
Global Const $WIC_INFO_CONTAINER = 2 ; container GUID text for a decoder, "" otherwise
Global Const $WIC_INFO_WIDTH = 3
Global Const $WIC_INFO_HEIGHT = 4
Global Const $WIC_INFO_FORMAT = 5 ; pixel format GUID text
Global Const $WIC_INFO_FORMAT_NAME = 6 ; short name, "BGRA32"...
Global Const $WIC_INFO_COLS = 7

; Columns returned by _WIC_ExportPixels
Global Const $WIC_EXPORT_BUFFER = 0 ; DllStruct holding the pixels
Global Const $WIC_EXPORT_BYTES = 1 ; bytes written
Global Const $WIC_EXPORT_STRIDE = 2
Global Const $WIC_EXPORT_WIDTH = 3
Global Const $WIC_EXPORT_HEIGHT = 4
Global Const $WIC_EXPORT_COLS = 5

; Columns returned by _WIC_Lock
Global Const $WIC_LOCK_PTR = 0
Global Const $WIC_LOCK_STRIDE = 1
Global Const $WIC_LOCK_SIZE = 2
Global Const $WIC_LOCK_WIDTH = 3
Global Const $WIC_LOCK_HEIGHT = 4
Global Const $WIC_LOCK_COLS = 5

; HRESULTs used by the library
Global Const $WIC_HR_S_OK = 0x00000000
Global Const $WIC_HR_S_FALSE = 0x00000001
Global Const $WIC_HR_E_FAIL = 0x80004005
Global Const $WIC_HR_E_INVALIDARG = 0x80070057
Global Const $WIC_HR_E_OUTOFMEMORY = 0x8007000E
Global Const $WIC_HR_E_NOTIMPL = 0x80004001
Global Const $WIC_HR_E_ACCESSDENIED = 0x80070005
Global Const $WIC_HR_RPC_E_CHANGED_MODE = 0x80010106
Global Const $WIC_HR_WINCODEC_ERR_UNKNOWNIMAGEFORMAT = 0x88982F07
Global Const $WIC_HR_WINCODEC_ERR_WRONGSTATE = 0x88982F04
Global Const $WIC_HR_WINCODEC_ERR_PROPERTYNOTFOUND = 0x88982F40
Global Const $WIC_HR_WINCODEC_ERR_COMPONENTNOTFOUND = 0x88982F50
Global Const $WIC_HR_WINCODEC_ERR_BADIMAGE = 0x88982F60
Global Const $WIC_HR_WINCODEC_ERR_BADHEADER = 0x88982F61
Global Const $WIC_HR_WINCODEC_ERR_FRAMEMISSING = 0x88982F62
Global Const $WIC_HR_WINCODEC_ERR_UNSUPPORTEDPIXELFORMAT = 0x88982F80
Global Const $WIC_HR_WINCODEC_ERR_INSUFFICIENTBUFFER = 0x88982F8C
Global Const $WIC_HR_WINCODEC_ERR_UNSUPPORTEDOPERATION = 0x88982F81
Global Const $WIC_HR_WINCODEC_ERR_ALREADYLOCKED = 0x88982F0D

; Transform modes for _WIC_Rotate
Global Const $WIC_ROTATE_0 = 0
Global Const $WIC_ROTATE_90 = 1
Global Const $WIC_ROTATE_180 = 2
Global Const $WIC_ROTATE_270 = 3
Global Const $WIC_FLIP_HORIZONTAL = 8
Global Const $WIC_FLIP_VERTICAL = 16

; Interpolation modes for _WIC_Scale
Global Const $WIC_INTERPOLATE_NEAREST = 0
Global Const $WIC_INTERPOLATE_LINEAR = 1
Global Const $WIC_INTERPOLATE_CUBIC = 2
Global Const $WIC_INTERPOLATE_FANT = 3

; Cache option of the encoders
Global Const $WIC_ENCODER_NO_CACHE = 2

; #VARIABLES# ===================================================================================================================
Global $aWIC_Handle[$WIC_MAX_HANDLES + 1][$WIC_H_COLS]
Global $iWIC_LastHR = 0
Global $iWIC_StartupRef = 0
Global $iWIC_StartupThread = 0
Global $bWIC_ComInit = False
Global $bWIC_AtExitSet = False
Global $pWIC_Factory = 0
Global $iWIC_LastGeneration = 0
Global $iWIC_ResolveError = $WIC_ERR_HANDLE
Global $iWIC_OpenCount = 0

; =================================================================================================================================
; Public API - lifetime and diagnostics
; =================================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Startup
; Description ...: Initializes COM for the process. Nested calls: every successful _WIC_Startup must be followed by one
;                  _WIC_Shutdown.
; Syntax ........: _WIC_Startup()
; Parameters ....: none
; Return values .: Success: 1.
;                  Failure: 0, with @error set to $WIC_ERR_CALL / $WIC_ERR_HRESULT, @extended = DllCall code or HRESULT.
; Author ........: Numeric1
; Remarks .......: COM is initialized as STA (CoInitializeEx). If it is already initialized as MTA,
;                  RPC_E_CHANGED_MODE is tolerated (WIC works) and the library will not uninitialize what it did
;                  not initialize.
; Related .......: _WIC_Shutdown
; ===============================================================================================================================
Func _WIC_Startup()
	If $iWIC_StartupRef > 0 Then
		If $iWIC_StartupThread <> __WIC_CurrentThreadId() Then Return SetError($WIC_ERR_THREAD, 0, 0)
		$iWIC_StartupRef += 1
		Return SetError($WIC_ERR_NONE, 0, 1)
	EndIf
	If Not $bWIC_AtExitSet Then
		OnAutoItExitRegister("__WIC_AtExit")
		$bWIC_AtExitSet = True
	EndIf
	Local $r = DllCall("ole32.dll", "long:stdcall", "CoInitializeEx", "ptr", 0, "dword", 2) ; COINIT_APARTMENTTHREADED
	Local $e = @error
	If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
	Local $hr = __WIC_HR($r)
	If $hr = $WIC_HR_S_OK Or $hr = $WIC_HR_S_FALSE Then
		$bWIC_ComInit = True
	ElseIf $hr = $WIC_HR_RPC_E_CHANGED_MODE Then
		$bWIC_ComInit = False
	Else
		$iWIC_LastHR = $hr
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	$iWIC_StartupRef = 1
	$iWIC_StartupThread = __WIC_CurrentThreadId()
	Return SetError($WIC_ERR_NONE, 0, 1)
EndFunc   ;==>_WIC_Startup

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Shutdown
; Description ...: Closes every handle still open, releases the WIC factory and COM.
; Syntax ........: _WIC_Shutdown()
; Parameters ....: none
; Return values .: Success: 1 (idempotent).
; Author ........: Numeric1
; Remarks .......: Refcounted: as long as one _WIC_Startup is not balanced, the call only decrements. On the last call
;                  the factory and the handles are released, then CoUninitialize is called if the library
;                  initialized COM.
; Related .......: _WIC_Startup, _WIC_Close
; ===============================================================================================================================
Func _WIC_Shutdown()
	If $iWIC_StartupRef > 0 And $iWIC_StartupThread <> __WIC_CurrentThreadId() Then Return SetError($WIC_ERR_THREAD, 0, 0)
	If $iWIC_StartupRef > 1 Then
		$iWIC_StartupRef -= 1
		Return SetError($WIC_ERR_NONE, 0, 1)
	EndIf
	If $iWIC_StartupRef = 0 And Not $bWIC_ComInit Then Return SetError($WIC_ERR_NONE, 0, 1)
	For $i = 1 To $WIC_MAX_HANDLES
		If $aWIC_Handle[$i][$WIC_H_KIND] <> $WIC_KIND_NONE Then _WIC_Close(__WIC_HandleForSlot($i))
	Next
	If $pWIC_Factory Then
		__WIC_Release($pWIC_Factory)
		$pWIC_Factory = 0
	EndIf
	$iWIC_StartupRef = 0
	$iWIC_StartupThread = 0
	If $bWIC_ComInit Then
		DllCall("ole32.dll", "none", "CoUninitialize")
		$bWIC_ComInit = False
	EndIf
	Return SetError($WIC_ERR_NONE, 0, 1)
EndFunc   ;==>_WIC_Shutdown

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Version
; Description ...: Library version as "major.minor.build".
; Syntax ........: _WIC_Version()
; Parameters ....: none
; Return values .: Success: "0.1.0".
; Author ........: Numeric1
; Related .......: _WIC_Startup
; ===============================================================================================================================
Func _WIC_Version()
	Return $WIC_VER_MAJOR & "." & $WIC_VER_MINOR & "." & $WIC_VER_BUILD
EndFunc   ;==>_WIC_Version

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_LastError
; Description ...: Last raw (signed) HRESULT seen by the library.
; Syntax ........: _WIC_LastError()
; Parameters ....: none
; Return values .: Success: the last signed HRESULT (0 = S_OK).
; Author ........: Numeric1
; Related .......: _WIC_LastErrorText, _WIC_ErrorText
; ===============================================================================================================================
Func _WIC_LastError()
	Return $iWIC_LastHR
EndFunc   ;==>_WIC_LastError

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_LastErrorText
; Description ...: Last HRESULT on one readable line: "0x88982F50 WINCODEC_ERR_COMPONENTNOTFOUND : ...".
; Syntax ........: _WIC_LastErrorText()
; Parameters ....: none
; Return values .: Success: the text, "" when the last HRESULT is 0.
; Author ........: Numeric1
; Related .......: _WIC_LastError, _WIC_ErrorText
; ===============================================================================================================================
Func _WIC_LastErrorText()
	If $iWIC_LastHR = 0 Then Return ""
	Return __WIC_Hex($iWIC_LastHR) & " " & _WIC_ErrorText($iWIC_LastHR)
EndFunc   ;==>_WIC_LastErrorText

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_ErrorText
; Description ...: Names an HRESULT the library knows how to explain.
; Syntax ........: _WIC_ErrorText($hr)
; Parameters ....: $hr - HRESULT, signed or unsigned.
; Return values .: Success: "NAME : explanation", or "0xXXXXXXXX" for an unknown code.
; Author ........: Numeric1
; Related .......: _WIC_LastErrorText
; ===============================================================================================================================
Func _WIC_ErrorText($hr)
	Switch __WIC_HR($hr)
		Case $WIC_HR_S_OK
			Return "S_OK"
		Case $WIC_HR_S_FALSE
			Return "S_FALSE"
		Case $WIC_HR_E_FAIL
			Return "E_FAIL : the call failed without a more specific code"
		Case $WIC_HR_E_INVALIDARG
			Return "E_INVALIDARG : one argument was refused"
		Case $WIC_HR_E_OUTOFMEMORY
			Return "E_OUTOFMEMORY"
		Case $WIC_HR_E_NOTIMPL
			Return "E_NOTIMPL : this component does not implement the method"
		Case $WIC_HR_E_ACCESSDENIED
			Return "E_ACCESSDENIED : access to the file or device is denied"
		Case $WIC_HR_WINCODEC_ERR_UNKNOWNIMAGEFORMAT
			Return "WINCODEC_ERR_UNKNOWNIMAGEFORMAT"
		Case $WIC_HR_WINCODEC_ERR_WRONGSTATE
			Return "WINCODEC_ERR_WRONGSTATE"
		Case $WIC_HR_WINCODEC_ERR_PROPERTYNOTFOUND
			Return "WINCODEC_ERR_PROPERTYNOTFOUND"
		Case $WIC_HR_WINCODEC_ERR_COMPONENTNOTFOUND
			Return "WINCODEC_ERR_COMPONENTNOTFOUND : no codec for this file"
		Case $WIC_HR_WINCODEC_ERR_BADIMAGE
			Return "WINCODEC_ERR_BADIMAGE : the image data is corrupt"
		Case $WIC_HR_WINCODEC_ERR_BADHEADER
			Return "WINCODEC_ERR_BADHEADER : the file header is not valid"
		Case $WIC_HR_WINCODEC_ERR_FRAMEMISSING
			Return "WINCODEC_ERR_FRAMEMISSING : the requested frame does not exist"
		Case $WIC_HR_WINCODEC_ERR_UNSUPPORTEDPIXELFORMAT
			Return "WINCODEC_ERR_UNSUPPORTEDPIXELFORMAT : the codec does not accept this pixel format"
		Case $WIC_HR_WINCODEC_ERR_UNSUPPORTEDOPERATION
			Return "WINCODEC_ERR_UNSUPPORTEDOPERATION"
		Case $WIC_HR_WINCODEC_ERR_ALREADYLOCKED
			Return "WINCODEC_ERR_ALREADYLOCKED"
		Case Else
			Return __WIC_Hex(__WIC_HR($hr))
	EndSwitch
EndFunc   ;==>_WIC_ErrorText

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Ptr
; Description ...: Raw COM pointer behind a handle, for interop with another UDF (for example Direct2D).
; Syntax ........: _WIC_Ptr($h)
; Parameters ....: $h - Any IWICImaging handle.
; Return values .: Success: the interface pointer. Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD.
; Author ........: Numeric1
; Remarks .......: The pointer is valid only while the handle lives. A decoder handle is an IWICBitmapDecoder,
;                  not an IWICBitmapSource: take a frame or call _WIC_Convert first when a source is expected.
; Related .......: _WIC_Convert, _WIC_Frame
; ===============================================================================================================================
Func _WIC_Ptr($h)
	Local $i = __WIC_Lookup($h)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	Return $aWIC_Handle[$i][$WIC_H_OBJECT]
EndFunc   ;==>_WIC_Ptr

; =================================================================================================================================
; Public API - decoding
; =================================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Open
; Description ...: Opens an image file and returns a decoder handle.
; Syntax ........: _WIC_Open($file)
; Parameters ....: $file - Local image file (BMP, PNG, JPEG, GIF, TIFF, ICO... whatever codecs are installed).
; Return values .: Success: handle 1..N.
;                  Failure: 0, with @error set to $WIC_ERR_ARG / $WIC_ERR_NOTFOUND / $WIC_ERR_FORMAT (no codec or
;                  corrupt image) / $WIC_ERR_CALL / $WIC_ERR_HRESULT, @extended = raw HRESULT.
; Author ........: Numeric1
; Remarks .......: _WIC_Startup must have been called. The handle is an IWICBitmapDecoder: use _WIC_Info for its
;                  streams and _WIC_Frame to get a frame.
; Related .......: _WIC_Info, _WIC_Frame, _WIC_Close
; ===============================================================================================================================
Func _WIC_Open($sFile)
	If Not IsString($sFile) Or $sFile = "" Then Return SetError($WIC_ERR_ARG, 0, 0)
	If Not FileExists($sFile) Then Return SetError($WIC_ERR_NOTFOUND, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, 0)
	Local $tDec = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateDecoderFromFilename), "ptr", $pFactory, _
			"wstr", $sFile, "ptr", 0, "dword", 0x80000000, "dword", 0, "ptr", DllStructGetPtr($tDec)) ; GENERIC_READ
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
	Local $pDecoder = DllStructGetData($tDec, 1)
	If $hr <> 0 Or $pDecoder = 0 Then
		If $hr = $WIC_HR_WINCODEC_ERR_COMPONENTNOTFOUND Or $hr = $WIC_HR_WINCODEC_ERR_BADIMAGE Or _
				$hr = $WIC_HR_WINCODEC_ERR_BADHEADER Or $hr = $WIC_HR_WINCODEC_ERR_UNKNOWNIMAGEFORMAT Then
			Return SetError($WIC_ERR_FORMAT, $hr, 0)
		EndIf
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	Local $h = __WIC_Attach($pDecoder, $WIC_KIND_DECODER, $sFile)
	Return SetError(@error, 0, $h)
EndFunc   ;==>_WIC_Open

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_ExportPixels
; Description ...: Converts a handle to a pixel format and copies its pixels into a new DllStruct.
; Syntax ........: _WIC_ExportPixels($h[, $format = "BGRA32"])
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
;                  $format - Target pixel format (same names as _WIC_Convert).
; Return values .: Success: array indexable by $WIC_EXPORT_*: [DllStruct buffer, bytes, stride, width, height].
;                  Failure: "", with @error set to the error of _WIC_Convert / _WIC_CopyPixels.
; Author ........: Numeric1
; Remarks .......: One call for the usual "give me the pixels" job. The stride is width * bytes per
;                  pixel, with no padding.
; Related .......: _WIC_Convert, _WIC_CopyPixels, _WIC_Lock
; ===============================================================================================================================
Func _WIC_ExportPixels($h, $sFormat = "BGRA32")
	Local $hConv = _WIC_Convert($h, $sFormat)
	If $hConv = 0 Then Return SetError(@error, @extended, "")
	Local $aSize = _WIC_Size($hConv)
	Local $aInfo = _WIC_Info($hConv)
	If Not IsArray($aSize) Or Not IsArray($aInfo) Then
		Local $e = @error, $x = @extended
		_WIC_Close($hConv)
		Return SetError($e, $x, "")
	EndIf
	Local $iStride = __WIC_Stride($aSize[0], $aInfo[$WIC_INFO_FORMAT])
	If $iStride <= 0 Then
		_WIC_Close($hConv)
		Return SetError($WIC_ERR_FORMAT, 0, "")
	EndIf
	Local $tBuffer = DllStructCreate("byte[" & ($iStride * $aSize[1]) & "]")
	Local $iBytes = _WIC_CopyPixels($hConv, $tBuffer)
	Local $eCopy = @error, $xCopy = @extended
	_WIC_Close($hConv)
	If $iBytes = 0 Then Return SetError($eCopy, $xCopy, "")
	Local $a[$WIC_EXPORT_COLS] = [$tBuffer, $iBytes, $iStride, $aSize[0], $aSize[1]]
	Return SetError($WIC_ERR_NONE, 0, $a)
EndFunc   ;==>_WIC_ExportPixels

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_GetResolution
; Description ...: Resolution of a source in dots per inch (IWICBitmapSource::GetResolution).
; Syntax ........: _WIC_GetResolution($h)
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
; Return values .: Success: array [dpi X, dpi Y] (as doubles).
;                  Failure: "", with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: GetResolution takes TWO separate output pointers (double*, double*), like GetSize.
; Related .......: _WIC_SetResolution, _WIC_Info
; ===============================================================================================================================
Func _WIC_GetResolution($h)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, "")
	Local $tX = DllStructCreate("double"), $tY = DllStructCreate("double")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pSource, $S_GetResolution), "ptr", $pSource, _
			"ptr", DllStructGetPtr($tX), "ptr", DllStructGetPtr($tY))
	Local $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $bRelease Then __WIC_Release($pSource)
	If @error Or $hr <> 0 Then Return SetError(@error ? $WIC_ERR_CALL : $WIC_ERR_HRESULT, $hr, "")
	Local $a[2] = [DllStructGetData($tX, 1), DllStructGetData($tY, 1)]
	Return SetError($WIC_ERR_NONE, 0, $a)
EndFunc   ;==>_WIC_GetResolution

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_SetResolution
; Description ...: Sets the resolution of a BITMAP handle (IWICBitmap::SetResolution).
; Syntax ........: _WIC_SetResolution($h, $dpiX, $dpiY)
; Parameters ....: $h - Bitmap handle from _WIC_FromMemory / _WIC_ToBitmap.
;                  $dpiX, $dpiY - Resolution in dots per inch, > 0.
; Return values .: Success: 1.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_ARG / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Related .......: _WIC_GetResolution
; ===============================================================================================================================
Func _WIC_SetResolution($h, $dpiX, $dpiY)
	$dpiX = Number($dpiX)
	$dpiY = Number($dpiY)
	If $dpiX <= 0 Or $dpiY <= 0 Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $i = __WIC_Lookup($h, $WIC_KIND_BITMAP)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($aWIC_Handle[$i][$WIC_H_OBJECT], 10), _
			"ptr", $aWIC_Handle[$i][$WIC_H_OBJECT], "double", $dpiX, "double", $dpiY)
	Local $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If @error Or $hr <> 0 Then Return SetError(@error ? $WIC_ERR_CALL : $WIC_ERR_HRESULT, $hr, 0)
	Return SetError($WIC_ERR_NONE, 0, 1)
EndFunc   ;==>_WIC_SetResolution

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_OpenFromMemory
; Description ...: Opens image bytes held in a DllStruct (PNG, JPEG, BMP... in memory) as a decoder handle.
; Syntax ........: _WIC_OpenFromMemory($tBuffer)
; Parameters ....: $tBuffer - DllStruct containing the whole image file (byte[...]).
; Return values .: Success: decoder handle, used exactly like the one from _WIC_Open.
;                  Failure: 0, with @error set to $WIC_ERR_ARG / $WIC_ERR_FORMAT (no codec or corrupt data) /
;                  $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The stream reads the struct directly: keep $tBuffer alive until the handle is closed
;                  (a global or a caller-owned variable, not a temporary).
; Related .......: _WIC_Open, _WIC_Frame, _WIC_Close
; ===============================================================================================================================
Func _WIC_OpenFromMemory($tBuffer)
	Local $iSize = DllStructGetSize($tBuffer)
	If $iSize <= 0 Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, 0)
	Local $tStream = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateStream), "ptr", $pFactory, "ptr", DllStructGetPtr($tStream))
	Local $hr = __WIC_HR($r)
	Local $pStream = DllStructGetData($tStream, 1)
	If @error Or $hr <> 0 Or $pStream = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pStream, $ST_InitializeFromMemory), "ptr", $pStream, _
			"ptr", DllStructGetPtr($tBuffer), "dword", $iSize)
	$hr = __WIC_HR($r)
	If @error Or $hr <> 0 Then
		__WIC_Release($pStream)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	Local $tDec = DllStructCreate("ptr")
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateDecoderFromStream), "ptr", $pFactory, _
			"ptr", $pStream, "ptr", 0, "dword", 0, "ptr", DllStructGetPtr($tDec))
	$hr = __WIC_HR($r)
	If @error Or $hr <> 0 Or DllStructGetData($tDec, 1) = 0 Then
		__WIC_Release($pStream)
		Return SetError($WIC_ERR_FORMAT, $hr, 0)
	EndIf
	Local $h = __WIC_Attach(DllStructGetData($tDec, 1), $WIC_KIND_DECODER, "<memory>")
	If @error Then
		__WIC_Release($pStream)
		Return SetError(@error, 0, 0)
	EndIf
	Local $iSlot = __WIC_Lookup($h, $WIC_KIND_DECODER)
	$aWIC_Handle[$iSlot][$WIC_H_STREAM] = $pStream
	Return SetError($WIC_ERR_NONE, 0, $h)
EndFunc   ;==>_WIC_OpenFromMemory

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_ComponentInfo
; Description ...: Information about a WIC component (codec, pixel format, metadata handler) from its CLSID.
; Syntax ........: _WIC_ComponentInfo($guid)
; Parameters ....: $guid - Component CLSID, canonical "{...}" text or 32 hexadecimal digits (for example the
;                  PNG encoder {27949969-876A-41D7-9447-568F6A35A4DC}).
; Return values .: Success: array indexable by $WIC_COMP_*: [type, CLSID text, author, version, spec version,
;                  friendly name].
;                  Failure: "", with @error set to $WIC_ERR_ARG / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The friendly name is what Windows shows in its codec lists ("PNG Encoder"). Version and
;                  specification version are text ("1.0.0.0"), not numbers.
; Related .......: _WIC_Version, _WIC_Info
; ===============================================================================================================================
Func _WIC_ComponentInfo($sGuid)
	Local $sKey = __WIC_GuidKey($sGuid)
	If $sKey = "" Then Return SetError($WIC_ERR_ARG, 0, "")
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, "")
	Local $tCls = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tCls, $sKey)
	Local $tInfo = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateComponentInfo), "ptr", $pFactory, _
			"ptr", DllStructGetPtr($tCls), "ptr", DllStructGetPtr($tInfo))
	Local $hr = __WIC_HR($r)
	Local $pInfo = DllStructGetData($tInfo, 1)
	If @error Or $hr <> 0 Or $pInfo = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, "")
	Local $aOut = __WIC_ComponentInfoFromPtr($pInfo)
	__WIC_Release($pInfo)
	Return SetError($WIC_ERR_NONE, 0, $aOut)
EndFunc   ;==>_WIC_ComponentInfo

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_EnumComponents
; Description ...: Lists the WIC components installed on the system (decoders, encoders, pixel formats, metadata handlers...).
; Syntax ........: _WIC_EnumComponents([$iTypes = $WIC_COMPONENT_ALL])
; Parameters ....: $iTypes - Bit mask of $WIC_COMPONENT_DECODER, _ENCODER, _FORMAT_CONVERTER, _METADATA_READER,
;                  _METADATA_WRITER, _PIXEL_FORMAT, or $WIC_COMPONENT_ALL (default).
; Return values .: Success: array [n + 1] with [0] = n and, after it, one array indexable by $WIC_COMP_* per component
;                  (same layout as _WIC_ComponentInfo).
;                  Failure: "", with @error set to $WIC_ERR_ARG / $WIC_ERR_STATE / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The factory returns an IEnumUnknown: each element is queried for IWICComponentInfo before its
;                  fields are read. The order is the one Windows reports; it is not sorted.
; Related .......: _WIC_ComponentInfo, _WIC_Startup
; ===============================================================================================================================
Func _WIC_EnumComponents($iTypes = $WIC_COMPONENT_ALL)
	If Not IsInt($iTypes) Or $iTypes <= 0 Or BitAND($iTypes, BitNOT($WIC_COMPONENT_ALL)) <> 0 Then Return SetError($WIC_ERR_ARG, 0, "")
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, "")
	Local $tEnum = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateComponentEnumerator), "ptr", $pFactory, _
			"dword", $iTypes, "dword", 0, "ptr", DllStructGetPtr($tEnum))
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	Local $pEnum = DllStructGetData($tEnum, 1)
	If $e Then Return SetError($WIC_ERR_CALL, $e, "")
	If $hr <> 0 Or $pEnum = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, "")
	Local $tIID = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tIID, $WIC_IID_COMPONENT_INFO)
	Local $aOut[1] = [0], $n = 0
	While 1
		Local $tItem = DllStructCreate("ptr"), $tFetched = DllStructCreate("dword")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pEnum, $IENUM_Next), "ptr", $pEnum, "dword", 1, _
				"ptr", DllStructGetPtr($tItem), "ptr", DllStructGetPtr($tFetched))
		If @error Or __WIC_HR($r) <> 0 Or DllStructGetData($tFetched, 1) = 0 Then ExitLoop
		Local $pItem = DllStructGetData($tItem, 1)
		If $pItem = 0 Then ExitLoop
		Local $tInfo = DllStructCreate("ptr")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pItem, 0), "ptr", $pItem, "ptr", DllStructGetPtr($tIID), _
				"ptr", DllStructGetPtr($tInfo))
		Local $pInfo = DllStructGetData($tInfo, 1)
		If __WIC_HR($r) = 0 And $pInfo <> 0 Then
			$n += 1
			ReDim $aOut[$n + 1]
			$aOut[$n] = __WIC_ComponentInfoFromPtr($pInfo)
			__WIC_Release($pInfo)
		EndIf
		__WIC_Release($pItem)
	WEnd
	__WIC_Release($pEnum)
	$aOut[0] = $n
	Return SetError($WIC_ERR_NONE, 0, $aOut)
EndFunc   ;==>_WIC_EnumComponents




; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Info
; Description ...: Structure of an image handle: kind, frame count, container, size and pixel format.
; Syntax ........: _WIC_Info($h)
; Parameters ....: $h - Handle from _WIC_Open, _WIC_Frame or any transformation.
; Return values .: Success: array indexable by $WIC_INFO_*: [kind, frames, container GUID text, width, height,
;                  format GUID text, format short name].
;                  Failure: "", with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Related .......: _WIC_Size, _WIC_PixelFormat
; ===============================================================================================================================
Func _WIC_Info($h)
	Local $i = __WIC_Lookup($h)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, "")
	Local $aOut[$WIC_INFO_COLS]
	$aOut[$WIC_INFO_KIND] = __WIC_KindName($aWIC_Handle[$i][$WIC_H_KIND])
	$aOut[$WIC_INFO_FRAMES] = 1
	$aOut[$WIC_INFO_CONTAINER] = ""
	Local $pObject = $aWIC_Handle[$i][$WIC_H_OBJECT]
	If $aWIC_Handle[$i][$WIC_H_KIND] = $WIC_KIND_DECODER Then
		Local $tCount = DllStructCreate("dword")
		Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pObject, $D_GetFrameCount), "ptr", $pObject, "ptr", DllStructGetPtr($tCount))
		$iWIC_LastHR = __WIC_HR($r)
		If $iWIC_LastHR = 0 Then $aOut[$WIC_INFO_FRAMES] = DllStructGetData($tCount, 1)
		Local $tCG = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pObject, $D_GetContainerFormat), "ptr", $pObject, "ptr", DllStructGetPtr($tCG))
		$iWIC_LastHR = __WIC_HR($r)
		If $iWIC_LastHR = 0 Then $aOut[$WIC_INFO_CONTAINER] = __WIC_GuidText(DllStructGetPtr($tCG))
		Local $tFrame = DllStructCreate("ptr")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pObject, $D_GetFrame), "ptr", $pObject, "dword", 0, "ptr", DllStructGetPtr($tFrame))
		$iWIC_LastHR = __WIC_HR($r)
		If $iWIC_LastHR = 0 And DllStructGetData($tFrame, 1) <> 0 Then
			__WIC_ReadSourceInfo(DllStructGetData($tFrame, 1), $aOut)
			__WIC_Release(DllStructGetData($tFrame, 1))
		EndIf
	Else
		__WIC_ReadSourceInfo($pObject, $aOut)
	EndIf
	Return SetError($WIC_ERR_NONE, 0, $aOut)
EndFunc   ;==>_WIC_Info

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Frame
; Description ...: Returns one frame of a decoder as a new handle.
; Syntax ........: _WIC_Frame($h[, $index = 0])
; Parameters ....: $h - Decoder handle from _WIC_Open.
;                  $index - 0-based frame index (GIF and TIFF can have several).
; Return values .: Success: frame handle.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_NOTFOUND / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Related .......: _WIC_Open, _WIC_Info
; ===============================================================================================================================
Func _WIC_Frame($h, $iIndex = 0)
	Local $i = __WIC_Lookup($h, $WIC_KIND_DECODER)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	Local $tFrame = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($aWIC_Handle[$i][$WIC_H_OBJECT], $D_GetFrame), _
			"ptr", $aWIC_Handle[$i][$WIC_H_OBJECT], "dword", Int($iIndex), "ptr", DllStructGetPtr($tFrame))
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
	If $hr <> 0 Or DllStructGetData($tFrame, 1) = 0 Then Return SetError($WIC_ERR_NOTFOUND, $hr, 0)
	Local $hOut = __WIC_Attach(DllStructGetData($tFrame, 1), $WIC_KIND_FRAME, $aWIC_Handle[$i][$WIC_H_FILE])
	Return SetError(@error, 0, $hOut)
EndFunc   ;==>_WIC_Frame

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_GetThumbnail
; Description ...: Embedded thumbnail of a decoder (slot 9) or of a frame (slot 10).
; Syntax ........: _WIC_GetThumbnail($h)
; Parameters ....: $h - Decoder or frame handle.
; Return values .: Success: a SOURCE handle (usable with _WIC_Size, _WIC_Save...).
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD /
;                  $WIC_ERR_NOTFOUND (no thumbnail in the file) / $WIC_ERR_CALL.
; Author ........: Numeric1
; Remarks .......: Many files simply have none: $WIC_ERR_NOTFOUND is the normal answer.
; Related .......: _WIC_GetPreview, _WIC_Frame
; ===============================================================================================================================
Func _WIC_GetThumbnail($h)
	Local $i = __WIC_Lookup($h)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	; only a decoder (slot 9) or a frame (slot 10) HAS a GetThumbnail: calling the
	; slot on any other kind would jump into an unrelated vtable entry (crash)
	Local $iKind = $aWIC_Handle[$i][$WIC_H_KIND], $iSlot = -1
	If $iKind = $WIC_KIND_DECODER Then
		$iSlot = 9 ; IWICBitmapDecoder::GetThumbnail
	ElseIf $iKind = $WIC_KIND_FRAME Then
		$iSlot = 10 ; IWICBitmapFrameDecode::GetThumbnail
	Else
		Return SetError($WIC_ERR_NOT_SUPPORTED, 0, 0)
	EndIf
	Local $tObj = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($aWIC_Handle[$i][$WIC_H_OBJECT], $iSlot), _
			"ptr", $aWIC_Handle[$i][$WIC_H_OBJECT], "ptr", DllStructGetPtr($tObj))
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
	If $hr <> 0 Or DllStructGetData($tObj, 1) = 0 Then Return SetError($WIC_ERR_NOTFOUND, $hr, 0)
	Local $hOut = __WIC_Attach(DllStructGetData($tObj, 1), $WIC_KIND_SOURCE, $aWIC_Handle[$i][$WIC_H_FILE])
	Return SetError(@error, 0, $hOut)
EndFunc   ;==>_WIC_GetThumbnail

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_GetPreview
; Description ...: Embedded preview of a decoder (slot 8).
; Syntax ........: _WIC_GetPreview($h)
; Parameters ....: $h - Decoder handle.
; Return values .: Success: a SOURCE handle.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD /
;                  $WIC_ERR_NOTFOUND (no preview) / $WIC_ERR_CALL / $WIC_ERR_NOT_SUPPORTED.
; Author ........: Numeric1
; Remarks .......: Only decoders expose a preview, not frames.
; Related .......: _WIC_GetThumbnail
; ===============================================================================================================================
Func _WIC_GetPreview($h)
	Local $i = __WIC_Lookup($h, $WIC_KIND_DECODER)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	Local $tObj = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($aWIC_Handle[$i][$WIC_H_OBJECT], 8), _
			"ptr", $aWIC_Handle[$i][$WIC_H_OBJECT], "ptr", DllStructGetPtr($tObj))
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
	If $hr <> 0 Or DllStructGetData($tObj, 1) = 0 Then Return SetError($WIC_ERR_NOTFOUND, $hr, 0)
	Local $hOut = __WIC_Attach(DllStructGetData($tObj, 1), $WIC_KIND_SOURCE, $aWIC_Handle[$i][$WIC_H_FILE])
	Return SetError(@error, 0, $hOut)
EndFunc   ;==>_WIC_GetPreview

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_SaveToMemory
; Description ...: Encodes a handle into image bytes in memory instead of a file
;                  (IWICStream over a DllStruct buffer).
; Syntax ........: _WIC_SaveToMemory($h, $sFormat, ByRef $vBytes)
; Parameters ....: $h       - Frame, decoder, source or bitmap handle.
;                  $sFormat - Container extension: "png", "jpg", "bmp", "gif", "tif".
;                  $vBytes  - Receives the encoded image (binary).
; Return values .: Success: the number of bytes encoded.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_FORMAT /
;                  $WIC_ERR_HRESULT / $WIC_ERR_FULL (nothing written).
; Author ........: Numeric1
; Remarks .......: Counterpart of _WIC_OpenFromMemory: the output can be decoded
;                  again by passing it to that function (round trip without disk).
;                  The working buffer is sized from the source (width * height * 4
;                  + 1 MB), enough for the lossless containers.
; Related .......: _WIC_OpenFromMemory, _WIC_Save
; ===============================================================================================================================
Func _WIC_SaveToMemory($h, $sFormat, ByRef $vBytes)
	$vBytes = Binary("")
	Local $sExt = StringLower($sFormat)
	If StringLeft($sExt, 1) <> "." Then $sExt = "." & $sExt
	Local $sContainer = __WIC_ContainerFor($sExt)
	If $sContainer = "" Then Return SetError($WIC_ERR_FORMAT, 0, 0)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError(@error, 0, 0)
	EndIf
	; buffer sized from the source: raw RGBA plus a margin
	Local $tW = DllStructCreate("dword"), $tH = DllStructCreate("dword")
	DllCallAddress("long:stdcall", __WIC_Slot($pSource, 3), "ptr", $pSource, "ptr", DllStructGetPtr($tW), "ptr", DllStructGetPtr($tH))
	Local $iCap = DllStructGetData($tW, 1) * DllStructGetData($tH, 1) * 4 + 1048576
	Local $tBuf = DllStructCreate("byte[" & $iCap & "]")
	Local $tContainer = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tContainer, $sContainer)
	Local $tEnc = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateEncoder), "ptr", $pFactory, _
			"ptr", DllStructGetPtr($tContainer), "ptr", 0, "ptr", DllStructGetPtr($tEnc))
	Local $hr = __WIC_HR($r), $pEnc = DllStructGetData($tEnc, 1)
	Local $tStream = DllStructCreate("ptr"), $pStream = 0
	If $hr = 0 And $pEnc <> 0 Then
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateStream), "ptr", $pFactory, "ptr", DllStructGetPtr($tStream))
		$hr = __WIC_HR($r)
		$pStream = DllStructGetData($tStream, 1)
	EndIf
	If $hr = 0 And $pStream <> 0 Then
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pStream, $ST_InitializeFromMemory), "ptr", $pStream, _
				"ptr", DllStructGetPtr($tBuf), "dword", $iCap)
		$hr = __WIC_HR($r)
	EndIf
	If $hr = 0 Then
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pEnc, $E_Initialize), "ptr", $pEnc, "ptr", $pStream, "dword", $WIC_ENCODER_NO_CACHE)
		$hr = __WIC_HR($r)
	EndIf
	Local $pFrame = 0
	If $hr = 0 Then
		Local $tFrame = DllStructCreate("ptr"), $tBag = DllStructCreate("ptr")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pEnc, $E_CreateNewFrame), "ptr", $pEnc, _
				"ptr", DllStructGetPtr($tFrame), "ptr", DllStructGetPtr($tBag))
		$hr = __WIC_HR($r)
		$pFrame = DllStructGetData($tFrame, 1)
		Local $pBag = DllStructGetData($tBag, 1)
		If $hr = 0 And $pFrame <> 0 Then
			$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_Initialize), "ptr", $pFrame, "ptr", $pBag)
			$hr = __WIC_HR($r)
		EndIf
		If $pBag Then __WIC_Release($pBag)
	EndIf
	If $hr = 0 Then $hr = __WIC_FrameWrite($pFrame, $pSource, 0, $sExt)
	If $pFrame Then __WIC_Release($pFrame)
	If $hr = 0 Then
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pEnc, $E_Commit), "ptr", $pEnc)
		$hr = __WIC_HR($r)
	EndIf
	Local $iSize = 0
	If $hr = 0 Then
		; bytes written = CURRENT position (IStream::Seek, slot 5): seeking to the
		; end would return the whole buffer capacity, not what was written
		Local $tPos = DllStructCreate("uint64")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pStream, 5), "ptr", $pStream, "int64", 0, "dword", 1, _
				"ptr", DllStructGetPtr($tPos))
		If __WIC_HR($r) = 0 Then $iSize = DllStructGetData($tPos, 1)
	EndIf
	If $pStream Then __WIC_Release($pStream)
	If $pEnc Then __WIC_Release($pEnc)
	If $bRelease Then __WIC_Release($pSource)
	If $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	If $iSize <= 0 Then Return SetError($WIC_ERR_FULL, 0, 0)
	$vBytes = BinaryMid(DllStructGetData($tBuf, 1), 1, $iSize)
	Return $iSize
EndFunc   ;==>_WIC_SaveToMemory

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Compare
; Description ...: Compares the pixels of two images (both converted to BGRA32 first).
; Syntax ........: _WIC_Compare($h1, $h2)
; Parameters ....: $h1, $h2 - Any source handles.
; Return values .: 1 when the pixels are identical, 0 when they differ (or the sizes differ),
;                  -1 with @error set when a handle cannot be read.
; Author ........: Numeric1
; Remarks .......: One binary comparison: the full bytes are compared at once.
; ===============================================================================================================================
Func _WIC_Compare($h1, $h2)
	Local $a1 = _WIC_ExportPixels($h1)
	If Not IsArray($a1) Then Return SetError(@error, @extended, -1)
	Local $a2 = _WIC_ExportPixels($h2)
	If Not IsArray($a2) Then Return SetError(@error, @extended, -1)
	If $a1[$WIC_EXPORT_BYTES] <> $a2[$WIC_EXPORT_BYTES] Then Return 0
	If $a1[$WIC_EXPORT_WIDTH] <> $a2[$WIC_EXPORT_WIDTH] Or $a1[$WIC_EXPORT_HEIGHT] <> $a2[$WIC_EXPORT_HEIGHT] Then Return 0
	Local $b1 = DllStructGetData($a1[$WIC_EXPORT_BUFFER], 1), $b2 = DllStructGetData($a2[$WIC_EXPORT_BUFFER], 1)
	; compare by chunks: binary data contains NULs, a chunked compare stays exact and readable
	For $ofs = 1 To $a1[$WIC_EXPORT_BYTES] Step 65536
		If BinaryMid($b1, $ofs, 65536) <> BinaryMid($b2, $ofs, 65536) Then Return 0
	Next
	Return 1
EndFunc   ;==>_WIC_Compare

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Histogram
; Description ...: Per-channel histogram of an image (converted to BGRA32).
; Syntax ........: _WIC_Histogram($h)
; Parameters ....: $h - Any source handle.
; Return values .: Success: array [3][256] - rows R, G, B, and the count of each value.
;                  Failure: 0 with @error from the conversion.
; Author ........: Numeric1
; Remarks .......: The sum of each row is the number of pixels.
; ===============================================================================================================================
Func _WIC_Histogram($h)
	Local $a = _WIC_ExportPixels($h)
	If Not IsArray($a) Then Return SetError(@error, @extended, 0)
	Local $aOut[3][256]
	For $k = 0 To 255
		$aOut[0][$k] = 0
		$aOut[1][$k] = 0
		$aOut[2][$k] = 0
	Next
	Local $tB = DllStructCreate("byte[" & $a[$WIC_EXPORT_BYTES] & "]", DllStructGetPtr($a[$WIC_EXPORT_BUFFER]))
	For $i = 1 To $a[$WIC_EXPORT_BYTES] Step 4
		$aOut[2][DllStructGetData($tB, 1, $i)] += 1     ; B
		$aOut[1][DllStructGetData($tB, 1, $i + 1)] += 1 ; G
		$aOut[0][DllStructGetData($tB, 1, $i + 2)] += 1 ; R
	Next
	Return $aOut
EndFunc   ;==>_WIC_Histogram

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_GetPixel
; Description ...: One pixel as an ARGB integer (0xAARRGGBB, signed like GDI+).
; Syntax ........: _WIC_GetPixel($h, $iX, $iY)
; Parameters ....: $h - Any source handle.
;                  $iX, $iY - Coordinates.
; Return values .: Success: the ARGB value.
;                  Failure: -1 with @error = $WIC_ERR_ARG (outside the image) or the export error.
; Author ........: Numeric1
; Remarks .......: The image is converted to BGRA32 (row stride = width * 4 for 32 bits).
; ===============================================================================================================================
Func _WIC_SetPixel($h, $iX, $iY, $iArgb)
	; needs a WRITABLE bitmap (from _WIC_ToBitmap($h, True)): the lock only keeps
	; the writes on a CacheOnLoad bitmap (measured)
	Local $aSize = _WIC_Size($h)
	If Not IsArray($aSize) Then Return SetError(@error, @extended, 0)
	If $iX < 0 Or $iY < 0 Or $iX >= $aSize[0] Or $iY >= $aSize[1] Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $aLock = _WIC_Lock($h)
	If Not IsArray($aLock) Then Return SetError(@error, @extended, 0)
	Local $iIdx = $iY * Int($aLock[$WIC_LOCK_STRIDE] / 4) + $iX + 1
	Local $tPix = DllStructCreate("dword[" & Int($aLock[$WIC_LOCK_SIZE] / 4) & "]", $aLock[$WIC_LOCK_PTR])
	DllStructSetData($tPix, 1, $iArgb, $iIdx)
	$tPix = 0 ; invalid after the unlock
	_WIC_Unlock($h)
	Return 1
EndFunc   ;==>_WIC_SetPixel

Func _WIC_ToHBITMAP($h)
	; GDI bitmap (32-bit top-down DIB) holding the BGRA32 pixels: a picture
	; control can show it directly, no temporary file
	Local $hConv = _WIC_Convert($h, "BGRA32")
	If $hConv = 0 Then Return SetError(@error, @extended, 0)
	Local $aSize = _WIC_Size($hConv)
	Local $tInfo = DllStructCreate("dword biSize; long biWidth; long biHeight; word biPlanes; word biBitCount; dword biCompression; dword biSizeImage; long biXPelsPerMeter; long biYPelsPerMeter; dword biClrUsed; dword biClrImportant")
	DllStructSetData($tInfo, "biSize", 40)
	DllStructSetData($tInfo, "biWidth", $aSize[0])
	DllStructSetData($tInfo, "biHeight", -$aSize[1]) ; top-down, like WIC
	DllStructSetData($tInfo, "biPlanes", 1)
	DllStructSetData($tInfo, "biBitCount", 32)
	Local $tBits = DllStructCreate("ptr")
	Local $aCall = DllCall("gdi32.dll", "handle", "CreateDIBSection", "handle", 0, "ptr", DllStructGetPtr($tInfo), "uint", 0, "ptr", DllStructGetPtr($tBits), "handle", 0, "dword", 0)
	If @error Or $aCall[0] = 0 Then
		_WIC_Close($hConv)
		Return SetError($WIC_ERR_CALL, 0, 0)
	EndIf
	Local $hBmp = $aCall[0]
	Local $tBuf = DllStructCreate("byte[" & ($aSize[0] * 4 * $aSize[1]) & "]", DllStructGetData($tBits, 1))
	_WIC_CopyPixels($hConv, $tBuf)
	_WIC_Close($hConv)
	Return $hBmp
EndFunc   ;==>_WIC_ToHBITMAP

Func _WIC_GetPixel($h, $iX, $iY)
	Local $aSize = _WIC_Size($h)
	If Not IsArray($aSize) Then Return SetError(@error, @extended, -1)
	If $iX < 0 Or $iY < 0 Or $iX >= $aSize[0] Or $iY >= $aSize[1] Then Return SetError($WIC_ERR_ARG, 0, -1)
	Local $a = _WIC_ExportPixels($h)
	If Not IsArray($a) Then Return SetError(@error, @extended, -1)
	Local $tB = DllStructCreate("byte[" & $a[$WIC_EXPORT_BYTES] & "]", DllStructGetPtr($a[$WIC_EXPORT_BUFFER]))
	Local $iBase = $iY * $a[$WIC_EXPORT_STRIDE] + $iX * 4 + 1
	Local $iB = DllStructGetData($tB, 1, $iBase), $iG = DllStructGetData($tB, 1, $iBase + 1)
	Local $iR = DllStructGetData($tB, 1, $iBase + 2), $iA = DllStructGetData($tB, 1, $iBase + 3)
	Local $iVal = $iA * 16777216 + $iR * 65536 + $iG * 256 + $iB
	If $iVal >= 2 ^ 31 Then $iVal -= 2 ^ 32
	Return $iVal
EndFunc   ;==>_WIC_GetPixel


; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Size
; Description ...: Width and height of a handle (a decoder gives its first frame).
; Syntax ........: _WIC_Size($h)
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
; Return values .: Success: array [width, height].
;                  Failure: "", with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Related .......: _WIC_Info, _WIC_PixelFormat
; ===============================================================================================================================
Func _WIC_Size($h)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, "")
	Local $iW = 0, $iH = 0
	Local $hr = __WIC_GetSize($pSource, $iW, $iH)
	$iWIC_LastHR = $hr
	If $bRelease Then __WIC_Release($pSource)
	If $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, $hr, "")
	Local $a[2] = [$iW, $iH]
	Return SetError($WIC_ERR_NONE, 0, $a)
EndFunc   ;==>_WIC_Size

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_PixelFormat
; Description ...: Short name of the pixel format of a handle ("BGRA32", "BGR24"...).
; Syntax ........: _WIC_PixelFormat($h)
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
; Return values .: Success: the short name, or the GUID text when the library has no name for it.
;                  Failure: "", with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The GUID text itself is in _WIC_Info($h)[$WIC_INFO_FORMAT].
; Related .......: _WIC_Info
; ===============================================================================================================================
Func _WIC_PixelFormat($h)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, "")
	Local $tGuid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pSource, $S_GetPixelFormat), "ptr", $pSource, "ptr", DllStructGetPtr($tGuid))
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $bRelease Then __WIC_Release($pSource)
	If $e Then Return SetError($WIC_ERR_CALL, $e, "")
	If $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, $hr, "")
	Return SetError($WIC_ERR_NONE, 0, __WIC_FormatName(__WIC_GuidText(DllStructGetPtr($tGuid))))
EndFunc   ;==>_WIC_PixelFormat

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Close
; Description ...: Closes a handle: releases the COM object and any bitmap lock it holds.
; Syntax ........: _WIC_Close($h)
; Parameters ....: $h - Any library handle.
; Return values .: Success: 1.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD (idempotent).
; Author ........: Numeric1
; Related .......: _WIC_Open, _WIC_Shutdown
; ===============================================================================================================================
Func _WIC_Close($h)
	Local $i = __WIC_Lookup($h)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	If $aWIC_Handle[$i][$WIC_H_TEMP] <> "" Then FileDelete($aWIC_Handle[$i][$WIC_H_TEMP])
	If $aWIC_Handle[$i][$WIC_H_LOCK] Then __WIC_Release($aWIC_Handle[$i][$WIC_H_LOCK])
	If $aWIC_Handle[$i][$WIC_H_STREAM] Then __WIC_Release($aWIC_Handle[$i][$WIC_H_STREAM])
	If $aWIC_Handle[$i][$WIC_H_OBJECT] Then __WIC_Release($aWIC_Handle[$i][$WIC_H_OBJECT])
	Local $iGen = $aWIC_Handle[$i][$WIC_H_GENERATION]
	For $c = 0 To $WIC_H_COLS - 1
		$aWIC_Handle[$i][$c] = 0
	Next
	$aWIC_Handle[$i][$WIC_H_GENERATION] = $iGen
	$iWIC_OpenCount -= 1
	If $iWIC_OpenCount < 0 Then $iWIC_OpenCount = 0
	Return SetError($WIC_ERR_NONE, 0, 1)
EndFunc   ;==>_WIC_Close

; =================================================================================================================================
; Public API - transformations
; =================================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Convert
; Description ...: Converts a source to another pixel format through IWICFormatConverter.
; Syntax ........: _WIC_Convert($h[, $format = "BGRA32"])
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
;                  $format - Pixel format: a $WIC_FMT_* GUID, or a name (BGRA32, BGR32, PBGRA32, BGR24, INDEXED8,
;                  INDEXED1, BLACKWHITE, GRAY16, GRAY32FLOAT, RGB48, RGBA64, RGBA128FLOAT, RGBA32).
; Return values .: Success: new source handle (close it when done).
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_ARG / $WIC_ERR_FORMAT (conversion
;                  refused) / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: This is the usual first step: many codecs deliver indexed or YCbCr formats that the
;                  transformations and the pixel copy prefer as BGRA32.
; Related .......: _WIC_Save, _WIC_Scale, _WIC_CopyPixels
; ===============================================================================================================================
Func _WIC_Convert($h, $sFormat = "BGRA32")
	Local $sGuid = __WIC_PixelGuid($sFormat)
	If $sGuid = "" Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError(@error, 0, 0)
	EndIf
	Local $tConv = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateFormatConverter), "ptr", $pFactory, "ptr", DllStructGetPtr($tConv))
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $e Or $hr <> 0 Or DllStructGetData($tConv, 1) = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	Local $pConv = DllStructGetData($tConv, 1)
	Local $tGuid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tGuid, $sGuid)
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pConv, $C_Initialize), "ptr", $pConv, "ptr", $pSource, _
			"ptr", DllStructGetPtr($tGuid), "dword", 0, "ptr", 0, "double", 0, "dword", 0)
	$e = @error
	$hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $bRelease Then __WIC_Release($pSource)
	If $e Or $hr <> 0 Then
		__WIC_Release($pConv)
		If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
		Return SetError($WIC_ERR_FORMAT, $hr, 0)
	EndIf
	Local $hOut = __WIC_Attach($pConv, $WIC_KIND_SOURCE)
	Return SetError(@error, 0, $hOut)
EndFunc   ;==>_WIC_Convert

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Scale
; Description ...: Resizes a source through IWICBitmapScaler.
; Syntax ........: _WIC_Scale($h, $w, $h[, $mode = $WIC_INTERPOLATE_LINEAR])
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
;                  $w - Target width, > 0.
;                  $h - Target height, > 0.
;                  $mode - $WIC_INTERPOLATE_NEAREST / _LINEAR (default) / _CUBIC / _FANT.
; Return values .: Success: new source handle.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_ARG / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Related .......: _WIC_Crop, _WIC_Rotate, _WIC_Convert
; ===============================================================================================================================
Func _WIC_Scale($h, $iWidth, $iHeight, $iMode = $WIC_INTERPOLATE_LINEAR)
	$iWidth = Int($iWidth)
	$iHeight = Int($iHeight)
	If $iWidth <= 0 Or $iHeight <= 0 Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, 0)
	Local $pT = __WIC_NewTransform($F_CreateBitmapScaler)
	If $pT = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError(@error, 0, 0)
	EndIf
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pT, $T_Initialize), "ptr", $pT, "ptr", $pSource, _
			"dword", $iWidth, "dword", $iHeight, "dword", Int($iMode))
	If $bRelease Then __WIC_Release($pSource)
	Return __WIC_FinishTransform($pT, $r)
EndFunc   ;==>_WIC_Scale

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Crop
; Description ...: Keeps a rectangle of a source through IWICBitmapClipper.
; Syntax ........: _WIC_Crop($h, $x, $y, $w, $h)
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
;                  $x, $y - Top-left corner in pixels.
;                  $w, $h - Rectangle size, > 0.
; Return values .: Success: new source handle.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_ARG / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Related .......: _WIC_Scale, _WIC_Rotate
; ===============================================================================================================================
Func _WIC_Crop($h, $x, $y, $iWidth, $iHeight)
	$iWidth = Int($iWidth)
	$iHeight = Int($iHeight)
	If $iWidth <= 0 Or $iHeight <= 0 Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, 0)
	Local $pT = __WIC_NewTransform($F_CreateBitmapClipper)
	If $pT = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError(@error, 0, 0)
	EndIf
	Local $tRect = DllStructCreate("int x; int y; int w; int h")
	DllStructSetData($tRect, "x", Int($x))
	DllStructSetData($tRect, "y", Int($y))
	DllStructSetData($tRect, "w", $iWidth)
	DllStructSetData($tRect, "h", $iHeight)
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pT, $T_Initialize), "ptr", $pT, "ptr", $pSource, "ptr", DllStructGetPtr($tRect))
	If $bRelease Then __WIC_Release($pSource)
	Return __WIC_FinishTransform($pT, $r)
EndFunc   ;==>_WIC_Crop

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Rotate
; Description ...: Flips or rotates a source through IWICBitmapFlipRotator.
; Syntax ........: _WIC_Rotate($h[, $mode = $WIC_ROTATE_90])
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
;                  $mode - $WIC_ROTATE_0 / _90 (default) / _180 / _270, $WIC_FLIP_HORIZONTAL or $WIC_FLIP_VERTICAL.
; Return values .: Success: new source handle.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_ARG / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Related .......: _WIC_Scale, _WIC_Crop
; ===============================================================================================================================
Func _WIC_Rotate($h, $iMode = $WIC_ROTATE_90)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, 0)
	Local $pT = __WIC_NewTransform($F_CreateBitmapFlipRotator)
	If $pT = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError(@error, 0, 0)
	EndIf
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pT, $T_Initialize), "ptr", $pT, "ptr", $pSource, "dword", Int($iMode))
	If $bRelease Then __WIC_Release($pSource)
	Return __WIC_FinishTransform($pT, $r)
EndFunc   ;==>_WIC_Rotate

; =================================================================================================================================
; Public API - pixels
; =================================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_CopyPixels
; Description ...: Copies the pixels of a source into a DllStruct created by the caller.
; Syntax ........: _WIC_CopyPixels($h, $tBuffer)
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
;                  $tBuffer - DllStruct large enough for stride * height bytes.
; Return values .: Success: the number of bytes copied.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_ARG (buffer too small) /
;                  $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The stride is width * bytes per pixel, with no padding. Prepare the buffer with
;                  _WIC_Size and _WIC_PixelFormat, or use _WIC_Lock on a bitmap.
; Related .......: _WIC_Lock, _WIC_Size, _WIC_PixelFormat
; ===============================================================================================================================
Func _WIC_CopyPixels($h, $tBuffer)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, 0)
	Local $iW = 0, $iH = 0
	Local $hr = __WIC_GetSize($pSource, $iW, $iH)
	$iWIC_LastHR = $hr
	If $hr <> 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	Local $tGuid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pSource, $S_GetPixelFormat), "ptr", $pSource, "ptr", DllStructGetPtr($tGuid))
	$hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If @error Or $hr <> 0 Then
		Local $eFmt = @error
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($eFmt ? $WIC_ERR_CALL : $WIC_ERR_HRESULT, $hr, 0)
	EndIf
	Local $iStride = __WIC_Stride($iW, __WIC_GuidText(DllStructGetPtr($tGuid)))
	Local $iNeed = $iStride * $iH
	If $iNeed <= 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_FORMAT, 0, 0)
	EndIf
	If DllStructGetSize($tBuffer) < $iNeed Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_ARG, 0, 0)
	EndIf
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pSource, $S_CopyPixels), "ptr", $pSource, "ptr", 0, _
			"dword", $iStride, "dword", $iNeed, "ptr", DllStructGetPtr($tBuffer))
	Local $e = @error
	$hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $bRelease Then __WIC_Release($pSource)
	If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
	If $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	Return SetError($WIC_ERR_NONE, 0, $iNeed)
EndFunc   ;==>_WIC_CopyPixels

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_FromMemory
; Description ...: Creates a bitmap from raw pixels held in a DllStruct (IWICImagingFactory::CreateBitmapFromMemory).
; Syntax ........: _WIC_FromMemory($tBuffer, $w, $h[, $format = "BGRA32"])
; Parameters ....: $tBuffer - DllStruct with stride * height bytes at least.
;                  $w, $h - Image size, > 0.
;                  $format - Pixel format (same names as _WIC_Convert).
; Return values .: Success: bitmap handle.
;                  Failure: 0, with @error set to $WIC_ERR_ARG / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The stride is width * bytes per pixel. The bitmap copies the buffer: the struct can be freed.
; Related .......: _WIC_Lock, _WIC_Save, _WIC_CopyPixels
; ===============================================================================================================================
Func _WIC_FromMemory($tBuffer, $iWidth, $iHeight, $sFormat = "BGRA32")
	$iWidth = Int($iWidth)
	$iHeight = Int($iHeight)
	If $iWidth <= 0 Or $iHeight <= 0 Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $sGuid = __WIC_PixelGuid($sFormat)
	If $sGuid = "" Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $iStride = __WIC_Stride($iWidth, $sGuid)
	Local $iNeed = $iStride * $iHeight
	If $iNeed <= 0 Or DllStructGetSize($tBuffer) < $iNeed Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, 0)
	Local $tGuid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tGuid, $sGuid)
	Local $tBmp = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateBitmapFromMemory), "ptr", $pFactory, _
			"dword", $iWidth, "dword", $iHeight, "ptr", DllStructGetPtr($tGuid), "dword", $iStride, "dword", $iNeed, _
			"ptr", DllStructGetPtr($tBuffer), "ptr", DllStructGetPtr($tBmp))
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
	If $hr <> 0 Or DllStructGetData($tBmp, 1) = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	Local $h = __WIC_Attach(DllStructGetData($tBmp, 1), $WIC_KIND_BITMAP)
	Return SetError(@error, 0, $h)
EndFunc   ;==>_WIC_FromMemory

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_FromHBITMAP
; Description ...: Creates a bitmap from a GDI HBITMAP, through GetDIBits and an in-memory BGRA32 bitmap.
; Syntax ........: _WIC_FromHBITMAP($hBitmap)
; Parameters ....: $hBitmap - GDI bitmap handle (DDB or DIB section).
; Return values .: Success: bitmap handle.
;                  Failure: 0, with @error set to $WIC_ERR_ARG / $WIC_ERR_FORMAT / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: IWICImagingFactory::CreateBitmapFromHBITMAP crashes windowscodecs.dll on this Windows build
;                  (measured with a DDB and with a DIB section), so the conversion is done by hand: GetObjectW
;                  reads the size, GetDIBits renders a top-down 32-bit DIB, and _WIC_FromMemory builds the WIC
;                  bitmap. The GDI object can be deleted afterwards.
; Related .......: _WIC_FromHICON, _WIC_FromMemory
; ===============================================================================================================================
Func _WIC_FromHBITMAP($hBitmap)
	If $hBitmap = 0 Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $tBmp = DllStructCreate("long type; long width; long height; long widthbytes; word planes; word bitspixel; ptr bits")
	Local $r = DllCall("gdi32.dll", "int", "GetObjectW", "handle", $hBitmap, "int", DllStructGetSize($tBmp), "ptr", DllStructGetPtr($tBmp))
	If @error Or $r[0] = 0 Then Return SetError($WIC_ERR_CALL, @error, 0)
	Local $iW = DllStructGetData($tBmp, "width"), $iH = DllStructGetData($tBmp, "height")
	If $iW <= 0 Or $iH <= 0 Then Return SetError($WIC_ERR_FORMAT, 0, 0)
	Local $tBmi = DllStructCreate("dword size; int width; int height; word planes; word bitcount; dword compression; dword sizeimage; int xppm; int yppm; dword clrused; dword clrimportant")
	DllStructSetData($tBmi, "size", 40)
	DllStructSetData($tBmi, "width", $iW)
	DllStructSetData($tBmi, "height", -$iH) ; negative: top-down rows, the WIC order
	DllStructSetData($tBmi, "planes", 1)
	DllStructSetData($tBmi, "bitcount", 32)
	Local $tPix = DllStructCreate("byte[" & ($iW * $iH * 4) & "]")
	Local $hDc = DllCall("user32.dll", "handle", "GetDC", "hwnd", 0)
	If @error Or $hDc[0] = 0 Then Return SetError($WIC_ERR_CALL, @error, 0)
	$r = DllCall("gdi32.dll", "int", "GetDIBits", "handle", $hDc[0], "handle", $hBitmap, "uint", 0, "uint", $iH, _
			"ptr", DllStructGetPtr($tPix), "ptr", DllStructGetPtr($tBmi), "dword", 0) ; DIB_RGB_COLORS
	DllCall("user32.dll", "int", "ReleaseDC", "hwnd", 0, "handle", $hDc[0])
	If @error Or $r[0] = 0 Then Return SetError($WIC_ERR_CALL, @error, 0)
	Return _WIC_FromMemory($tPix, $iW, $iH, "BGRA32")
EndFunc   ;==>_WIC_FromHBITMAP

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_FromHICON
; Description ...: Creates a bitmap from an icon handle (IWICImagingFactory::CreateBitmapFromHICON).
; Syntax ........: _WIC_FromHICON($hIcon)
; Parameters ....: $hIcon - ICON handle (LoadIconW, a GUICtrl icon...).
; Return values .: Success: bitmap handle.
;                  Failure: 0, with @error set to $WIC_ERR_ARG / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The icon is copied: it can be destroyed afterwards.
; Related .......: _WIC_Save, _WIC_ToBitmap
; ===============================================================================================================================
Func _WIC_FromHICON($hIcon)
	If $hIcon = 0 Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, 0)
	Local $tB = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateBitmapFromHICON), "ptr", $pFactory, _
			"handle", $hIcon, "ptr", DllStructGetPtr($tB))
	Local $hr = __WIC_HR($r)
	If @error Or $hr <> 0 Or DllStructGetData($tB, 1) = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	Return SetError($WIC_ERR_NONE, 0, __WIC_Attach(DllStructGetData($tB, 1), $WIC_KIND_BITMAP))
EndFunc   ;==>_WIC_FromHICON

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_ToBitmap
; Description ...: Materializes any source as an IWICBitmap (in memory).
; Syntax ........: _WIC_ToBitmap($h)
; Parameters ....: $h - Decoder, frame, source or bitmap handle.
; Return values .: Success: bitmap handle, usable with _WIC_Lock.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Related .......: _WIC_Lock, _WIC_FromMemory
; ===============================================================================================================================
Func _WIC_ToBitmap($h, $bWritable = False)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError(@error, 0, 0)
	EndIf
	; WICBitmapNoCache (0) is fast but its Lock gives a staging buffer whose writes
	; are DISCARDED on unlock (measured). WICBitmapCacheOnLoad (1) owns its pixels:
	; pass True when you intend to modify them through _WIC_Lock.
	Local $iCache = 0
	If $bWritable Then $iCache = 1
	Local $tBmp = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateBitmapFromSource), "ptr", $pFactory, _
			"ptr", $pSource, "dword", $iCache, "ptr", DllStructGetPtr($tBmp))
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $bRelease Then __WIC_Release($pSource)
	If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
	If $hr <> 0 Or DllStructGetData($tBmp, 1) = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	Local $hOut = __WIC_Attach(DllStructGetData($tBmp, 1), $WIC_KIND_BITMAP)
	Return SetError(@error, 0, $hOut)
EndFunc   ;==>_WIC_ToBitmap

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Lock
; Description ...: Locks the pixels of a bitmap for direct reading or writing (IWICBitmap::Lock).
; Syntax ........: _WIC_Lock($h)
; Parameters ....: $h - Bitmap handle from _WIC_ToBitmap or _WIC_FromMemory.
; Return values .: Success: array indexable by $WIC_LOCK_*: [data pointer, stride, size, width, height].
;                  Failure: "", with @error set to $WIC_ERR_HANDLE / $WIC_ERR_STATE (already locked) /
;                  $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: One lock at a time per bitmap. The pointer is valid until _WIC_Unlock or _WIC_Close.
;                  The lock is read/write.
; Related .......: _WIC_Unlock, _WIC_ToBitmap
; ===============================================================================================================================
Func _WIC_Lock($h)
	Local $i = __WIC_Lookup($h, $WIC_KIND_BITMAP)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, "")
	If $aWIC_Handle[$i][$WIC_H_LOCK] <> 0 Then Return SetError($WIC_ERR_STATE, 0, "")
	Local $pBitmap = $aWIC_Handle[$i][$WIC_H_OBJECT]
	Local $tLock = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pBitmap, $B_Lock), "ptr", $pBitmap, _
			"ptr", 0, "dword", 3, "ptr", DllStructGetPtr($tLock)) ; WICBitmapLockRead + WICBitmapLockWrite
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $e Then Return SetError($WIC_ERR_CALL, $e, "")
	If $hr <> 0 Or DllStructGetData($tLock, 1) = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, "")
	Local $pLock = DllStructGetData($tLock, 1)
	Local $tStride = DllStructCreate("dword"), $tPtr = DllStructCreate("ptr"), $tBufSize = DllStructCreate("dword")
	Local $iW = 0, $iH = 0
	Local $hr2 = __WIC_GetSize($pLock, $iW, $iH)
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pLock, $L_GetStride), "ptr", $pLock, "ptr", DllStructGetPtr($tStride))
	Local $hr3 = __WIC_HR($r)
	; GetDataPointer takes TWO outputs: the buffer size and the data pointer.
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pLock, $L_GetDataPointer), "ptr", $pLock, _
			"ptr", DllStructGetPtr($tBufSize), "ptr", DllStructGetPtr($tPtr))
	Local $hr4 = __WIC_HR($r)
	If $hr2 <> 0 Or $hr3 <> 0 Or $hr4 <> 0 Then
		__WIC_Release($pLock)
		Local $bad = $hr2 ? $hr2 : $hr3
		If $bad = 0 Then $bad = $hr4
		Return SetError($WIC_ERR_HRESULT, $bad, "")
	EndIf
	Local $iStride = DllStructGetData($tStride, 1)
	$aWIC_Handle[$i][$WIC_H_LOCK] = $pLock
	$aWIC_Handle[$i][$WIC_H_LOCK_PTR] = DllStructGetData($tPtr, 1)
	$aWIC_Handle[$i][$WIC_H_LOCK_STRIDE] = $iStride
	$aWIC_Handle[$i][$WIC_H_LOCK_SIZE] = DllStructGetData($tBufSize, 1)
	Local $a[$WIC_LOCK_COLS] = [$aWIC_Handle[$i][$WIC_H_LOCK_PTR], $iStride, $aWIC_Handle[$i][$WIC_H_LOCK_SIZE], $iW, $iH]
	Return SetError($WIC_ERR_NONE, 0, $a)
EndFunc   ;==>_WIC_Lock

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Unlock
; Description ...: Releases the lock taken by _WIC_Lock; the data pointer becomes invalid.
; Syntax ........: _WIC_Unlock($h)
; Parameters ....: $h - Bitmap handle.
; Return values .: Success: 1.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_STATE (not locked).
; Author ........: Numeric1
; Related .......: _WIC_Lock
; ===============================================================================================================================
Func _WIC_Unlock($h)
	Local $i = __WIC_Lookup($h, $WIC_KIND_BITMAP)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	If $aWIC_Handle[$i][$WIC_H_LOCK] = 0 Then Return SetError($WIC_ERR_STATE, 0, 0)
	__WIC_Release($aWIC_Handle[$i][$WIC_H_LOCK])
	$aWIC_Handle[$i][$WIC_H_LOCK] = 0
	$aWIC_Handle[$i][$WIC_H_LOCK_PTR] = 0
	$aWIC_Handle[$i][$WIC_H_LOCK_STRIDE] = 0
	$aWIC_Handle[$i][$WIC_H_LOCK_SIZE] = 0
	Return SetError($WIC_ERR_NONE, 0, 1)
EndFunc   ;==>_WIC_Unlock

; =================================================================================================================================
; Public API - metadata and palette
; =================================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_GetColorProfile
; Description ...: Embedded ICC colour profile of an image, as binary data.
; Syntax ........: _WIC_GetColorProfile($h[, $iIndex = 0])
; Parameters ....: $h - Decoder or frame handle.
;                  $iIndex - Which colour context to return when the frame carries several. Default: 0.
; Return values .: Success: the profile bytes (binary string), read from IWICColorContext::GetProfileBytes.
;                  Failure: "", with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD / $WIC_ERR_NOT_SUPPORTED
;                  (not a decoder or frame) / $WIC_ERR_NOTFOUND (no ICC profile, for example an sRGB-only
;                  file) / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: A colour context can be an ICC profile or an EXIF colour space; only profiles have
;                  bytes. Write the result to a .icc/.icm file to inspect it, or pass it to GDI+.
; Related .......: _WIC_Info, _WIC_GetMetadata
; ===============================================================================================================================
Func _WIC_GetColorProfile($h, $iIndex = 0)
	Local $i = __WIC_Lookup($h)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, "")
	Local $pFrame = 0, $bFrameOwner = False
	If $aWIC_Handle[$i][$WIC_H_KIND] = $WIC_KIND_DECODER Then
		Local $tFrame = DllStructCreate("ptr")
		Local $r = DllCallAddress("long:stdcall", __WIC_Slot($aWIC_Handle[$i][$WIC_H_OBJECT], $D_GetFrame), _
				"ptr", $aWIC_Handle[$i][$WIC_H_OBJECT], "dword", 0, "ptr", DllStructGetPtr($tFrame))
		If @error Or __WIC_HR($r) <> 0 Then Return SetError($WIC_ERR_HRESULT, __WIC_HR($r), "")
		$pFrame = DllStructGetData($tFrame, 1)
		$bFrameOwner = True
	ElseIf $aWIC_Handle[$i][$WIC_H_KIND] = $WIC_KIND_FRAME Then
		$pFrame = $aWIC_Handle[$i][$WIC_H_OBJECT]
	Else
		Return SetError($WIC_ERR_NOT_SUPPORTED, 0, "")
	EndIf
	Local $sProfile = __WIC_ReadColorProfile($pFrame, Int($iIndex))
	Local $e = @error, $x = @extended
	If $e <> 0 Then
		; fallback: some encoders (TIFF) keep the ICC profile in a metadata tag
		; only - GetColorContexts does not give it back.
		Local $sMeta = __WIC_ReadProfileTag($pFrame)
		If $sMeta <> "" Then
			$sProfile = $sMeta
			$e = $WIC_ERR_NONE
			$x = 0
		EndIf
	EndIf
	If $bFrameOwner Then __WIC_Release($pFrame)
	Return SetError($e, $x, $sProfile)
EndFunc   ;==>_WIC_GetColorProfile

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_ReadProfileTag
; Description ...: Reads the ICC profile from the metadata tag /ifd/{ushort=34675} (TIFF).
; Return values .: The profile bytes, or "" when absent.
; ===============================================================================================================================
Func __WIC_ReadProfileTag($pFrame)
	Local $tReader = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, 8), "ptr", $pFrame, "ptr", DllStructGetPtr($tReader))
	If @error Or __WIC_HR($r) <> 0 Then Return ""
	Local $pReader = DllStructGetData($tReader, 1)
	If $pReader = 0 Then Return ""
	Local $tPV = DllStructCreate("byte[32]")
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pReader, $MDQR_GetMetadataByName), "ptr", $pReader, _
			"wstr", "/ifd/{ushort=34675}", "ptr", DllStructGetPtr($tPV))
	Local $hr = __WIC_HR($r)
	__WIC_Release($pReader)
	If @error Or $hr <> 0 Then Return ""
	Local $v = __WIC_PropVariant($tPV)
	DllCall("oleaut32.dll", "long:stdcall", "PropVariantClear", "ptr", DllStructGetPtr($tPV))
	If IsBinary($v) Then Return $v
	Return Binary($v)
EndFunc   ;==>__WIC_ReadProfileTag

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_GetMetadata
; Description ...: Reads one metadata value of an image, or lists its metadata names.
; Syntax ........: _WIC_GetMetadata($h[, $query = ""])
; Parameters ....: $h - Decoder or frame handle.
;                  $query - Metadata query string, for example "/app1/ifd/{ushort=270}" for a TIFF tag,
;                  "/tEXt/{str=Comment}" for a PNG text chunk, "/ifd/{ushort=305}" for a JPEG software tag.
;                  Empty: enumerate every name exposed by the metadata reader.
; Return values .: Success with a query: the decoded value (string, number or boolean).
;                  Success without a query: array [n + 1] with [0] = n and the names after.
;                  Failure: "", with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD / $WIC_ERR_NOT_SUPPORTED
;                  (no metadata reader) / $WIC_ERR_NOTFOUND (unknown query) / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: Query syntax belongs to the metadata handler of each container. The enumeration is the
;                  reliable way to discover the names of a given file. The returned PROPVARIANT is cleared.
; Related .......: _WIC_Save, _WIC_Info
; ===============================================================================================================================
Func _WIC_GetMetadata($h, $sQuery = "")
	Local $i = __WIC_Lookup($h)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, "")
	Local $pReader = 0
	If Not __WIC_MetadataReader($i, $pReader) Then Return SetError(@error, @extended, "")
	; $r and $hr are declared ONCE here: a Local inside one branch is not visible
	; in the other (MustDeclareVars makes that a fatal error - found by the example)
	Local $r = 0, $hr = 0
	If $sQuery = "" Then
		Local $tEnum = DllStructCreate("ptr")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pReader, $MDQR_GetEnumerator), "ptr", $pReader, "ptr", DllStructGetPtr($tEnum))
		$hr = __WIC_HR($r)
		Local $pEnum = DllStructGetData($tEnum, 1)
		__WIC_Release($pReader)
		If @error Or $hr <> 0 Or $pEnum = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, "")
		Local $aNames[1] = [0], $n = 0
		While 1
			Local $tStr = DllStructCreate("ptr"), $tFetched = DllStructCreate("dword")
			$r = DllCallAddress("long:stdcall", __WIC_Slot($pEnum, $IENUM_Next), "ptr", $pEnum, "dword", 1, _
					"ptr", DllStructGetPtr($tStr), "ptr", DllStructGetPtr($tFetched))
			If @error Or __WIC_HR($r) <> 0 Or DllStructGetData($tFetched, 1) = 0 Then ExitLoop
			Local $pName = DllStructGetData($tStr, 1)
			$n += 1
			ReDim $aNames[$n + 1]
			$aNames[$n] = __WIC_WideText($pName)
			DllCall("ole32.dll", "none:stdcall", "CoTaskMemFree", "ptr", $pName)
		WEnd
		__WIC_Release($pEnum)
		$aNames[0] = $n
		Return SetError($WIC_ERR_NONE, 0, $aNames)
	EndIf
	Local $tPV = DllStructCreate("byte[32]")
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pReader, $MDQR_GetMetadataByName), "ptr", $pReader, _
			"wstr", $sQuery, "ptr", DllStructGetPtr($tPV))
	$hr = __WIC_HR($r)
	__WIC_Release($pReader)
	If @error Or $hr <> 0 Then
		Local $e = @error
		If $hr = $WIC_HR_WINCODEC_ERR_PROPERTYNOTFOUND Then Return SetError($WIC_ERR_NOTFOUND, $hr, "")
		Return SetError($e ? $WIC_ERR_CALL : $WIC_ERR_HRESULT, $hr, "")
	EndIf
	Local $v = __WIC_PropVariant($tPV)
	DllCall("oleaut32.dll", "long:stdcall", "PropVariantClear", "ptr", DllStructGetPtr($tPV))
	Return SetError($WIC_ERR_NONE, 0, $v)
EndFunc   ;==>_WIC_GetMetadata

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_GetPalette
; Description ...: Returns the palette of a source that has one (indexed image, bitmap with a palette).
; Syntax ........: _WIC_GetPalette($h)
; Parameters ....: $h - Decoder, frame or bitmap handle.
; Return values .: Success: array [n + 1] with [0] = n and ARGB colours after (0xAARRGGBB).
;                  Failure: "", with @error set to $WIC_ERR_HANDLE / $WIC_ERR_THREAD / $WIC_ERR_FORMAT (no palette) /
;                  $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Related .......: _WIC_SetPalette, _WIC_PixelFormat
; ===============================================================================================================================
Func _WIC_GetPalette($h)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, "")
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError(@error, 0, "")
	EndIf
	Local $tPal = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreatePalette), "ptr", $pFactory, "ptr", DllStructGetPtr($tPal))
	Local $hr = __WIC_HR($r)
	Local $pPal = DllStructGetData($tPal, 1)
	If $hr <> 0 Or $pPal = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_HRESULT, $hr, "")
	EndIf
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pSource, $S_CopyPalette), "ptr", $pSource, "ptr", $pPal)
	$hr = __WIC_HR($r)
	If $bRelease Then __WIC_Release($pSource)
	If $hr <> 0 Then
		__WIC_Release($pPal)
		Return SetError($WIC_ERR_FORMAT, $hr, "")
	EndIf
	Local $tCount = DllStructCreate("dword")
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pPal, $PAL_GetColorCount), "ptr", $pPal, "ptr", DllStructGetPtr($tCount))
	Local $n = DllStructGetData($tCount, 1)
	If __WIC_HR($r) <> 0 Or $n <= 0 Then
		__WIC_Release($pPal)
		Return SetError($WIC_ERR_FORMAT, $hr, "")
	EndIf
	Local $tColors = DllStructCreate("dword[" & $n & "]"), $tActual = DllStructCreate("dword")
	; GetColors takes THREE parameters: the requested count, the colour array, then the actual count.
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pPal, $PAL_GetColors), "ptr", $pPal, _
			"dword", $n, "ptr", DllStructGetPtr($tColors), "ptr", DllStructGetPtr($tActual))
	$hr = __WIC_HR($r)
	__WIC_Release($pPal)
	If $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, $hr, "")
	Local $a[$n + 1]
	$a[0] = $n
	For $k = 1 To $n
		$a[$k] = DllStructGetData($tColors, 1, $k)
	Next
	Return SetError($WIC_ERR_NONE, 0, $a)
EndFunc   ;==>_WIC_GetPalette

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_SetPalette
; Description ...: Replaces the palette of a BITMAP handle (IWICBitmap::SetPalette).
; Syntax ........: _WIC_SetPalette($h, $aColors)
; Parameters ....: $h - Bitmap handle from _WIC_FromMemory / _WIC_ToBitmap.
;                  $aColors - ARGB colours (0xAARRGGBB). Indexed pixel values point into this array.
; Return values .: Success: 1.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_ARG / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The palette is for indexed formats (INDEXED8, INDEXED1...). A dword array of the
;                  colours is passed to IWICPalette::InitializeCustom, then to the bitmap.
; Related .......: _WIC_GetPalette, _WIC_FromMemory
; ===============================================================================================================================
Func _WIC_SetPalette($h, $aColors)
	If Not IsArray($aColors) Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $n = UBound($aColors)
	If $n <= 0 Then Return SetError($WIC_ERR_ARG, 0, 0)
	Local $i = __WIC_Lookup($h, $WIC_KIND_BITMAP)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, 0)
	Local $tPal = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreatePalette), "ptr", $pFactory, "ptr", DllStructGetPtr($tPal))
	Local $hr = __WIC_HR($r)
	Local $pPal = DllStructGetData($tPal, 1)
	If $hr <> 0 Or $pPal = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	Local $tColors = DllStructCreate("dword[" & $n & "]")
	For $k = 1 To $n
		DllStructSetData($tColors, 1, Int($aColors[$k - 1]), $k)
	Next
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pPal, $PAL_InitializeCustom), "ptr", $pPal, _
			"ptr", DllStructGetPtr($tColors), "dword", $n)
	$hr = __WIC_HR($r)
	If $hr = 0 Then
		$r = DllCallAddress("long:stdcall", __WIC_Slot($aWIC_Handle[$i][$WIC_H_OBJECT], 9), "ptr", $aWIC_Handle[$i][$WIC_H_OBJECT], "ptr", $pPal)
		$hr = __WIC_HR($r)
	EndIf
	__WIC_Release($pPal)
	If $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	Return SetError($WIC_ERR_NONE, 0, 1)
EndFunc   ;==>_WIC_SetPalette

; =================================================================================================================================
; Public API - encoding
; =================================================================================================================================

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_EncoderOpen
; Description ...: Opens a multi-frame encoder on a file (the container comes from the extension).
; Syntax ........: _WIC_EncoderOpen($file)
; Parameters ....: $file - Destination: .tif/.tiff, .gif, .png, .jpg, .bmp.
; Return values .: Success: encoder handle, used with _WIC_EncoderWriteFrame and _WIC_EncoderCommit.
;                  Failure: 0, with @error set to $WIC_ERR_FORMAT (unknown extension) / $WIC_ERR_FILE /
;                  $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The file is written under a temporary name; nothing replaces the destination before
;                  _WIC_EncoderCommit. _WIC_Close on the handle discards everything. _WIC_Startup is required.
; Related .......: _WIC_EncoderWriteFrame, _WIC_EncoderCommit, _WIC_Save
; ===============================================================================================================================
Func _WIC_EncoderOpen($sFile)
	Local $sExt = StringLower(__WIC_Extension($sFile))
	Local $sContainer = __WIC_ContainerFor($sExt)
	If $sContainer = "" Then Return SetError($WIC_ERR_FORMAT, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, 0)
	Local $tContainer = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tContainer, $sContainer)
	Local $tEnc = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateEncoder), "ptr", $pFactory, _
			"ptr", DllStructGetPtr($tContainer), "ptr", 0, "ptr", DllStructGetPtr($tEnc))
	Local $hr = __WIC_HR($r)
	Local $pEnc = DllStructGetData($tEnc, 1)
	If @error Or $hr <> 0 Or $pEnc = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	Local $tStream = DllStructCreate("ptr")
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateStream), "ptr", $pFactory, "ptr", DllStructGetPtr($tStream))
	$hr = __WIC_HR($r)
	Local $pStream = DllStructGetData($tStream, 1)
	If @error Or $hr <> 0 Or $pStream = 0 Then
		__WIC_Release($pEnc)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	Local $sTemp = $sFile & ".mf-" & @AutoItPID & ".tmp"
	FileDelete($sTemp)
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pStream, $ST_InitializeFromFilename), "ptr", $pStream, _
			"wstr", $sTemp, "dword", 0x40000000) ; GENERIC_WRITE
	$hr = __WIC_HR($r)
	If @error Or $hr <> 0 Then
		__WIC_Release($pStream)
		__WIC_Release($pEnc)
		Return SetError($WIC_ERR_FILE, $hr, 0)
	EndIf
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pEnc, $E_Initialize), "ptr", $pEnc, "ptr", $pStream, "dword", $WIC_ENCODER_NO_CACHE)
	$hr = __WIC_HR($r)
	If @error Or $hr <> 0 Then
		__WIC_Release($pStream)
		__WIC_Release($pEnc)
		FileDelete($sTemp)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	Local $h = __WIC_Attach($pEnc, $WIC_KIND_ENCODER, $sFile)
	If @error Then
		__WIC_Release($pStream)
		__WIC_Release($pEnc)
		FileDelete($sTemp)
		Return SetError(@error, 0, 0)
	EndIf
	Local $iSlot = __WIC_Lookup($h, $WIC_KIND_ENCODER)
	$aWIC_Handle[$iSlot][$WIC_H_STREAM] = $pStream
	$aWIC_Handle[$iSlot][$WIC_H_TEMP] = $sTemp
	Return SetError($WIC_ERR_NONE, 0, $h)
EndFunc   ;==>_WIC_EncoderOpen

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_EncoderWriteFrame
; Description ...: Appends one frame to an encoder opened with _WIC_EncoderOpen.
; Syntax ........: _WIC_EncoderWriteFrame($hEnc, $hSource[, $metadata = 0])
; Parameters ....: $hEnc - Encoder handle.
;                  $hSource - Decoder, frame, source or bitmap handle.
;                  $metadata - Optional 2D array [n][2] of query strings and values.
; Return values .: Success: 1.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_FORMAT / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The frame size comes from the source; the pixel format is negotiated with the encoder
;                  (JPEG gets 24bppBGR, the others keep common formats, BGRA32 as a fallback).
; Related .......: _WIC_EncoderOpen, _WIC_EncoderCommit
; ===============================================================================================================================
Func _WIC_EncoderWriteFrame($hEnc, $hSource, $aMetadata = 0, $iQuality = -1, $sProfile = "")
	Local $i = __WIC_Lookup($hEnc, $WIC_KIND_ENCODER)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($hSource, $pSource, $bRelease) Then Return SetError(@error, 0, 0)
	Local $pEnc = $aWIC_Handle[$i][$WIC_H_OBJECT]
	Local $tFrame = DllStructCreate("ptr"), $tBag = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pEnc, $E_CreateNewFrame), "ptr", $pEnc, _
			"ptr", DllStructGetPtr($tFrame), "ptr", DllStructGetPtr($tBag))
	Local $hr = __WIC_HR($r)
	Local $pFrame = DllStructGetData($tFrame, 1), $pBag = DllStructGetData($tBag, 1)
	If @error Or $hr <> 0 Or $pFrame = 0 Then
		If $pBag Then __WIC_Release($pBag)
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	; encoder option before the frame is initialized: ImageQuality is a VT_R4 between 0 and 1
	Local $hrQ = __WIC_SetQuality($pBag, $iQuality, $aWIC_Handle[$i][$WIC_H_FILE])
	If $hrQ <> 0 Then
		__WIC_Release($pFrame)
		If $pBag Then __WIC_Release($pBag)
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_CALL, $hrQ, 0)
	EndIf
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_Initialize), "ptr", $pFrame, "ptr", $pBag)
	$hr = __WIC_HR($r)
	; the colour context is set AFTER Initialize (before it, WIC answers NOTINITIALIZED)
	If $hr = 0 And $sProfile <> "" Then $hr = __WIC_SetProfile($pFrame, $sProfile)
	If $hr = 0 Then $hr = __WIC_FrameWrite($pFrame, $pSource, $aMetadata, StringLower(__WIC_Extension($aWIC_Handle[$i][$WIC_H_FILE])))
	If $pBag Then __WIC_Release($pBag)
	__WIC_Release($pFrame)
	If $bRelease Then __WIC_Release($pSource)
	If $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	Return SetError($WIC_ERR_NONE, 0, 1)
EndFunc   ;==>_WIC_EncoderWriteFrame

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_SetProfile
; Description ...: Creates a colour context from an ICC file and attaches it to an
;                  initialized frame (SetColorContexts). Returns the HRESULT.
; ===============================================================================================================================
Func __WIC_SetProfile($pFrame, $sProfile)
	If Not FileExists($sProfile) Then Return -2147467259 ; E_FAIL
	; BINARY read: a text-mode FileRead stops on the NUL bytes of a profile
	Local $hIcc = FileOpen($sProfile, 16) ; $FO_BINARY
	If $hIcc = -1 Then Return -2147467259
	Local $bIcc = FileRead($hIcc)
	FileClose($hIcc)
	If BinaryLen($bIcc) = 0 Then Return -2147467259
	Local $tIcc = DllStructCreate("byte[" & BinaryLen($bIcc) & "]")
	DllStructSetData($tIcc, 1, $bIcc)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return @error
	Local $tCtx = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateColorContext), "ptr", $pFactory, _
			"ptr", DllStructGetPtr($tCtx))
	Local $hr = __WIC_HR($r)
	Local $pCtx = DllStructGetData($tCtx, 1)
	If $hr <> 0 Or $pCtx = 0 Then Return $hr
	; InitializeFromMemory (slot 4): InitializeFromFilename (slot 3) crashes on
	; this Windows build - measured - so the file is read by AutoIt.
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pCtx, 4), "ptr", $pCtx, "ptr", DllStructGetPtr($tIcc), _
			"dword", BinaryLen($bIcc))
	$hr = __WIC_HR($r)
	If $hr = 0 Then
		Local $tArr = DllStructCreate("ptr")
		DllStructSetData($tArr, 1, $pCtx)
		; IWICBitmapFrameEncode::SetColorContexts is slot 7
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, 7), "ptr", $pFrame, "dword", 1, _
				"ptr", DllStructGetPtr($tArr))
		$hr = __WIC_HR($r)
	EndIf
	__WIC_Release($pCtx)
	Return $hr
EndFunc   ;==>__WIC_SetProfile

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_EncoderCommit
; Description ...: Finishes an encoder: commits the file and moves it onto the destination.
; Syntax ........: _WIC_EncoderCommit($hEnc)
; Parameters ....: $hEnc - Encoder handle.
; Return values .: Success: 1 (the handle is closed).
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_HRESULT / $WIC_ERR_FILE.
; Author ........: Numeric1
; Related .......: _WIC_EncoderOpen, _WIC_EncoderWriteFrame
; ===============================================================================================================================
Func _WIC_EncoderCommit($hEnc)
	Local $i = __WIC_Lookup($hEnc, $WIC_KIND_ENCODER)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	Local $sTemp = $aWIC_Handle[$i][$WIC_H_TEMP], $sOut = $aWIC_Handle[$i][$WIC_H_FILE]
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($aWIC_Handle[$i][$WIC_H_OBJECT], $E_Commit), "ptr", $aWIC_Handle[$i][$WIC_H_OBJECT])
	Local $hr = __WIC_HR($r)
	If $hr = 0 Then $aWIC_Handle[$i][$WIC_H_TEMP] = "" ; the temporary file becomes the deliverable
	_WIC_Close($hEnc)
	If $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	If Not FileMove($sTemp, $sOut, 1) Then
		Local $eMove = @error
		FileDelete($sTemp)
		Return SetError($WIC_ERR_FILE, $eMove, 0)
	EndIf
	Return SetError($WIC_ERR_NONE, 0, 1)
EndFunc   ;==>_WIC_EncoderCommit

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_SaveFrame
; Description ...: Saves ONE frame of a multi-frame file (GIF, TIFF...) to an image file.
; Syntax ........: _WIC_SaveFrame($h, $file[, $index = 0])
; Parameters ....: $h - Decoder handle from _WIC_Open.
;                  $file - Destination (BMP, PNG, JPEG, GIF or TIFF by extension).
;                  $index - 0-based frame index.
; Return values .: Success: 1.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_NOTFOUND / the error of _WIC_Save.
; Author ........: Numeric1
; Related .......: _WIC_Save, _WIC_Frame, _WIC_Info
; ===============================================================================================================================
Func _WIC_SaveFrame($h, $sFile, $iIndex = 0)
	Local $hFrame = _WIC_Frame($h, $iIndex)
	If $hFrame = 0 Then Return SetError(@error, @extended, 0)
	Local $b = _WIC_Save($hFrame, $sFile)
	Local $e = @error, $x = @extended
	_WIC_Close($hFrame)
	Return SetError($e, $x, $b)
EndFunc   ;==>_WIC_SaveFrame

; #FUNCTION# ====================================================================================================================
; Name ..........: _WIC_Save
; Description ...: Encodes a source to an image file: BMP, PNG, JPEG, GIF or TIFF, chosen by the extension.
; Syntax ........: _WIC_Save($h, $file[, $metadata])
; Parameters ....: $h - Decoder, frame, source or bitmap handle (a decoder saves its first frame).
;                  $file - Destination path; an existing file is replaced only when the encoding succeeds.
;                  $metadata - Optional 2D array [n][2] of metadata query strings and values, applied to the
;                  frame before it is committed (for example "/ifd/{ushort=270}" and "My title").
; Return values .: Success: 1.
;                  Failure: 0, with @error set to $WIC_ERR_HANDLE / $WIC_ERR_FORMAT (unknown extension or refused
;                  pixel format) / $WIC_ERR_FILE / $WIC_ERR_CALL / $WIC_ERR_HRESULT.
; Author ........: Numeric1
; Remarks .......: The destination directory must exist. The file is written under a temporary name and moved
;                  onto the destination at the end. The pixel format is negotiated with the encoder (JPEG gets
;                  24bppBGR, the others keep the source format when it is a common one, BGRA32 otherwise).
;                  GIF needs an indexed source in this version.
; Related .......: _WIC_Convert, _WIC_Open
; ===============================================================================================================================
Func _WIC_Save($h, $sFile, $aMetadata = 0, $iQuality = -1)
	Local $i = __WIC_Lookup($h)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	Local $sExt = StringLower(__WIC_Extension($sFile))
	Local $sContainer = __WIC_ContainerFor($sExt)
	If $sContainer = "" Then Return SetError($WIC_ERR_FORMAT, 0, 0)
	Local $pSource = 0, $bRelease = False
	If Not __WIC_SourceHandle($h, $pSource, $bRelease) Then Return SetError(@error, 0, 0)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError(@error, 0, 0)
	EndIf

	; size and format of the source
	Local $iW = 0, $iH = 0
	Local $hr = __WIC_GetSize($pSource, $iW, $iH)
	If $hr <> 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	Local $tSrcGuid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pSource, $S_GetPixelFormat), "ptr", $pSource, "ptr", DllStructGetPtr($tSrcGuid))
	$hr = __WIC_HR($r)
	If $hr <> 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	Local $sSrcFmt = __WIC_GuidText(DllStructGetPtr($tSrcGuid))

	; temporary destination, in the same directory
	Local $sTemp = $sFile & ".mf-" & @AutoItPID & ".tmp"
	FileDelete($sTemp)

	; encoder + stream + frame
	Local $tEnc = DllStructCreate("ptr"), $tStream = DllStructCreate("ptr"), $tFrame = DllStructCreate("ptr"), $tBag = DllStructCreate("ptr")
	Local $tContainer = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tContainer, $sContainer)
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateEncoder), "ptr", $pFactory, _
			"ptr", DllStructGetPtr($tContainer), "ptr", 0, "ptr", DllStructGetPtr($tEnc))
	$hr = __WIC_HR($r)
	Local $pEnc = DllStructGetData($tEnc, 1)
	If $hr <> 0 Or $pEnc = 0 Then
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateStream), "ptr", $pFactory, "ptr", DllStructGetPtr($tStream))
	$hr = __WIC_HR($r)
	Local $pStream = DllStructGetData($tStream, 1)
	If $hr <> 0 Or $pStream = 0 Then
		__WIC_Release($pEnc)
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pStream, $ST_InitializeFromFilename), "ptr", $pStream, _
			"wstr", $sTemp, "dword", 0x40000000) ; GENERIC_WRITE
	$hr = __WIC_HR($r)
	If $hr <> 0 Then
		__WIC_Release($pStream)
		__WIC_Release($pEnc)
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_FILE, $hr, 0)
	EndIf
	; WICBitmapEncoderNoCache (2) is the only cache option this encoder accepts: 0 and 1
	; answer WINCODEC_ERR_UNSUPPORTEDOPERATION (measured).
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pEnc, $E_Initialize), "ptr", $pEnc, "ptr", $pStream, "dword", $WIC_ENCODER_NO_CACHE)
	$hr = __WIC_HR($r)
	If $hr <> 0 Then
		__WIC_Release($pStream)
		__WIC_Release($pEnc)
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pEnc, $E_CreateNewFrame), "ptr", $pEnc, _
			"ptr", DllStructGetPtr($tFrame), "ptr", DllStructGetPtr($tBag))
	$hr = __WIC_HR($r)
	Local $pFrame = DllStructGetData($tFrame, 1), $pBag = DllStructGetData($tBag, 1)
	; the encoder options go into the bag before the frame is initialized
	If $hr = 0 Then $hr = __WIC_SetQuality($pBag, $iQuality, $sFile)
	; the frame must be initialized with the encoder options before SetSize
	If $hr = 0 And $pFrame <> 0 Then
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_Initialize), "ptr", $pFrame, "ptr", $pBag)
		$hr = __WIC_HR($r)
	EndIf
	If $pBag Then __WIC_Release($pBag)
	If $hr <> 0 Or $pFrame = 0 Then
		__WIC_Release($pStream)
		__WIC_Release($pEnc)
		If $bRelease Then __WIC_Release($pSource)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf

	; optional metadata, written through the frame's query writer
	Local $pMdW = 0
	If IsArray($aMetadata) Then
		Local $tMd = DllStructCreate("ptr")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_GetMetadataQueryWriter), "ptr", $pFrame, "ptr", DllStructGetPtr($tMd))
		If __WIC_HR($r) = 0 Then $pMdW = DllStructGetData($tMd, 1)
		If $pMdW Then
			For $k = 0 To UBound($aMetadata) - 1
				__WIC_SetMetadataValue($pMdW, $aMetadata[$k][0], $aMetadata[$k][1])
			Next
			__WIC_Release($pMdW)
		EndIf
	EndIf

	; negotiated pixel format
	Local $sTarget = "", $iPaletteTranslate = 0
	__WIC_TargetFormat($sExt, $sSrcFmt, $sTarget, $iPaletteTranslate)
	Local $tGuid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tGuid, $sTarget)
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_SetSize), "ptr", $pFrame, "dword", $iW, "dword", $iH)
	$hr = __WIC_HR($r)
	Local $hrFmt = 0
	If $hr = 0 Then
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_SetPixelFormat), "ptr", $pFrame, "ptr", DllStructGetPtr($tGuid))
		$hrFmt = __WIC_HR($r)
	EndIf
	Local $pToWrite = $pSource, $pConverted = 0
	If $hr = 0 And $hrFmt = 0 Then
		Local $sActual = __WIC_GuidText(DllStructGetPtr($tGuid))
		If $sActual <> $sSrcFmt Then
			; the encoder wants another format: convert before writing
			Local $tConv = DllStructCreate("ptr")
			$r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateFormatConverter), "ptr", $pFactory, "ptr", DllStructGetPtr($tConv))
			If __WIC_HR($r) = 0 Then
				$pConverted = DllStructGetData($tConv, 1)
				Local $tActual = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
				__WIC_FillGuid($tActual, $sActual)
				$r = DllCallAddress("long:stdcall", __WIC_Slot($pConverted, $C_Initialize), "ptr", $pConverted, "ptr", $pSource, _
						"ptr", DllStructGetPtr($tActual), "dword", 0, "ptr", 0, "double", 0, "dword", $iPaletteTranslate)
				If __WIC_HR($r) = 0 Then
					$pToWrite = $pConverted
				EndIf
			EndIf
		EndIf
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_WriteSource), "ptr", $pFrame, "ptr", $pToWrite, "ptr", 0)
		$hr = __WIC_HR($r)
	EndIf
	If $pConverted Then __WIC_Release($pConverted)
	If $hr = 0 Then
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_Commit), "ptr", $pFrame)
		$hr = __WIC_HR($r)
	EndIf
	__WIC_Release($pFrame)
	If $hr = 0 Then
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pEnc, $E_Commit), "ptr", $pEnc)
		$hr = __WIC_HR($r)
	EndIf
	__WIC_Release($pStream)
	__WIC_Release($pEnc)
	If $bRelease Then __WIC_Release($pSource)
	$iWIC_LastHR = $hr
	If $hr <> 0 Then
		FileDelete($sTemp)
		If $hrFmt <> 0 Then Return SetError($WIC_ERR_FORMAT, $hrFmt, 0)
		Return SetError($WIC_ERR_HRESULT, $hr, 0)
	EndIf
	If Not FileExists($sTemp) Then Return SetError($WIC_ERR_FILE, 0, 0)
	If Not FileMove($sTemp, $sFile, 1) Then
		Local $eMove = @error
		FileDelete($sTemp)
		Return SetError($WIC_ERR_FILE, $eMove, 0)
	EndIf
	Return SetError($WIC_ERR_NONE, 0, 1)
EndFunc   ;==>_WIC_Save

; =================================================================================================================================
; Internal functions
; =================================================================================================================================

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_HR
; Description ...: Normalizes a DllCall result into a numeric HRESULT. Returns the HRESULT.
; ===============================================================================================================================
Func __WIC_HR($r)
	If IsArray($r) Then Return Number($r[0])
	Return Number($r)
EndFunc   ;==>__WIC_HR

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_Hex
; Description ...: "0xXXXXXXXX" text of a signed HRESULT. Returns the text.
; ===============================================================================================================================
Func __WIC_Hex($iHR)
	Local $v = Int(Number($iHR))
	If $v < 0 Then $v += 0x100000000
	Return "0x" & StringUpper(Hex($v, 8))
EndFunc   ;==>__WIC_Hex

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_Slot
; Description ...: Address of one COM method of an object (vtable read from the object's memory). Returns the address,
;                  0 on failure.
; Remarks .......: Parameters: $pObject - IUnknown*; $iSlot - vtable index (QueryInterface = 0).
; ===============================================================================================================================
Func __WIC_Slot($pObject, $iSlot)
	If $pObject = 0 Then Return 0
	Local $tV = DllStructCreate("ptr", $pObject)
	If @error Then Return 0
	Local $pV = DllStructGetData($tV, 1)
	If $pV = 0 Then Return 0
	Local $tS = DllStructCreate("ptr", $pV + $iSlot * (@AutoItX64 ? 8 : 4))
	If @error Then Return 0
	Return DllStructGetData($tS, 1)
EndFunc   ;==>__WIC_Slot

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_Release
; Description ...: Calls IUnknown::Release. Returns the new reference count, 0 on failure.
; ===============================================================================================================================
Func __WIC_Release($pObject)
	If $pObject = 0 Then Return 0
	Local $pFn = __WIC_Slot($pObject, 2)
	If $pFn = 0 Then Return 0
	Local $r = DllCallAddress("ulong:stdcall", $pFn, "ptr", $pObject)
	If @error Then Return 0
	Return Number($r[0])
EndFunc   ;==>__WIC_Release

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_FillGuid
; Description ...: Writes 32 hexadecimal digits into a GUID structure. Returns none.
; ===============================================================================================================================
Func __WIC_FillGuid($tGuid, $sHex)
	DllStructSetData($tGuid, "Data1", Number("0x" & StringLeft($sHex, 8)))
	DllStructSetData($tGuid, "Data2", Number("0x" & StringMid($sHex, 9, 4)))
	DllStructSetData($tGuid, "Data3", Number("0x" & StringMid($sHex, 13, 4)))
	For $i = 1 To 8
		DllStructSetData($tGuid, "Data4", Number("0x" & StringMid($sHex, 17 + ($i - 1) * 2, 2)), $i)
	Next
EndFunc   ;==>__WIC_FillGuid

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_GuidText
; Description ...: Converts a GUID in memory into its usual text form "{8-4-4-4-12}". Returns "{NULL}" for a null pointer.
; Remarks .......: The 8 bytes of Data4 are written 2 + 6: the fourth group has four hex digits, the last one twelve.
; ===============================================================================================================================
; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_SetQuality
; Description ...: Writes ImageQuality (VT_R4, 0..1) into an encoder property bag.
; Return values .: 0 on success (or nothing to do), the HRESULT otherwise.
; ===============================================================================================================================
Func __WIC_SetQuality($pBag, $iQuality, $sFile)
	; only the JPEG family accepts ImageQuality: the PNG encoder fails later with E_FAIL
	Local $sExt = StringLower(__WIC_Extension($sFile))
	If $sExt <> ".jpg" And $sExt <> ".jpeg" And $sExt <> ".jpe" Then Return 0
	If $pBag = 0 Or $iQuality < 0 Or $iQuality > 100 Then Return 0
	Local $tPb = DllStructCreate("dword dwType; word vt; word cfType; dword dwHint; ptr pstrName; dword Data1; word Data2; word Data3; byte Data4[8]")
	Local $tName = DllStructCreate("wchar[16]")
	DllStructSetData($tName, 1, "ImageQuality")
	DllStructSetData($tPb, "pstrName", DllStructGetPtr($tName))
	DllStructSetData($tPb, "vt", 4) ; VT_R4
	Local $tVar = DllStructCreate("byte[32]")
	DllStructSetData(DllStructCreate("word", DllStructGetPtr($tVar)), 1, 4) ; VT_R4
	DllStructSetData(DllStructCreate("float", DllStructGetPtr($tVar) + 8), 1, $iQuality / 100)
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pBag, $PB2_Write), "ptr", $pBag, "dword", 1, _
			"ptr", DllStructGetPtr($tPb), "ptr", DllStructGetPtr($tVar))
	Return __WIC_HR($r)
EndFunc   ;==>__WIC_SetQuality

Func __WIC_GuidText($pGuid)
	If $pGuid = 0 Then Return "{NULL}"
	Local $t = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]", $pGuid)
	If @error Then Return "{invalid}"
	Local $s = "{" & Hex(DllStructGetData($t, "Data1"), 8) & "-" & Hex(DllStructGetData($t, "Data2"), 4) & _
			"-" & Hex(DllStructGetData($t, "Data3"), 4) & "-"
	For $i = 1 To 2
		$s &= Hex(DllStructGetData($t, "Data4", $i), 2)
	Next
	$s &= "-"
	For $i = 3 To 8
		$s &= Hex(DllStructGetData($t, "Data4", $i), 2)
	Next
	Return $s & "}"
EndFunc   ;==>__WIC_GuidText

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_CurrentThreadId
; Description ...: Win32 identifier of the calling thread. Returns the identifier, 0 on failure.
; ===============================================================================================================================
Func __WIC_CurrentThreadId()
	Local $a = DllCall("kernel32.dll", "dword", "GetCurrentThreadId")
	If @error Then Return 0
	Return Number($a[0])
EndFunc   ;==>__WIC_CurrentThreadId

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_NewGeneration
; Description ...: Fresh generation number for a reused slot. Returns the generation (1..0x7FFFFF).
; ===============================================================================================================================
Func __WIC_NewGeneration($iSlot)
	Local $iGen = 0
	Do
		$iWIC_LastGeneration += 1
		If $iWIC_LastGeneration > 0x7FFFFF Then $iWIC_LastGeneration = 1
		$iGen = $iWIC_LastGeneration
	Until $aWIC_Handle[$iSlot][$WIC_H_KIND] = $WIC_KIND_NONE Or $aWIC_Handle[$iSlot][$WIC_H_GENERATION] <> $iGen
	Return $iGen
EndFunc   ;==>__WIC_NewGeneration

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_HandleForSlot
; Description ...: Public handle of a slot: generation * 256 + slot. Returns the handle.
; ===============================================================================================================================
Func __WIC_HandleForSlot($iSlot)
	Return BitOR(BitShift($aWIC_Handle[$iSlot][$WIC_H_GENERATION], -8), $iSlot)
EndFunc   ;==>__WIC_HandleForSlot

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_Lookup
; Description ...: Validates a handle and, optionally, its kind. Returns the slot index, or -1.
; Remarks .......: $iWIC_ResolveError says why on failure: $WIC_ERR_HANDLE or $WIC_ERR_THREAD.
; ===============================================================================================================================
Func __WIC_Lookup($h, $iKind = $WIC_KIND_NONE)
	$iWIC_ResolveError = $WIC_ERR_HANDLE
	If Not IsInt($h) Or $h < 1 Then Return -1
	Local $iGen = BitShift(Int($h), 8)
	Local $iSlot = BitAND(Int($h), 0xFF)
	If $iSlot < 1 Or $iSlot > $WIC_MAX_HANDLES Then Return -1
	If $aWIC_Handle[$iSlot][$WIC_H_KIND] = $WIC_KIND_NONE Then Return -1
	If $aWIC_Handle[$iSlot][$WIC_H_GENERATION] <> $iGen Then Return -1
	If $aWIC_Handle[$iSlot][$WIC_H_THREAD] <> __WIC_CurrentThreadId() Then
		$iWIC_ResolveError = $WIC_ERR_THREAD
		Return -1
	EndIf
	If $iKind <> $WIC_KIND_NONE And $aWIC_Handle[$iSlot][$WIC_H_KIND] <> $iKind Then Return -1
	$iWIC_ResolveError = $WIC_ERR_NONE
	Return $iSlot
EndFunc   ;==>__WIC_Lookup

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_Attach
; Description ...: Stores a COM object in a free slot and returns its handle.
; ===============================================================================================================================
Func __WIC_Attach($pObject, $iKind, $sFile = "")
	If $pObject = 0 Then Return SetError($WIC_ERR_CALL, 0, 0)
	Local $iSlot = 0
	For $i = 1 To $WIC_MAX_HANDLES
		If $aWIC_Handle[$i][$WIC_H_KIND] = $WIC_KIND_NONE Then
			$iSlot = $i
			ExitLoop
		EndIf
	Next
	If $iSlot = 0 Then Return SetError($WIC_ERR_FULL, 0, 0)
	For $c = 0 To $WIC_H_COLS - 1
		$aWIC_Handle[$iSlot][$c] = 0
	Next
	$aWIC_Handle[$iSlot][$WIC_H_OBJECT] = $pObject
	$aWIC_Handle[$iSlot][$WIC_H_KIND] = $iKind
	$aWIC_Handle[$iSlot][$WIC_H_FILE] = $sFile
	$aWIC_Handle[$iSlot][$WIC_H_GENERATION] = __WIC_NewGeneration($iSlot)
	$aWIC_Handle[$iSlot][$WIC_H_THREAD] = __WIC_CurrentThreadId()
	$iWIC_OpenCount += 1
	Return SetError($WIC_ERR_NONE, 0, __WIC_HandleForSlot($iSlot))
EndFunc   ;==>__WIC_Attach

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_Factory
; Description ...: Creates the IWICImagingFactory once and returns its pointer (0 on failure).
; ===============================================================================================================================
Func __WIC_Factory()
	If $pWIC_Factory <> 0 Then Return $pWIC_Factory
	If $iWIC_StartupRef = 0 Then Return SetError($WIC_ERR_STATE, 0, 0)
	Local $tCls = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tCls, $sCLSID_WICImagingFactory)
	Local $tIid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tIid, $sIID_IWICImagingFactory)
	Local $tF = DllStructCreate("ptr")
	Local $r = DllCall("ole32.dll", "long:stdcall", "CoCreateInstance", "ptr", DllStructGetPtr($tCls), _
			"ptr", 0, "dword", 1, "ptr", DllStructGetPtr($tIid), "ptr", DllStructGetPtr($tF))
	Local $e = @error, $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $e Then Return SetError($WIC_ERR_CALL, $e, 0)
	If $hr <> 0 Or DllStructGetData($tF, 1) = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	$pWIC_Factory = DllStructGetData($tF, 1)
	Return $pWIC_Factory
EndFunc   ;==>__WIC_Factory

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_SourceHandle
; Description ...: Resolves a handle to a usable IWICBitmapSource. A decoder gives its first frame (then $bRelease is
;                  True and the caller must release it); every other kind gives the object itself.
; Remarks .......: Sets @error to the resolve error ($WIC_ERR_HANDLE / $WIC_ERR_THREAD) on failure.
; ===============================================================================================================================
Func __WIC_SourceHandle($h, ByRef $pSource, ByRef $bRelease)
	$pSource = 0
	$bRelease = False
	Local $i = __WIC_Lookup($h)
	If $i = -1 Then Return SetError($iWIC_ResolveError, 0, 0)
	If $aWIC_Handle[$i][$WIC_H_KIND] = $WIC_KIND_DECODER Then
		Local $tFrame = DllStructCreate("ptr")
		Local $r = DllCallAddress("long:stdcall", __WIC_Slot($aWIC_Handle[$i][$WIC_H_OBJECT], $D_GetFrame), _
				"ptr", $aWIC_Handle[$i][$WIC_H_OBJECT], "dword", 0, "ptr", DllStructGetPtr($tFrame))
		Local $hr = __WIC_HR($r)
		$iWIC_LastHR = $hr
		If $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, 0, 0)
		$pSource = DllStructGetData($tFrame, 1)
		$bRelease = True
	Else
		$pSource = $aWIC_Handle[$i][$WIC_H_OBJECT]
	EndIf
	If $pSource = 0 Then Return SetError($WIC_ERR_CALL, 0, 0)
	Return 1
EndFunc   ;==>__WIC_SourceHandle

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_GuidKey
; Description ...: Normalizes a GUID given as canonical text or 32 hexadecimal digits. Returns 32 uppercase digits, or "".
; ===============================================================================================================================
Func __WIC_GuidKey($sGuid)
	Local $s = StringUpper(StringStripWS(String($sGuid), 8))
	$s = StringReplace($s, "{", "")
	$s = StringReplace($s, "}", "")
	$s = StringReplace($s, "-", "")
	If StringLen($s) <> 32 Then Return ""
	If StringRegExp($s, "[^0-9A-F]") Then Return ""
	Return $s
EndFunc   ;==>__WIC_GuidKey

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_ComponentInfoFromPtr
; Description ...: Reads every field of an IWICComponentInfo pointer into an array indexable by $WIC_COMP_*.
;                  The caller keeps ownership of $pInfo.
; ===============================================================================================================================
Func __WIC_ComponentInfoFromPtr($pInfo)
	Local $aOut[$WIC_COMP_COLS]
	Local $tD = DllStructCreate("dword")
	If __WIC_HR(DllCallAddress("long:stdcall", __WIC_Slot($pInfo, $CI_GetComponentType), "ptr", $pInfo, "ptr", DllStructGetPtr($tD))) = 0 Then $aOut[$WIC_COMP_TYPE] = DllStructGetData($tD, 1)
	Local $tG = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	If __WIC_HR(DllCallAddress("long:stdcall", __WIC_Slot($pInfo, $CI_GetCLSID), "ptr", $pInfo, "ptr", DllStructGetPtr($tG))) = 0 Then $aOut[$WIC_COMP_CLSID] = __WIC_GuidText(DllStructGetPtr($tG))
	$aOut[$WIC_COMP_AUTHOR] = __WIC_ComponentString($pInfo, $CI_GetAuthor)
	$aOut[$WIC_COMP_VERSION] = __WIC_ComponentString($pInfo, $CI_GetVersion)
	$aOut[$WIC_COMP_SPEC_VERSION] = __WIC_ComponentString($pInfo, $CI_GetSpecVersion)
	$aOut[$WIC_COMP_FRIENDLY_NAME] = __WIC_ComponentString($pInfo, $CI_GetFriendlyName)
	Return $aOut
EndFunc   ;==>__WIC_ComponentInfoFromPtr

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_ComponentString
; Description ...: Reads one WCHAR** method of IWICComponentInfo (author, friendly name) and frees the string.
;                  Returns the text, "" on failure.
; ===============================================================================================================================
Func __WIC_ComponentString($pInfo, $iSlot)
	; [in, out] buffer: the component reallocates it, so it must come from CoTaskMemAlloc.
	Local $aMem = DllCall("ole32.dll", "ptr:stdcall", "CoTaskMemAlloc", "ulong_ptr", 4096)
	If @error Or $aMem[0] = 0 Then Return ""
	Local $pBuf = $aMem[0], $tActual = DllStructCreate("dword")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pInfo, $iSlot), "ptr", $pInfo, "dword", 2048, _
			"ptr", $pBuf, "ptr", DllStructGetPtr($tActual))
	Local $s = ""
	If Not @error And __WIC_HR($r) = 0 Then $s = __WIC_WideText($pBuf)
	DllCall("ole32.dll", "none:stdcall", "CoTaskMemFree", "ptr", $pBuf)
	Return $s
EndFunc   ;==>__WIC_ComponentString

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_FrameWrite
; Description ...: Sizes, negotiates the pixel format, optionally writes metadata, then writes the source into an
;                  IWICBitmapFrameEncode and commits it. Returns the hRESULT (0 = success).
; Remarks .......: Parameters: $pFrame - IWICBitmapFrameEncode*; $pSource - IWICBitmapSource*; $aMetadata - 0 or
;                  [n][2] query/value rows; $sExt - destination extension, for the JPEG special case.
; ===============================================================================================================================
Func __WIC_FrameWrite($pFrame, $pSource, $aMetadata, $sExt)
	Local $iW = 0, $iH = 0
	Local $hr = __WIC_GetSize($pSource, $iW, $iH)
	If $hr <> 0 Then Return $hr
	Local $tSrcGuid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pSource, $S_GetPixelFormat), "ptr", $pSource, "ptr", DllStructGetPtr($tSrcGuid))
	$hr = __WIC_HR($r)
	If $hr <> 0 Then Return $hr
	Local $sSrcFmt = __WIC_GuidText(DllStructGetPtr($tSrcGuid))
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_SetSize), "ptr", $pFrame, "dword", $iW, "dword", $iH)
	$hr = __WIC_HR($r)
	If $hr <> 0 Then Return $hr
	Local $sTarget = "", $iPaletteTranslate = 0
	__WIC_TargetFormat($sExt, $sSrcFmt, $sTarget, $iPaletteTranslate)
	Local $tGuid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	__WIC_FillGuid($tGuid, $sTarget)
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_SetPixelFormat), "ptr", $pFrame, "ptr", DllStructGetPtr($tGuid))
	$hr = __WIC_HR($r)
	If $hr <> 0 Then Return $hr
	Local $sActual = __WIC_GuidText(DllStructGetPtr($tGuid))
	Local $pToWrite = $pSource, $pConverted = 0
	If $sActual <> $sSrcFmt Then
		Local $pFactory = __WIC_Factory()
		Local $tConv = DllStructCreate("ptr")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateFormatConverter), "ptr", $pFactory, "ptr", DllStructGetPtr($tConv))
		If __WIC_HR($r) = 0 Then
			$pConverted = DllStructGetData($tConv, 1)
			Local $tActual = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
			__WIC_FillGuid($tActual, $sActual)
			$r = DllCallAddress("long:stdcall", __WIC_Slot($pConverted, $C_Initialize), "ptr", $pConverted, "ptr", $pSource, _
					"ptr", DllStructGetPtr($tActual), "dword", 0, "ptr", 0, "double", 0, "dword", $iPaletteTranslate)
			If __WIC_HR($r) = 0 Then $pToWrite = $pConverted
		EndIf
	EndIf
	If IsArray($aMetadata) Then
		Local $tMd = DllStructCreate("ptr")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_GetMetadataQueryWriter), "ptr", $pFrame, "ptr", DllStructGetPtr($tMd))
		Local $pMd = __WIC_HR($r) = 0 ? DllStructGetData($tMd, 1) : 0
		If $pMd Then
			For $k = 0 To UBound($aMetadata) - 1
				__WIC_SetMetadataValue($pMd, $aMetadata[$k][0], $aMetadata[$k][1])
			Next
			__WIC_Release($pMd)
		EndIf
	EndIf
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_WriteSource), "ptr", $pFrame, "ptr", $pToWrite, "ptr", 0)
	$hr = __WIC_HR($r)
	If $pConverted Then __WIC_Release($pConverted)
	If $hr <> 0 Then Return $hr
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, $FE_Commit), "ptr", $pFrame)
	Return __WIC_HR($r)
EndFunc   ;==>__WIC_FrameWrite

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_TargetFormat
; Description ...: Pixel format to negotiate with an encoder for a destination extension. Returns none; fills
;                  $sTarget (pixel format GUID) and $iPaletteTranslate (palette translation of the converter).
; Remarks .......: JPEG takes 24bppBGR, GIF takes 8bppIndexed with the fixed halftone palette, the others keep
;                  the source format when it is a common one and fall back to BGRA32.
; ===============================================================================================================================
Func __WIC_TargetFormat($sExt, $sSrcFmt, ByRef $sTarget, ByRef $iPaletteTranslate)
	$iPaletteTranslate = 0
	If $sExt = ".jpg" Or $sExt = ".jpeg" Then
		$sTarget = $WIC_FMT_BGR24
		Return
	EndIf
	If $sExt = ".gif" Then
		$sTarget = $WIC_FMT_INDEXED8
		$iPaletteTranslate = 3 ; WICBitmapPaletteTypeFixedHalftone8
		Return
	EndIf
	$sTarget = $WIC_FMT_BGRA32
	If $sSrcFmt = $WIC_FMT_BGRA32 Or $sSrcFmt = $WIC_FMT_BGR32 Or $sSrcFmt = $WIC_FMT_BGR24 Or $sSrcFmt = $WIC_FMT_PBGRA32 Then $sTarget = $sSrcFmt
EndFunc   ;==>__WIC_TargetFormat

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_ReadColorProfile
; Description ...: Reads one ICC profile from the colour contexts of a frame. Returns the profile bytes ("" with
;                  @error when there is none).
; Remarks .......: GetColorContexts is called twice: once with no array to count, once with the contexts.
;                  Every context is released before returning.
; ===============================================================================================================================
Func __WIC_ReadColorProfile($pFrame, $iIndex)
	Local $tCount = DllStructCreate("dword")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, 9), "ptr", $pFrame, "dword", 0, "ptr", 0, _
			"ptr", DllStructGetPtr($tCount))
	Local $hr = __WIC_HR($r)
	Local $n = DllStructGetData($tCount, 1)
	If @error Or $hr <> 0 Then Return SetError($WIC_ERR_HRESULT, $hr, "")
	If $n = 0 Then Return SetError($WIC_ERR_NOTFOUND, 0, "")
	If $iIndex < 0 Or $iIndex >= $n Then Return SetError($WIC_ERR_ARG, 0, "")
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, "")
	Local $aPtr[$n], $tPtr = DllStructCreate("ptr[" & $n & "]")
	For $k = 0 To $n - 1
		Local $tCtx = DllStructCreate("ptr")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $F_CreateColorContext), "ptr", $pFactory, "ptr", DllStructGetPtr($tCtx))
		$hr = __WIC_HR($r)
		If @error Or $hr <> 0 Or DllStructGetData($tCtx, 1) = 0 Then
			__WIC_ReleaseContexts($tPtr, $k)
			Return SetError($WIC_ERR_HRESULT, $hr, "")
		EndIf
		$aPtr[$k] = DllStructGetData($tCtx, 1)
		DllStructSetData($tPtr, 1, $aPtr[$k], $k + 1)
	Next
	Local $tActual = DllStructCreate("dword")
	$r = DllCallAddress("long:stdcall", __WIC_Slot($pFrame, 9), "ptr", $pFrame, "dword", $n, "ptr", DllStructGetPtr($tPtr), _
			"ptr", DllStructGetPtr($tActual))
	$hr = __WIC_HR($r)
	If @error Or $hr <> 0 Then
		__WIC_ReleaseContexts($tPtr, $n)
		Return SetError($WIC_ERR_HRESULT, $hr, "")
	EndIf
	Local $pCtx = $aPtr[$iIndex]
	Local $sProfile = ""
	Local $tType = DllStructCreate("dword")
	If __WIC_HR(DllCallAddress("long:stdcall", __WIC_Slot($pCtx, 6), "ptr", $pCtx, "ptr", DllStructGetPtr($tType))) = 0 _
			And DllStructGetData($tType, 1) = 1 Then ; WICColorContextProfile
		Local $tSize = DllStructCreate("dword")
		$r = DllCallAddress("long:stdcall", __WIC_Slot($pCtx, 7), "ptr", $pCtx, "dword", 0, "ptr", 0, "ptr", DllStructGetPtr($tSize))
		Local $iSize = DllStructGetData($tSize, 1)
		If __WIC_HR($r) = $WIC_HR_WINCODEC_ERR_INSUFFICIENTBUFFER Or $iSize > 0 Then
			Local $tData = DllStructCreate("byte[" & $iSize & "]"), $tActual2 = DllStructCreate("dword")
			$r = DllCallAddress("long:stdcall", __WIC_Slot($pCtx, 7), "ptr", $pCtx, "dword", $iSize, "ptr", DllStructGetPtr($tData), _
					"ptr", DllStructGetPtr($tActual2))
			If __WIC_HR($r) = 0 Then $sProfile = DllStructGetData($tData, 1)
		EndIf
	Else
		__WIC_ReleaseContexts($tPtr, $n)
		Return SetError($WIC_ERR_NOTFOUND, 0, "")
	EndIf
	__WIC_ReleaseContexts($tPtr, $n)
	If $sProfile = "" Then Return SetError($WIC_ERR_HRESULT, __WIC_HR($r), "")
	Return SetError($WIC_ERR_NONE, 0, $sProfile)
EndFunc   ;==>__WIC_ReadColorProfile

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_ReleaseContexts
; Description ...: Releases the first $c IWICColorContext pointers of a pointer array. Returns none.
; ===============================================================================================================================
Func __WIC_ReleaseContexts($tPtr, $c)
	For $k = 1 To $c
		__WIC_Release(DllStructGetData($tPtr, 1, $k))
	Next
EndFunc   ;==>__WIC_ReleaseContexts

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_MetadataReader
; Description ...: Metadata query reader of a decoder or frame handle. Returns 1 with $pReader (the caller releases it),
;                  0 with @error when the handle has none.
; Remarks .......: Slot 8 is GetMetadataQueryReader on both IWICBitmapDecoder and IWICBitmapFrameDecode.
; ===============================================================================================================================
Func __WIC_MetadataReader($i, ByRef $pReader)
	$pReader = 0
	Local $iKind = $aWIC_Handle[$i][$WIC_H_KIND]
	If $iKind <> $WIC_KIND_DECODER And $iKind <> $WIC_KIND_FRAME Then Return SetError($WIC_ERR_NOT_SUPPORTED, 0, 0)
	Local $tR = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($aWIC_Handle[$i][$WIC_H_OBJECT], 8), _
			"ptr", $aWIC_Handle[$i][$WIC_H_OBJECT], "ptr", DllStructGetPtr($tR))
	Local $hr = __WIC_HR($r)
	If @error Or $hr <> 0 Or DllStructGetData($tR, 1) = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	$pReader = DllStructGetData($tR, 1)
	Return 1
EndFunc   ;==>__WIC_MetadataReader

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_SetMetadataValue
; Description ...: Writes one metadata value through an IWICMetadataQueryWriter. Returns the hRESULT.
; Remarks .......: A string becomes VT_LPWSTR pointing to a local wide buffer (not CoTaskMemAlloc: the writer
;                  copies the value, and nothing here is ever passed to PropVariantClear).
; ===============================================================================================================================
Func __WIC_SetMetadataValue($pWriter, $sQuery, $vValue)
	Local $tPV = DllStructCreate("byte[32]")
	Local $pPV = DllStructGetPtr($tPV)
	Local $tWide = 0
	If IsString($vValue) Then
		DllStructSetData(DllStructCreate("word", $pPV), 1, 31) ; VT_LPWSTR
		$tWide = DllStructCreate("wchar[" & (StringLen($vValue) + 1) & "]")
		DllStructSetData($tWide, 1, $vValue)
		DllStructSetData(DllStructCreate("ptr", $pPV + 8), 1, DllStructGetPtr($tWide))
	ElseIf IsBool($vValue) Then
		DllStructSetData(DllStructCreate("word", $pPV), 1, 11) ; VT_BOOL
		DllStructSetData(DllStructCreate("word", $pPV + 8), 1, $vValue ? 0xFFFF : 0)
	ElseIf IsFloat($vValue) Then
		DllStructSetData(DllStructCreate("word", $pPV), 1, 5) ; VT_R8
		DllStructSetData(DllStructCreate("double", $pPV + 8), 1, $vValue)
	Else
		Local $i = Int($vValue)
		If $i < 0 Then
			DllStructSetData(DllStructCreate("word", $pPV), 1, 3) ; VT_I4
			DllStructSetData(DllStructCreate("dword", $pPV + 8), 1, $i)
		ElseIf $i <= 0xFFFFFFFF Then
			DllStructSetData(DllStructCreate("word", $pPV), 1, 19) ; VT_UI4
			DllStructSetData(DllStructCreate("dword", $pPV + 8), 1, $i)
		Else
			DllStructSetData(DllStructCreate("word", $pPV), 1, 21) ; VT_UI8
			DllStructSetData(DllStructCreate("uint64", $pPV + 8), 1, $i)
		EndIf
	EndIf
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pWriter, $MDQW_SetMetadataByName), "ptr", $pWriter, _
			"wstr", $sQuery, "ptr", $pPV)
	Return __WIC_HR($r)
EndFunc   ;==>__WIC_SetMetadataValue

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_WideText
; Description ...: Reads a NUL-terminated UTF-16 string from native memory. Returns the text ("" for a null pointer).
; ===============================================================================================================================
Func __WIC_WideText($p)
	If $p = 0 Then Return ""
	Local $n = DllCall("kernel32.dll", "int", "lstrlenW", "ptr", $p)
	If @error Or $n[0] <= 0 Then Return ""
	Return DllStructGetData(DllStructCreate("wchar[" & ($n[0] + 1) & "]", $p), 1)
EndFunc   ;==>__WIC_WideText

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_PropVariant
; Description ...: Converts a PROPVARIANT to an AutoIt value. Returns a string, a number or a boolean; "" for an
;                  empty variant; "<vt N>" for a type the library does not decode.
; Remarks .......: The union starts at offset 8 on both architectures; a vector of strings stores its count at
;                  8 then its pointer array at 12 (x86) or 16 (x64). The caller clears the variant.
; ===============================================================================================================================
Func __WIC_PropVariant($tPV)
	Local $pPV = DllStructGetPtr($tPV)
	Local $vt = DllStructGetData(DllStructCreate("word", $pPV), 1)
	Local $pStr = 0
	Switch $vt
		Case 0, 1
			Return ""
		Case 31, 8
			Return __WIC_WideText(DllStructGetData(DllStructCreate("ptr", $pPV + 8), 1))
		Case 30
			$pStr = DllStructGetData(DllStructCreate("ptr", $pPV + 8), 1)
			If $pStr = 0 Then Return ""
			Local $n = DllCall("kernel32.dll", "int", "lstrlenA", "ptr", $pStr)
			If @error Or $n[0] <= 0 Then Return ""
			Return DllStructGetData(DllStructCreate("char[" & ($n[0] + 1) & "]", $pStr), 1)
		Case 19, 3, 22, 23
			Return DllStructGetData(DllStructCreate("dword", $pPV + 8), 1)
		Case 2, 18
			Return DllStructGetData(DllStructCreate("word", $pPV + 8), 1)
		Case 11
			Return (DllStructGetData(DllStructCreate("word", $pPV + 8), 1) <> 0)
		Case 16
			Return DllStructGetData(DllStructCreate("byte", $pPV + 8), 1)
		Case 17
			Return DllStructGetData(DllStructCreate("ubyte", $pPV + 8), 1)
		Case 20, 21
			Return DllStructGetData(DllStructCreate("int64", $pPV + 8), 1)
		Case 5, 7
			Return DllStructGetData(DllStructCreate("double", $pPV + 8), 1)
		Case 4
			Return DllStructGetData(DllStructCreate("float", $pPV + 8), 1)
		Case 65
			Return "<binary " & DllStructGetData(DllStructCreate("dword", $pPV + 8), 1) & " bytes>"
		Case 4127, 4104, 4126
			Local $c = DllStructGetData(DllStructCreate("dword", $pPV + 8), 1)
			Local $pp = DllStructGetData(DllStructCreate("ptr", $pPV + 8 + (@AutoItX64 ? 8 : 4)), 1)
			If $pp = 0 Or $c = 0 Then Return ""
			Local $sAll = ""
			For $k = 0 To $c - 1
				Local $pEl = DllStructGetData(DllStructCreate("ptr", $pp + $k * (@AutoItX64 ? 8 : 4)), 1)
				If $pEl = 0 Then ContinueLoop
				If $k > 0 Then $sAll &= "; "
				$sAll &= __WIC_WideText($pEl)
			Next
			Return $sAll
	EndSwitch
	Return "<vt " & $vt & ">"
EndFunc   ;==>__WIC_PropVariant

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_GetSize
; Description ...: Calls GetSize(UINT*, UINT*) - TWO separate output pointers - and returns the hRESULT.
; Remarks .......: Parameters: $pObject - IWICBitmapSource* or IWICBitmapLock*; $iW, $iH - [out] dimensions.
;                  The same slot 3 serves both interfaces.
; ===============================================================================================================================
Func __WIC_GetSize($pObject, ByRef $iW, ByRef $iH)
	Local $tSize = DllStructCreate("dword w; dword h")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pObject, $S_GetSize), "ptr", $pObject, _
			"ptr", DllStructGetPtr($tSize), "ptr", DllStructGetPtr($tSize) + 4)
	If @error Then Return $WIC_HR_E_FAIL
	$iW = DllStructGetData($tSize, "w")
	$iH = DllStructGetData($tSize, "h")
	Return __WIC_HR($r)
EndFunc   ;==>__WIC_GetSize

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_ReadSourceInfo
; Description ...: Fills the size and format columns of an info array from an IWICBitmapSource. Returns 1 on success.
; ===============================================================================================================================
Func __WIC_ReadSourceInfo($pSource, ByRef $aOut)
	Local $iW = 0, $iH = 0
	Local $hr = __WIC_GetSize($pSource, $iW, $iH)
	$iWIC_LastHR = $hr
	If $hr <> 0 Then Return 0
	$aOut[$WIC_INFO_WIDTH] = $iW
	$aOut[$WIC_INFO_HEIGHT] = $iH
	Local $tGuid = DllStructCreate("dword Data1; word Data2; word Data3; byte Data4[8]")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pSource, $S_GetPixelFormat), "ptr", $pSource, "ptr", DllStructGetPtr($tGuid))
	$hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If $hr <> 0 Then Return 0
	$aOut[$WIC_INFO_FORMAT] = __WIC_GuidText(DllStructGetPtr($tGuid))
	$aOut[$WIC_INFO_FORMAT_NAME] = __WIC_FormatName($aOut[$WIC_INFO_FORMAT])
	Return 1
EndFunc   ;==>__WIC_ReadSourceInfo

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_NewTransform
; Description ...: Creates a transform object from the factory and returns its pointer, 0 on failure.
; ===============================================================================================================================
Func __WIC_NewTransform($iFactorySlot)
	Local $pFactory = __WIC_Factory()
	If $pFactory = 0 Then Return SetError(@error, 0, 0)
	Local $tT = DllStructCreate("ptr")
	Local $r = DllCallAddress("long:stdcall", __WIC_Slot($pFactory, $iFactorySlot), "ptr", $pFactory, "ptr", DllStructGetPtr($tT))
	Local $hr = __WIC_HR($r)
	Local $pT = DllStructGetData($tT, 1)
	If $hr <> 0 Or $pT = 0 Then Return SetError($WIC_ERR_HRESULT, $hr, 0)
	Return $pT
EndFunc   ;==>__WIC_NewTransform

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_FinishTransform
; Description ...: Checks the Initialize hRESULT, releases the transform on failure, or stores it as a source handle.
; ===============================================================================================================================
Func __WIC_FinishTransform($pT, $r)
	Local $hr = __WIC_HR($r)
	$iWIC_LastHR = $hr
	If @error Or $hr <> 0 Then
		__WIC_Release($pT)
		Return SetError(@error ? $WIC_ERR_CALL : $WIC_ERR_HRESULT, @error ? @error : $hr, 0)
	EndIf
	Local $h = __WIC_Attach($pT, $WIC_KIND_SOURCE)
	Return SetError(@error, 0, $h)
EndFunc   ;==>__WIC_FinishTransform

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_Stride
; Description ...: Minimum stride in bytes for a width and a pixel format GUID. Returns 0 for an unknown format.
; ===============================================================================================================================
Func __WIC_Stride($iWidth, $sGuid)
	Local $sKey = __WIC_PixelGuid($sGuid)
	If $sKey = "" Then Return 0
	Switch $sKey
		Case $WIC_FMT_INDEXED8
			Return $iWidth
		Case $WIC_FMT_INDEXED1, $WIC_FMT_BLACKWHITE
			Return Int(($iWidth + 7) / 8)
		Case $WIC_FMT_GRAY16
			Return $iWidth * 2
		Case $WIC_FMT_BGR24
			Return $iWidth * 3
		Case $WIC_FMT_BGR32, $WIC_FMT_BGRA32, $WIC_FMT_PBGRA32, $WIC_FMT_RGBA32, $WIC_FMT_GRAY32FLOAT
			Return $iWidth * 4
		Case $WIC_FMT_RGB48
			Return $iWidth * 6
		Case $WIC_FMT_RGBA64
			Return $iWidth * 8
		Case $WIC_FMT_RGBA128FLOAT
			Return $iWidth * 16
		Case Else
			Return 0
	EndSwitch
EndFunc   ;==>__WIC_Stride

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_FormatName
; Description ...: Short name of a pixel format GUID. Returns the GUID text when unknown.
; ===============================================================================================================================
Func __WIC_FormatName($sGuid)
	; accept both the GUID text and the 32 hexadecimal form
	Local $sKey = __WIC_PixelGuid($sGuid)
	If $sKey = "" Then Return $sGuid
	Switch $sKey
		Case $WIC_FMT_INDEXED1
			Return "INDEXED1"
		Case $WIC_FMT_INDEXED8
			Return "INDEXED8"
		Case $WIC_FMT_BLACKWHITE
			Return "BLACKWHITE"
		Case $WIC_FMT_GRAY16
			Return "GRAY16"
		Case $WIC_FMT_BGR24
			Return "BGR24"
		Case $WIC_FMT_BGR32
			Return "BGR32"
		Case $WIC_FMT_BGRA32
			Return "BGRA32"
		Case $WIC_FMT_PBGRA32
			Return "PBGRA32"
		Case $WIC_FMT_GRAY32FLOAT
			Return "GRAY32FLOAT"
		Case $WIC_FMT_RGB48
			Return "RGB48"
		Case $WIC_FMT_RGBA64
			Return "RGBA64"
		Case $WIC_FMT_RGBA128FLOAT
			Return "RGBA128FLOAT"
		Case $WIC_FMT_RGBA32
			Return "RGBA32"
		Case Else
			Return $sGuid
	EndSwitch
EndFunc   ;==>__WIC_FormatName

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_PixelGuid
; Description ...: Normalizes a pixel format given as a name or as GUID text. Returns 32 hex digits, "" if unknown.
; ===============================================================================================================================
Func __WIC_PixelGuid($sFormat)
	Local $s = StringUpper(StringStripWS(String($sFormat), 8))
	$s = StringReplace($s, "{", "")
	$s = StringReplace($s, "}", "")
	$s = StringReplace($s, "-", "")
	If StringLen($s) = 32 And Not StringRegExp($s, "[^0-9A-F]") Then Return $s
	Switch $s
		Case "BGRA32", "32BPPBGRA"
			Return $WIC_FMT_BGRA32
		Case "BGR32", "32BPPBGR"
			Return $WIC_FMT_BGR32
		Case "PBGRA32", "32BPPPBGRA"
			Return $WIC_FMT_PBGRA32
		Case "BGR24", "24BPPBGR"
			Return $WIC_FMT_BGR24
		Case "INDEXED8", "8BPPINDEXED"
			Return $WIC_FMT_INDEXED8
		Case "INDEXED1", "1BPPINDEXED"
			Return $WIC_FMT_INDEXED1
		Case "BLACKWHITE"
			Return $WIC_FMT_BLACKWHITE
		Case "GRAY16", "16BPPGRAY"
			Return $WIC_FMT_GRAY16
		Case "GRAY32FLOAT", "32BPPGRAYFLOAT"
			Return $WIC_FMT_GRAY32FLOAT
		Case "RGB48", "48BPPRGB"
			Return $WIC_FMT_RGB48
		Case "RGBA64", "64BPPRGBA"
			Return $WIC_FMT_RGBA64
		Case "RGBA128FLOAT", "128BPPRGBAFLOAT"
			Return $WIC_FMT_RGBA128FLOAT
		Case "RGBA32", "32BPPRGBA"
			Return $WIC_FMT_RGBA32
		Case Else
			Return ""
	EndSwitch
EndFunc   ;==>__WIC_PixelGuid

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_Extension
; Description ...: Extension of a path, with its dot (".png"), "" when there is none.
; ===============================================================================================================================
Func __WIC_Extension($sPath)
	Local $iDot = StringInStr($sPath, ".", 0, -1)
	If $iDot <= 0 Then Return ""
	Return StringMid($sPath, $iDot)
EndFunc   ;==>__WIC_Extension

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_ContainerFor
; Description ...: Container format GUID for an extension. Returns "" for an unknown extension.
; ===============================================================================================================================
Func __WIC_ContainerFor($sExt)
	Switch $sExt
		Case ".bmp", ".dib"
			Return $WIC_CONTAINER_BMP
		Case ".png"
			Return $WIC_CONTAINER_PNG
		Case ".jpg", ".jpeg", ".jpe"
			Return $WIC_CONTAINER_JPEG
		Case ".gif"
			Return $WIC_CONTAINER_GIF
		Case ".tif", ".tiff"
			Return $WIC_CONTAINER_TIFF
		Case Else
			Return ""
	EndSwitch
EndFunc   ;==>__WIC_ContainerFor

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_KindName
; Description ...: Text of a handle kind, as shown in _WIC_Info.
; ===============================================================================================================================
Func __WIC_KindName($iKind)
	Switch $iKind
		Case $WIC_KIND_DECODER
			Return "Decoder"
		Case $WIC_KIND_FRAME
			Return "Frame"
		Case $WIC_KIND_SOURCE
			Return "Source"
		Case $WIC_KIND_BITMAP
			Return "Bitmap"
		Case Else
			Return "None"
	EndSwitch
EndFunc   ;==>__WIC_KindName

; #INTERNAL_USE_ONLY# ===========================================================================================================
; Name ..........: __WIC_AtExit
; Description ...: Releases what is still open when the script exits. Returns none.
; ===============================================================================================================================
Func __WIC_AtExit()
	For $i = 1 To $WIC_MAX_HANDLES
		If $aWIC_Handle[$i][$WIC_H_KIND] <> $WIC_KIND_NONE Then _WIC_Close(__WIC_HandleForSlot($i))
	Next
	If $pWIC_Factory Then
		__WIC_Release($pWIC_Factory)
		$pWIC_Factory = 0
	EndIf
	If $iWIC_StartupRef > 0 Then
		$iWIC_StartupRef = 0
		If $bWIC_ComInit Then
			DllCall("ole32.dll", "none", "CoUninitialize")
			$bWIC_ComInit = False
		EndIf
	EndIf
EndFunc   ;==>__WIC_AtExit
