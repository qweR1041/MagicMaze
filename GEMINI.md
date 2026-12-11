# GEMINI.md — 给 AI 协作者（Gemini CLI）的工作指南

本文件面向用 Gemini 读取本仓库进行开发的 AI。**开工前先读完本文件 + `mm2d/README_DEV.md`**。

---

## 1. 项目是什么

Godot 4.8 + GDScript 的 2D 俯视角"动作塔防 + 随机迷宫探索"游戏，**全程序化生成、种子驱动**。
当前是**能跑的灰盒原型**：生成系统、门切换、战争迷雾、小地图、基础战斗已完成；事件系统、塔建造、移魂循环未完成。

- 工程目录：`mm2d/`（唯一的 Godot 工程，根目录其它文件是文档）
- 主场景：`mm2d/scenes/world/main.tscn`（内容全部由 `scripts/world/main.gd` 代码生成）
- 视口 480×270，16px 格，`gl_compatibility`，最近邻过滤
- 冒烟测试：`mm2d/tools/smoke_test.tscn`（**任何改动后必须全过**）

## 2. 开工/收工命令

```bash
# 导入资源（新增 class_name 脚本、改 .tscn 后必须跑一次）
godot --headless --path mm2d --import

# 冒烟测试（看 RESULT 行；FAIL 行逐条修）
godot --headless --path mm2d res://tools/smoke_test.tscn

# 实机运行（自行截图/观察）
godot --path mm2d -- --seed=2024
```

> 可用 `--quit-after=N`（帧数）防止 headless 卡住，例如 `--quit-after 3000`。
> 若本机没有 `godot` 命令，向用户确认 Godot 可执行文件路径。

**收工标准（Definition of Done）**：

1. `--import` 无 Parse Error / 脚本编译错误
2. 冒烟测试 **PASS，0 failed**（新增功能要加测试项）
3. 涉及玩法/算法改动时更新 `mm2d/README_DEV.md`
4. 涉及界面/视觉改动时更新/新增 `mm2d/docs/` 截图
5. 不提交 `.godot/`、本地工具、日志（`.gitignore` 已处理）

## 3. 代码地图（改哪里）

| 要改的东西 | 去哪个文件 |
|---|---|
| 地牢"长什么样"：房间轮廓、门、贴图槽位 | `generation/room_shape.gd`、`room_shape_generator.gd`、`data/room_tiles.gd` |
| 房间内容（生态/事件/宝箱/物品/塔位/容器） | `generation/room_generator.gd`、`data/room_def.gd` |
| 走廊几何与内容 | `generation/corridor_generator.gd`、`corridor_instance.gd`、`data/corridor_def.gd` |
| 单层房间图（拓扑/类型分布/Boss/容器间距/门） | `generation/layer_layout.gd` |
| 多层整局（层数/层尺寸/种子） | `generation/dungeon_run.gd` |
| 渲染、迷雾、门切换、相机、灯光 | `world/main.gd` |
| HUD / 背包 / 小地图 | `ui/hud.gd`、`ui/backpack.gd`、`ui/minimap.gd` |
| 玩家战斗/移动/资源 | `player/player.gd` |
| 全局信号、背包、输入映射 | `autoload/event_bus.gd`、`inventory.gd`、`input_setup.gd` |
| 数值/内容表（房间模板、生态、事件、物品、法术…） | `data/*.gd` + `generation/room_catalog.gd` |

### 生成管线（务必理解）

```
RoomCatalog.build()                     数据：房间/生态/事件/掉落/贴图槽位/走廊模板
  → RoomGenerator.generate(seed, def)   单个房间：外形 + 内容（纯函数，自建 RNG）
  → LayerLayout.build(seed, 层号, 尺寸)  单层：房间格生长 → 类型分配 → 摆位 → 门 → 走廊网络 → 汇总世界格
  → DungeonRun.build(seed, 层数, 尺寸)   整局：每层派生种子 + 挂 Boss 事件
  → main.gd                            只负责：把数据画出来 + 相机 + 碰撞 + 迷雾 + 交互
```

**`LayerLayout` / `DungeonRun` 输出的都是纯数据**（`floor_world`、`walls_world`、`cell_owner`、`rooms`、`corridors`），
渲染层不做任何生成决策。新增系统优先加在数据层，别往 `main.gd` 塞生成逻辑。

## 4. 编码约定

- **GDScript 4.8**，尽量写类型（`var x: int`、`func f(a: Vector2i) -> bool`）
- **确定性**：生成逻辑必须只用自己的 `RandomNumberGenerator`（显式 `rng.seed = ...`），
  绝不用 `randi()` / `randf()` 全局函数；同一 seed 必须得到同一结果
- **数据驱动**：新内容（房间类型、事件、物品、走廊）先加数据定义 + 目录条目，再加逻辑
- **纯函数优先**：`generation/` 下的类不依赖场景树、不 `get_node`
- **通信走 EventBus**：系统之间用信号（见 `autoload/event_bus.gd`），不要互相 `get_node`
- 注释/文档用中文可以；标识符、函数名用英文
- 不要引入第三方插件/二进制依赖；素材只能用 CC0/公有领域，并更新 `assets/LICENSES.md`
- 不要重排/重命名大范围代码（会让 diff 无法审查）；只改必要的部分

## 5. 测试怎么写

- 测试集中在 `mm2d/tools/smoke_test.gd`，用 `_check(condition, "label")` 累加
- 命名前缀对应模块：`shape:` / `corridor:` / `layer:` / `gen-many:` / `seam:` / `door:` / `fog:` / `minimap:` / `combat:` / `ui:` / `spell:`
- 生成相关的新特性建议写**多 seed 抽样**（如 `for s in 12: LayerLayout.build(7000+s, ...)`），
  不要只测一个种子
- 改 API 时同步更新测试；**不要为了过测试而删断言**（要删就说明理由并替换成等价断言）

## 6. 已知坑（踩过的）

| 现象 | 原因 / 解决 |
|---|---|
| `Could not find type "XxxDef"` | 新增 `class_name` 后没重建缓存 → 跑 `--import` |
| `Cannot infer the type of ...` | `Variant`/字典取值无法推断 → 显式写类型，如 `var t: int = d["x"]` |
| `Integer division` 警告 | 用 `int(a / 2.0)`、`floori(...)` 或 `@warning_ignore("integer_division")` |
| 静态函数里访问实例变量报错 | `static func` 不能访问 `rooms` 等成员；用 `layout.xxx` 显式传入 |
| 走廊/门接缝"全黑" | 门格与走廊地板没对齐 → 生成层已保证：整扇门 + 门外 2 格必须是走廊地板（测试 `seam:` 覆盖） |
| headless 测试"假通过" | 脚本运行时报错会跳过后续断言 → 必须看 `RESULT: PASS (N checks, 0 failed)` 且无 `SCRIPT ERROR` |
| 修改场景/脚本后游戏行为没变 | `.godot` 缓存或旧进程占用 → `--import`，必要时重启 Godot |

## 7. 当前状态与优先级

已完成：房间生成、走廊网络、单层房间图、多层整局、门切换、战争迷雾、小地图、HUD/背包、基础战斗。

**下一步（按优先级）**：

1. **事件系统**：事件触发与效果（Boss 房已生成并挂 `category="boss"` 事件，缺实际战斗/效果）
2. **塔的建造**：塔位（`structures`）已有数据，缺放置交互与塔实体
3. **移魂 / 炼化循环**：容器 HP、迁移、破碎、材料返还
4. **美术替换**：主角/地牢贴图（`docs/主角_暗黑中世纪美术设定.md` 有完整规格与色板）

## 8. 交互偏好

- 改动前先读相关文件与 `mm2d/README_DEV.md` 对应章节，不要凭猜测改 API
- 大改动先列计划（改哪些文件、测试怎么加），再动手
- 完成后报告：改了哪些文件、为什么、测试结果（附 `RESULT` 行）、如何实机验证
- 不确定的需求（玩法取舍/数值）先问，不要锁死数值
