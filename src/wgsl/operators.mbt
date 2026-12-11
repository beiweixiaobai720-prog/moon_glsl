// WGSL only provides algebraic multiplication and matching matrix addition/subtraction.
// GLSL's remaining matrix arithmetic is componentwise.

///|
fn arithmetic(
  op : String,
  x : String,
  y : String,
  left : Ty,
  right : Ty,
) -> String {
  if op == "<<" || op == ">>" {
    let bits = match left {
      Vec(_, n) => "vec\{n}<u32>"
      _ => "u32"
    }
    return "(\{x} \{op} \{bits}(\{y}))"
  }
  let matrix = if left is Mat(_, _) { left } else { right }
  if matrix is Mat(cols, rows) &&
    (op == "/" || ((op == "+" || op == "-") && left != right)) {
    let columns = []
    for i in 0..<cols {
      let a = if left is Mat(_, _) {
        "\{x}[\{i}]"
      } else {
        "vec\{rows}<f32>(\{x})"
      }
      let b = if right is Mat(_, _) {
        "\{y}[\{i}]"
      } else {
        "vec\{rows}<f32>(\{y})"
      }
      columns.push("\{a} \{op} \{b}")
    }
    return "\{wt(matrix)}(\{columns.join(", ")})"
  }
  let a = if right is Vec(_, _) && left is Scalar(_) {
    "\{wt(right)}(\{x})"
  } else {
    x
  }
  let b = if left is Vec(_, _) && right is Scalar(_) {
    "\{wt(left)}(\{y})"
  } else {
    y
  }
  let expr = "(\{a} \{op} \{b})"
  if left is Vec(_, _) && op == "==" {
    "all(" + expr + ")"
  } else if left is Vec(_, _) && op == "!=" {
    "any(" + expr + ")"
  } else {
    expr
  }
}
