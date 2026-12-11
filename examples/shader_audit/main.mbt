///|
fn main {
  let vertex_src =
    #|#version 300 es
    #|precision highp float;
    #|layout(std140) uniform SceneUBO {
    #|  mat4 uViewProj;
    #|  vec3 uCameraPos;
    #|  float uTime;
    #|  vec3 uFogColor;
    #|  float uFogDensity;
    #|} scene;
    #|layout(location = 0) in vec3 aPosition;
    #|layout(location = 1) in vec3 aNormal;
    #|layout(location = 2) in vec2 aTexCoord;
    #|out vec3 vWorldPos;
    #|out vec3 vNormal;
    #|out vec2 vUv;
    #|void main() {
    #|  vWorldPos = aPosition;
    #|  vNormal = aNormal;
    #|  vUv = aTexCoord;
    #|  gl_Position = scene.uViewProj * vec4(aPosition, 1.0);
    #|}
  let fragment_src =
    #|#version 300 es
    #|precision highp float;
    #|layout(std140) uniform SceneUBO {
    #|  mat4 uViewProj;
    #|  vec3 uCameraPos;
    #|  float uTime;
    #|  vec3 uFogColor;
    #|  float uFogDensity;
    #|} scene;
    #|uniform sampler2D uPaperGrain;
    #|in vec3 vWorldPos;
    #|in vec3 vNormal;
    #|in vec2 vUv;
    #|out vec4 fragColor;
    #|vec3 acesToneMap(vec3 color) {
    #|  return clamp((color * (2.51 * color + 0.03)) / (color * (2.43 * color + 0.59) + 0.14), 0.0, 1.0);
    #|}
    #|void main() {
    #|  vec3 normalDir = normalize(vNormal);
    #|  vec3 viewDir = normalize(scene.uCameraPos - vWorldPos);
    #|  float rim = pow(1.0 - max(dot(normalDir, viewDir), 0.0), 3.0);
    #|  vec2 screenUv = gl_FragCoord.xy * 0.002;
    #|  float grain = texture(uPaperGrain, screenUv).r;
    #|  vec3 duskBase = mix(vec3(0.11, 0.24, 0.28), vec3(0.76, 0.54, 0.30), rim);
    #|  #ifdef USE_FOG
    #|  float dist = length(scene.uCameraPos - vWorldPos);
    #|  float fogAmt = 1.0 - exp(-dist * scene.uFogDensity);
    #|  duskBase = mix(duskBase, scene.uFogColor, clamp(fogAmt, 0.0, 1.0));
    #|  #endif
    #|  fragColor = vec4(acesToneMap(duskBase * (0.9 + 0.2 * grain)), 1.0);
    #|}
  println("=== moon_glsl Shader Audit Demo (v\{@moon_glsl.version()}) ===")
  let prog = @moon_glsl.link_program(vertex_src, fragment_src, defines={
    "USE_FOG": "1",
  })
  println("Program OK: \{prog.is_ok()}")
  println("Linked varyings: \{prog.link.varyings.length()}")
  for v in prog.link.varyings {
    println("  - varying \{v.name} : \{v.ty}")
  }
  for blk in prog.vertex.reflection.uniform_blocks {
    println(
      "UBO \{blk.block_name} (\{blk.packing}, total=\{blk.total_bytes} bytes):",
    )
    for m in blk.members {
      println(
        "  - \{m.name} : \{m.ty} @ offset=\{m.offset}, size=\{m.size}, align=\{m.align}",
      )
    }
  }
  match @moon_glsl.minify_shader(fragment_src, defines={ "USE_FOG": "1" }) {
    Ok(mini) => {
      let saved = fragment_src.length() - mini.code.length()
      println(
        "Minified fragment: \{fragment_src.length()} -> \{mini.code.length()} chars (saved \{saved}, renamed \{mini.renamed_symbols} symbols)",
      )
    }
    Err(_) => println("Minification failed unexpectedly")
  }
  println("\n--- WebGPU WGSL and resource bindings ---")
  match @moon_glsl.to_wgsl(fragment_src, Fragment, defines={ "USE_FOG": "1" }) {
    Ok(w) => {
      println(w.code[:w.code.length().min(640)])
      println(w.bindings_to_json())
    }
    Err(ds) =>
      for d in ds {
        println(d)
      }
  }
  println("\n--- Offline WebGL2 Bug-Catch Demo ---")
  let buggy =
    #|#version 300 es
    #|in vec2 vUv;
    #|out vec4 fragColor;
    #|void main() {
    #|  float exposure = 1;
    #|  vec3 col = vec3(vUv, exposure);
    #|  col.xx = vec2(0.5);
    #|  fragColor = vec4(col, 1.0);
    #|}
  let bad_rep = @moon_glsl.analyze(buggy, @moon_glsl.ShaderStage::Fragment)
  println("Buggy shader errors detected: \{bad_rep.errors().length()}")
  println(bad_rep.render_diagnostics(buggy))
}
