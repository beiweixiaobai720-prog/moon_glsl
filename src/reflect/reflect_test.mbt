///|
test "reflect extracts attributes, std140 UBO byte layout, reachability, and JSON" {
  let vs =
    #|precision highp float;
    #|layout(std140) uniform FrameData {
    #|  mat4 uViewProj;
    #|  vec3 uSunDir;
    #|  float uTime;
    #|} frame;
    #|layout(location = 0) in vec3 aPos;
    #|layout(location = 1) in vec2 aUv;
    #|out vec2 vUv;
    #|float helper(float t) { return sin(t); }
    #|float deadHelper(float t) { return cos(t); }
    #|void main() {
    #|  vUv = aUv + vec2(helper(frame.uTime), 0.0);
    #|  gl_Position = frame.uViewProj * vec4(aPos, 1.0);
    #|}
  let parsed = @parser.parse_source(vs)
  let checked = @checker.check(parsed.unit, @checker.Stage::Vertex)
  assert_eq(checked.diagnostics.length(), 0)
  let r = @reflect.reflect(parsed.unit, used_globals=checked.used_globals)
  assert_eq(r.inputs.length(), 2)
  assert_eq(r.inputs[0].location, Some(0))
  assert_eq(r.inputs[1].location, Some(1))
  assert_eq(r.uniform_blocks.length(), 1)
  assert_eq(r.uniform_blocks[0].total_bytes, 80)
  assert_eq(r.uniform_blocks[0].members[2].offset, 76)
  // Reachability: main + helper reachable, deadHelper unreachable
  assert_eq(r.functions.length(), 3)
  assert_eq(r.functions[0].reachable_from_main, true)
  assert_eq(r.functions[1].reachable_from_main, false)
  assert_eq(r.functions[2].reachable_from_main, true)
  let js = r.to_json()
  assert_eq(js.contains("\"totalBytes\":80"), true)
  assert_eq(js.contains("\"name\":\"FrameData\""), true)
}

///|
test "stage linker catches missing varyings, type mismatches, and non-flat integer varyings" {
  let vs =
    #|precision highp float;
    #|layout(location = 0) in vec3 aPos;
    #|out vec2 vUv;
    #|out int vMatId;
    #|out vec3 vUnused;
    #|void main() {
    #|  vUv = aPos.xy;
    #|  vMatId = 1;
    #|  vUnused = aPos;
    #|  gl_Position = vec4(aPos, 1.0);
    #|}
  let fs =
    #|precision highp float;
    #|in vec3 vUv;
    #|in vec3 vMissingNormal;
    #|in int vMatId;
    #|out vec4 fragColor;
    #|void main() {
    #|  fragColor = vec4(vUv + vMissingNormal, float(vMatId));
    #|}
  let vp = @parser.parse_source(vs)
  let fp = @parser.parse_source(fs)
  let vr = @reflect.reflect(vp.unit)
  let fr = @reflect.reflect(fp.unit)
  let link = @reflect.link_stages(vr, fr)
  let codes = link.diagnostics.map(fn(d) { d.code })
  assert_eq(codes.contains("E401"), true) // missing vMissingNormal
  assert_eq(codes.contains("E402"), true) // vUv vec2 vs vec3
  assert_eq(codes.contains("E403"), true) // integer varying without flat
  assert_eq(codes.contains("W401"), true) // unused vUnused
}
