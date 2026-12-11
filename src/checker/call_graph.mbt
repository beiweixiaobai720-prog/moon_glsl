///|
fn signature_key(name : String, params : Array[@types.GlslType]) -> String {
  name + "(" + params.map(p => "\{p}").join(",") + ")"
}

///|
/// An edge to a signature on the current DFS path closes a recursive cycle.
fn Checker::check_recursion(self : Checker) -> Unit {
  let active : Map[String, Bool] = Map([])
  let done : Map[String, Bool] = Map([])
  for root, _ in self.edges {
    if done.contains(root) {
      continue
    }
    let stack = [(root, 0)]
    active.set(root, true)
    while stack.pop() is Some((name, next)) {
      if self.edges.get(name) is Some(edges) && next < edges.length() {
        let (callee, span) = edges[next]
        stack.push((name, next + 1))
        if active.contains(callee) {
          self.err("E314", "recursive call to \{callee}", span)
        } else if !done.contains(callee) {
          active.set(callee, true)
          stack.push((callee, 0))
        }
      } else {
        active.remove(name)
        done.set(name, true)
      }
    }
  }
}
