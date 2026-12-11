///|
/// Pipeline stage passed to the semantic checker.
#derive(Eq, Debug)
pub(all) enum Stage {
  Vertex
  Fragment
}

///|
/// Output of semantic checking a parsed `TranslationUnit`.
#derive(Eq, Debug)
pub(all) struct CheckResult {
  expression_types : Map[(Int32, Int32), @types.GlslType]
  array_lengths : Map[Int32, Int32]
  diagnostics : Array[@span.Diagnostic]
  used_globals : Map[String, Bool]
}

///|
priv struct VarSymbol {
  ty : @types.GlslType
  writable : Bool
  is_global : Bool
  is_uniform : Bool
  span : @span.Span
  constant : ConstValue?
  mut used : Bool
}

///|
priv struct FuncSig {
  ret : @types.GlslType
  params : Array[@types.GlslType]
  modes : Array[@ast.StorageQual?]
  key : String
}

///|
priv struct Checker {
  expression_types : Map[(Int32, Int32), @types.GlslType]
  array_lengths : Map[Int32, Int32]
  stage : Stage
  diags : Array[@span.Diagnostic]
  structs : Map[String, Array[(String, @types.GlslType)]]
  outputs : Map[String, Bool]
  sampler_precision : Map[String, Bool]
  blocks : Map[String, Array[(String, @types.GlslType)]]
  edges : Map[String, Array[(String, @span.Span)]]
  mut caller : String?
  funcs : Map[String, Array[FuncSig]]
  scopes : Array[Map[String, VarSymbol]]
  used_globals : Map[String, Bool]
  mut has_default_float_prec : Bool
  mut current_ret : @types.GlslType
  mut loop_depth : Int32
  mut switch_depth : Int32
}

///|
fn Checker::new(stage : Stage) -> Checker {
  Checker::{
    expression_types: Map([]),
    array_lengths: Map([]),
    stage,
    diags: [],
    structs: Map([]),
    outputs: Map([]),
    sampler_precision: Map([]),
    blocks: Map([]),
    edges: Map([]),
    caller: None,
    funcs: Map([]),
    scopes: [Map([])],
    used_globals: Map([]),
    has_default_float_prec: false,
    current_ret: @types.GlslType::Void,
    loop_depth: 0,
    switch_depth: 0,
  }
}

///|
fn Checker::is_fragment(self : Checker) -> Bool {
  self.stage == Stage::Fragment
}

///|
fn Checker::err(
  self : Checker,
  code : String,
  msg : String,
  span : @span.Span,
) -> Unit {
  self.diags.push(@span.Diagnostic::error(code, msg, span))
}

///|
fn Checker::warn(
  self : Checker,
  code : String,
  msg : String,
  span : @span.Span,
) -> Unit {
  self.diags.push(@span.Diagnostic::warning(code, msg, span))
}

///|
fn Checker::push_scope(self : Checker) -> Unit {
  self.scopes.push(Map([]))
}

///|
fn Checker::pop_scope(self : Checker) -> Unit {
  if self.scopes.length() > 1 {
    match self.scopes.pop() {
      Some(scope) =>
        for name, sym in scope {
          if !sym.used && !name.has_prefix("_") {
            self.warn("W302", "unused local variable '\{name}'", sym.span)
          }
        }
      None => ()
    }
  }
}

///|
fn Checker::define_var(self : Checker, name : String, sym : VarSymbol) -> Unit {
  let top = self.scopes[self.scopes.length() - 1]
  if top.contains(name) {
    self.err("E309", "redeclaration of '\{name}' in the same scope", sym.span)
  } else {
    top.set(name, sym)
  }
}

///|
fn Checker::lookup_var(self : Checker, name : String) -> VarSymbol? {
  let mut i = self.scopes.length() - 1
  while i >= 0 {
    match self.scopes[i].get(name) {
      Some(sym) => {
        sym.used = true
        if sym.is_global {
          self.used_globals.set(name, true)
        }
        return Some(sym)
      }
      None => i = i - 1
    }
  }
  None
}

///|
fn type_needs_float_precision(ty : @types.GlslType) -> Bool {
  match ty {
    Scalar(Float) | Vec(Float, _) | Mat(_, _) => true
    Array(elem, _) => type_needs_float_precision(elem)
    _ => false
  }
}

///|
fn Checker::resolve_type(
  self : Checker,
  spec : @ast.TypeSpec,
  decl_arr : @ast.Expr?,
) -> @types.GlslType {
  let base = match @types.GlslType::from_builtin_name(spec.name) {
    Some(t) => t
    None =>
      if self.structs.contains(spec.name) {
        @types.GlslType::Struct(spec.name)
      } else {
        self.err("E310", "unknown type '\{spec.name}'", spec.span)
        @types.GlslType::Unknown
      }
  }
  let with_spec_arr = match spec.array_size {
    Some(e) => @types.GlslType::Array(base, self.array_length(e))
    None => base
  }
  match decl_arr {
    Some(e) => @types.GlslType::Array(with_spec_arr, self.array_length(e))
    None => with_spec_arr
  }
}

///|
fn Checker::contains_integer(self : Checker, ty : @types.GlslType) -> Bool {
  match ty {
    Scalar(Int | Uint) | Vec(Int | Uint, _) => true
    Array(elem, _) => self.contains_integer(elem)
    Struct(s) =>
      match self.structs.get(s) {
        Some(fields) => fields.any(f => self.contains_integer(f.1))
        None => false
      }
    _ => false
  }
}

///|
fn Checker::check_float_precision(
  self : Checker,
  ty : @types.GlslType,
  qual : @ast.TypeQualifier,
  span : @span.Span,
) -> Unit {
  if ty is @types.GlslType::Sampler(kind) &&
    kind != Sampler2D &&
    kind != SamplerCube &&
    qual.precision is None &&
    !self.sampler_precision.contains("\{ty}") {
    self.err("E302", "sampler requires an explicit or default precision", span)
  }
  if self.is_fragment() &&
    !self.has_default_float_prec &&
    qual.precision is None &&
    type_needs_float_precision(ty) {
    self.err(
      "E302",
      "missing precision qualifier for float type '\{ty}' in fragment shader (add 'precision highp float;' or 'precision mediump float;')",
      span,
    )
  }
}

///|
fn Checker::register_func(self : Checker, name : String, sig : FuncSig) -> Unit {
  match self.funcs.get(name) {
    Some(list) => list.push(sig)
    None => self.funcs.set(name, [sig])
  }
}

///|
fn Checker::check_expr_lvalue(self : Checker, expr : @ast.Expr) -> Bool {
  match expr {
    @ast.Expr::Ident(name, span) =>
      match self.lookup_var(name) {
        Some(sym) =>
          if !sym.writable {
            self.err(
              "E306",
              "cannot assign to read-only variable '\{name}'",
              span,
            )
            false
          } else {
            true
          }
        None =>
          match @types.lookup_stage_builtin(name, self.is_fragment()) {
            Some(sb) =>
              if !sb.writable {
                self.err(
                  "E306",
                  "cannot assign to read-only built-in '\{name}'",
                  span,
                )
                false
              } else {
                true
              }
            None => true // undefined variable error already emitted
          }
      }
    @ast.Expr::Index(base, _, _) => self.check_expr_lvalue(base)
    @ast.Expr::Field(base, field, span) => {
      let base_ok = self.check_expr_lvalue(base)
      let base_ty = self.infer_expr_readonly(base)
      match base_ty {
        @types.GlslType::Vec(_, _) =>
          match @types.check_swizzle(base_ty, field) {
            @types.SwizzleResult::Valid(_, has_dup) =>
              if has_dup {
                self.err(
                  "E307",
                  "duplicate component in l-value swizzle '.\{field}'",
                  span,
                )
                false
              } else {
                base_ok
              }
            @types.SwizzleResult::Invalid(_) => false
          }
        _ => base_ok
      }
    }
    @ast.Expr::Paren(inner, _) => self.check_expr_lvalue(inner)
    _ => {
      self.err(
        "E306",
        "expression is not assignable (not an l-value)",
        expr.span(),
      )
      false
    }
  }
}

///|
/// Lightweight non-mutating type probe used solely for l-value swizzle check.
fn Checker::infer_expr_readonly(
  self : Checker,
  expr : @ast.Expr,
) -> @types.GlslType {
  match expr {
    @ast.Expr::Ident(name, _) =>
      match self.lookup_var(name) {
        Some(sym) => sym.ty
        None =>
          match @types.lookup_stage_builtin(name, self.is_fragment()) {
            Some(sb) => sb.ty
            None => @types.GlslType::Unknown
          }
      }
    @ast.Expr::Paren(inner, _) => self.infer_expr_readonly(inner)
    _ => @types.GlslType::Unknown
  }
}

///|
fn Checker::check_binary_types(
  self : Checker,
  op : @ast.BinaryOp,
  lt : @types.GlslType,
  rt : @types.GlslType,
  span : @span.Span,
) -> @types.GlslType {
  if lt == @types.GlslType::Unknown || rt == @types.GlslType::Unknown {
    return @types.GlslType::Unknown
  }
  let bool_t = @types.GlslType::Scalar(@types.ScalarKind::Bool)
  match op {
    @ast.BinaryOp::LogAnd | @ast.BinaryOp::LogOr | @ast.BinaryOp::LogXor =>
      if lt == bool_t && rt == bool_t {
        bool_t
      } else {
        self.err(
          "E301",
          "logical operator '\{op}' requires bool operands, got '\{lt}' and '\{rt}'",
          span,
        )
        bool_t
      }
    @ast.BinaryOp::Eq | @ast.BinaryOp::Ne =>
      if lt == rt && !lt.is_sampler() && lt != @types.GlslType::Void {
        bool_t
      } else {
        self.err(
          "E301",
          "cannot compare '\{lt}' and '\{rt}' with '\{op}'",
          span,
        )
        bool_t
      }
    @ast.BinaryOp::Lt
    | @ast.BinaryOp::Le
    | @ast.BinaryOp::Gt
    | @ast.BinaryOp::Ge =>
      match (lt, rt) {
        (Scalar(s1), Scalar(s2)) if s1 == s2 && s1 != @types.ScalarKind::Bool =>
          bool_t
        _ => {
          self.err(
            "E301",
            "relational operator '\{op}' requires matching numeric scalars (use lessThan/greaterThan for vectors), got '\{lt}' and '\{rt}'",
            span,
          )
          bool_t
        }
      }
    @ast.BinaryOp::BitAnd
    | @ast.BinaryOp::BitOr
    | @ast.BinaryOp::BitXor
    | @ast.BinaryOp::Mod =>
      match (lt, rt) {
        (Scalar(Int), Scalar(Int)) | (Scalar(Uint), Scalar(Uint)) => lt
        (Vec(Int, d1), Vec(Int, d2)) if d1 == d2 => lt
        (Vec(Uint, d1), Vec(Uint, d2)) if d1 == d2 => lt
        (Vec(Int, _), Scalar(Int)) | (Vec(Uint, _), Scalar(Uint)) => lt
        (Scalar(Int), Vec(Int, _)) | (Scalar(Uint), Vec(Uint, _)) => rt
        _ => {
          self.err(
            "E301",
            "integer operator '\{op}' invalid for '\{lt}' and '\{rt}'",
            span,
          )
          @types.GlslType::Unknown
        }
      }
    @ast.BinaryOp::Shl | @ast.BinaryOp::Shr =>
      match (lt, rt) {
        (Scalar(Int) | Scalar(Uint), Scalar(Int) | Scalar(Uint)) => lt
        (Vec(Int, d1) | Vec(Uint, d1), Vec(Int, d2) | Vec(Uint, d2)) if d1 == d2 =>
          lt
        (Vec(Int, _) | Vec(Uint, _), Scalar(Int) | Scalar(Uint)) => lt
        _ => {
          self.err(
            "E301",
            "shift operator '\{op}' invalid for '\{lt}' and '\{rt}'",
            span,
          )
          @types.GlslType::Unknown
        }
      }
    @ast.BinaryOp::Add | @ast.BinaryOp::Sub | @ast.BinaryOp::Div =>
      match (lt, rt) {
        (Scalar(s1), Scalar(s2)) if s1 == s2 && s1 != @types.ScalarKind::Bool =>
          lt
        (Vec(s1, d1), Vec(s2, d2)) if s1 == s2 &&
          d1 == d2 &&
          s1 != @types.ScalarKind::Bool => lt
        (Vec(s1, _), Scalar(s2)) if s1 == s2 && s1 != @types.ScalarKind::Bool =>
          lt
        (Scalar(s1), Vec(s2, _)) if s1 == s2 && s1 != @types.ScalarKind::Bool =>
          rt
        (Mat(c1, r1), Mat(c2, r2)) if c1 == c2 && r1 == r2 => lt
        (Mat(_, _), Scalar(Float)) => lt
        (Scalar(Float), Mat(_, _)) => rt
        _ => {
          self.err(
            "E301",
            "operator '\{op}' cannot be applied to '\{lt}' and '\{rt}' (GLSL ES 3.00 forbids implicit int/float conversion)",
            span,
          )
          @types.GlslType::Unknown
        }
      }
    @ast.BinaryOp::Mul =>
      match (lt, rt) {
        (Scalar(s1), Scalar(s2)) if s1 == s2 && s1 != @types.ScalarKind::Bool =>
          lt
        (Vec(s1, d1), Vec(s2, d2)) if s1 == s2 &&
          d1 == d2 &&
          s1 != @types.ScalarKind::Bool => lt
        (Vec(s1, _), Scalar(s2)) if s1 == s2 && s1 != @types.ScalarKind::Bool =>
          lt
        (Scalar(s1), Vec(s2, _)) if s1 == s2 && s1 != @types.ScalarKind::Bool =>
          rt
        (Mat(_, _), Scalar(Float)) => lt
        (Scalar(Float), Mat(_, _)) => rt
        // Linear algebra: mat(cols, rows) * vec(cols) -> vec(rows)
        (Mat(c, r), Vec(Float, d)) if c == d =>
          @types.GlslType::Vec(@types.ScalarKind::Float, r)
        // Row-vector * matrix: vec(rows) * mat(cols, rows) -> vec(cols)
        (Vec(Float, d), Mat(c, r)) if r == d =>
          @types.GlslType::Vec(@types.ScalarKind::Float, c)
        // Matrix * Matrix: mat(c1, r1) * mat(c2, r2) when c1 == r2 -> mat(c2, r1)
        (Mat(c1, r1), Mat(c2, r2)) if c1 == r2 => @types.GlslType::Mat(c2, r1)
        _ => {
          self.err("E301", "cannot multiply '\{lt}' and '\{rt}'", span)
          @types.GlslType::Unknown
        }
      }
  }
}

///|
fn Checker::check_expr(self : Checker, expr : @ast.Expr) -> @types.GlslType {
  let ty = self.infer_expr(expr)
  let span = expr.span()
  self.expression_types[(span.start.offset, span.end.offset)] = ty
  ty
}

///|
fn Checker::infer_expr(self : Checker, expr : @ast.Expr) -> @types.GlslType {
  match expr {
    @ast.Expr::IntLit(_, _) => @types.GlslType::Scalar(@types.ScalarKind::Int)
    @ast.Expr::UintLit(_, _) => @types.GlslType::Scalar(@types.ScalarKind::Uint)
    @ast.Expr::FloatLit(_, _) =>
      @types.GlslType::Scalar(@types.ScalarKind::Float)
    @ast.Expr::BoolLit(_, _) => @types.GlslType::Scalar(@types.ScalarKind::Bool)
    @ast.Expr::Ident(name, span) =>
      match self.lookup_var(name) {
        Some(sym) => sym.ty
        None =>
          match @types.lookup_stage_builtin(name, self.is_fragment()) {
            Some(sb) => sb.ty
            None =>
              // Detect wrong-stage built-in specifically for crisp error messages
              match @types.lookup_stage_builtin(name, !self.is_fragment()) {
                Some(_) => {
                  let expected = if self.is_fragment() {
                    "vertex"
                  } else {
                    "fragment"
                  }
                  self.err(
                    "E305",
                    "built-in '\{name}' is only available in \{expected} shaders",
                    span,
                  )
                  @types.GlslType::Unknown
                }
                None => {
                  self.err("E310", "undeclared identifier '\{name}'", span)
                  @types.GlslType::Unknown
                }
              }
          }
      }
    @ast.Expr::Paren(inner, _) => self.check_expr(inner)
    @ast.Expr::Unary(op, inner, span) => {
      let t = self.check_expr(inner)
      if t == @types.GlslType::Unknown {
        return @types.GlslType::Unknown
      }
      match op {
        @ast.UnaryOp::Not =>
          if t == @types.GlslType::Scalar(@types.ScalarKind::Bool) {
            t
          } else {
            self.err("E301", "operator '!' requires bool, got '\{t}'", span)
            @types.GlslType::Scalar(@types.ScalarKind::Bool)
          }
        @ast.UnaryOp::BitNot =>
          if t.is_int_gen() || t.is_uint_gen() {
            t
          } else {
            self.err(
              "E301",
              "operator '~' requires int/uint genType, got '\{t}'",
              span,
            )
            @types.GlslType::Unknown
          }
        @ast.UnaryOp::Plus | @ast.UnaryOp::Neg =>
          if t.is_num_gen() ||
            (match t {
              Mat(_, _) => true
              _ => false
            }) {
            t
          } else {
            self.err("E301", "unary '\{op}' invalid for '\{t}'", span)
            @types.GlslType::Unknown
          }
        @ast.UnaryOp::PreInc | @ast.UnaryOp::PreDec => {
          ignore(self.check_expr_lvalue(inner))
          if t.is_num_gen() ||
            (match t {
              Mat(_, _) => true
              _ => false
            }) {
            t
          } else {
            self.err("E301", "operator '\{op}' invalid for '\{t}'", span)
            @types.GlslType::Unknown
          }
        }
      }
    }
    @ast.Expr::PostInc(inner, span) | @ast.Expr::PostDec(inner, span) => {
      let t = self.check_expr(inner)
      ignore(self.check_expr_lvalue(inner))
      if t != @types.GlslType::Unknown &&
        !t.is_num_gen() &&
        !(match t {
          Mat(_, _) => true
          _ => false
        }) {
        self.err("E301", "postfix increment/decrement invalid for '\{t}'", span)
      }
      t
    }
    @ast.Expr::Binary(op, lhs, rhs, span) => {
      let lt = self.check_expr(lhs)
      let rt = self.check_expr(rhs)
      if (op == Div || op == Mod) &&
        self.fold(rhs) is Some(divisor) &&
        divisor.number() == 0 &&
        self.fold(lhs) is Some(_) {
        self.err(
          "E312",
          "division or remainder by zero in constant expression",
          rhs.span(),
        )
      }
      self.check_binary_types(op, lt, rt, span)
    }
    @ast.Expr::Assign(op, lhs, rhs, span) => {
      let lt = self.check_expr(lhs)
      let rt = self.check_expr(rhs)
      ignore(self.check_expr_lvalue(lhs))
      if lt == @types.GlslType::Unknown || rt == @types.GlslType::Unknown {
        return lt
      }
      match op {
        @ast.AssignOp::Assign =>
          if lt != rt {
            self.err(
              "E301",
              "cannot assign '\{rt}' to '\{lt}' (GLSL ES 3.00 requires explicit conversion)",
              span,
            )
          }
        @ast.AssignOp::AddAssign =>
          ignore(self.check_binary_types(@ast.BinaryOp::Add, lt, rt, span))
        @ast.AssignOp::SubAssign =>
          ignore(self.check_binary_types(@ast.BinaryOp::Sub, lt, rt, span))
        @ast.AssignOp::MulAssign => {
          let res = self.check_binary_types(@ast.BinaryOp::Mul, lt, rt, span)
          if res != @types.GlslType::Unknown && res != lt {
            self.err(
              "E301",
              "compound '*=' result '\{res}' does not match target '\{lt}'",
              span,
            )
          }
        }
        @ast.AssignOp::DivAssign =>
          ignore(self.check_binary_types(@ast.BinaryOp::Div, lt, rt, span))
        @ast.AssignOp::ModAssign =>
          ignore(self.check_binary_types(@ast.BinaryOp::Mod, lt, rt, span))
        @ast.AssignOp::ShlAssign =>
          ignore(self.check_binary_types(@ast.BinaryOp::Shl, lt, rt, span))
        @ast.AssignOp::ShrAssign =>
          ignore(self.check_binary_types(@ast.BinaryOp::Shr, lt, rt, span))
        @ast.AssignOp::AndAssign =>
          ignore(self.check_binary_types(@ast.BinaryOp::BitAnd, lt, rt, span))
        @ast.AssignOp::XorAssign =>
          ignore(self.check_binary_types(@ast.BinaryOp::BitXor, lt, rt, span))
        @ast.AssignOp::OrAssign =>
          ignore(self.check_binary_types(@ast.BinaryOp::BitOr, lt, rt, span))
      }
      lt
    }
    @ast.Expr::Ternary(cond, t_expr, f_expr, span) => {
      let ct = self.check_expr(cond)
      let tt = self.check_expr(t_expr)
      let ft = self.check_expr(f_expr)
      if ct != @types.GlslType::Unknown &&
        ct != @types.GlslType::Scalar(@types.ScalarKind::Bool) {
        self.err(
          "E301",
          "ternary condition must be bool, got '\{ct}'",
          cond.span(),
        )
      }
      if tt != @types.GlslType::Unknown &&
        ft != @types.GlslType::Unknown &&
        tt != ft {
        self.err(
          "E301",
          "ternary branches must have matching types, got '\{tt}' and '\{ft}'",
          span,
        )
      }
      tt
    }
    @ast.Expr::Index(base, idx, span) => {
      let bt = self.check_expr(base)
      let it = self.check_expr(idx)
      if it != @types.GlslType::Unknown && !it.is_integer_scalar() {
        self.err(
          "E301",
          "index expression must be int or uint, got '\{it}'",
          idx.span(),
        )
      }
      match bt {
        @types.GlslType::Array(elem, _) => elem
        @types.GlslType::Vec(sk, _) => @types.GlslType::Scalar(sk)
        @types.GlslType::Mat(_cols, rows) =>
          @types.GlslType::Vec(@types.ScalarKind::Float, rows)
        @types.GlslType::Unknown => @types.GlslType::Unknown
        _ => {
          self.err("E301", "cannot index into type '\{bt}'", span)
          @types.GlslType::Unknown
        }
      }
    }
    @ast.Expr::Field(base, field, span) => {
      let bt = self.check_expr(base)
      match bt {
        @types.GlslType::Vec(_, _) =>
          match @types.check_swizzle(bt, field) {
            @types.SwizzleResult::Valid(res_ty, _) => res_ty
            @types.SwizzleResult::Invalid(msg) => {
              self.err("E307", msg, span)
              @types.GlslType::Unknown
            }
          }
        @types.GlslType::Struct(sname) => {
          let fields = match self.structs.get(sname) {
            Some(f) => Some(f)
            None => self.blocks.get(sname)
          }
          match fields {
            Some(flist) => {
              for pair in flist {
                if pair.0 == field {
                  return pair.1
                }
              }
              self.err(
                "E310",
                "struct/block '\{sname}' has no field '\{field}'",
                span,
              )
              @types.GlslType::Unknown
            }
            None => @types.GlslType::Unknown
          }
        }
        @types.GlslType::Unknown => @types.GlslType::Unknown
        _ => {
          self.err(
            "E301",
            "cannot access field '\{field}' on non-struct, non-vector type '\{bt}'",
            span,
          )
          @types.GlslType::Unknown
        }
      }
    }
    @ast.Expr::Sequence(items, _) => {
      let mut last = @types.GlslType::Void
      for item in items {
        last = self.check_expr(item)
      }
      last
    }
    @ast.Expr::Call(name, args, span) => {
      let arg_tys = args.map(fn(a) { self.check_expr(a) })
      // 1. Array constructor e.g. `float[2](1.0, 2.0)`
      if name.contains("[") {
        let chars = name.to_array()
        let mut br = 0
        for i = 0; i < chars.length(); i = i + 1 {
          if chars[i] == '[' {
            br = i
            break
          }
        }
        let elem_buf = StringBuilder()
        for i = 0; i < br; i = i + 1 {
          elem_buf.write_char(chars[i])
        }
        let elem_name = elem_buf.to_string()
        let elem_ty = match @types.GlslType::from_builtin_name(elem_name) {
          Some(t) => t
          None =>
            if self.structs.contains(elem_name) {
              @types.GlslType::Struct(elem_name)
            } else {
              @types.GlslType::Unknown
            }
        }
        for at in arg_tys {
          if at != @types.GlslType::Unknown &&
            elem_ty != @types.GlslType::Unknown &&
            at != elem_ty {
            self.err(
              "E301",
              "array constructor element mismatch: expected '\{elem_ty}', got '\{at}'",
              span,
            )
          }
        }
        return @types.GlslType::Array(elem_ty, arg_tys.length())
      }
      // 2. Built-in type constructor (vec3, mat4, float, int, ...)
      match @types.GlslType::from_builtin_name(name) {
        Some(target_ty) =>
          match @types.check_builtin_constructor(target_ty, arg_tys) {
            Ok(res) => return res
            Err(msg) => {
              self.err("E301", msg, span)
              return target_ty
            }
          }
        None => ()
      }
      // 3. Struct constructor
      match self.structs.get(name) {
        Some(fields) => {
          if arg_tys.length() != fields.length() {
            self.err(
              "E301",
              "struct '\{name}' constructor expects \{fields.length()} arguments, got \{arg_tys.length()}",
              span,
            )
          } else {
            for i = 0; i < fields.length(); i = i + 1 {
              if arg_tys[i] != @types.GlslType::Unknown &&
                arg_tys[i] != fields[i].1 {
                self.err(
                  "E301",
                  "struct '\{name}' field '\{fields[i].0}' expects '\{fields[i].1}', got '\{arg_tys[i]}'",
                  span,
                )
              }
            }
          }
          return @types.GlslType::Struct(name)
        }
        None => ()
      }
      // 4. User-defined functions (with overload matching)
      match self.funcs.get(name) {
        Some(overloads) => {
          for sig in overloads {
            if sig.params.length() == arg_tys.length() {
              let mut ok = true
              for i = 0; i < sig.params.length(); i = i + 1 {
                if arg_tys[i] != @types.GlslType::Unknown &&
                  arg_tys[i] != sig.params[i] {
                  ok = false
                  break
                }
              }
              if ok {
                for i, mode in sig.modes {
                  if mode is Some(Out | Inout) {
                    ignore(self.check_expr_lvalue(args[i]))
                  }
                }
                if self.caller is Some(caller) {
                  self.edges.get_or_init(caller, () => []).push((sig.key, span))
                }
                return sig.ret
              }
            }
          }
          self.err(
            "E301",
            "no matching overload for user function '\{name}' with \{arg_tys.length()} argument(s)",
            span,
          )
          return overloads[0].ret
        }
        None => ()
      }
      // 5. Built-in GLSL ES 3.00 library function
      match @types.resolve_builtin_call(name, arg_tys, self.is_fragment()) {
        @types.BuiltinCallResult::Matched(ret) => ret
        @types.BuiltinCallResult::Error(msg) => {
          let code = if msg.contains("only available in fragment") {
            "E304"
          } else {
            "E301"
          }
          self.err(code, msg, span)
          @types.GlslType::Unknown
        }
        @types.BuiltinCallResult::NotBuiltin => {
          self.err("E310", "undeclared function '\{name}'", span)
          @types.GlslType::Unknown
        }
      }
    }
  }
}

///|
fn Checker::check_var_decl_data(
  self : Checker,
  vd : @ast.VarDeclData,
  is_global : Bool,
) -> Unit {
  let writable = match vd.qual.storage {
    Some(@ast.StorageQual::Const)
    | Some(@ast.StorageQual::Uniform)
    | Some(@ast.StorageQual::In)
    | Some(@ast.StorageQual::CentroidIn) => false
    _ => true
  }
  let is_uniform = vd.qual.storage == Some(@ast.StorageQual::Uniform)
  let output = vd.qual.storage is Some(Out | CentroidOut)
  let varying = is_global &&
    (if self.is_fragment() {
      vd.qual.storage is Some(In | CentroidIn)
    } else {
      output
    })
  if vd.qual.invariant && !(is_global && output) {
    self.err("E313", "invariant requires a stage output", vd.span)
  }
  if !varying &&
    (
      vd.qual.interp is Some(_) ||
      vd.qual.storage is Some(CentroidIn | CentroidOut)
    ) {
    self.err(
      "E313",
      "interpolation requires a vertex output or fragment input",
      vd.span,
    )
  }
  for decl in vd.vars {
    let ty = self.resolve_type(vd.ty, decl.array_size)
    if is_global && output {
      self.outputs.set(decl.name, true)
    }
    if varying && self.contains_integer(ty) && vd.qual.interp != Some(Flat) {
      self.err("E403", "integer varying requires flat interpolation", decl.span)
    }
    self.check_float_precision(ty, vd.qual, decl.span)
    if vd.qual.storage == Some(@ast.StorageQual::Const) && decl.init is None {
      self.err(
        "E306",
        "const variable '\{decl.name}' must be initialized",
        decl.span,
      )
    }
    match decl.init {
      Some(init_e) => {
        let init_ty = self.check_expr(init_e)
        if ty != @types.GlslType::Unknown &&
          init_ty != @types.GlslType::Unknown &&
          ty != init_ty {
          self.err(
            "E301",
            "cannot initialize '\{decl.name}' of type '\{ty}' with '\{init_ty}'",
            decl.span,
          )
        }
      }
      None => ()
    }
    self.define_var(decl.name, VarSymbol::{
      ty,
      writable,
      is_global,
      is_uniform,
      constant: if vd.qual.storage == Some(@ast.StorageQual::Const) {
        match decl.init {
          Some(e) => self.fold(e)
          None => None
        }
      } else {
        None
      },
      span: decl.span,
      used: false,
    })
  }
}

///|
fn Checker::check_stmt(self : Checker, stmt : @ast.Stmt) -> Unit {
  match stmt {
    @ast.Stmt::Empty(_) => ()
    @ast.Stmt::Block(stmts, _) => {
      self.push_scope()
      for s in stmts {
        self.check_stmt(s)
      }
      self.pop_scope()
    }
    @ast.Stmt::VarDecl(vd) => self.check_var_decl_data(vd, false)
    @ast.Stmt::Expr(e, _) => ignore(self.check_expr(e))
    @ast.Stmt::If(cond, then_s, else_s, _) => {
      let ct = self.check_expr(cond)
      if ct != @types.GlslType::Unknown &&
        ct != @types.GlslType::Scalar(@types.ScalarKind::Bool) {
        self.err(
          "E301",
          "'if' condition must be bool, got '\{ct}'",
          cond.span(),
        )
      }
      self.check_stmt(then_s)
      match else_s {
        Some(es) => self.check_stmt(es)
        None => ()
      }
    }
    @ast.Stmt::For(init, cond, step, body, _) => {
      self.push_scope()
      match init {
        @ast.ForInit::Empty => ()
        @ast.ForInit::VarDecl(vd) => self.check_var_decl_data(vd, false)
        @ast.ForInit::Expr(e) => ignore(self.check_expr(e))
      }
      match cond {
        Some(c) => {
          let ct = self.check_expr(c)
          if ct != @types.GlslType::Unknown &&
            ct != @types.GlslType::Scalar(@types.ScalarKind::Bool) {
            self.err(
              "E301",
              "'for' condition must be bool, got '\{ct}'",
              c.span(),
            )
          }
        }
        None => ()
      }
      match step {
        Some(s) => ignore(self.check_expr(s))
        None => ()
      }
      self.loop_depth = self.loop_depth + 1
      self.check_stmt(body)
      self.loop_depth = self.loop_depth - 1
      self.pop_scope()
    }
    @ast.Stmt::While(cond, body, _) => {
      let ct = self.check_expr(cond)
      if ct != @types.GlslType::Unknown &&
        ct != @types.GlslType::Scalar(@types.ScalarKind::Bool) {
        self.err(
          "E301",
          "'while' condition must be bool, got '\{ct}'",
          cond.span(),
        )
      }
      self.loop_depth = self.loop_depth + 1
      self.check_stmt(body)
      self.loop_depth = self.loop_depth - 1
    }
    @ast.Stmt::DoWhile(body, cond, _) => {
      self.loop_depth = self.loop_depth + 1
      self.check_stmt(body)
      self.loop_depth = self.loop_depth - 1
      let ct = self.check_expr(cond)
      if ct != @types.GlslType::Unknown &&
        ct != @types.GlslType::Scalar(@types.ScalarKind::Bool) {
        self.err(
          "E301",
          "'do-while' condition must be bool, got '\{ct}'",
          cond.span(),
        )
      }
    }
    @ast.Stmt::Switch(scrut, arms, _) => {
      let st = self.check_expr(scrut)
      if st != @types.GlslType::Unknown && !st.is_integer_scalar() {
        self.err(
          "E301",
          "'switch' expression must be int or uint, got '\{st}'",
          scrut.span(),
        )
      }
      self.switch_depth = self.switch_depth + 1
      let cases : Map[Int32, Bool] = Map([])
      let mut has_default = false
      for arm in arms {
        match arm.label {
          @ast.SwitchLabel::Case(ce, _) => {
            let ct = self.check_expr(ce)
            match self.fold(ce) {
              Some(I(n)) | Some(U(n)) => {
                if cases.contains(n) {
                  self.err("E312", "duplicate case value", ce.span())
                }
                cases.set(n, true)
              }
              _ =>
                self.err("E312", "case requires a constant integer", ce.span())
            }
            if ct != st || !ct.is_integer_scalar() {
              self.err(
                "E301",
                "'case' label must be integer constant",
                ce.span(),
              )
            }
          }
          @ast.SwitchLabel::Default(span) => {
            if has_default {
              self.err("E312", "duplicate default label", span)
            }
            has_default = true
          }
        }
        for s in arm.stmts {
          self.check_stmt(s)
        }
      }
      self.switch_depth = self.switch_depth - 1
    }
    @ast.Stmt::Return(val, span) =>
      match val {
        None =>
          if self.current_ret != @types.GlslType::Void &&
            self.current_ret != @types.GlslType::Unknown {
            self.err(
              "E308",
              "missing return value in function returning '\{self.current_ret}'",
              span,
            )
          }
        Some(e) => {
          let rt = self.check_expr(e)
          if self.current_ret == @types.GlslType::Void {
            self.err("E308", "void function cannot return a value", span)
          } else if rt != @types.GlslType::Unknown &&
            self.current_ret != @types.GlslType::Unknown &&
            rt != self.current_ret {
            self.err(
              "E308",
              "return type mismatch: expected '\{self.current_ret}', got '\{rt}'",
              span,
            )
          }
        }
      }
    @ast.Stmt::Break(span) =>
      if self.loop_depth == 0 && self.switch_depth == 0 {
        self.err("E311", "'break' statement outside of loop or switch", span)
      }
    @ast.Stmt::Continue(span) =>
      if self.loop_depth == 0 {
        self.err("E311", "'continue' statement outside of loop", span)
      }
    @ast.Stmt::Discard(span) =>
      if !self.is_fragment() {
        self.err(
          "E303", "'discard' statement is only valid in fragment shaders", span,
        )
      }
  }
}

///|
/// Run full GLSL ES 3.00 static type-checking and semantic analysis.
pub fn check(unit : @ast.TranslationUnit, stage : Stage) -> CheckResult {
  let c = Checker::new(stage)
  let mut has_main = false
  // Pass 1: register precision defaults, structs, interface blocks, globals, and function signatures
  for decl in unit.decls {
    match decl {
      @ast.Decl::Invariant(name, span) => {
        let builtin = @types.lookup_stage_builtin(name, c.is_fragment())
        if !c.outputs.contains(name) && !(builtin is Some(b) && b.writable) {
          c.err("E313", "invariant requires a previously declared output", span)
        }
      }
      @ast.Decl::Precision(_, ty_name, _) =>
        if ty_name == "float" {
          c.has_default_float_prec = true
        } else {
          c.sampler_precision.set(ty_name, true)
        }
      @ast.Decl::LayoutDefault(_, _) => ()
      @ast.Decl::StructDecl(sname, fields, span) => {
        if c.structs.contains(sname) {
          c.err("E309", "redeclaration of struct '\{sname}'", span)
        }
        let resolved : Array[(String, @types.GlslType)] = []
        let seen : Map[String, Bool] = Map([])
        for f in fields {
          if seen.contains(f.name) {
            c.err(
              "E309",
              "duplicate field '\{f.name}' in struct '\{sname}'",
              f.span,
            )
          } else {
            seen.set(f.name, true)
          }
          if f.qual.invariant ||
            f.qual.interp is Some(_) ||
            f.qual.storage is Some(CentroidIn | CentroidOut) {
            c.err("E313", "invalid member qualifier", f.span)
          }
          let fty = c.resolve_type(f.ty, f.array_size)
          c.check_float_precision(fty, f.qual, f.span)
          resolved.push((f.name, fty))
        }
        if !c.structs.contains(sname) {
          c.structs.set(sname, resolved)
        }
      }
      @ast.Decl::InterfaceBlock(qual, bname, fields, inst, arr_expr, span) => {
        let resolved : Array[(String, @types.GlslType)] = []
        for f in fields {
          if f.qual.invariant ||
            f.qual.interp is Some(_) ||
            f.qual.storage is Some(CentroidIn | CentroidOut) {
            c.err("E313", "invalid member qualifier", f.span)
          }
          let fty = c.resolve_type(f.ty, f.array_size)
          c.check_float_precision(fty, f.qual, f.span)
          resolved.push((f.name, fty))
        }
        c.blocks.set(bname, resolved)
        if qual.invariant {
          c.err("E313", "invariant cannot qualify a uniform block", span)
        }
        let is_uniform = qual.storage == Some(@ast.StorageQual::Uniform)
        match inst {
          Some(iname) => {
            let base = @types.GlslType::Struct(bname)
            let itype = match arr_expr {
              Some(ae) => @types.GlslType::Array(base, c.array_length(ae))
              None => base
            }
            c.define_var(iname, VarSymbol::{
              ty: itype,
              writable: !is_uniform,
              is_global: true,
              is_uniform,
              span,
              constant: None,
              used: false,
            })
          }
          None =>
            for pair in resolved {
              c.define_var(pair.0, VarSymbol::{
                ty: pair.1,
                writable: !is_uniform,
                is_global: true,
                is_uniform,
                span,
                constant: None,
                used: false,
              })
            }
        }
      }
      @ast.Decl::VarDecl(vd) => c.check_var_decl_data(vd, true)
      @ast.Decl::FuncProto(ret_spec, fname, params, _) => {
        let ret = c.resolve_type(ret_spec, None)
        let ptys = params.map(fn(p) { c.resolve_type(p.ty, p.array_size) })
        c.register_func(fname, FuncSig::{
          ret,
          params: ptys,
          modes: params.map(p => p.qual.storage),
          key: signature_key(fname, ptys),
        })
      }
      @ast.Decl::FuncDef(ret_spec, fname, params, _, span) => {
        let ret = c.resolve_type(ret_spec, None)
        let ptys = params.map(fn(p) { c.resolve_type(p.ty, p.array_size) })
        c.register_func(fname, FuncSig::{
          ret,
          params: ptys,
          modes: params.map(p => p.qual.storage),
          key: signature_key(fname, ptys),
        })
        if fname == "main" {
          has_main = true
          if ret != @types.GlslType::Void || params.length() != 0 {
            c.err(
              "E308", "entry point 'main' must have signature 'void main()'", span,
            )
          }
        }
      }
    }
  }
  if !has_main {
    c.err(
      "E308",
      "missing required entry point 'void main()'",
      @span.Span::dummy(),
    )
  }
  // Pass 2: check function bodies
  for decl in unit.decls {
    match decl {
      @ast.Decl::FuncDef(ret_spec, fname, params, body, _) => {
        c.caller = Some(
          signature_key(
            fname,
            params.map(p => c.resolve_type(p.ty, p.array_size)),
          ),
        )
        c.current_ret = c.resolve_type(ret_spec, None)
        c.push_scope()
        for p in params {
          if p.qual.invariant ||
            p.qual.interp is Some(_) ||
            p.qual.storage is Some(CentroidIn | CentroidOut) {
            c.err("E313", "invalid parameter qualifier", p.span)
          }
          let pty = c.resolve_type(p.ty, p.array_size)
          c.check_float_precision(pty, p.qual, p.span)
          if p.name != "" {
            let writable = p.qual.storage != Some(@ast.StorageQual::Const)
            c.define_var(p.name, VarSymbol::{
              ty: pty,
              writable,
              is_global: false,
              is_uniform: false,
              span: p.span,
              constant: None,
              used: true,
            })
          }
        }
        for s in body {
          c.check_stmt(s)
        }
        c.pop_scope()
      }
      _ => ()
    }
  }
  c.check_recursion()
  // Emit unused uniform warnings (helpful for dead-uniform cleanup in WebGL2 pipelines)
  for name, sym in c.scopes[0] {
    if sym.is_uniform && !sym.used {
      c.warn(
        "W301",
        "uniform '\{name}' is declared but never referenced",
        sym.span,
      )
    }
  }
  CheckResult::{
    expression_types: c.expression_types,
    array_lengths: c.array_lengths,
    diagnostics: c.diags,
    used_globals: c.used_globals,
  }
}
