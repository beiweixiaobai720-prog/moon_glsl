///|
test "module version and shader stages" {
  assert_eq(@moon_glsl.version(), "0.1.0")
  assert_eq(
    @moon_glsl.ShaderStage::Vertex == @moon_glsl.ShaderStage::Fragment,
    false,
  )
  inspect(@moon_glsl.ShaderStage::Vertex, content="vertex")
  inspect(@moon_glsl.ShaderStage::Fragment, content="fragment")
}
