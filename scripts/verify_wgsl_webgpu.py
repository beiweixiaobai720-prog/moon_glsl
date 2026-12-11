"""Compile each MoonBit-translated valid fixture with Edge's WebGPU implementation."""
import hashlib
import json
import shutil
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from threading import Thread

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        self.wfile.write(b"<!doctype html><title>WebGPU verifier</title>")

    def log_message(self, *args):
        pass


def modules():
    subprocess.run([sys.executable, "scripts/sync_conformance.py", "--check"], cwd=ROOT, check=True)
    moon = shutil.which("moon") or str(Path.home() / ".moon/bin/moon.exe")
    run = subprocess.run([moon, "test", "wgsl_test.mbt", "--target", "js", "--deny-warn"],
                         cwd=ROOT, capture_output=True, encoding="utf-8")
    if run.returncode:
        raise RuntimeError(run.stdout + run.stderr)
    rows = [json.loads(line.removeprefix("WGSL_MODULE ")) for line in run.stdout.splitlines()
            if line.startswith("WGSL_MODULE ")]
    cases = json.loads((ROOT / "corpus/webgl2_cases.json").read_text(encoding="utf-8"))
    if [name for name, _ in rows] != [c["id"] for c in cases if c["expect_valid"]]:
        raise RuntimeError("MoonBit output differs from the valid fixture list")
    extras = [json.loads(line.removeprefix("WGSL_EXTRA ")) for line in run.stdout.splitlines()
              if line.startswith("WGSL_EXTRA ")]
    return rows, extras


def main():
    rows, extras = modules()
    with HTTPServer(("127.0.0.1", 0), Page) as server, sync_playwright() as pw:
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            browser = pw.chromium.launch(channel="msedge",
                args=["--enable-unsafe-webgpu", "--use-angle=d3d11"])
            page = browser.new_page()
            page.goto(f"http://127.0.0.1:{server.server_port}")
            adapter = page.evaluate("""async () => {
                const adapter = await navigator.gpu.requestAdapter();
                if (!adapter) throw Error("WebGPU adapter unavailable");
                window.device = await adapter.requestDevice();
                const info = adapter.info ?? await adapter.requestAdapterInfo();
                const {vendor, architecture, device, description} = info;
                const isFallbackAdapter = info.isFallbackAdapter ?? adapter.isFallbackAdapter;
                return {vendor, architecture, device, description, isFallbackAdapter};
            }""")
            cases = []
            for name, code in rows + extras:
                messages = page.evaluate("""async code => {
                    const module = device.createShaderModule({code});
                    const info = await module.getCompilationInfo();
                    return info.messages.map(({type, message, lineNum, linePos}) =>
                        ({type, message, lineNum, linePos}));
                }""", code)
                ok = not any(m["type"] == "error" for m in messages)
                cases.append(dict(id=name, ok=ok, messages=messages,
                    wgsl_sha256=hashlib.sha256(code.encode()).hexdigest()))
                if not ok:
                    print(name, messages)
            regressions = cases[len(rows):]
            cases = cases[:len(rows)]
            passed = sum(c["ok"] for c in cases)
            report = dict(browser="msedge", browser_version=browser.version, adapter=adapter,
                          total=len(rows), passed=passed, cases=cases, regressions=regressions)
            browser.close()
        finally:
            server.shutdown()
    (ROOT / "corpus/wgsl_webgpu_report.json").write_text(
        json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Edge WebGPU: {passed}/{len(rows)} ({passed/len(rows):.1%})")
    extra_passed = sum(c["ok"] for c in regressions)
    print(f"Supplemental WebGPU checks: {extra_passed}/{len(extras)}")
    return int(passed != len(rows) or extra_passed != len(extras))


if __name__ == "__main__":
    raise SystemExit(main())
