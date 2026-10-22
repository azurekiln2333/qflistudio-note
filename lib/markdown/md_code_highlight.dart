import 'package:flutter/material.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/csharp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/diff.dart';
import 'package:re_highlight/languages/dockerfile.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/ini.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/lua.dart';
import 'package:re_highlight/languages/makefile.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/objectivec.dart';
import 'package:re_highlight/languages/php.dart';
import 'package:re_highlight/languages/powershell.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/ruby.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/scala.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';
import 'package:re_highlight/styles/github.dart';

/// 预览里围栏代码块的语法高亮。
abstract final class CodeHighlighter {
  static const int _maxLength = 60000;

  static final Map<String, Mode> _languages = {
    'bash': langBash,
    'c': langC,
    'cpp': langCpp,
    'csharp': langCsharp,
    'css': langCss,
    'dart': langDart,
    'diff': langDiff,
    'dockerfile': langDockerfile,
    'go': langGo,
    'ini': langIni,
    'java': langJava,
    'javascript': langJavascript,
    'json': langJson,
    'kotlin': langKotlin,
    'lua': langLua,
    'makefile': langMakefile,
    'markdown': langMarkdown,
    'objectivec': langObjectivec,
    'php': langPhp,
    'powershell': langPowershell,
    'python': langPython,
    'ruby': langRuby,
    'rust': langRust,
    'scala': langScala,
    'sql': langSql,
    'swift': langSwift,
    'typescript': langTypescript,
    'xml': langXml,
    'yaml': langYaml,
  };

  static const Map<String, String> _aliases = {
    'sh': 'bash',
    'shell': 'bash',
    'zsh': 'bash',
    'console': 'bash',
    'h': 'c',
    'c++': 'cpp',
    'cc': 'cpp',
    'hpp': 'cpp',
    'cs': 'csharp',
    'c#': 'csharp',
    'scss': 'css',
    'less': 'css',
    'patch': 'diff',
    'docker': 'dockerfile',
    'golang': 'go',
    'toml': 'ini',
    'properties': 'ini',
    'js': 'javascript',
    'jsx': 'javascript',
    'mjs': 'javascript',
    'node': 'javascript',
    'jsonc': 'json',
    'json5': 'json',
    'kt': 'kotlin',
    'kts': 'kotlin',
    'make': 'makefile',
    'md': 'markdown',
    'objc': 'objectivec',
    'ps1': 'powershell',
    'ps': 'powershell',
    'py': 'python',
    'py3': 'python',
    'rb': 'ruby',
    'rs': 'rust',
    'ts': 'typescript',
    'tsx': 'typescript',
    'html': 'xml',
    'htm': 'xml',
    'svg': 'xml',
    'vue': 'xml',
    'yml': 'yaml',
    'arkts': 'typescript',
    'ets': 'typescript',
  };

  static Highlight? _highlight;

  static Highlight get _engine {
    final existing = _highlight;
    if (existing != null) return existing;
    final engine = Highlight()..registerLanguages(_languages);
    return _highlight = engine;
  }

  /// 规范化语言名；不认识的返回 null（按纯文本显示）。
  static String? resolve(String? language) {
    if (language == null) return null;
    final key = language.trim().toLowerCase();
    if (key.isEmpty) return null;
    final name = _aliases[key] ?? key;
    return _languages.containsKey(name) ? name : null;
  }

  static TextSpan span(String code, String? language, TextStyle base, Brightness brightness) {
    final name = resolve(language);
    if (name == null || code.length > _maxLength) return TextSpan(text: code, style: base);
    try {
      final result = _engine.highlight(code: code, language: name);
      final renderer = TextSpanRenderer(
        base,
        brightness == Brightness.dark ? atomOneDarkTheme : githubTheme,
      );
      result.render(renderer);
      return renderer.span ?? TextSpan(text: code, style: base);
    } catch (_) {
      return TextSpan(text: code, style: base);
    }
  }
}
