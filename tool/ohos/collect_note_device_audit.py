"""Freeze Note's independent inventory and validate a complete OHOS audit log.

This tool never installs, launches or queries a device. A missing/partial log is
retained as evidence with accepted=false; it is never converted into a pass.
"""

from __future__ import annotations

import argparse
import ast
import base64
from collections import Counter
import hashlib
import json
import math
from pathlib import Path
import re
import shutil
import subprocess
import sys
from urllib.parse import urljoin, urlsplit
from urllib.request import url2pathname


PREFIX = "QFLI_NOTE_AUDIT "
ROOT = Path(__file__).resolve().parents[2]
BASELINE_IDS = ["baseline-markdownCheatSheet", "baseline-newNoteTemplate"]
COUNTS = {"baseline": 2, "example": 220, "lesson": 22}
IDENTITY_KEYS = ("buildRevision", "coreRevision", "flutterVersion", "engineRevision", "manifestSha256")
IDENTITY_PLACEHOLDERS = {"unspecified", "unknown", "unset", "placeholder", "null", "none"}
BUILD_CONFIG_INPUTS = (".dart_tool/package_config.json", "ohos/local.properties")
COMMON_CHECKS = (
    "authored-oracle", "real-frames", "runtime-errors", "no-network-image",
    "offline-export", "task-states", "table-shape", "png-codec-and-widget",
)
BASELINE_ORACLES = [
    {
        "expectedHtml": ['<h1 id="markdown-语法速查">Markdown 语法速查</h1>', '<nav class="toc">', '<strong>加粗</strong>', '<em>斜体</em>', '<del>删除线</del>', '<mark>高亮</mark>', '<code>行内代码</code>', 'type="checkbox" disabled', 'checked="true"', '<pre><code class="language-dart">void main() {', '<h2 id="表格">表格</h2>', '<section class="footnotes">', '已阻止远程资源'],
        "expectedText": ['Markdown 语法速查', '目录', '加粗', '斜体', '删除线', '高亮', '行内代码', 'Ctrl', 'B', '任务列表：在预览里直接勾选', '勾选结果会写回源码', '普通引用', '可以嵌套', 'GitHub 风格的提示块', 'Ctrl+Shift+T', '已阻止远程资源', 'E = mc²', '∑ᵢ₌₁ⁿ i = (n(n+1))/(2)', '2004 年发布，后来有了 CommonMark 与 GFM 规范。', 'Ctrl+Shift+D'],
        "forbiddenHtml": ['<img src="https://', '<script'],
        "expectedHeadingLevels": [1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2],
        "expectedTaskStates": [True, False], "expectedTables": [[2, 2], [3, 3], [9, 2]],
        "expectedStyles": {"加粗": "bold", "斜体": "italic", "删除线": "strikethrough", "高亮": "highlight", "行内代码": "code"},
        "minimumCodeColors": 2, "expectedHighlightTokens": ["void"],
    },
    {"expectedHtml": ['<h1 id="未命名笔记">未命名笔记</h1>'], "expectedText": ["未命名笔记"], "expectedHeadingLevels": [1], "expectedTaskStates": [], "expectedTables": [], "expectedStyles": {"未命名笔记": "bold"}},
]


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def concrete_identity(value) -> bool:
    return isinstance(value, str) and bool(value.strip()) and value.strip().lower() not in IDENTITY_PLACEHOLDERS


def read_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def write_json(path: Path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def _property_unescape(value: str) -> str:
    result, index = [], 0
    while index < len(value):
        character = value[index]
        index += 1
        if character != "\\":
            result.append(character)
            continue
        if index == len(value):
            raise ValueError("Incomplete local.properties escape")
        character = value[index]
        index += 1
        if character == "u":
            digits = value[index:index + 4]
            if len(digits) != 4 or re.fullmatch(r"[a-fA-F0-9]{4}", digits) is None:
                raise ValueError("Invalid local.properties Unicode escape")
            result.append(chr(int(digits, 16)))
            index += 4
        else:
            result.append({"t": "\t", "n": "\n", "r": "\r", "f": "\f"}.get(character, character))
    return "".join(result)


def _local_properties(text: str) -> dict[str, str]:
    """Read Java-style escaped local paths without emitting property values."""
    properties, pending = {}, ""
    for physical in text.splitlines():
        line = pending + (physical.lstrip(" \t\f") if pending else physical)
        trailing = len(line) - len(line.rstrip("\\"))
        if trailing % 2:
            pending = line[:-1]
            continue
        pending = ""
        line = line.lstrip(" \t\f")
        if not line or line[0] in "#!":
            continue
        boundary, escaped = len(line), False
        for index, character in enumerate(line):
            if not escaped and character in "=: \t\f":
                boundary = index
                break
            escaped = not escaped if character == "\\" else False
        key = _property_unescape(line[:boundary])
        remainder = line[boundary:].lstrip(" \t\f")
        if remainder.startswith(("=", ":")):
            remainder = remainder[1:].lstrip(" \t\f")
        if key in properties:
            raise ValueError("Duplicate local.properties key")
        properties[key] = _property_unescape(remainder)
    if pending:
        raise ValueError("Incomplete local.properties continuation")
    return properties


def _package_root_uri(config: Path, value) -> Path:
    if not isinstance(value, str) or not value:
        raise ValueError("Missing package root URI")
    uri = urlsplit(urljoin(config.as_uri(), value))
    if uri.scheme != "file" or uri.netloc not in ("", "localhost") or uri.query or uri.fragment:
        raise ValueError("Package root must be a local file URI")
    return Path(url2pathname(uri.path)).resolve(strict=True)


def build_environment(root: Path, flutter_sdk: Path | None = None) -> dict:
    """Bind Hvigor's compiler and Dart's actual package roots to snapshots."""
    root = root.resolve(strict=True)
    config = root / BUILD_CONFIG_INPUTS[0]
    properties_path = root / BUILD_CONFIG_INPUTS[1]
    config_bytes, properties_bytes = config.read_bytes(), properties_path.read_bytes()
    document = json.loads(config_bytes.decode("utf-8-sig"))
    properties = _local_properties(properties_bytes.decode("utf-8-sig"))
    configured_sdk = properties.get("flutter.sdk", "")
    if not configured_sdk or not Path(configured_sdk).is_absolute():
        raise ValueError("local.properties flutter.sdk must be an absolute local directory")
    sdk = Path(configured_sdk).resolve(strict=True)
    if not sdk.is_dir() or (flutter_sdk is not None and sdk != flutter_sdk.resolve(strict=True)):
        raise ValueError("Hvigor flutter.sdk differs from requested Flutter SDK")
    if "flutterRoot" in document and _package_root_uri(config, document["flutterRoot"]) != sdk:
        raise ValueError("package_config flutterRoot differs from Hvigor Flutter SDK")
    packages = document.get("packages")
    if not isinstance(packages, list):
        raise ValueError("package_config packages are missing")
    expected = {"qfli_note": root, "qfli_studio_core": root.parent / "qfli_studio_core",
                "re_editor": root.parent / "qfli_studio_core/vendor/re_editor", "flutter": sdk / "packages/flutter"}
    resolved = {}
    for name, expected_root in expected.items():
        matches = [item for item in packages if isinstance(item, dict) and item.get("name") == name]
        if len(matches) != 1 or matches[0].get("packageUri") != "lib/":
            raise ValueError(f"Missing/duplicate or redirected package: {name}")
        actual = _package_root_uri(config, matches[0].get("rootUri"))
        if not actual.is_dir() or actual != expected_root.resolve(strict=True):
            raise ValueError(f"Package root differs from audited source tree: {name}")
        resolved[name] = actual.as_posix()
    return {"schemaVersion": 1, "inputHashes": dict(zip(BUILD_CONFIG_INPUTS, map(digest, (config_bytes, properties_bytes)))),
            "packageRoots": resolved, "flutterSdk": sdk.as_posix()}


def authored_groups(text: str, name: str) -> dict[str, list[str]]:
    match = re.search(r"\b" + re.escape(name) + r"\s*=\s*\{(.*?)\n\};", text, re.S)
    if not match:
        raise ValueError(f"Independent authored manifest missing: {name}")
    groups = {}
    for group in re.finditer(r"'([^']+)'\s*:\s*\{([^{}]*)\}", match[1]):
        ids = re.findall(r"'([^']+)'", group[2])
        if group[1] in groups or len(ids) != len(set(ids)):
            raise ValueError("Duplicate authored manifest group/ID")
        groups[group[1]] = ids
    if not groups:
        raise ValueError("Empty authored manifest")
    return groups


def authored_string_lists(text: str, name: str) -> dict[str, list[str]]:
    match = re.search(r"\b" + re.escape(name) + r"\s*=[^{;]*(\{.*?\n\});", text, re.S)
    if not match:
        raise ValueError(f"Missing authored audit oracle: {name}")
    value = ast.literal_eval(match[1])
    if not isinstance(value, dict) or any(not isinstance(key, str) or not isinstance(items, list) or not items or any(not isinstance(item, str) or not item for item in items) for key, items in value.items()):
        raise ValueError(f"Unsupported authored audit oracle: {name}")
    return value


def baseline_sources(text: str) -> list[dict]:
    # Deliberately constrained Dart literal reader. Syntax changes fail closed;
    # the collector never imports the runner's own inventory or report.
    raw = re.search(r"const String markdownCheatSheet = r'''(.*?)''';", text, re.S)
    template = re.search(r"const String newNoteTemplate = '([^'\r\n]*)';", text)
    if not raw or not template:
        raise ValueError("Baseline literals changed; review independent collector")
    decoded = template[1].replace("\\n", "\n")
    if "\\" in decoded:
        raise ValueError("Unsupported baseline escape")
    return [
        {"id": BASELINE_IDS[0], "kind": "baseline", "origin": "lib/workspace/cheat_sheet.dart#markdownCheatSheet", "source": raw[1]},
        {"id": BASELINE_IDS[1], "kind": "baseline", "origin": "lib/workspace/cheat_sheet.dart#newNoteTemplate", "source": decoded},
    ]


def source_snapshot(root: Path) -> dict[str, str]:
    files = set((root / "lib").rglob("*.dart"))
    files.update((root / "assets/content").glob("*.json"))
    files.update((root / "ohos/entry/src/main").rglob("*.ets"))
    files.update((root / "ohos/entry/src/main").rglob("*.json*"))
    files.update(root / name for name in ("tool/note_device_audit_main.dart", "pubspec.yaml", "pubspec.lock", "ohos/AppScope/app.json5", *BUILD_CONFIG_INPUTS))
    return {p.relative_to(root).as_posix(): digest(p.read_bytes()) for p in sorted(files) if p.is_file()}


def core_snapshot(root: Path) -> dict:
    core = root.parent / "qfli_studio_core"
    revision = subprocess.run(["git", "-C", str(core), "rev-parse", "HEAD"], check=True, capture_output=True, text=True).stdout.strip()
    files = set((core / "lib").rglob("*.dart"))
    files.update((core / "vendor/re_editor/lib").rglob("*.dart"))
    files.update(p for p in (core / "assets").rglob("*") if p.is_file())
    files.update(core / name for name in ("pubspec.yaml", "pubspec.lock", "vendor/re_editor/pubspec.yaml"))
    return {"revision": revision, "files": {p.relative_to(core).as_posix(): digest(p.read_bytes()) for p in sorted(files) if p.is_file()}}


def literal_fences(source: str) -> list[str]:
    """Read source slices only, independently of production Markdown parsing."""
    payloads, body = [], []
    marker, width, indentation = None, 0, 0
    for line in source.replace("\r\n", "\n").split("\n"):
        if marker is None:
            opening = re.match(r"^( {0,3})(`{3,}|~{3,})(.*)$", line)
            if opening:
                marker, width, indentation = opening[2][0], len(opening[2]), len(opening[1])
                body = []
        elif len(line.strip()) >= width and set(line.strip()) == {marker}:
            payloads.append("\n".join(body).rstrip())
            marker = None
        else:
            remove = min(len(line) - len(line.lstrip(" ")), indentation)
            body.append(line[remove:])
    if marker is not None:
        payloads.append("\n".join(body).rstrip())
    return payloads


def create_manifest(root: Path) -> dict:
    pins = (root / "lib/content/note_content_manifest.dart").read_text(encoding="utf-8")
    example_groups = authored_groups(pins, "noteAuthoredExampleIdsByFile")
    lesson_groups = authored_groups(pins, "noteAuthoredLessonIdsByTutorial")
    cases = baseline_sources((root / "lib/workspace/cheat_sheet.dart").read_text(encoding="utf-8"))
    for case, oracle in zip(cases, BASELINE_ORACLES):
        case.update(oracle)
    harness = (root / "lib/audit/note_device_audit.dart").read_text(encoding="utf-8")
    lesson_text = authored_string_lists(harness, "noteAuditLessonText")
    highlight_tokens = authored_string_lists(harness, "noteAuditHighlightTokens")
    for filename, expected in example_groups.items():
        document = read_json(root / "assets/content" / filename)
        entries = document["entries"]
        actual = [item["id"] for item in entries]
        if len(actual) != len(set(actual)) or set(actual) != set(expected):
            raise ValueError(f"Independent example IDs differ: {filename}")
        for index, item in enumerate(entries):
            cases.append({"id": item["id"], "kind": "example", "origin": f"assets/content/{filename}#{index}", "source": item["code"], "expectedHtml": item.get("expectedHtml", []), "forbiddenHtml": item.get("forbiddenHtml", []), "expectedText": item.get("expectedText", []), **({"exactHtml": item["expectedExactHtml"]} if "expectedExactHtml" in item else {})})
            case = cases[-1]
            case["expectedHighlightTokens"] = highlight_tokens.get(item["id"], [])
            if "expectedOutline" in item:
                case["expectedHeadingLevels"] = [heading["level"] for heading in item["expectedOutline"]]
            if "expectedTaskCount" in item:
                case["expectedTaskCount"] = item["expectedTaskCount"]
            if "fenceLanguage" in item:
                case["fenceLanguage"] = item["fenceLanguage"]
                case["expectedFenceLanguage"] = item.get("expectedFenceLanguage")
            if item["id"] == "doc-readme":
                case["highlightProbeSource"] = '```bash\necho "offline"\n```'
    tutorials = read_json(root / "assets/content/note_tutorials.json")["entries"]
    if len(tutorials) != len(lesson_groups) or {t["id"] for t in tutorials} != set(lesson_groups):
        raise ValueError("Independent tutorial IDs differ")
    for tutorial in tutorials:
        actual = [lesson["id"] for lesson in tutorial["lessons"]]
        if len(actual) != len(set(actual)) or set(actual) != set(lesson_groups[tutorial["id"]]):
            raise ValueError(f"Independent lesson IDs differ: {tutorial['id']}")
        for item in tutorial["lessons"]:
            cases.append({"id": item["id"], "kind": "lesson", "origin": f"assets/content/note_tutorials.json#{item['id']}", "source": item["code"], "expectedHtml": item.get("expectedHtml", []), "forbiddenHtml": item.get("forbiddenHtml", []), "expectedText": lesson_text[item["id"]]})
    if len({item["id"] for item in cases}) != 244 or Counter(item["kind"] for item in cases) != COUNTS:
        raise ValueError("Frozen 2+220+22 denominator changed; review required")
    for item in cases:
        item["sourceSha256"] = digest(item["source"].encode("utf-8"))
        item["literalFencePayloads"] = literal_fences(item["source"])
        # Pinned specimens contain no joined emoji in code. Every non-whitespace
        # source scalar therefore needs at least one painted grapheme box.
        item["minimumCodeGlyphs"] = sum(len(re.sub(r"\s", "", payload)) for payload in item["literalFencePayloads"])
    return {"schemaVersion": 1, "expectedCount": 244, "counts": COUNTS, "baselineIds": BASELINE_IDS, "cases": cases, "buildEnvironment": build_environment(root), "sourceFiles": source_snapshot(root), "dependencies": {"qfli_studio_core": core_snapshot(root)}}


def assemble_log(text: str, run_id: str) -> tuple[dict, list[str]]:
    errors = []
    chunks = {}
    starts = []
    for line_number, line in enumerate(text.splitlines(), 1):
        if PREFIX not in line:
            continue
        try:
            event = json.loads(line.split(PREFIX, 1)[1])
            if not isinstance(event, dict) or event.get("runId") != run_id:
                raise ValueError("foreign or stale audit run")
            if event.get("event") == "start":
                starts.append(event)
                continue
            if event.get("event") != "chunk" or event.get("encoding") != "base64-utf8":
                raise ValueError("unknown event/encoding")
            record, index, total, data = (event.get(k) for k in ("record", "index", "total", "data"))
            if not isinstance(record, str) or (record != "report" and not record.startswith("item:")):
                raise ValueError("invalid record")
            if type(index) is not int or type(total) is not int or not 0 <= index < total <= 50000:
                raise ValueError("invalid chunk index/total")
            if not isinstance(data, str) or not 0 < len(data) <= 1536 or not re.fullmatch(r"[A-Za-z0-9+/]*={0,2}", data):
                raise ValueError("invalid chunk payload")
            entry = chunks.setdefault(record, {"total": total, "parts": {}})
            if entry["total"] != total:
                raise ValueError("conflicting chunk total")
            if index in entry["parts"] and entry["parts"][index] != data:
                raise ValueError("conflicting duplicate chunk")
            entry["parts"][index] = data
        except (ValueError, TypeError, KeyError) as error:
            errors.append(f"Log line {line_number}: {error}")
    if len(starts) != 1:
        errors.append(f"Expected exactly one start record, found {len(starts)}")
    records = {}
    for name, entry in chunks.items():
        if len(entry["parts"]) != entry["total"]:
            errors.append(f"Missing chunks: {name} ({len(entry['parts'])}/{entry['total']})")
            continue
        try:
            data = base64.b64decode("".join(entry["parts"][i] for i in range(entry["total"])), validate=True)
            records[name] = json.loads(data.decode("utf-8"))
        except (ValueError, UnicodeError) as error:
            errors.append(f"Malformed reconstructed {name}: {error}")
    return {"start": starts[0] if starts else None, "records": records}, errors


def case_evidence_errors(item: dict, source: dict) -> list[str]:
    """Cross-check recorded assertions against authored oracles and observations."""
    errors = []
    checks = item.get("checks")
    if not isinstance(checks, list) or not checks or any(not isinstance(c, dict) or c.get("passed") is not True or not isinstance(c.get("name"), str) or not isinstance(c.get("detail"), str) for c in checks):
        return ["checks missing, failed or malformed"]
    names = Counter(c["name"] for c in checks)
    details = Counter((c["name"], c["detail"]) for c in checks)
    minimum = {key: 1 for key in COMMON_CHECKS}
    for field, check in (("expectedHtml", "expected-html"), ("forbiddenHtml", "forbidden-html"), ("expectedText", "visible-text")):
        minimum[check] = len(source.get(field, []))
        for detail, count in Counter(source.get(field, [])).items():
            if details[check, detail] != count:
                errors.append(f"missing/different authored {check} oracle: {detail!r}")
    if "exactHtml" in source:
        minimum["exact-html"] = 1
        if details["exact-html", source["exactHtml"]] != 1:
            errors.append("exact HTML oracle missing/different")
    if source["kind"] == "lesson":
        minimum["lesson-visible-oracle"] = 1
    if "expectedHeadingLevels" in source:
        minimum["heading-levels"] = 1
    if "expectedTaskCount" in source:
        minimum["authored-task-count"] = 1
    for text, style in source.get("expectedStyles", {}).items():
        minimum["authored-widget-style"] = len(source["expectedStyles"])
        if details["authored-widget-style", f"{text}: {style}"] != 1:
            errors.append(f"missing authored style assertion: {text}")
    if source.get("minimumCodeColors"):
        minimum["syntax-highlight-colors"] = 1
    if "fenceLanguage" in source:
        minimum["fence-language-resolution"] = 1
        resolved = source.get("expectedFenceLanguage")
        detail = f"{source['fenceLanguage']} → {resolved if resolved is not None else 'null'}"
        if details["fence-language-resolution", detail] != 1:
            errors.append("missing/different authored fence language resolution")
    for token in source.get("expectedHighlightTokens", []):
        minimum["authored-syntax-token"] = len(source["expectedHighlightTokens"])
        if details["authored-syntax-token", f"{token} must have a syntax color beyond the plain-code base style"] != 1:
            errors.append(f"missing authored syntax assertion: {token}")
    anchors = [anchor for fragment in source.get("expectedHtml", []) for anchor in re.findall(r'<h[1-6] id="([^"]*)"', fragment)]
    for anchor, count in Counter(anchors).items():
        if details["heading-anchor", anchor] != count:
            errors.append(f"heading anchor assertion missing: {anchor}")
    literal_fence = bool(re.search(r"(?m)^ {0,3}(`{3,}|~{3,})", source["source"]))
    has_code = literal_fence or any("<pre>" in fragment for fragment in source.get("expectedHtml", []))
    if has_code:
        for key in ("full-code-fence", "code-block-count", "full-code-painted", "code-font"):
            minimum[key] = 1
    if literal_fence:
        minimum["source-fence-fidelity"] = 1
        for payload, count in Counter(source.get("literalFencePayloads", literal_fences(source["source"]))).items():
            if details["source-fence-fidelity", payload] != count:
                errors.append("full literal source-fence payload assertion missing/different")
            if details["full-code-fence", payload] < count:
                errors.append("full rendered code payload assertion missing/different")
    for key, count in minimum.items():
        if names[key] < count:
            errors.append(f"omitted {key} checks ({names[key]}/{count})")
    metrics = item.get("metrics")
    if not isinstance(metrics, dict):
        return errors + ["missing renderer metrics"]
    if type(metrics.get("frames")) is not int or metrics["frames"] < 2:
        errors.append("missing real renderer frames")
    offsets = metrics.get("visitedScrollOffsets")
    if not isinstance(offsets, list) or not offsets or any(type(offset) not in (int, float) or not math.isfinite(offset) for offset in offsets):
        errors.append("invalid renderer scroll offsets")
    if type(metrics.get("networkImages")) is not int or metrics["networkImages"] != 0:
        errors.append("invalid/offline-violating network image count")
    # The pinned corpus has inline data PNGs, not data URLs inside code samples.
    png_count = source["source"].count("data:image/png;")
    for key in ("memoryImages", "codecFramesDecoded", "rawImagesWithDecodedFrames"):
        if type(metrics.get(key)) is not int or metrics[key] != png_count:
            errors.append(f"{key} does not prove all {png_count} PNGs")
    code_keys = ("codeGlyphsExpected", "codeGlyphsPainted", "codeParagraphs", "monospacedCodeParagraphs")
    if any(type(metrics.get(key)) is not int or metrics[key] < 0 for key in code_keys):
        errors.append("missing/invalid code paint metrics")
    elif has_code and (metrics["codeGlyphsExpected"] <= 0 or metrics["codeParagraphs"] <= 0 or metrics["codeGlyphsPainted"] != metrics["codeGlyphsExpected"] or metrics["monospacedCodeParagraphs"] != metrics["codeParagraphs"]):
        errors.append("complete visible monospaced code not proven")
    elif has_code and metrics["codeGlyphsExpected"] < source.get("minimumCodeGlyphs", sum(len(re.sub(r"\s", "", code)) for code in literal_fences(source["source"]))):
        errors.append("code glyph denominator is smaller than literal source")
    elif has_code and metrics["codeParagraphs"] < len(source.get("literalFencePayloads", literal_fences(source["source"]))):
        errors.append("code block denominator is smaller than literal source")
    visible = metrics.get("visibleExpectedText")
    if not isinstance(visible, list) or any(not isinstance(text, str) for text in visible) or any(text not in visible for text in source.get("expectedText", [])):
        errors.append("authored text did not reach visible viewport")
    styles = metrics.get("styleEvidence")
    if not isinstance(styles, list) or any(not isinstance(run, dict) or not isinstance(run.get("text"), str) for run in styles):
        errors.append("missing/malformed style evidence")
        styles = []
    for text, style in source.get("expectedStyles", {}).items():
        if not any(text in run["text"] and run.get(style) is True for run in styles):
            errors.append(f"authored style not painted: {text}/{style}")
    code_styles = [run for run in styles if run.get("code") is True]
    for token in source.get("expectedHighlightTokens", []):
        if not any(token in run["text"] and type(run.get("color")) is int and run["color"] not in (0xff24292e, 0xffabb2bf) and 0 < run["color"] <= 0xffffffff and run["color"] >> 24 > 0 for run in code_styles):
            errors.append(f"authored syntax token has no painted syntax color: {token}")
    if source.get("minimumCodeColors") and len({run["color"] for run in code_styles if type(run.get("color")) is int}) < source["minimumCodeColors"]:
        errors.append("insufficient painted syntax colors")
    for field, metric in (("expectedHeadingLevels", "headingLevels"), ("expectedTaskStates", "taskStates"), ("expectedTables", "tables")):
        if field in source and metrics.get(metric) != source[field]:
            errors.append(f"authored {field} differs from widget evidence")
    # Python bools compare equal to integers. Enforce the Dart observation types
    # separately so [1, 0] cannot stand in for [true, false], or true for h1.
    for metric, scalar_type in (("headingLevels", int), ("taskStates", bool)):
        values = metrics.get(metric)
        if not isinstance(values, list) or any(type(value) is not scalar_type for value in values):
            errors.append(f"malformed renderer {metric}")
    tables = metrics.get("tables")
    if not isinstance(tables, list) or any(not isinstance(table, list) or len(table) != 2 or any(type(value) is not int or value <= 0 for value in table) for table in tables):
        errors.append("malformed renderer tables")
    if "expectedTaskCount" in source and (not isinstance(metrics.get("taskStates"), list) or len(metrics["taskStates"]) != source["expectedTaskCount"]):
        errors.append("authored task count differs from widget evidence")
    if "highlightProbeSource" in source:
        probe = metrics.get("syntaxProbe")
        if item.get("highlightProbeSource") != source["highlightProbeSource"] or not isinstance(probe, dict) or probe.get("source") != source["highlightProbeSource"] or probe.get("passed") is not True:
            errors.append("supplementary Bash source/proof missing")
        else:
            probe_case = {"kind": "syntax-probe", "source": source["highlightProbeSource"], "expectedText": ['echo "offline"'], "expectedHtml": ['<pre><code class="language-bash">echo &quot;offline&quot;'], "expectedHighlightTokens": ["echo"]}
            errors.extend("Bash probe: " + error for error in case_evidence_errors(probe, probe_case))
        if names["supplementary-syntax-probe"] != 1:
            errors.append("supplementary Bash assertion missing")
    return errors


def validate_report(assembled: dict, manifest: dict, identity: dict, run_id: str) -> list[str]:
    errors = []
    records = assembled["records"]
    report = records.get("report")
    if not isinstance(report, dict):
        return ["Missing final report; partial item records retained"]
    if report.get("schemaVersion") != 1 or report.get("runId") != run_id:
        errors.append("Report schema/run mismatch")
    for key in ("complete", "accepted", "baselinePassed"):
        if report.get(key) is not True:
            errors.append(f"Report {key} is not true")
    for key in ("inventoryIssues", "journalIssues"):
        if report.get(key) != []:
            errors.append(f"Report {key} missing or nonempty")
    for key, count in (("expectedCount", 244), ("baselineCount", 2), ("exampleCount", 220), ("lessonCount", 22), ("passedCount", 244), ("failedCount", 0)):
        if type(report.get(key)) is not int or report[key] != count:
            errors.append(f"Report {key} differs from {count}")
    runtime = report.get("identity")
    if not isinstance(runtime, dict):
        runtime = {}
    if runtime.get("operatingSystem") != "ohos" or runtime.get("targetPlatform") != "ohos":
        errors.append("Runtime is not actual OHOS")
    for key in IDENTITY_KEYS:
        if not concrete_identity(identity.get(key)) or runtime.get(key) != identity[key]:
            errors.append(f"Runtime/build identity mismatch: {key}")
    if runtime.get("contentLoader") != "NoteContentRepository(rootBundle)":
        errors.append("Runtime content did not use packaged rootBundle")
    start = assembled.get("start")
    if not isinstance(start, dict) or start.get("identity") != runtime or start.get("expectedCount") != 244:
        errors.append("Start/report identity mismatch")
    expected = {item["id"]: item for item in manifest["cases"]}
    for key in ("expectedIds", "executionOrder"):
        ids = report.get(key)
        if not isinstance(ids, list) or len(ids) != 244 or any(not isinstance(i, str) for i in ids) or set(ids) != set(expected) or len(set(ids)) != len(ids):
            errors.append(f"Report {key} omits/duplicates independent IDs")
    order = report.get("executionOrder", [])
    if not isinstance(order, list) or order[:2] != BASELINE_IDS:
        errors.append("Existing baselines did not execute first")
    items = report.get("items")
    if not isinstance(items, list):
        return errors + ["Report items is not a list"]
    ids = [item.get("id") for item in items if isinstance(item, dict)]
    if len(items) != 244 or len(ids) != 244 or any(not isinstance(i, str) for i in ids) or len(set(ids)) != 244 or set(ids) != set(expected):
        errors.append("Report item denominator differs from independent 244")
    for item in items:
        if not isinstance(item, dict) or not isinstance(item.get("id"), str) or item["id"] not in expected:
            errors.append("Unexpected/malformed report item")
            continue
        name = item["id"]
        source = expected[name]
        for key in ("kind", "origin", "source"):
            if item.get(key) != source[key]:
                errors.append(f"{name}: exact {key} differs from authored source")
        if records.get(f"item:{name}") != item:
            errors.append(f"{name}: independent item record missing/different")
        if item.get("status") != "passed" or item.get("failures") != []:
            errors.append(f"{name}: not passed or failures omitted/present")
        errors.extend(f"{name}: {error}" for error in case_evidence_errors(item, source))
    extras = set(records) - {"report", *(f"item:{key}" for key in expected)}
    if extras:
        errors.append(f"Unexpected records: {sorted(extras)}")
    return errors


def verify_binding(manifest_path: Path, manifest: dict, build: dict, hap: Path, root: Path) -> list[str]:
    errors = []
    identity = build.get("identity", {})
    if not isinstance(identity, dict) or identity.get("manifestSha256") != digest(manifest_path.read_bytes()):
        errors.append("Build manifest SHA256 mismatch")
    if build.get("target") != "tool/note_device_audit_main.dart" or build.get("bundleName") != "com.azurekiln.qfli.note.audit":
        errors.append("Build target/bundle mismatch")
    for key in ("signed", "signatureVerified", "metadataRestored", "productionSigningProfileUnchanged", "internetPermissionRemoved"):
        if build.get(key) is not True:
            errors.append(f"Build {key} is not verified")
    if identity.get("coreRevision") != manifest.get("dependencies", {}).get("qfli_studio_core", {}).get("revision"):
        errors.append("Core revision differs from frozen dependency snapshot")
    if not isinstance(manifest.get("buildEnvironment"), dict) or build.get("buildEnvironment") != manifest["buildEnvironment"]:
        errors.append("Build package/SDK environment differs from frozen manifest")
    artifact = build.get("signedArtifact")
    if not isinstance(artifact, dict) or artifact.get("sha256") != digest(hap.read_bytes()):
        errors.append("Signed HAP hash mismatch/missing")
    try:
        current = create_manifest(root)
        if manifest != current:
            errors.append("Authored inventory or source snapshot changed since build")
    except (ValueError, KeyError, TypeError, OSError) as error:
        errors.append(f"Current source verification failed: {error}")
    return errors


def inspection_binding_errors(inspection, build: dict, hap_sha256: str) -> list[str]:
    """Bind SDK-observed profile/ABI facts, not only caller-authored metadata."""
    if not isinstance(inspection, dict):
        return ["Independent SDK artifact inspection missing/mismatched"]
    signature = inspection.get("signature")
    artifact = inspection.get("artifact")
    if (inspection.get("status") != "PASS" or not isinstance(signature, dict)
            or signature.get("verified") is not True or signature.get("profileVerified") is not True
            or not isinstance(artifact, dict) or artifact.get("sha256") != hap_sha256
            or inspection.get("identity") != build.get("identity")
            or not isinstance(build.get("buildEnvironment"), dict)
            or inspection.get("buildEnvironment") != build["buildEnvironment"]):
        return ["Independent SDK artifact inspection missing/mismatched"]
    errors = []
    if (signature.get("deviceUdidSha256") != build.get("deviceUdidSha256")
            or signature.get("bundleName") != build.get("bundleName")
            or type(signature.get("deviceCount")) is not int or signature["deviceCount"] != 1
            or signature.get("type") != "debug" or signature.get("apl") != "normal"):
        errors.append("SDK-verified profile differs from recorded signing scope")
    architecture = build.get("architecture")
    expected_abi = {"ohos-x64": "x86_64", "ohos-arm64": "arm64-v8a"}.get(architecture)
    engines = inspection.get("flutterEngineAbis")
    if (inspection.get("requestedArchitecture") != architecture or expected_abi is None
            or not isinstance(engines, list) or expected_abi not in engines):
        errors.append("SDK-inspected architecture differs from built target")
    return errors


def collect_attempt(args) -> int:
    args.output.mkdir(parents=True, exist_ok=True)
    result = {"schemaVersion": 1, "accepted": False, "runId": args.run_id, "expectedCount": 244, "errors": ["Collection attempt started; validation has not completed"]}
    destination = args.output / "collection.json"
    # Invalidate any older pass before reading even the first fallible input.
    write_json(destination, result)
    try:
        return collect_validated(args)
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        result["errors"] = [f"Fatal collection input/validation failure: {error}"]
        write_json(destination, result)
        print(f"FAIL: {error}", file=sys.stderr)
        return 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    freeze = sub.add_parser("manifest", help="Freeze independent 244-item inventory before building")
    freeze.add_argument("--root", type=Path, default=ROOT)
    freeze.add_argument("--output", type=Path, required=True)
    environment = sub.add_parser("environment", help="Validate actual Dart package roots and Hvigor Flutter SDK")
    environment.add_argument("--root", type=Path, default=ROOT)
    environment.add_argument("--flutter-sdk", type=Path)
    environment.add_argument("--output", type=Path, required=True)
    collect = sub.add_parser("collect", help="Validate a complete captured log; retain partial/failing evidence")
    for name in ("log", "manifest", "build-record", "hap", "device-record", "inspection", "output"):
        collect.add_argument("--" + name, type=Path, required=True)
    collect.add_argument("--root", type=Path, default=ROOT)
    collect.add_argument("--run-id", required=True)
    args = parser.parse_args()
    if args.command == "manifest":
        write_json(args.output, create_manifest(args.root.resolve()))
        print(f"Frozen 244 items (2+220+22); SHA256 {digest(args.output.read_bytes())}")
        return 0
    if args.command == "environment":
        write_json(args.output, build_environment(args.root, args.flutter_sdk))
        print(f"PASS: local package roots and Hvigor SDK verified; {args.output}")
        return 0
    return collect_attempt(args)


def collect_validated(args) -> int:
    raw = args.log.read_bytes()
    raw_copy = args.output / "raw.log"
    if args.log.resolve() != raw_copy.resolve():
        shutil.copyfile(args.log, raw_copy)
    assembled, errors = assemble_log(raw.decode("utf-8-sig", errors="replace"), args.run_id)
    write_json(args.output / "reconstructed.json", assembled)
    manifest, build, device = read_json(args.manifest), read_json(args.build_record), read_json(args.device_record)
    errors.extend(verify_binding(args.manifest, manifest, build, args.hap, args.root.resolve()))
    errors.extend(validate_report(assembled, manifest, build.get("identity", {}), args.run_id))
    # Device metadata is captured by the exclusive-window operator, separately
    # from app-reported fields; never infer a platform from a friendly name.
    if not isinstance(device, dict) or device.get("platform") != "ohos" or not all(isinstance(device.get(k), str) and device[k] for k in ("target", "udidSha256", "osVersion", "abi", "capturedAt")):
        errors.append("Independent target metadata missing/incomplete")
    if isinstance(device, dict):
        if device.get("udidSha256") != build.get("deviceUdidSha256") or not re.fullmatch(r"[a-f0-9]{64}", device.get("udidSha256", "")):
            errors.append("Observed device differs from signed profile scope")
        if device.get("abi") != {"ohos-x64": "x86_64", "ohos-arm64": "arm64-v8a"}.get(build.get("architecture")):
            errors.append("Observed device ABI differs from built target")
        if device.get("installedHapSha256") != digest(args.hap.read_bytes()) or device.get("bundleName") != build.get("bundleName"):
            errors.append("Device install record does not bind this exact HAP/bundle")
    inspection = read_json(args.inspection)
    errors.extend(inspection_binding_errors(inspection, build, digest(args.hap.read_bytes())))
    result = {"schemaVersion": 1, "accepted": not errors, "runId": args.run_id, "expectedCount": 244, "rawLogSha256": digest(raw), "manifestSha256": digest(args.manifest.read_bytes()), "signedHapSha256": digest(args.hap.read_bytes()), "device": device, "errors": errors, "evidenceScope": "Complete captured run bound to authored sources, signed artifact and separately recorded device metadata"}
    write_json(args.output / "collection.json", result)
    print(f"{'PASS' if not errors else 'FAIL'}: {len(errors)} collection errors; evidence {args.output}")
    return 0 if not errors else 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
