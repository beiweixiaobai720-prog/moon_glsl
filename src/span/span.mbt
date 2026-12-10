///|
/// 1-based line and column source position paired with a 0-based character offset.
#derive(Eq, Debug)
pub(all) struct Pos {
  offset : Int32
  line : Int32
  col : Int32
}

///|
pub impl Show for Pos with fn output(self, logger) {
  logger.write_string("\{self.line}:\{self.col}")
}

///|
/// Half-open source range `[start, end)` inside a shader source file.
#derive(Eq, Debug)
pub(all) struct Span {
  start : Pos
  end : Pos
}

///|
pub impl Show for Span with fn output(self, logger) {
  logger.write_string("\{self.start.line}:\{self.start.col}")
}

///|
/// Construct a synthetic or zero-width span at line 1, column 1.
pub fn Span::dummy() -> Span {
  let p = Pos::{ offset: 0, line: 1, col: 1, }
  Span::{ start: p, end: p, }
}

///|
/// Construct a single-position span.
pub fn Span::point(pos : Pos) -> Span {
  Span::{ start: pos, end: pos, }
}

///|
/// Merge two spans into the smallest covering span.
pub fn Span::merge(self : Span, other : Span) -> Span {
  let start = if self.start.offset <= other.start.offset {
    self.start
  } else {
    other.start
  }
  let end = if self.end.offset >= other.end.offset {
    self.end
  } else {
    other.end
  }
  Span::{ start, end, }
}

///|
/// Precomputed line-start index for O(log N) offset-to-line/column resolution
/// and diagnostic source snippet extraction.
pub struct LineIndex {
  chars : Array[Char]
  line_starts : Array[Int32]
}

///|
/// Build a line index from shader source text.
pub fn LineIndex::new(source : String) -> LineIndex {
  let chars = source.to_array()
  let line_starts : Array[Int32] = [0]
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '\n' {
      line_starts.push(i + 1)
    }
  }
  LineIndex::{ chars, line_starts, }
}

///|
/// Total number of lines in the indexed source.
pub fn LineIndex::line_count(self : LineIndex) -> Int32 {
  self.line_starts.length()
}

///|
/// Convert a 0-based character offset to a 1-based `(line, col)` position.
pub fn LineIndex::pos_of(self : LineIndex, offset : Int32) -> Pos {
  let clamped = if offset < 0 {
    0
  } else if offset > self.chars.length() {
    self.chars.length()
  } else {
    offset
  }
  let mut lo = 0
  let mut hi = self.line_starts.length() - 1
  while lo < hi {
    let mid = (lo + hi + 1) / 2
    if self.line_starts[mid] <= clamped {
      lo = mid
    } else {
      hi = mid - 1
    }
  }
  let line_start = self.line_starts[lo]
  Pos::{ offset: clamped, line: lo + 1, col: clamped - line_start + 1, }
}

///|
/// Build a `Span` from two 0-based character offsets.
pub fn LineIndex::span_of(self : LineIndex, start : Int32, end : Int32) -> Span {
  Span::{ start: self.pos_of(start), end: self.pos_of(end), }
}

///|
/// Return the 1-based line text without trailing `\r` or `\n`.
pub fn LineIndex::line_text(self : LineIndex, line : Int32) -> String {
  if line < 1 || line > self.line_starts.length() {
    return ""
  }
  let start = self.line_starts[line - 1]
  let raw_end = if line < self.line_starts.length() {
    self.line_starts[line] - 1
  } else {
    self.chars.length()
  }
  let end = if raw_end > start && self.chars[raw_end - 1] == '\r' {
    raw_end - 1
  } else {
    raw_end
  }
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(self.chars[i])
  }
  buf.to_string()
}

///|
/// Diagnostic severity level.
#derive(Eq, Debug)
pub(all) enum Severity {
  Error
  Warning
}

///|
pub impl Show for Severity with fn output(self, logger) {
  match self {
    Error => logger.write_string("error")
    Warning => logger.write_string("warning")
  }
}

///|
/// Structured compiler diagnostic emitted by preprocessing, lexing, parsing,
/// type-checking, or stage linking.
#derive(Eq, Debug)
pub(all) struct Diagnostic {
  severity : Severity
  code : String
  message : String
  span : Span
}

///|
pub impl Show for Diagnostic with fn output(self, logger) {
  logger.write_string(
    "\{self.severity}[\{self.code}] at \{self.span.start.line}:\{self.span.start.col}: \{self.message}",
  )
}

///|
/// Create an error diagnostic.
pub fn Diagnostic::error(
  code : String,
  message : String,
  span : Span,
) -> Diagnostic {
  Diagnostic::{ severity: Severity::Error, code, message, span, }
}

///|
/// Create a warning diagnostic.
pub fn Diagnostic::warning(
  code : String,
  message : String,
  span : Span,
) -> Diagnostic {
  Diagnostic::{ severity: Severity::Warning, code, message, span, }
}

///|
/// Render a diagnostic with its source line and caret underline (`^^^`).
pub fn render_diagnostic(diag : Diagnostic, source : String) -> String {
  let idx = LineIndex::new(source)
  let line_no = diag.span.start.line
  let col_no = diag.span.start.col
  let line_str = idx.line_text(line_no)
  let line_label = line_no.to_string()
  let pad = StringBuilder()
  for _i = 0; _i < line_label.length(); _i = _i + 1 {
    pad.write_char(' ')
  }
  let pad_str = pad.to_string()
  let caret_len = if diag.span.end.line == line_no && diag.span.end.col > col_no {
    diag.span.end.col - col_no
  } else {
    1
  }
  let carets = StringBuilder()
  for _i = 1; _i < col_no; _i = _i + 1 {
    carets.write_char(' ')
  }
  for _i = 0; _i < caret_len; _i = _i + 1 {
    carets.write_char('^')
  }
  let out = StringBuilder()
  out.write_string("\{diag.severity}[\{diag.code}]: \{diag.message}\n")
  out.write_string("\{pad_str} --> line \{line_no}:\{col_no}\n")
  out.write_string("\{pad_str} |\n")
  out.write_string("\{line_label} | \{line_str}\n")
  out.write_string("\{pad_str} | \{carets.to_string()}")
  out.to_string()
}
