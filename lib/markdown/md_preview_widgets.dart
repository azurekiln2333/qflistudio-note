part of 'md_preview.dart';

/// 解析预览里的图片地址：栅格 data URI、本地绝对/相对路径。
///
/// 远程（`http`/`https`）、协议相对（`//host/…`）与自定义 scheme 一律返回 null，
/// 预览里换成可读占位文字 —— 判定统一走 [MarkdownResourcePolicy]，绝不构造
/// `NetworkImage`，因此打开文档不会产生任何网络请求。
ImageProvider? resolveImage(String src, String? baseDirectory) {
  final data = MarkdownResourcePolicy.dataImageUrl(src);
  if (data != null) {
    try {
      return MemoryImage(UriData.parse(data).contentAsBytes());
    } catch (_) {
      return null;
    }
  }
  final path = MarkdownResourcePolicy.resolveLocalPath(src, baseDirectory);
  if (path == null) return null;
  final file = File(path);
  if (!file.existsSync()) return null;
  return FileImage(file);
}

class _PreviewImage extends StatelessWidget {
  const _PreviewImage({
    required this.src,
    required this.alt,
    required this.baseDirectory,
    required this.fallbackStyle,
    this.width,
    this.onTap,
  });

  final String src;
  final String alt;
  final String? baseDirectory;
  final TextStyle fallbackStyle;
  final double? width;
  final VoidCallback? onTap;

  Widget _fallback(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 被离线策略阻止的远程图片与「本地文件找不到」区分开，用户才知道不是文件丢了。
    final blocked = MarkdownResourcePolicy.isRemoteReference(src);
    final label = blocked
        ? MarkdownResourcePolicy.blockedImageLabel(src, alt: alt)
        : (alt.isEmpty ? src : alt);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            blocked ? Icons.link_off : Icons.broken_image_outlined,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: fallbackStyle.copyWith(
                color: scheme.onSurfaceVariant,
                fontSize: fallbackStyle.fontSize! * 0.85,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = resolveImage(src, baseDirectory);
    if (provider == null) return _fallback(context);
    final image = Image(
      image: provider,
      width: width,
      fit: BoxFit.contain,
      semanticLabel: alt.isEmpty ? null : alt,
      errorBuilder: (context, _, _) => _fallback(context),
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const SizedBox(
              width: 48,
              height: 48,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap ?? () => _showFullImage(context, provider),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: image,
        ),
      ),
    );
  }

  void _showFullImage(BuildContext context, ImageProvider provider) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) => GestureDetector(
        onTap: () => Navigator.of(context).pop(),
        child: InteractiveViewer(
          maxScale: 8,
          child: Center(
            child: Image(image: provider, semanticLabel: alt),
          ),
        ),
      ),
    );
  }
}

class _TaskCheckbox extends StatelessWidget {
  const _TaskCheckbox({
    required this.state,
    required this.index,
    required this.checked,
    required this.size,
  });

  final MarkdownPreviewState state;
  final int index;
  final bool checked;
  final double size;

  @override
  Widget build(BuildContext context) {
    final onToggle = state.widget.onToggleTask;
    return SizedBox(
      width: size * 1.5,
      height: size * 1.5,
      child: Transform.scale(
        scale: size / 18,
        child: Checkbox(
          value: checked,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onChanged: onToggle == null
              ? null
              : (value) => onToggle(index, value ?? false),
        ),
      ),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock({
    required this.code,
    required this.language,
    required this.base,
  });

  final String code;
  final String? language;
  final TextStyle base;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final lang = language?.toLowerCase();
    final isMermaid = lang == 'mermaid';
    final style = base.copyWith(
      fontFamily: EditorFonts.bundledFamily,
      fontSize: base.fontSize! * 0.84,
      height: 1.5,
      color: dark ? const Color(0xFFABB2BF) : const Color(0xFF24292E),
    );
    // 严格离线：导出 HTML 里不加载 mermaid.js，图表保留为可读源码。
    final label = isMermaid ? 'Mermaid 图表（离线保留源码）' : (language ?? '');
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E2127) : const Color(0xFFF6F8FA),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 2, 0),
            child: Row(
              children: [
                if (isMermaid)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.account_tree_outlined,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '复制代码',
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (!context.mounted) return;
                    ScaffoldMessenger.maybeOf(context)
                      ?..hideCurrentSnackBar()
                      ..showSnackBar(const SnackBar(content: Text('已复制代码')));
                  },
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Text.rich(
              CodeHighlighter.span(code, language, style, scheme.brightness),
            ),
          ),
        ],
      ),
    );
  }
}

class _MathBlock extends StatelessWidget {
  const _MathBlock({required this.tex, required this.base});

  final String tex;
  final TextStyle base;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Tooltip(
      message: tex,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          TexPrettifier.prettify(tex),
          textAlign: TextAlign.center,
          style: base.copyWith(
            fontSize: base.fontSize! * 1.1,
            fontStyle: FontStyle.italic,
            fontFamilyFallback: const [
              'Cambria Math',
              'STIX Two Math',
              'serif',
            ],
            color: dark ? const Color(0xFFD7B8F3) : const Color(0xFF6F42C1),
          ),
        ),
      ),
    );
  }
}

/// `[TOC]` 展开的目录。
class _TocBlock extends StatelessWidget {
  const _TocBlock({required this.state, required this.base});

  final MarkdownPreviewState state;
  final TextStyle base;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final headings = state._headings;
    if (headings.isEmpty) return const SizedBox.shrink();
    final top = headings.map((h) => h.level).reduce(math.min);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('目录', style: base.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          for (var i = 0; i < headings.length; i++)
            InkWell(
              onTap: () => state.scrollToHeading(i),
              child: Padding(
                padding: EdgeInsets.only(
                  left: (headings[i].level - top) * 16.0,
                  top: 2,
                  bottom: 2,
                ),
                child: Text(
                  headings[i].title,
                  style: base.copyWith(color: scheme.primary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FrontMatterCard extends StatelessWidget {
  const _FrontMatterCard({required this.frontMatter, required this.base});

  final FrontMatter frontMatter;
  final TextStyle base;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final small = base.copyWith(fontSize: base.fontSize! * 0.86);
    final lines = frontMatter.raw
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .length;
    final simple =
        frontMatter.entries.isNotEmpty && frontMatter.entries.length == lines;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(8),
      ),
      child: simple
          ? Table(
              columnWidths: const {
                0: IntrinsicColumnWidth(),
                1: FlexColumnWidth(),
              },
              children: [
                for (final entry in frontMatter.entries.entries)
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 16, bottom: 2),
                        child: Text(
                          entry.key,
                          style: small.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      Text(entry.value, style: small),
                    ],
                  ),
              ],
            )
          : Text(
              frontMatter.raw,
              style: small.copyWith(
                fontFamily: EditorFonts.bundledFamily,
                color: scheme.onSurfaceVariant,
              ),
            ),
    );
  }
}
