"""Segmentación en caracteres percibidos (§13, `String.length`).

Subconjunto determinista de UAX #29: marcas combinantes, selectores de variación, ZWJ,
tonos de piel, etiquetas, banderas y CRLF. La versión Kotlin usa exactamente las mismas reglas.
No cubre jamo Hangul descompuesto ni los caracteres `Prepend`.
"""

from __future__ import annotations

import unicodedata


def _extends(c: str) -> bool:
    o = ord(c)
    if o < 0x300:
        return False
    return (unicodedata.category(c)[0] == "M" or o in (0x200C, 0x200D) or 0xFE00 <= o <= 0xFE0F
            or 0x1F3FB <= o <= 0x1F3FF or 0xE0020 <= o <= 0xE007F)


def _regional(c: str) -> bool:
    return 0x1F1E6 <= ord(c) <= 0x1F1FF


def graphemes(s: str) -> list[str]:
    if s.isascii() and "\r" not in s:
        return list(s)
    out: list[str] = []
    for c in s:
        if out:
            last = out[-1]
            if (_extends(c) or (last[-1] == "\u200d" and ord(c) > 0x2000)
                    or (c == "\n" and last == "\r")
                    or (_regional(c) and len(last) == 1 and _regional(last))):
                out[-1] = last + c
                continue
        out.append(c)
    return out
