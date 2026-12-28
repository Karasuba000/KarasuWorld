# 素材与第三方组件说明

本文件用于区分《乌羽世界》仓库中不同来源的素材。  
**代码与原创内容的授权见 [LICENSE](LICENSE)；本文件不构成对第三方素材的再授权。**

## 曲目

- 章节 2 / 3 与单曲精选集的曲目，`manifest.json` 中标注作者为 **暮夜小黑cat**；项目作者声明已取得这些曲目的使用与商用授权，正式发行前应以双方书面合同为准，后续新增曲目按同一授权口径处理。
- 第一章内置曲目（寒霜、Foolish Alpaca、If Everything Is False、氦闪、Black Wings）由项目作者 Karasuba 创作或整理，`manifest.json` 中标注为 **素材库 / SYSTEM**；如其中包含第三方采样，按采样原许可处理。
- 上述音频仅用于本项目的玩法演示与开发，**版权归各自作者 / 权利人所有**。
- 如果你是本仓库中某首曲目的权利人，认为当前使用方式超出了授权范围，请开 Issue 联系；确认后会尽快移除对应文件或补充授权信息。

## 音效

抽卡与 UI 音效中，以下文件为 **CC0 1.0 / 商用免署名**，来源与逐文件清单见：

[`assets/audio/gacha/CREDITS.md`](assets/audio/gacha/CREDITS.md)

包括：

- Creator Assets — Paper Tear Sound Effects（CC0）
- VideoEditingSFX — Swoosh / Whoosh 系列（CC0）
- Freesound — Qvantor、Magic Spell 等音效（CC0）

启动流程与打击反馈音效：

- `assets/sfx/boot/*.ogg`、`assets/sfx/hit_*.wav`、`assets/sfx/{electronic,metal,wood}/hit_*.wav`
  由项目作者制作或从本地素材库整理，按项目内记录用于启动、UI 与打击反馈；如含第三方采样，按采样原许可处理。
- `assets/sfx/boot/boot_user_start.ogg` 为项目自制启动音效。

## 图像

- 曲绘 `assets/cover_hanshuang.png`、`assets/cover_heishan.jpg`、`assets/cover_heishan.png`：**爆炒耀耀**。
- UI、图标与程序绘制图形 `assets/icon.png`、`assets/star.png`、`assets/boot_bg.jpg`、`assets/boot_splash.png`、`assets/hidden_triquetra.png`：由项目作者制作或整理。
- `assets/boot_splash.png` 中的 **Furrinist** 字标与版权标识：**©2026 Furrinist**，仅用于开场影像；如无书面授权，发布前应替换或移除。
- `assets/ui/afdian_qr.png`：爱发电官方二维码物料，仅用于赞助入口。
- 未标注来源的截图与程序绘制图形由本项目生成。
- 第三方曲绘的版权归原作者所有；本项目不声称拥有其版权。

### 探索地图 · 稻荷神社（2026-12-24 重制）

- 场景物件：`assets/east_shrine_free/` 选收 **EAST — Free Sample**（作者 **mmorwynn**，<https://mmorwynn.itch.io/east-free-sample>）的 large 尺寸子集（shrines / gardens / houses / bamboo）。许可：可用于任何项目（含商用），无需署名，但不得把素材文件本身作为素材包转售或再分发；原文见 [`assets/east_shrine_free/README.txt`](assets/east_shrine_free/README.txt)。页面披露其素材由程序化生成器绘制（AI 辅助写代码，不是 AI 图像模型绘制）。
- 地面、光晕、暗角、脚下阴影：`assets/shrine_map/ground.png`、`glow.png`、`vignette.png`、`player_shadow.png` 由本项目 `tools/build_shrine_map.py` 生成，属项目原创。
- 仅作方案调研、**未随包分发**：Free Shrine Grounds（gegeson，免费 VTT 地图，<https://gegeson.itch.io/free-shrine-grounds>）、Yokai Night 完整版（InFreak，付费 $6.99，<https://infreak.itch.io/yokai-night>）；调研记录见 `docs/稻荷神社地图-调研与改造.md`。
- 旧测试素材保留但新地图不再使用：`assets/yokai_night_lite/`（Yokai Night Lite，yusufkrtp；允许商用与修改，禁止转售/再分发素材本身，许可见包内 `LICENSE.txt`）、`assets/booth_shrine_free/`（BOOTH 神社/寺庙像素素材免费试用，允许商用，禁止转售/再分发素材本身，许可见包内 `README.md`）。

## 字体

- 项目未嵌入额外字体文件，界面使用 **Godot Engine 内置默认字体**；如后续加入自定义字体，需在发行前确认商业嵌入许可。

## 引擎与运行库

- **Godot Engine 4.7.2** — MIT License  
  https://godotengine.org/license

## 提交素材前的检查

1. 不要提交 `export_presets.cfg`、`*.keystore`、`*.jks` 或任何签名密码。
2. 新增曲目 / 音效 / 曲绘时，在 `manifest.json` 或本文件中写清作者与许可。
3. 无法确认再分发许可的素材，不要放进公开仓库；可以放到 Release 或本地曲库，由玩家自行导入。
4. 开场影像、第三方 Logo、字体与采样是发行前最容易被忽略的授权项；没有书面许可就不要随包分发。
