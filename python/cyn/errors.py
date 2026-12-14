"""Diagnósticos de CYN (especificación §14)."""

from __future__ import annotations


class CynError(Exception):
    """Error léxico, sintáctico, semántico o de ejecución, con su código normativo."""

    def __init__(self, code: str, message: str, file: str = "<input>", line: int = 0,
                 column: int = 0, severity: str = "error") -> None:
        super().__init__(message)
        self.code, self.message, self.file = code, message, file
        self.line, self.column, self.severity = line, column, severity

    def __str__(self) -> str:
        return f"{self.file}:{self.line}:{self.column}: {self.severity}[{self.code}]: {self.message}"


class CynThrown(Exception):
    """Valor lanzado con `throw` que todavía no ha sido capturado."""

    def __init__(self, value: object, line: int = 0) -> None:
        super().__init__("throw")
        self.value, self.line = value, line
