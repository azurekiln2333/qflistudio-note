/// 内置「Markdown 语法速查」：新用户的上手文档，也覆盖了预览支持的全部语法。
const String markdownCheatSheet = r'''---
title: Markdown 语法速查
tags: 帮助
---

# Markdown 语法速查

[TOC]

## 文字样式

**加粗**、*斜体*、~~删除线~~、==高亮==、`行内代码`，以及 <kbd>Ctrl</kbd>+<kbd>B</kbd> 这样的 HTML 标签。

一行结尾加两个空格或反斜杠\
可以强制换行。

## 标题

用 1 到 6 个 `#` 开头，大纲面板会自动列出所有标题，点一下即可跳转。

## 列表

- 无序列表用 `-`、`*` 或 `+`
  - 按 Tab 缩进成子项，Shift+Tab 取消缩进
- 在列表项末尾回车会自动续写，空项回车结束列表

1. 有序列表
2. 序号自动递增

- [x] 任务列表：在预览里直接勾选
- [ ] 勾选结果会写回源码

## 引用与提示块

> 普通引用
>> 可以嵌套

> [!TIP]
> GitHub 风格的提示块，支持 NOTE / TIP / IMPORTANT / WARNING / CAUTION。

## 代码

```dart
void main() {
  print('代码块支持 30 多种语言高亮，右上角一键复制');
}
```

## 表格

| 功能 | 快捷键 | 说明 |
| :--- | :---: | ---: |
| 加粗 | Ctrl+B | 再按一次取消 |
| 插入表格 | Ctrl+Shift+T | 光标在表格里时「对齐表格」可自动排版 |

## 链接与图片

[外部链接](https://commonmark.org)、[跳到「表格」](#表格)、自动链接 https://github.github.com/gfm/

双链：[[另一篇笔记]] 会打开同目录下的 `另一篇笔记.md`。

![示例图片](data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=)

## 数学公式

行内公式 $E = mc^2$，块级公式：

$$
\sum_{i=1}^{n} i = \frac{n(n+1)}{2}
$$

## 脚注

Markdown 由 John Gruber 发明[^1]。

[^1]: 2004 年发布，后来有了 CommonMark 与 GFM 规范。

## 分隔线

---

## 常用快捷键

| 操作 | 快捷键 |
| --- | --- |
| 保存 / 另存为 | Ctrl+S / Ctrl+Shift+S |
| 查找 / 替换 | Ctrl+F / Ctrl+H |
| 标题 1-6 / 正文 | Ctrl+1…6 / Ctrl+0 |
| 链接 / 图片 | Ctrl+K / Ctrl+Shift+I |
| 代码块 / 行内代码 | Ctrl+Shift+K / Ctrl+` |
| 切换预览 | Ctrl+/ |
| 行上移 / 下移 | Alt+↑ / Alt+↓ |
| 复制当前行 | Ctrl+Shift+D |
''';

/// 新建笔记的初始内容。
const String newNoteTemplate = '# 未命名笔记\n\n';
