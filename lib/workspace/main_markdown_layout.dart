part of 'main_markdown_editor.dart';

class _MainMarkdownCommand extends Intent {
  const _MainMarkdownCommand(this.invoke);
  final VoidCallback invoke;
}

extension MainMarkdownLayout on MainMarkdownEditor {
  Map<ShortcutActivator, Intent> _both(
    LogicalKeyboardKey key,
    VoidCallback invoke, {
    bool shift = false,
    bool alt = false,
  }) => {
    SingleActivator(key, control: true, shift: shift, alt: alt):
        _MainMarkdownCommand(invoke),
    SingleActivator(key, meta: true, shift: shift, alt: alt):
        _MainMarkdownCommand(invoke),
  };

  Map<ShortcutActivator, Intent> _shortcuts(BuildContext context) {
    VoidCallback edit(TextEditingValue? Function(TextEditingValue) command) =>
        () {
          if (_sourceInputReady) _apply(context, command);
        };
    VoidCallback source(VoidCallback invoke) => () {
      if (_sourceInputReady) invoke();
    };
    return {
      ..._both(LogicalKeyboardKey.keyS, () => _save(context: context)),
      ..._both(LogicalKeyboardKey.keyS, () => _saveCopy(context), shift: true),
      ..._both(LogicalKeyboardKey.keyO, () => _openDocument(context)),
      ..._both(LogicalKeyboardKey.keyN, () => _newDocument(context)),
      ..._both(LogicalKeyboardKey.keyF, () => _openFind()),
      ..._both(LogicalKeyboardKey.keyH, () => _openFind(replace: true)),
      ..._both(LogicalKeyboardKey.keyJ, request.showProblems),
      ..._both(LogicalKeyboardKey.slash, togglePreview),
      ..._both(LogicalKeyboardKey.equal, () => _zoom(1)),
      ..._both(LogicalKeyboardKey.minus, () => _zoom(-1)),
      ..._both(LogicalKeyboardKey.keyL, toggleOutline, shift: true),
      const SingleActivator(LogicalKeyboardKey.f11): _MainMarkdownCommand(
        toggleFocusMode,
      ),
      ..._both(
        LogicalKeyboardKey.keyB,
        edit((v) => MarkdownCommands.wrap(v, '**', placeholder: '加粗文字')),
      ),
      ..._both(
        LogicalKeyboardKey.keyI,
        edit((v) => MarkdownCommands.wrap(v, '*', placeholder: '斜体文字')),
      ),
      ..._both(
        LogicalKeyboardKey.keyX,
        edit((v) => MarkdownCommands.wrap(v, '~~', placeholder: '删除线')),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.keyE,
        edit((v) => MarkdownCommands.wrap(v, '==', placeholder: '高亮文字')),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.backquote,
        edit((v) => MarkdownCommands.wrap(v, '`', placeholder: 'code')),
      ),
      ..._both(LogicalKeyboardKey.keyK, source(() => _insertLink(context))),
      ..._both(
        LogicalKeyboardKey.keyK,
        edit(MarkdownCommands.codeBlock),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.keyI,
        source(() => _insertImage(context)),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.keyT,
        source(() => _insertTable(context)),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.keyM,
        edit(MarkdownCommands.mathBlock),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.keyQ,
        edit((v) => MarkdownCommands.toggleLinePrefix(v, LinePrefix.quote)),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.bracketLeft,
        edit((v) => MarkdownCommands.toggleLinePrefix(v, LinePrefix.ordered)),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.bracketRight,
        edit((v) => MarkdownCommands.toggleLinePrefix(v, LinePrefix.bullet)),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.keyD,
        edit(MarkdownCommands.duplicateLines),
        shift: true,
      ),
      ..._both(
        LogicalKeyboardKey.keyF,
        source(() => _formatTable(context)),
        shift: true,
        alt: true,
      ),
      for (var level = 0; level <= 6; level++)
        ..._both(
          LogicalKeyboardKey(LogicalKeyboardKey.digit0.keyId + level),
          edit((v) => MarkdownCommands.setHeading(v, level)),
        ),
    };
  }

  Widget _buildSurface(BuildContext context, Widget sourceEditor) => Shortcuts(
    shortcuts: _shortcuts(context),
    child: Actions(
      actions: {
        _MainMarkdownCommand: CallbackAction<_MainMarkdownCommand>(
          onInvoke: (intent) {
            if (available) intent.invoke();
            return null;
          },
        ),
      },
      child: Focus(
        focusNode: _surfaceFocus,
        skipTraversal: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 180;
            final showToolbar =
                !request.readOnly &&
                mode != MainMarkdownMode.preview &&
                !focusMode &&
                !compact;
            return Column(
              key: const ValueKey('main-markdown-editor'),
              children: [
                _modeBar(context),
                if (showToolbar && AppPaths.isDesktop) _toolbar(context),
                Expanded(
                  key: const ValueKey('main-markdown-editor-body'),
                  child: _body(context, sourceEditor),
                ),
                if (showToolbar && !AppPaths.isDesktop) _toolbar(context),
                if (!focusMode && !compact) _statusBar(context),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _modeBar(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: SizedBox(
      height: 40,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in const [
                    (MainMarkdownMode.edit, Icons.edit_outlined, '源码'),
                    (
                      MainMarkdownMode.split,
                      Icons.vertical_split_outlined,
                      '分栏',
                    ),
                    (MainMarkdownMode.preview, Icons.visibility_outlined, '预览'),
                  ])
                    TextButton.icon(
                      key: ValueKey('main-markdown-mode-${item.$1.name}'),
                      icon: Icon(item.$2, size: 18),
                      label: Text(item.$3),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: mode == item.$1
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      onPressed: request.controller.composing.isValid
                          ? null
                          : () => setMode(item.$1),
                    ),
                ],
              ),
            ),
          ),
          if (focusMode)
            IconButton(
              key: const ValueKey('main-markdown-exit-focus'),
              tooltip: '退出专注模式 (F11)',
              onPressed: toggleFocusMode,
              icon: const Icon(Icons.fullscreen_exit, size: 20),
            ),
        ],
      ),
    ),
  );

  Widget _body(BuildContext context, Widget sourceEditor) => LayoutBuilder(
    builder: (context, constraints) {
      final horizontal = constraints.maxWidth >= 840;
      final split =
          mode == MainMarkdownMode.split &&
          (horizontal || constraints.maxHeight >= 280);
      _splitVisible = split;
      final sourceVisible = mode != MainMarkdownMode.preview;
      final previewVisible = mode == MainMarkdownMode.preview || split;
      final halfWidth = constraints.maxWidth / 2;
      final halfHeight = constraints.maxHeight / 2;
      return Stack(
        fit: StackFit.expand,
        children: [
          // Keep the source element in the same Stack slot across all modes.
          Positioned(
            left: 0,
            top: 0,
            right: split && horizontal ? halfWidth : 0,
            bottom: split && !horizontal ? halfHeight : 0,
            child: Offstage(
              offstage: !sourceVisible,
              child: ExcludeFocus(
                excluding: !sourceVisible,
                child: sourceEditor,
              ),
            ),
          ),
          Positioned(
            left: split && horizontal ? halfWidth : 0,
            top: split && !horizontal ? halfHeight : 0,
            right: 0,
            bottom: 0,
            child: Offstage(
              offstage: !previewVisible,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                child: MarkdownPreview(
                  key: previewKey,
                  source: _previewText,
                  baseDirectory: baseDirectory,
                  controller: previewScroll,
                  textScale: prefs.previewScale,
                  strictLineBreaks: prefs.strictLineBreaks,
                  onToggleTask: _canTransform
                      ? (index, checked) => _apply(
                          context,
                          (value) => value.copyWith(
                            text: MarkdownAnalysis.toggleTask(
                              value.text,
                              index,
                              checked,
                            ),
                          ),
                          focus: false,
                        )
                      : null,
                  onLink: (href) => _openLink(context, href),
                ),
              ),
            ),
          ),
          if (split)
            Positioned(
              left: horizontal ? halfWidth - 0.5 : 0,
              top: horizontal ? 0 : halfHeight - 0.5,
              right: horizontal ? null : 0,
              bottom: horizontal ? 0 : null,
              width: horizontal ? 1 : null,
              height: horizontal ? null : 1,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          if (outlineVisible)
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                key: const ValueKey('main-markdown-outline'),
                width: math.min(300, constraints.maxWidth * 0.85),
                height: constraints.maxHeight,
                child: _outline(context),
              ),
            ),
        ],
      );
    },
  );

  Widget _outline(BuildContext context) {
    final value = adapter.value;
    final entries = MarkdownAnalysis.outline(value.text);
    final caretLine = MarkdownAnalysis.lineOfOffset(
      value.text,
      value.selection.extentOffset,
    );
    var current = -1;
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].line <= caretLine) current = i;
    }
    return Material(
      elevation: 8,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 12),
              const Expanded(child: Text('大纲')),
              IconButton(
                tooltip: '关闭大纲',
                onPressed: toggleOutline,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: entries.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('用 # 开头的行创建标题。'),
                    ),
                  )
                : ListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return ListTile(
                        key: ValueKey('main-markdown-heading-$index'),
                        dense: true,
                        selected: current == index,
                        contentPadding: EdgeInsets.only(
                          left: 12 + (entry.level - 1) * 12,
                          right: 12,
                        ),
                        title: Text(
                          entry.title.isEmpty ? '（空标题）' : entry.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text('H${entry.level}'),
                        onTap: () {
                          _clearBlurredSelection();
                          final logicalPrefix = value.text.substring(
                            0,
                            entry.offset,
                          );
                          final offset =
                              entry.offset +
                              (logicalPrefix.split('\n').length - 1) *
                                  (request
                                          .controller
                                          .options
                                          .lineBreak
                                          .value
                                          .length -
                                      1);
                          if (!adapter.selectSourceRange(offset)) return;
                          previewKey.currentState?.scrollToHeading(entry.index);
                          outlineVisible = false;
                          _changed();
                          if (mode != MainMarkdownMode.preview) {
                            request.focusNode.requestFocus();
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statusBar(BuildContext context) {
    final value = adapter.value;
    final selection = request.controller.unfoldLineSelection;
    final stats = MarkdownAnalysis.stats(value.text);
    final style = Theme.of(context).textTheme.labelSmall;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SizedBox(
        height: 28,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: request.showProblems,
                child: const Text('问题'),
              ),
              Text(
                '行 ${selection.extentIndex + 1}，列 ${selection.extentOffset + 1}    ${stats.words} 字    ${stats.characters} 字符    约 ${stats.readingMinutes} 分钟    ${request.encoding}',
                style: style,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    Widget button(
      IconData icon,
      String tooltip,
      VoidCallback invoke, {
      bool? enabled,
    }) => IconButton(
      key: ValueKey('main-markdown-tool-$tooltip'),
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      visualDensity: VisualDensity.compact,
      onPressed: (enabled ?? _canTransform) ? invoke : null,
    );
    Widget command(
      IconData icon,
      String tooltip,
      TextEditingValue? Function(TextEditingValue) invoke,
    ) => button(icon, tooltip, () => _apply(context, invoke));
    Widget divider() => const Padding(
      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: VerticalDivider(width: 1),
    );
    return CodeEditorTapRegion(
      child: ExcludeFocus(
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: SizedBox(
            key: const ValueKey('main-markdown-toolbar'),
            height: 44,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  button(
                    Icons.undo,
                    '撤销 (Ctrl+Z)',
                    request.controller.undo,
                    enabled: _canTransform && request.controller.canUndo,
                  ),
                  button(
                    Icons.redo,
                    '重做 (Ctrl+Y)',
                    request.controller.redo,
                    enabled: _canTransform && request.controller.canRedo,
                  ),
                  divider(),
                  PopupMenuButton<int>(
                    tooltip: '标题',
                    enabled: _canTransform,
                    icon: const Icon(Icons.title, size: 20),
                    onSelected: (level) => _apply(
                      context,
                      (v) => MarkdownCommands.setHeading(v, level),
                    ),
                    itemBuilder: (_) => [
                      for (var level = 1; level <= 6; level++)
                        PopupMenuItem(value: level, child: Text('标题 $level')),
                      const PopupMenuItem(value: 0, child: Text('正文')),
                    ],
                  ),
                  command(
                    Icons.format_bold,
                    '加粗 (Ctrl+B)',
                    (v) => MarkdownCommands.wrap(v, '**', placeholder: '加粗文字'),
                  ),
                  command(
                    Icons.format_italic,
                    '斜体 (Ctrl+I)',
                    (v) => MarkdownCommands.wrap(v, '*', placeholder: '斜体文字'),
                  ),
                  command(
                    Icons.format_strikethrough,
                    '删除线 (Ctrl+Shift+X)',
                    (v) => MarkdownCommands.wrap(v, '~~', placeholder: '删除线'),
                  ),
                  command(
                    Icons.border_color_outlined,
                    '高亮 (Ctrl+Shift+E)',
                    (v) => MarkdownCommands.wrap(v, '==', placeholder: '高亮文字'),
                  ),
                  command(
                    Icons.code,
                    '行内代码 (Ctrl+`)',
                    (v) => MarkdownCommands.wrap(v, '`', placeholder: 'code'),
                  ),
                  divider(),
                  command(
                    Icons.format_list_bulleted,
                    '无序列表 (Ctrl+Shift+])',
                    (v) =>
                        MarkdownCommands.toggleLinePrefix(v, LinePrefix.bullet),
                  ),
                  command(
                    Icons.format_list_numbered,
                    '有序列表 (Ctrl+Shift+[)',
                    (v) => MarkdownCommands.toggleLinePrefix(
                      v,
                      LinePrefix.ordered,
                    ),
                  ),
                  command(
                    Icons.checklist,
                    '任务列表',
                    (v) =>
                        MarkdownCommands.toggleLinePrefix(v, LinePrefix.task),
                  ),
                  command(
                    Icons.format_quote_outlined,
                    '引用 (Ctrl+Shift+Q)',
                    (v) =>
                        MarkdownCommands.toggleLinePrefix(v, LinePrefix.quote),
                  ),
                  command(
                    Icons.format_indent_increase,
                    '缩进 (Tab)',
                    MarkdownCommands.indent,
                  ),
                  command(
                    Icons.format_indent_decrease,
                    '取消缩进 (Shift+Tab)',
                    (v) => MarkdownCommands.indent(v, outdent: true),
                  ),
                  divider(),
                  button(Icons.link, '链接 (Ctrl+K)', () => _insertLink(context)),
                  button(
                    Icons.image_outlined,
                    '图片 (Ctrl+Shift+I)',
                    () => _insertImage(context),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '表格',
                    enabled: _canTransform,
                    icon: const Icon(Icons.table_chart_outlined, size: 20),
                    onSelected: (action) {
                      switch (action) {
                        case 'insert':
                          _insertTable(context);
                        case 'align':
                          _formatTable(context);
                        case 'row':
                          _apply(context, MarkdownCommands.tableAddRow);
                        case 'column':
                          _apply(context, MarkdownCommands.tableAddColumn);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'insert',
                        child: Text('插入表格… (Ctrl+Shift+T)'),
                      ),
                      PopupMenuItem(value: 'align', child: Text('对齐表格')),
                      PopupMenuItem(value: 'row', child: Text('在下方插入行')),
                      PopupMenuItem(value: 'column', child: Text('在末尾插入列')),
                    ],
                  ),
                  command(
                    Icons.data_object,
                    '代码块 (Ctrl+Shift+K)',
                    MarkdownCommands.codeBlock,
                  ),
                  command(
                    Icons.functions,
                    '公式块 (Ctrl+Shift+M)',
                    MarkdownCommands.mathBlock,
                  ),
                  command(
                    Icons.horizontal_rule,
                    '分隔线',
                    MarkdownCommands.horizontalRule,
                  ),
                  button(
                    Icons.search,
                    '查找 (Ctrl+F)',
                    () => _openFind(),
                    enabled: available,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
