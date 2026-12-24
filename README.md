# 间谍 — THE SPY · Godot

这是 `BrainEno/the-spy` 网页原型的 Godot 4 移植版。游戏保留了原版的中文文学笔录、连续外围街区、2.5D 等轴视角、角色肖像、2d6 技能检定、任务与线索系统，以及三个结局。

## 运行

使用 Godot 4.3 或更新的 Godot 4 版本打开 `project.godot`，按 F6/F5 运行 `main.tscn`。项目不依赖 React、Three.js、Web服务器或外部 API。

### 操作

- **WASD / 左键地面**：漫游；左键世界标记可自动走到并勘察
- **E**：勘察附近物体或人物
- **Tab**：切换凝视草图，显示所有互动标记
- **N**：打开/关闭笔记本；任务、线索、处方、声部、物品、区域六个标签页
- **1–6**：选择当前对话回应
- **M**：静音；**Esc / P**：暂停或返回
- **滚轮**：在设置中调整等轴镜头视距

开始游戏后会在 14 室出租屋醒来。可以徒步穿过商业街、高架桥洞、荒草滩、铁丝网和北界村庄，也可以在笔记本的“区域”标签页直接前往已发现的地标。

## 内容与规则

`data/content.json` 是从网页原型完整导出的内容快照，包括：

- 70 个对话节点与 27 个互动点
- 16 条线索、6 个今日处方、8 件物品、6 个任务
- 12 个空间被动技能提示和 3 个结局
- 所有原始角色与技能肖像

`scripts/game_rules.gd` 是无场景依赖的规则层，保留了原版的：

- 2d6 双六大成 / 双一失手规则
- 白色可重试、红色失败后锁定检定
- 思想与装备技能加成
- 天数、时间、区域和场景转换
- 地形减速、碰撞边界、S 跟随
- 四槽存档、自动存档和设置持久化

载入时同时兼容 Godot 存档和网页原型的驼峰命名存档字段。

## 测试与 CI

```bash
# 内容完整性（不需要 Godot）
python3 -m unittest discover -s tests -p 'test_*.py' -v

# Godot 规则与内容图测试
 godot --headless --path . --editor --import
 godot --headless --path . --script res://tests/run_tests.gd
```

GitHub Actions 在 `.github/workflows/ci.yml` 中会安装官方 Godot、导入资源并运行两套测试。

## 实现说明

- `scripts/world.gd`：程序化 3D 场景、角色、相机、移动、碰撞、标记和交互
- `scripts/game_ui.gd`：标题、HUD、对话、笔记本、设置、存读档与结局界面
- `scripts/sound_engine.gd`：程序化实验配乐与脚步/纸页/骰子/电话等音效
- `scripts/main.gd`：唯一状态机和所有输入/存档流程

所有地图几何体和音频都在运行时生成，仓库中不需要额外的大型模型或音频素材。
