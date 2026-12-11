///|
test "translate every valid WebGL2 fixture" {
  let mut count = 0
  for (id, stage, valid, source) in corpus_cases() {
    if valid {
      match @moon_glsl.to_wgsl(source, stage) {
        Ok(w) => {
          assert_true(w.code.length() > 0, msg=id)
          if id == "P64_parallax_occlusion" || id == "P89_front_to_back_volume" {
            assert_true(w.diagnostics.any(d => d.code == "W503"))
            assert_true(w.code.contains("textureSampleLevel("))
          }
          println("WGSL_MODULE " + ToJson::to_json([id, w.code]).stringify())
        }
        Err(ds) => fail("\{id}: \{ds.map(d=>d.message).join(", ")}")
      }
      count += 1
    }
  }
  assert_eq(count, 93)
}

///|
test "control flow, constructors, calls, and reserved source names" {
  let cases = [
    (
      "copy_out", "void change(inout vec2 v, out float a){ v=v.yx; a=v.x; } void main(){vec4 v=vec4(1,2,3,4);change(v.yx,v.z);gl_Position=v;}",
    ),
    (
      "jump_targets", "void main(){int i=0; do{if(i++==0)continue;}while(i<2); switch(i){case 1:case 2:i--;break;} gl_Position=vec4(float(i));}",
    ),
    (
      "constructors", "void main(){mat3 a=mat3(2.0);mat4 b=mat4(a);vec2 v=vec2(b[0]); gl_Position=b*vec4(v,float(a),1);}",
    ),
    (
      "names", "float target(float ref){ref+=1.0;return ref;}void main(){float ptr=.5;float var=target(ptr);gl_Position=vec4(var);}",
    ),
    (
      "logical_effects", "bool advance(inout int x){x++;return true;}void main(){int i=0;bool b=i>0 && advance(i);int k=b?(++i):(i++,i);gl_Position=vec4(float(k));}",
    ),
    (
      "matrix_builtins", "void main(){mat2 a=outerProduct(vec2(2),vec2(3));mat2 b=matrixCompMult(a,a);gl_Position=vec4((inverse(b)*vec2(1)),0,1);}",
    ),
    (
      "anonymous_ubo", "layout(std140) uniform Data{bool activeFlag;ivec2 offsets[2];mat2x2 m;};void main(){gl_Position=vec4(m*vec2(offsets[1]),float(activeFlag),1);}",
    ),
    (
      "sampler_argument", "uniform sampler2D tex;vec4 readMap(sampler2D s,vec2 uv){return textureLod(s,uv,0.0);}void main(){gl_Position=readMap(tex,vec2(.5));}",
    ),
  ]
  for (id, src) in cases {
    match @moon_glsl.to_wgsl("#version 300 es\n" + src, Vertex) {
      Ok(w) =>
        println("WGSL_EXTRA " + ToJson::to_json([id, w.code]).stringify())
      Err(ds) => fail("\{id}: \{ds.map(d=>d.message).join(", ")}")
    }
  }
}

///|
test "default uniforms precede texture and sampler bindings" {
  let src = "#version 300 es\nprecision highp float;uniform sampler2D tex;uniform float gain;in vec2 uv;out vec4 color;void main(){color=gain*texture(tex,uv);}"
  let w = @moon_glsl.to_wgsl(src, Fragment).unwrap()
  assert_eq(w.bindings.map(b => b.binding), [0, 1, 2])
  assert_eq(w.bindings.map(b => b.kind), ["uniform", "texture", "sampler"])
  assert_eq(
    w.bindings_to_json(),
    @moon_glsl.to_wgsl(src, Fragment).unwrap().bindings_to_json(),
  )
}

///|
test "divergent derivatives return source diagnostics" {
  let src = "#version 300 es\nprecision highp float;in float x;out float y;void main(){if(x>0.0){y=dFdx(x);}}"
  match @moon_glsl.to_wgsl(src, Fragment) {
    Err(ds) =>
      assert_true(ds.any(d => d.code == "E500" && d.span.start.line == 2))
    Ok(_) => fail("expected derivative diagnostic")
  }
}
