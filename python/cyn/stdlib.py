"""Biblioteca estándar (especificación §13)."""

from __future__ import annotations

import functools
import math
import random
import re
from typing import TYPE_CHECKING, Any

from .errors import CynError, CynThrown
from .graphemes import graphemes
from .lexer import INT_MAX, INT_MIN
from .values import CDict, ClassDef, Func, Instance, Module, equal, is_number, truthy, type_name

if TYPE_CHECKING:
    from .interpreter import Interpreter

_INT_TEXT = re.compile(r"[+-]?[0-9]{1,19}")
_FLOAT_TEXT = re.compile(r"[+-]?(([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?|inf|infinity|nan)", re.I)
# Mismos espacios que recorta la referencia (Foundation .whitespacesAndNewlines).
SPACES = "\t\n\x0b\x0c\r \x85\xa0\u1680" + "".join(map(chr, range(0x2000, 0x200B))) + "\u2028\u2029\u202f\u205f\u3000"


def _bad(i: Interpreter, fn: str, message: str, line: int = 0) -> CynError:
    return i.error(line, 0, "R100", f"{fn}: {message}")


def _to_int(i: Interpreter, fn: str, x: float) -> int:
    if not math.isfinite(x) or not -9.2e18 < x < 9.2e18:
        raise _bad(i, fn, "valor fuera de rango")
    return int(x)


def _round_half_away(x: float) -> float:
    if not math.isfinite(x):
        return x
    whole = math.floor(abs(x))
    if abs(x) - whole >= 0.5:
        whole += 1
    return math.copysign(whole, x)


def install(it: Interpreter) -> None:
    def native(name: str, arity: int | None = None, message: str = ""):
        def register(fn):
            def wrapped(i, args):
                if arity is not None and len(args) != arity:
                    raise _bad(i, name, message or f"espera {arity} argumento(s)")
                return fn(i, args)
            i_name = name
            it.define_native(i_name, wrapped)
            return fn
        return register

    @native("print")
    def _print(i, a):
        i.output(" ".join(i.text(x) for x in a))

    native("str", 1)(lambda i, a: i.text(a[0]))
    native("type", 1)(lambda i, a: type_name(a[0]))

    @native("int", 1)
    def _int(i, a):
        v = a[0]
        if type(v) is int:
            return v
        if type(v) is float:
            return _to_int(i, "int", v)
        if type(v) is bool:
            return int(v)
        if type(v) is str and _INT_TEXT.fullmatch(v.strip(SPACES)):
            n = int(v.strip(SPACES))
            if INT_MIN <= n <= INT_MAX:
                return n
        raise _bad(i, "int", f"no se puede convertir {type_name(v)}")

    @native("float", 1)
    def _float(i, a):
        v = a[0]
        if is_number(v):
            return float(v)
        if type(v) is str and _FLOAT_TEXT.fullmatch(v.strip(SPACES)):
            return float(v.strip(SPACES))
        raise _bad(i, "float", f"no se puede convertir {type_name(v)}")

    @native("len", 1)
    def _len(i, a):
        v = a[0]
        if type(v) is str:
            return len(graphemes(v))
        if type(v) in (list, CDict):
            return len(v)
        raise _bad(i, "len", f"{type_name(v)} no tiene longitud")

    def number(name: str, fn):
        @native(name, 1)
        def _(i, a):
            v = a[0]
            if not is_number(v):
                raise _bad(i, name, "espera 1 número")
            if name == "abs":
                if v == INT_MIN and type(v) is int:
                    raise i.error(0, 0, "R084", "Desbordamiento de entero")
                return abs(v)
            return v if type(v) is int else _to_int(i, name, fn(v))

    number("abs", None)
    number("floor", lambda x: math.floor(x) if math.isfinite(x) else x)
    number("ceil", lambda x: math.ceil(x) if math.isfinite(x) else x)
    number("round", _round_half_away)

    @native("sqrt", 1)
    def _sqrt(i, a):
        if not is_number(a[0]) or not a[0] >= 0:
            raise _bad(i, "sqrt", "espera un número >= 0")
        return math.sqrt(a[0])

    def extreme(name: str, pick):
        @native(name)
        def _(i, a):
            if len(a) < 2 or not all(is_number(x) for x in a):
                raise _bad(i, name, "espera al menos 2 números")
            best = a[0]
            for v in a[1:]:
                if pick(float(v), float(best)):
                    best = v
            return best

    extreme("max", lambda x, y: x > y)
    extreme("min", lambda x, y: x < y)

    @native("clamp", 3)
    def _clamp(i, a):
        if not all(is_number(x) for x in a):
            raise _bad(i, "clamp", "espera 3 números")
        v, lo, hi = a
        if all(type(x) is int for x in a):
            return min(max(v, lo), hi)
        return min(max(float(v), float(lo)), float(hi))

    @native("instanceOf", 2)
    def _instance_of(i, a):
        if type(a[1]) is not ClassDef:
            raise _bad(i, "instanceOf", "espera (objeto, Clase)")
        return type(a[0]) is Instance and a[0].cls.is_subclass(a[1])

    @native("assert")
    def _assert(i, a):
        if not a:
            raise _bad(i, "assert", "espera una condición")
        if not truthy(a[0]):
            raise CynThrown(i.text(a[1]) if len(a) > 1 else "Aserción fallida")

    it.define_global("Math", _math_module())
    it.define_global("Events", _events_module())


def _math_module() -> Module:
    rng = random.Random(0x9E3779B97F4A7C15)

    def numeric(name: str, arity: int, fn):
        def run(i, a):
            if len(a) != arity or not all(is_number(x) for x in a):
                raise _bad(i, f"Math.{name}", f"espera {arity} número(s)")
            try:
                return fn(*map(float, a))
            except (ValueError, ZeroDivisionError):
                return math.nan
            except OverflowError:
                return math.inf
        return Func(name, native=run)

    def random_int(i, a):
        if len(a) != 2 or type(a[0]) is not int or type(a[1]) is not int or a[0] > a[1]:
            raise _bad(i, "Math.randomInt", "espera dos enteros con lo <= hi")
        return rng.randint(a[0], a[1])

    def seed(i, a):
        if a and type(a[0]) is int:
            rng.seed(a[0])

    members: dict[str, Any] = {name: numeric(name, 1, getattr(math, name)) for name in ("sin", "cos", "tan", "sqrt")}
    members.update(
        pi=math.pi,
        atan2=numeric("atan2", 2, math.atan2),
        pow=numeric("pow", 2, math.pow),
        lerp=numeric("lerp", 3, lambda x, y, t: x + (y - x) * t),
        random=Func("random", native=lambda i, a: rng.random()),
        randomInt=Func("randomInt", native=random_int),
        seed=Func("seed", native=seed),
    )
    return Module("Math", members)


def _events_module() -> Module:
    def on(i, a):
        if len(a) != 2 or type(a[0]) is not str or type(a[1]) is not Func:
            raise _bad(i, "Events.on", "espera (nombre: String, manejador: Func)")
        i.handlers.setdefault(a[0], []).append(a[1])

    def emit(i, a):
        if not a or type(a[0]) is not str:
            raise _bad(i, "Events.emit", "espera (nombre: String, ...args)")
        i.emit(a[0], a[1:])

    return Module("Events", {
        "on": Func("on", native=on),
        "emit": Func("emit", native=emit),
        "clear": Func("clear", native=lambda i, a: i.handlers.clear()),
    })


def builtin_member(it: Interpreter, target: Any, name: str, line: int, column: int) -> tuple[bool, Any]:
    """Miembros de Array, String, Dict y Function. Devuelve (existe, valor)."""

    def method(arity: int | None, body):
        def run(i, a):
            if arity is not None and len(a) != arity:
                raise i.error(line, column, "R100", f"{name} espera {arity} argumento(s)")
            return body(i, a)
        return True, Func(name, native=run)

    def out_of_range(i):
        return i.error(line, column, "R082", "Índice fuera de rango")

    t = type(target)
    if t is list:
        arr: list = target
        if name in ("length", "count"):
            return True, len(arr)
        if name == "isEmpty":
            return True, not arr
        if name == "first":
            return True, arr[0] if arr else None
        if name == "last":
            return True, arr[-1] if arr else None
        if name == "push":
            def push(i, a):
                i.check_array(len(arr) + 1, line, column)
                arr.append(a[0])
            return method(1, push)
        if name == "pop":
            return method(None, lambda i, a: arr.pop() if arr else None)
        if name == "contains":
            return method(1, lambda i, a: any(equal(x, a[0]) for x in arr))
        if name == "indexOf":
            return method(1, lambda i, a: next((n for n, x in enumerate(arr) if equal(x, a[0])), -1))
        if name == "removeAt":
            def remove_at(i, a):
                if type(a[0]) is not int or not 0 <= a[0] < len(arr):
                    raise out_of_range(i)
                return arr.pop(a[0])
            return method(1, remove_at)
        if name == "insert":
            def insert(i, a):
                if type(a[0]) is not int or not 0 <= a[0] <= len(arr):
                    raise out_of_range(i)
                i.check_array(len(arr) + 1, line, column)
                arr.insert(a[0], a[1])
            return method(2, insert)
        if name == "clear":
            return method(None, lambda i, a: arr.clear())
        if name == "join":
            def join(i, a):
                sep = i.text(a[0]) if a else ""
                parts, total = [], 0
                for x in arr:
                    parts.append(i.text(x))
                    total += len(parts[-1]) + len(sep)
                    i.check_string(total - len(sep), line, column)
                return sep.join(parts)
            return method(None, join)
        if name == "map":
            return method(1, lambda i, a: [i.call(a[0], [x]) for x in list(arr)])
        if name == "filter":
            return method(1, lambda i, a: [x for x in list(arr) if truthy(i.call(a[0], [x]))])
        if name == "each":
            def each(i, a):
                for x in list(arr):
                    i.call(a[0], [x])
            return method(1, each)
        if name == "reverse":
            return method(None, lambda i, a: arr[::-1])
        if name == "sort":
            def sort(i, a):
                def less(x, y) -> bool:
                    if a:
                        return truthy(i.call(a[0], [x, y]))
                    if is_number(x) and is_number(y) or type(x) is str and type(y) is str:
                        return x < y
                    raise i.error(line, column, "R100", "sort requiere valores comparables")
                key = functools.cmp_to_key(lambda x, y: -1 if less(x, y) else 0)
                return sorted(arr, key=key)
            return method(None, sort)
    elif t is str:
        s: str = target
        if name in ("length", "count"):
            return True, len(graphemes(s))
        if name in ("upper", "lower"):
            def change_case(i, a):
                result = s.upper() if name == "upper" else s.lower()
                i.check_string(len(result), line, column)
                return result
            return method(None, change_case)
        if name == "trim":
            return method(None, lambda i, a: s.strip(SPACES))
        if name == "contains":
            return method(1, lambda i, a: (x := i.text(a[0])) != "" and x in s)
        if name == "startsWith":
            return method(1, lambda i, a: s.startswith(i.text(a[0])))
        if name == "endsWith":
            return method(1, lambda i, a: s.endswith(i.text(a[0])))
        if name == "replace":
            def replace(i, a):
                old, new = i.text(a[0]), i.text(a[1])
                if not old:
                    return s
                # El tamaño se calcula antes de construir el resultado.
                i.check_string(len(s) + s.count(old) * (len(new) - len(old)), line, column)
                return s.replace(old, new)
            return method(2, replace)
        if name == "split":
            def split(i, a):
                sep = i.text(a[0])
                parts = graphemes(s) if not sep else s.split(sep)
                i.check_array(len(parts), line, column)
                return parts
            return method(1, split)
        if name == "substring":
            def substring(i, a):
                chars = graphemes(s)
                if type(a[0]) is not int or type(a[1]) is not int or not 0 <= a[0] <= a[1] <= len(chars):
                    raise i.error(line, column, "R082", "Rango de substring inválido")
                return "".join(chars[a[0]:a[1]])
            return method(2, substring)
    elif t is CDict:
        d: CDict = target
        if name in ("count", "length"):
            return True, len(d)
        if name == "keys":
            return method(None, lambda i, a: d.keys())
        if name == "values":
            return method(None, lambda i, a: d.values())
        if name == "has":
            return method(1, lambda i, a: d.has(i.dict_key(a[0], line, column)))
        if name == "remove":
            return method(1, lambda i, a: d.remove(i.dict_key(a[0], line, column)))
    elif t is Func and name == "name":
        return True, target.name
    return False, None
