///|
test "line index resolves offsets across LF and CRLF" {
  let src = "#version 300 es\r\nprecision highp float;\nvoid main() {}\n"
  let idx = @span.LineIndex::new(src)
  assert_eq(idx.line_count(), 4)
  assert_eq(idx.line_text(1), "#version 300 es")
  assert_eq(idx.line_text(2), "precision highp float;")
  assert_eq(idx.line_text(3), "void main() {}")
  let p0 = idx.pos_of(0)
  assert_eq(p0.line, 1)
  assert_eq(p0.col, 1)
  // After "#version 300 es\r\n" (17 chars), offset 17 is line 2 col 1
  let p2 = idx.pos_of(17)
  assert_eq(p2.line, 2)
  assert_eq(p2.col, 1)
  // Clamping out-of-range offsets safely
  assert_eq(idx.pos_of(-5).offset, 0)
  assert_eq(idx.pos_of(9999).line, 4)
}

///|
test "span merge covers both endpoints" {
  let src = "vec3 a = vec3(1.0);\n"
  let idx = @span.LineIndex::new(src)
  let s1 = idx.span_of(0, 4)
  let s2 = idx.span_of(9, 18)
  let merged = s1.merge(s2)
  assert_eq(merged.start.col, 1)
  assert_eq(merged.end.col, 19)
  assert_eq(s2.merge(s1), merged)
}

///|
test "render_diagnostic formats caret underline accurately" {
  let src = "#version 300 es\nfloat x = 1;\n"
  let idx = @span.LineIndex::new(src)
  let span = idx.span_of(26, 27)
  let diag = @span.Diagnostic::error(
    "E301", "cannot assign int to float without explicit constructor", span,
  )
  let rendered = @span.render_diagnostic(diag, src)
  assert_eq(rendered.contains("error[E301]"), true)
  assert_eq(rendered.contains("line 2:11"), true)
  assert_eq(rendered.contains("2 | float x = 1;"), true)
  assert_eq(rendered.contains("  |           ^"), true)
}
