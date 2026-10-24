import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:qfli_studio_core/editor/editor_fonts.dart';

import '../markdown/md_preview.dart';
import 'note_device_audit.dart';

typedef NoteAuditFrame = Future<void> Function();
typedef NoteAuditDecode = Future<void> Function(List<int> bytes);

Future<void> noteAuditEngineDecode(List<int> bytes) async {
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes));
  try {
    final frame = await codec.getNextFrame();
    try {
      if (frame.image.width <= 0 || frame.image.height <= 0) {
        throw StateError('PNG decoded to an empty frame.');
      }
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

/// A real Flutter frame on target; tests may supply their frame pump explicitly.
Future<void> _deviceFrame() async {
  SchedulerBinding.instance.ensureVisualUpdate();
  await SchedulerBinding.instance.endOfFrame;
}

Iterable<Element> _descendants(Element root) sync* {
  yield root;
  final children = <Element>[];
  root.visitChildren(children.add);
  for (final child in children) {
    yield* _descendants(child);
  }
}

/// Contains only the production preview, so audit chrome cannot satisfy a
/// missing text assertion. A new key unmounts each preceding document.
class NoteAuditPreviewSurface extends StatefulWidget {
  const NoteAuditPreviewSurface({super.key, this.previewWrapper});
  final Widget Function(Widget preview)? previewWrapper;

  @override
  State<NoteAuditPreviewSurface> createState() =>
      NoteAuditPreviewSurfaceState();
}

class NoteAuditPreviewSurfaceState extends State<NoteAuditPreviewSurface> {
  final previewKey = GlobalKey<MarkdownPreviewState>();
  NoteAuditCase? _item;
  int _generation = 0;

  int show(NoteAuditCase item) {
    setState(() {
      _item = item;
      _generation++;
    });
    return _generation;
  }

  @override
  Widget build(BuildContext context) {
    final preview = _item == null
        ? const SizedBox.shrink()
        : MarkdownPreview(key: previewKey, source: _item!.source);
    return KeyedSubtree(
      key: ValueKey(_generation),
      child: SizedBox.expand(
        child: widget.previewWrapper?.call(preview) ?? preview,
      ),
    );
  }
}

Iterable<Map<String, Object?>> _styledRuns(
  InlineSpan span, [
  TextStyle? inherited,
]) sync* {
  final style = (inherited ?? const TextStyle()).merge(span.style);
  if (span is! TextSpan) return;
  if (span.text?.isNotEmpty == true) {
    yield {
      'text': span.text,
      'bold':
          (style.fontWeight?.value ?? FontWeight.normal.value) >=
          FontWeight.w600.value,
      'italic': style.fontStyle == FontStyle.italic,
      'strikethrough':
          style.decoration?.contains(TextDecoration.lineThrough) ?? false,
      'highlight':
          style.backgroundColor != null && style.backgroundColor!.a > 0,
      'code': style.fontFamily == EditorFonts.bundledFamily,
      'color': (style.foreground?.color ?? style.color)?.toARGB32(),
    };
  }
  for (final child in span.children ?? const <InlineSpan>[]) {
    yield* _styledRuns(child, style);
  }
}

/// Records actual grapheme boxes reaching an unclipped viewport over frames.
/// Merely retaining a full string in a clipped RenderParagraph cannot pass.
class _CodePaintCoverage {
  _CodePaintCoverage(
    this.paragraph, {
    int start = 0,
    int? end,
    this.requireFullParagraph = true,
  }) {
    final plain = paragraph.text.toPlainText();
    var offset = 0;
    for (final grapheme in plain.characters) {
      final next = offset + grapheme.length;
      if (offset >= start && next <= (end ?? plain.length)) {
        final boxes = paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: offset, extentOffset: next),
            )
            .map((box) => box.toRect())
            .where((box) => box.width > 0 && box.height > 0)
            .toList();
        if (boxes.isEmpty && grapheme.trim().isNotEmpty) missingGlyph = true;
        glyphs.addAll(boxes);
      }
      offset = next;
    }
    final runs = _styledRuns(paragraph.text).toList();
    monospaced = runs.isNotEmpty && runs.every((run) => run['code'] == true);
    paintable = runs.every(
      (run) => run['color'] == null || ((run['color']! as int) >> 24) != 0,
    );
  }
  final RenderParagraph paragraph;
  final bool requireFullParagraph;
  final glyphs = <Rect>[];
  final seen = <int>{};
  late final bool monospaced;
  late final bool paintable;
  bool missingGlyph = false;
  bool get complete =>
      glyphs.isNotEmpty &&
      !missingGlyph &&
      seen.length == glyphs.length &&
      (!requireFullParagraph || !paragraph.didExceedMaxLines);

  void observe(Rect viewport) {
    if (!paragraph.attached || !paintable) return;
    var visible = viewport;
    RenderObject node = paragraph;
    while (node.parent != null) {
      final parent = node.parent!;
      if ((parent is RenderOpacity && parent.opacity == 0) ||
          (parent is RenderAnimatedOpacity && parent.opacity.value == 0) ||
          (parent is RenderOffstage && parent.offstage)) {
        return;
      }
      final clip = parent.describeApproximatePaintClip(node);
      if (clip != null) {
        visible = visible.intersect(
          MatrixUtils.transformRect(parent.getTransformTo(null), clip),
        );
      }
      if (visible.isEmpty) return;
      node = parent;
    }
    final transform = paragraph.getTransformTo(null);
    for (var i = 0; i < glyphs.length; i++) {
      if (seen.contains(i)) continue;
      final global = MatrixUtils.transformRect(transform, glyphs[i]);
      final tolerance = visible.inflate(.5);
      if (tolerance.contains(global.topLeft) &&
          tolerance.contains(global.bottomRight)) {
        seen.add(i);
      }
    }
  }
}

/// Inspects the actual widget/render tree, traverses scrollable content through
/// real frames, and checks both engine PNG decoding and each Image's RawImage.
class NoteAuditWidgetDriver {
  NoteAuditWidgetDriver({
    required this.surface,
    NoteAuditFrame? frame,
    NoteAuditDecode? decode,
    List<String> Function()? errors,
  }) : frame = frame ?? _deviceFrame,
       decode = decode ?? noteAuditEngineDecode,
       errors = errors ?? (() => const []);

  final GlobalKey<NoteAuditPreviewSurfaceState> surface;
  final NoteAuditFrame frame;
  final NoteAuditDecode decode;
  final List<String> Function() errors;

  Future<NoteAuditObservation> render(NoteAuditCase item) async {
    final state = surface.currentState!;
    final generation = state.show(item);
    final payloads = noteAuditCodePayloads(
      item.source,
    ).where((code) => code.isNotEmpty).toList();
    final coverage = <RenderParagraph, _CodePaintCoverage>{};
    final desiredText = {
      ...item.expectedText,
      ...item.expectedStyles.keys,
    }.where((text) => text.isNotEmpty);
    final visibleRanges =
        <RenderParagraph, Map<String, List<_CodePaintCoverage>>>{};
    void observeCodePaint() {
      final context = state.previewKey.currentContext;
      if (context == null) return;
      final viewport = context.findRenderObject();
      if (viewport is! RenderBox || !viewport.hasSize) return;
      final bounds = MatrixUtils.transformRect(
        viewport.getTransformTo(null),
        Offset.zero & viewport.size,
      );
      for (final element in _descendants(context as Element)) {
        if (element.widget is! RichText) continue;
        final render = element.findRenderObject();
        if (render is! RenderParagraph || !render.hasSize) continue;
        final plain = render.text.toPlainText();
        if (payloads.any(plain.contains)) {
          coverage
              .putIfAbsent(render, () => _CodePaintCoverage(render))
              .observe(bounds);
        }
        final ranges = visibleRanges.putIfAbsent(render, () {
          final result = <String, List<_CodePaintCoverage>>{};
          for (final text in desiredText) {
            var offset = plain.indexOf(text);
            while (offset >= 0) {
              result
                  .putIfAbsent(text, () => [])
                  .add(
                    _CodePaintCoverage(
                      render,
                      start: offset,
                      end: offset + text.length,
                      requireFullParagraph: false,
                    ),
                  );
              offset = plain.indexOf(text, offset + text.length);
            }
          }
          return result;
        });
        for (final instances in ranges.values) {
          for (final instance in instances) {
            instance.observe(bounds);
          }
        }
      }
    }

    var frames = 0;
    Future<void> nextFrame() async {
      await frame().timeout(const Duration(seconds: 3));
      frames++;
      if (!state.mounted || generation != state._generation) {
        throw StateError('The previous audit case was cancelled.');
      }
      observeCodePaint();
    }

    await nextFrame();
    await nextFrame();
    Element root() => state.previewKey.currentContext! as Element;

    final imageElements = _descendants(
      root(),
    ).where((e) => e.widget is Image).toList();
    var memoryImages = 0;
    var decodedImages = 0;
    var networkImages = 0;
    final localErrors = <String>[];
    for (final element in imageElements) {
      final image = element.widget as Image;
      if (image.image is NetworkImage) networkImages++;
      if (image.image case final MemoryImage memory) {
        memoryImages++;
        try {
          await decode(memory.bytes).timeout(const Duration(seconds: 3));
          decodedImages++;
        } catch (error) {
          localErrors.add('Engine image decode: $error');
        }
      }
    }
    // Image loading is asynchronous even when an independently decoded frame
    // succeeded. Wait for each actual preview Image's own decoded RawImage.
    var paintedImages = 0;
    final imageDeadline = DateTime.now().add(const Duration(seconds: 3));
    do {
      await nextFrame();
      paintedImages = imageElements.where((element) {
        if ((element.widget as Image).image is! MemoryImage) return false;
        return _descendants(element).any(
          (child) =>
              child.widget is RawImage &&
              (child.widget as RawImage).image != null &&
              child.findRenderObject() is RenderImage &&
              (child.findRenderObject()! as RenderImage).hasSize &&
              (child.findRenderObject()! as RenderImage).size.height > 0,
        );
      }).length;
      if (paintedImages < memoryImages) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    } while (paintedImages < memoryImages &&
        DateTime.now().isBefore(imageDeadline));

    final visited = <double>[];
    final scrollables = _descendants(root())
        .whereType<StatefulElement>()
        .map((e) => e.state)
        .whereType<ScrollableState>()
        .toList();
    final vertical = scrollables.where(
      (s) => axisDirectionToAxis(s.axisDirection) == Axis.vertical,
    );
    for (final scrollable in vertical) {
      final position = scrollable.position;
      final step = position.viewportDimension * .75;
      if (step <= 0) throw StateError('Preview has no laid out viewport.');
      var offset = position.minScrollExtent;
      while (true) {
        position.jumpTo(offset);
        await nextFrame();
        visited.add(position.pixels);
        // Horizontal code/table content is also painted beyond its first page.
        for (final horizontal in scrollables.where(
          (s) => axisDirectionToAxis(s.axisDirection) == Axis.horizontal,
        )) {
          final horizontalPosition = horizontal.position;
          final horizontalStep = horizontalPosition.viewportDimension * .75;
          if (horizontalStep <= 0) continue;
          var x = horizontalPosition.minScrollExtent;
          while (x < horizontalPosition.maxScrollExtent) {
            x = (x + horizontalStep).clamp(
              0.0,
              horizontalPosition.maxScrollExtent,
            );
            horizontalPosition.jumpTo(x);
            await nextFrame();
          }
          horizontalPosition.jumpTo(0);
        }
        if (offset >= position.maxScrollExtent) break;
        offset = (offset + step).clamp(0.0, position.maxScrollExtent);
      }
    }
    final text = <String>[];
    final unclippedText = <String>[];
    final styledRuns = <Map<String, Object?>>[];
    final visibleText = <String>{
      for (final ranges in visibleRanges.values)
        for (final entry in ranges.entries)
          if (entry.value.any((range) => range.complete)) entry.key,
    };
    final taskStates = <bool?>[];
    final tables = <List<int>>[];
    for (final element in _descendants(root())) {
      final widget = element.widget;
      if (widget is RichText) {
        final render = element.findRenderObject();
        if (render is RenderParagraph &&
            render.attached &&
            render.hasSize &&
            render.size.isFinite &&
            render.size.height > 0) {
          text.add(render.text.toPlainText());
          styledRuns.addAll(
            _styledRuns(render.text).where(
              (run) =>
                  (run['code'] == true && coverage[render]?.complete == true) ||
                  item.expectedStyles.keys.any(
                    (text) =>
                        (run['text']! as String).contains(text) &&
                        (visibleRanges[render]?[text]?.any(
                              (range) => range.complete,
                            ) ??
                            false),
                  ),
            ),
          );
          if (!render.didExceedMaxLines &&
              (coverage[render]?.complete ?? true)) {
            unclippedText.add(render.text.toPlainText());
          }
        }
      } else if (widget is Checkbox) {
        taskStates.add(widget.value);
      } else if (widget is Table) {
        final columns = widget.children.isEmpty
            ? 0
            : widget.children.first.children.length;
        if (widget.children.any((row) => row.children.length != columns)) {
          localErrors.add('Table lost a column in one or more rows.');
        }
        tables.add([widget.children.length, columns]);
      }
    }
    final preview = state.previewKey.currentState!;
    final observation = NoteAuditObservation(
      text: text,
      unclippedText: unclippedText,
      visibleText: visibleText.toList(),
      styledRuns: styledRuns,
      codeGlyphCount: coverage.values.fold(
        0,
        (count, code) => count + code.glyphs.length,
      ),
      paintedCodeGlyphCount: coverage.values.fold(
        0,
        (count, code) => count + code.seen.length,
      ),
      codeParagraphCount: coverage.length,
      monospacedCodeParagraphCount: coverage.values
          .where((code) => code.monospaced)
          .length,
      headingLevels: [for (final h in preview.headings) h.level],
      headingIds: {for (final h in preview.headings) h.id},
      taskStates: taskStates,
      tables: tables,
      memoryImageCount: memoryImages,
      decodedImageCount: decodedImages,
      paintedImageCount: paintedImages,
      networkImageCount: networkImages,
      frames: frames,
      visitedScrollOffsets: visited,
      errors: [...errors(), ...localErrors],
    );
    if (item.highlightProbeSource == null) return observation;
    final probe = NoteAuditCase(
      id: '${item.id}:syntax-probe',
      kind: 'syntax-probe',
      origin: 'authored-audit-bash-probe',
      source: item.highlightProbeSource!,
      expectedText: ['echo "offline"'],
      expectedHtml: [
        '<pre><code class="language-bash">echo &quot;offline&quot;',
      ],
      expectedHighlightTokens: ['echo'],
    );
    final probeObservation = await render(probe);
    final checks = noteAuditChecks(probe, probeObservation);
    return observation.withSyntaxProbe({
      ...probe.identity(),
      'passed': checks.every((check) => check.passed),
      'checks': checks.map((check) => check.toJson()).toList(),
      'metrics': probeObservation.metrics(),
    });
  }
}

class NoteDeviceAuditApp extends StatefulWidget {
  const NoteDeviceAuditApp({super.key});

  @override
  State<NoteDeviceAuditApp> createState() => _NoteDeviceAuditAppState();
}

class _NoteDeviceAuditAppState extends State<NoteDeviceAuditApp> {
  final _surface = GlobalKey<NoteAuditPreviewSurfaceState>();
  final _errors = <String>[];
  String _status = 'Starting packaged offline audit…';
  void Function(FlutterErrorDetails)? _previousErrorHandler;
  bool Function(Object, StackTrace)? _previousPlatformHandler;
  HttpOverrides? _previousHttpOverrides;

  @override
  void initState() {
    super.initState();
    _previousHttpOverrides = HttpOverrides.current;
    HttpOverrides.global = _NoteAuditNoNetwork();
    _previousErrorHandler = FlutterError.onError;
    _previousPlatformHandler = ui.PlatformDispatcher.instance.onError;
    FlutterError.onError = (details) {
      _errors.add(details.exceptionAsString());
      // Keep actual framework failures visible in the native diagnostic log.
      FlutterError.presentError(details);
    };
    ui.PlatformDispatcher.instance.onError = (error, stack) {
      _errors.add('$error\n$stack');
      return true;
    };
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  Future<void> _run() async {
    try {
      final journal = await NoteAuditJournal.create();
      final driver = NoteAuditWidgetDriver(
        surface: _surface,
        errors: () => List.of(_errors),
      );
      final runner = NoteDeviceAuditRunner(
        render: (item) async {
          _errors.clear();
          if (mounted) setState(() => _status = '${item.kind}: ${item.id}');
          return driver.render(item);
        },
        checkpoint: journal.checkpoint,
      );
      final report = await runner.run();
      if (!mounted) return;
      setState(
        () => _status =
            '${report['accepted'] == true ? 'OHOS ACCEPTED' : 'AUDIT NOT ACCEPTED'} '
            '${report['passedCount']}/${report['expectedCount']}\n${report['reportPath']}',
      );
    } catch (error, stack) {
      // A failure before journal creation must still be machine-readable.
      for (final line in noteAuditLogChunks('startup-failure', 'report', {
        'schemaVersion': 1,
        'complete': false,
        'accepted': false,
        'identity': noteAuditRuntimeIdentity(),
        'expectedIds': noteAuditExpectedIds.toList(),
        'expectedCount': noteAuditExpectedIds.length,
        'fatal': '$error\n$stack',
      })) {
        debugPrintSynchronously(line);
      }
      if (mounted) setState(() => _status = 'AUDIT STARTUP FAILED: $error');
    }
  }

  @override
  void dispose() {
    FlutterError.onError = _previousErrorHandler;
    ui.PlatformDispatcher.instance.onError = _previousPlatformHandler;
    HttpOverrides.global = _previousHttpOverrides;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      appBar: AppBar(title: const Text('QFLINote offline device audit')),
      body: Column(
        children: [
          Padding(padding: const EdgeInsets.all(8), child: Text(_status)),
          Expanded(child: NoteAuditPreviewSurface(key: _surface)),
        ],
      ),
    ),
  );
}

class _NoteAuditNoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw StateError('The offline device audit forbids network clients.');
}
