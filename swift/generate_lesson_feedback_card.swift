import Cocoa

// ============================================================================
// 【AI-Ops Camp · 智能学习交付课后反馈卡生成器（纯结构化数据 · 单一版式定稿版）】
// 脚本位置：02 课程&实训教练/课后反馈/_脚本/生成课后反馈卡.swift
// 输出位置：02 课程&实训教练/课后反馈/<memberName>/<isoDate>.png
//
// 用法 1（传入单次课 JSON 文件生成单张反馈卡）：
//   swift "02 课程&实训教练/课后反馈/_脚本/生成课后反馈卡.swift" /tmp/card.json
//
// 用法 2（打印标准 JSON 结构样板）：
//   swift "02 课程&实训教练/课后反馈/_脚本/生成课后反馈卡.swift" --template
// ============================================================================

/// 单个易忘/易混词条目
struct VocabItem: Codable {
    let en: String      // 英文知识单元（如 "false"）
    let pos: String     // 词性（如 "[adj.]"）
    let zh: String      // 中文释义（如 "错误的；伪造的"）
    let tip: String     // 助记/辨析提示（如 "一词多义，注意 -se 词尾，勿与 fault 混"）
}

/// 单项检测得分（纯数值，由渲染层自动计算百分比与分子/分母展示）
struct CheckScore: Codable {
    let correct: Int    // 答对单元数（如 192）
    let total: Int      // 检测总单元数（如 196）

    var percentage: CGFloat {
        guard total > 0 else { return 0 }
        return CGFloat(correct) / CGFloat(total) * 100.0
    }

    var percentageText: String {
        let pct = Double(percentage)
        let rounded1 = (pct * 10.0).rounded() / 10.0
        if abs(rounded1 - rounded1.rounded()) < 0.05 {
            return "\(Int(rounded1.rounded()))%"
        }
        return String(format: "%.1f%%", rounded1)
    }

    var fractionText: String {
        return "\(correct)/\(total)"
    }
}

/// 课后反馈卡结构化数据源（共 21 个纯业务/数值字段，零预排版冗余字段）
struct CardData: Codable {
    // 1. 基础考勤与排期元数据
    let memberName: String      // 成员姓名（同时作为输出子目录名，如 "示例人员38"）
    let grade: String            // 岗位档位（如 "进阶档"）
    let isFirstClass: Bool       // 是否首次课（显式布尔值：true 显示「首课学习反馈单」，false 显示「课后学习反馈单」）
    let isoDate: String          // 上课日期 "YYYY-MM-DD"（如 "2026-11-08"，同时作为输出 PNG 文件名）
    let dateNote: String?        // 可选日期后缀覆盖（nil 时：首课自动显示「（首次课）」，常规课自动换算「（周x）」）
    let duration: String         // 上课时间段与时长（如 "14:00–18:10（4h）"）
    let statusBadge: String      // 右上角状态胶囊（如 "✓ 准时到校 · 全程认真投入"）
    let sessionTag: String       // 课堂复盘栏右侧课次说明（如 "第 3 次课 · 7 个单元稳步推进"）

    // 2. 课程包与进度结构化数值（左图：环形饼图数据源）
    let courseName: String       // 课程包名称（如 "L2 级课程包"）
    let totalWords: Int          // 课程包总单元数（如 1195）
    let cumulativeWords: Int     // 截至本节累计已学单元数（如 644；首课等于 todayWords）
    let todayWords: Int          // 本节新学单元数（如 196）
    let todayUnits: String       // 本节完成单元数描述（如 "7 个单元"）
    let progressNote: String     // 环形图底部结课预估/进度说明

    // 3. 三关实操验收通过率结构化数值（右图：达标线柱状图数据源）
    let cardCheck: CheckScore    // 第一关：Prompt拆解混推得分
    let paperCheck: CheckScore   // 第二关：工作流实操检测纸得分
    let spotCheck: CheckScore?   // 第三关：案例盲测得分（传 nil 时自动渲染为「本节未测」灰色占位柱）

    // 4. 课堂表现复盘三段论
    let obsGood: String          // 🌟 课堂亮点
    let obsWarnTag: String       // ⚠️ 第二栏标签名（如 "精进空间"、"核心卡点"、"适应观察"）
    let obsWarn: String          // ⚠️ 核心卡点 / 精进空间详情
    let obsPlan: String          // 🎯 下节预期方案

    // 5. 高频踩坑点清单与课后复习签名
    let vocabs: [VocabItem]      // 本节重点易忘/易混单元数组（自动编号并统计单元数）
    let review1: String          // 课后巩固复盘复习要求第 1 条
    let review2: String          // 课后巩固复盘复习要求第 2 条
    let footerLeft: String       // 页脚左侧签名（如 "主讲导师：示例人员32 ｜ 班主任老师：示例人员45"）
    let footerRight: String      // 页脚右侧分部说明（如 "AI-Ops Camp · 华南分部（课堂巡课 & 后台巩固复盘全程跟进）"）
}

// ===== 路径自动解析 =====
// 方案 B（2026-12-07 迁入 scripts/档案/）：固定工作区根常量 + AIOPS_BASE 环境变量兜底
let scriptDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let cardBaseDir = scriptDir.path
let workspaceRoot = ProcessInfo.processInfo.environment["AIOPS_BASE"] ?? "${WORKSPACE_ROOT}"
let archiveRoot = URL(fileURLWithPath: "\(workspaceRoot)/profiles")

/// 在 03 成员档案/在册档案库/<姓名>/ 定位成员目录（兼容旧版日期前缀目录）
func memberFolder(named name: String) -> String? {
    let fm = FileManager.default
    let direct = archiveRoot.appendingPathComponent("在册档案库").appendingPathComponent(name)
    var isDir: ObjCBool = false
    if fm.fileExists(atPath: direct.path, isDirectory: &isDir), isDir.boolValue {
        return direct.path
    }
    guard let groups = try? fm.contentsOfDirectory(atPath: archiveRoot.path) else { return nil }
    for grp in groups.sorted() where !grp.hasPrefix("_") && !grp.hasPrefix(".") {
        let grpURL = archiveRoot.appendingPathComponent(grp)
        var grpIsDir: ObjCBool = false
        guard fm.fileExists(atPath: grpURL.path, isDirectory: &grpIsDir), grpIsDir.boolValue,
              let items = try? fm.contentsOfDirectory(atPath: grpURL.path) else { continue }
        for item in items.sorted() where !item.hasPrefix("_") && !item.hasPrefix(".") {
            if item == name { return grpURL.appendingPathComponent(item).path }
            if let sp = item.firstIndex(of: " "),
               String(item[item.index(after: sp)...]) == name {
                return grpURL.appendingPathComponent(item).path
            }
        }
    }
    return nil
}

func cardOutputPath(for data: CardData) -> String {
    if let stu = memberFolder(named: data.memberName) {
        return "\(stu)/课后反馈/\(data.isoDate).png"
    }
    // 兜底：成员目录尚未建档时写回脚本同级，并明确告警，避免静默丢图
    let msg = "[警告] profiles 下未找到「\(data.memberName)」的目录，已回退到 \(cardBaseDir)/\(data.memberName)/\n"
    FileHandle.standardError.write(msg.data(using: .utf8)!)
    return "\(cardBaseDir)/\(data.memberName)/\(data.isoDate).png"
}

func formattedClassDate(iso: String, isFirstClass: Bool, customNote: String?) -> String {
    let inf = DateFormatter()
    inf.dateFormat = "yyyy-MM-dd"
    inf.locale = Locale(identifier: "en_US_POSIX")
    guard let day = inf.date(from: iso) else { return iso }

    let out = DateFormatter()
    out.dateFormat = "yyyy.MM.dd"
    out.locale = Locale(identifier: "en_US_POSIX")

    if let note = customNote, !note.isEmpty {
        return out.string(from: day) + note
    }
    if isFirstClass {
        return out.string(from: day) + "（首次课）"
    }
    let weekNames = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"]
    let wd = Calendar(identifier: .gregorian).component(.weekday, from: day)
    return out.string(from: day) + "（\(weekNames[wd])）"
}

// ===== 基础绘图工具函数 =====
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

func drawText(_ text: String, rect: NSRect, font: NSFont, color: NSColor, align: NSTextAlignment = .left, lineSpacing: CGFloat = 3.0) {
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

func measureHeight(_ text: String, width: CGFloat, font: NSFont, lineSpacing: CGFloat = 3.0) -> CGFloat {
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

func drawDashedLine(from p1: NSPoint, to p2: NSPoint, color: NSColor, lineWidth: CGFloat = 1.2, dash: [CGFloat] = [4, 3]) {
    let path = NSBezierPath()
    path.move(to: p1)
    path.line(to: p2)
    path.lineWidth = lineWidth
    path.setLineDash(dash, count: dash.count, phase: 0)
    color.setStroke()
    path.stroke()
}

func drawDonutSlice(center: NSPoint, radius: CGFloat, thickness: CGFloat, startPct: CGFloat, endPct: CGFloat, color: NSColor) {
    guard endPct > startPct else { return }
    let startDeg = startPct * 360.0 - 90.0
    let endDeg = endPct * 360.0 - 90.0
    let path = NSBezierPath()
    path.appendArc(withCenter: center, radius: radius, startAngle: startDeg, endAngle: endDeg, clockwise: false)
    path.lineWidth = thickness
    path.lineCapStyle = .butt
    color.setStroke()
    path.stroke()
}

// ===== 唯一卡片视图（单一版式 · 模块化分段绘制）=====
class FeedbackCardView: NSView {
    let data: CardData
    var contentBottom: CGFloat = 0

    init(frame: NSRect, data: CardData) {
        self.data = data
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { return true }

    override func draw(_ dirtyRect: NSRect) {
        // 背景与外层白卡容器
        color(0xF1F5F9).setFill()
        dirtyRect.fill()
        let cardRect = NSRect(x: 16, y: 16, width: bounds.width - 32, height: bounds.height - 32)
        fillRoundRect(cardRect, radius: 16, fill: color(0xFFFFFF), stroke: color(0xCBD5E1), lineWidth: 1.2)

        let x0: CGFloat = 36
        let contentW: CGFloat = bounds.width - 72
        var y: CGFloat = 32

        y = drawHeaderAndMeta(x0: x0, contentW: contentW, startY: y)
        y = drawChartsSection(x0: x0, contentW: contentW, startY: y)
        y = drawClassroomReview(x0: x0, contentW: contentW, startY: y)
        y = drawVocabAndFooter(x0: x0, contentW: contentW, startY: y)
        contentBottom = y + 34
    }

    /// 1. 顶部标题栏 + 状态胶囊 + 基础排期信息条
    private func drawHeaderAndMeta(x0: CGFloat, contentW: CGFloat, startY: CGFloat) -> CGFloat {
        var y = startY
        drawText("AI-Ops Camp · 智能学习交付课后学习反馈报告", rect: NSRect(x: x0, y: y, width: 340, height: 16), font: font(11.5, weight: .bold), color: color(0xDC2626))
        y += 18

        let kindStr = data.isFirstClass ? "首课学习反馈单" : "课后学习反馈单"
        let titleStr = "\(data.memberName)（\(data.grade)） · \(kindStr)"
        drawText(titleStr, rect: NSRect(x: x0, y: y, width: 420, height: 28), font: font(20, weight: .bold), color: color(0x0F172A))

        let pillW: CGFloat = 236
        let pillR = NSRect(x: x0 + contentW - pillW, y: y + 1, width: pillW, height: 24)
        fillRoundRect(pillR, radius: 12, fill: color(0xDCFCE7), stroke: color(0x86EFAC), lineWidth: 1.0)
        drawText(data.statusBadge, rect: NSRect(x: pillR.minX, y: pillR.minY + 4, width: pillW, height: 18), font: font(11.5, weight: .bold), color: color(0x166534), align: .center)

        y += 32
        let metaR = NSRect(x: x0, y: y, width: contentW, height: 28)
        fillRoundRect(metaR, radius: 6, fill: color(0xF8FAFC), stroke: color(0xE2E8F0), lineWidth: 1.0)
        let dateText = formattedClassDate(iso: data.isoDate, isFirstClass: data.isFirstClass, customNote: data.dateNote)
        let metaLine = "📅 \(dateText) \(data.duration)    📚 课程包：\(data.courseName)    🎯 本节新学：\(data.todayWords) 词 (\(data.todayUnits))"
        drawText(metaLine, rect: NSRect(x: x0 + 10, y: y + 5, width: contentW - 20, height: 18), font: font(11.5, weight: .semibold), color: color(0x334155))
        return y + 38
    }

    /// 2. 上半区双图表：左侧课程包总进度环形饼图 + 右侧三关实操验收通过率柱状图
    private func drawChartsSection(x0: CGFloat, contentW: CGFloat, startY: CGFloat) -> CGFloat {
        let chartGap: CGFloat = 12
        let halfW = (contentW - chartGap) / 2.0
        let row1H: CGFloat = 216

        let leftBox = NSRect(x: x0, y: startY, width: halfW, height: row1H)
        let rightBox = NSRect(x: x0 + halfW + chartGap, y: startY, width: halfW, height: row1H)
        fillRoundRect(leftBox, radius: 10, fill: color(0xF8FAFC), stroke: color(0xE2E8F0), lineWidth: 1.0)
        fillRoundRect(rightBox, radius: 10, fill: color(0xF8FAFC), stroke: color(0xE2E8F0), lineWidth: 1.0)

        drawProgressDonut(in: leftBox)
        drawAccuracyBars(in: rightBox)
        return startY + row1H + 12
    }

    /// 2A. 左侧环形饼图：统一使用结构化单元数（课前已学 + 今日新学 + 剩余未学 = 课程包总单元数）
    private func drawProgressDonut(in box: NSRect) {
        drawText("🍩 实训任务总进度构成（100% 实测数据）", rect: NSRect(x: box.minX + 12, y: box.minY + 10, width: box.width - 24, height: 18), font: font(12.5, weight: .bold), color: color(0x1E3A8A))

        let safeTotal = max(1, data.totalWords)
        let cumul = min(safeTotal, max(0, data.cumulativeWords))
        let today = min(cumul, max(0, data.todayWords))
        let prior = max(0, cumul - today)
        let remain = max(0, safeTotal - cumul)

        let priorRatio = CGFloat(prior) / CGFloat(safeTotal)
        let todayRatio = CGFloat(today) / CGFloat(safeTotal)
        let cumulRatio = min(1.0, priorRatio + todayRatio)

        let dCenter = NSPoint(x: box.minX + 80, y: box.minY + 110)
        let dRadius: CGFloat = 50
        let dThick: CGFloat = 18

        // 底环（剩余未学）+ 蓝环（课前已学）+ 橙色高亮环（今日新学）
        drawDonutSlice(center: dCenter, radius: dRadius, thickness: dThick, startPct: 0.0, endPct: 1.0, color: color(0xE2E8F0))
        drawDonutSlice(center: dCenter, radius: dRadius, thickness: dThick, startPct: 0.0, endPct: priorRatio, color: color(0x2563EB))
        drawDonutSlice(center: dCenter, radius: dRadius, thickness: dThick + 3, startPct: priorRatio, endPct: cumulRatio, color: color(0xF59E0B))

        // 中心总进度百分比与累计单元数
        let cumulPctStr = String(format: "%.1f%%", Double(cumulRatio * 100.0))
        drawText(cumulPctStr, rect: NSRect(x: dCenter.x - 42, y: dCenter.y - 16, width: 84, height: 22), font: font(16.5, weight: .bold), color: color(0x1E3A8A), align: .center)
        drawText("已完成\(cumul)点", rect: NSRect(x: dCenter.x - 42, y: dCenter.y + 4, width: 84, height: 14), font: font(10, weight: .semibold), color: color(0x64748B), align: .center)

        // 右侧三行结构化图例
        let lx = box.minX + 152
        var ly = box.minY + 42
        let todayPctStr = String(format: "%.1f%%", Double(todayRatio * 100.0))
        let priorPctStr = String(format: "%.1f%%", Double(priorRatio * 100.0))
        let remPctStr   = String(format: "%.1f%%", Double(max(0, 1.0 - cumulRatio) * 100.0))
        let legends: [(Int, String, String)] = [
            (0xF59E0B, "今日新学 (\(data.todayUnits))", "\(today) 词 (\(todayPctStr))"),
            (0x2563EB, "课前已学任务量", "\(prior) 点 (\(priorPctStr))"),
            (0xCBD5E1, "剩余未学学习量", "\(remain) 词 (\(remPctStr))")
        ]
        for lg in legends {
            fillRoundRect(NSRect(x: lx, y: ly + 3, width: 10, height: 10), radius: 2, fill: color(lg.0))
            drawText(lg.1, rect: NSRect(x: lx + 14, y: ly, width: 145, height: 15), font: font(10.8, weight: .semibold), color: color(0x475569))
            drawText(lg.2, rect: NSRect(x: lx + 14, y: ly + 15, width: 145, height: 16), font: font(11.8, weight: .bold), color: color(0x0F172A))
            ly += 37
        }
        drawText(data.progressNote, rect: NSRect(x: box.minX + 10, y: box.maxY - 36, width: box.width - 20, height: 32), font: font(9.8, weight: .semibold), color: color(0xB45309), lineSpacing: 2.0)
    }

    /// 2B. 右侧柱状图：三关实操验收通过率对比 85% 标准底线与 95% 优秀线
    private func drawAccuracyBars(in box: NSRect) {
        drawText("📊 三关实操验收通过率 vs 达标线（柱状图）", rect: NSRect(x: box.minX + 12, y: box.minY + 10, width: box.width - 24, height: 18), font: font(12.5, weight: .bold), color: color(0x1E3A8A))

        let p2Val = data.cardCheck.percentage
        let p3Val = data.paperCheck.percentage
        let p4Val = data.spotCheck?.percentage ?? 0
        let hasP4 = (data.spotCheck != nil)
        let minPct: CGFloat = (hasP4 && p4Val < 65.0) ? 40.0 : 60.0

        let plotLeft = box.minX + 38
        let plotRight = box.maxX - 18
        let plotTop = box.minY + 46
        let plotBottom = box.minY + 154
        let plotW = plotRight - plotLeft
        let plotH = plotBottom - plotTop

        func yForPct(_ pct: CGFloat) -> CGFloat {
            let clamped = max(minPct, min(100.0, pct))
            return plotBottom - ((clamped - minPct) / (100.0 - minPct)) * plotH
        }

        // 绘制水平参考虚线（50%/70% 网格线、85% 标准底线、95% 优秀线）
        let gridLevels: [CGFloat] = (minPct < 60.0) ? [50.0, 85.0, 95.0] : [70.0, 85.0, 95.0]
        for g in gridLevels {
            let gy = yForPct(g)
            let isTarget = (g == 85.0)
            let isExc = (g == 95.0)
            let lineC = isExc ? color(0x16A34A, alpha: 0.6) : (isTarget ? color(0xD97706, alpha: 0.8) : color(0xCBD5E1))
            drawDashedLine(from: NSPoint(x: plotLeft, y: gy), to: NSPoint(x: plotRight, y: gy), color: lineC, lineWidth: isTarget ? 1.4 : 1.0)
            drawText("\(Int(g))%", rect: NSRect(x: box.minX + 6, y: gy - 7, width: 30, height: 14), font: font(9.5, weight: .bold), color: isTarget ? color(0xB45309) : (isExc ? color(0x15803D) : color(0x94A3B8)), align: .right)
        }

        let baseAxis = NSBezierPath()
        baseAxis.move(to: NSPoint(x: plotLeft, y: plotBottom))
        baseAxis.line(to: NSPoint(x: plotRight, y: plotBottom))
        color(0x94A3B8).setStroke()
        baseAxis.lineWidth = 1.2
        baseAxis.stroke()

        func barHex(_ pct: CGFloat, isValid: Bool) -> Int {
            guard isValid else { return 0xCBD5E1 }
            if pct >= 93.0 { return 0x16A34A }
            if pct >= 88.0 { return 0x2563EB }
            if pct >= 85.0 { return 0x3B82F6 }
            return 0xF59E0B
        }

        let bars: [(String, CGFloat, String, String, Bool)] = [
            ("Prompt拆解混推", p2Val, data.cardCheck.percentageText, data.cardCheck.fractionText, true),
            ("工作流实操检测", p3Val, data.paperCheck.percentageText, data.paperCheck.fractionText, true),
            ("案例盲测", hasP4 ? p4Val : (minPct + 8.0), data.spotCheck?.percentageText ?? "—", data.spotCheck?.fractionText ?? "本节未测", hasP4)
        ]

        let barW: CGFloat = 38
        let barSlot = plotW / 3.0
        for (i, b) in bars.enumerated() {
            let bx = plotLeft + CGFloat(i) * barSlot + (barSlot - barW) / 2.0
            let by = yForPct(b.1)
            let bh = plotBottom - by
            let cHex = barHex(b.1, isValid: b.4)
            fillRoundRect(NSRect(x: bx, y: by, width: barW, height: bh), radius: 5, fill: color(cHex))
            drawText(b.2, rect: NSRect(x: bx - 14, y: by - 16, width: barW + 28, height: 15), font: font(11.5, weight: .bold), color: b.4 ? color(cHex) : color(0x64748B), align: .center)
            drawText(b.0, rect: NSRect(x: bx - 14, y: plotBottom + 4, width: barW + 28, height: 15), font: font(11, weight: .bold), color: color(0x334155), align: .center)
            drawText(b.3, rect: NSRect(x: bx - 14, y: plotBottom + 19, width: barW + 28, height: 13), font: font(10, weight: .medium), color: color(0x64748B), align: .center)
        }
        drawText("--- 85% 标准底线      --- 95% 优秀线", rect: NSRect(x: box.minX + 12, y: box.maxY - 19, width: box.width - 24, height: 14), font: font(10, weight: .semibold), color: color(0x64748B), align: .right)
    }

    /// 3. 中间区：全宽幅三段式课堂复盘（课堂亮点 / 核心卡点或精进空间 / 下节预期）
    private func drawClassroomReview(x0: CGFloat, contentW: CGFloat, startY: CGFloat) -> CGFloat {
        var y = startY
        let sec2H: CGFloat = 28
        fillRoundRect(NSRect(x: x0, y: y, width: contentW, height: sec2H), radius: 4, fill: color(0xEFF6FF))
        fillRoundRect(NSRect(x: x0, y: y, width: 4, height: sec2H), radius: 1, fill: color(0x2563EB))
        drawText("💬 课堂表现复盘 · \(data.obsWarnTag) · 下次课教学预期", rect: NSRect(x: x0 + 12, y: y + 5, width: 380, height: 18), font: font(13, weight: .bold), color: color(0x1E3A8A))
        drawText(data.sessionTag, rect: NSRect(x: x0 + contentW - 260, y: y + 6, width: 250, height: 16), font: font(11, weight: .semibold), color: color(0x2563EB), align: .right)
        y += sec2H + 8

        let obsItems: [(String, String, Int, Int, Int)] = [
            ("🌟 课堂亮点", data.obsGood, 0xDCFCE7, 0x166534, 0xBBF7D0),
            ("⚠️ \(data.obsWarnTag)", data.obsWarn, 0xFEF3C7, 0x92400E, 0xFDE68A),
            ("🎯 下节预期", data.obsPlan, 0xDBEAFE, 0x1E40AF, 0xBFDBFE)
        ]

        for item in obsItems {
            let textW = contentW - 102
            let th = measureHeight(item.1, width: textW, font: font(12.0, weight: .medium), lineSpacing: 3.5)
            let boxH = max(48, th + 16)
            let br = NSRect(x: x0, y: y, width: contentW, height: boxH)
            fillRoundRect(br, radius: 8, fill: color(0xF8FAFC), stroke: color(item.4), lineWidth: 1.2)
            let tagR = NSRect(x: x0 + 10, y: y + 10, width: 76, height: 24)
            fillRoundRect(tagR, radius: 5, fill: color(item.2))
            drawText(item.0, rect: NSRect(x: tagR.minX, y: tagR.minY + 4, width: 76, height: 18), font: font(11.2, weight: .bold), color: color(item.3), align: .center)
            drawText(item.1, rect: NSRect(x: x0 + 94, y: y + 8, width: textW, height: th + 6), font: font(12.0, weight: .medium), color: color(0x1E293B), lineSpacing: 3.5)
            y += boxH + 8
        }
        return y + 4
    }

    /// 4. 下半区：双列高频踩坑点卡片网格 + 课后巩固复盘复习指南框 + 页脚签名
    private func drawVocabAndFooter(x0: CGFloat, contentW: CGFloat, startY: CGFloat) -> CGFloat {
        var y = startY
        let sec3H: CGFloat = 28
        fillRoundRect(NSRect(x: x0, y: y, width: contentW, height: sec3H), radius: 4, fill: color(0xEFF6FF))
        fillRoundRect(NSRect(x: x0, y: y, width: 4, height: sec3H), radius: 1, fill: color(0xDC2626))
        // 空数组时不写「共 0 词，已当堂强化两遍」，也不画右侧朗读提示（2026-12-02 加分支）
        if data.vocabs.isEmpty {
            drawText("📝 今日高频踩坑与核心 Prompt 清单（本节无重点高频踩坑点）", rect: NSRect(x: x0 + 12, y: y + 5, width: 410, height: 18), font: font(12.5, weight: .bold), color: color(0x1E3A8A))
        } else {
            drawText("📝 今日高频踩坑与核心 Prompt 清单（共 \(data.vocabs.count) 项，已当堂实操复盘）", rect: NSRect(x: x0 + 12, y: y + 5, width: 450, height: 18), font: font(12.5, weight: .bold), color: color(0x1E3A8A))
            drawText("复盘时建议在沙盒独立跑通⚠️", rect: NSRect(x: x0 + contentW - 240, y: y + 6, width: 230, height: 16), font: font(11, weight: .semibold), color: color(0xDC2626), align: .right)
        }
        y += sec3H + 8

        let vGap: CGFloat = 8
        let vColW = (contentW - vGap) / 2.0
        let vRowH: CGFloat = 46
        let rows = (data.vocabs.count + 1) / 2
        for r in 0..<rows {
            for c in 0..<2 {
                let idx = r * 2 + c
                if idx >= data.vocabs.count { break }
                let v = data.vocabs[idx]
                let isLastSingle = (idx == data.vocabs.count - 1 && c == 0)
                let w = isLastSingle ? contentW : vColW
                let vx = x0 + CGFloat(c) * (vColW + vGap)
                let vr = NSRect(x: vx, y: y, width: w, height: vRowH)
                fillRoundRect(vr, radius: 6, fill: color(0xFFFFFF), stroke: color(0xCBD5E1), lineWidth: 1.0)
                fillRoundRect(NSRect(x: vx, y: y, width: 3.5, height: vRowH), radius: 1, fill: color(0xDC2626))
                let topStr = "\(idx + 1). \(v.en)  \(v.pos)  \(v.zh)"
                drawText(topStr, rect: NSRect(x: vx + 11, y: y + 5, width: w - 18, height: 19), font: font(12.5, weight: .bold), color: color(0x0F172A))
                drawText("💡 \(v.tip)", rect: NSRect(x: vx + 11, y: y + 25, width: w - 18, height: 17), font: font(10.8, weight: .medium), color: color(0x64748B))
            }
            y += vRowH + 7
        }
        y += 3

        let revText = "• \(data.review1)\n• \(data.review2)"
        let revH = measureHeight(revText, width: contentW - 24, font: font(11.8, weight: .medium), lineSpacing: 3.5) + 16
        let revR = NSRect(x: x0, y: y, width: contentW, height: revH)
        fillRoundRect(revR, radius: 8, fill: color(0xEFF6FF), stroke: color(0x3B82F6), lineWidth: 1.2)
        drawText(revText, rect: NSRect(x: x0 + 12, y: y + 8, width: contentW - 24, height: revH - 12), font: font(11.8, weight: .medium), color: color(0x1E293B), lineSpacing: 3.5)
        y += revH + 12

        let footLine = NSBezierPath()
        footLine.move(to: NSPoint(x: x0, y: y))
        footLine.line(to: NSPoint(x: x0 + contentW, y: y))
        color(0xE2E8F0).setStroke()
        footLine.lineWidth = 1.0
        footLine.stroke()
        y += 8
        drawText(data.footerLeft, rect: NSRect(x: x0, y: y, width: 340, height: 18), font: font(11.2, weight: .semibold), color: color(0x64748B))
        drawText(data.footerRight, rect: NSRect(x: x0 + contentW - 360, y: y, width: 360, height: 18), font: font(11.2, weight: .semibold), color: color(0x64748B), align: .right)
        return y + 18
    }
}

/// 渲染单张反馈卡并输出为 @2x Retina PNG
func renderSingleCard(_ data: CardData) {
    let outPath = cardOutputPath(for: data)
    let width: CGFloat = 720
    let scale: CGFloat = 2.0

    let dirURL = URL(fileURLWithPath: outPath).deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

    // 第一遍：探测自适应内容总高度
    let probeH: CGFloat = 3000
    let probe = FeedbackCardView(frame: NSRect(x: 0, y: 0, width: width, height: probeH), data: data)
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

    // 第二遍：按精确高度渲染 @2x 高清位图
    let view = FeedbackCardView(frame: NSRect(x: 0, y: 0, width: width, height: height), data: data)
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
    try! png.write(to: URL(fileURLWithPath: outPath))
    print("✅ 已生成课后反馈卡: \(outPath) (\(Int(width * scale))x\(Int(height * scale)) px)")
}

// ===== CLI 入口（强制 JSON 入参或输出模板，零残留历史卡片，防止裸跑误覆盖）=====
let args = CommandLine.arguments
if args.count < 2 {
    print("""
    ℹ️ 请传入单次课 JSON 数据文件路径，或使用 --template 查看 JSON 样板：
       swift "\(scriptDir.path)/生成课后反馈卡.swift" /tmp/card.json
       swift "\(scriptDir.path)/生成课后反馈卡.swift" --template
    """)
    exit(0)
}

if args[1] == "--template" {
    let sample = CardData(
        memberName: "成员姓名",
        grade: "入门档",
        isFirstClass: false,
        isoDate: "2026-11-10",
        dateNote: nil,
        duration: "08:00–12:00（4h）",
        statusBadge: "✓ 准时到校 · 全程认真投入",
        sessionTag: "第 X 次课 · X 个单元稳步推进",
        courseName: "L2 级课程包",
        totalWords: 1195,
        cumulativeWords: 600,
        todayWords: 140,
        todayUnits: "5 个单元",
        progressNote: "💡 按当前速度测算，剩余新学任务预计还需 X 次课；末节安排综合复习与结课检测。",
        cardCheck: CheckScore(correct: 130, total: 140),
        paperCheck: CheckScore(correct: 132, total: 140),
        spotCheck: CheckScore(correct: 19, total: 20),
        obsGood: "课堂亮点描述……",
        obsWarnTag: "精进空间",
        obsWarn: "课堂卡点或精进空间描述……",
        obsPlan: "下次课针对性调整方案……",
        vocabs: [
            VocabItem(en: "example", pos: "[n.]", zh: "例子，榜样", tip: "助记或辨析提示")
        ],
        review1: "每日任务：请按时完成学习终端每日巩固复盘（15–25 分钟，约 300 词），把课堂短时记忆转化为考场长时记忆。",
        review2: "重点巩固：今晚遇到上方高频踩坑点，先跟着学习终端大声读准、再连读两遍「英文+中文」。",
        footerLeft: "主讲导师：示例人员32 ｜ 班主任老师：张老师",
        footerRight: "AI-Ops Camp · 华东分部（课堂巡课 & 后台巩固复盘全程跟进）"
    )
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let jsonStr = String(data: try! encoder.encode(sample), encoding: .utf8)!
    print(jsonStr)
    exit(0)
}

let jsonURL = URL(fileURLWithPath: args[1])
let rawData = try! Data(contentsOf: jsonURL)
let decoded = try! JSONDecoder().decode(CardData.self, from: rawData)
if args.count >= 3 {
    let customOut = args[2]
    let width: CGFloat = 720
    let scale: CGFloat = 2.0
    try? FileManager.default.createDirectory(at: URL(fileURLWithPath: customOut).deletingLastPathComponent(), withIntermediateDirectories: true)
    let probeH: CGFloat = 3000
    let probe = FeedbackCardView(frame: NSRect(x: 0, y: 0, width: width, height: probeH), data: decoded)
    let probeRep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: probeRep)
    probe.displayIgnoringOpacity(NSRect(x: 0, y: 0, width: width, height: probeH), in: NSGraphicsContext.current!)
    NSGraphicsContext.restoreGraphicsState()
    let height = ceil(probe.contentBottom)
    let view = FeedbackCardView(frame: NSRect(x: 0, y: 0, width: width, height: height), data: decoded)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext.current!)
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: customOut))
    print("✅ 已生成课后反馈卡: \(customOut) (\(Int(width * scale))x\(Int(height * scale)) px)")
} else {
    renderSingleCard(decoded)
}
