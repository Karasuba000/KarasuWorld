<div align="center">

<img src="assets/icon.png" width="96" alt="乌羽世界图标">

# 乌羽世界 · KarasuWorld

**4K 下落式音游 · Godot 4.7.2 · 个人独立工程**

自研 `karazip` 曲包 · 内置谱面编辑器 · 抽卡收集 · 隐藏 Boss

![Godot](https://img.shields.io/badge/Godot-4.7.2-478CBF?logo=godotengine&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Windows%20%7C%20Android-1FF0C0)
![Version](https://img.shields.io/badge/Version-0.9.2--dev-FFB000)

**赞助渠道：** [爱发电 Afdian](https://afdian.com/a/kskblzdjd114)

</div>

![乌羽世界 · 章节地图](docs/screenshots/01-map.png)

## 下载与安装

当前公开版本仍是 **v0.9.1 测试版**；0.9.2 的 Boss 机制正在源码分支开发，出包后会替换下方下载链接。普通玩家不需要克隆源码，直接去 [Releases](https://github.com/Karasuba000/KarasuWorld/releases/tag/v0.9.1-beta) 下载。

| 平台 | 文件 | 大小 | 安装 |
|---|---|---|---|
| Windows 64 位 | `KarasuWorld-v0.9.1-beta-win64.zip` | 约 118MB | 解压后双击 `乌羽世界.exe` |
| Android 64 位 | `KarasuWorld-v0.9.1-beta-android.apk` | 约 106MB | 直接安装，要求 arm64-v8a |

Windows 存档在系统用户目录，升级只替换 `exe` / `pck` 不会丢档。0.9.1 起可在设置页导出 `.karasave` 做手动备份；Android 存档在应用私有目录，覆盖安装保留，卸载清空。

## 这是什么

《乌羽世界》是一个从判定、谱面格式、编辑器到曲库、抽卡、收集品和隐藏关卡都自己实现的 4 键下落式音游。工程使用 Godot 4.7.2 标准版，不依赖商业音游框架，也不依赖外部账号服务。

目标不是做一个“框架演示”，而是把一套完整的音游制作链路塞进同一个工程：写谱、试听、试玩、打包、发版，都能在仓库里完成。

## 画面

| 游玩 | 抽卡 |
|---|---|
| ![游玩](docs/screenshots/02-gameplay.png) | ![抽卡](docs/screenshots/03-gacha.png) |

![结算与判定时间轴](docs/screenshots/05-result.png)

## 核心玩法

- **4 轨下落**：`D` `F` `J` `K`、方向键或触屏点击，支持长条、黄键、禁键与多押加厚。
- **判定 v3**：Perfect / Good 双窗口、早/晚统计、长条头判、黄键按住判定，Miss 不提前吞音符。
- **结算**：P/G/M、准确率、最大连击、判定时间轴与偏差分布。
- **练习**：0.5x / 0.75x / 1.0x，不写成绩，适合拆段。
- **校准**：连续节拍先听 4 拍，再跟拍敲 10 次取判定中位数；画面偏移手动滑杆；换设备自动套档案。
- **抽卡与收集**：单抽/十连、金色单曲、紫色收集品、蓝色残页、50 抽保底、残页兑换。
- **章节地图**：等边三角形密铺，拖拽平移、滚轮/双指缩放，章节与单曲精选集在同一张地图上展开。
- **隐藏 Boss**：不再藏在收集品连点里；通关六首魔王后，用 `thestar` 打开凯尔特三角，长按中心进入六魔王串烧「白穗 · 六魔王终局」。

## 操作

| 操作 | 按键 |
|---|---|
| 击打 | `D` `F` `J` `K` / 方向键 / 触屏轨道 |
| 暂停 | `ESC` / 左上角暂停键 |
| 设置 | 章节地图底部「设置」 |
| 谱面编辑器 | 章节地图底部「谱面编辑器」 |
| 隐藏入口 | 章节页键入 `thestar`；或本机诊断面板底部输入 `thestar` |
| 编辑器撤销 / 重做 | `Ctrl+Z` / `Ctrl+Y`、`Ctrl+Shift+Z` |
| 编辑器框选 / 复制 / 粘贴 / 删除 | `Shift+左键` / `Ctrl+C` / `Ctrl+V` / `Delete` |

## 曲库结构

曲库分三层，避免“内置曲被编辑器改坏”和“自定义曲混进官方章节”：

| 层 | 路径 | 说明 |
|---|---|---|
| 第一章内置 | `res://songs/*.karazip` | 只读，随包发布 |
| 系统章节 | `res://content/songs/chapter2`、`chapter3` | 开发母版，发布时复制进包 |
| 单曲精选 | `res://content/songs/singles` | 抽卡池，0.9.0 起完整随包 |
| 玩家导入 | `user://songs/*.karazip` | 编辑器另存、外部导入，归 `CUSTOM` |

发布包包含第一章、第二章、第三章与 `SINGLES` 单曲精选集。`content/` 是开发母版，发布时会被复制到 `songs/` 并排除出包，玩家看到的是整理后的曲库。

## 谱面编辑器

编辑器是工程里和游玩端同等重要的一块，不只用来“改个谱”：

- 4 轨网格、BPM 吸附、点按/长条/黄键/禁键/特效轨。
- 撤销/重做快照栈，350ms 内的连续拖动合并成一步。
- `Shift+左键` 框选，`Ctrl+C/V` 复制粘贴，`Delete` 删除选中；全选后可一键清空。
- 竖屏预览、手动输入、边听边按、长按成条。
- 自动保存草稿，试玩返回不丢进度；可另存到 `user://songs`。
- **波形预览**：读取预生成的峰值缓存，横向和竖屏都以对称包络显示。它只是排谱参考和视觉装饰，不参与判定，不实时抓 PCM，也不会拖慢音频线程。
- 自定义曲目没有波形缓存时显示「无波形缓存」，不会画错图。

波形缓存由 `python tools/gen_waveforms.py` 生成，放在 `assets/waveforms/<song-id>.json`；发布包会带上这些 JSON。

![谱面编辑器与波形预览](docs/screenshots/05-editor-wave.png)

## 校准与练习

校准页把两件事分开：

- **判定偏移**：连续节拍先听 4 拍，再跟拍敲 10 次，取中位数，决定声音与判定点；漏拍不会中断。
- **画面偏移**：±200ms 滑杆，只移动音符绘制和拖尾，不影响判定。
- 保存时按 `OS.get_name() + "|" + AudioServer.get_output_device()` 记档；换耳机、换机器会自动套用对应档案。

练习模式从暂停页进入，支持 0.5x / 0.75x / 1.0x。变速会同步改变音高与谱面速度；练习和试玩都不写成绩、不触发成就。

## 存档与迁移

0.9.1 把存档从“直接覆盖一个 JSON”改成可恢复的写入流程：

- `user://save.json` 使用版式 v2；旧 v1 存档启动时自动迁移，迁移前保留 `user://save.pre_v2.json`。
- 写入先落到 `save.json.tmp`，读回校验后再替换主文件；只有旧主文件能被解析成 Dictionary 时才轮换为 `save.json.bak`。
- 主存档损坏时自动回退 `.bak`；损坏文件另存为 `save.corrupt.<时间戳>.json`，不会直接丢掉。
- 读到高于当前版本的存档会锁定写入，避免新版本存档被旧版本覆盖。
- 设置页新增「存档 / SAVE DATA」：导出 `.karasave`，或导入后覆盖当前存档。导出含存档、账号、设置和头像，不含曲包与音频。
- 导入会先校验格式、容器版本、SHA-256、存档版本和头像 PNG，再备份当前 `save.json` / `account.json` 到 `save.pre_import.json` / `account.pre_import.json`；校验失败不会覆盖。
- 账号仍单独存 `user://account.json`；多存档槽尚未实现。

## 本地化

界面文案放在 `assets/i18n/ui.json`，由 `Loc` autoload 在运行时读取。

- 新界面使用 `域.语义` 形式的稳定 key，例如 `settings.perf_low_on`、`editor.autosave_on`。
- 中英表必须同时存在同一个 key；英文缺 key 会记录到 `Loc.missing()`。
- 旧界面暂时保留中文原文 key 作为兼容层；旧曲包、第三方曲目和动态文本也走这层兜底。
- 命名与审计规则见 [`docs/i18n-keys.md`](docs/i18n-keys.md)。

英文模式可以用 `tools/loc_audit.gd` 跑全场景审计；仍会报制作名单人名、曲师 ID、结尾演出 / 蓝屏文本和 `x1.40` 这类数值。结尾演出与部分旧文案尚未翻译，其余缺口按屏迁移。

## 从源码运行

### 环境

- **Godot 4.7.2** 标准版（不需要 .NET）
- Windows 10/11；Android 导出另需 Android SDK / JDK
- 仓库曲库使用 Git LFS

```bash
git lfs install
git clone https://github.com/Karasuba000/KarasuWorld.git
cd KarasuWorld
git lfs pull
```

### 启动

用 Godot 打开根目录的 `project.godot`，按 `F5`。Windows 也可以双击 `启动.bat`；启动器默认查找工程同级的 `godot/` 目录。

启动后先走开机流程（Furrinist logo → 光敏性癫痫提示 → 章节地图）。发布包已包含第一章、第二章、第三章与单曲精选集，均可直接进入；玩家导入的自定义曲包归 `CUSTOM`。

## karazip 格式

一个 `.karazip` 就是一个 zip：

```text
xxx.karazip
├── manifest.json     曲目元数据、判定窗口、难度表
├── charts/ez.json    4 轨谱面 {"t": 秒, "lane": 0..3}
├── charts/hd.json
├── charts/in.json
├── audio/song.ogg    wav / ogg / mp3
└── cover.png         可选曲绘
```

字段、校验规则与打包命令见 [`格式-karazip.md`](格式-karazip.md)。

```bash
python tools/karazip.py validate content/songs/chapter3/last_heppytime.karazip
python tools/karazip.py info content/songs/chapter3/last_heppytime.karazip
```

## 自检

```bash
godot --headless --path . --script res://tests/smoke_run.gd
```

当前冒烟测试覆盖判定窗口、长条/黄键、曲包读写、编辑器读写、抽卡十连与保底流程。最近一次运行结果：

```text
[SMOKE] ALL PASS
```

0.9.1 新增自检：

```bash
godot --headless --path . --script res://tests/test_save_store.gd
godot --headless --path . --script res://tests/test_save_ui.gd
godot --headless --path . --script res://tests/test_game_save_flow.gd
godot --headless --path . --script res://tests/test_calibrate.gd
```

`test_game_save_flow.gd` 会走真实 `Game` 链路并改写本机测试存档；运行前先备份 `save*.json*` 与 `account*.json*`。

0.9.0 回归脚本：

```bash
godot --headless --path . --script res://tools/check_practice.gd
godot --headless --path . --script res://tools/check_editor_undo.gd
godot --headless --path . --script res://tools/check_editor_box.gd
godot --headless --path . --script res://tools/check_wave.gd
```

## 构建与发布

仓库不包含本机导出预设和签名材料。首次导出前：

```powershell
Copy-Item export_presets.example.cfg export_presets.cfg
```

然后在 Godot 的「项目 → 导出」里填写本机路径与 Android keystore。`export_presets.cfg`、`*.keystore`、`*.jks` 已被 `.gitignore` 排除，请不要提交。

- **Windows**：使用官方 `4.7.2.stable` 发布模板导出，不再把编辑器本体改名当游戏 exe。
- **Android**：arm64-v8a，横屏，GL Compatibility；release 签名只在本地配置。
- **版本号**：`project.godot` 的 `config/version`、Windows 文件 / 产品版本、Android `versionCode` / `versionName` 必须一起改；0.9.2 对应 `0.9.2`、`0.9.2.0`、`24`、`0.9.2`。
- **发布音频**：`python tools/optimize_packs.py <暂存 songs 目录>` 只压暂存包，把 320k MP3 转 128k OGG，母版 `content/songs` 不动。
- **波形缓存**：`python tools/gen_waveforms.py` 重新生成 `assets/waveforms`。
- **发布前**：确认 `content/` 与 `songs/` 中第三方音频已获得再分发许可。

## 隐私

- `scripts/telemetry.gd` 默认 `ENABLED = false`、`ENDPOINT = ""`，不会发起网络请求，也不会上传成绩或玩家名。
- 主存档是 `user://save.json`，包含设置、成绩、收集品与 Kcoin；自动备份为 `save.json.bak`，迁移与导入前还会留 `save.pre_v2.json`、`save.pre_import.json`，损坏文件另存为 `save.corrupt.<时间戳>.json`。
- 账号名与头像单独存在 `user://account.json`；游戏不需要联网账号即可游玩。
- 设置页导出的 `.karasave` 由玩家自己选择保存位置，包含存档、账号、设置和头像，不包含曲包与音频；游戏不会自动上传。
- 要彻底重置，请同时删除 `save.json`、`save.json.bak`、`save.pre_*.json` 与 `save.corrupt.*.json`；只删主文件会在下次启动从 `.bak` 回退。要清账号再删除 `account.json` 与 `account.pre_import.json`。

## 赞助

《乌羽世界》目前由个人独立维护。如果这个工程让你觉得有点意思，愿意支持后续更新，可以到爱发电看看：

- 爱发电主页：<https://afdian.com/a/kskblzdjd114>
- 游戏内：设置 → 神秘小按钮 → 支持爱发电，扫码打开。

赞助完全自愿，不影响游戏内容、更新频率或下载权限。

## 已知缺口 / Roadmap

- 编辑器已支持框选 / 复制粘贴 / 删除，但批量移动与多选拖拽还没做
- Kcoin 目前只用于抽卡，暂无其他消费出口
- 单存档 `user://save.json`，暂不支持多存档槽
- Android 的 `.karasave` 导入 / 导出使用系统文件选择器；桌面端已通过，Android 实机回归还没做
- 旧界面仍保留一部分“中文原文当 key”的兼容层；英文显示不受影响，但还没全部迁移到点号 key

## 版本更新日志

> 日期按版本包生成时间。旧版本只保留记录，不提供安装包下载；没有保留原包的版本会在条目里注明。

### 0.9.2 · 开发中

- **第 2 章终局 Boss「温室」**：`Buried in the Greenhouse Forest` 中会有一条轨道被黑底红框乱码方块覆盖；覆盖层按关卡透视压成扁平四边形，并跟随轨道宽度收缩，不再使用屏幕坐标轴对齐的方块。
- **封锁轨自动演奏**：被覆盖的轨道不接受玩家输入，由系统按谱面时刻接管，避免玩家因为看不见音符被剧情杀；覆盖结束后恢复正常判定。
- **第 3 章终局 Boss「最终绽放」**：加入分段增强的 CRT 信号干扰，画面出现行撕裂、RGB 色差、扫描线、滚动亮带与噪点；每次恶化固定增加 12%。
- **双侧双押清除**：屏幕左右两侧非轨道区域各按一次（触屏双押），或桌面端按 `Space`，可将失真回退 50%；失真达到 100% 时链路强制切断，进入 `SIGNAL LOST` 终止页。
- **版本号**：源码 `config/version` 与导出配置升到 `0.9.2`，Android `versionCode 24`；Windows / Android 安装包尚未重新生成。
- **隐藏彩蛋 THE STAR**：开发者面板底部新增 `thestar` 口令框；桌面端也可在章节选择页直接键入 `thestar` 进入凯尔特三角页。
- **凯尔特三角 / 六魔王**：三角上六个节点分别对应 `black_wings`、`snow_lament`、`greenhouse`、`embrace_shadow`、`paradise_vanity`、`the_blooming`；六首魔王全部通关后三角解锁，长按 1.5 秒进入终极关。
- **白穗终极串烧**：新增 `songs/_boss_star`，把六首魔王的段落串成约 96 秒的隐藏曲；谱面包含 5 次 BPM 变化（128 → 112 → 120 → 160 → 100 → 150），并同时启用第 2 章轨道封锁与第 3 章 CRT 干扰。旧的残页五次点击入口已移除。

### 0.9.1 · 2026-12-08

- **存档安全**：版式升到 v2，旧 v1 自动迁移；写入先落临时文件再校验替换，自动维护 `save.json.bak`，主档损坏可回退；读到更高版本会锁定写入。
- **存档导出 / 导入**：设置页加入「存档 / SAVE DATA」，支持 `.karasave`。导出含存档、账号、设置与头像，不含曲包；导入先校验格式、容器版本、SHA-256、存档版本与头像 PNG，再备份当前文件，校验失败不覆盖。
- **校准 2.1**：改为连续节拍，先听 4 拍热身，再收集 10 次有效敲击取中位数；漏拍不会中断，同一拍不重复计，支持键盘 / 鼠标 / 触屏。
- **后台自动暂停**：游玩中失去焦点或应用被切到后台时自动暂停，不再在后台继续跑判定。
- **发布包**：Windows 文件 / 产品版本 `0.9.1.0`，Android `versionCode 23` / `versionName 0.9.1`；Windows ZIP 约 118MB，Android APK 约 106MB。
- **自检**：新增存档核心、设置页 UI、真实 Game 存档链路与校准节拍测试；完整 smoke 仍为 `ALL PASS`。

### 0.9.0 · 2026-12-08

- **校准 2.0**：判定偏移与画面偏移拆开；画面偏移只移动音符显示，不改判定；按「系统 + 输出设备」保存档案。
- **练习模式**：暂停页 0.5x / 0.75x / 1.0x 变速，血尽页可 0.75x 练习重开；练习与试玩不写成绩。
- **编辑器效率**：撤销/重做、Shift 框选、Ctrl+C/V、Delete 删除选中，以及时间轴波形预览。
- **包体瘦身**：Windows 换官方发布模板，`exe` 从 172MB 降到 104MB；发布包音频转 128k OGG，母版不动。
- **低配模式**：关闭背景频谱地形与音符拖尾，减少绘制与后台分析，不影响判定。
- **本地化**：新界面使用稳定点号 key，补齐中英表；旧界面保留中文别名兼容，逐屏迁移。
- **支持入口**：README 与游戏内统一写明「爱发电 / Afdian」；二维码使用未裁切原图。

### 0.8.1 · 2026-12-08

- 游戏内中英切换，覆盖启动、选曲、游玩、结算、编辑器、成就、收集品、抽卡与制作名单；英文曲名只改显示，不动曲包 ID 和存档。
- 制作名单加入编曲 `暮夜小黑cat`，英文名统一为 `KarasuWorld`。
- HUD 连击数字居中：1–4 连隐藏，第 5 连起显示，`AUTO PLAY` 固定下移。
- 设置页新增「神秘小按钮」：反馈入口与爱发电二维码。
- 修复语言切换后部分界面仍残留中文的问题。

### 0.8.0 · 2026-12-07

- 第二章「薄暮」8 首、第三章「长夜」12 首，共 20 首。
- 5 首英文曲为魔王曲，带 EZ / HD / IN / EX 四档；每章最后一个魔王通关后触发片尾。
- 新增「你掉进陷阱了」「子弹时间」「kskbl」三个成就。
- 两键及以上同时按下时，键位板显示红色描边。
- 下落速度上限提高到 3.0x，账号页新增简介。

### 0.7.5.1 · 2026-12-06

- 修复导出包只带音频导入缓存、没有源文件时，隐藏关「白穗 / 血日观测」完全静音的问题。
- 同一原因造成的打击音静音一并修复。
- `0.7.5` 是修复前版本，`0.7.5.1` 是带音频修复的包；0.7.2–0.7.5 的原包没有保留。

### 0.7.1 · 2026-12-04

- 安装说明与 0.7.0 同一份内容，按重打包 / 修订版处理，没有单列额外改动。
- 保留 0.7.0 的账号、判定时间轴、制作名单与第一章内置曲目。

### 0.7.0 · 2026-12-04

- 自制启动音效接入片头，回到章节选择时保留原提示音。
- 新增账号系统：选歌界面左上角点开，名字最多 32 字符，头像用本机图片上传。
- 结算面板右侧新增判定时间轴：按时间看到每一次命中 / Good / Miss，上方显示头像和 ID。
- 新增制作人员名单：设置页「观看制作人员名单」随时可看；首次通关 Black Wings 后，结算页会自动接上通关卡与 STAFF ROLL。
- 第一章 5 首（含 Black Wings 魔王曲）全部随包内置，不再依赖外部目录。
- 账号单独存在 `user://account.json`；玩家数据上报接口已预埋，默认关闭。

### 0.6.6 · 2026-12-04

- 启动流程改为每次启动播放：Furrinist logo → 光敏性癫痫提示 → 章节选择。
- 新增启动画面与 `boot_user_start` 启动音效；旧的标题场景被开机流程取代。

### 0.6.5 · 2026-12-04

- 包体从约 184.7MB 降到 92.7MB。
- 补寒霜、黑山曲绘；曲包列表有调整。

### 0.6.4 · 2026-12-03

- 维护更新；包内资源清单与 0.6.3 基本一致，没有保留具体修复说明。

### 0.6.3 · 2026-12-02

- 本机保留最早的 0.6 包。此时已有首次启动开机流程、教程、成就、校准、收集品、设置、结算、谱面编辑器与 `karazip` 曲包读取。
- 0.6.0–0.6.2 没有找到可核对包，不单列。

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
想试玩或反馈，Issue 里见。
