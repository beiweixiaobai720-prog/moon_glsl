///|
/// Scalar primitive kinds in GLSL ES 3.00.
#derive(Eq, Debug)
pub(all) enum ScalarKind {
  Bool
  Int
  Uint
  Float
}

///|
/// Opaque sampler types in GLSL ES 3.00.
#derive(Eq, Debug)
pub(all) enum SamplerKind {
  Sampler2D
  Sampler3D
  SamplerCube
  Sampler2DArray
  ISampler2D
  ISampler3D
  ISamplerCube
  ISampler2DArray
  USampler2D
  USampler3D
  USamplerCube
  USampler2DArray
  Sampler2DShadow
  SamplerCubeShadow
  Sampler2DArrayShadow
}

///|
/// Resolved semantic type in GLSL ES 3.00.
#derive(Eq, Debug)
pub(all) enum GlslType {
  Void
  Scalar(ScalarKind)
  Vec(ScalarKind, Int32)
  Mat(Int32, Int32) // (cols, rows), always float in GLSL ES 3.00
  Sampler(SamplerKind)
  Struct(String)
  Array(GlslType, Int32) // len == 0 represents unsized array
  Unknown
}

///|
pub impl Show for GlslType with fn output(self, logger) {
  match self {
    Void => logger.write_string("void")
    Unknown => logger.write_string("<unknown>")
    Scalar(Bool) => logger.write_string("bool")
    Scalar(Int) => logger.write_string("int")
    Scalar(Uint) => logger.write_string("uint")
    Scalar(Float) => logger.write_string("float")
    Vec(Float, n) => logger.write_string("vec\{n}")
    Vec(Int, n) => logger.write_string("ivec\{n}")
    Vec(Uint, n) => logger.write_string("uvec\{n}")
    Vec(Bool, n) => logger.write_string("bvec\{n}")
    Mat(c, r) =>
      if c == r {
        logger.write_string("mat\{c}")
      } else {
        logger.write_string("mat\{c}x\{r}")
      }
    Sampler(Sampler2D) => logger.write_string("sampler2D")
    Sampler(Sampler3D) => logger.write_string("sampler3D")
    Sampler(SamplerCube) => logger.write_string("samplerCube")
    Sampler(Sampler2DArray) => logger.write_string("sampler2DArray")
    Sampler(ISampler2D) => logger.write_string("isampler2D")
    Sampler(ISampler3D) => logger.write_string("isampler3D")
    Sampler(ISamplerCube) => logger.write_string("isamplerCube")
    Sampler(ISampler2DArray) => logger.write_string("isampler2DArray")
    Sampler(USampler2D) => logger.write_string("usampler2D")
    Sampler(USampler3D) => logger.write_string("usampler3D")
    Sampler(USamplerCube) => logger.write_string("usamplerCube")
    Sampler(USampler2DArray) => logger.write_string("usampler2DArray")
    Sampler(Sampler2DShadow) => logger.write_string("sampler2DShadow")
    Sampler(SamplerCubeShadow) => logger.write_string("samplerCubeShadow")
    Sampler(Sampler2DArrayShadow) => logger.write_string("sampler2DArrayShadow")
    Struct(name) => logger.write_string(name)
    Array(elem, len) =>
      if len > 0 {
        logger.write_string("\{elem}[\{len}]")
      } else {
        logger.write_string("\{elem}[]")
      }
  }
}

///|
/// Resolve a GLSL ES 3.00 built-in type keyword to a `GlslType`.
pub fn GlslType::from_builtin_name(name : String) -> GlslType? {
  match name {
    "void" => Some(GlslType::Void)
    "bool" => Some(GlslType::Scalar(ScalarKind::Bool))
    "int" => Some(GlslType::Scalar(ScalarKind::Int))
    "uint" => Some(GlslType::Scalar(ScalarKind::Uint))
    "float" => Some(GlslType::Scalar(ScalarKind::Float))
    "vec2" => Some(GlslType::Vec(ScalarKind::Float, 2))
    "vec3" => Some(GlslType::Vec(ScalarKind::Float, 3))
    "vec4" => Some(GlslType::Vec(ScalarKind::Float, 4))
    "ivec2" => Some(GlslType::Vec(ScalarKind::Int, 2))
    "ivec3" => Some(GlslType::Vec(ScalarKind::Int, 3))
    "ivec4" => Some(GlslType::Vec(ScalarKind::Int, 4))
    "uvec2" => Some(GlslType::Vec(ScalarKind::Uint, 2))
    "uvec3" => Some(GlslType::Vec(ScalarKind::Uint, 3))
    "uvec4" => Some(GlslType::Vec(ScalarKind::Uint, 4))
    "bvec2" => Some(GlslType::Vec(ScalarKind::Bool, 2))
    "bvec3" => Some(GlslType::Vec(ScalarKind::Bool, 3))
    "bvec4" => Some(GlslType::Vec(ScalarKind::Bool, 4))
    "mat2" | "mat2x2" => Some(GlslType::Mat(2, 2))
    "mat2x3" => Some(GlslType::Mat(2, 3))
    "mat2x4" => Some(GlslType::Mat(2, 4))
    "mat3x2" => Some(GlslType::Mat(3, 2))
    "mat3" | "mat3x3" => Some(GlslType::Mat(3, 3))
    "mat3x4" => Some(GlslType::Mat(3, 4))
    "mat4x2" => Some(GlslType::Mat(4, 2))
    "mat4x3" => Some(GlslType::Mat(4, 3))
    "mat4" | "mat4x4" => Some(GlslType::Mat(4, 4))
    "sampler2D" => Some(GlslType::Sampler(SamplerKind::Sampler2D))
    "sampler3D" => Some(GlslType::Sampler(SamplerKind::Sampler3D))
    "samplerCube" => Some(GlslType::Sampler(SamplerKind::SamplerCube))
    "sampler2DArray" => Some(GlslType::Sampler(SamplerKind::Sampler2DArray))
    "isampler2D" => Some(GlslType::Sampler(SamplerKind::ISampler2D))
    "isampler3D" => Some(GlslType::Sampler(SamplerKind::ISampler3D))
    "isamplerCube" => Some(GlslType::Sampler(SamplerKind::ISamplerCube))
    "isampler2DArray" => Some(GlslType::Sampler(SamplerKind::ISampler2DArray))
    "usampler2D" => Some(GlslType::Sampler(SamplerKind::USampler2D))
    "usampler3D" => Some(GlslType::Sampler(SamplerKind::USampler3D))
    "usamplerCube" => Some(GlslType::Sampler(SamplerKind::USamplerCube))
    "usampler2DArray" => Some(GlslType::Sampler(SamplerKind::USampler2DArray))
    "sampler2DShadow" => Some(GlslType::Sampler(SamplerKind::Sampler2DShadow))
    "samplerCubeShadow" =>
      Some(GlslType::Sampler(SamplerKind::SamplerCubeShadow))
    "sampler2DArrayShadow" =>
      Some(GlslType::Sampler(SamplerKind::Sampler2DArrayShadow))
    _ => None
  }
}

///|
/// Return scalar component count for scalar/vector/matrix types, or `None` for non-numeric types.
pub fn GlslType::component_count(self : GlslType) -> Int32? {
  match self {
    Scalar(_) => Some(1)
    Vec(_, n) => Some(n)
    Mat(c, r) => Some(c * r)
    _ => None
  }
}

///|
pub fn GlslType::is_float_gen(self : GlslType) -> Bool {
  match self {
    Scalar(Float) | Vec(Float, _) => true
    _ => false
  }
}

///|
pub fn GlslType::is_int_gen(self : GlslType) -> Bool {
  match self {
    Scalar(Int) | Vec(Int, _) => true
    _ => false
  }
}

///|
pub fn GlslType::is_uint_gen(self : GlslType) -> Bool {
  match self {
    Scalar(Uint) | Vec(Uint, _) => true
    _ => false
  }
}

///|
pub fn GlslType::is_signed_num_gen(self : GlslType) -> Bool {
  self.is_float_gen() || self.is_int_gen()
}

///|
pub fn GlslType::is_num_gen(self : GlslType) -> Bool {
  self.is_float_gen() || self.is_int_gen() || self.is_uint_gen()
}

///|
pub fn GlslType::is_integer_scalar(self : GlslType) -> Bool {
  match self {
    Scalar(Int) | Scalar(Uint) => true
    _ => false
  }
}

///|
pub fn GlslType::is_sampler(self : GlslType) -> Bool {
  match self {
    Sampler(_) => true
    _ => false
  }
}

///|
/// Result of validating a GLSL ES 3.00 vector swizzle expression.
#derive(Eq, Debug)
pub(all) enum SwizzleResult {
  Valid(GlslType, Bool) // (result_type, has_duplicate_components)
  Invalid(String)
}

///|
/// Validate vector component selection (`.xyzw`, `.rgba`, `.stpq`) per GLSL ES 3.00 §5.5.
pub fn check_swizzle(base : GlslType, swizzle : String) -> SwizzleResult {
  let (sk, dim) = match base {
    Vec(s, n) => (s, n)
    Unknown => return SwizzleResult::Valid(GlslType::Unknown, false)
    _ =>
      return SwizzleResult::Invalid("cannot swizzle non-vector type '\{base}'")
  }
  let chars = swizzle.to_array()
  let len = chars.length()
  if len == 0 || len > 4 {
    return SwizzleResult::Invalid(
      "swizzle '\{swizzle}' must have between 1 and 4 components",
    )
  }
  let mut set_id = 0 // 1 = xyzw, 2 = rgba, 3 = stpq
  let seen = [false, false, false, false]
  let mut has_dup = false
  for c in chars {
    let (this_set, comp_idx) = match c {
      'x' => (1, 0)
      'y' => (1, 1)
      'z' => (1, 2)
      'w' => (1, 3)
      'r' => (2, 0)
      'g' => (2, 1)
      'b' => (2, 2)
      'a' => (2, 3)
      's' => (3, 0)
      't' => (3, 1)
      'p' => (3, 2)
      'q' => (3, 3)
      _ =>
        return SwizzleResult::Invalid(
          "invalid swizzle component '\{c}' in '\{swizzle}'",
        )
    }
    if set_id == 0 {
      set_id = this_set
    } else if set_id != this_set {
      return SwizzleResult::Invalid(
        "cannot mix swizzle component sets in '\{swizzle}'",
      )
    }
    if comp_idx >= dim {
      return SwizzleResult::Invalid(
        "swizzle component '\{c}' out of range for '\{base}'",
      )
    }
    if seen[comp_idx] {
      has_dup = true
    } else {
      seen[comp_idx] = true
    }
  }
  let res_ty = if len == 1 {
    GlslType::Scalar(sk)
  } else {
    GlslType::Vec(sk, len)
  }
  SwizzleResult::Valid(res_ty, has_dup)
}

///|
/// Validate a built-in scalar, vector, or matrix constructor call per GLSL ES 3.00 §5.4.2.
pub fn check_builtin_constructor(
  target : GlslType,
  args : Array[GlslType],
) -> Result[GlslType, String] {
  for a in args {
    if a == GlslType::Unknown {
      return Ok(target)
    }
  }
  if args.length() == 0 {
    return Err("constructor '\{target}' requires at least one argument")
  }
  match target {
    Scalar(_) =>
      if args.length() != 1 {
        Err("scalar constructor '\{target}' expects exactly 1 argument")
      } else {
        match args[0].component_count() {
          Some(_) => Ok(target)
          None => Err("cannot construct '\{target}' from '\{args[0]}'")
        }
      }
    Vec(_, dim) =>
      if args.length() == 1 {
        match args[0] {
          Scalar(_) => Ok(target) // scalar splat
          Vec(_, d) =>
            if d >= dim {
              Ok(target) // narrowing or type-converting vector constructor
            } else {
              Err(
                "cannot construct '\{target}' from narrower vector '\{args[0]}'",
              )
            }
          Mat(c, r) =>
            if c * r >= dim {
              Ok(target)
            } else {
              Err("matrix '\{args[0]}' has too few components for '\{target}'")
            }
          _ => Err("cannot construct '\{target}' from '\{args[0]}'")
        }
      } else {
        let mut total = 0
        for a in args {
          match a.component_count() {
            Some(c) => total = total + c
            None =>
              return Err(
                "invalid argument type '\{a}' in '\{target}' constructor",
              )
          }
        }
        // Per GLSL ES 3.00 §5.4.2: total >= dim and last argument must not be completely unused
        let last_count = args[args.length() - 1].component_count().unwrap_or(0)
        if total < dim {
          Err(
            "too few components (\{total}) for '\{target}' constructor (need \{dim})",
          )
        } else if total - last_count >= dim {
          Err("too many arguments in '\{target}' constructor")
        } else {
          Ok(target)
        }
      }
    Mat(cols, rows) =>
      if args.length() == 1 {
        match args[0] {
          Scalar(_) | Mat(_, _) => Ok(target) // diagonal splat or matrix resize
          _ => {
            let cnt = args[0].component_count().unwrap_or(0)
            if cnt == cols * rows {
              Ok(target)
            } else {
              Err("cannot construct '\{target}' from single '\{args[0]}'")
            }
          }
        }
      } else {
        let mut total = 0
        for a in args {
          match a {
            Mat(_, _) =>
              return Err(
                "matrix argument cannot be combined with other arguments in '\{target}' constructor",
              )
            _ =>
              match a.component_count() {
                Some(c) => total = total + c
                None =>
                  return Err(
                    "invalid argument '\{a}' in '\{target}' constructor",
                  )
              }
          }
        }
        if total < cols * rows {
          Err(
            "too few components (\{total}) for '\{target}' constructor (need \{cols * rows})",
          )
        } else {
          Ok(target)
        }
      }
    _ => Err("'\{target}' is not a constructible built-in type")
  }
}

///|
/// Built-in stage variable specification (`(type, is_writable)`).
#derive(Eq, Debug)
pub(all) struct StageBuiltin {
  ty : GlslType
  writable : Bool
}

///|
/// Look up a GLSL ES 3.00 built-in variable for the given pipeline stage.
pub fn lookup_stage_builtin(name : String, is_fragment : Bool) -> StageBuiltin? {
  if !is_fragment {
    match name {
      "gl_Position" =>
        Some(StageBuiltin::{
          ty: GlslType::Vec(ScalarKind::Float, 4),
          writable: true,
        })
      "gl_PointSize" =>
        Some(StageBuiltin::{
          ty: GlslType::Scalar(ScalarKind::Float),
          writable: true,
        })
      "gl_VertexID" | "gl_InstanceID" =>
        Some(StageBuiltin::{
          ty: GlslType::Scalar(ScalarKind::Int),
          writable: false,
        })
      _ => None
    }
  } else {
    match name {
      "gl_FragCoord" =>
        Some(StageBuiltin::{
          ty: GlslType::Vec(ScalarKind::Float, 4),
          writable: false,
        })
      "gl_FrontFacing" =>
        Some(StageBuiltin::{
          ty: GlslType::Scalar(ScalarKind::Bool),
          writable: false,
        })
      "gl_PointCoord" =>
        Some(StageBuiltin::{
          ty: GlslType::Vec(ScalarKind::Float, 2),
          writable: false,
        })
      "gl_FragDepth" =>
        Some(StageBuiltin::{
          ty: GlslType::Scalar(ScalarKind::Float),
          writable: true,
        })
      _ => None
    }
  }
}

///|
/// Result of resolving a GLSL ES 3.00 built-in function call.
#derive(Eq, Debug)
pub(all) enum BuiltinCallResult {
  NotBuiltin
  Matched(GlslType)
  Error(String)
}

///|
fn vec_dim_of(ty : GlslType) -> Int32? {
  match ty {
    Vec(_, n) => Some(n)
    _ => None
  }
}

///|
fn sampler_result_and_coord_dim(sk : SamplerKind) -> (GlslType, Int32, Bool) {
  let vec4f = GlslType::Vec(ScalarKind::Float, 4)
  let vec4i = GlslType::Vec(ScalarKind::Int, 4)
  let vec4u = GlslType::Vec(ScalarKind::Uint, 4)
  let flt = GlslType::Scalar(ScalarKind::Float)
  match sk {
    Sampler2D => (vec4f, 2, false)
    Sampler3D | SamplerCube | Sampler2DArray => (vec4f, 3, false)
    ISampler2D => (vec4i, 2, false)
    ISampler3D | ISamplerCube | ISampler2DArray => (vec4i, 3, false)
    USampler2D => (vec4u, 2, false)
    USampler3D | USamplerCube | USampler2DArray => (vec4u, 3, false)
    Sampler2DShadow => (flt, 3, true)
    SamplerCubeShadow | Sampler2DArrayShadow => (flt, 4, true)
  }
}

///|
/// Resolve a call against the GLSL ES 3.00 §8 built-in function library.
pub fn resolve_builtin_call(
  name : String,
  args : Array[GlslType],
  is_fragment : Bool,
) -> BuiltinCallResult {
  let flt = GlslType::Scalar(ScalarKind::Float)
  let int_t = GlslType::Scalar(ScalarKind::Int)
  let bool_t = GlslType::Scalar(ScalarKind::Bool)
  let has_unknown = args.iter().any(fn(a) { a == GlslType::Unknown })
  // 1-arg float genType -> genType (trig, exp, common)
  match name {
    "radians"
    | "degrees"
    | "sin"
    | "cos"
    | "tan"
    | "asin"
    | "acos"
    | "sinh"
    | "cosh"
    | "tanh"
    | "asinh"
    | "acosh"
    | "atanh"
    | "exp"
    | "log"
    | "exp2"
    | "log2"
    | "sqrt"
    | "inversesqrt"
    | "floor"
    | "trunc"
    | "round"
    | "roundEven"
    | "ceil"
    | "fract"
    | "normalize" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error(
          "'\{name}' expects 1 argument, got \{args.length()}",
        )
      } else if has_unknown {
        return BuiltinCallResult::Matched(args[0])
      } else if args[0].is_float_gen() {
        return BuiltinCallResult::Matched(args[0])
      } else {
        return BuiltinCallResult::Error(
          "'\{name}' expects float or float vector, got '\{args[0]}'",
        )
      }
    // Fragment-only derivative functions
    "dFdx" | "dFdy" | "fwidth" =>
      if !is_fragment {
        return BuiltinCallResult::Error(
          "'\{name}' is only available in fragment shaders",
        )
      } else if args.length() != 1 {
        return BuiltinCallResult::Error("'\{name}' expects 1 argument")
      } else if has_unknown || args[0].is_float_gen() {
        return BuiltinCallResult::Matched(args[0])
      } else {
        return BuiltinCallResult::Error(
          "'\{name}' expects float or float vector, got '\{args[0]}'",
        )
      }
    "atan" =>
      if args.length() == 1 {
        if has_unknown || args[0].is_float_gen() {
          return BuiltinCallResult::Matched(args[0])
        }
        return BuiltinCallResult::Error(
          "'atan' expects float genType, got '\{args[0]}'",
        )
      } else if args.length() == 2 {
        if has_unknown {
          return BuiltinCallResult::Matched(GlslType::Unknown)
        }
        if args[0].is_float_gen() && args[0] == args[1] {
          return BuiltinCallResult::Matched(args[0])
        }
        return BuiltinCallResult::Error(
          "'atan(y, x)' expects matching float genTypes, got '\{args[0]}' and '\{args[1]}'",
        )
      } else {
        return BuiltinCallResult::Error("'atan' expects 1 or 2 arguments")
      }
    "abs" | "sign" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'\{name}' expects 1 argument")
      } else if has_unknown || args[0].is_signed_num_gen() {
        return BuiltinCallResult::Matched(args[0])
      } else {
        return BuiltinCallResult::Error(
          "'\{name}' expects float or int genType, got '\{args[0]}'",
        )
      }
    "pow" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'pow' expects 2 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[0].is_float_gen() && args[0] == args[1] {
        return BuiltinCallResult::Matched(args[0])
      } else {
        return BuiltinCallResult::Error(
          "'pow' expects matching float genTypes, got '\{args[0]}' and '\{args[1]}'",
        )
      }
    "mod" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'mod' expects 2 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[0].is_float_gen() && (args[1] == args[0] || args[1] == flt) {
        return BuiltinCallResult::Matched(args[0])
      } else {
        return BuiltinCallResult::Error(
          "no matching overload for 'mod(\{args[0]}, \{args[1]})'",
        )
      }
    "min" | "max" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'\{name}' expects 2 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[0].is_num_gen() {
        let base_scalar = match args[0] {
          Scalar(s) | Vec(s, _) => GlslType::Scalar(s)
          _ => GlslType::Unknown
        }
        if args[1] == args[0] || args[1] == base_scalar {
          return BuiltinCallResult::Matched(args[0])
        }
        return BuiltinCallResult::Error(
          "no matching overload for '\{name}(\{args[0]}, \{args[1]})'",
        )
      } else {
        return BuiltinCallResult::Error(
          "'\{name}' expects numeric scalar or vector, got '\{args[0]}'",
        )
      }
    "clamp" =>
      if args.length() != 3 {
        return BuiltinCallResult::Error("'clamp' expects 3 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[0].is_num_gen() {
        let base_scalar = match args[0] {
          Scalar(s) | Vec(s, _) => GlslType::Scalar(s)
          _ => GlslType::Unknown
        }
        if (args[1] == args[0] && args[2] == args[0]) ||
          (args[1] == base_scalar && args[2] == base_scalar) {
          return BuiltinCallResult::Matched(args[0])
        }
        return BuiltinCallResult::Error(
          "no matching overload for 'clamp(\{args[0]}, \{args[1]}, \{args[2]})'",
        )
      } else {
        return BuiltinCallResult::Error("'clamp' expects numeric genType")
      }
    "mix" =>
      if args.length() != 3 {
        return BuiltinCallResult::Error("'mix' expects 3 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[0] == args[1] {
        // Float interpolation or boolean selection
        if args[0].is_float_gen() && (args[2] == args[0] || args[2] == flt) {
          return BuiltinCallResult::Matched(args[0])
        }
        match (args[0], args[2]) {
          (Scalar(_), Scalar(Bool)) =>
            return BuiltinCallResult::Matched(args[0])
          (Vec(_, d1), Vec(Bool, d2)) if d1 == d2 =>
            return BuiltinCallResult::Matched(args[0])
          _ =>
            return BuiltinCallResult::Error(
              "no matching overload for 'mix(\{args[0]}, \{args[1]}, \{args[2]})'",
            )
        }
      } else {
        return BuiltinCallResult::Error(
          "'mix' first two arguments must have identical types",
        )
      }
    "step" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'step' expects 2 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[1].is_float_gen() && (args[0] == args[1] || args[0] == flt) {
        return BuiltinCallResult::Matched(args[1])
      } else {
        return BuiltinCallResult::Error(
          "no matching overload for 'step(\{args[0]}, \{args[1]})'",
        )
      }
    "smoothstep" =>
      if args.length() != 3 {
        return BuiltinCallResult::Error("'smoothstep' expects 3 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[2].is_float_gen() &&
        (
          (args[0] == args[2] && args[1] == args[2]) ||
          (args[0] == flt && args[1] == flt)
        ) {
        return BuiltinCallResult::Matched(args[2])
      } else {
        return BuiltinCallResult::Error(
          "no matching overload for 'smoothstep(\{args[0]}, \{args[1]}, \{args[2]})'",
        )
      }
    "isnan" | "isinf" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'\{name}' expects 1 argument")
      } else if has_unknown {
        return BuiltinCallResult::Matched(bool_t)
      } else {
        match args[0] {
          Scalar(Float) => return BuiltinCallResult::Matched(bool_t)
          Vec(Float, d) =>
            return BuiltinCallResult::Matched(
              GlslType::Vec(ScalarKind::Bool, d),
            )
          _ =>
            return BuiltinCallResult::Error(
              "'\{name}' expects float genType, got '\{args[0]}'",
            )
        }
      }
    "length" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'length' expects 1 argument")
      } else if has_unknown || args[0].is_float_gen() {
        return BuiltinCallResult::Matched(flt)
      } else {
        return BuiltinCallResult::Error(
          "'length' expects float genType, got '\{args[0]}'",
        )
      }
    "distance" | "dot" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'\{name}' expects 2 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(flt)
      } else if args[0].is_float_gen() && args[0] == args[1] {
        return BuiltinCallResult::Matched(flt)
      } else {
        return BuiltinCallResult::Error(
          "'\{name}' expects matching float genTypes, got '\{args[0]}' and '\{args[1]}'",
        )
      }
    "cross" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'cross' expects 2 vec3 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Vec(ScalarKind::Float, 3))
      } else if args[0] == GlslType::Vec(ScalarKind::Float, 3) &&
        args[1] == GlslType::Vec(ScalarKind::Float, 3) {
        return BuiltinCallResult::Matched(GlslType::Vec(ScalarKind::Float, 3))
      } else {
        return BuiltinCallResult::Error(
          "'cross' requires (vec3, vec3), got (\{args[0]}, \{args[1]})",
        )
      }
    "reflect" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'reflect' expects 2 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[0].is_float_gen() && args[0] == args[1] {
        return BuiltinCallResult::Matched(args[0])
      } else {
        return BuiltinCallResult::Error(
          "'reflect' expects matching float genTypes",
        )
      }
    "refract" =>
      if args.length() != 3 {
        return BuiltinCallResult::Error("'refract' expects 3 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[0].is_float_gen() && args[0] == args[1] && args[2] == flt {
        return BuiltinCallResult::Matched(args[0])
      } else {
        return BuiltinCallResult::Error(
          "'refract' expects (genType, genType, float)",
        )
      }
    "faceforward" =>
      if args.length() != 3 {
        return BuiltinCallResult::Error("'faceforward' expects 3 arguments")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else if args[0].is_float_gen() &&
        args[0] == args[1] &&
        args[0] == args[2] {
        return BuiltinCallResult::Matched(args[0])
      } else {
        return BuiltinCallResult::Error(
          "'faceforward' expects 3 matching float genTypes",
        )
      }
    "transpose" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'transpose' expects 1 matrix argument")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else {
        match args[0] {
          Mat(c, r) => return BuiltinCallResult::Matched(GlslType::Mat(r, c))
          _ => return BuiltinCallResult::Error("'transpose' expects a matrix")
        }
      }
    "determinant" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'determinant' expects 1 square matrix")
      } else if has_unknown {
        return BuiltinCallResult::Matched(flt)
      } else {
        match args[0] {
          Mat(c, r) if c == r => return BuiltinCallResult::Matched(flt)
          _ =>
            return BuiltinCallResult::Error(
              "'determinant' requires a square matrix (mat2, mat3, or mat4)",
            )
        }
      }
    "inverse" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'inverse' expects 1 square matrix")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else {
        match args[0] {
          Mat(c, r) if c == r => return BuiltinCallResult::Matched(args[0])
          _ =>
            return BuiltinCallResult::Error(
              "'inverse' requires a square matrix (mat2, mat3, or mat4)",
            )
        }
      }
    "matrixCompMult" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'matrixCompMult' expects 2 matrices")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else {
        match (args[0], args[1]) {
          (Mat(c1, r1), Mat(c2, r2)) if c1 == c2 && r1 == r2 =>
            return BuiltinCallResult::Matched(args[0])
          _ =>
            return BuiltinCallResult::Error(
              "'matrixCompMult' expects two matching matrices",
            )
        }
      }
    "outerProduct" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error(
          "'outerProduct' expects 2 float vectors",
        )
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else {
        match (args[0], args[1]) {
          (Vec(Float, r), Vec(Float, c)) =>
            return BuiltinCallResult::Matched(GlslType::Mat(c, r))
          _ =>
            return BuiltinCallResult::Error(
              "'outerProduct' expects (vecR, vecC)",
            )
        }
      }
    "lessThan" | "lessThanEqual" | "greaterThan" | "greaterThanEqual" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'\{name}' expects 2 vectors")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else {
        match (args[0], args[1]) {
          (Vec(s1, d1), Vec(s2, d2)) if s1 == s2 &&
            d1 == d2 &&
            s1 != ScalarKind::Bool =>
            return BuiltinCallResult::Matched(
              GlslType::Vec(ScalarKind::Bool, d1),
            )
          _ =>
            return BuiltinCallResult::Error(
              "'\{name}' expects matching numeric vectors",
            )
        }
      }
    "equal" | "notEqual" =>
      if args.length() != 2 {
        return BuiltinCallResult::Error("'\{name}' expects 2 vectors")
      } else if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Unknown)
      } else {
        match (args[0], args[1]) {
          (Vec(s1, d1), Vec(s2, d2)) if s1 == s2 && d1 == d2 =>
            return BuiltinCallResult::Matched(
              GlslType::Vec(ScalarKind::Bool, d1),
            )
          _ =>
            return BuiltinCallResult::Error(
              "'\{name}' expects matching vectors",
            )
        }
      }
    "any" | "all" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'\{name}' expects 1 bvec argument")
      } else if has_unknown {
        return BuiltinCallResult::Matched(bool_t)
      } else {
        match args[0] {
          Vec(Bool, _) => return BuiltinCallResult::Matched(bool_t)
          _ => return BuiltinCallResult::Error("'\{name}' expects a bvec")
        }
      }
    "not" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'not' expects 1 bvec argument")
      } else if has_unknown {
        return BuiltinCallResult::Matched(args[0])
      } else {
        match args[0] {
          Vec(Bool, _) => return BuiltinCallResult::Matched(args[0])
          _ => return BuiltinCallResult::Error("'not' expects a bvec")
        }
      }
    "floatBitsToInt" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'floatBitsToInt' expects 1 argument")
      } else {
        match args[0] {
          Scalar(Float) => return BuiltinCallResult::Matched(int_t)
          Vec(Float, d) =>
            return BuiltinCallResult::Matched(GlslType::Vec(ScalarKind::Int, d))
          Unknown => return BuiltinCallResult::Matched(GlslType::Unknown)
          _ =>
            return BuiltinCallResult::Error(
              "'floatBitsToInt' expects float genType",
            )
        }
      }
    "floatBitsToUint" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'floatBitsToUint' expects 1 argument")
      } else {
        match args[0] {
          Scalar(Float) =>
            return BuiltinCallResult::Matched(
              GlslType::Scalar(ScalarKind::Uint),
            )
          Vec(Float, d) =>
            return BuiltinCallResult::Matched(
              GlslType::Vec(ScalarKind::Uint, d),
            )
          Unknown => return BuiltinCallResult::Matched(GlslType::Unknown)
          _ =>
            return BuiltinCallResult::Error(
              "'floatBitsToUint' expects float genType",
            )
        }
      }
    "intBitsToFloat" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'intBitsToFloat' expects 1 argument")
      } else {
        match args[0] {
          Scalar(Int) => return BuiltinCallResult::Matched(flt)
          Vec(Int, d) =>
            return BuiltinCallResult::Matched(
              GlslType::Vec(ScalarKind::Float, d),
            )
          Unknown => return BuiltinCallResult::Matched(GlslType::Unknown)
          _ =>
            return BuiltinCallResult::Error(
              "'intBitsToFloat' expects int genType",
            )
        }
      }
    "uintBitsToFloat" =>
      if args.length() != 1 {
        return BuiltinCallResult::Error("'uintBitsToFloat' expects 1 argument")
      } else {
        match args[0] {
          Scalar(Uint) => return BuiltinCallResult::Matched(flt)
          Vec(Uint, d) =>
            return BuiltinCallResult::Matched(
              GlslType::Vec(ScalarKind::Float, d),
            )
          Unknown => return BuiltinCallResult::Matched(GlslType::Unknown)
          _ =>
            return BuiltinCallResult::Error(
              "'uintBitsToFloat' expects uint genType",
            )
        }
      }
    "packSnorm2x16" | "packUnorm2x16" | "packHalf2x16" =>
      if args.length() == 1 &&
        (has_unknown || args[0] == GlslType::Vec(ScalarKind::Float, 2)) {
        return BuiltinCallResult::Matched(GlslType::Scalar(ScalarKind::Uint))
      } else {
        return BuiltinCallResult::Error("'\{name}' expects a single vec2")
      }
    "unpackSnorm2x16" | "unpackUnorm2x16" | "unpackHalf2x16" =>
      if args.length() == 1 &&
        (has_unknown || args[0] == GlslType::Scalar(ScalarKind::Uint)) {
        return BuiltinCallResult::Matched(GlslType::Vec(ScalarKind::Float, 2))
      } else {
        return BuiltinCallResult::Error("'\{name}' expects a single uint")
      }
    "texture" | "textureLod" | "textureOffset" | "textureGrad" => {
      if args.length() < 2 {
        return BuiltinCallResult::Error(
          "'\{name}' requires at least sampler and coordinate arguments",
        )
      }
      if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Vec(ScalarKind::Float, 4))
      }
      match args[0] {
        Sampler(sk) => {
          let (ret_ty, coord_dim, _is_shadow) = sampler_result_and_coord_dim(sk)
          let expected_coord = GlslType::Vec(ScalarKind::Float, coord_dim)
          if args[1] != expected_coord {
            return BuiltinCallResult::Error(
              "'\{name}' coordinate for '\{args[0]}' must be '\{expected_coord}', got '\{args[1]}'",
            )
          }
          return BuiltinCallResult::Matched(ret_ty)
        }
        _ =>
          return BuiltinCallResult::Error(
            "first argument of '\{name}' must be a sampler, got '\{args[0]}'",
          )
      }
    }
    "texelFetch" => {
      if args.length() != 3 {
        return BuiltinCallResult::Error(
          "'texelFetch' expects (sampler, ivecP, int lod)",
        )
      }
      if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Vec(ScalarKind::Float, 4))
      }
      match args[0] {
        Sampler(sk) => {
          let (ret_ty, coord_dim, _) = sampler_result_and_coord_dim(sk)
          let expected_coord = GlslType::Vec(ScalarKind::Int, coord_dim)
          if args[1] != expected_coord || args[2] != int_t {
            return BuiltinCallResult::Error(
              "'texelFetch' expects (\{args[0]}, \{expected_coord}, int)",
            )
          }
          return BuiltinCallResult::Matched(ret_ty)
        }
        _ =>
          return BuiltinCallResult::Error(
            "first argument of 'texelFetch' must be a sampler",
          )
      }
    }
    "textureSize" => {
      if args.length() != 2 {
        return BuiltinCallResult::Error(
          "'textureSize' expects (sampler, int lod)",
        )
      }
      if has_unknown {
        return BuiltinCallResult::Matched(GlslType::Vec(ScalarKind::Int, 2))
      }
      match args[0] {
        Sampler(sk) => {
          if args[1] != int_t {
            return BuiltinCallResult::Error("'textureSize' lod must be int")
          }
          let dim = match sk {
            Sampler2D
            | ISampler2D
            | USampler2D
            | SamplerCube
            | ISamplerCube
            | USamplerCube
            | Sampler2DShadow
            | SamplerCubeShadow => 2
            _ => 3
          }
          return BuiltinCallResult::Matched(GlslType::Vec(ScalarKind::Int, dim))
        }
        _ =>
          return BuiltinCallResult::Error(
            "first argument of 'textureSize' must be a sampler",
          )
      }
    }
    "__method_length" =>
      if args.length() == 1 {
        match args[0] {
          Array(_, _) | Vec(_, _) | Mat(_, _) | Unknown =>
            return BuiltinCallResult::Matched(int_t)
          _ =>
            return BuiltinCallResult::Error(
              "'.length()' is only valid on arrays, vectors, and matrices",
            )
        }
      } else {
        return BuiltinCallResult::Error("'.length()' takes no arguments")
      }
    _ => {
      ignore(vec_dim_of)
      BuiltinCallResult::NotBuiltin
    }
  }
}

///|
/// Round `offset` up to the next multiple of `alignment`.
pub fn align_up(offset : Int32, alignment : Int32) -> Int32 {
  if alignment <= 1 {
    offset
  } else {
    let rem = offset % alignment
    if rem == 0 {
      offset
    } else {
      offset + (alignment - rem)
    }
  }
}

///|
/// OpenGL ES 3.00 `std140` layout metrics for a single type.
#derive(Eq, Debug)
pub(all) struct Std140Metrics {
  base_align : Int32
  byte_size : Int32
  array_stride : Int32
}

///|
/// Computed `std140` byte offset & size for one member of a uniform block.
#derive(Eq, Debug)
pub(all) struct Std140Member {
  name : String
  ty : GlslType
  offset : Int32
  size : Int32
  align : Int32
}

///|
/// Computed `std140` byte layout for an entire uniform block.
#derive(Eq, Debug)
pub(all) struct Std140Block {
  members : Array[Std140Member]
  total_size : Int32
}

///|
/// Compute OpenGL ES 3.00 §7.6.2.2 `std140` base alignment and byte size for a type.
pub fn std140_type_metrics(
  ty : GlslType,
  structs : Map[String, Array[(String, GlslType)]],
) -> Std140Metrics {
  match ty {
    Scalar(_) =>
      Std140Metrics::{ base_align: 4, byte_size: 4, array_stride: 16, }
    Vec(_, 2) =>
      Std140Metrics::{ base_align: 8, byte_size: 8, array_stride: 16, }
    Vec(_, 3) =>
      // Rule 2: 3-component vector has base alignment 4N = 16, size 12!
      Std140Metrics::{ base_align: 16, byte_size: 12, array_stride: 16, }
    Vec(_, 4) =>
      Std140Metrics::{ base_align: 16, byte_size: 16, array_stride: 16, }
    Mat(cols, _rows) =>
      // Rule 5: column-major matrix is an array of `cols` vec4-aligned column vectors
      Std140Metrics::{
        base_align: 16,
        byte_size: cols * 16,
        array_stride: cols * 16,
      }
    Array(elem, len) => {
      let em = std140_type_metrics(elem, structs)
      let stride = align_up(em.byte_size, align_up(em.base_align, 16))
      let count = if len > 0 { len } else { 1 }
      Std140Metrics::{
        base_align: align_up(em.base_align, 16),
        byte_size: stride * count,
        array_stride: stride,
      }
    }
    Struct(sname) =>
      match structs.get(sname) {
        Some(fields) => {
          let blk = std140_block_layout(fields, structs)
          let mut max_a = 16
          for m in blk.members {
            if m.align > max_a {
              max_a = m.align
            }
          }
          let align = align_up(max_a, 16)
          let size = align_up(blk.total_size, align)
          Std140Metrics::{
            base_align: align,
            byte_size: size,
            array_stride: size,
          }
        }
        None =>
          Std140Metrics::{ base_align: 16, byte_size: 16, array_stride: 16, }
      }
    _ => Std140Metrics::{ base_align: 4, byte_size: 4, array_stride: 16, }
  }
}

///|
/// Compute exact OpenGL ES 3.00 `std140` byte offsets for a sequence of uniform block members.
pub fn std140_block_layout(
  fields : Array[(String, GlslType)],
  structs : Map[String, Array[(String, GlslType)]],
) -> Std140Block {
  let members : Array[Std140Member] = []
  let mut cursor = 0
  for pair in fields {
    let (fname, fty) = pair
    let m = std140_type_metrics(fty, structs)
    let off = align_up(cursor, m.base_align)
    members.push(Std140Member::{
      name: fname,
      ty: fty,
      offset: off,
      size: m.byte_size,
      align: m.base_align,
    })
    cursor = off + m.byte_size
  }
  Std140Block::{ members, total_size: align_up(cursor, 16), }
}
