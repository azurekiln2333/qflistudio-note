import common from '@ohos.app.ability.common';
import fs from '@ohos.file.fs';
import picker from '@ohos.file.picker';
import photoAccessHelper from '@ohos.file.photoAccessHelper';
import fileShare from '@ohos.fileshare';
import { BusinessError } from '@kit.BasicServicesKit';
import { MethodCall, MethodResult } from '@ohos/flutter_ohos';

interface PickerDocument {
  uri: string;
  name: string;
}

const PERSIST_CAPABILITY = 'SystemCapability.FileManagement.AppFileService.FolderAuthorization';

// Some phone/providers only grant access for this session. Persist each mode
// separately so a denied write grant does not discard a usable read grant.
export async function persistDocumentPermission(uri: string, modes: number): Promise<void> {
  if (!canIUse(PERSIST_CAPABILITY)) {
    console.warn('[QFLINote] Persistent document access is unavailable; access is temporary.');
    return;
  }
  const grantedModes: Array<fileShare.OperationMode> = [
    fileShare.OperationMode.READ_MODE,
    fileShare.OperationMode.WRITE_MODE,
  ];
  for (const mode of grantedModes) {
    if ((modes & mode) === 0) continue;
    try {
      await fileShare.persistPermission([{ uri: uri, operationMode: mode }]);
    } catch (error) {
      const err = error as BusinessError;
      console.warn(`[QFLINote] Could not persist document mode ${mode}: ${err.code}: ${err.message}`);
    }
  }
}

async function activateDocumentPermission(uri: string, mode: fileShare.OperationMode): Promise<void> {
  if (!canIUse(PERSIST_CAPABILITY)) return;
  try {
    await fileShare.activatePermission([{ uri: uri, operationMode: mode }]);
  } catch (error) {
    const err = error as BusinessError;
    // Freshly picked/shared documents may only have a temporary grant. Let the
    // actual fs.open determine access rather than rejecting that valid grant.
    console.warn(`[QFLINote] Could not activate document mode ${mode}: ${err.code}: ${err.message}`);
  }
}

export function isPickerMethod(method: string): boolean {
  return method === 'pickDocument' || method === 'saveDocument' ||
    method === 'pickPhotos' || method === 'readUri' || method === 'writeUri';
}

export function handlePickerCall(
  context: common.UIAbilityContext,
  call: MethodCall,
  result: MethodResult,
): void {
  runPickerCall(context, call, result);
}

async function runPickerCall(
  context: common.UIAbilityContext,
  call: MethodCall,
  result: MethodResult,
): Promise<void> {
  try {
    switch (call.method) {
      case 'pickDocument':
        result.success(await pickDocument(context, call));
        return;
      case 'saveDocument':
        result.success(await saveDocument(context, call));
        return;
      case 'pickPhotos':
        result.success(await pickPhotos());
        return;
      case 'readUri':
        result.success(await readUri(call.argument('uri') as string));
        return;
      case 'writeUri':
        await writeUri(
          call.argument('uri') as string,
          call.argument('bytes') as Uint8Array,
        );
        result.success(null);
        return;
      default:
        result.notImplemented();
    }
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    if (call.method === 'readUri' || call.method === 'writeUri') {
      result.error('DOCUMENT_ACCESS_ERROR',
        `无法${call.method === 'readUri' ? '读取' : '保存'}文档；若权限已失效，请重新选择文件后重试。${message}`, null);
    } else {
      result.error('PICKER_ERROR', message, null);
    }
  }
}

async function pickDocument(
  context: common.UIAbilityContext,
  call: MethodCall,
): Promise<PickerDocument | null> {
  const options = new picker.DocumentSelectOptions();
  options.selectMode = call.argument('folder') as boolean
    ? picker.DocumentSelectMode.FOLDER
    : picker.DocumentSelectMode.FILE;
  const extensions = call.argument('extensions') as Array<string>;
  if (extensions != null && extensions.length > 0) {
    options.fileSuffixFilters = extensions.map((extension: string) => {
      const suffix = extension.startsWith('.') ? extension : `.${extension}`;
      return `QFLI files|${suffix}`;
    });
  }
  const uris = await new picker.DocumentViewPicker(context).select(options);
  if (uris.length === 0) return null;
  await persistDocumentPermission(uris[0], fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE);
  return { uri: uris[0], name: uriName(uris[0]) };
}

async function saveDocument(
  context: common.UIAbilityContext,
  call: MethodCall,
): Promise<PickerDocument | null> {
  const name = String(call.argument('suggestedName') ?? 'qfli-project.json');
  const dot = name.lastIndexOf('.');
  const suffix = dot > 0 ? name.substring(dot) : '.json';
  const options = new picker.DocumentSaveOptions();
  options.newFileNames = [name];
  const label = suffix === '.md' || suffix === '.markdown'
    ? 'Markdown'
    : suffix === '.html' || suffix === '.htm' ? 'HTML' : suffix.substring(1).toUpperCase();
  options.fileSuffixChoices = [`${label}|${suffix}`];
  const uris = await new picker.DocumentViewPicker(context).save(options);
  if (uris.length === 0) return null;
  await persistDocumentPermission(uris[0], fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE);
  return { uri: uris[0], name: uriName(uris[0]) };
}

async function pickPhotos(): Promise<Array<PickerDocument>> {
  const options = new photoAccessHelper.PhotoSelectOptions();
  options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
  options.maxSelectNumber = 20;
  const selection = await new photoAccessHelper.PhotoViewPicker().select(options);
  const documents: Array<PickerDocument> = [];
  for (const uri of selection.photoUris) {
    documents.push({ uri: uri, name: uriName(uri) });
  }
  return documents;
}

async function readUri(uri: string): Promise<Uint8Array> {
  await activateDocumentPermission(uri, fileShare.OperationMode.READ_MODE);
  const file = await fs.open(uri, fs.OpenMode.READ_ONLY);
  try {
    const stat = await fs.stat(file.fd);
    const buffer = new ArrayBuffer(Number(stat.size));
    const bytesRead = await fs.read(file.fd, buffer, { length: buffer.byteLength });
    return new Uint8Array(buffer, 0, bytesRead);
  } finally {
    await fs.close(file.fd);
  }
}

async function writeUri(uri: string, bytes: Uint8Array): Promise<void> {
  await activateDocumentPermission(uri, fileShare.OperationMode.WRITE_MODE);
  const file = await fs.open(uri, fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  try {
    await fs.write(file.fd, bytes.buffer, { length: bytes.byteLength });
  } finally {
    await fs.close(file.fd);
  }
}

function uriName(uri: string): string {
  const slash = uri.lastIndexOf('/');
  return slash >= 0 ? decodeURIComponent(uri.substring(slash + 1)) : uri;
}
