/// 应用自有的 Markdown 内容仓库：把 `assets/content/note_*.json` 接进内核
/// 的 `ContentRepository` 契约，供内容页、工具页与测试共用。
///
/// 设计要点：
/// - 资源键集中在 [noteContentAssetKeys]，root 只需按这份清单登记 pubspec；
/// - 加载函数可注入（[NoteContentLoader]），测试与 CLI 不必依赖 `rootBundle`；
/// - 整库只解析一次并缓存，`tutorials()` / `examples()` 复用同一份快照；
/// - 转换走 [NoteContentInventory.toContentCatalog]，与内核
///   `AssetContentRepository` 的数据形状完全一致。
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:qfli_studio_core/content/content_repository.dart';

import 'note_content.dart';

export 'note_content.dart'
    show
        noteBlocksExamplesAsset,
        noteContentAssetKeys,
        noteDocumentsExamplesAsset,
        noteExampleAssetKeys,
        noteGfmExamplesAsset,
        noteInlineExamplesAsset,
        noteLanguagesExamplesAsset,
        noteLinksExamplesAsset,
        noteMathExamplesAsset,
        noteTablesExamplesAsset,
        noteTutorialsAsset;

/// 读取一个内容资源；测试可注入磁盘读取实现。
typedef NoteContentLoader = Future<String> Function(String assetKey);

/// 基于内核 [ContentRepository] 契约的 Markdown 内容仓库。
class NoteContentRepository implements ContentRepository {
  NoteContentRepository({
    NoteContentLoader? loader,
    List<String> exampleAssets = noteExampleAssetKeys,
    String tutorialAsset = noteTutorialsAsset,
    AssetBundle? bundle,
  })  : _loader = loader ?? _bundleLoader(bundle ?? rootBundle),
        _exampleAssets = List.unmodifiable(exampleAssets),
        _tutorialAsset = tutorialAsset;

  final NoteContentLoader _loader;
  final List<String> _exampleAssets;
  final String _tutorialAsset;

  Future<NoteContentInventory>? _inventoryFuture;
  Future<ContentCatalog>? _catalogFuture;

  /// 资源键清单（示例在前，教程在后）。
  List<String> get assetKeys => [..._exampleAssets, _tutorialAsset];

  /// 读取并解析整库；同一个实例只解析一次。
  Future<NoteContentInventory> inventory() => _inventoryFuture ??= _loadInventory();

  @override
  Future<ContentCatalog> load() => _catalogFuture ??= _loadCatalog();

  @override
  Future<List<TutorialContent>> tutorials({
    ContentFilter filter = const ContentFilter(),
  }) async {
    final catalog = await load();
    return [
      for (final tutorial in catalog.tutorials)
        if (filter.matches(tutorial)) tutorial,
    ];
  }

  @override
  Future<List<ExampleContent>> examples({
    ContentFilter filter = const ContentFilter(),
  }) async {
    final catalog = await load();
    return [
      for (final example in catalog.examples)
        if (filter.matches(example)) example,
    ];
  }

  Future<NoteContentInventory> _loadInventory() async {
    final documents = <String, String>{};
    for (final key in assetKeys) {
      documents[_documentName(key)] = await _loader(key);
    }
    return NoteContentInventory.fromDocuments(documents);
  }

  Future<ContentCatalog> _loadCatalog() async {
    final snapshot = await inventory();
    return snapshot.toContentCatalog();
  }

  /// 只保留文件名，避免不同根路径下的同名资源在整库里互相覆盖。
  static String _documentName(String assetKey) {
    final slash = assetKey.lastIndexOf('/');
    return slash < 0 ? assetKey : assetKey.substring(slash + 1);
  }

  static NoteContentLoader _bundleLoader(AssetBundle bundle) {
    return (key) async {
      // 先试应用级资源键，再试 package 前缀，兼容把内容放进内核包的情况。
      final candidates = <String>[key, 'packages/qfli_studio_core/$key'];
      Object? lastError;
      for (final candidate in candidates) {
        try {
          return await bundle.loadString(candidate);
        } catch (error) {
          lastError = error;
        }
      }
      throw NoteContentAssetException(key, '$lastError');
    };
  }
}

/// 从磁盘目录读取内容（测试、CLI 与本地调试用）。
NoteContentLoader noteContentLoaderFromDirectory(Directory root) {
  return (key) => File(_join(root.path, key)).readAsString();
}

String _join(String root, String key) {
  final normalized = key.replaceAll('\\', '/');
  return '$root/${normalized.replaceFirst(RegExp(r'^/+'), '')}';
}

/// 内容资源加载失败。
class NoteContentAssetException implements Exception {
  const NoteContentAssetException(this.asset, this.reason);

  final String asset;
  final String reason;

  @override
  String toString() => '无法加载内容资源 $asset：$reason';
}
