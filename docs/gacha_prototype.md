# 抽卡转场原型 0.5

## 稀有度映射

- **金 = 单曲**：官方曲池中的曲目，演出最长，带金色光环/点亮爆发、CRT 失真和钟声。
- **紫 = 收集品**：龙陨、稻荷神社、白纸等收集品。
- **蓝 = 残页**：低稀有度材料，占位数量为 5；建议以 100 残页兑换一个未拥有收集品，不直接返 Kcoin，避免和收集品返利形成循环。

## 怎么跑

直接跑场景：

```
E:\乌羽世界\godot\Godot_v4.7.2-stable_win64_console.exe --path "E:\乌羽世界\乌羽世界-godot" "res://scenes/gacha_test.tscn"
```

或者双击 `tools\运行抽卡测试.bat`。

按键：

- `1` 金 / 单曲
- `2` 紫 / 收集品
- `3` 蓝 / 残页
- `R` 重播
- `Esc` 退出

## 时间轴

| 时间 | 阶段 | 画面 |
| --- | --- | --- |
| 0.00–1.00 | 数据墙 | 三条黑色数据带，上/下向左、中间向右，蓝描边 |
| 1.00–3.00 | 白卡 | 暖白纸面 + 四菱形卡背，中心菱形按稀有度变色；停满 2 秒 |
| 3.00–3.58 | 黑爪 | 三道粗爪痕从左上往右下渐显，尖端持续移动，边缘带毛刺 |
| 3.58–4.28 | 黑墨 | 从中间爪尖的落点扩散，边缘不规则，最终铺满全屏 |
| 4.28–5.35 / 5.55 / 6.10 | 法阵 | 蓝/紫/金六边形法阵描边亮起，中心是物品槽 |
| 约 5.00 起 | 字幕 | 「获得单曲/收集品/残页」淡入 |
| 金色法阵点亮 | 金色光环/爆发 | 外环脉冲、12 道金线、中心金球、金尘 |
| 金色法阵末段 | CRT | 扫描线、滚动亮带、轻微横向撕裂和 RGB 分离 |

蓝色残页在 5.35 结束，紫色收集品 5.55，金色单曲 6.10。

## 爪痕怎么做的

不是整张图位移，是三条独立路径按进度重建：

- 每条路径用二次曲线，从 `a` 到 `b`，带一个横向偏移 `curve`。
- 进度 `p` 从 0 到 1，只画到 `p` 对应的点。
- 尖端宽度归零，后方按 `smoothstep` 快速恢复宽度。
- 三条的 `delay` 分别是 0、0.1、0.2，错开出现。
- 中间那条最粗，外侧两条略细；当前半宽 `w` 是 32 / 38 / 32。
- 宽度沿路径做轻微起伏，并在两侧不规则加毛刺，尖端再带一个小弯钩，避免像光滑的黑色塑料片。

关键参数在 `scripts/gacha_test.gd` 的 `CLAWS` 和 `_draw_claw_stroke()`。

如果觉得爪痕太粗/太细，改 `w`；如果觉得挥得太快，改 `T_CLAW_START` / `T_CLAW_END`；如果想让三道更分开，改 `a` / `b`。

## 音效

目录：`assets/audio/gacha`

- 数据墙：`data_sci_fi` + `data_deep` + `data_thud`
- 割破：`paper_tear_01~05`（随机一个）+ `slash_sharp`
- 黑墨：`deep_whoosh_3` + `swish_short`
- 法阵：`magic_whir_boom` + `magic_sparkle` + `magic_whoosh`
- 金色额外：`level_up_bells`

来源和授权见 `assets/audio/gacha/CREDITS.md`，全部是 CC0，可商用。

## 曲包拆分：官方单曲 / 自定义曲目

这是 0.5 的硬边界，不能混：

- `PACK_SINGLES = "singles"`：官方单曲精选集。只扫 `content/songs/singles` 和 `res://songs/singles`，不扫 `user://songs`。
- `PACK_CUSTOM = "custom"`：自定义/导入曲目。只扫 `user://songs`；导入曲包、新建曲目、谱面编辑器都归这里。
- 官方单曲菜单顶部只有「抽卡」和「自定义」；自定义菜单顶部是「新建曲目 / 导入曲包 / 编辑器 / 官方单曲」。
- `menu.gd` 导入成功后切到 `PACK_CUSTOM`，toast 写「放进自定义曲目了」，不再写「单曲精选集」。

## 试运营单曲池

从第二、三章抽非魔王曲进单曲精选集，试运营池共 6 首：

| 曲目 | 来源 | 单曲集顺序 | 时长 | EZ / HD / IN |
| --- | --- | ---: | ---: | --- |
| 海岸余芒 ~A fresh start~ | 第二章 | 01 | 108.6s | 6 / 12 / 15 |
| 缤纷鸡毛果茶屋 | 第二章 | 02 | 148.5s | 6 / 11 / 15 |
| 神明栖居于星海 | 第三章 | 03 | 145.5s | 6 / 11 / 15 |
| 高山之巅，万籁俱寂 | 第三章 | 04 | 144.9s | 6 / 11 / 14 |
| 尽情倾泻吧 ~雷雨云！ | 第三章 | 05 | 178.8s | 7 / 12 / 15 |
| 夕阳下，我们的游戏 | 第三章 | 06 | 185.8s | 7 / 12 / 15 |

实际文件在 `content/songs/singles/`。第二章剩 6 首，第三章剩 8 首；`snow_lament`、`greenhouse`、`embrace_shadow`、`paradise_vanity`、`the_blooming` 的 gate 已改成只引用仍在章节里的歌。

## 抽卡规则（0.5 已接入）

- **所有官方单曲初始锁定**。`Game.owned_singles` 为空时，6 首全部显示「未解锁」，不播试听、不加载真实曲绘；点击「抽卡解锁」直接进入抽卡大厅。
- **金 3% / 紫 15% / 蓝 82%**。50 抽硬保底为金色结果；每 10 抽至少产出 1 个紫色或金色结果（前九抽均为蓝色时，将第十抽提升为紫色）。
- **金色结果仅产出未拥有的官方单曲**；6 首全部获得后，重复的金色结果转换为 100 残页。
- **紫色结果产出未拥有的收集品**；收集品全部收集后，重复的紫色结果转换为 20 残页。紫色槽位仍显示「收集品」，不会变为「残页」。
- **蓝色结果给予 5 残页**。大厅设有「残页兑换 100」按钮：100 残页可兑换 1 个未拥有收集品；收集品全部收集后，按钮将拒绝兑换。
- **价格占位**：单抽 1000 Kcoin，十连 9000 Kcoin。单抽播放完整 8 秒演出；十连沿用同一开场，进入法阵后点击推进 10 次，查看结算页后返回大厅。
- 存档新增：`owned_singles`、`gacha_pity`、`fragments`。旧存档缺少这三个字段时仍可读取，默认全锁定 / 0 保底 / 0 残页。

卡池配置在 `content/gacha/trial_pool.json`，运行时会读 `rates / pity / price / singles`；配置缺失时退回 6 首官方单曲和上面的默认值。原始文件备份在 `E:\乌羽世界\build\gacha_trial_backup_20261207`。

## 抽卡大厅与演出回跳

- 大厅场景：`scenes/gacha.tscn` / `scripts/gacha.gd`。显示 Kcoin、残页、保底进度、6 首池、单抽/十连按钮、最近抽取记录。
- 单抽：`Game.gacha_pull(1)` 先扣费、结算、写存档，再把结果放进 `Game.gacha_pending_result`，跳 `scenes/gacha_test.tscn`。
- 演出结束：点击 / 空格 / 回车返回大厅；第一次点击将跳过剩余演出，第二次点击才返回。`Esc` 不再直接退游戏。
- 十连：`Game.gacha_pull(10)` 一次结算 10 条，然后同样跳 `scenes/gacha_test.tscn`；前半段与单抽完全一致。进入法阵后每次点击推进一个结果，共 10 次；右上角设有「跳过 · 查看全部结果」，可直接进入结算。10 个结果全部查看后，显示本次获得的 10 张结果及金/紫/蓝数量与残页总数，再次点击返回大厅。十连结果按稀有度从高到低陈列，因此第一个法阵始终为本次最高稀有度。仅金色结果叠加金色光环 / 点亮爆发与 CRT，紫色和蓝色结果不叠加。
- `gacha_test.tscn` 仍然可以单独跑测试：`1/2/3` 切换金/紫/蓝，`R` 重播，`Esc` 退出；没有 pending 结果时不会出现「继续」逻辑。

## 开发者增加 Kcoin

开机页打开「本机诊断」面板后，点击「增加 Kcoin +10000（当前 N）」可增加 10,000 Kcoin，并立即写入存档。按钮仅出现在诊断面板中，玩家界面不可见；添加完成后可直接返回抽卡大厅测试单抽或十连。

## 自检

```
E:\乌羽世界\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\乌羽世界\乌羽世界-godot" --quit-after 240 res://tools/check_gacha_trial.tscn
E:\乌羽世界\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\乌羽世界\乌羽世界-godot" --quit-after 240 res://tools/check_gacha_flow.tscn
E:\乌羽世界\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path "E:\乌羽世界\乌羽世界-godot" --quit-after 180 res://tools/check_gacha_ten.tscn
```

`check_gacha_trial` 检查章节/单曲/自定义包数量、gate 引用、池子只含官方单曲；`check_gacha_flow` 会临时改内存状态跑十连和 50 抽保底，结束后还原真实存档；`check_gacha_ten` 使用 10 条模拟结果验证最高稀有度优先、点击推进、跳过结算和汇总界面。

## 现在还是占位的东西

- 中心物品槽目前只写「单曲 / 收集品 / 残页」，正式接入时替换为曲绘、收集品图标或残页图标。
- 右上角「稀有度 / 金」是调试标签，正式版可去掉。
- 蓝色残页目前也走完整法阵，正式版可以缩短成更轻的版本。
- 十连结束回大厅后，抽卡记录仍为文本形式；10 张卡的陈列在演出内的结算页完成。
- 抽卡价格、概率和保底是否长期保留尚未最终确定，`trial_pool.json` 仍是占位数值。

## 截图 / 预览

- `tools/shot_singles_trial.png`（全锁定）
- `tools/shot_singles_owned.png`（一首已解锁）
- `tools/shot_custom_pack.png`（自定义曲目空包）
- `tools/shot_gacha_lobby.png`（抽卡大厅）
- `tools/shot_gacha_results.png`（十连结果格）
- `tools/shot_gacha_pending_gold.png`（真实结果注入后的金单曲演出）
- `tools/shot_gacha_ten_gold.png`（十连第一个法阵，最高稀有度，金色光环常驻）
- `tools/shot_gacha_ten_gold_burst.png`（金色法阵点亮瞬间的爆发）
- `tools/shot_gacha_ten_blue.png`（十连蓝色法阵，不叠 CRT）
- `tools/shot_gacha_ten_last.png`（十连第 10 个）
- `tools/shot_gacha_ten_summary.png`（十连结算：10 张结果 + 总数）
- `tools/shot_gacha_01_data.png`
- `tools/shot_gacha_01b_card.png`
- `tools/shot_gacha_02_claw.png`
- `tools/shot_gacha_02b_claw_full.png`
- `tools/shot_gacha_03_ink.png`
- `tools/shot_gacha_04_purple.png`
- `tools/shot_gacha_05_gold.png`
- `tools/shot_gacha_06_blue.png`
- `tools/gacha_preview_loud.mp4`（8 秒，带混音）
