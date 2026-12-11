import Cocoa

// ============================================================================
// 【AI-Ops Camp · 智能学习交付阶段巩固课反馈卡生成器（单卡增量 · Retina 高清矢量版）】
// 脚本位置：02 课程&实训教练/课后反馈/_脚本/生成阶段巩固课反馈卡.swift
// 输出位置：02 课程&实训教练/课后反馈/<memberName>/<isoDate>_阶段巩固课.png
//
// 用法 1（传入单次阶段巩固课 JSON 文件，仅生成这一张图）：
//   swift "02 课程&实训教练/课后反馈/_脚本/生成阶段巩固课反馈卡.swift" /tmp/review.json
//
// 用法 2（打印标准 JSON 样板）：
//   swift "02 课程&实训教练/课后反馈/_脚本/生成阶段巩固课反馈卡.swift" --template
// ============================================================================

struct ReviewMetric: Codable {
    let label: String    // 检测项名称（如 "U28-U31 补测工作流实操"）
    let correct: Int     // 正确单元数
    let total: Int       // 检测总单元数

    var percentage: CGFloat {
        guard total > 0 else { return 0 }
        return CGFloat(correct) / CGFloat(total) * 100.0
    }
    var percentageText: String {
        let pct = Double(percentage)
        let r = (pct * 10.0).rounded() / 10.0
        return abs(r - r.rounded()) < 0.05 ? "\(Int(r.rounded()))%" : String(format: "%.1f%%", r)
    }
    var fractionText: String { "(\(correct)/\(total))" }
}

struct ReviewCardData: Codable {
    let memberName: String      // 成员姓名（同时作为子目录名）
    let grade: String            // 岗位档位（如 "高阶档"）
    let isoDate: String          // 日期 "YYYY-MM-DD"
    let duration: String         // 时段与时长（如 "17:00–18:40 (1.5h)"）
    let courseName: String       // 复习内容（如 "L3-R2 课程包阶段巩固课"）
    let reviewWords: Int         // 本节复习总学习量（如 365）
    let statusBadge: String      // 右上角状态胶囊（如 "✓ 准时到校 · 无占课复盘"）
    let metrics: [ReviewMetric]  // 柱状图检测项（建议 2–4 项）
    let obsGood: String          // 课堂亮点
    let obsWarn: String          // 重点关注
    let obsPlan: String          // 下节预期
    let footerText: String       // 底部分部说明
}

let scriptDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let cardBaseDir = scriptDir.path
/// 方案 B（2026-12-07 迁入 scripts/档案/）：固定工作区根常量 + AIOPS_BASE 环境变量兜底
let workspaceRoot = ProcessInfo.processInfo.environment["AIOPS_BASE"] ?? "${WORKSPACE_ROOT}"
let archiveRoot = URL(fileURLWithPath: "\(workspaceRoot)/profiles")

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

let cliOutDir: String? = {
    let a = CommandLine.arguments
    if let i = a.firstIndex(of: "--out-dir"), i + 1 < a.count { return a[i + 1] }
    return nil
}()
let cliOutFile: String? = {
    let a = CommandLine.arguments
    if let i = a.firstIndex(of: "--out"), i + 1 < a.count { return a[i + 1] }
    if a.count >= 3 && !a[2].hasPrefix("--") { return a[2] }
    return nil
}()

func outputPath(for d: ReviewCardData) -> String {
    if let f = cliOutFile { return f }
    if let dir = cliOutDir {
        return "\(dir)/复习反馈_\(d.memberName)_\(d.isoDate).png"
    }
    if let stu = memberFolder(named: d.memberName) {
        return "\(stu)/课后反馈/\(d.isoDate)_阶段巩固课.png"
    }
    let msg = "[警告] profiles 下未找到「\(d.memberName)」的目录，已回退到 \(cardBaseDir)/\(d.memberName)/\n"
    FileHandle.standardError.write(msg.data(using: .utf8)!)
    return "\(cardBaseDir)/\(d.memberName)/\(d.isoDate)_阶段巩固课.png"
}

func formattedDate(_ iso: String) -> String {
    let inf = DateFormatter()
    inf.dateFormat = "yyyy-MM-dd"
    inf.locale = Locale(identifier: "en_US_POSIX")
    guard let day = inf.date(from: iso) else { return iso }
    let out = DateFormatter()
    out.dateFormat = "yyyy.MM.dd"
    out.locale = Locale(identifier: "en_US_POSIX")
    let weeks = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"]
    let wd = Calendar(identifier: .gregorian).component(.weekday, from: day)
    return "\(out.string(from: day))（\(weeks[wd])）"
}

func color(_ hex: Int, alpha: CGFloat = 1.0) -> NSColor {
    NSColor(calibratedRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0, alpha: alpha)
}

func font(_ size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
    let name = (weight == .bold || weight == .heavy || weight == .black) ? "PingFangSC-Semibold" :
               (weight == .medium || weight == .semibold) ? "PingFangSC-Medium" : "PingFangSC-Regular"
    return NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size, weight: weight)
}

func drawText(_ text: String, rect: NSRect, font: NSFont, color: NSColor, align: NSTextAlignment = .left, lineSpacing: CGFloat = 3.0) {
    let style = NSMutableParagraphStyle()
    style.alignment = align
    style.lineSpacing = lineSpacing
    (text as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
}

func measureHeight(_ text: String, width: CGFloat, font: NSFont, lineSpacing: CGFloat = 3.0) -> CGFloat {
    let style = NSMutableParagraphStyle()
    style.lineSpacing = lineSpacing
    let rect = (text as NSString).boundingRect(
        with: NSSize(width: width, height: 2000),
        options: [.usesLineFragmentOrigin, .usesFontLeading],
        attributes: [.font: font, .paragraphStyle: style]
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

func drawDashedLine(from p1: NSPoint, to p2: NSPoint, color: NSColor, lineWidth: CGFloat = 1.2) {
    let path = NSBezierPath()
    path.move(to: p1)
    path.line(to: p2)
    path.lineWidth = lineWidth
    let dash: [CGFloat] = [4, 3]
    path.setLineDash(dash, count: 2, phase: 0)
    color.setStroke()
    path.stroke()
}

class ReviewCardView: NSView {
    let data: ReviewCardData
    var contentBottom: CGFloat = 0

    init(frame: NSRect, data: ReviewCardData) {
        self.data = data
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { return true }

    override func draw(_ dirtyRect: NSRect) {
        color(0xF1F5F9).setFill()
        dirtyRect.fill()

        let cardRect = NSRect(x: 16, y: 16, width: bounds.width - 32, height: bounds.height - 32)
        fillRoundRect(cardRect, radius: 16, fill: color(0xFFFFFF), stroke: color(0xCBD5E1), lineWidth: 1.2)

        let x0: CGFloat = 34
        let contentW = bounds.width - 68
        var y: CGFloat = 32

        // 1. 顶部标题栏
        let brandR = NSRect(x: x0, y: y, width: 178, height: 20)
        fillRoundRect(brandR, radius: 4, fill: color(0xFEF2F2))
        drawText("AI-Ops Camp · 智能学习交付阶段巩固课反馈", rect: NSRect(x: x0 + 6, y: y + 3, width: 170, height: 15), font: font(10.5, weight: .bold), color: color(0xDC2626))

        let pillW: CGFloat = 166
        let pillR = NSRect(x: x0 + contentW - pillW, y: y - 1, width: pillW, height: 22)
        fillRoundRect(pillR, radius: 11, fill: color(0xDCFCE7), stroke: color(0x86EFAC))
        drawText(data.statusBadge, rect: NSRect(x: pillR.minX, y: pillR.minY + 3, width: pillW, height: 16), font: font(10.8, weight: .bold), color: color(0x166534), align: .center)

        y += 26
        drawText("\(data.memberName)（\(data.grade)）· \(data.courseName)", rect: NSRect(x: x0, y: y, width: contentW, height: 28), font: font(19, weight: .bold), color: color(0x0F172A))

        y += 32
        let metaR = NSRect(x: x0, y: y, width: contentW, height: 26)
        fillRoundRect(metaR, radius: 6, fill: color(0xF8FAFC), stroke: color(0xE2E8F0))
        let metaLine = "📅 \(formattedDate(data.isoDate))  \(data.duration)    |    🎯 复习学习量：\(data.reviewWords) 词"
        drawText(metaLine, rect: NSRect(x: x0 + 10, y: y + 4, width: contentW - 20, height: 18), font: font(11.2, weight: .semibold), color: color(0x334155))
        y += 38

        // 2. 本节实测数据柱状图
        fillRoundRect(NSRect(x: x0, y: y + 2, width: 4, height: 16), radius: 2, fill: color(0x2563EB))
        drawText("本节复习实测数据", rect: NSRect(x: x0 + 10, y: y, width: 220, height: 20), font: font(13.5, weight: .bold), color: color(0x0F172A))
        y += 26

        let chartBoxH: CGFloat = 192
        let chartBox = NSRect(x: x0, y: y, width: contentW, height: chartBoxH)
        fillRoundRect(chartBox, radius: 10, fill: color(0xF8FAFC), stroke: color(0xE2E8F0))

        let plotLeft = chartBox.minX + 56
        let plotRight = chartBox.maxX - 20
        let plotTop = chartBox.minY + 28
        let plotBottom = chartBox.minY + 138
        let plotW = plotRight - plotLeft
        let plotH = plotBottom - plotTop
        let minPct: CGFloat = 40.0

        func yForPct(_ pct: CGFloat) -> CGFloat {
            let c = max(minPct, min(100.0, pct))
            return plotBottom - ((c - minPct) / (100.0 - minPct)) * plotH
        }

        // 85% 达标线与 60% 网格线
        for g in [60.0, 85.0] as [CGFloat] {
            let gy = yForPct(g)
            let isTarget = (g == 85.0)
            drawDashedLine(from: NSPoint(x: plotLeft, y: gy), to: NSPoint(x: plotRight, y: gy),
                           color: isTarget ? color(0xD97706, alpha: 0.85) : color(0xCBD5E1), lineWidth: isTarget ? 1.3 : 0.9)
            let lbl = isTarget ? "85% 标准" : "60%"
            drawText(lbl, rect: NSRect(x: chartBox.minX + 4, y: gy - 7, width: 48, height: 14),
                     font: font(9.2, weight: .bold), color: isTarget ? color(0xB45309) : color(0x94A3B8), align: .right)
        }

        let axis = NSBezierPath()
        axis.move(to: NSPoint(x: plotLeft, y: plotBottom))
        axis.line(to: NSPoint(x: plotRight, y: plotBottom))
        color(0x94A3B8).setStroke()
        axis.lineWidth = 1.2
        axis.stroke()

        let count = max(1, data.metrics.count)
        let slotW = plotW / CGFloat(count)
        let barW: CGFloat = min(46, slotW * 0.42)

        for (i, m) in data.metrics.enumerated() {
            let pct = m.percentage
            let bx = plotLeft + CGFloat(i) * slotW + (slotW - barW) / 2.0
            let by = yForPct(pct)
            let bh = max(4, plotBottom - by)
            let barHex = pct >= 95.0 ? 0x16A34A : (pct >= 80.0 ? 0x2563EB : 0xF59E0B)

            fillRoundRect(NSRect(x: bx, y: by, width: barW, height: bh), radius: 5, fill: color(barHex))
            fillRoundRect(NSRect(x: bx - 4, y: by - 17, width: barW + 8, height: 15), radius: 3, fill: color(0xF8FAFC))
            drawText(m.percentageText, rect: NSRect(x: bx - 16, y: by - 17, width: barW + 32, height: 15), font: font(12, weight: .bold), color: color(barHex), align: .center)
            drawText(m.label, rect: NSRect(x: bx - 42, y: plotBottom + 6, width: barW + 84, height: 15), font: font(11, weight: .bold), color: color(0x1E293B), align: .center)
            drawText(m.fractionText, rect: NSRect(x: bx - 30, y: plotBottom + 23, width: barW + 60, height: 14), font: font(10.2, weight: .medium), color: color(0x64748B), align: .center)
        }
        y += chartBoxH + 14

        // 3. 课堂复盘与下节计划（精简三行）
        fillRoundRect(NSRect(x: x0, y: y + 2, width: 4, height: 16), radius: 2, fill: color(0x2563EB))
        drawText("课堂复盘与下节计划", rect: NSRect(x: x0 + 10, y: y, width: 220, height: 20), font: font(13.5, weight: .bold), color: color(0x0F172A))
        y += 26

        let rows: [(String, String, Int, Int)] = [
            ("课堂亮点", data.obsGood, 0x16A34A, 0xDCFCE7),
            ("重点关注", data.obsWarn, 0xD97706, 0xFEF3C7),
            ("下节预期", data.obsPlan, 0x2563EB, 0xDBEAFE)
        ]

        for r in rows {
            let textW = contentW - 96
            let th = measureHeight(r.1, width: textW, font: font(11.6, weight: .medium), lineSpacing: 3.0)
            let boxH = max(38, th + 16)
            fillRoundRect(NSRect(x: x0, y: y, width: contentW, height: boxH), radius: 8, fill: color(0xF8FAFC), stroke: color(0xE2E8F0))

            let tagR = NSRect(x: x0 + 10, y: y + (boxH - 22) / 2.0, width: 66, height: 22)
            fillRoundRect(tagR, radius: 11, fill: color(r.2))
            drawText(r.0, rect: NSRect(x: tagR.minX, y: tagR.minY + 3, width: 66, height: 16), font: font(11, weight: .bold), color: color(0xFFFFFF), align: .center)

            drawText(r.1, rect: NSRect(x: x0 + 84, y: y + 8, width: textW, height: th + 4), font: font(11.6, weight: .medium), color: color(0x1E293B), lineSpacing: 3.0)
            y += boxH + 8
        }

        // 4. 页脚
        y += 6
        let footLine = NSBezierPath()
        footLine.move(to: NSPoint(x: x0, y: y))
        footLine.line(to: NSPoint(x: x0 + contentW, y: y))
        color(0xE2E8F0).setStroke()
        footLine.lineWidth = 1.0
        footLine.stroke()
        y += 9
        drawText(data.footerText, rect: NSRect(x: x0, y: y, width: contentW, height: 16), font: font(10.5, weight: .semibold), color: color(0x64748B))
        contentBottom = y + 32
    }
}

func renderReviewCard(_ data: ReviewCardData) {
    let outPath = outputPath(for: data)
    let width: CGFloat = 620   // 比正式课（720pt）更紧凑小巧
    let scale: CGFloat = 2.0

    try? FileManager.default.createDirectory(at: URL(fileURLWithPath: outPath).deletingLastPathComponent(), withIntermediateDirectories: true)

    let probe = ReviewCardView(frame: NSRect(x: 0, y: 0, width: width, height: 2000), data: data)
    let probeRep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: probeRep)
    probe.displayIgnoringOpacity(NSRect(x: 0, y: 0, width: width, height: 2000), in: NSGraphicsContext.current!)
    NSGraphicsContext.restoreGraphicsState()
    let height = ceil(probe.contentBottom)

    let view = ReviewCardView(frame: NSRect(x: 0, y: 0, width: width, height: height), data: data)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext.current!)
    NSGraphicsContext.restoreGraphicsState()

    let png = rep.representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: outPath))
    print("✅ 已生成阶段巩固课反馈卡: \(outPath) (\(Int(width * scale))x\(Int(height * scale)) px)")
}

// ===== 入口：仅支持指定 JSON 增量生成单张，绝不批量重出其他人 =====
let args = CommandLine.arguments
if args.count < 2 {
    print("ℹ️ 请传入单次阶段巩固课 JSON：swift \"\(scriptDir.path)/生成阶段巩固课反馈卡.swift\" /tmp/review.json")
    exit(0)
}
if args[1] == "--template" {
    let sample = ReviewCardData(
        memberName: "示例人员60", grade: "高阶档", isoDate: "2026-11-20",
        duration: "17:00–18:40 (1.5h)", courseName: "L3-R2 课程包阶段巩固课", reviewWords: 365,
        statusBadge: "✓ 准时到校 · 无占课复盘",
        metrics: [
            ReviewMetric(label: "U28-U31 补测工作流实操", correct: 95, total: 95),
            ReviewMetric(label: "初始 YES 复筛", correct: 257, total: 365),
            ReviewMetric(label: "初始 NO 复筛", correct: 62, total: 77)
        ],
        obsGood: "补齐 U28-U31 工作流实操 95/95 全对；筛选出的生词当堂强化后，二次确认正确率高。",
        obsWarn: "部分抽象词仍易遗忘，需通过多轮循环进一步收窄 NO 学习量。",
        obsPlan: "明天下午继续完成本轮筛选，集中强化抽象基础能力。",
        footerText: "AI-Ops Camp · 华东分部（阶段巩固课专项跟进）"
    )
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    print(String(data: try! enc.encode(sample), encoding: .utf8)!)
    exit(0)
}

let raw = try! Data(contentsOf: URL(fileURLWithPath: args[1]))
let decoded = try! JSONDecoder().decode(ReviewCardData.self, from: raw)
renderReviewCard(decoded)