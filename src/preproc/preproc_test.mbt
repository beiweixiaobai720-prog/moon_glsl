///|
test "preprocess extracts version, extensions, pragmas and preserves line count" {
  let src =
    #|#version 300 es
    #|/* multi-line
    #|   banner comment */
    #|#extension GL_EXT_color_buffer_float : enable
    #|#pragma optimize(on)
    #|precision highp float; // trailing comment
    #|void main() {}
  let res = @preproc.preprocess(src)
  assert_eq(res.diagnostics.length(), 0)
  assert_eq(res.version is Some(_), true)
  match res.version {
    Some(v) => {
      assert_eq(v.number, 300)
      assert_eq(v.profile, "es")
    }
    None => fail("expected version")
  }
  assert_eq(res.extensions.length(), 1)
  assert_eq(res.extensions[0].name, "GL_EXT_color_buffer_float")
  assert_eq(res.extensions[0].behavior, "enable")
  assert_eq(res.pragmas, ["optimize(on)"])
  // Line 6 and line 7 preserved at exact line numbers
  let idx = @span.LineIndex::new(res.source)
  assert_eq(idx.line_text(6).contains("precision highp float;"), true)
  assert_eq(idx.line_text(7), "void main() {}")
}

///|
test "preprocess expands object and function-like macros with nested calls" {
  let src =
    #|#version 300 es
    #|#define PI 3.14159
    #|#define MIX_SCALE(a, b, t) mix((a), (b), (t) * PI)
    #|float x = MIX_SCALE(vec2(1.0, 2.0).x, 4.0, 0.5);
    #|int ver = __VERSION__;
    #|int es = GL_ES;
  let res = @preproc.preprocess(src)
  assert_eq(res.diagnostics.length(), 0)
  assert_eq(
    res.source.contains("mix((vec2(1.0, 2.0).x), (4.0), (0.5) * 3.14159)"),
    true,
  )
  assert_eq(res.source.contains("int ver = 300;"), true)
  assert_eq(res.source.contains("int es = 1;"), true)
}

///|
test "preprocess evaluates #if, #elif, #ifdef, defined(), and external defines" {
  let src =
    #|#version 300 es
    #|#if defined(USE_SHADOWS) && (QUALITY >= 2)
    #|float shadow = 1.0;
    #|#elif QUALITY == 1
    #|float shadow = 0.5;
    #|#else
    #|float shadow = 0.0;
    #|#endif
  let r1 = @preproc.preprocess(src, defines={
    "USE_SHADOWS": "1",
    "QUALITY": "3",
  })
  assert_eq(r1.diagnostics.length(), 0)
  assert_eq(r1.source.contains("float shadow = 1.0;"), true)
  assert_eq(r1.source.contains("float shadow = 0.5;"), false)
  let r2 = @preproc.preprocess(src, defines={ "QUALITY": "1" })
  assert_eq(r2.diagnostics.length(), 0)
  assert_eq(r2.source.contains("float shadow = 0.5;"), true)
  let r3 = @preproc.preprocess(src)
  assert_eq(r3.diagnostics.length(), 0)
  assert_eq(r3.source.contains("float shadow = 0.0;"), true)
}

///|
test "preprocess catches malformed version, #error, and unclosed #ifdef" {
  let bad =
    #|float before = 1.0;
    #|#version 300
    #|#ifdef OPEN_BLOCK
    #|#error forced failure
  let res = @preproc.preprocess(bad)
  // Expect E105 (#version not first), E106 (missing es), and E104 (unterminated #ifdef)
  assert_eq(res.diagnostics.length() >= 3, true)
  let codes = res.diagnostics.map(fn(d) { d.code })
  assert_eq(codes.contains("E105"), true)
  assert_eq(codes.contains("E106"), true)
  assert_eq(codes.contains("E104"), true)
}
