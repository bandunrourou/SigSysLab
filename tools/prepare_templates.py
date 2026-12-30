#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""把 reports/*.docx 模板 token 化，并打包成运行期可读的 .sigpkg 容器。

开发期工具（spec §15 允许，登记于 tools/README.md）：
  运行期 Docx 组装全部由仓颉内核完成（src/app_zip.cj + src/app_report.cj），
  这里只负责把样例报告变成「非 media 部件 + media 槽位表」的只读素材。

容器格式（纯 ASCII 头 + 二进制体，偏移为文件绝对偏移）：
  SIGPKG1\n
  F <部件数>\n
  P <部件名> <偏移10位> <长度10位>\n   × F
  M <槽位数>\n
  S <槽位序号> <media 部件名>\n       × M
  END\n
  <blob>
"""
import os
import re
import sys
import zipfile

import docx
from docx.table import Table
from docx.text.paragraph import Paragraph
from lxml import etree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPORTS = os.path.join(ROOT, "reports")
OUT = os.path.join(ROOT, "build", "templates")

# 报告文件名 → 实验键（与 src/app_guides.cj 的 exp 一致）
EXPS = {
    "实验一": "signal",
    "实验二": "convolution",
    "实验三": "fourier",
    "实验四": "gibbs",
    "实验五": "filter",
    "实验六": "sampling",
    "实验七": "modulation",
    "实验八": "transform",
    "实验九": "state",
}

NS = {
    "w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
    "a": "http://schemas.openxmlformats.org/drawingml/2006/main",
    "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
    "rel": "http://schemas.openxmlformats.org/package/2006/relationships",
}

IDENTITY = [
    ("姓名：【待填】", "姓名：{{NAME}}"),
    ("学号：【待填】", "学号：{{SID}}"),
    ("班级：【待填】", "班级：{{CLASS}}"),
    ("实验日期：【待填】", "实验日期：{{DATE}}"),
    ("指导教师：【待填】", "指导教师：{{TEACHER}}"),
    ("【待填：姓名、学号、班级】", "{{NAME}}　{{SID}}　{{CLASS}}"),
    ("【待填：实验日期、指导教师】", "{{DATE}}　{{TEACHER}}"),
]


def set_par_text(par, text):
    """把整段文字塞进第一个 run，其余 run 清空（保留段落与首个 run 的格式）。"""
    runs = par.runs
    if not runs:
        par.add_run(text)
        return
    runs[0].text = text
    for r in runs[1:]:
        r.text = ""


def set_cell_text(cell, text):
    par = cell.paragraphs[0]
    set_par_text(par, text)
    for extra in cell.paragraphs[1:]:
        set_par_text(extra, "")


def transform(path):
    """token 化一份报告，返回 (统计, 图片槽位名列表)。"""
    d = docx.Document(path)
    body = d.element.body
    step = 0
    in_qa = False
    stat = {"steps": 0, "p": 0, "m": 0, "e": 0, "ans": 0, "tbl": 0, "ident": 0, "note": 0}
    prev_was_question = False

    for child in body.iterchildren():
        tag = etree.QName(child).localname
        if tag == "p":
            par = Paragraph(child, d)
            text = par.text.strip()
            style = (par.style.name or "") if par.style is not None else ""
            if style.startswith("Heading") or style.startswith("toc") or style == "Title":
                if text.startswith("六、"):
                    in_qa = True
                elif text.startswith("七、") or text.startswith("五、"):
                    in_qa = False
                prev_was_question = False
                continue
            if text.startswith("参数预设："):
                step += 1
                stat["steps"] = step
                stat["p"] += 1
                set_par_text(par, "参数预设：{{P%d}}" % step)
                prev_was_question = False
                continue
            if text.startswith("实测指标："):
                stat["m"] += 1
                set_par_text(par, "实测指标：{{M%d}}" % step)
                prev_was_question = False
                continue
            if text.startswith("现象解释："):
                stat["e"] += 1
                set_par_text(par, "现象解释：{{E%d}}" % step)
                prev_was_question = False
                continue
            if text.startswith("本报告为实验报告"):
                stat["note"] += 1
                set_par_text(par, "{{NOTE}}")
                prev_was_question = False
                continue
            if in_qa and prev_was_question:
                stat["ans"] += 1
                set_par_text(par, "{{ANS}}")
                prev_was_question = False
                continue
            new = text
            for a, b in IDENTITY:
                new = new.replace(a, b)
            if new != text:
                stat["ident"] += 1
                set_par_text(par, new)
            prev_was_question = bool(re.match(r"^题\s*\d+", text))
        elif tag == "tbl":
            tbl = Table(child, d)
            rows = tbl.rows
            if not rows:
                continue
            head = [c.text.strip() for c in rows[0].cells]
            if "参数预设" in head and "实测指标（逐项）" in head:
                ip = head.index("参数预设")
                im = head.index("实测指标（逐项）")
                stat["tbl"] += 1
                stat["tbl_rows"] = len(rows) - 1
                for idx in range(1, len(rows)):
                    cells = rows[idx].cells
                    set_cell_text(cells[ip], "{{P%d}}" % idx)
                    set_cell_text(cells[im], "{{M%d}}" % idx)
            else:
                for row in rows:
                    for cell in row.cells:
                        t = cell.text.strip()
                        new = t
                        for a, b in IDENTITY:
                            new = new.replace(a, b)
                        if new != t:
                            stat["ident"] += 1
                            set_cell_text(cell, new)

    slots = media_slots(path)
    tmp = path + ".tok.docx"
    d.save(tmp)
    return stat, slots, tmp


def media_slots(path):
    """按 document.xml 中 a:blip 出现顺序取 media 部件名。"""
    z = zipfile.ZipFile(path)
    rels = etree.fromstring(z.read("word/_rels/document.xml.rels"))
    rmap = {}
    for rel in rels.findall("rel:Relationship", NS):
        rmap[rel.get("Id")] = rel.get("Target")
    doc = etree.fromstring(z.read("word/document.xml"))
    out = []
    for blip in doc.iter("{%s}blip" % NS["a"]):
        rid = blip.get("{%s}embed" % NS["r"])
        tgt = rmap.get(rid, "")
        if tgt.startswith("/"):
            tgt = tgt[1:]
        elif not tgt.startswith("word/"):
            tgt = "word/" + tgt
        out.append(tgt)
    extra = [n for n in z.namelist() if n.startswith("word/media/") and not n.endswith("/")]
    z.close()
    if len(extra) != len(out):
        raise SystemExit("media 数与 blip 数不一致：%d vs %d" % (len(extra), len(out)))
    return out


def pack(tok_path, exp, slots, out_path):
    z = zipfile.ZipFile(tok_path)
    parts = []
    media_set = set(slots)
    for name in z.namelist():
        if name.endswith("/") or name in media_set:
            continue
        parts.append((name, z.read(name)))
    z.close()

    def header_with(base):
        lines = []
        off = base
        for name, data in parts:
            lines.append("P %s %010d %010d" % (name, off, len(data)))
            off += len(data)
        h = "SIGPKG1\nF %d\n" % len(parts) + "\n".join(lines) + "\nM %d\n" % len(slots)
        h += "".join("S %d %s\n" % (i + 1, n) for i, n in enumerate(slots))
        h += "END\n"
        return h

    base = len(header_with(0).encode("ascii"))   # 头部长度固定：偏移/长度都补零到 10 位
    header = header_with(base)
    assert len(header.encode("ascii")) == base
    blob = b"".join(d for _, d in parts)
    with open(out_path, "wb") as f:
        f.write(header.encode("ascii"))
        f.write(blob)
    return base, len(blob)


def main():
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for base, exp in sorted(EXPS.items()):
        src = os.path.join(REPORTS, base + ".docx")
        if not os.path.exists(src):
            raise SystemExit("缺少模板：" + src)
        stat, slots, tmp = transform(src)
        if (stat["p"] != stat["m"] or stat["p"] != stat["e"]
                or stat.get("tbl_rows", -1) != stat["p"]):
            raise SystemExit("%s 步骤字数不齐：%s" % (base, stat))
        if len(slots) != stat["p"] + 1:
            raise SystemExit("%s 图片数 %d 与步骤数 %d 不匹配（应为步数+1）"
                             % (base, len(slots), stat["p"]))
        out = os.path.join(OUT, exp + ".sigpkg")
        hl, bl = pack(tmp, exp, slots, out)
        total += hl + bl
        os.remove(tmp)
        print("%-4s %-12s 步骤 %d  图 %d  部件 %5.0f KB  容器 %5.0f KB"
              % (base, exp, stat["p"], len(slots), bl / 1024.0, (hl + bl) / 1024.0))
        if stat["ans"] == 0:
            print("      提示：未找到思考题答案段（可能格式不同）")
    print("合计 %.2f MB" % (total / 1048576.0))


if __name__ == "__main__":
    main()
