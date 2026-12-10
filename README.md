# moon_glsl

> **Zero-dependency pure MoonBit GLSL ES 3.00 / WebGL2 shader frontend — preprocessor, lexer, AST parser, static type-checker, `std140` reflection & stage linker, canonical formatter, and safe minifier.**  
> **纯 MoonBit 零外部依赖 GLSL ES 3.00 / WebGL2 着色器前端库，支持 Native / JS / Wasm-GC 三端编译。**

[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

## Why `moon_glsl`?

Existing MoonBit shader tooling covers WGSL (`moonbitstack/moonnaga`, `Milky2018/moon_wgsl_naga_oil`) or invokes external C++ `glslangValidator` (`laplaceliu/tycho_shader`), while active WebGL/OpenGL ES projects (`moonbit-community/three`, `bobzhang/games`, browser WebGL2 engines) still lacked a **pure-MoonBit, zero-FFI GLSL ES 3.00 frontend**.

`moon_glsl` lets you preprocess `#ifdef` shader permutations, parse, statically type-check, reflect `std140` UBO byte layouts, link vertex/fragment varyings, format, and safely minify WebGL2 shaders offline in CI or inside a browser Wasm module — without C++ binaries or a GPU context.

## Architecture

| Package | Responsibility |
|---|---|
| `src/span` | `Pos`, `Span`, binary-search `LineIndex`, `Diagnostic`, and caret source-snippet renderer |
| `src/preproc` | GLSL ES 3.00 preprocessor (`#version`, `#extension`, `#pragma`, `#define` object & function macros, `#undef`, `#if`/`#elif`/`#ifdef`/`#ifndef`/`#else`/`#endif`, `#error`, predefined macros, external variant `defines`) |
| `src/lexer` | Full GLSL ES 3.00 tokenizer (decimal/hex/octal `int`/`uint`, floats, 40+ operators, reserved desktop/ES1 keyword checks) |
| `src/ast` | Typed AST for declarations, interface blocks, structs, statements, and expressions |
| `src/parser` | Recursive-descent + 11-level Pratt expression parser with panic-mode error recovery |
| `src/types` | GLSL ES 3.00 type system, §5.5 swizzle validator, §5.4.2 constructor rules, 90+ §8 built-in function overloads, stage built-ins, and §7.6.2.2 `std140` layout calculator |
| `src/checker` | Static type-checker (strict no-implicit-`int`-to-`float`, fragment float precision §4.5.4, stage-specific `discard`/`dFdx`/`gl_*`, l-value & duplicate swizzle checks, unused uniform/local warnings) |
| `src/reflect` | Static reflection (`inputs`, `outputs`, `uniforms`, `std140` UBO member offsets, `main()` call-graph reachability, deterministic JSON) and cross-stage Vertex→Fragment interface linker |
| `src/fmt` | Canonical AST pretty-printer and scope-safe local/helper identifier minifier |
| `examples/shader_audit` | Runnable `moon run` CLI demonstrating multi-stage linking, `std140` byte layout, minification, and caret diagnostics |

## Quick Start

Run the full test suite and CLI demo locally:

```bash
moon check --target all --deny-warn
moon test --target all --deny-warn
moon run examples/shader_audit
```

Example library usage:

```moonbit
let report = @moon_glsl.link_program(vertex_src, fragment_src, defines={ "USE_FOG": "1" })
if !report.is_ok() {
  println(report.fragment.render_diagnostics(fragment_src))
}
println(report.vertex.reflection.to_json())
```

## Live WebGL2 Driver Parity (`36/36`)

Every shader in `corpus/webgl2_cases.json` (18 valid + 18 invalid GLSL ES 3.00 shaders) is verified both by `moon test` (`conformance_test.mbt`) and against a live Chromium ANGLE WebGL2 driver (`scripts/verify_webgl2_parity.py`, results saved in `corpus/webgl2_parity_report.json`):

- **Compile/Link Verdict Parity**: **36 / 36 (100%)** agreement with `WebGL GLSL ES 3.00 (OpenGL ES GLSL ES 3.0 Chromium)`
- **GPU `std140` UBO Byte Offsets (`SceneUBO`)**: exact byte-for-byte match (`uViewProj=0`, `uCameraPos=64`, `uTime=76`, `uFogColor=80`, `uFogDensity=92`, `total_bytes=96`)

## Scope & Honest Boundaries

- **Supported**: GLSL ES 3.00 (WebGL2) vertex and fragment shaders, `#ifdef` macro permutations, static type & precision checking, `std140` reflection, Vertex→Fragment varying linking, formatting, and safe minification across Native / JS / Wasm-GC.
- **Not yet in v0.1**: Desktop GLSL 4.50+ compute/geometry/tessellation stages, SPIR-V / WGSL codegen backends, constant-expression evaluation for non-literal array bounds, and `invariant` / `centroid` cross-stage link nuances beyond `flat`/`smooth`.

## License

Licensed under the [Apache License 2.0](LICENSE).
