"""Compare the embedded MoonBit corpus and its reflected layouts to Chromium WebGL2."""
import json
import shutil
import subprocess
import sys
from pathlib import Path

from playwright.sync_api import Error, sync_playwright

ROOT = Path(__file__).resolve().parents[1]
BLOCKS = {"SceneUBO": "P03_std140_ubo_packing", "ComplexPbrUBO": "P19_complex_pbr_ubo"}


def reflected_members(fields, prefix, base=0):
    result = {}
    for field in fields:
        name = prefix + "." + field["name"]
        offset = base + field["offset"]
        stride = field["array_stride"]
        count = field["size"] // stride if stride else 1
        if field["children"]:
            for i in range(count):
                path = f"{name}[{i}]" if stride else name
                result.update(reflected_members(field["children"], path, offset + stride * i))
        else:
            path = name + "[0]" if stride else name
            result[path] = dict(offset=offset, array_stride=stride,
                                matrix_stride=field["matrix_stride"], count=count)
    return result


def main():
    cases = json.loads((ROOT / "corpus/webgl2_cases.json").read_text(encoding="utf-8"))
    sources = {c["id"]: c["source"] for c in cases}
    subprocess.run([sys.executable, "scripts/sync_conformance.py", "--check"], cwd=ROOT, check=True)
    moon = shutil.which("moon") or str(Path.home() / ".moon/bin/moon.exe")
    run = subprocess.run([moon, "test", "conformance_test.mbt", "--target", "js", "--deny-warn"],
                         cwd=ROOT, stdout=subprocess.PIPE, encoding="utf-8")
    if run.returncode:
        print(run.stdout)
        return run.returncode
    reflections = {}
    for line in run.stdout.splitlines():
        if line.startswith("UBO_REFLECTION "):
            for block in json.loads(line.split(" ", 1)[1])["uniformBlocks"]:
                reflections[block["name"]] = dict(total_bytes=block["totalBytes"],
                    members=reflected_members(block["members"], block["name"]))
    if set(reflections) != set(BLOCKS):
        raise RuntimeError("MoonBit did not report all expected layouts")
    with sync_playwright() as p:
        for channel in ("msedge", "chrome", None):
            try:
                browser = p.chromium.launch(channel=channel)
                break
            except Error:
                if channel is None:
                    raise
        page = browser.new_page()
        result = page.evaluate((ROOT / "scripts/webgl2_oracle.js").read_text(encoding="utf-8"),
            dict(cases=cases, blocks={k: sources[v] for k, v in BLOCKS.items()}, links=json.loads((ROOT / "corpus/webgl2_links.json").read_text(encoding="utf-8"))))
        result["browser_version"] = browser.version
        browser.close()
    matched = sum(c["match"] for c in result["cases"])
    result.update(total_cases=len(cases), matched_cases=matched)
    ok = matched == len(cases) and all(c["match"] for c in result["link_cases"])
    print(f"WebGL2 renderer: {result['renderer']}")
    print(f"Driver parity: {matched}/{len(cases)} ({matched / len(cases):.1%})")
    links = result["link_cases"]
    print(f"Stage link parity: {sum(pair['match'] for pair in links)}/{len(links)}")
    for name, expected in reflections.items():
        actual = result["layouts"][name]
        match = actual == expected
        actual["match"] = match
        ok &= match
        names = set(actual["members"]) | set(expected["members"])
        hits = sum(actual["members"].get(n) == expected["members"].get(n) for n in names)
        print(f"{name}: {hits}/{len(names)} uniform layouts ({hits / len(names):.1%}), "
              f"block {actual['total_bytes']}/{expected['total_bytes']} bytes")
        if not match:
            print("MoonBit:", expected, "\nWebGL2:", actual)
    for tc in result["cases"] + result["link_cases"]:
        if not tc["match"]:
            print("MISMATCH:", tc)
    result["ok"] = ok
    (ROOT / "corpus/webgl2_parity_report.json").write_text(
        json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
