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
