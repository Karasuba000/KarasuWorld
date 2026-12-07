**简体中文** | [English](README.en.md)

<div align="center">

<img src="assets/icon.png" width="96" alt="乌羽世界图标">

# 乌羽世界

**4K 下落式音游 · Godot 4.7.2**

自研 `karazip` 曲包 · 内置谱面编辑器 · 抽卡收集 · 隐藏 Boss

![Godot](https://img.shields.io/badge/Godot-4.7.2-478CBF?logo=godotengine&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Windows%20%7C%20Android-1FF0C0)
![Version](https://img.shields.io/badge/Version-0.9.0-FFB000)

<sub>A 4-key falling rhythm game built with Godot 4.7.2 — custom karazip packs, in-game chart editor, gacha collection, and a hidden boss.</sub>

**赞助渠道：** [爱发电 Afdian](https://afdian.com/a/kskblzdjd114)

</div>

![乌羽世界 · 章节地图](docs/screenshots/01-map.png)

## 直接下载游玩

> **v0.9.0 测试版**：普通玩家不用克隆源码，直接去 [Releases](https://github.com/Karasuba000/KarasuWorld/releases/tag/v0.9.0-beta) 下载。
>
> - Windows 64 位：`KarasuWorld-v0.9.0-beta-win64.zip`，解压后双击 `乌羽世界.exe`
> - Android 64 位：`KarasuWorld-v0.9.0-beta-android.apk`，直接安装
>
> 这是测试版，可能仍有 bug；源码和开发说明见下方。

## 这是什么

《乌羽世界》是一个个人独立制作的 4 键下落式音游工程。判定、谱面格式、编辑器、曲库、抽卡、收集品和隐藏关卡都在同一套 Godot 工程里完成，不依赖商业音游框架。

项目目前处于 **v0.9.0 测试版**：核心玩法、三章曲库、谱面编辑器、抽卡与隐藏 Boss 已可完整游玩；部分系统仍在迭代，已知缺口列在文末。

## 亮点

- **判定 v3**：Perfect / Good 双窗口、早/晚统计、长条头判、黄键按住判定、Miss 不提前吞音符，结算给出 P/G/M、准确率、最大连击与偏差。
- **karazip 曲包**：一个 `.karazip` 就是一个 zip，内含 `manifest.json`、多难度谱面、音频与曲绘；拖进游戏即可导入。
- **内置谱面编辑器**：4 轨网格、点按 / 长条 / 黄键 / 禁键 / 特效、BPM 吸附、竖屏预览、自动保存、试听试玩。
- **抽卡与收集**：单抽 / 十连、金色单曲、紫色收集品、蓝色残页、50 抽保底、残页兑换；抽卡演出全部由 `_draw` 与着色器式图层完成，不依赖贴图序列。
- **可探索的章节地图**：等边三角形密铺、拖拽平移、滚轮/双指缩放，章节与单曲精选集在同一张地图上展开。
- **隐藏内容**：收集品卷宗深处另有一条不在曲目列表显示的 Boss 关，规则与普通关卡相反。
- **视觉系统**：近纯黑底、1px 硬边、薄荷青强调色；HUD、法阵、乱码方块与 CRT 感都来自统一的 `UIKit` / 绘制层。
- **可回归的自检**：无头冒烟测试覆盖判定、曲包读写、编辑器、抽卡流程与关键 UI 状态。

## 画面

| 游玩 | 抽卡 |
|---|---|
| ![游玩](docs/screenshots/02-gameplay.png) | ![抽卡大厅](docs/screenshots/03-gacha.png) |

| 谱面编辑器 | 结算与判定时间轴 |
|---|---|
| ![谱面编辑器](docs/screenshots/04-editor.png) | ![结算](docs/screenshots/05-result.png) |

## 快速开始

### 环境

- **Godot 4.7.2**（标准版即可，不需要 .NET）
- Windows 10/11；Android 导出需要额外配置 SDK / JDK
- 如果仓库包含完整曲库，克隆后需要 **Git LFS**

```bash
git lfs install
git lfs pull
```

### 运行

用 Godot 打开根目录的 `project.godot`，按 `F5` 运行。

Windows 也可以双击 `启动.bat`。启动器默认查找工程同级的 `godot/` 目录；如果引擎不在这里，直接用 Godot 编辑器打开即可。

首次启动会进入标题页，点击后进入章节地图。第一章与单曲精选集可直接进入；后续章节需要对应曲包。

### 操作

| 操作 | 按键 |
|---|---|
| 击打 | `D` `F` `J` `K` / 方向键 / 触屏点击轨道 |
| 暂停 | `ESC` / 左上角暂停键 |
| 设置 | 章节地图底部「设置」 |
| 编辑器 | 章节地图底部「谱面编辑器」 |

## 工程结构

```text
scenes/          标题、章节地图、选曲、游玩、结算、设置、编辑器、收集品
scripts/         判定、曲包、谱面、UI、全局状态、抽卡、Boss
content/songs/   系统层曲库（章节 2 / 3 / 单曲）
songs/           第一章内置曲目与曲包源工程
assets/          图标、曲绘、音效、Boss 音乐
tools/           karazip 命令行、谱面生成/重写、截图与自检脚本
tests/           无头冒烟测试
docs/            文案规范、抽卡原型、截图
```

曲库分三层：

- `res://songs/*.karazip`：第一章内置曲目，只读
- `res://content/songs/**`：系统层章节曲库
- `user://songs/*.karazip`：玩家导入 / 自制曲目

## karazip 格式

```text
xxx.karazip（zip）
├── manifest.json     曲目元数据 + 判定窗口 + 难度表
├── charts/ez.json    4 轨谱面 {"t": 秒, "lane": 0..3}
├── charts/hd.json
├── charts/in.json
├── audio/song.ogg    wav / ogg / mp3
└── cover.png         可选曲绘
```

完整字段、校验规则与打包命令见 [`格式-karazip.md`](格式-karazip.md)。

```bash
python tools/karazip.py validate content/songs/chapter3/last_heppytime.karazip
python tools/karazip.py info content/songs/chapter3/last_heppytime.karazip
```

## 自检

```bash
godot --headless --path . --script res://tests/smoke_run.gd
```

当前自检覆盖判定窗口、长条 / 黄键、曲包打包与复读、编辑器读写、抽卡十连与保底流程。最近一次运行结果：

```text
[SMOKE] ALL PASS
```

曲包批量校验：

```bash
python tools/karazip.py validate <包路径>
```

发布前的完整检查记录见 [`docs/GitHub发布检查.md`](docs/GitHub发布检查.md)。

## 构建与导出

仓库不包含本机的导出预设和签名材料。首次导出前：

```powershell
Copy-Item export_presets.example.cfg export_presets.cfg
```

然后在 Godot 的「项目 → 导出」里填写本机路径与 Android keystore。`export_presets.cfg`、`*.keystore`、`*.jks` 已被 `.gitignore` 排除，请不要提交。

- **Windows**：导出 `Windows Desktop`，需要将 `*.karazip` 包含进包。
- **Android**：使用 arm64-v8a，横屏，GL Compatibility；release 签名只在本地配置。
- **发布前**：确认 `content/` 与 `songs/` 中的第三方音频已获得再分发许可。

## 隐私

- `scripts/telemetry.gd` 默认 `ENABLED = false`、`ENDPOINT = ""`，不会发起网络请求，也不会上传成绩或玩家名。
- 存档在 `user://save.json`，包含设置、成绩、收集品与 Kcoin；删除该文件即可重置。
- 游戏不需要账号系统即可游玩。

## 赞助渠道

《乌羽世界》目前由个人独立维护。如果这个工程让你觉得有点意思，愿意支持后续更新，可以到爱发电看看：

- 爱发电主页：<https://afdian.com/a/kskblzdjd114>
- 游戏内也可以走「设置 → 神秘小按钮 → 支持爱发电」扫码。

支持完全自愿，不影响游戏内容、更新频率或下载权限。

## 已知缺口 / Roadmap

- 切换后台不会自动暂停（可手动 `ESC`）
- 长条音（hold）目前只在格式中预留 `type`，游玩端按 tap 处理
- 编辑器已支持撤销 / 框选 / 复制粘贴 / 波形；批量移动与多选拖拽仍待补
- Kcoin 目前只有获取途径，尚无消费出口
- 单存档 `user://save.json`，暂不支持多存档槽
- Android 发布包与桌面版仍在同步维护

## Credits

- **企划 / 程序 / 谱面 / UI**：Karasuba
- **部分曲目**：暮夜小黑cat
- **首批内置曲目**：来自本地素材库，版权归原作者所有，仅用于本项目演示
- **CC0 音效**：清单与来源见 [`assets/audio/gacha/CREDITS.md`](assets/audio/gacha/CREDITS.md)
- **引擎**：Godot Engine 4.7.2

## License

代码、原创谱面与原创美术素材默认 **保留所有权利（All Rights Reserved）**。未经书面许可，不得复制、修改、再分发或用于商业项目。

第三方音乐、音效与曲绘遵循各自原始许可，不在本项目授权范围内；如果你是该素材的权利人并希望下架，请开 Issue 联系。

完整说明见 [`LICENSE`](LICENSE) 与 [`ASSETS.md`](ASSETS.md)。

---

如果这个工程让你觉得有点意思，欢迎点一个 **Star**。  
如果你想试玩或反馈，Issue 里见。
