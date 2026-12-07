# GitHub 发布检查

日期：2026-12-08  
工程：`乌羽世界-godot` / v0.8.0

## 已通过

- `tests/smoke_run.gd`：`[SMOKE] ALL PASS`
- 33 个 `.karazip`：`python tools/karazip.py validate` 全部通过
- 21 个 `.json`：全部可解析
- `tools/*.py`：`compileall` 通过
- Godot 无头启动：无脚本 / 场景加载错误（退出时仍有已知的 ObjectDB / resource leak 警告）
- `.gitignore` 已排除 `.godot/`、`*.exe`、`*.pck`、`build/`、日志、备份、`export_presets.cfg` 与签名文件
- `export_presets.example.cfg`：已脱敏，不含真实路径或密码
- Git LFS 已启用：`.karazip`、`.ogg`、`.mp3`、`.wav` 共 86 个文件走 LFS
- 初始提交：`chore: prepare GitHub-ready repository`

## 已处理的风险

- **签名密码**：`export_presets.cfg` 中原本有明文 keystore 密码。该文件已被 `.gitignore` 排除，仓库只提交脱敏的 `export_presets.example.cfg`。
- **开发日志中的密码**：`说明.md` 中的签名密码已移除，改为“见本机密码管理器”。
- **误提交文件**：已从初始提交移除 `tools/zh_copy_backup_*.zip`、`songs/_boss_riyue/chart_in.backup_*.json` 与测试 `.out.txt` / `.err.txt`。
- **素材授权**：新增 `ASSETS.md`，区分原创内容、第三方曲目与 CC0 音效。
- **仓库说明**：新增 `README.md`、`LICENSE`、`CONTRIBUTING.md`、`SECURITY.md`。

## 仍需确认

1. 仓库公开还是私有。
2. 是否把 `content/songs` 的完整曲库放入公开仓库；这些音频的再分发授权需要确认。
3. 代码与原创素材采用“保留所有权利”，还是改用 MIT / Apache-2.0 等开源许可证。
4. GitHub 账号授权与仓库名；当前环境未检测到可用的 GitHub Remote 工具。

## 体积

- 工作区约 187 MB（不含 `.git`）
- `.git` 约 171 MB，主要是 LFS 中的曲包与音频
- 单个文件均低于 GitHub 100 MB 限制；首次推送会上传全部 LFS 对象
