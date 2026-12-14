#!/usr/bin/env node
// Sincroniza la sección "entity" de vscode-cyn/data/api.json con la API real del motor.
// Fuente única: EntityRegistry (Swift), expuesto por `cyn api`.
// Uso: node tools/sync-entity-api.js [--cyn ruta/al/cyn] [--check]
//   --check  no escribe; sale con 1 si api.json está desactualizado (para CI).
'use strict';
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const argv = process.argv.slice(2);
const ci = argv.indexOf('--cyn');
const cyn = ci >= 0 ? argv[ci + 1] : (process.env.CYN_BIN || 'cyn');
const file = path.resolve(__dirname, '../vscode-cyn/data/api.json');
const api = JSON.parse(fs.readFileSync(file, 'utf8'));
let live;
try { live = JSON.parse(execFileSync(cyn, ['api'], { encoding: 'utf8' })).entity; }
catch (e) { console.error(`No pude ejecutar "${cyn} api": ${e.message}`); process.exit(2); }
const next = live.map((m) => ({
  name: m.name, kind: m.kind, sig: m.sig,
  doc: m.doc + (m.characterOnly ? ' (solo Character2D)' : '') + (m.kind === 'prop' && m.readOnly && m.sig.indexOf('Vec2') < 0 ? ' [solo lectura]' : ''),
}));
const same = JSON.stringify(api.entity) === JSON.stringify(next);
if (argv.includes('--check')) { console.log(same ? 'api.json está al día' : 'api.json DESACTUALIZADO: ejecuta node tools/sync-entity-api.js'); process.exit(same ? 0 : 1); }
api.entity = next;
fs.writeFileSync(file, JSON.stringify(api, null, 2) + '\n');
console.log(same ? 'Sin cambios' : `Actualizado: ${next.length} miembros de entidad`);
