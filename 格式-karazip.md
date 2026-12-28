# karazip 谱面包格式 v1

《乌羽世界》的关卡单位：**一个 `.karazip` 文件 = 一首曲目 + 若干难度谱面 + 判定参数**。
本质是 zip 容器（不加密、不压缩音频），可直接使用解压软件打开检查；游戏内由 `scripts/karazip.gd` 读写，命令行由 `tools/karazip.py` 读写。

## 1. 目录结构

```
xxx.karazip
├── manifest.json          必需 —— 曲目元数据、判定窗口、难度表
├── charts/
│   ├── ez.json            必需（每个难度一份）
│   └── hd.json
├── audio/
│   └── song.wav           必需 —— wav / ogg / mp3
└── cover.png              可选 —— 曲绘（400×400 建议）
```

- 包内路径**由 manifest 引用**，不强制固定目录；`audio/`、`charts/` 仅为约定写法（旧目录曲目直接打包时，文件会保留在原相对路径，如 `audio.wav`、`chart_ez.json`，同样合法）。
- 文件名大小写敏感，路径分隔符统一用 `/`。
- 一个包内可以放任意多难度，键名建议 `ez` / `hd` / `in` / `ex`。

## 2. manifest.json

```json
{
  "format": "karazip",
  "version": 1,
  "created_by": "wuyu-world 0.2",
  "song": {
    "id": "test_beat",
    "title": "测试节拍",
    "artist": "框架内置",
    "bpm": 120,
    "duration": 32.0,
    "approach": 1.2,
    "audio": "audio.wav",
    "judge": { "perfect_ms": 45, "good_ms": 100 },
    "difficulties": {
      "ez": { "chart": "chart_ez.json", "level": 3 },
      "hd": { "chart": "chart_hd.json", "level": 8 }
    },
    "cover": "cover.png"
  }
}
```

| 字段 | 类型 | 必需 | 说明 |
|---|---|---|---|
| `format` | string | 是 | 固定 `"karazip"`，否则拒读 |
| `version` | int | 是 | 当前为 `1`；大于程序支持版本时拒读 |
| `created_by` | string | 否 | 产出方（编辑器 / CLI / 生成脚本） |
| `song.id` | string | 是 | 曲目 ID，成绩存档的键前缀，建议英文/下划线 |
| `song.title` | string | 是 | 显示名 |
| `song.artist` | string | 否 | 作者 / 来源说明 |
| `song.bpm` | float | 是 | 编辑器网格与谱面换算用 |
| `song.duration` | float | 是 | 音频时长（秒），结算与进度条用 |
| `song.approach` | float | 否 | 音符从顶部落到判定线的秒数，默认 1.2 |
| `song.audio` | string | 是 | 包内音频路径，扩展名必须是 wav/ogg/mp3 |
| `song.judge` | object | 否 | 判定窗口，缺省 45/100ms |
| `song.judge.perfect_ms` | float | 否 | 钳制在 20–90ms |
| `song.judge.good_ms` | float | 否 | 钳制在 60–200ms，且必须大于 perfect |
| `song.difficulties` | object | 是 | 至少一个难度 |
| `song.difficulties.<k>.chart` | string | 是 | 包内谱面路径 |
| `song.difficulties.<k>.level` | int | 否 | 难度等级，仅展示用 |
| `song.cover` | string | 否 | 包内曲绘路径，缺失时仅告警 |

## 3. 谱面 charts/*.json

```json
{
  "format": "karazip-chart",
  "version": 1,
  "bpm": 120,
  "offset": 0.0,
  "notes": [
    { "t": 1.000, "lane": 0, "type": "tap" },
    { "t": 1.500, "lane": 2, "type": "tap" }
  ]
}
```

- `t`：音符判定时刻，单位**秒**，相对音频文件起点（0 = 音频开头）。允许小数三位。
- `lane`：`0..3`，对应 D F J K / 左 下 上 右。
- `type`：`"tap"`（点按，默认）、`"hold"`（长条）、`"catch"`（黄键，按住接取）。
- `end`：仅 `hold` 需要，长条尾端时间（秒），必须大于 `t`；建议至少 0.12s。
- 长条判定：**不判尾**。头部按下时的评级决定整条结果（Perfect / Good / Miss）；按住到结束即可，提前 ≤1 秒松手仍算过，再早松手判 Miss；长条不播放打击音。
- 黄键判定：**不检测点按**，仅检测音符经过判定线时该轨道是否处于按住状态（“接取”）；按住 → Perfect，未按住 → Miss。
- `effects`：可选，谱面特效事件数组，按 `t` 触发：
  `{"t": 12.0, "type": "shake|flash|zoom|blackout", "strength": 0.05..1, "duration": 0.08..3}`
  （shake 整屏抖动 / flash 闪白 / zoom 轨道缩放 / blackout 黑场）
- `notes` 必须按 `t` 升序；同一 `(t, lane)` 重复会被游戏端去重。
- 实际判定时刻 = `t` + 玩家全局偏移（偏移只影响游玩，不写进谱面）。
- 谱面自带的 `bpm` 优先于 manifest 的 `song.bpm`（编辑器读取时）。
- **改 BPM 不会自动移动已经写好的 `t`**。BPM 只驱动编辑器网格、HUD 和下落视觉。若谱面是按旧 BPM 排的，在编辑器里把 BPM 改成真实值后，点 BPM 下方的「重排全谱 旧→新」：所有难度的音符、长条结尾、特效和血日事件会按 `旧BPM / 新BPM` 比例一起缩放，一步 Ctrl+Z 可撤销。未重排时保存会被拦截，避免写出 BPM 标签与音符时间不一致的曲包。
- 命令行 `python tools/retime_karazip.py 输入.karazip 输出.karazip --old-bpm 旧 --new-bpm 新` 仍保留，用于批量处理或 CI；玩家正常制作不需要跑脚本。

### 3.1 可选：HMS 运动数据

谱面的 `motion` 字段用于「视觉与判定分离」的层级运动。**不写 `motion` 的旧谱面完全按原四轨显示与判定**，适配层会自动补 `stage → chart → lane_0..3`。

```json
{
  "motion": {
    "spaces": [
      { "id": "free_1", "parent": "chart", "type": "free",
        "transform": { "position": [120, -80], "rotation": 0.0, "scale": [1, 1], "skew": 0.0 } }
    ],
    "tracks": [
      { "id": "fly", "target": "free_1", "interpolation": 0, "enabled": true,
        "keyframes": [
          { "t": 12.0, "transform": { "position": [0, 0], "rotation": 0.0, "scale": [1, 1], "skew": 0.0 } },
          { "t": 14.0, "transform": { "position": [260, -120], "rotation": 1.57, "scale": [0.6, 0.6], "skew": 0.0 } }
        ] }
    ]
  },
  "notes": [
    { "t": 12.5, "lane": 2, "type": "tap",
      "motion": { "space": "free_1", "track": "fly" } }
  ]
}
```

| 字段 | 说明 |
|---|---|
| `motion.spaces[].id` | 参考系 ID；默认有 `stage`、`chart`、`lane_0`…`lane_3` |
| `motion.spaces[].parent` | 父参考系；空字符串表示根 |
| `motion.spaces[].type` | `stage` / `chart` / `lane` / `note` / `free` |
| `transform.position` | 设计画布 `1920×1080` 内的像素位移 |
| `transform.rotation` | 弧度；编辑器 UI 显示角度 |
| `transform.scale` | 二维缩放 |
| `transform.skew` | 斜切，第一版编辑器不开放 |
| `motion.tracks[].target` | 该轨道驱动的参考系 ID |
| `motion.tracks[].interpolation` | `0` Linear、`1` Ease、`2` Bezier（占位） |
| `motion.tracks[].keyframes[].t` | 歌曲绝对时间（秒） |
| `note.motion.space` | 该音符的视觉参考系；**不改变 `lane` 判定** |
| `note.motion.track` | 可选，音符自身的关键帧轨道 ID |

- 求值公式：`T_world = T_parent * T_local`，使用完整 `Transform2D`。
- 所有运动按绝对歌曲时间求值，暂停、拖动进度、重开都能重算，不依赖逐帧累加。
- 音符视觉可以离开原轨道，但 `lane` 仍是判定目标；需要改判定请改 `lane`，不要只改 `motion.space`。

## 4. 校验规则

`Karazip.validate()` / `python tools/karazip.py validate` 会检查：

| 级别 | 规则 |
|---|---|
| 错误 | 不是 zip、缺少 manifest、`format` 不是 karazip、`version` 过高 |
| 错误 | `song` 缺 `id`/`title`/`audio`，`difficulties` 为空 |
| 错误 | 音频文件不存在，或扩展名不是 wav/ogg/mp3 |
| 错误 | 某难度 `chart` 缺失、JSON 非法、`notes` 不是数组 |
| 错误 | 谱面存在非法音符（缺 `t`/`lane`、`t<0`、`lane` 越界） |
| 警告 | `bpm`/`duration` 非正数、`cover` 声明的文件不存在、谱面未排序 |

写入端（编辑器 / CLI）在写完包后会立即校验一次，校验失败会提示并保留原文件。

## 5. 命令行工具

```bash
python tools/karazip.py pack   songs/_source/test_beat /tmp/test_beat.karazip
python tools/karazip.py validate songs/hanshuang.karazip [--json]
python tools/karazip.py info   songs/hanshuang.karazip
python tools/karazip.py unpack songs/hanshuang.karazip /tmp/hanshuang
```

`pack` 接受目录形态曲目（`song.json` + 谱面 + 音频，即旧结构），因此历史曲目可直接迁移。
`songs/_source/test_beat/` 只作为自检素材（目录 → 打包 → 复读），不再打包进正式曲库。

## 6. 游戏内 API（GDScript）

```gdscript
Karazip.read_manifest(path)          # {ok, error, manifest, files}
Karazip.read_all(path)               # 全部文件字节（音频解码用）
Karazip.validate(path)               # {ok, errors, warnings, stats}
Karazip.to_song_dict(path)           # → 曲库条目（source="karazip"）
Karazip.load_audio(path, entry)      # → AudioStream（wav 手工解码，ogg/mp3 走引擎）
Karazip.save(out, manifest, files)   # files = {包内路径: bytes | String}
Karazip.pack_song_dir(dir, out)      # 目录曲目 → 包
Karazip.extract(path, out_dir)       # 包 → 目录（调试）
```

曲库扫描规则（`Game.refresh_songs`）：

- `res://songs/*.karazip` —— 随工程分发的关卡
- `user://songs/*.karazip` —— 玩家导入 / 编辑器保存的关卡
- `res://songs/<目录>/song.json` —— 开发用目录形态（以 `_`、`.` 开头的目录会被跳过，例如 `songs/_source/`）

## 7. 编辑器

主界面 →「谱面编辑器」：

- 载入曲库曲目（包或目录），或「新建（选择音频）」直接选择 wav/ogg/mp3
- 时间轴左键放置、右键删除、滚轮平移、Ctrl+滚轮缩放、点击刻度条跳转
- 吸附 1/1 ~ 1/16；BPM / 判定窗口 / 下落时长 / 难度等级可直接修改
- 空格键试听，`Ctrl+S` 保存，`试玩` 生成临时包并直接进入游玩
- 保存位置默认 `res://songs/<id>.karazip`（导出后自动回退 `user://songs/`）

## 8. 导出注意

`.karazip` 不是 Godot 资源，导出时需确保被当作普通文件打进 PCK：

- 导出预设 → 资源 →「导出非资源文件」填写 `songs/*.karazip`
- 或先使用「项目 → 导出 → 资源」，在过滤器中添加 `*.karazip`

未打入 PCK 时游戏内仍可从 `user://songs/` 读取（玩家自行导入）。
