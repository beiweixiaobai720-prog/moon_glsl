///|
test "type qualifier layout lookup and display helpers" {
  let qual = @ast.TypeQualifier::{
    invariant: false,
    interp: Some(@ast.InterpQual::Flat),
    layout: [
      @ast.LayoutItem::{ name: "std140", value: None, },
      @ast.LayoutItem::{ name: "location", value: Some(2), },
    ],
    storage: Some(@ast.StorageQual::Uniform),
    precision: Some(@ast.PrecisionQual::Highp),
  }
  assert_eq(qual.layout_int("location"), Some(2))
  assert_eq(qual.layout_int("binding"), None)
  assert_eq(qual.has_layout_flag("std140"), true)
  assert_eq(qual.has_layout_flag("packed"), false)
  inspect(@ast.BinaryOp::LogXor, content="^^")
  inspect(@ast.AssignOp::ShrAssign, content=">>=")
  inspect(@ast.StorageQual::CentroidOut, content="centroid out")
}

///|
test "expr span extraction works across nested expressions" {
  let s1 = @span.Span::dummy()
  let expr = @ast.Expr::Binary(
    @ast.BinaryOp::Add,
    @ast.Expr::FloatLit("1.0", s1),
    @ast.Expr::Call("sin", [@ast.Expr::Ident("x", s1)], s1),
    s1,
  )
  assert_eq(expr.span(), s1)
}
