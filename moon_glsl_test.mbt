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

///|
test "end-to-end WebGL2 PBR program with #ifdef variants, std140 UBO, and stage linking" {
  let vs =
    #|#version 300 es
    #|precision highp float;
    #|layout(std140) uniform CameraBlock {
    #|  mat4 uViewProj;
    #|  vec3 uEyePos;
    #|  float uTime;
    #|} cam;
    #|layout(location = 0) in vec3 aPos;
    #|layout(location = 1) in vec3 aNormal;
    #|layout(location = 2) in vec2 aUv;
    #|out vec3 vWorldPos;
    #|out vec3 vNormal;
    #|out vec2 vUv;
    #|#ifdef USE_TANGENT
    #|layout(location = 3) in vec4 aTangent;
    #|out vec3 vTangent;
    #|#endif
    #|void main() {
    #|  vWorldPos = aPos;
    #|  vNormal = aNormal;
    #|  vUv = aUv;
    #|  #ifdef USE_TANGENT
    #|  vTangent = aTangent.xyz;
    #|  #endif
    #|  gl_Position = cam.uViewProj * vec4(aPos, 1.0);
    #|}
  let fs =
    #|#version 300 es
    #|precision highp float;
    #|layout(std140) uniform CameraBlock {
    #|  mat4 uViewProj;
    #|  vec3 uEyePos;
    #|  float uTime;
    #|} cam;
    #|uniform sampler2D uAlbedoMap;
    #|in vec3 vWorldPos;
    #|in vec3 vNormal;
    #|in vec2 vUv;
    #|#ifdef USE_TANGENT
    #|in vec3 vTangent;
    #|#endif
    #|out vec4 fragColor;
    #|vec3 acesFilm(vec3 x) {
    #|  float a = 2.51;
    #|  float b = 0.03;
    #|  float c = 2.43;
    #|  float d = 0.59;
    #|  float e = 0.14;
    #|  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
    #|}
    #|void main() {
    #|  vec3 N = normalize(vNormal);
    #|  vec3 V = normalize(cam.uEyePos - vWorldPos);
    #|  vec3 base = texture(uAlbedoMap, vUv).rgb;
    #|  float fresnel = pow(1.0 - max(dot(N, V), 0.0), 5.0);
    #|  #ifdef USE_TANGENT
    #|  base += abs(normalize(vTangent)) * 0.05;
    #|  #endif
    #|  vec3 lit = base * (0.25 + 0.75 * fresnel);
    #|  fragColor = vec4(acesFilm(lit), 1.0);
    #|}
  // Variant A: default (no USE_TANGENT)
  let prog_a = @moon_glsl.link_program(vs, fs)
  assert_eq(prog_a.is_ok(), true)
  assert_eq(prog_a.link.varyings.length(), 3)
  assert_eq(prog_a.vertex.reflection.uniform_blocks[0].total_bytes, 80)
  // Variant B: USE_TANGENT enabled
  let prog_b = @moon_glsl.link_program(vs, fs, defines={ "USE_TANGENT": "1" })
  assert_eq(prog_b.is_ok(), true)
  assert_eq(prog_b.link.varyings.length(), 4)
  // Format + Minify roundtrip on real shader
  match @moon_glsl.minify_shader(fs) {
    Ok(mini) => {
      assert_eq(mini.code.length() < fs.length(), true)
      let rechecked = @moon_glsl.analyze(
        mini.code,
        @moon_glsl.ShaderStage::Fragment,
      )
      assert_eq(rechecked.is_ok(), true)
    }
    Err(_) => fail("minification unexpectedly failed")
  }
}

///|
test "format_shader preserves version header and canonical structure" {
  let src =
    #|#version 300 es
    #|precision mediump float;
    #|out vec4 o;
    #|void main(){o=vec4(1.0,0.5,0.2,1.0);}
  match @moon_glsl.format_shader(src) {
    Ok(formatted) => {
      assert_eq(formatted.has_prefix("#version 300 es\n"), true)
      let rep = @moon_glsl.analyze(formatted, @moon_glsl.ShaderStage::Fragment)
      assert_eq(rep.is_ok(), true)
    }
    Err(_) => fail("format_shader failed")
  }
}
