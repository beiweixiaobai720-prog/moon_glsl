({cases, blocks, links}) => {
  const gl = document.createElement("canvas").getContext("webgl2");
  if (!gl) throw new Error("WebGL2 unavailable");
  const debug = gl.getExtension("WEBGL_debug_renderer_info");
  function compile(stage, source) {
    const shader = gl.createShader(stage === "vertex" ? gl.VERTEX_SHADER : gl.FRAGMENT_SHADER);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    return shader;
  }
  function link(vertex, fragment) {
    const program = gl.createProgram();
    gl.attachShader(program, vertex);
    gl.attachShader(program, fragment);
    gl.linkProgram(program);
    return program;
  }
  const casesOut = cases.map(tc => {
    const shader = compile(tc.stage, tc.source);
    let valid = gl.getShaderParameter(shader, gl.COMPILE_STATUS);
    let log = gl.getShaderInfoLog(shader);
    if (valid && tc.link_peer) {
      const other = compile(tc.stage === "vertex" ? "fragment" : "vertex", tc.link_peer);
      const prog = tc.stage === "vertex" ? link(shader, other) : link(other, shader);
      valid = gl.getProgramParameter(prog, gl.LINK_STATUS);
      log = gl.getProgramInfoLog(prog);
      gl.deleteProgram(prog);
      gl.deleteShader(other);
    }
    gl.deleteShader(shader);
    return {id: tc.id, stage: tc.stage, expect_valid: tc.expect_valid,
            driver_valid: valid, match: valid === tc.expect_valid, log: (log || "").replaceAll("\0", "").trim()};
  });
  const layouts = {};
  for (const [name, source] of Object.entries(blocks)) {
    const vs = compile("vertex", source);
    const fs = compile("fragment", "#version 300 es\nprecision highp float; out vec4 c; void main(){c=vec4(1.0);}");
    const prog = link(vs, fs);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(prog));
    const index = gl.getUniformBlockIndex(prog, name);
    if (index === gl.INVALID_INDEX) throw new Error("Missing uniform block " + name);
    const param = what => gl.getActiveUniformBlockParameter(prog, index, what);
    const indices = param(gl.UNIFORM_BLOCK_ACTIVE_UNIFORM_INDICES);
    const values = what => gl.getActiveUniforms(prog, indices, what);
    const offsets = values(gl.UNIFORM_OFFSET);
    const array = values(gl.UNIFORM_ARRAY_STRIDE);
    const matrix = values(gl.UNIFORM_MATRIX_STRIDE);
    const members = {};
    indices.forEach((idx, i) => {
      const info = gl.getActiveUniform(prog, idx);
      members[info.name] = {offset: offsets[i], array_stride: array[i], matrix_stride: matrix[i], count: info.size};
    });
    layouts[name] = {total_bytes: param(gl.UNIFORM_BLOCK_DATA_SIZE), members};
    gl.deleteProgram(prog);
    gl.deleteShader(vs);
    gl.deleteShader(fs);
  }
  const linkCases = links.map(tc => {
    const vs = compile("vertex", tc.vertex);
    const fs = compile("fragment", tc.fragment);
    if (!gl.getShaderParameter(vs, gl.COMPILE_STATUS) || !gl.getShaderParameter(fs, gl.COMPILE_STATUS)) {
      throw new Error(tc.id + ": link fixture failed to compile: " + gl.getShaderInfoLog(vs) + gl.getShaderInfoLog(fs));
    }
    const prog = link(vs, fs);
    const ok = gl.getProgramParameter(prog, gl.LINK_STATUS);
    const log = gl.getProgramInfoLog(prog);
    gl.deleteProgram(prog);
    gl.deleteShader(vs);
    gl.deleteShader(fs);
    return {id: tc.id, expect_valid: tc.expect_valid, driver_valid: ok, match: ok === tc.expect_valid, log: (log || "").replaceAll("\0", "").trim()};
  });
  return {renderer: debug ? gl.getParameter(debug.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER),
          shading_language_version: gl.getParameter(gl.SHADING_LANGUAGE_VERSION),
          cases: casesOut, layouts, link_cases: linkCases};
}
