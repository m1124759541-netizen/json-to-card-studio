#!/usr/bin/env swift
// ============================================================================
// AI-Ops Camp · 智能学习交付项目 · 实操诊断卡单卡生成器（V3 定稿版）
// 存放位置：03 成员档案/_模板/生成实操诊断卡.swift
//
// 唯一职责：
//   根据单份成员实测与规划配置，原生绘制 1440px 宽（720pt × @2x）实操诊断卡 PNG，
//   直接平铺输出至成员目录根：03 成员档案/{分部}/{日期} {姓名}/实操诊断卡_{姓名}.png
//   （不建子目录、不产出额外副本、不产 HTML 中间文件、不批量重跑历史成员）
//
// 六层结构：
//   1. 常量字典（五档速度标准字典 SPEED_TIERS + 课程包参数字典 BOOK_PRESETS）
//   2. 数据模型（ExperienceCardData：核心实测输入 + 自动推导计算属性 + 少量可选覆盖）
//   3. 绘图工具（NSColor / NSFont / 文本测量与绘制 / 圆角矩形 / 圆弧）
//   4. 画布视图（ExperienceCardCanvasView：深色横幅 + 诊断/仪表盘 + 双环饼图 + 跃升曲线 + 主讲导师寄语）
//   5. 渲染导出（renderExperienceCard：双遍高度探测 + @2x 高清 PNG 导出）
//   6. 单卡配置区（仅保留当前待生成单卡，已交付成员调用一律注释）
//
// 使用方法（终端运行）：
//   swift "${WORKSPACE_ROOT}/03 成员档案/_模板/生成实操诊断卡.swift"
//   swiftc -frontend -parse "${WORKSPACE_ROOT}/03 成员档案/_模板/生成实操诊断卡.swift"
// ============================================================================

import Cocoa

// MARK: - 1. 常量字典（SOP 五档速度字典 + 课程包标准字典）

struct SpeedTier {
    let tierMinutes: Int          // 严格限定 10, 12, 14, 16, 18 五档
    let tierName: String          // "10分钟档" ~ "18分钟档"
    let wordsPerLesson: Int       // 224, 196, 168, 140, 112
    let wordsPerHour: Int         // 56, 49, 42, 35, 28
    let ratingLabel: String       // "优秀", "良好", "标准", "合格", "达标"
    let gaugeEndAngleDeg: CGFloat // 对应半圆仪表盘(180°~360°)刻度角

    var badgeText: String { "🏆 \(ratingLabel) · \(tierName)" }
}

let SPEED_TIERS: [Int: SpeedTier] = [
    10: SpeedTier(tierMinutes: 10, tierName: "10分钟档", wordsPerLesson: 224, wordsPerHour: 56, ratingLabel: "优秀", gaugeEndAngleDeg: 360),
    12: SpeedTier(tierMinutes: 12, tierName: "12分钟档", wordsPerLesson: 196, wordsPerHour: 49, ratingLabel: "良好", gaugeEndAngleDeg: 315),
    14: SpeedTier(tierMinutes: 14, tierName: "14分钟档", wordsPerLesson: 168, wordsPerHour: 42, ratingLabel: "标准", gaugeEndAngleDeg: 270),
    16: SpeedTier(tierMinutes: 16, tierName: "16分钟档", wordsPerLesson: 140, wordsPerHour: 35, ratingLabel: "合格", gaugeEndAngleDeg: 225),
    18: SpeedTier(tierMinutes: 18, tierName: "18分钟档", wordsPerLesson: 112, wordsPerHour: 28, ratingLabel: "达标", gaugeEndAngleDeg: 195)
]

func matchSpeedTier(measuredMinutes: Double) -> SpeedTier {
    if measuredMinutes <= 10.0 { return SPEED_TIERS[10]! }
    if measuredMinutes <= 12.0 { return SPEED_TIERS[12]! }
    if measuredMinutes <= 14.0 { return SPEED_TIERS[14]! }
    if measuredMinutes <= 16.0 { return SPEED_TIERS[16]! }
    return SPEED_TIERS[18]!
}

/// SOP 各岗位档位应试目标基础测评量基准表（统一取 SOP 区间下限，缺口保守不夸大）
let GRADE_BASE: [String: Int] = [
    "基础档": 800, "入门档": 1200, "进阶档": 2200, "高阶档": 3500
]

func gradeBase(for g: String) -> Int {
    GRADE_BASE[g] ?? GRADE_BASE.first { g.hasPrefix($0.key) }?.value ?? 0
}

struct BookPreset {
    let code: String
    let fullName: String
    let shortRingTitle: String
    let totalWords: Int
    let seg1Ratio: CGFloat
    let seg1Title: String
    let seg1Sub: String
    let seg2Title: String
    let seg2Sub: String
    let selectReasonDefault: String
    let targetVocabDefault: String

    /// 抽测数 = floor(课程包单元数 × 20%)
    var sample20Count: Int { Int(floor(Double(totalWords) * 0.20)) }
    /// 达标数 = ceil(抽测数 × 80%)
    var pass80Count: Int { Int(ceil(Double(sample20Count) * 0.80)) }
}

let BOOK_PRESETS: [String: BookPreset] = [
    "A": BookPreset(
        code: "A",
        fullName: "基础版（小学核心）A 级",
        shortRingTitle: "A级课程包",
        totalWords: 820,
        seg1Ratio: 0.75,
        seg1Title: "75% 小学高频核心词 (615词)",
        seg1Sub: "优先打牢小学高频必考基础基础能力地基",
        seg2Title: "25% 入门档衔接基础词 (205词)",
        seg2Sub: "平稳过渡入门档高频词，扫清入门阅读障碍",
        selectReasonDefault: "🎯 选书逻辑：先打牢小学核心地基 + 平稳衔接入门档",
        targetVocabDefault: "学完达 800–1000 词"
    ),
    "A+": BookPreset(
        code: "A+",
        fullName: "衔接培优版（小升初）A+ 级",
        shortRingTitle: "A+课程包",
        totalWords: 600,
        seg1Ratio: 0.70,
        seg1Title: "70% 入门档核心高频词 (420词)",
        seg1Sub: "系统覆盖入门档同步核心基础能力与高频考点",
        seg2Title: "30% 入门档超前衔接词 (180词)",
        seg2Sub: "提前攻克入门档阅读高频词，建立领先优势",
        selectReasonDefault: "🎯 选书逻辑：小学基础好，直接攻克入门档入门档高频词",
        targetVocabDefault: "学完达 1400 词"
    ),
    "B1": BookPreset(
        code: "B1",
        fullName: "初级衔接版（七八岗位档位）B1 级",
        shortRingTitle: "B1课程包",
        totalWords: 1107,
        seg1Ratio: 0.34,
        seg1Title: "34% 小学核心补漏词 (377词)",
        seg1Sub: "快速扫清前序小学遗留高频基础词盲区",
        seg2Title: "66% 七八岗位档位高频词 (730词)",
        seg2Sub: "重点攻克入门档基础阅读与完形高频核心词",
        selectReasonDefault: "🎯 选书逻辑：补齐前序基础缺口 + 扫清七八岗位档位高频词",
        targetVocabDefault: "学完达 1700 词"
    ),
    "B2": BookPreset(
        code: "B2",
        fullName: "入门档进阶版（八九岗位档位）B2 级",
        shortRingTitle: "B2课程包",
        totalWords: 877,
        seg1Ratio: 0.62,
        seg1Title: "62% 八九岗位档位核心难词 (544词)",
        seg1Sub: "精准突破入门档阅读理解与完形填空高频难词",
        seg2Title: "38% 进阶档基础衔接词 (333词)",
        seg2Sub: "同步打通初升高衔接关，减轻高阶档AI 实操压力",
        selectReasonDefault: "🎯 选书逻辑：突破入门档高阶难词 + 提前打通进阶档衔接",
        targetVocabDefault: "学完达 2000 词"
    ),
    "L2": BookPreset(
        code: "L2",
        fullName: "职场实操完整版 L2 级",
        shortRingTitle: "L2课程包",
        totalWords: 1195,
        seg1Ratio: 0.75,
        seg1Title: "75% 入门档全学段核心覆盖 (895词)",
        seg1Sub: "一轮彻底扫清入门档阶段核心必考基础能力",
        seg2Title: "25% 进阶档基础超前衔接 (300词)",
        seg2Sub: "攻克高分拉分题，同步超前储备进阶档词",
        selectReasonDefault: "🎯 选书逻辑：一轮扫清入门档核心词 + 超前掌握进阶档基础",
        targetVocabDefault: "学完达 2000 词"
    ),
    "B+": BookPreset(
        code: "B+",
        fullName: "初升高高分培优版 B+ 级",
        shortRingTitle: "B+课程包",
        totalWords: 800,
        seg1Ratio: 0.65,
        seg1Title: "65% 进阶档必修高频核心词 (520词)",
        seg1Sub: "无缝对接高阶档必修课本核心基础能力",
        seg2Title: "35% 完形与阅读CD篇拔高词 (280词)",
        seg2Sub: "专攻进阶档高分拉分阅读与完形难词",
        selectReasonDefault: "🎯 选书逻辑：入门档底盘稳，直接攻克进阶档高频与阅读难词",
        targetVocabDefault: "学完达 2300 词"
    ),
    "BG": BookPreset(
        code: "BG",
        fullName: "入门档高频急救特训版 BG 级",
        shortRingTitle: "BG课程包",
        totalWords: 600,
        seg1Ratio: 0.65,
        seg1Title: "65% 入门档最高频必考词 (390词)",
        seg1Sub: "优先抢救阅读与完形高频核心得分词",
        seg2Title: "35% 考前冲刺高频词 (210词)",
        seg2Sub: "压缩周期聚焦高频出题词，快速稳住卷面",
        selectReasonDefault: "🎯 选书逻辑：时间紧张优先抢攻入门档最高频核心词",
        targetVocabDefault: "学完达 600 词"
    ),
    "C1": BookPreset(
        code: "C1",
        fullName: "初级基础重建版 C1 级",
        shortRingTitle: "C1课程包",
        totalWords: 2523,
        seg1Ratio: 0.55,
        seg1Title: "55% 初高阶档衔接核心底盘 (1388词)",
        seg1Sub: "系统重建前序缺失基础词，解决看题靠猜",
        seg2Title: "45% 进阶档全量基础高频词 (1135词)",
        seg2Sub: "全面覆盖高阶档基础必考词，拉升卷面及格线",
        selectReasonDefault: "🎯 选书逻辑：系统重建初高阶档衔接底盘 + 覆盖进阶档全量词",
        targetVocabDefault: "学完达 3000 词"
    ),
    "C2": BookPreset(
        code: "C2",
        fullName: "高阶档进阶版 C2 级",
        shortRingTitle: "C2课程包",
        totalWords: 1028,
        seg1Ratio: 0.60,
        seg1Title: "60% 高阶档高阶档高频难词 (617词)",
        seg1Sub: "重点扫清实战进阶卷面阅读与完形高频核心难词",
        seg2Title: "40% 大学四级核心拔高词 (411词)",
        seg2Sub: "突破实战进阶阅读 CD 篇与七选五拉分障碍",
        selectReasonDefault: "🎯 选书逻辑：攻克高阶档高阶档高频难词 + 冲刺目标梯队高分线",
        targetVocabDefault: "学完达 3250 词"
    ),
    "L3": BookPreset(
        code: "L3",
        fullName: "实战进阶核心版 L3 级",
        shortRingTitle: "L3课程包",
        totalWords: 1740,
        seg1Ratio: 0.51,
        seg1Title: "51% R1 高阶档高频基础词 (889词)",
        seg1Sub: "优先扫清进阶档至高阶档课本及高频必考词",
        seg2Title: "49% R2 四级超纲拔高词 (851词)",
        seg2Sub: "专攻高阶档阅读理解 CD 篇与完形拉分难词",
        selectReasonDefault: "🎯 选书逻辑：R1稳基础 + R2攻阅读CD篇",
        targetVocabDefault: "学完达 3250 词"
    ),
    "C+": BookPreset(
        code: "C+",
        fullName: "实战进阶高分培优版 C+ 级",
        shortRingTitle: "C+课程包",
        totalWords: 1196,
        seg1Ratio: 0.65,
        seg1Title: "65% 大学四级高频超纲词 (777词)",
        seg1Sub: "全面覆盖实战进阶高分卷超纲拔高基础能力",
        seg2Title: "35% 阅读D篇/七选五难词 (419词)",
        seg2Sub: "专攻实战进阶阅读 D 篇长难句生词，冲击 130+",
        selectReasonDefault: "🎯 选书逻辑：专攻实战进阶阅读D篇与四级超纲词，冲击高分",
        targetVocabDefault: "学完达 4000 词"
    ),
    "CG1": BookPreset(
        code: "CG1",
        fullName: "实战进阶高频特训一阶 CG1 级",
        shortRingTitle: "CG1课程包",
        totalWords: 400,
        seg1Ratio: 0.65,
        seg1Title: "65% 实战进阶核心高频词 (260词)",
        seg1Sub: "优先抢救阅读完形最高频得分词",
        seg2Title: "35% 考前必背衔接词 (140词)",
        seg2Sub: "短周期快速补齐核心高频断层",
        selectReasonDefault: "🎯 选书逻辑：短周期高频抢分，先吃透最核心 400 词",
        targetVocabDefault: "学完达 400 词"
    ),
    "CG2": BookPreset(
        code: "CG2",
        fullName: "实战进阶高频特训二阶 CG2 级",
        shortRingTitle: "CG2课程包",
        totalWords: 400,
        seg1Ratio: 0.65,
        seg1Title: "65% 实战进阶进阶高频词 (260词)",
        seg1Sub: "承接一阶继续扫清高频阅读障碍词",
        seg2Title: "35% 真题拉分高频词 (140词)",
        seg2Sub: "聚焦实战进阶真题高频复现难词",
        selectReasonDefault: "🎯 选书逻辑：承接一阶高频词，继续稳步抬高阅读底盘",
        targetVocabDefault: "学完达 400 词"
    )
]

let SUPERVISOR_PHONE = "13800000000"

// MARK: - 2. 数据模型（核心实测输入 + 自动推导属性 + 少量显式覆盖）

let scriptDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

/// 方案 B（2026-12-07 迁入 scripts/档案/）：固定工作区根常量 + AIOPS_BASE 环境变量兜底，永不因脚本搬家漂移
let workspaceRoot = ProcessInfo.processInfo.environment["AIOPS_BASE"] ?? "${WORKSPACE_ROOT}"
let memberArchiveRoot = "\(workspaceRoot)/profiles"

/// 输出规则（2026-11-21 定，方案 A：按成交状态分流）
/// · 已有「在册档案库/<姓名>」目录 → 在册档案库/<姓名>/归档/实操诊断卡_<姓名>.png
/// · 其余体验生 → 线索跟进池/实操诊断卡/实操诊断卡_<姓名>.png
func experienceCardOutputPath(name: String) -> String {
    let enrolled = "\(memberArchiveRoot)/在册档案库/\(name)"
    var isDir: ObjCBool = false
    if FileManager.default.fileExists(atPath: enrolled, isDirectory: &isDir), isDir.boolValue {
        return "\(enrolled)/归档/实操诊断卡_\(name).png"
    }
    return "\(memberArchiveRoot)/线索跟进池/实操诊断卡/实操诊断卡_\(name).png"
}


// MARK: - 1.5 课程包总单元数：以《体验测评记录表·课程包与体验参数表》为准（P2，2026-11-21）
// 表内 A 列 = 课程包/组合代号，B 列 = 定稿总单元数。读不到时回退脚本内置 BOOK_PRESETS 并告警。
let BOOK_PARAM_XLSX = "\(workspaceRoot)/samples/体验测评记录表.xlsx"

func loadSheetWords() -> [String: Int] {
    let fm = FileManager.default
    guard fm.fileExists(atPath: BOOK_PARAM_XLSX) else {
        FileHandle.standardError.write("[警告] 未找到《体验测评记录表》，课程包单元数回退脚本内置值\n".data(using: .utf8)!)
        return [:]
    }
    let py = """
import zipfile, re, sys, json
import xml.etree.ElementTree as ET
p = sys.argv[1]
ns = {'m': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
z = zipfile.ZipFile(p)
ss = []
if 'xl/sharedStrings.xml' in z.namelist():
    root = ET.fromstring(z.read('xl/sharedStrings.xml'))
    ss = [''.join(t.text or '' for t in si.findall('.//m:t', ns)) for si in root.findall('m:si', ns)]
def cells_of(sheet):
    out = {}
    for row in sheet.findall('.//m:row', ns):
        for c in row.findall('m:c', ns):
            ref = c.attrib.get('r', '')
            col = ''.join(ch for ch in ref if ch.isalpha())
            v = c.find('m:v', ns); t = c.attrib.get('t', '')
            val = ''
            if v is not None and v.text is not None:
                val = v.text
                if t == 's':
                    val = ss[int(val)]
            elif t == 'inlineStr':
                val = ''.join(x.text or '' for x in c.findall('.//m:t', ns))
            out[(row.attrib.get('r'), col)] = val
    return out
target = None
for i in range(1, 10):
    name = 'xl/worksheets/sheet%d.xml' % i
    if name not in z.namelist():
        continue
    data = cells_of(ET.fromstring(z.read(name)))
    if any('课程包/组合代号' in (v or '') for v in data.values()):
        target = data
        break
res = {}
if target:
    for (r, c), v in target.items():
        if c == 'A' and v:
            num = target.get((r, 'B'), '')
            if re.fullmatch(r'\\d+(\\.\\d+)?', num or ''):
                res[v.strip()] = int(float(num))
print(json.dumps(res, ensure_ascii=False))
"""
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
    proc.arguments = ["-c", py, BOOK_PARAM_XLSX]
    let pipe = Pipe(); proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    do { try proc.run(); proc.waitUntilExit() } catch { return [:] }
    guard proc.terminationStatus == 0 else { return [:] }
    let out = pipe.fileHandleForReading.readDataToEndOfFile()
    guard let obj = try? JSONSerialization.jsonObject(with: out) as? [String: Any] else { return [:] }
    var res: [String: Int] = [:]
    for (k, v) in obj { if let n = v as? Int { res[k] = n } else if let d = v as? Double { res[k] = Int(d) } }
    return res
}

/// 运行时从核心表读到的课程包总单元数；空字典代表读取失败
let SHEET_WORDS: [String: Int] = loadSheetWords()

/// 把「（615词）」这类写死数量替换成实际值，避免总单元数变动后标题里的数字漂移
func syncCountText(_ s: String, count: Int) -> String {
    var out = s
    for pat in ["（\\d+词）", "\\(\\d+词\\)"] {
        out = out.replacingOccurrences(of: pat, with: "（\(count)词）", options: .regularExpression)
    }
    return out
}

/// 用核心表单元数覆盖内置预设；未知代号优先按参数表单元数兜底并输出 stderr 告警，绝不静默降级为 L3
var WARNED_BOOK_CODES = Set<String>()
func presetFor(_ code: String) -> BookPreset {
    guard let base = BOOK_PRESETS[code] else {
        if let w = SHEET_WORDS[code], w > 0 {
            if WARNED_BOOK_CODES.insert(code).inserted {
                FileHandle.standardError.write(
                    "[WARN] \(code) 无内置预设，已按参数表单元数 \(w) 生成，请补全 BOOK_PRESETS\n"
                        .data(using: .utf8)!)
            }
            let c1 = Int((Double(w) * 0.65).rounded())
            return BookPreset(
                code: code, fullName: "\(code) 课程包", shortRingTitle: "\(code)课程包",
                totalWords: w, seg1Ratio: 0.65,
                seg1Title: "65% 核心高频词（\(c1)词）", seg1Sub: "优先攻克核心高频必考词",
                seg2Title: "35% 进阶衔接词（\(w - c1)词）", seg2Sub: "扫清进阶阅读高频障碍词",
                selectReasonDefault: "🎯 选书逻辑：按实测水平精准匹配 \(code) 课程包",
                targetVocabDefault: "学完达 \(w) 词"
            )
        }
        if WARNED_BOOK_CODES.insert(code).inserted {
            FileHandle.standardError.write("[ERROR] 未知课程包代码 \(code)，已回退 L3\n".data(using: .utf8)!)
        }
        return BOOK_PRESETS["L3"]!
    }
    guard let w = SHEET_WORDS[code], w > 0, w != base.totalWords else { return base }
    let c1 = Int((Double(w) * Double(base.seg1Ratio)).rounded())
    return BookPreset(
        code: base.code,
        fullName: base.fullName,
        shortRingTitle: base.shortRingTitle,
        totalWords: w,
        seg1Ratio: base.seg1Ratio,
        seg1Title: syncCountText(base.seg1Title, count: c1),
        seg1Sub: base.seg1Sub,
        seg2Title: syncCountText(base.seg2Title, count: w - c1),
        seg2Sub: base.seg2Sub,
        selectReasonDefault: base.selectReasonDefault,
        targetVocabDefault: base.targetVocabDefault
    )
}

struct ExperienceCardData {
    // 基础建档与输出定位（直接平铺到成员目录根：03 成员档案/{分部}/{日期} {姓名}/实操诊断卡_{姓名}.png）
    let campusName: String            // 例："华东分部" 或 "华南分部"
    let folderDate: String            // 例："11.09"
    let memberName: String           // 例："示例人员28"
    let archiveCode: String           // 例："EC-2026-021"
    let gradeAndSchool: String        // 例："高阶档 · 华东分部"
    let testDate: String              // 例："2026.11.09"
    let currentScoreText: String      // 例："AI 实操 80/150"
    let targetGoalText: String        // 例："目标梯队（AI 实操 115/150）"

    // 模块 01 左栏：现状诊断与三阶柱状图输入
    let leftHeaderTitle: String       // 例："🚨 高阶档基础能力断层对比图：距实战进阶达标线缺口 1900+ 词"
    let measuredVocab: Int            // 例：1513
    var detectedLevelTag: String = "" // 例："B2" -> 自动拼成 "当前实测(B2)"
    let standardVocabBase: Int        // 例：3500
    var standardBarLabel: String = "高阶档达标线"
    let gapVocabText: String          // 例："缺口 1900+词"
    var gapSubText: String? = nil     // nil 时自动按 measuredVocab / standardVocabBase 推导
    let leftConclusionText: String    // 左栏底部诊断结论（含目标分与分差）

    // 模块 01 右栏：14词体验实测输入（自动查五档速度表）
    let trialMinutesText: String      // 例："9 分钟"
    let trialMinutesNumeric: Double   // 例：9.0（自动归入 10/12/14/16/18 五档）
    let trialErrorsText: String       // 例："0 错误"
    var rightHeaderTitle: String? = nil
    let rightConclusionText: String   // 右栏底部潜能结论

    // 模块 02 & 03：配库、课时区间与五步交付闭环输入
    let bookCode: String              // 例："L3"（自动带出课程包单元数、抽测数、达标数、双色环配比）
    var reviewLessonsMin: Int = 2     // 成交前默认复习区间下限 2 节
    var reviewLessonsMax: Int = 4     // 成交前默认复习区间上限 4 节
    var passRatePercent: Int = 80     // 默认 80% 写进合同（仅体验未成功个案可放低）
    var targetVocabBadge: String? = nil // nil 时自动取课程包默认目标学习量
    var step1BoldLine: String? = nil
    var step1Detail1: String? = nil
    var step1Detail2: String? = nil
    var step5Detail2: String = "③近10年实战进阶真题实战"

    // 底部主讲导师寄语与签名
    var supervisorName: String = "示例人员32"
    let teacherName: String
    let supervisorComment: String

    // --- 自动推导计算属性 ---
    // 输出位置由 experienceCardOutputPath 按成交状态决定，见文件顶部标记 2
    var outPath: String { experienceCardOutputPath(name: memberName) }
    var preset: BookPreset { presetFor(bookCode) }
    var matchedTier: SpeedTier { matchSpeedTier(measuredMinutes: trialMinutesNumeric) }
    var wordsPerLesson: Int { matchedTier.wordsPerLesson }
    var newLessons: Int { Int(ceil(Double(preset.totalWords) / Double(wordsPerLesson))) }
    var minTotalLessons: Int { newLessons + reviewLessonsMin }
    var maxTotalLessons: Int { newLessons + reviewLessonsMax }
    var lessonsRangeStr: String {
        maxTotalLessons > minTotalLessons ? "\(minTotalLessons)–\(maxTotalLessons)" : "\(minTotalLessons)"
    }
    var hoursRangeStr: String {
        maxTotalLessons > minTotalLessons ? "\(minTotalLessons * 4)–\(maxTotalLessons * 4)h" : "\(minTotalLessons * 4)h"
    }
    var sampleCount: Int { preset.sample20Count }
    var passCount: Int { Int(ceil(Double(sampleCount) * Double(passRatePercent) / 100.0)) }
    var projectedVocab: Int { measuredVocab + preset.totalWords }
    var projectedVocabText: String {
        if let badge = targetVocabBadge, !badge.isEmpty { return badge }
        return "学完达 \(projectedVocab) 词"
    }
    var isSeniorHigh: Bool {
        // 只看岗位档位段，不能用整串匹配：学校名「高新二中」含「高」会被误判成高阶档
        let head = gradeAndSchool.components(separatedBy: "·").first?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return head.hasPrefix("高")
    }
    var supervisorPhone: String { SUPERVISOR_PHONE }
}

// MARK: - 3.5 JSON 入参层（P1，2026-11-21）
// 用法：
//   swift 生成实操诊断卡.swift --json /tmp/card.json     # 单个对象或数组，数组即批量
//   swift 生成实操诊断卡.swift --template                # 打印标准 JSON 样板
//   swift 生成实操诊断卡.swift                           # 无参时走文件末尾单卡配置区
// 只有前 9 个字段必填，其余不填则按数据自动推导；5 段文案可用同名键覆盖。
struct CardSpec: Codable {
    var memberName: String
    var gradeAndSchool: String          // 例："高阶档 · 华东分部"
    var testDate: String                // 例："2026.11.21"
    var measuredVocab: Int
    var standardVocabBase: Int? = nil
    var trialMinutes: Double
    var trialErrors: Int
    var bookCode: String
    var teacherName: String

    var campusName: String? = nil
    var folderDate: String? = nil
    var archiveCode: String? = nil
    var currentScoreText: String? = nil // 例："80/150"
    var targetGoalText: String            // 必填：例"目标梯队（AI 实操 115/150）"/"能力达标达标"
    var detectedLevelTag: String? = nil
    var standardBarLabel: String? = nil
    var supervisorName: String? = nil
    var reviewLessonsMin: Int? = nil
    var reviewLessonsMax: Int? = nil

    // 以下不填即自动生成
    var leftHeaderTitle: String? = nil
    var leftConclusionText: String? = nil
    var rightHeaderTitle: String? = nil
    var rightConclusionText: String? = nil
    var supervisorComment: String? = nil
    var targetVocabBadge: String? = nil
}

func fmtMinutes(_ v: Double) -> String {
    v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
}

func autoBarLabel(_ grade: String) -> String {
    if grade.hasPrefix("高") { return "实战进阶达标线" }
    if grade == "进阶档" { return "能力达标达标线" }
    return "同岗位档位基准线"
}

func makeCard(from s: CardSpec) -> ExperienceCardData {
    let grade = s.gradeAndSchool.split(separator: "·").first
        .map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
    let base = max(0, s.standardVocabBase ?? gradeBase(for: grade))
    let measured = max(0, s.measuredVocab)
    let gap = max(0, base - measured)
    let pct = base > 0 ? Double(measured) / Double(base) * 100 : 0
    let bar = s.standardBarLabel ?? autoBarLabel(grade)
    let tier = matchSpeedTier(measuredMinutes: s.trialMinutes)
    let preset = presetFor(s.bookCode)
    let newLessons = Int(ceil(Double(preset.totalWords) / Double(tier.wordsPerLesson)))
    let rMin = s.reviewLessonsMin ?? 2
    let rMax = s.reviewLessonsMax ?? 4
    let minutesText = fmtMinutes(s.trialMinutes)
    let scorePrefix = (s.currentScoreText?.isEmpty == false) ? "AI 实操 \(s.currentScoreText!)，" : ""

    let leftTitle = s.leftHeaderTitle
        ?? "🚨 \(grade)基础能力断层对比图：距\(bar)缺口 \(gap) 词"
    let leftConclusion = s.leftConclusionText
        ?? "🎯 诊断结论：\(scorePrefix)实测 \(measured) 词，距 \(base) 词\(bar)差 \(gap) 词，当前仅达 \(String(format: "%.1f", pct))%。"
    let rightTitle = s.rightHeaderTitle
        ?? "⚡ 现场实测仪表盘：\(minutesText)分钟\(s.trialErrors)错误 · \(tier.tierMinutes)分钟档"
    let rightConclusion = s.rightConclusionText
        ?? "💡 潜能结论：\(minutesText) 分钟 14 个词 \(s.trialErrors) 错误，落 \(tier.tierName)，每节 \(tier.wordsPerLesson) 词。"
    let comment = s.supervisorComment
        ?? "\(s.memberName)今天 \(minutesText) 分钟完成 14 个标准实操任务、\(s.trialErrors) 个错误，落 \(tier.tierName)，每节 \(tier.wordsPerLesson) 任务点。实测 \(measured) 任务点，距 \(base) 基准线差 \(gap) 任务点；\(preset.code) 共 \(preset.totalWords) 任务点，\(newLessons) 节新学加 \(rMin)–\(rMax) 节阶段复盘。"

    return ExperienceCardData(
        campusName: s.campusName ?? "华东分部",
        folderDate: s.folderDate ?? "",
        memberName: s.memberName,
        archiveCode: s.archiveCode ?? "",
        gradeAndSchool: s.gradeAndSchool,
        testDate: s.testDate,
        currentScoreText: s.currentScoreText ?? "",
        targetGoalText: s.targetGoalText,
        leftHeaderTitle: leftTitle,
        measuredVocab: measured,
        detectedLevelTag: s.detectedLevelTag ?? "",
        standardVocabBase: base,
        standardBarLabel: bar,
        gapVocabText: "缺口 \(gap) 词",
        leftConclusionText: leftConclusion,
        trialMinutesText: "\(minutesText) 分钟",
        trialMinutesNumeric: s.trialMinutes,
        trialErrorsText: "\(s.trialErrors) 错误",
        rightHeaderTitle: rightTitle,
        rightConclusionText: rightConclusion,
        bookCode: s.bookCode,
        reviewLessonsMin: rMin,
        reviewLessonsMax: rMax,
        targetVocabBadge: s.targetVocabBadge,
        supervisorName: s.supervisorName ?? "示例人员32",
        teacherName: s.teacherName,
        supervisorComment: comment
    )
}



// MARK: - 3. 绘图辅助工具函数

func color(_ hex: Int, alpha: CGFloat = 1.0) -> NSColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return NSColor(calibratedRed: r, green: g, blue: b, alpha: alpha)
}

func font(_ size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
    let name: String
    switch weight {
    case .heavy, .black, .bold:
        name = "PingFangSC-Semibold"
    case .medium, .semibold:
        name = "PingFangSC-Medium"
    default:
        name = "PingFangSC-Regular"
    }
    return NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size, weight: weight)
}

func drawText(_ text: String, rect: NSRect, font: NSFont, color: NSColor, align: NSTextAlignment = .left, lineSpacing: CGFloat = 2.5) {
    let style = NSMutableParagraphStyle()
    style.alignment = align
    style.lineSpacing = lineSpacing
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: style
    ]
    (text as NSString).draw(in: rect, withAttributes: attrs)
}

func measureHeight(_ text: String, width: CGFloat, font: NSFont, lineSpacing: CGFloat = 2.5) -> CGFloat {
    let style = NSMutableParagraphStyle()
    style.lineSpacing = lineSpacing
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: style]
    let rect = (text as NSString).boundingRect(
        with: NSSize(width: width, height: 2000),
        options: [.usesLineFragmentOrigin, .usesFontLeading],
        attributes: attrs
    )
    return ceil(rect.height)
}

func fillRoundRect(_ rect: NSRect, radius: CGFloat, fill: NSColor, stroke: NSColor? = nil, lineWidth: CGFloat = 1.0) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    fill.setFill()
    path.fill()
    if let stroke = stroke {
        stroke.setStroke()
        path.lineWidth = lineWidth
        path.stroke()
    }
}

func drawArc(center: NSPoint, radius: CGFloat, startAngleDeg: CGFloat, endAngleDeg: CGFloat, lineWidth: CGFloat, strokeColor: NSColor) {
    let path = NSBezierPath()
    path.appendArc(withCenter: center, radius: radius, startAngle: startAngleDeg, endAngle: endAngleDeg, clockwise: false)
    path.lineWidth = lineWidth
    path.lineCapStyle = .round
    strokeColor.setStroke()
    path.stroke()
}

// MARK: - 4. 核心画布视图（V3 定稿布局）

class ExperienceCardCanvasView: NSView {
    let d: ExperienceCardData
    init(frame: NSRect, data: ExperienceCardData) {
        self.d = data
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { return true }
    var contentBottom: CGFloat = 0

    override func draw(_ dirtyRect: NSRect) {
        let preset = d.preset
        let matchedTier = d.matchedTier
        let wordsPerLesson = d.wordsPerLesson

        color(0xE2E8F0).setFill()
        dirtyRect.fill()

        let cardRect = NSRect(x: 16, y: 16, width: bounds.width - 32, height: bounds.height - 32)
        fillRoundRect(cardRect, radius: 18, fill: color(0xFFFFFF), stroke: color(0xCBD5E1), lineWidth: 1.0)

        let x0: CGFloat = 38
        let contentW: CGFloat = bounds.width - 76

        // 1. 顶部深海蓝定制横幅
        let bannerRect = NSRect(x: 16, y: 16, width: bounds.width - 32, height: 166)
        let bannerPath = NSBezierPath(roundedRect: bannerRect, xRadius: 18, yRadius: 18)
        color(0x0F172A).setFill()
        bannerPath.fill()
        let bottomPatch = NSRect(x: 16, y: 158, width: bounds.width - 32, height: 24)
        color(0x0F172A).setFill()
        bottomPatch.fill()

        let topAccent = NSRect(x: x0, y: 32, width: 170, height: 22)
        fillRoundRect(topAccent, radius: 4, fill: color(0xDC2626))
        drawText("AI-Ops Camp · 智能学习交付中心", rect: NSRect(x: x0, y: 34, width: 170, height: 18), font: font(11.5, weight: .bold), color: color(0xFFFFFF), align: .center)

        let pillW: CGFloat = 224
        let pillR = NSRect(x: x0 + contentW - pillW, y: 31, width: pillW, height: 24)
        fillRoundRect(pillR, radius: 12, fill: color(0x1E293B), stroke: color(0x38BDF8), lineWidth: 1.0)
        drawText("档案编号：\(d.archiveCode) · 专属定制", rect: NSRect(x: pillR.minX, y: pillR.minY + 4, width: pillW, height: 16), font: font(11, weight: .semibold), color: color(0x38BDF8), align: .center)

        drawText("AI 实操基础能力诊断 & 1对1学习规划卡", rect: NSRect(x: x0, y: 60, width: 480, height: 32), font: font(22.5, weight: .bold), color: color(0xFFFFFF))
        drawText("一对一实测数据核定 · 找准偏科断层 · 成交包达标 + 赠3个月免费阶段复盘", rect: NSRect(x: x0, y: 92, width: 460, height: 18), font: font(11.8, weight: .medium), color: color(0x94A3B8))

        let infoRect = NSRect(x: x0, y: 118, width: contentW, height: 48)
        fillRoundRect(infoRect, radius: 8, fill: color(0x1E293B), stroke: color(0x334155), lineWidth: 1.0)
        let infos = [
            ("成员姓名 / 岗位档位", "\(d.memberName)（\(d.gradeAndSchool)）"),
            ("体验测评日期", d.testDate),
            ("当前卷面成绩", d.currentScoreText),
            ("目标升学梯队", d.targetGoalText)
        ]
        let colW = contentW / 4.0
        for (i, inf) in infos.enumerated() {
            let cx = x0 + CGFloat(i) * colW + 12
            drawText(inf.0, rect: NSRect(x: cx, y: 123, width: colW - 14, height: 15), font: font(10.5, weight: .medium), color: color(0x94A3B8))
            let valColor = (i == 2) ? color(0xFBBF24) : ((i == 3) ? color(0x38BDF8) : color(0xFFFFFF))
            drawText(inf.1, rect: NSRect(x: cx, y: 141, width: colW - 14, height: 18), font: font(12, weight: .bold), color: valColor)
        }

        var y: CGFloat = 198

        func drawSectionTitle(_ num: String, _ title: String, _ subtitle: String) {
            let badgeR = NSRect(x: x0, y: y + 1, width: 24, height: 24)
            fillRoundRect(badgeR, radius: 6, fill: color(0x1E3A8A))
            drawText(num, rect: NSRect(x: x0, y: y + 3, width: 24, height: 20), font: font(13, weight: .bold), color: color(0xFFFFFF), align: .center)
            drawText(title, rect: NSRect(x: x0 + 32, y: y + 1, width: 315, height: 24), font: font(15, weight: .bold), color: color(0x0F172A))
            drawText(subtitle, rect: NSRect(x: x0 + contentW - 320, y: y + 5, width: 320, height: 18), font: font(11.0, weight: .semibold), color: color(0x64748B), align: .right)
            y += 32
        }

        // 2. 模块 01：现状诊断（左：三阶柱状图） vs 现场潜能实测（右：五档仪表盘 + 吞吐量对比条）
        drawSectionTitle("01", "现状诊断 vs 现场潜能实测", "左看阶梯柱状图（能力断层） · 右看速度仪表盘（提分底气）")

        let halfW = (contentW - 14) / 2.0
        let boxH: CGFloat = 248

        // 左栏：三阶柱状对比图
        let leftCard = NSRect(x: x0, y: y, width: halfW, height: boxH)
        fillRoundRect(leftCard, radius: 12, fill: color(0xFFFBFB), stroke: color(0xFECACA), lineWidth: 1.2)
        let leftHeader = NSRect(x: x0, y: y, width: halfW, height: 32)
        fillRoundRect(leftHeader, radius: 12, fill: color(0xFEE2E2))
        let leftPatch = NSRect(x: x0, y: y + 20, width: halfW, height: 12)
        color(0xFEE2E2).setFill()
        leftPatch.fill()
        drawText(d.leftHeaderTitle, rect: NSRect(x: x0 + 12, y: y + 7, width: halfW - 24, height: 18), font: font(11.8, weight: .bold), color: color(0x991B1B))

        let chartBox = NSRect(x: x0 + 12, y: y + 40, width: halfW - 24, height: 152)
        fillRoundRect(chartBox, radius: 8, fill: color(0xFFFFFF), stroke: color(0xFEE2E2), lineWidth: 1.0)

        let baselineY = chartBox.maxY - 26
        let maxBarH: CGFloat = 92
        let projVocab = d.projectedVocab
        let maxVocab = CGFloat(max(d.standardVocabBase, projVocab, 1600))

        let stepUnit = maxVocab >= 3000 ? 1000 : 500
        let gridLevels = [stepUnit, stepUnit * 2, stepUnit * 3].filter { CGFloat($0) <= maxVocab }
        for level in gridLevels {
            let gy = baselineY - (CGFloat(level) / maxVocab) * maxBarH
            let gridLine = NSBezierPath()
            gridLine.move(to: NSPoint(x: chartBox.minX + 34, y: gy))
            gridLine.line(to: NSPoint(x: chartBox.maxX - 10, y: gy))
            let dash: [CGFloat] = [3, 3]
            gridLine.setLineDash(dash, count: 2, phase: 0)
            color(0xE2E8F0).setStroke()
            gridLine.lineWidth = 1.0
            gridLine.stroke()
            drawText("\(level)", rect: NSRect(x: chartBox.minX + 4, y: gy - 7, width: 28, height: 14), font: font(9.0, weight: .medium), color: color(0x94A3B8), align: .right)
        }

        let xAxis = NSBezierPath()
        xAxis.move(to: NSPoint(x: chartBox.minX + 34, y: baselineY))
        xAxis.line(to: NSPoint(x: chartBox.maxX - 10, y: baselineY))
        color(0xCBD5E1).setStroke()
        xAxis.lineWidth = 1.2
        xAxis.stroke()

        let bar1Title = d.detectedLevelTag.isEmpty ? "当前实测" : "当前实测(\(d.detectedLevelTag))"
        let bars: [(String, Int, String, Int, Int)] = [
            (bar1Title, d.measuredVocab, "\(d.measuredVocab) 词", 0xEF4444, 0xFEE2E2),
            (d.standardBarLabel, d.standardVocabBase, "\(d.standardVocabBase)+ 词", 0x64748B, 0xE2E8F0),
            ("\(d.bookCode)结课目标", projVocab, d.projectedVocabText, 0x2563EB, 0xDBEAFE)
        ]
        let barW: CGFloat = 48
        let barSpacing: CGFloat = 34
        let firstBarX = chartBox.minX + 50
        var bar2TopY: CGFloat = 0

        for (i, b) in bars.enumerated() {
            let bx = firstBarX + CGFloat(i) * (barW + barSpacing)
            let bh = min(maxBarH, max(14, (CGFloat(b.1) / maxVocab) * maxBarH))
            let by = baselineY - bh
            if i == 1 { bar2TopY = by }

            if i == 0 {
                let targetH = min(maxBarH, (CGFloat(d.standardVocabBase) / maxVocab) * maxBarH)
                if targetH > bh + 8 {
                    let gapRect = NSRect(x: bx, y: baselineY - targetH, width: barW, height: targetH - bh)
                    let gapPath = NSBezierPath(roundedRect: gapRect, xRadius: 5, yRadius: 5)
                    let dash: [CGFloat] = [3, 2]
                    gapPath.setLineDash(dash, count: 2, phase: 0)
                    color(0xFCA5A5, alpha: 0.30).setFill()
                    gapPath.fill()
                    color(0xEF4444).setStroke()
                    gapPath.lineWidth = 1.0
                    gapPath.stroke()
                }
            }

            let br = NSRect(x: bx, y: by, width: barW, height: bh)
            fillRoundRect(br, radius: 5, fill: color(b.3))

            drawText(b.2, rect: NSRect(x: bx - 22, y: by - 17, width: barW + 44, height: 15), font: font(10.4, weight: .bold), color: color(b.3), align: .center)
            drawText(b.0, rect: NSRect(x: bx - 14, y: baselineY + 5, width: barW + 28, height: 15), font: font(9.8, weight: .bold), color: color(0x334155), align: .center)
        }

        let pctStr = String(format: "%.1f%%", Double(d.measuredVocab) / Double(max(1, d.standardVocabBase)) * 100.0)
        let gapClean = d.gapVocabText.hasPrefix("-") ? "缺口 \(d.gapVocabText.dropFirst())" : d.gapVocabText
        let gapSub = d.gapSubText ?? "仅达基准\(pctStr)"
        let calloutR = NSRect(x: firstBarX + 2, y: max(chartBox.minY + 6, bar2TopY + 4), width: 82, height: 32)
        fillRoundRect(calloutR, radius: 6, fill: color(0xFEF2F2), stroke: color(0xF87171), lineWidth: 1.0)
        drawText(gapClean, rect: NSRect(x: calloutR.minX, y: calloutR.minY + 3, width: 82, height: 13), font: font(9.2, weight: .bold), color: color(0xDC2626), align: .center)
        drawText(gapSub, rect: NSRect(x: calloutR.minX, y: calloutR.minY + 16, width: 82, height: 13), font: font(8.6, weight: .semibold), color: color(0xB91C1C), align: .center)

        let leftFoot = NSRect(x: x0 + 12, y: y + 200, width: halfW - 24, height: 38)
        fillRoundRect(leftFoot, radius: 8, fill: color(0xFEF2F2), stroke: color(0xFECACA), lineWidth: 1.0)
        drawText(d.leftConclusionText, rect: NSRect(x: leftFoot.minX + 8, y: leftFoot.minY + 4, width: leftFoot.width - 16, height: 30), font: font(9.8, weight: .semibold), color: color(0x7F1D1D), lineSpacing: 1.8)

        // 右栏：五档速度仪表盘 + 单节吸收学习量对比条
        let rx0 = x0 + halfW + 14
        let rightCard = NSRect(x: rx0, y: y, width: halfW, height: boxH)
        fillRoundRect(rightCard, radius: 12, fill: color(0xF8FAFC), stroke: color(0x86EFAC), lineWidth: 1.2)
        let rightHeader = NSRect(x: rx0, y: y, width: halfW, height: 32)
        fillRoundRect(rightHeader, radius: 12, fill: color(0xDCFCE7))
        let rightPatch = NSRect(x: rx0, y: y + 20, width: halfW, height: 12)
        color(0xDCFCE7).setFill()
        rightPatch.fill()
        let ruleLine: Double = 168.0   // SOP 14分钟档 = 正式课红线
        let overPct = Int(round((Double(wordsPerLesson) - ruleLine) / ruleLine * 100.0))
        let compactMin = d.trialMinutesText.replacingOccurrences(of: " ", with: "")
        let compactErr = d.trialErrorsText.replacingOccurrences(of: " ", with: "")
        let defaultRightHeader = overPct > 0
            ? "⚡ 现场实测仪表盘：\(compactMin)\(compactErr) · 速度超基准\(overPct)%"
            : "⚡ 现场实测仪表盘：\(compactMin)\(compactErr) · \(matchedTier.tierName)(\(wordsPerLesson)单元/节)"
        drawText(d.rightHeaderTitle ?? defaultRightHeader, rect: NSRect(x: rx0 + 12, y: y + 7, width: halfW - 24, height: 18), font: font(12.0, weight: .bold), color: color(0x166534))

        let rightChartBox = NSRect(x: rx0 + 12, y: y + 40, width: halfW - 24, height: 152)
        fillRoundRect(rightChartBox, radius: 8, fill: color(0xFFFFFF), stroke: color(0xBBF7D0), lineWidth: 1.0)

        let gaugeCenter = NSPoint(x: rightChartBox.minX + 74, y: rightChartBox.minY + 86)
        let gaugeR: CGFloat = 48
        drawArc(center: gaugeCenter, radius: gaugeR, startAngleDeg: 180, endAngleDeg: 360, lineWidth: 11, strokeColor: color(0xE2E8F0))
        drawArc(center: gaugeCenter, radius: gaugeR, startAngleDeg: 180, endAngleDeg: matchedTier.gaugeEndAngleDeg, lineWidth: 11, strokeColor: color(0x16A34A))

        drawText("18分档", rect: NSRect(x: gaugeCenter.x - 66, y: gaugeCenter.y + 4, width: 42, height: 12), font: font(8.5, weight: .medium), color: color(0x94A3B8), align: .center)
        drawText("标准14分档", rect: NSRect(x: gaugeCenter.x - 28, y: gaugeCenter.y - gaugeR - 18, width: 56, height: 12), font: font(8.5, weight: .semibold), color: color(0x64748B), align: .center)
        drawText("10分档", rect: NSRect(x: gaugeCenter.x + 24, y: gaugeCenter.y + 4, width: 42, height: 12), font: font(8.5, weight: .bold), color: color(0x16A34A), align: .center)

        drawText(d.trialMinutesText, rect: NSRect(x: gaugeCenter.x - 50, y: gaugeCenter.y - 26, width: 100, height: 24), font: font(d.trialMinutesText.count > 4 ? 15.5 : 19.0, weight: .bold), color: color(0x15803D), align: .center)
        drawText("14词 · \(d.trialErrorsText)", rect: NSRect(x: gaugeCenter.x - 45, y: gaugeCenter.y - 3, width: 90, height: 14), font: font(9.5, weight: .bold), color: color(0x166534), align: .center)

        let gPill = NSRect(x: gaugeCenter.x - 60, y: gaugeCenter.y + 20, width: 120, height: 22)
        fillRoundRect(gPill, radius: 11, fill: color(0xDCFCE7), stroke: color(0x4ADE80), lineWidth: 1.0)
        drawText(matchedTier.badgeText, rect: NSRect(x: gPill.minX, y: gPill.minY + 3, width: 120, height: 16), font: font(9.8, weight: .bold), color: color(0x166534), align: .center)

        let midDiv = NSBezierPath()
        midDiv.move(to: NSPoint(x: rightChartBox.minX + 146, y: rightChartBox.minY + 12))
        midDiv.line(to: NSPoint(x: rightChartBox.minX + 146, y: rightChartBox.maxY - 12))
        color(0xE2E8F0).setStroke()
        midDiv.lineWidth = 1.0
        midDiv.stroke()

        let hx = rightChartBox.minX + 154
        let hw = rightChartBox.width - 162
        drawText("📊 单节(4h)吸收学习量对比", rect: NSRect(x: hx, y: rightChartBox.minY + 10, width: hw, height: 16), font: font(10.5, weight: .bold), color: color(0x0F172A))

        drawText("\(d.memberName)实测", rect: NSRect(x: hx, y: rightChartBox.minY + 32, width: 70, height: 14), font: font(9.8, weight: .bold), color: color(0x15803D))
        drawText("\(wordsPerLesson) 单元/节", rect: NSRect(x: hx + hw - 58, y: rightChartBox.minY + 32, width: 58, height: 14), font: font(10.5, weight: .bold), color: color(0x15803D), align: .right)
        let hBar1Bg = NSRect(x: hx, y: rightChartBox.minY + 48, width: hw, height: 12)
        fillRoundRect(hBar1Bg, radius: 6, fill: color(0xDCFCE7))
        let hBar1Fg = NSRect(x: hx, y: rightChartBox.minY + 48, width: hw * min(1.0, CGFloat(wordsPerLesson) / 224.0), height: 12)
        fillRoundRect(hBar1Fg, radius: 6, fill: color(0x16A34A))

        drawText("正式课红线(14分档)", rect: NSRect(x: hx, y: rightChartBox.minY + 68, width: 96, height: 14), font: font(9.2, weight: .medium), color: color(0x64748B))
        drawText("168 单元/节", rect: NSRect(x: hx + hw - 58, y: rightChartBox.minY + 68, width: 58, height: 14), font: font(9.8, weight: .bold), color: color(0x64748B), align: .right)
        let hBar2Bg = NSRect(x: hx, y: rightChartBox.minY + 84, width: hw, height: 10)
        fillRoundRect(hBar2Bg, radius: 5, fill: color(0xF1F5F9))
        let hBar2Fg = NSRect(x: hx, y: rightChartBox.minY + 84, width: hw * (168.0 / 224.0), height: 10)
        fillRoundRect(hBar2Fg, radius: 5, fill: color(0x94A3B8))

        drawText("传统自己背", rect: NSRect(x: hx, y: rightChartBox.minY + 102, width: 65, height: 14), font: font(9.8, weight: .medium), color: color(0x94A3B8))
        drawText("~35 词/天", rect: NSRect(x: hx + hw - 58, y: rightChartBox.minY + 102, width: 58, height: 14), font: font(9.5, weight: .semibold), color: color(0x94A3B8), align: .right)
        let hBar3Bg = NSRect(x: hx, y: rightChartBox.minY + 118, width: hw, height: 10)
        fillRoundRect(hBar3Bg, radius: 5, fill: color(0xF1F5F9))
        let hBar3Fg = NSRect(x: hx, y: rightChartBox.minY + 118, width: hw * (35.0 / 224.0), height: 10)
        fillRoundRect(hBar3Fg, radius: 5, fill: color(0xCBD5E1))

        let rightFoot = NSRect(x: rx0 + 12, y: y + 200, width: halfW - 24, height: 38)
        fillRoundRect(rightFoot, radius: 8, fill: color(0xF0FDF4), stroke: color(0xBBF7D0), lineWidth: 1.0)
        drawText(d.rightConclusionText, rect: NSRect(x: rightFoot.minX + 8, y: rightFoot.minY + 4, width: rightFoot.width - 16, height: 30), font: font(9.8, weight: .semibold), color: color(0x14532D), lineSpacing: 1.8)

        y += boxH + 18

        // 3. 模块 02：定制课程包结构饼图（左） & 课时配比环形图（右）
        // 学段称谓按岗位档位推导（2026-11-29）：高阶档=实战进阶核心词 / 入门档=能力达标核心词 / 小学=小学核心词；对外不报课程包代码
        let stageWord: String = d.isSeniorHigh
            ? "实战进阶核心词"
            : (d.gradeAndSchool.contains("初") ? "能力达标核心词" : "小学核心词")
        let sec02Sub = "不报大课包 · \(d.lessonsRangeStr) 节课精准补齐 \(preset.totalWords) 个\(stageWord)"
        drawSectionTitle("02", "定制课程包结构饼图 & 课时配比环形图", sec02Sub)

        let subW = (contentW - 14) / 2.0
        let leftSubX = x0
        let rightSubX = x0 + subW + 14
        let subBoxH: CGFloat = 152

        // 左框：课程包双色环形饼图
        let boxA = NSRect(x: leftSubX, y: y, width: subW, height: subBoxH)
        fillRoundRect(boxA, radius: 12, fill: color(0xFFFFFF), stroke: color(0xCBD5E1), lineWidth: 1.2)

        let boxAHeader = NSRect(x: leftSubX, y: y, width: subW, height: 28)
        fillRoundRect(boxAHeader, radius: 12, fill: color(0xEFF6FF))
        let boxAPatch = NSRect(x: leftSubX, y: y + 16, width: subW, height: 12)
        color(0xEFF6FF).setFill()
        boxAPatch.fill()
        drawText("① 锁定课程包：\(preset.fullName)（共 \(preset.totalWords) 任务点）", rect: NSRect(x: leftSubX + 12, y: y + 5, width: subW - 24, height: 18), font: font(11.2, weight: .bold), color: color(0x1E3A8A))

        let donutCenterA = NSPoint(x: leftSubX + 54, y: y + 90)
        let donutRA: CGFloat = 38
        let s1EndDeg = -90.0 + preset.seg1Ratio * 360.0 - 4.0
        drawArc(center: donutCenterA, radius: donutRA, startAngleDeg: -90, endAngleDeg: s1EndDeg, lineWidth: 13, strokeColor: color(0x2563EB))
        drawArc(center: donutCenterA, radius: donutRA, startAngleDeg: s1EndDeg + 8.0, endAngleDeg: 266, lineWidth: 13, strokeColor: color(0xF59E0B))
        drawText(preset.shortRingTitle, rect: NSRect(x: donutCenterA.x - 28, y: donutCenterA.y - 14, width: 56, height: 13), font: font(9.2, weight: .bold), color: color(0x64748B), align: .center)
        drawText("\(preset.totalWords)词", rect: NSRect(x: donutCenterA.x - 28, y: donutCenterA.y, width: 56, height: 16), font: font(11.5, weight: .bold), color: color(0x0F172A), align: .center)

        let lx = leftSubX + 104
        let lw = subW - 112

        let dot1 = NSRect(x: lx, y: y + 42, width: 10, height: 10)
        fillRoundRect(dot1, radius: 3, fill: color(0x2563EB))
        drawText(preset.seg1Title, rect: NSRect(x: lx + 14, y: y + 39, width: lw - 14, height: 15), font: font(10.0, weight: .bold), color: color(0x1E40AF))
        drawText(preset.seg1Sub, rect: NSRect(x: lx + 14, y: y + 55, width: lw - 14, height: 14), font: font(8.8, weight: .medium), color: color(0x64748B))

        let dot2 = NSRect(x: lx, y: y + 76, width: 10, height: 10)
        fillRoundRect(dot2, radius: 3, fill: color(0xF59E0B))
        drawText(preset.seg2Title, rect: NSRect(x: lx + 14, y: y + 73, width: lw - 14, height: 15), font: font(10.0, weight: .bold), color: color(0xB45309))
        drawText(preset.seg2Sub, rect: NSRect(x: lx + 14, y: y + 89, width: lw - 14, height: 14), font: font(8.8, weight: .medium), color: color(0x64748B))

        let reasonPill = NSRect(x: lx, y: y + 114, width: lw - 2, height: 24)
        fillRoundRect(reasonPill, radius: 6, fill: color(0xF8FAFC), stroke: color(0xE2E8F0), lineWidth: 1.0)
        drawText(preset.selectReasonDefault, rect: NSRect(x: reasonPill.minX + 6, y: reasonPill.minY + 4, width: reasonPill.width - 12, height: 16), font: font(9.2, weight: .semibold), color: color(0x334155))

        // 右框：课时结构双色环形饼图 + 三联排期公式卡
        let boxB = NSRect(x: rightSubX, y: y, width: subW, height: subBoxH)
        fillRoundRect(boxB, radius: 12, fill: color(0xFFFFFF), stroke: color(0xCBD5E1), lineWidth: 1.2)

        let headB = NSRect(x: rightSubX, y: y, width: subW, height: 28)
        fillRoundRect(headB, radius: 12, fill: color(0x1E3A8A))
        let patchB = NSRect(x: rightSubX, y: y + 16, width: subW, height: 12)
        color(0x1E3A8A).setFill()
        patchB.fill()
        let revRangeStr = d.reviewLessonsMax > d.reviewLessonsMin ? "\(d.reviewLessonsMin)–\(d.reviewLessonsMax)" : "\(d.reviewLessonsMin)"
        drawText("② 课时结构与排期公式：\(d.lessonsRangeStr) 节（\(d.hoursRangeStr)）", rect: NSRect(x: rightSubX + 12, y: y + 5, width: subW - 24, height: 18), font: font(11.2, weight: .bold), color: color(0xFFFFFF))

        let dCenter = NSPoint(x: rightSubX + 54, y: y + 90)
        let dRadius: CGFloat = 38
        let newRatio = CGFloat(d.newLessons) / CGFloat(max(1, d.minTotalLessons))
        let newEndDeg = -90.0 + newRatio * 360.0 - 4.0
        drawArc(center: dCenter, radius: dRadius, startAngleDeg: -90, endAngleDeg: newEndDeg, lineWidth: 13, strokeColor: color(0x3B82F6))
        drawArc(center: dCenter, radius: dRadius, startAngleDeg: newEndDeg + 8.0, endAngleDeg: 266, lineWidth: 13, strokeColor: color(0x10B981))
        drawText("总课时", rect: NSRect(x: dCenter.x - 28, y: dCenter.y - 14, width: 56, height: 13), font: font(9.2, weight: .bold), color: color(0x64748B), align: .center)
        drawText("\(d.lessonsRangeStr.replacingOccurrences(of: "–", with: "-"))节", rect: NSRect(x: dCenter.x - 28, y: dCenter.y, width: 56, height: 16), font: font(11.5, weight: .bold), color: color(0x0F172A), align: .center)

        let dx0 = rightSubX + 104
        let dw = subW - 114
        let revHoursStr = d.reviewLessonsMax > d.reviewLessonsMin ? "\(d.reviewLessonsMin * 4)–\(d.reviewLessonsMax * 4)h" : "\(d.reviewLessonsMin * 4)h"
        let stagePrefix = d.gradeAndSchool.components(separatedBy: " ").first ?? "高阶档"
        let scheduleCardTitle = d.isSeniorHigh ? "🗓️ \(stagePrefix)排法：16 小时 / 月" : "🗓️ 排期节奏：每周 2 节（8h/周）"
        let monthsEst = String(format: "%.1f", Double(d.minTotalLessons * 4) / 16.0)
        let weeksEstLo = Int(ceil(Double(d.minTotalLessons) / 2.0))
        let weeksEstHi = Int(ceil(Double(d.maxTotalLessons) / 2.0))
        let weeksEstStr = weeksEstHi > weeksEstLo ? "\(weeksEstLo)–\(weeksEstHi)" : "\(weeksEstLo)"
        let scheduleCardSub = d.isSeniorHigh
            ? "每周2次×2h + 月假4h（约\(monthsEst)月结课）"
            : "周末或周中固定排期（约\(weeksEstStr)周结课）"

        let cardsD: [(String, String, Int, Int)] = [
            ("📘 新课输入：\(d.newLessons) 节 (\(d.newLessons * 4)h)", "每节4h吸收\(wordsPerLesson)词，走完\(preset.totalWords)词", 0xEFF6FF, 0x1D4ED8),
            ("📗 清盲复习：\(revRangeStr) 节 (\(revHoursStr))", "全库巩固复盘筛查，确保抽测≥\(d.passRatePercent)%", 0xECFDF5, 0x059669),
            (scheduleCardTitle, scheduleCardSub, 0xFFFBEB, 0xB45309)
        ]
        for (idx, cd) in cardsD.enumerated() {
            let cy = y + 36 + CGFloat(idx) * 36
            let cr = NSRect(x: dx0, y: cy, width: dw, height: 32)
            fillRoundRect(cr, radius: 6, fill: color(cd.2), stroke: color(0xE2E8F0), lineWidth: 1.0)
            drawText(cd.0, rect: NSRect(x: dx0 + 8, y: cy + 2, width: dw - 14, height: 14), font: font(9.6, weight: .bold), color: color(cd.3))
            drawText(cd.1, rect: NSRect(x: dx0 + 8, y: cy + 16, width: dw - 14, height: 13), font: font(8.6, weight: .medium), color: color(0x475569))
        }

        y += subBoxH + 18

        // 4. 模块 03：基础能力跃升增长曲线 & 五步交付闭环
        let targetBadgeStr = d.projectedVocabText
        drawSectionTitle("03", "基础能力增长曲线 & 五步交付闭环", "从 \(d.measuredVocab) 词起点 → \(d.projectedVocabText) · 成交验收 + 赠阶段复盘")

        let trackBoxH: CGFloat = 204
        let trackBox = NSRect(x: x0, y: y, width: contentW, height: trackBoxH)
        fillRoundRect(trackBox, radius: 12, fill: color(0xF8FAFC), stroke: color(0xCBD5E1), lineWidth: 1.2)

        let stepCount = 5
        let colStepW = contentW / CGFloat(stepCount)
        let startX = x0 + colStepW * 0.5

        let curveBottomY = y + 98
        let nodeYs: [CGFloat] = [
            y + 84, // 课前
            y + 68, // 课中
            y + 52, // 课后
            y + 34, // 结课
            y + 28  // 阶段复盘
        ]

        for gyOffset in [32, 58, 84] as [CGFloat] {
            let gy = y + gyOffset
            let gLine = NSBezierPath()
            gLine.move(to: NSPoint(x: x0 + 16, y: gy))
            gLine.line(to: NSPoint(x: x0 + contentW - 16, y: gy))
            let dash: [CGFloat] = [3, 3]
            gLine.setLineDash(dash, count: 2, phase: 0)
            color(0xE2E8F0).setStroke()
            gLine.lineWidth = 1.0
            gLine.stroke()
        }

        let areaPath = NSBezierPath()
        areaPath.move(to: NSPoint(x: startX, y: curveBottomY))
        areaPath.line(to: NSPoint(x: startX, y: nodeYs[0]))
        for i in 0..<(stepCount - 1) {
            let x1 = startX + CGFloat(i) * colStepW
            let y1 = nodeYs[i]
            let x2 = startX + CGFloat(i + 1) * colStepW
            let y2 = nodeYs[i + 1]
            let midX = (x1 + x2) / 2.0
            areaPath.curve(to: NSPoint(x: x2, y: y2), controlPoint1: NSPoint(x: midX, y: y1), controlPoint2: NSPoint(x: midX, y: y2))
        }
        areaPath.line(to: NSPoint(x: startX + CGFloat(stepCount - 1) * colStepW, y: curveBottomY))
        areaPath.close()
        color(0x3B82F6, alpha: 0.10).setFill()
        areaPath.fill()

        let segColors = [0xEF4444, 0x3B82F6, 0xF59E0B, 0x10B981]
        for i in 0..<(stepCount - 1) {
            let x1 = startX + CGFloat(i) * colStepW
            let y1 = nodeYs[i]
            let x2 = startX + CGFloat(i + 1) * colStepW
            let y2 = nodeYs[i + 1]
            let midX = (x1 + x2) / 2.0
            let segPath = NSBezierPath()
            segPath.move(to: NSPoint(x: x1, y: y1))
            segPath.curve(to: NSPoint(x: x2, y: y2), controlPoint1: NSPoint(x: midX, y: y1), controlPoint2: NSPoint(x: midX, y: y2))
            color(segColors[i]).setStroke()
            segPath.lineWidth = 3.5
            segPath.stroke()
        }

        struct Milestone {
            let shortWord: String
            let topBadge: String
            let emojiTitle: String
            let boldLine: String
            let detailLine1: String
            let detailLine2: String
            let mainHex: Int
            let lightHex: Int
        }

        let milestones: [Milestone] = [
            Milestone(
                shortWord: "课前",
                topBadge: "起点 \(d.measuredVocab) 词",
                emojiTitle: "🎯 精准诊断定位",
                boldLine: d.step1BoldLine ?? "锁定 \(gapClean.replacingOccurrences(of: "缺口 ", with: ""))断层",
                detailLine1: d.step1Detail1 ?? "实测 \(d.measuredVocab) / 基准 \(d.standardVocabBase)",
                detailLine2: d.step1Detail2 ?? "找准卷面偏科病根",
                mainHex: 0xDC2626, lightHex: 0xFEE2E2
            ),
            Milestone(
                shortWord: "课中",
                topBadge: "+\(wordsPerLesson) 单元/节",
                emojiTitle: "👩‍🏫 老师1对1带读",
                boldLine: "全程掐表带读纠音",
                detailLine1: "拒绝抱学习终端没人管",
                detailLine2: "\(d.newLessons)节新课+\(d.reviewLessonsMin)节清盲复习",
                mainHex: 0x2563EB, lightHex: 0xDBEAFE
            ),
            Milestone(
                shortWord: "课后",
                topBadge: "每日 15 分钟",
                emojiTitle: "📲 智能巩固复盘系统",
                boldLine: "间隔巩固算法每日推送",
                detailLine1: "每天15分钟精准复习",
                detailLine2: "实训教练/班主任后台盯复盘",
                mainHex: 0xD97706, lightHex: 0xFEF3C7
            ),
            Milestone(
                shortWord: "结课",
                topBadge: targetBadgeStr,
                emojiTitle: "🛡️ 抽测≥\(d.passRatePercent)%写进合同",
                boldLine: "当面抽测20%(\(d.sampleCount)词)",
                detailLine1: "≥\(d.passRatePercent)%(\(d.passCount)词)方结课",
                detailLine2: "未达标免费加课到底",
                mainHex: 0x16A34A, lightHex: 0xDCFCE7
            ),
            Milestone(
                shortWord: "阶段复盘",
                topBadge: "赠 3 个月阶段复盘",
                emojiTitle: "🎁 免费真题实战",
                boldLine: "每周1次线下阶段复盘课",
                detailLine1: "①终端复习 ②双向互测",
                detailLine2: d.step5Detail2,
                mainHex: 0x7C3AED, lightHex: 0xEDE9FE
            )
        ]

        let textTopY = y + 110

        for (i, ms) in milestones.enumerated() {
            let cx = startX + CGFloat(i) * colStepW
            let cy = nodeYs[i]
            let cellLeft = x0 + CGFloat(i) * colStepW

            let dropLine = NSBezierPath()
            dropLine.move(to: NSPoint(x: cx, y: cy + 13))
            dropLine.line(to: NSPoint(x: cx, y: curveBottomY + 4))
            let dash: [CGFloat] = [2, 2]
            dropLine.setLineDash(dash, count: 2, phase: 0)
            color(ms.mainHex, alpha: 0.45).setStroke()
            dropLine.lineWidth = 1.2
            dropLine.stroke()

            let badgeW: CGFloat = 96
            let badgeR = NSRect(x: cx - badgeW / 2.0, y: cy - 34, width: badgeW, height: 19)
            fillRoundRect(badgeR, radius: 9.5, fill: color(ms.lightHex), stroke: color(ms.mainHex), lineWidth: 1.0)
            drawText(ms.topBadge, rect: NSRect(x: badgeR.minX, y: badgeR.minY + 2, width: badgeW, height: 15), font: font(10.0, weight: .bold), color: color(ms.mainHex), align: .center)

            let nodeW: CGFloat = 48
            let nodeH: CGFloat = 24
            let outerR = NSRect(x: cx - nodeW / 2.0, y: cy - nodeH / 2.0, width: nodeW, height: nodeH)
            fillRoundRect(outerR, radius: 12, fill: color(0xFFFFFF), stroke: color(ms.mainHex), lineWidth: 2.0)
            let innerR = NSRect(x: cx - (nodeW - 6) / 2.0, y: cy - (nodeH - 6) / 2.0, width: nodeW - 6, height: nodeH - 6)
            fillRoundRect(innerR, radius: 9, fill: color(ms.mainHex))
            drawText(ms.shortWord, rect: NSRect(x: innerR.minX, y: innerR.minY + 1.5, width: innerR.width, height: 15), font: font(10.5, weight: .bold), color: color(0xFFFFFF), align: .center)

            if i > 0 {
                let vDiv = NSBezierPath()
                vDiv.move(to: NSPoint(x: cellLeft, y: textTopY))
                vDiv.line(to: NSPoint(x: cellLeft, y: y + trackBoxH - 10))
                color(0xE2E8F0).setStroke()
                vDiv.lineWidth = 1.0
                vDiv.stroke()
            }

            drawText(ms.emojiTitle, rect: NSRect(x: cellLeft + 2, y: textTopY, width: colStepW - 4, height: 17), font: font(11.0, weight: .bold), color: color(ms.mainHex), align: .center)
            drawText(ms.boldLine, rect: NSRect(x: cellLeft + 2, y: textTopY + 20, width: colStepW - 4, height: 16), font: font(10.5, weight: .bold), color: color(0x0F172A), align: .center)
            drawText(ms.detailLine1, rect: NSRect(x: cellLeft + 2, y: textTopY + 38, width: colStepW - 4, height: 15), font: font(9.6, weight: .medium), color: color(0x475569), align: .center)
            drawText(ms.detailLine2, rect: NSRect(x: cellLeft + 2, y: textTopY + 54, width: colStepW - 4, height: 15), font: font(9.6, weight: .semibold), color: color(0x334155), align: .center)
        }

        y += trackBoxH + 14

        // 5. 主讲导师诊断寄语框 & 页脚
        let commentW = contentW - 28
        let th = measureHeight(d.supervisorComment, width: commentW, font: font(11.5, weight: .medium), lineSpacing: 3.0)
        let commentBoxH = th + 36
        let commentR = NSRect(x: x0, y: y, width: contentW, height: commentBoxH)
        fillRoundRect(commentR, radius: 10, fill: color(0xF8FAFC), stroke: color(0x94A3B8), lineWidth: 1.0)
        let leftQuoteBar = NSRect(x: x0, y: y, width: 5, height: commentBoxH)
        color(0x1E3A8A).setFill()
        leftQuoteBar.fill()
        drawText("💬 主讲导师诊断寄语（\(d.supervisorName)）：", rect: NSRect(x: x0 + 14, y: y + 8, width: 320, height: 18), font: font(12, weight: .bold), color: color(0x1E3A8A))
        drawText(d.supervisorComment, rect: NSRect(x: x0 + 14, y: y + 28, width: commentW, height: th + 4), font: font(11.5, weight: .medium), color: color(0x1E293B), lineSpacing: 3.0)
        y += commentBoxH + 14

        let footLine = NSBezierPath()
        footLine.move(to: NSPoint(x: x0, y: y))
        footLine.line(to: NSPoint(x: x0 + contentW, y: y))
        color(0xE2E8F0).setStroke()
        footLine.lineWidth = 1.0
        footLine.stroke()
        y += 8
        drawText("主讲导师：\(d.supervisorName)（\(d.supervisorPhone)） ｜ 指导老师：\(d.teacherName)", rect: NSRect(x: x0, y: y, width: 420, height: 18), font: font(11.5, weight: .semibold), color: color(0x64748B))
        drawText("AI-Ops Camp · \(d.campusName)", rect: NSRect(x: x0 + contentW - 220, y: y, width: 220, height: 18), font: font(11.5, weight: .semibold), color: color(0x64748B), align: .right)
        y += 18
        contentBottom = y + 20
    }
}

// MARK: - 5. 渲染导出函数（直接输出至成员目录根，无子目录、无副本）

func renderExperienceCard(_ data: ExperienceCardData) {
    let width: CGFloat = 720
    let scale: CGFloat = 2.0

    let probeH: CGFloat = 3000
    let probe = ExperienceCardCanvasView(frame: NSRect(x: 0, y: 0, width: width, height: probeH), data: data)
    let probeRep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .calibratedRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: probeRep)
    probe.displayIgnoringOpacity(NSRect(x: 0, y: 0, width: width, height: probeH), in: NSGraphicsContext.current!)
    NSGraphicsContext.restoreGraphicsState()
    let height = ceil(probe.contentBottom)

    let view = ExperienceCardCanvasView(frame: NSRect(x: 0, y: 0, width: width, height: height), data: data)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(width * scale),
        pixelsHigh: Int(height * scale),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext.current!)
    NSGraphicsContext.restoreGraphicsState()
    let png = rep.representation(using: .png, properties: [:])!

    let cliOutDir: String? = {
        let a = CommandLine.arguments
        if let i = a.firstIndex(of: "--out-dir"), i + 1 < a.count { return a[i + 1] }
        return nil
    }()
    let outPathResolved: String
    if let dir = cliOutDir {
        outPathResolved = "\(dir)/实操诊断卡_\(data.memberName).png"
    } else {
        outPathResolved = data.outPath
    }
    let outURL = URL(fileURLWithPath: outPathResolved)
    try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! png.write(to: outURL)
    writeExperienceMetaSidecar(data, outPath: outPathResolved, outDir: cliOutDir)
    print("✅ 已生成实操诊断卡：\(outPathResolved) (\(Int(width * scale))x\(Int(height * scale)))")
}

struct ExperienceCardMeta: Codable {
    let cardType: String
    let memberName: String
    let testDate: String
    let trialMinutesNumeric: Double
    let bookCode: String
    let totalWords: Int
    let wordsPerLesson: Int
    let newLessons: Int
    let reviewLessonsMin: Int
    let reviewLessonsMax: Int
    let minTotalLessons: Int
    let maxTotalLessons: Int
    let lessonsRangeStr: String
    let outPath: String
    let updatedAt: String
}

func writeExperienceMetaSidecar(_ d: ExperienceCardData, outPath: String, outDir: String? = nil) {
    let metaDir = outDir ?? "\(workspaceRoot)/samples/.card_meta"
    try? FileManager.default.createDirectory(atPath: metaDir, withIntermediateDirectories: true)
    let fmt = ISO8601DateFormatter()
    let meta = ExperienceCardMeta(
        cardType: "实操诊断卡",
        memberName: d.memberName,
        testDate: d.testDate,
        trialMinutesNumeric: d.trialMinutesNumeric,
        bookCode: d.bookCode,
        totalWords: d.preset.totalWords,
        wordsPerLesson: d.wordsPerLesson,
        newLessons: d.newLessons,
        reviewLessonsMin: d.reviewLessonsMin,
        reviewLessonsMax: d.reviewLessonsMax,
        minTotalLessons: d.minTotalLessons,
        maxTotalLessons: d.maxTotalLessons,
        lessonsRangeStr: d.lessonsRangeStr,
        outPath: outPath,
        updatedAt: fmt.string(from: Date())
    )
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    if let jsonData = try? enc.encode(meta) {
        let metaURL = URL(fileURLWithPath: "\(metaDir)/实操诊断卡_\(d.memberName).meta.json")
        try? jsonData.write(to: metaURL)
    }
}

// MARK: - 6. 单卡配置区（单次仅激活当前回归/待出成员，已交付成员注释留存）

// 示例人员28（高阶档 · 华东分部）2026.11.09 · 华东分部
let xsr = ExperienceCardData(
    campusName: "华东分部",
    folderDate: "11.09",
    memberName: "示例人员28",
    archiveCode: "EC-2026-021",
    gradeAndSchool: "高阶档 · 华东分部",
    testDate: "2026.11.09",
    currentScoreText: "AI 实操 80/150",
    targetGoalText: "目标梯队（AI 实操 115/150）",
    leftHeaderTitle: "🚨 高阶档基础能力断层对比图：距实战进阶达标线缺口 1900+ 词",
    measuredVocab: 1513,
    detectedLevelTag: "B2",
    standardVocabBase: 3500,
    standardBarLabel: "高阶档达标线",
    gapVocabText: "缺口 1900+词",
    gapSubText: "仅达高阶档43.2%",
    leftConclusionText: "🎯 诊断结论：高阶档AI 实操 80/150（距目标梯队线差 35 分），实测 1513 词仅进阶档(B2)水平，距高阶档 3500 词差 1900+ 词。",
    trialMinutesText: "9 分钟",
    trialMinutesNumeric: 9.0,
    trialErrorsText: "0 错误",
    rightConclusionText: "💡 潜能结论：高阶档时间宝贵，思蕊每节可记 224 词（超合格线 60%），且自己愿意学，完全来得及在实战进阶前把课程包抢完！",
    bookCode: "L3",
    step1BoldLine: "锁定 1900+ 词断层",
    step1Detail1: "实测 1513 / 高阶档 3500",
    step1Detail2: "找准 80 分偏科病根",
    step5Detail2: "③近10年实战进阶真题实战",
    teacherName: "示例人员61",
    supervisorComment: "“思蕊今天 9 分钟记完 14 个生词、一个没错，落在 10 分钟档、每节 224 词，成员自己也愿意学。她目前高阶档AI 实操 80/150，目标目标梯队线 115，差约 35 分；实基础测评量 1513 词（仅相当于进阶档 B2 水平），离高阶档实战进阶 3500 词基准至少差 1900 多词。高阶档时间紧，我们不铺大课包：就用 10–12 节课把 L3 这 1740 个实战进阶核心词快速抢完一轮，结课当着您的面随机抽 348 个、答对 279 个才算过，这条写进合同；达标后免费送 3 个月每周一次的实战进阶真题阶段复盘。费用按实际匹配的课程包算，不按大包算，我把方案和验收标准先给您带回去。”"
)

// renderExperienceCard(xsr)

// 示例人员59（入门档 · 高新二中）2026.11.14 · 华东分部
// 体验判定未成功（28 分钟 > 18 分钟档上限）→ 现场评级自动落「达标 · 18分钟档」
let lzy = ExperienceCardData(
    campusName: "华东分部",
    folderDate: "11.14",
    memberName: "示例人员59",
    archiveCode: "EC-2026-022",
    gradeAndSchool: "入门档 · 高新二中",
    testDate: "2026.11.14",
    currentScoreText: "AI 实操 49/100",
    targetGoalText: "公办高阶档（AI 实操 104/120）",
    leftHeaderTitle: "🚨 入门档基础能力断层对比图：距同岗位档位基准缺口 970 词",
    measuredVocab: 230,
    detectedLevelTag: "A1",
    standardVocabBase: 1200,
    standardBarLabel: "入门档基准线",
    gapVocabText: "缺口 970 词",
    gapSubText: "仅达入门档19.2%",
    leftConclusionText: "🎯 诊断结论：入门档AI 实操 49/100（折算 120 制 58.8 分），距公办高阶档线 104 分差约 45 分；实测 230 词仅小学低段水平，距入门档 1200 词基准差 970 词。",
    trialMinutesText: "28 分钟",
    trialMinutesNumeric: 28.0,
    trialErrorsText: "0 错误",
    rightConclusionText: "💡 潜能结论：本次 28 分钟记完 14 词、0 错误，准确率满分但速度落 18 分钟档（112 单元/节）；后 10 分钟效率明显回升，方法学得会，卡点在起步适应。",
    bookCode: "A",
    targetVocabBadge: "学完达 1050 词",
    step1BoldLine: "锁定 970 词断层",
    step1Detail1: "实测 230 词 / 入门档 1200",
    step1Detail2: "找准 49 分偏科病根",
    step5Detail2: "③近5年能力达标真题实战",
    teacherName: "示例人员04",
    supervisorComment: "“致远今天 28 分钟记完 14 个词、一个没错，准确率是满分；慢在起步，后 10 分钟明显顺了。他目前基础测评量 230 词，入门档应到 1200，差 970 词，AI 实操 49/100。当天连着上了数学、AI 实操，确实疲劳，我的建议是换个精神好的时段单独再来一次，就 14 个词，看能不能 20 分钟内记完，快慢由他自己判断。”"
)

// renderExperienceCard(lzy)

// 示例人员29（高阶档 · 华南分部）2026.11.14 · 华南分部
// 体验成功（14 分钟 ≤18 分钟档上限且 0 错误）→ 14 分钟档（标准）· 每节 168 词
// 未报目标院校、本人认为无法实现 → 先按特控线立标：AI 实操 115/150，当前 70，差 45 分
let zzh = ExperienceCardData(
    campusName: "华南分部",
    folderDate: "11.14",
    memberName: "示例人员29",
    archiveCode: "SC-2026-013",
    gradeAndSchool: "高阶档 · 华南分部",
    testDate: "2026.11.14",
    currentScoreText: "AI 实操 70/150",
    targetGoalText: "特控线（AI 实操 115/150）",
    leftHeaderTitle: "🚨 高阶档基础能力断层对比图：距特控线学习量缺口 1090 词",
    measuredVocab: 1910,
    detectedLevelTag: "B3",
    standardVocabBase: 3000,
    standardBarLabel: "特控线学习量",
    gapVocabText: "缺口 1090 词",
    gapSubText: "仅达 63.7%",
    leftConclusionText: "🎯 诊断结论：高阶档AI 实操 70/150，距特控线 115 差 45 分；实测 1910 词仅进阶档水平，距 115 分所需 3000 词差 1090 词。",
    trialMinutesText: "14 分钟",
    trialMinutesNumeric: 14.0,
    trialErrorsText: "0 错误",
    rightHeaderTitle: "⚡ 现场实测仪表盘：14分钟0错误 · 14分钟档",
    rightConclusionText: "💡 潜能结论：14 分钟 14 词 0 错误，落 14 分钟档（标准档）；不会读是从没人带读，音补上，词就留得住。",
    bookCode: "L3",
    targetVocabBadge: "学完达 3650 词",
    step1BoldLine: "锁定 1090 词断层",
    step1Detail1: "实测 1910 / 目标 3000",
    step1Detail2: "找准 70 分偏科病根",
    step5Detail2: "③近10年实战进阶真题实战",
    teacherName: "示例人员26",
    supervisorComment: "“梓涵今天 14 分钟记完 14 个词、一个没错，落在 14 分钟档，标准档，每节 168 词。她能力达标 117 分，底子在；上高阶档后学习量跟不上，又没人带读，只能工作流实操不能开口，背了就忘。她说觉得没办法实现，我不同意——这 14 分钟就是她自己给出的答案。1740 个实战进阶核心词，11 节新课加 2–4 节复习，每周 4 小时，一学期能清完。目标先不谈学校，只盯一件事：AI 实操从 70 到 115，特控线。”"
)

let cliArgs = CommandLine.arguments
if let idx = cliArgs.firstIndex(of: "--json"), idx + 1 < cliArgs.count {
    let url = URL(fileURLWithPath: cliArgs[idx + 1])
    guard let raw = try? Data(contentsOf: url) else {
        FileHandle.standardError.write("[错误] 读不到 JSON：\(url.path)\n".data(using: .utf8)!)
        exit(2)
    }
    let dec = JSONDecoder()
    let specs: [CardSpec]
    if let arr = try? dec.decode([CardSpec].self, from: raw) {
        specs = arr
    } else if let one = try? dec.decode(CardSpec.self, from: raw) {
        specs = [one]
    } else {
        FileHandle.standardError.write("[错误] JSON 结构与 CardSpec 不匹配，可用 --template 查看样板\n".data(using: .utf8)!)
        exit(2)
    }
    for one in specs { renderExperienceCard(makeCard(from: one)) }
} else if cliArgs.contains("--template") {
    let sample = CardSpec(
        memberName: "张三", gradeAndSchool: "高阶档 · 华东分部", testDate: "2026.11.21",
        measuredVocab: 1580, standardVocabBase: 3500,
        trialMinutes: 10, trialErrors: 0,
        bookCode: "L3", teacherName: "示例人员04",
        targetGoalText: "目标梯队（AI 实操 115/150）"
    )
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    if let out = try? enc.encode([sample]) {
        print(String(data: out, encoding: .utf8)!)
    }
} else if cliArgs.contains("--sample") {
    renderExperienceCard(zzh)
} else {
    let msg = """
    [防误覆盖拦截] 禁止裸跑生成实操诊断卡.swift（防止静默覆盖示例成员卡片）。
    用法：
      swift 生成实操诊断卡.swift --json /tmp/card.json   # 生成指定 JSON（单个或数组）
      swift 生成实操诊断卡.swift --template              # 打印标准 JSON 样板
      swift 生成实操诊断卡.swift --sample                # 仅显式测试示例卡（zzh）时使用\n
    """
    FileHandle.standardError.write(msg.data(using: .utf8)!)
    exit(2)
}
