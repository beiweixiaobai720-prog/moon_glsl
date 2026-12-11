///|
/// Shader pipeline stage targeted by GLSL ES 3.00 (WebGL2).
#derive(Eq, Debug)
pub(all) enum ShaderStage {
  Vertex
  Fragment
}

///|
pub impl Show for ShaderStage with fn output(self, logger) {
  match self {
    Vertex => logger.write_string("vertex")
    Fragment => logger.write_string("fragment")
  }
}

///|
/// Return the current package semantic version.
pub fn version() -> String {
  "0.1.0"
}

///|
/// Complete single-stage analysis report produced by `analyze`.
#derive(Eq, Debug)
pub(all) struct AnalysisReport {
  stage : ShaderStage
  preprocessed : String
  version : @preproc.VersionDirective?
  extensions : Array[@preproc.ExtensionDirective]
  unit : @ast.TranslationUnit
  reflection : @reflect.Reflection
  diagnostics : Array[@span.Diagnostic]
}

///|
/// Return true when analysis produced zero Error-level diagnostics.
pub fn AnalysisReport::is_ok(self : AnalysisReport) -> Bool {
  for d in self.diagnostics {
    if d.severity == @span.Severity::Error {
      return false
    }
  }
  true
}

///|
/// Return only Error-level diagnostics.
pub fn AnalysisReport::errors(self : AnalysisReport) -> Array[@span.Diagnostic] {
  self.diagnostics.filter(fn(d) { d.severity == @span.Severity::Error })
}

///|
/// Return only Warning-level diagnostics.
pub fn AnalysisReport::warnings(
  self : AnalysisReport,
) -> Array[@span.Diagnostic] {
  self.diagnostics.filter(fn(d) { d.severity == @span.Severity::Warning })
}

///|
/// Render all diagnostics with source lines and caret underlines.
pub fn AnalysisReport::render_diagnostics(
  self : AnalysisReport,
  original_source : String,
) -> String {
  let out = StringBuilder()
  for i = 0; i < self.diagnostics.length(); i = i + 1 {
    if i > 0 {
      out.write_string("\n\n")
    }
    out.write_string(
      @span.render_diagnostic(self.diagnostics[i], original_source),
    )
  }
  out.to_string()
}

///|
/// Complete linked two-stage WebGL2 program report produced by `link_program`.
#derive(Eq, Debug)
pub(all) struct ProgramReport {
  vertex : AnalysisReport
  fragment : AnalysisReport
  link : @reflect.LinkResult
}

///|
/// Return true when both stages and cross-stage linking have zero errors.
pub fn ProgramReport::is_ok(self : ProgramReport) -> Bool {
  if !self.vertex.is_ok() || !self.fragment.is_ok() {
    return false
  }
  for d in self.link.diagnostics {
    if d.severity == @span.Severity::Error {
      return false
    }
  }
  true
}

///|
fn to_checker_stage(stage : ShaderStage) -> @checker.Stage {
  match stage {
    ShaderStage::Vertex => @checker.Stage::Vertex
    ShaderStage::Fragment => @checker.Stage::Fragment
  }
}

///|
fn original_diagnostic(
  d : @span.Diagnostic,
  pp : @preproc.PreprocessResult,
  source : @span.LineIndex,
) -> @span.Diagnostic {
  let start = d.span.start.offset
  let end = d.span.end.offset
  let lo = pp.origins[start].0
  let hi = if end > start { pp.origins[end - 1].1 } else { lo }
  { ..d, span: source.span_of(lo, hi), }
}

///|
/// Run the full GLSL ES 3.00 pipeline: preprocess -> lex -> parse -> check -> reflect.
pub fn analyze(
  source : String,
  stage : ShaderStage,
  defines~ : Map[String, String] = Map([]),
) -> AnalysisReport {
  analyze_checked(source, stage, defines~).0
}

///|
fn analyze_checked(
  source : String,
  stage : ShaderStage,
  defines~ : Map[String, String],
) -> (AnalysisReport, @checker.CheckResult, @preproc.PreprocessResult) {
  let pp = @preproc.preprocess(source, defines~)
  let original = @span.LineIndex::new(source)
  let lexed = @lexer.lex(pp.source)
  let parsed = @parser.parse_tokens(lexed.tokens)
  let checked = @checker.check(parsed.unit, to_checker_stage(stage))
  let refl = @reflect.reflect(
    parsed.unit,
    array_lengths=checked.array_lengths,
    used_globals=checked.used_globals,
  )
  let diags : Array[@span.Diagnostic] = []
  for d in pp.diagnostics {
    diags.push(d)
  }
  for d in lexed.diagnostics {
    diags.push(original_diagnostic(d, pp, original))
  }
  for d in parsed.diagnostics {
    diags.push(original_diagnostic(d, pp, original))
  }
  for d in checked.diagnostics {
    diags.push(original_diagnostic(d, pp, original))
  }
  (
    AnalysisReport::{
      stage,
      preprocessed: pp.source,
      version: pp.version,
      extensions: pp.extensions,
      unit: parsed.unit,
      reflection: refl,
      diagnostics: diags,
    },
    checked,
    pp,
  )
}

///|
/// Analyze both a vertex and a fragment shader and verify cross-stage varying linkage.
pub fn link_program(
  vertex_source : String,
  fragment_source : String,
  defines~ : Map[String, String] = Map([]),
) -> ProgramReport {
  let vertex = analyze(vertex_source, ShaderStage::Vertex, defines~)
  let fragment = analyze(fragment_source, ShaderStage::Fragment, defines~)
  let link = @reflect.link_stages(vertex.reflection, fragment.reflection)
  ProgramReport::{ vertex, fragment, link, }
}

///|
fn version_header_from(v : @preproc.VersionDirective?) -> String {
  match v {
    Some(vd) =>
      if vd.profile == "" {
        "#version \{vd.number}\n"
      } else {
        "#version \{vd.number} \{vd.profile}\n"
      }
    None => "#version 300 es\n"
  }
}

///|
/// Preprocess, parse, and canonically format a GLSL ES 3.00 shader.
pub fn format_shader(
  source : String,
  defines~ : Map[String, String] = Map([]),
) -> Result[String, Array[@span.Diagnostic]] {
  let pp = @preproc.preprocess(source, defines~)
  let original = @span.LineIndex::new(source)
  let lexed = @lexer.lex(pp.source)
  let parsed = @parser.parse_tokens(lexed.tokens)
  let errs : Array[@span.Diagnostic] = []
  for d in pp.diagnostics {
    if d.severity == @span.Severity::Error {
      errs.push(d)
    }
  }
  for d in lexed.diagnostics {
    if d.severity == @span.Severity::Error {
      errs.push(original_diagnostic(d, pp, original))
    }
  }
  for d in parsed.diagnostics {
    if d.severity == @span.Severity::Error {
      errs.push(original_diagnostic(d, pp, original))
    }
  }
  if errs.length() > 0 {
    Err(errs)
  } else {
    Ok(
      @fmt.format_unit(
        parsed.unit,
        version_header=version_header_from(pp.version),
      ),
    )
  }
}

///|
/// Preprocess, parse, and safely minify a GLSL ES 3.00 shader.
pub fn minify_shader(
  source : String,
  defines~ : Map[String, String] = Map([]),
) -> Result[@fmt.MinifyResult, Array[@span.Diagnostic]] {
  let pp = @preproc.preprocess(source, defines~)
  let original = @span.LineIndex::new(source)
  let lexed = @lexer.lex(pp.source)
  let parsed = @parser.parse_tokens(lexed.tokens)
  let errs : Array[@span.Diagnostic] = []
  for d in pp.diagnostics {
    if d.severity == @span.Severity::Error {
      errs.push(d)
    }
  }
  for d in lexed.diagnostics {
    if d.severity == @span.Severity::Error {
      errs.push(original_diagnostic(d, pp, original))
    }
  }
  for d in parsed.diagnostics {
    if d.severity == @span.Severity::Error {
      errs.push(original_diagnostic(d, pp, original))
    }
  }
  if errs.length() > 0 {
    Err(errs)
  } else {
    Ok(
      @fmt.minify_unit(
        parsed.unit,
        version_header=version_header_from(pp.version),
      ),
    )
  }
}

///|
/// Translate a single GLSL ES shader and reflect its WebGPU bindings.
pub fn to_wgsl(
  source : String,
  stage : ShaderStage,
  defines~ : Map[String, String] = Map([]),
) -> Result[@wgsl.WgslOutput, Array[@span.Diagnostic]] {
  let (report, checked, pp) = analyze_checked(source, stage, defines~)
  if !report.is_ok() {
    return Err(report.errors())
  }
  let output = @wgsl.transpile_checked(
    report.unit,
    to_checker_stage(stage),
    checked,
  )
  let index = @span.LineIndex::new(source)
  let diagnostics = report.warnings() +
    output.diagnostics.map(d => original_diagnostic(d, pp, index))
  let output = { ..output, diagnostics, }
  if output.diagnostics.any(d => d.severity == Error) {
    Err(output.diagnostics)
  } else {
    Ok(output)
  }
}
