#!/usr/bin/env node
// Genera docs/api-del-motor.md a partir de vscode-cyn/data/api.json (la misma fuente que usa el autocompletado de VS Code).
// Uso: node tools/gen-engine-api.js
'use strict';
const fs = require('fs'), path = require('path');
const root = path.resolve(__dirname, '..');
const api = require(path.join(root, 'vscode-cyn/data/api.json'));
const esc = (s) => String(s || '').replace(/\|/g, '\\|');
const row = (m) => `| \`${esc(m.sig)}\` | ${esc(m.doc)} |`;
const table = (items) => ['| Firma | Descripción |', '|---|---|', ...items.map(row)].join('\n');

let out = `# API del motor (Cynaxia Engine)

> Este archivo se genera con \`node tools/gen-engine-api.js\` a partir de \`vscode-cyn/data/api.json\`. No lo edites a mano: edita el JSON y vuelve a generarlo.

Estos módulos y funciones **los añade el motor** al lenguaje; no existen al ejecutar CYN fuera de un juego. Para lo que trae el lenguaje en sí, consulta la [biblioteca estándar](biblioteca-estandar.md).

## Eventos de una entidad

Un script es una clase que extiende \`Node2D\` (o \`Character2D\` si tiene cuerpo físico). El motor llama a estos métodos si existen:

| Método | Cuándo se llama |
|---|---|
${api.hooks.map((h) => `| \`${h.snippet.split('\n')[0].replace(/ \{$/, '')}\` | ${esc(h.doc)} |`).join('\n')}

## Funciones globales

${table(api.globals)}

## Módulos
`;
for (const [name, mod] of Object.entries(api.modules)) {
  out += `\n### ${name}\n\n${mod.doc}\n\n${table(mod.members)}\n`;
}
out += `\n## Miembros de una entidad (\`self\`, \`Scene.find(...)\`, \`other\` en colisiones)\n\n${table(api.entity)}\n`;
out += `\n## Tipos del motor\n\n${api.types.filter((t) => !['Int','Float','Bool','String','Array','Dict','Any','Func','Function','Void','Null'].includes(t)).map((t) => `- \`${t}\``).join('\n')}\n`;
fs.writeFileSync(path.join(root, 'docs/api-del-motor.md'), out);
console.log('docs/api-del-motor.md generado');
