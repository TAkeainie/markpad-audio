# MarkPad · 音频段落标记台

> MAD 的卡点是**手工挑出来的**：哪一下要切、要甩、要停，只有做的人知道——自动检测给不了这种判断。
> 这个工具就是把这些点记下来，并换算成 **After Effects / Blender 的帧号**。

> [!NOTE]
> **开发方式**：代码由 AI 助手（DeepSeek Harness）编写与调试；需求、取舍、验收标准由作者本人决定。
> **保调变速**使用第三方开源库 [Signalsmith Stretch](https://github.com/Signalsmith-Audio/signalsmith-stretch)（MIT），
> 本仓库不含自研 DSP 算法。

边听边打两种点：

- **密集点（S）= 卡点**，标在短时间里的鼓点、重音、气口上
- **段落点（A）= 段落边界**，用来把这些卡点组织成段落

相邻两个段落点自动成为一个时间段，跨多个段落点的可以拉成大段。
每段填名字、标完成度，然后把 **首帧 / 尾帧 / 帧数** 抄进 AE 或 Blender；
卡点本身也能单独导出成一张帧号表。

纯本地运行，不联网，不需要安装任何运行时。

---

## 它解决的问题

做音乐同步的时候，通常是这样的：

1. 在播放器里反复听，记下"第 37 秒进副歌"
2. 换算成帧：37 × 24 = 888 —— 手算，或者开计算器
3. 在 AE 里新建合成，填 888；在 Blender 里填 889（因为 Blender 从第 1 帧开始）
4. 做了一半，回头找不到"哪几段做完了"

这个工具把这三件事钉在一起：**毫秒精度的标记 → 自动算两边帧号 → 进度一目了然**。

---

## 功能

- **毫秒精度标记**：`00:12.345`，点击波形任意位置定位
- **两种标记**：S = 密集点（卡点，短促鼓点/重音）、A = 段落点（段落边界）
- **时间段**：相邻两个 A 自动成段；跨多个 A 成为大段，把小段收进去（可折叠）
- **完成度**：未做 / 在做 / 已完成；大段的状态由里面的小段算出来
- **帧换算**：指定 fps 和帧号起点（AE = 0，Blender = 1），实时显示首帧 / 尾帧 / 帧数
- **时码视图**：毫秒 ⇄ `分:秒:帧` 切换
- **保调变速**：0.5×–2×，慢放找卡点，音高不变
- **导出**：工程 JSON / 给 Blender 脚本用的 `cues.json` / 段落帧号表 CSV / **卡点帧号表 CSV** / 给 AI 的 JSON
- **专注模式**：只看选中时间段里的标记

---

## 快速开始

1. 去 **Releases** 页面下载 `MarkPad.zip`，解压到任意位置
2. 双击 **`启动 MarkPad.vbs`**
3. 浏览器会自动打开 `http://127.0.0.1:8765/index.html`

不需要 git、Node、Python、管理员权限。Windows 10/11 自带的 PowerShell 和 Edge 就够了。

> **为什么不能直接双击 index.html？**
> 浏览器在 `file://` 下禁止加载 AudioWorklet，保调变速会失效。
> 直接打开仍能标注，但只能 1× 播放。启动脚本只是起一个本地静态服务，不联网、不上传任何东西。

---

## 导出格式

| 按钮 | 产物 | 用途 |
|---|---|---|
| 存工程 | `markpad-project.json` | 换机器 / 备份，可再载入 |
| 导出 cues.json | `cues.json` | 喂给配套的 `blender_cuesheet.py` 自动建 Blender 场景 |
| 导出表格 | `segments.csv` | 段名 / 首尾时码 / 首帧 / 尾帧 / 帧数 / 状态 |
| 密集点面板的「导出」 | `dense-points.csv` | 每个卡点的序号 / 毫秒 / 帧号 / 时码 / 备注 |
| 导出给 AI | `markpad-ai.json` | 自带字段说明，丢给任何 AI 分析 |

帧的约定（写在导出文件里，也写在这里）：

```
frame = round(ms * fps / 1000) + frameBase
段是半开区间 [startMs, endMs)：endFrame 属于下一段的首帧
帧数 = endFrame - startFrame
```

---

## 快捷键

| 键 | 作用 |
|---|---|
| `A` / `S` | 在播放头打段落点 / 密集点 |
| 空格 | 播放暂停 |
| `N` | 跳到下一个未完成的时间段 |
| `T` | 毫秒 / 时码 切换 |
| `1` `2` `3` | 选中的时间段改状态 |
| `Delete` | 删除选中的时间段或标记 |
| `P` | 显示帧率 / 每帧耗时 |
| `Ctrl+Z` | 撤销 |

鼠标：左键定位、右键拖动平移、滚轮缩放、拖顶部标记牌改时间（段落点不能越过相邻段落点）。

---

## 依赖与许可

| 组件 | 许可 | 说明 |
|---|---|---|
| MarkPad 本体 | MIT | 见 [LICENSE](LICENSE) |
| [Signalsmith Stretch](https://github.com/Signalsmith-Audio/signalsmith-stretch) | MIT | 保调变速，Copyright (c) 2022 Geraint Luff / Signalsmith Audio Ltd. |

两份都是 MIT，允许修改和再分发，但必须保留版权声明（见 `LICENSES.txt`）。

---

## 致谢与来源

**保调变速**

本项目使用的保调变速来自 [Signalsmith Stretch](https://github.com/Signalsmith-Audio/signalsmith-stretch)，
由其官方 Web 版（WASM + AudioWorklet）npm 包 `signalsmith-stretch@1.3.2` 取得，
`Copyright (c) 2022 Geraint Luff / Signalsmith Audio Ltd.`，MIT 许可。

该文件原样随包分发（`SignalsmithStretch.js`），未做修改，仅通过其公开 API 调用。

**代码实现**

代码在 **DeepSeek Harness（DSH）** 中由 AI 助手编写与调试完成；
需求、取舍与验收标准由作者本人决定，功能都在实机上验证过
（离线渲染测音高、无头浏览器测交互）。

**其它**

- 界面无外部依赖，不使用任何字体、图标、音频素材
- 不联网、不上报数据

---

## 已知限制

- 变速音质不如 Sonic Visualiser 的 Rubber Band（Signalsmith 是同类简化版）
- 长曲（>5 分钟）在 0.5× 时内存占用会明显上升
- 没有多工程管理，一次一首
- 端口 8765 被占用时会换到 8766–8772，**但换端口等于换存储空间**，之前的标记不会跟过来
- 只支持 Windows（启动脚本用了 PowerShell / VBScript）

---

## 开发

设计说明、数据模型、性能红线、如何测试，都在 **[DESIGN.md](DESIGN.md)**。

改之前请先读那一页——里面的"不要做"清单都是踩过坑总结的。

---

## 相关项目（同类工具）

写这个之前查过一遍，GitHub 上这类工具都是**自动生成节拍网格**：

- [BeatMarker-AEPlugin](https://github.com/samaBR85/BeatMarker-AEPlugin) —— AE 面板，自动检测 BPM，按拍铺彩色标记
- [beatMarker](https://github.com/Dszae/beatMarker) —— AE 面板，分析音频打拍点
- [Auto-Beat-Marker-Pro](https://github.com/pyksuki/Auto-Beat-Marker-Pro_After-Effects) —— AE 脚本，峰值检测 + BPM 吸附
- [Music-Markers](https://github.com/Lariatch/Music-Markers) —— Blender 插件，按 BPM + 拍号铺节拍网格

**区别不在于"谁更准"，而在于输出什么**：它们给你整首歌的拍子网格，适合对拍剪辑；
MAD 的卡点是**从几百个拍子里挑出来的十几个**——挑哪几个是剪辑判断，不是信号处理。
这个工具就是为"挑出来的那几个点"服务的：记下它、组织它、换算成两边的帧号。

如果你要的是"把每一拍都标出来"的网格，上面那些更合适。
