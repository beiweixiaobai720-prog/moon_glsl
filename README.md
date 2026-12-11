# moon_glsl

> **Zero-dependency pure MoonBit GLSL ES 3.00 / WebGL2 shader frontend — preprocessor, lexer, AST parser, static type-checker, `std140` reflection & stage linker, canonical formatter, safe minifier, and WebGPU WGSL backend.**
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
| `src/wgsl` | Typed WGSL emission, stage interfaces, std140 storage conversion, and WebGPU binding reflection |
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

The corpus contains 153 GLSL ES 3.00 shaders (93 valid and 60 invalid), plus 13 vertex/fragment link pairs. It includes rendering passes for PBR/IBL, skinning, deferred shading and screen-space effects. The black-box tests check every verdict and reanalyze formatted and minified valid shaders on each target.

Run `python scripts/sync_conformance.py` after editing the JSON fixtures. Run `python scripts/verify_webgl2_parity.py` with Playwright and Chromium installed to check the embedded corpus, compile the shaders in a live WebGL2 context, and regenerate `corpus/webgl2_parity_report.json`. The report records the actual renderer and browser version.

The driver check compares the MoonBit reflection with uniform offsets, element counts, array and matrix strides, and block sizes. `SceneUBO` spans 96 bytes. `ComplexPbrUBO` spans 320 bytes and exercises two nested light structures, scalar weights and rectangular matrices. Recursive reflection stores child offsets relative to the enclosing structure and describes array elements once with a stride.

## Scope

The frontend targets vertex and fragment shaders in GLSL ES 3.00. Its scalar constant evaluator resolves scoped constant references, arithmetic, conversions and array lengths for declarations and switch labels. The linker follows the measured ANGLE behavior for flat/smooth, centroid and output invariance. The deterministic fuzz suite runs 640 distinct mutations through analysis, formatting, minification and linking. Recursive descent reports a diagnostic at 128 nested parser calls. The layout calculator supports column-major std140. Desktop stages, row-major layout and SPIR-V generation are outside its current scope.

## License

Licensed under the [Apache License 2.0](LICENSE).
