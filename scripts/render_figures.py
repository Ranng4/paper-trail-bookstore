#!/usr/bin/env python
"""把 docs/figures/src/*.mmd 渲染为 docs/figures/*.png。

用 merman-cli，必须带 `--font-system on`。

原因：merman 默认走「确定性近似测量」，不加载真实字体来算文字宽度，
布局宽度与光栅化时的真实字体宽度对不上，ER 图标签会被 foreignObject
裁掉（表现为每个标签两端各缺一个字符）。加上 `--font-system on` 后，
布局宽度与 Chromium 的 canvas 度量完全一致（ACCOUNTS 77.1 / ORDERS 56.1
等，逐项差 0.0），标签不再被裁。

用法：
    uv run --with pillow python scripts/render_figures.py
    uv run --with pillow python scripts/render_figures.py er-account-order
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "docs", "figures", "src")
OUT = os.path.join(ROOT, "docs", "figures")
CONFIG = os.path.join(SRC, "merman-config.json")
SCALE = "2"


def render(name: str) -> str:
    mmd = os.path.join(SRC, f"{name}.mmd")
    tmpdir = tempfile.mkdtemp(prefix="ptb-fig-")
    raw = os.path.join(tmpdir, f"{name}.png")
    try:
        subprocess.run(
            ["merman-cli", "render", mmd, "-o", raw, "-f", "png",
             "-q", "--scale", SCALE, "--font-system", "on", "-c", CONFIG],
            check=True, capture_output=True, text=True)
    except subprocess.CalledProcessError as e:
        print(f"render failed: {name}\n{e.stderr}", file=sys.stderr)
        raise

    # merman 输出带 alpha，转白底 RGB，避免 Word 里显示为黑底
    from PIL import Image
    im = Image.open(raw)
    if im.mode in ("RGBA", "LA", "P"):
        im = im.convert("RGBA")
        bg = Image.new("RGB", im.size, "white")
        bg.paste(im, mask=im.split()[-1])
        im = bg
    else:
        im = im.convert("RGB")
    dst = os.path.join(OUT, f"{name}.png")
    im.save(dst, optimize=True)
    shutil.rmtree(tmpdir, ignore_errors=True)
    return dst


def main() -> int:
    if not shutil.which("merman-cli"):
        print("merman-cli not found in PATH", file=sys.stderr)
        return 2
    if not os.path.exists(CONFIG):
        print(f"missing config: {CONFIG}", file=sys.stderr)
        return 2

    names = sys.argv[1:] or sorted(
        f[:-4] for f in os.listdir(SRC) if f.endswith(".mmd"))
    for n in names:
        dst = render(n)
        print(f"{n:24s} -> {os.path.relpath(dst, ROOT)} "
              f"{os.path.getsize(dst)//1024}KB")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
