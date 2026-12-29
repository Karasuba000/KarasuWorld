# 素材与第三方组件说明

本文件用于区分《乌羽世界》仓库中不同来源的素材。  
**代码与原创内容的授权见 [LICENSE](LICENSE)；本文件不构成对第三方素材的再授权。**

## 素材准入政策（2026-12-29 起）

本项目自 v0.10.0A 起定位为非商业项目（不以盈利为目的，见 [README「关于商业化」](README.md)），素材口径相应放宽，但放宽的是"能不能用"，不是"要不要注明"：

- **可用**：CC0 / 公有领域；CC BY（署名）；CC BY-SA（署名 + 同许可分享）；CC BY-NC 及仅限非商业使用的免费素材；明确允许非商业使用的 itch.io / BOOTH / VTT 免费包。
- **仍需购买的一律不收**：付费素材即使能"免费下载样例"，只要完整版要钱，就只做调研记录，不进仓库、不进包。已有的例子：Yokai Night 完整版（$6.99，未购买、未分发）。
- **必须记录**：任何新增素材都要在本文件写清文件名 / 目录、作者、来源链接、许可名称；CC BY 系还需在游戏内 Credits 或本文件显式署名。
- **不接受**：来源不明、许可写着"仅限个人使用"却无法确认边界、要求禁止修改、要求只能用于特定引擎或平台的素材。
- **外包给生成模型的部分**：程序合成音效、程序生成贴图不需要外部许可，但要在本文件标明"由 `tools/xxx` 生成"，以便复查。

因为项目本身不商用，采用 NC 素材不构成违约；但**下游也不得商用**：任何人把本作或其素材拿去做商业用途，同时违反本项目的 LICENSE 和这些 NC 素材的许可。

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

- `assets/sfx/hit_*.wav`、`assets/sfx/{electronic,metal,wood}/hit_*.wav`（共 12 个）
  由 `tools/gen_hit_sfx.gd` **程序合成**，不含任何第三方采样：每个文件由瞬态噪声、低频主体、泛音层与尾音叠加而成，木 / 金 / 电子三种风格在前三层上做区分，perfect / good / miss 靠音色亮度与时长区分（峰值依次 0.58 / 0.42 / 0.30）。16bit / 44.1kHz / 单声道，可随时重跑脚本重新生成，原文件不入 git 历史之外的任何素材来源清单。
- `assets/sfx/boot/*.ogg` 为项目自制启动音效。
- 若后续替换为外部采样，按上方「素材准入政策」补记作者与许可。

## 图像

- 曲绘 `assets/cover_hanshuang.png`、`assets/cover_heishan.jpg`、`assets/cover_heishan.png`：**爆炒耀耀**。
- UI、图标与程序绘制图形 `assets/icon.png`、`assets/star.png`、`assets/boot_bg.jpg`、`assets/boot_splash.png`、`assets/hidden_triquetra.png`：由项目作者制作或整理。
- `assets/boot_splash.png` 中的 **Furrinist** 字标与版权标识：**©2026 Furrinist**，仅用于开场影像；如无书面授权，发布前应替换或移除。
- 未标注来源的截图与程序绘制图形由本项目生成。

### 界面图标（v0.10.0A 起）

- `assets/ui/icons/*.svg`（59 个，含 `LICENSE-lucide.txt`）：**Lucide**，**ISC License**，来源 <https://lucide.dev>，包体取自 npm 镜像 `lucide-static@1.96.0`。ISC 允许商用、修改与再分发，仅需保留版权与许可声明（已随目录附 `LICENSE-lucide.txt`）；本项目的每个图标只做了描边颜色（`currentColor` → `#ffffff`）与导入倍率调整，未改动图形本身。
- 这些图标只承载"返回 / 关闭 / 保存 / 删除 / 播放 / 跳过 / 设置"等动作语义，按钮上不再写汉字；文字说明统一放进 tooltip（手机端长按可见）。

### 抽卡演出贴图（v0.10.0A 起）

- `assets/gacha/{claw_ink, claw_marks, ink_splash, magic_circle}.png`：由本项目用图像生成模型出图，再用 `tools/prep_gacha_assets.gd` 做分位数抠纸、径向淡出与纯白蒙版处理；素材本身属项目原创，与 README 声明的"AI 主导 + 人工审核"口径一致，不需要第三方署名。
- 生图原始文件保存在 `E:\乌羽世界\build\_gacha_raw`（不入仓库）。

- 第三方曲绘的版权归原作者所有；本项目不声称拥有其版权。

### 打击特效贴图（2026-12-29 新增）

来源：**Kenney — Particle Pack**，许可 **CC0 1.0**（可商用、无需署名，署名仍被欢迎）。
官方页面 <https://kenney.nl/assets/particle-pack>，本项目从 OpenGameArt 镜像下载
<https://opengameart.org/sites/default/files/kenney_particlePack.zip>，
ZIP 9.31 MiB，SHA-256 `163b839ba7f62f8a420da93a62beaa80013588d5d6b1eb30841e1a553635ad70`
（与发行页公示哈希一致），原始许可全文随包保留在 `assets/fx/LICENSE_kenney_particle.txt`。

只选收 5 张 512×512 的灰度粒子贴图，并做了一步转换：Kenney 的原图是**黑底 + 白色图形、alpha 全不透明**，直接放进 Godot 会用不透明黑块盖住画面，因此按 `alpha = 亮度`、`RGB = 白` 转成白 + 透明，再开启 mipmap（`assets/fx/*.png.import` 里 `mipmaps/generate=true`），避免缩放到 100~200px 时闪烁。

| 项目内文件 | 原名 | 用途 |
| --- | --- | --- |
| `assets/fx/fx_star_perfect.png` | `star_06.png` | PERFECT 命中核心的四角星 |
| `assets/fx/fx_rays_perfect.png` | `star_08.png` | PERFECT 外圈长射线 |
| `assets/fx/fx_glow_good.png` | `circle_05.png` | 命中柔光体（PERFECT 金色底光 / GOOD 轨道色） |
| `assets/fx/fx_ring_shock.png` | `circle_04.png` | 冲击波环的柔边 |
| `assets/fx/fx_scorch_miss.png` | `scorch_02.png` | MISS 落空的灰白粉末 |

接入点是 `scripts/hit_fx.gd`，只接管"光"的部分：轨道光带、火花线、飘字仍是程序绘制；贴图缺失或删除时自动退回纯矢量画法，不影响判定与帧率。

尺寸按轨道宽比例计算（`lane_w × 1.4~2.0` 区间内随年龄增长），不再写死像素，因此 1280 桌面与手机窄屏占的比例一致；冲击环在大尺寸下会先用同一张柔光贴图把环心铺满，避免中间出现空洞。验收脚本：`tools/shot_fx_textures.gd`（三态对照）、`tools/shot_hitfx.gd`（真实舞台）、`tools/shot_fx_dense.gd`（8 连打 + 2 miss 同时压场，检查密集谱面可读性）。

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
2. 新增曲目 / 音效 / 曲绘时，在 `manifest.json` 或本文件中写清作者、来源链接与许可；NC 素材要额外标"仅限非商业"。
3. 只收非商业可用的免费素材：需付费购买完整版的一律不进仓库（见「素材准入政策」）；无法确认再分发许可的素材同样不放公开仓库。
4. 开场影像、第三方 Logo、字体与采样是发行前最容易被忽略的授权项；没有书面许可就不要随包分发。
5. 提交前全仓搜索 `afdian|爱发电|sponsor|赞助`，确认没有残留的收款链接、二维码或文案。
