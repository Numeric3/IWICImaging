# Changelog

## 0.7.0 - 2026-12-24

- `_WIC_EnumComponents([$types])`: lists the installed WIC components (decoders,
  encoders, format converters, metadata readers / writers, pixel formats) with the
  same `$WIC_COMP_*` layout as `_WIC_ComponentInfo`; `$WIC_COMPONENT_*` bit masks.
  Each element of the factory's `IEnumUnknown` is queried for `IWICComponentInfo`
  first, which fixes the x86 crash / x64 `E_NOINTERFACE` of the earlier attempt.
- `_WIC_Ptr`: raw COM pointer of a handle for interop with another UDF
  (for example D2DEx `_D2X_RT_CreateBitmapFromWIC`).
- `$WIC_IID_COMPONENT_INFO`, `$F_CreateComponentEnumerator`, `$WIC_COMPONENT_*`.
- Self-test: 98 checks, x86 and x64.

## 0.6.0 - 2026-12-23

- `_WIC_SaveToMemory`: encode to memory bytes (the counterpart of `_WIC_OpenFromMemory`).
- `_WIC_GetThumbnail`, `_WIC_GetPreview`: embedded images as source handles.
- `_WIC_Compare`, `_WIC_Histogram`, `_WIC_GetPixel`.
- ICC profile writing (TIFF) and reading fallback through the metadata tag.
- Encoder quality exposed by `_WIC_Save`.
- `_WIC_ToHBITMAP` (GUI display without a temp file) and `_WIC_SetPixel`.
- Fixed: `_WIC_GetThumbnail` crashed on handles that are not a decoder or a frame;
  ImageQuality is only accepted by the JPEG family.
- Self-test: 90 checks, x86 and x64.
