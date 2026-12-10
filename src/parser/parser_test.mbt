///|
test "parses complete WebGL2 vertex shader with layout, UBO, struct, and main" {
  let src =
    #|precision highp float;
    #|layout(std140) uniform Scene {
    #|  mat4 uViewProj;
    #|  vec3 uCameraPos;
    #|  float uTime;
    #|} scene;
    #|struct VertexOut {
    #|  vec3 worldPos;
    #|  vec2 uv;
    #|};
    #|layout(location = 0) in vec3 aPos;
    #|layout(location = 1) in vec2 aUv;
    #|out vec3 vWorldPos;
    #|out vec2 vUv;
    #|void main() {
    #|  VertexOut o = VertexOut(aPos, aUv);
    #|  vWorldPos = o.worldPos;
    #|  vUv = o.uv;
    #|  gl_Position = scene.uViewProj * vec4(aPos, 1.0);
    #|}
  let res = @parser.parse_source(src)
  assert_eq(res.diagnostics.length(), 0)
  assert_eq(res.unit.decls.length(), 8)
  match res.unit.decls[1] {
    @ast.Decl::InterfaceBlock(qual, bname, fields, inst, _, _) => {
      assert_eq(qual.has_layout_flag("std140"), true)
      assert_eq(bname, "Scene")
      assert_eq(fields.length(), 3)
      assert_eq(inst, Some("scene"))
    }
    _ => fail("expected InterfaceBlock")
  }
}

///|
test "parses control flow: for, while, do-while, switch, ternary, and precedence" {
  let src =
    #|precision mediump float;
    #|int pick(int k) {
    #|  int acc = 0;
    #|  for (int i = 0; i < 4; i++) {
    #|    acc += i * 2 + 1;
    #|  }
    #|  switch (k) {
    #|    case 0:
    #|      return acc;
    #|    default:
    #|      return k > 1 ? acc : -acc;
    #|  }
    #|}
    #|void main() {
    #|  int x = pick(2);
    #|  while (x > 0) { x--; }
    #|  do { x++; } while (x < 1);
    #|}
  let res = @parser.parse_source(src)
  assert_eq(res.diagnostics.length(), 0)
  assert_eq(res.unit.decls.length(), 3)
}

///|
test "parser recovers cleanly from syntax error and reports span" {
  let bad =
    #|precision highp float;
    #|void main() {
    #|  float a = 1.0 + ;
    #|  float b = 2.0;
    #|}
  let res = @parser.parse_source(bad)
  assert_eq(res.diagnostics.length() >= 1, true)
  assert_eq(res.diagnostics[0].span.start.line, 3)
}
