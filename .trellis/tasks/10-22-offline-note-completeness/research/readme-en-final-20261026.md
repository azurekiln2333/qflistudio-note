# README 三语终审（英文终审）

审查范围：README.md / README.zh-TW.md / README.en.md（2026-10-26 01:12 版本）。只读，未改 README。

## PASS 项

- 机械检查：`python scripts/ste-lint-zh.py README.md README.zh-TW.md` → 硬违规 0，baseline 0，exit 0；加 `--max-chars 25` 仍为 0。
- 命令：8 条 shell 命令三语逐字相同（pub get、run、analyze、test、verify_note_content、native_bridges、verify_note_package、ste-lint-zh）。
- 事实：示例 220（49+28+23+30+23+29+18+20）、教程 4、课时 22（6+6+4+6）；`sdk: ^3.11.5` 等价 `>=3.11.5 <4.0.0`；`../qfli_studio_core` 与 `vendor/re_editor` 存在；7 个平台目录存在；根目录无 `LICENSE`；语言切换与 `tool/ohos/` 链接均可解析。
- 情态：三处「可能」全部保留（README.md:34-35、README.zh-TW.md:34-35）；英文 `may not include` / `may fail to resolve` 未被改成断言。
- 繁体字形：技术词均为繁体且内部统一（檔案／程式碼／執行環境／裝置／主機／套件／稽核／授權／剪貼簿／正規表示式／儲存格／匯出／遠端／阻擋／載入／模擬／介面／建置／簽章／身分／涵蓋／簽出），未检出简体专用字形。

## 问题（仅英文）

1. README.en.md:22 `the system's Open with options` 缺引号，`options` 含糊；建议 `the system's "Open with" options`。
2. README.en.md:23 `4 tutorials containing 22 lessons` 有歧义（合计 22 还是每篇 22）；中文为合计（教程包含 22 节课）。
3. README.en.md:9 `The core provides the project file explorer and saves named workspaces.` 动宾错配（provides…and saves…）；建议拆句。
4. README.en.md:29 `Local images and local Markdown links are available.` 缺主语被动，中文为「应用可加载本地图片」；建议补 actor。
5. README.en.md:74 `enumerates` 与中文「覆盖／涵蓋」力度不同；建议统一为 covers。

## 提示（非阻断）

6. README.zh-TW.md:9「儲存具名工作區」与「儲存庫」同根异义，觸及一词一义；可改「版本庫／倉庫」。
7. 文档给出的 lint 命令用默认 40 字上限，而正文声明指令 ≤25 字；实测按 25 仍 0 命中，但命令本身不强制该阈值。
