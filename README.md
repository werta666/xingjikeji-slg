# 演化边陲 · Frontier of Evolution

一个用 **Godot 4** 开发的 2.5D 异星文明演化模拟经营游戏。
一句话概括：**《庄园领主》式的自由建城 + 卡牌抽卡升级 + 《冰汽时代》式的生态灾难，最后演化成人类 / 纯科技虫族 / 纯虫族 / 混血文明，打下 AI 主城就算赢。**

| 项目信息 | 内容 |
| --- | --- |
| 引擎版本 | Godot **4.7 标准版**（GDScript，**不需要** .NET / C# 版） |
| 渲染方式 | GL Compatibility（老显卡、核显也能跑） |
| 分辨率 | 1280 × 720，窗口可自由缩放 |
| 编程语言 | 纯 GDScript（`.gd`） |
| 仓库体积 | 约 **12 MB**（含全部贴图、模型、音效） |
| 当前分支 | `main` |

> 第一次接触这个项目的朋友，请直接跳到 [三分钟把游戏跑起来](#三分钟把游戏跑起来)。

---

## 一、这是个什么游戏

你在一片随机生成的异星大陆上落地，从 6 个居民、几根木头开始：

1. **建城**：鼠标左键在地面自由落位盖建筑（不需要对齐格子），建筑会自动连路、占地、产出资源。
2. **抽卡**：底部有 5 张手牌，花金币抽 1~5 费的「文明卡」——资源补给卡、建筑蓝图、武器、军团单位。
3. **演化**：每张卡都带「科技」或「虫族」倾向，攒够倾向点后文明会**定型**：
   - 人类白板开荒 → 纯科技 T5 / 纯虫族 T5 / 混血科技虫族（双 T3）
   - 定型后解锁对应种族的终极建筑、武器和兵种，走另一条线就再也回不去了。
4. **活下来**：每 55 秒来一次生态大事件（孢子风暴 / 极寒暴雪），会封水、减产、掉士气。
5. **打仗**：造武器 → 训练常备军团（上限 14 队）→ 全选右键，先清掉地图上的守矿野怪，最后**攻陷 AI 主城**通关。

### 已实现的核心系统

| 系统 | 说明 | 代码位置 |
| --- | --- | --- |
| 随机大陆 | 256 × 256 格无缝地貌，10 种地形（深水/净水/泉眼/草甸/沃土/森林/煤层/沼泽/山地/土路） | [pixel_world.gd](scripts/world/pixel_world.gd) |
| 水资源 | 净水作为独立资源参与产出、断水、寒潮破冰 | [game_state.gd](scripts/autoload/game_state.gd) |
| 双轨卡牌 | 1~5 费卡池，抽卡 / 三合一升星 / 商店刷新 | [card_database.gd](scripts/autoload/card_database.gd) |
| 文明演化 | 科技 / 虫族双轨点数，四种文明形态与科技上限 | [game_state.gd](scripts/autoload/game_state.gd) |
| 生态大事件 | 孢子风暴、极寒暴雪，55 秒节拍 + 倒计时 UI | [game_hud.gd](scripts/ui/game_hud.gd) |
| 实体居民 | 劳工、商队、野怪会在地图上真实走动、被猎杀、被防御塔击杀 | [pixel_world.gd](scripts/world/pixel_world.gd) |
| 军团战斗 | 编队、武器切换、RTS 式圈选与右键攻击 | [pixel_world.gd](scripts/world/pixel_world.gd) |
| 动态市场 | 木材/煤炭/生物质/净水四种大宗商品价格浮动 + 限时商队订单 | [game_state.gd](scripts/autoload/game_state.gd) |
| 编年史存档 | 通关记录写入本地 `user://evolution_frontier_chronicle.json` | [game_state.gd](scripts/autoload/game_state.gd) |

### 操作方式

| 操作 | 按键 |
| --- | --- |
| 移动镜头 | `W` `A` `S` `D` 或 按住鼠标中键拖拽 |
| 缩放 | 鼠标滚轮 |
| 旋转视角 | `Q` / `E` |
| 选择 / 建造 | 鼠标左键 |
| 单位指令（移动/攻击） | 鼠标右键 |
| 暂停 | `空格`（HUD 上的暂停按钮同效） |

---

## 二、三分钟把游戏跑起来

1. **装引擎**：去 [godotengine.org](https://godotengine.org/download) 下载 **Godot 4.7 标准版**（文件名里**没有** `mono` 的那个）。绿色免安装，解压就能用。
2. **拉代码**：
   ```bash
   git clone https://github.com/werta666/fanren-SLG.git
   ```
3. **打开项目**：启动 Godot → 项目管理器 → 右上角「导入」→ 选中仓库里的 `project.godot` → 「导入并编辑」。
   - 第一次打开会自动导入素材，**等进度条跑完**（大概几十秒），之后就不会再等了。
4. **运行**：按 `F5`。游戏会从标题页启动：
   `标题页 → 开局配置页（选领主/种族倾向/难度/地图种子） → 主战场`

> ⚠️ 如果打开后提示报错、贴图全是灰色方块：关掉 Godot，把项目里的 `.godot` 文件夹整个删掉，再重新打开项目即可。
> `.godot` 是缓存目录，删了不会丢任何东西（它本来也不在仓库里）。

---

## 三、项目目录

```
evolution-frontier-mvp/
├── project.godot              # 项目总配置：窗口尺寸、自动加载脚本、启动场景
├── export_presets.cfg         # Windows 打包预设（队友共用同一套导出设置）
├── .gitignore                 # 禁止上传清单（缓存 / 成品 / 系统垃圾）
├── .gitattributes             # 强制统一换行符，防止贴图被 Git 改坏
│
├── scenes/                    # 场景文件（.tscn）
│   ├── ui/
│   │   ├── title_screen.tscn      # 启动页（游戏入口）
│   │   └── setup_screen.tscn      # 开局配置页
│   └── world/
│       ├── main_game_25d.tscn     # ★ 当前真正在玩的主战场（2.5D 像素世界）
│       └── main_game.tscn         # 早期 3D 版本，保留做参考，不在主流程里
│
├── scripts/                   # 全部 GDScript 源码
│   ├── autoload/              # 全局单例（游戏一启动就存在，跨场景共享数据）
│   │   ├── game_state.gd          # 经济、卡牌、演化、危机、军团、存档（核心中的核心）
│   │   ├── card_database.gd       # 全部卡牌数据表（加新卡改这里）
│   │   └── audio_manager.gd       # 轻量音效播放器
│   ├── ui/
│   │   ├── game_hud.gd            # 主界面 HUD：手牌、资源条、小地图、弹窗（最长的文件）
│   │   ├── title_screen.gd        # 标题页逻辑
│   │   ├── setup_screen.gd        # 开局配置页逻辑
│   │   └── ui_theme_builder.gd    # 用代码生成"古铜羊皮"九宫格 UI 主题
│   └── world/
│       ├── pixel_world.gd         # 像素地图、居民、商队、野怪、军团战斗（最长 3000+ 行）
│       ├── terrain_builder.gd     # 3D 版地形生成器（配合旧的 main_game.tscn）
│       └── strategy_camera.gd     # 斜 45° 策略镜头
│
└── assets/                    # 所有美术 / 音频素材
    └── README.md              # ★ 素材目录说明书，换图前请先看这个文件
```

**改东西前先记住这三条对应关系：**

- 改**数值/规则**（价格、产出、危机时长）→ `scripts/autoload/game_state.gd`
- 改**卡牌**（新卡、费用、效果、插画）→ `scripts/autoload/card_database.gd`
- 改**界面**（按钮、面板、弹窗）→ `scripts/ui/game_hud.gd`
- 改**地图/单位行为** → `scripts/world/pixel_world.gd`

---

## 四、素材怎么看、怎么换

全部素材按**用途**分好了文件夹，详细说明见 **[assets/README.md](assets/README.md)**。速查：

| 文件夹 | 放什么 |
| --- | --- |
| `assets/art/` | 大图：标题背景、文明立绘、危机插画、卡面插画（512×512） |
| `assets/terrain/` | 地形无缝贴图（512×512） |
| `assets/sprites/` | 建筑 / 单位 / 商队的单体精灵图 |
| `assets/sheets/` | 行走序列帧精灵表（576×288、512×256） |
| `assets/pixel/` | 64×64 像素图标（小地图、建造列表用） |
| `assets/ui/` | 九宫格面板、按钮底板、卡牌框 |
| `assets/ui/icons/` | 32×32 资源与功能图标 |
| `assets/models/` | 3D 建筑与单位模型（`.glb`） |
| `assets/audio/` | 6 个音效 |
| `assets/shaders/` | 地形、植被摇摆、UI 流光、暗角 |

---

## 五、两个人怎么一起开发

### 每天开工前

```bash
git pull          # 先拉队友的改动，别在自己的旧版本上改
```

### 改完东西提交

```bash
git status                    # 看看改了哪些文件（重点确认没有 .godot/ 和 .exe）
git add 具体文件名             # 建议逐个文件加，别用 git add .
git commit -m "说明这次改了什么"
git push
```

提交信息建议写成「区域: 做了什么」，例如：

- `卡牌: 新增 4 费混血熔炉并接入卡面插画`
- `HUD: 修复小地图点击偏移`
- `地形: 调整沼泽贴图接缝`

### 分工建议（避免互相踩脚）

| 谁做 | 主要改的文件 |
| --- | --- |
| 数值 / 玩法 | `scripts/autoload/game_state.gd`、`card_database.gd` |
| 界面 / UI | `scripts/ui/`、`scenes/ui/`、`assets/ui/` |
| 地图 / 战斗 | `scripts/world/`、`assets/terrain/`、`sprites/` |
| 美术 | 只动 `assets/`，不动脚本 |

> **最容易冲突的文件**：`game_hud.gd`（82 KB）和 `pixel_world.gd`（141 KB）。
> 这两个文件尽量**不要两个人同时改**，约定好谁负责，改之前先说一声。

### 如果冲突了怎么办

先别慌，也**别乱删文件**。把冲突的文件发给对方看一眼，或者直接：
```bash
git checkout --theirs 冲突文件名   # 用对方的版本
git checkout --ours   冲突文件名   # 用自己的版本
```
（更稳妥的做法：改之前先 `git pull`，冲突概率能降 90%。）

---

## 六、这些东西千万不要上传

`.gitignore` 已经帮你拦住了，这里用大白话再列一遍（**红色线，别越**）：

| 不要上传 | 原因 |
| --- | --- |
| `.godot/` 文件夹 | 引擎缓存，11 MB，每次打开都会变，传上去必冲突 |
| `*.exe` / `*.pck` / `build/` | 打好的游戏包，属于成品，谁要谁自己导出 |
| `export_credentials.cfg` | 导出签名密钥，泄露有风险 |
| `Thumbs.db`、`Desktop.ini`、`.DS_Store` | 系统垃圾文件 |
| `.zip` / `.7z` 压缩包 | 素材请直接放文件夹，别打包上传 |

而下面这些**必须上传**（别手滑删掉）：

- `project.godot`、`export_presets.cfg`
- `scenes/`、`scripts/` 全部源码
- `assets/` 全部素材
- 素材旁边的 `*.import`（导入设置）和脚本旁边的 `*.uid`（唯一 ID）

---

## 七、常见问题

**Q：贴图这么多，GitHub 放得下吗？会不会要花钱？**
放得下，而且免费。实测数据：

| 指标 | 本项目 | GitHub 限制 |
| --- | --- | --- |
| 仓库总大小 | **12 MB** | 建议单仓库 < 1 GB |
| 最大单个文件 | **1.5 MB**（`bg_title.png`） | 单文件硬上限 100 MB |
| 素材文件数 | 227 个 | 无实际限制 |

也就是说，**现在离 GitHub 的红线还差 80 多倍**，完全不需要 Git LFS，也不需要把贴图拆出去单独传。

**Q：那要不要额外复制一份贴图给朋友？**
不需要复制。**GitHub 仓库本身就已经是一份完整的素材备份**——朋友 `git clone` 下来，`assets/` 里的 227 个文件一个不少。
反过来，如果在本地再复制一份 `assets_copy/`，两份图会逐渐不一致（你换了图，朋友改的那份还是旧的），这是团队协作里最典型的踩坑方式。
真要防丢，正确做法是导出压缩包放到网盘（**不要放进仓库**）：
```powershell
Compress-Archive -Path assets -DestinationPath "D:\备份\evolution_assets_备份.zip"
```

**Q：以后素材涨到几百 MB 怎么办？**
那时候再上 Git LFS，一条命令的事（现在完全不用）：
```bash
git lfs install
git lfs track "assets/**/*.png" "assets/**/*.glb" "assets/**/*.wav"
git add .gitattributes
```

**Q：`.import` 和 `.uid` 文件是什么，能删吗？**
不能删。`.import` 记录每个贴图的压缩方式、过滤模式；`.uid` 是 Godot 4.4+ 给脚本发的身份证。删了会导致「贴图变糊」或「脚本引用丢失」。它们很小（1 KB 级），必须一起提交。

**Q：为什么我这边画面和队友的不一样？**
检查两件事：① 是不是没 `git pull`；② 是不是有人改了 `assets/**/*.import` 却没提交。

**Q：游戏存档在哪？**
不在仓库里，在系统用户目录：Windows 是 `%APPDATA%\Godot\app_userdata\演化边陲 · Frontier of Evolution\`。换电脑不会同步，属正常。

---

## 八、当前进度与接下来

**已经能玩的完整闭环**：开局配置 → 落地建城 → 抽卡升星 → 演化定型 → 造武器练兵 → 清野怪 → 攻陷 AI 主城 → 通关结算 + 写编年史。

**已知待改进**（欢迎认领）：

- [ ] `project.godot` 里的项目描述还写着「128x128 大陆」，实际代码是 256×256，需要同步
- [ ] `assets/fonts/`、`assets/themes/` 是空目录（Git 不跟踪空目录，队友拉下来会没有），后续放字体和主题时再补
- [ ] `main_game.tscn`（3D 旧版）已不在主流程，可考虑归档或删除，减少维护负担
- [ ] `game_hud.gd`（82 KB）与 `pixel_world.gd`（141 KB）过长，适合拆分成多个子模块
- [ ] 缺少年度化的存档/读档入口（现在只有通关编年史）

---

## 九、协议

目前未指定开源协议。若打算公开传播，建议补一个（个人学习项目常用 [MIT](https://choosealicense.com/licenses/mit/)）。
素材与代码版权归项目作者所有，未经允许请勿商用。
