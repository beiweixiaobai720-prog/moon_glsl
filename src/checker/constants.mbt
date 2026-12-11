///|
priv enum ConstValue {
  I(Int32)
  U(Int32)
  F(Float)
  B(Bool)
}

///|
fn ConstValue::number(self : ConstValue) -> Double {
  match self {
    I(n) => n.to_double()
    U(n) => n.reinterpret_as_uint().to_double()
    F(n) => n.to_double()
    B(b) => b.to_int().to_double()
  }
}

///|
fn Checker::fold(self : Checker, expr : @ast.Expr) -> ConstValue? {
  match expr {
    IntLit(n, _) => Some(I(n))
    UintLit(n, _) => Some(U(n))
    FloatLit(raw, _) => {
      let digits = raw.trim_end(chars="fF")
      let n = @string.parse_double(digits) catch { _ => return None }
      Some(F(Float::from_double(n)))
    }
    BoolLit(b, _) => Some(B(b))
    Ident(name, _) =>
      match self.lookup_var(name) {
        Some(v) => v.constant
        None => None
      }
    Paren(e, _) => self.fold(e)
    Unary(op, e, _) =>
      match (op, self.fold(e)) {
        (Plus, Some(v)) => Some(v)
        (Neg, Some(I(n))) => Some(I(-n))
        (Neg, Some(U(n))) => Some(U(-n))
        (Neg, Some(F(n))) => Some(F(-n))
        (BitNot, Some(I(n))) => Some(I(n.lnot()))
        (BitNot, Some(U(n))) => Some(U(n.lnot()))
        (Not, Some(B(b))) => Some(B(!b))
        _ => None
      }
    Binary(op, lhs, rhs, _) => {
      guard self.fold(lhs) is Some(a) else { return None }
      guard self.fold(rhs) is Some(b) else { return None }
      if (op == Div || op == Mod) && b.number() == 0 {
        self.err(
          "E312",
          "division or remainder by zero in constant expression",
          rhs.span(),
        )
        return None
      }
      match op {
        Eq => Some(B(a.number() == b.number()))
        Ne => Some(B(a.number() != b.number()))
        Lt => Some(B(a.number() < b.number()))
        Le => Some(B(a.number() <= b.number()))
        Gt => Some(B(a.number() > b.number()))
        Ge => Some(B(a.number() >= b.number()))
        _ =>
          match (a, b) {
            (I(x) | U(x), I(y) | U(y)) => {
              let bits = match op {
                Add => x + y
                Sub => x - y
                Mul => x * y
                Div =>
                  if a is U(_) {
                    (x.reinterpret_as_uint() / y.reinterpret_as_uint()).reinterpret_as_int()
                  } else {
                    (x.to_int64() / y.to_int64()).to_int()
                  }
                Mod =>
                  if a is U(_) {
                    (x.reinterpret_as_uint() % y.reinterpret_as_uint()).reinterpret_as_int()
                  } else {
                    (x.to_int64() % y.to_int64()).to_int()
                  }
                Shl => x << y
                Shr =>
                  if a is U(_) {
                    (x.reinterpret_as_uint() >> y).reinterpret_as_int()
                  } else {
                    x >> y
                  }
                BitAnd => x & y
                BitOr => x | y
                BitXor => x ^ y
                _ => return None
              }
              if a is U(_) {
                Some(U(bits))
              } else {
                Some(I(bits))
              }
            }
            (F(x), F(y)) =>
              match op {
                Add => Some(F(x + y))
                Sub => Some(F(x - y))
                Mul => Some(F(x * y))
                Div => Some(F(x / y))
                _ => None
              }
            (B(x), B(y)) =>
              match op {
                LogAnd => Some(B(x && y))
                LogOr => Some(B(x || y))
                LogXor => Some(B(x != y))
                _ => None
              }
            _ => None
          }
      }
    }
    Ternary(cond, yes, no, _) =>
      match (self.fold(cond), self.fold(yes), self.fold(no)) {
        (Some(B(b)), Some(x), Some(y)) => if b { Some(x) } else { Some(y) }
        _ => None
      }
    Call("__method_length", [arg], _) =>
      match self.check_expr(arg) {
        Array(_, n) => Some(I(n))
        _ => None
      }
    Call(name, [arg], _) => {
      guard self.fold(arg) is Some(v) else { return None }
      match name {
        "int" => Some(I(v.number().to_int64().to_int()))
        "uint" => Some(U(v.number().to_int64().to_int()))
        "bool" => Some(B(v.number() != 0))
        "float" => Some(F(Float::from_double(v.number())))
        _ => None
      }
    }
    _ => None
  }
}

///|
fn Checker::array_length(self : Checker, expr : @ast.Expr) -> Int32 {
  let ty = self.check_expr(expr)
  let n = match self.fold(expr) {
    Some(I(n)) | Some(U(n)) if ty.is_integer_scalar() => n
    _ => {
      self.err("E312", "array size must be a constant integer", expr.span())
      return 0
    }
  }
  if n <= 0 {
    self.err(
      "E312",
      "array size must be positive and representable",
      expr.span(),
    )
    return 0
  }
  self.array_lengths.set(expr.span().start.offset, n)
  n
}
