# Changelog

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
