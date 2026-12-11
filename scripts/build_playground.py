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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    subprocess.run(["moon", "build", "playground", "--target", "js", "--release",
                    "--deny-warn", "--sort-input"], cwd=ROOT, check=True)
    source = ARTIFACT.read_text(encoding="utf-8")
    subprocess.run(["node", "--input-type=module", "-e", SMOKE], cwd=ARTIFACT.parent, check=True)
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_text(encoding="utf-8") != source:
            raise SystemExit("Engine differs. Rebuild with scripts/build_playground.py and the pinned toolchain.")
    else:
        OUTPUT.parent.mkdir(exist_ok=True)
        OUTPUT.write_bytes(source.encode("utf-8"))
    print(f"ESM verified: {OUTPUT.name} ({len(source.encode('utf-8')):,} bytes)")


if __name__ == "__main__":
    main()
