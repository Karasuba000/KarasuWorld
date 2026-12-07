# 素材与第三方组件说明

本文件用于区分《乌羽世界》仓库中不同来源的素材。  
**代码与原创内容的授权见 [LICENSE](LICENSE)；本文件不构成对第三方素材的再授权。**

## 曲目

- 章节 2 / 3 与单曲精选集的曲目，`manifest.json` 中标注作者为 **暮夜小黑cat**。
- 第一章内置曲目（寒霜、Foolish Alpaca、If Everything Is False、氦闪）标注为 **素材库**。
- 上述音频仅用于本项目的玩法演示与开发，**版权归各自原作者 / 权利人所有**。
- 如果你是本仓库中某首曲目的权利人，认为当前使用方式超出了授权范围，请开 Issue 联系；确认后会尽快移除对应文件或补充授权信息。

## 音效

抽卡与 UI 音效中，以下文件为 **CC0 1.0 / 商用免署名**，来源与逐文件清单见：

[`assets/audio/gacha/CREDITS.md`](assets/audio/gacha/CREDITS.md)

包括：

- Creator Assets — Paper Tear Sound Effects（CC0）
- VideoEditingSFX — Swoosh / Whoosh 系列（CC0）
- Freesound — Qvantor、Magic Spell 等音效（CC0）

## 图像

- `assets/icon.png`、`assets/star.png`、`assets/boot_bg.jpg`、`assets/cover_heishan.jpg` 等来自本地素材库的曲绘 / 图标，按项目内记录用于界面与曲绘展示。
- 未标注来源的截图、UI 与程序绘制图形由本项目生成。
- 第三方曲绘的版权归原作者所有；本项目不声称拥有其版权。

## 引擎与运行库

- **Godot Engine 4.7.2** — MIT License  
  https://godotengine.org/license

## 提交素材前的检查

1. 不要提交 `export_presets.cfg`、`*.keystore`、`*.jks` 或任何签名密码。
2. 新增曲目 / 音效 / 曲绘时，在 `manifest.json` 或本文件中写清作者与许可。
3. 无法确认再分发许可的素材，不要放进公开仓库；可以放到 Release 或本地曲库，由玩家自行导入。
