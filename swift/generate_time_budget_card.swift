#!/usr/bin/env swift
// ============================================================================
// AI-Ops Camp · 智能学习交付项目 · 年度职业提效行程图 / 提效账单卡生成器（V3 行程图版）
// 存放位置：03 成员档案/_模板/生成提效账单卡.swift
//
// 视觉定位（与《实操诊断卡》彻底区分）：
//   - 横版 840pt × 520pt（@2x = 1680×1040px）精密「年度提效路线图」
//   - 暖白纸底(#F6F3EC) + 细工程网格 + 石墨黑(#1C1917) + 酸橙绿(#65A30D) + 朱橙(#EA580C)
//   - 核心机制：同一把月度时间尺贯穿全图，A（现在启动）vs B（延后启动）等长任务条直接对齐刻度
//
// 口径严谨性（严格对齐 SOP v2.1 4.12 & 4.13）：
//   - 未来年份（2027/2028/2029）合格考统一标为「7月初（往年3–6日）」，不套用往年具体日历
//   - 高阶档 3月上旬示例市一模、4月二模、6月7–9日实战进阶；进阶档 3月报名、4月春季岗位晋升窗口、6月20–22日能力达标
//
// 用法：
//   swift "03 成员档案/_模板/生成提效账单卡.swift" --json /tmp/time_cards.json
// ============================================================================

import Cocoa

let SUPERVISOR_PHONE = "13800000000"

/// 对外课程包名称映射（对齐实操诊断卡 SOP 对外命名，不直接向决策人暴露内部裸代号）
let BOOK_DISPLAY_NAMES: [String: String] = [
    "A": "基础版（小学核心）",
    "A+": "衔接培优版（小升初）",
    "B1": "初级衔接版（七八岗位档位）",
    "B2": "入门档进阶版（八九岗位档位）",
    "L2": "职场实操完整版",
    "B+": "初升高高分培优版",
    "BG": "入门档高频急救特训版",
    "C1": "初级基础重建版",
    "C2": "高阶档进阶版",
    "L3": "实战进阶核心版",
    "C+": "实战进阶高分培优版",
    "CG1": "实战进阶高频特训一阶",
    "CG2": "实战进阶高频特训二阶"
]

/// 从体验日期（优先 testDate，其次 folderDate）解析起算年月；无法解析时取当前年月
func parseStartYearMonth(testDate: String?, folderDate: String) -> (Int, Int) {
    let candidates = [testDate ?? "", folderDate]
    let now = Calendar.current.dateComponents([.year, .month], from: Date())
    let curY = now.year ?? 2026
    let curM = now.month ?? 12
    let acadStartY = curM >= 9 ? curY : (curY - 1)

    for raw in candidates {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { continue }
        if let m = s.range(of: #"^(\d{4})[.\-/](\d{1,2})"#, options: .regularExpression) {
            let parts = s[m].components(separatedBy: CharacterSet(charactersIn: ".-/"))
            if parts.count >= 2, let y = Int(parts[0]), let mo = Int(parts[1]), (1...12).contains(mo) {
                return (y, mo)
            }
        }
        if let m = s.range(of: #"^(\d{1,2})[.\-/](\d{1,2})"#, options: .regularExpression) {
            let parts = s[m].components(separatedBy: CharacterSet(charactersIn: ".-/"))
            if parts.count >= 2, let mo = Int(parts[0]), (1...12).contains(mo) {
                let y = mo >= 9 ? acadStartY : (acadStartY + 1)
                return (y, mo)
            }
        }
    }
    return (curY, curM)
}

// MARK: - 1. 线性月度坐标辅助（锚点 2026.11，运行时按体验日期动态平移）

struct MilestonePin {
    let monthOffset: Double  // 距 2026.11 的月数（如 2027.03 = 4.0, 2027.07 = 8.0）
    let dateLabel: String    // 紧凑时间标签
    let title: String        // 考试/节点名
    let occupyNote: String   // 「这时会被什么占用」
    let isWindow: Bool       // true = 绿色窗口起点/节点，false = 朱橙挤压节点
    let lane: Int            // 0 = 轨道上方标签, 1 = 轨道下方标签（错落防重叠）
}

struct SqueezeBand {
    let startOffset: Double
    let endOffset: Double
    let label: String
}

struct GradeItineraryConfig {
    let stageKey: String
    let examName: String           // "2028年实战进阶"
    let totalMonths: Double        // 轨道总月数（2026.11 到毕业大考）
    let startYear: Int             // 2026
    let startMonth: Int            // 11
    let windowEndOffset: Double    // 黄金补词窗结束偏移（月）
    let delayStartOffset: Double   // 延后启动起点偏移（如 2027.03 = 4.0）
    let delayLabel: String         // "若拖到春季开学（2027.03起）"
    let topJudgment: String        // 顶栏核心判断
    let squeezeNote: String        // B 条撞上的挤压说明
    let clientOneLiner: String     // 对成员一句话
    let memberOneLiner: String    // 对成员下一步行动
    let squeezeBands: [SqueezeBand]
    let pins: [MilestonePin]
}

let GRADE_ITINERARIES: [String: GradeItineraryConfig] = [
    "入门档": GradeItineraryConfig(
        stageKey: "入门档", examName: "Q2 效率验收", totalMonths: 7.5, startYear: 2026, startMonth: 11,
        windowEndOffset: 3.0, delayStartOffset: 3.5, delayLabel: "若拖到明年春招/Q1后（2027.03起）",
        topJudgment: "当前（2026.12–春节前）是年度业务大促前的完整 AI 提效窗口",
        squeezeNote: "直接撞上 Q1 团队绩效考核 + 4月业务旺季高压区",
        clientOneLiner: "春节前完成 L1–L2 核心工作流搭建，能完美避开 Q1 业务高峰期的加班挤压。",
        memberOneLiner: "趁当前业务相对平稳，按每周 1–2 次实训把日常重复报表自动化，Q1 直接省出 40% 工时。",
        squeezeBands: [
            SqueezeBand(startOffset: 4.0, endOffset: 7.5, label: "Q1 团队考核→春季业务旺季→年中复盘")
        ],
        pins: [
            MilestonePin(monthOffset: 0.0, dateLabel: "2026.12", title: "实训起步基准", occupyNote: "Prompt 结构化入门", isWindow: true, lane: 1),
            MilestonePin(monthOffset: 2.2, dateLabel: "2027.01–02", title: "春节前集中实训窗", occupyNote: "整块搭建核心工作流", isWindow: true, lane: 0),
            MilestonePin(monthOffset: 4.2, dateLabel: "2027.03中", title: "Q1 团队考核节点", occupyNote: "自动化流程上线试跑", isWindow: false, lane: 1),
            MilestonePin(monthOffset: 5.5, dateLabel: "2027.04", title: "春季业务峰值", occupyNote: "高频数据处理期", isWindow: false, lane: 0),
            MilestonePin(monthOffset: 6.5, dateLabel: "2027.05", title: "年中项目答辩", occupyNote: "跨部门提效成果展示", isWindow: false, lane: 1),
            MilestonePin(monthOffset: 7.3, dateLabel: "2027.06", title: "年度能力认证", occupyNote: "岗位晋升/评级定档", isWindow: false, lane: 0)
        ]
    ),
    "进阶档": GradeItineraryConfig(
        stageKey: "进阶档", examName: "2027 职场提效", totalMonths: 7.5, startYear: 2026, startMonth: 11,
        windowEndOffset: 3.0, delayStartOffset: 3.5, delayLabel: "若拖到 Q1 开工后（2027.03起）",
        topJudgment: "距离 Q1 业务考核仅剩约 3 个月，春节前是唯一整块实训窗",
        squeezeNote: "撞上 3 月 Q1 团队考核 + 4 月春季岗位晋升窗口",
        clientOneLiner: "春季晋升窗口将直接考察 AI 提效落地案例；现在启动能在 3 月考核前跑通全套业务工作流。",
        memberOneLiner: "按每周 2 节节奏在春节前抢完 L2 核心模块，Q1 考核直接拿出可量化提效案例。",
        squeezeBands: [
            SqueezeBand(startOffset: 4.0, endOffset: 7.5, label: "3月考核→4月春季岗位晋升窗口→6月年中复盘")
        ],
        pins: [
            MilestonePin(monthOffset: 0.0, dateLabel: "2026.12", title: "实训评估起点", occupyNote: "锁定核心提效痛点", isWindow: true, lane: 1),
            MilestonePin(monthOffset: 2.2, dateLabel: "2027.01–02", title: "春节前集中实训窗", occupyNote: "唯一整块搭流期", isWindow: true, lane: 0),
            MilestonePin(monthOffset: 4.2, dateLabel: "2027.03中", title: "Q1 团队考核节点", occupyNote: "业务自动化实战上线", isWindow: false, lane: 1),
            MilestonePin(monthOffset: 5.5, dateLabel: "2027.04", title: "春季岗位晋升窗口", occupyNote: "实操项目成果评审", isWindow: false, lane: 0),
            MilestonePin(monthOffset: 6.5, dateLabel: "2027.05", title: "年中项目答辩", occupyNote: "部门标杆案例复盘", isWindow: false, lane: 1),
            MilestonePin(monthOffset: 7.3, dateLabel: "2027.06", title: "年度能力认证", occupyNote: "AI 工作流专家认证", isWindow: false, lane: 0)
        ]
    ),
    "高阶档": GradeItineraryConfig(
        stageKey: "高阶档", examName: "2027 Agent 落地", totalMonths: 7.5, startYear: 2026, startMonth: 11,
        windowEndOffset: 2.5, delayStartOffset: 3.0, delayLabel: "若拖到 Q1 旺季（2027.02后）",
        topJudgment: "距离企业级 Agent 交付评审仅剩 3 个月，春节前是最后整块冲刺窗",
        squeezeNote: "撞上 2 月年度规划评审 + 3 月跨部门协同上线",
        clientOneLiner: "Q1 跨部门协同上线后几乎无整块调试时间；现在完成 Agent 编排训练，开年即可直接交付生产。",
        memberOneLiner: "按 16 小时/月节奏在春节前打通多 Agent 协同与异常兜底，不把架构隐患带进业务高峰。",
        squeezeBands: [
            SqueezeBand(startOffset: 3.0, endOffset: 7.5, label: "2月架构评审→3月全量上线→6月年度认证")
        ],
        pins: [
            MilestonePin(monthOffset: 0.0, dateLabel: "2026.12", title: "高阶架构起点", occupyNote: "锁定多 Agent 编排场景", isWindow: true, lane: 1),
            MilestonePin(monthOffset: 1.5, dateLabel: "2027.01", title: "核心链路联调", occupyNote: "完成沙盒压力测试", isWindow: true, lane: 0),
            MilestonePin(monthOffset: 3.0, dateLabel: "2027.02", title: "年度规划评审", occupyNote: "交付可运行 MVP", isWindow: false, lane: 1),
            MilestonePin(monthOffset: 4.1, dateLabel: "2027.03上旬", title: "跨部门上线试跑", occupyNote: "全链路监控与兜底", isWindow: false, lane: 0),
            MilestonePin(monthOffset: 5.2, dateLabel: "2027.04", title: "提效复盘验收", occupyNote: "ROI 量化报告输出", isWindow: false, lane: 1),
            MilestonePin(monthOffset: 7.2, dateLabel: "2027.06", title: "年度能力认证", occupyNote: "L3 Agent 专家定档", isWindow: false, lane: 0)
        ]
    )
]

func resolveItinerary(_ gradeAndSchool: String, startYear: Int, startMonth: Int) -> GradeItineraryConfig? {
    let head = gradeAndSchool.components(separatedBy: "·").first?.trimmingCharacters(in: .whitespaces) ?? ""
    guard let key = ["入门档", "入门档", "进阶档", "进阶档", "高阶档", "高阶档"].first(where: { head.contains($0) }),
          let base = GRADE_ITINERARIES[key] else {
        return nil
    }
    let shift = Double((startYear - base.startYear) * 12 + (startMonth - base.startMonth))
    if abs(shift) < 0.01 { return base }

    let startLabel = String(format: "%d.%02d", startYear, startMonth)
    let newTotal = max(1.5, base.totalMonths - shift)
    let newWinEnd = max(0.5, min(newTotal, base.windowEndOffset - shift))
    let newDelay = max(0.5, min(max(0.5, newTotal - 0.5), base.delayStartOffset - shift))

    let newBands: [SqueezeBand] = base.squeezeBands.compactMap { sb in
        let s = max(0.0, sb.startOffset - shift)
        let e = min(newTotal, sb.endOffset - shift)
        return (e - s) >= 0.2 ? SqueezeBand(startOffset: s, endOffset: e, label: sb.label) : nil
    }

    var newPins: [MilestonePin] = base.pins.compactMap { p in
        let off = p.monthOffset - shift
        guard off >= -0.15 else { return nil }
        return MilestonePin(monthOffset: max(0.0, off), dateLabel: p.dateLabel, title: p.title, occupyNote: p.occupyNote, isWindow: p.isWindow, lane: p.lane)
    }
    if newPins.first.map({ $0.monthOffset > 0.25 }) ?? true {
        let startLane = (newPins.first?.monthOffset ?? 99) < 1.3 && newPins.first?.lane == 1 ? 0 : 1
        let startPin = MilestonePin(monthOffset: 0.0, dateLabel: startLabel, title: "\(key)当前起点", occupyNote: "按本次体验起算", isWindow: true, lane: startLane)
        newPins.insert(startPin, at: 0)
    }

    var newJudgment = base.topJudgment.replacingOccurrences(of: "2026.11", with: startLabel)
    var newMemberLine = base.memberOneLiner
    if key == "进阶档" {
        let remExam = max(1, (2027 - startYear) * 12 + (6 - startMonth))
        let remOral = max(1, (2027 - startYear) * 12 + (4 - startMonth))
        newJudgment = "距离春季考核仅剩约 \(remExam) 个月，春节前是唯一整块实训窗"
        newMemberLine = "距离春季评审只剩\(remOral)个月，按每周2节节奏在春节前完成核心模块，项目答辩才能拿高分。"
    } else if key == "高阶档" {
        let remExam = max(1, (2027 - startYear) * 12 + (6 - startMonth))
        newJudgment = "距离业务高峰上线仅剩约 \(remExam) 个月，春节前是最后整块冲刺窗"
        newMemberLine = "趁\(startMonth)月–春节按16小时/月跑通第一阶段工作流，别把架构隐患带进业务高峰期。"
    }

    return GradeItineraryConfig(
        stageKey: base.stageKey,
        examName: base.examName,
        totalMonths: newTotal,
        startYear: startYear,
        startMonth: startMonth,
        windowEndOffset: newWinEnd,
        delayStartOffset: newDelay,
        delayLabel: base.delayLabel,
        topJudgment: newJudgment,
        squeezeNote: base.squeezeNote,
        clientOneLiner: base.clientOneLiner,
        memberOneLiner: newMemberLine,
        squeezeBands: newBands,
        pins: newPins
    )
}

// MARK: - 2. 数据模型

let scriptDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

/// 方案 B（2026-12-07 迁入 scripts/档案/）：固定工作区根常量 + AIOPS_BASE 环境变量兜底
let workspaceRoot = ProcessInfo.processInfo.environment["AIOPS_BASE"] ?? "${WORKSPACE_ROOT}"
let memberArchiveRoot = "\(workspaceRoot)/profiles"

/// 未显式给 customOutPath 时的默认落点，与实操诊断卡同规则（方案 A）
func timeCardDefaultPath(name: String) -> String {
    let enrolled = "\(memberArchiveRoot)/在册档案库/\(name)"
    var isDir: ObjCBool = false
    if FileManager.default.fileExists(atPath: enrolled, isDirectory: &isDir), isDir.boolValue {
        return "\(enrolled)/归档/提效账单卡_\(name).png"
    }
    return "\(memberArchiveRoot)/线索跟进池/提效账单卡/提效账单卡_\(name).png"
}

struct TimeCardData: Codable {
    let campusName: String
    let folderDate: String
    var testDate: String? = nil
    let memberName: String
    let gradeAndSchool: String
    let bookCode: String
    let lessonsRange: String
    let fastMonths: Double
    let supervisorName: String
    let teacherName: String
    var customOutPath: String? = nil

    var outPath: String {
        customOutPath ?? timeCardDefaultPath(name: memberName)
    }
    var startYearMonth: (Int, Int) { parseStartYearMonth(testDate: testDate, folderDate: folderDate) }
    var bookDisplayName: String { BOOK_DISPLAY_NAMES[bookCode] ?? bookCode }
    var it: GradeItineraryConfig? {
        let ym = startYearMonth
        return resolveItinerary(gradeAndSchool, startYear: ym.0, startMonth: ym.1)
    }
}

// MARK: - 3. 绘图工具（暖白工程行程图风）

func color(_ hex: Int, alpha: CGFloat = 1.0) -> NSColor {
    NSColor(
        calibratedRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
        green: CGFloat((hex >> 8) & 0xFF) / 255.0,
        blue: CGFloat(hex & 0xFF) / 255.0,
        alpha: alpha
    )
}

func font(_ size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
    let name: String
    switch weight {
    case .heavy, .black, .bold: name = "PingFangSC-Semibold"
    case .medium, .semibold:    name = "PingFangSC-Medium"
    default:                    name = "PingFangSC-Regular"
    }
    return NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size, weight: weight)
}

func drawText(_ text: String, rect: NSRect, font: NSFont, color: NSColor, align: NSTextAlignment = .left, lineSpacing: CGFloat = 2.0) {
    let style = NSMutableParagraphStyle()
    style.alignment = align
    style.lineSpacing = lineSpacing
    (text as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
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

func drawHatchedRect(_ rect: NSRect, radius: CGFloat, bg: NSColor, stripe: NSColor, border: NSColor) {
    NSGraphicsContext.saveGraphicsState()
    let clip = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    bg.setFill()
    clip.fill()
    clip.addClip()

    let step: CGFloat = 8.0
    let path = NSBezierPath()
    var x = rect.minX - rect.height
    while x < rect.maxX + rect.height {
        path.move(to: NSPoint(x: x, y: rect.maxY))
        path.line(to: NSPoint(x: x + rect.height, y: rect.minY))
        x += step
    }
    stripe.setStroke()
    path.lineWidth = 1.2
    path.stroke()
    NSGraphicsContext.restoreGraphicsState()

    border.setStroke()
    clip.lineWidth = 1.0
    clip.stroke()
}

// MARK: - 4. 年度提效路线图画布（840pt × 520pt @2x = 1680×1040px）

class ItineraryCanvasView: NSView {
    let d: TimeCardData
    let it: GradeItineraryConfig
    init(frame: NSRect, data: TimeCardData, itinerary: GradeItineraryConfig) {
        self.d = data
        self.it = itinerary
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { return true }

    override func draw(_ dirtyRect: NSRect) {

        // 1. 暖白纸色背景 + 工程图内框
        color(0xF6F3EC).setFill()
        dirtyRect.fill()

        let pad: CGFloat = 14
        let sheet = NSRect(x: pad, y: pad, width: bounds.width - pad * 2, height: bounds.height - pad * 2)
        fillRoundRect(sheet, radius: 10, fill: color(0xFAF8F3), stroke: color(0xD6D0C4), lineWidth: 1.2)

        // 细工程网格
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: sheet, xRadius: 10, yRadius: 10).addClip()
        let gridPath = NSBezierPath()
        let gStep: CGFloat = 24
        var gx = sheet.minX
        while gx < sheet.maxX {
            gridPath.move(to: NSPoint(x: gx, y: sheet.minY))
            gridPath.line(to: NSPoint(x: gx, y: sheet.maxY))
            gx += gStep
        }
        var gy = sheet.minY
        while gy < sheet.maxY {
            gridPath.move(to: NSPoint(x: sheet.minX, y: gy))
            gridPath.line(to: NSPoint(x: sheet.maxX, y: gy))
            gy += gStep
        }
        color(0xECE7DD, alpha: 0.75).setStroke()
        gridPath.lineWidth = 0.6
        gridPath.stroke()
        NSGraphicsContext.restoreGraphicsState()

        let x0: CGFloat = 34
        let cw: CGFloat = bounds.width - 68

        // 2. 极简顶栏（无大块深色背景，纯排版层级）
        fillRoundRect(NSRect(x: x0, y: 28, width: 152, height: 20), radius: 4, fill: color(0xF6F3EC), stroke: color(0xA8A29E), lineWidth: 1.0)
        drawText("AI-Ops Camp · 年度职业提效行程图", rect: NSRect(x: x0, y: 30, width: 152, height: 16), font: font(9.8, weight: .semibold), color: color(0x57534E), align: .center)

        drawText("\(d.memberName)（\(d.gradeAndSchool)）→ \(it.examName)", rect: NSRect(x: x0, y: 54, width: 460, height: 28), font: font(20.0, weight: .bold), color: color(0x1C1917))

        // 右上角核心判断徽标
        let jW: CGFloat = 326
        let jRect = NSRect(x: x0 + cw - jW, y: 30, width: jW, height: 48)
        fillRoundRect(jRect, radius: 8, fill: color(0xECFCCB), stroke: color(0x65A30D), lineWidth: 1.2)
        drawText("● 核心判断", rect: NSRect(x: jRect.minX + 12, y: jRect.minY + 6, width: 100, height: 14), font: font(9.5, weight: .bold), color: color(0x3F6212))
        drawText(it.topJudgment, rect: NSRect(x: jRect.minX + 12, y: jRect.minY + 23, width: jW - 24, height: 18), font: font(10.8, weight: .bold), color: color(0x1C1917))

        // 顶栏细分割线
        let hDiv1 = NSBezierPath()
        hDiv1.move(to: NSPoint(x: x0, y: 90))
        hDiv1.line(to: NSPoint(x: x0 + cw, y: 90))
        color(0xD6D0C4).setStroke()
        hDiv1.lineWidth = 1.0
        hDiv1.stroke()

        // 3. 主视觉：横向月度时间轨道（y = 98 .. 326）
        let trackLeft: CGFloat = x0 + 96
        let trackRight: CGFloat = x0 + cw - 24
        let trackW: CGFloat = trackRight - trackLeft
        let axisY: CGFloat = 212

        func xForMonth(_ mOffset: Double) -> CGFloat {
            let ratio = max(0.0, min(1.0, mOffset / it.totalMonths))
            return trackLeft + CGFloat(ratio) * trackW
        }

        // 轨道左上角图例
        drawText("年度提效刻度尺", rect: NSRect(x: x0, y: 100, width: 92, height: 16), font: font(11.0, weight: .bold), color: color(0x1C1917))
        fillRoundRect(NSRect(x: x0 + 110, y: 103, width: 10, height: 10), radius: 2, fill: color(0x84CC16))
        drawText("集中实训窗口", rect: NSRect(x: x0 + 124, y: 100, width: 90, height: 16), font: font(9.8, weight: .semibold), color: color(0x3F6212))
        fillRoundRect(NSRect(x: x0 + 218, y: 103, width: 10, height: 10), radius: 2, fill: color(0xEA580C))
        drawText("已核实考试/挤压期", rect: NSRect(x: x0 + 232, y: 100, width: 120, height: 16), font: font(9.8, weight: .semibold), color: color(0x9A3412))

        // 绿色窗口区 & 朱橙斜纹挤压区（底带）
        let winX1 = xForMonth(0.0)
        let winX2 = xForMonth(it.windowEndOffset)
        fillRoundRect(NSRect(x: winX1, y: axisY - 14, width: winX2 - winX1, height: 28), radius: 4, fill: color(0xECFCCB), stroke: color(0x84CC16), lineWidth: 1.0)

        for sb in it.squeezeBands {
            let sx1 = xForMonth(sb.startOffset)
            let sx2 = xForMonth(sb.endOffset)
            drawHatchedRect(NSRect(x: sx1, y: axisY - 14, width: max(12, sx2 - sx1), height: 28), radius: 4, bg: color(0xFFEDD5, alpha: 0.7), stripe: color(0xFB923C, alpha: 0.55), border: color(0xEA580C, alpha: 0.7))
        }

        // 月度刻度线（贯穿到底部对比尺，实现「同一把尺」）
        let mInt = Int(ceil(it.totalMonths))
        let stepM = it.totalMonths > 20 ? 3 : 1
        for m in 0...mInt {
            let absM = it.startMonth - 1 + m
            let yr = it.startYear + absM / 12
            let mo = (absM % 12) + 1
            let isJan = (mo == 1)
            let isGrid = (m % stepM == 0) || isJan
            if !isGrid { continue }

            let mx = xForMonth(Double(m))
            let tick = NSBezierPath()
            tick.move(to: NSPoint(x: mx, y: axisY - 20))
            tick.line(to: NSPoint(x: mx, y: 422))
            let dash: [CGFloat] = [2, 3]
            tick.setLineDash(dash, count: 2, phase: 0)
            color(isJan ? 0xC4BDB0 : 0xD6D0C4, alpha: 0.85).setStroke()
            tick.lineWidth = isJan ? 1.0 : 0.8
            tick.stroke()

            if m == 0 || isJan || (stepM == 1 && m % 2 == 0) || (stepM == 3 && mo == 7) {
                let lbl = isJan ? "\(yr).01" : String(format: "%02d月", mo)
                drawText(lbl, rect: NSRect(x: mx - 20, y: 426, width: 40, height: 12), font: font(8.5, weight: isJan ? .bold : .regular), color: color(isJan ? 0x1C1917 : 0x78716C), align: .center)
            }
        }

        // 水平主轨线
        let mainAxis = NSBezierPath()
        mainAxis.move(to: NSPoint(x: trackLeft, y: axisY))
        mainAxis.line(to: NSPoint(x: trackRight, y: axisY))
        color(0x44403C).setStroke()
        mainAxis.lineWidth = 2.0
        mainAxis.stroke()

        // 考试节点（上下错落，绝不撞车）
        for pin in it.pins {
            let px = xForMonth(pin.monthOffset)
            let pCol = pin.isWindow ? 0x65A30D : 0xEA580C
            let pBg = pin.isWindow ? 0xECFCCB : 0xFFF7ED
            let boxW: CGFloat = 104
            let bx = max(trackLeft - 36, min(trackRight - boxW + 12, px - boxW / 2.0))

            // 引线
            let stem = NSBezierPath()
            stem.move(to: NSPoint(x: px, y: axisY))
            let targetY = pin.lane == 0 ? (axisY - 40) : (axisY + 40)
            stem.line(to: NSPoint(x: px, y: targetY))
            color(pCol).setStroke()
            stem.lineWidth = 1.5
            stem.stroke()

            // 圆点
            fillRoundRect(NSRect(x: px - 6, y: axisY - 6, width: 12, height: 12), radius: 6, fill: color(0xFAF8F3), stroke: color(pCol), lineWidth: 2.5)
            fillRoundRect(NSRect(x: px - 2.5, y: axisY - 2.5, width: 5, height: 5), radius: 2.5, fill: color(pCol))

            // 节点卡片
            let cardY = pin.lane == 0 ? (axisY - 94) : (axisY + 40)
            fillRoundRect(NSRect(x: bx, y: cardY, width: boxW, height: 54), radius: 6, fill: color(pBg), stroke: color(pCol, alpha: 0.7), lineWidth: 1.0)
            drawText(pin.dateLabel, rect: NSRect(x: bx + 6, y: cardY + 5, width: boxW - 12, height: 12), font: font(8.8, weight: .bold), color: color(pCol))
            drawText(pin.title, rect: NSRect(x: bx + 6, y: cardY + 18, width: boxW - 12, height: 15), font: font(10.0, weight: .bold), color: color(0x1C1917))
            drawText(pin.occupyNote, rect: NSRect(x: bx + 6, y: cardY + 34, width: boxW - 12, height: 14), font: font(8.6, weight: .medium), color: color(0x57534E))
        }

        // 4. 同一把尺：现在启动(A) vs 延后启动(B) 等长投入条（y = 330 .. 422）
        let hDiv2 = NSBezierPath()
        hDiv2.move(to: NSPoint(x: x0, y: 326))
        hDiv2.line(to: NSPoint(x: x0 + cw, y: 326))
        color(0xD6D0C4).setStroke()
        hDiv2.lineWidth = 1.0
        hDiv2.stroke()

        drawText("同一把时间尺对比（\(d.bookDisplayName) · \(d.lessonsRange) · 约 \(String(format: "%.1f", d.fastMonths)) 个月）", rect: NSRect(x: x0, y: 332, width: 520, height: 16), font: font(10.8, weight: .bold), color: color(0x1C1917))

        let barDuration = min(d.fastMonths, it.totalMonths)

        // A 条：现在启动
        let yA: CGFloat = 356
        drawText("A · 现在启动", rect: NSRect(x: x0, y: yA + 4, width: 90, height: 16), font: font(10.0, weight: .bold), color: color(0x3F6212))
        let ax1 = xForMonth(0.0)
        let ax2 = xForMonth(barDuration)
        fillRoundRect(NSRect(x: ax1, y: yA, width: max(24, ax2 - ax1), height: 24), radius: 5, fill: color(0x65A30D))
        let finishAbs = it.startMonth - 1 + Int(round(d.fastMonths))
        let finishLabel = String(format: "%d.%02d前清完 · 避开挤压", it.startYear + finishAbs / 12, (finishAbs % 12) + 1)
        if (trackRight - ax2) >= 165 {
            drawText(finishLabel, rect: NSRect(x: ax2 + 8, y: yA + 4, width: max(165, trackRight - ax2 + 12), height: 16), font: font(9.5, weight: .bold), color: color(0x3F6212))
        } else {
            drawText(finishLabel, rect: NSRect(x: ax1 + 8, y: yA + 4, width: max(140, ax2 - ax1 - 16), height: 16), font: font(9.5, weight: .bold), color: color(0xFFFFFF))
        }

        // B 条：延后启动（等长平移）
        let yB: CGFloat = 390
        drawText("B · 延后启动", rect: NSRect(x: x0, y: yB + 4, width: 90, height: 16), font: font(10.0, weight: .bold), color: color(0x9A3412))
        let bx1 = xForMonth(it.delayStartOffset)
        let bx2 = xForMonth(min(it.totalMonths, it.delayStartOffset + barDuration))
        fillRoundRect(NSRect(x: bx1, y: yB, width: max(24, bx2 - bx1), height: 24), radius: 5, fill: color(0xEA580C))
        let rightAvail = trackRight - bx2 + 14
        let leftAvail = bx1 - trackLeft - 8
        let useRight = rightAvail >= 220 || rightAvail >= leftAvail
        let bNoteX = useRight ? (bx2 + 8) : trackLeft
        let bNoteW: CGFloat = useRight ? max(160, rightAvail - 8) : max(160, leftAvail)
        let bAlign: NSTextAlignment = useRight ? .left : .right
        let bNoteText = "\(it.delayLabel) → \(it.squeezeNote)"
        let bFont = font(8.8, weight: .bold)
        let bRect = (bNoteText as NSString).boundingRect(with: NSSize(width: bNoteW, height: 40), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: bFont])
        let bNoteY = bRect.height > 15 ? (yB - 1) : (yB + 5)
        drawText(bNoteText, rect: NSRect(x: bNoteX, y: bNoteY, width: bNoteW, height: 28), font: bFont, color: color(0x9A3412), align: bAlign, lineSpacing: 1.0)

        // 5. 收尾两句话 + 极简页脚（y = 446 .. 500）
        let hDiv3 = NSBezierPath()
        hDiv3.move(to: NSPoint(x: x0, y: 444))
        hDiv3.line(to: NSPoint(x: x0 + cw, y: 444))
        color(0xD6D0C4).setStroke()
        hDiv3.lineWidth = 1.0
        hDiv3.stroke()

        let halfW = (cw - 16) / 2.0
        drawText("对成员 · 避开什么冲突：", rect: NSRect(x: x0, y: 452, width: 160, height: 14), font: font(9.5, weight: .bold), color: color(0x9A3412))
        drawText(it.clientOneLiner, rect: NSRect(x: x0, y: 467, width: halfW, height: 28), font: font(9.3, weight: .medium), color: color(0x1C1917), lineSpacing: 1.5)

        let rx0 = x0 + halfW + 16
        drawText("对\(d.memberName) · 下一步行动：", rect: NSRect(x: rx0, y: 452, width: 160, height: 14), font: font(9.5, weight: .bold), color: color(0x3F6212))
        drawText(it.memberOneLiner, rect: NSRect(x: rx0, y: 467, width: halfW, height: 28), font: font(9.3, weight: .medium), color: color(0x1C1917), lineSpacing: 1.5)

        drawText("主讲导师：\(d.supervisorName)（\(SUPERVISOR_PHONE)） ｜ 指导老师：\(d.teacherName) ｜ AI-Ops Camp · \(d.campusName)", rect: NSRect(x: x0, y: 493, width: cw, height: 12), font: font(8.5, weight: .medium), color: color(0x78716C), align: .right)
    }
}

// MARK: - 5. 渲染导出（840×520 @2x = 1680×1040px）

@discardableResult
func renderTimeCard(_ data: TimeCardData) -> Bool {
    guard let it = data.it else {
        FileHandle.standardError.write("[ERROR] 未配置岗位档位「\(data.gradeAndSchool)」的提效账单卡行程（当前仅支持入门档～高阶档，暂不含小学），已跳过 \(data.memberName)\n".data(using: .utf8)!)
        return false
    }
    let w: CGFloat = 840
    let h: CGFloat = 520
    let scale: CGFloat = 2.0

    let view = ItineraryCanvasView(frame: NSRect(x: 0, y: 0, width: w, height: h), data: data, itinerary: it)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(w * scale), pixelsHigh: Int(h * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: w, height: h)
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
        outPathResolved = "\(dir)/提效账单卡_\(data.memberName).png"
    } else {
        outPathResolved = data.outPath
    }
    let outURL = URL(fileURLWithPath: outPathResolved)
    try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! png.write(to: outURL)
    writeTimeCardMetaSidecar(data, outPath: outPathResolved, outDir: cliOutDir)
    print("✅ 已生成提效账单卡(V3年度提效路线图)：\(outPathResolved) (\(Int(w * scale))x\(Int(h * scale)))")
    return true
}

struct TimeCardMeta: Codable {
    let cardType: String
    let memberName: String
    let bookCode: String
    let lessonsRange: String
    let fastMonths: Double
    let outPath: String
    let updatedAt: String
}

func writeTimeCardMetaSidecar(_ d: TimeCardData, outPath: String, outDir: String? = nil) {
    let metaDir = outDir ?? "\(workspaceRoot)/samples/.card_meta"
    try? FileManager.default.createDirectory(atPath: metaDir, withIntermediateDirectories: true)
    let fmt = ISO8601DateFormatter()
    let meta = TimeCardMeta(
        cardType: "提效账单卡",
        memberName: d.memberName,
        bookCode: d.bookCode,
        lessonsRange: d.lessonsRange,
        fastMonths: d.fastMonths,
        outPath: outPath,
        updatedAt: fmt.string(from: Date())
    )
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    if let jsonData = try? enc.encode(meta) {
        let metaURL = URL(fileURLWithPath: "\(metaDir)/提效账单卡_\(d.memberName).meta.json")
        try? jsonData.write(to: metaURL)
    }
}

// MARK: - 6. CLI 入口

let args = CommandLine.arguments
let sampleTimeCard = TimeCardData(
    campusName: "华南分部",
    folderDate: "11.14",
    testDate: "2026.11.14",
    memberName: "示例人员29",
    gradeAndSchool: "高阶档 · 华南分部",
    bookCode: "L3",
    lessonsRange: "13–15节",
    fastMonths: 4.0,
    supervisorName: "示例人员32",
    teacherName: "示例人员26"
)

if let idx = args.firstIndex(of: "--json"), idx + 1 < args.count {
    let jsonPath = args[idx + 1]
    guard let raw = try? Data(contentsOf: URL(fileURLWithPath: jsonPath)) else {
        FileHandle.standardError.write("[错误] 读不到 JSON：\(jsonPath)\n".data(using: .utf8)!)
        exit(2)
    }
    let dec = JSONDecoder()
    let items: [TimeCardData]
    if let arr = try? dec.decode([TimeCardData].self, from: raw) {
        items = arr
    } else if let one = try? dec.decode(TimeCardData.self, from: raw) {
        items = [one]
    } else {
        FileHandle.standardError.write("[错误] JSON 结构与 TimeCardData 不匹配，可用 --template 查看样板\n".data(using: .utf8)!)
        exit(2)
    }
    var failed = false
    for item in items {
        if !renderTimeCard(item) { failed = true }
    }
    if failed { exit(2) }
} else if args.contains("--template") {
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    if let out = try? enc.encode([sampleTimeCard]) {
        print(String(data: out, encoding: .utf8)!)
    }
} else if args.contains("--sample") {
    renderTimeCard(sampleTimeCard)
} else {
    let msg = """
    [防误覆盖拦截] 禁止裸跑生成提效账单卡.swift（防止静默覆盖示例成员提效账单卡）。
    用法：
      swift 生成提效账单卡.swift --json /tmp/time_cards.json  # 生成指定 JSON（单个或数组）
      swift 生成提效账单卡.swift --template                  # 打印标准 JSON 样板
      swift 生成提效账单卡.swift --sample                    # 仅显式测试示例卡时使用\n
    """
    FileHandle.standardError.write(msg.data(using: .utf8)!)
    exit(2)
}
