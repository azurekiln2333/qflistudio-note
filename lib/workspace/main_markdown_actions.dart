part of 'main_markdown_editor.dart';

extension MainMarkdownActions on MainMarkdownEditor {
  List<InlineDocumentAction> get _menuActions => [
    _action(
      'new',
      '新建项目文档…',
      Icons.note_add_outlined,
      _newDocument,
      writable: true,
    ),
    _action('open', '打开文档…', Icons.folder_open_outlined, _openDocument),
    _action('save-copy', '另存为副本…', Icons.save_as_outlined, _saveCopy),
    _action('find', '查找', Icons.search, (context) => _openFind()),
    _action(
      'replace',
      '替换',
      Icons.find_replace,
      (context) => _openFind(replace: true),
      writable: true,
    ),
    _action(
      'problems',
      '问题',
      Icons.bug_report_outlined,
      (_) => request.showProblems(),
    ),
    _action('output', '输出', Icons.terminal, (_) => request.showOutput()),
    _action(
      'align-table',
      '对齐表格',
      Icons.table_rows_outlined,
      _formatTable,
      writable: true,
    ),
    _action('statistics', '字数统计', Icons.analytics_outlined, _statistics),
    _action('export-html', '导出 HTML…', Icons.html_outlined, _exportHtml),
    if (AppPaths.isDesktop)
      _action(
        'browser',
        '在浏览器中预览 / 打印 PDF',
        Icons.print_outlined,
        _previewInBrowser,
      ),
    _action('copy-html', '复制为 HTML', Icons.code, _copyHtml),
    _action(
      'copy-markdown',
      '复制 Markdown',
      Icons.copy_all_outlined,
      _copyMarkdown,
    ),
    if (!AppPaths.isDesktop)
      _action('share', '分享', Icons.share_outlined, _share),
    if (AppPaths.isDesktop)
      _action('reveal', '在文件夹中显示', Icons.folder_outlined, _revealInFolder),
    _action(
      'focus',
      focusMode ? '退出专注模式' : '专注模式',
      Icons.center_focus_strong_outlined,
      (_) => toggleFocusMode(),
    ),
    _action(
      'settings',
      '编辑器设置',
      Icons.tune,
      (context) => showNoteSettingsSheet(context, store),
    ),
    _action('cheat-sheet', 'Markdown 语法速查', Icons.help_outline, _cheatSheet),
  ];

  InlineDocumentAction _action(
    String id,
    String label,
    IconData icon,
    FutureOr<void> Function(BuildContext context) invoke, {
    bool writable = false,
  }) => InlineDocumentAction(
    id: 'markdown-$id',
    label: label,
    icon: icon,
    enabled: available && store.loaded && (!writable || _canEdit),
    invoke: (context) async {
      if (!available || !store.loaded || (writable && !_canEdit)) return;
      await invoke(context);
    },
  );

  Future<void> _save({BuildContext? context, bool quiet = false}) async {
    final report = _reporter(context);
    if (!_canTransform || _saving) return;
    _autosaveTimer?.cancel();
    _saving = true;
    try {
      final error = await request.save();
      if (!available) return;
      _autosaveFailed = error != null;
      if (error != null) {
        report(quiet ? '自动保存失败，请手动保存：$error' : '保存失败：$error');
      } else if (!quiet) {
        report('已保存');
      }
    } catch (error) {
      _autosaveFailed = true;
      report('保存失败：$error');
    } finally {
      _saving = false;
      if (available) {
        if (request.dirty && prefs.autoSave && !_autosaveFailed) {
          _scheduleAutosave();
        }
        _changed();
      }
    }
  }

  Future<void> _saveCopy(BuildContext context) async {
    final report = _reporter(context);
    if (!available) return;
    final text = request.controller.text;
    try {
      final target = await NoteDocumentIO.pickSave(
        suggestFileName(
          text,
          fallback: p.basenameWithoutExtension(request.name),
        ),
        initialDirectory: baseDirectory,
      );
      if (target == null || !available || !context.mounted) return;
      if (target.isPath &&
          p.equals(p.absolute(target.path!), p.absolute(request.path))) {
        report('副本须使用其他文件名');
        return;
      }
      if (target.isPath &&
          await File(target.path!).exists() &&
          await File(request.path).exists()) {
        final targetOwner = await File(target.path!).resolveSymbolicLinks();
        final originalOwner = await File(request.path).resolveSymbolicLinks();
        if (p.equals(targetOwner, originalOwner)) {
          report('副本须使用其他文件名');
          return;
        }
      }
      if (!available) return;
      await NoteDocumentIO.write(target, text);
      report('已保存副本：${target.displayName}。当前文档仍为 ${request.name}');
    } catch (error) {
      report('副本保存失败：$error');
    }
  }

  void _openFind({bool replace = false}) {
    if (!available || (replace && request.readOnly)) return;
    _clearBlurredSelection();
    if (mode == MainMarkdownMode.preview) setMode(MainMarkdownMode.edit);
    if (replace) {
      request.findController.replaceMode();
    } else {
      request.findController.findMode();
    }
  }

  bool _isProjectMarkdownPath(String path) =>
      const {'.md', '.markdown'}.contains(p.extension(path).toLowerCase());

  Future<void> _openDocument(BuildContext context) async {
    final report = _reporter(context);
    if (!available) return;
    try {
      final picked = await NoteDocumentIO.pickOpen();
      if (picked == null || !available || !context.mounted) return;
      if (picked.isPath) {
        if (!NoteDocumentIO.isLocalFilePath(picked.path!)) {
          report('离线模式不打开网络位置');
          return;
        }
        if (!_isProjectMarkdownPath(picked.path!)) {
          if (_canEdit && context.mounted) {
            await _createProjectDocument(
              context,
              suggestedName: picked.displayName,
              importLocation: picked,
            );
          } else {
            report('请将此文档导入为 .md 副本');
          }
          return;
        }
        final error = await request.openFile(picked.path!);
        if (error != null && _canEdit && context.mounted) {
          report(error);
          await _createProjectDocument(
            context,
            suggestedName: picked.displayName,
            importLocation: picked,
          );
        } else if (error != null) {
          report(error);
        }
        return;
      }
      if (!_canEdit) return;
      // A provider location cannot become a physical core owner. Confirm an
      // explicit project destination before reading and importing a copy.
      await _createProjectDocument(
        context,
        suggestedName: picked.displayName,
        importLocation: picked,
      );
    } catch (error) {
      report('打开失败：$error');
    }
  }

  Future<void> _newDocument(BuildContext context) =>
      _createProjectDocument(context);

  Future<void> _createProjectDocument(
    BuildContext context, {
    String suggestedName = '未命名.md',
    DocumentLocation? importLocation,
    VoidCallback? onOpened,
  }) async {
    final report = _reporter(context);
    if (!_canEdit) return;
    final importing = importLocation != null;
    final initialName = importing
        ? '${p.basenameWithoutExtension(suggestedName)}.md'
        : p.basename(suggestedName);
    final name = TextEditingController(text: initialName);
    String? validation;
    final selectedName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: Text(importing ? '导入项目' : '新建项目文档'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (importing) const Text('创建项目副本。原文档保持原样。'),
                const Text('目标项目：'),
                SelectableText(request.projectPath),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('main-markdown-project-filename'),
                  controller: name,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: '文件名',
                    helperText: '项目文档使用 .md 或 .markdown',
                    errorText: validation,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                var value = name.text.trim();
                if (value.isEmpty ||
                    value == '.' ||
                    value == '..' ||
                    value.contains(RegExp(r'[\\/:*?"<>|\x00-\x1f]'))) {
                  setState(() => validation = '请输入有效文件名');
                  return;
                }
                if (p.extension(value).isEmpty) value = '$value.md';
                if (!_isProjectMarkdownPath(value)) {
                  setState(() => validation = '请使用 .md 或 .markdown 扩展名');
                  return;
                }
                Navigator.of(dialogContext).pop(value);
              },
              child: Text(importing ? '导入项目' : '创建'),
            ),
          ],
        ),
      ),
    );
    // Let the dialog's TextField detach before disposing its controller.
    WidgetsBinding.instance.addPostFrameCallback((_) => name.dispose());
    if (selectedName == null || !_canEdit || !context.mounted) return;
    try {
      if (!NoteDocumentIO.isLocalFilePath(request.projectPath)) {
        throw const FileSystemException('目标项目不是本地目录');
      }
      final root = await Directory(request.projectPath).resolveSymbolicLinks();
      if (!_canEdit) return;
      final target = File(p.join(root, selectedName));
      if (await FileSystemEntity.type(target.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        report('文件已存在，请使用其他文件名');
        return;
      }
      final loaded = importLocation == null
          ? null
          : await NoteDocumentIO.read(importLocation);
      if (!_canEdit) return;
      // Recheck the project identity after the provider read completes.
      final currentRoot = await Directory(
        request.projectPath,
      ).resolveSymbolicLinks();
      if (!p.equals(root, currentRoot)) {
        throw const FileSystemException('项目目录已变更');
      }
      if (await FileSystemEntity.type(target.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        report('文件已存在，请使用其他文件名');
        return;
      }
      if (!_canEdit) return;
      await target.create(exclusive: true);
      await target.writeAsString(loaded?.text ?? '', flush: true);
      if (!available) return;
      final error = await request.openFile(target.path);
      report(
        error ?? (importing ? '已导入项目：$selectedName' : '已创建：$selectedName'),
      );
      if (error == null) onOpened?.call();
    } catch (error) {
      report('${importing ? '导入' : '新建'}失败：$error');
    }
  }

  Future<void> _insertLink(BuildContext context) async {
    if (!_canTransform) return;
    final value = _commandValue;
    final selected = value.selection.textInside(value.text);
    final result = await showLinkDialog(
      context,
      initialText: selected.contains('\n') ? '' : selected,
    );
    if (result == null || !available || !context.mounted) return;
    _apply(
      context,
      (value) =>
          MarkdownCommands.insertText(value, '[${result.text}](${result.url})'),
    );
  }

  Future<void> _insertImage(BuildContext context) async {
    if (!_canTransform) return;
    final result = await showImageDialog(
      context,
      documentDirectory: baseDirectory,
      canWrite: () => _canEdit,
    );
    if (result == null || !available || !context.mounted) return;
    final source = result.src.contains(' ') ? '<${result.src}>' : result.src;
    _apply(
      context,
      (value) =>
          MarkdownCommands.insertText(value, '![${result.alt}]($source)'),
    );
  }

  Future<void> _insertTable(BuildContext context) async {
    if (!_canTransform) return;
    final size = await showTableDialog(context);
    if (size == null || !available || !context.mounted) return;
    _apply(
      context,
      (value) => MarkdownCommands.insertTable(value, size.rows, size.columns),
    );
  }

  void _formatTable(BuildContext context) {
    if (!_canTransform) return;
    final next = MarkdownCommands.formatTable(_commandValue);
    if (next == null) {
      _message(context, '把光标放在表格里再对齐');
      return;
    }
    _apply(context, (_) => next);
  }

  Future<void> _statistics(BuildContext context) {
    final value = _commandValue;
    return showStatsDialog(
      context,
      value.text,
      selection: value.selection.textInside(value.text),
    );
  }

  String get _exportTitle {
    final title = MarkdownAnalysis.frontMatter(
      adapter.value.text,
    )?.entries['title'];
    return title != null && title.trim().isNotEmpty
        ? title.trim()
        : p.basenameWithoutExtension(request.name);
  }

  Future<void> _exportHtml(BuildContext context) async {
    final report = _reporter(context);
    try {
      final html = MarkdownHtmlExporter.renderDocument(
        request.controller.text,
        title: _exportTitle,
        baseDirectory: baseDirectory,
      );
      final target = await NoteDocumentIO.saveBytesAs(
        '${p.basenameWithoutExtension(request.name)}.html',
        utf8.encode(html),
        initialDirectory: baseDirectory,
      );
      if (target != null) report('已导出 ${target.displayName}');
    } catch (error) {
      report('导出失败：$error');
    }
  }

  Future<void> _previewInBrowser(BuildContext context) async {
    final report = _reporter(context);
    try {
      final html = MarkdownHtmlExporter.renderDocument(
        request.controller.text,
        title: _exportTitle,
        baseDirectory: baseDirectory,
      );
      final directory = await Directory.systemTemp.createTemp('qfli_note_');
      final file = File(
        p.join(
          directory.path,
          '${p.basenameWithoutExtension(request.name)}.html',
        ),
      );
      await file.writeAsString(html, flush: true);
      if (!available) return;
      await _openExternal(Uri.file(file.path).toString());
    } catch (error) {
      report('无法打开浏览器：$error');
    }
  }

  Future<void> _copyHtml(BuildContext context) async {
    final report = _reporter(context);
    await Clipboard.setData(
      ClipboardData(
        text: MarkdownHtmlExporter.renderBody(request.controller.text),
      ),
    );
    report('已复制 HTML');
  }

  Future<void> _copyMarkdown(BuildContext context) async {
    final report = _reporter(context);
    await Clipboard.setData(ClipboardData(text: request.controller.text));
    report('已复制 Markdown 源码');
  }

  Future<void> _share(BuildContext context) async {
    final shared = await ShareService.shareText(
      title: request.name,
      text: request.controller.text,
    );
    if (!shared && available && context.mounted) await _copyMarkdown(context);
  }

  Future<void> _revealInFolder(BuildContext context) async {
    final report = _reporter(context);
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,', request.path]);
      } else {
        await _openExternal(Uri.directory(baseDirectory).toString());
      }
    } catch (error) {
      report('无法打开文件夹：$error');
    }
  }

  static Future<void> _openExternal(String location) async {
    if (MarkdownResourcePolicy.classifyNavigation(location) !=
            MarkdownNavigationKind.localPath ||
        MarkdownResourcePolicy.resolveLocalPath(location, null) == null) {
      return;
    }
    if (Platform.isWindows) {
      await Process.run('explorer.exe', [location]);
    } else {
      await RunnerService.openUrl(location);
    }
  }

  Future<void> _openLink(
    BuildContext context,
    String href, {
    GlobalKey<MarkdownPreviewState>? anchorPreviewKey,
    VoidCallback? onProjectOpened,
  }) async {
    final report = _reporter(context);
    if (!available) return;
    final value = href.trim();
    if (value.isEmpty) return;
    switch (MarkdownResourcePolicy.classifyNavigation(value)) {
      case MarkdownNavigationKind.anchor:
        var anchor = value.substring(1);
        try {
          anchor = Uri.decodeComponent(anchor);
        } on FormatException {
          // Keep the literal anchor for the failure message.
        } on ArgumentError {
          // Keep the literal anchor for the failure message.
        }
        if ((anchorPreviewKey ?? previewKey).currentState?.scrollToAnchor(anchor) !=
            true) {
          report('找不到文内标题：$anchor');
        }
        return;
      case MarkdownNavigationKind.remoteHttp:
      case MarkdownNavigationKind.blocked:
        report('离线模式不打开外部链接：$value');
        return;
      case MarkdownNavigationKind.localPath:
        break;
    }
    final path = MarkdownResourcePolicy.resolveLocalPath(value, baseDirectory);
    if (path == null) {
      report('无法解析本地链接：$value');
      return;
    }
    try {
      if (!await File(path).exists()) {
        report('找不到 ${p.basename(path)}');
      } else if (available && NoteDocumentIO.isMarkdownPath(path)) {
        if (!_isProjectMarkdownPath(path)) {
          if (_canEdit && context.mounted) {
            await _createProjectDocument(
              context,
              suggestedName: p.basename(path),
              importLocation: DocumentLocation.path(path),
              onOpened: onProjectOpened,
            );
          } else {
            report('请将此文档导入为 .md 副本');
          }
          return;
        }
        final error = await request.openFile(path);
        if (error != null) {
          report(error);
        } else {
          onProjectOpened?.call();
        }
      } else if (available) {
        await _openExternal(Uri.file(path).toString());
      }
    } catch (error) {
      report('打开链接失败：$error');
    }
  }

  Future<void> _cheatSheet(BuildContext context) {
    final helpPreviewKey = GlobalKey<MarkdownPreviewState>();
    return showDialog<void>(
      context: context,
      builder: (helpContext) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(title: const Text('Markdown 语法速查')),
          body: MarkdownPreview(
            key: helpPreviewKey,
            source: markdownCheatSheet,
            onLink: (href) => _openLink(
              helpContext,
              href,
              anchorPreviewKey: helpPreviewKey,
              onProjectOpened: () {
                if (helpContext.mounted) Navigator.of(helpContext).pop();
              },
            ),
          ),
        ),
      ),
    );
  }
}
