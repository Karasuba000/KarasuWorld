# 安全说明

## 不要提交的内容

- `export_presets.cfg`
- `*.keystore` / `*.jks` / `*.p12` / `*.pfx`
- 任何签名密码、API Key、Token
- 含本机绝对路径与账号信息的日志

这些文件已在 `.gitignore` 中排除。仓库里的 `export_presets.example.cfg` 是脱敏模板，不包含真实路径或密码。

## 报告问题

如果你发现仓库中误提交了密钥、签名材料或隐私信息，请不要在公开 Issue 里贴出具体内容。请通过仓库所有者的 GitHub 主页联系，或开一个只说明“存在敏感信息泄露”的 Issue，等待私下沟通。

## 运行时

游戏默认关闭遥测（`scripts/telemetry.gd` 的 `ENABLED = false`），不会主动发起网络请求。存档只写入本地 `user://save.json`。
