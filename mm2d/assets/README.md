# MagicMaze 2D 素材包（CC0 / 公有领域）

面向 **2D 俯视角、类《以撒的结合》房间制动作塔防**（Godot 4.7）的灰盒美术素材。
所有素材均来自 **Kenney（https://kenney.nl）**，授权为 **CC0 1.0 Universal（公有领域）**，可商用、无需署名。
逐文件来源与许可证见同目录 [`LICENSES.md`](LICENSES.md)，原始许可证全文见 [`licenses/`](licenses/)。

## 概览

| 项目 | 数值 |
|---|---|
| PNG 文件数 | 56 |
| 其中 16×16 单图 | 45（地块 10、角色 6、敌人 6、道具 17、图标 6） |
| 其中图集 / 精灵表 | 5（地牢图集 2、角色精灵表 1、RPG 精灵表 1、UI 精灵表 1） |
| 其中九宫格 UI 面板 | 6（48×48 / 44×44） |
| 素材总大小 | 约 **0.19 MB**（整个 `assets/` 目录 68 个文件共 197.66 KB），远低于 20 MB 上限 |
| 下载的原始 zip 总体积 | 1.72 MB（6 个包，解压校验后已删除） |
| 许可证 | 全部 CC0 1.0（公有领域），无 GPL / NC / ND / 来源不明素材 |
| 下载方式 | 全部命令行完成（`Invoke-WebRequest` / `Expand-Archive`），下载日期 2026-12-10 |

## 目录结构

```
assets/
├── LICENSES.md                       # 逐文件许可证清单（相对路径 | 素材名 | 作者 | 许可证 | 来源 URL）
├── README.md                         # 本文件
├── licenses/                         # 4 个来源包自带的原始 License.txt（CC0 全文）
├── tiles/
│   └── dungeon/                      # 地牢地块：地板 / 墙 / 门 + 完整图集 + Tiled 元数据
├── sprites/
│   ├── characters/                   # 玩家候选（法师/骑士）与 NPC（16×16 单帧）
│   ├── enemies/                      # 敌人（史莱姆/僵尸/蜘蛛/兽人/蝙蝠/幽灵，16×16 单帧）
│   └── animated/                     # 带行走帧的精灵表（Roguelike Characters / Roguelike RPG）
├── props/                            # 道具：木桶、宝箱×3、火把、烛台、桌椅、书架、梯子、栅栏、墓碑等
└── ui/                               # Pixel UI 精灵表 + 九宫格面板 + 法术/装备图标
```

## 各目录用途

### `tiles/dungeon/` — 俯视地牢地块
- `medieval_dungeon_tiles.png`：项目自绘中世纪地牢像素图集（**160×96，16×16 单格，10×6 网格，无间距**），含 6 套深浅色主题（深暗青石 / 黑曜墓石 / 苔藓古砖 / 风化石灰 / 浅砂岩砖 / 冷青圣石），每套 4 种地板变种 + 点缀 + 4 方向墙 + 门。
- `tilemap.png` / `tilemap_packed.png`：Tiny Dungeon 的**完整 132 格图集**（地板、墙、门、装饰、角色、怪物其实都在这张图里，现作兼容回退与道具基准）。
- `tileset.tsx`、`sample_map.tmx`：Tiled 的图块集定义与示例房间地图，可在 Tiled 里打开查看拼接方式。
- `floor_sand*.png`：3 种沙色地板（纯色 / 颗粒 / 阴影过渡）。
- `wall_brick_h*.png`、`wall_stone_h*.png`：4 种横向石墙，用于房间围合。
- `door_wood_*.png`：3 种木门（侧向嵌墙 1 种、正面 2 种），可直接替换门格。
- `tilesheet_info.txt`：原包说明（16×16、1px 间距、12×11 格）。

### `sprites/characters/` — 玩家与 NPC（16×16）
- `player_wizard.png`：紫袍法师（玩家候选）。
- `player_knight.png` / `player_knight_alt.png`：重甲骑士（玩家候选）。
- `npc_villager.png` / `npc_elder.png` / `npc_cultist.png`：平民、长者、兜帽法师（可做商人/法师 NPC 或敌人）。

### `sprites/enemies/` — 敌人（16×16）
- `enemy_slime.png`（史莱姆）、`enemy_zombie.png`（僵尸/干尸）、`enemy_spider.png`（红蜘蛛）、`enemy_orc.png`（绿皮兽人）、`enemy_bat.png`（蝙蝠）、`enemy_ghost.png`（幽灵）。
- 风格与地牢图集完全一致，直接放在同一 16px 网格上即可。

### `sprites/animated/` — 带行走帧的精灵表（另一套细颗粒风格）
- `roguelike_characters_sheet.png`：16×16 角色精灵表，含角色静态像、4 帧横向行走条与装备图标，可做真正的 4 向/多帧行走动画。
- `roguelike_rpg_sheet.png`：16×16 地形/建筑/家具/小生物/道具总表，用于扩展房间装饰。
- 两个 `*_info.txt` 为原包规格说明。

### `props/` — 房间道具（16×16）
- 木桶 `barrel.png`；宝箱三态 `chest_closed.png` / `chest_open.png` / `chest_locked.png`；
- 火把 `torch_wall.png`（点亮壁挂火把）、烛台 `candle_green/red/blue.png`；
- 家具与装饰：`bench.png`、`table.png`、`stool.png`、`bookshelf.png`、`anvil.png`、`ladder.png`、`fence_h.png`；
- 墓地元素：`tombstone.png`、`grave_cross.png`。

### `ui/` — 界面与图标
- `pixel_ui_sheet.png`：Pixel UI Pack 图标图集（按钮/滑条/勾选/箭头等），16×16 图标、2px 间距。
- `panel_brown.png`、`panel_brown_inlay.png`、`panel_grey.png`、`panel_white.png`、`panel_blue.png`、`panel_red.png`：九宫格面板，可直接做房间 HUD、塔防面板、商店窗口。
- 法术 / 装备图标：`icon_potion_grey/green/red/blue.png`、`icon_sword.png`、`icon_wand.png`（16×16，可做技能栏与塔的图标）。

## 精灵表 / 图集信息

| 文件 | 像素尺寸 | 帧尺寸 | 帧间距 | 网格（列 × 行） | 说明 |
|---|---|---|---|---|---|
| `tiles/dungeon/tilemap.png` | 203×186 | 16×16 | 1 px | **12 × 11**（132 格） | 带间距版，与 `tileset.tsx` 完全对应（spacing=1、外层 margin=0） |
| `tiles/dungeon/medieval_dungeon_tiles.png` | 160×96 | 16×16 | 0 px | **10 × 6**（60 格） | 项目自绘中世纪地牢 6 主题图集（每行 1 主题：4 地板变种 + 点缀 + 4 墙 + 门） |
| `tiles/dungeon/tilemap_packed.png` | 192×176 | 16×16 | 0 px | **12 × 11**（132 格） | 无间距打包版，Tiny Dungeon 兼容回退 |
| `sprites/animated/roguelike_characters_sheet.png` | 918×203 | 16×16 | 1 px | **54 × 12**（648 格） | 原包 `spritesheetInfo.txt`：TILE SIZE 16×16、MARGIN 1；左侧为角色静态像，中部为每角色横向 4 帧行走条，右侧为装备/道具图标；**精确的帧→方向/动作映射待确认** |
| `sprites/animated/roguelike_rpg_sheet.png` | 968×526 | 16×16 | 1 px | **57 × 31**（1767 格） | 地形、建筑、家具、小生物、道具总表；单格无独立命名，**具体索引语义待确认** |
| `ui/pixel_ui_sheet.png` | 538×592 | 16×16 | 2 px | **30 × 33**（990 格） | 原包说明 MARGIN 2（此处为帧间距，外层 margin=0）；栅格由图像尺寸精确推算 |

> 说明：上面的列 × 行数是按「帧尺寸 + 帧间距」对图像尺寸逐像素校验得出的（透明分隔线位置与计算一致），可直接用于 Godot `AtlasTexture` / `TileSetAtlasSource`。

### Tiny Dungeon 图集常用 tile 索引（0 基，`index = 行 × 12 + 列`）

| 用途 | tile 索引 | 已导出文件 |
|---|---|---|
| 沙色地板 | 48、49、52 | `tiles/dungeon/floor_sand*.png` |
| 横向石墙 | 36、37、57、58 | `tiles/dungeon/wall_*_h*.png` |
| 木门 | 33（侧向）、45、46（正面） | `tiles/dungeon/door_wood_*.png` |
| 壁挂火把 | 29 | `props/torch_wall.png` |
| 宝箱（关/开/锁） | 89、90、91 | `props/chest_*.png` |
| 木桶 | 66 | `props/barrel.png` |
| 角色 | 84（法师）、96/97（骑士） | `sprites/characters/player_*.png` |
| 敌人 | 108（史莱姆）、109（僵尸）、110（蜘蛛）、112（兽人）、120（蝙蝠）、121（幽灵） | `sprites/enemies/enemy_*.png` |
| 蜡烛 / 魔法灯 | 126（绿）、127（红）、128（蓝） | `props/candle_*.png` |
| 图标 | 103（剑）、113–116（药水）、129（法杖） | `ui/icon_*.png` |

## Godot 4 导入建议

1. **纹理过滤**：Project Settings → Rendering → Textures → Canvas Textures → Default Texture Filter 设为 `Nearest`（或对每个纹理 Import 里关掉 Filter/Mipmaps），保证像素锐利。
2. **TileSet**：优先用 `tilemap_packed.png`（无间距），Tile Size 设 16×16、Separation 0；
   若用 `tilemap.png`，则 Separation 设 1、Margin 0。
3. **9-Slice 面板**：`panel_*.png` 为 48×48，九宫格边距建议 16px（`NinePatchRect` 的 patch margin）；`panel_brown_inlay.png` 为 44×44，建议 14px。
4. **角色/敌人**：16×16 单帧图直接 `Sprite2D` 使用；缩放只用整数倍（2×/3×）以保持像素风。
5. **碰撞**：建议玩家/敌人用 12×12 或 14×14 的 `RectangleShape2D`/`CircleShape2D`，墙格用完整 16×16。
6. **动画**：需要行走动画时用 `roguelike_characters_sheet.png`，配合 `SpriteFrames` + `AtlasTexture`（Region 16×16、间隔 17px）。

## 风格一致性提示

Tiny Dungeon（粗颗粒、强描边）与 Roguelike Characters / Roguelike RPG（细颗粒、无描边）是两种不同风格。
灰盒阶段建议**主用 Tiny Dungeon**（地块 + 角色 + 敌人 + 道具同源，风格统一），需要真正的行走动画时再切到 Roguelike Characters 整套。

## 来源与复现

| 来源包 | 许可证 | 页面 |
|---|---|---|
| Tiny Dungeon | CC0 1.0 | https://kenney.nl/assets/tiny-dungeon |
| Roguelike Characters | CC0 1.0 | https://kenney.nl/assets/roguelike-characters |
| Roguelike/RPG Pack | CC0 1.0 | https://kenney.nl/assets/roguelike-rpg-pack |
| Pixel UI Pack | CC0 1.0 | https://kenney.nl/assets/pixel-ui-pack |

Kenney 官网的下载按钮不是静态直链：需要先 GET 资源页，取 `data-download-id`，再请求
`https://kenney.nl/download-link/<id>` 得到带签名的临时 zip 直链，然后用 `Invoke-WebRequest` 下载。
本次 6 个包的下载、解压与逐文件抽出均通过命令行完成。

## 校验结果

- 56 / 56 个 PNG 通过校验：文件大小 > 0，且前 8 字节为 PNG 魔数 `89 50 4E 47 0D 0A 1A 0A`。
- 6 个原始 zip 全部 `Expand-Archive` 解压成功，下载的临时 zip 与解压临时目录 `_tmp/` 均已删除。
- 所有单图尺寸与图集帧尺寸一致（16×16），图集尺寸与「帧尺寸 + 间距」计算完全吻合。
- 除本目录外未修改工程任何文件（`project.godot`、scripts、scenes 均未触碰）。

## 未采用的尝试

| 包 | 许可证 | 体积 | 未采用原因 |
|---|---|---|---|
| Kenney 1-Bit Pack | CC0 | 0.63 MB | 黑白 1-bit 风格，与 16×16 彩色地牢不搭 |
| Kenney Tiny Battle | CC0 | 0.13 MB | 军事/战场主题（步兵、舰船、旗帜），与地牢题材不符 |

> OpenGameArt / itch.io 未再额外尝试：Kenney 的 4 个 CC0 包已覆盖最小可用集（角色、敌人、地块、道具、UI），
> 且风格统一、许可证清晰；避免引入来源与风格难以核实的素材。
