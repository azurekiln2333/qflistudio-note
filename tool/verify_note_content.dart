/// 整库内容校验（纯 Dart，可在 CI 与本地直接运行）：
///
/// ```
/// dart run tool/verify_note_content.dart
/// dart run tool/verify_note_content.dart --root . --json
/// ```
///
/// 它读取 `assets/content/note_examples_*.json` 与 `note_tutorials.json`，
/// 枚举**全部**条目并对真实 Markdown 导出管线校验预期；任何缺失、重复、
/// 模板化、预期不符或离线违规都会让退出码非零。
///
/// Widget 级校验（预览真实渲染）在 `test/note_content_test.dart`，
/// 两者共用 `lib/content/**` 的模型与校验器。
library;

import 'dart:convert';
import 'dart:io';

import 'package:qfli_note/content/note_content.dart';
import 'package:qfli_note/content/note_content_validator.dart';

Future<void> main(List<String> args) async {
  var root = '.';
  var asJson = false;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--root':
        if (i + 1 >= args.length) {
          stderr.writeln('--root 需要一个目录参数');
          exit(64);
        }
        root = args[++i];
      case '--json':
        asJson = true;
      case '--help' || '-h':
        stdout.writeln('用法：dart run tool/verify_note_content.dart [--root 目录] [--json]');
        return;
      default:
        stderr.writeln('未知参数：${args[i]}');
        exit(64);
    }
  }

  final documents = <String, String>{};
  final missing = <String>[];
  for (final key in noteContentAssetKeys) {
    final file = File(_join(root, key));
    if (!file.existsSync()) {
      missing.add(key);
      continue;
    }
    documents[key.split('/').last] = file.readAsStringSync();
  }
  if (missing.isNotEmpty) {
    stderr.writeln('缺少内容文件：\n  ${missing.join('\n  ')}');
    exit(66);
  }

  final NoteContentInventory inventory;
  try {
    inventory = NoteContentInventory.fromDocuments(documents);
  } on NoteContentFormatException catch (error) {
    stderr.writeln('内容解析失败：$error');
    exit(65);
  }

  final report = NoteContentValidator.validate(inventory);
  if (asJson) {
    stdout.writeln(const JsonEncoder.withIndent('  ').convert({
      'valid': report.isValid,
      'statistics': {
        'examples': report.statistics.exampleCount,
        'lessons': report.statistics.lessonCount,
        'tutorials': report.statistics.tutorialCount,
        'byCategory': report.statistics.byCategory,
        'byLevel': report.statistics.byLevel,
        'fenceLanguages': report.statistics.fenceLanguages,
        'assertionCoverage': report.statistics.assertionCoverage,
      },
      'issues': [
        for (final issue in report.issues)
          {'kind': issue.kind.name, 'path': issue.path, 'message': issue.message},
      ],
    }));
  } else {
    stdout.writeln('内容根目录：${Directory(root).absolute.path}');
    stdout.writeln(report.summary());
  }

  exit(report.isValid ? 0 : 1);
}

String _join(String root, String key) {
  final normalized = key.replaceAll('\\', '/');
  final base = root.replaceAll('\\', '/');
  return '${base.replaceFirst(RegExp(r'/+$'), '')}/$normalized';
}
