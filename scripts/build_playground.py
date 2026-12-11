"""Build the single release ES module served by GitHub Pages (MoonBit + Node 22.7+)."""
import argparse
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "docs/moon_glsl_engine.js"
ARTIFACT = ROOT / "_build/js/release/build/playground/playground.js"
SMOKE = """
import {analyze_json, link_json, transform_json, transpile_wgsl_json, version} from './playground.js';
import assert from 'node:assert/strict';
const vertex = 'void main(){gl_Position=vec4(0.0);}';
const fragment = 'precision highp float; out vec4 c; void main(){c=vec4(1.0);}';
assert.equal(version(), '0.2.0');
assert.equal(JSON.parse(analyze_json(vertex, 'vertex', '{}')).ok, true);
assert.equal(JSON.parse(link_json(vertex, fragment, '{}')).ok, true);
assert.match(JSON.parse(transpile_wgsl_json(fragment, 'fragment', '{}')).wgsl, /@fragment/);
assert.match(JSON.parse(transform_json(fragment, '{}')).minified, /void main/);
"""


PARITY_TEMPLATE = """
import * as built from '__BUILT__';
import * as shipped from '__SHIPPED__';
import assert from 'node:assert/strict';
const vertex = '#version 300 es\\nprecision highp float;\\nlayout(std140) uniform Scene { mat4 mvp; vec3 pos; float t; } u;\\nlayout(location=0) in vec3 aPos;\\nout vec3 vPos;\\nvoid main(){ vPos = aPos + u.pos * u.t; gl_Position = u.mvp * vec4(aPos, 1.0); }';
const fragment = '#version 300 es\\nprecision highp float;\\nuniform sampler2D tex;\\nin vec3 vPos;\\nout vec4 color;\\nvoid main(){ color = vec4(vPos + texture(tex, vPos.xy).rgb, 1.0); }';
const buggy = '#version 300 es\\nprecision highp float;\\nout vec4 c;\\nvoid main(){ float x = 1; c = vec4(x); }';
assert.equal(built.version(), '0.2.0');
assert.equal(shipped.version(), built.version());
assert.equal(shipped.analyze_json(vertex, 'vertex', '{}'), built.analyze_json(vertex, 'vertex', '{}'));
assert.equal(shipped.analyze_json(buggy, 'fragment', '{}'), built.analyze_json(buggy, 'fragment', '{}'));
assert.equal(shipped.link_json(vertex, fragment, '{}'), built.link_json(vertex, fragment, '{}'));
assert.equal(shipped.transpile_wgsl_json(vertex, 'vertex', '{}'), built.transpile_wgsl_json(vertex, 'vertex', '{}'));
assert.equal(shipped.transpile_wgsl_json(fragment, 'fragment', '{}'), built.transpile_wgsl_json(fragment, 'fragment', '{}'));
assert.equal(shipped.transform_json(fragment, '{}'), built.transform_json(fragment, '{}'));
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--strict-bytes", action="store_true")
    args = parser.parse_args()
    subprocess.run(["moon", "build", "playground", "--target", "js", "--release",
                    "--deny-warn", "--sort-input"], cwd=ROOT, check=True)
    source = ARTIFACT.read_text(encoding="utf-8")
    subprocess.run(["node", "--input-type=module", "-e", SMOKE], cwd=ARTIFACT.parent, check=True)
    if args.check:
        if not OUTPUT.exists():
            raise SystemExit("Missing docs/moon_glsl_engine.js. Run scripts/build_playground.py.")
        if args.strict_bytes and OUTPUT.read_text(encoding="utf-8") != source:
            raise SystemExit("Engine bytes differ. Rebuild with scripts/build_playground.py on the same OS/toolchain.")
        parity = (PARITY_TEMPLATE
                  .replace("__BUILT__", ARTIFACT.resolve().as_uri())
                  .replace("__SHIPPED__", OUTPUT.resolve().as_uri()))
        subprocess.run(["node", "--input-type=module", "-e", parity], cwd=ROOT, check=True)
    else:
        OUTPUT.parent.mkdir(exist_ok=True)
        OUTPUT.write_bytes(source.encode("utf-8"))
    print(f"ESM verified: {OUTPUT.name} ({len(source.encode('utf-8')):,} bytes)")


if __name__ == "__main__":
    main()
