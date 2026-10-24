import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_studio_core/editor/editor_fonts.dart';
import 'package:qfli_studio_core/services/app_paths.dart';
import 'package:qfli_studio_core/services/runner_service.dart';
import 'package:qfli_studio_core/services/share_service.dart';
import 'package:qfli_studio_core/services/studio_profile.dart';

import '../document/note_document.dart';
import '../document/note_store.dart';
import '../markdown/md_analysis.dart';
import '../markdown/md_commands.dart';
import '../markdown/md_diagnostics.dart';
import '../markdown/md_export.dart';
import '../markdown/md_highlight_controller.dart';
import '../markdown/md_preview.dart';
import '../markdown/md_resource_policy.dart';
import 'cheat_sheet.dart';
import 'find_bar.dart';
import 'markdown_problems.dart';
import 'workspace_dialogs.dart';

part 'workspace_actions.dart';
part 'workspace_layout.dart';

enum WorkspaceMode { edit, split, preview }

/// Markdown 工作台：源码编辑 + 实时预览 + 大纲 + 查找替换 + 导出。
///
/// 三种来源共用这一页：
/// - [location]：系统「打开方式」、最近文件、文件选择器打开的独立文档；
/// - [embedded]：项目编辑器里的 `.md` 文件（保存交回编辑器）；
/// - 都为空：新建的未命名笔记，首次保存时选位置。
class MarkdownWorkspace extends StatefulWidget {
  const MarkdownWorkspace({
    super.key,
    this.location,
    this.embedded,
    this.initialText,
    this.initialName,
    this.readOnly = false,
    this.store,
  });

  final DocumentLocation? location;
  final DocumentToolRequest? embedded;
  final String? initialText;
  final String? initialName;
  final bool readOnly;
  final NoteStore? store;

  /// 项目编辑器的整页文档工具入口（见 `StudioProfile.documentToolBuilder`）。
  static Widget forRequest(DocumentToolRequest request, {NoteStore? store}) =>
      MarkdownWorkspace(embedded: request, store: store);

  @override
  State<MarkdownWorkspace> createState() => MarkdownWorkspaceState();
}

class MarkdownWorkspaceState extends State<MarkdownWorkspace>
    with WidgetsBindingObserver {
  static const double splitBreakpoint = 720;

  final MarkdownHighlightController controller = MarkdownHighlightController();
  final FocusNode editorFocus = FocusNode(debugLabel: 'markdown-editor');
  final UndoHistoryController undo = UndoHistoryController();
  final ScrollController editorScroll = ScrollController();
  final ScrollController previewScroll = ScrollController();
  final GlobalKey<MarkdownPreviewState> previewKey = GlobalKey();
  final GlobalKey editorKey = GlobalKey();
  final GlobalKey<FindBarState> findKey = GlobalKey();
  final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey();
  final ValueNotifier<bool> dirty = ValueNotifier(false);
  final ValueNotifier<String> previewSource = ValueNotifier('');
  final ValueNotifier<List<MarkdownDiagnostic>> diagnostics = ValueNotifier(
    const [],
  );
  final ValueNotifier<List<String>> output = ValueNotifier(const []);
  final ValueNotifier<({int line, int column, DocumentStats stats})> meta =
      ValueNotifier((line: 1, column: 1, stats: MarkdownAnalysis.stats('')));

  late final NoteStore store = widget.store ?? NoteStore.instance;
  late final AppLifecycleListener _lifecycle;

  DocumentLocation? location;
  String name = '未命名.md';
  String encoding = 'UTF-8';
  String savedText = '';
  bool loading = false;
  String? loadError;
  bool readOnly = false;
  bool saving = false;
  bool findVisible = false;
  bool findReplace = false;
  bool focusMode = false;
  bool panelVisible = false;
  bool outputVisible = false;
  bool _autosaveFailed = false;
  WorkspaceMode? _mode;

  /// 最近一次 build 实际使用的模式（窄屏会把分栏降级成编辑）。
  WorkspaceMode currentMode = WorkspaceMode.edit;
  Timer? _previewTimer;
  Timer? _autosaveTimer;
  bool _syncing = false;
  String _lastText = '';

  bool get isEmbedded => widget.embedded != null;
  bool get isDirty => controller.text != savedText;
  NotePreferences get prefs => store.preferences;

  /// 相对图片 / 链接的解析目录。
  String? get baseDirectory {
    if (widget.embedded != null) return p.dirname(widget.embedded!.path);
    return location?.directory;
  }

  bool get canWriteInPlace =>
      !readOnly && (isEmbedded || (location != null && !location!.isShared));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
    controller.addListener(_onControllerChanged);
    editorScroll.addListener(_onEditorScroll);
    previewScroll.addListener(_onPreviewScroll);
    store.addListener(_onPreferencesChanged);
    unawaited(store.load());
    final embedded = widget.embedded;
    if (embedded != null) {
      name = embedded.name;
      readOnly = embedded.readOnly;
      _setLoadedText(embedded.text);
    } else if (widget.location != null) {
      location = widget.location;
      name = widget.initialName ?? widget.location!.displayName;
      readOnly = widget.readOnly;
      if (widget.initialText != null) {
        _setLoadedText(widget.initialText!);
      } else {
        unawaited(_load(widget.location!));
      }
    } else {
      name = widget.initialName ?? '未命名.md';
      readOnly = widget.readOnly;
      final text = widget.initialText ?? newNoteTemplate;
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      savedText = widget.initialText == null ? '' : text;
      _lastText = text;
      _flushPreview();
    }
  }

  void _setLoadedText(String text) {
    controller.value = TextEditingValue(
      text: text,
      selection: const TextSelection.collapsed(offset: 0),
    );
    savedText = text;
    _lastText = text;
    dirty.value = false;
    _flushPreview();
  }

  Future<void> _load(DocumentLocation target) async {
    setState(() {
      loading = true;
      loadError = null;
    });
    try {
      final doc = await NoteDocumentIO.read(target);
      if (!mounted) return;
      encoding = doc.encoding;
      _setLoadedText(doc.text);
      if (target.isShared) savedText = '';
      dirty.value = isDirty;
      unawaited(store.touch(target));
    } catch (e) {
      if (!mounted) return;
      loadError = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lifecycle.dispose();
    _previewTimer?.cancel();
    _autosaveTimer?.cancel();
    store.removeListener(_onPreferencesChanged);
    controller.removeListener(_onControllerChanged);
    controller.dispose();
    editorFocus.dispose();
    undo.dispose();
    editorScroll.dispose();
    previewScroll.dispose();
    dirty.dispose();
    previewSource.dispose();
    diagnostics.dispose();
    output.dispose();
    meta.dispose();
    super.dispose();
  }
  // ------------------------------------------------------------- text state

  void _onControllerChanged() {
    final text = controller.text;
    _updateCaretMeta();
    if (text == _lastText) return;
    _lastText = text;
    diagnostics.value = const [];
    controller.clearDiagnostics();
    dirty.value = isDirty;
    _schedulePreview();
    _scheduleAutosave();
  }

  void _updateCaretMeta() {
    final s = controller.selection;
    final offset = s.isValid
        ? s.extentOffset.clamp(0, controller.text.length)
        : 0;
    final text = controller.text;
    var line = 1;
    var lineStart = 0;
    for (var i = 0; i < offset; i++) {
      if (text.codeUnitAt(i) == 0x0A) {
        line++;
        lineStart = i + 1;
      }
    }
    final current = meta.value;
    if (current.line != line || current.column != offset - lineStart + 1) {
      meta.value = (
        line: line,
        column: offset - lineStart + 1,
        stats: current.stats,
      );
    }
  }

  void _schedulePreview() {
    _previewTimer?.cancel();
    final length = controller.text.length;
    final delay = length < 20000
        ? 120
        : length < 100000
        ? 300
        : 700;
    _previewTimer = Timer(Duration(milliseconds: delay), _flushPreview);
  }

  void _flushPreview() {
    _previewTimer?.cancel();
    final text = controller.text;
    previewSource.value = text;
    final current = meta.value;
    meta.value = (
      line: current.line,
      column: current.column,
      stats: MarkdownAnalysis.stats(text),
    );
    final findings = MarkdownDiagnostics.analyze(text);
    diagnostics.value = findings;
    controller.setDiagnostics(findings);
    recordOutput('预览已更新：${meta.value.stats.lines} 行，${findings.length} 个问题');
  }

  void recordOutput(String message) {
    final entries = output.value;
    output.value = List.unmodifiable([
      ...entries.skip(entries.length >= 100 ? entries.length - 99 : 0),
      message,
    ]);
  }

  void togglePanel() => setState(() => panelVisible = !panelVisible);

  void jumpToDiagnostic(MarkdownDiagnostic finding) {
    if (!diagnostics.value.contains(finding)) return;
    if (currentMode == WorkspaceMode.preview) setMode(WorkspaceMode.edit);
    final start = finding.start.clamp(0, controller.text.length);
    final end = finding.end.clamp(start, controller.text.length);
    controller.selection = TextSelection(baseOffset: start, extentOffset: end);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      editorFocus.requestFocus();
      revealOffset(start);
    });
  }

  void _onPreferencesChanged() {
    if (!mounted) return;
    controller.highlightEnabled = prefs.highlightSource;
    setState(() {});
  }

  // ----------------------------------------------------------------- modes

  WorkspaceMode defaultMode(bool wide) {
    if (readOnly) return WorkspaceMode.preview;
    if (wide) return WorkspaceMode.split;
    // 手机上从外部打开的文件先看预览，新建 / 项目内文件先编辑。
    return location != null && !isEmbedded
        ? WorkspaceMode.preview
        : WorkspaceMode.edit;
  }

  WorkspaceMode effectiveMode(bool wide) {
    final mode = _mode ?? defaultMode(wide);
    if (!wide && mode == WorkspaceMode.split) return WorkspaceMode.edit;
    if (readOnly && mode != WorkspaceMode.preview && !wide) {
      return WorkspaceMode.preview;
    }
    return mode;
  }

  void setMode(WorkspaceMode mode) {
    final ratio = _scrollRatio(
      mode == WorkspaceMode.preview ? editorScroll : previewScroll,
    );
    setState(() => _mode = mode);
    _flushPreview();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = mode == WorkspaceMode.preview
          ? previewScroll
          : editorScroll;
      if (ratio != null) _applyRatio(target, ratio);
      if (mode != WorkspaceMode.preview && !readOnly) {
        editorFocus.requestFocus();
      }
    });
  }

  void togglePreview(bool wide) {
    final mode = effectiveMode(wide);
    if (wide) {
      setMode(switch (mode) {
        WorkspaceMode.split => WorkspaceMode.preview,
        WorkspaceMode.preview => WorkspaceMode.edit,
        WorkspaceMode.edit => WorkspaceMode.split,
      });
    } else {
      setMode(
        mode == WorkspaceMode.preview
            ? WorkspaceMode.edit
            : WorkspaceMode.preview,
      );
    }
  }

  // ------------------------------------------------------------ scrolling

  double? _scrollRatio(ScrollController c) {
    if (!c.hasClients) return null;
    final max = c.position.maxScrollExtent;
    return max <= 0 ? 0 : (c.offset / max).clamp(0.0, 1.0);
  }

  void _applyRatio(ScrollController c, double ratio) {
    if (!c.hasClients) return;
    c.jumpTo(
      (c.position.maxScrollExtent * ratio).clamp(
        0.0,
        c.position.maxScrollExtent,
      ),
    );
  }

  void _sync(ScrollController from, ScrollController to) {
    if (_syncing || !prefs.syncScroll || currentMode != WorkspaceMode.split) {
      return;
    }
    if (!from.hasClients || !to.hasClients) return;
    final ratio = _scrollRatio(from);
    if (ratio == null) return;
    _syncing = true;
    _applyRatio(to, ratio);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncing = false);
  }

  void _onEditorScroll() => _sync(editorScroll, previewScroll);
  void _onPreviewScroll() => _sync(previewScroll, editorScroll);

  /// 编辑区滚动到 [offset] 所在行（放在靠上的位置）。
  void revealOffset(int offset, {bool select = false}) {
    final state = editorKey.currentState;
    if (state is! TextSelectionGestureDetectorBuilderDelegate) return;
    final editable = (state as TextSelectionGestureDetectorBuilderDelegate)
        .editableTextKey
        .currentState;
    if (editable == null || !editorScroll.hasClients) return;
    final position = TextPosition(
      offset: offset.clamp(0, controller.text.length),
    );
    final rect = editable.renderEditable.getLocalRectForCaret(position);
    final target = (editorScroll.offset + rect.top - 48).clamp(
      0.0,
      editorScroll.position.maxScrollExtent,
    );
    _syncing = true;
    editorScroll.jumpTo(target);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncing = false);
  }

  void jumpToOutline(OutlineEntry entry) {
    controller.selection = TextSelection.collapsed(offset: entry.offset);
    revealOffset(entry.offset);
    final preview = previewKey.currentState;
    if (preview != null) {
      final headings = preview.headings;
      var index = entry.index;
      // 序号对不上时（例如 HTML 块里写了标题）按标题文字兜底。
      if (index >= headings.length || headings[index].title != entry.title) {
        final byTitle = headings.indexWhere((h) => h.title == entry.title);
        if (byTitle >= 0) index = byTitle;
      }
      preview.scrollToHeading(index);
    }
  }

  // ---------------------------------------------------------------- editing

  /// 执行一个编辑命令并把光标带回编辑区。
  void apply(TextEditingValue? Function(TextEditingValue value) command) {
    if (readOnly) return;
    final next = command(controller.value);
    if (next == null) return;
    controller.value = next;
    if (!editorFocus.hasFocus) editorFocus.requestFocus();
  }

  void toggleTask(int index, bool checked) {
    if (readOnly) return;
    final next = MarkdownAnalysis.toggleTask(controller.text, index, checked);
    if (next == controller.text) return;
    final selection = controller.selection;
    controller.value = TextEditingValue(
      text: next,
      selection: selection.isValid && selection.end <= next.length
          ? selection
          : const TextSelection.collapsed(offset: 0),
    );
    _flushPreview();
  }

  /// 供 part 里的扩展方法触发重建。
  void refresh([VoidCallback? change]) {
    if (!mounted) return;
    setState(change ?? () {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(flushAutosave());
    }
  }

  @override
  Widget build(BuildContext context) => buildWorkspace(context);
}
