///|
test "WebGL2 corpus verdicts" {
  for tc in corpus_cases() {
    let (id, stage, expect_valid, src) = tc
    let rep = @moon_glsl.analyze(src, stage)
    if rep.is_ok() != expect_valid {
      fail(
        "conformance mismatch on \{id}: expected valid=\{expect_valid}, got is_ok=\{rep.is_ok()}, \{rep.render_diagnostics(src)}",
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

///|
test "WebGL2 reflection layout oracle" {
  for tc in corpus_cases() {
    if tc.0 == "P03_std140_ubo_packing" || tc.0 == "P19_complex_pbr_ubo" {
      let r = @moon_glsl.analyze(tc.3, tc.1)
      assert_true(r.is_ok(), msg=r.render_diagnostics(tc.3))
      println("UBO_REFLECTION " + r.reflection.to_json())
      if tc.0 == "P19_complex_pbr_ubo" {
        let block = r.reflection.uniform_blocks[0]
        let lights = block.members[0]
        assert_eq(block.total_bytes, 320)
        assert_eq(lights.array_stride, 112)
        let warp = lights.children[0]
        for i = 0; i < 2; i = i + 1 {
          let base = lights.offset + i * lights.array_stride
          let actual = [
            base + warp.offset + warp.children[0].offset,
            base + warp.offset + warp.children[1].offset,
            base + lights.children[1].offset,
            base + lights.children[2].offset,
            base + lights.children[3].offset,
          ]
          assert_eq(
            actual,
            if i == 0 {
              [0, 32, 48, 96, 108]
            } else {
              [112, 144, 160, 208, 220]
            },
          )
        }
        assert_eq(warp.children[0].matrix_stride, 16)
        assert_eq(lights.children[1].matrix_stride, 16)
        assert_eq(block.members[1].offset, 224)
        assert_eq(block.members[1].array_stride, 16)
        assert_eq(block.members[2].offset, 272)
        assert_eq(block.members[2].matrix_stride, 16)
      }
    }
  }
}
