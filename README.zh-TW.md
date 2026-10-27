# QFLINote

[简体中文](README.md) | **繁體中文** | [English](README.en.md)

## 專案簡介

QFLINote 是離線 Markdown 編輯器。Flutter 提供介面。純 Dart 解析器處理 Markdown。

本儲存庫依賴共用核心 `qfli_studio_core`。共用核心提供專案檔案樹。共用核心儲存具名工作區。

## 功能

- 文件編輯：建立筆記。開啟本機檔案。儲存編輯內容。重開最近檔案。
- 專案編輯：主編輯器整合預覽、大綱與快捷列。
- 鴻蒙啟動：原生進度列顯示本機資料載入進度。
- 編輯與預覽：編輯器替 Markdown 語法著色。預覽區同步顯示結果。
- 尋找與取代：尋找一般文字或正規表示式。取代相符的文字。
- 大綱與目錄：大綱列出標題。工具把目錄插入游標處。
- 文件統計：統計字數、行數與段落數。
- 表格對齊：依照 GFM 分隔列對齊儲存格。
- 診斷：檢查未儲存的 Markdown。原始碼標出診斷範圍。Problems 面板跳轉到診斷位置。
- 輸出：Output 面板記錄預覽動作。獨立文件最多保留 100 筆記錄。專案輸出最多保留 128 Ki UTF-16 單元。
- HTML 匯出：匯出包含行內樣式的 HTML。把 HTML 複製到剪貼簿。
- 系統關聯：Windows 與 Linux 提供「開啟方式」登記。
- Apple 檔案類型：iOS 與 macOS 宣告 Markdown 檔案類型。「開啟方式」尚未驗收。
- 內容庫：提供 220 個範例。提供 4 篇教學。教學共有 22 節課。

## 平台與限制

應用程式阻擋遠端圖片。應用程式阻擋遠端連結跳轉。HTML 匯出不依賴遠端腳本或樣式。

應用程式可載入本機圖片。應用程式可開啟本機 Markdown 連結。文件路徑決定相對資源的基準目錄。
URI 權限可能不涵蓋同級目錄。此時相對圖片或連結可能無法解析。

應用程式顯示圍欄程式碼。應用程式依語言替圍欄程式碼著色。應用程式不提供圍欄語言的執行環境。
數學公式與 Mermaid 保留為原始碼。

儲存庫包含 Android、iOS、Linux、macOS 目錄。
儲存庫也包含 OHOS、Web、Windows 目錄。
平台目錄不代表裝置驗收通過。OHOS 裝置驗收尚未完成。主機測試不取代裝置驗收。

## 開始使用

使用 Flutter SDK。
Dart 版本範圍：`>=3.11.5 <4.0.0`。
OHOS 目標需要支援 OHOS 的 Flutter 工具鏈。

在同級目錄簽出兩個儲存庫。

```text
checkout-parent/
  qfli_studio_core/
    vendor/re_editor/
  qfli_note/
```

`pubspec.yaml` 引用 `../qfli_studio_core`。
`dependency_overrides` 引用 `../qfli_studio_core/vendor/re_editor`。

在本儲存庫根目錄安裝依賴。

```bash
flutter pub get
```

執行應用程式。

```bash
flutter run
```

用 `-d <device-id>` 指定目標。

## 檢查

在本儲存庫根目錄執行主機檢查。

```bash
dart analyze lib test tool
flutter test --no-pub --concurrency 1
dart run tool/verify_note_content.dart
```

內容檢查涵蓋全部範例與每節課。缺項、重複或預期不符會導致檢查失敗。

原生橋接檢查需要 DevEco SDK 的 `ets-loader`。
`OHOS_ETS_LOADER` 指向該目錄。

```bash
node tool/verify_native_document_bridges.cjs
```

腳本載入真實 OHOS 橋接原始碼。腳本模擬平台介面。此檢查不證明裝置行為。

用以下指令檢查 ARM64 HAP。

```bash
python tool/verify_note_package.py <hap> --abi arm64-v8a --report <report.json>
```

用 `--abi x86_64` 檢查 x64 套件。套件檢查只證明資源與引擎 ABI。

[OHOS 稽核工具](tool/ohos/)提供建置、簽章與證據收集腳本。
建置腳本要求原始碼清單。腳本綁定 Flutter SDK 路徑。
腳本還綁定 Flutter 版本和引擎修訂號。
腳本尚未完整綁定 Node、JDK 和 OHPM。
簽章腳本要求有效簽章材料。
裝置驗收還要求已連接的目標裝置。稽核套件不取代正式應用程式驗收。

## 目錄

| 路徑 | 用途 |
| --- | --- |
| `lib/main.dart` | 產品入口 |
| `lib/document/` | 文件讀寫與外部開啟 |
| `lib/markdown/` | 解析、預覽、匯出、語法著色與資源策略 |
| `lib/workspace/` | 工作台、工具與 Problems 面板 |
| `lib/content/` | 內容模型、清單與檢查器 |
| `lib/analysis/` | 共用編輯器診斷配接器 |
| `lib/audit/` | 獨立的裝置稽核入口 |
| `assets/content/` | 範例與教學 JSON |
| `tool/` | 內容、原生橋接與套件檢查 |
| `tool/ohos/` | OHOS 稽核腳本 |
| `test/` | 主機測試 |
| `scripts/` | 中文文件檢查 |

## 貢獻與授權

採用 Conventional Commits。同步三份 README 的事實。保留他人的未提交修改。

修改中文後先執行機械檢查。

```bash
python scripts/ste-lint-zh.py README.md README.zh-TW.md
```

隨後人工檢查單句動作。人工檢查主動語態。人工檢查術語與句長。
指令最多 25 字。說明最多 40 字。保留「可能」「也許」等情態。
檢查工具對繁體詞形的覆蓋有限。

儲存庫未提供專案層級的 `LICENSE` 檔案。內容 JSON 條目標註 `CC-BY-4.0`。
內容授權不等於專案授權。
