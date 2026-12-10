///|
test "valid fragment shader with precision, lighting, and texture passes with zero diagnostics" {
  let src =
    #|precision highp float;
    #|uniform sampler2D uAlbedo;
    #|uniform vec3 uLightDir;
    #|in vec2 vUv;
    #|in vec3 vNormal;
    #|out vec4 fragColor;
    #|vec3 toneMap(vec3 c) {
    #|  return c / (c + vec3(1.0));
    #|}
    #|void main() {
    #|  vec3 n = normalize(vNormal);
    #|  float ndl = max(dot(n, normalize(uLightDir)), 0.0);
    #|  vec4 tex = texture(uAlbedo, vUv);
    #|  if (tex.a < 0.01) { discard; }
    #|  fragColor = vec4(toneMap(tex.rgb * (0.2 + 0.8 * ndl)), tex.a);
    #|}
  let parsed = @parser.parse_source(src)
  assert_eq(parsed.diagnostics.length(), 0)
  let checked = @checker.check(parsed.unit, @checker.Stage::Fragment)
  assert_eq(checked.diagnostics.length(), 0)
}

///|
test "checker rejects implicit int-to-float, missing fragment precision, and duplicate lvalue swizzle" {
  let bad =
    #|in vec3 vPos;
    #|out vec4 fragColor;
    #|void main() {
    #|  float x = 1;
    #|  vec3 c = vPos;
    #|  c.xx = vec2(1.0);
    #|  fragColor = vec4(c, x);
    #|}
  let parsed = @parser.parse_source(bad)
  let checked = @checker.check(parsed.unit, @checker.Stage::Fragment)
  let codes = checked.diagnostics.map(fn(d) { d.code })
  assert_eq(codes.contains("E301"), true) // float x = 1
  assert_eq(codes.contains("E302"), true) // missing fragment float precision
  assert_eq(codes.contains("E307"), true) // c.xx l-value duplicate
}

///|
test "checker rejects fragment-only discard/dFdx/gl_FragCoord in vertex shader" {
  let bad_vs =
    #|in vec3 aPos;
    #|void main() {
    #|  vec4 f = gl_FragCoord;
    #|  vec3 d = dFdx(aPos);
    #|  if (f.x > 0.0) { discard; }
    #|  gl_Position = vec4(aPos + d, 1.0);
    #|}
  let parsed = @parser.parse_source(bad_vs)
  let checked = @checker.check(parsed.unit, @checker.Stage::Vertex)
  let codes = checked.diagnostics.map(fn(d) { d.code })
  assert_eq(codes.contains("E305"), true) // gl_FragCoord in vertex
  assert_eq(codes.contains("E304"), true) // dFdx in vertex
  assert_eq(codes.contains("E303"), true) // discard in vertex
}
