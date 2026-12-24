# IWICImaging.au3 - images in pure AutoIt with the Windows Imaging Component

**Version 0.7.0** - AutoIt 3.3.16+, Windows 7 or later, x86 and x64, 2026-12-24.

An AutoIt UDF that drives the COM vtables of the Windows Imaging Component (`windowscodecs.dll`) directly through `DllCallAddress`: no `ObjCreate`, no SDK, no binary to ship, nothing to register. Only DLLs already present in Windows are used (windowscodecs, ole32, kernel32).

## What it does (0.7.0)

47 public functions.

* **Lifetime and diagnostics**: `_WIC_Startup` / `_WIC_Shutdown` (nested, idempotent), `_WIC_Version`, `_WIC_LastError`, `_WIC_LastErrorText`, `_WIC_ErrorText`, `_WIC_Ptr` (raw COM pointer for interop with another UDF, for example Direct2D).
* **Decoding**: `_WIC_Open` a file, `_WIC_OpenFromMemory`, `_WIC_Info` (kind, frames, container, size, pixel format), `_WIC_Frame` for multi-frame images, `_WIC_GetThumbnail` / `_WIC_GetPreview` (embedded images), `_WIC_Size`, `_WIC_PixelFormat`.
* **Installed components**: `_WIC_ComponentInfo` (one CLSID: type, author, version, spec version, friendly name) and `_WIC_EnumComponents([$types])` (every installed decoder, encoder, format converter, metadata reader / writer or pixel format, filtered by `$WIC_COMPONENT_*` bit mask; returns the same `$WIC_COMP_*` layout as `_WIC_ComponentInfo`).
* **Transformations**: `_WIC_Convert` (format converter, BGRA32 by default), `_WIC_Scale`, `_WIC_Crop`, `_WIC_Rotate` (flip / rotate 90, 180, 270).
* **Pixels**: `_WIC_CopyPixels` into a DllStruct, `_WIC_ExportPixels`, `_WIC_FromMemory`, `_WIC_ToBitmap`, `_WIC_Lock` / `_WIC_Unlock` for direct access, `_WIC_FromHBITMAP` and `_WIC_FromHICON` (GDI interop).
* **Encoding**: `_WIC_Save` to BMP, PNG, JPEG, GIF or TIFF by extension, with an atomic destination (temporary file moved at the end) and an optional metadata array (`[n][2]` of query string and value); `_WIC_SaveFrame` for one frame of a multi-frame file; `_WIC_EncoderOpen` / `_WIC_EncoderWriteFrame` / `_WIC_EncoderCommit` for a multi-frame encoder.
* **Metadata and palette**: `_WIC_GetMetadata` (one query value or the names of a decoder/frame), `_WIC_GetColorProfile`, `_WIC_GetResolution` / `_WIC_SetResolution`, `_WIC_GetPalette` / `_WIC_SetPalette`.

Handles are generation-encoded and thread-affine (same contract as MediaFoundation.au3): a closed handle never resolves again, and using one from another thread returns `$WIC_ERR_THREAD`.

## Requirements

Windows 7 or later, AutoIt 3.3.16+, x86 or x64. The image codecs are the ones already installed in Windows: nothing is downloaded.

## Quick start

```autoit
#include "IWICImaging.au3"

_WIC_Startup()
Local $h = _WIC_Open("photo.jpg")
If $h = 0 Then Exit ConsoleWrite(_WIC_LastErrorText() & @CRLF)

Local $aInfo = _WIC_Info($h)
ConsoleWrite($aInfo[$WIC_INFO_WIDTH] & "x" & $aInfo[$WIC_INFO_HEIGHT] & " " & $aInfo[$WIC_INFO_FORMAT_NAME] & @CRLF)

Local $hThumb = _WIC_Scale($h, 160, 120)
_WIC_Save($hThumb, "thumb.png")

_WIC_Close($hThumb)
_WIC_Close($h)
_WIC_Shutdown()
```

## Error contract

Every function returns `@error = 0` on success; `@extended` carries the raw HRESULT when there is one. The `$WIC_ERR_*` values are stable: `HANDLE`, `ARG`, `DLL`, `CALL`, `HRESULT`, `NOTFOUND`, `FORMAT`, `FILE`, `FULL`, `STATE`, `THREAD`, `NOT_SUPPORTED`. `_WIC_LastErrorText()` decodes the last HRESULT (`_WIC_ErrorText` names the common `WINCODEC_ERR_*` codes).

## Verified

The self-test `IWIC_SelfTest.au3` runs **98 checks on x86 and x64: 98 PASS / 0 FAIL** (measured 2026-12-24): an in-memory bitmap, lock / unlock, BGRA32 pixel identity, save and reopen in PNG, BMP, JPEG and TIFF, format conversion, scale, crop, rotate, flip, the HBITMAP / HICON interop, the metadata and palette paths, component enumeration (14 decoders, 8 encoders, 192 components in total, a PNG decoder is listed, invalid masks refused), the raw pointer escape hatch, and the error paths. JPEG round-trips are compared with a channel tolerance, since the format is lossy.

## Known limits (0.7.0)

* Encoder quality is exposed through `_WIC_Save($h, $file, $metadata, $quality)` and `_WIC_EncoderWriteFrame`.
* ICC profile writing works for TIFF (written through `SetColorContexts` after `Initialize`, read back through the metadata tag `/ifd/{ushort=34675}` when `GetColorContexts` does not return it); the PNG encoder drops colour contexts.
* Colour contexts from EXIF, the colour transformer and `IWICBitmapCodecInfo` details (file extensions, MIME types, colour management flags) are not in this version yet; `_WIC_EnumComponents` exposes the `IWICComponentInfo` fields only. Multi-frame writing for the other containers is not in this version yet.
* GIF encoding needs an indexed source in this version.
* One Windows build was available for the measurements (Windows 10 22H2, 19045).

## ABI notes

Vtable slots are read from `wincodec.h` (mingw-w64) and cross-checked against Wine's `wincodec.idl`. The traps found while building this are listed in `NOTES.md`; the first two:

1. `IWICBitmapSource::GetSize` and `IWICBitmapLock::GetSize` take **two** output pointers (`UINT*`, `UINT*`), not one pointer to a struct.
2. `IWICBitmapLock::GetDataPointer` takes **two** outputs (`UINT* size`, `BYTE** data`).
3. `IWICImagingFactory::CreateComponentEnumerator` (slot 23) returns an `IEnumUnknown`; each element it yields must be queried for `IWICComponentInfo` (`{23bc3f0a-698b-4357-886b-f24d50671334}`) before calling `GetCLSID` / `GetFriendlyName` on it. Calling the component methods directly on the enumerated element crashed on x86 and returned `E_NOINTERFACE` on x64.

## License and style

MIT (see `LICENSE`). 100% ASCII code, English comments and identifiers, `_WIC_` prefix, one function per responsibility, `SetError` everywhere, full `#FUNCTION#` header above every public function.

## Examples (`examples\`)

| File | What it shows |
|---|---|
| `Ex_1_Info.au3` | open an image, print its structure, convert and re-save it |
| `Ex_2_Transform.au3` | scale, crop and rotate the same image, save each result |
| `Ex_3_Pipeline.au3` | one image through the whole chain: transform, pixel export, tagged PNG, 2-frame GIF |
