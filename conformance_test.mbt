///|
test "WebGL2 corpus verdicts" {
  let failures : Array[String] = []
  for tc in corpus_cases() {
    let (id, stage, expect_valid, src) = tc
    let rep = @moon_glsl.analyze(src, stage)
    if rep.is_ok() != expect_valid {
      failures.push(
        "conformance mismatch on \{id}: expected valid=\{expect_valid}, got is_ok=\{rep.is_ok()}, \{rep.render_diagnostics(src)}",
      )
    }
    if expect_valid {
      match @moon_glsl.format_shader(src) {
        Ok(formatted) => {
          if @moon_glsl.format_shader(formatted) != Ok(formatted) {
            failures.push("\{id}: non-idempotent format")
          }
          let r = @moon_glsl.analyze(formatted, stage)
          if !r.is_ok() {
            failures.push("\{id} formatted: " + r.render_diagnostics(formatted))
          }
        }
        Err(_) => failures.push("\{id}: could not format")
      }
      match @moon_glsl.minify_shader(src) {
        Ok(m) => {
          let r = @moon_glsl.analyze(m.code, stage)
          if !r.is_ok() {
            failures.push("\{id} minified: " + r.render_diagnostics(m.code))
          }
        }
        Err(_) => failures.push("\{id}: could not minify")
      }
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
  if !failures.is_empty() {
    fail(failures.join("\n"))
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

///|
test "ANGLE varying link pairs" {
  for tc in corpus_links() {
    let r = @moon_glsl.link_program(tc.1, tc.2)
    assert_true(r.vertex.is_ok() && r.fragment.is_ok(), msg=tc.0)
    assert_eq(r.is_ok(), tc.3, msg=tc.0)
    if tc.0 == "standalone_invariant" {
      assert_true(r.vertex.reflection.outputs[0].invariant)
    }
    if tc.0 == "centroid_fragment" {
      assert_true(r.fragment.reflection.inputs[0].centroid)
    }
  }
}
