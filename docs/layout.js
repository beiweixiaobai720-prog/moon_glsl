const colors = ["#5686b7", "#ba8251", "#538f84", "#9479ac", "#ad6874", "#698b52", "#8683bc"];

// Nested offsets are relative to the containing struct. Array children describe element zero.
function members(fields, base, prefix, rows) {
  return fields.map(field => {
    const path = prefix + field.name;
    const offset = base + field.offset;
    const color = colors[rows.length % colors.length];
    rows.push({ ...field, path, offset, color });
    return { ...field, path, color, children: members(field.children, offset,
      path + (field.array_stride ? "[0]." : "."), rows) };
  });
}

function byteOwner(fields, address) {
  const field = fields.find(f => address >= f.offset && address < f.offset + f.size);
  if (!field) return null;
  let relative = address - field.offset;
  if (field.array_stride) relative %= field.array_stride;
  if (field.children.length) return byteOwner(field.children, relative);
  if (field.matrix_stride) relative %= field.matrix_stride;
  const type = field.type.split("[")[0];
  const matrix = /^mat(\d)(?:x(\d))?$/.exec(type);
  const vector = /vec(\d)$/.exec(type);
  const width = matrix ? Number(matrix[2] || matrix[1]) : vector ? Number(vector[1]) : 1;
  return relative < width * 4 ? field : null;
}

export function drawBlock(block, container, ui) {
  const { el, table } = ui;
  const rows = [];
  const tree = members(block.members, 0, "", rows);
  const map = el("div");
  const navigation = el("div", "", "section-head");
  const pageSize = 512;
  let start = 0;
  function paint() {
    map.replaceChildren();
    const end = Math.min(start + pageSize, block.totalBytes);
    for (let offset = start; offset < end; offset += 16) {
      const row = el("div", "", "byte-row");
      row.append(el("span", String(offset)));
      for (let i = offset; i < Math.min(offset + 16, end); i++) {
        const owner = byteOwner(tree, i);
        const cell = el("span", "", "byte");
        cell.title = i + " B · " + (owner?.name ?? "padding");
        if (owner) cell.style.background = owner.color;
        row.append(cell);
      }
      map.append(row);
    }
    navigation.replaceChildren();
    if (block.totalBytes <= pageSize) return;
    for (const [label, delta] of [["Previous bytes", -pageSize], ["Next bytes", pageSize]]) {
      const button = el("button", label);
      button.disabled = start + delta < 0 || start + delta >= block.totalBytes;
      button.onclick = () => { start += delta; paint(); };
      navigation.append(button);
    }
  }
  paint();
  container.append(el("p", "16 bytes per row · hatched cells are padding", "legend"), map, navigation);
  const values = rows.map(r => {
    const name = el("span");
    const swatch = el("i", "", "swatch");
    swatch.style.background = r.color;
    name.append(swatch, r.path);
    return [name, r.type, r.offset, r.size, r.align, r.array_stride || "—", r.matrix_stride || "—"];
  });
  container.append(table(["Member", "Type", "Offset", "Size", "Align", "Array stride", "Matrix stride"], values));
}
