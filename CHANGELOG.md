# Changelog

## v0.2.0

- Added a typed GLSL ES 3.00 → WGSL backend and the public `to_wgsl` API. The backend emits stage entry points, resource bindings, split texture/sampler pairs, host-compatible std140 wrappers, and migration diagnostics. The checker retains expression types and constant array lengths for emission.
- Added scoped scalar constant folding, recursive std140 reflection, and ANGLE-tested interpolation and invariance checks. Expanded conformance to 153 single-stage verdicts and 13 link pairs. Driver queries verify the 96-byte SceneUBO and the 320-byte nested ComplexPbrUBO.
- Added 640 deterministic frontend mutations, bounded parser recovery, transform round-trip checks, and real Dawn/Tint validation of 93 valid corpus shaders plus eight lowering regressions.
- Shipped a self-contained browser playground for analysis, linking, WGSL translation, formatting and minification. Five editable presets exercise the MoonBit ESM exports, per-byte layout visualization and optional browser WebGPU compilation. Added a reproducible build and Playwright verification.
- Added a three-target throughput benchmark over the 93 valid fixtures, release measurements, and CI checks for fixture synchronization and the shipped ES module.

## v0.1.0

- Introduced the zero-dependency MoonBit WebGL2 frontend. The pipeline handles macro preprocessing, spans and caret diagnostics, tokenization, AST parsing, type and stage checks, uniform reflection, and vertex/fragment linking.
- Added a canonical formatter, scope-safe shader minification, the public analysis facade and the runnable `shader_audit` example.
- Established Native, JS and Wasm-GC checks and tests, with an initial 36-case corpus and a Chromium WebGL2 parity oracle.
