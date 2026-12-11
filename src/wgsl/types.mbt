///|
#derive(ToJson)
pub(all) struct WgslBinding {
  group : Int32
  binding : Int32
  name : String
  kind : String
  wgsl_type : String
}

///|
pub(all) struct WgslOutput {
  code : String
  entry_point : String
  bindings : Array[WgslBinding]
  diagnostics : Array[@span.Diagnostic]
}

///|
pub fn WgslOutput::bindings_to_json(self : WgslOutput) -> String {
  ToJson::to_json(self.bindings).stringify()
}

///|
type Ty = @types.GlslType

///|
fn scalar(k : @types.ScalarKind) -> String {
  match k {
    Float => "f32"
    Int => "i32"
    Uint => "u32"
    Bool => "bool"
  }
}

// Prefix all source names so future reserved words cannot collide with helpers.

///|
fn ident(n : String) -> String {
  "g_" + n
}

///|
fn wt(t : Ty) -> String {
  match t {
    Scalar(k) => scalar(k)
    Vec(k, n) => "vec\{n}<\{scalar(k)}>"
    Mat(c, r) => "mat\{c}x\{r}<f32>"
    Array(e, n) => "array<\{wt(e)}, \{n}>"
    Struct(n) => ident(n)
    _ => "void"
  }
}

///|
priv struct Context {
  checked : @checker.CheckResult
  vertex : Bool
  structs : Map[String, Array[(String, Ty)]]
  specialized : Map[String, Bool]
  signatures : Map[String, Array[@ast.ParamDecl]]
  defs : Array[String]
  helpers : Map[String, String]
  diags : Array[@span.Diagnostic]
  bindings : Array[WgslBinding]
  initializers : Array[String]
  setup : Array[String]
  builtin_uses : Map[String, Bool]
  mut pointers : Map[String, Bool]
  mut divergent : Bool
  mut serial : Int32
}

///|
fn Context::fresh(c : Context) -> String {
  c.serial += 1
  "tmp_\{c.serial}"
}

///|
fn Context::ty(c : Context, e : @ast.Expr) -> Ty {
  let s = e.span()
  c.checked.expression_types
  .get((s.start.offset, s.end.offset))
  .unwrap_or(Unknown)
}

///|
fn Context::decl_ty(c : Context, s : @ast.TypeSpec, a : @ast.Expr?) -> Ty {
  let mut t = @types.GlslType::from_builtin_name(s.name).unwrap_or(
    Struct(s.name),
  )
  for dim in [s.array_size, a] {
    if dim is Some(e) {
      t = Array(
        t,
        c.checked.array_lengths.get(e.span().start.offset).unwrap_or(1),
      )
    }
  }
  t
}

///|
fn Context::error(c : Context, s : @span.Span, msg : String) -> String {
  c.diags.push(@span.Diagnostic::error("E500", msg, s))
  ""
}

///|
fn sig(n : String, ts : Array[Ty]) -> String {
  if ts.is_empty() {
    return "fn_" + n
  }
  "over_" +
  n.length().to_string() +
  "_" +
  n +
  ts
  .map(t => {
    let s = Show::to_string(t)
      .replace_all(old="[", new="_a")
      .replace_all(old="]", new="_")
    "_" + s.length().to_string() + "_" + s
  })
  .join("")
}

///|
fn Context::bind(c : Context, name : String, kind : String, t : String) -> Unit {
  let binding = c.bindings.length()
  c.bindings.push({ group: 0, binding, name, kind, wgsl_type: t, })
  let decl = if kind == "uniform" { "var<uniform>" } else { "var" }
  c.defs.push("@group(0) @binding(\{binding}) \{decl} \{name}: \{t};")
}

///|
fn sampler_type(t : Ty) -> (String, String) {
  let n = Show::to_string(t)
  let dim = if n.contains("Cube") {
    "cube"
  } else if n.contains("Array") {
    "2d_array"
  } else if n.contains("3D") {
    "3d"
  } else {
    "2d"
  }
  if n.contains("Shadow") {
    ("texture_depth_" + dim, "sampler_comparison")
  } else {
    let k = if n.has_prefix("isampler") {
      "i32"
    } else if n.has_prefix("usampler") {
      "u32"
    } else {
      "f32"
    }
    ("texture_" + dim + "<" + k + ">", "sampler")
  }
}
