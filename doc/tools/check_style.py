#!/usr/bin/env python3
"""按 code_design.md 检查 snowball-fight 工程的代码风格。

用法：
    python doc/tools/check_style.py                # 检查全部
    python doc/tools/check_style.py --quiet        # 只报告有问题的文件

检查项（与 code_design.md 对应）：
    §1.1  UTF-8 无 BOM / 无 CRLF
    §1.4  行宽 <= 100
    §1.9  注释符号后有一个空格
    §2.1  函数/变量 camelCase；私有成员不带 `_`；引擎回调例外
    §3.1  不使用 `:=` 推断
    §6.3  .tscn / .tres 里没有 `#` 注释
    §6.7  脚本里没有硬编码键码（physical_keycode / KEY_*），一律走 InputMap 动作
"""
import io
import os
import re
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PROJECT = os.path.join(ROOT, "snowball-fight")

ENGINE_CALLBACKS = {
    "_init", "_ready", "_enter_tree", "_exit_tree", "_process", "_physics_process",
    "_input", "_unhandled_input", "_gui_input", "_draw", "_notification",
}
# 声明里允许的 snake_case：class_name 之后的 extends / preload 路径等不算声明
DECL_RE = re.compile(r"^(?:@export(?:\([^)]*\))?\s+)?(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)")
FUNC_RE = re.compile(r"^(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)")
SNAKE_RE = re.compile(r"^[a-z][a-z0-9]*(?:_[a-z0-9]+)+$")
# §6.7 按键必须走 InputMap 动作，脚本里不许出现物理键码
KEY_RE = re.compile(r"\bphysical_keycode\b|\bKEY_[A-Z0-9_]+\b")

problems = []


def report(path, line, msg):
    rel = os.path.relpath(path, ROOT).replace("\\", "/")
    problems.append("%s:%d  %s" % (rel, line, msg))


def check_text(path):
    """返回按行切好的文本；顺带检查 BOM / CRLF。"""
    raw = open(path, "rb").read()
    if raw.startswith(b"\xef\xbb\xbf"):
        report(path, 1, "文件带 UTF-8 BOM")
        raw = raw[3:]
    if b"\r\n" in raw:
        report(path, 1, "使用 CRLF 换行，应改 LF")
    return raw.decode("utf-8", "replace").splitlines()


def check_script(path):
    lines = check_text(path)
    for index, line in enumerate(lines, 1):
        stripped = line.strip()

        if len(line) > 100:
            report(path, index, "行宽 %d > 100" % len(line))
        if line.startswith(" ") and stripped:
            report(path, index, "用空格缩进，应为 Tab")
        if ":=" in line:
            report(path, index, "使用了 `:=` 推断（§3.1 要求显式类型）")
        if KEY_RE.search(line) and not stripped.startswith("#"):
            report(path, index, "硬编码按键，应改用 InputMap 动作（§6.7）")

        if stripped.startswith("#") and not stripped.startswith("##"):
            body = stripped[1:]
            if body and not body.startswith(" ") and not body.startswith("["):
                report(path, index, "注释 # 后缺少空格")

        match = DECL_RE.match(line.strip())
        if match:
            name = match.group(1)
            if name.startswith("_") and name not in ENGINE_CALLBACKS:
                report(path, index, "私有成员带 `_` 前缀：%s" % name)
            if SNAKE_RE.match(name):
                report(path, index, "变量用 snake_case：%s" % name)

        match = FUNC_RE.match(line.strip())
        if match:
            name = match.group(1)
            if name.startswith("_") and name not in ENGINE_CALLBACKS:
                report(path, index, "私有函数带 `_` 前缀：%s" % name)
            if SNAKE_RE.match(name):
                report(path, index, "函数用 snake_case：%s" % name)


def check_resource(path):
    lines = check_text(path)
    for index, line in enumerate(lines, 1):
        if line.lstrip().startswith("#"):
            report(path, index, "资源文件里写了 # 注释（会 Parse Error）")


def main():
    quiet = "--quiet" in sys.argv
    scripts = 0
    resources = 0
    for base, _dirs, files in os.walk(PROJECT):
        # 只跳过导入缓存；assets/ 里的 .tres（SpriteFrames）也要检查，
        # 图片/音频按扩展名自然跳过
        if ".godot" in base:
            continue
        for name in files:
            path = os.path.join(base, name)
            if name.endswith(".gd"):
                check_script(path)
                scripts += 1
            elif name.endswith((".tscn", ".tres")):
                check_resource(path)
                resources += 1

    if problems:
        for entry in problems:
            print(entry)
        print()
    print("checked %d scripts + %d resources, %d problem(s)" % (scripts, resources, len(problems)))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
