<p align="center"><img src="docs/media/whiskymac-readme-social-preview.png" alt="WhiskyMac overview" width="900"></p>
<p align="center"><strong><big>WhiskyMac</big></strong></p>
<p align="center"><a href="https://www.buymeacoffee.com/funclinkrev"><img src="https://img.buymeacoffee.com/button-api/?text=Buy me a coffee&amp;emoji=&amp;slug=funclinkrev&amp;button_colour=FFDD00&amp;font_colour=000000&amp;font_family=Cookie&amp;outline_colour=000000&amp;coffee_colour=ffffff" height="40" alt="請我喝杯咖啡 / Buy me a coffee"></a></p>
<p align="center">WhiskyMac 是一款本地優先、適用於 macOS 15 及更新版本的剪貼簿管理工具。<br>可搜尋、篩選、釘選、拆分並重複使用複製過的文字、圖片、連結、檔案與顏色，內建隱私保護。</p>
<p align="center"><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> · <a href="README.it.md">Italiano</a></p>

<p align="center"><sub>WhiskyMac 是以 <a href="https://github.com/nathan-poncet/whisk">Whisk</a> 為基礎的獨立專案。</sub></p>

## 發布與支持

各版本的發行說明與下載請見 [GitHub Releases](https://github.com/LShayc1owN/WhiskyMac/releases)。應用程式隨附的授權文件可從 WhiskyMac 選單的「授權條款與聲明…」開啟。

<p align="center"><sub>其他支持方式</sub><br><a href="https://www.patreon.com/LShayc1owN/posts/support-zhi-chi-176282716">Patreon</a> · <a href="https://afdian.com/a/LShayc1owN">愛發電</a> · <a href="https://github.com/LShayc1owN/WhiskyMac-supporters">WhiskyMac 贊助者名單</a></p>

## 下載與入門

<p align="center"><a href="https://github.com/LShayc1owN/WhiskyMac/releases/latest"><strong>下載最新穩定版</strong></a></p>

1. 從發行頁面的 **Assets** 下載應用程式 ZIP 或 DMG。解壓縮 ZIP 或開啟 DMG，再將 `WhiskyMac.app` 拖到「應用程式」資料夾。
2. 開啟 WhiskyMac，依照歡迎指南操作。如需授予剪貼簿權限，請在選單列的 WhiskyMac 圖示上按右鍵，選擇「允許取用剪貼板…」。
3. 在其他應用程式複製內容，接著按一下 WhiskyMac 的選單列圖示，或選擇「顯示歷史記錄」。也可在設定中啟用全域快速鍵。

## 穩定版功能（Release）

以下功能隨 [v0.1.18](https://github.com/LShayc1owN/WhiskyMac/releases/tag/v0.1.18) 發行，支援搭載 Apple 晶片或 Intel 處理器並執行 macOS 15 或更新版本的 Mac。

- **尋找剪貼簿內容。** 文字、格式化文字、程式碼、連結、圖片、檔案及顏色都儲存在本機。可搜尋內容或來源應用程式，支援模糊、包含、完整字詞、開頭及結尾比對。可依應用程式、類型、釘選、顏色標籤或 Handoff 篩選，並用 `type:path` 找出以文字複製的檔案路徑。
- **重複使用。** 支援預覽、編輯、拖放、複製、直接貼上、以純文字貼上及依序貼上。純文字相同的格式化版本可分組選擇，也可使用鍵盤及選用的 Vim 按鍵操作。
- **拆分內容。** 可依行、段落或分隔符號拆分文字，或擷取 HTTP(S) 連結。預覽後可新增卡片、取代原卡片，或儲存為群組。複製或貼上群組時，可選擇原文或指定部分。
- **整理歷史記錄。** 釘選項目可加入可搜尋的備註、七種顏色標籤並選擇一律遮蔽內容，也可在歷史面板或獨立視窗開啟。可依時間、內容類型或 Handoff 來源暫時隱藏較早的記錄。未釘選記錄可設定保留期限與容量，清除後可以復原。
- **掌控顯示內容。** 手動隱私模式會遮蔽卡片，可個別設定搜尋、篩選及指標附近的局部顯示，也能從卡片選單在原處顯示單張卡片。選用的分享偵測涵蓋支援的 Zoom／Teams 分享工具列。敏感應用程式的內容只暫存在記憶體中並按時到期，排除的應用程式會略過。
- **遮蔽可能是金鑰的內容。** 在本機辨識常見的 API 金鑰、權杖、Cookie 與雜湊格式。可個別設定卡片遮蔽和「金鑰」分類。遮蔽會控制卡片上顯示的內容。
- **配合系統外觀。** macOS 26 及更新版本的歷史記錄與設定控制項採用原生 Liquid Glass，macOS 15 使用霧面介面。歷史面板和設定可分別選擇淺色、深色或跟隨系統。
- **依喜好調整。** 可調整卡片尺寸、選單列圖示、卡片操作、快速鍵和選用的複製音效。設定頁可搜尋，也能依類別重設快速鍵並復原。介面支援繁體中文、簡體中文、英文、法文、德文、義大利文及日文。
- **應用程式圖示與風味主題。** 可分別選擇圖示與主題，並預覽淺色和深色外觀下的主題配色。
- **複製反應與介面配置。** 從歷史記錄複製時，面板關閉後才播放選用音效。macOS 15 改善篩選列捲動與鍵盤焦點定位。較大字級下的主題預覽、設定和隱私模式版面也有改善。

詳細行為與限制請參閱[專案範圍](docs/PROJECT.md)和[更新紀錄](CHANGELOG.md)。

## Beta 測試中

剪貼簿統計已接入 Beta 分支的原始碼，目前尚無公開的 Beta 安裝套件。 [查看 Beta 原始碼](https://github.com/LShayc1owN/WhiskyMac/tree/Beta)

- **剪貼簿統計。** 可自行開啟，依來源應用程式檢視複製次數與內容大小。彙整資料儲存在本機。
- **從選單列開啟統計。** 可設定一個滑鼠按鍵開啟選單，另一個按鍵開啟統計圖表。
- **VoiceOver。** 本機 Beta 正在驗證 macOS 15 與 26 上更清楚的篩選選取狀態朗讀，以及更多可用的卡片操作。

## 未來計畫

- **公開 Beta 安裝套件。** 將目前的 Beta（含統計功能與最新無障礙改進）打包為可下載的安裝套件。
- **macOS 15 / 26 介面獨立維護。** 兩代系統介面分開維護，讓修復更聚焦、迴歸更局部。
- **更完整的實機驗收。** 在受支援的 macOS 版本上持續擴大共享偵測、Handoff 與 VoiceOver 的人工驗收範圍。

## 隱私與資料

- Bundle ID 為 `dev.whisky.maclx`，歷史紀錄儲存在 `~/Library/Application Support/WhiskyMac`。上游 Whisk 的歷史紀錄不會自動匯入。舊版 `WhiskMay-Dev` 資料夾中的歷史記錄保留在原處。隔離測試可使用 `WHISKYMAC_DATA_DIR`。
- 全域快速鍵、連結預覽、分享偵測及啟動時檢查更新預設關閉。啟用連結預覽後，應用程式會向複製連結所指向的網站要求中繼資料。手動檢查和選用的啟動時檢查都使用設定中選取的更新管道，預設為穩定版。App Store 版本透過商店更新。
- 直接貼上及選用的分享偵測可能需要 macOS 權限。Handoff 來源僅為盡力提供的提示，無法確認具體裝置或應用程式。隱私模式無法收回已傳送至其他應用程式的內容。

更多細節請參閱[開發說明](docs/DEVELOPMENT.md)。

## 原始專案與授權

WhiskyMac 修改自 [Whisk v1.0.3](https://github.com/nathan-poncet/whisk/tree/1ebcee1e0735e957777c599017ee411d8046c7e7)，基礎提交為 `1ebcee1e0735e957777c599017ee411d8046c7e7`。[原始專案 Whisk](https://github.com/nathan-poncet/whisk) 由 Nathan Poncet 及貢獻者開發。WhiskyMac 是由 **LinShay（琳曦）**維護的獨立版本，並非 Whisk 官方發行版，也不代表原作者認可或背書。

軟體採用 **GPL-3.0-or-later**；另行授權的第三方素材依各自條款使用。請保留[授權條款](LICENSE)、[專案聲明](NOTICE)及[第三方聲明](THIRD_PARTY_NOTICES.md)。Whisk 原始部分 © 2026 Nathan Poncet 及貢獻者；WhiskyMac 新增部分 © 2026 LinShay（琳曦），以其擁有的權利為限。

[原專案的 App Store／TestFlight 附加許可](LICENSE-EXCEPTION-APP-STORE.md)依原文保留；LinShay 的[獨立附加許可](LICENSE-EXCEPTION-WHISKYMAC.md)僅涵蓋其有權授權的新增部分。散布二進位版本時，須提供與該版本對應的完整原始碼；依這些例外於 App Store／TestFlight 散布時，原始碼須持續公開可取得。Apple 審核、簽署及第三方素材權利另有要求。Neovim 標誌採用 CC BY 3.0；隨附的 Kenney UI Audio 與 Wyzowl SFX Kit 音效採用 CC0。詳見[授權查核說明](docs/LICENSING.md)。

## 更多資料

[專案範圍](docs/PROJECT.md) · [開發指南](docs/DEVELOPMENT.md) · [架構](docs/ARCHITECTURE.md) · [更新紀錄](CHANGELOG.md) · [貢獻指南](CONTRIBUTING.md)
