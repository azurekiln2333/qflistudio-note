import 'dart:ffi';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 桌面端「打开方式」登记（仅当前用户，不需要管理员权限）。
///
/// - Windows：Windows 10 起不允许程序静默改默认应用，这里做标准做法——注册
///   ProgID + OpenWithProgids + Applications 能力，让 QFLINote 出现在「打开方式」
///   列表里；用户在选择框里勾「始终使用」即成为默认。
/// - Linux：写 `~/.local/share/applications/qfli-note.desktop` 并用 xdg-mime 设为
///   text/markdown 的默认程序。
/// - macOS / 移动端 / 鸿蒙：由安装包里的声明（Info.plist、Manifest、module.json5）完成，无需运行时登记。
abstract final class DesktopFileAssociation {
  static const String progId = 'AzureKiln.QFLINote.md';
  static const String desktopId = 'qfli-note.desktop';
  static const List<String> extensions = ['.md', '.markdown', '.mdown', '.mkd', '.mkdn'];
  static const List<String> mimeTypes = ['text/markdown', 'text/x-markdown'];

  static bool get supported => Platform.isWindows || Platform.isLinux;

  /// Windows 只能加入「打开方式」列表，Linux 可以直接设为默认。
  static bool get setsDefault => Platform.isLinux;

  static String get _exe => Platform.resolvedExecutable;
  static String get _exeName => p.basename(_exe);

  static String get _desktopFile {
    final home = Platform.environment['XDG_DATA_HOME'] ??
        p.join(Platform.environment['HOME'] ?? '', '.local', 'share');
    return p.join(home, 'applications', desktopId);
  }

  static Future<ProcessResult> _run(String exe, List<String> args) => Process.run(exe, args, runInShell: false);

  /// 当前登记的打开命令是否指向正在运行的这个可执行文件。
  static Future<bool> isRegistered() async {
    if (Platform.isWindows) {
      final result = await _run('reg', ['query', 'HKCU\\Software\\Classes\\$progId\\shell\\open\\command', '/ve']);
      if (result.exitCode != 0) return false;
      return result.stdout.toString().toLowerCase().contains(_exe.toLowerCase());
    }
    if (Platform.isLinux) {
      final file = File(_desktopFile);
      return file.existsSync() && file.readAsStringSync().contains(_exe);
    }
    return false;
  }

  static Future<void> register() async {
    if (Platform.isWindows) return _registerWindows();
    if (Platform.isLinux) return _registerLinux();
  }

  static Future<void> unregister() async {
    if (Platform.isWindows) {
      const classes = 'HKCU\\Software\\Classes';
      await _run('reg', ['delete', '$classes\\$progId', '/f']);
      await _run('reg', ['delete', '$classes\\Applications\\$_exeName', '/f']);
      for (final ext in extensions) {
        await _run('reg', ['delete', '$classes\\$ext\\OpenWithProgids', '/v', progId, '/f']);
      }
      _notifyShell();
    } else if (Platform.isLinux) {
      final file = File(_desktopFile);
      if (file.existsSync()) file.deleteSync();
      await _updateDesktopDatabase();
    }
  }

  static Future<void> _registerWindows() async {
    final exe = _exe;
    final command = '"$exe" "%1"';
    const classes = 'HKCU\\Software\\Classes';
    final steps = <List<String>>[
      ['add', '$classes\\$progId', '/ve', '/d', 'Markdown 文档', '/f'],
      ['add', '$classes\\$progId', '/v', 'FriendlyTypeName', '/d', 'Markdown 文档', '/f'],
      ['add', '$classes\\$progId\\DefaultIcon', '/ve', '/d', '"$exe",0', '/f'],
      ['add', '$classes\\$progId\\shell\\open', '/v', 'FriendlyAppName', '/d', 'QFLINote', '/f'],
      ['add', '$classes\\$progId\\shell\\open\\command', '/ve', '/d', command, '/f'],
      ['add', '$classes\\Applications\\$_exeName', '/v', 'FriendlyAppName', '/d', 'QFLINote', '/f'],
      ['add', '$classes\\Applications\\$_exeName\\shell\\open\\command', '/ve', '/d', command, '/f'],
      for (final ext in extensions) ...[
        ['add', '$classes\\$ext\\OpenWithProgids', '/v', progId, '/t', 'REG_NONE', '/f'],
        ['add', '$classes\\Applications\\$_exeName\\SupportedTypes', '/v', ext, '/d', '', '/f'],
      ],
    ];
    for (final args in steps) {
      final result = await _run('reg', args);
      if (result.exitCode != 0) {
        throw ProcessException('reg', args, result.stderr.toString().trim(), result.exitCode);
      }
    }
    _notifyShell();
  }

  static Future<void> _registerLinux() async {
    final file = File(_desktopFile);
    await file.parent.create(recursive: true);
    final exec = _exe.contains(' ') ? '"$_exe"' : _exe;
    await file.writeAsString([
      '[Desktop Entry]',
      'Type=Application',
      'Name=QFLINote',
      'Comment=Markdown 编辑与预览',
      'Exec=$exec %f',
      'Terminal=false',
      'Categories=Office;TextEditor;',
      'MimeType=${mimeTypes.join(';')};',
      'StartupWMClass=qfli_note',
      '',
    ].join('\n'));
    await _updateDesktopDatabase();
    for (final mime in mimeTypes) {
      try {
        await _run('xdg-mime', ['default', desktopId, mime]);
      } on ProcessException {
        // 没装 xdg-utils 时仍可在「打开方式」里手动选择。
      }
    }
  }

  static Future<void> _updateDesktopDatabase() async {
    try {
      await _run('update-desktop-database', [p.dirname(_desktopFile)]);
    } on ProcessException {
      // 可选工具，缺失不影响 .desktop 生效。
    }
  }

  /// 打开系统「默认应用」设置页（Windows）。
  static Future<void> openDefaultAppsSettings() async {
    if (!Platform.isWindows) return;
    await _run('explorer.exe', ['ms-settings:defaultapps']);
  }

  /// SHChangeNotify(SHCNE_ASSOCCHANGED)：让资源管理器立即刷新图标与打开方式。
  static void _notifyShell() {
    try {
      final shell32 = DynamicLibrary.open('shell32.dll');
      final notify = shell32.lookupFunction<
          Void Function(Int32, Uint32, Pointer<Void>, Pointer<Void>),
          void Function(int, int, Pointer<Void>, Pointer<Void>)>('SHChangeNotify');
      const shcneAssocChanged = 0x08000000;
      const shcnfIdList = 0x0000;
      notify(shcneAssocChanged, shcnfIdList, nullptr, nullptr);
    } catch (_) {
      // 刷新失败不影响登记本身，重新登录后同样生效。
    }
  }
}
