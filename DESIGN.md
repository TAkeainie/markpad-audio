# MarkPad 设计说明（给要改它的人 / AI）

> 这份文档不进压缩包，是给"下一个动这个代码的人"看的。
> 先读这一页，比自己翻 2400 行 HTML 快得多。

---

## 1. 它是什么

**用一首曲子做时间轴，把人耳判断出来的段落边界记录下来，再换算成 After Effects / Blender 能直接用的帧号。**

一句话：**听歌切段 → 记完成度 → 交出两边的首尾帧。**

### 它刻意不是什么

- **不是音频编辑器**。不改音、不剪音、不做母带。
- **不是节拍检测器**。不做 BPM 分析、不做自动切分。
  这不是技术限制，是产品判断：MAD 的卡点是**从几百个拍子里挑出来的十几个**，
  挑哪几个取决于"这一下要切还是要甩"，属于剪辑意图，自动检测给不了。
  工具只负责把人的判断**记住并算准**（帧号、半开区间、完成度）。
- **不是给观众的成品工具**。没有导出视频的链路，它只产出数据和表。
- **不做云端**。数据全在本机浏览器里。

这条边界很重要：一旦开始加"自动检测鼓点""AI 自动切段"，它就会变成另一个产品，而且会把这个工具最值钱的确定性（人说了算）弄丢。

---

## 2. 谁在用、怎么用

用户是同时用 AE 和 Blender 做音乐同步动画的人。真实流程：

1. 在 MarkPad 里加载曲子，边听边打**段落点**（A）——歌的结构边界
2. 结构清楚后，在短促的鼓点处打**密集点**（S）——"卡点"
3. 相邻两个 A 之间自动成为一个**小段**；跨多个 A 的区间可以拉成**大段**，把小段收进去
4. 每段标 未做 / 在做 / 已完成，靠列表和色带看进度
5. 做到哪段，就把那段的**首帧 / 尾帧 / 帧数**抄进 AE 或 Blender（或导出 CSV / cues.json）

所以：**时间必须精确到毫秒，帧必须和两边的软件对得上，列表必须能一眼看出欠了什么。**

---

## 3. 数据模型（改之前必须懂）

### 3.1 标记 marker

```js
{ id: string, type: 'A' | 'B', t: number /* ms 整数 */, label: string }
```

- `type: 'A'` 在界面上叫**段落点**，快捷键 A
- `type: 'B'` 在界面上叫**密集点**，快捷键 S（历史原因：内部类型一直叫 B，改显示不改数据，避免旧工程失效）
- 只有 `t`，没有长度。标记是**点**。

### 3.2 段 segment

```js
{ id: string, a: markerId, b: markerId, state: 'todo'|'doing'|'done', name: string }
```

**段不存起止时间**，只存两个标记的 id。时间永远是现算的：

```js
segTimes(st, seg) // → {s, e}，按 id 查标记，按时间排序返回
```

好处：拖动标记，段自动跟着走，不需要同步两份时间。

### 3.3 大段 / 小段：是**派生**的，不存盘

```js
aOrder(st)          // A 标记按时间排序后的 id → 序号
segSpan(st, seg)    // 段的 A 序号范围 {lo, hi}
segKind(st, seg)    // hi - lo >= 2 ? 'big' : 'small'
bigChildren(st, big)// 完全落在 [lo, hi] 内的小段，按起点排序
bigState(st, big)   // 大段状态（算出来的）
```

**大段的状态是算的，不能手改**：

- 收纳的小段里，**全都没做**（或一个都没有）→ `todo`
- 小段**全都在**（数量 = hi - lo）且**全部完成** → `done`
- 其余 → `doing`

> 用户明确要求"缺的小段不用补"。所以缺一段就永远到不了 done——这是**有意的**，不是 bug。

### 3.4 不变量（改代码时别破坏）

1. 段永远连接**两个 A 标记**，不会连接 B
2. 同一个 A 对不会建两段（`makeSegment` 里判重）
3. A 标记之间不能互换顺序：**拖动时会拦**（见 4.4），否则大小段归属会静默变化
4. 段的层级关系**每次渲染现算**，落盘时不存在父段字段
5. 删除标记会连带删除引用它的段（`removeMarker`）

---

## 4. 时间与帧的约定（最容易改错的地方）

### 4.1 内部只用毫秒整数

任何时间都是 `Math.round()` 过的整数毫秒。**没有浮点秒**在状态里流动。显示时才格式化。

### 4.2 帧换算

```js
frameAt(ms, fps, base) = Math.round(ms * fps / 1000) + base
```

- `Math.round` = 四舍五入（用户体验过，认可）
- `base`：AE 从 0 开始，Blender 从 1 开始 → 界面上"帧号起点"下拉
- 换 base **只改编号，不改帧数**

### 4.3 段是半开区间

```
[startMs, endMs)   →   首帧 = frameAt(startMs), 尾帧(不含) = frameAt(endMs)
帧数 = endFrame - startFrame
尾帧(含) = endFrame - 1
```

用户的原话："末尾标记点属于下一段的首帧"。所以 **帧数 = 尾帧 − 首帧**，不是 +1。

副作用（有意保留）：两个点落在同一帧内会算出 **0 帧**。如果要改，钳在 `segFrames` 里，别在渲染层改。

### 4.4 拖动段落点不能越过邻居

在 `pointerdown` 时记下左右邻居：`drag.lo = 前一个 A 的 t + 1`，`drag.hi = 后一个 A 的 t - 1`；`pointermove` 里超界就不动 + 提示。

**为什么**：段落点一旦互换顺序，所有小段/大段的归属都会静默改变，用户完全看不出来发生了什么。

---

## 5. 架构

单文件 `index.html`：CSS → HTML → 一个 `<script>`。脚本内部分五块，**顺序不要随便动**：

```
1. LOGIC BEGIN … END   ← 纯函数，无 DOM、无 bpy 式的全局依赖
2. 状态                ← S（数据）、ui（界面状态）、view（视窗）
3. 音频与播放          ← ensureStretch / position / tick
4. 绘制                ← paintWave / paintOverview / drawLive
5. 列表与交互          ← renderSegList / 事件绑定
```

### 5.1 LOGIC 块是给测试用的

`// #### LOGIC BEGIN` 和 `// #### LOGIC END` 之间**只能放纯函数**（入参出参，不碰 DOM、不碰全局 S）。

测试脚本会把这两行之间的代码抽出来丢进 Node 的 `vm` 里跑断言。**如果你在里面加了 DOM 依赖，测试会静默失效**——这是这个项目最重要的可维护性约定。

### 5.2 三套重绘入口（性能核心）

| 入口 | 做什么 | 什么时候用 |
|---|---|---|
| `drawAll()` | 重建静态层 + 贴图 | 数据/视窗变了 |
| `drawLive()` | 只贴静态图 + 画播放头 | 每帧、播放中 |
| `queueCanvas()` / `queueLive()` | 合并到下一个 rAF | 拖动、滚轮等高频事件 |

静态层：`paintWave` 把波形、空档斜纹、段落色块、标记、刻度画进一张离屏 canvas（`staticCv`），之后每帧只是 `drawImage`。

**红线：任何 pointermove / wheel 里都不许直接调 `drawAll()`。** 必须走 `queueXxx`，否则高刷鼠标一秒能触发几百次全量重绘（这个坑踩过）。

### 5.3 画布固定 1× 像素

```js
effDpr() = Math.min(devicePixelRatio, HI ? 2 : 1)
```

**这是本工具最大的一次性能修复。** 在 2× 高分屏上，按设备像素建画布会让"重建+贴图"从 1.4ms 涨到 65ms（46 倍）。现在的默认值是 1×（视觉上略软），想要清晰勾"高清"。

**红线：不要把默认改回 devicePixelRatio。**

### 5.4 时间码用 DOM，不用 canvas

刻度文字放在 `#rulerLabels`（绝对定位的 `<span>`，`pointer-events:none`），因为 DOM 文字在任何 DPR 下都是清晰的，而 canvas 文字会跟着画布的降采样糊掉。

波形可以糊，时间码不行——用户明确要求过。

### 5.5 播放跟随是"翻页"，不是连续滚动

```js
followPlayhead(t)  // t 超过视窗 94% 才翻一页，翻完播放头回到中间
```

连续滚动要求每帧重建静态层，而播放头又不动，抖动会非常明显（试过，用户否了）。翻页时**只重建那一帧**。

---

## 6. 音频引擎（最曲折的一段历史）

### 6.1 试过、否掉的方案

| 方案 | 结果 |
|---|---|
| `AudioBufferSourceNode.playbackRate` | 变速变调 + 浏览器取样器粗糙，慢放明显"变粗" |
| 预渲染 + 双二阶低通预滤波 | 高频压下去了，但整体发闷 |
| 预渲染 + 64 抽头多相 sinc（Blackman-Harris） | 音质达标（拟合残差 −130dB），但**音高跟着降八度**，用户："女声变男声" |
| 自写 WSOLA 时间伸缩 | 保调成功，但真实音乐上"嗡嗡"声盖人声、颗粒感 |
| **Signalsmith Stretch（WASM + AudioWorklet）** | **采用** |

结论写下来给后来人：**不要试图手写时间伸缩去对标 Rubber Band。** 直接上现成库。

### 6.2 现在的实现

```js
ensureStretch()  // SignalsmithStretch(actx()) → 节点，addBuffers(PCM)
play()           // node.schedule({active:true, input, rate})
position()       // node.inputTime ×1000，两次更新之间用墙钟 × rate 外推
```

- `setUpdateInterval(0.05)` + 外推：`inputTime` 更新没那么频繁，不外推播放条会一格一格跳
- `seek` / `setRate` 里 `schedule` **必须带 `active: true`**，否则节点会被停掉

### 6.3 一个绕不开的硬限制

**AudioWorklet 在 `file://` 下加载不了**（opaque origin，Blob 和同目录文件都被拒）。所以：

- 双击 `index.html` → 只能 1× 播放（自动降级，并提示用 vbs 启动）
- 双击 `启动 MarkPad.vbs` → 起本地服务 → `http://127.0.0.1:8765` → 完整功能

任何"让它在 file:// 下也能变速"的想法，都要先解决这个限制；目前唯一现实的路是本地服务或打包成 exe（自定义协议）。

---

## 7. 持久化

| 东西 | 存在哪 | 键 |
|---|---|---|
| 标记 / 段 / 设置 | `localStorage` | `markpad.v2` |
| 音频原件 | `IndexedDB` | 库 `markpad-files`，键 `audio` |
| 工程文件 | 用户手动导出 | `markpad-project.json` |

**坑**：localStorage / IndexedDB 按 **origin** 隔离。`file://` 和 `http://127.0.0.1:8765` 是两套存储；换端口也是。所以：

- 启动脚本要**优先复用**已运行的实例（`serve.ps1` 会先探测 8765），否则端口一变数据就"消失"
- 载入工程后自动 `restoreAudio()`，从 IndexedDB 把音频装回来

---

## 8. 想加东西时，改哪里

| 需求 | 落点 |
|---|---|
| 加一个标记类型（比如 C） | `addMarker` 不用改（type 是字符串）；改 `renderBList` 一类列表 + 键位 + `mkdot` 样式 |
| 加导出格式 | 抄 `aiPayload()` / `exportRows()`；纯函数放 LOGIC 块 |
| 加一个视图模式 | `S.mode` 只有 `ms`/`tc`，扩成数组；`showT()` 是唯一出口 |
| 加筛选维度 | `renderSegList` 里的 `pass()` 是唯一入口 |
| 改快捷键 | `keydown` 里的 `switch`；注意输入框里不要触发（已有判断） |
| 换音频引擎 | 只需要改 `ensureStretch` / `play` / `pause` / `seek` / `position` 五个函数 |

**改完记得同步 `aiPayload().conventions`**——那是给外部 AI 看的契约，字段含义变了要跟着改。

---

## 9. 怎么验证（别只看一眼就交）

这个项目的测试都是"外挂"的，不进产品：

1. **纯函数**：抽出 LOGIC 块，`vm.runInContext` 后在 Node 里断言
   - 帧换算、半开区间、时码往返（24/25/30/60fps）
   - 大小段判定、大段状态推导（全未做 / 部分存在 / 全完成 / 缺一段）
   - 空档、覆盖、CSV 转义
2. **交互**：无头 Edge + CDP，用 `PointerEvent` / `KeyboardEvent` 合成事件
   - 左键定位、右键平移、滚轮缩放、拖标记、A 不越界
   - 播放条连续性（每 25ms 采样，看单步是否 ≈ 12.5ms）
3. **音频**：`OfflineAudioContext` 里跑一遍 Signalsmith，量输出主频是否等于源主频（保调）
4. **打包**：解压 → 双击 vbs → 探测端口 → 请求 `index.html` 是否为 200

改动前后跑一遍，尤其是 3 和 4。

---

## 10. 已知限制（诚实清单）

- 变速音质不如 Sonic 的 Rubber Band（Signalsmith 是同类简化版）
- 0.5× 时整段 PCM 会进 wasm 内存，长曲（>5 分钟）内存占用明显
- 端口被别的程序占死（8765–8772 全占）会起不来
- 没有多文件/多工程管理，一次一首
- 撤销只有 100 步，且不跨刷新
- 中文路径、中文文件名都测过，没问题；但**启动脚本必须纯 ASCII**（VBScript / PowerShell 5.1 按 ANSI 读文件，中文注释会把脚本解析坏——踩过两次）

---

## 11. 如果重写，我会怎么改

1. **拆文件**：`logic.js`（纯函数，可测）+ `ui.js` + `audio.js`，现在全塞一个 HTML 是为了"单文件好拷"，代价是改起来要跳。
2. **状态集中**：现在 `S` / `ui` / `view` / `play` 四个可变对象散着，加一个 `commit(mutator)` 统一收口会更好（现在靠 `render()/save()` 手动调用）。
3. **渲染层加脏标记**：现在靠"记得调 drawAll"来保证一致，容易漏。改成 `S.dirty = true` + 统一调度。
4. **测试进仓库**：现在是临时脚本，应该留成 `tests/` 长期可跑。

---

## 12. 周边

- `cues.json` → `tools/cuesheet/blender_cuesheet.py`：按段生成 Blender 场景 + 音轨 + scene strip
- `markpad-ai.json` → `ai-reader.html`：给拿到数据的人看的查看器，能直接生成提示词
- `说明.txt`：给最终用户的，不含实现细节
