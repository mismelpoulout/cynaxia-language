'use strict';
// Lógica pura del plugin (sin dependencias de VS Code): se puede probar con `node test/run.js`.

/** Sustituye comentarios y cadenas por espacios (mantiene saltos de línea y longitudes), para analizar sólo código. */
function stripNonCode(text) {
  let out = '', i = 0;
  const n = text.length;
  while (i < n) {
    const c = text[i], d = text[i + 1];
    if ((c === '/' && d === '/') || c === '#') { while (i < n && text[i] !== '\n') { out += ' '; i++; } }
    else if (c === '/' && d === '*') {
      out += '  '; i += 2;
      while (i < n && !(text[i] === '*' && text[i + 1] === '/')) { out += text[i] === '\n' ? '\n' : ' '; i++; }
      if (i < n) { out += '  '; i += 2; }
    } else if (c === '"') {
      out += '"'; i++;
      while (i < n && text[i] !== '"' && text[i] !== '\n') { if (text[i] === '\\' && i + 1 < n) { out += '  '; i += 2; } else { out += ' '; i++; } }
      if (i < n && text[i] === '"') { out += '"'; i++; }
    } else { out += c; i++; }
  }
  return out;
}

/** Clases, funciones y variables declaradas. Las funciones/variables dentro de una clase llevan `container`. */
function scanSymbols(text, file) {
  const code = stripNonCode(text).split('\n');
  const symbols = [];
  let depth = 0, cls = null, clsDepth = -1;
  code.forEach((line, i) => {
    let m;
    if ((m = /^\s*class\s+([A-Za-z_]\w*)(?:\s+extends\s+([A-Za-z_]\w*))?/.exec(line))) {
      symbols.push({ name: m[1], kind: 'class', line: i, file, sig: `class ${m[1]}` + (m[2] ? ` extends ${m[2]}` : ''), extends: m[2] || null });
      cls = m[1]; clsDepth = depth;
    } else if ((m = /^\s*(?:(?:private|static)\s+)*func\s+([A-Za-z_]\w*)\s*\(([^)]*)\)/.exec(line))) {
      symbols.push({ name: m[1], kind: 'func', line: i, file, sig: `func ${m[1]}(${m[2].trim()})`, params: m[2].trim(), container: cls && depth > clsDepth ? cls : null });
    } else if ((m = /^\s*(?:(?:private|static)\s+)*(var|let|const)\s+([A-Za-z_]\w*)(?:\s*:\s*([A-Za-z_]\w*))?/.exec(line))) {
      const inClass = cls && depth > clsDepth;
      if (inClass || depth === 0) symbols.push({ name: m[2], kind: 'var', line: i, file, sig: `${m[1]} ${m[2]}` + (m[3] ? `: ${m[3]}` : ''), type: m[3] || null, container: inClass ? cls : null });
    }
    for (const ch of line) { if (ch === '{') depth++; else if (ch === '}') { depth--; if (cls && depth <= clsDepth) { cls = null; clsDepth = -1; } } }
  });
  return symbols;
}

/** ¿Está el final del prefijo dentro de una cadena o comentario? */
function insideStringOrComment(linePrefix) {
  const s = stripNonCode(linePrefix + '\u0001');       // el marcador sobrevive sólo si está en código
  return !s.endsWith('\u0001');
}

/** Contexto de autocompletado a partir del texto de la línea hasta el cursor. */
function completionContext(linePrefix) {
  if (insideStringOrComment(linePrefix)) return { kind: 'none' };
  const m = /([A-Za-z_]\w*)\s*\.\s*([A-Za-z_]\w*)?$/.exec(linePrefix);
  if (m) return { kind: 'member', object: m[1], prefix: m[2] || '' };
  const w = /([A-Za-z_]\w*)$/.exec(linePrefix);
  return { kind: 'global', prefix: w ? w[1] : '' };
}

/** Separa los parámetros de una firma `nombre(a, b = 1)` respetando paréntesis y llaves. */
function signatureParams(sig) {
  const open = sig.indexOf('('), close = sig.lastIndexOf(')');
  if (open < 0 || close < open) return [];
  const body = sig.slice(open + 1, close), out = [];
  let depth = 0, cur = '';
  for (const c of body) {
    if ('([{'.includes(c)) depth++; else if (')]}'.includes(c)) depth--;
    if (c === ',' && depth === 0) { out.push(cur.trim()); cur = ''; } else cur += c;
  }
  if (cur.trim()) out.push(cur.trim());
  return out;
}

/** Llamada abierta bajo el cursor: { callee: 'Input.pressed', argIndex }. */
function callContext(linePrefix) {
  const s = stripNonCode(linePrefix);
  let depth = 0, commas = 0;
  for (let i = s.length - 1; i >= 0; i--) {
    const c = s[i];
    if (')]}'.includes(c)) depth++;
    else if ('([{'.includes(c)) {
      if (depth === 0) {
        if (c !== '(') return null;
        const m = /([A-Za-z_]\w*(?:\s*\.\s*[A-Za-z_]\w*)*)\s*$/.exec(s.slice(0, i));
        return m ? { callee: m[1].replace(/\s+/g, ''), argIndex: commas } : null;
      }
      depth--;
    } else if (c === ',' && depth === 0) commas++;
  }
  return null;
}

/** Comprobación mínima sin la herramienta `cyn`: llaves/paréntesis/corchetes sin cerrar y cadenas sin terminar. */
function basicCheck(text) {
  const out = [], stack = [];
  const pairs = { ')': '(', ']': '[', '}': '{' };
  const lines = text.split('\n');
  let inBlock = false;
  lines.forEach((line, li) => {
    for (let i = 0; i < line.length; i++) {
      const c = line[i], d = line[i + 1];
      if (inBlock) { if (c === '*' && d === '/') { inBlock = false; i++; } continue; }
      if (c === '/' && d === '*') { inBlock = true; i++; continue; }
      if ((c === '/' && d === '/') || c === '#') break;
      if (c === '"') {
        let j = i + 1, closed = false;
        while (j < line.length) { if (line[j] === '\\') { j += 2; continue; } if (line[j] === '"') { closed = true; break; } j++; }
        if (!closed) { out.push({ line: li, column: i, length: line.length - i, message: 'Cadena sin cerrar', severity: 'error' }); break; }
        i = j; continue;
      }
      if ('([{'.includes(c)) stack.push({ c, line: li, column: i });
      else if (')]}'.includes(c)) {
        const top = stack.pop();
        if (!top || top.c !== pairs[c]) out.push({ line: li, column: i, length: 1, message: `'${c}' sin pareja`, severity: 'error' });
      }
    }
  });
  if (inBlock) out.push({ line: lines.length - 1, column: 0, length: 1, message: 'Comentario de bloque sin cerrar', severity: 'error' });
  for (const t of stack) out.push({ line: t.line, column: t.column, length: 1, message: `'${t.c}' sin cerrar`, severity: 'error' });
  return out;
}

module.exports = { stripNonCode, scanSymbols, completionContext, signatureParams, callContext, basicCheck, insideStringOrComment };
