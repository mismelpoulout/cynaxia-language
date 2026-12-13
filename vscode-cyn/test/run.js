'use strict';
const assert = require('assert');
const fs = require('fs'), path = require('path'), os = require('os');
const a = require('../lib/analyze');
const { findCyn, lint } = require('../lib/cyn-cli');
const api = require('../data/api.json');
let n = 0; const t = async (name, fn) => { await fn(); n++; console.log('ok -', name); };

(async () => {
  await t('api.json bien formado', () => {
    assert(Object.keys(api.modules).length > 0); assert(api.globals.length > 0);
    for (const m of Object.values(api.modules)) for (const x of m.members) assert(x.name && x.sig);
  });
  await t('completionContext', () => {
    assert.strictEqual(a.completionContext('  Input.').kind, 'member');
    assert.strictEqual(a.completionContext('  Input.').object, 'Input');
    assert.strictEqual(a.completionContext('  var x = "a.').kind, 'none');
    assert.strictEqual(a.completionContext('  // Input.').kind, 'none');
  });
  await t('scanSymbols', () => {
    const s = a.scanSymbols('class A {\n  var hp = 3\n  func hit(n) { }\n}\nfunc top() {}\n', 'x.cyn');
    assert(s.some(x => x.kind === 'class' && x.name === 'A'));
    assert(s.some(x => x.name === 'hit' && x.container === 'A'));
    assert(s.some(x => x.name === 'top' && !x.container));
  });
  await t('callContext / signatureParams', () => {
    const c = a.callContext('Audio.play("x", 1, ');
    assert.strictEqual(c.callee, 'Audio.play'); assert.strictEqual(c.argIndex, 2);
    assert.deepStrictEqual(a.signatureParams('f(a, b)'), ['a', 'b']);
  });
  await t('basicCheck detecta llaves sin cerrar', () => {
    assert(a.basicCheck('func a() {\n').length > 0);
    assert.strictEqual(a.basicCheck('func a() {\n}\n').length, 0);
  });
  const cyn = findCyn('', path.resolve(__dirname, '../../..'));
  if (cyn) {
    await t('cyn lint reporta error de sintaxis', async () => {
      const ds = await lint(cyn, path.join(os.tmpdir(), 'x.cyn'), 'func a( {\n');
      assert(ds.some(d => d.severity === 'error' && d.line >= 1));
    });
    await t('cyn lint acepta código válido', async () => {
      const ds = await lint(cyn, path.join(os.tmpdir(), 'x.cyn'), 'func a() {\n  print("hola")\n}\n');
      assert(!ds.some(d => d.severity === 'error'));
    });
  } else console.log('skip - cyn no encontrado');
  console.log(`${n} pruebas OK`);
})().catch(e => { console.error(e); process.exit(1); });
