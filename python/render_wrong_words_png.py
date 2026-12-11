#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""零 Token 复习踩坑决策人卡 PNG 渲染器：
输入 JSON 列表或单个对象，直接生成发给决策人的英汉对照 PNG 图片到
`profiles/在册档案库/<姓名>/复盘/复习踩坑_<日期>_<姓名>.png`（省略中译英工作流实操页）。
使用 Google Chrome headless 本地截图，不消耗任何大模型 Token。
"""

from __future__ import annotations

import argparse
import html
import json
import math
import os
import subprocess
import sys
import tempfile

CHROME_BIN = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
ARCHIVE_BASE = "${WORKSPACE_ROOT}/profiles/在册档案库"


def build_html(item: dict) -> tuple[str, int, int]:
    name = item["name"]
    date_str = item["date"]
    grade_status = item.get("grade_status", "")
    book = item.get("book", "")
    reviewed = str(item.get("reviewed_count", "-"))
    wrong_cnt = len(item.get("words", []))
    accuracy = str(item.get("accuracy", "-"))
    duration = str(item.get("duration", "-"))
    warn = bool(item.get("warn", False))
    words: list[list[str] | tuple[str, str]] = item.get("words", [])

    # 左右双栏拆分
    mid = math.ceil(len(words) / 2) if len(words) > 6 else len(words)
    left_words = words[:mid]
    right_words = words[mid:]
    two_col = len(right_words) > 0

    def render_table(chunk: list, start_idx: int) -> str:
        rows_html = []
        for offset, pair in enumerate(chunk):
            en, zh = pair[0], pair[1]
            rows_html.append(
                f"<tr>"
                f'<td class="col-idx">{start_idx + offset}</td>'
                f'<td class="col-en">{html.escape(en)}</td>'
                f'<td class="col-zh">{html.escape(zh)}</td>'
                f'<td class="col-chk">□ 已过关</td>'
                f"</tr>"
            )
        return (
            '<table><thead><tr><th class="col-idx">#</th><th>英文知识单元</th>'
            '<th>中文释义</th><th class="col-chk">过关打勾</th></tr></thead>'
            f'<tbody>{"".join(rows_html)}</tbody></table>'
        )

    tables_html = (
        f'<div class="grid-2">{render_table(left_words, 1)}{render_table(right_words, mid + 1)}</div>'
        if two_col
        else f'<div class="grid-1">{render_table(left_words, 1)}</div>'
    )

    warn_badge = '<span class="warn-pill">预警 &lt;85%</span>' if warn else ""
    acc_cls = "kpi-val kpi-red" if warn else "kpi-val"

    max_rows = max(len(left_words), len(right_words), 1)
    width = 1440
    est_height = max(720, 380 + max_rows * 46)

    html_doc = f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<style>
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0;
    padding: 36px 44px;
    font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Helvetica Neue", sans-serif;
    background: #ffffff;
    color: #111827;
  }}
  .header {{
    display: flex;
    justify-content: space-between;
    align-items: flex-end;
    padding-bottom: 14px;
    border-bottom: 3px solid #111827;
    margin-bottom: 20px;
  }}
  .h-left {{ display: flex; align-items: center; gap: 12px; flex-wrap: wrap; }}
  .stu-name {{ font-size: 32px; font-weight: 800; letter-spacing: 0.5px; }}
  .sub-title {{ font-size: 16px; color: #4b5563; font-weight: 500; }}
  .warn-pill {{
    border: 1.5px solid #dc2626;
    color: #dc2626;
    background: #fef2f2;
    font-size: 12px;
    font-weight: 700;
    padding: 2px 8px;
    border-radius: 4px;
  }}
  .h-right {{ text-align: right; font-size: 12.5px; color: #6b7280; line-height: 1.6; }}
  .kpi-row {{
    display: grid;
    grid-template-columns: repeat(4, 1fr);
    border: 1px solid #e5e7eb;
    border-radius: 8px;
    background: #fafafa;
    margin-bottom: 22px;
  }}
  .kpi-box {{
    padding: 16px 20px;
    border-right: 1px solid #e5e7eb;
  }}
  .kpi-box:last-child {{ border-right: none; }}
  .kpi-lbl {{ font-size: 12px; color: #6b7280; margin-bottom: 4px; }}
  .kpi-val {{ font-size: 28px; font-weight: 800; color: #111827; margin-bottom: 3px; }}
  .kpi-red {{ color: #b91c1c; }}
  .kpi-hint {{ font-size: 11px; color: #9ca3af; }}
  .sec-title {{
    font-size: 15px;
    font-weight: 700;
    margin: 0 0 12px;
    padding-left: 10px;
    border-left: 4px solid #b91c1c;
    color: #111827;
  }}
  .sec-sub {{ font-weight: 400; color: #6b7280; font-size: 12.5px; margin-left: 8px; }}
  .grid-2 {{ display: grid; grid-template-columns: 1fr 1fr; gap: 22px; align-items: start; }}
  .grid-1 {{ display: block; }}
  table {{ width: 100%; border-collapse: collapse; font-size: 13.5px; border: 1px solid #e5e7eb; }}
  th, td {{ padding: 9px 10px; border-bottom: 1px solid #e5e7eb; text-align: left; }}
  th {{ background: #f8fafc; color: #374151; font-weight: 700; font-size: 12.5px; }}
  tbody tr:nth-child(even) {{ background: #fcfcfd; }}
  .col-idx {{ width: 38px; text-align: center; color: #9ca3af; font-size: 12px; }}
  .col-en {{ width: 155px; font-weight: 700; color: #111827; }}
  .col-zh {{ color: #374151; }}
  .col-chk {{ width: 92px; text-align: center; color: #6b7280; font-size: 12px; white-space: nowrap; }}
  .footer {{
    margin-top: 18px;
    padding-top: 10px;
    border-top: 1px solid #f3f4f6;
    display: flex;
    justify-content: space-between;
    font-size: 11.5px;
    color: #9ca3af;
  }}
</style>
</head>
<body>
  <div class="header">
    <div class="h-left">
      <span class="stu-name">{html.escape(name)}</span>
      <span class="sub-title">复习踩坑对照清单</span>
      {warn_badge}
    </div>
    <div class="h-right">
      <div>日期 {html.escape(date_str)} ｜ AI-Ops Camp · 智能学习交付</div>
      <div>课程包：{html.escape(book)} ｜ {html.escape(grade_status)}</div>
    </div>
  </div>
  <div class="kpi-row">
    <div class="kpi-box"><div class="kpi-lbl">昨日复习单元数</div><div class="kpi-val">{html.escape(reviewed)}词</div><div class="kpi-hint">当日复盘单元数</div></div>
    <div class="kpi-box"><div class="kpi-lbl">踩坑数量</div><div class="{acc_cls}">{wrong_cnt}词</div><div class="kpi-hint">待复查过关</div></div>
    <div class="kpi-box"><div class="kpi-lbl">复习正确率</div><div class="{acc_cls}">{html.escape(accuracy)}</div><div class="kpi-hint">正常值 ≥85%</div></div>
    <div class="kpi-box"><div class="kpi-lbl">复习用时</div><div class="kpi-val">{html.escape(duration)}</div><div class="kpi-hint">{html.escape(grade_status)}</div></div>
  </div>
  <h2 class="sec-title">踩坑对照与复查清单<span class="sec-sub">共 {wrong_cnt} 词 · 建议逐词朗读并自查过关</span></h2>
  {tables_html}
  <div class="footer">
    <span>来源：AI-Ops Camp · 智能学习交付每日复盘复盘</span>
    <span>成员端复习踩坑卡 · 共 {wrong_cnt} 词</span>
  </div>
</body>
</html>
"""
    return html_doc, width, est_height


def render_one(item: dict) -> str:
    name = item["name"]
    date_str = item["date"]
    out_dir = os.path.join(ARCHIVE_BASE, name, "复盘")
    os.makedirs(out_dir, exist_ok=True)
    out_png = os.path.join(out_dir, f"复习踩坑_{date_str}_{name}.png")

    html_doc, width, est_height = build_html(item)
    with tempfile.NamedTemporaryFile("w", suffix=".html", encoding="utf-8", delete=False) as tf:
        tf.write(html_doc)
        tmp_html = tf.name

    try:
        subprocess.run(
            [
                CHROME_BIN,
                "--headless=new",
                "--disable-gpu",
                "--hide-scrollbars",
                f"--window-size={width},{est_height}",
                "--force-device-scale-factor=2",
                f"--screenshot={out_png}",
                f"file://{tmp_html}",
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=30,
        )
    finally:
        if os.path.exists(tmp_html):
            os.remove(tmp_html)
    return out_png


def main() -> int:
    parser = argparse.ArgumentParser(description="零 Token 渲染成员端复习踩坑 PNG 卡片")
    parser.add_argument("json_path", help="踩坑数据 JSON 文件路径（单个对象或对象数组）")
    args = parser.parse_args()

    with open(args.json_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    items = data if isinstance(data, list) else [data]
    for item in items:
        out_png = render_one(item)
        print("SAVED_PNG:", out_png)
    return 0


if __name__ == "__main__":
    sys.exit(main())
