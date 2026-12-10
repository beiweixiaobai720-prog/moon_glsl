///|
/// 36-case GLSL ES 3.00 conformance suite cross-checked 36/36 against live
/// Chromium WebGL2 (`WebGL GLSL ES 3.00 (OpenGL ES GLSL ES 3.0 Chromium)`),
/// see `corpus/webgl2_cases.json` and `corpus/webgl2_parity_report.json`.
test "36-case WebGL2 GLSL ES 3.00 driver parity conformance suite" {
  let cases : Array[(String, @moon_glsl.ShaderStage, Bool, String)] = [
    (
      "P01_minimal_vertex",
      @moon_glsl.ShaderStage::Vertex,
      true,
      "#version 300 es\nlayout(location = 0) in vec3 aPos;\nvoid main() {\n  gl_Position = vec4(aPos, 1.0);\n}\n",
    ),
    (
      "P02_minimal_fragment",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision mediump float;\nout vec4 fragColor;\nvoid main() {\n  fragColor = vec4(1.0, 0.5, 0.25, 1.0);\n}\n",
    ),
    (
      "P03_std140_ubo_packing",
      @moon_glsl.ShaderStage::Vertex,
      true,
      "#version 300 es\nprecision highp float;\nlayout(std140) uniform SceneUBO {\n  mat4 uViewProj;\n  vec3 uCameraPos;\n  float uTime;\n  vec3 uFogColor;\n  float uFogDensity;\n} scene;\nlayout(location = 0) in vec3 aPos;\nout vec3 vWorld;\nvoid main() {\n  vWorld = aPos + scene.uCameraPos * 0.0 + scene.uFogColor * scene.uFogDensity + vec3(scene.uTime);\n  gl_Position = scene.uViewProj * vec4(aPos, 1.0);\n}\n",
    ),
    (
      "P04_non_square_matrices",
      @moon_glsl.ShaderStage::Vertex,
      true,
      "#version 300 es\nprecision highp float;\nuniform mat3x4 uA;\nuniform mat4x3 uB;\nlayout(location = 0) in vec3 aPos;\nvoid main() {\n  mat4 m = uA * uB;\n  vec4 v = uA * aPos;\n  gl_Position = m * v;\n}\n",
    ),
    (
      "P05_derivatives_and_discard",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nin vec2 vUv;\nout vec4 fragColor;\nvoid main() {\n  vec2 fw = fwidth(vUv);\n  vec2 dx = dFdx(vUv);\n  vec2 dy = dFdy(vUv);\n  if (length(fw) < 0.0) { discard; }\n  fragColor = vec4(dx + dy, 0.0, 1.0);\n}\n",
    ),
    (
      "P06_texture_fetch_and_size",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nuniform sampler2D uTex;\nin vec2 vUv;\nout vec4 fragColor;\nvoid main() {\n  ivec2 sz = textureSize(uTex, 0);\n  ivec2 px = ivec2(int(vUv.x * float(sz.x)), int(vUv.y * float(sz.y)));\n  fragColor = texelFetch(uTex, px, 0);\n}\n",
    ),
    (
      "P07_shadow_and_cubemap",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nuniform highp sampler2DShadow uShadow;\nuniform samplerCube uEnv;\nin vec3 vDir;\nout vec4 fragColor;\nvoid main() {\n  float s = texture(uShadow, vDir);\n  vec3 env = texture(uEnv, normalize(vDir)).rgb;\n  fragColor = vec4(env * s, 1.0);\n}\n",
    ),
    (
      "P08_flat_integer_varying",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nflat in int vMatId;\nout vec4 fragColor;\nvoid main() {\n  float c = vMatId == 1 ? 1.0 : 0.25;\n  fragColor = vec4(c, c, c, 1.0);\n}\n",
    ),
    (
      "P09_structs_and_overloads",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nstruct Light { vec3 dir; vec3 color; };\nin vec3 vNormal;\nout vec4 fragColor;\nvec3 evalLight(Light l, vec3 n) {\n  return l.color * max(dot(normalize(n), normalize(l.dir)), 0.0);\n}\nvec3 evalLight(vec3 n) {\n  return evalLight(Light(vec3(0.0, 1.0, 0.0), vec3(1.0)), n);\n}\nvoid main() {\n  fragColor = vec4(evalLight(vNormal), 1.0);\n}\n",
    ),
    (
      "P10_control_flow_switch_loops",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nuniform int uMode;\nout vec4 fragColor;\nvoid main() {\n  float acc = 0.0;\n  for (int i = 0; i < 4; i++) {\n    if (i == 2) { continue; }\n    acc += float(i) * 0.1;\n  }\n  switch (uMode) {\n    case 0: acc += 0.2; break;\n    default: acc += 0.5; break;\n  }\n  fragColor = vec4(vec3(acc), 1.0);\n}\n",
    ),
    (
      "P11_preproc_macros_and_conditionals",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\n#define GAIN 2\n#define SCALE(x, k) ((x) * float(k))\n#if defined(GL_ES) && (GAIN >= 2)\nconst float K = 0.5;\n#else\nconst float K = 1.0;\n#endif\nout vec4 fragColor;\nvoid main() {\n  fragColor = vec4(vec3(SCALE(K, GAIN)), 1.0);\n}\n",
    ),
    (
      "P12_pack_unpack_and_bitcasts",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nin vec2 vUv;\nout vec4 fragColor;\nvoid main() {\n  uint p = packUnorm2x16(clamp(vUv, 0.0, 1.0));\n  vec2 u = unpackUnorm2x16(p);\n  int bits = floatBitsToInt(u.x);\n  float back = intBitsToFloat(bits);\n  fragColor = vec4(back, u.y, 0.0, 1.0);\n}\n",
    ),
    (
      "P13_vertex_instancing_builtins",
      @moon_glsl.ShaderStage::Vertex,
      true,
      "#version 300 es\nprecision highp float;\nlayout(location = 0) in vec3 aPos;\nvoid main() {\n  float offset = float(gl_VertexID + gl_InstanceID) * 0.01;\n  gl_PointSize = 4.0;\n  gl_Position = vec4(aPos + vec3(offset, 0.0, 0.0), 1.0);\n}\n",
    ),
    (
      "P14_fragment_builtins_depth",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nout vec4 fragColor;\nvoid main() {\n  vec3 c = gl_FrontFacing ? vec3(gl_PointCoord, 1.0) : vec3(gl_FragCoord.xy * 0.001, 0.0);\n  gl_FragDepth = 0.5;\n  fragColor = vec4(c, 1.0);\n}\n",
    ),
    (
      "P15_vector_relational_builtins",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nin vec3 vPos;\nout vec4 fragColor;\nvoid main() {\n  bvec3 mask = greaterThan(vPos, vec3(0.0));\n  vec3 picked = mix(vec3(0.1), vec3(0.9), mask);\n  float flag = any(not(mask)) ? 1.0 : 0.0;\n  fragColor = vec4(picked, flag);\n}\n",
    ),
    (
      "P16_matrix_ops_and_indexing",
      @moon_glsl.ShaderStage::Vertex,
      true,
      "#version 300 es\nprecision highp float;\nuniform mat4 uModel;\nlayout(location = 0) in vec3 aPos;\nout vec3 vNorm;\nvoid main() {\n  mat3 normalMat = transpose(inverse(mat3(uModel)));\n  float det = determinant(normalMat);\n  vNorm = normalMat * aPos + vec3(det * 0.0) + uModel[0].xyz;\n  gl_Position = uModel * vec4(aPos, 1.0);\n}\n",
    ),
    (
      "P17_array_constructor_and_length",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nout vec4 fragColor;\nvoid main() {\n  float weights[3] = float[3](0.2, 0.5, 0.3);\n  float sum = 0.0;\n  for (int i = 0; i < weights.length(); i++) {\n    sum += weights[i];\n  }\n  fragColor = vec4(vec3(sum), 1.0);\n}\n",
    ),
    (
      "P18_song_twilight_aces_fragment",
      @moon_glsl.ShaderStage::Fragment,
      true,
      "#version 300 es\nprecision highp float;\nuniform vec3 uHorizonColor;\nuniform float uExposure;\nin vec2 vUv;\nin vec3 vNormal;\nout vec4 fragColor;\nvec3 aces(vec3 x) {\n  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);\n}\nvoid main() {\n  vec3 n = normalize(vNormal);\n  float sky = smoothstep(0.0, 1.0, vUv.y);\n  vec3 col = mix(uHorizonColor, vec3(0.11, 0.25, 0.29), sky) * (0.6 + 0.4 * max(n.y, 0.0));\n  fragColor = vec4(aces(col * uExposure), 1.0);\n}\n",
    ),
    (
      "N01_implicit_int_to_float_init",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nout vec4 fragColor;\nvoid main() {\n  float x = 1;\n  fragColor = vec4(x);\n}\n",
    ),
    (
      "N02_implicit_int_float_add",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nout vec4 fragColor;\nvoid main() {\n  float x = 1.0 + 2;\n  fragColor = vec4(x);\n}\n",
    ),
    (
      "N03_missing_fragment_float_precision",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nout vec4 fragColor;\nvoid main() {\n  float x = 1.0;\n  fragColor = vec4(x);\n}\n",
    ),
    (
      "N04_discard_in_vertex",
      @moon_glsl.ShaderStage::Vertex,
      false,
      "#version 300 es\nvoid main() {\n  discard;\n  gl_Position = vec4(0.0);\n}\n",
    ),
    (
      "N05_dfdx_in_vertex",
      @moon_glsl.ShaderStage::Vertex,
      false,
      "#version 300 es\nlayout(location = 0) in vec3 aPos;\nvoid main() {\n  vec3 d = dFdx(aPos);\n  gl_Position = vec4(d, 1.0);\n}\n",
    ),
    (
      "N06_gl_fragcoord_in_vertex",
      @moon_glsl.ShaderStage::Vertex,
      false,
      "#version 300 es\nvoid main() {\n  gl_Position = gl_FragCoord;\n}\n",
    ),
    (
      "N07_gl_position_in_fragment",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nout vec4 fragColor;\nvoid main() {\n  fragColor = gl_Position;\n}\n",
    ),
    (
      "N08_assign_to_const",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nout vec4 fragColor;\nvoid main() {\n  const float k = 1.0;\n  k = 2.0;\n  fragColor = vec4(k);\n}\n",
    ),
    (
      "N09_assign_to_uniform",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nuniform float uTime;\nout vec4 fragColor;\nvoid main() {\n  uTime = 1.0;\n  fragColor = vec4(uTime);\n}\n",
    ),
    (
      "N10_assign_to_input",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nin vec2 vUv;\nout vec4 fragColor;\nvoid main() {\n  vUv = vec2(0.0);\n  fragColor = vec4(vUv, 0.0, 1.0);\n}\n",
    ),
    (
      "N11_mixed_swizzle_sets",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nin vec4 vCol;\nout vec4 fragColor;\nvoid main() {\n  vec2 bad = vCol.xr;\n  fragColor = vec4(bad, 0.0, 1.0);\n}\n",
    ),
    (
      "N12_swizzle_out_of_range",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nin vec2 vUv;\nout vec4 fragColor;\nvoid main() {\n  float z = vUv.z;\n  fragColor = vec4(z);\n}\n",
    ),
    (
      "N13_duplicate_lvalue_swizzle",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nout vec4 fragColor;\nvoid main() {\n  vec3 c = vec3(0.0);\n  c.xx = vec2(1.0);\n  fragColor = vec4(c, 1.0);\n}\n",
    ),
    (
      "N14_vector_relational_operator",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nin vec3 vPos;\nout vec4 fragColor;\nvoid main() {\n  bool b = vPos < vec3(1.0);\n  fragColor = vec4(b ? 1.0 : 0.0);\n}\n",
    ),
    (
      "N15_cross_wrong_dimension",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nin vec2 vUv;\nout vec4 fragColor;\nvoid main() {\n  vec3 c = cross(vUv, vUv);\n  fragColor = vec4(c, 1.0);\n}\n",
    ),
    (
      "N16_missing_main",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nfloat helper(float x) { return x * 2.0; }\n",
    ),
    (
      "N17_legacy_attribute_keyword",
      @moon_glsl.ShaderStage::Vertex,
      false,
      "#version 300 es\nattribute vec3 aPos;\nvoid main() {\n  gl_Position = vec4(aPos, 1.0);\n}\n",
    ),
    (
      "N18_break_outside_loop",
      @moon_glsl.ShaderStage::Fragment,
      false,
      "#version 300 es\nprecision highp float;\nout vec4 fragColor;\nvoid main() {\n  break;\n  fragColor = vec4(1.0);\n}\n",
    ),
  ]
  for tc in cases {
    let (id, stage, expect_valid, src) = tc
    let rep = @moon_glsl.analyze(src, stage)
    if rep.is_ok() != expect_valid {
      fail(
        "conformance mismatch on \{id}: expected valid=\{expect_valid}, got is_ok=\{rep.is_ok()}, diag_count=\{rep.diagnostics.length()}",
      )
    }
    if id == "P03_std140_ubo_packing" {
      // Exact parity against Chromium ANGLE WebGL2 gl.UNIFORM_OFFSET / UNIFORM_BLOCK_DATA_SIZE
      let blk = rep.reflection.uniform_blocks[0]
      assert_eq(blk.total_bytes, 96)
      assert_eq(blk.members[0].offset, 0)
      assert_eq(blk.members[1].offset, 64)
      assert_eq(blk.members[2].offset, 76)
      assert_eq(blk.members[3].offset, 80)
      assert_eq(blk.members[4].offset, 92)
    }
  }
}
