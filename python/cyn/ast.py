"""Árbol sintáctico."""

from __future__ import annotations

from dataclasses import dataclass, field


@dataclass(slots=True, frozen=True)
class TypeRef:
    name: str
    optional: bool = False
    args: tuple[TypeRef, ...] = ()

    @property
    def text(self) -> str:
        inner = "<" + ",".join(a.text for a in self.args) + ">" if self.args else ""
        return self.name + inner + ("?" if self.optional else "")


@dataclass(slots=True)
class Node:
    """Expresión o sentencia: `kind` indica cuál y `a`, `b`, `c`, `d` son sus partes."""

    kind: str
    line: int
    column: int
    a: object = None
    b: object = None
    c: object = None
    d: object = None


@dataclass(slots=True)
class Param:
    name: str
    type: TypeRef | None
    default: Node | None
    line: int


@dataclass(slots=True)
class FuncDecl:
    name: str
    params: list[Param]
    ret: TypeRef | None
    body: list[Node]
    is_static: bool = False
    is_private: bool = False
    line: int = 0


@dataclass(slots=True)
class FieldDecl:
    name: str
    type: TypeRef | None
    value: Node | None
    mutable: bool
    is_private: bool
    line: int


@dataclass(slots=True)
class ClassDecl:
    name: str
    super_name: str | None
    fields: list[FieldDecl] = field(default_factory=list)
    methods: list[FuncDecl] = field(default_factory=list)
    line: int = 0


@dataclass(slots=True)
class Program:
    statements: list[Node]
    file: str
