'use strict';
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawn } = require('child_process');

function isExecutable(p) { try { fs.accessSync(p, fs.constants.X_OK); return fs.statSync(p).isFile(); } catch { return false; } }

/** Busca la herramienta `cyn`: ajuste explícito → .build/{release,debug}/cyn subiendo desde el archivo → rutas habituales → PATH. */
function findCyn(configured, startDir) {
  if (configured && isExecutable(configured)) return configured;
  let dir = startDir;
  for (let i = 0; dir && i < 10; i++) {
    for (const rel of ['.build/release/cyn', '.build/debug/cyn', 'cyn']) {
      const p = path.join(dir, rel);
      if (isExecutable(p)) return p;
    }
    const up = path.dirname(dir);
    if (up === dir) break;
    dir = up;
  }
  for (const p of ['/opt/homebrew/bin/cyn', '/usr/local/bin/cyn', path.join(os.homedir(), '.local/bin/cyn')]) if (isExecutable(p)) return p;
  for (const d of (process.env.PATH || '').split(path.delimiter)) { const p = path.join(d, 'cyn'); if (d && isExecutable(p)) return p; }
  return null;
}

/** Ejecuta `cyn lint <archivo> --stdin --json` con el texto sin guardar. Resuelve a una lista de diagnósticos (línea/columna base 1). */
function lint(cynPath, filePath, text, timeoutMs = 10000) {
  return new Promise((resolve, reject) => {
    const child = spawn(cynPath, ['lint', filePath, '--stdin', '--json'], { cwd: path.dirname(filePath) });
    let out = '', err = '', done = false;
    const finish = (fn, v) => { if (!done) { done = true; clearTimeout(timer); fn(v); } };
    const timer = setTimeout(() => { child.kill(); finish(reject, new Error('cyn lint: tiempo agotado')); }, timeoutMs);
    child.stdout.on('data', d => { out += d; });
    child.stderr.on('data', d => { err += d; });
    child.on('error', e => finish(reject, e));
    child.on('close', () => {
      const start = out.indexOf('[');
      if (start < 0) return finish(reject, new Error(err.trim() || 'cyn lint no devolvió JSON'));
      try { finish(resolve, JSON.parse(out.slice(start))); } catch (e) { finish(reject, e); }
    });
    child.stdin.on('error', () => {});
    child.stdin.end(text);
  });
}

module.exports = { findCyn, lint };
