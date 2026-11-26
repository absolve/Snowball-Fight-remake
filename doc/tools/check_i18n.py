#!/usr/bin/env python3
"""检查代码里用到的 tr() key 是否都在 i18n/strings.csv 里。

漏 key 不会报错——游戏里只会把 key 本身（`MSG_CLEAR` 这种大写串）显示出来，
所以必须在提交前扫一遍。

用法：
    python doc/tools/check_i18n.py

退出码 0 = 全部有翻译；1 = 有缺 key。
"""
import glob
import io
import os
import re
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PROJECT = os.path.join(ROOT, "snowball-fight")
CSV_PATH = os.path.join(PROJECT, "i18n", "strings.csv")

# tr("KEY")；跳过带 % 的动态 key（ITEM_%d、SCHOOL_%d 这种由代码拼出来）
TR_RE = re.compile(r'tr\("([^"%]+)"\)')


def main():
    rows = io.open(CSV_PATH, encoding="utf-8").read().splitlines()
    keys = set()
    for row in rows[1:]:
        if row.strip():
            keys.add(row.split(",")[0])

    used = set()
    for path in glob.glob(os.path.join(PROJECT, "script", "**", "*.gd"), recursive=True):
        text = io.open(path, encoding="utf-8").read()
        for match in TR_RE.finditer(text):
            used.add(match.group(1))

    missing = sorted(used - keys)
    unused = sorted(keys - used)

    print("csv keys: %d   used in code: %d" % (len(keys), len(used)))
    if missing:
        print("\n缺失的 key（代码用了、CSV 没有）：")
        for key in missing:
            print("  -", key)
    if unused:
        # 动态 key（ITEM_{id} / SCHOOL_{id}）会出现在这里，属正常
        print("\nCSV 里未被静态引用的 key（动态拼接的会是正常的）：")
        print("  " + ", ".join(unused))

    if missing:
        print("\nFAIL")
        return 1
    print("\nOK：没有缺失的 key")
    return 0


if __name__ == "__main__":
    sys.exit(main())
