const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
// Run from the repository root. Override for another installed OHOS SDK; this
// exercises actual bridge source with mocked platform APIs, not a device.
const etsLoader = process.env.OHOS_ETS_LOADER;
if (!etsLoader) {
  throw new Error('Set OHOS_ETS_LOADER to the ETS loader directory from the installed HarmonyOS SDK (it must contain node_modules/typescript and node_modules/json5).');
}
for (const moduleName of ['typescript', 'json5']) {
  const modulePath = path.join(etsLoader, 'node_modules', moduleName);
  if (!fs.existsSync(modulePath)) {
    throw new Error(`OHOS_ETS_LOADER is missing node_modules/${moduleName}: ${etsLoader}`);
  }
}
const ts = require(path.join(etsLoader, 'node_modules/typescript'));
const json5 = require(path.join(etsLoader, 'node_modules/json5'));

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

async function verifyEntryAbilityOffline(documents, picker) {
  const channels = new Map();
  const outbound = [];
  const onlineActions = [];
  const accountActions = [];
  const shares = [];
  const lifecycle = [];
  const backgrounds = [];
  const startupStorage = new Map([['noteStartupProgress', 0.75]]);
  const startupWrites = [];
  const appStorage = {
    setOrCreate: (key, value) => {
      startupStorage.set(key, value);
      startupWrites.push([key, value]);
    },
  };
  const context = {
    config: { colorMode: 1 },
    startAbility: async want => { onlineActions.push(['startAbility', want]); },
  };
  class FlutterAbility {
    constructor() { this.context = context; }
    onCreate() { lifecycle.push('create'); }
    onNewWant() { lifecycle.push('new-want'); }
    onWindowStageCreate() { lifecycle.push('window'); }
    configureFlutterEngine() { lifecycle.push('configure'); }
    cleanUpFlutterEngine() { lifecycle.push('cleanup'); }
  }
  class MethodChannel {
    constructor(messenger, name) { this.name = name; channels.set(name, this); }
    setMethodCallHandler(handler) { this.handler = handler; }
    invokeMethod(method, document) { outbound.push([this.name, method, document.uri]); }
  }
  const EntryAbility = loadBridge('ohos/entry/src/main/ets/entryability/EntryAbility.ets', {
    '@ohos/flutter_ohos': { FlutterAbility, MethodChannel },
    '@kit.AccountKit': { authentication: {
      HuaweiIDProvider: class {
        constructor() { accountActions.push('provider'); }
        createAuthorizationWithHuaweiIDRequest() { accountActions.push('request'); return {}; }
      },
      AuthenticationController: class {
        constructor() { accountActions.push('controller'); }
        async executeRequest() { accountActions.push('execute'); return { data: { authorizationCode: 'online' } }; }
      },
    } },
    '@kit.ShareKit': { systemShare: {
      SharedData: class { constructor(record) { this.record = record; } },
      ShareController: class {
        constructor(data) { this.data = data; }
        async show(receivedContext) {
          assert.equal(receivedContext, context);
          shares.push(this.data.record);
        }
      },
    } },
    '@kit.AbilityKit': { ConfigurationConstant: { ColorMode: { COLOR_MODE_DARK: 1 } } },
    '@kit.ArkUI': { router: {
      pushUrl: async options => { onlineActions.push(['router', options]); },
    } },
    '../plugins/GeneratedPluginRegistrant': {
      GeneratedPluginRegistrant: { registerWith: () => lifecycle.push('plugins') },
    },
    './PickerBridge': picker,
    './DocumentBridge': documents,
  }, { AppStorage: appStorage }).default;
  let argumentReads = 0;
  const invoke = (channel, method, args = {}) => new Promise(resolve => {
    const handler = channels.get(channel)?.handler;
    assert.ok(handler, `${channel} must be registered`);
    handler.onMethodCall({
      method,
      argument: key => { argumentReads++; return args[key]; },
    }, {
      success: value => resolve({ value }),
      error: (code, message) => resolve({ code, message }),
      notImplemented: () => resolve({ notImplemented: true }),
    });
  });

  documents.detachDocumentChannel();
  const ability = new EntryAbility();
  const want = name => ({ uri: `file://docs/${name}.md`, flags: 1 });
  const engine = { dartExecutor: { getBinaryMessenger: () => ({}) } };
  ability.onCreate(want('entry-cold'), {});
  assert.equal(startupStorage.get('noteStartupProgress'), 0, 'cold start resets old progress');
  ability.configureFlutterEngine(engine);
  assert.equal(startupStorage.get('noteStartupProgress'), 0);
  ability.onNewWant(want('entry-before-ready'), {});
  assert.deepEqual(outbound, []);
  let result = await invoke('qfli_note/documents', 'takePending');
  assert.deepEqual(Array.from(result.value, document => document.uri), [
    'file://docs/entry-cold.md', 'file://docs/entry-before-ready.md',
  ]);
  ability.onNewWant(want('entry-ready'), {});
  assert.deepEqual(outbound, [['qfli_note/documents', 'open', 'file://docs/entry-ready.md']]);
  ability.onWindowStageCreate({
    getMainWindowSync: () => ({ setWindowBackgroundColor: color => backgrounds.push(color) }),
  });
  assert.deepEqual(backgrounds, ['#FF111418']);

  // Reject at channel entry, including malformed/local/custom URL arguments.
  // No online SDK action or argument processing may precede OFFLINE_ONLY.
  for (const method of ['openAgreement', 'openUrl']) {
    for (const url of [undefined, null, '', 'https://example.com', 'http://example.com',
      '//example.com', 'file://docs/local.html', 'javascript:alert(1)', 'obsidian://vault/note']) {
      result = await invoke('qflistudio/platform', method, { url, title: 'Agreement' });
      assert.equal(result.code, 'OFFLINE_ONLY', `${method}(${url}) must remain offline`);
      assert.ok(result.message.length > 0);
    }
  }
  result = await invoke('qflistudio/huawei_account', 'login');
  assert.equal(result.code, 'OFFLINE_ONLY');
  assert.equal(argumentReads, 0);
  assert.deepEqual(onlineActions, []);
  assert.deepEqual(accountActions, []);

  // The actual handler retains progress before any ArkUI splash has mounted.
  // StorageLink can therefore read the latest value without a timing gap.
  for (const [input, expected] of [[0.25, 0.25], [-1, 0], [2, 1], [1, 1]]) {
    result = await invoke('qflistudio/platform', 'startupProgress', { progress: input });
    assert.equal(result.value, null);
    assert.equal(startupStorage.get('noteStartupProgress'), expected);
  }
  const writesBeforeInvalidProgress = startupWrites.length;
  for (const progress of [undefined, null, '0.5', {}, [], NaN, Infinity, -Infinity]) {
    result = await invoke('qflistudio/platform', 'startupProgress', { progress });
    assert.equal(result.code, 'INVALID_PROGRESS');
    assert.equal(startupStorage.get('noteStartupProgress'), 1);
  }
  assert.equal(startupWrites.length, writesBeforeInvalidProgress, 'invalid progress must not write');

  result = await invoke('qflistudio/platform', 'shareText', { title: 'My note', text: '# Local draft' });
  assert.equal(result.value, null);
  assert.equal(shares.length, 1);
  assert.equal(shares[0].title, 'My note');
  assert.equal(shares[0].content, '# Local draft');
  assert.equal(shares[0].utd, 'general.plain-text');
  result = await invoke('qflistudio/platform', 'pickDocument', { extensions: ['md'] });
  assert.equal(result.value.uri, 'file://docs/picked.md');
  result = await invoke('qflistudio/platform', 'saveDocument', { suggestedName: 'offline.md' });
  assert.equal(result.value.uri, 'file://docs/saved.md');
  result = await invoke('qflistudio/platform', 'readUri', { uri: 'file://docs/picked.md' });
  assert.deepEqual(Array.from(result.value), [35, 32, 120]);
  result = await invoke('qflistudio/platform', 'writeUri', {
    uri: 'file://docs/saved.md', bytes: new Uint8Array([35, 32, 120]),
  });
  assert.equal(result.value, null);
  assert.equal((await invoke('qflistudio/platform', 'unknown')).notImplemented, true);
  assert.equal((await invoke('qflistudio/huawei_account', 'unknown')).notImplemented, true);
  assert.deepEqual(onlineActions, []);
  assert.deepEqual(accountActions, []);

  const oldDocuments = channels.get('qfli_note/documents');
  ability.cleanUpFlutterEngine(engine);
  assert.equal(oldDocuments.handler, null);
  ability.onNewWant(want('entry-detached'), {});
  assert.equal(outbound.length, 1);
  ability.configureFlutterEngine(engine);
  assert.equal(startupStorage.get('noteStartupProgress'), 0, 'fresh engine resets completed progress');
  result = await invoke('qfli_note/documents', 'takePending');
  assert.deepEqual(Array.from(result.value, document => document.uri), ['file://docs/entry-detached.md']);
  assert.ok(lifecycle.includes('create') && lifecycle.includes('new-want') &&
    lifecycle.includes('configure') && lifecycle.includes('plugins') &&
    lifecycle.includes('cleanup') && lifecycle.includes('window'));
  ability.cleanUpFlutterEngine(engine);

  const manifest = json5.parse(fs.readFileSync('ohos/entry/src/main/module.json5', 'utf8'));
  const permissions = manifest.module.requestPermissions.map(permission => permission.name);
  assert.ok(!permissions.includes('ohos.permission.INTERNET'), 'Note must not request Internet access');
  assert.ok(permissions.includes('ohos.permission.FILE_ACCESS_PERSIST'), 'Local document grants must remain persistable');
  assert.ok(permissions.includes('ohos.permission.READ_PASTEBOARD'), 'Local paste must remain available');
  console.log('PASS actual EntryAbility: OFFLINE_ONLY before URL/account actions; zero router/startAbility/auth calls; local share/picker/URI IO and document readiness/detach retained; no INTERNET permission.');
  console.log('PASS actual startupProgress: latest value retained before splash mount, finite values clamped, invalid types/nonfinite values rejected without writes, fresh engine progress reset.');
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
  denyOpen = false;
  denyPersistWrite = false;
  await verifyEntryAbilityOffline(bridge, picker);
}
main().catch(error => { console.error(error); process.exitCode = 1; });
