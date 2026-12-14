"""CYN para Python: implementación del Núcleo del lenguaje (especificación 0.1)."""

from .checker import Checker
from .errors import CynError, CynThrown
from .host import POLICY_LIMITS, CynModule, from_cyn, to_cyn
from .interpreter import Interpreter, Limits
from .parser import parse

__version__ = "0.1.0"
LANGUAGE_VERSION = "0.1"


def check(source: str, file: str = "<input>") -> list[CynError]:
    """Diagnósticos léxicos, sintácticos y semánticos (lista vacía: programa limpio)."""
    try:
        return Checker().check(parse(source, file))
    except CynError as error:
        return [error]


__all__ = ["Checker", "CynError", "CynModule", "CynThrown", "Interpreter", "Limits", "POLICY_LIMITS",
           "check", "from_cyn", "parse", "to_cyn"]
