///|
/// Result of semantics-preserving GLSL ES 3.00 minification.
#derive(Eq, Debug)
pub(all) struct MinifyResult {
  code : String
  renamed_symbols : Int32
}

///|
priv struct Printer {
  buf : StringBuilder
  compact : Bool
  mut indent : Int32
}

///|
fn Printer::new(compact : Bool) -> Printer {
  Printer::{ buf: StringBuilder(), compact, indent: 0, }
}

///|
fn Printer::write_indent(self : Printer) -> Unit {
  if !self.compact {
    for _i = 0; _i < self.indent; _i = _i + 1 {
      self.buf.write_string("  ")
    }
  }
}

///|
fn Printer::sp(self : Printer) -> Unit {
  if !self.compact {
    self.buf.write_char(' ')
  }
}

///|
fn Printer::nl(self : Printer) -> Unit {
  if !self.compact {
    self.buf.write_char('\n')
  }
}

///|
fn Printer::write_qual(self : Printer, q : @ast.TypeQualifier) -> Unit {
  if q.invariant {
    self.buf.write_string("invariant ")
  }
  match q.interp {
    Some(iq) => self.buf.write_string("\{iq} ")
    None => ()
  }
  if q.layout.length() > 0 {
    self.buf.write_string("layout(")
    for i = 0; i < q.layout.length(); i = i + 1 {
      if i > 0 {
        self.buf.write_char(',')
        self.sp()
      }
      let item = q.layout[i]
      self.buf.write_string(item.name)
      match item.value {
        Some(v) => {
          self.sp()
          self.buf.write_char('=')
          self.sp()
          self.buf.write_string(v.to_string())
        }
        None => ()
      }
    }
    self.buf.write_string(") ")
  }
  match q.storage {
    Some(sq) => self.buf.write_string("\{sq} ")
    None => ()
  }
  match q.precision {
    Some(pq) => self.buf.write_string("\{pq} ")
    None => ()
  }
}

///|
fn Printer::write_type_spec(self : Printer, ty : @ast.TypeSpec) -> Unit {
  self.buf.write_string(ty.name)
  match ty.array_size {
    Some(e) => {
      self.buf.write_char('[')
      self.write_expr(e)
      self.buf.write_char(']')
    }
    None => ()
  }
}

///|
fn Printer::write_expr(self : Printer, expr : @ast.Expr) -> Unit {
  match expr {
    @ast.Expr::IntLit(v, _) => self.buf.write_string(v.to_string())
    @ast.Expr::UintLit(v, _) =>
      self.buf.write_string("\{v.reinterpret_as_uint()}u")
    @ast.Expr::FloatLit(s, _) => self.buf.write_string(s)
    @ast.Expr::BoolLit(b, _) =>
      self.buf.write_string(if b { "true" } else { "false" })
    @ast.Expr::Ident(name, _) => self.buf.write_string(name)
    @ast.Expr::Unary(op, inner, _) => {
      self.buf.write_string("\{op}")
      // Guard `--` / `++` accidental token merge in compact mode
      match (op, inner) {
        (@ast.UnaryOp::Neg, @ast.Expr::Unary(@ast.UnaryOp::Neg, _, _))
        | (@ast.UnaryOp::Plus, @ast.Expr::Unary(@ast.UnaryOp::Plus, _, _)) =>
          self.buf.write_char(' ')
        _ => ()
      }
      self.write_expr(inner)
    }
    @ast.Expr::PostInc(inner, _) => {
      self.write_expr(inner)
      self.buf.write_string("++")
    }
    @ast.Expr::PostDec(inner, _) => {
      self.write_expr(inner)
      self.buf.write_string("--")
    }
    @ast.Expr::Binary(op, lhs, rhs, _) => {
      self.write_expr(lhs)
      self.sp()
      self.buf.write_string("\{op}")
      self.sp()
      self.write_expr(rhs)
    }
    @ast.Expr::Assign(op, lhs, rhs, _) => {
      self.write_expr(lhs)
      self.sp()
      self.buf.write_string("\{op}")
      self.sp()
      self.write_expr(rhs)
    }
    @ast.Expr::Ternary(cond, t_e, f_e, _) => {
      self.write_expr(cond)
      self.sp()
      self.buf.write_char('?')
      self.sp()
      self.write_expr(t_e)
      self.sp()
      self.buf.write_char(':')
      self.sp()
      self.write_expr(f_e)
    }
    @ast.Expr::Call(name, args, _) =>
      if name == "__method_length" && args.length() == 1 {
        self.write_expr(args[0])
        self.buf.write_string(".length()")
      } else {
        self.buf.write_string(name)
        self.buf.write_char('(')
        for i = 0; i < args.length(); i = i + 1 {
          if i > 0 {
            self.buf.write_char(',')
            self.sp()
          }
          self.write_expr(args[i])
        }
        self.buf.write_char(')')
      }
    @ast.Expr::Index(base, idx, _) => {
      self.write_expr(base)
      self.buf.write_char('[')
      self.write_expr(idx)
      self.buf.write_char(']')
    }
    @ast.Expr::Field(base, field, _) => {
      self.write_expr(base)
      self.buf.write_char('.')
      self.buf.write_string(field)
    }
    @ast.Expr::Paren(inner, _) => {
      self.buf.write_char('(')
      self.write_expr(inner)
      self.buf.write_char(')')
    }
    @ast.Expr::Sequence(items, _) =>
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          self.buf.write_char(',')
          self.sp()
        }
        self.write_expr(items[i])
      }
  }
}

///|
fn Printer::write_var_decl_body(self : Printer, vd : @ast.VarDeclData) -> Unit {
  self.write_qual(vd.qual)
  self.write_type_spec(vd.ty)
  self.buf.write_char(' ')
  for i = 0; i < vd.vars.length(); i = i + 1 {
    if i > 0 {
      self.buf.write_char(',')
      self.sp()
    }
    let v = vd.vars[i]
    self.buf.write_string(v.name)
    match v.array_size {
      Some(e) => {
        self.buf.write_char('[')
        self.write_expr(e)
        self.buf.write_char(']')
      }
      None => ()
    }
    match v.init {
      Some(init_e) => {
        self.sp()
        self.buf.write_char('=')
        self.sp()
        self.write_expr(init_e)
      }
      None => ()
    }
  }
}

///|
fn Printer::write_stmt(self : Printer, stmt : @ast.Stmt) -> Unit {
  match stmt {
    @ast.Stmt::Empty(_) => {
      self.write_indent()
      self.buf.write_char(';')
      self.nl()
    }
    @ast.Stmt::Block(stmts, _) => {
      self.write_indent()
      self.buf.write_char('{')
      self.nl()
      self.indent = self.indent + 1
      for s in stmts {
        self.write_stmt(s)
      }
      self.indent = self.indent - 1
      self.write_indent()
      self.buf.write_char('}')
      self.nl()
    }
    @ast.Stmt::VarDecl(vd) => {
      self.write_indent()
      self.write_var_decl_body(vd)
      self.buf.write_char(';')
      self.nl()
    }
    @ast.Stmt::Expr(e, _) => {
      self.write_indent()
      self.write_expr(e)
      self.buf.write_char(';')
      self.nl()
    }
    @ast.Stmt::If(cond, then_s, else_s, _) => {
      self.write_indent()
      self.buf.write_string("if")
      self.sp()
      self.buf.write_char('(')
      self.write_expr(cond)
      self.buf.write_char(')')
      self.nl()
      self.write_stmt(then_s)
      match else_s {
        Some(es) => {
          self.write_indent()
          self.buf.write_string("else")
          if self.compact {
            self.buf.write_char(' ')
          } else {
            self.nl()
          }
          self.write_stmt(es)
        }
        None => ()
      }
    }
    @ast.Stmt::For(init, cond, step, body, _) => {
      self.write_indent()
      self.buf.write_string("for")
      self.sp()
      self.buf.write_char('(')
      match init {
        @ast.ForInit::Empty => ()
        @ast.ForInit::VarDecl(vd) => self.write_var_decl_body(vd)
        @ast.ForInit::Expr(e) => self.write_expr(e)
      }
      self.buf.write_char(';')
      self.sp()
      match cond {
        Some(c) => self.write_expr(c)
        None => ()
      }
      self.buf.write_char(';')
      self.sp()
      match step {
        Some(s) => self.write_expr(s)
        None => ()
      }
      self.buf.write_char(')')
      self.nl()
      self.write_stmt(body)
    }
    @ast.Stmt::While(cond, body, _) => {
      self.write_indent()
      self.buf.write_string("while")
      self.sp()
      self.buf.write_char('(')
      self.write_expr(cond)
      self.buf.write_char(')')
      self.nl()
      self.write_stmt(body)
    }
    @ast.Stmt::DoWhile(body, cond, _) => {
      self.write_indent()
      self.buf.write_string("do")
      if self.compact {
        self.buf.write_char(' ')
      } else {
        self.nl()
      }
      self.write_stmt(body)
      self.write_indent()
      self.buf.write_string("while")
      self.sp()
      self.buf.write_char('(')
      self.write_expr(cond)
      self.buf.write_string(");")
      self.nl()
    }
    @ast.Stmt::Switch(scrut, arms, _) => {
      self.write_indent()
      self.buf.write_string("switch")
      self.sp()
      self.buf.write_char('(')
      self.write_expr(scrut)
      self.buf.write_char(')')
      self.sp()
      self.buf.write_char('{')
      self.nl()
      self.indent = self.indent + 1
      for arm in arms {
        self.write_indent()
        match arm.label {
          @ast.SwitchLabel::Case(e, _) => {
            self.buf.write_string("case ")
            self.write_expr(e)
            self.buf.write_char(':')
          }
          @ast.SwitchLabel::Default(_) => self.buf.write_string("default:")
        }
        self.nl()
        self.indent = self.indent + 1
        for s in arm.stmts {
          self.write_stmt(s)
        }
        self.indent = self.indent - 1
      }
      self.indent = self.indent - 1
      self.write_indent()
      self.buf.write_char('}')
      self.nl()
    }
    @ast.Stmt::Return(val, _) => {
      self.write_indent()
      self.buf.write_string("return")
      match val {
        Some(e) => {
          self.buf.write_char(' ')
          self.write_expr(e)
        }
        None => ()
      }
      self.buf.write_char(';')
      self.nl()
    }
    @ast.Stmt::Break(_) => {
      self.write_indent()
      self.buf.write_string("break;")
      self.nl()
    }
    @ast.Stmt::Continue(_) => {
      self.write_indent()
      self.buf.write_string("continue;")
      self.nl()
    }
    @ast.Stmt::Discard(_) => {
      self.write_indent()
      self.buf.write_string("discard;")
      self.nl()
    }
  }
}

///|
fn Printer::write_fields(
  self : Printer,
  fields : Array[@ast.FieldDecl],
) -> Unit {
  self.buf.write_char('{')
  self.nl()
  self.indent = self.indent + 1
  for f in fields {
    self.write_indent()
    self.write_qual(f.qual)
    self.write_type_spec(f.ty)
    self.buf.write_char(' ')
    self.buf.write_string(f.name)
    match f.array_size {
      Some(e) => {
        self.buf.write_char('[')
        self.write_expr(e)
        self.buf.write_char(']')
      }
      None => ()
    }
    self.buf.write_char(';')
    self.nl()
  }
  self.indent = self.indent - 1
  self.write_indent()
  self.buf.write_char('}')
}

///|
fn Printer::write_params(
  self : Printer,
  params : Array[@ast.ParamDecl],
) -> Unit {
  self.buf.write_char('(')
  for i = 0; i < params.length(); i = i + 1 {
    if i > 0 {
      self.buf.write_char(',')
      self.sp()
    }
    let p = params[i]
    self.write_qual(p.qual)
    self.write_type_spec(p.ty)
    if p.name != "" {
      self.buf.write_char(' ')
      self.buf.write_string(p.name)
    }
    match p.array_size {
      Some(e) => {
        self.buf.write_char('[')
        self.write_expr(e)
        self.buf.write_char(']')
      }
      None => ()
    }
  }
  self.buf.write_char(')')
}

///|
fn Printer::write_decl(self : Printer, decl : @ast.Decl) -> Unit {
  match decl {
    @ast.Decl::Invariant(name, _) => {
      self.buf.write_string("invariant \{name};")
      self.nl()
    }
    @ast.Decl::Precision(pq, ty_name, _) => {
      self.buf.write_string("precision \{pq} \{ty_name};")
      self.nl()
    }
    @ast.Decl::LayoutDefault(q, _) => {
      self.write_qual(q)
      self.buf.write_char(';')
      self.nl()
    }
    @ast.Decl::StructDecl(name, fields, _) => {
      self.buf.write_string("struct \{name}")
      self.sp()
      self.write_fields(fields)
      self.buf.write_char(';')
      self.nl()
    }
    @ast.Decl::InterfaceBlock(q, bname, fields, inst, arr, _) => {
      self.write_qual(q)
      self.buf.write_string(bname)
      self.sp()
      self.write_fields(fields)
      match inst {
        Some(iname) => {
          self.sp()
          self.buf.write_string(iname)
          match arr {
            Some(e) => {
              self.buf.write_char('[')
              self.write_expr(e)
              self.buf.write_char(']')
            }
            None => ()
          }
        }
        None => ()
      }
      self.buf.write_char(';')
      self.nl()
    }
    @ast.Decl::VarDecl(vd) => {
      self.write_var_decl_body(vd)
      self.buf.write_char(';')
      self.nl()
    }
    @ast.Decl::FuncProto(ret, name, params, _) => {
      self.write_type_spec(ret)
      self.buf.write_char(' ')
      self.buf.write_string(name)
      self.write_params(params)
      self.buf.write_char(';')
      self.nl()
    }
    @ast.Decl::FuncDef(ret, name, params, body, _) => {
      self.nl()
      self.write_type_spec(ret)
      self.buf.write_char(' ')
      self.buf.write_string(name)
      self.write_params(params)
      self.sp()
      self.buf.write_char('{')
      self.nl()
      self.indent = self.indent + 1
      for s in body {
        self.write_stmt(s)
      }
      self.indent = self.indent - 1
      self.buf.write_char('}')
      self.nl()
    }
  }
}

///|
/// Format a parsed GLSL ES 3.00 AST into canonical readable shader code.
pub fn format_unit(
  unit : @ast.TranslationUnit,
  version_header~ : String = "#version 300 es\n",
) -> String {
  let p = Printer::new(false)
  if version_header != "" {
    p.buf.write_string(version_header)
  }
  for d in unit.decls {
    p.write_decl(d)
  }
  p.buf.to_string()
}

///|
/// Generate compact identifier name (`a`..`z`, `A`..`Z`, `a0`, `b0`, ...).
fn short_ident(index : Int32) -> String {
  let alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ".to_array()
  let base = alphabet.length()
  if index < base {
    let b = StringBuilder()
    b.write_char(alphabet[index])
    b.to_string()
  } else {
    let b = StringBuilder()
    b.write_char(alphabet[index % base])
    b.write_string((index / base - 1).to_string())
    b.to_string()
  }
}

///|
priv struct Renamer {
  reserved : Map[String, Bool]
  fn_map : Map[String, String]
  mut next_id : Int32
  mut renamed_count : Int32
}

///|
fn Renamer::alloc_name(self : Renamer) -> String {
  while true {
    let cand = short_ident(self.next_id)
    self.next_id = self.next_id + 1
    if !self.reserved.contains(cand) &&
      cand != "in" &&
      cand != "if" &&
      cand != "do" {
      return cand
    }
  }
  "v"
}

///|
fn lookup_local_rename(
  scopes : Array[Map[String, String]],
  name : String,
) -> String? {
  let mut i = scopes.length() - 1
  while i >= 0 {
    match scopes[i].get(name) {
      Some(mapped) => return Some(mapped)
      None => i = i - 1
    }
  }
  None
}

///|
fn Renamer::rename_expr(
  self : Renamer,
  expr : @ast.Expr,
  scopes : Array[Map[String, String]],
) -> @ast.Expr {
  match expr {
    @ast.Expr::Ident(name, s) =>
      match lookup_local_rename(scopes, name) {
        Some(m) => @ast.Expr::Ident(m, s)
        None => expr
      }
    @ast.Expr::Unary(op, e, s) =>
      @ast.Expr::Unary(op, self.rename_expr(e, scopes), s)
    @ast.Expr::PostInc(e, s) =>
      @ast.Expr::PostInc(self.rename_expr(e, scopes), s)
    @ast.Expr::PostDec(e, s) =>
      @ast.Expr::PostDec(self.rename_expr(e, scopes), s)
    @ast.Expr::Binary(op, a, b, s) =>
      @ast.Expr::Binary(
        op,
        self.rename_expr(a, scopes),
        self.rename_expr(b, scopes),
        s,
      )
    @ast.Expr::Assign(op, a, b, s) =>
      @ast.Expr::Assign(
        op,
        self.rename_expr(a, scopes),
        self.rename_expr(b, scopes),
        s,
      )
    @ast.Expr::Ternary(a, b, c, s) =>
      @ast.Expr::Ternary(
        self.rename_expr(a, scopes),
        self.rename_expr(b, scopes),
        self.rename_expr(c, scopes),
        s,
      )
    @ast.Expr::Call(name, args, s) => {
      let new_name = match self.fn_map.get(name) {
        Some(m) => m
        None => name
      }
      let new_args = args.map(fn(a) { self.rename_expr(a, scopes) })
      @ast.Expr::Call(new_name, new_args, s)
    }
    @ast.Expr::Index(a, b, s) =>
      @ast.Expr::Index(
        self.rename_expr(a, scopes),
        self.rename_expr(b, scopes),
        s,
      )
    @ast.Expr::Field(base, field, s) =>
      @ast.Expr::Field(self.rename_expr(base, scopes), field, s)
    @ast.Expr::Paren(inner, s) =>
      @ast.Expr::Paren(self.rename_expr(inner, scopes), s)
    @ast.Expr::Sequence(items, s) =>
      @ast.Expr::Sequence(items.map(fn(it) { self.rename_expr(it, scopes) }), s)
    _ => expr
  }
}

///|
fn Renamer::rename_var_decl(
  self : Renamer,
  vd : @ast.VarDeclData,
  scopes : Array[Map[String, String]],
) -> @ast.VarDeclData {
  let new_vars : Array[@ast.VarDeclarator] = []
  let top = scopes[scopes.length() - 1]
  let ty = {
    ..vd.ty,
    array_size: vd.ty.array_size.map(e => self.rename_expr(e, scopes)),
  }
  for v in vd.vars {
    let array_size = v.array_size.map(e => self.rename_expr(e, scopes))
    let new_init = match v.init {
      Some(e) => Some(self.rename_expr(e, scopes))
      None => None
    }
    let short = self.alloc_name()
    top.set(v.name, short)
    if short != v.name {
      self.renamed_count = self.renamed_count + 1
    }
    new_vars.push(@ast.VarDeclarator::{
      name: short,
      array_size,
      init: new_init,
      span: v.span,
    })
  }
  @ast.VarDeclData::{ qual: vd.qual, ty, vars: new_vars, span: vd.span, }
}

///|
fn Renamer::rename_stmt(
  self : Renamer,
  stmt : @ast.Stmt,
  scopes : Array[Map[String, String]],
) -> @ast.Stmt {
  match stmt {
    @ast.Stmt::Block(stmts, s) => {
      scopes.push(Map([]))
      let mapped = stmts.map(fn(st) { self.rename_stmt(st, scopes) })
      ignore(scopes.pop())
      @ast.Stmt::Block(mapped, s)
    }
    @ast.Stmt::VarDecl(vd) =>
      @ast.Stmt::VarDecl(self.rename_var_decl(vd, scopes))
    @ast.Stmt::Expr(e, s) => @ast.Stmt::Expr(self.rename_expr(e, scopes), s)
    @ast.Stmt::If(c, t, f, s) =>
      @ast.Stmt::If(
        self.rename_expr(c, scopes),
        self.rename_stmt(t, scopes),
        match f {
          Some(es) => Some(self.rename_stmt(es, scopes))
          None => None
        },
        s,
      )
    @ast.Stmt::For(init, cond, step, body, s) => {
      scopes.push(Map([]))
      let new_init = match init {
        @ast.ForInit::Empty => @ast.ForInit::Empty
        @ast.ForInit::VarDecl(vd) =>
          @ast.ForInit::VarDecl(self.rename_var_decl(vd, scopes))
        @ast.ForInit::Expr(e) => @ast.ForInit::Expr(self.rename_expr(e, scopes))
      }
      let new_cond = match cond {
        Some(c) => Some(self.rename_expr(c, scopes))
        None => None
      }
      let new_step = match step {
        Some(st) => Some(self.rename_expr(st, scopes))
        None => None
      }
      let new_body = self.rename_stmt(body, scopes)
      ignore(scopes.pop())
      @ast.Stmt::For(new_init, new_cond, new_step, new_body, s)
    }
    @ast.Stmt::While(c, b, s) =>
      @ast.Stmt::While(
        self.rename_expr(c, scopes),
        self.rename_stmt(b, scopes),
        s,
      )
    @ast.Stmt::DoWhile(b, c, s) =>
      @ast.Stmt::DoWhile(
        self.rename_stmt(b, scopes),
        self.rename_expr(c, scopes),
        s,
      )
    @ast.Stmt::Switch(sc, arms, s) => {
      let new_arms = arms.map(fn(arm) {
        @ast.SwitchArm::{
          label: match arm.label {
            Case(e, s) => Case(self.rename_expr(e, scopes), s)
            other => other
          },
          stmts: arm.stmts.map(fn(st) { self.rename_stmt(st, scopes) }),
        }
      })
      @ast.Stmt::Switch(self.rename_expr(sc, scopes), new_arms, s)
    }
    @ast.Stmt::Return(val, s) =>
      @ast.Stmt::Return(
        match val {
          Some(e) => Some(self.rename_expr(e, scopes))
          None => None
        },
        s,
      )
    _ => stmt
  }
}

///|
/// Minify a GLSL ES 3.00 AST while preserving all external interfaces
/// (`main`, `uniform`, `in`, `out`, UBOs, structs, and built-in symbols).
pub fn minify_unit(
  unit : @ast.TranslationUnit,
  version_header~ : String = "#version 300 es\n",
) -> MinifyResult {
  let reserved : Map[String, Bool] = Map([])
  reserved.set("main", true)
  // Collect all global/external identifiers that must never be shadowed or renamed
  for d in unit.decls {
    match d {
      @ast.Decl::StructDecl(sname, _, _) => reserved.set(sname, true)
      @ast.Decl::InterfaceBlock(_, bname, fields, inst, _, _) => {
        reserved.set(bname, true)
        match inst {
          Some(iname) => reserved.set(iname, true)
          None =>
            for f in fields {
              reserved.set(f.name, true)
            }
        }
      }
      @ast.Decl::VarDecl(vd) =>
        for v in vd.vars {
          reserved.set(v.name, true)
        }
      _ => ()
    }
  }
  let renamer = Renamer::{
    reserved,
    fn_map: Map([]),
    next_id: 0,
    renamed_count: 0,
  }
  // Shorten non-main helper function names
  for d in unit.decls {
    match d {
      @ast.Decl::FuncDef(_, fname, _, _, _)
      | @ast.Decl::FuncProto(_, fname, _, _) =>
        if fname != "main" && !renamer.fn_map.contains(fname) {
          let short = renamer.alloc_name()
          renamer.fn_map.set(fname, short)
          renamer.reserved.set(short, true)
          if short != fname {
            renamer.renamed_count = renamer.renamed_count + 1
          }
        }
      _ => ()
    }
  }
  let new_decls : Array[@ast.Decl] = []
  for d in unit.decls {
    match d {
      @ast.Decl::FuncProto(ret, fname, params, span) => {
        let mapped_name = match renamer.fn_map.get(fname) {
          Some(m) => m
          None => fname
        }
        new_decls.push(@ast.Decl::FuncProto(ret, mapped_name, params, span))
      }
      @ast.Decl::FuncDef(ret, fname, params, body, span) => {
        let mapped_name = match renamer.fn_map.get(fname) {
          Some(m) => m
          None => fname
        }
        let scopes : Array[Map[String, String]] = [Map([])]
        let saved_next = renamer.next_id
        let new_params : Array[@ast.ParamDecl] = []
        for p in params {
          let pname = if p.name != "" {
            let short = renamer.alloc_name()
            scopes[0].set(p.name, short)
            if short != p.name {
              renamer.renamed_count = renamer.renamed_count + 1
            }
            short
          } else {
            ""
          }
          new_params.push(@ast.ParamDecl::{
            qual: p.qual,
            ty: p.ty,
            name: pname,
            array_size: p.array_size,
            span: p.span,
          })
        }
        let new_body = body.map(fn(st) { renamer.rename_stmt(st, scopes) })
        renamer.next_id = saved_next
        new_decls.push(
          @ast.Decl::FuncDef(ret, mapped_name, new_params, new_body, span),
        )
      }
      _ => new_decls.push(d)
    }
  }
  let p = Printer::new(true)
  if version_header != "" {
    p.buf.write_string(version_header)
  }
  for d in new_decls {
    p.write_decl(d)
  }
  MinifyResult::{
    code: p.buf.to_string(),
    renamed_symbols: renamer.renamed_count,
  }
}
