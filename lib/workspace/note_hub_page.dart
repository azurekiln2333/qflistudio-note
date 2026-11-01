import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:qfli_studio_core/store/project_store.dart';

import '../document/note_document.dart';
import '../document/note_store.dart';
import '../document/file_association.dart';
import 'cheat_sheet.dart';
import 'markdown_tools.dart';
import 'markdown_workspace.dart';

/// 「功能」页里的 Markdown 工具。
///
/// 工具本体（源码编辑、实时预览、大纲、统计、表格对齐、目录、HTML 复制）由
/// [MarkdownToolsView] 直接铺在这一页上——没有二级菜单，也没有「点进去才见到
/// 工具」的启动卡片。文档入口只保留窄窄的一条：新建 / 打开，加上页面底部的
/// 最近文档列表，随时能把草稿变成真正的文件。
///
/// 两个入口共用同一实现：
/// - [embedded] 为 false：自带 `Scaffold` + `AppBar`，供
///   `StudioProfile.toolsPageBuilder` 这类「整页推入导航栈」的入口使用；
/// - [embedded] 为 true：只返回内容（无 `Scaffold` / `AppBar`），供
///   `StudioProfile.toolsTabBuilder` 直接嵌进 shell 已有的 `FunctionsTab`，
///   避免嵌套 Scaffold；此时标题与「新建 / 打开」由内容自己的工具条给出。
class NoteHubPage extends StatefulWidget {
  const NoteHubPage({
    super.key,
    this.projects,
    this.store,
    this.embedded = false,
    this.onOpenTerminal,
  });

  final ProjectStore? projects;
  final NoteStore? store;
  final VoidCallback? onOpenTerminal;

  /// true：作为 tab 内嵌内容，不再自己建 Scaffold。
  final bool embedded;

  /// `StudioProfile.toolsPageBuilder`（整页）入口。
  static Widget page(ProjectStore store) => NoteHubPage(projects: store);

  /// `StudioProfile.toolsTabBuilder`（tab 内嵌）入口，终端使用 shell 的实际路由。
  static Widget tab(ProjectStore store, VoidCallback onOpenTerminal) =>
      NoteHubPage(
        projects: store,
        embedded: true,
        onOpenTerminal: onOpenTerminal,
      );

  @override
  State<NoteHubPage> createState() => _NoteHubPageState();
}

class _NoteHubPageState extends State<NoteHubPage> {
  late final NoteStore store = widget.store ?? NoteStore.instance;
  bool? _registered;
  bool _registering = false;

  @override
  void initState() {
    super.initState();
    unawaited(store.load());
    if (DesktopFileAssociation.supported) unawaited(_checkAssociation());
  }

  Future<void> _checkAssociation() async {
    final registered = await DesktopFileAssociation.isRegistered();
    if (mounted) setState(() => _registered = registered);
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Future<void> _pick() async {
    try {
      final location = await NoteDocumentIO.pickOpen();
      if (location == null || !mounted) return;
      _open(MarkdownWorkspace(location: location, store: store));
    } catch (e) {
      _snack('打开失败：$e');
    }
  }

  Future<void> _openRecent(RecentDocument recent) async {
    final location = recent.location;
    if (location.isPath) {
      final path = location.path!;
      // 探测网络共享会真的发起连接，所以先判本机路径。
      if (!NoteDocumentIO.isLocalFilePath(path)) {
        _snack('已移除网络位置的条目');
        await store.remove(location);
        return;
      }
      if (!File(path).existsSync()) {
        _snack('文件已不存在，已从列表移除');
        await store.remove(location);
        return;
      }
    }
    _open(MarkdownWorkspace(location: location, store: store));
  }

  Future<void> _toggleAssociation() async {
    setState(() => _registering = true);
    try {
      if (_registered == true) {
        await DesktopFileAssociation.unregister();
        _snack('已取消关联');
      } else {
        await DesktopFileAssociation.register();
        _snack(
          DesktopFileAssociation.setsDefault
              ? '已设为 Markdown 文件的默认打开程序'
              : '已加入「打开方式」。在 .md 文件上右键 → 打开方式 → 选择 QFLINote 并勾选「始终使用」即可设为默认。',
        );
      }
    } catch (e) {
      _snack('操作失败：$e');
    }
    await _checkAssociation();
    if (mounted) setState(() => _registering = false);
  }

  @override
  Widget build(BuildContext context) {
    final body = ListenableBuilder(
      listenable: store,
      builder: (context, _) => MarkdownToolsView(
        store: store,
        header: widget.embedded ? _embeddedHeader(context) : null,
        onOpenTerminal: widget.onOpenTerminal,
        footer: _footer(context),
      ),
    );
    // tab 内嵌模式：shell 已经有 Scaffold/AppBar，这里只交出滚动内容。
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Markdown 工具'),
        actions: [
          IconButton(
            tooltip: '新建笔记',
            icon: const Icon(Icons.note_add_outlined),
            onPressed: () => _open(MarkdownWorkspace(store: store)),
          ),
          IconButton(
            tooltip: '打开文件',
            icon: const Icon(Icons.folder_open_outlined),
            onPressed: _pick,
          ),
        ],
      ),
      body: body,
    );
  }

  /// 内嵌模式没有 AppBar，把文档入口放到内容顶部一行。
  Widget _embeddedHeader(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Markdown 工具',
        style: Theme.of(context).textTheme.titleMedium,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          TextButton.icon(
            onPressed: () => _open(MarkdownWorkspace(store: store)),
            icon: const Icon(Icons.note_add_outlined, size: 18),
            label: const Text('新建笔记'),
          ),
          TextButton.icon(
            onPressed: _pick,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('打开文件'),
          ),
          if (widget.onOpenTerminal != null)
            TextButton.icon(
              key: const ValueKey('tool-open-terminal'),
              onPressed: widget.onOpenTerminal,
              icon: const Icon(Icons.terminal, size: 18),
              label: const Text('终端'),
            ),
        ],
      ),
    ],
  );

  /// 页面底部：语法速查 + 最近文档 + （桌面端）系统「打开方式」。
  List<Widget> _footer(BuildContext context) {
    final theme = Theme.of(context);
    final recent = store.recent;
    return [
      const SizedBox(height: 24),
      const Divider(height: 1),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.menu_book_outlined),
        title: const Text('Markdown 语法速查'),
        subtitle: const Text('示例与快捷键，在文档工作台里打开'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _open(
          MarkdownWorkspace(
            initialText: markdownCheatSheet,
            initialName: 'Markdown 语法速查.md',
            store: store,
          ),
        ),
      ),
      if (DesktopFileAssociation.supported)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.open_in_new),
          title: const Text('用 QFLINote 打开 .md 文件'),
          subtitle: Text(switch (_registered) {
            null => '正在检查…',
            true =>
              DesktopFileAssociation.setsDefault
                  ? '已设为 Markdown 文件的默认打开程序。'
                  : '已加入系统「打开方式」。可在系统设置里设为默认应用。',
            false => '加入系统「打开方式」列表，双击 Markdown 文件即可用本应用打开。',
          }),
          trailing: Wrap(
            spacing: 8,
            children: [
              if (_registered == true && !DesktopFileAssociation.setsDefault)
                TextButton(
                  onPressed: DesktopFileAssociation.openDefaultAppsSettings,
                  child: const Text('默认应用设置'),
                ),
              FilledButton.tonal(
                onPressed: _registering || _registered == null
                    ? null
                    : _toggleAssociation,
                child: Text(_registered == true ? '取消关联' : '关联'),
              ),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Row(
          children: [
            Expanded(child: Text('最近打开', style: theme.textTheme.titleSmall)),
            if (recent.isNotEmpty)
              TextButton(onPressed: store.clearRecent, child: const Text('清空')),
          ],
        ),
      ),
      if (!store.loaded)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (recent.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '还没有打开过文件。新建或打开一个 Markdown 文件后，这里会记住它。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        )
      else
        for (final item in recent)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.description_outlined),
            title: Text(
              item.location.displayName,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              item.location.path ?? item.location.uri ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              tooltip: '从列表移除',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => store.remove(item.location),
            ),
            onTap: () => _openRecent(item),
          ),
    ];
  }
}
