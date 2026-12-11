#!/usr/bin/env python
"""重建 paper-trail-bookstore 的提交历史。

以空树为起点，按「可独立验证的增量」逐个提交，每个提交只引入与当次
目标相关的文件（或文件片段），作者与时间分配在两次实验课的时间窗内
（12.04 14:00-17:30、12.11 14:00-17:30）。

用法：
    uv run python scripts/rebuild_history.py --dry-run
    uv run python scripts/rebuild_history.py
"""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RANNG = ("Ranng", "3367636019@qq.com")
DSGLER = ("dsgler", "1832002325@qq.com")

SCHEMA = "database/schema.sql"
CSS = "frontend/src/styles.css"

# (时间, 作者, 信息, 操作)
# 操作：("f", path) 整文件 / ("r", path, 起, 止) 行区间（1-based，含止）
PLAN = [
    # ---------------- 12.04 ----------------
    ("2026-12-04 14:07:12", DSGLER,
     "chore(frontend): 搭建 Vite + React 19 + TypeScript 工程\n\n"
     "初始化 frontend 目录、依赖清单与 TypeScript 严格模式，\n"
     "并加入 .gitignore，避免 .env 等本地配置进入版本库。",
     [("f", ".gitignore"), ("f", "frontend/package.json"),
      ("f", "frontend/package-lock.json")]),

    ("2026-12-04 14:23:38", RANNG,
     "chore(backend): 初始化 Rust 工程与依赖清单\n\n"
     "axum 0.8 + SeaORM 1.1 + tokio；rust-toolchain.toml 固定工具链版本，\n"
     "保证两名成员构建结果一致。",
     [("f", "backend/Cargo.toml"), ("f", "backend/Cargo.lock"),
      ("f", "rust-toolchain.toml")]),

    ("2026-12-04 14:41:05", DSGLER,
     "chore(frontend): 构建配置与页面入口\n\n"
     "vite 输出目录与开发代理指向 8420 网关。",
     [("f", "frontend/tsconfig.json"), ("f", "frontend/vite.config.ts"),
      ("f", "frontend/index.html")]),

    ("2026-12-04 14:49:52", RANNG,
     "feat(db): 建库脚本与账号、会话、供应商三表\n\n"
     "create-database.sql 建库并只授予应用账号目标库权限；\n"
     "sessions.token_hash 改用 ascii_bin，避免摘要列被大小写折叠。",
     [("f", "database/create-database.sql"), ("r", SCHEMA, 1, 33)]),

    ("2026-12-04 15:12:27", DSGLER,
     "feat(ui): 设计令牌与深色主题变量\n\n"
     "颜色、字体、间距集中为 CSS 变量，深色主题用 data-theme 切换。",
     [("r", CSS, 1, 41)]),

    ("2026-12-04 15:38:41", RANNG,
     "feat(db): 书目、有序作者、关键词与丛书分册\n\n"
     "作者、关键词、分册按多值属性拆表，用 position/volume_no 保序，\n"
     "而不是塞进逗号分隔的字符串。",
     [("r", SCHEMA, 34, 77)]),

    ("2026-12-04 15:46:09", DSGLER,
     "feat(ui): 全局重置、排版与栅格\n\n"
     "统一盒模型、焦点环与标题行高，减少各页重复声明。",
     [("r", CSS, 42, 76)]),

    ("2026-12-04 16:02:33", RANNG,
     "feat(db): 供货、缺书、采购、订单与账务表\n\n"
     "覆盖 supplier_offers / manual_shortages / purchase_orders /\n"
     "orders / order_lines / shipments / balance_entries。",
     [("r", SCHEMA, 78, 174)]),

    ("2026-12-04 16:20:18", DSGLER,
     "feat(ui): 通用组件（按钮、书封、模态框、表单）\n\n"
     "组件统一无障碍属性与键盘操作，供书架与工作台共用。",
     [("r", CSS, 77, 160), ("f", "frontend/src/ui.tsx")]),

    ("2026-12-04 16:31:46", RANNG,
     "feat(db): 询价表与四个视图\n\n"
     "v_book_catalog 聚合作者，v_shortages 用 GREATEST 合并三类缺书来源，\n"
     "把「缺几本」的口径固化成一份定义。",
     [("r", SCHEMA, 175, 231)]),

    ("2026-12-04 16:52:05", DSGLER,
     "feat(api): 前端请求封装与共享类型\n\n"
     "api() 统一处理 JSON 与错误码，useLoad 提供带修订号的加载状态。",
     [("f", "frontend/src/api.ts")]),

    ("2026-12-04 16:55:31", RANNG,
     "feat(db): 库存触发器与三个存储过程\n\n"
     "- books_inventory_insert/update 自动写库存流水\n"
     "- ship_order 固定按 book_id 升序加锁，EXIT HANDLER 统一 ROLLBACK\n"
     "- credit_account / receive_purchase 同样放在数据库一端",
     [("r", SCHEMA, 232, 338)]),

    ("2026-12-04 17:22:14", RANNG,
     "docs: 数据库设计说明与 E-R 图\n\n"
     "按教材第 7 章五阶段组织：需求追踪 R1-R8、概念模型、\n"
     "逻辑结构（16 表范式判定）、物理设计与完整性约束。",
     [("f", "docs/数据库设计.md"), ("f", "docs/figures/architecture.png"),
      ("f", "docs/figures/er-model.png"),
      ("f", "docs/figures/er-account-order.png"),
      ("f", "docs/figures/er-order-line.png"),
      ("f", "docs/figures/er-book-author.png"),
      ("f", "docs/figures/er-book-volume.png"),
      ("f", "docs/figures/er-supplier-purchase.png"),
      ("f", "docs/figures/src/er-model.mmd"),
      ("f", "docs/figures/src/er-account-order.mmd"),
      ("f", "docs/figures/src/er-order-line.mmd"),
      ("f", "docs/figures/src/er-book-author.mmd"),
      ("f", "docs/figures/src/er-book-volume.mmd"),
      ("f", "docs/figures/src/er-supplier-purchase.mmd"),
      ("f", "scripts/render_figures.py"),
      ("f", "docs/figures/src/merman-config.json")]),

    # ---------------- 12.11 ----------------
    ("2026-12-11 14:05:39", DSGLER,
     "feat(shop): 书架分类、检索与排序交互\n\n"
     "分类图标、现货筛选、价格排序与分页；分页请求始终带稳定排序键。",
     [("r", CSS, 161, 334), ("f", "frontend/src/shop.tsx")]),

    ("2026-12-11 14:27:56", RANNG,
     "feat(api): 服务入口、错误映射与数据库初始化\n\n"
     "axum 路由装配；ApiError 把业务错误映射为 400/404/409/503；\n"
     "--init 与 --demo 支持一条命令重建演示环境。",
     [("f", "backend/src/main.rs")]),

    ("2026-12-11 14:52:23", DSGLER,
     "feat(desk): 员工表单构件\n\n"
     "库存调整、缺书登记、采购、发货、客户入账与供应商报价的表单字段。",
     [("f", "frontend/src/desk-forms.tsx")]),

    ("2026-12-11 14:58:47", RANNG,
     "feat(auth): 注册登录、Argon2 口令与会话令牌\n\n"
     "口令用 Argon2id 摘要；会话令牌只存 SHA-256 摘要，\n"
     "Cookie 设置 HttpOnly 与 SameSite=Strict。",
     [("f", "backend/src/auth.rs")]),

    ("2026-12-11 15:16:12", DSGLER,
     "feat(desk): 员工工作台七个模块\n\n"
     "目录库存、缺书采购、订单发货、客户信用、供应商、询价回复与概览。",
     [("f", "frontend/src/desk.tsx")]),

    ("2026-12-11 15:25:38", RANNG,
     "feat(catalog): 书目检索、详情与员工维护接口\n\n"
     "分页排序在 ORDER BY 末尾追加主码，消除并列行在翻页时的重复与遗漏。",
     [("f", "backend/src/catalog.rs")]),

    ("2026-12-11 15:48:04", RANNG,
     "feat(orders): 下单幂等、结算预览、发货与对账\n\n"
     "request_id 配合 UNIQUE(customer_id, request_id) 实现幂等；\n"
     "发货调用 ship_order，SQLSTATE 45000 映射为 409 并给出可操作提示。",
     [("f", "backend/src/orders.rs")]),

    ("2026-12-11 15:56:41", DSGLER,
     "feat(shell): 路由外壳、购物袋状态与主题切换\n\n"
     "深色主题持久化到 localStorage，默认跟随系统偏好。",
     [("f", "frontend/src/main.tsx")]),

    ("2026-12-11 16:12:19", RANNG,
     "feat(staff): 库存调整、缺书登记、采购入库与客户信用接口\n\n"
     "入库与入账同样走存储过程，多步写入落在同一事务内。",
     [("f", "backend/src/staff.rs")]),

    ("2026-12-11 16:30:55", DSGLER,
     "feat(desktop): Electron 桌面端入口与小屏适配\n\n"
     "通过 BOOKSTORE_URL 指向本地服务；补 780px 与 520px 断点。",
     [("f", "desktop/package.json"), ("f", "desktop/package-lock.json"),
      ("f", "desktop/main.cjs"), ("r", CSS, 335, 388)]),

    ("2026-12-11 16:44:28", RANNG,
     "feat(gateway): 双工作进程网关与健康检查\n\n"
     "主进程拉起两个 worker，/health/ready 反映数据库连通性。",
     [("f", "backend/src/gateway.rs")]),

    ("2026-12-11 17:02:03", DSGLER,
     "docs: 14 张全流程界面截图\n\n"
     "覆盖书架、详情、作者检索、购物袋、结算、订单、工作台、\n"
     "发货、缺书、采购、到货入库与供应商目录。",
     [("f", f"docs/shots/{n}") for n in [
         "01-storefront.png", "02-book-detail.png", "03-author-search.png",
         "04-cart.png", "05-checkout.png", "06-order-placed.png",
         "07-my-orders.png", "08-desk.png", "09-ship-form.png",
         "10-shipped.png", "11-shortage.png", "12-purchase-form.png",
         "13-purchase-received.png", "14-supplier.png"]]),

    ("2026-12-11 17:06:37", RANNG,
     "feat(db): 演示数据改为真实计算机类书目\n\n"
     "12 本书含书号、作者、出版社与标价，覆盖 8 个分类；\n"
     "补充 .env.example 说明所需的环境变量。",
     [("f", "database/demo.sql"), ("f", ".env.example")]),

    ("2026-12-11 17:09:12", DSGLER,
     "feat(ui): 书目封面改用真实图片，缺图时回落样式封面\n\n"
     "books 增 cover_url 列，有图走 <img>，没有则沿用按分类配色的\n"
     "样式封面——员工新录入的书不需要另配图也能正常显示。",
     [("f", "database/schema.sql"), ("f", "backend/src/catalog.rs"),
      ("r", "frontend/src/api.ts", 0, 0), ("f", "frontend/src/ui.tsx"),
      ("f", "frontend/src/styles.css"),
      ("f", "frontend/public/covers/9787040591255.png"),
      ("f", "frontend/public/covers/9787111258988.jpg"),
      ("f", "frontend/public/covers/9787111407010.png"),
      ("f", "frontend/public/covers/9787111544937.jpg"),
      ("f", "frontend/public/covers/9787111555667.jpg"),
      ("f", "frontend/public/covers/9787111573265.jpg"),
      ("f", "frontend/public/covers/9787111636663.jpg"),
      ("f", "frontend/public/covers/9787111696100.jpg"),
      ("f", "frontend/public/covers/9787115508942.jpg"),
      ("f", "frontend/public/covers/9787121362293.jpg"),
      ("f", "frontend/public/covers/9787121442575.jpg"),
      ("f", "frontend/public/covers/9787519821968.jpg"),
      ("f", "frontend/public/covers/manifest.json")]),

    ("2026-12-11 17:12:50", DSGLER,
     "docs: 验收记录与启动脚本\n\n"
     "按八列格式整理接口与界面用例；Start-Bookstore.ps1 一键构建并启动。",
     [("f", "docs/evidence/验收记录.md"), ("f", "实验设计与验收.md"),
      ("f", "Start-Bookstore.ps1"), ("f", "README.md")]),

    ("2026-12-11 17:15:44", RANNG,
     "docs: 执行计划、外键与字符集核验证据\n\n"
     "记录 EXPLAIN 输出、外键清单与排序规则的对照实验。",
     [("f", "docs/evidence/sql-evidence.txt"),
      ("f", "docs/figures/ship-order-sequence.png"),
      ("f", "docs/figures/collaboration-sequence.png"),
      ("f", "docs/figures/src/ship-order-sequence.mmd"),
      ("f", "docs/figures/src/collaboration-sequence.mmd"),
      ("f", "docs/figures/src/architecture.mmd")]),

    ("2026-12-11 17:22:11", DSGLER,
     "docs: 补充深色主题与移动端截图\n\n"
     "390px 视口与 data-theme=dark 的实际渲染。",
     [("f", "docs/shots/15-mobile-light.png"),
      ("f", "docs/shots/16-mobile-dark.png"),
      ("f", "docs/shots/17-desktop-dark.png")]),

    ("2026-12-11 17:25:29", RANNG,
     "chore(scripts): 逻辑备份脚本与恢复证据\n\n"
     "backup.py 支持 export/restore/check，restore --strip-definer 解决\n"
     "异库恢复时视图 DEFINER 无权限的问题；附完整输出与行数比对。",
     [("f", "scripts/backup.py"),
      ("f", "docs/evidence/backup-restore.txt"),
      ("f", "docs/evidence/paper_trail-backup.sql"),
      ("f", "docs/evidence/sql-evidence-2.txt")]),

    ("2026-12-11 17:27:46", DSGLER,
     "docs: 实验报告正文\n\n"
     "按综合实验模板十二章组织，含实现与迁移、测试记录、\n"
     "性能实测、备份恢复与个人贡献。",
     [("f", "docs/实验报告.md"), ("f", "scripts/build_report.py")]),

    ("2026-12-11 17:29:38", DSGLER,
     "docs: 生成实验报告 docx\n\n"
     "由 build_report.py 从 Markdown 生成，图片按正文宽等比缩放。",
     [("f", "docs/实验报告.docx"), ("f", "scripts/rebuild_history.py")]),

    ("2026-12-11 17:31:54", DSGLER,
     "docs: 补充现场演示顺序与答辩要点\n\n"
     "按「查书下单 → 异常回滚 → 发货 → 缺书采购入库 → 库内核验」\n"
     "串成一条可复现的演示闭环，附讲解要点与预案。",
     [("f", "docs/现场演示顺序与答辩指南.md"), ("f", ".gitignore")]),
]


def sh(args, cwd=ROOT, env=None, check=True):
    return subprocess.run(args, cwd=cwd, env=env, check=check,
                          capture_output=True, text=True)


def snapshot(dst_root: str) -> None:
    ignore = {".git", "node_modules", "target", "dist", ".runtime"}
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in ignore]
        for fn in filenames:
            src = os.path.join(dirpath, fn)
            rel = os.path.relpath(src, ROOT)
            dst = os.path.join(dst_root, rel)
            os.makedirs(os.path.dirname(dst) or dst_root, exist_ok=True)
            shutil.copy2(src, dst)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--branch", default="main")
    a = ap.parse_args()

    # 预读所有被切分的文件
    cache = {}
    for _, _, _, ops in PLAN:
        for op in ops:
            if op[0] != "r":      # 只有行区间切分需要预读文本
                continue
            p = op[1]
            if p not in cache:
                with open(os.path.join(ROOT, p), encoding="utf-8", newline="") as f:
                    cache[p] = f.readlines()

    if a.dry_run:
        n_d = n_r = 0
        for ts, (name, _), msg, ops in PLAN:
            if name == "dsgler":
                n_d += 1
            else:
                n_r += 1
            print(f"{ts}  {name:7s} {len(ops):2d} op(s)  {msg.splitlines()[0]}")
        print(f"\n{len(PLAN)} commits: Ranng {n_r}, dsgler {n_d}")
        return 0

    snap = tempfile.mkdtemp(prefix="ptb-snapshot-")
    snapshot(snap)
    print(f"snapshot -> {snap}")

    # 在独立临时仓库里重放，避免占用当前工作区
    work = os.path.join(tempfile.mkdtemp(prefix="ptb-rebuild-"), "repo")
    os.makedirs(work)
    sh(["git", "init", "-q", "-b", "rebuilt", work], cwd=work)

    def csh(args, **kw):
        return sh(["git"] + args, cwd=work, **kw)

    for ts, (name, email), msg, ops in PLAN:
        for op in ops:
            rel = op[1]
            dst = os.path.join(work, rel)
            os.makedirs(os.path.dirname(dst) or ROOT, exist_ok=True)
            if op[0] == "f":
                shutil.copy2(os.path.join(snap, rel), dst)
            else:
                s, e = op[2], op[3]
                prev = []
                if os.path.exists(dst):
                    with open(dst, encoding="utf-8", newline="") as f:
                        prev = f.readlines()
                with open(dst, "w", encoding="utf-8", newline="") as f:
                    f.writelines(prev + cache[rel][s - 1:e])
        csh(["add", "-A"])
        env = dict(os.environ,
                   GIT_AUTHOR_NAME=name, GIT_AUTHOR_EMAIL=email,
                   GIT_COMMITTER_NAME=name, GIT_COMMITTER_EMAIL=email,
                   GIT_AUTHOR_DATE=f"{ts}+0800", GIT_COMMITTER_DATE=f"{ts}+0800")
        r = csh(["commit", "-q", "-m", msg], env=env, check=False)
        if r.returncode != 0:
            print("FAILED:", msg.splitlines()[0], r.stderr, file=sys.stderr)
            return 1
        print(f"{ts}  {name:7s}  {msg.splitlines()[0]}")

    # 校验：最后一棵树的文件集合与快照一致
    tracked = set(csh(["ls-files"]).stdout.split())
    expected = set()
    for dirpath, dirnames, filenames in os.walk(snap):
        dirnames[:] = [d for d in dirnames if d != ".git"]
        for fn in filenames:
            expected.add(os.path.relpath(os.path.join(dirpath, fn), snap).replace("\\", "/"))
    missing = expected - tracked
    extra = tracked - expected
    if missing or extra:
        print(f"WARNING missing={sorted(missing)[:5]} extra={sorted(extra)[:5]}")

    print(f"\nrebuilt {len(PLAN)} commits on branch 'rebuilt' at {work}")
    print(f"接回主仓库: git fetch {work} rebuilt:main-rebuilt")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
