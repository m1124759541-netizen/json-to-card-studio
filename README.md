# json-to-card-studio

**AI 提取结构化 JSON → 本地零 Token 确定性渲染高颜值交付卡片**。解决直接让大模型生图“文字乱码、数据算错、版式漂移”的核心痛点，同时在出卡时自动生成 `.meta.json` sidecar 元数据，支持下游断言引擎反向核验数值准确性。

## 渲染架构与数据流

```mermaid
flowchart LR
  A["结构化 JSON 输入<br/>(samples/*.json)"] --> B["Swift CoreGraphics / AppKit<br/>(@2x Retina 离线渲染)"]
  B --> C["交付卡片 PNG<br/>(1240–1680px 宽)"]
  B --> D["Sidecar 元数据<br/>(*.meta.json)"]
  D --> E["下游断言校验<br/>(01-excel-ops-guard)"]
```

## 实测渲染样张画廊（100% 虚构演示数据）

| 课后学习反馈卡（21 字段） | 阶段巩固课阶段反馈卡 |
| :---: | :---: |
| ![课后学习反馈卡](samples/demo_lesson_feedback.png) | ![阶段巩固课反馈卡](samples/demo_review_feedback.png) |
| **体验诊断与学习规划卡（附 `.meta.json`）** | **效率时间账对比卡（附 `.meta.json`）** |
| ![体验诊断卡](samples/demo_trial_card.png) | ![提效账单卡](samples/demo_time_budget_card.png) |

## 包含工具

| 脚本 | 语言 / 引擎 | 用途 |
|---|---|---|
| `swift/generate_lesson_feedback_card.swift` | Swift (AppKit / CoreGraphics) | 21 字段结构化 JSON → @2x Retina 课后学习反馈卡（内置环形进度图、三关实操验收达标柱状图、三段式复盘与双列高频踩坑点卡片） |
| `swift/generate_review_feedback_card.swift` | Swift (AppKit / CoreGraphics) | 阶段巩固课阶段反馈卡渲染（支持 `--out` / `--out-dir`） |
| `swift/generate_trial_card.swift` | Swift (AppKit / CoreGraphics) | 体验课诊断卡批量渲染（支持 `--out-dir` 并同步输出 `.meta.json` sidecar） |
| `swift/generate_time_budget_card.swift` | Swift (AppKit / CoreGraphics) | 学习效率与时间账对比卡批量渲染（支持 `--out-dir` 并同步输出 `.meta.json` sidecar） |
| `python/render_wrong_words_png.py` | Python | 踩坑 JSON → 成员端英汉对照复查卡片 PNG |
| `python/generate_schedule_board.py` | Python | 多分部周末排期一览与实训教练排班可视化看板 |

## 一键复现全部样张（macOS）

```bash
# 1. 课后学习反馈卡
swift swift/generate_lesson_feedback_card.swift \
  samples/demo_lesson_feedback.json samples/demo_lesson_feedback.png

# 2. 阶段巩固课反馈卡
swift swift/generate_review_feedback_card.swift \
  samples/demo_review_feedback.json --out samples/demo_review_feedback.png

# 3. 体验诊断卡（同步生成 .meta.json）
swift swift/generate_trial_card.swift \
  --json samples/demo_trial_card.json --out-dir samples

# 4. 效率提效账单卡（同步生成 .meta.json）
swift swift/generate_time_budget_card.swift \
  --json samples/demo_time_budget_card.json --out-dir samples
```
