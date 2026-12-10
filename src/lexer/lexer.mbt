///|
/// Token classification for GLSL ES 3.00 (WebGL2).
#derive(Eq, Debug)
pub(all) enum TokenKind {
  // Literals & identifiers
  Ident(String)
  IntLit(Int32)
  UintLit(Int32)
  FloatLit(String)
  BoolLit(Bool)
  // Control-flow keywords
  KwIf
  KwElse
  KwFor
  KwWhile
  KwDo
  KwSwitch
  KwCase
  KwDefault
  KwBreak
  KwContinue
  KwReturn
  KwDiscard
  // Declaration & qualifier keywords
  KwStruct
  KwConst
  KwUniform
  KwIn
  KwOut
  KwInout
  KwCentroid
  KwFlat
  KwSmooth
  KwInvariant
  KwLayout
  KwPrecision
  KwLowp
  KwMediump
  KwHighp
  // Built-in type keywords (normalized by name)
  TypeKw(String)
  // Delimiters
  LParen
  RParen
  LBracket
  RBracket
  LBrace
  RBrace
  Semicolon
  Comma
  Dot
  Question
  Colon
  // Operators
  Plus
  Minus
  Star
  Slash
  Percent
  PlusPlus
  MinusMinus
  Bang
  Tilde
  Amp
  Pipe
  Caret
  AndAnd
  OrOr
  XorXor
  Shl
  Shr
  Lt
  Le
  Gt
  Ge
  EqEq
  NotEq
  Assign
  AddAssign
  SubAssign
  MulAssign
  DivAssign
  ModAssign
  ShlAssign
  ShrAssign
  AndAssign
  XorAssign
  OrAssign
  Eof
}

///|
/// A lexed GLSL token carrying its source span.
#derive(Eq, Debug)
pub(all) struct Token {
  kind : TokenKind
  span : @span.Span
}

///|
/// Result of tokenizing a preprocessed GLSL ES 3.00 source.
#derive(Eq, Debug)
pub(all) struct LexResult {
  tokens : Array[Token]
  diagnostics : Array[@span.Diagnostic]
}

///|
fn is_ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn is_hex_digit(c : Char) -> Bool {
  is_digit(c) || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
}

///|
fn is_ident_part(c : Char) -> Bool {
  is_ident_start(c) || is_digit(c)
}

///|
fn is_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

///|
fn slice_str(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn is_builtin_type_keyword(word : String) -> Bool {
  match word {
    "void"
    | "bool"
    | "int"
    | "uint"
    | "float"
    | "vec2"
    | "vec3"
    | "vec4"
    | "ivec2"
    | "ivec3"
    | "ivec4"
    | "uvec2"
    | "uvec3"
    | "uvec4"
    | "bvec2"
    | "bvec3"
    | "bvec4"
    | "mat2"
    | "mat3"
    | "mat4"
    | "mat2x2"
    | "mat2x3"
    | "mat2x4"
    | "mat3x2"
    | "mat3x3"
    | "mat3x4"
    | "mat4x2"
    | "mat4x3"
    | "mat4x4"
    | "sampler2D"
    | "sampler3D"
    | "samplerCube"
    | "sampler2DArray"
    | "isampler2D"
    | "isampler3D"
    | "isamplerCube"
    | "isampler2DArray"
    | "usampler2D"
    | "usampler3D"
    | "usamplerCube"
    | "usampler2DArray"
    | "sampler2DShadow"
    | "samplerCubeShadow"
    | "sampler2DArrayShadow" => true
    _ => false
  }
}

///|
fn is_reserved_glsl_es3_word(word : String) -> Bool {
  match word {
    "attribute"
    | "varying"
    | "double"
    | "dvec2"
    | "dvec3"
    | "dvec4"
    | "dmat2"
    | "dmat3"
    | "dmat4"
    | "goto"
    | "sizeof"
    | "class"
    | "namespace"
    | "template"
    | "typedef"
    | "enum"
    | "union"
    | "extern"
    | "static"
    | "inline"
    | "public"
    | "using"
    | "interface"
    | "half"
    | "fixed"
    | "unsigned" => true
    _ => false
  }
}

///|
fn classify_word(word : String) -> TokenKind {
  match word {
    "true" => TokenKind::BoolLit(true)
    "false" => TokenKind::BoolLit(false)
    "if" => TokenKind::KwIf
    "else" => TokenKind::KwElse
    "for" => TokenKind::KwFor
    "while" => TokenKind::KwWhile
    "do" => TokenKind::KwDo
    "switch" => TokenKind::KwSwitch
    "case" => TokenKind::KwCase
    "default" => TokenKind::KwDefault
    "break" => TokenKind::KwBreak
    "continue" => TokenKind::KwContinue
    "return" => TokenKind::KwReturn
    "discard" => TokenKind::KwDiscard
    "struct" => TokenKind::KwStruct
    "const" => TokenKind::KwConst
    "uniform" => TokenKind::KwUniform
    "in" => TokenKind::KwIn
    "out" => TokenKind::KwOut
    "inout" => TokenKind::KwInout
    "centroid" => TokenKind::KwCentroid
    "flat" => TokenKind::KwFlat
    "smooth" => TokenKind::KwSmooth
    "invariant" => TokenKind::KwInvariant
    "layout" => TokenKind::KwLayout
    "precision" => TokenKind::KwPrecision
    "lowp" => TokenKind::KwLowp
    "mediump" => TokenKind::KwMediump
    "highp" => TokenKind::KwHighp
    _ =>
      if is_builtin_type_keyword(word) {
        TokenKind::TypeKw(word)
      } else {
        TokenKind::Ident(word)
      }
  }
}

///|
fn parse_int_base(
  chars : Array[Char],
  start : Int32,
  end : Int32,
  base : Int32,
) -> Int32 {
  let mut v = 0
  for i = start; i < end; i = i + 1 {
    let c = chars[i]
    let d = if c >= '0' && c <= '9' {
      c.to_int() - '0'.to_int()
    } else if c >= 'a' && c <= 'f' {
      c.to_int() - 'a'.to_int() + 10
    } else {
      c.to_int() - 'A'.to_int() + 10
    }
    v = v * base + d
  }
  v
}

///|
/// Tokenize a preprocessed GLSL ES 3.00 source string.
pub fn lex(source : String) -> LexResult {
  let idx = @span.LineIndex::new(source)
  let chars = source.to_array()
  let n = chars.length()
  let tokens : Array[Token] = []
  let diags : Array[@span.Diagnostic] = []
  let mut i = 0
  while i < n {
    let c = chars[i]
    if is_ws(c) {
      i = i + 1
      continue
    }
    // Defensive comment skipping if caller invokes lex() directly without preproc
    if c == '/' && i + 1 < n && chars[i + 1] == '/' {
      i = i + 2
      while i < n && chars[i] != '\n' {
        i = i + 1
      }
      continue
    }
    if c == '/' && i + 1 < n && chars[i + 1] == '*' {
      let start = i
      i = i + 2
      let mut closed = false
      while i < n {
        if chars[i] == '*' && i + 1 < n && chars[i + 1] == '/' {
          i = i + 2
          closed = true
          break
        }
        i = i + 1
      }
      if !closed {
        diags.push(
          @span.Diagnostic::error(
            "E201",
            "unterminated block comment",
            idx.span_of(start, i),
          ),
        )
      }
      continue
    }
    // Identifiers & keywords
    if is_ident_start(c) {
      let start = i
      i = i + 1
      while i < n && is_ident_part(chars[i]) {
        i = i + 1
      }
      let word = slice_str(chars, start, i)
      let span = idx.span_of(start, i)
      if is_reserved_glsl_es3_word(word) {
        diags.push(
          @span.Diagnostic::error(
            "E202",
            "reserved or unsupported GLSL ES 3.00 keyword '\{word}'",
            span,
          ),
        )
      }
      tokens.push(Token::{ kind: classify_word(word), span, })
      continue
    }
    // Numeric literals (int, uint, hex, octal, float including leading `.5`)
    if is_digit(c) || (c == '.' && i + 1 < n && is_digit(chars[i + 1])) {
      let start = i
      // Hex integer literal
      if c == '0' && i + 1 < n && (chars[i + 1] == 'x' || chars[i + 1] == 'X') {
        i = i + 2
        let digits_start = i
        while i < n && is_hex_digit(chars[i]) {
          i = i + 1
        }
        let digits_end = i
        let is_uint = i < n && (chars[i] == 'u' || chars[i] == 'U')
        if is_uint {
          i = i + 1
        }
        let span = idx.span_of(start, i)
        if digits_end == digits_start {
          diags.push(
            @span.Diagnostic::error(
              "E203", "malformed hexadecimal literal", span,
            ),
          )
          tokens.push(Token::{ kind: TokenKind::IntLit(0), span, })
        } else {
          let val = parse_int_base(chars, digits_start, digits_end, 16)
          let kind = if is_uint {
            TokenKind::UintLit(val)
          } else {
            TokenKind::IntLit(val)
          }
          tokens.push(Token::{ kind, span, })
        }
        continue
      }
      let mut is_float = false
      while i < n && is_digit(chars[i]) {
        i = i + 1
      }
      if i < n && chars[i] == '.' {
        is_float = true
        i = i + 1
        while i < n && is_digit(chars[i]) {
          i = i + 1
        }
      }
      if i < n && (chars[i] == 'e' || chars[i] == 'E') {
        is_float = true
        i = i + 1
        if i < n && (chars[i] == '+' || chars[i] == '-') {
          i = i + 1
        }
        let exp_start = i
        while i < n && is_digit(chars[i]) {
          i = i + 1
        }
        if i == exp_start {
          diags.push(
            @span.Diagnostic::error(
              "E203",
              "missing exponent digits in floating-point literal",
              idx.span_of(start, i),
            ),
          )
        }
      }
      if is_float {
        if i < n && (chars[i] == 'f' || chars[i] == 'F') {
          i = i + 1
        }
        let span = idx.span_of(start, i)
        tokens.push(Token::{
          kind: TokenKind::FloatLit(slice_str(chars, start, i)),
          span,
        })
      } else if i < n && (chars[i] == 'f' || chars[i] == 'F') {
        // GLSL ES 3.00 allows e.g. `1f`? Actually §4.1.4 requires `.` or exponent before `f`
        i = i + 1
        let span = idx.span_of(start, i)
        diags.push(
          @span.Diagnostic::error(
            "E203", "floating-point suffix 'f' requires a decimal point or exponent in GLSL ES 3.00",
            span,
          ),
        )
        tokens.push(Token::{
          kind: TokenKind::FloatLit(slice_str(chars, start, i)),
          span,
        })
      } else {
        let digits_end = i
        let is_uint = i < n && (chars[i] == 'u' || chars[i] == 'U')
        if is_uint {
          i = i + 1
        }
        let span = idx.span_of(start, i)
        let is_octal = digits_end - start > 1 && chars[start] == '0'
        let mut bad_octal = false
        if is_octal {
          for k = start + 1; k < digits_end; k = k + 1 {
            if chars[k] > '7' {
              bad_octal = true
            }
          }
        }
        if bad_octal {
          diags.push(
            @span.Diagnostic::error(
              "E203", "invalid digit in octal integer literal", span,
            ),
          )
        }
        let base = if is_octal && !bad_octal { 8 } else { 10 }
        let val = parse_int_base(chars, start, digits_end, base)
        let kind = if is_uint {
          TokenKind::UintLit(val)
        } else {
          TokenKind::IntLit(val)
        }
        tokens.push(Token::{ kind, span, })
      }
      continue
    }
    // 3-character operators
    let start = i
    if i + 2 < n {
      let c1 = chars[i + 1]
      let c2 = chars[i + 2]
      if c == '<' && c1 == '<' && c2 == '=' {
        i = i + 3
        tokens.push(Token::{
          kind: TokenKind::ShlAssign,
          span: idx.span_of(start, i),
        })
        continue
      }
      if c == '>' && c1 == '>' && c2 == '=' {
        i = i + 3
        tokens.push(Token::{
          kind: TokenKind::ShrAssign,
          span: idx.span_of(start, i),
        })
        continue
      }
    }
    // 2-character operators
    if i + 1 < n {
      let c1 = chars[i + 1]
      let two : TokenKind? = match (c, c1) {
        ('+', '+') => Some(TokenKind::PlusPlus)
        ('-', '-') => Some(TokenKind::MinusMinus)
        ('+', '=') => Some(TokenKind::AddAssign)
        ('-', '=') => Some(TokenKind::SubAssign)
        ('*', '=') => Some(TokenKind::MulAssign)
        ('/', '=') => Some(TokenKind::DivAssign)
        ('%', '=') => Some(TokenKind::ModAssign)
        ('&', '=') => Some(TokenKind::AndAssign)
        ('|', '=') => Some(TokenKind::OrAssign)
        ('^', '=') => Some(TokenKind::XorAssign)
        ('<', '<') => Some(TokenKind::Shl)
        ('>', '>') => Some(TokenKind::Shr)
        ('<', '=') => Some(TokenKind::Le)
        ('>', '=') => Some(TokenKind::Ge)
        ('=', '=') => Some(TokenKind::EqEq)
        ('!', '=') => Some(TokenKind::NotEq)
        ('&', '&') => Some(TokenKind::AndAnd)
        ('|', '|') => Some(TokenKind::OrOr)
        ('^', '^') => Some(TokenKind::XorXor)
        _ => None
      }
      match two {
        Some(kind) => {
          i = i + 2
          tokens.push(Token::{ kind, span: idx.span_of(start, i), })
          continue
        }
        None => ()
      }
    }
    // 1-character operators and delimiters
    let one : TokenKind? = match c {
      '(' => Some(TokenKind::LParen)
      ')' => Some(TokenKind::RParen)
      '[' => Some(TokenKind::LBracket)
      ']' => Some(TokenKind::RBracket)
      '{' => Some(TokenKind::LBrace)
      '}' => Some(TokenKind::RBrace)
      ';' => Some(TokenKind::Semicolon)
      ',' => Some(TokenKind::Comma)
      '.' => Some(TokenKind::Dot)
      '?' => Some(TokenKind::Question)
      ':' => Some(TokenKind::Colon)
      '+' => Some(TokenKind::Plus)
      '-' => Some(TokenKind::Minus)
      '*' => Some(TokenKind::Star)
      '/' => Some(TokenKind::Slash)
      '%' => Some(TokenKind::Percent)
      '!' => Some(TokenKind::Bang)
      '~' => Some(TokenKind::Tilde)
      '&' => Some(TokenKind::Amp)
      '|' => Some(TokenKind::Pipe)
      '^' => Some(TokenKind::Caret)
      '<' => Some(TokenKind::Lt)
      '>' => Some(TokenKind::Gt)
      '=' => Some(TokenKind::Assign)
      _ => None
    }
    match one {
      Some(kind) => {
        i = i + 1
        tokens.push(Token::{ kind, span: idx.span_of(start, i), })
      }
      None => {
        i = i + 1
        diags.push(
          @span.Diagnostic::error(
            "E204",
            "unexpected character '\{c}'",
            idx.span_of(start, i),
          ),
        )
      }
    }
  }
  tokens.push(Token::{ kind: TokenKind::Eof, span: idx.span_of(n, n), })
  LexResult::{ tokens, diagnostics: diags, }
}
