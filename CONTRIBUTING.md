# 贡献指南

感谢愿意帮《乌羽世界》修东西。这个仓库目前以个人开发为主，接受 Issue 和小范围 PR，但请先遵守下面几条。

## 提交 Issue

请尽量带上：

- 系统版本 / Godot 版本 / 是否使用导出包
- 复现步骤
- 预期结果与实际结果
- 相关日志或截图（`game.log`、Godot 控制台输出）

## 提交 PR

- 先开 Issue 描述要改什么，避免大改方向不一致。
- 一次 PR 只做一件事；不要顺手重排整个文件。
- GDScript 使用 4 空格缩进，保持现有命名与 UI 风格。
- 改动判定、曲包格式、存档结构时，必须补 / 跑自检。
- 提交前运行：

```bash
godot --headless --path . --script res://tests/smoke_run.gd
```

## 不要提交

- `export_presets.cfg`、`*.keystore`、`*.jks`、签名密码
- 未确认再分发许可的歌曲、曲绘或音效
- `*.exe`、`*.pck`、`build/`、日志与本地备份

## 素材

新增曲目 / 音效 / 曲绘时，请在 `manifest.json` 或 `ASSETS.md` 写清作者与许可。无法确认授权的素材，不要放进公开仓库。
