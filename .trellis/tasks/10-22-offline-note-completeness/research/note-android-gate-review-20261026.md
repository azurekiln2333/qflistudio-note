# Android 離線橋驗證器原始碼審查（2026-10-26）

對象：`tool/verify_android_offline_bridge.ps1`、`tool/native/AndroidOfflineBridgeCheck.java`、
`android/.../MainActivity.kt`、`tool/native/android_stub/.../FlutterActivity.java`。
狀態：**source-review 有條件通過**。實際編譯／行為門禁**尚未執行**，本次不構成通過證據。

## 明確問題

1. **[中] ps1:20-23 annotation 未綁定到 embedding 宣告。** embedding POM 宣告
   `androidx.annotation:annotation:1.8.1`，但腳本取 `annotation-jvm` 依路徑排序最後一個 → 實測為 **1.9.1**。
   lifecycle（25-44）已改為由 POM 解析，annotation 仍是「取排序最後」。classpath 因此混用兩個來源，
   而 `classpathInputs`（87）與 result.json 卻呈現為同一組解析結果。
   修法：比照 25-44 由同一 POM 的 `androidx.annotation/annotation` 版本解析，或強制 `-AnnotationJar`。

2. **[中] ps1:16-18 FlutterJar 以「排序最後」選版。** 目前快取僅一個版本故無歧義，
   但版本一旦並存即靜默跟隨路徑排序，未綁定 app 實際解析版本。
   修法：由 `.flutter-plugins-dependencies` 或顯式 `-FlutterJar` 固定。

3. **[中] ps1:8,112,158 負例是選用項。** 預設執行寫出 `status=PASS` 且
   `negativeControlRejected=false`，即「恢復線上行為會被拒」在預設跑法下**未被證明**。
   修法：改為預設開啟，提供 `-SkipNegativeControl`；或令 PASS 需帶此開關。

4. **[低] ps1:69,162-165 快照目錄不回收。** 每次執行遺留 `build/note-android-offline/inputs-<guid>/`
   （jar、class 樹）。finally 只還原環境變數。修法：finally 內 `Remove-Item -Recurse $snapshot`。

5. **[低] ps1:125 負例正則耦合縮排。** `\n            \}` 寫死 12 空格。
   MainActivity.kt 一旦重排，門禁直接拋錯（是響亮失敗、非假通過），但需同步改正則才能再跑。

6. **[低] ps1:117-124,136 負例只覆蓋第一筆 url（null）。** 替換分支在
   `isNullOrEmpty()` 即以 `INVALID_URL` 返回，從未走到 `startActivity`。
   故它證明「先讀參數再拒絕」，未證明「攔住跳轉」。若回歸改成直接啟動 Activity，
   會死於 stub 例外，136 行的字串比對改拋「failed before the intended assertion」——
   失敗方向安全，但屬另一種失敗。修法：再加一筆非空 url 的負例變體。

## 已核實無誤

- **23 條正例算術正確**：9 url ×2 方法 + 1 非 Map ×2 + 1 unknown + 2 MIME = 23（Java:35-63）。
- **非 Map 毒化確實有區分力**：`MethodCall.argument` 對非 Map/JSONObject 拋
  `ClassCastException`（已核 `<flutter-ohos-sdk>\engine\...\MethodCall.java`）。
  若 handler 先讀參數，`invoke` 會拋 InvocationTargetException → 非零退出。Java:47 的註解
  未寫明例外型別，行為結論成立。
- **正／負例類路徑不互相遮蔽**：正例 `$classes,$compiled,$classpath`（108）；負例
  `$classes,$negativeJar,$classpath`（133）不含 `$compiled`，故 MainActivity 必來自 negative.jar。
- **hash 前後夾擊成立**：執行前 63-66、快照回驗 76-81、執行後 141-145 皆比對，
  可抓編譯期輸入漂移；任何拋錯時 result.json 停在 `PENDING`（14），不會偽造 PASS。
- **finally 安全**：163-164 還原 JAVA_HOME/JAVA_OPTS，在變數原本未設時 PowerShell 5.1 與 7 均不拋。
- **handler 確為生產碼**：反射取 `onPlatformCall`（Java:32），改名即 NoSuchMethodException。
  `Unsafe.allocateInstance` 跳過欄位初始化（`io`/`main` 為 null），但拒絕、unknown、mime 三條路徑不觸及。
- **shim 足以支撐執行**：`$classes` 置前（108）遮蔽真 embedding；MainActivity 覆寫的
  onCreate/onNewIntent/onActivityResult/onDestroy 均存在於 `android.app.Activity`。
- **身分一致**：manifest `android:name=".MainActivity"`、namespace/applicationId
  `com.azurekiln.qfli.note` 與 Kotlin `package` 相符（檔案路徑 com/example/... 不影響）。
  但 ps1:54 以路徑單檔編譯、不經 Gradle，故 manifest 合併、R、資源錯誤皆不在本門禁視野內。
- 工具鏈預設路徑全部存在（kotlinc.bat、jbr java/javac、android-36/android.jar）；
  lifecycle-common 由 POM 得 2.7.0，快取內確有 `lifecycle-common-2.7.0.jar`。

未執行：Kotlin/JDK 編譯、handler 執行、負例執行、裝置。主會話協調主機授權後方可取得門禁證據。
