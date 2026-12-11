///|
/// Output of parsing a GLSL ES 3.00 token stream.
#derive(Eq, Debug)
pub(all) struct ParseResult {
  unit : @ast.TranslationUnit
  diagnostics : Array[@span.Diagnostic]
}

///|
priv struct Parser {
  tokens : Array[@lexer.Token]
  mut depth : Int32
  mut pos : Int32
  diags : Array[@span.Diagnostic]
  known_structs : Map[String, Bool]
}

///|
fn Parser::new(tokens : Array[@lexer.Token]) -> Parser {
  Parser::{ tokens, depth: 0, pos: 0, diags: [], known_structs: Map([]), }
}

///|
fn Parser::peek_at(self : Parser, delta : Int32) -> @lexer.Token {
  let idx = self.pos + delta
  if idx < self.tokens.length() {
    self.tokens[idx]
  } else {
    self.tokens[self.tokens.length() - 1]
  }
}

///|
fn Parser::peek(self : Parser) -> @lexer.Token {
  self.peek_at(0)
}

///|
fn Parser::peek_kind(self : Parser) -> @lexer.TokenKind {
  self.peek().kind
}

///|
fn Parser::is_eof(self : Parser) -> Bool {
  self.peek_kind() == @lexer.TokenKind::Eof
}

///|
fn Parser::bump(self : Parser) -> @lexer.Token {
  let tok = self.peek()
  if self.pos + 1 < self.tokens.length() {
    self.pos = self.pos + 1
  }
  tok
}

///|
fn Parser::error(self : Parser, msg : String, span : @span.Span) -> Unit {
  self.diags.push(@span.Diagnostic::error("E210", msg, span))
}

///|
fn Parser::expect(
  self : Parser,
  kind : @lexer.TokenKind,
  label : String,
) -> @lexer.Token? {
  if self.peek_kind() == kind {
    Some(self.bump())
  } else {
    self.error("expected \{label}", self.peek().span)
    None
  }
}

///|
fn Parser::expect_ident(self : Parser, label : String) -> (String, @span.Span)? {
  match self.peek_kind() {
    @lexer.TokenKind::Ident(name) => {
      let tok = self.bump()
      Some((name, tok.span))
    }
    _ => {
      self.error("expected \{label}", self.peek().span)
      None
    }
  }
}

///|
fn Parser::synchronize_top(self : Parser) -> Unit {
  while !self.is_eof() {
    match self.peek_kind() {
      @lexer.TokenKind::Semicolon => {
        ignore(self.bump())
        return
      }
      @lexer.TokenKind::RBrace => {
        ignore(self.bump())
        return
      }
      @lexer.TokenKind::KwPrecision
      | @lexer.TokenKind::KwStruct
      | @lexer.TokenKind::KwUniform
      | @lexer.TokenKind::KwLayout
      | @lexer.TokenKind::KwIn
      | @lexer.TokenKind::KwOut => return
      _ => ignore(self.bump())
    }
  }
}

///|
fn Parser::synchronize_stmt(self : Parser) -> Unit {
  while !self.is_eof() {
    match self.peek_kind() {
      @lexer.TokenKind::Semicolon => {
        ignore(self.bump())
        return
      }
      @lexer.TokenKind::RBrace => return
      @lexer.TokenKind::KwIf
      | @lexer.TokenKind::KwFor
      | @lexer.TokenKind::KwWhile
      | @lexer.TokenKind::KwDo
      | @lexer.TokenKind::KwSwitch
      | @lexer.TokenKind::KwReturn
      | @lexer.TokenKind::KwBreak
      | @lexer.TokenKind::KwContinue
      | @lexer.TokenKind::KwDiscard => return
      _ => ignore(self.bump())
    }
  }
}

///|
fn Parser::parse_precision_qual(self : Parser) -> @ast.PrecisionQual? {
  match self.peek_kind() {
    @lexer.TokenKind::KwLowp => {
      ignore(self.bump())
      Some(@ast.PrecisionQual::Lowp)
    }
    @lexer.TokenKind::KwMediump => {
      ignore(self.bump())
      Some(@ast.PrecisionQual::Mediump)
    }
    @lexer.TokenKind::KwHighp => {
      ignore(self.bump())
      Some(@ast.PrecisionQual::Highp)
    }
    _ => None
  }
}

///|
fn Parser::parse_layout_list(self : Parser) -> Array[@ast.LayoutItem] {
  let items : Array[@ast.LayoutItem] = []
  ignore(self.expect(@lexer.TokenKind::LParen, "'(' after layout"))
  while !self.is_eof() && self.peek_kind() != @lexer.TokenKind::RParen {
    let name = match self.peek_kind() {
      @lexer.TokenKind::Ident(s) => {
        ignore(self.bump())
        s
      }
      _ => {
        self.error("expected layout qualifier identifier", self.peek().span)
        break
      }
    }
    let mut val : Int32? = None
    if self.peek_kind() == @lexer.TokenKind::Assign {
      ignore(self.bump())
      let mut neg = false
      if self.peek_kind() == @lexer.TokenKind::Minus {
        neg = true
        ignore(self.bump())
      }
      match self.peek_kind() {
        @lexer.TokenKind::IntLit(n) => {
          ignore(self.bump())
          val = Some(if neg { -n } else { n })
        }
        @lexer.TokenKind::UintLit(n) => {
          ignore(self.bump())
          val = Some(if neg { -n } else { n })
        }
        _ =>
          self.error("expected integer constant in layout()", self.peek().span)
      }
    }
    items.push(@ast.LayoutItem::{ name, value: val, })
    if self.peek_kind() == @lexer.TokenKind::Comma {
      ignore(self.bump())
    } else {
      break
    }
  }
  ignore(self.expect(@lexer.TokenKind::RParen, "')' to close layout(...)"))
  items
}

///|
fn Parser::parse_type_qualifier(self : Parser) -> @ast.TypeQualifier {
  let mut centroid = false
  let mut invariant = false
  let mut interp : @ast.InterpQual? = None
  let layout : Array[@ast.LayoutItem] = []
  let mut storage : @ast.StorageQual? = None
  let mut precision : @ast.PrecisionQual? = None
  let start = self.pos
  while !self.is_eof() {
    match self.peek_kind() {
      @lexer.TokenKind::KwInvariant => {
        if self.pos != start {
          self.error("invariant must be the first qualifier", self.peek().span)
        }
        ignore(self.bump())
        invariant = true
      }
      @lexer.TokenKind::KwFlat | @lexer.TokenKind::KwSmooth => {
        let tok = self.bump()
        if centroid ||
          interp is Some(_) ||
          storage is Some(_) ||
          precision is Some(_) {
          self.error(
            "interpolation must occur once before storage and precision",
            tok.span,
          )
        }
        interp = if tok.kind == @lexer.TokenKind::KwFlat {
          Some(Flat)
        } else {
          Some(Smooth)
        }
      }
      @lexer.TokenKind::KwLayout => {
        ignore(self.bump())
        for item in self.parse_layout_list() {
          layout.push(item)
        }
      }
      @lexer.TokenKind::KwCentroid => {
        if centroid || storage is Some(_) || precision is Some(_) {
          self.error(
            "centroid must occur once before storage and precision",
            self.peek().span,
          )
        }
        ignore(self.bump())
        centroid = true
      }
      @lexer.TokenKind::KwConst => {
        ignore(self.bump())
        storage = Some(@ast.StorageQual::Const)
      }
      @lexer.TokenKind::KwIn => {
        if precision is Some(_) {
          self.error("precision must follow storage", self.peek().span)
        }
        ignore(self.bump())
        storage = Some(@ast.StorageQual::In)
      }
      @lexer.TokenKind::KwOut => {
        if precision is Some(_) {
          self.error("precision must follow storage", self.peek().span)
        }
        ignore(self.bump())
        storage = Some(@ast.StorageQual::Out)
      }
      @lexer.TokenKind::KwInout => {
        ignore(self.bump())
        storage = Some(@ast.StorageQual::Inout)
      }
      @lexer.TokenKind::KwUniform => {
        ignore(self.bump())
        storage = Some(@ast.StorageQual::Uniform)
      }
      @lexer.TokenKind::KwLowp => {
        ignore(self.bump())
        precision = Some(@ast.PrecisionQual::Lowp)
      }
      @lexer.TokenKind::KwMediump => {
        ignore(self.bump())
        precision = Some(@ast.PrecisionQual::Mediump)
      }
      @lexer.TokenKind::KwHighp => {
        ignore(self.bump())
        precision = Some(@ast.PrecisionQual::Highp)
      }
      _ => break
    }
  }
  if centroid {
    storage = match storage {
      Some(In) => Some(CentroidIn)
      Some(Out) => Some(CentroidOut)
      _ => {
        self.error("centroid requires in or out storage", self.peek().span)
        storage
      }
    }
  }
  @ast.TypeQualifier::{ invariant, interp, layout, storage, precision, }
}

///|
fn Parser::parse_optional_array_dim(self : Parser) -> @ast.Expr? {
  if self.peek_kind() == @lexer.TokenKind::LBracket {
    ignore(self.bump())
    let expr = if self.peek_kind() == @lexer.TokenKind::RBracket {
      @ast.Expr::IntLit(0, self.peek().span)
    } else {
      self.parse_assignment_expr()
    }
    ignore(self.expect(@lexer.TokenKind::RBracket, "']'"))
    Some(expr)
  } else {
    None
  }
}

///|
fn Parser::parse_type_spec(self : Parser) -> @ast.TypeSpec? {
  match self.peek_kind() {
    @lexer.TokenKind::TypeKw(name) => {
      let tok = self.bump()
      let arr = self.parse_optional_array_dim()
      Some(@ast.TypeSpec::{
        name,
        is_builtin: true,
        array_size: arr,
        span: tok.span,
      })
    }
    @lexer.TokenKind::Ident(name) => {
      let tok = self.bump()
      let arr = self.parse_optional_array_dim()
      Some(@ast.TypeSpec::{
        name,
        is_builtin: false,
        array_size: arr,
        span: tok.span,
      })
    }
    _ => {
      self.error("expected type specifier", self.peek().span)
      None
    }
  }
}

///|
fn Parser::parse_field_list(self : Parser) -> Array[@ast.FieldDecl] {
  let fields : Array[@ast.FieldDecl] = []
  ignore(self.expect(@lexer.TokenKind::LBrace, "'{'"))
  while !self.is_eof() && self.peek_kind() != @lexer.TokenKind::RBrace {
    let start_span = self.peek().span
    let qual = self.parse_type_qualifier()
    match self.parse_type_spec() {
      None => {
        ignore(self.bump())
        self.synchronize_stmt()
        continue
      }
      Some(ty) => {
        while !self.is_eof() {
          match self.expect_ident("field name") {
            None => break
            Some((fname, fspan)) => {
              let arr = self.parse_optional_array_dim()
              fields.push(@ast.FieldDecl::{
                qual,
                ty,
                name: fname,
                array_size: arr,
                span: start_span.merge(fspan),
              })
            }
          }
          if self.peek_kind() == @lexer.TokenKind::Comma {
            ignore(self.bump())
          } else {
            break
          }
        }
        ignore(self.expect(@lexer.TokenKind::Semicolon, "';' after field"))
      }
    }
  }
  ignore(self.expect(@lexer.TokenKind::RBrace, "'}'"))
  fields
}

///|
fn Parser::parse_top_decl(self : Parser) -> @ast.Decl? {
  let start_span = self.peek().span
  // Precision statement: `precision highp float;`
  if self.peek_kind() == @lexer.TokenKind::KwPrecision {
    ignore(self.bump())
    let prec = match self.parse_precision_qual() {
      Some(p) => p
      None => {
        self.error(
          "expected precision qualifier (lowp, mediump, or highp)",
          self.peek().span,
        )
        self.synchronize_top()
        return None
      }
    }
    let ty_name = match self.peek_kind() {
      @lexer.TokenKind::TypeKw(t) => {
        ignore(self.bump())
        t
      }
      _ => {
        self.error(
          "expected type name in precision declaration",
          self.peek().span,
        )
        self.synchronize_top()
        return None
      }
    }
    let end_tok = self.expect(@lexer.TokenKind::Semicolon, "';'")
    let end_span = match end_tok {
      Some(t) => t.span
      None => self.peek().span
    }
    return Some(@ast.Decl::Precision(prec, ty_name, start_span.merge(end_span)))
  }
  // Bare struct declaration: `struct Name { ... };`
  if self.peek_kind() == @lexer.TokenKind::KwStruct {
    ignore(self.bump())
    match self.expect_ident("struct name") {
      None => {
        self.synchronize_top()
        return None
      }
      Some((sname, _)) => {
        self.known_structs.set(sname, true)
        let fields = self.parse_field_list()
        let end_tok = self.expect(
          @lexer.TokenKind::Semicolon,
          "';' after struct",
        )
        let end_span = match end_tok {
          Some(t) => t.span
          None => self.peek().span
        }
        return Some(
          @ast.Decl::StructDecl(sname, fields, start_span.merge(end_span)),
        )
      }
    }
  }
  if self.peek_kind() == @lexer.TokenKind::KwInvariant &&
    self.peek_at(2).kind == @lexer.TokenKind::Semicolon {
    if self.peek_at(1).kind is @lexer.TokenKind::Ident(name) {
      ignore(self.bump())
      ignore(self.bump())
      let end = self.bump().span
      return Some(@ast.Decl::Invariant(name, start_span.merge(end)))
    }
  }
  let qual = self.parse_type_qualifier()
  // Default layout declaration: `layout(std140) uniform;`
  if self.peek_kind() == @lexer.TokenKind::Semicolon {
    let end_tok = self.bump()
    return Some(@ast.Decl::LayoutDefault(qual, start_span.merge(end_tok.span)))
  }
  // Interface / Uniform Block: `[layout(...)] uniform BlockName { ... } [inst[N]];`
  match (self.peek_kind(), self.peek_at(1).kind) {
    (@lexer.TokenKind::Ident(bname), @lexer.TokenKind::LBrace) => {
      ignore(self.bump())
      let fields = self.parse_field_list()
      let mut inst_name : String? = None
      let mut arr_size : @ast.Expr? = None
      match self.peek_kind() {
        @lexer.TokenKind::Ident(iname) => {
          ignore(self.bump())
          inst_name = Some(iname)
          arr_size = self.parse_optional_array_dim()
        }
        _ => ()
      }
      let end_tok = self.expect(@lexer.TokenKind::Semicolon, "';' after block")
      let end_span = match end_tok {
        Some(t) => t.span
        None => self.peek().span
      }
      return Some(
        @ast.Decl::InterfaceBlock(
          qual,
          bname,
          fields,
          inst_name,
          arr_size,
          start_span.merge(end_span),
        ),
      )
    }
    _ => ()
  }
  // Either function declaration/definition or global variable declaration
  let ty = match self.parse_type_spec() {
    Some(t) => t
    None => {
      self.synchronize_top()
      return None
    }
  }
  let (first_name, first_span) = match self.expect_ident("declaration name") {
    Some(pair) => pair
    None => {
      self.synchronize_top()
      return None
    }
  }
  // Function prototype or definition
  if self.peek_kind() == @lexer.TokenKind::LParen {
    if qual.invariant ||
      qual.interp is Some(_) ||
      qual.storage is Some(CentroidIn | CentroidOut) {
      self.error("invalid qualifier for a function return type", start_span)
    }
    let params = self.parse_param_list()
    if self.peek_kind() == @lexer.TokenKind::LBrace {
      let (body, end_span) = self.parse_block_stmts()
      return Some(
        @ast.Decl::FuncDef(
          ty,
          first_name,
          params,
          body,
          start_span.merge(end_span),
        ),
      )
    } else {
      let end_tok = self.expect(
        @lexer.TokenKind::Semicolon,
        "';' or '{' after function header",
      )
      let end_span = match end_tok {
        Some(t) => t.span
        None => self.peek().span
      }
      return Some(
        @ast.Decl::FuncProto(ty, first_name, params, start_span.merge(end_span)),
      )
    }
  }
  // Global variable declaration list
  let vars : Array[@ast.VarDeclarator] = []
  let first_arr = self.parse_optional_array_dim()
  let first_init = if self.peek_kind() == @lexer.TokenKind::Assign {
    ignore(self.bump())
    Some(self.parse_assignment_expr())
  } else {
    None
  }
  vars.push(@ast.VarDeclarator::{
    name: first_name,
    array_size: first_arr,
    init: first_init,
    span: first_span,
  })
  while self.peek_kind() == @lexer.TokenKind::Comma {
    ignore(self.bump())
    match self.expect_ident("variable name") {
      None => break
      Some((vname, vspan)) => {
        let varr = self.parse_optional_array_dim()
        let vinit = if self.peek_kind() == @lexer.TokenKind::Assign {
          ignore(self.bump())
          Some(self.parse_assignment_expr())
        } else {
          None
        }
        vars.push(@ast.VarDeclarator::{
          name: vname,
          array_size: varr,
          init: vinit,
          span: vspan,
        })
      }
    }
  }
  let end_tok = self.expect(@lexer.TokenKind::Semicolon, "';'")
  let end_span = match end_tok {
    Some(t) => t.span
    None => self.peek().span
  }
  Some(
    @ast.Decl::VarDecl(@ast.VarDeclData::{
      qual,
      ty,
      vars,
      span: start_span.merge(end_span),
    }),
  )
}

///|
fn Parser::parse_param_list(self : Parser) -> Array[@ast.ParamDecl] {
  let params : Array[@ast.ParamDecl] = []
  ignore(self.expect(@lexer.TokenKind::LParen, "'('"))
  // Handle `f()` and `f(void)`
  if self.peek_kind() == @lexer.TokenKind::RParen {
    ignore(self.bump())
    return params
  }
  if self.peek_kind() == @lexer.TokenKind::TypeKw("void") &&
    self.peek_at(1).kind == @lexer.TokenKind::RParen {
    ignore(self.bump())
    ignore(self.bump())
    return params
  }
  while !self.is_eof() && self.peek_kind() != @lexer.TokenKind::RParen {
    let pstart = self.peek().span
    let qual = self.parse_type_qualifier()
    match self.parse_type_spec() {
      None => break
      Some(ty) => {
        let (pname, pspan) = match self.peek_kind() {
          @lexer.TokenKind::Ident(s) => {
            let t = self.bump()
            (s, t.span)
          }
          _ => ("", ty.span)
        }
        let arr = self.parse_optional_array_dim()
        params.push(@ast.ParamDecl::{
          qual,
          ty,
          name: pname,
          array_size: arr,
          span: pstart.merge(pspan),
        })
      }
    }
    if self.peek_kind() == @lexer.TokenKind::Comma {
      ignore(self.bump())
    } else {
      break
    }
  }
  ignore(self.expect(@lexer.TokenKind::RParen, "')'"))
  params
}

///|
fn Parser::parse_block_stmts(self : Parser) -> (Array[@ast.Stmt], @span.Span) {
  let stmts : Array[@ast.Stmt] = []
  let open = self.expect(@lexer.TokenKind::LBrace, "'{'")
  let start_span = match open {
    Some(t) => t.span
    None => self.peek().span
  }
  while !self.is_eof() && self.peek_kind() != @lexer.TokenKind::RBrace {
    stmts.push(self.parse_stmt())
  }
  let close = self.expect(@lexer.TokenKind::RBrace, "'}'")
  let end_span = match close {
    Some(t) => t.span
    None => self.peek().span
  }
  (stmts, start_span.merge(end_span))
}

///|
/// Heuristic lookahead to distinguish a local variable declaration from an expression
/// (handles `const`, precision qualifiers, built-in types, and known `struct` types).
fn Parser::starts_local_var_decl(self : Parser) -> Bool {
  let mut k = 0
  while true {
    match self.peek_at(k).kind {
      @lexer.TokenKind::KwConst
      | @lexer.TokenKind::KwLowp
      | @lexer.TokenKind::KwMediump
      | @lexer.TokenKind::KwHighp => k = k + 1
      _ => break
    }
  }
  match self.peek_at(k).kind {
    @lexer.TokenKind::TypeKw(_) => {
      // Distinguish `vec3 x = ...` (decl) from `vec3(1.0)` (constructor call expr!)
      let mut m = k + 1
      if self.peek_at(m).kind == @lexer.TokenKind::LBracket {
        // Skip `[expr]`
        m = m + 1
        let mut depth = 1
        while depth > 0 && self.peek_at(m).kind != @lexer.TokenKind::Eof {
          if self.peek_at(m).kind == @lexer.TokenKind::LBracket {
            depth = depth + 1
          } else if self.peek_at(m).kind == @lexer.TokenKind::RBracket {
            depth = depth - 1
          }
          m = m + 1
        }
      }
      match self.peek_at(m).kind {
        @lexer.TokenKind::Ident(_) => true
        _ => false
      }
    }
    @lexer.TokenKind::Ident(name) =>
      if self.known_structs.contains(name) {
        let mut m = k + 1
        if self.peek_at(m).kind == @lexer.TokenKind::LBracket {
          m = m + 1
          let mut depth = 1
          while depth > 0 && self.peek_at(m).kind != @lexer.TokenKind::Eof {
            if self.peek_at(m).kind == @lexer.TokenKind::LBracket {
              depth = depth + 1
            } else if self.peek_at(m).kind == @lexer.TokenKind::RBracket {
              depth = depth - 1
            }
            m = m + 1
          }
        }
        match self.peek_at(m).kind {
          @lexer.TokenKind::Ident(_) => true
          _ => false
        }
      } else {
        false
      }
    _ => false
  }
}

///|
fn Parser::parse_local_var_decl(
  self : Parser,
  consume_semi : Bool,
) -> @ast.VarDeclData {
  let start_span = self.peek().span
  let qual = self.parse_type_qualifier()
  let ty = match self.parse_type_spec() {
    Some(t) => t
    None =>
      @ast.TypeSpec::{
        name: "error",
        is_builtin: false,
        array_size: None,
        span: start_span,
      }
  }
  let vars : Array[@ast.VarDeclarator] = []
  while !self.is_eof() {
    match self.expect_ident("variable name") {
      None => break
      Some((vname, vspan)) => {
        let arr = self.parse_optional_array_dim()
        let init = if self.peek_kind() == @lexer.TokenKind::Assign {
          ignore(self.bump())
          Some(self.parse_assignment_expr())
        } else {
          None
        }
        vars.push(@ast.VarDeclarator::{
          name: vname,
          array_size: arr,
          init,
          span: vspan,
        })
      }
    }
    if self.peek_kind() == @lexer.TokenKind::Comma {
      ignore(self.bump())
    } else {
      break
    }
  }
  let end_span = if consume_semi {
    match self.expect(@lexer.TokenKind::Semicolon, "';'") {
      Some(t) => t.span
      None => self.peek().span
    }
  } else {
    self.peek().span
  }
  @ast.VarDeclData::{ qual, ty, vars, span: start_span.merge(end_span), }
}

///|
fn Parser::parse_stmt(self : Parser) -> @ast.Stmt {
  if self.depth >= 128 {
    let span = self.peek().span
    self.error("shader nesting limit exceeded", span)
    self.pos = self.tokens.length() - 1
    return Empty(span)
  }
  self.depth += 1
  defer {
    self.depth -= 1
  }

  let start_span = self.peek().span
  match self.peek_kind() {
    @lexer.TokenKind::LBrace => {
      let (stmts, span) = self.parse_block_stmts()
      @ast.Stmt::Block(stmts, span)
    }
    @lexer.TokenKind::Semicolon => {
      let tok = self.bump()
      @ast.Stmt::Empty(tok.span)
    }
    @lexer.TokenKind::KwIf => {
      ignore(self.bump())
      ignore(self.expect(@lexer.TokenKind::LParen, "'(' after if"))
      let cond = self.parse_expr()
      ignore(self.expect(@lexer.TokenKind::RParen, "')' after if condition"))
      let then_stmt = self.parse_stmt()
      let else_stmt = if self.peek_kind() == @lexer.TokenKind::KwElse {
        ignore(self.bump())
        Some(self.parse_stmt())
      } else {
        None
      }
      @ast.Stmt::If(
        cond,
        then_stmt,
        else_stmt,
        start_span.merge(self.peek().span),
      )
    }
    @lexer.TokenKind::KwFor => {
      ignore(self.bump())
      ignore(self.expect(@lexer.TokenKind::LParen, "'(' after for"))
      let init = if self.peek_kind() == @lexer.TokenKind::Semicolon {
        ignore(self.bump())
        @ast.ForInit::Empty
      } else if self.starts_local_var_decl() {
        @ast.ForInit::VarDecl(self.parse_local_var_decl(true))
      } else {
        let e = self.parse_expr()
        ignore(self.expect(@lexer.TokenKind::Semicolon, "';' in for init"))
        @ast.ForInit::Expr(e)
      }
      let cond = if self.peek_kind() == @lexer.TokenKind::Semicolon {
        None
      } else {
        Some(self.parse_expr())
      }
      ignore(self.expect(@lexer.TokenKind::Semicolon, "';' in for condition"))
      let step = if self.peek_kind() == @lexer.TokenKind::RParen {
        None
      } else {
        Some(self.parse_expr())
      }
      ignore(self.expect(@lexer.TokenKind::RParen, "')' after for header"))
      let body = self.parse_stmt()
      @ast.Stmt::For(init, cond, step, body, start_span.merge(self.peek().span))
    }
    @lexer.TokenKind::KwWhile => {
      ignore(self.bump())
      ignore(self.expect(@lexer.TokenKind::LParen, "'(' after while"))
      let cond = self.parse_expr()
      ignore(self.expect(@lexer.TokenKind::RParen, "')' after while condition"))
      let body = self.parse_stmt()
      @ast.Stmt::While(cond, body, start_span.merge(self.peek().span))
    }
    @lexer.TokenKind::KwDo => {
      ignore(self.bump())
      let body = self.parse_stmt()
      ignore(self.expect(@lexer.TokenKind::KwWhile, "'while' after do body"))
      ignore(self.expect(@lexer.TokenKind::LParen, "'(' after while"))
      let cond = self.parse_expr()
      ignore(self.expect(@lexer.TokenKind::RParen, "')'"))
      let end_tok = self.expect(@lexer.TokenKind::Semicolon, "';'")
      let end_span = match end_tok {
        Some(t) => t.span
        None => self.peek().span
      }
      @ast.Stmt::DoWhile(body, cond, start_span.merge(end_span))
    }
    @lexer.TokenKind::KwSwitch => {
      ignore(self.bump())
      ignore(self.expect(@lexer.TokenKind::LParen, "'(' after switch"))
      let scrut = self.parse_expr()
      ignore(self.expect(@lexer.TokenKind::RParen, "')'"))
      ignore(self.expect(@lexer.TokenKind::LBrace, "'{' after switch"))
      let arms : Array[@ast.SwitchArm] = []
      while !self.is_eof() && self.peek_kind() != @lexer.TokenKind::RBrace {
        let label = match self.peek_kind() {
          @lexer.TokenKind::KwCase => {
            let cs = self.bump().span
            let val = self.parse_assignment_expr()
            ignore(self.expect(@lexer.TokenKind::Colon, "':' after case"))
            @ast.SwitchLabel::Case(val, cs)
          }
          @lexer.TokenKind::KwDefault => {
            let ds = self.bump().span
            ignore(self.expect(@lexer.TokenKind::Colon, "':' after default"))
            @ast.SwitchLabel::Default(ds)
          }
          _ => {
            self.error(
              "expected 'case' or 'default' in switch",
              self.peek().span,
            )
            ignore(self.bump())
            self.synchronize_stmt()
            continue
          }
        }
        let stmts : Array[@ast.Stmt] = []
        while !self.is_eof() &&
              self.peek_kind() != @lexer.TokenKind::KwCase &&
              self.peek_kind() != @lexer.TokenKind::KwDefault &&
              self.peek_kind() != @lexer.TokenKind::RBrace {
          stmts.push(self.parse_stmt())
        }
        arms.push(@ast.SwitchArm::{ label, stmts, })
      }
      let end_tok = self.expect(@lexer.TokenKind::RBrace, "'}' after switch")
      let end_span = match end_tok {
        Some(t) => t.span
        None => self.peek().span
      }
      @ast.Stmt::Switch(scrut, arms, start_span.merge(end_span))
    }
    @lexer.TokenKind::KwReturn => {
      ignore(self.bump())
      let val = if self.peek_kind() == @lexer.TokenKind::Semicolon {
        None
      } else {
        Some(self.parse_expr())
      }
      let end_tok = self.expect(@lexer.TokenKind::Semicolon, "';' after return")
      let end_span = match end_tok {
        Some(t) => t.span
        None => self.peek().span
      }
      @ast.Stmt::Return(val, start_span.merge(end_span))
    }
    @lexer.TokenKind::KwBreak => {
      ignore(self.bump())
      let end_tok = self.expect(@lexer.TokenKind::Semicolon, "';' after break")
      let end_span = match end_tok {
        Some(t) => t.span
        None => self.peek().span
      }
      @ast.Stmt::Break(start_span.merge(end_span))
    }
    @lexer.TokenKind::KwContinue => {
      ignore(self.bump())
      let end_tok = self.expect(
        @lexer.TokenKind::Semicolon,
        "';' after continue",
      )
      let end_span = match end_tok {
        Some(t) => t.span
        None => self.peek().span
      }
      @ast.Stmt::Continue(start_span.merge(end_span))
    }
    @lexer.TokenKind::KwDiscard => {
      ignore(self.bump())
      let end_tok = self.expect(
        @lexer.TokenKind::Semicolon,
        "';' after discard",
      )
      let end_span = match end_tok {
        Some(t) => t.span
        None => self.peek().span
      }
      @ast.Stmt::Discard(start_span.merge(end_span))
    }
    _ =>
      if self.starts_local_var_decl() {
        @ast.Stmt::VarDecl(self.parse_local_var_decl(true))
      } else {
        let expr = self.parse_expr()
        let end_tok = self.expect(@lexer.TokenKind::Semicolon, "';'")
        let end_span = match end_tok {
          Some(t) => t.span
          None => {
            self.synchronize_stmt()
            self.peek().span
          }
        }
        @ast.Stmt::Expr(expr, start_span.merge(end_span))
      }
  }
}

///|
/// Parse comma-separated expression sequence.
fn Parser::parse_expr(self : Parser) -> @ast.Expr {
  let first = self.parse_assignment_expr()
  if self.peek_kind() != @lexer.TokenKind::Comma {
    return first
  }
  let items : Array[@ast.Expr] = [first]
  let mut last_span = first.span()
  while self.peek_kind() == @lexer.TokenKind::Comma {
    ignore(self.bump())
    let next = self.parse_assignment_expr()
    last_span = next.span()
    items.push(next)
  }
  @ast.Expr::Sequence(items, first.span().merge(last_span))
}

///|
fn assign_op_of(kind : @lexer.TokenKind) -> @ast.AssignOp? {
  match kind {
    @lexer.TokenKind::Assign => Some(@ast.AssignOp::Assign)
    @lexer.TokenKind::AddAssign => Some(@ast.AssignOp::AddAssign)
    @lexer.TokenKind::SubAssign => Some(@ast.AssignOp::SubAssign)
    @lexer.TokenKind::MulAssign => Some(@ast.AssignOp::MulAssign)
    @lexer.TokenKind::DivAssign => Some(@ast.AssignOp::DivAssign)
    @lexer.TokenKind::ModAssign => Some(@ast.AssignOp::ModAssign)
    @lexer.TokenKind::ShlAssign => Some(@ast.AssignOp::ShlAssign)
    @lexer.TokenKind::ShrAssign => Some(@ast.AssignOp::ShrAssign)
    @lexer.TokenKind::AndAssign => Some(@ast.AssignOp::AndAssign)
    @lexer.TokenKind::XorAssign => Some(@ast.AssignOp::XorAssign)
    @lexer.TokenKind::OrAssign => Some(@ast.AssignOp::OrAssign)
    _ => None
  }
}

///|
fn Parser::parse_assignment_expr(self : Parser) -> @ast.Expr {
  if self.depth >= 128 {
    let span = self.peek().span
    self.error("shader nesting limit exceeded", span)
    self.pos = self.tokens.length() - 1
    return IntLit(0, span)
  }
  self.depth += 1
  defer {
    self.depth -= 1
  }

  let lhs = self.parse_ternary_expr()
  match assign_op_of(self.peek_kind()) {
    Some(op) => {
      ignore(self.bump())
      let rhs = self.parse_assignment_expr()
      @ast.Expr::Assign(op, lhs, rhs, lhs.span().merge(rhs.span()))
    }
    None => lhs
  }
}

///|
fn Parser::parse_ternary_expr(self : Parser) -> @ast.Expr {
  let cond = self.parse_binary_expr(1)
  if self.peek_kind() == @lexer.TokenKind::Question {
    ignore(self.bump())
    let then_e = self.parse_expr()
    ignore(self.expect(@lexer.TokenKind::Colon, "':' in ternary expression"))
    let else_e = self.parse_assignment_expr()
    @ast.Expr::Ternary(cond, then_e, else_e, cond.span().merge(else_e.span()))
  } else {
    cond
  }
}

///|
fn binary_op_prec(kind : @lexer.TokenKind) -> (@ast.BinaryOp, Int32)? {
  match kind {
    @lexer.TokenKind::OrOr => Some((@ast.BinaryOp::LogOr, 1))
    @lexer.TokenKind::XorXor => Some((@ast.BinaryOp::LogXor, 2))
    @lexer.TokenKind::AndAnd => Some((@ast.BinaryOp::LogAnd, 3))
    @lexer.TokenKind::Pipe => Some((@ast.BinaryOp::BitOr, 4))
    @lexer.TokenKind::Caret => Some((@ast.BinaryOp::BitXor, 5))
    @lexer.TokenKind::Amp => Some((@ast.BinaryOp::BitAnd, 6))
    @lexer.TokenKind::EqEq => Some((@ast.BinaryOp::Eq, 7))
    @lexer.TokenKind::NotEq => Some((@ast.BinaryOp::Ne, 7))
    @lexer.TokenKind::Lt => Some((@ast.BinaryOp::Lt, 8))
    @lexer.TokenKind::Le => Some((@ast.BinaryOp::Le, 8))
    @lexer.TokenKind::Gt => Some((@ast.BinaryOp::Gt, 8))
    @lexer.TokenKind::Ge => Some((@ast.BinaryOp::Ge, 8))
    @lexer.TokenKind::Shl => Some((@ast.BinaryOp::Shl, 9))
    @lexer.TokenKind::Shr => Some((@ast.BinaryOp::Shr, 9))
    @lexer.TokenKind::Plus => Some((@ast.BinaryOp::Add, 10))
    @lexer.TokenKind::Minus => Some((@ast.BinaryOp::Sub, 10))
    @lexer.TokenKind::Star => Some((@ast.BinaryOp::Mul, 11))
    @lexer.TokenKind::Slash => Some((@ast.BinaryOp::Div, 11))
    @lexer.TokenKind::Percent => Some((@ast.BinaryOp::Mod, 11))
    _ => None
  }
}

///|
/// Pratt precedence-climbing parser for all 11 binary operator levels.
fn Parser::parse_binary_expr(self : Parser, min_prec : Int32) -> @ast.Expr {
  let mut lhs = self.parse_unary_expr()
  while true {
    match binary_op_prec(self.peek_kind()) {
      Some((op, prec)) if prec >= min_prec => {
        ignore(self.bump())
        let rhs = self.parse_binary_expr(prec + 1)
        lhs = @ast.Expr::Binary(op, lhs, rhs, lhs.span().merge(rhs.span()))
      }
      _ => break
    }
  }
  lhs
}

///|
fn Parser::parse_unary_expr(self : Parser) -> @ast.Expr {
  if self.depth >= 128 {
    let span = self.peek().span
    self.error("shader nesting limit exceeded", span)
    self.pos = self.tokens.length() - 1
    return IntLit(0, span)
  }
  self.depth += 1
  defer {
    self.depth -= 1
  }

  let start = self.peek().span
  let op : @ast.UnaryOp? = match self.peek_kind() {
    @lexer.TokenKind::Plus => Some(@ast.UnaryOp::Plus)
    @lexer.TokenKind::Minus => Some(@ast.UnaryOp::Neg)
    @lexer.TokenKind::Bang => Some(@ast.UnaryOp::Not)
    @lexer.TokenKind::Tilde => Some(@ast.UnaryOp::BitNot)
    @lexer.TokenKind::PlusPlus => Some(@ast.UnaryOp::PreInc)
    @lexer.TokenKind::MinusMinus => Some(@ast.UnaryOp::PreDec)
    _ => None
  }
  match op {
    Some(uop) => {
      ignore(self.bump())
      let operand = self.parse_unary_expr()
      @ast.Expr::Unary(uop, operand, start.merge(operand.span()))
    }
    None => self.parse_postfix_expr()
  }
}

///|
fn Parser::parse_call_args(self : Parser) -> (Array[@ast.Expr], @span.Span) {
  let args : Array[@ast.Expr] = []
  ignore(self.expect(@lexer.TokenKind::LParen, "'('"))
  while !self.is_eof() && self.peek_kind() != @lexer.TokenKind::RParen {
    args.push(self.parse_assignment_expr())
    if self.peek_kind() == @lexer.TokenKind::Comma {
      ignore(self.bump())
    } else {
      break
    }
  }
  let close = self.expect(@lexer.TokenKind::RParen, "')'")
  let end_span = match close {
    Some(t) => t.span
    None => self.peek().span
  }
  (args, end_span)
}

///|
fn Parser::parse_postfix_expr(self : Parser) -> @ast.Expr {
  let mut expr = self.parse_primary_expr()
  while !self.is_eof() {
    match self.peek_kind() {
      @lexer.TokenKind::LBracket => {
        ignore(self.bump())
        let idx = self.parse_expr()
        let close = self.expect(@lexer.TokenKind::RBracket, "']'")
        let end_span = match close {
          Some(t) => t.span
          None => idx.span()
        }
        expr = @ast.Expr::Index(expr, idx, expr.span().merge(end_span))
      }
      @lexer.TokenKind::Dot => {
        ignore(self.bump())
        match self.expect_ident("field or swizzle name") {
          Some((fname, fspan)) =>
            // Support `.length()` method call on arrays/vectors/matrices
            if fname == "length" && self.peek_kind() == @lexer.TokenKind::LParen {
              let (args, end_span) = self.parse_call_args()
              if !args.is_empty() {
                self.error("length() takes no arguments", end_span)
              }
              expr = @ast.Expr::Call(
                "__method_length",
                [expr],
                expr.span().merge(end_span),
              )
            } else {
              expr = @ast.Expr::Field(expr, fname, expr.span().merge(fspan))
            }
          None => break
        }
      }
      @lexer.TokenKind::PlusPlus => {
        let tok = self.bump()
        expr = @ast.Expr::PostInc(expr, expr.span().merge(tok.span))
      }
      @lexer.TokenKind::MinusMinus => {
        let tok = self.bump()
        expr = @ast.Expr::PostDec(expr, expr.span().merge(tok.span))
      }
      _ => break
    }
  }
  expr
}

///|
fn Parser::parse_primary_expr(self : Parser) -> @ast.Expr {
  let tok = self.peek()
  match tok.kind {
    @lexer.TokenKind::IntLit(v) => {
      ignore(self.bump())
      @ast.Expr::IntLit(v, tok.span)
    }
    @lexer.TokenKind::UintLit(v) => {
      ignore(self.bump())
      @ast.Expr::UintLit(v, tok.span)
    }
    @lexer.TokenKind::FloatLit(s) => {
      ignore(self.bump())
      @ast.Expr::FloatLit(s, tok.span)
    }
    @lexer.TokenKind::BoolLit(b) => {
      ignore(self.bump())
      @ast.Expr::BoolLit(b, tok.span)
    }
    @lexer.TokenKind::LParen => {
      ignore(self.bump())
      let inner = self.parse_expr()
      let close = self.expect(@lexer.TokenKind::RParen, "')'")
      let end_span = match close {
        Some(t) => t.span
        None => inner.span()
      }
      @ast.Expr::Paren(inner, tok.span.merge(end_span))
    }
    @lexer.TokenKind::TypeKw(tname) => {
      ignore(self.bump())
      // Handle array constructor syntax: `float[2](1.0, 2.0)` or `vec2[](a, b)`
      let mut ctor_name = tname
      if self.peek_kind() == @lexer.TokenKind::LBracket {
        ignore(self.bump())
        let mut dim_txt = ""
        if self.peek_kind() != @lexer.TokenKind::RBracket {
          match self.peek_kind() {
            @lexer.TokenKind::IntLit(n) => {
              ignore(self.bump())
              dim_txt = n.to_string()
            }
            _ => {
              ignore(self.parse_assignment_expr())
              dim_txt = ""
            }
          }
        }
        ignore(self.expect(@lexer.TokenKind::RBracket, "']'"))
        ctor_name = "\{tname}[\{dim_txt}]"
      }
      if self.peek_kind() == @lexer.TokenKind::LParen {
        let (args, end_span) = self.parse_call_args()
        @ast.Expr::Call(ctor_name, args, tok.span.merge(end_span))
      } else {
        self.error(
          "expected '(' after type constructor '\{ctor_name}'",
          tok.span,
        )
        @ast.Expr::Ident(ctor_name, tok.span)
      }
    }
    @lexer.TokenKind::Ident(name) => {
      ignore(self.bump())
      if self.peek_kind() == @lexer.TokenKind::LParen {
        let (args, end_span) = self.parse_call_args()
        @ast.Expr::Call(name, args, tok.span.merge(end_span))
      } else {
        @ast.Expr::Ident(name, tok.span)
      }
    }
    _ => {
      self.error("unexpected token in expression", tok.span)
      ignore(self.bump())
      @ast.Expr::IntLit(0, tok.span)
    }
  }
}

///|
/// Parse a lexed GLSL ES 3.00 token stream into a `TranslationUnit`.
pub fn parse_tokens(tokens : Array[@lexer.Token]) -> ParseResult {
  let p = Parser::new(tokens)
  let decls : Array[@ast.Decl] = []
  while !p.is_eof() {
    match p.parse_top_decl() {
      Some(d) => decls.push(d)
      None => ()
    }
  }
  ParseResult::{ unit: @ast.TranslationUnit::{ decls, }, diagnostics: p.diags, }
}

///|
/// Convenience helper: lex and parse a preprocessed GLSL ES 3.00 string.
pub fn parse_source(source : String) -> ParseResult {
  let lexed = @lexer.lex(source)
  let parsed = parse_tokens(lexed.tokens)
  let all_diags : Array[@span.Diagnostic] = []
  for d in lexed.diagnostics {
    all_diags.push(d)
  }
  for d in parsed.diagnostics {
    all_diags.push(d)
  }
  ParseResult::{ unit: parsed.unit, diagnostics: all_diags, }
}
