# -*- coding: utf-8 -*-
"""跨平台构建配置切换：apply 换成 ArkUI-X 变体，restore 还原鸿蒙原配置。

被 scripts/build-android.sh 调用。备份放在 .arkui-x/.config-backup/。
切换内容：
  1. build-profile.json5 去掉 useNormalizedOHMUrl（ArkUI-X 要求）
  2. hvigor/hvigor-config.json5 增加 hvigor-ohos-arkui-x-plugin 依赖
  3. 根/entry hvigorfile.ts 换成 ArkUI-X 插件任务
  4. EntryBackupAbility（鸿蒙备份扩展，跨平台不支持）临时移出编译范围
  5. arkui-x-config.json5 的 crossplatform 开关：安卓构建时 true，还原后 false
     （鸿蒙正常构建若读到 true 会对 EntryBackupAbility 等鸿蒙专用 API 报跨平台错误）
"""
import json
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BACKUP = os.path.join(ROOT, ".arkui-x", ".config-backup")
FILES = [
    "build-profile.json5",
    "hvigorfile.ts",
    os.path.join("entry", "hvigorfile.ts"),
    os.path.join("hvigor", "hvigor-config.json5"),
    os.path.join("entry", "src", "main", "module.json5"),
    os.path.join(".arkui-x", "arkui-x-config.json5"),
]
BACKUP_ABILITY_DIR = os.path.join("entry", "src", "main", "ets", "entrybackupability")

ROOT_HVIGORFILE = """// 跨平台构建临时配置（build-android.sh 自动写入，结束后还原）
export { AppTasksForArkUIX } from '@ohos/hvigor-ohos-arkui-x-plugin';
"""
ENTRY_HVIGORFILE = """// 跨平台构建临时配置（build-android.sh 自动写入，结束后还原）
export { HapTasks } from '@ohos/hvigor-ohos-arkui-x-plugin';
"""
PLUGIN_VERSION = "4.24.7"


def backup_path(rel):
    return os.path.join(BACKUP, rel.replace(os.sep, "_").replace("/", "_"))


def apply():
    if os.path.exists(BACKUP):
        print("已有未还原的备份（.arkui-x/.config-backup），请先执行 restore", file=sys.stderr)
        sys.exit(1)
    os.makedirs(BACKUP)
    for rel in FILES:
        src = os.path.join(ROOT, rel)
        shutil.copy2(src, backup_path(rel))

    # 1. build-profile.json5：去掉 useNormalizedOHMUrl 行及其前一行末尾逗号处理
    bp = os.path.join(ROOT, "build-profile.json5")
    text = open(bp, encoding="utf-8").read()
    text = text.replace('"useNormalizedOHMUrl": true', "")
    # 清理可能残留的行尾逗号（caseSensitiveCheck 行末逗号后跟空行再 }）
    text = re.sub(r",(\s*\n\s*\})", r"\1", text)
    open(bp, "w", encoding="utf-8").write(text)

    # 2. hvigor-config.json5：注入插件依赖
    hc = os.path.join(ROOT, "hvigor", "hvigor-config.json5")
    text = open(hc, encoding="utf-8").read()
    text = text.replace('"dependencies": {}',
                        '"dependencies": {\n    "@ohos/hvigor-ohos-arkui-x-plugin": "%s"\n  }' % PLUGIN_VERSION)
    open(hc, "w", encoding="utf-8").write(text)

    # 3. hvigorfile
    open(os.path.join(ROOT, "hvigorfile.ts"), "w", encoding="utf-8").write(ROOT_HVIGORFILE)
    open(os.path.join(ROOT, "entry", "hvigorfile.ts"), "w", encoding="utf-8").write(ENTRY_HVIGORFILE)

    # 4. module.json5：去掉 extensionAbilities（括号配对删除）
    mj = os.path.join(ROOT, "entry", "src", "main", "module.json5")
    text = open(mj, encoding="utf-8").read()
    key = text.find('"extensionAbilities"')
    if key >= 0:
        start = text.find("[", key)
        depth = 0
        end = start
        for i in range(start, len(text)):
            if text[i] == "[":
                depth += 1
            elif text[i] == "]":
                depth -= 1
                if depth == 0:
                    end = i
                    break
        # 向前找逗号
        c = key - 1
        while c >= 0 and text[c] in " \t\r\n":
            c -= 1
        if c >= 0 and text[c] == ",":
            key = c
        text = text[:key] + text[end + 1:]
        open(mj, "w", encoding="utf-8").write(text)

    # 5. 移出 EntryBackupAbility 源码目录
    src = os.path.join(ROOT, BACKUP_ABILITY_DIR)
    if os.path.isdir(src):
        shutil.move(src, os.path.join(BACKUP, "entrybackupability"))

    # 6. 打开跨平台 API 检查
    set_crossplatform(True)
    print("已切换为跨平台构建配置")


def set_crossplatform(flag):
    p = os.path.join(ROOT, ".arkui-x", "arkui-x-config.json5")
    if not os.path.isfile(p):
        return
    text = open(p, encoding="utf-8").read()
    text = re.sub(r"crossplatform:\s*(true|false)",
                  "crossplatform: " + ("true" if flag else "false"), text)
    open(p, "w", encoding="utf-8").write(text)


def restore():
    if not os.path.exists(BACKUP):
        return
    for rel in FILES:
        b = backup_path(rel)
        if os.path.isfile(b):
            shutil.copy2(b, os.path.join(ROOT, rel))
    saved = os.path.join(BACKUP, "entrybackupability")
    dst = os.path.join(ROOT, BACKUP_ABILITY_DIR)
    if os.path.isdir(saved) and not os.path.exists(dst):
        shutil.move(saved, dst)
    shutil.rmtree(BACKUP)
    # 关闭跨平台检查，避免鸿蒙专用 API（EntryBackupAbility 等）被误拦
    set_crossplatform(False)
    print("已还原鸿蒙工程配置")


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "restore":
        restore()
    else:
        apply()