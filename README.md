# moon_glsl

[**Open the live shader playground ↗ · 在线体验**](https://beiweixiaobai720-prog.github.io/moon_glsl/)

> **Zero-dependency pure MoonBit GLSL ES 3.00 / WebGL2 shader frontend — preprocessor, lexer, AST parser, static type-checker, `std140` reflection & stage linker, canonical formatter, safe minifier, and WebGPU WGSL backend.**
> **纯 MoonBit 的 GLSL ES 3.00 → WGSL 转译器与 WebGL2 前端。** 在浏览器编辑源码，切换宏、检查跨阶段接口、查看 std140 字节布局，或用本机 WebGPU 编译生成的 WGSL。Native、JS、Wasm-GC 共用同一套前端。

[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

## Why `moon_glsl`?

Existing MoonBit shader tooling covers WGSL (`moonbitstack/moonnaga`, `Milky2018/moon_wgsl_naga_oil`) or invokes external C++ `glslangValidator` (`laplaceliu/tycho_shader`), while active WebGL/OpenGL ES projects (`moonbit-community/three`, `bobzhang/games`, browser WebGL2 engines) still lacked a **pure-MoonBit, zero-FFI GLSL ES 3.00 frontend**.

`moon_glsl` lets you preprocess `#ifdef` shader permutations, parse, statically type-check, reflect `std140` UBO byte layouts, link vertex/fragment varyings, format, and safely minify WebGL2 shaders offline in CI or inside a browser Wasm module — without C++ binaries or a GPU context.

## Playground

Start with **PBR + Fog + SceneUBO**. Clear `USE_FOG=1` to see the preprocessed source change, or verify the generated fragment module with **Verify with Browser WebGPU**. **ComplexPbrUBO** opens a 320-byte layout with selectable source, nested member offsets and matrix padding. Remove `flat` from the fragment input in **Vertex + Fragment Linker** to trigger E403. **Raymarching SDF** and **Bug Catcher** demonstrate minification and source-mapped errors.

The page imports a release ES module built from `playground/`. Compilation runs locally. The toolbar measures the active compiler call with `performance.now()`; WebGPU verification runs separately on demand. All assets ship in `docs/`.

```sh
python scripts/build_playground.py --check   # pinned MoonBit toolchain and Node 22.7+
python -m http.server 8000 --directory docs
# Open http://localhost:8000/
```

The checked-in site can also be served directly. Use localhost or HTTPS for WebGPU. To replay the browser checks with Python Playwright and Chromium/Edge installed, run `python scripts/verify_playground.py`. Add `--require-webgpu` to require a live adapter. Screenshots are saved under `_build/playground-evidence/`.

To embed the same engine in another ES module:

```js
import { transpile_wgsl_json } from "./moon_glsl_engine.js";

const source = "precision highp float; out vec4 color; void main(){color=vec4(1.0);}";
const result = JSON.parse(transpile_wgsl_json(source, "fragment", '{"USE_FOG":"1"}'));
if (result.ok) console.log(result.wgsl, JSON.parse(result.bindings_json));
else console.error(result.diagnostics_text);
```

Pass `"vertex"` or `"fragment"` for the stage and a JSON object of string replacements for defines (`"{}"` for none). Each compiler function returns JSON text. Analysis and translation expose serialized `reflection_json` and `bindings_json`; the linker returns both reflections as objects. Invalid arguments return `ok: false`, `argument_error` and `diagnostics_text`.

## Architecture

| Package | Responsibility |
|---|---|
| `moon_glsl` | Public API for analysis, linking, transforms and WGSL translation |
| `src/span` | `Pos`, `Span`, binary-search `LineIndex`, `Diagnostic`, and caret source-snippet renderer |
| `src/preproc` | GLSL ES 3.00 preprocessor (`#version`, `#extension`, `#pragma`, `#define` object & function macros, `#undef`, `#if`/`#elif`/`#ifdef`/`#ifndef`/`#else`/`#endif`, `#error`, predefined macros, external variant `defines`) |
| `src/lexer` | Full GLSL ES 3.00 tokenizer (decimal/hex/octal `int`/`uint`, floats, 40+ operators, reserved desktop/ES1 keyword checks) |
| `src/ast` | Typed AST for declarations, interface blocks, structs, statements, and expressions |
| `src/parser` | Recursive-descent + 11-level Pratt expression parser with panic-mode error recovery |
| `src/types` | GLSL ES 3.00 type system, §5.5 swizzle validator, §5.4.2 constructor rules, 90+ §8 built-in function overloads, stage built-ins, and §7.6.2.2 `std140` layout calculator |
| `src/checker` | Static type-checker (strict no-implicit-`int`-to-`float`, fragment float precision §4.5.4, stage-specific `discard`/`dFdx`/`gl_*`, l-value & duplicate swizzle checks, unused uniform/local warnings) |
| `src/reflect` | Static reflection (`inputs`, `outputs`, `uniforms`, `std140` UBO member offsets, `main()` call-graph reachability, deterministic JSON) and cross-stage Vertex→Fragment interface linker |
| `src/fmt` | Canonical AST pretty-printer and scope-safe local/helper identifier minifier |
| `src/wgsl` | Typed WGSL emission, stage interfaces, std140 storage conversion, and WebGPU binding reflection |
| `examples/shader_audit` | Runnable `moon run` CLI demonstrating multi-stage linking, `std140` byte layout, minification, and caret diagnostics |
| `playground` | Five ESM exports: `analyze_json`, `link_json`, `transpile_wgsl_json`, `transform_json`, `version` |
| `examples/bench` | Filesystem-free benchmark over every valid conformance fixture |

## Quick Start

Add the library to a MoonBit module and import the facade in the consuming package:

```sh
moon add beiweixiaobai720-prog/moon_glsl
```

```moonbit
// moon.pkg
import { "beiweixiaobai720-prog/moon_glsl" }
```

Run the full test suite and CLI demo locally:

```bash
moon check --target all --deny-warn
moon test --target all --deny-warn
moon run examples/shader_audit
```

On Windows, use an x64 Visual Studio Developer PowerShell with MSVC, the Windows SDK and `$env:CC = "cl"` for the Native target.

Example library usage:

```moonbit
let vertex_src = "#version 300 es\nvoid main(){gl_Position=vec4(0.0);}"
let fragment_src = "#version 300 es\nprecision highp float; out vec4 c; void main(){c=vec4(1.0);}"
let stage = @moon_glsl.analyze(fragment_src, Fragment)
println(stage.render_diagnostics(fragment_src))
let program = @moon_glsl.link_program(vertex_src, fragment_src)
println(program.is_ok())
match @moon_glsl.minify_shader(fragment_src) {
  Ok(shader) => println(shader.code)
  Err(errors) => for d in errors { println(d) }
}
```

## WebGPU translation

Call `to_wgsl(source, stage, defines~)` to get WGSL code, the stage entry point, a group/binding table, and migration diagnostics. For example:

```moonbit
match @moon_glsl.to_wgsl(fragment_src, Fragment) {
  Ok(shader) => {
    println(shader.code)
    println(shader.bindings_to_json())
    for d in shader.diagnostics { println(d) }
  }
  Err(errors) => for d in errors { println(d) }
}
```

Bindings and automatic stage locations are allocated per module. When building a render pipeline, reconcile both stage interfaces and resource layouts. Uniform blocks use column-major std140 storage. Combined samplers become separate texture and sampler bindings. The host controls clip-space and framebuffer coordinate conventions. Point sprites require expanded geometry and a supplied point-coordinate varying. In potentially nonuniform paths, implicit sampling may use explicit LOD with warning `W503`.

Run `python scripts/verify_wgsl_webgpu.py` with Playwright and Edge installed to regenerate the per-module hashes, adapter details and Dawn/Tint compilation messages. This check exercises shader module creation. Pixel output and pipeline linkage require a host rendering test.

## WebGL2 driver parity

| Verification / 实测 | Result |
|---|---|
| WebGL2 ANGLE single-stage verdicts | 153/153 matched (93 valid, 60 invalid) |
| Vertex/fragment link verdicts | 13/13 matched |
| std140 driver reflection | 96 B SceneUBO and 320 B ComplexPbrUBO; all active member offsets, sizes/counts and strides matched |
| NVIDIA WebGPU, Edge Dawn/Tint | 93/93 corpus modules and 8/8 supplemental modules compiled |
| Deterministic fuzz | 640 distinct mutations, 0 panics |

The driver and adapter details are recorded in the [WebGL2 report](corpus/webgl2_parity_report.json) and [WebGPU report](corpus/wgsl_webgpu_report.json).

The corpus contains 153 GLSL ES 3.00 shaders (93 valid and 60 invalid), plus 13 vertex/fragment link pairs. It includes rendering passes for PBR/IBL, skinning, deferred shading and screen-space effects. The black-box tests check every verdict and reanalyze formatted and minified valid shaders on each target.

Run `python scripts/sync_conformance.py` after editing the JSON fixtures. Run `python scripts/verify_webgl2_parity.py` with Playwright and Chromium installed to check the embedded corpus, compile the shaders in a live WebGL2 context, and regenerate `corpus/webgl2_parity_report.json`. The report records the actual renderer and browser version.

The driver check compares the MoonBit reflection with uniform offsets, element counts, array and matrix strides, and block sizes. `SceneUBO` spans 96 bytes. `ComplexPbrUBO` spans 320 bytes and exercises two nested light structures, scalar weights and rectangular matrices. Recursive reflection stores child offsets relative to the enclosing structure and describes array elements once with a stride.

## Benchmarks / 吞吐实测

`examples/bench` times one complete `analyze` call and success check per shader (preprocessing through reflection). Each batch contains the same 93 valid fixtures in corpus order, including PBR, skinning, deferred shading and SDF raymarching. After two warm-up batches it times eight more with the MoonBit core monotonic clock: **744 shaders, 215,208 UTF-8 bytes (210.16 KiB)**. Corpus construction, compiler startup, warm-up and console output are outside the timed intervals.

| Release target | Total ms | Shaders/s | MiB/s | Mean µs/shader |
|---|---:|---:|---:|---:|
| Native (MSVC x64) | 91.97 | 8,090 | 2.23 | 123.61 |
| JS (Node 24.19.0) | 124.94 | 5,955 | 1.64 | 167.93 |
| Wasm-GC (moonrun) | 62.17 | 11,967 | 3.30 | 83.57 |

One sequential run per target on Windows x64, Intel Core i7-14650HX, `moonc v1.0.0-rc2+ca74ebe6d`, `moon 0.1.20261207`. Rates use the sum of eight elapsed intervals. 本表测量前端分析吞吐；WebGPU 编译、浏览器渲染和 WGSL 生成耗时另计。不同机器和 JIT 预热状态会影响结果。

```sh
python scripts/sync_conformance.py --check
moon run examples/bench --target native --release
moon run examples/bench --target js --release
moon run examples/bench --target wasm-gc --release
```

## Scope

The frontend targets vertex and fragment shaders in GLSL ES 3.00. Its scalar constant evaluator resolves scoped constant references, arithmetic, conversions and array lengths for declarations and switch labels. The linker follows the measured ANGLE behavior for flat/smooth, centroid and output invariance. The deterministic fuzz suite runs 640 distinct mutations through analysis, formatting, minification and linking. Recursive descent reports a diagnostic at 128 nested parser calls. The layout calculator supports column-major std140. Desktop stages, row-major layout and SPIR-V generation are outside its current scope.

## License

Licensed under the [Apache License 2.0](LICENSE).
