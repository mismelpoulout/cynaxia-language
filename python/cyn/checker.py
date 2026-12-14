"""Comprobaciones estáticas (especificación §14): nombres, constantes, tipos y ámbitos."""

from __future__ import annotations

from .ast import ClassDecl, FuncDecl, Node, Program, TypeRef
from .errors import CynError

DEFAULT_GLOBALS = frozenset(
    "print str int float type len abs floor ceil round sqrt max min clamp instanceOf assert Math Events".split()
)
DEFAULT_TYPES = frozenset("Int Float Bool String Array Dict Any Func Function Void Null".split())


class Checker:
    def __init__(self, known_globals: frozenset[str] | set[str] = frozenset()) -> None:
        self.globals = set(DEFAULT_GLOBALS) | set(known_globals)
        self.types = set(DEFAULT_TYPES)
        self.class_members: dict[str, set[str]] = {}
        self.class_supers: dict[str, str] = {}

    def check(self, program: Program) -> list[CynError]:
        self.file, self.diags = program.file, []
        self.scopes: list[dict[str, bool]] = [{}]
        self.in_loop = self.in_func = 0
        self.current_class: str | None = None
        for s in program.statements:
            if s.kind == "classdecl":
                c: ClassDecl = s.a
                self.class_members[c.name] = {f.name for f in c.fields} | {m.name for m in c.methods}
                if c.super_name:
                    self.class_supers[c.name] = c.super_name
                self.types.add(c.name)
                self.globals.add(c.name)
            if s.kind == "funcdecl":
                self.scopes[0][s.a.name] = False
        for s in program.statements:
            self.stmt(s)
        return self.diags

    def report(self, code: str, message: str, line: int, column: int = 1, severity: str = "error") -> None:
        self.diags.append(CynError(code, message, self.file, line, column, severity))

    def resolve(self, name: str) -> bool | None:
        for scope in reversed(self.scopes):
            if name in scope:
                return scope[name]
        return None

    def member_of_self(self, name: str) -> bool:
        current, seen = self.current_class, set()
        while current and current not in seen:
            seen.add(current)
            if name in self.class_members.get(current, ()):
                return True
            current = self.class_supers.get(current)
        return False

    def check_type(self, t: TypeRef | None, line: int) -> None:
        if t is None:
            return
        if t.name not in self.types and "." not in t.name:
            self.report("S010", f"Tipo desconocido: {t.name}", line)
        for a in t.args:
            self.check_type(a, line)

    def declare(self, name: str, mutable: bool, line: int, column: int) -> None:
        if len(self.scopes) > 1 and name in self.scopes[-1]:
            self.report("S020", f"'{name}' ya está declarado en este ámbito", line, column, "warning")
        self.scopes[-1][name] = mutable

    def hoist(self, body: list[Node]) -> None:
        for s in body:
            if s.kind == "funcdecl":
                self.scopes[-1][s.a.name] = False

    def block(self, body: list[Node]) -> None:
        self.scopes.append({})
        self.hoist(body)
        for s in body:
            self.stmt(s)
        self.scopes.pop()

    def function(self, f: FuncDecl) -> None:
        self.check_type(f.ret, f.line)
        self.in_func += 1
        saved_loop, self.in_loop = self.in_loop, 0
        self.scopes.append({})
        for p in f.params:
            self.check_type(p.type, p.line)
            if p.default:
                self.expr(p.default)
            self.scopes[-1][p.name] = True
        self.hoist(f.body)
        for s in f.body:
            self.stmt(s)
        if f.ret and f.ret.name != "Void" and not _always_returns(f.body):
            self.report("S030", f"'{f.name}' declara retorno {f.ret.text} pero no siempre retorna",
                        f.line, severity="warning")
        self.scopes.pop()
        self.in_func -= 1
        self.in_loop = saved_loop

    def stmt(self, s: Node) -> None:
        k = s.kind
        if k in ("expr", "throw"):
            self.expr(s.a)
        elif k == "var":
            self.check_type(s.b, s.line)
            if s.c:
                self.expr(s.c)
                self.literal_type(s.c, s.b)
            self.declare(s.a, s.d, s.line, s.column)
        elif k == "block":
            self.block(s.a)
        elif k == "if":
            self.expr(s.a)
            self.block(s.b)
            if s.c is not None:
                self.block(s.c)
        elif k == "while":
            self.expr(s.a)
            self.in_loop += 1
            self.block(s.b)
            self.in_loop -= 1
        elif k == "for":
            self.expr(s.b)
            self.in_loop += 1
            self.scopes.append({s.a: True})
            self.block(s.c)
            self.scopes.pop()
            self.in_loop -= 1
        elif k == "return":
            if not self.in_func:
                self.report("S040", "'return' fuera de una función", s.line, s.column)
            if s.a:
                self.expr(s.a)
        elif k in ("break", "continue"):
            if not self.in_loop:
                self.report("S041", f"'{k}' fuera de un bucle", s.line, s.column)
        elif k == "funcdecl":
            self.function(s.a)
        elif k == "classdecl":
            self.class_decl(s.a)
        elif k == "try":
            self.block(s.a)
            if s.c is not None:
                self.scopes.append({s.b: True} if s.b else {})
                self.block(s.c)
                self.scopes.pop()
            if s.d is not None:
                self.block(s.d)
        elif k == "emit":
            for a in s.b:
                self.expr(a)
        elif k == "on":
            self.in_func += 1
            self.scopes.append({p.name: True for p in s.b})
            self.block(s.c)
            self.scopes.pop()
            self.in_func -= 1

    def literal_type(self, value: Node, t: TypeRef | None) -> None:
        if t is None:
            return
        if value.kind == "lit":
            v = value.a
            if v is None:
                if not t.optional and t.name != "Any":
                    self.report("S050", f"null no es válido para el tipo {t.text}", value.line, value.column)
                return
            actual = {bool: "Bool", int: "Int", float: "Float", str: "String"}[type(v)]
        elif value.kind in ("array", "dict"):
            actual = value.kind.capitalize()
        else:
            return
        if t.name == "Any" or t.name not in DEFAULT_TYPES:
            return
        if actual != t.name and not (actual == "Int" and t.name == "Float"):
            self.report("S051", f"Se esperaba {t.text} pero el valor es {actual}", value.line, value.column)

    def class_decl(self, c: ClassDecl) -> None:
        if c.super_name and c.super_name not in self.types:
            self.report("S060", f"Clase base desconocida: {c.super_name}", c.line)
        if c.super_name == c.name:
            self.report("S061", "Una clase no puede heredar de sí misma", c.line)
        seen: set[str] = set()
        for f in c.fields:
            if f.name in seen:
                self.report("S062", f"Campo duplicado '{f.name}' en {c.name}", f.line)
            seen.add(f.name)
            self.check_type(f.type, f.line)
        methods: set[str] = set()
        for m in c.methods:
            if m.name in methods:
                self.report("S063", f"Método duplicado '{m.name}' en {c.name}", m.line)
            methods.add(m.name)
        saved, self.current_class = self.current_class, c.name
        for f in c.fields:
            if f.value:
                self.expr(f.value)
        for m in c.methods:
            self.function(m)
        self.current_class = saved

    def expr(self, e: Node) -> None:
        k = e.kind
        if k in ("self", "super"):
            if self.current_class is None:
                self.report("S070", f"'{k}' solo es válido dentro de una clase", e.line, e.column)
        elif k == "ident":
            if self.resolve(e.a) is None and e.a not in self.globals and not self.member_of_self(e.a):
                self.report("S001", f"Variable no definida: '{e.a}'", e.line, e.column)
        elif k == "array":
            for x in e.a:
                self.expr(x)
        elif k == "dict":
            for key, value in e.a:
                self.expr(key)
                self.expr(value)
        elif k == "unary":
            self.expr(e.b)
        elif k in ("binary", "logical"):
            self.expr(e.b)
            self.expr(e.c)
        elif k in ("range", "index"):
            self.expr(e.a)
            self.expr(e.b)
        elif k == "assign":
            target = e.a
            self.expr(e.c)
            if target.kind == "ident":
                mutable = self.resolve(target.a)
                if mutable is False:
                    self.report("S002", f"No se puede reasignar la constante '{target.a}'", target.line, target.column)
                elif mutable is None and not self.member_of_self(target.a) and target.a not in self.globals:
                    self.report("S001", f"Variable no definida: '{target.a}'", target.line, target.column)
            else:
                self.expr(target)
        elif k == "call":
            self.expr(e.a)
            for a in e.b:
                self.expr(a)
        elif k == "member":
            if e.a.kind != "super":
                self.expr(e.a)
        elif k == "new":
            if e.a not in self.types:
                self.report("S010", f"Clase desconocida: {e.a}", e.line, e.column)
            for a in e.b:
                self.expr(a)
        elif k == "lambda":
            self.in_func += 1
            saved_loop, self.in_loop = self.in_loop, 0
            self.scopes.append({p.name: True for p in e.a})
            self.block(e.b)
            self.scopes.pop()
            self.in_func -= 1
            self.in_loop = saved_loop


def _always_returns(body: list[Node]) -> bool:
    for s in body:
        if s.kind in ("return", "throw"):
            return True
        if s.kind == "if" and s.c is not None and _always_returns(s.b) and _always_returns(s.c):
            return True
        if s.kind == "try":
            if s.d is not None and _always_returns(s.d):
                return True
            if _always_returns(s.a) and (s.c is None or _always_returns(s.c)):
                return True
    return False
