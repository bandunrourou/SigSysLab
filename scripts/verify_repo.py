#!/usr/bin/env python3
"""SigSysLab 仓库一致性校验（本地与 CI 共用，仅依赖 Python 标准库）。

校验三件事：
1. src/web_assets.cj 内嵌的 index.html / style.css / app.js 与 web/ 源文件内容一致
   （比较前把 CRLF 统一成 LF，避免不同平台检出时的换行差异被误判为内容差异）；
2. reports/ 下 9 份 docx 均为完整 OOXML 包，且内嵌媒体数量不少于预期截图数；
3. dist/ 发布包含主程序、两个仓颉运行时 DLL、9 份 templates/*.sigpkg 报告模板与纯 ASCII + CRLF 的 启动.bat。

用法：python scripts/verify_repo.py [仓库根目录]
退出码 0 表示全部通过，1 表示存在失败项。
"""

from __future__ import annotations

import base64
import hashlib
import re
import subprocess
import sys
import zipfile
from pathlib import Path

ASSETS = [
    ("ASSET_INDEX_HTML", "web/index.html"),
    ("ASSET_STYLE_CSS", "web/style.css"),
    ("ASSET_APP_JS", "web/app.js"),
]

# 每份报告至少应内嵌的截图文件数（总览 1 张 + 引导步骤数：6/5/6/5/6/6/5/7/8）
EXPECTED_IMAGES = {
    "实验一.docx": 7,
    "实验二.docx": 6,
    "实验三.docx": 7,
    "实验四.docx": 6,
    "实验五.docx": 7,
    "实验六.docx": 7,
    "实验七.docx": 6,
    "实验八.docx": 8,
    "实验九.docx": 9,
}

DIST_DLLS = ["libcangjie-runtime.dll", "libboundscheck.dll"]

failures: list[str] = []


def ok(msg: str) -> None:
    print(f"[ OK ] {msg}")


def fail(msg: str) -> None:
    failures.append(msg)
    print(f"[FAIL] {msg}")


def to_lf(data: bytes) -> bytes:
    """把 CRLF 统一成 LF：仓库在 Windows/Linux 间检出时换行会不同，但内容相同。"""
    return data.replace(b"\r\n", b"\n")


def check_embedded_assets(root: Path) -> None:
    """web_assets.cj 里的 Base64 常量必须与 web/ 源文件内容一致（忽略换行风格）。"""
    src_path = root / "src" / "web_assets.cj"
    if not src_path.exists():
        fail(f"缺少 {src_path}")
        return
    src = src_path.read_text(encoding="utf-8")
    blocks = re.split(r"(?=public let ASSET_|public func )", src)
    for const_name, rel in ASSETS:
        matched = [b for b in blocks if b.startswith(f"public let {const_name}")]
        if not matched:
            fail(f"web_assets.cj 中找不到常量 {const_name}")
            continue
        block = matched[0]
        cut = block.find("\n\n")
        if cut != -1:
            block = block[:cut]
        chunks = re.findall(r'"([A-Za-z0-9+/=]+)"', block)
        try:
            embedded = base64.b64decode("".join(chunks), validate=True)
        except Exception as exc:  # noqa: BLE001
            fail(f"{const_name} Base64 解码失败：{exc}")
            continue
        local_path = root / rel
        if not local_path.exists():
            fail(f"缺少 {rel}")
            continue
        local = local_path.read_bytes()
        if to_lf(embedded) == to_lf(local):
            note = "" if embedded == local else "（换行已按 LF 归一后比较）"
            ok(f"{rel} 与内嵌常量一致（{len(local)} 字节，sha256 {hashlib.sha256(local).hexdigest()[:12]}）{note}")
        else:
            fail(f"{rel} 与内嵌常量不一致（内嵌 {len(embedded)} 字节 / 源文件 {len(local)} 字节）")


def check_reports(root: Path) -> None:
    """9 份 docx 必须存在、为完整 OOXML 包，且内嵌截图数量达到预期。"""
    reports_dir = root / "reports"
    for name, min_images in EXPECTED_IMAGES.items():
        path = reports_dir / name
        if not path.exists():
            fail(f"缺少 reports/{name}")
            continue
        try:
            with zipfile.ZipFile(path) as zf:
                bad = zf.testzip()
                media = [n for n in zf.namelist() if n.startswith("word/media/") and not n.endswith("/")]
        except zipfile.BadZipFile as exc:
            fail(f"reports/{name} 不是合法 docx：{exc}")
            continue
        if bad is not None:
            fail(f"reports/{name} 内条目损坏：{bad}")
        elif len(media) < min_images:
            fail(f"reports/{name} 内嵌截图仅 {len(media)} 张，少于预期 {min_images} 张")
        else:
            ok(f"reports/{name} 完整，内嵌截图 {len(media)} 张")


def check_dist(root: Path) -> None:
    """发布包必须包含主程序、两个 DLL 与纯 ASCII + CRLF 的启动脚本。"""
    dist_root = root / "dist"
    # 可选变体包 dist/SigSysLab-<版本>-win64-titlebar/ 与标准包同源，单独校验，不计入主程序
    variant_dirs = [p for p in dist_root.glob("*titlebar*") if p.is_dir()] if dist_root.exists() else []
    exes = [p for p in dist_root.rglob("*.exe") if "titlebar" not in str(p.parent)] if dist_root.exists() else []
    if len(exes) != 1:
        fail(f"dist/ 下应恰有 1 个主程序 exe，实际 {len(exes)} 个")
    else:
        exe = exes[0]
        ok(f"主程序 {exe.name}（{exe.stat().st_size} 字节，sha256 {hashlib.sha256(exe.read_bytes()).hexdigest()[:12]}）")
        for dll in DIST_DLLS:
            if (exe.parent / dll).exists():
                ok(f"运行时 {dll} 就位")
            else:
                fail(f"缺少 {exe.parent / dll}")
        bat = exe.parent / "启动.bat"
        if not bat.exists():
            fail(f"缺少启动脚本 {bat}")
            return
        raw = bat.read_bytes()
        if raw.startswith(b"\xef\xbb\xbf"):
            fail("启动.bat 不能带 UTF-8 BOM")
        try:
            text = raw.decode("ascii")
        except UnicodeDecodeError:
            fail("启动.bat 必须为纯 ASCII（避免 cmd 代码页乱码）")
            return
        if "\r\n" not in text or text.replace("\r\n", "").find("\n") != -1:
            fail("启动.bat 必须使用 CRLF 换行")
        else:
            ok(f"启动.bat 纯 ASCII + CRLF（{len(raw)} 字节）")

        # 教师看板.bat 随包分发：一键进教师面板，同样必须纯 ASCII
        tb = exe.parent / "教师看板.bat"
        if not tb.exists():
            fail(f"缺少教师看板脚本 {tb}")
        else:
            traw = tb.read_bytes()
            try:
                ttext = traw.decode("ascii")
            except UnicodeDecodeError:
                fail("教师看板.bat 必须为纯 ASCII")
            else:
                if "\r\n" not in ttext or ttext.replace("\r\n", "").find("\n") != -1:
                    fail("教师看板.bat 必须使用 CRLF 换行")
                elif "page=teacher" not in ttext:
                    fail("教师看板.bat 未指向教师看板")
                else:
                    ok(f"教师看板.bat 纯 ASCII + CRLF（{len(traw)} 字节）")

        # M2-3：报告模板随包分发，缺了 /report 直接 404，且必须是 9 份
        tdir = exe.parent / "templates"
        pkgs = sorted(tdir.glob("*.sigpkg")) if tdir.exists() else []
        if len(pkgs) != len(EXPECTED_IMAGES):
            fail(f"templates/ 应有 {len(EXPECTED_IMAGES)} 份 .sigpkg 模板，实际 {len(pkgs)} 份")
        else:
            total = sum(p.stat().st_size for p in pkgs)
            ok(f"报告模板 templates/*.sigpkg 就位（{len(pkgs)} 份，{total} 字节）")

    # 标题栏变体：启动脚本同样纯 ASCII + CRLF，且默认窗口模式注入为 window
    for vdir in variant_dirs:
        vbat = vdir / "启动.bat"
        if not vbat.exists():
            fail(f"变体包缺少启动脚本 {vbat}")
            continue
        vraw = vbat.read_bytes()
        if vraw.startswith(b"\xef\xbb\xbf"):
            fail(f"{vdir.name}/启动.bat 不能带 UTF-8 BOM")
            continue
        try:
            vtext = vraw.decode("ascii")
        except UnicodeDecodeError:
            fail(f"{vdir.name}/启动.bat 必须为纯 ASCII")
            continue
        if 'set "MODE=window"' not in vtext:
            fail(f"{vdir.name}/启动.bat 默认模式应为 window（带标题栏）")
        elif "@VERSION@" in vtext or "@DEFAULT_MODE@" in vtext:
            fail(f"{vdir.name}/启动.bat 仍有未替换的占位符")
        else:
            ok(f"变体包 {vdir.name} 默认带标题栏窗口（启动.bat {len(vraw)} 字节）")



def check_selftest_kpi(root: Path) -> None:
    """总览页「内核自检项」的数字必须等于发布包 selftest 实际通过项数。"""
    index_html = root / "web" / "index.html"
    match = re.search(r"<b>(\d+)</b><span>内核自检项</span>", index_html.read_text(encoding="utf-8", errors="ignore"))
    if not match:
        fail("web/index.html 找不到「内核自检项」数字")
        return
    claimed = int(match.group(1))
    exes = sorted((root / "dist").rglob("*.exe")) if (root / "dist").exists() else []
    if not exes:
        fail("dist/ 下没有可运行的主程序，无法核对自检项数")
        return
    try:
        proc = subprocess.run(
            [str(exes[0]), "selftest"], cwd=str(exes[0].parent),
            capture_output=True, timeout=180,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        fail(f"无法运行 selftest 核对自检项数：{exc}")
        return
    passed = proc.stdout.count(b"[PASS]")
    if passed == 0:
        fail("selftest 未输出 [PASS] 行，无法核对自检项数")
    elif passed != claimed:
        fail(f"总览页写「{claimed} 项」内核自检，实际 selftest 通过 {passed} 项")
    else:
        ok(f"总览页自检项数与 selftest 一致（{passed} 项）")


def check_license(root: Path) -> None:
    lic = root / "LICENSE"
    if lic.exists() and "MIT License" in lic.read_text(encoding="utf-8", errors="ignore"):
        ok("LICENSE（MIT）就位")
    else:
        fail("缺少 MIT LICENSE")


def main() -> int:
    root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
    print(f"仓库根目录：{root}")
    check_embedded_assets(root)
    check_reports(root)
    check_dist(root)
    check_selftest_kpi(root)
    check_license(root)
    print()
    if failures:
        print(f"校验失败 {len(failures)} 项：")
        for item in failures:
            print(f"  - {item}")
        return 1
    print("全部校验通过")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
