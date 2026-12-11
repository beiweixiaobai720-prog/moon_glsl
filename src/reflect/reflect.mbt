///|
/// Reflected shader stage input or output variable (`in` / `out`).
#derive(Eq, Debug)
pub(all) struct InterfaceVar {
  used : Bool
  name : String
  ty : @types.GlslType
  centroid : Bool
  invariant : Bool
  location : Int32?
  interp : @ast.InterpQual?
  span : @span.Span
}

///|
/// Reflected standalone `uniform` variable or sampler.
#derive(Eq, Debug)
pub(all) struct UniformInfo {
  name : String
  ty : @types.GlslType
  precision : @ast.PrecisionQual?
  is_sampler : Bool
  used : Bool
  span : @span.Span
}

///|
/// Reflected uniform interface block with computed OpenGL ES 3.00 `std140` byte layout.
#derive(Eq, Debug)
pub(all) struct UniformBlockInfo {
  block_name : String
  instance_name : String?
  packing : String
  members : Array[@types.Std140Member]
  total_bytes : Int32
  span : @span.Span
}

///|
/// Reflected user-defined function metadata and call graph edges.
#derive(Eq, Debug)
pub(all) struct FunctionInfo {
  name : String
  return_type : @types.GlslType
  param_types : Array[@types.GlslType]
  calls : Array[String]
  reachable_from_main : Bool
}

///|
/// Complete static reflection summary for a GLSL ES 3.00 shader.
#derive(Eq, Debug)
pub(all) struct Reflection {
  structs : Map[String, Array[(String, @types.GlslType)]]
  inputs : Array[InterfaceVar]
  outputs : Array[InterfaceVar]
  uniforms : Array[UniformInfo]
  uniform_blocks : Array[UniformBlockInfo]
  functions : Array[FunctionInfo]
}

///|
/// Verified vertex-output to fragment-input varying link.
#derive(Eq, Debug)
pub(all) struct LinkedVarying {
  name : String
  ty : @types.GlslType
  interp : @ast.InterpQual?
}

///|
/// Result of statically linking a vertex shader reflection against a fragment shader reflection.
#derive(Eq, Debug)
pub(all) struct LinkResult {
  varyings : Array[LinkedVarying]
  diagnostics : Array[@span.Diagnostic]
}

///|
fn resolve_ref_type(
  lengths : Map[Int32, Int32],
  spec : @ast.TypeSpec,
  decl_arr : @ast.Expr?,
) -> @types.GlslType {
  let base = match @types.GlslType::from_builtin_name(spec.name) {
    Some(t) => t
    None => @types.GlslType::Struct(spec.name)
  }
  let s1 = match spec.array_size {
    Some(e) =>
      @types.GlslType::Array(
        base,
        lengths.get(e.span().start.offset).unwrap_or(0),
      )
    None => base
  }
  match decl_arr {
    Some(e) =>
      @types.GlslType::Array(
        s1,
        lengths.get(e.span().start.offset).unwrap_or(0),
      )
    None => s1
  }
}

///|
fn collect_expr_calls(expr : @ast.Expr, out : Array[String]) -> Unit {
  match expr {
    @ast.Expr::Call(name, args, _) => {
      if !out.contains(name) {
        out.push(name)
      }
      for a in args {
        collect_expr_calls(a, out)
      }
    }
    @ast.Expr::Unary(_, e, _)
    | @ast.Expr::PostInc(e, _)
    | @ast.Expr::PostDec(e, _)
    | @ast.Expr::Field(e, _, _)
    | @ast.Expr::Paren(e, _) => collect_expr_calls(e, out)
    @ast.Expr::Binary(_, a, b, _)
    | @ast.Expr::Assign(_, a, b, _)
    | @ast.Expr::Index(a, b, _) => {
      collect_expr_calls(a, out)
      collect_expr_calls(b, out)
    }
    @ast.Expr::Ternary(a, b, c, _) => {
      collect_expr_calls(a, out)
      collect_expr_calls(b, out)
      collect_expr_calls(c, out)
    }
    @ast.Expr::Sequence(items, _) =>
      for item in items {
        collect_expr_calls(item, out)
      }
    _ => ()
  }
}

///|
fn collect_stmt_calls(stmt : @ast.Stmt, out : Array[String]) -> Unit {
  match stmt {
    @ast.Stmt::Block(stmts, _) =>
      for s in stmts {
        collect_stmt_calls(s, out)
      }
    @ast.Stmt::VarDecl(vd) =>
      for v in vd.vars {
        match v.init {
          Some(e) => collect_expr_calls(e, out)
          None => ()
        }
      }
    @ast.Stmt::Expr(e, _) => collect_expr_calls(e, out)
    @ast.Stmt::If(c, t, f, _) => {
      collect_expr_calls(c, out)
      collect_stmt_calls(t, out)
      match f {
        Some(es) => collect_stmt_calls(es, out)
        None => ()
      }
    }
    @ast.Stmt::For(init, cond, step, body, _) => {
      match init {
        @ast.ForInit::VarDecl(vd) =>
          for v in vd.vars {
            match v.init {
              Some(e) => collect_expr_calls(e, out)
              None => ()
            }
          }
        @ast.ForInit::Expr(e) => collect_expr_calls(e, out)
        @ast.ForInit::Empty => ()
      }
      match cond {
        Some(e) => collect_expr_calls(e, out)
        None => ()
      }
      match step {
        Some(e) => collect_expr_calls(e, out)
        None => ()
      }
      collect_stmt_calls(body, out)
    }
    @ast.Stmt::While(c, b, _) | @ast.Stmt::DoWhile(b, c, _) => {
      collect_expr_calls(c, out)
      collect_stmt_calls(b, out)
    }
    @ast.Stmt::Switch(s, arms, _) => {
      collect_expr_calls(s, out)
      for arm in arms {
        for st in arm.stmts {
          collect_stmt_calls(st, out)
        }
      }
    }
    @ast.Stmt::Return(val, _) =>
      match val {
        Some(e) => collect_expr_calls(e, out)
        None => ()
      }
    _ => ()
  }
}

///|
/// Extract static shader reflection, `std140` UBO layouts, and call-graph reachability.
pub fn reflect(
  unit : @ast.TranslationUnit,
  array_lengths? : Map[Int32, Int32],
  used_globals? : Map[String, Bool],
) -> Reflection {
  let (lengths, used_globals) = match (array_lengths, used_globals) {
    (Some(l), Some(u)) => (l, u)
    _ => {
      let c = @checker.check(unit, Vertex)
      (
        array_lengths.unwrap_or(c.array_lengths),
        used_globals.unwrap_or(c.used_globals),
      )
    }
  }
  let inputs : Array[InterfaceVar] = []
  let outputs : Array[InterfaceVar] = []
  let uniforms : Array[UniformInfo] = []
  let uniform_blocks : Array[UniformBlockInfo] = []
  let structs : Map[String, Array[(String, @types.GlslType)]] = Map([])
  let user_fn_names : Map[String, Bool] = Map([])
  let raw_funcs : Array[
    (String, @types.GlslType, Array[@types.GlslType], Array[String]),
  ] = []
  let invariants : Map[String, Bool] = Map([])
  // Collect structs and user function names first
  for decl in unit.decls {
    match decl {
      @ast.Decl::Invariant(name, _) => invariants.set(name, true)
      @ast.Decl::StructDecl(sname, fields, _) => {
        let flist : Array[(String, @types.GlslType)] = []
        for f in fields {
          flist.push((f.name, resolve_ref_type(lengths, f.ty, f.array_size)))
        }
        structs.set(sname, flist)
      }
      @ast.Decl::FuncDef(_, fname, _, _, _) => user_fn_names.set(fname, true)
      _ => ()
    }
  }
  for decl in unit.decls {
    match decl {
      @ast.Decl::VarDecl(vd) =>
        match vd.qual.storage {
          Some(@ast.StorageQual::In) | Some(@ast.StorageQual::CentroidIn) =>
            for v in vd.vars {
              inputs.push(InterfaceVar::{
                name: v.name,
                ty: resolve_ref_type(lengths, vd.ty, v.array_size),
                used: used_globals.contains(v.name),
                centroid: vd.qual.storage is Some(CentroidIn | CentroidOut),
                invariant: vd.qual.invariant || invariants.contains(v.name),
                location: vd.qual.layout_int("location"),
                interp: vd.qual.interp,
                span: v.span,
              })
            }
          Some(@ast.StorageQual::Out) | Some(@ast.StorageQual::CentroidOut) =>
            for v in vd.vars {
              outputs.push(InterfaceVar::{
                name: v.name,
                ty: resolve_ref_type(lengths, vd.ty, v.array_size),
                used: used_globals.contains(v.name),
                centroid: vd.qual.storage is Some(CentroidIn | CentroidOut),
                invariant: vd.qual.invariant || invariants.contains(v.name),
                location: vd.qual.layout_int("location"),
                interp: vd.qual.interp,
                span: v.span,
              })
            }
          Some(@ast.StorageQual::Uniform) =>
            for v in vd.vars {
              let ty = resolve_ref_type(lengths, vd.ty, v.array_size)
              uniforms.push(UniformInfo::{
                name: v.name,
                ty,
                precision: vd.qual.precision,
                is_sampler: ty.is_sampler(),
                used: used_globals.contains(v.name),
                span: v.span,
              })
            }
          _ => ()
        }
      @ast.Decl::InterfaceBlock(qual, bname, fields, inst, _, span) =>
        if qual.storage == Some(@ast.StorageQual::Uniform) {
          let packing = if qual.has_layout_flag("std140") {
            "std140"
          } else if qual.has_layout_flag("packed") {
            "packed"
          } else {
            "shared"
          }
          let pairs : Array[(String, @types.GlslType)] = []
          for f in fields {
            pairs.push((f.name, resolve_ref_type(lengths, f.ty, f.array_size)))
          }
          let blk = @types.std140_block_layout(pairs, structs)
          uniform_blocks.push(UniformBlockInfo::{
            block_name: bname,
            instance_name: inst,
            packing,
            members: blk.members,
            total_bytes: blk.total_size,
            span,
          })
        }
      @ast.Decl::FuncDef(ret_spec, fname, params, body, _) => {
        let ret = resolve_ref_type(lengths, ret_spec, None)
        let ptys = params.map(fn(p) {
          resolve_ref_type(lengths, p.ty, p.array_size)
        })
        let all_calls : Array[String] = []
        for s in body {
          collect_stmt_calls(s, all_calls)
        }
        let user_calls : Array[String] = []
        for c in all_calls {
          if user_fn_names.contains(c) {
            user_calls.push(c)
          }
        }
        raw_funcs.push((fname, ret, ptys, user_calls))
      }
      _ => ()
    }
  }
  for decl in unit.decls {
    if decl is @ast.Decl::Invariant(name, span) {
      let builtin = match @types.lookup_stage_builtin(name, false) {
        Some(v) => Some(v)
        None => @types.lookup_stage_builtin(name, true)
      }
      if builtin is Some(v) && v.writable && !outputs.any(o => o.name == name) {
        outputs.push({
          name,
          ty: v.ty,
          used: true,
          centroid: false,
          invariant: true,
          location: None,
          interp: None,
          span,
        })
      }
    }
  }
  // BFS reachability from `main`
  let call_map : Map[String, Array[String]] = Map([])
  for rf in raw_funcs {
    call_map.set(rf.0, rf.3)
  }
  let reachable : Map[String, Bool] = Map([])
  if user_fn_names.contains("main") {
    let queue : Array[String] = ["main"]
    reachable.set("main", true)
    let mut head = 0
    while head < queue.length() {
      let cur = queue[head]
      head = head + 1
      match call_map.get(cur) {
        Some(callees) =>
          for callee in callees {
            if !reachable.contains(callee) {
              reachable.set(callee, true)
              queue.push(callee)
            }
          }
        None => ()
      }
    }
  }
  let functions : Array[FunctionInfo] = []
  for rf in raw_funcs {
    functions.push(FunctionInfo::{
      name: rf.0,
      return_type: rf.1,
      param_types: rf.2,
      calls: rf.3,
      reachable_from_main: reachable.contains(rf.0),
    })
  }
  Reflection::{ structs, inputs, outputs, uniforms, uniform_blocks, functions, }
}

///|
fn is_integer_varying_type(ty : @types.GlslType) -> Bool {
  match ty {
    @types.GlslType::Scalar(@types.ScalarKind::Int)
    | @types.GlslType::Scalar(@types.ScalarKind::Uint)
    | @types.GlslType::Vec(@types.ScalarKind::Int, _)
    | @types.GlslType::Vec(@types.ScalarKind::Uint, _) => true
    _ => false
  }
}

///|
fn matching_fields(
  ty : @types.GlslType,
  vertex : Reflection,
  fragment : Reflection,
  visited : Map[String, Bool],
) -> Bool {
  match ty {
    Array(elem, _) => matching_fields(elem, vertex, fragment, visited)
    Struct(name) => {
      if visited.contains(name) {
        return true
      }
      visited.set(name, true)
      match (vertex.structs.get(name), fragment.structs.get(name)) {
        (Some(a), Some(b)) =>
          a == b && a.all(f => matching_fields(f.1, vertex, fragment, visited))
        _ => false
      }
    }
    _ => true
  }
}

///|
/// Offline Vertex-to-Fragment stage interface linker per GLSL ES 3.00 §4.3.4 / §7.4.1.
pub fn link_stages(vertex : Reflection, fragment : Reflection) -> LinkResult {
  let varyings : Array[LinkedVarying] = []
  let diags : Array[@span.Diagnostic] = []
  let v_outs : Map[String, InterfaceVar] = Map([])
  let v_consumed : Map[String, Bool] = Map([])
  for vo in vertex.outputs {
    v_outs.set(vo.name, vo)
  }
  for fi in fragment.inputs {
    if is_integer_varying_type(fi.ty) &&
      fi.interp != Some(@ast.InterpQual::Flat) {
      diags.push(
        @span.Diagnostic::error(
          "E403",
          "integer fragment input '\{fi.name}' of type '\{fi.ty}' must be qualified with 'flat'",
          fi.span,
        ),
      )
    }
    if !fi.used {
      continue
    }
    match v_outs.get(fi.name) {
      None =>
        diags.push(
          @span.Diagnostic::error(
            "E401",
            "fragment input '\{fi.name}' has no matching output in vertex shader",
            fi.span,
          ),
        )
      Some(vo) => {
        v_consumed.set(vo.name, true)
        if vo.ty != fi.ty || !matching_fields(vo.ty, vertex, fragment, Map([])) {
          diags.push(
            @span.Diagnostic::error(
              "E402",
              "varying '\{fi.name}' type mismatch: vertex outputs '\{vo.ty}', fragment expects '\{fi.ty}'",
              fi.span,
            ),
          )
        } else {
          // In ESSL 3.00 ANGLE matches flat/smooth. Centroid is independent
          // across stages, and invariant is an output-only guarantee.
          let v_flat = vo.interp == Some(@ast.InterpQual::Flat)
          let f_flat = fi.interp == Some(@ast.InterpQual::Flat)
          if v_flat != f_flat {
            diags.push(
              @span.Diagnostic::error(
                "E403",
                "varying '\{fi.name}' interpolation mismatch between vertex and fragment stages (flat vs smooth)",
                fi.span,
              ),
            )
          }
          varyings.push(LinkedVarying::{
            name: fi.name,
            ty: fi.ty,
            interp: fi.interp,
          })
        }
      }
    }
  }
  for vo in vertex.outputs {
    if is_integer_varying_type(vo.ty) &&
      vo.interp != Some(@ast.InterpQual::Flat) {
      diags.push(
        @span.Diagnostic::error(
          "E403",
          "integer vertex output '\{vo.name}' of type '\{vo.ty}' must be qualified with 'flat'",
          vo.span,
        ),
      )
    }
    if !vo.name.has_prefix("gl_") && !v_consumed.contains(vo.name) {
      diags.push(
        @span.Diagnostic::warning(
          "W401",
          "vertex output '\{vo.name}' is never consumed by fragment shader",
          vo.span,
        ),
      )
    }
  }
  LinkResult::{ varyings, diagnostics: diags, }
}

///|
fn json_escape(s : String) -> String {
  let buf = StringBuilder()
  for c in s.to_array() {
    match c {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
fn write_members(
  out : StringBuilder,
  members : Array[@types.Std140Member],
) -> Unit {
  for i, m in members {
    if i > 0 {
      out.write_char(',')
    }
    out.write_string(
      "{\"name\":\"\{json_escape(m.name)}\",\"type\":\"\{m.ty}\",\"offset\":\{m.offset},\"size\":\{m.size},\"align\":\{m.align},\"array_stride\":\{m.array_stride},\"matrix_stride\":\{m.matrix_stride},\"children\":[",
    )
    write_members(out, m.children)
    out.write_string("]}")
  }
}

///|
/// Serialize a `Reflection` record into deterministic JSON for build tools and IDEs.
pub fn Reflection::to_json(self : Reflection) -> String {
  let out = StringBuilder()
  out.write_string("{\"inputs\":[")
  for i = 0; i < self.inputs.length(); i = i + 1 {
    if i > 0 {
      out.write_char(',')
    }
    let v = self.inputs[i]
    let loc = match v.location {
      Some(n) => n.to_string()
      None => "null"
    }
    out.write_string(
      "{\"name\":\"\{json_escape(v.name)}\",\"type\":\"\{v.ty}\",\"location\":\{loc},\"centroid\":\{v.centroid},\"invariant\":\{v.invariant}}",
    )
  }
  out.write_string("],\"outputs\":[")
  for i = 0; i < self.outputs.length(); i = i + 1 {
    if i > 0 {
      out.write_char(',')
    }
    let v = self.outputs[i]
    let loc = match v.location {
      Some(n) => n.to_string()
      None => "null"
    }
    out.write_string(
      "{\"name\":\"\{json_escape(v.name)}\",\"type\":\"\{v.ty}\",\"location\":\{loc},\"centroid\":\{v.centroid},\"invariant\":\{v.invariant}}",
    )
  }
  out.write_string("],\"uniforms\":[")
  for i = 0; i < self.uniforms.length(); i = i + 1 {
    if i > 0 {
      out.write_char(',')
    }
    let u = self.uniforms[i]
    out.write_string(
      "{\"name\":\"\{json_escape(u.name)}\",\"type\":\"\{u.ty}\",\"sampler\":\{u.is_sampler},\"used\":\{u.used}}",
    )
  }
  out.write_string("],\"uniformBlocks\":[")
  for i = 0; i < self.uniform_blocks.length(); i = i + 1 {
    if i > 0 {
      out.write_char(',')
    }
    let b = self.uniform_blocks[i]
    out.write_string(
      "{\"name\":\"\{json_escape(b.block_name)}\",\"packing\":\"\{b.packing}\",\"totalBytes\":\{b.total_bytes},\"members\":[",
    )
    write_members(out, b.members)
    out.write_string("]}")
  }
  out.write_string("],\"functions\":[")
  for i = 0; i < self.functions.length(); i = i + 1 {
    if i > 0 {
      out.write_char(',')
    }
    let f = self.functions[i]
    out.write_string(
      "{\"name\":\"\{json_escape(f.name)}\",\"returnType\":\"\{f.return_type}\",\"reachable\":\{f.reachable_from_main}}",
    )
  }
  out.write_string("]}")
  out.to_string()
}
