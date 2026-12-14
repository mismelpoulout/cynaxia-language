"""Lexer (especificación §2)."""

from __future__ import annotations

from typing import NamedTuple

from .errors import CynError

KEYWORDS = frozenset(
    "import class extends func var let const if else while for in return break continue true false "
    "null try catch throw finally new self super emit on private static and or not as".split()
)
_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "0": "\0", '"': '"', "\\": "\\"}
_TWO = frozenset("== != <= >= && || += -= *= /= %= -> .. ??".split())
_ONE = frozenset("+-*/%=<>!(){}[],.:;?")
INT_MAX = 2**63 - 1
INT_MIN = -(2**63)


class Token(NamedTuple):
    kind: str  # ident | int | float | string | keyword | op | eof
    value: object
    line: int
    column: int
    newline_before: bool


def _alpha(c: str) -> bool:
    return "a" <= c <= "z" or "A" <= c <= "Z" or c == "_" or c >= "\x80"


def _digit(c: str) -> bool:
    return "0" <= c <= "9"


def tokenize(src: str, file: str = "<input>") -> list[Token]:
    out: list[Token] = []
    i, line, col, n = 0, 1, 1, len(src)
    newline = False

    def peek(offset: int = 0) -> str:
        return src[i + offset] if i + offset < n else ""

    def advance() -> None:
        nonlocal i, line, col
        if src[i] == "\n":
            line += 1
            col = 1
        else:
            col += 1
        i += 1

    while True:
        while i < n:
            c = src[i]
            if c == "\n":
                newline = True
                advance()
            elif c in " \t\r":
                advance()
            elif c == "#" or (c == "/" and peek(1) == "/"):
                while i < n and src[i] != "\n":
                    advance()
            elif c == "/" and peek(1) == "*":
                start = (line, col)
                advance()
                advance()
                while i < n and not (src[i] == "*" and peek(1) == "/"):
                    advance()
                if i >= n:
                    raise CynError("E001", "Comentario de bloque sin cerrar", file, *start)
                advance()
                advance()
            else:
                break
        at_line, at_col = line, col
        if i >= n:
            out.append(Token("eof", None, at_line, at_col, True))
            return out
        c = src[i]
        if _alpha(c):
            s = i
            while i < n and (_alpha(src[i]) or _digit(src[i])):
                advance()
            word = src[s:i]
            kind, value = ("keyword" if word in KEYWORDS else "ident"), word
        elif _digit(c):
            s = i
            is_float = False
            while i < n and (_digit(src[i]) or src[i] == "_"):
                advance()
            if peek() == "." and _digit(peek(1)):
                is_float = True
                advance()
                while i < n and _digit(src[i]):
                    advance()
            if peek() in ("e", "E") and (_digit(peek(1)) or (peek(1) in ("+", "-") and _digit(peek(2)))):
                is_float = True
                advance()
                if peek() in ("+", "-"):
                    advance()
                while i < n and _digit(src[i]):
                    advance()
            text = src[s:i].replace("_", "")
            if is_float:
                kind, value = "float", float(text)
            else:
                # len() primero: int() rechaza textos de miles de dígitos con otra excepción.
                if len(text.lstrip("0")) > 19 or int(text) > INT_MAX:
                    raise CynError("E002", f"Entero fuera de rango: {text[:40]}", file, at_line, at_col)
                kind, value = "int", int(text)
        elif c == '"':
            advance()
            chars: list[str] = []
            while True:
                if i >= n or src[i] == "\n":
                    raise CynError("E003", "String sin cerrar", file, at_line, at_col)
                d = src[i]
                if d == '"':
                    advance()
                    break
                if d == "\\":
                    advance()
                    if i >= n:
                        raise CynError("E003", "String sin cerrar", file, at_line, at_col)
                    if src[i] not in _ESCAPES:
                        raise CynError("E004", f"Escape inválido: \\{src[i]}", file, line, col)
                    chars.append(_ESCAPES[src[i]])
                    advance()
                else:
                    chars.append(d)
                    advance()
            kind, value = "string", "".join(chars)
        else:
            three, two = src[i:i + 3], src[i:i + 2]
            if three == "...":
                op = three
            elif two in _TWO:
                op = two
            elif c in _ONE:
                op = c
            else:
                raise CynError("E005", f"Carácter inesperado '{c}'", file, at_line, at_col)
            for _ in op:
                advance()
            kind, value = "op", op
        out.append(Token(kind, value, at_line, at_col, newline))
        newline = False
