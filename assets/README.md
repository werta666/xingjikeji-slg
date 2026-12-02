# assets · 素材目录说明书

> 这个文件夹放的是游戏的**全部美术、音频、3D 模型和着色器**。
> 换图、加图之前先花两分钟看完这份说明，能避免 90% 的「拉下来是灰方块」「贴图糊了」的问题。

当前统计：**12 个子目录，共 227 个素材文件（含导入设置），合计约 11.7 MB。**

---

## 一、快速对照表

| 我想改的东西 | 去这个文件夹 |
| --- | --- |
| 标题页大背景、文明立绘、生态灾难插画、卡面插画 | [`art/`](#art--大图与插画) |
| 地面、水、沼泽、矿脉的纹理 | [`terrain/`](#terrain--地形贴图) |
| 建筑、单位、商队、野怪的样子 | [`sprites/`](#sprites--单体精灵图) |
| 单位/居民的行走动画帧 | [`sheets/`](#sheets--序列帧精灵表) |
| 小地图上的方块图标、建造列表缩略图 | [`pixel/`](#pixel--64x64-像素图标) |
| 面板底框、按钮底板、卡牌边框 | [`ui/`](#ui--界面框体与按钮) |
| 资源图标（木头/煤炭/净水/士气…） | [`ui/icons/`](#uiicons--32x32-功能图标) |
| 3D 模型（旧 3D 版在用） | [`models/`](#models--3d-模型) |
| 音效 | [`audio/`](#audio--音效) |
| 屏幕暗角、植被摇摆、地形混合、UI 流光 | [`shaders/`](#shaders--着色器) |

> 另外根目录还有一个 `asset-manifest.json`，它是**素材来源与版权台账**，不是游戏素材，加新图时建议顺手补一条记录。

---

## 二、逐目录说明

### `art/` — 大图与插画
共 10 张，约 6.9 MB，是仓库里体积最大的目录。

| 文件 | 尺寸 | 用途 |
| --- | --- | --- |
| `bg_title.png` | 1280×720 | 标题页主视觉背景 |
| `civ_tech.png` / `civ_swarm.png` / `civ_techzerg.png` | 800×600 | 开局页三种文明的演化预演立绘 |
| `crisis_blizzard.png` / `crisis_spores.png` | 800×600 | 极寒暴雪 / 孢子风暴 危机插画 |
| `card_furnace.png` | 512×512 | 熔炉类卡面插画（同时被多张卡复用） |
| `card_hive.png` | 512×512 | 虫族巢穴卡面插画 |
| `card_acid_blade.png` | 512×512 | 酸蚀刃卡面插画 |
| `card_exo_cannon.png` | 512×512 | 外骨骼炮卡面插画 |

> 卡面插画的路径写在 [`scripts/autoload/card_database.gd`](../scripts/autoload/card_database.gd) 里每张卡的 `art` 字段。换图不用改代码，**保持文件名不变**直接覆盖最简单。

### `terrain/` — 地形贴图
5 张 512×512 **可无缝平铺**的纹理，共约 2.4 MB。

| 文件 | 对应地形 |
| --- | --- |
| `tex_meadow.png` | 草甸 |
| `tex_water.png` | 水域 |
| `tex_swamp.png` | 沼泽 |
| `tex_coal_rock.png` | 煤层 / 岩石 |
| `tex_dirt_road.png` | 土路 |

> 这 5 张图由 `scripts/world/pixel_world.gd` 交给地形着色器混合。替换时必须**保持可无缝平铺**，否则地面上会出现明显的十字接缝。

### `sprites/` — 单体精灵图
19 张，共约 0.7 MB。命名规律：`spr_<对象名>.png`。

- 建筑：`spr_ark_hub`（方舟枢纽）、`spr_bio_hive`（生物巢）、`spr_coal_furnace`（燃煤熔炉）、`spr_hybrid_furnace`（混血熔炉）、`spr_trade_depot`（贸易站）、`spr_well_tower`（水井塔）、`spr_enemy_citadel`（AI 主城）
- 商队：`spr_caravan_human / _tech / _swarm / _techzerg`
- 单位：`spr_unit_mech`（机甲）、`spr_unit_swarm`（虫群）、`spr_unit_techzerg`（科技虫族）
- 居民：`spr_worker_human / _tech / _swarm / _techzerg`
- 场景：`spr_pine_cluster.png`（松树丛）

尺寸约定：建筑 **192×192**，商队与居民 **160×160**。

### `sheets/` — 序列帧精灵表
6 张，共约 0.8 MB，做行走/挥砍动画用。

| 文件 | 尺寸 | 内容 |
| --- | --- | --- |
| `sheet_unit_mech.png` | 576×288 | 机甲单位动作帧 |
| `sheet_unit_swarm.png` | 576×288 | 虫群单位动作帧 |
| `sheet_unit_techzerg.png` | 576×288 | 科技虫族单位动作帧 |
| `sheet_worker_human.png` | 512×256 | 人类居民行走帧 |
| `sheet_worker_tech.png` | 512×256 | 科技族居民行走帧 |
| `sheet_worker_swarm.png` | 512×256 | 虫族居民行走帧 |

> 精灵表是**横排帧序列**，换图时不要改变单帧尺寸和格子数，否则动画会错位。

### `pixel/` — 64×64 像素图标
11 张，全部 64×64，共约 0.02 MB。

- 建筑头像：`bldg_ark_hub`、`bldg_bio_hive`、`bldg_coal_furnace`、`bldg_enemy_citadel`、`bldg_hybrid_furnace`、`bldg_steam_pump`、`bldg_trade_depot`、`bldg_well_tower`
- 单位头像：`unit_mech`、`unit_swarm`、`unit_techzerg`
- 地形图集：`terrain_atlas.png`

### `ui/` — 界面框体与按钮
14 张，共约 0.5 MB。

| 文件 | 尺寸 | 用途 |
| --- | --- | --- |
| `ui_panel_frame.png` | 九宫格 | 所有弹窗 / 面板的雕花外框 |
| `ui_card_frame.png` | 九宫格 | 竖版卡牌边框 |
| `ui_minimap_frame.png` | 九宫格 | 右下角小地图外框 |
| `ui_btn_medallion.png` | 九宫格 | 圆形徽章按钮 |
| `btn_plate_gold / amber / crimson / sapphire / dark / switch.png` | 128×64 | 六色按钮底板（金 / 琥珀 / 绯红 / 蓝宝 / 暗 / 开关） |
| `hud_plate_bg.png` | — | 底部 HUD 长条底板 |
| `card_scrim.png` | — | 卡面底部渐变蒙版（压暗让文字可读） |
| `ground_shadow.png` | — | 建筑落地阴影 |
| `light_radial.png` | — | 径向光晕（灯光、选中高亮） |

> 九宫格（9-Slice）图**必须留出完整的四角**，拉伸只发生在中间，改图时别把圆角画到边缘外。
> 这套 UI 的样式由 [`scripts/ui/ui_theme_builder.gd`](../scripts/ui/ui_theme_builder.gd) 在运行时装配。

### `ui/icons/` — 32×32 功能图标
24 张，全部 32×32，共约 0.06 MB。命名规律 `ic_<含义>.png`。

- 资源类：`ic_water`（净水）、`ic_food`、`ic_wood`、`ic_coal`、`ic_biomass`、`ic_gold`
- 状态类：`ic_morale`、`ic_pop`、`ic_star`、`ic_crown`
- 功能类：`ic_build`、`ic_cards`、`ic_army`、`ic_armory`、`ic_trade`、`ic_crisis`、`ic_reroll`、`ic_menu`、`ic_lens`
- 时间与播放：`ic_sun`、`ic_moon`、`ic_play`、`ic_pause`、`ic_fast`

### `models/` — 3D 模型
13 个 `.glb`，共约 0.17 MB。仅旧版 3D 场景 `scenes/world/main_game.tscn` 使用，2.5D 主流程不依赖。

### `audio/` — 音效
6 个 `.wav`，共约 0.2 MB：
`sfx_coin`（金币）、`sfx_click`（点击）、`sfx_build`（完工）、`sfx_horn`（号角）、`sfx_hit`（战斗碰撞）、`sfx_crisis`（危机警钟）。
播放逻辑在 [`scripts/autoload/audio_manager.gd`](../scripts/autoload/audio_manager.gd)。

### `shaders/` — 着色器
4 个 `.gdshader`：

- `manor_terrain.gdshader` — 地形纹理混合
- `foliage_sway.gdshader` — 树木随风摆动
- `ui_shimmer.gdshader` — UI 流光扫过
- `vignette.gdshader` — 屏幕四角暗角

### `asset-manifest.json` — 素材来源清单
不是游戏素材，是**版权/来源台账**。记录 `art_2d`（10 条）和 `models_3d`（13 条）每个文件的来源（`ai-generated`）与授权（`project-owned`）。
以后如果引入第三方素材（买的、网上下载的、朋友给的），**请在这里补一条记录**，同时写清来源和许可证，避免以后想公开发布时说不清版权。

### `fonts/` 和 `themes/` — 目前为空
Git 不跟踪空目录，所以队友 clone 下来**不会看到这两个文件夹**，这是正常现象，不影响运行。以后要放字体或 `.tres` 主题时，直接把文件放进去再提交即可。

---

## 三、新增一张图的标准步骤

以「给新卡加一张卡面插画」为例：

1. 把图片放进 `assets/art/`，命名成 `card_<英文短名>.png`，尺寸 **512×512**、PNG 格式。
2. 回到 Godot，等右下角导入完成（或按 `Ctrl+Shift+O` 重新扫描）。
3. 打开 [`scripts/autoload/card_database.gd`](../scripts/autoload/card_database.gd)，在新卡的 `"art"` 字段填：
   ```gdscript
   "art": "res://assets/art/card_新卡英文名.png"
   ```
4. 运行游戏验卡。

**换掉已有图片**更简单：**文件名和尺寸都不变**，直接覆盖原文件，然后重启 Godot 即可，代码不用动。

---

## 四、命名规范

| 类型 | 前缀 | 示例 |
| --- | --- | --- |
| 建筑/单位精灵 | `spr_` | `spr_coal_furnace.png` |
| 动画精灵表 | `sheet_` | `sheet_worker_human.png` |
| 像素小图标 | `bldg_` / `unit_` | `bldg_bio_hive.png` |
| 卡面插画 | `card_` | `card_hive.png` |
| 地形纹理 | `tex_` | `tex_swamp.png` |
| 界面图标 | `ic_` | `ic_water.png` |
| 音效 | `sfx_` | `sfx_build.wav` |

统一用**英文小写 + 下划线**，不要用中文或空格做文件名（Windows 上没问题，但会让队友的 mac 和 Git 出各种奇怪的错）。

---

## 五、提交素材的注意事项

1. **`.import` 文件必须一起提交。** 每张图旁边都有一个同名 `.import`，记录压缩方式、是否生成 mipmap 等设置。只传图片不传 `.import`，队友看到的画质会和你不一样。
2. **不要手动改 `.import` 里的路径。** 里面的 `uid://` 和 `.godot/imported/` 路径由引擎生成。
3. **不要打包成 `.zip` 上传**，`assets/` 里请直接放散文件。
4. **体积自查**：单张图建议控制在 **2 MB 以内**、最长边 **2048 px 以内**。目前最大的 `bg_title.png` 是 1.5 MB，属于安全范围。
5. **加图后先 `git status`**，确认新增的是 `xxx.png` + `xxx.png.import` 两个文件，两者都要 `git add`。
