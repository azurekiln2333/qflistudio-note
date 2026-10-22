import 'dart:async';

import 'package:flutter/material.dart';

import 'package:qfli_studio_core/app.dart';
import 'package:qfli_studio_core/services/project_templates.dart';
import 'package:qfli_studio_core/services/studio_profile.dart';
import 'package:qfli_studio_core/splash_screen.dart';
import 'package:qfli_studio_core/store/auth_store.dart';
import 'package:qfli_studio_core/store/project_store.dart';
import 'package:qfli_studio_core/store/settings_store.dart';

import 'document/external_open.dart';
import 'analysis/note_code_analyzer.dart';
import 'content/note_content_repository.dart';
import 'document/note_document.dart';
import 'workspace/markdown_workspace.dart';
import 'workspace/note_hub_page.dart';

/// 本 App 的产品名。窗口标题、任务切换器和应用内顶栏都读它。
const String _appTitle = StudioProductCatalog.note;

Widget _notesHub(ProjectStore store) => NoteHubPage(projects: store);
NoteContentRepository _noteContent() => NoteContentRepository();

/// Markdown 版档位：同一套内核 UI，收窄成只服务 Markdown。
///
/// 单独提出来是为了让测试能直接断言档位，而不必为了一个常量去跑 `main()`。
const StudioProfile noteProfile = StudioProfile(
  id: 'note',
  appTitle: _appTitle,
  templates: [ProjectTemplate.empty, ProjectTemplate.markdown],
  isOffline: true,
  productKey: StudioProductCatalog.noteKey,
  showHomeTabs: false,
  runtimeKind: 'markdown-preview',
  runtimeStatus: 'available',
  codeAnalyzer: NoteCodeAnalyzer(),
  contentRepositoryFactory: _noteContent,
  supportedFileExtensions: ['.md', '.markdown'],
  // 「功能」页换成 Markdown 工作台（新建 / 打开 / 最近文件 / 系统打开方式）。
  toolsPageBuilder: _notesHub,
  toolsTabBuilder: NoteHubPage.tab,
  // 项目里的 .md 文件点「编辑与预览」进入同一个工作台，保存交回项目编辑器。
  documentToolBuilder: MarkdownWorkspace.forRequest,
  // 本版运行时是 Markdown 预览；围栏中的其它语言仅用于显示和高亮。
  // README.md 排在默认入口表前面，保证本版一定先命中它。
  entryFileNames: ['README.md', 'src/README.md'],
);

/// 系统「打开方式」打开的文档都从这里推入工作台。
final GlobalKey<NavigatorState> noteNavigatorKey = GlobalKey<NavigatorState>();

void _openExternal(DocumentLocation location) {
  final navigator = noteNavigatorKey.currentState;
  if (navigator == null) return;
  navigator.push(
    MaterialPageRoute(builder: (_) => MarkdownWorkspace(location: location)),
  );
}

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // 在 runApp 之前定档。
  StudioProfile.current = noteProfile;
  // 命令行参数里的文件（Windows / Linux 双击 .md）与原生通道都在这里登记。
  ExternalOpenService.instance.install(args);

  final store = ProjectStore();
  final auth = AuthStore();
  final settings = SettingsStore();
  final ready = ValueNotifier<bool>(false);
  // 先 runApp 品牌启动页（与原生遮罩同色，无白屏），数据后台并行加载。
  runApp(
    QfliApp(
      store: store,
      auth: auth,
      settings: settings,
      ready: ready,
      navigatorKey: noteNavigatorKey,
    ),
  );
  // 数据就绪、首页换上之后再推入外部打开的文档。
  void attachWhenReady() {
    if (!ready.value) return;
    ready.removeListener(attachWhenReady);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ExternalOpenService.instance.attach(_openExternal));
    });
  }

  ready.addListener(attachWhenReady);
  // 首帧提交后再做磁盘/插件初始化，避免与首帧构建争用主 isolate。
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(
      AppBootstrap.run(
        store: store,
        auth: auth,
        settings: settings,
        ready: ready,
      ),
    );
  });
}
