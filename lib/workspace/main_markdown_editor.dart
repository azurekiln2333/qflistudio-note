import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_studio_core/editor/editor_fonts.dart';
import 'package:qfli_studio_core/services/app_paths.dart';
import 'package:qfli_studio_core/services/runner_service.dart';
import 'package:qfli_studio_core/services/share_service.dart';
import 'package:qfli_studio_core/services/studio_profile.dart';
import 'package:re_editor/re_editor.dart';

import '../document/note_document.dart';
import '../document/note_store.dart';
import '../markdown/md_analysis.dart';
import '../markdown/md_commands.dart';
import '../markdown/md_export.dart';
import '../markdown/md_preview.dart';
import '../markdown/md_resource_policy.dart';
import 'cheat_sheet.dart';
import 'main_document_adapter.dart';
import 'workspace_dialogs.dart';

part 'main_markdown_actions.dart';
part 'main_markdown_layout.dart';

enum MainMarkdownMode { edit, split, preview }

/// Markdown tools around the existing project editor and its live buffer.
class MainMarkdownEditor extends InlineDocumentEditor {
  MainMarkdownEditor(this.request, {NoteStore? store})
    : store = store ?? NoteStore.instance {
    adapter = MainDocumentAdapter(
      controller: request.controller,
      isReadOnly: () => request.readOnly,
      isAvailable: () => available,
    );
    _lastText = request.controller.text;
    _previewText = adapter.value.text;
    request.controller.addListener(_sourceChanged);
    request.scrollController.verticalScroller.addListener(_sourceScrolled);
    previewScroll.addListener(_previewScrolled);
    this.store.addListener(_preferencesChanged);
    unawaited(this.store.load());
    _lifecycle = AppLifecycleListener(onInactive: _flushAutosave);
    request.focusNode.addListener(_focusChanged);
  }

  final InlineDocumentRequest request;
  final NoteStore store;
  late final MainDocumentAdapter adapter;
  final previewScroll = ScrollController();
  final _surfaceFocus = FocusNode(debugLabel: 'main-markdown-surface');
  final previewKey = GlobalKey<MarkdownPreviewState>();
  late final AppLifecycleListener _lifecycle;
  MainMarkdownMode mode = MainMarkdownMode.edit;
  bool outlineVisible = false;
  bool focusMode = false;
  bool _disposed = false;
  bool _syncing = false;
  bool _saving = false;
  bool _autosaveFailed = false;
  bool _splitVisible = false;
  late String _lastText;
  late String _previewText;
  Timer? _previewTimer;
  Timer? _autosaveTimer;
  TextEditingValue? _blurredValue;
  CodeLineSelection? _blurredSelection;
  bool _blurCancellationPending = false;

  bool get available => !_disposed && request.isAvailable();
  NotePreferences get prefs => store.preferences;
  String get baseDirectory => p.dirname(request.path);
  bool get _canEdit => available && store.loaded && !request.readOnly;
  bool get _canTransform => _canEdit && !request.controller.composing.isValid;
  TextEditingValue get _commandValue {
    final value = adapter.value;
    final retained = _blurredValue;
    return retained != null && retained.text == value.text
        ? value.copyWith(selection: retained.selection)
        : value;
  }

  @override
  TextStyle get sourceTextStyle => TextStyle(
    fontSize: prefs.editorFontSize,
    height: 1.6,
    fontFamily: prefs.monospaceEditor ? EditorFonts.bundledFamily : null,
    fontFamilyFallback: const [
      'PingFang SC',
      'Microsoft YaHei',
      'HarmonyOS Sans SC',
      'Noto Sans CJK SC',
    ],
  );

  @override
  bool get sourceHighlightEnabled => prefs.highlightSource;

  @override
  ValueChanged<double> get onSourceFontSizeChanged => (size) {
    if (!available || !store.loaded) return;
    unawaited(
      store.updatePreferences((prefs) {
        prefs.editorFontSize = size.clamp(10, 32);
      }),
    );
  };

  late final VoidCallback _sourceNewLine = _handleSourceNewLine;

  @override
  VoidCallback get onSourceNewLine => _sourceNewLine;

  void _handleSourceNewLine() {
    if (!_sourceCanReceiveInput) return;
    if (!store.loaded ||
        !prefs.smartLists ||
        adapter.apply(MarkdownCommands.continueBlock) ==
            MainDocumentEdit.unchanged) {
      request.controller.applyNewLine();
    }
  }

  @override
  Map<Type, Action<Intent>> get shortcutOverrideActions => {
    CodeShortcutSaveIntent: CallbackAction<CodeShortcutSaveIntent>(
      onInvoke: (_) {
        if (_sourceInputReady) unawaited(_save());
        return null;
      },
    ),
    CodeShortcutNewLineIntent: CallbackAction<CodeShortcutNewLineIntent>(
      onInvoke: (_) {
        _handleSourceNewLine();
        return null;
      },
    ),
    CodeShortcutIndentIntent: CallbackAction<CodeShortcutIndentIntent>(
      onInvoke: (_) => _sourceCommand(MarkdownCommands.indent),
    ),
    CodeShortcutOutdentIntent: CallbackAction<CodeShortcutOutdentIntent>(
      onInvoke: (_) => _sourceCommand(
        (value) => MarkdownCommands.indent(value, outdent: true),
      ),
    ),
    ShortcutLineMoveIntent: CallbackAction<ShortcutLineMoveIntent>(
      onInvoke: (intent) => _sourceCommand(
        (value) => MarkdownCommands.moveLines(
          value,
          up: intent.direction == VerticalDirection.up,
        ),
      ),
    ),
    ShortcutLineDeleteIntent: CallbackAction<ShortcutLineDeleteIntent>(
      onInvoke: (_) => _sourceCommand(MarkdownCommands.codeBlock),
    ),
    CodeShortcutCommentIntent: CallbackAction<CodeShortcutCommentIntent>(
      onInvoke: (intent) {
        if (intent.single &&
            available &&
            request.focusNode.hasFocus &&
            !request.controller.composing.isValid) {
          togglePreview();
        }
        return null;
      },
    ),
  };

  bool get _sourceCanReceiveInput =>
      available &&
      !request.readOnly &&
      !request.controller.composing.isValid &&
      request.focusNode.hasFocus &&
      mode != MainMarkdownMode.preview;

  bool get _sourceInputReady => _sourceCanReceiveInput && store.loaded;

  Object? _sourceCommand(TextEditingValue? Function(TextEditingValue) command) {
    if (_sourceInputReady) adapter.apply(command);
    return null;
  }

  void _sourceChanged() {
    if (!available) return;
    final text = request.controller.text;
    final selection = request.controller.selection;
    if (request.focusNode.hasFocus || _lastText != text) {
      _clearBlurredSelection();
    } else if (_blurredValue != null &&
        selection != request.controller.preValue?.selection) {
      final retained = _blurredSelection;
      // Ignore only the vendor's one cancellation at the former extent.
      // Later navigation owns its new range, even while the source is blurred.
      if (_blurCancellationPending &&
          retained != null &&
          selection.isCollapsed &&
          selection.baseIndex == retained.extentIndex &&
          selection.baseOffset == retained.extentOffset) {
        _blurCancellationPending = false;
      } else {
        _clearBlurredSelection();
      }
    }
    if (_lastText != text) {
      _lastText = text;
      _previewTimer?.cancel();
      _previewTimer = Timer(const Duration(milliseconds: 140), () {
        if (!available) return;
        _previewText = adapter.value.text;
        notifyListeners();
      });
      _scheduleAutosave();
    }
    notifyListeners();
  }

  void _preferencesChanged() {
    if (!available) return;
    _scheduleAutosave();
    notifyListeners();
  }

  void _focusChanged() {
    if (request.focusNode.hasFocus) {
      _clearBlurredSelection();
    } else if (available) {
      // The mobile source clears selection after its focus listener fires.
      // Retain the command range while an inline menu or dialog has focus.
      _blurredValue = adapter.value;
      _blurredSelection = request.controller.selection;
      _blurCancellationPending = true;
      _flushAutosave();
    }
  }

  void _clearBlurredSelection() {
    _blurredValue = null;
    _blurredSelection = null;
    _blurCancellationPending = false;
  }

  void _scheduleAutosave() {
    _autosaveTimer?.cancel();
    if (!_canEdit || !prefs.autoSave || _autosaveFailed) return;
    _autosaveTimer = Timer(const Duration(milliseconds: 1500), _flushAutosave);
  }

  void _flushAutosave() {
    _autosaveTimer?.cancel();
    if (_canTransform && prefs.autoSave && request.dirty && !_autosaveFailed) {
      unawaited(_save(quiet: true));
    }
  }

  void _sourceScrolled() =>
      _syncScroll(request.scrollController.verticalScroller, previewScroll);

  void _previewScrolled() =>
      _syncScroll(previewScroll, request.scrollController.verticalScroller);

  void _syncScroll(ScrollController from, ScrollController to) {
    if (!available ||
        !prefs.syncScroll ||
        !_splitVisible ||
        _syncing ||
        !from.hasClients ||
        !to.hasClients ||
        !from.position.hasContentDimensions ||
        !to.position.hasContentDimensions) {
      return;
    }
    final maximum = from.position.maxScrollExtent;
    if (maximum <= 0) return;
    _syncing = true;
    try {
      final ratio = (from.offset / maximum).clamp(0.0, 1.0);
      to.jumpTo(ratio * to.position.maxScrollExtent);
    } finally {
      _syncing = false;
    }
  }

  void setMode(MainMarkdownMode next) {
    if (!available || request.controller.composing.isValid) return;
    mode = next;
    _previewTimer?.cancel();
    _previewText = adapter.value.text;
    if (next == MainMarkdownMode.preview) {
      _surfaceFocus.requestFocus();
    } else {
      request.focusNode.requestFocus();
    }
    notifyListeners();
  }

  void togglePreview() => setMode(
    mode == MainMarkdownMode.edit
        ? MainMarkdownMode.preview
        : MainMarkdownMode.edit,
  );

  void toggleOutline() {
    if (!available) return;
    outlineVisible = !outlineVisible;
    notifyListeners();
  }

  void toggleFocusMode() {
    if (!available) return;
    focusMode = !focusMode;
    request.setFocusMode(focusMode);
    notifyListeners();
  }

  void _zoom(double delta) {
    if (!available || !store.loaded) return;
    unawaited(
      store.updatePreferences((prefs) {
        prefs.editorFontSize = (prefs.editorFontSize + delta).clamp(10, 32);
        prefs.previewScale = (prefs.previewScale + delta / 15).clamp(0.7, 1.8);
      }),
    );
  }

  void _apply(
    BuildContext context,
    TextEditingValue? Function(TextEditingValue) command, {
    bool focus = true,
  }) {
    final retained = _blurredValue;
    final result = adapter.apply(
      (value) => command(
        retained != null && retained.text == value.text
            ? value.copyWith(selection: retained.selection)
            : value,
      ),
    );
    _clearBlurredSelection();
    if (result == MainDocumentEdit.composing) {
      _message(context, '请先完成输入法组词');
    } else if (result == MainDocumentEdit.applied && focus) {
      request.focusNode.requestFocus();
    }
  }

  void _message(BuildContext? context, String message) {
    if (!available) return;
    request.recordOutput('$message\n');
    if (context == null || !context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  ValueChanged<String> _reporter(BuildContext? context) =>
      (message) => _message(context, message);

  void _changed() {
    if (available) notifyListeners();
  }

  @override
  Widget build(BuildContext context, Widget sourceEditor) =>
      _buildSurface(context, sourceEditor);

  @override
  List<InlineDocumentAction> get menuActions => _menuActions;

  @override
  List<InlineDocumentAction> get actions => [
    InlineDocumentAction(
      id: 'markdown-preview',
      label: mode == MainMarkdownMode.edit ? '预览 (Ctrl+/)' : '源码 (Ctrl+/)',
      icon: mode == MainMarkdownMode.edit
          ? Icons.visibility_outlined
          : Icons.edit_outlined,
      invoke: (_) => togglePreview(),
    ),
    InlineDocumentAction(
      id: 'markdown-outline',
      label: '大纲 (Ctrl+Shift+L)',
      icon: Icons.format_list_bulleted,
      invoke: (_) => toggleOutline(),
    ),
  ];

  @override
  void dispose() {
    _disposed = true;
    _previewTimer?.cancel();
    _autosaveTimer?.cancel();
    _lifecycle.dispose();
    request.controller.removeListener(_sourceChanged);
    request.focusNode.removeListener(_focusChanged);
    request.scrollController.verticalScroller.removeListener(_sourceScrolled);
    store.removeListener(_preferencesChanged);
    previewScroll.removeListener(_previewScrolled);
    previewScroll.dispose();
    _surfaceFocus.dispose();
    super.dispose();
  }
}
