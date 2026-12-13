'use strict';
const vscode = require('vscode');
const path = require('path');
const api = require('./data/api.json');
const { scanSymbols, completionContext, signatureParams, callContext, basicCheck } = require('./lib/analyze');
const { findCyn, lint } = require('./lib/cyn-cli');

const LANG = 'cyn';
const K = vscode.CompletionItemKind;
const md = (s) => { const m = new vscode.MarkdownString(s); m.isTrusted = false; return m; };
let output, diagnostics, statusItem, cynMissingWarned = false;
const timers = new Map();
const symbolCache = new Map();           // uri → símbolos del archivo
let workspaceScanned = false;

// ---------- catálogo ----------
const moduleNames = Object.keys(api.modules);
const globalFns = new Map(api.globals.map(g => [g.name, g]));
const entityMembers = api.entity;

function memberItems(list, label) {
  return list.map(m => {
    const isFn = m.kind === 'fn' || (m.sig || '').includes('(');
    const it = new vscode.CompletionItem(m.name, isFn ? K.Method : K.Property);
    it.detail = m.sig;
    it.documentation = md(m.doc || '');
    if (isFn) {
      const params = signatureParams(m.sig);
      it.insertText = new vscode.SnippetString(params.length ? `${m.name}($1)` : `${m.name}()`);
      if (params.length) it.command = { command: 'editor.action.triggerParameterHints', title: 'Parámetros' };
    }
    it.sortText = '0' + m.name;
    return it;
  });
}

function keywordItems() {
  return Object.entries(api.keywords).map(([k, doc]) => {
    const it = new vscode.CompletionItem(k, ['true', 'false', 'null'].includes(k) ? K.Constant : K.Keyword);
    it.detail = 'palabra clave'; it.documentation = md(doc); it.sortText = '5' + k; return it;
  });
}

// ---------- símbolos del documento y del proyecto ----------
function symbolsOf(doc) { const s = scanSymbols(doc.getText(), doc.uri.fsPath); symbolCache.set(doc.uri.toString(), s); return s; }

async function scanWorkspace() {
  if (workspaceScanned) return;
  workspaceScanned = true;
  try {
    const files = await vscode.workspace.findFiles('**/*.cyn', '**/{node_modules,.build,Build,builds}/**', 400);
    for (const uri of files) {
      if (symbolCache.has(uri.toString())) continue;
      try { const buf = await vscode.workspace.fs.readFile(uri); symbolCache.set(uri.toString(), scanSymbols(Buffer.from(buf).toString('utf8'), uri.fsPath)); } catch { /* ignora */ }
    }
  } catch { /* sin espacio de trabajo */ }
}
function allSymbols() { return [].concat(...symbolCache.values()); }
const topLevel = (s) => !s.container;

function classChain(name, syms) {
  const seen = new Set(), chain = [];
  let cur = name;
  while (cur && !seen.has(cur)) { seen.add(cur); chain.push(cur); const c = syms.find(s => s.kind === 'class' && s.name === cur); cur = c ? c.extends : null; }
  return chain;
}

function enclosingClass(doc, position) {
  const syms = symbolsOf(doc).filter(s => s.kind === 'class' && s.line <= position.line);
  return syms.length ? syms[syms.length - 1].name : null;
}

// ---------- proveedores ----------
const completionProvider = {
  async provideCompletionItems(doc, position) {
    const prefixLine = doc.lineAt(position.line).text.slice(0, position.character);
    const ctx = completionContext(prefixLine);
    if (ctx.kind === 'none') return undefined;
    await scanWorkspace();
    const syms = allSymbols();
    if (ctx.kind === 'member') {
      const mod = api.modules[ctx.object];
      if (mod) return memberItems(mod.members);
      if (ctx.object === 'self') {
        const cls = enclosingClass(doc, position);
        const own = [];
        for (const c of classChain(cls, syms)) for (const s of syms.filter(x => x.container === c)) {
          const it = new vscode.CompletionItem(s.name, s.kind === 'func' ? K.Method : K.Field);
          it.detail = s.sig; it.documentation = md(`Declarado en \`${c}\` (${path.basename(s.file)})`); it.sortText = '0' + s.name; own.push(it);
        }
        return own.concat(memberItems(entityMembers));
      }
      // objeto de tipo desconocido: miembros de entidad + métodos de colecciones/texto (los más probables)
      const items = memberItems(entityMembers);
      const extra = [...memberItems(api.stringMethods), ...memberItems(api.arrayMethods), ...memberItems(api.dictMethods)];
      extra.forEach(i => { i.sortText = '9' + i.label; i.documentation = md(`${i.documentation.value}\n\n*(texto / array / diccionario)*`); });
      return items.concat(extra);
    }
    const items = [];
    for (const name of moduleNames) { const it = new vscode.CompletionItem(name, K.Module); it.detail = api.modules[name].doc; it.sortText = '1' + name; items.push(it); }
    for (const g of api.globals) { const it = new vscode.CompletionItem(g.name, K.Function); it.detail = g.sig; it.documentation = md(g.doc); it.insertText = new vscode.SnippetString(`${g.name}($1)`); it.sortText = '2' + g.name; items.push(it); }
    for (const t of api.types) { const it = new vscode.CompletionItem(t, K.Class); it.detail = 'tipo'; it.sortText = '4' + t; items.push(it); }
    for (const h of api.hooks) { const it = new vscode.CompletionItem(h.name, K.Snippet); it.detail = 'evento del motor'; it.documentation = md(h.doc); it.insertText = new vscode.SnippetString(h.snippet); it.sortText = '3' + h.name; items.push(it); }
    const seen = new Set();
    for (const s of syms.filter(topLevel)) {
      const key = s.kind + s.name; if (seen.has(key)) continue; seen.add(key);
      const it = new vscode.CompletionItem(s.name, s.kind === 'class' ? K.Class : s.kind === 'func' ? K.Function : K.Variable);
      it.detail = s.sig; it.documentation = md(`Definido en \`${path.basename(s.file)}\``); it.sortText = '1' + s.name;
      if (s.kind === 'func') it.insertText = new vscode.SnippetString(s.params ? `${s.name}($1)` : `${s.name}()`);
      items.push(it);
    }
    return items.concat(keywordItems());
  }
};

function lookupMember(object, name, doc, position) {
  const mod = api.modules[object];
  if (mod) return mod.members.find(m => m.name === name) ? { ...mod.members.find(m => m.name === name), owner: object } : null;
  const e = entityMembers.find(m => m.name === name) || api.stringMethods.find(m => m.name === name) || api.arrayMethods.find(m => m.name === name) || api.dictMethods.find(m => m.name === name);
  return e ? { ...e, owner: object } : null;
}

const hoverProvider = {
  provideHover(doc, position) {
    const range = doc.getWordRangeAtPosition(position, /[A-Za-z_]\w*/);
    if (!range) return null;
    const word = doc.getText(range);
    const before = doc.lineAt(position.line).text.slice(0, range.start.character);
    const m = /([A-Za-z_]\w*)\s*\.\s*$/.exec(before);
    if (m) {
      const info = lookupMember(m[1], word, doc, position);
      if (info) return new vscode.Hover(md(`\`\`\`cyn\n${info.owner}.${info.sig}\n\`\`\`\n${info.doc}`), range);
    }
    if (api.modules[word]) return new vscode.Hover(md(`**${word}** — ${api.modules[word].doc}`), range);
    if (globalFns.has(word)) { const g = globalFns.get(word); return new vscode.Hover(md(`\`\`\`cyn\n${g.sig}\n\`\`\`\n${g.doc}`), range); }
    if (api.keywords[word]) return new vscode.Hover(md(`**${word}** — ${api.keywords[word]}`), range);
    const h = api.hooks.find(x => x.name === word); if (h) return new vscode.Hover(md(`**${word}** — ${h.doc}`), range);
    const s = allSymbols().find(x => x.name === word && !x.container) || symbolsOf(doc).find(x => x.name === word);
    if (s) return new vscode.Hover(md(`\`\`\`cyn\n${s.sig}\n\`\`\`\nDefinido en \`${path.basename(s.file)}:${s.line + 1}\``), range);
    return null;
  }
};

const signatureProvider = {
  provideSignatureHelp(doc, position) {
    const ctx = callContext(doc.lineAt(position.line).text.slice(0, position.character));
    if (!ctx) return null;
    let sig = null, label = null;
    const parts = ctx.callee.split('.');
    if (parts.length === 2 && api.modules[parts[0]]) { const m = api.modules[parts[0]].members.find(x => x.name === parts[1]); if (m && m.kind === 'fn') { sig = m.sig; label = `${parts[0]}.${m.sig}`; var docText = m.doc; } }
    else if (parts.length === 1 && globalFns.has(parts[0])) { const g = globalFns.get(parts[0]); sig = g.sig; label = g.sig; docText = g.doc; }
    else if (parts.length === 1) { const s = allSymbols().find(x => x.name === parts[0] && x.kind === 'func'); if (s) { sig = `${s.name}(${s.params})`; label = s.sig; docText = `Definido en ${path.basename(s.file)}`; } }
    else if (parts.length === 2) { const m = entityMembers.find(x => x.name === parts[1] && x.kind === 'fn'); if (m) { sig = m.sig; label = m.sig; docText = m.doc; } }
    if (!sig) return null;
    const params = signatureParams(sig);
    const info = new vscode.SignatureInformation(label, md(docText || ''));
    info.parameters = params.map(p => new vscode.ParameterInformation(p));
    const help = new vscode.SignatureHelp();
    help.signatures = [info]; help.activeSignature = 0; help.activeParameter = Math.min(ctx.argIndex, Math.max(0, params.length - 1));
    return help;
  }
};

const definitionProvider = {
  async provideDefinition(doc, position) {
    const range = doc.getWordRangeAtPosition(position, /[A-Za-z_]\w*/);
    if (!range) return null;
    await scanWorkspace(); symbolsOf(doc);
    const word = doc.getText(range);
    return allSymbols().filter(s => s.name === word && s.kind !== 'var' || (s.name === word && !s.container))
      .map(s => new vscode.Location(vscode.Uri.file(s.file), new vscode.Position(s.line, 0)));
  }
};

const documentSymbolProvider = {
  provideDocumentSymbols(doc) {
    const kinds = { class: vscode.SymbolKind.Class, func: vscode.SymbolKind.Function, var: vscode.SymbolKind.Variable };
    return symbolsOf(doc).map(s => {
      const line = doc.lineAt(Math.min(s.line, doc.lineCount - 1));
      return new vscode.SymbolInformation(s.name, s.container ? (s.kind === 'func' ? vscode.SymbolKind.Method : vscode.SymbolKind.Field) : kinds[s.kind], s.container || '', new vscode.Location(doc.uri, line.range));
    });
  }
};

// ---------- diagnósticos ----------
const cfg = () => vscode.workspace.getConfiguration('cyn');

function toRange(doc, line1, col1, len) {
  const line = Math.max(0, Math.min((line1 || 1) - 1, doc.lineCount - 1));
  const text = doc.lineAt(line).text;
  const col = Math.max(0, Math.min((col1 || 1) - 1, text.length));
  let end = col + (len || 0);
  if (!len) { const w = /^[A-Za-z_]\w*|^\d+|^./.exec(text.slice(col)); end = col + (w ? w[0].length : 1); }
  return new vscode.Range(line, col, line, Math.min(Math.max(end, col + 1), Math.max(text.length, col + 1)));
}

async function runLint(doc) {
  if (doc.languageId !== LANG || !cfg().get('diagnostics.enable', true)) { diagnostics.delete(doc.uri); return; }
  const version = doc.version;
  let list = [], source = 'cyn';
  if (doc.uri.scheme === 'file') {
    const cyn = findCyn(cfg().get('cliPath', ''), path.dirname(doc.uri.fsPath));
    if (cyn) {
      try { list = (await lint(cyn, doc.uri.fsPath, doc.getText())).map(d => ({ range: toRange(doc, d.line, d.column), message: d.message, code: d.code, severity: d.severity })); statusOk(cyn); }
      catch (e) { output.appendLine(`[lint] ${e.message}`); list = null; }
    } else { list = null; warnMissingCyn(); }
  }
  if (list === null || doc.uri.scheme !== 'file') {      // sin herramienta: sólo comprobaciones básicas de estructura
    source = 'cyn (básico)';
    list = basicCheck(doc.getText()).map(d => ({ range: new vscode.Range(d.line, d.column, d.line, d.column + Math.max(1, d.length)), message: d.message, severity: d.severity }));
    statusBasic();
  }
  if (doc.version !== version) return;                  // el texto cambió mientras tanto
  const sev = { error: vscode.DiagnosticSeverity.Error, warning: vscode.DiagnosticSeverity.Warning };
  diagnostics.set(doc.uri, list.map(d => {
    const x = new vscode.Diagnostic(d.range, d.message, sev[d.severity] ?? vscode.DiagnosticSeverity.Information);
    x.source = source; if (d.code) x.code = d.code; return x;
  }));
}

function schedule(doc) {
  if (doc.languageId !== LANG) return;
  const key = doc.uri.toString();
  clearTimeout(timers.get(key));
  timers.set(key, setTimeout(() => runLint(doc), cfg().get('diagnostics.delay', 400)));
}

function warnMissingCyn() {
  if (cynMissingWarned) return;
  cynMissingWarned = true;
  vscode.window.showInformationMessage('CYN: no se encontró la herramienta `cyn`; sólo se comprueban llaves y cadenas. Compílala con `swift build -c release --product cyn` o indica su ruta.', 'Indicar ruta', 'Ver documentación')
    .then(c => { if (c === 'Indicar ruta') vscode.commands.executeCommand('cyn.setCliPath'); else if (c === 'Ver documentación') vscode.commands.executeCommand('cyn.openDocs'); });
}
function statusOk(cyn) { statusItem.text = '$(check) CYN'; statusItem.tooltip = `Errores en vivo con ${cyn}`; statusItem.show(); }
function statusBasic() { statusItem.text = '$(warning) CYN básico'; statusItem.tooltip = 'Herramienta `cyn` no encontrada: sólo se comprueban llaves y cadenas. Clic para indicar su ruta.'; statusItem.command = 'cyn.setCliPath'; statusItem.show(); }

// ---------- activación ----------
function activate(context) {
  output = vscode.window.createOutputChannel('CYN');
  diagnostics = vscode.languages.createDiagnosticCollection('cyn');
  statusItem = vscode.window.createStatusBarItem(vscode.StatusBarAlignment.Right, 50);
  const sel = { language: LANG };
  context.subscriptions.push(
    output, diagnostics, statusItem,
    vscode.languages.registerCompletionItemProvider(sel, completionProvider, '.'),
    vscode.languages.registerHoverProvider(sel, hoverProvider),
    vscode.languages.registerSignatureHelpProvider(sel, signatureProvider, '(', ','),
    vscode.languages.registerDefinitionProvider(sel, definitionProvider),
    vscode.languages.registerDocumentSymbolProvider(sel, documentSymbolProvider),
    vscode.workspace.onDidOpenTextDocument(d => { if (d.languageId === LANG) { symbolsOf(d); schedule(d); } }),
    vscode.workspace.onDidChangeTextDocument(e => { if (e.document.languageId === LANG) { symbolCache.set(e.document.uri.toString(), scanSymbols(e.document.getText(), e.document.uri.fsPath)); schedule(e.document); } }),
    vscode.workspace.onDidSaveTextDocument(d => { if (d.languageId === LANG) { clearTimeout(timers.get(d.uri.toString())); runLint(d); } }),
    vscode.workspace.onDidCloseTextDocument(d => { diagnostics.delete(d.uri); timers.delete(d.uri.toString()); }),
    vscode.workspace.onDidChangeConfiguration(e => { if (e.affectsConfiguration('cyn')) { cynMissingWarned = false; vscode.workspace.textDocuments.forEach(schedule); } }),
    vscode.window.onDidChangeActiveTextEditor(ed => { if (ed && ed.document.languageId === LANG) statusItem.show(); else statusItem.hide(); }),
    vscode.commands.registerCommand('cyn.openDocs', () => vscode.commands.executeCommand('markdown.showPreview', vscode.Uri.file(path.join(context.extensionPath, 'README.md')))),
    vscode.commands.registerCommand('cyn.showWalkthrough', () => vscode.commands.executeCommand('workbench.action.openWalkthrough', `${context.extension.id}#cyn.gettingStarted`, false)),
    vscode.commands.registerCommand('cyn.checkFile', async () => {
      const ed = vscode.window.activeTextEditor;
      if (!ed || ed.document.languageId !== LANG) return vscode.window.showInformationMessage('Abre un archivo .cyn.');
      await runLint(ed.document);
      const n = (diagnostics.get(ed.document.uri) || []).length;
      vscode.window.showInformationMessage(n ? `CYN: ${n} problema(s) en ${path.basename(ed.document.fileName)}` : `CYN: ${path.basename(ed.document.fileName)} sin errores`);
    }),
    vscode.commands.registerCommand('cyn.setCliPath', async () => {
      const pick = await vscode.window.showOpenDialog({ canSelectMany: false, openLabel: 'Usar esta herramienta cyn', title: 'Selecciona el ejecutable `cyn`' });
      if (pick && pick[0]) await cfg().update('cliPath', pick[0].fsPath, vscode.ConfigurationTarget.Global);
    })
  );
  vscode.workspace.textDocuments.forEach(d => { if (d.languageId === LANG) { symbolsOf(d); schedule(d); } });
  if (vscode.window.activeTextEditor && vscode.window.activeTextEditor.document.languageId === LANG) statusItem.show();
  // primera vez: ofrecer la guía de bienvenida
  if (!context.globalState.get('cyn.welcomed')) {
    context.globalState.update('cyn.welcomed', true);
    vscode.window.showInformationMessage('CYN instalado: errores en vivo, autocompletado y ayuda del motor para archivos .cyn.', 'Ver guía rápida', 'Leer documentación')
      .then(c => { if (c === 'Ver guía rápida') vscode.commands.executeCommand('cyn.showWalkthrough'); else if (c === 'Leer documentación') vscode.commands.executeCommand('cyn.openDocs'); });
  }
}

function deactivate() { timers.forEach(clearTimeout); }
module.exports = { activate, deactivate };
