#!/usr/bin/env python
"""paper_trail 逻辑备份 / 异库恢复演练。

本机 MySQL 装在 WSL2 内且未提供 mysqldump，因此用 PyMySQL 读
SHOW CREATE TABLE/VIEW/PROCEDURE/TRIGGER + SELECT * 生成等价 SQL。

用法：
  uv run --with pymysql python scripts/backup.py export  [--out FILE]
  uv run --with pymysql python scripts/backup.py restore --into DB [--in FILE] [--strip-definer]

环境变量（或用 --dsn）：BOOKSTORE_DB，默认
  mysql://paper_app:PaperTrail2026@127.0.0.1:3306/paper_trail
导出用 root（需要读例程定义），恢复默认用 root 建库。
"""
from __future__ import annotations

import argparse
import os
import re
import sys
import time
from urllib.parse import urlparse

import pymysql

DEFAULT_DSN = "mysql://paper_app:PaperTrail2026@127.0.0.1:3306/paper_trail"
ROOT_USER = os.environ.get("MYSQL_ROOT_USER", "root")
ROOT_PASS = os.environ.get("MYSQL_ROOT_PASSWORD", "Root123456")


def connect(dsn: str, user: str, password: str, database: str | None):
    u = urlparse(dsn)
    return pymysql.connect(
        host=u.hostname or "127.0.0.1",
        port=u.port or 3306,
        user=user,
        password=password,
        database=database,
        charset="utf8mb4",
        autocommit=True,
        cursorclass=pymysql.cursors.DictCursor,
    )


def q(cur, sql: str, args=None):
    cur.execute(sql, args)
    return cur.fetchall()


def first_column(cur, sql: str, args=None) -> list:
    """SHOW ... 的列名随对象名变化，统一取第一列。"""
    cur.execute(sql, args)
    return [next(iter(r.values())) for r in cur.fetchall()]


def literal(v) -> str:
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "1" if v else "0"
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, bytes):
        return "0x" + v.hex()
    if hasattr(v, "isoformat"):
        return "'" + str(v) + "'"
    s = str(v).replace("\\", "\\\\").replace("'", "\\'").replace("\n", "\\n").replace("\r", "\\r")
    return "'" + s + "'"


def export(conn) -> tuple[str, dict]:
    cur = conn.cursor()
    db = conn.db.decode() if isinstance(conn.db, bytes) else conn.db
    tables = first_column(cur, "SHOW FULL TABLES WHERE Table_type='BASE TABLE'")
    views = first_column(cur, "SHOW FULL TABLES WHERE Table_type='VIEW'")
    routines = q(cur, "SELECT ROUTINE_NAME, ROUTINE_TYPE FROM information_schema.ROUTINES "
                      "WHERE ROUTINE_SCHEMA=%s ORDER BY ROUTINE_NAME", (db,))
    triggers = q(cur, "SELECT TRIGGER_NAME FROM information_schema.TRIGGERS "
                      "WHERE TRIGGER_SCHEMA=%s ORDER BY TRIGGER_NAME", (db,))

    out = ["SET NAMES utf8mb4;", "SET FOREIGN_KEY_CHECKS=0;"]
    rows_total = 0
    for t in tables:
        ddl = q(cur, f"SHOW CREATE TABLE `{t}`")[0]["Create Table"]
        out.append(f"DROP TABLE IF EXISTS `{t}`;")
        out.append(ddl + ";")
        cols = [r["Field"] for r in q(cur, f"SHOW COLUMNS FROM `{t}`")]
        col_list = ", ".join(f"`{c}`" for c in cols)
        data = q(cur, f"SELECT {col_list} FROM `{t}`")
        rows_total += len(data)
        for row in data:
            vals = ", ".join(literal(row[c]) for c in cols)
            out.append(f"INSERT INTO `{t}` ({col_list}) VALUES ({vals});")
        out.append("")
    for v in views:
        ddl = q(cur, f"SHOW CREATE VIEW `{v}`")[0]["Create View"]
        out.append(f"DROP VIEW IF EXISTS `{v}`;")
        out.append(ddl + ";")
    for r in routines:
        ddl = q(cur, f"SHOW CREATE {r['ROUTINE_TYPE']} `{r['ROUTINE_NAME']}`")[0]["Create " + r["ROUTINE_TYPE"].capitalize()]
        out.append(f"DROP {r['ROUTINE_TYPE']} IF EXISTS `{r['ROUTINE_NAME']}`;")
        out.append("DELIMITER ;;")
        out.append(ddl + ";;")
        out.append("DELIMITER ;")
    for t in triggers:
        ddl = q(cur, f"SHOW CREATE TRIGGER `{t['TRIGGER_NAME']}`")[0]["SQL Original Statement"]
        out.append(f"DROP TRIGGER IF EXISTS `{t['TRIGGER_NAME']}`;")
        out.append("DELIMITER ;;")
        out.append(ddl + ";;")
        out.append("DELIMITER ;")
    out.append("SET FOREIGN_KEY_CHECKS=1;")

    stats = {
        "tables": len(tables), "views": len(views),
        "procedures": sum(1 for r in routines if r["ROUTINE_TYPE"] == "PROCEDURE"),
        "functions": sum(1 for r in routines if r["ROUTINE_TYPE"] == "FUNCTION"),
        "triggers": len(triggers), "rows": rows_total,
        "per_table": {t: len(q(cur, f"SELECT 1 FROM `{t}`")) for t in tables},
    }
    return "\n".join(out) + "\n", stats


def split_statements(sql: str) -> list[str]:
    """按 DELIMITER 指令切分，保留 BEGIN...END 里的分号。"""
    stmts, buf, delim = [], [], ";"
    for line in sql.splitlines():
        s = line.strip()
        if s.upper().startswith("DELIMITER "):
            rest = "".join(buf).strip()
            if rest:
                stmts.append(rest)
            buf = []
            delim = s.split(None, 1)[1]
            continue
        buf.append(line + "\n")
        if s.endswith(delim):
            chunk = "".join(buf).strip()
            if chunk:
                stmts.append(chunk)
            buf = []
    tail = "".join(buf).strip()
    if tail:
        stmts.append(tail)
    return stmts


def restore(conn, sql: str, strip_definer: bool) -> dict:
    cur = conn.cursor()
    if strip_definer:
        sql = re.sub(r"\s+DEFINER=`[^`]*`@`[^`]*`", "", sql)
        sql = re.sub(r"SQL SECURITY DEFINER", "SQL SECURITY INVOKER", sql)
    stmts = split_statements(sql)
    for st in stmts:
        cur.execute(st)
    return {"statements": len(stmts)}


def object_counts(conn) -> dict:
    cur = conn.cursor()
    db = conn.db.decode() if isinstance(conn.db, bytes) else conn.db
    return {
        "tables": len(first_column(cur, "SHOW FULL TABLES WHERE Table_type='BASE TABLE'")),
        "views": len(first_column(cur, "SHOW FULL TABLES WHERE Table_type='VIEW'")),
        "procedures": len(q(cur, "SELECT 1 FROM information_schema.ROUTINES "
                                 "WHERE ROUTINE_SCHEMA=%s AND ROUTINE_TYPE='PROCEDURE'", (db,))),
        "triggers": len(q(cur, "SELECT 1 FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA=%s", (db,))),
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("action", choices=["export", "restore", "check"])
    ap.add_argument("--dsn", default=os.environ.get("BOOKSTORE_DB", DEFAULT_DSN))
    ap.add_argument("--in", dest="infile")
    ap.add_argument("--out", dest="outfile")
    ap.add_argument("--into", dest="into")
    ap.add_argument("--strip-definer", action="store_true")
    a = ap.parse_args()

    db = (urlparse(a.dsn).path or "/paper_trail").lstrip("/")

    if a.action == "export":
        t0 = time.perf_counter()
        conn = connect(a.dsn, ROOT_USER, ROOT_PASS, db)
        try:
            conn.cursor().execute("SET SESSION information_schema_stats_expiry=0")
            sql, stats = export(conn)
        finally:
            conn.close()
        out = a.outfile or "docs/evidence/paper_trail-backup.sql"
        os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
        with open(out, "w", encoding="utf-8", newline="\n") as f:
            f.write(sql)
        dt = time.perf_counter() - t0
        print(f"[export] {dt:.3f}s  {len(sql.encode())} bytes  -> {out}")
        print(f"[export] tables={stats['tables']} views={stats['views']} "
              f"procedures={stats['procedures']} functions={stats['functions']} "
              f"triggers={stats['triggers']} rows={stats['rows']}")
        return 0

    src = a.infile or "docs/evidence/paper_trail-backup.sql"
    sql = open(src, encoding="utf-8").read()

    if a.action == "restore":
        if not a.into:
            print("restore 需要 --into <库名>", file=sys.stderr)
            return 2
        root = connect(a.dsn, ROOT_USER, ROOT_PASS, None)
        try:
            root.cursor().execute(f"DROP DATABASE IF EXISTS `{a.into}`")
            root.cursor().execute(f"CREATE DATABASE `{a.into}` "
                                  f"CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci")
        finally:
            root.close()
        t0 = time.perf_counter()
        conn = connect(a.dsn, ROOT_USER, ROOT_PASS, a.into)
        try:
            res = restore(conn, sql, a.strip_definer)
            counts = object_counts(conn)
        finally:
            conn.close()
        dt = time.perf_counter() - t0
        print(f"[restore] {dt:.3f}s  statements={res['statements']}  -> {a.into}")
        print(f"[restore] tables={counts['tables']} views={counts['views']} "
              f"procedures={counts['procedures']} triggers={counts['triggers']}")
        return 0

    # check: 逐表行数比对源库与目标库
    if not a.into:
        print("check 需要 --into <库名>", file=sys.stderr)
        return 2
    src_conn = connect(a.dsn, ROOT_USER, ROOT_PASS, db)
    dst_conn = connect(a.dsn, ROOT_USER, ROOT_PASS, a.into)
    try:
        tables = first_column(src_conn.cursor(),
                              "SHOW FULL TABLES WHERE Table_type='BASE TABLE'")
        diffs = 0
        print(f"{'table':28s} {'source':>8s} {'restored':>9s}")
        for t in sorted(tables):
            n1 = q(src_conn.cursor(), f"SELECT COUNT(*) c FROM `{t}`")[0]["c"]
            n2 = q(dst_conn.cursor(), f"SELECT COUNT(*) c FROM `{t}`")[0]["c"]
            flag = "" if n1 == n2 else "  <== MISMATCH"
            diffs += 0 if n1 == n2 else 1
            print(f"{t:28s} {n1:8d} {n2:9d}{flag}")
        print(f"table mismatches: {diffs}")
        return 0 if diffs == 0 else 1
    finally:
        src_conn.close()
        dst_conn.close()


if __name__ == "__main__":
    raise SystemExit(main())
