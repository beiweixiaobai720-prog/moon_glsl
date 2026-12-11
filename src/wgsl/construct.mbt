// Flatten only when GLSL consumes part of an argument or crosses a column boundary.

///|
fn components(
  ts : Array[Ty],
  xs : Array[String],
  kind : @types.ScalarKind,
  limit : Int32,
) -> Array[String] {
  let cells = []
  for i, t in ts {
    let count = t.component_count().unwrap_or(0)
    for j in 0..<count {
      let (source, k) = match t {
        Mat(_, rows) =>
          ("\{xs[i]}[\{j/rows}][\{j%rows}]", @types.ScalarKind::Float)
        Vec(k, _) => ("\{xs[i]}[\{j}]", k)
        Scalar(k) => (xs[i], k)
        _ => continue
      }
      cells.push(if k == kind { source } else { "\{scalar(kind)}(\{source})" })
      if cells.length() == limit {
        return cells
      }
    }
  }
  cells
}

///|
fn construct(t : Ty, ts : Array[Ty], xs : Array[String]) -> String {
  match t {
    Scalar(k) => {
      let cells = components(ts, xs, k, 1)
      return "\{wt(t)}(\{cells.join(", ")})"
    }
    Vec(k, n) => {
      let total = ts.fold(init=0, (sum, t) => {
        sum + t.component_count().unwrap_or(0)
      })
      if total > n || ts.any(t => t is Mat(_, _)) {
        return "\{wt(t)}(\{components(ts,xs,k,n).join(", ")})"
      }
      for i, at in ts {
        match at {
          Scalar(other) => if k != other { xs[i] = "\{scalar(k)}(\{xs[i]})" }
          Vec(other, d) =>
            if k != other {
              xs[i] = "vec\{d}<\{scalar(k)}>(\{xs[i]})"
            }
          _ => ()
        }
      }
    }
    Mat(cols, rows) => {
      let columns = []
      if xs.length() == 1 && ts[0] is (Scalar(_) | Mat(_, _)) {
        for i in 0..<cols {
          let cells = []
          for j in 0..<rows {
            cells.push(
              match ts[0] {
                Mat(a, b) =>
                  if i < a && j < b {
                    "\{xs[0]}[\{i}][\{j}]"
                  } else if i == j {
                    "1.0"
                  } else {
                    "0.0"
                  }
                _ => if i == j { "f32(\{xs[0]})" } else { "0.0" }
              },
            )
          }
          columns.push("vec\{rows}<f32>(\{cells.join(", ")})")
        }
      } else if ts.length() == cols && ts.all(t => t == Vec(Float, rows)) {
        return "\{wt(t)}(\{xs.join(", ")})"
      } else {
        let cells = components(ts, xs, Float, cols * rows)
        for i in 0..<cols {
          columns.push(
            "vec\{rows}<f32>(\{cells[i*rows:(i+1)*rows].join(", ")})",
          )
        }
      }
      return "\{wt(t)}(\{columns.join(", ")})"
    }
    _ => ()
  }
  "\{wt(t)}(\{xs.join(", ")})"
}
