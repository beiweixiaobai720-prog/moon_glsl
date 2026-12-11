///|
fn swizzle(n : String) -> String {
  n
  .replace_all(old="s", new="x")
  .replace_all(old="t", new="y")
  .replace_all(old="p", new="z")
  .replace_all(old="q", new="w")
}

///|
fn Context::write_value(
  c : Context,
  lhs : @ast.Expr,
  target : String,
  value : String,
  pre : Array[String],
) -> Unit {
  if lhs is Paren(inner, _) {
    c.write_value(inner, target, value, pre)
    return
  }
  if lhs is Field(base, f, _) && c.ty(base) is Vec(_, _) && f.length() > 1 {
    let tmp = c.fresh()
    pre.push("let \{tmp} = \{value};")
    let path = target[:target.length() - f.length()].to_owned()
    for i, ch in swizzle(f).to_array() {
      pre.push("\{path}\{ch} = \{tmp}[\{i}];")
    }
  } else {
    pre.push("\{target} = \{value};")
  }
}

///|
fn Context::expr(c : Context, e : @ast.Expr, pre : Array[String]) -> String {
  match e {
    IntLit(v, _) => "\{v}i"
    UintLit(v, _) => "\{v.reinterpret_as_uint()}u"
    BoolLit(v, _) => v.to_string()
    FloatLit(raw, _) => {
      let mut s = raw.to_lower().replace_all(old="f", new="")
      if s.has_prefix(".") {
        s = "0" + s
      }
      if s.has_suffix(".") {
        s = s + "0"
      }
      s = s.replace_all(old=".e", new=".0e")
      s + "f"
    }
    Ident(n, _) => {
      if n.has_prefix("gl_") {
        c.builtin_uses[n] = true
      }
      if c.pointers.contains(n) {
        "(*arg_\{n})"
      } else {
        ident(n)
      }
    }
    Paren(inner, _) => c.expr(inner, pre)
    Field(base, n, _) =>
      c.expr(base, pre) +
      "." +
      (if c.ty(base) is Vec(_, _) { swizzle(n) } else { ident(n) })
    Index(base, i, _) => {
      let b = c.expr(base, pre)
      let idx = c.expr(i, pre)
      "\{b}[\{idx}]"
    }
    Unary(Plus, a, _) => c.expr(a, pre)
    PostInc(a, _) | PostDec(a, _) | Unary(PreInc | PreDec, a, _) => {
      let dst = c.lvalue(a, pre)
      let save = c.fresh()
      pre.push("let \{save} = \{dst};")
      let op = if e is (PostInc(_, _) | Unary(PreInc, _, _)) {
        "+"
      } else {
        "-"
      }
      c.write_value(a, dst, "\{save} \{op} \{wt(c.ty(a))}(1)", pre)
      if e is Unary(_, _, _) {
        dst
      } else {
        save
      }
    }
    Unary(op, a, _) => "(\{op}\{c.expr(a,pre)})"
    Binary(op, a, b, _) => {
      let mut x = c.expr(a, pre)
      let tail = []
      let outer = c.divergent
      if op == LogAnd || op == LogOr {
        c.divergent = true
      }
      let y = c.expr(b, tail)
      c.divergent = outer
      if (op == LogAnd || op == LogOr) && !tail.is_empty() {
        let tmp = c.fresh()
        pre.push("var \{tmp} = \{x};")
        let cond = if op == LogAnd { tmp } else { "!" + tmp }
        pre.push("if (\{cond}) { \{tail.join("\n")} \{tmp} = \{y}; }")
        return tmp
      }
      if !tail.is_empty() {
        let tmp = c.fresh()
        pre.push("let \{tmp} = \{x};")
        x = tmp
      }
      for s in tail {
        pre.push(s)
      }
      let lt = c.ty(a)
      let rt = c.ty(b)
      if (op == Eq || op == Ne) && !(lt is (Vec(_, _) | Scalar(_))) {
        return c.error(
          e.span(),
          "aggregate equality requires memberwise comparison",
        )
      }
      arithmetic(
        if op == LogXor {
          "!="
        } else {
          Show::to_string(op)
        },
        x,
        y,
        lt,
        rt,
      )
    }
    Assign(op, a, b, _) => {
      let dst = c.lvalue(a, pre)
      let mut value = c.expr(b, pre)
      if op != Assign {
        let sign = Show::to_string(op)
        value = arithmetic(
          sign[:sign.length() - 1].to_owned(),
          dst,
          value,
          c.ty(a),
          c.ty(b),
        )
      }
      c.write_value(a, dst, value, pre)
      dst
    }
    Ternary(cond, a, b, _) => {
      let pred = c.expr(cond, pre)
      let yes = []
      let no = []
      let x = c.expr(a, yes)
      let y = c.expr(b, no)
      if yes.is_empty() && no.is_empty() && c.ty(a) is (Scalar(_) | Vec(_, _)) {
        "select(\{y}, \{x}, \{pred})"
      } else {
        let tmp = c.fresh()
        pre.push(
          "var \{tmp}: \{wt(c.ty(a))}; if (\{pred}) { \{yes.join("\n")} \{tmp}=\{x}; } else { \{no.join("\n")} \{tmp}=\{y}; }",
        )
        tmp
      }
    }
    Sequence(items, _) => {
      let mut last = ""
      for i, item in items {
        last = c.expr(item, pre)
        if i + 1 < items.length() && last != "" {
          pre.push("_ = \{last};")
        }
      }
      last
    }
    Call(n, args, _) => c.call(e, n, args, pre)
  }
}

///|
fn Context::call(
  c : Context,
  e : @ast.Expr,
  n : String,
  args : Array[@ast.Expr],
  pre : Array[String],
) -> String {
  let ts = args.map(a => c.ty(a))
  let key = sig(n, ts)
  let xs = []
  let signature = c.signatures.get(key)
  for i, a in args {
    xs.push(
      if signature is Some(params) &&
        params[i].qual.storage is Some(Out | Inout) {
        c.lvalue(a, pre)
      } else {
        c.expr(a, pre)
      },
    )
  }
  let t = c.ty(e)
  if c.signatures.get(key) is Some(params) {
    let post = []
    for i, p in params {
      if ts[i].is_sampler() {
        xs[i] = xs[i] + ", s_" + xs[i]
      } else if p.qual.storage is Some(Out | Inout) {
        let tmp = c.fresh()
        let init = if p.qual.storage is Some(Inout) {
          " = " + xs[i]
        } else {
          ""
        }
        pre.push("var \{tmp}: \{wt(ts[i])}\{init};")
        c.write_value(args[i], xs[i], tmp, post)
        xs[i] = "&" + tmp
      }
    }
    let target = if c.divergent {
      c.specialized[key] = true
      "div_" + key
    } else {
      key
    }
    let call = "\{target}(\{xs.join(", ")})"
    let result = if t == Void {
      pre.push(call + ";")
      ""
    } else {
      let tmp = c.fresh()
      pre.push("let \{tmp} = \{call};")
      tmp
    }
    for s in post {
      pre.push(s)
    }
    return result
  }
  if @types.GlslType::from_builtin_name(n) is Some(_) ||
    c.structs.contains(n) ||
    n.contains("[") {
    return construct(t, ts, xs)
  }
  if @types.resolve_builtin_call(n, ts, !c.vertex) is NotBuiltin {
    return c.error(e.span(), "missing WGSL definition for " + n)
  }
  if xs.is_empty() {
    return c.error(e.span(), "unsupported call " + n)
  }
  let x = xs[0]
  let y = xs.get(1).unwrap_or("")
  if n == "__method_length" {
    return match ts[0] {
      Array(_, k) | Vec(_, k) | Mat(k, _) => "\{k}i"
      _ => c.error(e.span(), "unknown array length")
    }
  }
  if ts[0] is Sampler(_) {
    return c.texture_call(e, n, ts[0], xs)
  }
  if n == "mod" {
    let b = if t is Vec(_, _) && ts[1] is Scalar(_) {
      "\{wt(t)}(\{y})"
    } else {
      y
    }
    return "(\{x} - \{b} * floor(\{x} / \{b}))"
  }
  if c.divergent && (n == "fwidth" || n == "dFdx" || n == "dFdy") {
    return c.error(e.span(), "derivative " + n + " needs uniform control flow")
  }
  if n == "isinf" || n == "isnan" {
    let bits = match ts[0] {
      Vec(_, d) => "vec\{d}<u32>"
      _ => "u32"
    }
    let op = if n == "isinf" { "==" } else { ">" }
    return "((bitcast<\{bits}>(\{x}) & \{bits}(0x7fffffffu)) \{op} \{bits}(0x7f800000u))"
  }
  let ops = {
    "lessThan": "<",
    "lessThanEqual": "<=",
    "greaterThan": ">",
    "greaterThanEqual": ">=",
    "equal": "==",
    "notEqual": "!=",
  }
  if ops.get(n) is Some(op) {
    return "(\{x} \{op} \{y})"
  }
  if n == "not" {
    return "(!\{x})"
  }
  if n == "inverse" && t is Mat(d, _) {
    return c.inverse(d, x)
  }
  if (n == "outerProduct" || n == "matrixCompMult") && t is Mat(d, _) {
    let cols = []
    for i in 0..<d {
      cols.push(
        if n == "outerProduct" {
          "\{x} * \{y}[\{i}]"
        } else {
          "\{x}[\{i}] * \{y}[\{i}]"
        },
      )
    }
    return "\{wt(t)}(\{cols.join(", ")})"
  }
  let target = match n {
    "atan" => if xs.length() == 2 { "atan2" } else { "atan" }
    "roundEven" => "round"
    "faceforward" => "faceForward"
    "inversesqrt" => "inverseSqrt"
    "dFdx" => "dpdx"
    "dFdy" => "dpdy"
    "floatBitsToInt"
    | "floatBitsToUint"
    | "intBitsToFloat"
    | "uintBitsToFloat" => "bitcast<\{wt(t)}>"
    "packSnorm2x16" => "pack2x16snorm"
    "packUnorm2x16" => "pack2x16unorm"
    "packHalf2x16" => "pack2x16float"
    "unpackSnorm2x16" => "unpack2x16snorm"
    "unpackUnorm2x16" => "unpack2x16unorm"
    "unpackHalf2x16" => "unpack2x16float"
    "mix" =>
      if ts.get(2) is Some(Vec(Bool, _) | Scalar(Bool)) {
        "select"
      } else {
        "mix"
      }
    _ => n
  }
  if (
      n == "clamp" ||
      n == "min" ||
      n == "max" ||
      n == "smoothstep" ||
      n == "step" ||
      n == "mix"
    ) &&
    t is Vec(_, _) {
    for i, at in ts {
      if at is Scalar(Float | Int | Uint) {
        xs[i] = "\{wt(t)}(\{xs[i]})"
      }
    }
  }
  "\{target}(\{xs.join(", ")})"
}

///|
fn Context::texture_call(
  c : Context,
  e : @ast.Expr,
  n : String,
  t : Ty,
  xs : Array[String],
) -> String {
  let tex = xs[0]
  let samp = "s_" + tex
  let arr = Show::to_string(t).contains("Array")
  let shadow = Show::to_string(t).contains("Shadow")
  let cube = Show::to_string(t).contains("Cube")
  if xs.length() < 2 ||
    (shadow && n != "textureSize" && (n != "texture" || xs.length() != 2)) ||
    (n == "textureGrad" && xs.length() != 4) ||
    (n == "textureLod" && xs.length() != 3) ||
    (n == "texture" && xs.length() > 3) ||
    (n == "texelFetch" && cube) {
    return c.error(e.span(), "unsupported texture signature for " + n)
  }
  let p = xs[1]
  if n == "textureSize" {
    let dims = "textureDimensions(\{tex}, \{p})"
    return if arr {
      "vec3<i32>(vec2<i32>(\{dims}), i32(textureNumLayers(\{tex})))"
    } else {
      "\{wt(c.ty(e))}(\{dims})"
    }
  }
  let params = [tex]
  if n != "texelFetch" {
    params.push(samp)
  }
  params.push(
    if arr || (shadow && !cube) {
      p + ".xy"
    } else if shadow {
      p + ".xyz"
    } else {
      p
    },
  )
  if arr {
    params.push(if n == "texelFetch" { p + ".z" } else { "i32(round(\{p}.z))" })
  }
  if shadow {
    params.push(p + (if cube || arr { ".w" } else { ".z" }))
  }
  for i in 2..<xs.length() {
    params.push(xs[i])
  }
  let explicit_level = c.vertex || c.divergent
  if n == "texture" && c.divergent && !c.vertex {
    c.diags.push(
      @span.Diagnostic::warning(
        "W503",
        "implicit texture derivatives in possibly nonuniform control flow use explicit LOD zero",
        e.span(),
      ),
    )
  }
  let target = match n {
    "texelFetch" => "textureLoad"
    "textureLod" => "textureSampleLevel"
    "textureGrad" => "textureSampleGrad"
    "texture" =>
      if shadow {
        if explicit_level {
          "textureSampleCompareLevel"
        } else {
          "textureSampleCompare"
        }
      } else if explicit_level {
        if xs.length() == 2 {
          params.push("0.0")
        }
        "textureSampleLevel"
      } else if xs.length() == 3 {
        "textureSampleBias"
      } else {
        "textureSample"
      }
    _ => return c.error(e.span(), "unsupported texture operation " + n)
  }
  if n != "texelFetch" &&
    (
      Show::to_string(t).has_prefix("isampler") ||
      Show::to_string(t).has_prefix("usampler")
    ) {
    return c.error(
      e.span(),
      "filtered integer texture sampling requires host sampler state",
    )
  }
  "\{target}(\{params.join(", ")})"
}

// Adjugate over column-major elements; evaluate the operand once in the helper.

///|
fn Context::inverse(c : Context, d : Int32, x : String) -> String {
  let name = "inv_\{d}"
  if !c.helpers.contains(name) {
    let columns = []
    for i in 0..<d {
      let cells = []
      for j in 0..<d {
        let minor = []
        for col in 0..<d {
          if col != j {
            for row in 0..<d {
              if row != i {
                minor.push("m[\{col}][\{row}]")
              }
            }
          }
        }
        let det = if d == 2 {
          minor[0]
        } else {
          "determinant(mat\{d-1}x\{d-1}<f32>(\{minor.join(", ")}))"
        }
        cells.push(if (i + j) % 2 == 1 { "-" + det } else { det })
      }
      columns.push("vec\{d}<f32>(\{cells.join(", ")})")
    }
    let ty = "mat\{d}x\{d}<f32>"
    c.defs.push(
      "fn \{name}(m: \{ty}) -> \{ty} { return \{ty}(\{columns.join(", ")}) * (1.0 / determinant(m)); }",
    )
    c.helpers[name] = name
  }
  "\{name}(\{x})"
}

///|
fn Context::lvalue(c : Context, e : @ast.Expr, pre : Array[String]) -> String {
  match e {
    Paren(a, _) => c.lvalue(a, pre)
    Index(a, i, _) => {
      let base = c.lvalue(a, pre)
      let idx = c.expr(i, pre)
      let tmp = c.fresh()
      pre.push("let \{tmp} = \{idx};")
      "\{base}[\{tmp}]"
    }
    Field(a, n, _) =>
      c.lvalue(a, pre) +
      "." +
      (if c.ty(a) is Vec(_, _) { swizzle(n) } else { ident(n) })
    _ => c.expr(e, pre)
  }
}
