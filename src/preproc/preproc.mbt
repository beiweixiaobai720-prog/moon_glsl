///|
/// Extracted `#version` directive metadata.
#derive(Eq, Debug)
pub(all) struct VersionDirective {
  number : Int32
  profile : String
  span : @span.Span
}

///|
/// Extracted `#extension` directive metadata.
#derive(Eq, Debug)
pub(all) struct ExtensionDirective {
  name : String
  behavior : String
  span : @span.Span
}

///|
/// Output of the GLSL ES 3.00 preprocessor.
#derive(Eq, Debug)
pub(all) struct PreprocessResult {
  // Physical source range of each preprocessed character, followed by EOF.
  origins : Array[(Int32, Int32)]
  source : String
  version : VersionDirective?
  extensions : Array[ExtensionDirective]
  pragmas : Array[String]
  diagnostics : Array[@span.Diagnostic]
}

///|
priv struct MacroDef {
  params : Array[String]?
  body : String
}

///|
priv struct IfFrame {
  parent_active : Bool
  mut taken : Bool
  mut current_active : Bool
  mut seen_else : Bool
  open_line : Int32
}

///|
fn is_ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_ident_part(c : Char) -> Bool {
  is_ident_start(c) || (c >= '0' && c <= '9')
}

///|
fn is_hspace(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r'
}

///|
fn make_line_span(line : Int32, col : Int32, len : Int32) -> @span.Span {
  let start = @span.Pos::{ offset: 0, line, col, }
  let end = @span.Pos::{ offset: len, line, col: col + len, }
  @span.Span::{ start, end, }
}

///|
fn trim_string(s : String) -> String {
  let chars = s.to_array()
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi && is_hspace(chars[lo]) {
    lo = lo + 1
  }
  while hi > lo && is_hspace(chars[hi - 1]) {
    hi = hi - 1
  }
  let buf = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn slice_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  let lo = if start < 0 { 0 } else { start }
  let hi = if end > chars.length() { chars.length() } else { end }
  for i = lo; i < hi; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
/// Strip `//` and `/* ... */` comments while preserving exact line count.
/// Also handles backslash line continuations.
fn strip_comments_and_splice(
  source : String,
  physical : Array[Int32],
  diags : Array[@span.Diagnostic],
) -> Array[String] {
  let chars = source.to_array()
  let n = chars.length()
  let cleaned = StringBuilder()
  let mut i = 0
  let mut line = 1
  while i < n {
    let c = chars[i]
    // Backslash line continuation
    if c == '\\' && i + 1 < n && chars[i + 1] == '\n' {
      i = i + 2
      line = line + 1
      continue
    }
    if c == '\\' && i + 2 < n && chars[i + 1] == '\r' && chars[i + 2] == '\n' {
      i = i + 3
      line = line + 1
      continue
    }
    // Single-line comment
    if c == '/' && i + 1 < n && chars[i + 1] == '/' {
      i = i + 2
      while i < n && chars[i] != '\n' {
        i = i + 1
      }
      continue
    }
    // Multi-line block comment
    if c == '/' && i + 1 < n && chars[i + 1] == '*' {
      let open_line = line
      i = i + 2
      physical.push(i - 2)
      cleaned.write_char(' ')
      let mut closed = false
      while i < n {
        if chars[i] == '*' && i + 1 < n && chars[i + 1] == '/' {
          i = i + 2
          closed = true
          break
        }
        if chars[i] == '\n' {
          physical.push(i)
          cleaned.write_char('\n')
          line = line + 1
        }
        i = i + 1
      }
      if !closed {
        diags.push(
          @span.Diagnostic::error(
            "E101",
            "unterminated block comment",
            make_line_span(open_line, 1, 2),
          ),
        )
      }
      continue
    }
    if c == '\r' {
      i = i + 1
      continue
    }
    if c == '\n' {
      line = line + 1
    }
    physical.push(i)
    cleaned.write_char(c)
    i = i + 1
  }
  let text = cleaned.to_string()
  let lines : Array[String] = []
  let out_chars = text.to_array()
  let mut start = 0
  for j = 0; j < out_chars.length(); j = j + 1 {
    if out_chars[j] == '\n' {
      lines.push(slice_chars(out_chars, start, j))
      start = j + 1
    }
  }
  lines.push(slice_chars(out_chars, start, out_chars.length()))
  lines
}

///|
/// Parse integer literal (decimal, 0x hex, or 0 octal).
fn parse_int_literal(text : String) -> Int32? {
  let chars = text.to_array()
  let mut n = chars.length()
  if n == 0 {
    return None
  }
  // Optional u/U suffix
  if chars[n - 1] == 'u' || chars[n - 1] == 'U' {
    n = n - 1
  }
  if n == 0 {
    return None
  }
  if n >= 2 && chars[0] == '0' && (chars[1] == 'x' || chars[1] == 'X') {
    if n == 2 {
      return None
    }
    let mut val = 0
    for i = 2; i < n; i = i + 1 {
      let c = chars[i]
      let d = if c >= '0' && c <= '9' {
        c.to_int() - '0'.to_int()
      } else if c >= 'a' && c <= 'f' {
        c.to_int() - 'a'.to_int() + 10
      } else if c >= 'A' && c <= 'F' {
        c.to_int() - 'A'.to_int() + 10
      } else {
        return None
      }
      val = val * 16 + d
    }
    return Some(val)
  }
  if n >= 2 && chars[0] == '0' {
    let mut val = 0
    for i = 1; i < n; i = i + 1 {
      let c = chars[i]
      if c < '0' || c > '7' {
        return None
      }
      val = val * 8 + (c.to_int() - '0'.to_int())
    }
    return Some(val)
  }
  let mut val = 0
  for i = 0; i < n; i = i + 1 {
    let c = chars[i]
    if c < '0' || c > '9' {
      return None
    }
    val = val * 10 + (c.to_int() - '0'.to_int())
  }
  Some(val)
}

///|
/// Expand macros in a text line, guarding against recursive self-expansion.
fn expand_text(
  input : String,
  macros : Map[String, MacroDef],
  line_no : Int32,
  version_no : Int32,
  depth : Int32,
  disabled~ : Map[String, Bool] = Map([]),
  on_expansion? : (Int32, Int32, String) -> Unit,
) -> String {
  if depth > 32 {
    return input
  }
  let chars = input.to_array()
  let n = chars.length()
  let out = StringBuilder()
  let mut i = 0
  while i < n {
    let c = chars[i]
    if is_ident_start(c) {
      let start = i
      i = i + 1
      while i < n && is_ident_part(chars[i]) {
        i = i + 1
      }
      let ident = slice_chars(chars, start, i)
      let predefined = match ident {
        "__LINE__" => Some(line_no.to_string())
        "__FILE__" => Some("0")
        "__VERSION__" => Some(version_no.to_string())
        "GL_ES" => Some("1")
        _ => None
      }
      if predefined is Some(value) {
        out.write_string(value)
        if on_expansion is Some(record) {
          record(start, i, value)
        }
        continue
      }
      if disabled.contains(ident) {
        out.write_string(ident)
        continue
      }
      match macros.get(ident) {
        None => out.write_string(ident)
        Some(m) =>
          match m.params {
            None => {
              disabled.set(ident, true)
              let expanded = expand_text(
                m.body,
                macros,
                line_no,
                version_no,
                depth + 1,
                disabled~,
              )
              if on_expansion is Some(record) {
                record(start, i, expanded)
              }
              disabled.remove(ident)
              out.write_string(expanded)
            }
            Some(params) => {
              let mut k = i
              while k < n && is_hspace(chars[k]) {
                k = k + 1
              }
              if k < n && chars[k] == '(' {
                let parsed = parse_macro_args(chars, k + 1)
                match parsed {
                  Some((raw_args, next_idx)) =>
                    if raw_args.length() == params.length() ||
                      (
                        params.length() == 0 &&
                        raw_args.length() == 1 &&
                        trim_string(raw_args[0]) == ""
                      ) {
                      let arg_map : Map[String, String] = Map([])
                      for p = 0; p < params.length(); p = p + 1 {
                        let expanded_arg = expand_text(
                          trim_string(raw_args[p]),
                          macros,
                          line_no,
                          version_no,
                          depth + 1,
                          disabled~,
                        )
                        arg_map.set(params[p], expanded_arg)
                      }
                      let substituted = substitute_params(m.body, arg_map)
                      disabled.set(ident, true)
                      let final_text = expand_text(
                        substituted,
                        macros,
                        line_no,
                        version_no,
                        depth + 1,
                        disabled~,
                      )
                      disabled.remove(ident)
                      out.write_string(final_text)
                      if on_expansion is Some(record) {
                        record(start, next_idx, final_text)
                      }
                      i = next_idx
                    } else {
                      out.write_string(ident)
                    }
                  None => out.write_string(ident)
                }
              } else {
                out.write_string(ident)
              }
            }
          }
      }
    } else {
      out.write_char(c)
      i = i + 1
    }
  }
  out.to_string()
}

///|
fn parse_macro_args(
  chars : Array[Char],
  start : Int32,
) -> (Array[String], Int32)? {
  let args : Array[String] = []
  let mut i = start
  let n = chars.length()
  let mut depth = 0
  let mut arg_start = start
  while i < n {
    let c = chars[i]
    if c == '(' {
      depth = depth + 1
    } else if c == ')' {
      if depth == 0 {
        args.push(slice_chars(chars, arg_start, i))
        return Some((args, i + 1))
      }
      depth = depth - 1
    } else if c == ',' && depth == 0 {
      args.push(slice_chars(chars, arg_start, i))
      arg_start = i + 1
    }
    i = i + 1
  }
  None
}

///|
fn substitute_params(body : String, args : Map[String, String]) -> String {
  let chars = body.to_array()
  let n = chars.length()
  let out = StringBuilder()
  let mut i = 0
  while i < n {
    if is_ident_start(chars[i]) {
      let start = i
      i = i + 1
      while i < n && is_ident_part(chars[i]) {
        i = i + 1
      }
      let ident = slice_chars(chars, start, i)
      match args.get(ident) {
        Some(v) => out.write_string(v)
        None => out.write_string(ident)
      }
    } else {
      out.write_char(chars[i])
      i = i + 1
    }
  }
  out.to_string()
}

///|
/// Resolve `defined(X)` and `defined X` before macro expansion in `#if`/`#elif`.
fn resolve_defined_ops(expr : String, macros : Map[String, MacroDef]) -> String {
  let chars = expr.to_array()
  let n = chars.length()
  let out = StringBuilder()
  let mut i = 0
  while i < n {
    if is_ident_start(chars[i]) {
      let start = i
      i = i + 1
      while i < n && is_ident_part(chars[i]) {
        i = i + 1
      }
      let ident = slice_chars(chars, start, i)
      if ident == "defined" {
        let mut k = i
        while k < n && is_hspace(chars[k]) {
          k = k + 1
        }
        let has_paren = k < n && chars[k] == '('
        if has_paren {
          k = k + 1
          while k < n && is_hspace(chars[k]) {
            k = k + 1
          }
        }
        let name_start = k
        while k < n && is_ident_part(chars[k]) {
          k = k + 1
        }
        let name = slice_chars(chars, name_start, k)
        if has_paren {
          while k < n && is_hspace(chars[k]) {
            k = k + 1
          }
          if k < n && chars[k] == ')' {
            k = k + 1
          }
        }
        let is_def = name == "GL_ES" ||
          name == "__LINE__" ||
          name == "__FILE__" ||
          name == "__VERSION__" ||
          macros.contains(name)
        out.write_string(if is_def { "1" } else { "0" })
        i = k
      } else {
        out.write_string(ident)
      }
    } else {
      out.write_char(chars[i])
      i = i + 1
    }
  }
  out.to_string()
}

///|
/// Token for preprocessor `#if` constant expression evaluator.
#derive(Eq)
priv enum PpTok {
  IntLit(Int32)
  Ident(String)
  LParen
  RParen
  Question
  Colon
  OrOr
  AndAnd
  Pipe
  Caret
  Amp
  EqEq
  NotEq
  Lt
  Le
  Gt
  Ge
  Shl
  Shr
  Plus
  Minus
  Star
  Slash
  Percent
  Bang
  Tilde
  Eof
}

///|
fn tokenize_pp_expr(expr : String) -> Array[PpTok] {
  let chars = expr.to_array()
  let n = chars.length()
  let toks : Array[PpTok] = []
  let mut i = 0
  while i < n {
    let c = chars[i]
    if is_hspace(c) {
      i = i + 1
      continue
    }
    if c >= '0' && c <= '9' {
      let start = i
      i = i + 1
      while i < n && is_ident_part(chars[i]) {
        i = i + 1
      }
      let txt = slice_chars(chars, start, i)
      match parse_int_literal(txt) {
        Some(v) => toks.push(PpTok::IntLit(v))
        None => toks.push(PpTok::IntLit(0))
      }
      continue
    }
    if is_ident_start(c) {
      let start = i
      i = i + 1
      while i < n && is_ident_part(chars[i]) {
        i = i + 1
      }
      toks.push(PpTok::Ident(slice_chars(chars, start, i)))
      continue
    }
    let next = if i + 1 < n { Some(chars[i + 1]) } else { None }
    match (c, next) {
      ('|', Some('|')) => {
        toks.push(PpTok::OrOr)
        i = i + 2
      }
      ('&', Some('&')) => {
        toks.push(PpTok::AndAnd)
        i = i + 2
      }
      ('=', Some('=')) => {
        toks.push(PpTok::EqEq)
        i = i + 2
      }
      ('!', Some('=')) => {
        toks.push(PpTok::NotEq)
        i = i + 2
      }
      ('<', Some('=')) => {
        toks.push(PpTok::Le)
        i = i + 2
      }
      ('>', Some('=')) => {
        toks.push(PpTok::Ge)
        i = i + 2
      }
      ('<', Some('<')) => {
        toks.push(PpTok::Shl)
        i = i + 2
      }
      ('>', Some('>')) => {
        toks.push(PpTok::Shr)
        i = i + 2
      }
      ('(', _) => {
        toks.push(PpTok::LParen)
        i = i + 1
      }
      (')', _) => {
        toks.push(PpTok::RParen)
        i = i + 1
      }
      ('?', _) => {
        toks.push(PpTok::Question)
        i = i + 1
      }
      (':', _) => {
        toks.push(PpTok::Colon)
        i = i + 1
      }
      ('|', _) => {
        toks.push(PpTok::Pipe)
        i = i + 1
      }
      ('^', _) => {
        toks.push(PpTok::Caret)
        i = i + 1
      }
      ('&', _) => {
        toks.push(PpTok::Amp)
        i = i + 1
      }
      ('<', _) => {
        toks.push(PpTok::Lt)
        i = i + 1
      }
      ('>', _) => {
        toks.push(PpTok::Gt)
        i = i + 1
      }
      ('+', _) => {
        toks.push(PpTok::Plus)
        i = i + 1
      }
      ('-', _) => {
        toks.push(PpTok::Minus)
        i = i + 1
      }
      ('*', _) => {
        toks.push(PpTok::Star)
        i = i + 1
      }
      ('/', _) => {
        toks.push(PpTok::Slash)
        i = i + 1
      }
      ('%', _) => {
        toks.push(PpTok::Percent)
        i = i + 1
      }
      ('!', _) => {
        toks.push(PpTok::Bang)
        i = i + 1
      }
      ('~', _) => {
        toks.push(PpTok::Tilde)
        i = i + 1
      }
      _ => i = i + 1
    }
  }
  toks.push(PpTok::Eof)
  toks
}

///|
priv struct PpExprParser {
  mut depth : Int32
  toks : Array[PpTok]
  mut pos : Int32
  mut has_error : Bool
}

///|
fn PpExprParser::peek(self : PpExprParser) -> PpTok {
  if self.pos < self.toks.length() {
    self.toks[self.pos]
  } else {
    PpTok::Eof
  }
}

///|
fn PpExprParser::bump(self : PpExprParser) -> PpTok {
  let t = self.peek()
  if self.pos < self.toks.length() {
    self.pos = self.pos + 1
  }
  t
}

///|
fn PpExprParser::parse_ternary(self : PpExprParser) -> Int32 {
  if self.depth >= 128 {
    self.has_error = true
    self.pos = self.toks.length()
    return 0
  }
  self.depth += 1
  defer {
    self.depth -= 1
  }

  let cond = self.parse_or_or()
  if self.peek() == PpTok::Question {
    ignore(self.bump())
    let t_val = self.parse_ternary()
    if self.peek() == PpTok::Colon {
      ignore(self.bump())
    } else {
      self.has_error = true
    }
    let f_val = self.parse_ternary()
    if cond != 0 {
      t_val
    } else {
      f_val
    }
  } else {
    cond
  }
}

///|
fn PpExprParser::parse_or_or(self : PpExprParser) -> Int32 {
  let mut left = self.parse_and_and()
  while self.peek() == PpTok::OrOr {
    ignore(self.bump())
    let right = self.parse_and_and()
    left = if left != 0 || right != 0 { 1 } else { 0 }
  }
  left
}

///|
fn PpExprParser::parse_and_and(self : PpExprParser) -> Int32 {
  let mut left = self.parse_bit_or()
  while self.peek() == PpTok::AndAnd {
    ignore(self.bump())
    let right = self.parse_bit_or()
    left = if left != 0 && right != 0 { 1 } else { 0 }
  }
  left
}

///|
fn PpExprParser::parse_bit_or(self : PpExprParser) -> Int32 {
  let mut left = self.parse_bit_xor()
  while self.peek() == PpTok::Pipe {
    ignore(self.bump())
    let right = self.parse_bit_xor()
    left = left | right
  }
  left
}

///|
fn PpExprParser::parse_bit_xor(self : PpExprParser) -> Int32 {
  let mut left = self.parse_bit_and()
  while self.peek() == PpTok::Caret {
    ignore(self.bump())
    let right = self.parse_bit_and()
    left = left ^ right
  }
  left
}

///|
fn PpExprParser::parse_bit_and(self : PpExprParser) -> Int32 {
  let mut left = self.parse_eq()
  while self.peek() == PpTok::Amp {
    ignore(self.bump())
    let right = self.parse_eq()
    left = left & right
  }
  left
}

///|
fn PpExprParser::parse_eq(self : PpExprParser) -> Int32 {
  let mut left = self.parse_rel()
  while true {
    match self.peek() {
      PpTok::EqEq => {
        ignore(self.bump())
        let right = self.parse_rel()
        left = if left == right { 1 } else { 0 }
      }
      PpTok::NotEq => {
        ignore(self.bump())
        let right = self.parse_rel()
        left = if left != right { 1 } else { 0 }
      }
      _ => break
    }
  }
  left
}

///|
fn PpExprParser::parse_rel(self : PpExprParser) -> Int32 {
  let mut left = self.parse_shift()
  while true {
    match self.peek() {
      PpTok::Lt => {
        ignore(self.bump())
        let right = self.parse_shift()
        left = if left < right { 1 } else { 0 }
      }
      PpTok::Le => {
        ignore(self.bump())
        let right = self.parse_shift()
        left = if left <= right { 1 } else { 0 }
      }
      PpTok::Gt => {
        ignore(self.bump())
        let right = self.parse_shift()
        left = if left > right { 1 } else { 0 }
      }
      PpTok::Ge => {
        ignore(self.bump())
        let right = self.parse_shift()
        left = if left >= right { 1 } else { 0 }
      }
      _ => break
    }
  }
  left
}

///|
fn PpExprParser::parse_shift(self : PpExprParser) -> Int32 {
  let mut left = self.parse_add()
  while true {
    match self.peek() {
      PpTok::Shl => {
        ignore(self.bump())
        let right = self.parse_add()
        left = left << right
      }
      PpTok::Shr => {
        ignore(self.bump())
        let right = self.parse_add()
        left = left >> right
      }
      _ => break
    }
  }
  left
}

///|
fn PpExprParser::parse_add(self : PpExprParser) -> Int32 {
  let mut left = self.parse_mul()
  while true {
    match self.peek() {
      PpTok::Plus => {
        ignore(self.bump())
        let right = self.parse_mul()
        left = left + right
      }
      PpTok::Minus => {
        ignore(self.bump())
        let right = self.parse_mul()
        left = left - right
      }
      _ => break
    }
  }
  left
}

///|
fn PpExprParser::parse_mul(self : PpExprParser) -> Int32 {
  let mut left = self.parse_unary()
  while true {
    match self.peek() {
      PpTok::Star => {
        ignore(self.bump())
        let right = self.parse_unary()
        left = left * right
      }
      PpTok::Slash => {
        ignore(self.bump())
        let right = self.parse_unary()
        if right == 0 {
          self.has_error = true
          left = 0
        } else {
          left = (left.to_int64() / right.to_int64()).to_int()
        }
      }
      PpTok::Percent => {
        ignore(self.bump())
        let right = self.parse_unary()
        if right == 0 {
          self.has_error = true
          left = 0
        } else {
          left = (left.to_int64() % right.to_int64()).to_int()
        }
      }
      _ => break
    }
  }
  left
}

///|
fn PpExprParser::parse_unary(self : PpExprParser) -> Int32 {
  if self.depth >= 128 {
    self.has_error = true
    self.pos = self.toks.length()
    return 0
  }
  self.depth += 1
  defer {
    self.depth -= 1
  }

  match self.peek() {
    PpTok::Plus => {
      ignore(self.bump())
      self.parse_unary()
    }
    PpTok::Minus => {
      ignore(self.bump())
      -self.parse_unary()
    }
    PpTok::Bang => {
      ignore(self.bump())
      if self.parse_unary() == 0 {
        1
      } else {
        0
      }
    }
    PpTok::Tilde => {
      ignore(self.bump())
      self.parse_unary().lnot()
    }
    _ => self.parse_primary()
  }
}

///|
fn PpExprParser::parse_primary(self : PpExprParser) -> Int32 {
  match self.bump() {
    PpTok::IntLit(v) => v
    PpTok::Ident(_) => 0 // Per C/GLSL preprocessor spec, undefined identifiers evaluate to 0
    PpTok::LParen => {
      let v = self.parse_ternary()
      if self.peek() == PpTok::RParen {
        ignore(self.bump())
      } else {
        self.has_error = true
      }
      v
    }
    _ => {
      self.has_error = true
      0
    }
  }
}

///|
fn eval_pp_expr(
  raw_expr : String,
  macros : Map[String, MacroDef],
  line_no : Int32,
  version_no : Int32,
) -> (Int32, Bool) {
  let with_def = resolve_defined_ops(raw_expr, macros)
  let expanded = expand_text(with_def, macros, line_no, version_no, 0)
  let toks = tokenize_pp_expr(expanded)
  let parser = PpExprParser::{ depth: 0, toks, pos: 0, has_error: false, }
  let value = parser.parse_ternary()
  if parser.peek() != PpTok::Eof {
    parser.has_error = true
  }
  (value, !parser.has_error)
}

///|
/// Split a string by horizontal whitespace into non-empty tokens.
fn split_words(s : String) -> Array[String] {
  let chars = s.to_array()
  let n = chars.length()
  let words : Array[String] = []
  let mut i = 0
  while i < n {
    while i < n && is_hspace(chars[i]) {
      i = i + 1
    }
    let start = i
    while i < n && !is_hspace(chars[i]) {
      i = i + 1
    }
    if i > start {
      words.push(slice_chars(chars, start, i))
    }
  }
  words
}

///|
/// Preprocess a GLSL ES 3.00 shader source with optional externally injected
/// macro definitions (useful for shader variant / permutation validation).
pub fn preprocess(
  source : String,
  defines~ : Map[String, String] = {},
) -> PreprocessResult {
  let diags : Array[@span.Diagnostic] = []
  let extensions : Array[ExtensionDirective] = []
  let pragmas : Array[String] = []
  let mut version : VersionDirective? = None
  let mut version_no = 300
  let macros : Map[String, MacroDef] = Map([])
  for name, body in defines {
    macros.set(name, MacroDef::{ params: None, body, })
  }
  let physical = []
  let lines = strip_comments_and_splice(source, physical, diags)
  let origins : Array[(Int32, Int32)] = []
  let mut cursor = 0
  let out_lines : Array[String] = []
  let if_stack : Array[IfFrame] = []
  let mut seen_code_or_directive = false
  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let line_no = idx + 1
    let line = lines[idx]
    let start = cursor
    let count = line.char_length()
    cursor += count + 1
    if idx > 0 {
      let newline = physical[start - 1]
      origins.push((newline, newline + 1))
    }
    let trimmed = trim_string(line)
    let active = if if_stack.length() == 0 {
      true
    } else {
      if_stack[if_stack.length() - 1].current_active
    }
    if trimmed == "" {
      out_lines.push("")
      continue
    }
    let tchars = trimmed.to_array()
    if tchars[0] != '#' {
      if active {
        seen_code_or_directive = true
        let mut copied = 0
        fn copy_to(end : Int32) {
          for j in copied..<end {
            let off = physical[start + j]
            origins.push((off, off + 1))
          }
          copied = end
        }
        let expanded = expand_text(line, macros, line_no, version_no, 0, on_expansion=fn(
          lo,
          hi,
          value,
        ) {
          copy_to(lo)
          let site = (physical[start + lo], physical[start + hi - 1] + 1)
          for _ in 0..<value.char_length() {
            origins.push(site)
          }
          copied = hi
        })
        copy_to(count)
        out_lines.push(expanded)
      } else {
        out_lines.push("")
      }
      continue
    }
    // Parse directive name after '#'
    let mut k = 1
    while k < tchars.length() && is_hspace(tchars[k]) {
      k = k + 1
    }
    let d_start = k
    while k < tchars.length() && is_ident_part(tchars[k]) {
      k = k + 1
    }
    let dir = slice_chars(tchars, d_start, k)
    let rest = trim_string(slice_chars(tchars, k, tchars.length()))
    // Conditional compilation directives are always processed even in inactive branches
    if dir == "if" || dir == "ifdef" || dir == "ifndef" {
      if !active {
        if_stack.push(IfFrame::{
          parent_active: false,
          taken: true,
          current_active: false,
          seen_else: false,
          open_line: line_no,
        })
      } else {
        let cond = if dir == "ifdef" {
          let name = match split_words(rest).get(0) {
            Some(w) => w
            None => {
              diags.push(
                @span.Diagnostic::error(
                  "E102",
                  "missing macro name in #ifdef",
                  make_line_span(line_no, 1, trimmed.length()),
                ),
              )
              ""
            }
          }
          name == "GL_ES" || macros.contains(name)
        } else if dir == "ifndef" {
          let name = match split_words(rest).get(0) {
            Some(w) => w
            None => {
              diags.push(
                @span.Diagnostic::error(
                  "E102",
                  "missing macro name in #ifndef",
                  make_line_span(line_no, 1, trimmed.length()),
                ),
              )
              ""
            }
          }
          !(name == "GL_ES" || macros.contains(name))
        } else {
          let (v, ok) = eval_pp_expr(rest, macros, line_no, version_no)
          if !ok {
            diags.push(
              @span.Diagnostic::error(
                "E103",
                "invalid constant expression in #if: \{rest}",
                make_line_span(line_no, 1, trimmed.length()),
              ),
            )
          }
          v != 0
        }
        if_stack.push(IfFrame::{
          parent_active: true,
          taken: cond,
          current_active: cond,
          seen_else: false,
          open_line: line_no,
        })
      }
      out_lines.push("")
      continue
    }
    if dir == "elif" {
      if if_stack.length() == 0 {
        diags.push(
          @span.Diagnostic::error(
            "E104",
            "#elif without matching #if",
            make_line_span(line_no, 1, trimmed.length()),
          ),
        )
      } else {
        let top = if_stack[if_stack.length() - 1]
        if top.seen_else {
          diags.push(
            @span.Diagnostic::error(
              "E104",
              "#elif after #else",
              make_line_span(line_no, 1, trimmed.length()),
            ),
          )
        } else if !top.parent_active || top.taken {
          top.current_active = false
        } else {
          let (v, ok) = eval_pp_expr(rest, macros, line_no, version_no)
          if !ok {
            diags.push(
              @span.Diagnostic::error(
                "E103",
                "invalid constant expression in #elif: \{rest}",
                make_line_span(line_no, 1, trimmed.length()),
              ),
            )
          }
          if v != 0 {
            top.taken = true
            top.current_active = true
          } else {
            top.current_active = false
          }
        }
      }
      out_lines.push("")
      continue
    }
    if dir == "else" {
      if if_stack.length() == 0 {
        diags.push(
          @span.Diagnostic::error(
            "E104",
            "#else without matching #if",
            make_line_span(line_no, 1, trimmed.length()),
          ),
        )
      } else {
        let top = if_stack[if_stack.length() - 1]
        if top.seen_else {
          diags.push(
            @span.Diagnostic::error(
              "E104",
              "duplicate #else in conditional block",
              make_line_span(line_no, 1, trimmed.length()),
            ),
          )
        } else {
          top.seen_else = true
          top.current_active = top.parent_active && !top.taken
          top.taken = true
        }
      }
      out_lines.push("")
      continue
    }
    if dir == "endif" {
      if if_stack.length() == 0 {
        diags.push(
          @span.Diagnostic::error(
            "E104",
            "#endif without matching #if",
            make_line_span(line_no, 1, trimmed.length()),
          ),
        )
      } else {
        ignore(if_stack.pop())
      }
      out_lines.push("")
      continue
    }
    // Skip non-conditional directives when inside an inactive branch
    if !active {
      out_lines.push("")
      continue
    }
    if dir == "" {
      // Null directive `#`
      out_lines.push("")
      continue
    }
    if dir == "version" {
      let span = make_line_span(line_no, 1, trimmed.length())
      if seen_code_or_directive || version is Some(_) {
        diags.push(
          @span.Diagnostic::error(
            "E105", "#version directive must occur on the first non-comment line and appear at most once",
            span,
          ),
        )
      }
      let words = split_words(rest)
      if words.length() == 0 {
        diags.push(
          @span.Diagnostic::error(
            "E106", "missing version number in #version directive", span,
          ),
        )
      } else {
        match parse_int_literal(words[0]) {
          None =>
            diags.push(
              @span.Diagnostic::error(
                "E106",
                "invalid version number '\{words[0]}' in #version directive",
                span,
              ),
            )
          Some(num) => {
            let profile = if words.length() >= 2 { words[1] } else { "" }
            if num == 300 && profile != "es" {
              diags.push(
                @span.Diagnostic::error(
                  "E106", "GLSL ES 3.00 requires '#version 300 es'", span,
                ),
              )
            }
            version_no = num
            version = Some(VersionDirective::{ number: num, profile, span, })
          }
        }
      }
      seen_code_or_directive = true
      out_lines.push("")
      continue
    }
    seen_code_or_directive = true
    if dir == "extension" {
      let span = make_line_span(line_no, 1, trimmed.length())
      let rchars = rest.to_array()
      let mut colon = -1
      for j = 0; j < rchars.length(); j = j + 1 {
        if rchars[j] == ':' {
          colon = j
          break
        }
      }
      if colon < 0 {
        diags.push(
          @span.Diagnostic::error(
            "E107", "malformed #extension directive; expected '<name> : <behavior>'",
            span,
          ),
        )
      } else {
        let name = trim_string(slice_chars(rchars, 0, colon))
        let behavior = trim_string(
          slice_chars(rchars, colon + 1, rchars.length()),
        )
        if behavior != "require" &&
          behavior != "enable" &&
          behavior != "warn" &&
          behavior != "disable" {
          diags.push(
            @span.Diagnostic::error(
              "E107",
              "invalid #extension behavior '\{behavior}' (expected require, enable, warn, or disable)",
              span,
            ),
          )
        } else {
          extensions.push(ExtensionDirective::{ name, behavior, span, })
        }
      }
      out_lines.push("")
      continue
    }
    if dir == "pragma" {
      pragmas.push(rest)
      out_lines.push("")
      continue
    }
    if dir == "line" {
      out_lines.push("")
      continue
    }
    if dir == "error" {
      diags.push(
        @span.Diagnostic::error(
          "E108",
          "#error \{rest}",
          make_line_span(line_no, 1, trimmed.length()),
        ),
      )
      out_lines.push("")
      continue
    }
    if dir == "define" {
      let rchars = rest.to_array()
      let rn = rchars.length()
      let mut p = 0
      while p < rn && is_ident_part(rchars[p]) {
        p = p + 1
      }
      if p == 0 || !is_ident_start(rchars[0]) {
        diags.push(
          @span.Diagnostic::error(
            "E109",
            "invalid macro name in #define",
            make_line_span(line_no, 1, trimmed.length()),
          ),
        )
      } else {
        let name = slice_chars(rchars, 0, p)
        // Function-like macro ONLY if '(' immediately follows name (no whitespace!)
        if p < rn && rchars[p] == '(' {
          p = p + 1
          let params : Array[String] = []
          let mut closed = false
          while p < rn {
            while p < rn && is_hspace(rchars[p]) {
              p = p + 1
            }
            if p < rn && rchars[p] == ')' {
              p = p + 1
              closed = true
              break
            }
            let ps = p
            while p < rn && is_ident_part(rchars[p]) {
              p = p + 1
            }
            if p > ps {
              params.push(slice_chars(rchars, ps, p))
            }
            while p < rn && is_hspace(rchars[p]) {
              p = p + 1
            }
            if p < rn && rchars[p] == ',' {
              p = p + 1
            } else if p < rn && rchars[p] == ')' {
              p = p + 1
              closed = true
              break
            } else {
              break
            }
          }
          if !closed {
            diags.push(
              @span.Diagnostic::error(
                "E109",
                "unterminated parameter list in #define \{name}",
                make_line_span(line_no, 1, trimmed.length()),
              ),
            )
          } else {
            let body = trim_string(slice_chars(rchars, p, rn))
            macros.set(name, MacroDef::{ params: Some(params), body, })
          }
        } else {
          let body = trim_string(slice_chars(rchars, p, rn))
          macros.set(name, MacroDef::{ params: None, body, })
        }
      }
      out_lines.push("")
      continue
    }
    if dir == "undef" {
      let words = split_words(rest)
      if words.length() > 0 {
        macros.remove(words[0])
      }
      out_lines.push("")
      continue
    }
    diags.push(
      @span.Diagnostic::error(
        "E110",
        "unknown preprocessor directive '#\{dir}'",
        make_line_span(line_no, 1, trimmed.length()),
      ),
    )
    out_lines.push("")
  }
  for frame in if_stack {
    diags.push(
      @span.Diagnostic::error(
        "E104",
        "unterminated #if/#ifdef block opened at line \{frame.open_line}",
        make_line_span(frame.open_line, 1, 3),
      ),
    )
  }
  let joined = StringBuilder()
  for idx = 0; idx < out_lines.length(); idx = idx + 1 {
    if idx > 0 {
      joined.write_char('\n')
    }
    joined.write_string(out_lines[idx])
  }
  let eof = source.char_length()
  origins.push((eof, eof))
  PreprocessResult::{
    origins,
    source: joined.to_string(),
    version,
    extensions,
    pragmas,
    diagnostics: diags,
  }
}
