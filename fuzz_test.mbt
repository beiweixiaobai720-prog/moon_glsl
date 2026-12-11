///|
priv struct MutationRng {
  mut state : UInt32
}

///|
fn MutationRng::below(self : MutationRng, bound : Int32) -> Int32 {
  self.state = self.state * 1664525U + 1013904223U
  ((self.state >> 8) % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn mutation(rng : MutationRng, family : Int32, seed : String) -> String {
  let n = rng.below(256) + 1
  match family {
    0 =>
      "void main(){float x=" +
      "(".repeat(n) +
      "1.0" +
      ")".repeat(n - rng.below(2)) +
      ";}"
    1 =>
      match rng.below(4) {
        0 =>
          "#ifdef FEATURE_\{n}\n#define GAIN(x\{rng.below(1000)}\nvoid main(){"
        1 => "#define GAIN_\{n}(x, \nvoid main(){}"
        2 =>
          "#define STEP_\{n} STEP_\{n} + STEP_\{n}\nint n=STEP_\{n};void main(){}"
        _ =>
          "#if " +
          "(".repeat(n) +
          "1" +
          ")".repeat(n) +
          "\nvoid main(){}\n#endif"
      }
    2 => {
      let tokens = [
        "switch", "continue", "}", "case", "[", "++", "=", "int", ")", ";", "default",
        "if", "v", "0x2", ",", "(", "{",
      ]
      let out = StringBuilder()
      out.write_string("void main(){switch(1){")
      for _ in 0..<n {
        out.write_string(tokens[rng.below(tokens.length())])
        out.write_char(' ')
      }
      out.to_string()
    }
    3 =>
      "vec4 attribute_" +
      "segment".repeat(n) +
      ";void main(){gl_Position=attribute_" +
      "segment".repeat(n) +
      ";}"
    4 => seed[:rng.below(seed.length())].to_owned()
    5 => {
      let nums = [
        "0xffffffffu", "0x", "1e+", "2147483648", "08", ".00001", "4294967296u",
        "0", "1.0e99",
      ]
      let ops = ["/", "%", ">>", "<<", "^", "+"]
      "const int size=int(\{nums[rng.below(nums.length())]}) \{ops[rng.below(ops.length())]} \{rng.below(8)};float a[size];void main(){}"
    }
    6 =>
      "struct Leaf{mat3x2 m;float x[\{n}];};struct Group{Leaf l[\{rng.below(8)}];};layout(std140) uniform Frame{Group g[2];};void main(){}"
    _ => {
      let a = rng.below(seed.length())
      let b = a + rng.below(seed.length() - a)
      seed[:a].to_owned() + seed[b:].to_owned()
    }
  }
}

///|
test "640 deterministic distinct frontend mutations" {
  let rng = MutationRng::{ state: 0xC0FFEEU, }
  let seeds = corpus_cases().filter(c => c.2)
  let seen : Map[String, Bool] = Map([])
  let vertex = "#version 300 es\nvoid main(){gl_Position=vec4(0);}"
  let fragment = "#version 300 es\nprecision mediump float;out vec4 c;void main(){c=vec4(1);}"
  for family in 0..<8 {
    let mut count = 0
    for _ in 0..<2000 {
      let seed = seeds[rng.below(seeds.length())]
      let src = mutation(rng, family, seed.3)
      if seen.contains(src) {
        continue
      }
      seen.set(src, true)
      let stage : @moon_glsl.ShaderStage = if count % 2 == 0 {
        Vertex
      } else {
        Fragment
      }
      ignore(@moon_glsl.to_wgsl(src, stage))
      let r = @moon_glsl.analyze(src, stage)
      ignore(@moon_glsl.format_shader(src))
      ignore(@moon_glsl.minify_shader(src))
      let p = if stage == Vertex {
        @moon_glsl.link_program(src, fragment)
      } else {
        @moon_glsl.link_program(vertex, src)
      }
      assert_eq(
        r.is_ok(),
        if stage == Vertex {
          p.vertex.is_ok()
        } else {
          p.fragment.is_ok()
        },
      )
      count += 1
      if count == 80 {
        break
      }
    }
    assert_eq(count, 80)
  }
  assert_eq(seen.length(), 640)
}
