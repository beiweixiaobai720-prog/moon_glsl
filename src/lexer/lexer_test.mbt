///|
test "lexes GLSL ES 3.00 keywords, types, numbers, and operators" {
  let src =
    #|layout(location = 0) in vec3 aPos;
    #|uniform sampler2D uTex;
    #|const uint MASK = 0xFFu;
    #|float f = .5 + 1.0e-3f + 2.;
    #|int oct = 010;
    #|bool ok = aPos.x >= 0.0 && (MASK >>= 1u) != 0u;
  let res = @lexer.lex(src)
  assert_eq(res.diagnostics.length(), 0)
  assert_eq(res.tokens[0].kind, @lexer.TokenKind::KwLayout)
  assert_eq(res.tokens[5].kind, @lexer.TokenKind::RParen)
  assert_eq(res.tokens[6].kind, @lexer.TokenKind::KwIn)
  assert_eq(res.tokens[7].kind, @lexer.TokenKind::TypeKw("vec3"))
  assert_eq(res.tokens[8].kind, @lexer.TokenKind::Ident("aPos"))
  // Verify hex uint 0xFFu = 255, octal 010 = 8, and float literals
  let kinds = res.tokens.map(fn(t) { t.kind })
  assert_eq(kinds.contains(@lexer.TokenKind::UintLit(255)), true)
  assert_eq(kinds.contains(@lexer.TokenKind::FloatLit(".5")), true)
  assert_eq(kinds.contains(@lexer.TokenKind::FloatLit("1.0e-3f")), true)
  assert_eq(kinds.contains(@lexer.TokenKind::FloatLit("2.")), true)
  assert_eq(kinds.contains(@lexer.TokenKind::IntLit(8)), true)
  assert_eq(kinds.contains(@lexer.TokenKind::ShrAssign), true)
}

///|
test "lexer reports reserved desktop GLSL keywords and bad literals" {
  let bad =
    #|attribute vec3 pos;
    #|double x = 09;
    #|float y = 1f;
    #|float z = @;
  let res = @lexer.lex(bad)
  let codes = res.diagnostics.map(fn(d) { d.code })
  assert_eq(codes.contains("E202"), true)
  assert_eq(codes.contains("E203"), true)
  assert_eq(codes.contains("E204"), true)
}
