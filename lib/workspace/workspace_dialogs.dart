import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_studio_core/services/picker_service.dart';

import '../document/note_document.dart';
import '../document/note_store.dart';
import '../markdown/md_analysis.dart';

/// 插入链接：预填选中文字，剪贴板里是网址时自动填入。
Future<({String text, String url})?> showLinkDialog(BuildContext context, {String initialText = ''}) async {
  final clip = await Clipboard.getData(Clipboard.kTextPlain);
  final clipText = clip?.text?.trim() ?? '';
  final looksLikeUrl = RegExp(r'^(https?://|mailto:|#|\.{0,2}/)\S+$').hasMatch(clipText);
  if (!context.mounted) return null;
  final text = TextEditingController(text: initialText);
  final url = TextEditingController(text: looksLikeUrl ? clipText : 'https://');
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('插入链接'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          controller: text,
          autofocus: initialText.isEmpty,
          decoration: const InputDecoration(labelText: '显示文字'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: url,
          autofocus: initialText.isNotEmpty,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: '地址', helperText: '网址、#标题锚点 或 相对路径的 .md 文件'),
          onSubmitted: (_) => Navigator.of(context).pop(true),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('插入')),
      ],
    ),
  );
  if (result != true) return null;
  final label = text.text.trim().isEmpty ? url.text.trim() : text.text.trim();
  return (text: label, url: url.text.trim());
}

/// 插入图片：网络地址，或选本地图片复制到文档旁的 `assets/` 目录。
Future<({String alt, String src})?> showImageDialog(
  BuildContext context, {
  required String? documentDirectory,
  bool Function()? canWrite,
}) async {
  final alt = TextEditingController();
  final src = TextEditingController();
  String? error;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('插入图片'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: src,
              decoration: InputDecoration(
                labelText: '图片地址',
                hintText: 'https://… 或 assets/pic.png',
                errorText: error,
                suffixIcon: IconButton(
                  tooltip: '选择本地图片',
                  icon: const Icon(Icons.photo_library_outlined),
                  onPressed: () async {
                    try {
                      final picked = await _pickAndCopyImage(documentDirectory, canWrite: canWrite);
                      if (picked == null || !context.mounted) return;
                      setState(() {
                        src.text = picked;
                        error = null;
                        if (alt.text.isEmpty) alt.text = p.basenameWithoutExtension(picked);
                      });
                    } catch (e) {
                      if (!context.mounted) return;
                      setState(() => error = '$e');
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(controller: alt, decoration: const InputDecoration(labelText: '替代文字（可选）')),
            if (documentDirectory == null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '文档还没有保存到本地文件夹，本地图片会以绝对路径插入；保存后再插入可自动复制到 assets/。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('插入')),
        ],
      ),
    ),
  );
  if (result != true || src.text.trim().isEmpty) return null;
  return (alt: alt.text.trim(), src: src.text.trim());
}

Future<String?> _pickAndCopyImage(String? documentDirectory, {bool Function()? canWrite}) async {
  void checkOwner() {
    if (canWrite != null && !canWrite()) {
      throw const FileSystemException('项目已不可用，无法导入图片');
    }
  }

  checkOwner();
  final photos = await PickerService.pickPhotos();
  checkOwner();
  if (photos.isEmpty) return null;
  final photo = photos.first;
  final name = photo.name ?? (photo.path != null ? p.basename(photo.path!) : 'image.png');
  if (documentDirectory == null) {
    if (photo.path != null) return Uri.file(photo.path!).toString();
    throw const FileSystemException('请先把文档保存到本地后再插入本地图片');
  }
  final bytes = photo.path != null ? await File(photo.path!).readAsBytes() : await PickerService.readUri(photo.uri!);
  checkOwner();
  final dir = Directory(p.join(documentDirectory, 'assets'));
  checkOwner();
  await dir.create(recursive: true);
  checkOwner();
  var target = p.join(dir.path, _safeName(name));
  var n = 1;
  while (await File(target).exists()) {
    checkOwner();
    target = p.join(dir.path, '${p.basenameWithoutExtension(name)}-$n${p.extension(name)}');
    n++;
  }
  checkOwner();
  await File(target).writeAsBytes(bytes, flush: true);
  return p.posix.join('assets', p.basename(target));
}

String _safeName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '-');
  return cleaned.isEmpty ? 'image.png' : cleaned;
}

/// 插入表格：选择行列数。
Future<({int rows, int columns})?> showTableDialog(BuildContext context) {
  var rows = 3;
  var columns = 3;
  return showDialog<({int rows, int columns})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        Widget stepper(String label, int value, ValueChanged<int> onChanged) => Row(children: [
              Expanded(child: Text(label)),
              IconButton(onPressed: value > 1 ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove)),
              SizedBox(width: 32, child: Text('$value', textAlign: TextAlign.center)),
              IconButton(onPressed: value < 20 ? () => onChanged(value + 1) : null, icon: const Icon(Icons.add)),
            ]);
        return AlertDialog(
          title: const Text('插入表格'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            stepper('数据行', rows, (v) => setState(() => rows = v)),
            stepper('列', columns, (v) => setState(() => columns = v)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.of(context).pop((rows: rows, columns: columns)), child: const Text('插入')),
          ],
        );
      },
    ),
  );
}

Future<void> showStatsDialog(BuildContext context, String text, {String? selection}) {
  final stats = MarkdownAnalysis.stats(text);
  final selected = selection == null || selection.isEmpty ? null : MarkdownAnalysis.stats(selection);
  Widget row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [Expanded(child: Text(label)), Text(value, style: const TextStyle(fontWeight: FontWeight.w600))]),
      );
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('字数统计'),
      content: SizedBox(
        width: 320,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          row('字数（中文字 + 英文词）', '${stats.words}'),
          row('中文字', '${stats.cjkCharacters}'),
          row('英文单词', '${stats.latinWords}'),
          row('字符（含空格）', '${stats.characters}'),
          row('字符（不含空格）', '${stats.charactersNoSpaces}'),
          row('段落', '${stats.paragraphs}'),
          row('行', '${stats.lines}'),
          row('预计阅读', '${stats.readingMinutes} 分钟'),
          if (selected != null) ...[
            const Divider(),
            row('选中字数', '${selected.words}'),
            row('选中字符', '${selected.characters}'),
          ],
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('关闭'))],
    ),
  );
}

/// 编辑器设置面板。
Future<void> showNoteSettingsSheet(BuildContext context, NoteStore store) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final prefs = store.preferences;
        void update(void Function(NotePreferences p) change) => store.updatePreferences(change);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SwitchListTile(
                title: const Text('自动保存'),
                subtitle: const Text('停止输入 1.5 秒后写回文件'),
                value: prefs.autoSave,
                onChanged: (v) => update((p) => p.autoSave = v),
              ),
              SwitchListTile(
                title: const Text('分栏同步滚动'),
                value: prefs.syncScroll,
                onChanged: (v) => update((p) => p.syncScroll = v),
              ),
              SwitchListTile(
                title: const Text('列表自动续写'),
                subtitle: const Text('回车延续列表 / 引用，空项回车结束'),
                value: prefs.smartLists,
                onChanged: (v) => update((p) => p.smartLists = v),
              ),
              SwitchListTile(
                title: const Text('源码语法高亮'),
                value: prefs.highlightSource,
                onChanged: (v) => update((p) => p.highlightSource = v),
              ),
              SwitchListTile(
                title: const Text('编辑区使用等宽字体'),
                subtitle: const Text('表格对齐更整齐'),
                value: prefs.monospaceEditor,
                onChanged: (v) => update((p) => p.monospaceEditor = v),
              ),
              SwitchListTile(
                title: const Text('严格换行（CommonMark）'),
                subtitle: const Text('关闭时单个回车即换行，与多数笔记软件一致'),
                value: prefs.strictLineBreaks,
                onChanged: (v) => update((p) => p.strictLineBreaks = v),
              ),
              ListTile(
                title: const Text('编辑字号'),
                subtitle: Slider(
                  value: prefs.editorFontSize,
                  min: 10,
                  max: 32,
                  divisions: 22,
                  label: prefs.editorFontSize.toStringAsFixed(0),
                  onChanged: (v) => update((p) => p.editorFontSize = v),
                ),
                trailing: Text(prefs.editorFontSize.toStringAsFixed(0)),
              ),
              ListTile(
                title: const Text('预览缩放'),
                subtitle: Slider(
                  value: prefs.previewScale,
                  min: 0.7,
                  max: 1.8,
                  divisions: 22,
                  label: '${(prefs.previewScale * 100).round()}%',
                  onChanged: (v) => update((p) => p.previewScale = v),
                ),
                trailing: Text('${(prefs.previewScale * 100).round()}%'),
              ),
            ]),
          ),
        );
      },
    ),
  );
}

/// 用于「另存为」的默认文件名：取第一个标题，否则「未命名」。
String suggestFileName(String text, {String fallback = '未命名'}) {
  final outline = MarkdownAnalysis.outline(text);
  var name = outline.isEmpty ? fallback : outline.first.title;
  name = name.replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]'), ' ').trim();
  if (name.isEmpty) name = fallback;
  if (name.length > 60) name = name.substring(0, 60).trim();
  return NoteDocumentIO.isMarkdownPath(name) ? name : '$name.md';
}
