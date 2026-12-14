"""`cyn-py run archivo.cyn` — contrato de la suite de conformidad."""

from __future__ import annotations

import sys
from pathlib import Path

from . import Checker, CynError, Interpreter, parse


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    if len(args) != 2 or args[0] not in ("run", "check"):
        print("uso: cyn-py run|check archivo.cyn", file=sys.stderr)
        return 2
    command, file = args
    try:
        program = parse(Path(file).read_text(encoding="utf-8"), file)
        errors = [d for d in Checker().check(program) if d.severity == "error"]
        if errors:
            for d in errors:
                print(d, file=sys.stderr)
            return 1
        if command == "run":
            Interpreter().run(program)
    except CynError as error:
        sys.stdout.flush()
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
