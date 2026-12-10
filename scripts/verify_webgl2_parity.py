"""Verify the 36-case GLSL ES 3.00 corpus and std140 UBO offsets against a live
Chromium WebGL2 shader compiler (ANGLE) via Playwright.
"""
from __future__ import annotations

import json
from pathlib import Path
from playwright.sync_api import sync_playwright


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    cases_path = root / "corpus" / "webgl2_cases.json"
    out_path = root / "corpus" / "webgl2_parity_report.json"
    cases = json.loads(cases_path.read_text(encoding="utf-8"))

    with sync_playwright() as p:
        browser = None
        for kwargs in (
            {"headless": True, "channel": "msedge"},
            {"headless": True, "channel": "chrome"},
            {"headless": True},
        ):
            try:
                browser = p.chromium.launch(**kwargs)
                break
            except Exception:
                continue
        if browser is None:
            raise RuntimeError("No Chromium/Edge executable available for WebGL2 parity")
        page = browser.new_page()
        page.set_content("<canvas id='c' width='64' height='64'></canvas>")
        result = page.evaluate(
            """(cases) => {
              const canvas = document.getElementById('c');
              const gl = canvas.getContext('webgl2');
              if (!gl) {
                return { ok: false, error: 'WebGL2 unavailable' };
              }
              const renderer = gl.getParameter(gl.RENDERER);
              const shadingLang = gl.getParameter(gl.SHADING_LANGUAGE_VERSION);
              const results = [];
              let matched = 0;

              for (const tc of cases) {
                const shaderType = tc.stage === 'vertex' ? gl.VERTEX_SHADER : gl.FRAGMENT_SHADER;
                const sh = gl.createShader(shaderType);
                gl.shaderSource(sh, tc.source);
                gl.compileShader(sh);
                const compiled = !!gl.getShaderParameter(sh, gl.COMPILE_STATUS);
                const log = (gl.getShaderInfoLog(sh) || '').trim();
                gl.deleteShader(sh);

                // Note: WebGL2 gl.compileShader does not reject missing main() until linkProgram!
                let driverValid = compiled;
                let linkLog = '';
                if (tc.id === 'N16_missing_main' && compiled) {
                  const prog = gl.createProgram();
                  const vs = gl.createShader(gl.VERTEX_SHADER);
                  gl.shaderSource(vs, '#version 300 es\\nvoid main() { gl_Position = vec4(0.0); }\\n');
                  gl.compileShader(vs);
                  const fs = gl.createShader(gl.FRAGMENT_SHADER);
                  gl.shaderSource(fs, tc.source);
                  gl.compileShader(fs);
                  gl.attachShader(prog, vs);
                  gl.attachShader(prog, fs);
                  gl.linkProgram(prog);
                  driverValid = !!gl.getProgramParameter(prog, gl.LINK_STATUS);
                  linkLog = (gl.getProgramInfoLog(prog) || '').trim();
                  gl.deleteShader(vs);
                  gl.deleteShader(fs);
                  gl.deleteProgram(prog);
                }

                const ok = driverValid === tc.expect_valid;
                if (ok) matched++;
                results.push({
                  id: tc.id,
                  stage: tc.stage,
                  expect_valid: tc.expect_valid,
                  driver_valid: driverValid,
                  match: ok,
                  log: log || linkLog
                });
              }

              // Also query real GPU/ANGLE std140 UBO byte offsets for P03_std140_ubo_packing
              const uboVs = cases.find(c => c.id === 'P03_std140_ubo_packing').source;
              const uboFs = '#version 300 es\\nprecision highp float;\\nin vec3 vWorld;\\nout vec4 fragColor;\\nvoid main(){ fragColor = vec4(vWorld, 1.0); }\\n';
              const prog = gl.createProgram();
              const vs = gl.createShader(gl.VERTEX_SHADER);
              gl.shaderSource(vs, uboVs);
              gl.compileShader(vs);
              const fs = gl.createShader(gl.FRAGMENT_SHADER);
              gl.shaderSource(fs, uboFs);
              gl.compileShader(fs);
              gl.attachShader(prog, vs);
              gl.attachShader(prog, fs);
              gl.linkProgram(prog);
              const blockIdx = gl.getUniformBlockIndex(prog, 'SceneUBO');
              const blockSize = gl.getActiveUniformBlockParameter(prog, blockIdx, gl.UNIFORM_BLOCK_DATA_SIZE);
              const memberNames = [
                'SceneUBO.uViewProj',
                'SceneUBO.uCameraPos',
                'SceneUBO.uTime',
                'SceneUBO.uFogColor',
                'SceneUBO.uFogDensity'
              ];
              const indices = gl.getUniformIndices(prog, memberNames);
              const offsets = gl.getActiveUniforms(prog, indices, gl.UNIFORM_OFFSET);
              const std140Driver = {};
              for (let i = 0; i < memberNames.length; i++) {
                std140Driver[memberNames[i].split('.')[1]] = offsets[i];
              }
              gl.deleteShader(vs);
              gl.deleteShader(fs);
              gl.deleteProgram(prog);

              return {
                ok: matched === cases.length,
                renderer,
                shading_language_version: shadingLang,
                total_cases: cases.length,
                matched_cases: matched,
                std140_scene_ubo: {
                  total_bytes: blockSize,
                  member_offsets: std140Driver
                },
                cases: results
              };
            }""",
            cases,
        )
        browser.close()

    out_path.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"WebGL2 Renderer: {result.get('renderer')}")
    print(f"Shading Lang:    {result.get('shading_language_version')}")
    print(f"Driver Parity:   {result.get('matched_cases')}/{result.get('total_cases')}")
    print(f"std140 SceneUBO: {result.get('std140_scene_ubo')}")
    mismatches = [c for c in result.get("cases", []) if not c["match"]]
    for m in mismatches:
        print("MISMATCH:", m)
    return 0 if result.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(main())
