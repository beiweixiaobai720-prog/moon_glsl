///|
test "swizzle validation catches mixed sets, out-of-range, and duplicate components" {
  let v3 = @types.GlslType::Vec(@types.ScalarKind::Float, 3)
  let v2 = @types.GlslType::Vec(@types.ScalarKind::Float, 2)
  assert_eq(
    @types.check_swizzle(v3, "xyz"),
    @types.SwizzleResult::Valid(v3, false),
  )
  assert_eq(
    @types.check_swizzle(v3, "xx"),
    @types.SwizzleResult::Valid(v2, true),
  )
  match @types.check_swizzle(v3, "xr") {
    @types.SwizzleResult::Invalid(_) => ()
    _ => fail("expected mixed swizzle set error")
  }
  match @types.check_swizzle(v2, "z") {
    @types.SwizzleResult::Invalid(_) => ()
    _ => fail("expected out-of-range component error")
  }
}

///|
test "builtin function resolution enforces types and fragment-only derivatives" {
  let v3 = @types.GlslType::Vec(@types.ScalarKind::Float, 3)
  let v2 = @types.GlslType::Vec(@types.ScalarKind::Float, 2)
  let flt = @types.GlslType::Scalar(@types.ScalarKind::Float)
  let s2d = @types.GlslType::Sampler(@types.SamplerKind::Sampler2D)
  assert_eq(
    @types.resolve_builtin_call("dot", [v3, v3], true),
    @types.BuiltinCallResult::Matched(flt),
  )
  assert_eq(
    @types.resolve_builtin_call("texture", [s2d, v2], true),
    @types.BuiltinCallResult::Matched(
      @types.GlslType::Vec(@types.ScalarKind::Float, 4),
    ),
  )
  // dFdx is rejected in vertex stage, accepted in fragment stage
  match @types.resolve_builtin_call("dFdx", [v2], false) {
    @types.BuiltinCallResult::Error(_) => ()
    _ => fail("dFdx must be rejected in vertex stage")
  }
  assert_eq(
    @types.resolve_builtin_call("dFdx", [v2], true),
    @types.BuiltinCallResult::Matched(v2),
  )
}

///|
test "std140 layout obeys vec3 16-byte alignment with trailing scalar packing" {
  let fields = [
    ("uViewProj", @types.GlslType::Mat(4, 4)), // offset 0, size 64
    ("uCameraPos", @types.GlslType::Vec(@types.ScalarKind::Float, 3)), // offset 64, size 12, align 16
    ("uTime", @types.GlslType::Scalar(@types.ScalarKind::Float)), // offset 76! (packs into vec3 tail!)
    ("uNormalMat", @types.GlslType::Mat(3, 3)), // offset 80, size 48 (3 x 16)
    (
      "uWeights",
      @types.GlslType::Array(
        @types.GlslType::Scalar(@types.ScalarKind::Float),
        3,
      ),
    ), // offset 128, size 48 (stride 16)
  ]
  let layout = @types.std140_block_layout(fields, Map([]))
  assert_eq(layout.members[0].offset, 0)
  assert_eq(layout.members[1].offset, 64)
  assert_eq(layout.members[2].offset, 76)
  assert_eq(layout.members[3].offset, 80)
  assert_eq(layout.members[3].size, 48)
  assert_eq(layout.members[4].offset, 128)
  assert_eq(layout.members[4].size, 48)
  assert_eq(layout.total_size, 176)
}

///|
test "column-major square and rectangular matrices use one 16-byte column per stride" {
  for
    shape in [
      (2, 2, 32),
      (3, 3, 48),
      (2, 3, 32),
      (3, 2, 48),
      (4, 2, 64),
      (2, 4, 32),
    ] {
    let m = @types.std140_block_layout([("m", Mat(shape.0, shape.1))], Map([])).members[0]
    assert_eq(m.matrix_stride, 16)
    assert_eq(m.size, shape.2)
  }
}
