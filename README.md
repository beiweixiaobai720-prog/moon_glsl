# moon_glsl

> **Zero-dependency pure MoonBit GLSL ES 3.00 / WebGL2 shader frontend — preprocessor, lexer, AST parser, static type-checker, `std140` reflection & stage linker, canonical formatter, and safe minifier.**  
> **纯 MoonBit 零外部依赖 GLSL ES 3.00 / WebGL2 着色器前端库，支持 Native / JS / Wasm-GC 三端编译。**

[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

## Overview

`moon_glsl` parses, preprocesses, statically type-checks, reflects, links, formats, and minifies **GLSL ES 3.00 (WebGL2)** vertex and fragment shaders in pure MoonBit without requiring C++ `glslangValidator` or a live GPU context.

- **Preprocessor (`src/preproc`)**: `#version`, `#extension`, `#pragma`, `#line`, `#define` (object & function-like macros), `#undef`, `#if`/`#ifdef`/`#ifndef`/`#elif`/`#else`/`#endif`, `#error`, predefined macros (`__LINE__`, `__VERSION__`, `GL_ES`), plus programmatic variant defines.
- **Lexer & Parser (`src/lexer`, `src/ast`, `src/parser`)**: Full GLSL ES 3.00 token stream and recursive-descent + Pratt expression parser with span-preserving error diagnostics.
- **Static Type-Checker (`src/types`, `src/checker`)**: Scalar/vector/matrix/sampler/struct/array typing, strict GLSL ES 3.00 no-implicit-`int`-to-`float` rule, swizzle set & l-value checks, 100+ GLSL ES 3.00 built-in functions, stage-specific built-ins (`gl_Position`, `gl_FragCoord`, `discard`, `dFdx`/`dFdy`), fragment default float precision check, and unused variable/uniform diagnostics.
- **Reflection & Stage Linker (`src/reflect`)**: Extracts inputs (`layout(location)`), outputs, uniforms, samplers, UBO blocks with exact **`std140`** member byte offsets/alignment/stride, function call graph & reachability from `main()`, and offline Vertex→Fragment varying interface linking.
- **Formatter & Safe Minifier (`src/fmt`)**: Canonical AST pretty-printer and semantics-preserving local-identifier minifier.

## License

Licensed under the [Apache License 2.0](LICENSE).
