const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
// Run from the repository root. Override for another installed OHOS SDK; this
// exercises actual bridge source with mocked platform APIs, not a device.
const etsLoader = process.env.OHOS_ETS_LOADER;
if (!etsLoader) {
  throw new Error('Set OHOS_ETS_LOADER to the installed ETS loader directory.');
}
for (const moduleName of ['typescript', 'json5']) {
  if (!fs.existsSync(path.join(etsLoader, 'node_modules', moduleName))) {
    throw new Error(`OHOS_ETS_LOADER is missing node_modules/${moduleName}.`);
  }
}
const ts = require(path.join(etsLoader, 'node_modules/typescript'));

function loadBridge(file, imports, globals = {}) {
  const source = fs.readFileSync(file, 'utf8');
  const code = ts.transpileModule(source, {
    fileName: file.replace(/\.ets$/, '.ts'),
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
  }).outputText;
  const mod = { exports: {} };
  vm.runInNewContext(code, {
    exports: mod.exports, module: mod,
    require: name => {
      assert.ok(name in imports, `unexpected import ${name}`);
      return imports[name];
    },
    console, Uint8Array, ArrayBuffer, ...globals,
  }, { filename: file });
  return mod.exports;
}

async function main() {
  const persistence = [];
  const bridge = loadBridge('ohos/entry/src/main/ets/entryability/DocumentBridge.ets', {
    '@kit.AbilityKit': { wantConstant: { Flags: {
      FLAG_AUTH_READ_URI_PERMISSION: 1, FLAG_AUTH_WRITE_URI_PERMISSION: 2,
    } } },
    './PickerBridge': { persistDocumentPermission: async (uri, modes) => persistence.push([uri, modes]) },
  });
  const calls = [];
  let handler;
  const channel = {
    setMethodCallHandler: value => { handler = value; },
    invokeMethod: (method, doc) => calls.push([method, doc.uri]),
  };
  const want = name => ({ uri: `file://docs/${name}.md`, flags: 1 });
  const take = () => {
    let result;
    handler.onMethodCall({ method: 'takePending' }, { success: value => { result = value; } });
    return Array.from(result, doc => doc.uri);
  };
  bridge.queueDocument(want('a'));
  bridge.attachDocumentChannel(channel);
  bridge.deliverDocument(want('b'));
  assert.deepEqual(calls, []);
  assert.deepEqual(take(), ['file://docs/a.md', 'file://docs/b.md']);
  bridge.deliverDocument(want('c'));
  assert.deepEqual(calls, [['open', 'file://docs/c.md']]);
  assert.deepEqual(take(), []);
  bridge.detachDocumentChannel();
  assert.equal(handler, null);
  bridge.deliverDocument(want('d'));
  bridge.attachDocumentChannel(channel);
  assert.deepEqual(take(), ['file://docs/d.md']);
  assert.equal(calls.length, 1);
  bridge.deliverDocument({ uri: 'https://remote/a.md' });
  assert.equal(calls.length, 1);
  assert.equal(persistence.length, 4);
  assert.ok(persistence.every(([, modes]) => modes === 1));
  console.log('PASS actual DocumentBridge: cold A + pre-handshake B; post-handshake C; teardown/rebind D; exact-once order and grant masks.');

  let supported = true;
  let denyPersistWrite = false;
  let denyActivate = false;
  let denyOpen = false;
  const actions = [];
  const warnings = [];
  const picker = loadBridge('ohos/entry/src/main/ets/entryability/PickerBridge.ets', {
    '@ohos.file.fs': { default: {
      OpenMode: { READ_ONLY: 0, WRITE_ONLY: 1, TRUNC: 2 },
      open: async (uri, mode) => {
        actions.push(['open', mode]);
        if (denyOpen) throw new Error('access denied');
        return { fd: 5 };
      },
      stat: async () => ({ size: 3 }),
      read: async (fd, buffer) => { new Uint8Array(buffer).set([35, 32, 120]); return 3; },
      write: async (fd, buffer, options) => actions.push(['write', options.length]),
      close: async () => {},
    } },
    '@ohos.file.picker': { default: {
      DocumentSelectOptions: class {}, DocumentSaveOptions: class {},
      DocumentSelectMode: { FILE: 0, FOLDER: 1 },
      DocumentViewPicker: class {
        async select() { return ['file://docs/picked.md']; }
        async save() { return ['file://docs/saved.md']; }
      },
    } },
    '@ohos.file.photoAccessHelper': { default: {} },
    '@ohos.fileshare': { default: {
      OperationMode: { READ_MODE: 1, WRITE_MODE: 2 },
      persistPermission: async policies => {
        const mode = policies[0].operationMode;
        actions.push(['persist', mode]);
        if (denyPersistWrite && mode === 2) throw { code: 13900001, message: 'write not granted' };
      },
      activatePermission: async policies => {
        actions.push(['activate', policies[0].operationMode]);
        if (denyActivate) throw { code: 13900001, message: 'no persistent grant' };
      },
    } },
  }, {
    canIUse: name => {
      assert.equal(name, 'SystemCapability.FileManagement.AppFileService.FolderAuthorization');
      return supported;
    },
    console: { warn: value => warnings.push(value) },
  });
  const call = (method, args = {}) => new Promise(resolve => {
    picker.handlePickerCall({}, { method, argument: key => args[key] }, {
      success: value => resolve({ value }),
      error: (code, message) => resolve({ code, message }),
    });
  });
  let result = await call('pickDocument', { folder: false, extensions: ['md'] });
  assert.equal(result.value.uri, 'file://docs/picked.md');
  assert.deepEqual(actions, [['persist', 1], ['persist', 2]]);
  actions.length = 0;
  result = await call('saveDocument', { suggestedName: 'a.md' });
  assert.equal(result.value.uri, 'file://docs/saved.md');
  assert.deepEqual(actions, [['persist', 1], ['persist', 2]]);
  actions.length = 0;
  denyPersistWrite = true;
  await picker.persistDocumentPermission('file://docs/read-only.md', 3);
  assert.deepEqual(actions, [['persist', 1], ['persist', 2]]);
  assert.ok(warnings.some(line => line.includes('Could not persist document mode 2')));
  actions.length = 0;
  supported = false;
  result = await call('pickDocument', { extensions: [] });
  assert.equal(result.value.uri, 'file://docs/picked.md');
  assert.deepEqual(actions, []);
  result = await call('readUri', { uri: 'file://docs/temporary.md' });
  assert.deepEqual(Array.from(result.value), [35, 32, 120]);
  assert.deepEqual(actions, [['open', 0]]);
  actions.length = 0;
  supported = true;
  denyActivate = true;
  result = await call('readUri', { uri: 'file://docs/temporary.md' });
  assert.deepEqual(Array.from(result.value), [35, 32, 120]);
  assert.deepEqual(actions, [['activate', 1], ['open', 0]]);
  actions.length = 0;
  denyActivate = false;
  await call('writeUri', { uri: 'file://docs/saved.md', bytes: new Uint8Array([1, 2]) });
  assert.deepEqual(actions, [['activate', 2], ['open', 3], ['write', 2]]);
  denyOpen = true;
  result = await call('readUri', { uri: 'file://docs/expired.md' });
  assert.equal(result.code, 'DOCUMENT_ACCESS_ERROR');
  assert.ok(result.message.includes('重新选择文件'));
  console.log('PASS actual PickerBridge: persist select/save; separate read/write; unsupported capability; temporary fallback; activate-before-IO; actionable reopen failure.');
}
main().catch(error => { console.error(error); process.exitCode = 1; });
