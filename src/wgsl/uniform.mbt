// Physical structs obey std140. Convert into ordinary values at the stage boundary,
// including arrays passed by value to GLSL functions.

///|
fn Context::physical(c : Context, t : Ty) -> String {
  match t {
    Scalar(Bool) => "u32"
    Vec(Bool, n) => "vec\{n}<u32>"
    Mat(n, 2) => c.physical(Array(Vec(Float, 2), n))
    Array(e, n) => {
      let elem = c.physical(e)
      let key = "wrap_" + elem
      let wrapper = match c.helpers.get(key) {
        Some(w) => w
        None => {
          let w = c.fresh()
          c.defs.push("struct \{w} { @align(16) value: \{elem}, }")
          c.helpers[key] = w
          w
        }
      }
      "array<\{wrapper}, \{n}>"
    }
    Struct(n) => {
      let name = "host_" + n
      if !c.helpers.contains(name) {
        c.helpers[name] = name
        let fields = c.structs.get(n).unwrap_or([])
        let members : Array[String] = []
        for i, field in fields {
          let (f, ty) = field
          let metrics = @types.std140_type_metrics(ty, c.structs)
          let align = if i == 0 {
            @types.align_up(metrics.base_align, 16)
          } else {
            metrics.base_align
          }
          members.push("@align(\{align}) \{ident(f)}: \{c.physical(ty)},")
        }
        c.defs.push("struct \{name} {\n\{members.join("\n")}\n}")
      }
      name
    }
    _ => wt(t)
  }
}

///|
fn Context::unpack(c : Context, t : Ty, dst : String, src : String) -> Unit {
  match t {
    Array(e, n) => {
      let i = c.fresh()
      c.setup.push("for (var \{i}=0; \{i}<\{n}; \{i}++) {")
      c.unpack(e, "\{dst}[\{i}]", "\{src}[\{i}].value")
      c.setup.push("}")
    }
    Mat(n, 2) =>
      for i in 0..<n {
        c.setup.push("\{dst}[\{i}] = \{src}[\{i}].value;")
      }
    Struct(n) =>
      for (f, ty) in c.structs.get(n).unwrap_or([]) {
        c.unpack(ty, dst + "." + ident(f), src + "." + ident(f))
      }
    Scalar(Bool) | Vec(Bool, _) =>
      c.setup.push("\{dst} = \{src} != \{c.physical(t)}(0u);")
    _ => c.setup.push("\{dst} = \{src};")
  }
}
