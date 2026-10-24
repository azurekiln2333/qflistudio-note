part of 'markdown_workspace.dart';

class _Cmd extends Intent {
  const _Cmd(this.run);

  final VoidCallback run;
}

/// 同时绑定 Ctrl 与 ⌘，桌面三端通用。
Map<ShortcutActivator, Intent> _both(
  LogicalKeyboardKey key,
  VoidCallback run, {
  bool shift = false,
  bool alt = false,
}) => {
  SingleActivator(key, control: true, shift: shift, alt: alt): _Cmd(run),
  SingleActivator(key, meta: true, shift: shift, alt: alt): _Cmd(run),
};

extension WorkspaceLayout on MarkdownWorkspaceState {
  Map<ShortcutActivator, Intent> _pageShortcuts(bool wide) => {
    ..._both(LogicalKeyboardKey.keyS, () => save()),
    ..._both(LogicalKeyboardKey.keyS, () => save(saveAs: true), shift: true),
    ..._both(LogicalKeyboardKey.keyO, openDocument),
    ..._both(LogicalKeyboardKey.keyN, newDocument),
    ..._both(LogicalKeyboardKey.keyF, openFind),
    ..._both(LogicalKeyboardKey.keyH, () => openFind(replace: true)),
    ..._both(LogicalKeyboardKey.keyJ, togglePanel),
    ..._both(LogicalKeyboardKey.slash, () => togglePreview(wide)),
    ..._both(LogicalKeyboardKey.equal, () => zoom(1)),
    ..._both(LogicalKeyboardKey.minus, () => zoom(-1)),
    ..._both(
      LogicalKeyboardKey.keyL,
      () => scaffoldKey.currentState?.openEndDrawer(),
      shift: true,
    ),
    const SingleActivator(LogicalKeyboardKey.f11): _Cmd(
      () => refresh(() => focusMode = !focusMode),
    ),
  };

  /// 只在编辑区获得焦点时生效的快捷键（Tab 等不能影响别处的焦点切换）。
  Map<ShortcutActivator, Intent> get _editorShortcuts => {
    ..._both(
      LogicalKeyboardKey.keyB,
      () => apply((v) => MarkdownCommands.wrap(v, '**', placeholder: '加粗文字')),
    ),
    ..._both(
      LogicalKeyboardKey.keyI,
      () => apply((v) => MarkdownCommands.wrap(v, '*', placeholder: '斜体文字')),
    ),
    ..._both(
      LogicalKeyboardKey.keyX,
      () => apply((v) => MarkdownCommands.wrap(v, '~~', placeholder: '删除线')),
      shift: true,
    ),
    ..._both(
      LogicalKeyboardKey.keyE,
      () => apply((v) => MarkdownCommands.wrap(v, '==', placeholder: '高亮文字')),
      shift: true,
    ),
    ..._both(
      LogicalKeyboardKey.backquote,
      () => apply((v) => MarkdownCommands.wrap(v, '`', placeholder: 'code')),
    ),
    ..._both(LogicalKeyboardKey.keyK, insertLink),
    ..._both(
      LogicalKeyboardKey.keyK,
      () => apply(MarkdownCommands.codeBlock),
      shift: true,
    ),
    ..._both(LogicalKeyboardKey.keyI, insertImage, shift: true),
    ..._both(LogicalKeyboardKey.keyT, insertTable, shift: true),
    ..._both(
      LogicalKeyboardKey.keyM,
      () => apply(MarkdownCommands.mathBlock),
      shift: true,
    ),
    ..._both(
      LogicalKeyboardKey.keyQ,
      () =>
          apply((v) => MarkdownCommands.toggleLinePrefix(v, LinePrefix.quote)),
      shift: true,
    ),
    ..._both(
      LogicalKeyboardKey.bracketLeft,
      () => apply(
        (v) => MarkdownCommands.toggleLinePrefix(v, LinePrefix.ordered),
      ),
      shift: true,
    ),
    ..._both(
      LogicalKeyboardKey.bracketRight,
      () =>
          apply((v) => MarkdownCommands.toggleLinePrefix(v, LinePrefix.bullet)),
      shift: true,
    ),
    ..._both(
      LogicalKeyboardKey.keyD,
      () => apply(MarkdownCommands.duplicateLines),
      shift: true,
    ),
    ..._both(LogicalKeyboardKey.keyF, formatTable, shift: true, alt: true),
    for (var level = 1; level <= 6; level++)
      ..._both(
        LogicalKeyboardKey(LogicalKeyboardKey.digit0.keyId + level),
        () => apply((v) => MarkdownCommands.setHeading(v, level)),
      ),
    ..._both(
      LogicalKeyboardKey.digit0,
      () => apply((v) => MarkdownCommands.setHeading(v, 0)),
    ),
    const SingleActivator(LogicalKeyboardKey.tab): _Cmd(
      () => apply(MarkdownCommands.indent),
    ),
    const SingleActivator(LogicalKeyboardKey.tab, shift: true): _Cmd(
      () => apply((v) => MarkdownCommands.indent(v, outdent: true)),
    ),
    const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): _Cmd(
      () => apply((v) => MarkdownCommands.moveLines(v, up: true)),
    ),
    const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): _Cmd(
      () => apply((v) => MarkdownCommands.moveLines(v, up: false)),
    ),
  };

  Widget buildWorkspace(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth >= MarkdownWorkspaceState.splitBreakpoint;
        final mode = effectiveMode(wide);
        currentMode = mode;
        final desktop = AppPaths.isDesktop;
        final showToolbar =
            !readOnly && mode != WorkspaceMode.preview && !focusMode;
        return PopScope(
          canPop: !isDirty,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final navigator = Navigator.of(context);
            if (await confirmDiscard() && mounted) navigator.pop();
          },
          child: Shortcuts(
            shortcuts: _pageShortcuts(wide),
            child: Actions(
              actions: {
                _Cmd: CallbackAction<_Cmd>(onInvoke: (intent) => intent.run()),
              },
              child: Scaffold(
                key: scaffoldKey,
                appBar: focusMode ? null : _appBar(context, wide, mode),
                endDrawer: _OutlineDrawer(state: this),
                body: SafeArea(
                  top: focusMode,
                  child: Column(
                    children: [
                      if (showToolbar && desktop) _toolbar(context),
                      if (findVisible)
                        FindBar(
                          key: findKey,
                          controller: controller,
                          showReplace: findReplace,
                          readOnly: readOnly,
                          onClose: closeFind,
                          onReveal: (offset) {
                            if (mode == WorkspaceMode.preview) {
                              setMode(
                                wide ? WorkspaceMode.split : WorkspaceMode.edit,
                              );
                            }
                            WidgetsBinding.instance.addPostFrameCallback(
                              (_) => revealOffset(offset),
                            );
                          },
                        ),
                      Expanded(child: _body(context, mode)),
                      if (panelVisible && !focusMode)
                        SizedBox(
                          height: (constraints.maxHeight * 0.3).clamp(
                            100.0,
                            240.0,
                          ),
                          child: _documentPanel(context),
                        ),
                      if (showToolbar && !desktop) _toolbar(context),
                      if (!focusMode) _statusBar(context),
                    ],
                  ),
                ),
                floatingActionButton: focusMode
                    ? FloatingActionButton.small(
                        tooltip: '退出专注模式 (F11)',
                        onPressed: () => refresh(() => focusMode = false),
                        child: const Icon(Icons.fullscreen_exit),
                      )
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }

  String? get _subtitle {
    if (widget.embedded != null) return widget.embedded!.path;
    final loc = location;
    if (loc == null) return '未保存';
    if (loc.isShared) return '来自分享，未保存';
    return loc.path ?? loc.displayName;
  }

  PreferredSizeWidget _appBar(
    BuildContext context,
    bool wide,
    WorkspaceMode mode,
  ) {
    final theme = Theme.of(context);
    final subtitle = _subtitle;
    return AppBar(
      titleSpacing: 0,
      title: ValueListenableBuilder<bool>(
        valueListenable: dirty,
        builder: (context, isDirty, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
                if (isDirty)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Tooltip(
                      message: '有未保存的修改',
                      child: Icon(
                        Icons.circle,
                        size: 8,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                if (readOnly)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.lock_outline,
                      size: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            if (subtitle != null && wide)
              Text(
                subtitle,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
      actions: [
        if (!readOnly || wide) _modeSwitch(context, wide, mode),
        IconButton(
          tooltip: '大纲 (Ctrl+Shift+L)',
          icon: const Icon(Icons.format_list_bulleted),
          onPressed: () => scaffoldKey.currentState?.openEndDrawer(),
        ),
        if (!readOnly)
          ValueListenableBuilder<bool>(
            valueListenable: dirty,
            builder: (context, isDirty, _) => IconButton(
              tooltip: '保存 (Ctrl+S)',
              icon: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              onPressed: isDirty || location == null ? () => save() : null,
            ),
          ),
        _menu(context),
      ],
    );
  }

  Widget _modeSwitch(BuildContext context, bool wide, WorkspaceMode mode) {
    if (!wide) {
      final preview = mode == WorkspaceMode.preview;
      return IconButton(
        tooltip: preview ? '编辑 (Ctrl+/)' : '预览 (Ctrl+/)',
        icon: Icon(preview ? Icons.edit_outlined : Icons.visibility_outlined),
        onPressed: readOnly
            ? null
            : () =>
                  setMode(preview ? WorkspaceMode.edit : WorkspaceMode.preview),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SegmentedButton<WorkspaceMode>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: [
          ButtonSegment(
            value: WorkspaceMode.edit,
            icon: const Icon(Icons.edit_outlined, size: 18),
            tooltip: '源码',
            enabled: !readOnly,
          ),
          ButtonSegment(
            value: WorkspaceMode.split,
            icon: const Icon(Icons.vertical_split_outlined, size: 18),
            tooltip: '分栏',
            enabled: !readOnly,
          ),
          const ButtonSegment(
            value: WorkspaceMode.preview,
            icon: Icon(Icons.visibility_outlined, size: 18),
            tooltip: '预览',
          ),
        ],
        selected: {mode},
        onSelectionChanged: (value) => setMode(value.first),
      ),
    );
  }

  PopupMenuItem<VoidCallback> _item(
    String label,
    IconData icon,
    VoidCallback action, {
    String? shortcut,
    bool enabled = true,
  }) => PopupMenuItem<VoidCallback>(
    value: action,
    enabled: enabled,
    child: Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Expanded(child: Text(label)),
        if (shortcut != null && AppPaths.isDesktop)
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              shortcut,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
      ],
    ),
  );

  Widget _menu(BuildContext context) {
    final desktop = AppPaths.isDesktop;
    final hasPath = location?.path != null || widget.embedded != null;
    return PopupMenuButton<VoidCallback>(
      tooltip: '更多',
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        _item('新建', Icons.note_add_outlined, newDocument, shortcut: 'Ctrl+N'),
        _item(
          '打开…',
          Icons.folder_open_outlined,
          openDocument,
          shortcut: 'Ctrl+O',
        ),
        _item(
          '另存为…',
          Icons.save_as_outlined,
          () => save(saveAs: true),
          shortcut: 'Ctrl+Shift+S',
        ),
        if (location != null && !location!.isShared && !isEmbedded)
          _item('重新载入', Icons.refresh, reload),
        const PopupMenuDivider(),
        _item('查找', Icons.search, openFind, shortcut: 'Ctrl+F'),
        _item(
          '问题与输出',
          Icons.bug_report_outlined,
          togglePanel,
          shortcut: 'Ctrl+J',
        ),
        if (!readOnly)
          _item(
            '替换',
            Icons.find_replace,
            () => openFind(replace: true),
            shortcut: 'Ctrl+H',
          ),
        if (!readOnly)
          _item(
            '对齐表格',
            Icons.table_rows_outlined,
            formatTable,
            shortcut: 'Ctrl+Alt+Shift+F',
          ),
        _item('字数统计', Icons.analytics_outlined, () {
          final s = controller.selection;
          showStatsDialog(
            context,
            controller.text,
            selection: s.isValid ? s.textInside(controller.text) : null,
          );
        }),
        const PopupMenuDivider(),
        _item('导出 HTML…', Icons.html_outlined, exportHtml),
        if (desktop)
          _item('在浏览器中预览 / 打印 PDF', Icons.print_outlined, previewInBrowser),
        _item('复制为 HTML', Icons.code, copyHtml),
        _item('复制 Markdown', Icons.copy_all_outlined, copyMarkdown),
        if (!desktop) _item('分享', Icons.share_outlined, share),
        if (desktop && hasPath)
          _item('在文件夹中显示', Icons.folder_outlined, revealInFolder),
        const PopupMenuDivider(),
        _item(
          focusMode ? '退出专注模式' : '专注模式',
          Icons.center_focus_strong_outlined,
          () => refresh(() => focusMode = !focusMode),
          shortcut: 'F11',
        ),
        _item('编辑器设置', Icons.tune, () => showNoteSettingsSheet(context, store)),
        _item('Markdown 语法速查', Icons.help_outline, openCheatSheet),
      ],
    );
  }

  Widget _body(BuildContext context, WorkspaceMode mode) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 40,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                '无法打开「$name」',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              SelectableText(loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.tonal(onPressed: reload, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    return switch (mode) {
      WorkspaceMode.edit => _editor(context),
      WorkspaceMode.preview => _preview(context),
      WorkspaceMode.split => Row(
        children: [
          Expanded(child: _editor(context)),
          VerticalDivider(
            width: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          Expanded(child: _preview(context)),
        ],
      ),
    };
  }

  Widget _editor(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: prefs.editorFontSize,
      height: 1.6,
      color: scheme.onSurface,
      fontFamily: prefs.monospaceEditor ? EditorFonts.bundledFamily : null,
      fontFamilyFallback: const [
        'PingFang SC',
        'Microsoft YaHei',
        'HarmonyOS Sans SC',
        'Noto Sans CJK SC',
      ],
    );
    controller.highlightEnabled = prefs.highlightSource;
    return Shortcuts(
      shortcuts: readOnly ? const {} : _editorShortcuts,
      child: Container(
        color: scheme.surface,
        child: TextField(
          key: editorKey,
          controller: controller,
          focusNode: editorFocus,
          undoController: undo,
          scrollController: editorScroll,
          readOnly: readOnly,
          expands: true,
          maxLines: null,
          minLines: null,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          textAlignVertical: TextAlignVertical.top,
          inputFormatters: [
            MarkdownNewlineFormatter(enabled: prefs.smartLists),
          ],
          style: style,
          cursorColor: scheme.primary,
          decoration: const InputDecoration(
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isCollapsed: true,
            hintText: '开始写作…  输入 # 加空格创建标题，- 加空格创建列表',
            contentPadding: EdgeInsets.fromLTRB(20, 16, 20, 120),
          ),
        ),
      ),
    );
  }

  Widget _preview(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: ValueListenableBuilder<String>(
        valueListenable: previewSource,
        builder: (context, source, _) => MarkdownPreview(
          key: previewKey,
          source: source,
          baseDirectory: baseDirectory,
          controller: previewScroll,
          textScale: prefs.previewScale,
          strictLineBreaks: prefs.strictLineBreaks,
          onToggleTask: readOnly ? null : toggleTask,
          onLink: openLink,
        ),
      ),
    );
  }

  Widget _statusBar(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: ValueListenableBuilder(
        valueListenable: meta,
        builder: (context, m, _) => LayoutBuilder(
          builder: (context, c) {
            final roomy = c.maxWidth >= 520;
            return Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ValueListenableBuilder(
                  valueListenable: diagnostics,
                  builder: (context, findings, _) => InkWell(
                    onTap: togglePanel,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.report_problem_outlined,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text('${findings.length}', style: style),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text('行 ${m.line}，列 ${m.column}', style: style),
                const SizedBox(width: 16),
                Text('${m.stats.words} 字', style: style),
                if (roomy) ...[
                  const SizedBox(width: 16),
                  Text('${m.stats.characters} 字符', style: style),
                  const SizedBox(width: 16),
                  Text('约 ${m.stats.readingMinutes} 分钟', style: style),
                ],
                const SizedBox(width: 12),
                if (c.maxWidth >= 360) Text(encoding, style: style),
                if (roomy) ...[
                  const SizedBox(width: 12),
                  Text('Markdown', style: style),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _documentPanel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      child: Column(
        children: [
          Divider(height: 1, color: scheme.outlineVariant),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => refresh(() => outputVisible = false),
                        child: ValueListenableBuilder(
                          valueListenable: diagnostics,
                          builder: (_, findings, _) =>
                              Text('问题 (${findings.length})'),
                        ),
                      ),
                      TextButton(
                        onPressed: () => refresh(() => outputVisible = true),
                        child: const Text('输出'),
                      ),
                      if (outputVisible)
                        TextButton(
                          onPressed: () => output.value = const [],
                          child: const Text('清空输出'),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: '关闭面板',
                onPressed: togglePanel,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Expanded(
            child: outputVisible
                ? ValueListenableBuilder(
                    valueListenable: output,
                    builder: (_, entries, _) => SelectionArea(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        itemCount: entries.length,
                        itemBuilder: (_, index) => Text(entries[index]),
                      ),
                    ),
                  )
                : ValueListenableBuilder(
                    valueListenable: diagnostics,
                    builder: (_, findings, _) => MarkdownProblems.diagnostics(
                      findings: findings,
                      onSelect: jumpToDiagnostic,
                      showSeverityFilter: false,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget button(IconData icon, String tip, VoidCallback onTap) => IconButton(
      tooltip: tip,
      icon: Icon(icon, size: 20),
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
    );
    Widget divider() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: VerticalDivider(width: 1, color: scheme.outlineVariant),
    );
    return Material(
      color: scheme.surfaceContainerLow,
      child: SizedBox(
        height: 44,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              ValueListenableBuilder<UndoHistoryValue>(
                valueListenable: undo,
                builder: (context, value, _) => Row(
                  children: [
                    IconButton(
                      tooltip: '撤销 (Ctrl+Z)',
                      icon: const Icon(Icons.undo, size: 20),
                      visualDensity: VisualDensity.compact,
                      onPressed: value.canUndo ? undo.undo : null,
                    ),
                    IconButton(
                      tooltip: '重做 (Ctrl+Y)',
                      icon: const Icon(Icons.redo, size: 20),
                      visualDensity: VisualDensity.compact,
                      onPressed: value.canRedo ? undo.redo : null,
                    ),
                  ],
                ),
              ),
              divider(),
              PopupMenuButton<int>(
                tooltip: '标题',
                icon: const Icon(Icons.title, size: 20),
                onSelected: (level) =>
                    apply((v) => MarkdownCommands.setHeading(v, level)),
                itemBuilder: (context) => [
                  for (var i = 1; i <= 6; i++)
                    PopupMenuItem(
                      value: i,
                      child: Text(
                        '标题 $i',
                        style: TextStyle(
                          fontSize: 22 - i * 1.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const PopupMenuItem(value: 0, child: Text('正文')),
                ],
              ),
              button(
                Icons.format_bold,
                '加粗 (Ctrl+B)',
                () => apply(
                  (v) => MarkdownCommands.wrap(v, '**', placeholder: '加粗文字'),
                ),
              ),
              button(
                Icons.format_italic,
                '斜体 (Ctrl+I)',
                () => apply(
                  (v) => MarkdownCommands.wrap(v, '*', placeholder: '斜体文字'),
                ),
              ),
              button(
                Icons.format_strikethrough,
                '删除线 (Ctrl+Shift+X)',
                () => apply(
                  (v) => MarkdownCommands.wrap(v, '~~', placeholder: '删除线'),
                ),
              ),
              button(
                Icons.border_color_outlined,
                '高亮 (Ctrl+Shift+E)',
                () => apply(
                  (v) => MarkdownCommands.wrap(v, '==', placeholder: '高亮文字'),
                ),
              ),
              button(
                Icons.code,
                '行内代码 (Ctrl+`)',
                () => apply(
                  (v) => MarkdownCommands.wrap(v, '`', placeholder: 'code'),
                ),
              ),
              divider(),
              button(
                Icons.format_list_bulleted,
                '无序列表 (Ctrl+Shift+])',
                () => apply(
                  (v) =>
                      MarkdownCommands.toggleLinePrefix(v, LinePrefix.bullet),
                ),
              ),
              button(
                Icons.format_list_numbered,
                '有序列表 (Ctrl+Shift+[)',
                () => apply(
                  (v) =>
                      MarkdownCommands.toggleLinePrefix(v, LinePrefix.ordered),
                ),
              ),
              button(
                Icons.checklist,
                '任务列表',
                () => apply(
                  (v) => MarkdownCommands.toggleLinePrefix(v, LinePrefix.task),
                ),
              ),
              button(
                Icons.format_quote_outlined,
                '引用 (Ctrl+Shift+Q)',
                () => apply(
                  (v) => MarkdownCommands.toggleLinePrefix(v, LinePrefix.quote),
                ),
              ),
              button(
                Icons.format_indent_increase,
                '缩进 (Tab)',
                () => apply(MarkdownCommands.indent),
              ),
              button(
                Icons.format_indent_decrease,
                '取消缩进 (Shift+Tab)',
                () => apply((v) => MarkdownCommands.indent(v, outdent: true)),
              ),
              divider(),
              button(Icons.link, '链接 (Ctrl+K)', insertLink),
              button(Icons.image_outlined, '图片 (Ctrl+Shift+I)', insertImage),
              PopupMenuButton<String>(
                tooltip: '表格',
                icon: const Icon(Icons.table_chart_outlined, size: 20),
                onSelected: (value) {
                  switch (value) {
                    case 'insert':
                      insertTable();
                    case 'format':
                      formatTable();
                    case 'row':
                      apply(MarkdownCommands.tableAddRow);
                    case 'column':
                      apply(MarkdownCommands.tableAddColumn);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'insert',
                    child: Text('插入表格… (Ctrl+Shift+T)'),
                  ),
                  PopupMenuItem(value: 'format', child: Text('对齐表格')),
                  PopupMenuItem(value: 'row', child: Text('在下方插入行')),
                  PopupMenuItem(value: 'column', child: Text('在末尾插入列')),
                ],
              ),
              button(
                Icons.data_object,
                '代码块 (Ctrl+Shift+K)',
                () => apply(MarkdownCommands.codeBlock),
              ),
              button(
                Icons.functions,
                '公式块 (Ctrl+Shift+M)',
                () => apply(MarkdownCommands.mathBlock),
              ),
              button(
                Icons.horizontal_rule,
                '分隔线',
                () => apply(MarkdownCommands.horizontalRule),
              ),
              button(Icons.search, '查找 (Ctrl+F)', openFind),
            ],
          ),
        ),
      ),
    );
  }
}

/// 右侧大纲抽屉：点标题同时跳转编辑区和预览。
class _OutlineDrawer extends StatelessWidget {
  const _OutlineDrawer({required this.state});

  final MarkdownWorkspaceState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = MarkdownAnalysis.outline(state.controller.text);
    final caretLine = MarkdownAnalysis.lineOfOffset(
      state.controller.text,
      state.controller.selection.isValid ? state.controller.selection.start : 0,
    );
    var current = -1;
    for (var i = 0; i < outline.length; i++) {
      if (outline[i].line <= caretLine) current = i;
    }
    final top = outline.isEmpty
        ? 1
        : outline.map((e) => e.level).reduce((a, b) => a < b ? a : b);
    return Drawer(
      width: 300,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Text('大纲', style: theme.textTheme.titleMedium),
            ),
            const Divider(height: 1),
            Expanded(
              child: outline.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          '没有标题。用 # 开头的行创建标题后，这里会列出文档结构。',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: outline.length,
                      itemBuilder: (context, i) {
                        final entry = outline[i];
                        final selected = i == current;
                        return ListTile(
                          dense: true,
                          selected: selected,
                          contentPadding: EdgeInsets.only(
                            left: 16.0 + (entry.level - top) * 16,
                            right: 12,
                          ),
                          title: Text(
                            entry.title.isEmpty ? '（空标题）' : entry.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: entry.level <= top
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                          trailing: Text(
                            'H${entry.level}',
                            style: theme.textTheme.labelSmall,
                          ),
                          onTap: () {
                            Navigator.of(context).pop();
                            WidgetsBinding.instance.addPostFrameCallback(
                              (_) => state.jumpToOutline(entry),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
