"""Valores en tiempo de ejecución (especificación §4).

Null, Bool, Int, Float y String son None, bool, int, float y str. Array es `list`.
Ningún objeto arbitrario de Python llega a un script: solo los tipos de este módulo.
"""

from __future__ import annotations

import math
import unicodedata
from collections.abc import Callable as PyCallable
from typing import Any

from .ast import FuncDecl, Param, TypeRef


def nfc(s: str) -> str:
    """Forma canónica: CYN compara textos por equivalencia canónica, como la referencia."""
    return s if s.isascii() else unicodedata.normalize("NFC", s)


class CDict:
    """Diccionario con orden de inserción. Las claves 1 y true son distintas."""

    __slots__ = ("data",)

    def __init__(self) -> None:
        self.data: dict[tuple[str, Any], tuple[Any, Any]] = {}

    @staticmethod
    def slot(key: Any) -> tuple[str, Any]:
        if type(key) is str:
            return ("s", nfc(key))
        return ("b" if type(key) is bool else "i", key)

    def get(self, key: Any, default: Any = None) -> Any:
        entry = self.data.get(self.slot(key))
        return default if entry is None else entry[1]

    def set(self, key: Any, value: Any) -> None:
        slot = self.slot(key)
        old = self.data.get(slot)
        self.data[slot] = (old[0] if old else key, value)

    def has(self, key: Any) -> bool:
        return self.slot(key) in self.data

    def remove(self, key: Any) -> Any:
        entry = self.data.pop(self.slot(key), None)
        return None if entry is None else entry[1]

    def keys(self) -> list[Any]:
        return [k for k, _ in self.data.values()]

    def values(self) -> list[Any]:
        return [v for _, v in self.data.values()]

    def __len__(self) -> int:
        return len(self.data)


class Func:
    """Función definida en CYN (con su cierre) o función nativa registrada por el anfitrión."""

    __slots__ = ("name", "params", "ret", "body", "env", "owner", "bound", "native")

    def __init__(self, name: str, params: list[Param] | None = None, ret: TypeRef | None = None,
                 body: list | None = None, env: Any = None, owner: ClassDef | None = None,
                 native: PyCallable | None = None, bound: Instance | None = None) -> None:
        self.name, self.params, self.ret, self.body = name, params, ret, body
        self.env, self.owner, self.native, self.bound = env, owner, native, bound

    @classmethod
    def declared(cls, d: FuncDecl, env: Any, owner: ClassDef | None = None) -> Func:
        return cls(d.name, d.params, d.ret, d.body, env, owner)

    def bind(self, instance: Instance) -> Func:
        return Func(self.name, self.params, self.ret, self.body, self.env, self.owner, self.native, instance)


class ClassDef:
    def __init__(self, name: str, superclass: ClassDef | None) -> None:
        self.name, self.superclass = name, superclass
        self.fields: list = []
        self.methods: dict[str, Func] = {}
        self.statics: dict[str, Func] = {}
        self.private: set[str] = set()

    def chain(self) -> list[ClassDef]:
        out, c = [], self
        while c:
            out.append(c)
            c = c.superclass
        return out[::-1]

    def find_method(self, name: str) -> Func | None:
        c = self
        while c:
            if name in c.methods:
                return c.methods[name]
            c = c.superclass
        return None

    def is_subclass(self, other: ClassDef) -> bool:
        c = self
        while c:
            if c is other:
                return True
            c = c.superclass
        return False

    def is_private(self, name: str) -> bool:
        return any(name in c.private for c in self.chain())


class Instance:
    def __init__(self, cls: ClassDef) -> None:
        self.cls = cls
        self.fields: dict[str, Any] = {}
        self.field_types: dict[str, TypeRef] = {}
        self.immutable: set[str] = set()


class Module:
    """Módulo del anfitrión (p. ej. `Math`): sus miembros se leen con `.` y no se pueden asignar."""

    def __init__(self, name: str, members: dict[str, Any]) -> None:
        self.name, self.members = name, members


def type_name(v: Any) -> str:
    if v is None:
        return "Null"
    t = type(v)
    if t is bool:
        return "Bool"
    if t is int:
        return "Int"
    if t is float:
        return "Float"
    if t is str:
        return "String"
    if t is list:
        return "Array"
    if t is CDict:
        return "Dict"
    if t is Func:
        return "Function"
    if t is Instance:
        return v.cls.name
    if t is ClassDef:
        return f"Class<{v.name}>"
    return v.name


def truthy(v: Any) -> bool:
    if v is None or v is False:
        return False
    if type(v) in (int, float):
        return v != 0
    if type(v) is str:
        return v != ""
    return True


def is_number(v: Any) -> bool:
    return type(v) is int or type(v) is float


def equal(a: Any, b: Any, depth: int = 0) -> bool:
    if is_number(a) and is_number(b):
        return a == b if type(a) is type(b) else float(a) == float(b)
    if type(a) is not type(b):
        return False
    if type(a) is str:
        return nfc(a) == nfc(b)
    if type(a) is bool or a is None:
        return a is b
    if type(a) is list:
        if a is b:
            return True
        if depth > 100:  # arrays que se contienen a sí mismos
            raise RecursionError
        return len(a) == len(b) and all(equal(x, y, depth + 1) for x, y in zip(a, b, strict=True))
    return a is b


def display(v: Any, limit: int = 10_000_000) -> str:
    """Representación textual (§4.3). Falla con OverflowError si supera `limit` caracteres."""
    budget = [limit]

    def go(value: Any, quoted: bool, depth: int) -> str:
        if value is None:
            text = "null"
        elif value is True:
            text = "true"
        elif value is False:
            text = "false"
        elif type(value) is int:
            text = str(value)
        elif type(value) is float:
            if math.isnan(value):
                text = "nan"
            elif math.isinf(value):
                text = "-inf" if value < 0 else "inf"
            elif value == math.floor(value) and abs(value) < 1e15:
                text = f"{value:.1f}"
            else:
                text = repr(value)
        elif type(value) is str:
            text = f'"{value}"' if quoted else value
        elif type(value) is list or type(value) is CDict:
            if depth > 100:
                raise RecursionError
            if type(value) is list:
                return "[" + ", ".join(go(x, True, depth + 1) for x in value) + "]"
            return "{" + ", ".join(
                f"{go(k, True, depth + 1)}: {go(x, True, depth + 1)}" for k, x in value.data.values()) + "}"
        elif type(value) is Func:
            text = f"<func {value.name}>"
        elif type(value) is Instance:
            text = f"<{value.cls.name}>"
        elif type(value) is ClassDef:
            text = f"<class {value.name}>"
        else:
            text = f"<{value.name}>"
        budget[0] -= len(text) + 2
        if budget[0] < 0:
            raise OverflowError
        return text

    return go(v, False, 0)
