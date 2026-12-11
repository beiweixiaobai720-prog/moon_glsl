import * as engine from "./moon_glsl_engine.js";
import { presets } from "./presets.js";
import { drawBlock } from "./layout.js";

const $ = id => document.getElementById(id);
const tools = { wgsl: "WGSL Transpile", diagnostics: "Diagnostics", layout: "std140 Layout",
  transform: "Minify & Format", link: "Stage Linker" };
const editors = {};
let active = "wgsl";
let timer, generation = 0, copyValue = "", devicePromise;

function el(tag, text = "", className = "") {
  const node = document.createElement(tag);
  node.textContent = text;
  node.className = className;
  return node;
}

function table(headers, rows) {
  const wrap = el("div", "", "table-wrap");
  const grid = el("table");
  const head = grid.createTHead().insertRow();
  for (const name of headers) head.append(el("th", name));
  const body = grid.createTBody();
  for (const values of rows) {
    const row = body.insertRow();
    for (const value of values) {
      const td = row.insertCell();
      if (value instanceof Node) td.append(value);
      else td.textContent = value;
    }
  }
  wrap.append(grid);
  return wrap;
}

function code(source, highlight = false, wrap = false) {
  const pre = el("pre", "", "code" + (wrap ? " wrap" : ""));
  if (!highlight) { pre.textContent = source; return pre; }
  const tokens = /(@\w+)|\b(fn|struct|var|let|return|if|else|for|break|loop|f32|i32|u32|vec[234]|mat[234]x[234])\b|\b(\d+(?:\.\d+)?)\b/g;
  let end = 0;
  for (const match of source.matchAll(tokens)) {
    pre.append(source.slice(end, match.index), el("span", match[0], match[1] ? "attr" : match[2] ? "kw" : "number"));
    end = match.index + match[0].length;
  }
  pre.append(source.slice(end));
  return pre;
}

function section(title, meta = "") {
  const node = el("section");
  const heading = el("div", "", "section-head");
  heading.append(el("h3", title));
  if (meta) heading.append(el("small", meta));
  node.append(heading);
  $("result").append(node);
  return node;
}

function status(text, ok) {
  $("status").textContent = text;
  $("status").className = ok ? "" : "bad";
}

function makeEditor(stage) {
  const container = el("div", "", "editor");
  const file = el("label", "shader." + (stage === "vertex" ? "vert" : "frag"), "file");
  file.htmlFor = stage;
  const count = el("small");
  file.append(count);
  const area = el("textarea");
  area.id = stage;
  area.spellcheck = false;
  area.wrap = "off";
  area.setAttribute("aria-label", stage + " shader source");
  const box = el("div", "", "codebox");
  const gutter = el("pre", "", "gutter");
  gutter.ariaHidden = "true";
  box.append(gutter, area);
  container.append(file, box);
  $("editors").append(container);
  function lines() {
    const n = area.value.split("\n").length;
    count.textContent = n + " lines";
    gutter.textContent = Array.from({ length: n }, (_, i) => i + 1).join("\n");
    gutter.scrollTop = area.scrollTop;
  }
  area.onscroll = () => { gutter.scrollTop = area.scrollTop; };
  area.oninput = () => { lines(); schedule(); };
  return { container, area, lines };
}

function defines() {
  const entries = Object.create(null);
  for (const token of $("defines").value.trim().split(/[,\s]+/).filter(Boolean)) {
    const match = /^([A-Za-z_]\w*)(?:=(.+))?$/.exec(token);
    if (!match) throw Error("Invalid define “" + token + "”. Use NAME or NAME=value.");
    entries[match[1]] = match[2] ?? "1";
  }
  return JSON.stringify(entries);
}

async function verifyWGSL(source, result, button, revision) {
  button.disabled = true;
  result.textContent = "Checking browser WebGPU…";
  try {
    if (!navigator.gpu) throw Error("WebGPU is unavailable in this browser or context. Use HTTPS or localhost.");
    if (!devicePromise) {
      devicePromise = (async () => {
        const adapter = await navigator.gpu.requestAdapter();
        if (!adapter) throw Error("The browser did not provide a WebGPU adapter.");
        const device = await adapter.requestDevice();
        device.lost.then(() => { devicePromise = undefined; });
        return device;
      })().catch(error => { devicePromise = undefined; throw error; });
    }
    const device = await devicePromise;
    const shader = device.createShaderModule({ code: source });
    const info = await shader.getCompilationInfo();
    if (revision !== generation) return;
    const errors = info.messages.filter(m => m.type === "error").length;
    result.textContent = (errors ? "Compilation failed" : "Compiled by browser WebGPU") +
      " · " + errors + " errors" +
      info.messages.map(m => "\n" + m.type + " " + m.lineNum + ":" + m.linePos + " " + m.message).join("");
  } catch (error) {
    if (revision === generation) result.textContent = error.message;
  } finally {
    button.disabled = false;
  }
}

function wgsl(report) {
  if (!report.ok) {
    section("Translation diagnostics").append(code(report.diagnostics_text));
    return report.diagnostics_text;
  }
  const panel = section("WGSL module", report.entry_point);
  const button = el("button", "Verify with Browser WebGPU", "gpu-button");
  const result = el("p", "", "empty");
  result.setAttribute("role", "status");
  const revision = generation;
  button.onclick = () => verifyWGSL(report.wgsl, result, button, revision);
  panel.append(button, result);
  const bindings = JSON.parse(report.bindings_json);
  if (bindings.length) {
    section("Resource bindings", String(bindings.length)).append(table(
      ["@group", "@binding", "Name", "Kind", "WGSL type"],
      bindings.map(b => [b.group, b.binding, b.name, b.kind, b.wgsl_type])));
  }
  section("Generated WGSL").append(code(report.wgsl, true));
  if (report.diagnostics_text) section("Compiler warnings").append(code(report.diagnostics_text));
  return report.wgsl;
}

function diagnostics(report) {
  const messages = section("Source diagnostics", report.diagnostics.length + " messages");
  messages.append(report.diagnostics_text ? code(report.diagnostics_text) : el("p", "No diagnostics.", "empty"));
  section("Preprocessed GLSL").append(code(report.preprocessed));
  return [report.diagnostics_text, report.preprocessed].filter(Boolean).join("\n\n");
}

function layout(report) {
  const reflection = JSON.parse(report.reflection_json);
  if (!reflection.uniformBlocks.length) section("Uniform blocks").append(el("p", "No uniform blocks in this stage.", "empty"));
  for (const block of reflection.uniformBlocks) {
    drawBlock(block, section(block.name, block.totalBytes + " B · " + block.packing), { el, table });
  }
  if (!report.ok) section("Source diagnostics").append(code(report.diagnostics_text));
  return JSON.stringify(reflection.uniformBlocks, null, 2);
}

function transform(report) {
  if (!report.ok) {
    section("Transform diagnostics").append(code(report.diagnostics_text));
    return report.diagnostics_text;
  }
  const percent = report.original_chars ? (100 * (1 - report.minified_chars / report.original_chars)).toFixed(1) : "0.0";
  const mini = section("Minified GLSL", percent + "% saved");
  mini.append(el("p", report.original_chars + " → " + report.minified_chars + " chars · " +
    report.renamed_symbols + " symbols renamed", "metrics"), code(report.minified, false, true));
  section("Formatted GLSL").append(code(report.formatted));
  return report.minified;
}

function link(report) {
  const panel = section("Stage interface", report.varyings.length + " varying(s)");
  if (report.varyings.length) {
    const qualifiers = (variables, name) => {
      const v = variables.find(v => v.name === name);
      return [v?.invariant && "invariant", v?.centroid && "centroid"].filter(Boolean).join(" ") || "—";
    };
    const rows = report.varyings.map(v => [el("span", v.name, report.ok ? "linked" : ""), v.type, v.interpolation,
      qualifiers(report.vertex_reflection.outputs, v.name),
      qualifiers(report.fragment_reflection.inputs, v.name)]);
    // The linker's matched list can include an interpolation mismatch. Show errors alongside it.
    panel.append(table(["Name", "Type", "Fragment interpolation", "Vertex flags", "Fragment flags"], rows));
  } else panel.append(el("p", "No matched active varyings.", "empty"));
  const messages = report.link_diagnostics.map(d => d.severity + " " + d.code + " · " + d.message).join("\n");
  section("Link diagnostics").append(messages ? code(messages, false, true) : el("p", "No cross-stage diagnostics.", "empty"));
  for (const stage of ["vertex", "fragment"]) {
    const message = report[stage + "_diagnostics_text"];
    if (message) section(stage + " diagnostics").append(code(message));
  }
  return JSON.stringify(report, null, 2);
}

function render() {
  clearTimeout(timer);
  generation++;
  $("result").replaceChildren();
  const stage = $("stage").value;
  for (const [key, editor] of Object.entries(editors)) editor.container.hidden = active !== "link" && stage !== key;
  let elapsed;
  try {
    const source = editors[stage].area.value;
    const options = defines();
    const start = performance.now();
    let raw;
    if (active === "wgsl") raw = engine.transpile_wgsl_json(source, stage, options);
    else if (active === "link") raw = engine.link_json(editors.vertex.area.value, editors.fragment.area.value, options);
    else if (active === "transform") raw = engine.transform_json(source, options);
    else raw = engine.analyze_json(source, stage, options);
    elapsed = performance.now() - start;
    const report = JSON.parse(raw);
    if (report.argument_error) throw Error(report.argument_error);
    copyValue = ({ wgsl, diagnostics, layout, transform, link })[active](report);
    status(report.ok ? (active === "link" ? "Stages linked" : "Compiled") : "Errors found", report.ok);
  } catch (error) {
    copyValue = error.message;
    section("Compiler input").append(code(copyValue));
    status("Input error", false);
  }
  $("time").textContent = elapsed === undefined ? "—" : elapsed.toFixed(2) + " ms";
  $("copy").disabled = !copyValue;
  $("copy").textContent = "Copy output";
}

function schedule() {
  generation++;
  clearTimeout(timer);
  $("copy").disabled = true;
  status("Editing…", true);
  timer = setTimeout(render, 90);
}

function tab(key) {
  active = key;
  for (const button of $("tabs").children) {
    const selected = button.id === "tab-" + key;
    button.setAttribute("aria-selected", String(selected));
    button.tabIndex = selected ? 0 : -1;
  }
  $("result").setAttribute("aria-labelledby", "tab-" + key);
  render();
}

for (const stage of ["vertex", "fragment"]) editors[stage] = makeEditor(stage);
for (const [key, label] of Object.entries(tools)) {
  const button = el("button", label);
  button.id = "tab-" + key;
  button.setAttribute("role", "tab");
  button.setAttribute("aria-controls", "result");
  button.onclick = () => tab(key);
  button.onkeydown = event => {
    if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return;
    event.preventDefault();
    const keys = Object.keys(tools);
    const index = event.key === "Home" ? 0 : event.key === "End" ? keys.length - 1 :
      (keys.indexOf(key) + (event.key === "ArrowRight" ? 1 : -1) + keys.length) % keys.length;
    $("tab-" + keys[index]).focus();
    tab(keys[index]);
  };
  $("tabs").append(button);
}
presets.forEach((p, i) => $("preset").add(new Option(p.name, i)));
function loadPreset() {
  const p = presets[$("preset").value];
  for (const [stage, editor] of Object.entries(editors)) {
    editor.area.value = p[stage];
    editor.area.scrollTop = editor.area.scrollLeft = 0;
    editor.lines();
  }
  $("stage").value = p.stage;
  $("defines").value = p.defines || "";
  tab(p.tab);
}
$("preset").onchange = loadPreset;
$("stage").onchange = render;
$("defines").oninput = schedule;
$("copy").onclick = async () => {
  try {
    await navigator.clipboard.writeText(copyValue);
    $("copy").textContent = "Copied ✓";
  } catch {
    const area = el("textarea");
    area.value = copyValue;
    area.className = "sr";
    document.body.append(area);
    area.select();
    const copied = document.execCommand("copy");
    area.remove();
    $("copy").focus();
    $("copy").textContent = copied ? "Copied ✓" : "Copy unavailable";
  }
};
$("version").textContent = "v" + engine.version();
loadPreset();
