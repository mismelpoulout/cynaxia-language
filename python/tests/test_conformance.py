import json
import subprocess
import sys
from pathlib import Path

import pytest

from cyn import CynError, CynModule, check

PACKAGE = Path(__file__).resolve().parents[1]
ROOT = PACKAGE.parent / "conformance"
PROGRAMS = sorted((ROOT / "tests").rglob("*.cyn"))
CASES = json.loads((ROOT / "host" / "reglas.json").read_text(encoding="utf-8"))
RULES = CynModule.load(ROOT / "host" / "reglas.cyn")


@pytest.mark.parametrize("source", PROGRAMS, ids=lambda p: f"{p.parent.name}/{p.stem}")
def test_program(source: Path) -> None:
    run = subprocess.run([sys.executable, "-m", "cyn", "run", str(source)], capture_output=True, text=True,
                         cwd=PACKAGE, timeout=120)
    out, err = source.with_suffix(".out"), source.with_suffix(".err")
    assert run.stdout == (out.read_text(encoding="utf-8") if out.exists() else "")
    if not err.exists():
        assert run.returncode == 0, run.stderr
        return
    code, *line = err.read_text().split()
    assert run.returncode == 1
    first = run.stderr.splitlines()[0]
    assert f"error[{code}]" in first
    if line:
        assert f":{line[0]}:" in first


@pytest.mark.parametrize("case", CASES, ids=lambda c: c["call"])
def test_host_case(case: dict) -> None:
    if "error" in case:
        with pytest.raises(CynError) as caught:
            RULES.call(case["call"], *case["args"])
        expected = case["error"]
        assert caught.value.code in ([expected] if isinstance(expected, str) else expected)
    else:
        assert json.dumps(RULES.call(case["call"], *case["args"])) == json.dumps(case["expect"])


def test_integrity_is_enforced() -> None:
    with pytest.raises(CynError):
        CynModule.load(ROOT / "host" / "reglas.cyn", sha256="0" * 64)


def test_python_objects_never_reach_scripts() -> None:
    with pytest.raises(TypeError):
        RULES.call("eco", object())


def test_natives_are_an_explicit_list() -> None:
    with pytest.raises(CynError) as caught:
        CynModule('func f() { return open("/etc/passwd") }')
    assert caught.value.code == "S001"
    module = CynModule("func f(x) { return doble(x) }", natives={"doble": lambda x: x * 2})
    assert module.call("f", 4) == 8


@pytest.mark.parametrize("source", ["(" * 5000, "[" * 5000, "if 1 {" * 5000, "1" + "+1" * 100_000,
                                    "-" * 5000 + "1", "a" + ".a" * 100_000, "9" * 10_000],
                         ids=["parens", "brackets", "blocks", "sum", "negations", "members", "digits"])
def test_hostile_sources_give_diagnostics_not_crashes(source: str) -> None:
    assert check(source)


def test_calls_do_not_share_state() -> None:
    module = CynModule("var n = 0\nfunc f() { n += 1\n return n }")
    assert [module.call("f"), module.call("f")] == [1, 1]
