///|
fn Context::vars(
  c : Context,
  v : @ast.VarDeclData,
  out : Array[String],
  global~ : Bool = false,
) -> Unit {
  for d in v.vars {
    let ty = c.decl_ty(v.ty, d.array_size)
    if global && v.qual.storage != Some(Const) {
      c.private_var(d.name, ty)
      if d.init is Some(e) {
        let value = c.expr(e, c.initializers)
        c.initializers.push("\{ident(d.name)} = \{value};")
      }
      continue
    }
    let init = match d.init {
      Some(e) => " = " + c.expr(e, out)
      None => ""
    }
    c.pointers.remove(d.name)
    let kw = if v.qual.storage is Some(Const) { "const" } else { "var" }
    out.push("\{kw} \{ident(d.name)}: \{wt(ty)}\{init};")
  }
}

///|
fn Context::effect(c : Context, e : @ast.Expr, out : Array[String]) -> Unit {
  let value = c.expr(e, out)
  if value != "" &&
    !(e
    is (Assign(_, _, _, _)
    | PostInc(_, _)
    | PostDec(_, _)
    | Unary(PreInc | PreDec, _, _))) {
    out.push("_ = \{value};")
  }
}

///|
fn Context::stmt(c : Context, s : @ast.Stmt, out : Array[String]) -> Unit {
  let outer = c.divergent
  let saved = if !c.pointers.is_empty() && !(s is VarDecl(_)) {
    Some(c.pointers.copy())
  } else {
    None
  }
  match s {
    Empty(_) => ()
    VarDecl(v) => c.vars(v, out)
    Expr(e, _) => c.effect(e, out)
    Return(Some(e), _) => {
      let v = c.expr(e, out)
      out.push("return \{v};")
    }
    Return(None, _) => out.push("return;")
    Continue(_) => out.push("continue;")
    Discard(_) => out.push("discard;")
    Break(_) => out.push("break;")
    Block(ss, _) => {
      out.push("{")
      for item in ss {
        c.stmt(item, out)
      }
      out.push("}")
    }
    If(condition, a, b, _) => {
      let pred = c.expr(condition, out)
      c.divergent = true
      out.push("if (\{pred}) {")
      c.stmt(a, out)
      out.push("}")
      if b is Some(alt) {
        out.push("else {")
        c.stmt(alt, out)
        out.push("}")
      }
    }
    For(init, condition, step, body, _) => {
      out.push("{")
      match init {
        Empty => ()
        VarDecl(v) => c.vars(v, out)
        Expr(e) => c.effect(e, out)
      }
      c.divergent = outer ||
        exits_early(body) ||
        !(condition is Some(Binary(_, _, IntLit(_, _), _)))
      out.push("loop {")
      if condition is Some(e) {
        let pred = c.expr(e, out)
        out.push("if (!(\{pred})) { break; }")
      }
      c.stmt(body, out)
      if step is Some(e) {
        out.push("continuing {")
        c.effect(e, out)
        out.push("}")
      }
      out.push("} }")
    }
    While(e, body, _) => {
      c.divergent = true
      out.push("loop {")
      let pred = c.expr(e, out)
      out.push("if (!(\{pred})) { break; }")
      c.stmt(body, out)
      out.push("}")
    }
    DoWhile(body, e, _) => {
      c.divergent = true
      out.push("loop {")
      c.stmt(body, out)
      out.push("continuing {")
      let pred = c.expr(e, out)
      out.push("break if !(\{pred}); } }")
    }
    Switch(e, arms, _) => {
      let pred = c.expr(e, out)
      c.divergent = true
      out.push("switch (\{pred}) {")
      let mut has_default = false
      for i, arm in arms {
        let label = match arm.label {
          Case(v, _) => "case " + c.expr(v, out)
          Default(_) => {
            has_default = true
            "default"
          }
        }
        out.push(label + ": {")
        // Emit each reachable fallthrough suffix; break inside nested control still targets the switch.
        for j in i..<arms.length() {
          let mut ends = false
          for item in arms[j].stmts {
            if !(item is Break(_)) {
              c.stmt(item, out)
            }
            if item is (Break(_) | Return(_, _) | Continue(_) | Discard(_)) {
              ends = true
              break
            }
          }
          if ends {
            break
          }
        }
        out.push("}")
      }
      if !has_default {
        out.push("default: {}")
      }
      out.push("}")
    }
  }
  if saved is Some(scope) {
    c.pointers = scope
  }
  c.divergent = outer || exits_early(s)
}

///|
fn Context::function_body(
  c : Context,
  n : String,
  ret : @ast.TypeSpec,
  params : Array[@ast.ParamDecl],
  body : Array[@ast.Stmt],
  divergent~ : Bool = false,
) -> Unit {
  let ts = params.map(p => c.decl_ty(p.ty, p.array_size))
  let key = (if divergent { "div_" } else { "" }) + sig(n, ts)
  let args = []
  let lines = []
  c.divergent = divergent
  c.pointers.clear()
  for i, p in params {
    let name = if p.name == "" { c.fresh() } else { p.name }
    let ty = wt(ts[i])
    if ts[i].is_sampler() {
      let (tex, samp) = sampler_type(ts[i])
      args.push("\{ident(name)}: \{tex}")
      args.push("s_\{ident(name)}: \{samp}")
    } else if p.qual.storage is Some(Out | Inout) {
      c.pointers[name] = true
      args.push("arg_\{name}: ptr<function, \{ty}>")
    } else {
      args.push("arg_\{name}: \{ty}")
      lines.push("var \{ident(name)} = arg_\{name};")
    }
  }
  for s in body {
    c.stmt(s, lines)
  }
  let result = if ret.name == "void" {
    ""
  } else {
    " -> " + wt(c.decl_ty(ret, None))
  }
  c.defs.push(
    "fn \{key}(\{args.join(", ")})\{result} {\n\{lines.join("\n")}\n}",
  )
}

///|
fn exits_early(s : @ast.Stmt) -> Bool {
  match s {
    Break(_) | Continue(_) | Return(_, _) | Discard(_) => true
    Block(ss, _) => ss.any(exits_early)
    If(_, a, b, _) => exits_early(a) || (b is Some(alt) && exits_early(alt))
    _ => false
  }
}
