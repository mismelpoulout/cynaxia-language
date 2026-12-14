"""Parser descendente recursivo (especificación §3)."""

from __future__ import annotations

from .ast import ClassDecl, FieldDecl, FuncDecl, Node, Param, Program, TypeRef
from .errors import CynError
from .lexer import Token, tokenize

_ASSIGN = ("=", "+=", "-=", "*=", "/=", "%=")
MAX_NESTING = 100


def parse(source: str, file: str = "<input>") -> Program:
    parser = _Parser(tokenize(source, file), file)
    try:
        return parser.program()
    except RecursionError:
        raise CynError("P001", "Programa demasiado anidado", file, parser.cur.line, parser.cur.column) from None


class _Parser:
    def __init__(self, tokens: list[Token], file: str) -> None:
        self.toks, self.p, self.file, self.nesting = tokens, 0, file, 0

    # -- utilidades
    @property
    def cur(self) -> Token:
        return self.toks[self.p]

    def error(self, message: str, token: Token | None = None, code: str = "P001") -> CynError:
        t = token or self.cur
        return CynError(code, message, self.file, t.line, t.column)

    def next(self) -> Token:
        t = self.toks[self.p]
        if self.p < len(self.toks) - 1:
            self.p += 1
        return t

    def is_op(self, *ops: str) -> bool:
        return self.cur.kind == "op" and self.cur.value in ops

    def is_kw(self, *words: str) -> bool:
        return self.cur.kind == "keyword" and self.cur.value in words

    def eat_op(self, op: str) -> bool:
        if self.is_op(op):
            self.next()
            return True
        return False

    def eat_kw(self, word: str) -> bool:
        if self.is_kw(word):
            self.next()
            return True
        return False

    def expect_op(self, op: str) -> None:
        if not self.eat_op(op):
            found = "fin de archivo" if self.cur.kind == "eof" else f"'{self.cur.value}'"
            raise self.error(f"Se esperaba '{op}' pero se encontró {found}")

    def ident(self) -> str:
        if self.cur.kind == "ident":
            return self.next().value
        raise self.error("Se esperaba un identificador")

    def member_name(self) -> str:
        if self.cur.kind in ("ident", "keyword"):
            return self.next().value
        raise self.error("Se esperaba un nombre de miembro")

    def enter(self) -> None:
        self.nesting += 1
        if self.nesting > MAX_NESTING:
            raise self.error("Programa demasiado anidado")

    # -- sentencias
    def program(self) -> Program:
        out = []
        while self.cur.kind != "eof":
            out.append(self.statement())
            self.eat_op(";")
        return Program(out, self.file)

    def block(self) -> list[Node]:
        self.expect_op("{")
        self.enter()
        out = []
        while not self.is_op("}"):
            if self.cur.kind == "eof":
                raise self.error("Falta '}' para cerrar el bloque", code="P002")
            out.append(self.statement())
            self.eat_op(";")
        self.expect_op("}")
        self.nesting -= 1
        return out

    def type_ref(self) -> TypeRef:
        name = self.ident()
        while self.is_op(".") and self.toks[self.p + 1].kind == "ident":
            self.next()
            name += "." + self.ident()
        args = []
        if self.eat_op("<"):
            self.enter()
            args.append(self.type_ref())
            while self.eat_op(","):
                args.append(self.type_ref())
            self.expect_op(">")
            self.nesting -= 1
        return TypeRef(name, self.eat_op("?"), tuple(args))

    def params(self) -> list[Param]:
        self.expect_op("(")
        out = []
        if not self.is_op(")"):
            while True:
                line = self.cur.line
                name = self.ident()
                type_ = self.type_ref() if self.eat_op(":") else None
                default = self.expression() if self.eat_op("=") else None
                out.append(Param(name, type_, default, line))
                if not self.eat_op(","):
                    break
        self.expect_op(")")
        return out

    def func_decl(self, is_static: bool = False, is_private: bool = False) -> FuncDecl:
        line = self.cur.line
        if not self.eat_kw("func"):
            raise self.error("Se esperaba 'func'")
        name = self.ident()
        params = self.params()
        ret = self.type_ref() if self.eat_op("->") else None
        return FuncDecl(name, params, ret, self.block(), is_static, is_private, line)

    def statement(self) -> Node:
        t = self.cur

        def node(kind: str, a=None, b=None, c=None, d=None) -> Node:
            return Node(kind, t.line, t.column, a, b, c, d)

        if t.kind == "keyword":
            k = t.value
            if k == "import":
                self.next()
                path = [self.ident()]
                while self.eat_op("."):
                    path.append(self.member_name())
                return node("import", path)
            if k in ("var", "let", "const"):
                self.next()
                name = self.ident()
                type_ = self.type_ref() if self.eat_op(":") else None
                value = self.expression() if self.eat_op("=") else None
                if k != "var" and value is None:
                    raise self.error(f"'{k}' requiere un valor inicial", t, "P003")
                return node("var", name, type_, value, k == "var")
            if k == "func":
                if self.toks[self.p + 1].kind == "ident":
                    return node("funcdecl", self.func_decl())
            elif k == "class":
                return node("classdecl", self.class_decl())
            elif k == "if":
                return self.if_statement()
            elif k == "while":
                self.next()
                cond = self.expression()
                return node("while", cond, self.block())
            elif k == "for":
                self.next()
                name = self.ident()
                if not self.eat_kw("in"):
                    raise self.error("Se esperaba 'in'")
                iterable = self.expression()
                return node("for", name, iterable, self.block())
            elif k == "return":
                self.next()
                if self.is_op("}", ";") or self.cur.newline_before or self.cur.kind == "eof":
                    return node("return")
                return node("return", self.expression())
            elif k in ("break", "continue"):
                self.next()
                return node(k)
            elif k == "throw":
                self.next()
                return node("throw", self.expression())
            elif k == "try":
                self.next()
                body = self.block()
                name = catch_body = finally_body = None
                if self.eat_kw("catch"):
                    if self.eat_op("("):
                        name = self.ident()
                        self.expect_op(")")
                    elif self.cur.kind == "ident":
                        name = self.next().value
                    catch_body = self.block()
                if self.eat_kw("finally"):
                    finally_body = self.block()
                if catch_body is None and finally_body is None:
                    raise self.error("'try' requiere 'catch' o 'finally'", t, "P004")
                return node("try", body, name, catch_body, finally_body)
            elif k == "emit":
                self.next()
                name = self.member_name()
                args = self.arguments() if self.eat_op("(") else []
                return node("emit", name, args)
            elif k == "on":
                self.next()
                name = self.member_name()
                params = self.params()
                return node("on", name, params, self.block())
        if self.is_op("{"):
            return node("block", self.block())
        return node("expr", self.expression())

    def if_statement(self) -> Node:
        t = self.next()
        cond = self.expression()
        then = self.block()
        otherwise = None
        if self.eat_kw("else"):
            if self.is_kw("if"):
                self.enter()
                otherwise = [self.if_statement()]
                self.nesting -= 1
            else:
                otherwise = self.block()
        return Node("if", t.line, t.column, cond, then, otherwise)

    def class_decl(self) -> ClassDecl:
        line = self.next().line
        name = self.ident()
        decl = ClassDecl(name, self.type_ref().name if self.eat_kw("extends") else None, line=line)
        self.expect_op("{")
        while not self.is_op("}"):
            if self.cur.kind == "eof":
                raise self.error(f"Falta '}}' para cerrar la clase {name}", code="P002")
            private = static = False
            while True:
                if self.eat_kw("private"):
                    private = True
                elif self.eat_kw("static"):
                    static = True
                else:
                    break
            if self.is_kw("func"):
                decl.methods.append(self.func_decl(static, private))
            elif self.is_kw("var", "let", "const"):
                mutable = self.cur.value == "var"
                field_line = self.next().line
                field_name = self.ident()
                type_ = self.type_ref() if self.eat_op(":") else None
                value = self.expression() if self.eat_op("=") else None
                decl.fields.append(FieldDecl(field_name, type_, value, mutable, private, field_line))
            else:
                raise self.error("Dentro de una clase solo se permiten 'var', 'let' y 'func'")
            self.eat_op(";")
        self.expect_op("}")
        return decl

    # -- expresiones
    def expression(self) -> Node:
        self.enter()
        result = self.assignment()
        self.nesting -= 1
        return result

    def assignment(self) -> Node:
        left = self.binary(0)
        if self.is_op(*_ASSIGN):
            t = self.next()
            if left.kind not in ("ident", "member", "index"):
                raise self.error("Destino de asignación inválido", t, "P005")
            self.enter()
            value = self.assignment()
            self.nesting -= 1
            return Node("assign", t.line, t.column, left, t.value, value)
        return left

    # (operadores, palabras, tipo de nodo), de menor a mayor precedencia
    _LEVELS = (
        (("??",), (), "logical"),
        (("||",), ("or",), "logical"),
        (("&&",), ("and",), "logical"),
        (("==", "!="), (), "binary"),
        (("<", ">", "<=", ">="), (), "binary"),
        (("..",), (), "range"),
        (("+", "-"), (), "binary"),
        (("*", "/", "%"), (), "binary"),
    )

    def binary(self, level: int) -> Node:
        if level == len(self._LEVELS):
            return self.unary()
        ops, words, kind = self._LEVELS[level]
        left = self.binary(level + 1)
        length = 0
        while self.is_op(*ops) or (words and self.is_kw(*words)):
            t = self.next()
            right = self.binary(level + 1)
            if kind == "range":
                return Node("range", t.line, t.column, left, right)
            length += 1
            if length > 2000:  # una cadena así genera un árbol que desborda la pila al recorrerlo
                raise self.error("Expresión demasiado larga", t)
            op = {"or": "||", "and": "&&"}.get(t.value, t.value)
            left = Node(kind, t.line, t.column, op, left, right)
        return left

    def unary(self) -> Node:
        if self.is_op("-", "!") or self.is_kw("not"):
            t = self.next()
            self.enter()
            operand = self.unary()
            self.nesting -= 1
            return Node("unary", t.line, t.column, "!" if t.value == "not" else t.value, operand)
        return self.postfix()

    def arguments(self) -> list[Node]:
        out = []
        if not self.is_op(")"):
            out.append(self.expression())
            while self.eat_op(","):
                out.append(self.expression())
        self.expect_op(")")
        return out

    def postfix(self) -> Node:
        e = self.primary()
        length = 0
        while True:
            length += 1
            if length > 500:
                raise self.error("Expresión demasiado larga")
            if self.is_op("(") and not self.cur.newline_before:
                t = self.next()
                e = Node("call", t.line, t.column, e, self.arguments())
            elif self.is_op("[") and not self.cur.newline_before:
                t = self.next()
                index = self.expression()
                self.expect_op("]")
                e = Node("index", t.line, t.column, e, index)
            elif self.is_op("."):
                t = self.next()
                e = Node("member", t.line, t.column, e, self.member_name())
            else:
                return e

    def primary(self) -> Node:
        t = self.next()

        def node(kind: str, a=None, b=None) -> Node:
            return Node(kind, t.line, t.column, a, b)

        if t.kind in ("int", "float", "string"):
            return node("lit", t.value)
        if t.kind == "ident":
            return node("ident", t.value)
        if t.kind == "keyword":
            k = t.value
            if k in ("true", "false"):
                return node("lit", k == "true")
            if k == "null":
                return node("lit", None)
            if k in ("self", "super"):
                return node(k)
            if k == "new":
                name = self.ident()
                while self.eat_op("."):
                    name += "." + self.ident()
                self.expect_op("(")
                return node("new", name, self.arguments())
            if k == "func":
                params = self.params()
                if self.eat_op("->"):
                    self.type_ref()
                return node("lambda", params, self.block())
        elif t.kind == "op":
            if t.value == "(":
                e = self.expression()
                self.expect_op(")")
                return e
            if t.value == "[":
                items = []
                while not self.is_op("]"):
                    items.append(self.expression())
                    if not self.eat_op(","):
                        break
                self.expect_op("]")
                return node("array", items)
            if t.value == "{":
                pairs = []
                while not self.is_op("}"):
                    key = self.expression()
                    self.expect_op(":")
                    pairs.append((key, self.expression()))
                    if not self.eat_op(","):
                        break
                self.expect_op("}")
                return node("dict", pairs)
        found = "fin de archivo" if t.kind == "eof" else f"'{t.value}'"
        raise self.error(f"Expresión inesperada: {found}", t)
