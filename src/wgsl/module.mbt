///|
priv struct Interface {
  fields : Array[String]
  values : Array[String]
  occupied : Map[Int32, Bool]
}

///|
fn Interface::new() -> Interface {
  { fields: [], values: [], occupied: Map([]), }
}

///|
fn Interface::location(io : Interface, explicit : Int32?) -> Int32 {
  if explicit is Some(n) {
    return n
  }
  let mut n = 0
  while io.occupied.contains(n) {
    n += 1
  }
  io.occupied[n] = true
  n
}

///|
fn Context::private_var(c : Context, n : String, t : Ty) -> Unit {
  c.defs.push("var<private> \{ident(n)}: \{wt(t)};")
}

///|
fn Context::varying(
  c : Context,
  io : Interface,
  v : @ast.VarDeclData,
  d : @ast.VarDeclarator,
  input : Bool,
  index : Int32,
) -> Unit {
  let t = c.decl_ty(v.ty, d.array_size)
  if !(t is (Scalar(Float | Uint | Int) | Vec(Float | Uint | Int, _))) {
    ignore(
      c.error(
        d.span,
        "aggregate or boolean stage interface requires decomposition",
      ),
    )
    return
  }
  let loc = io.location(v.qual.layout_int("location").map(n => n + index))
  let mut attr = "@location(\{loc})"
  if c.vertex != input {
    if v.qual.interp is Some(Flat) || t.is_int_gen() || t.is_uint_gen() {
      attr += " @interpolate(flat)"
    } else if v.qual.storage is Some(CentroidIn | CentroidOut) {
      attr += " @interpolate(perspective, centroid)"
    }
  }
  let name = ident(d.name)
  io.fields.push("\{attr} \{name}: \{wt(t)},")
  if input {
    c.setup.push("\{name}=input.\{name};")
  } else {
    io.values.push(name)
  }
  c.private_var(d.name, t)
}

///|
fn Context::builtin(
  c : Context,
  io : Interface,
  n : String,
  attr : String,
  t : Ty,
  input : Bool,
) -> Unit {
  let name = ident(n)
  let index = n == "gl_VertexID" || n == "gl_InstanceID"
  let field_ty = if index { "u32" } else { wt(t) }
  io.fields.push("\{attr} \{name}: \{field_ty},")
  c.private_var(n, t)
  if input {
    let value = "input." + name
    c.setup.push(
      name + " = " + (if index { "i32(" + value + ")" } else { value }) + ";",
    )
  } else {
    io.values.push(name)
  }
}

///|
pub fn transpile_checked(
  unit : @ast.TranslationUnit,
  stage : @checker.Stage,
  checked : @checker.CheckResult,
) -> WgslOutput {
  if checked.diagnostics.any(d => d.severity == Error) {
    return {
      code: "",
      entry_point: "",
      bindings: [],
      diagnostics: checked.diagnostics,
    }
  }
  let vertex = stage == Vertex
  let c : Context = {
    checked,
    vertex,
    structs: Map([]),
    specialized: Map([]),
    signatures: Map([]),
    initializers: [],
    defs: [],
    helpers: Map([]),
    diags: [],
    bindings: [],
    setup: [],
    builtin_uses: Map([]),
    pointers: Map([]),
    divergent: false,
    serial: 0,
  }
  let ins = Interface::new()
  let outs = Interface::new()
  let plain = []
  let mut invariant = false
  for decl in unit.decls {
    match decl {
      StructDecl(n, fields, _) | InterfaceBlock(_, n, fields, _, _, _) => {
        let fs = fields.map(f => (f.name, c.decl_ty(f.ty, f.array_size)))
        c.structs[n] = fs
        c.defs.push(
          "struct \{ident(n)} {\n\{fs.map(f=>ident(f.0)+": "+wt(f.1)+",").join("\n")}\n}",
        )
      }
      FuncDef(_, n, params, _, _) =>
        c.signatures[sig(n, params.map(p => c.decl_ty(p.ty, p.array_size)))] = params
      Invariant("gl_Position", _) => invariant = true
      Invariant(_, sp) =>
        c.diags.push(
          @span.Diagnostic::warning(
            "W504", "WGSL supports invariant only on builtin(position)", sp,
          ),
        )
      VarDecl(v) =>
        for i, d in v.vars {
          let ty = c.decl_ty(v.ty, d.array_size)
          if v.qual.invariant {
            c.diags.push(
              @span.Diagnostic::warning(
                "W504",
                "WGSL supports invariant only on builtin(position)",
                d.span,
              ),
            )
          }
          if v.qual.storage is Some(Uniform) && ty is Array(Sampler(_), _) {
            ignore(
              c.error(
                d.span,
                "sampler arrays require a host binding-array strategy",
              ),
            )
          } else if v.qual.storage is Some(Uniform) && !ty.is_sampler() {
            plain.push((d.name, ty))
          }
          if v.qual.layout_int("location") is Some(loc) {
            let io = if v.qual.storage is Some(In | CentroidIn) {
              ins
            } else {
              outs
            }
            io.occupied[loc + i] = true
          }
        }
      _ => ()
    }
  }
  if !plain.is_empty() {
    let fields = []
    for (n, t) in plain {
      fields.push("\{ident(n)}: \{c.physical(t)},")
      c.private_var(n, t)
      c.unpack(t, ident(n), "_u." + ident(n))
    }
    c.defs.push("struct _GlslUniforms {\n\{fields.join("\n")}\n}")
    c.bind("_u", "uniform", "_GlslUniforms")
  }
  for decl in unit.decls {
    match decl {
      LayoutDefault(q, sp) =>
        if q.has_layout_flag("row_major") {
          ignore(c.error(sp, "row-major uniform storage is unsupported"))
        }
      InterfaceBlock(q, n, fields, inst, dim, sp) => {
        if q.has_layout_flag("row_major") ||
          fields.any(f => f.qual.has_layout_flag("row_major")) {
          ignore(c.error(sp, "row-major uniform storage is unsupported"))
          continue
        }
        if dim is Some(_) {
          ignore(
            c.error(sp, "arrays of uniform blocks require separate bindings"),
          )
          continue
        }
        let block = "ubo_" + n
        c.bind(block, "uniform", c.physical(Struct(n)))
        match inst {
          Some(v) => {
            c.private_var(v, Struct(n))
            c.unpack(Struct(n), ident(v), block)
          }
          None =>
            for f in fields {
              let t = c.decl_ty(f.ty, f.array_size)
              c.private_var(f.name, t)
              c.unpack(t, ident(f.name), block + "." + ident(f.name))
            }
        }
      }
      VarDecl(v) =>
        match v.qual.storage {
          Some(Uniform) =>
            for d in v.vars {
              let ty = c.decl_ty(v.ty, d.array_size)
              if ty.is_sampler() {
                let (texture, sampler) = sampler_type(ty)
                c.bind(ident(d.name), "texture", texture)
                c.bind("s_" + ident(d.name), "sampler", sampler)
              }
            }
          Some(In | CentroidIn) =>
            for i, d in v.vars {
              c.varying(ins, v, d, true, i)
            }
          Some(Out | CentroidOut) =>
            for i, d in v.vars {
              c.varying(outs, v, d, false, i)
            }
          _ => c.vars(v, c.defs, global=true)
        }
      FuncDef(ret, n, params, body, _) => c.function_body(n, ret, params, body)
      _ => ()
    }
  }
  let emitted : Map[String, Bool] = Map([])
  while emitted.length() < c.specialized.length() {
    for decl in unit.decls {
      if decl is FuncDef(ret, n, ps, body, _) {
        let key = sig(n, ps.map(p => c.decl_ty(p.ty, p.array_size)))
        if c.specialized.contains(key) && !emitted.contains(key) {
          emitted[key] = true
          c.function_body(n, ret, ps, body, divergent=true)
        }
      }
    }
  }
  if !c.signatures.contains("fn_main") {
    ignore(c.error(@span.Span::dummy(), "shader needs a main definition"))
  }
  if vertex {
    c.builtin(
      outs,
      "gl_Position",
      (if invariant { "@invariant " } else { "" }) + "@builtin(position)",
      Vec(Float, 4),
      false,
    )
    for
      (n, b) in [
        ("gl_VertexID", "vertex_index"),
        ("gl_InstanceID", "instance_index"),
      ] {
      if c.builtin_uses.contains(n) {
        c.builtin(ins, n, "@builtin(" + b + ")", Scalar(Int), true)
      }
    }
    if c.builtin_uses.contains("gl_PointSize") {
      c.private_var("gl_PointSize", Scalar(Float))
      c.diags.push(
        @span.Diagnostic::warning(
          "W501",
          "WebGPU point size is fixed; point sizes above one require expanded geometry",
          @span.Span::dummy(),
        ),
      )
    }
  } else {
    if c.builtin_uses.contains("gl_FragDepth") {
      c.builtin(
        outs,
        "gl_FragDepth",
        "@builtin(frag_depth)",
        Scalar(Float),
        false,
      )
    }
    if c.builtin_uses.contains("gl_FragCoord") {
      c.builtin(ins, "gl_FragCoord", "@builtin(position)", Vec(Float, 4), true)
    }
    if c.builtin_uses.contains("gl_FrontFacing") {
      c.builtin(
        ins,
        "gl_FrontFacing",
        "@builtin(front_facing)",
        Scalar(Bool),
        true,
      )
    }
    if c.builtin_uses.contains("gl_PointCoord") {
      let loc = ins.location(None)
      c.builtin(ins, "gl_PointCoord", "@location(\{loc})", Vec(Float, 2), true)
      c.diags.push(
        @span.Diagnostic::warning(
          "W502",
          "provide sprite coordinates at location \{loc} from expanded point geometry",
          @span.Span::dummy(),
        ),
      )
    }
  }
  let prefix = if vertex { "Vertex" } else { "Fragment" }
  let entry = if vertex { "vs_main" } else { "fs_main" }
  let stage_attr = if vertex { "@vertex" } else { "@fragment" }
  let param = if ins.fields.is_empty() {
    ""
  } else {
    c.defs.push("struct \{prefix}Input {\n\{ins.fields.join("\n")}\n}")
    "input: " + prefix + "Input"
  }
  let ret = if outs.fields.is_empty() {
    ""
  } else {
    c.defs.push("struct \{prefix}Output {\n\{outs.fields.join("\n")}\n}")
    " -> " + prefix + "Output"
  }
  for line in c.initializers {
    c.setup.push(line)
  }
  c.setup.push("fn_main();")
  if ret != "" {
    c.setup.push("return \{prefix}Output(\{outs.values.join(", ")});")
  }
  c.defs.push(
    "\{stage_attr} fn \{entry}(\{param})\{ret} {\n\{c.setup.join("\n")}\n}",
  )
  {
    code: if c.diags.any(d => d.severity == Error) {
      ""
    } else {
      c.defs.join("\n\n")
    },
    entry_point: entry,
    bindings: c.bindings,
    diagnostics: c.diags,
  }
}

///|
/// Use resolved constant dimensions with an AST, or call transpile_checked to reuse all checker data.
pub fn transpile(
  unit : @ast.TranslationUnit,
  stage : @checker.Stage,
  array_lengths : Map[Int32, Int32],
) -> WgslOutput {
  let checked = @checker.check(unit, stage)
  transpile_checked(unit, stage, { ..checked, array_lengths, })
}
