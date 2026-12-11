# -*- coding: utf-8 -*-
"""
AI-Ops Camp · 智能学习交付 —— 排期图生成脚本

数据源（两处，都只读）：
  A. 《成员实训台账·排期与用量流水》—— 正课排期（新课 / 复习）
  B. 《体验测评记录表·体验与跟单中枢》—— 本周体验排期（只进一览图，不进实训教练个人图）

用法：
  1. 两张表各自填好
  2. 如需出别的周，改下面的 WEEK_START / WEEK_END
  3. 终端执行：python3 排期图生成脚本.py
  4. 输出到脚本上一级，按「对象名/周标签.png」分目录；对象 = 周末排期一览 + 每位实训教练

依赖：openpyxl（读表）、Google Chrome（渲染 PNG）、Pillow（裁掉底部空白）
"""

import datetime
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

BASE = os.environ.get("AIOPS_BASE", "${WORKSPACE_ROOT}")
HERE = os.path.dirname(os.path.abspath(__file__))
OUTDIR = os.path.join(BASE, "exchange", "out", "排期")
TMP = os.path.join(tempfile.gettempdir(), "wb_schedule_render")

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

# ---- 数据源 A：samples/成员实训台账.xlsx ----
SRC_XLSX = os.path.join(BASE, "samples", "成员实训台账.xlsx")
SHEET = "排期与用量流水"
HEADER_ROW = 5          # 表头在第 5 行，数据从第 6 行起

# ---- 数据源 B：samples/体验测评记录表.xlsx ----
EXP_XLSX = os.path.join(BASE, "samples", "体验测评记录表.xlsx")
SHEET_EXP = "体验与跟单中枢"
EXP_HEADER_ROW = 6      # 表头在第 6 行，数据从第 7 行起
EXP_HOURS = 1.0         # 体验课未登记时长，图中按 1 小时示意

# ---- 出图周期（改这里换周）----
WEEK_START = datetime.date(2026, 12, 12)
WEEK_END = datetime.date(2026, 12, 13)

WEEKDAY_CN = ["一", "二", "三", "四", "五", "六", "日"]

# ---- 配色：每色一套 (底, 边, 主字, 次字) ----
PALETTE = {
    "blue":   ("#E6F1FB", "#85B7EB", "#0C447C", "#185FA5"),
    "purple": ("#EEEDFE", "#AFA9EC", "#3C3489", "#534AB7"),
    "amber":  ("#FAEEDA", "#EF9F27", "#633806", "#854F0B"),
    "green":  ("#E7F5EC", "#7EC29A", "#14532D", "#1F6B41"),
    "slate":  ("#EDEEF0", "#A6ADB5", "#2F3540", "#48505C"),
    "coral":  ("#FAECE7", "#D85A30", "#993C1D", "#A33F1B"),   # 体验实操专用（虚线）
}

# 成员来源 → 分部简称
CAMPUS_OF = {
    "本校-华东分部": "华东分部", "华东分部": "华东分部",
    "华南分部": "华南分部", "华南": "华南分部",
    "华北分部": "华北分部",
    "西南分部": "西南分部",
    "线上特训": "线上特训",
}
CAMPUS_COLOR = {"华东分部": "blue", "华南分部": "purple", "华北分部": "amber",
                "西南分部": "green", "线上特训": "slate"}
CAMPUS_ORDER = ["华东分部", "华南分部", "华北分部", "西南分部", "线上特训"]

CSS = """
* { margin: 0; padding: 0; box-sizing: border-box; }
html, body { background: #FFFFFF; }
body { font-family: "PingFang SC", "Hiragino Sans GB", "Heiti SC", -apple-system, sans-serif;
       color: #1F1F1C; -webkit-font-smoothing: antialiased; }
.page { width: 1400px; padding: 50px 64px 42px; }
.num { font-variant-numeric: tabular-nums; }
header { display: flex; align-items: flex-end; justify-content: space-between; margin-bottom: 32px; }
.h-main { display: flex; align-items: baseline; gap: 16px; }
.h-title { font-size: 33px; font-weight: 600; letter-spacing: -0.4px; line-height: 1.1; }
.h-sub { font-size: 15px; color: #6E6E68; }
.h-brand { text-align: right; font-size: 13px; color: #8A8A83; line-height: 1.6; }
.h-brand strong { display: block; font-size: 15px; color: #1F1F1C; font-weight: 600; letter-spacing: 0.3px; }
.kpis { display: flex; gap: 12px; margin-bottom: 36px; }
.kpi { flex: 1; background: #F7F6F2; border-radius: 10px; padding: 14px 18px; }
.kpi-l { font-size: 12.5px; color: #78786F; margin-bottom: 5px; }
.kpi-v { font-size: 24px; font-weight: 600; line-height: 1; letter-spacing: -0.3px; }
.kpi-v span { font-size: 13px; font-weight: 400; color: #8A8A83; margin-left: 3px; }
.axis-row { display: grid; grid-template-columns: 104px 1fr; gap: 0 18px; margin-bottom: 8px; }
.axis { position: relative; height: 18px; }
.axis span { position: absolute; top: 0; font-size: 11.5px; color: #9C9C93; transform: translateX(-50%); white-space: nowrap; }
.axis span.first { transform: none; }
.axis span.last { transform: translateX(-100%); }
.row { display: grid; grid-template-columns: 104px 1fr; gap: 0 18px; margin-bottom: 34px; }
.row-label { padding-top: 6px; }
.rl-day { font-size: 16px; font-weight: 600; letter-spacing: -0.2px; }
.rl-date { font-size: 12.5px; color: #8A8A83; margin-top: 3px; font-variant-numeric: tabular-nums; }
.rl-count { font-size: 11.5px; color: #A8A89F; margin-top: 8px; }
.track { position: relative; background: #FAF9F6; border-radius: 10px; }
.grid { position: absolute; top: 0; bottom: 0; width: 1px; background: #EDEBE4; }
.blk { position: absolute; height: 56px; border-radius: 8px; border: 1px solid; padding: 9px 12px; overflow: hidden; }
.blk.dash { border-style: dashed; }
.blk.pending { opacity: .68; }
.b-t { font-size: 14px; font-weight: 600; white-space: nowrap; letter-spacing: -0.1px; line-height: 1.25; }
.b-s { font-size: 11.5px; margin-top: 4px; white-space: nowrap; line-height: 1.25; }
.empty { position: absolute; left: 0; right: 0; top: 0; bottom: 0; display: flex;
         align-items: center; justify-content: center; font-size: 12.5px; color: #B4B2A9; }
.legend { display: flex; align-items: center; gap: 24px; padding-top: 20px; border-top: 1px solid #EDEBE4; }
.lg { display: flex; align-items: center; gap: 8px; font-size: 12.5px; color: #5F5F58; }
.sq { width: 13px; height: 13px; border-radius: 3px; border: 1px solid; }
.note { margin-left: auto; font-size: 11.5px; color: #9C9C93; line-height: 1.7; text-align: right; }
"""

# ================= 数据读取 =================

def load_courses():
    """从《成员实训台账·排期与用量流水》读本周课程，返回 dict 列表"""
    try:
        import openpyxl
    except ImportError:
        sys.exit("缺少 openpyxl：pip3 install openpyxl")

    if not os.path.exists(SRC_XLSX):
        sys.exit("找不到上课表：%s" % SRC_XLSX)

    wb = openpyxl.load_workbook(SRC_XLSX, data_only=True)
    if SHEET not in wb.sheetnames:
        sys.exit("页签「%s」不存在，当前页签：%s" % (SHEET, wb.sheetnames))
    ws = wb[SHEET]

    # G 列已改为公式（按姓名查参数字典 B 列）。openpyxl 读不到公式缓存时值会是 None，
    # 因此这里直接建一份「姓名 → 分部」映射兜底，保证刚保存过的表也能正常出图。
    campus_map = {}
    if "参数字典" in wb.sheetnames:
        dt = wb["参数字典"]
        # 名单会持续追加，不能写死行号；读到连续空行为止
        blank = 0
        for r in range(5, 60):
            nm, cp = dt.cell(r, 1).value, dt.cell(r, 2).value
            if not nm:
                blank += 1
                if blank >= 3:
                    break
                continue
            blank = 0
            if cp:
                campus_map[str(nm).strip()] = str(cp).strip()

    out, skipped = [], []
    for r in range(HEADER_ROW + 1, ws.max_row + 1):
        d = ws.cell(r, 1).value
        if not isinstance(d, datetime.datetime):
            continue
        d = d.date()
        if not (WEEK_START <= d <= WEEK_END):
            continue

        t = ws.cell(r, 4).value
        dur = ws.cell(r, 5).value
        stu = ws.cell(r, 6).value
        src = str(ws.cell(r, 7).value or "").strip()
        tea = ws.cell(r, 8).value
        kind = str(ws.cell(r, 10).value or "").strip()

        if not stu or t is None or not dur:
            skipped.append((r, d.isoformat(), stu, t, dur))
            continue

        start = t.hour + t.minute / 60.0
        if not src:
            src = campus_map.get(str(stu).strip(), "")
        campus = CAMPUS_OF.get(src, src or "未标注")

        # I 列备注标「确定 / 不确定，等回复」→ 待确认课在图里降透明度并标注
        note = str(ws.cell(r, 9).value or "").strip()
        pending = any(k in note for k in ("不确定", "待确认", "等回复", "面谈", "可能"))

        out.append(dict(
            row=r, date=d, start=start, end=start + float(dur),
            stu=str(stu).strip(), tea=str(tea).strip() if tea else "待定",
            campus=campus, kind="e" if "体验" in kind else ("r" if "阶段复盘" in kind else "k"),
            pending=pending, note=note,
        ))

    if skipped:
        print("⚠ 跳过 %d 行（成员/时间/时长缺失）：%s" % (len(skipped), skipped))

    out.sort(key=lambda c: (c["date"], c["start"], -c["end"]))
    return out


def load_experiences():
    """从《体验测评记录表·体验与跟单中枢》读本周体验排期

    体验课由主讲导师授课，表里只登记邀约老师，没有实训教练字段，因此 tea 留空：
    只进一览图，不进任何实训教练个人图。
    """
    if not os.path.exists(EXP_XLSX):
        print("⚠ 找不到体验表，跳过体验排期：%s" % EXP_XLSX)
        return []

    import openpyxl
    wb = openpyxl.load_workbook(EXP_XLSX, data_only=True)
    if SHEET_EXP not in wb.sheetnames:
        print("⚠ 页签「%s」不存在，跳过体验排期；当前页签：%s" % (SHEET_EXP, wb.sheetnames))
        return []
    ws = wb[SHEET_EXP]

    out = []
    for r in range(EXP_HEADER_ROW + 1, ws.max_row + 1):
        d = ws.cell(r, 3).value          # C 体验日期
        t = ws.cell(r, 5).value          # E 预约时间
        stu = ws.cell(r, 6).value        # F 成员姓名
        campus = str(ws.cell(r, 2).value or "").strip()

        if not isinstance(d, datetime.datetime):
            continue
        d = d.date()
        if not (WEEK_START <= d <= WEEK_END):
            continue
        if not isinstance(t, datetime.time) or not stu:
            print("⚠ 跳过体验行 %d（缺预约时间或成员姓名）：%s %s" % (r, d, stu))
            continue

        start = t.hour + t.minute / 60.0
        out.append(dict(
            row=r, date=d, start=start, end=start + EXP_HOURS,
            stu=str(stu).strip(), tea="",
            campus=CAMPUS_OF.get(campus, campus or "未标注"),
            kind="e",
        ))
    return out


def merge_same_slot(courses):
    """同一实训教练、同一时段、同一类型的多节课合并成一条（合班上课）。

    例：华南分部周六 16–18 示例人员39 + 示例人员14 都由示例人员67带，图上应是一条
    「示例人员39、示例人员14」，而不是上下两条泳道。体验课不合并。
    """
    buckets, out = {}, []
    for c in courses:
        if c["kind"] == "e":
            out.append(c)
            continue
        key = (c["date"], c["start"], c["end"], c["tea"], c["kind"], c["campus"])
        if key in buckets:
            b = buckets[key]
            b["stu"] = b["stu"] + "、" + c["stu"]
            if c.get("book"):
                if not b.get("book"):
                    b["book"] = c["book"]
                elif c["book"] not in b["book"].split(" / "):
                    b["book"] += " / " + c["book"]   # 合班成员课程包不同，两个都标
            b["pending"] = b.get("pending") or c.get("pending")
        else:
            buckets[key] = dict(c)
            out.append(buckets[key])
    return out


def week_days():
    days, d = [], WEEK_START
    while d <= WEEK_END:
        days.append(d)
        d += datetime.timedelta(days=1)
    return days


def load_wordbooks():
    """成员交付台账：成员姓名 → 报名课程包，用于在课卡上标注课程包代码。"""
    import openpyxl
    p = os.path.join(BASE, "samples", "成员实训台账.xlsx")
    try:
        wb = openpyxl.load_workbook(p, data_only=True)
        ws = wb["成员交付台账"]
    except Exception as e:
        print("⚠ 读不到成员交付台账，课卡不显示课程包：%s" % e)
        return {}
    m = {}
    for r in range(7, ws.max_row + 1):
        nm = str(ws.cell(r, 3).value or "").strip()
        bk = str(ws.cell(r, 6).value or "").strip()
        if nm and bk:
            m[nm] = bk
    # 历史遗留台账里的「本校其他」成员（如示例人员07）也要有课程包，否则课卡缺一块
    try:
        lg = wb["历史遗留成员台账"]
        for r in range(5, lg.max_row + 1):
            nm = str(lg.cell(r, 3).value or "").strip()
            bk = str(lg.cell(r, 6).value or "").strip()
            if nm and bk and nm not in m:
                m[nm] = bk
    except Exception:
        pass
    wb.close()
    return m


# ================= 版面计算 =================

class Scale(object):
    """时间轴：上下界 + 百分比换算 + 时刻格式化"""

    def __init__(self, courses):
        if courses:
            lo = int(min(c["start"] for c in courses) // 1)
            hi = max(c["end"] for c in courses)
            hi_i = float(int(-(-hi // 1)))          # ceil
            if hi_i - hi < 0.5:                     # 末端余量不足半小时则补半小时
                hi_i += 0.5
        else:
            lo, hi_i = 8.0, 18.0
        self.h0 = float(lo)
        self.h1 = hi_i
        self.span = self.h1 - self.h0

    def pct(self, h):
        return (h - self.h0) / self.span * 100.0

    @staticmethod
    def fmt(h):
        hh = int(h)
        mm = int(round((h - hh) * 60))
        return "%02d:%02d" % (hh, mm)

    def axis_html(self):
        out, h, i = [], self.h0, 0
        while h <= self.h1 + 1e-9:
            if i == 0:
                cls = ' class="first"'
            elif abs(h - self.h1) < 1e-6:
                cls = ' class="last"'
            else:
                cls = ""
            out.append('<span%s style="left:%.2f%%">%s</span>' % (cls, self.pct(h), self.fmt(h)))
            h += 1
            i += 1
        return "\n      ".join(out)


def lanes_of(items):
    """贪心分道：时间不重叠的课排在同一道"""
    lanes = []
    for c in sorted(items, key=lambda x: (x["start"], -x["end"])):
        for lane in lanes:
            if all(not (c["start"] < o["end"] and c["end"] > o["start"]) for o in lane):
                lane.append(c)
                break
        else:
            lanes.append([c])
    return lanes


def block_html(c, top, sc, show_teacher=True):
    color = ("coral" if c["kind"] == "e"
             else "green" if c["kind"] == "r"
             else CAMPUS_COLOR.get(c["campus"], "slate"))
    fill, line, main, sub = PALETTE[color]
    dash = " dash" if c["kind"] == "e" else ""
    pend_cls = " pending" if c.get("pending") else ""
    pend_tag = " · 待确认" if c.get("pending") else ""
    if c["kind"] == "e":
        second = "体验 · %s" % c["campus"]
        title = c["stu"]
    else:
        bk = c.get("book") or ""
        second = ("%s · %s · %s–%s%s" % (c["campus"], bk, sc.fmt(c["start"]), sc.fmt(c["end"]), pend_tag)
                  if bk else "%s · %s–%s%s" % (c["campus"], sc.fmt(c["start"]), sc.fmt(c["end"]), pend_tag))
        title = c["stu"] + ('　<span style="font-weight:400;font-size:12px;">%s</span>' % c["tea"]
                            if show_teacher else "")
    return (
        '      <div class="blk%s%s" style="left:%.2f%%;width:%.2f%%;top:%dpx;'
        'background:%s;border-color:%s;color:%s;">\n'
        '        <div class="b-t">%s</div>\n'
        '        <div class="b-s" style="color:%s;">%s</div>\n'
        '      </div>' % (dash, pend_cls, sc.pct(c["start"]) + 0.18,
                        (c["end"] - c["start"]) / sc.span * 100 - 0.36,
                        top, fill, line, main, title, sub, second)
    )


def build_html(title, subtitle, kpis, axis, rows_html, legend_html, note_html, brand_sub):
    kpi_html = "\n".join(
        '    <div class="kpi"><div class="kpi-l">%s</div>'
        '<div class="kpi-v num">%s<span>%s</span></div></div>' % (l, v, u)
        for (l, v, u) in kpis
    )
    return """<!DOCTYPE html>
<html lang="zh-CN"><head><meta charset="UTF-8"><title>%s</title>
<style>%s</style></head><body><div class="page">
  <header>
    <div class="h-main"><div class="h-title">%s</div><div class="h-sub num">%s</div></div>
    <div class="h-brand"><strong>AI-Ops Camp · 智能学习交付</strong>%s</div>
  </header>
  <div class="kpis">
%s
  </div>
  <div class="axis-row"><div></div><div class="axis">%s</div></div>
%s
  <div class="legend">
%s
    <div class="note">%s</div>
  </div>
</div></body></html>""" % (title, CSS, title, subtitle, brand_sub,
                           kpi_html, axis, rows_html, legend_html, note_html)


def render_row(day_cn, date_str, items, sc, show_teacher=True, fixed_lanes=None):
    """返回 (行 HTML, 泳道高度 px)。高度由调用方累加，用于决定截图窗口高度。"""
    lanes = lanes_of(items) if items else []
    n = max(fixed_lanes or 1, len(lanes))
    track_h = 3 + n * 56 + (n - 1) * 10 + 3

    grids = "\n".join(
        '      <div class="grid" style="left:%.2f%%"></div>' % sc.pct(h)
        for h in range(int(sc.h0) + 1, int(sc.h1) + 1)
    )
    blocks = []
    for li, lane in enumerate(lanes):
        for c in lane:
            blocks.append(block_html(c, 3 + li * 66, sc, show_teacher))
    if not blocks:
        blocks.append('      <div class="empty">当日无排期</div>')

    if items:
        th = sum(c["end"] - c["start"] for c in items)
        count = "%d 项 · %gh" % (len(items), th)
    else:
        count = "无排期"

    return ("""  <div class="row">
    <div class="row-label">
      <div class="rl-day">%s</div><div class="rl-date">%s</div>
      <div class="rl-count num">%s</div>
    </div>
    <div class="track" style="height:%dpx">
%s
%s
    </div>
  </div>""" % (day_cn, date_str, count, track_h, grids, "\n".join(blocks)), track_h)


def legend_for(courses):
    used = []
    for c in courses:
        key = ("coral" if c["kind"] == "e"
               else "green" if c["kind"] == "r"
               else CAMPUS_COLOR.get(c["campus"], "slate"))
        if key not in used:
            used.append(key)
    order = ["blue", "purple", "green", "slate", "amber", "coral"]
    used.sort(key=order.index)
    html = []
    for k in used:
        fill, line, main, sub = PALETTE[k]
        dash = " dash" if k == "coral" else ""
        if k == "coral":
            label = "体验课"
        elif k == "green" and any(c["kind"] == "r" for c in courses):
            label = "阶段复盘课"
        else:
            label = next((cp + "分部" for cp in CAMPUS_ORDER if CAMPUS_COLOR[cp] == k), k)
        html.append('    <div class="lg"><div class="sq%s" style="background:%s;'
                    'border-color:%s;"></div>%s</div>' % (dash, fill, line, label))
    if any(c.get("pending") for c in courses):
        html.append('    <div class="lg"><div class="sq" style="background:#EDEEF0;'
                    'border-color:#A6ADB5;opacity:.68;"></div>待确认课</div>')
    return "\n".join(html)


# ================= 渲染 =================

def chrome_shot(html_path, png_path, height):
    with tempfile.TemporaryDirectory(prefix="wb_chrome_") as profile_dir:
        cmd = [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
               "--no-sandbox", "--no-first-run", "--disable-extensions",
               "--user-data-dir=%s" % profile_dir,
               "--force-device-scale-factor=2",
               "--window-size=1400,%d" % height,
               "--screenshot=%s" % png_path,
               "--default-background-color=FFFFFF",
               "file://%s" % html_path]
        subprocess.run(cmd, capture_output=True)


def trim_bottom(png_path, pad=40):
    """裁掉截图底部多余空白，保留 pad（CSS 像素）留白。C 级 ImageChops 求包围盒，比逐像素循环快 ~50 倍。"""
    try:
        from PIL import Image, ImageChops
        im = Image.open(png_path).convert("RGB")
    except Exception:
        return
    w, h = im.size
    diff = ImageChops.difference(im, Image.new("RGB", (w, h), (255, 255, 255)))
    bbox = diff.convert("L").point(lambda v: 255 if v > 7 else 0).getbbox()
    if not bbox:
        return
    new_h = min(h, bbox[3] + pad * 2)
    if new_h < h - 10:
        im.crop((0, 0, w, new_h)).save(png_path)


def write_and_render(html, folder, date_tag, height):
    os.makedirs(TMP, exist_ok=True)
    html_path = os.path.join(TMP, "%s_%s.html" % (folder, date_tag))
    with open(html_path, "w", encoding="utf-8") as f:
        f.write(html)
    out_dir = os.path.join(OUTDIR, folder)
    os.makedirs(out_dir, exist_ok=True)
    png_path = os.path.join(out_dir, date_tag + ".png")
    chrome_shot(html_path, png_path, height)
    trim_bottom(png_path)
    return png_path


# ================= 总览 / 个人 =================

def build_overview(courses, days, sc, week_label, file_tag, made_on):
    html_rows, total_h = [], 0
    for d in days:
        items = [c for c in courses if c["date"] == d]
        if not items:
            continue                      # 无排期的日子不画泳道
        row_html, th = render_row("周" + WEEKDAY_CN[d.weekday()],
                                  "%d 月 %d 日" % (d.month, d.day), items, sc)
        html_rows.append(row_html)
        total_h += th + 34

    k = [c for c in courses if c["kind"] == "k"]
    e = [c for c in courses if c["kind"] == "e"]
    r = [c for c in courses if c["kind"] == "r"]
    kpis = [
        ("知识单元课", len(k), "节 / %gh" % sum(c["end"] - c["start"] for c in k)),
    ]
    if r:
        kpis.append(("阶段复盘课", len(r), "节 / %gh" % sum(c["end"] - c["start"] for c in r)))
    kpis += [
        ("体验课", len(e), "场"),
        ("上课成员", len(set(n for c in courses if c["kind"] != "e" for n in c["stu"].split("、"))), "人"),
        ("在岗实训教练", len(set(c["tea"] for c in courses if c["tea"])), "人"),
        ("涉及分部", len(set(c["campus"] for c in courses if c["kind"] != "e")), "个"),
    ]
    if e:
        teachers = sorted(set(c["tea"] for c in e if c["tea"]))
        who = "、".join(teachers) if teachers else "主讲导师（未指派实训教练）"
        note = "体验课由%s授课，时长未登记，图中按 1 小时示意<br>制表 %s" % (who, made_on)
    else:
        note = "本周无体验课 · 制表 %s" % made_on

    campuses = sorted(set(c["campus"] for c in courses),
                      key=lambda x: CAMPUS_ORDER.index(x) if x in CAMPUS_ORDER else 99)

    title = "本周排期一览" if len(days) > 2 else "周末排期一览"
    html = build_html(title,
                      week_label + "　" + " · ".join("周" + WEEKDAY_CN[d.weekday()] for d in days),
                      kpis, sc.axis_html(), "\n".join(html_rows),
                      legend_for(courses), note,
                      " / ".join(cp + "分部" for cp in campuses))
    return write_and_render(html, "周末排期一览", file_tag, 330 + total_h + 100)


def build_person(teacher, courses, days, sc, week_label, file_tag, made_on):
    mine = [c for c in courses if c["tea"] == teacher]
    html_rows, total_h = [], 0
    for d in days:
        items = [c for c in mine if c["date"] == d]
        if not items:
            continue                      # 实训教练当天没课，不画空泳道
        row_html, th = render_row("周" + WEEKDAY_CN[d.weekday()],
                                  "%d 月 %d 日" % (d.month, d.day), items,
                                  sc, show_teacher=False, fixed_lanes=1)
        html_rows.append(row_html)
        total_h += th + 34

    k = [c for c in mine if c["kind"] == "k"]
    e = [c for c in mine if c["kind"] == "e"]
    r = [c for c in mine if c["kind"] == "r"]
    kpis = [("知识单元课", len(k), "节")]
    if r:
        kpis.append(("阶段复盘课", len(r), "节"))
    if e:
        kpis.append(("体验课", len(e), "场"))
    kpis += [
        ("总课时", "%g" % sum(c["end"] - c["start"] for c in mine), "小时"),
        ("上课成员", len(set(n for c in mine for n in c["stu"].split("、"))), "人"),
        ("跨分部", len(set(c["campus"] for c in mine)), "个"),
        ("排期天数", len(set(c["date"] for c in mine)), "天"),
    ]

    notes = ["仅显示本人承担的课程 · 制表 %s" % made_on]
    for d in days:
        cs = sorted([c for c in mine if c["date"] == d], key=lambda x: x["start"])
        for a, b in zip(cs, cs[1:]):
            gap = b["start"] - a["end"]
            if 0 <= gap < 1.0 and a["campus"] != b["campus"]:
                notes.append("周%s %s 结束，%s 开始，中间仅 %d 分钟，需从%s转到%s" % (
                    WEEKDAY_CN[d.weekday()], sc.fmt(a["end"]), sc.fmt(b["start"]),
                    int(round(gap * 60)), a["campus"], b["campus"]))
    if e:
        notes.append("体验课时长未登记，图中按 1 小时示意")

    campus_of = sorted(set(c["campus"] for c in mine),
                       key=lambda x: CAMPUS_ORDER.index(x) if x in CAMPUS_ORDER else 99)
    brand = campus_of[0] + "分部" if len(campus_of) == 1 else "　".join(campus_of)
    html = build_html(teacher, "本周排期　" + week_label, kpis,
                      sc.axis_html(), "\n".join(html_rows),
                      legend_for(mine), "<br>".join(notes), brand)
    return write_and_render(html, teacher, file_tag, 330 + total_h + 100)


if __name__ == "__main__":
    courses = load_courses()
    courses += load_experiences()
    _wbs = load_wordbooks()
    for c in courses:
        c["book"] = _wbs.get(c["stu"], "")
    courses = merge_same_slot(courses)
    courses.sort(key=lambda c: (c["date"], c["start"], -c["end"]))

    if not courses:
        sys.exit("本周（%s ~ %s）两张表都没有排期，请先补排期或调整 WEEK_START/WEEK_END。"
                 % (WEEK_START, WEEK_END))

    sc = Scale(courses)
    days = week_days()

    # 周标签与文件名按「自然周（周一–周日）」定，与历史文件 20261109-1115 的命名口径一致；
    # 图内实际只画 WEEK_START ~ WEEK_END 这几天。
    monday = WEEK_START - datetime.timedelta(days=WEEK_START.weekday())
    sunday = monday + datetime.timedelta(days=6)
    week_label = "%d.%02d.%02d – %02d.%02d" % (monday.year, monday.month, monday.day,
                                               sunday.month, sunday.day)
    file_tag = "%04d%02d%02d-%02d%02d" % (monday.year, monday.month, monday.day,
                                          sunday.month, sunday.day)
    made_on = datetime.date.today().isoformat()

    print("数据源：%s" % SRC_XLSX)
    print("周期：%s ~ %s | 时间轴：%g–%g | 共 %d 场\n"
          % (WEEK_START, WEEK_END, sc.h0, sc.h1, len(courses)))
    for c in courses:
        print("  第%2d行 %s 周%s %s–%s %4.1fh  %-5s  %-5s  %s%s"
              % (c["row"], c["date"], WEEKDAY_CN[c["date"].weekday()],
                 sc.fmt(c["start"]), sc.fmt(c["end"]), c["end"] - c["start"],
                 c["stu"], c["tea"] or "主讲导师", c["campus"],
                 "  [体验]" if c["kind"] == "e" else ""))

    print()
    teachers = sorted(set(c["tea"] for c in courses) - {""})
    tasks = [lambda: build_overview(courses, days, sc, week_label, file_tag, made_on)]
    tasks += [(lambda tea=t: build_person(tea, courses, days, sc, week_label, file_tag, made_on)) for t in teachers]
    with ThreadPoolExecutor(max_workers=min(4, len(tasks))) as pool:
        for out_path in pool.map(lambda fn: fn(), tasks):
            print(out_path)
    print("\n完成。图片在：%s" % OUTDIR)
