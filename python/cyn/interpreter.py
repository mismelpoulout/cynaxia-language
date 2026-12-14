"""Intérprete de árbol (especificación §5-§12 y §15)."""

from __future__ import annotations

import math
import sys
import time
from collections.abc import Callable as PyCallable
from dataclasses import dataclass
from typing import Any

from .ast import ClassDecl, Node, Program, TypeRef
from .errors import CynError, CynThrown
from .graphemes import graphemes
from .lexer import INT_MAX, INT_MIN
from .values import CDict, ClassDef, Func, Instance, Module, display, equal, is_number, truthy, type_name

# Cada llamada CYN consume varios marcos de Python; con 200 niveles el límite por defecto no basta.
if sys.getrecursionlimit() < 12_000:
    sys.setrecursionlimit(12_000)

BUILTIN_MODULES = ("cyn.core", "cyn.math", "cyn.collections", "cyn.events", "cyn.time")


@dataclass(frozen=True, slots=True)
class Limits:
    max_steps: int = 50_000_000
    max_call_depth: int = 200
    max_seconds: float = 30.0
    max_array: int = 5_000_000
    max_string: int = 10_000_000


class Env:
    __slots__ = ("vars", "parent", "self_obj", "owner")

    def __init__(self, parent: Env | None, self_obj: Instance | None = None, owner: ClassDef | None = None):
        self.vars: dict[str, list] = {}  # nombre -> [valor, mutable, tipo]
        self.parent, self.self_obj, self.owner = parent, self_obj, owner

    def define(self, name: str, value: Any, mutable: bool = True, type_: TypeRef | None = None) -> None:
        self.vars[name] = [value, mutable, type_]


class _Signal:
    """Resultado no normal de una sentencia: return, break o continue."""

    __slots__ = ("kind", "value")

    def __init__(self, kind: str, value: Any = None) -> None:
        self.kind, self.value = kind, value


_BREAK, _CONTINUE = _Signal("break"), _Signal("continue")


class Interpreter:
    def __init__(self, output: PyCallable[[str], None] = print, limits: Limits = Limits(),
                 module_loader: PyCallable[[list[str]], Program | None] | None = None) -> None:
        from .stdlib import install  # import diferido: stdlib usa esta clase

        self.output, self.limits, self.module_loader = output, limits, module_loader
        self.file = "<input>"
        self.globals = Env(None)
        self.classes: dict[str, ClassDef] = {}
        self.handlers: dict[str, list[Func]] = {}
        self.loaded: set[str] = set()
        self.steps = self.depth = 0
        self.deadline = math.inf
        install(self)

    # -- API
    def reset_budget(self) -> None:
        self.steps = self.depth = 0
        self.deadline = time.monotonic() + self.limits.max_seconds

    def run(self, program: Program) -> None:
        self.reset_budget()
        self.file = program.file
        self._guard(lambda: self._run_statements(program.statements))

    def invoke(self, name: str, args: list[Any]) -> Any:
        """Llama a una función global del script con un presupuesto de ejecución nuevo."""
        binding = self.globals.vars.get(name)
        if binding is None or type(binding[0]) not in (Func, ClassDef):
            raise CynError("R001", f"Función no definida: '{name}'", self.file)
        self.reset_budget()
        return self._guard(lambda: self.call(binding[0], args))

    def define_native(self, name: str, fn: PyCallable[[Interpreter, list], Any]) -> None:
        self.globals.define(name, Func(name, native=fn), False)

    def define_global(self, name: str, value: Any) -> None:
        self.globals.define(name, value, False)

    def _guard(self, action: PyCallable[[], Any]) -> Any:
        try:
            return action()
        except CynThrown as t:
            try:
                text = display(t.value)
            except (RecursionError, OverflowError):
                text = "<valor demasiado grande>"
            raise CynError("R200", f"Error no capturado: {text}", self.file, t.line, 1) from None
        except RecursionError:
            raise CynError("R902", "Desbordamiento de pila", self.file) from None
        except MemoryError:
            raise CynError("R903", "Memoria agotada", self.file) from None

    def _run_statements(self, statements: list[Node]) -> None:
        self._hoist_top(statements)
        for s in statements:
            signal = self.execute(s, self.globals)
            if signal is not None:
                raise self.error(s.line, s.column, "R010", f"'{signal.kind}' fuera de un bucle")

    # -- errores y límites
    def error(self, line: int, column: int, code: str, message: str) -> CynError:
        return CynError(code, message, self.file, line, column)

    def _tick(self, node: Node) -> None:
        self.steps += 1
        if self.steps > self.limits.max_steps:
            raise self.error(node.line, node.column, "R900", "Límite de pasos excedido: posible bucle infinito")
        if not self.steps & 0x3FF and time.monotonic() > self.deadline:
            raise self.error(node.line, node.column, "R901", "Límite de tiempo excedido")

    def check_string(self, length: int, line: int = 0, column: int = 0) -> None:
        if length > self.limits.max_string:
            raise self.error(line, column, "R904", "Cadena demasiado grande")

    def check_array(self, length: int, line: int = 0, column: int = 0) -> None:
        if length > self.limits.max_array:
            raise self.error(line, column, "R903", "Array demasiado grande")

    def text(self, v: Any, line: int = 0) -> str:
        if type(v) is str:
            return v
        try:
            out = display(v, self.limits.max_string)
        except OverflowError:
            raise self.error(line, 0, "R904", "Cadena demasiado grande") from None
        # Recorrer un array grande cuesta tiempo aunque sea una sola instrucción CYN.
        if time.monotonic() > self.deadline:
            raise self.error(line, 0, "R901", "Límite de tiempo excedido")
        return out

    # -- tipos
    def _matches(self, v: Any, t: TypeRef) -> bool:
        name = t.name
        if v is None:
            return t.optional or name in ("Any", "Null")
        if name == "Any":
            return True
        if name == "Int":
            return type(v) is int
        if name == "Float":
            return is_number(v)
        if name == "Bool":
            return type(v) is bool
        if name == "String":
            return type(v) is str
        if name == "Array":
            return type(v) is list
        if name == "Dict":
            return type(v) is CDict
        if name in ("Func", "Function"):
            return type(v) is Func
        if name == "Void":
            return False
        cls = self.classes.get(name)
        if type(v) is Instance and cls:
            return v.cls.is_subclass(cls)
        if type(v) is Module:
            return v.name == name or cls is None
        return cls is None

    def coerce(self, v: Any, t: TypeRef | None, context: str, line: int) -> Any:
        if t is None:
            return v
        if not self._matches(v, t):
            raise self.error(line, 0, "R030",
                             f"Tipo incorrecto en {context}: se esperaba {t.text} y se recibió {type_name(v)}")
        return float(v) if t.name == "Float" and type(v) is int else v

    # -- clases
    def _declare_class(self, d: ClassDecl, env: Env) -> None:
        if d.name in self.classes and d.name in self.globals.vars:
            raise self.error(d.line, 0, "R040", f"Clase ya definida: {d.name}")
        superclass = None
        if d.super_name:
            superclass = self.classes.get(d.super_name)
            if superclass is None:
                raise self.error(d.line, 0, "R041", f"Clase base desconocida: {d.super_name}")
        cls = ClassDef(d.name, superclass)
        cls.fields = d.fields
        cls.private.update(f.name for f in d.fields if f.is_private)
        for m in d.methods:
            (cls.statics if m.is_static else cls.methods)[m.name] = Func.declared(m, self.globals, cls)
            if m.is_private:
                cls.private.add(m.name)
        self.classes[cls.name] = cls
        self.globals.define(cls.name, cls, False)

    def instantiate(self, cls: ClassDef, args: list, line: int = 0) -> Instance:
        instance = Instance(cls)
        for k in cls.chain():
            env = Env(self.globals, instance, k)
            for f in k.fields:
                value = None if f.value is None else self.evaluate(f.value, env)
                if f.type:
                    instance.field_types[f.name] = f.type
                if not f.mutable:
                    instance.immutable.add(f.name)
                instance.fields[f.name] = self.coerce(value, f.type, f"campo '{f.name}'", f.line)
        init = cls.find_method("init")
        if init:
            self._call_func(init, args, instance, line)
        elif args:
            raise self.error(line, 0, "R020", f"La clase {cls.name} no define 'init' y recibió argumentos")
        return instance

    # -- nombres
    def _self_member(self, obj: Instance, name: str) -> tuple[bool, Any]:
        if name in obj.fields:
            return True, obj.fields[name]
        method = obj.cls.find_method(name)
        return (True, method.bind(obj)) if method else (False, None)

    def _lookup(self, name: str, env: Env | None, node: Node) -> Any:
        while env is not None:
            binding = env.vars.get(name)
            if binding is not None:
                return binding[0]
            if env.self_obj is not None:
                found, value = self._self_member(env.self_obj, name)
                if found:
                    return value
            env = env.parent
        raise self.error(node.line, node.column, "R001", f"Variable no definida: '{name}'")

    def _assign_name(self, name: str, value: Any, env: Env | None, node: Node) -> None:
        while env is not None:
            binding = env.vars.get(name)
            if binding is not None:
                if not binding[1]:
                    raise self.error(node.line, node.column, "R002", f"No se puede reasignar la constante '{name}'")
                binding[0] = self.coerce(value, binding[2], f"variable '{name}'", node.line)
                return
            if env.self_obj is not None and name in env.self_obj.fields:
                self._set_field(env.self_obj, name, value, node)
                return
            env = env.parent
        raise self.error(node.line, node.column, "R001", f"Variable no definida: '{name}'")

    def _set_field(self, obj: Instance, name: str, value: Any, node: Node) -> None:
        if name in obj.immutable:
            raise self.error(node.line, node.column, "R002", f"El campo '{name}' es inmutable")
        if name not in obj.fields:
            raise self.error(node.line, node.column, "R004", f"{obj.cls.name} no tiene el campo '{name}'")
        obj.fields[name] = self.coerce(value, obj.field_types.get(name), f"campo '{name}'", node.line)

    # -- sentencias
    def _hoist_top(self, statements: list[Node]) -> None:
        for s in statements:
            if s.kind == "classdecl":
                self._declare_class(s.a, self.globals)
        self._hoist_funcs(statements, self.globals)

    def _hoist_funcs(self, statements: list[Node], env: Env) -> None:
        for s in statements:
            if s.kind == "funcdecl":
                env.define(s.a.name, Func.declared(s.a, env), False)

    def _block(self, statements: list[Node], env: Env) -> _Signal | None:
        inner = Env(env)
        self._hoist_funcs(statements, inner)
        for s in statements:
            signal = self.execute(s, inner)
            if signal is not None:
                return signal
        return None

    def execute(self, s: Node, env: Env) -> _Signal | None:
        self._tick(s)
        k = s.kind
        if k == "expr":
            self.evaluate(s.a, env)
        elif k == "var":
            value = None if s.c is None else self.evaluate(s.c, env)
            env.define(s.a, self.coerce(value, s.b, f"variable '{s.a}'", s.line), s.d, s.b)
        elif k == "if":
            if truthy(self.evaluate(s.a, env)):
                return self._block(s.b, env)
            if s.c is not None:
                return self._block(s.c, env)
        elif k == "return":
            return _Signal("return", None if s.a is None else self.evaluate(s.a, env))
        elif k == "while":
            while truthy(self.evaluate(s.a, env)):
                signal = self._block(s.b, env)
                if signal is _BREAK:
                    break
                if signal is not None and signal.kind == "return":
                    return signal
                self._tick(s)
        elif k == "for":
            return self._for(s, env)
        elif k == "block":
            return self._block(s.a, env)
        elif k == "break":
            return _BREAK
        elif k == "continue":
            return _CONTINUE
        elif k == "funcdecl":
            if s.a.name not in env.vars:
                env.define(s.a.name, Func.declared(s.a, env), False)
        elif k == "classdecl":
            if env is not self.globals or s.a.name not in self.classes:
                self._declare_class(s.a, env)
        elif k == "try":
            return self._try(s, env)
        elif k == "throw":
            raise CynThrown(self.evaluate(s.a, env), s.line)
        elif k == "emit":
            self.emit(s.a, [self.evaluate(a, env) for a in s.b])
        elif k == "on":
            self.handlers.setdefault(s.a, []).append(Func(s.a, s.b, None, s.c, env))
        elif k == "import":
            self._import(s)
        return None

    def _for(self, s: Node, env: Env) -> _Signal | None:
        name, iterable, body = s.a, s.b, s.c
        if iterable.kind == "range":
            lo, hi = self.evaluate(iterable.a, env), self.evaluate(iterable.b, env)
            if type(lo) is not int or type(hi) is not int:
                raise self.error(iterable.line, iterable.column, "R050", "El rango requiere enteros")
            sequence: Any = range(lo, hi)
        else:
            coll = self.evaluate(iterable, env)
            if type(coll) is list:
                sequence = list(coll)
            elif type(coll) is CDict:
                sequence = coll.keys()
            elif type(coll) is str:
                sequence = graphemes(coll)
            else:
                raise self.error(iterable.line, iterable.column, "R051", f"No se puede iterar sobre {type_name(coll)}")
        for value in sequence:
            self._tick(s)
            loop_env = Env(env)
            loop_env.define(name, value)
            signal = self._block(body, loop_env)
            if signal is _BREAK:
                break
            if signal is not None and signal.kind == "return":
                return signal
        return None

    def _try(self, s: Node, env: Env) -> _Signal | None:
        body, name, catch_body, finally_body = s.a, s.b, s.c, s.d
        try:
            try:
                result = self._block(body, env)
            except CynThrown as t:
                if catch_body is None:
                    raise
                result = self._catch(name, catch_body, t.value, env)
            except CynError as e:
                if catch_body is None or e.code in ("R900", "R901"):
                    raise
                result = self._catch(name, catch_body, e.message, env)
        except (CynError, CynThrown):
            if finally_body is not None:
                self._block(finally_body, env)
            raise
        if finally_body is not None:
            signal = self._block(finally_body, env)
            if signal is not None:
                return signal
        return result

    def _catch(self, name: str | None, body: list[Node], value: Any, env: Env) -> _Signal | None:
        inner = Env(env)
        if name:
            inner.define(name, value)
        return self._block(body, inner)

    def _import(self, s: Node) -> None:
        key = ".".join(s.a)
        if any(key == m or key.startswith(m + ".") for m in BUILTIN_MODULES) or key in self.loaded:
            return
        program = self.module_loader(s.a) if self.module_loader else None
        if program is None:
            raise self.error(s.line, s.column, "R060", f"Módulo no encontrado: {key}")
        self.loaded.add(key)
        previous, self.file = self.file, program.file
        try:
            self._hoist_top(program.statements)
            for statement in program.statements:
                self.execute(statement, self.globals)
        finally:
            self.file = previous

    # -- llamadas
    def emit(self, name: str, args: list) -> None:
        for handler in list(self.handlers.get(name, ())):
            self.call(handler, args)

    def call(self, f: Any, args: list, line: int = 0, column: int = 0) -> Any:
        if type(f) is Func:
            return self._call_func(f, args, f.bound, line)
        if type(f) is ClassDef:
            return self.instantiate(f, args, line)
        raise self.error(line, column, "R070", f"{type_name(f)} no es invocable")

    def _call_func(self, f: Func, args: list, bound: Instance | None, line: int) -> Any:
        if f.native is not None:
            return f.native(self, args)
        self.depth += 1
        try:
            if self.depth > self.limits.max_call_depth:
                raise self.error(line, 0, "R902", "Desbordamiento de pila")
            required = sum(1 for p in f.params if p.default is None)
            if not required <= len(args) <= len(f.params):
                raise self.error(line, 0, "R071", f"'{f.name}' recibió {len(args)} argumento(s)")
            env = Env(f.env, bound, f.owner)
            for i, p in enumerate(f.params):
                value = args[i] if i < len(args) else self.evaluate(p.default, env)
                env.define(p.name, self.coerce(value, p.type, f"parámetro '{p.name}' de {f.name}", line), True, p.type)
            self._hoist_funcs(f.body, env)
            result = None
            for s in f.body:
                signal = self.execute(s, env)
                if signal is not None and signal.kind == "return":
                    result = signal.value
                    break
            if f.ret and f.ret.name != "Void":
                return self.coerce(result, f.ret, f"retorno de {f.name}", line)
            return result
        finally:
            self.depth -= 1

    # -- expresiones
    def evaluate(self, e: Node, env: Env) -> Any:
        self._tick(e)
        k = e.kind
        if k == "lit":
            return e.a
        if k == "ident":
            return self._lookup(e.a, env, e)
        if k == "binary":
            return self._binary(e.a, self.evaluate(e.b, env), self.evaluate(e.c, env), e)
        if k == "call":
            return self._eval_call(e, env)
        if k == "member":
            return self.member(self.evaluate(e.a, env), e.b, e.a.kind == "self", e)
        if k == "assign":
            return self._assign(e, env)
        if k == "index":
            return self._index(self.evaluate(e.a, env), self.evaluate(e.b, env), e)
        if k == "logical":
            left = self.evaluate(e.b, env)
            if e.a == "&&":
                return self.evaluate(e.c, env) if truthy(left) else left
            if e.a == "||":
                return left if truthy(left) else self.evaluate(e.c, env)
            return self.evaluate(e.c, env) if left is None else left
        if k == "unary":
            v = self.evaluate(e.b, env)
            if e.a == "!":
                return not truthy(v)
            if not is_number(v):
                raise self.error(e.line, e.column, "R080", f"No se puede negar {type_name(v)}")
            if type(v) is int and v == INT_MIN:
                raise self.error(e.line, e.column, "R084", "Desbordamiento de entero")
            return -v
        if k == "array":
            return [self.evaluate(x, env) for x in e.a]
        if k == "dict":
            d = CDict()
            for key, value in e.a:
                dk = self.dict_key(self.evaluate(key, env), e.line, e.column)
                d.set(dk, self.evaluate(value, env))
            return d
        if k == "range":
            lo, hi = self.evaluate(e.a, env), self.evaluate(e.b, env)
            if type(lo) is not int or type(hi) is not int:
                raise self.error(e.line, e.column, "R050", "El rango requiere enteros")
            if hi - lo > self.limits.max_array:
                raise self.error(e.line, e.column, "R903", "Rango demasiado grande")
            return list(range(lo, hi))
        if k == "lambda":
            return Func("<lambda>", e.a, None, e.b, env)
        if k == "new":
            cls = self.classes.get(e.a)
            if cls is None:
                raise self.error(e.line, e.column, "R042", f"Clase desconocida: {e.a}")
            return self.instantiate(cls, [self.evaluate(a, env) for a in e.b], e.line)
        if k == "self":
            scope = env
            while scope is not None:
                if scope.self_obj is not None:
                    return scope.self_obj
                scope = scope.parent
        raise self.error(e.line, e.column, "R003", f"'{k}' no está disponible aquí")

    def dict_key(self, v: Any, line: int, column: int = 0) -> Any:
        if type(v) in (int, str, bool):
            return v
        if type(v) is float and math.isfinite(v) and v == math.floor(v):
            return int(v)
        raise self.error(line, column, "R081", f"Clave de diccionario inválida: {type_name(v)}")

    def _eval_call(self, e: Node, env: Env) -> Any:
        callee, arg_nodes = e.a, e.b
        if callee.kind == "member" and callee.a.kind == "super":
            scope: Env | None = env
            while scope is not None and scope.self_obj is None:
                scope = scope.parent
            if scope is None or scope.owner is None or scope.owner.superclass is None:
                raise self.error(e.line, e.column, "R003", "'super' no disponible aquí")
            superclass, name = scope.owner.superclass, callee.b
            args = [self.evaluate(a, env) for a in arg_nodes]
            method = superclass.find_method(name)
            if method:
                return self._call_func(method, args, scope.self_obj, e.line)
            if name == "init":
                return None
            raise self.error(e.line, e.column, "R004", f"La clase base no tiene el método '{name}'")
        f = self.evaluate(callee, env)
        return self.call(f, [self.evaluate(a, env) for a in arg_nodes], e.line, e.column)

    def member(self, target: Any, name: str, via_self: bool, e: Node) -> Any:
        from .stdlib import builtin_member

        t = type(target)
        if t is Instance:
            if not via_self and target.cls.is_private(name):
                raise self.error(e.line, e.column, "R005", f"'{name}' es privado en {target.cls.name}")
            found, value = self._self_member(target, name)
            if found:
                return value
        elif t is ClassDef:
            c = target
            while c:
                if name in c.statics:
                    return c.statics[name]
                c = c.superclass
            if name == "name":
                return target.name
        elif t is Module:
            if name in target.members:
                return target.members[name]
        elif target is None:
            raise self.error(e.line, e.column, "R006", f"Acceso a '{name}' sobre null")
        else:
            found, value = builtin_member(self, target, name, e.line, e.column)
            if found:
                return value
        raise self.error(e.line, e.column, "R004", f"{type_name(target)} no tiene el miembro '{name}'")

    def _index(self, target: Any, index: Any, e: Node) -> Any:
        if type(target) is CDict:
            return target.get(self.dict_key(index, e.line, e.column))
        if type(target) in (list, str) and type(index) is int:
            items = target if type(target) is list else graphemes(target)
            if 0 <= index < len(items):
                return items[index]
            raise self.error(e.line, e.column, "R082", f"Índice {index} fuera de rango (tamaño {len(items)})")
        raise self.error(e.line, e.column, "R083", f"No se puede indexar {type_name(target)} con {type_name(index)}")

    def _assign(self, e: Node, env: Env) -> Any:
        target, op, rhs = e.a, e.b, e.c

        def combine(old: Any) -> Any:
            value = self.evaluate(rhs, env)
            return value if op == "=" else self._binary(op[:-1], old, value, e)

        if target.kind == "ident":
            value = combine(None if op == "=" else self._lookup(target.a, env, e))
            self._assign_name(target.a, value, env, e)
            return value
        if target.kind == "member":
            obj, name = self.evaluate(target.a, env), target.b
            via_self = target.a.kind == "self"
            if type(obj) is not Instance:
                raise self.error(e.line, e.column, "R007", f"No se puede asignar a un miembro de {type_name(obj)}")
            if not via_self and obj.cls.is_private(name):
                raise self.error(e.line, e.column, "R005", f"'{name}' es privado en {obj.cls.name}")
            value = combine(None if op == "=" else self.member(obj, name, via_self, e))
            self._set_field(obj, name, value, e)
            return value
        coll, index = self.evaluate(target.a, env), self.evaluate(target.b, env)
        if type(coll) is list:
            if type(index) is not int or not 0 <= index < len(coll):
                raise self.error(e.line, e.column, "R082", "Índice fuera de rango")
            value = combine(coll[index])
            if index >= len(coll):
                raise self.error(e.line, e.column, "R082", "Índice fuera de rango")
            coll[index] = value
            return value
        if type(coll) is CDict:
            key = self.dict_key(index, e.line, e.column)
            value = combine(coll.get(key))
            coll.set(key, value)
            return value
        raise self.error(e.line, e.column, "R083", f"No se puede asignar por índice en {type_name(coll)}")

    def _int(self, value: int, e: Node) -> int:
        if INT_MIN <= value <= INT_MAX:
            return value
        raise self.error(e.line, e.column, "R084", "Desbordamiento de entero")

    def _binary(self, op: str, a: Any, b: Any, e: Node) -> Any:
        if op == "==":
            return equal(a, b)
        if op == "!=":
            return not equal(a, b)

        def bad() -> CynError:
            return self.error(e.line, e.column, "R080",
                              f"Operador '{op}' no aplicable a {type_name(a)} y {type_name(b)}")

        if type(a) is int and type(b) is int:
            if op == "+":
                return self._int(a + b, e)
            if op == "-":
                return self._int(a - b, e)
            if op == "*":
                return self._int(a * b, e)
            if op in ("/", "%"):
                if b == 0:
                    raise self.error(e.line, e.column, "R085", "División por cero")
                q = abs(a) // abs(b)  # trunca hacia cero
                if (a < 0) != (b < 0):
                    q = -q
                return self._int(q, e) if op == "/" else a - b * q
        elif op == "+" and (type(a) is str or type(b) is str):
            left, right = self.text(a, e.line), self.text(b, e.line)
            self.check_string(len(left) + len(right), e.line, e.column)
            return left + right
        elif type(a) is str and type(b) is str:
            x, y = a, b
            if op == "<":
                return x < y
            if op == ">":
                return x > y
            if op == "<=":
                return x <= y
            if op == ">=":
                return x >= y
            raise bad()
        elif type(a) is list and type(b) is list and op == "+":
            self.check_array(len(a) + len(b), e.line, e.column)
            return a + b
        elif is_number(a) and is_number(b):
            a, b = float(a), float(b)
            if op == "+":
                return a + b
            if op == "-":
                return a - b
            if op == "*":
                return a * b
            if op in ("/", "%"):
                if b == 0:
                    raise self.error(e.line, e.column, "R085", "División por cero")
                if op == "/":
                    return a / b
                return math.nan if math.isinf(a) else math.fmod(a, b)
        else:
            raise bad()
        if op == "<":
            return a < b
        if op == ">":
            return a > b
        if op == "<=":
            return a <= b
        if op == ">=":
            return a >= b
        raise bad()
