///|
fn defines(input : String) -> Map[String, String] raise {
  @json.from_json(@json.parse(input))
}

///|
fn shader_stage(input : String) -> @moon_glsl.ShaderStage raise {
  match input {
    "vertex" | "Vertex" => Vertex
    "fragment" | "Fragment" => Fragment
    _ => fail("Expected vertex or fragment")
  }
}

///|
fn diagnostic(d : @span.Diagnostic) -> Json {
  {
    "code": Json(d.code),
    "severity": Json(Show::to_string(d.severity)),
    "message": Json(d.message),
    "line": Json(d.span.start.line),
    "column": Json(d.span.start.col),
    "end_line": Json(d.span.end.line),
    "end_column": Json(d.span.end.col),
  }
}

///|
fn rendered(ds : Array[@span.Diagnostic], source : String) -> String {
  ds.map(d => @span.render_diagnostic(d, source)).join("\n\n")
}

///|
fn argument_error(e : Error) -> String {
  let reply : Json = {
    "ok": false,
    "argument_error": Json(e.to_string()),
    "diagnostics_text": Json(e.to_string()),
  }
  reply.stringify()
}

///|
#export_name("analyze_json")
pub fn analyze_json(
  source : String,
  stage : String,
  defines_json : String,
) -> String {
  let report = @moon_glsl.analyze(
    source,
    shader_stage(stage),
    defines=defines(defines_json),
  ) catch {
    e => return argument_error(e)
  }
  let reply : Json = {
    "ok": Json(report.is_ok()),
    "preprocessed": Json(report.preprocessed),
    "diagnostics_text": Json(report.render_diagnostics(source)),
    "diagnostics": Json(report.diagnostics.map(diagnostic)),
    "reflection_json": Json(report.reflection.to_json()),
    "timing_hint": "caller_clock",
  }
  reply.stringify()
}

///|
#export_name("link_json")
pub fn link_json(
  vertex_src : String,
  fragment_src : String,
  defines_json : String,
) -> String {
  let options = defines(defines_json) catch { e => return argument_error(e) }
  let program = @moon_glsl.link_program(
    vertex_src,
    fragment_src,
    defines=options,
  )
  let varyings : Array[Json] = program.link.varyings.map(v => {
    let interpolation = match v.interp {
      Some(q) => Show::to_string(q)
      None => "smooth"
    }
    {
      "name": Json(v.name),
      "type": Json(Show::to_string(v.ty)),
      "interpolation": Json(interpolation),
    }
  })
  let reply : Json = {
    "ok": Json(program.is_ok()),
    "vertex_diagnostics": Json(program.vertex.diagnostics.map(diagnostic)),
    "fragment_diagnostics": Json(program.fragment.diagnostics.map(diagnostic)),
    "vertex_diagnostics_text": Json(
      program.vertex.render_diagnostics(vertex_src),
    ),
    "fragment_diagnostics_text": Json(
      program.fragment.render_diagnostics(fragment_src),
    ),
    "varyings": Json(varyings),
    "link_diagnostics": Json(program.link.diagnostics.map(diagnostic)),
    "vertex_reflection": try! @json.parse(program.vertex.reflection.to_json()),
    "fragment_reflection": try! @json.parse(
      program.fragment.reflection.to_json(),
    ),
  }
  reply.stringify()
}

///|
#export_name("transpile_wgsl_json")
pub fn transpile_wgsl_json(
  source : String,
  stage : String,
  defines_json : String,
) -> String {
  let result = @moon_glsl.to_wgsl(
    source,
    shader_stage(stage),
    defines=defines(defines_json),
  ) catch {
    e => return argument_error(e)
  }
  let (ok, entry, wgsl, bindings, ds) = match result {
    Ok(w) => (true, w.entry_point, w.code, w.bindings_to_json(), w.diagnostics)
    Err(ds) => (false, "", "", "[]", ds)
  }
  let reply : Json = {
    "ok": Json(ok),
    "entry_point": Json(entry),
    "wgsl": Json(wgsl),
    "bindings_json": Json(bindings),
    "diagnostics_text": Json(rendered(ds, source)),
    "warnings": Json(ds.filter(d => d.severity == Warning).map(diagnostic)),
  }
  reply.stringify()
}

///|
#export_name("transform_json")
pub fn transform_json(source : String, defines_json : String) -> String {
  let options = defines(defines_json) catch { e => return argument_error(e) }
  let (ok, formatted, minified, renamed, message) = match
    @moon_glsl.format_shader(source, defines=options) {
    Err(ds) => (false, "", "", 0, rendered(ds, source))
    Ok(formatted) =>
      match @moon_glsl.minify_shader(source, defines=options) {
        Ok(m) => (true, formatted, m.code, m.renamed_symbols, "")
        Err(ds) => (false, formatted, "", 0, rendered(ds, source))
      }
  }
  let reply : Json = {
    "ok": Json(ok),
    "formatted": Json(formatted),
    "minified": Json(minified),
    "original_chars": Json(source.length()),
    "minified_chars": Json(minified.length()),
    "renamed_symbols": Json(renamed),
    "diagnostics_text": Json(message),
  }
  reply.stringify()
}
