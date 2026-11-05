# Changelog

## 0.5.0 - 2026-11-01

- Added `python -m infra.media convert` for image format conversion with
  ffmpeg (jpg/png/webp/avif/gif/tiff/bmp/jxl) and an optional ImageMagick
  backend for HEIC/ICO/SVG/PDF/PSD; supports batch directory mirroring,
  quality, skip/force, metadata stripping, and `.infra.json` sidecars.
- Added AI discovery artifacts: `docs/generated/llms.txt` following
  llmstxt.org, `catalog.min.json`, and per-capability `when_to_use` /
  `examples` fields in the capability catalog.
- Added `docs/generated/mcp.json` with MCP tool definitions generated from the
  OpenAPI schema, including `inputSchema` and `readOnlyHint`.
- Added `.githooks/pre-commit` so catalog artifacts are regenerated when
  sources change; `python -m infra.catalog` now fails instead of writing
  partial output when OpenAPI cannot be collected.
- Refreshed `docs/接口文档.md`, `docs/技术调研与决策记录.md`, and version
  references across READMEs and install scripts.

## 0.4.2 - 2026-10-24

- Regenerated OpenAPI artifact with the 0.4.x service version and committed
  the catalog output.

## 0.4.1 - 2026-10-24

- Regenerated catalog artifacts with the optional `infra-novels` package.
  This fixes the v0.4.0 catalog freshness check.

## 0.4.0 - 2026-10-24

- Added optional `myloveou-infra-novels` / `infra-novels` for book-list search,
  cover download, metadata cards, and index output through infra-service.
- Removed hardcoded paths; added API base/key, explicit service lifecycle,
  `--from-json`, `--enrich`, and `--dry-run`.

## 0.3.0 - 2026-10-24

- Added `myloveou-infra-system` / `infra-system` for system and multi-GPU
  inspection without `psutil` or `torch`.
- Reports `active_display`, `active_render`, and `active_compute` separately,
  with Windows, Linux, and macOS native probes.

## 0.2.1 - 2026-10-24

- Fixed `infra-audio` device auto-selection to use CPU by default, avoiding
  missing CUDA library failures.
- Pinned `av<16` and `huggingface-hub<1` for faster-whisper compatibility.
- Verified real English transcription end to end.

## 0.2.0 - 2026-10-24

- Added `myloveou-infra-audio` / `infra-audio` for audio and video transcription
  with ffmpeg and faster-whisper.
- Supports TXT, SRT, VTT, JSON, and JSONL output, timestamps, batch processing,
  VAD, model cache, and dry-run.

## 0.1.9 - 2026-10-24

- Added a lightweight `lama-onnx` image inpainting backend using ONNX Runtime,
  with crop/pad/composite handling and `--onnx-model` support.
- Added the `onnx` extra and documented the LaMa ONNX model path.

## 0.1.8 - 2026-10-24

- Added `myloveou-infra-watermark` / `infra-watermark` for image watermark
  removal with explicit masks, OpenCV fallback, optional IOPaint models, batch
  processing, and `.infra.json` sidecars.

## 0.1.7 - 2026-10-24

- Added `myloveou-infra-release` / `infra-release`, a reusable CLI for
  configured test, build, commit, push, tag, and GitHub Release workflows.
- Added `release` install feature and metapackage extra; `ship` is dry-run by
  default and requires `--yes`.

## 0.1.6 - 2026-10-24

- Fixed the duplicate UTF-8 BOM in `install-infra.ps1` that caused PowerShell
  parsing failures; added an encoding regression test.

## 0.1.5 - 2026-10-24

- Fixed Chinese text corruption in README, AGENTS, catalog descriptions, and
  the `infra-media` package description; regenerated catalog artifacts.

## 0.1.4 - 2026-10-24

- Added `infra.media bootstrap` with a pinned `tools.json` manifest, SHA256
  checks, safe ZIP/tar extraction, an install lock file, and `--with-ffmpeg`
  for ffmpeg/ffprobe.
- Added `infra.metadata` for image/video metadata probing and batch scanning.
- Scoped `infra.media` to image upscaling, repair, sharpening, bootstrap, and
  `.infra.json` sidecar metadata; removed video/frames/Video2X from the package.
- Extracted `@infra/video` as a reusable Remotion package, added theme presets,
  and integrated the official Remotion agent skills lock file.

## 0.1.3 - 2026-10-23

- Allowed the esbuild postinstall script in the pnpm workspace so clean CI
  installs no longer fail with `ERR_PNPM_IGNORED_BUILDS`.
- Rebuilt the release after the 0.1.2 workflow failed before publishing assets.

## 0.1.2 - 2026-10-23

- Fixed CI Ruff import classification and executable script modes.
- Raised the Node baseline to 22.13 for pnpm 11.22 in CI and release builds.
- Rebuilt the release after the 0.1.1 workflow failed before publishing assets.

## 0.1.1 - 2026-10-23

### Breaking

- `POST /pools/{pool}/acquire` now returns `lease_id`; `release` and
  `invalidate` require that `lease_id`. Update consumers before upgrading.

### Added

- Resource-pool lease ids, atomic acquisition, expiry filtering, and
  expired-lease reclamation.
- Unified API error envelopes, request validation, readiness checks, optional
  CORS, request ids, body-size limits, and rate limiting.
- CI gates, Redis lease integration tests, release checksums, frontend package
  tarball, version checks, and repository governance files.
- Hardened media/video failure handling and frontend accessibility details.

## 0.1.0 - 2026-10-22

- Split Python code into `myloveou-infra-core`, `myloveou-infra-platforms`,
  `myloveou-infra-service`, `myloveou-infra-media`, `myloveou-infra-catalog`,
  and the `myloveou-infra` metapackage.
- Added GitHub Release wheels, install scripts, and the release workflow.
- Added catalog generation and the `@infra/vue` multi-entry package.
- Added the Remotion video project and media upscaling CLI.
