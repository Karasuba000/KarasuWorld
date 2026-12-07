# 本地化 key 规范

界面文案统一走 `Loc.t("域.语义")`，例如 `settings.hit_sound_on`、`editor.autosave_on`。

## 规则

- key 只使用小写字母、数字、点号，按界面域分组：`boot.`、`menu.`、`settings.`、`editor.`、`result.`、`mystery.`、`hud.`。
- 中文表 `zh` 与英文表 `en` 必须同时存在同一个 key；缺任何一侧都视为未完成。
- 新增文案先加 key，再写代码；禁止再把中文原文当新 key。
- 中文原文 key 只保留为兼容层：旧 karazip、第三方曲目、运行时动态文本可以继续用；UI 代码不得新增这种写法。
- 人名、曲师 ID、曲名原文、`x1.40` 这类中性数值不翻译。

## 校验

```powershell
# 英文界面缺失审计
& 'E:\乌羽世界\godot\Godot_v4.7.2-stable_win64_console.exe' --headless `
  --path 'E:\乌羽世界\乌羽世界-godot' --script 'res://tools/loc_audit.gd'
```

审计输出里只应剩下人名、曲师 ID 和中性数值；任何中文 UI 文案都算缺失。
