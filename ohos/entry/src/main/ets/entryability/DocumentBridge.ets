import { Want, wantConstant } from '@kit.AbilityKit';
import { MethodCall, MethodChannel, MethodResult } from '@ohos/flutter_ohos';
import { persistDocumentPermission } from './PickerBridge';

// 「用 QFLINote 打开」的文档：原生层先暂存，Dart 就绪后取走；运行中再打开则直接推送。
// 读写走 PickerBridge 已有的 readUri / writeUri（系统随 Want 授予了临时 URI 权限）。

export const CHANNEL_DOCUMENTS = 'qfli_note/documents';

interface OpenedDocument {
  uri: string;
  name: string;
}

const pending: Array<OpenedDocument> = [];
let channel: MethodChannel | null = null;
let dartReady: boolean = false;

function uriName(uri: string): string {
  const clean = uri.split('?')[0];
  const slash = clean.lastIndexOf('/');
  const raw = slash >= 0 ? clean.substring(slash + 1) : clean;
  try {
    return decodeURIComponent(raw);
  } catch (e) {
    return raw;
  }
}

function describe(want: Want): OpenedDocument | null {
  let uri: string = want.uri ?? '';
  if (uri.length === 0 && want.parameters) {
    // 分享（sendData）把文件放在 ability.params.stream 里。
    const stream = want.parameters['ability.params.stream'];
    if (Array.isArray(stream) && stream.length > 0 && typeof stream[0] === 'string') {
      uri = stream[0] as string;
    }
  }
  if (uri.length === 0 || !uri.startsWith('file://')) return null;
  const flags = want.flags ?? 0;
  const modes = flags & (wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION |
    wantConstant.Flags.FLAG_AUTH_WRITE_URI_PERMISSION);
  if (modes !== 0) persistDocumentPermission(uri, modes);
  return { uri: uri, name: uriName(uri) };
}

export function attachDocumentChannel(value: MethodChannel): void {
  detachDocumentChannel();
  channel = value;
  value.setMethodCallHandler({
    onMethodCall(call: MethodCall, result: MethodResult): void {
      if (call.method === 'takePending') {
        const list: Array<OpenedDocument> = pending.splice(0, pending.length);
        dartReady = true;
        result.success(list);
      } else {
        result.notImplemented();
      }
    },
  });
}

export function detachDocumentChannel(): void {
  dartReady = false;
  if (channel !== null) channel.setMethodCallHandler(null);
  channel = null;
}

/// 冷启动（onCreate）：只暂存，等 Dart 来取。
export function queueDocument(want: Want): void {
  const doc = describe(want);
  if (doc !== null) pending.push(doc);
}

/// 运行中（onNewWant）：Dart 完成 takePending 握手后才直接推送。
export function deliverDocument(want: Want): void {
  const doc = describe(want);
  if (doc === null) return;
  if (channel === null || !dartReady) {
    pending.push(doc);
    return;
  }
  channel.invokeMethod('open', doc);
}
