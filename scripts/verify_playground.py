"""Exercise the shipped Pages site over localhost with Playwright and Edge/Chromium."""
import argparse
import re
import sys
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread
from urllib.parse import urlsplit

from playwright.sync_api import Error, expect, sync_playwright

ROOT = Path(__file__).resolve().parents[1]
TABS = ["wgsl", "diagnostics", "layout", "transform", "link"]


class QuietHandler(SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def launch(pw):
    for channel in ("msedge", "chrome", None):
        try:
            flags = ["--enable-unsafe-webgpu"]
            if sys.platform == "win32":
                flags.append("--use-angle=d3d11")
            return pw.chromium.launch(channel=channel, args=flags)
        except Error:
            if channel is None:
                raise


def verify(page, origin, output, require_gpu):
    problems, external = [], []
    page.on("console", lambda msg: problems.append(msg.text) if msg.type == "error" else None)
    page.on("pageerror", lambda error: problems.append(str(error)))
    page.on("request", lambda req: external.append(req.url) if
            urlsplit(req.url).netloc != urlsplit(origin).netloc else None)
    page.on("requestfailed", lambda req: problems.append(f"{req.url}: {req.failure}"))
    page.on("response", lambda res: problems.append(f"{res.status} {res.url}") if res.status >= 400 else None)
    page.goto(origin + "/index.html")
    result = page.locator("#result")
    expect(result).to_contain_text("@fragment fn fs_main")
    ready = page.evaluate("performance.now()")
    preset = page.locator("#preset")
    expect(preset.locator("option")).to_have_count(5)
    for i in range(5):
        preset.select_option(str(i))
        for tab in TABS:
            page.locator("#tab-" + tab).click()
            expect(result).not_to_contain_text("Compiler input")
            expect(result.locator("h3").first).to_be_visible()
            if i < 4:
                expect(page.locator("#status")).to_have_text("Stages linked" if tab == "link" else "Compiled")
            if tab == "link":
                expect(page.locator("#vertex")).to_be_visible()
                expect(page.locator("#fragment")).to_be_visible()

    preset.select_option("0")
    expect(result).to_contain_text("texture_2d")
    expect(result).to_contain_text("sampler")
    page.get_by_role("button", name="Verify with Browser WebGPU").click()
    gpu = result.locator('[role="status"]')
    if require_gpu:
        expect(gpu).to_contain_text("Compiled by browser WebGPU · 0 errors")
    else:
        expect(gpu).to_have_text(re.compile(
            r"Compiled by browser WebGPU · 0 errors|WebGPU is unavailable|did not provide a WebGPU adapter"))
    gpu_message = gpu.inner_text()
    output.mkdir(parents=True, exist_ok=True)
    page.screenshot(path=output / "playground-wgsl.png")
    page.locator("#copy").click()
    expect(page.locator("#copy")).to_have_text("Copied ✓")
    assert "@fragment" in page.evaluate("navigator.clipboard.readText()")
    page.locator("#tab-layout").click()
    expect(result).to_contain_text("96 B")
    page.locator("#tab-diagnostics").click()
    expect(result.locator("pre").last).to_contain_text("float fog =")
    page.locator("#defines").fill("")
    expect(result.locator("pre").last).not_to_contain_text("float fog =")
    page.locator("#defines").fill("123=1")
    expect(result).to_contain_text("Invalid define")
    preset.select_option("1")
    expect(result).to_contain_text("320 B")
    expect(result).to_contain_text("lights[0].warp.transform")
    expect(result.locator(".byte")).to_have_count(320)
    assert result.locator(".byte").nth(12).get_attribute("title") == "12 B · padding"
    page.screenshot(path=output / "playground-std140.png")
    page.locator("#tab-wgsl").click()
    expect(result).to_contain_text("host_ComplexPbrUBO")
    page.locator("#stage").select_option("fragment")
    expect(result).to_contain_text("@fragment")
    preset.select_option("2")
    for flag in ["flat", "centroid", "invariant"]:
        expect(result.locator("table")).to_contain_text(flag)
    frag = page.locator("#fragment")
    good = frag.input_value()
    frag.fill(good.replace("flat in", "in"))
    expect(result).to_contain_text("E403")
    frag.fill(good.replace("int material", "uint material"))
    expect(result).to_contain_text("E402")
    frag.fill(good)
    expect(page.locator("#status")).to_have_text("Stages linked")
    preset.select_option("3")
    page.locator("#tab-transform").click()
    expect(result).to_contain_text("symbols renamed")
    mini, pretty = result.locator("pre").all_text_contents()
    assert "void main" in mini and len(mini) < len(pretty)
    preset.select_option("4")
    expect(result).to_contain_text("E307")
    expect(result.locator("pre").first).to_contain_text("^")
    page.screenshot(path=output / "playground-diagnostics.png")
    direct = page.evaluate("""async () => {
      const e = await import('./moon_glsl_engine.js');
      const source = document.querySelector('#fragment').value;
      const a = JSON.parse(e.analyze_json(source, 'fragment', '{}'));
      return [e.version(), a.diagnostics.filter(d => d.severity === 'error').length,
              a.diagnostics.find(d => d.code === 'E307').line];
    }""")
    assert direct == ["0.2.0", 6, 9], direct
    page.set_viewport_size({"width": 768, "height": 1024})
    preset.select_option("0")
    page.locator("#tab-layout").click()
    expect(result).to_contain_text("96 B")
    assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
    assert not problems and not external, (problems, external)
    print(f"5 presets × 5 tabs; first WGSL visible by {ready:.0f} ms; {gpu_message}")
    print(f"6 source errors; 96/320 B; 0 console/page/network errors; 0 external requests. Screenshots: {output}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--require-webgpu", action="store_true")
    parser.add_argument("--screenshots", type=Path, default=ROOT / "_build/playground-evidence")
    args = parser.parse_args()
    handler = partial(QuietHandler, directory=str(ROOT / "docs"))
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server, sync_playwright() as pw:
        Thread(target=server.serve_forever, daemon=True).start()
        browser = launch(pw)
        try:
            page = browser.new_page(viewport={"width": 1440, "height": 900},
                                    permissions=["clipboard-read", "clipboard-write"])
            verify(page, f"http://127.0.0.1:{server.server_port}", args.screenshots, args.require_webgpu)
            print(f"Chromium {browser.version}")
        finally:
            browser.close()
            server.shutdown()


if __name__ == "__main__":
    main()
