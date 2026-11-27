part of 'markdown_workspace.dart';

/// 保存、导出、打开、链接跳转等动作。
extension WorkspaceActions on MarkdownWorkspaceState {
  void snack(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    recordOutput(message);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  void _markSaved(String text) {
    savedText = text;
    dirty.value = isDirty;
  }

  /// 保存；[saveAs] 为 true 或还没有文件位置时先选位置。返回是否成功。
  Future<bool> save({bool saveAs = false, bool quiet = false}) async {
    if (saving) return false;
    if (readOnly && !saveAs) return false;
    _autosaveTimer?.cancel();
    final text = controller.text;
    refresh(() => saving = true);
    try {
      final embedded = widget.embedded;
      if (embedded != null && !saveAs) {
        final error = await embedded.save(text);
        if (error != null) {
          if (!quiet) snack('保存失败：$error');
          return false;
        }
        _markSaved(text);
        if (!quiet) snack('已保存');
        return true;
      }
      var target = location;
      if (saveAs || target == null || target.isShared) {
        target = await NoteDocumentIO.pickSave(
          suggestFileName(text, fallback: p.basenameWithoutExtension(name)),
          initialDirectory: baseDirectory,
        );
        if (target == null) return false;
        encoding = 'UTF-8';
      }
      try {
        await NoteDocumentIO.write(target, text, encoding: encoding);
      } on PlatformException catch (e) {
        // 「打开方式」给的 URI 常常只有读权限：改为另存为。
        // 自动保存不弹选择器，交给调用方提示用户手动保存。
        if (!saveAs && target.isUri && !quiet) {
          snack('原位置不可写（${e.message ?? e.code}），请选择保存位置');
          refresh(() => saving = false);
          return await save(saveAs: true);
        }
        rethrow;
      }
      if (!mounted) return true;
      final wasNew = location?.key != target.key;
      refresh(() {
        location = target;
        if (wasNew) name = target!.displayName;
        readOnly = false;
      });
      _markSaved(text);
      _autosaveFailed = false;
      unawaited(store.touch(target));
      if (!quiet) snack(wasNew ? '已保存到 ${target.displayName}' : '已保存');
      return true;
    } catch (e) {
      if (!quiet) snack('保存失败：$e');
      return false;
    } finally {
      if (mounted) refresh(() => saving = false);
    }
  }

  void _scheduleAutosave() {
    _autosaveTimer?.cancel();
    if (!prefs.autoSave || !canWriteInPlace || _autosaveFailed) return;
    _autosaveTimer = Timer(const Duration(milliseconds: 1500), () async {
      if (!mounted || !isDirty) return;
      final ok = await save(quiet: true);
      if (!ok && mounted) {
        _autosaveFailed = true;
        snack('自动保存失败，请手动保存（Ctrl+S）');
      }
    });
  }

  /// 有位置的文档切到后台 / 失焦时立即落盘。
  Future<void> flushAutosave() async {
    _autosaveTimer?.cancel();
    if (prefs.autoSave && canWriteInPlace && isDirty && !_autosaveFailed) {
      await save(quiet: true);
    }
  }

  /// 未保存时询问；返回 true 表示可以离开。
  Future<bool> confirmDiscard() async {
    if (!isDirty) return true;
    if (prefs.autoSave && canWriteInPlace && !_autosaveFailed) {
      return save(quiet: true);
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('保存更改？'),
        content: Text('「$name」有未保存的修改。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop('cancel'),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('discard'),
            child: const Text('不保存'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('save'),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    return switch (choice) {
      'discard' => true,
      'save' => await save(),
      _ => false,
    };
  }

  Future<AppExitResponse> _onExitRequested() async {
    if (!mounted || !isDirty) return AppExitResponse.exit;
    return await confirmDiscard()
        ? AppExitResponse.exit
        : AppExitResponse.cancel;
  }

  // ------------------------------------------------------------------ links

  Future<void> openLink(String href) async {
    final value = href.trim();
    if (value.isEmpty) return;
    switch (MarkdownResourcePolicy.classifyNavigation(value)) {
      case MarkdownNavigationKind.anchor:
        var anchor = value.substring(1);
        try {
          if (anchor.contains('%')) anchor = Uri.decodeComponent(anchor);
        } on ArgumentError {
          // 未编码的 Unicode 或损坏的百分号编码保留原文。
        } on FormatException {
          // 保留用户输入的原始锚点，以便给出可读的定位结果。
        }
        if (previewKey.currentState?.scrollToAnchor(anchor) != true) {
          snack('找不到文内标题：$anchor');
        }
        return;
      case MarkdownNavigationKind.remoteHttp:
      case MarkdownNavigationKind.blocked:
        snack('离线模式不打开外部链接：$value');
        return;
      case MarkdownNavigationKind.localPath:
        break;
    }
    // 相对 Markdown 在本应用打开；其它本地文件交给系统处理。
    final path = MarkdownResourcePolicy.resolveLocalPath(value, baseDirectory);
    if (path == null) {
      snack('无法解析本地链接，请先保存文档：$value');
      return;
    }
    if (NoteDocumentIO.isMarkdownPath(path)) {
      if (!File(path).existsSync()) {
        snack('找不到 ${p.basename(path)}');
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MarkdownWorkspace(
            location: DocumentLocation.path(path),
            store: store,
          ),
        ),
      );
      return;
    }
    if (File(path).existsSync()) {
      await openExternal(Uri.file(path).toString());
    } else {
      snack('找不到 $path');
    }
  }

  /// 用系统浏览器 / 默认程序打开。
  static Future<void> openExternal(String url) async {
    if (MarkdownResourcePolicy.classifyNavigation(url) !=
            MarkdownNavigationKind.localPath ||
        MarkdownResourcePolicy.resolveLocalPath(url, null) == null) {
      return;
    }
    if (Platform.isWindows) {
      // explorer 不经 cmd 解析，URL 里的 & 等字符不会被截断。
      await Process.run('explorer.exe', [url]);
      return;
    }
    await RunnerService.openUrl(url);
  }
  // ------------------------------------------------------------- documents

  void openWorkspace(MarkdownWorkspace page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  void newDocument() => openWorkspace(MarkdownWorkspace(store: store));

  Future<void> openDocument() async {
    try {
      final picked = await NoteDocumentIO.pickOpen();
      if (picked == null || !mounted) return;
      openWorkspace(MarkdownWorkspace(location: picked, store: store));
    } catch (e) {
      snack('打开失败：$e');
    }
  }

  void openCheatSheet() => openWorkspace(
    MarkdownWorkspace(
      initialText: markdownCheatSheet,
      initialName: 'Markdown 语法速查.md',
      store: store,
    ),
  );

  String get _exportTitle {
    final fm = MarkdownAnalysis.frontMatter(controller.text);
    final title = fm?.entries['title'];
    if (title != null && title.trim().isNotEmpty) return title.trim();
    return p.basenameWithoutExtension(name);
  }

  Future<void> exportHtml() async {
    final html = MarkdownHtmlExporter.renderDocument(
      controller.text,
      title: _exportTitle,
      baseDirectory: baseDirectory,
    );
    try {
      final target = await NoteDocumentIO.saveBytesAs(
        '${p.basenameWithoutExtension(name)}.html',
        utf8.encode(html),
        initialDirectory: baseDirectory,
      );
      if (target == null) return;
      snack(
        '已导出 ${target.displayName}',
        action: target.isPath
            ? SnackBarAction(
                label: '打开',
                onPressed: () =>
                    openExternal(Uri.file(target.path!).toString()),
              )
            : null,
      );
    } catch (e) {
      snack('导出失败：$e');
    }
  }

  /// 桌面端：生成离线 HTML 用本地浏览器打开或打印。
  Future<void> previewInBrowser() async {
    try {
      final base = baseDirectory;
      final html = MarkdownHtmlExporter.renderDocument(
        controller.text,
        title: _exportTitle,
        baseDirectory: base,
      );
      final dir = await Directory.systemTemp.createTemp('qfli_note_');
      final file = File(
        p.join(dir.path, '${p.basenameWithoutExtension(name)}.html'),
      );
      await file.writeAsString(html, flush: true);
      await openExternal(Uri.file(file.path).toString());
    } catch (e) {
      snack('无法打开浏览器：$e');
    }
  }

  Future<void> copyHtml() async {
    await Clipboard.setData(
      ClipboardData(text: MarkdownHtmlExporter.renderBody(controller.text)),
    );
    snack('已复制 HTML');
  }

  Future<void> copyMarkdown() async {
    await Clipboard.setData(ClipboardData(text: controller.text));
    snack('已复制 Markdown 源码');
  }

  Future<void> share() async {
    final shared = await ShareService.shareText(
      title: name,
      text: controller.text,
    );
    if (!shared) await copyMarkdown();
  }

  Future<void> revealInFolder() async {
    final path = location?.path ?? widget.embedded?.path;
    if (path == null) return;
    if (Platform.isWindows) {
      await Process.run('explorer.exe', ['/select,', path]);
    } else {
      await openExternal(Uri.directory(p.dirname(path)).toString());
    }
  }

  Future<void> reload() async {
    final target = location;
    if (target == null || target.isShared) return;
    if (isDirty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('重新载入？'),
          content: const Text('将丢弃未保存的修改，从文件重新读取。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('重新载入'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _load(target);
  }

  Future<void> insertLink() async {
    if (readOnly) return;
    final s = controller.selection;
    final selected = s.isValid ? s.textInside(controller.text) : '';
    final result = await showLinkDialog(
      context,
      initialText: selected.contains('\n') ? '' : selected,
    );
    if (result == null) return;
    apply((v) {
      final start = v.selection.isValid ? v.selection.start : v.text.length;
      final end = v.selection.isValid ? v.selection.end : v.text.length;
      final md = '[${result.text}](${result.url})';
      return TextEditingValue(
        text: v.text.replaceRange(start, end, md),
        selection: TextSelection.collapsed(offset: start + md.length),
      );
    });
  }

  Future<void> insertImage() async {
    if (readOnly) return;
    final result = await showImageDialog(
      context,
      documentDirectory: baseDirectory,
    );
    if (result == null) return;
    final src = result.src.contains(' ') ? '<${result.src}>' : result.src;
    apply((v) => MarkdownCommands.insertText(v, '![${result.alt}]($src)'));
  }

  Future<void> insertTable() async {
    if (readOnly) return;
    final size = await showTableDialog(context);
    if (size == null) return;
    apply((v) => MarkdownCommands.insertTable(v, size.rows, size.columns));
  }

  void formatTable() {
    final next = MarkdownCommands.formatTable(controller.value);
    if (next == null) {
      snack('把光标放在表格里再对齐');
      return;
    }
    apply((_) => next);
  }

  void openFind({bool replace = false}) {
    if (findVisible) {
      findKey.currentState?.focus(replace: replace);
      return;
    }
    refresh(() {
      findVisible = true;
      findReplace = replace;
    });
  }

  void closeFind() {
    refresh(() => findVisible = false);
    if (!readOnly) editorFocus.requestFocus();
  }

  void zoom(double delta) {
    store.updatePreferences((p) {
      p.editorFontSize = (p.editorFontSize + delta).clamp(10, 32);
      p.previewScale = (p.previewScale + delta / 15).clamp(0.7, 1.8);
    });
  }
}
