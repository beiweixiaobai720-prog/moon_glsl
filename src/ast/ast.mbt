///|
/// GLSL ES 3.00 storage qualifiers.
#derive(Eq, Debug)
pub(all) enum StorageQual {
  Const
  In
  Out
  Inout
  Uniform
  CentroidIn
  CentroidOut
}

///|
pub impl Show for StorageQual with fn output(self, logger) {
  match self {
    Const => logger.write_string("const")
    In => logger.write_string("in")
    Out => logger.write_string("out")
    Inout => logger.write_string("inout")
    Uniform => logger.write_string("uniform")
    CentroidIn => logger.write_string("centroid in")
    CentroidOut => logger.write_string("centroid out")
  }
}

///|
/// GLSL ES 3.00 precision qualifiers.
#derive(Eq, Debug)
pub(all) enum PrecisionQual {
  Lowp
  Mediump
  Highp
}

///|
pub impl Show for PrecisionQual with fn output(self, logger) {
  match self {
    Lowp => logger.write_string("lowp")
    Mediump => logger.write_string("mediump")
    Highp => logger.write_string("highp")
  }
}

///|
/// GLSL ES 3.00 interpolation qualifiers.
#derive(Eq, Debug)
pub(all) enum InterpQual {
  Flat
  Smooth
}

///|
pub impl Show for InterpQual with fn output(self, logger) {
  match self {
    Flat => logger.write_string("flat")
    Smooth => logger.write_string("smooth")
  }
}

///|
/// Single item inside a `layout(...)` qualifier list, e.g. `location = 0` or `std140`.
#derive(Eq, Debug)
pub(all) struct LayoutItem {
  name : String
  value : Int32?
}

///|
/// Full set of qualifiers attached to a declaration, parameter, or block.
#derive(Eq, Debug)
pub(all) struct TypeQualifier {
  invariant : Bool
  interp : InterpQual?
  layout : Array[LayoutItem]
  storage : StorageQual?
  precision : PrecisionQual?
}

///|
/// Empty default qualifier set.
pub fn TypeQualifier::empty() -> TypeQualifier {
  TypeQualifier::{
    invariant: false,
    interp: None,
    layout: [],
    storage: None,
    precision: None,
  }
}

///|
/// Query an integer layout property such as `location`.
pub fn TypeQualifier::layout_int(self : TypeQualifier, key : String) -> Int32? {
  for item in self.layout {
    if item.name == key {
      return item.value
    }
  }
  None
}

///|
/// Query a boolean flag inside `layout(...)` such as `std140` or `shared`.
pub fn TypeQualifier::has_layout_flag(
  self : TypeQualifier,
  key : String,
) -> Bool {
  for item in self.layout {
    if item.name == key {
      return true
    }
  }
  false
}

///|
/// Type specifier with optional array length expression (e.g. `vec4[4]`).
#derive(Eq, Debug)
pub(all) struct TypeSpec {
  name : String
  is_builtin : Bool
  array_size : Expr?
  span : @span.Span
}

///|
/// Prefix unary operators.
#derive(Eq, Debug)
pub(all) enum UnaryOp {
  Plus
  Neg
  Not
  BitNot
  PreInc
  PreDec
}

///|
pub impl Show for UnaryOp with fn output(self, logger) {
  match self {
    Plus => logger.write_string("+")
    Neg => logger.write_string("-")
    Not => logger.write_string("!")
    BitNot => logger.write_string("~")
    PreInc => logger.write_string("++")
    PreDec => logger.write_string("--")
  }
}

///|
/// Binary expression operators.
#derive(Eq, Debug)
pub(all) enum BinaryOp {
  Add
  Sub
  Mul
  Div
  Mod
  Shl
  Shr
  Lt
  Le
  Gt
  Ge
  Eq
  Ne
  BitAnd
  BitXor
  BitOr
  LogAnd
  LogXor
  LogOr
}

///|
pub impl Show for BinaryOp with fn output(self, logger) {
  match self {
    Add => logger.write_string("+")
    Sub => logger.write_string("-")
    Mul => logger.write_string("*")
    Div => logger.write_string("/")
    Mod => logger.write_string("%")
    Shl => logger.write_string("<<")
    Shr => logger.write_string(">>")
    Lt => logger.write_string("<")
    Le => logger.write_string("<=")
    Gt => logger.write_string(">")
    Ge => logger.write_string(">=")
    Eq => logger.write_string("==")
    Ne => logger.write_string("!=")
    BitAnd => logger.write_string("&")
    BitXor => logger.write_string("^")
    BitOr => logger.write_string("|")
    LogAnd => logger.write_string("&&")
    LogXor => logger.write_string("^^")
    LogOr => logger.write_string("||")
  }
}

///|
/// Assignment operators.
#derive(Eq, Debug)
pub(all) enum AssignOp {
  Assign
  AddAssign
  SubAssign
  MulAssign
  DivAssign
  ModAssign
  ShlAssign
  ShrAssign
  AndAssign
  XorAssign
  OrAssign
}

///|
pub impl Show for AssignOp with fn output(self, logger) {
  match self {
    Assign => logger.write_string("=")
    AddAssign => logger.write_string("+=")
    SubAssign => logger.write_string("-=")
    MulAssign => logger.write_string("*=")
    DivAssign => logger.write_string("/=")
    ModAssign => logger.write_string("%=")
    ShlAssign => logger.write_string("<<=")
    ShrAssign => logger.write_string(">>=")
    AndAssign => logger.write_string("&=")
    XorAssign => logger.write_string("^=")
    OrAssign => logger.write_string("|=")
  }
}

///|
/// GLSL ES 3.00 expression AST node.
#derive(Eq, Debug)
pub(all) enum Expr {
  IntLit(Int32, @span.Span)
  UintLit(Int32, @span.Span)
  FloatLit(String, @span.Span)
  BoolLit(Bool, @span.Span)
  Ident(String, @span.Span)
  Unary(UnaryOp, Expr, @span.Span)
  PostInc(Expr, @span.Span)
  PostDec(Expr, @span.Span)
  Binary(BinaryOp, Expr, Expr, @span.Span)
  Assign(AssignOp, Expr, Expr, @span.Span)
  Ternary(Expr, Expr, Expr, @span.Span)
  Call(String, Array[Expr], @span.Span)
  Index(Expr, Expr, @span.Span)
  Field(Expr, String, @span.Span)
  Paren(Expr, @span.Span)
  Sequence(Array[Expr], @span.Span)
}

///|
/// Return the source span of any expression node.
pub fn Expr::span(self : Expr) -> @span.Span {
  match self {
    IntLit(_, s)
    | UintLit(_, s)
    | FloatLit(_, s)
    | BoolLit(_, s)
    | Ident(_, s)
    | Unary(_, _, s)
    | PostInc(_, s)
    | PostDec(_, s)
    | Binary(_, _, _, s)
    | Assign(_, _, _, s)
    | Ternary(_, _, _, s)
    | Call(_, _, s)
    | Index(_, _, s)
    | Field(_, _, s)
    | Paren(_, s)
    | Sequence(_, s) => s
  }
}

///|
/// Single declarator in a variable declaration (e.g. `a[4] = ...`).
#derive(Eq, Debug)
pub(all) struct VarDeclarator {
  name : String
  array_size : Expr?
  init : Expr?
  span : @span.Span
}

///|
/// Variable declaration shared by top-level and block-local statements.
#derive(Eq, Debug)
pub(all) struct VarDeclData {
  qual : TypeQualifier
  ty : TypeSpec
  vars : Array[VarDeclarator]
  span : @span.Span
}

///|
/// Member inside a `struct` or interface block (`uniform Scene { ... }`).
#derive(Eq, Debug)
pub(all) struct FieldDecl {
  qual : TypeQualifier
  ty : TypeSpec
  name : String
  array_size : Expr?
  span : @span.Span
}

///|
/// Function parameter declaration.
#derive(Eq, Debug)
pub(all) struct ParamDecl {
  qual : TypeQualifier
  ty : TypeSpec
  name : String
  array_size : Expr?
  span : @span.Span
}

///|
/// Initializer clause of a `for (...)` statement.
#derive(Eq, Debug)
pub(all) enum ForInit {
  Empty
  VarDecl(VarDeclData)
  Expr(Expr)
}

///|
/// Label of a `switch` arm.
#derive(Eq, Debug)
pub(all) enum SwitchLabel {
  Case(Expr, @span.Span)
  Default(@span.Span)
}

///|
/// Single `case` / `default` section inside a `switch`.
#derive(Eq, Debug)
pub(all) struct SwitchArm {
  label : SwitchLabel
  stmts : Array[Stmt]
}

///|
/// GLSL ES 3.00 statement AST node.
#derive(Eq, Debug)
pub(all) enum Stmt {
  Block(Array[Stmt], @span.Span)
  VarDecl(VarDeclData)
  Expr(Expr, @span.Span)
  If(Expr, Stmt, Stmt?, @span.Span)
  For(ForInit, Expr?, Expr?, Stmt, @span.Span)
  While(Expr, Stmt, @span.Span)
  DoWhile(Stmt, Expr, @span.Span)
  Switch(Expr, Array[SwitchArm], @span.Span)
  Return(Expr?, @span.Span)
  Break(@span.Span)
  Continue(@span.Span)
  Discard(@span.Span)
  Empty(@span.Span)
}

///|
/// Top-level GLSL ES 3.00 declaration.
#derive(Eq, Debug)
pub(all) enum Decl {
  Invariant(String, @span.Span)
  Precision(PrecisionQual, String, @span.Span)
  LayoutDefault(TypeQualifier, @span.Span)
  StructDecl(String, Array[FieldDecl], @span.Span)
  InterfaceBlock(
    TypeQualifier,
    String,
    Array[FieldDecl],
    String?,
    Expr?,
    @span.Span,
  )
  VarDecl(VarDeclData)
  FuncProto(TypeSpec, String, Array[ParamDecl], @span.Span)
  FuncDef(TypeSpec, String, Array[ParamDecl], Array[Stmt], @span.Span)
}

///|
/// Parsed GLSL ES 3.00 translation unit.
#derive(Eq, Debug)
pub(all) struct TranslationUnit {
  decls : Array[Decl]
}
