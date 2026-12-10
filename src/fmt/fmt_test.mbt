///|
test "format_unit roundtrips cleanly through parser and semantic checker" {
  let src =
    #|precision highp float;
    #|uniform vec3 uColor;
    #|in vec2 vUv;
    #|out vec4 fragColor;
    #|vec3 computeGlow(vec3 baseColor, float intensity) {
    #|  float factor = clamp(intensity, 0.0, 1.0);
    #|  return baseColor * factor;
    #|}
    #|void main() {
    #|  vec3 glow = computeGlow(uColor, vUv.x);
    #|  fragColor = vec4(glow, 1.0);
    #|}
  let p1 = @parser.parse_source(src)
  assert_eq(p1.diagnostics.length(), 0)
  let formatted = @fmt.format_unit(p1.unit, version_header="")
  let p2 = @parser.parse_source(formatted)
  assert_eq(p2.diagnostics.length(), 0)
  let c2 = @checker.check(p2.unit, @checker.Stage::Fragment)
  assert_eq(c2.diagnostics.length(), 0)
}

///|
test "minify_unit preserves external interfaces while shrinking locals and passing re-check" {
  let src =
    #|precision highp float;
    #|uniform vec3 uAccentColor;
    #|in vec2 vTexCoord;
    #|out vec4 fragColor;
    #|vec3 applyAtmosphericFog(vec3 surfaceRadiance, float fogFactor) {
    #|  vec3 duskHorizonColor = vec3(0.42, 0.31, 0.27);
    #|  return mix(surfaceRadiance, duskHorizonColor, clamp(fogFactor, 0.0, 1.0));
    #|}
    #|void main() {
    #|  float radialDistance = length(vTexCoord - vec2(0.5));
    #|  vec3 shaded = applyAtmosphericFog(uAccentColor, radialDistance);
    #|  fragColor = vec4(shaded, 1.0);
    #|}
  let p1 = @parser.parse_source(src)
  let m = @fmt.minify_unit(p1.unit, version_header="")
  assert_eq(m.code.length() < src.length(), true)
  assert_eq(m.renamed_symbols >= 5, true)
  // External interface names MUST survive untouched
  assert_eq(m.code.contains("uAccentColor"), true)
  assert_eq(m.code.contains("vTexCoord"), true)
  assert_eq(m.code.contains("fragColor"), true)
  assert_eq(m.code.contains("void main()"), true)
  // Minified output must re-parse and type-check with zero diagnostics!
  let p2 = @parser.parse_source(m.code)
  assert_eq(p2.diagnostics.length(), 0)
  let c2 = @checker.check(p2.unit, @checker.Stage::Fragment)
  assert_eq(c2.diagnostics.length(), 0)
}
