#!/bin/bash
# Suite de conformidad de CYN. Comprueba que una implementación del lenguaje se comporta como dice la especificación.
#
# Uso:   conformance/run.sh <ejecutable> [filtro]
#   <ejecutable>  programa que acepta  `<ejecutable> run archivo.cyn`  (ver conformance/README.md, "Contrato")
#   [filtro]      texto opcional: solo ejecuta las pruebas cuya ruta lo contenga (p. ej. "classes")
# Código de salida: 0 si todo pasa, 1 si alguna prueba falla.
set -u
IMPL="${1:?Uso: conformance/run.sh <ejecutable> [filtro]}"
FILTER="${2:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
pass=0; fail=0; failed=()
TO=""; command -v timeout >/dev/null && TO="timeout 120"; command -v gtimeout >/dev/null && TO="gtimeout 120"   # límite de tiempo si existe (en macOS: brew install coreutils)
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

for src in $(find "$HERE/tests" -name '*.cyn' | sort); do
  [[ -n "$FILTER" && "$src" != *"$FILTER"* ]] && continue
  base="${src%.cyn}"; name="${base#$HERE/tests/}"
  want_out=""; [[ -f "$base.out" ]] && want_out="$(cat "$base.out"; printf x)" || want_out="x"
  $TO "$IMPL" run "$src" >"$tmp/out" 2>"$tmp/err"; code=$?
  got_out="$(cat "$tmp/out"; printf x)"
  reason=""
  if [[ -f "$base.err" ]]; then
    read -r ecode eline < "$base.err"
    [[ $code -eq 1 ]] || reason="se esperaba código de salida 1 y fue $code"
    grep -Eq "error\[$ecode\]" "$tmp/err" || reason="${reason:+$reason; }no aparece error[$ecode] en stderr"
    if [[ -n "${eline:-}" ]]; then grep -Eq ":$eline:[0-9]+: error\[$ecode\]" "$tmp/err" || reason="${reason:+$reason; }error[$ecode] no está en la línea $eline"; fi
    [[ "$got_out" == "$want_out" ]] || reason="${reason:+$reason; }la salida estándar antes del error no coincide"
  else
    [[ $code -eq 0 ]] || reason="se esperaba código de salida 0 y fue $code ($(head -c 200 "$tmp/err" | tr '\n' ' '))"
    [[ "$got_out" == "$want_out" ]] || reason="${reason:+$reason; }la salida no coincide"
  fi
  if [[ -z "$reason" ]]; then pass=$((pass+1)); else fail=$((fail+1)); failed+=("$name: $reason"); fi
done

printf '%s pruebas correctas, %s fallidas\n' "$pass" "$fail"
for ((i=0;i<${#failed[@]};i++)); do echo "  ✗ ${failed[$i]}"; done
[[ $fail -eq 0 ]]
