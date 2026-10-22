import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_studio_core/services/app_paths.dart';

import 'note_document.dart';

class RecentDocument {
  const RecentDocument({required this.location, required this.openedAt});

  final DocumentLocation location;
  final DateTime openedAt;
}

/// 编辑器偏好。
class NotePreferences {
  bool autoSave = true;
  bool syncScroll = true;
  bool smartLists = true;
  bool monospaceEditor = false;
  bool highlightSource = true;
  bool strictLineBreaks = false;
  double editorFontSize = 15;
  double previewScale = 1.0;

  Map<String, Object?> toJson() => {
        'autoSave': autoSave,
        'syncScroll': syncScroll,
        'smartLists': smartLists,
        'monospaceEditor': monospaceEditor,
        'highlightSource': highlightSource,
        'strictLineBreaks': strictLineBreaks,
        'editorFontSize': editorFontSize,
        'previewScale': previewScale,
      };

  void load(Map<Object?, Object?> json) {
    autoSave = json['autoSave'] as bool? ?? autoSave;
    syncScroll = json['syncScroll'] as bool? ?? syncScroll;
    smartLists = json['smartLists'] as bool? ?? smartLists;
    monospaceEditor = json['monospaceEditor'] as bool? ?? monospaceEditor;
    highlightSource = json['highlightSource'] as bool? ?? highlightSource;
    strictLineBreaks = json['strictLineBreaks'] as bool? ?? strictLineBreaks;
    editorFontSize = ((json['editorFontSize'] as num?)?.toDouble() ?? editorFontSize).clamp(10, 32);
    previewScale = ((json['previewScale'] as num?)?.toDouble() ?? previewScale).clamp(0.7, 1.8);
  }
}

/// 最近文件 + 偏好，存成一个小 JSON（`<应用数据>/qfli_note.json`）。
class NoteStore extends ChangeNotifier {
  NoteStore({this.storagePathOverride});

  static final NoteStore instance = NoteStore();

  static const int maxRecent = 30;

  /// 测试用：指定存储文件。
  final String? storagePathOverride;

  final List<RecentDocument> _recent = [];
  final NotePreferences preferences = NotePreferences();
  bool _loaded = false;
  Future<void>? _loading;
  Future<void> _saving = Future.value();

  List<RecentDocument> get recent => List.unmodifiable(_recent);
  bool get loaded => _loaded;

  Future<File?> _file() async {
    if (storagePathOverride != null) return File(storagePathOverride!);
    final base = await AppPaths.storageDirectory();
    return base == null ? null : File(p.join(base, 'qfli_note.json'));
  }

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final file = await _file();
      if (file != null && await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map) {
          final prefs = json['preferences'];
          if (prefs is Map) preferences.load(prefs);
          final list = json['recent'];
          if (list is List) {
            for (final item in list) {
              if (item is! Map) continue;
              final location = DocumentLocation.fromJson(item['location']);
              final at = DateTime.tryParse(item['openedAt'] as String? ?? '');
              if (location == null || location.isShared) continue;
              _recent.add(RecentDocument(location: location, openedAt: at ?? DateTime.now()));
            }
          }
        }
      }
    } catch (_) {
      // 配置损坏时按空白处理。
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() {
    return _saving = _saving.then((_) async {
      try {
        final file = await _file();
        if (file == null) return;
        await file.parent.create(recursive: true);
        final json = const JsonEncoder.withIndent('  ').convert({
          'version': 1,
          'preferences': preferences.toJson(),
          'recent': [
            for (final r in _recent)
              {'location': r.location.toJson(), 'openedAt': r.openedAt.toIso8601String()},
          ],
        });
        await file.writeAsString(json, flush: true);
      } catch (_) {
        // 写不进去（只读沙箱等）时只在内存里生效。
      }
    });
  }

  Future<void> touch(DocumentLocation location) async {
    if (location.isShared) return;
    await load();
    _recent.removeWhere((r) => r.location.key == location.key);
    _recent.insert(0, RecentDocument(location: location, openedAt: DateTime.now()));
    if (_recent.length > maxRecent) _recent.removeRange(maxRecent, _recent.length);
    notifyListeners();
    await _persist();
  }

  Future<void> remove(DocumentLocation location) async {
    _recent.removeWhere((r) => r.location.key == location.key);
    notifyListeners();
    await _persist();
  }

  Future<void> clearRecent() async {
    _recent.clear();
    notifyListeners();
    await _persist();
  }

  Future<void> updatePreferences(void Function(NotePreferences prefs) change) async {
    change(preferences);
    notifyListeners();
    await _persist();
  }
}
