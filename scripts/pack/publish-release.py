# -*- coding: utf-8 -*-
"""把「发布」目录里当前版本的三个包传到 GitHub Release。

版本号从 `apps/desktop/src-tauri/tauri.conf.json` 读；Release 正文用 `scripts/release-notes.md`；
附件用 ASCII 英文文件名（GitHub 不支持中文附件名，会被清成 `-.exe`）。

用法：
    python scripts/publish-release.py                 # 建（或复用）当前版本的 Release 并传附件
    python scripts/publish-release.py --drop-old v1.9 # 顺带删掉指定的旧 Release（含它的附件）
    python scripts/publish-release.py --dry           # 只打印打算做什么
"""
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

# Windows 上 Python stdout 默认 GBK，打印 ✅/❌ 会 UnicodeEncodeError 崩掉（pack-release.py 已加，
# 这里漏了，导致上传第一件后 print("✅") 直接崩、其余三件没传）。显式设 UTF-8。
try:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
except Exception:
    pass

REPO = "xpsmsn/zuel-student-workstation"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

DRY = "--dry" in sys.argv


def opt(flag):
    return sys.argv[sys.argv.index(flag) + 1] if flag in sys.argv else None


def token():
    """优先用环境变量 GITHUB_TOKEN。

    ⚠️ `git credential fill` 在本机有时会卡住十几分钟（GCM 想刷新令牌时），
    所以能直接给令牌就别走它 —— 中间的兜底是直接读 `~/.git-credentials`。
    """
    env = os.environ.get("GITHUB_TOKEN", "").strip()
    if env:
        return env
    # 兜底一：直接读本机已存好的 git 凭据（本机走 GCM 会卡死，别调它）
    cred_path = os.path.join(os.path.expanduser("~"), ".git-credentials")
    if os.path.isfile(cred_path):
        with open(cred_path, encoding="utf-8", errors="ignore") as f:
            for line in f:
                m = re.match(r"https?://([^:@/]*):([^@]*)@github\.com/?\s*$", line.strip())
                if m and m.group(2):
                    return m.group(2)
    # 兜底二：问 git（可能很慢，尽量别走到这里）
    out = subprocess.run(
        ["git", "credential", "fill"],
        input="protocol=https\nhost=github.com\n\n",
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=30,
    ).stdout
    for line in out.splitlines():
        if line.startswith("password="):
            return line[len("password="):].strip()
    sys.exit("找不到 GitHub token：请设置环境变量 GITHUB_TOKEN，或确认 ~/.git-credentials 里有 github.com 的凭据")


def api(path, method="GET", data=None, headers=None, raw=False):
    req = urllib.request.Request(
        f"https://api.github.com{path}",
        data=data,
        method=method,
        headers={
            "Authorization": f"Bearer {TOKEN}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "zuel-release",
            **(headers or {}),
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            body = r.read()
            return json.loads(body) if not raw else body
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        print(f"  ❌ HTTP {e.code}: {e.read().decode('utf-8', 'ignore')[:300]}")
        raise


def main():
    global TOKEN
    ver = json.load(
        open(os.path.join(ROOT, "apps", "desktop", "src-tauri", "tauri.conf.json"), encoding="utf-8")
    )["version"]
    tag = f"v{ver}"
    notes = open(os.path.join(ROOT, "scripts", "release-notes.md"), encoding="utf-8").read().strip()

    # (本地路径, GitHub 附件名)；附件名只用 ASCII，中文名下载说明写在 Release 正文表格里
    files = [
        (os.path.join(ROOT, "release", f"ZUEL 辅导员工作台-{tag}-绿色版.exe"), f"ZUEL-StudentWorkstation-{tag}-Portable.exe"),
        (os.path.join(ROOT, "release", f"ZUEL 辅导员工作台-{tag}-安装程序.exe"), f"ZUEL-StudentWorkstation-{tag}-Setup.exe"),
        (os.path.join(ROOT, "release", f"ZUEL 辅导员工作台-{tag}-单位部署.msi"), f"ZUEL-StudentWorkstation-{tag}-Deploy.msi"),
        (os.path.join(ROOT, "release", "install-notes.txt"), "install-notes.txt"),
        (os.path.join(ROOT, "shared", "templates", "student-template-full.xlsx"), "ZUEL-StudentWorkstation-Template.xlsx"),
    ]
    # 安卓 WebView 轻量壳：本机构建的 APK 直接附在同一 Release（如需更新先跑 apps/android-webview/build.sh）
    android_apk = os.path.join(ROOT, "apps", "android-webview", "鹿晓南工作台-Android-WebView.apk")
    if os.path.isfile(android_apk):
        # 从 build.sh 解析 --version-name（默认 2.4.11）
        av = "2.4.11"
        try:
            bs = open(os.path.join(ROOT, "apps", "android-webview", "build.sh"), encoding="utf-8").read()
            m = re.search(r"--version-name\s+([\w.\-]+)", bs)
            if m:
                av = m.group(1)
        except OSError:
            pass
        files.append((android_apk, f"ZUEL-StudentWorkstation-Android-v{av}.apk"))
    else:
        print("⚠️ 没有找到安卓 APK（先跑 apps/android-webview/build.sh），这次跳过")

    # macOS 的 dmg 不在本机产出（Windows 编不出 Mac 程序），由 GitHub Actions 构建后下载过来。
    # 有就一起上传，没有只提醒、不中断（免得因为这个可选项把整个发布卡住）。
    mac = (
        os.path.join(ROOT, "release", f"ZUEL 辅导员工作台-{tag}-macOS.dmg"),
        f"ZUEL-StudentWorkstation-{tag}-macOS.dmg",
    )
    if os.path.isfile(mac[0]):
        files.append(mac)
    else:
        print(f"⚠️ 没有找到 macOS 的 dmg（发布目录里没有 {os.path.basename(mac[0])}），这次跳过")
    for local, _en in files:
        if not os.path.isfile(local):
            sys.exit(f"缺少文件：{local}（先跑 scripts/pack-release.py）")

    print(f"版本：{tag}")
    if DRY:
        for local, en in files:
            print(f"  将上传 {en}  ({os.path.getsize(local):,} bytes)  ←  {os.path.relpath(local, ROOT)}")
        return

    TOKEN = token()

    # 1) 取（或建）当前版本的 Release
    rel = api(f"/repos/{REPO}/releases/tags/{tag}")
    if rel:
        print(f"复用已有 Release：{rel['html_url']}")
        rel = api(
            f"/repos/{REPO}/releases/{rel['id']}",
            "PATCH",
            json.dumps({"body": notes}, ensure_ascii=False).encode("utf-8"),
            {"Content-Type": "application/json; charset=utf-8"},
        )
    else:
        rel = api(
            f"/repos/{REPO}/releases",
            "POST",
            json.dumps(
                {"tag_name": tag, "name": tag, "body": notes, "draft": False, "prerelease": False},
                ensure_ascii=False,
            ).encode("utf-8"),
            {"Content-Type": "application/json; charset=utf-8"},
        )
        print(f"已创建 Release：{rel['html_url']}")

    # 2) 删掉同名旧资产（重传会 422）
    for a in rel.get("assets", []):
        if a["name"] in {en for _local, en in files}:
            req = urllib.request.Request(
                f"https://api.github.com/repos/{REPO}/releases/assets/{a['id']}",
                method="DELETE",
                headers={"Authorization": f"Bearer {TOKEN}", "User-Agent": "zuel-release"},
            )
            urllib.request.urlopen(req, timeout=60)
            print(f"  已删除同名旧附件：{a['name']}")

    # 3) 上传（大附件偶尔中断，重试三次）
    upload = rel["upload_url"].split("{")[0]
    for local, en in files:
        blob = open(local, "rb").read()
        for attempt in range(3):
            req = urllib.request.Request(
                f"{upload}?name={en}",
                data=blob,
                method="POST",
                headers={
                    "Authorization": f"Bearer {TOKEN}",
                    "Accept": "application/vnd.github+json",
                    "Content-Type": "application/octet-stream",
                    "User-Agent": "zuel-release",
                },
            )
            try:
                with urllib.request.urlopen(req, timeout=600) as r:
                    got = json.loads(r.read())
                print(f"  ✅ {got['name']}  {got['size']:,} bytes")
                break
            except Exception as e:  # noqa: BLE001
                print(f"  第 {attempt + 1} 次失败（{e}），重试…")
                time.sleep(3)
        else:
            print(f"  ❌ 上传失败：{en}")

    # 4) 可选：删掉指定的旧 Release（含其附件），避免老师下到有问题的版本
    old = opt("--drop-old")
    if old:
        rel_old = api(f"/repos/{REPO}/releases/tags/{old}")
        if rel_old:
            api(f"/repos/{REPO}/releases/{rel_old['id']}", "DELETE")
            print(f"已删除旧 Release：{old}")

    final = api(f"/repos/{REPO}/releases/tags/{tag}")
    print("\n最终附件：")
    for a in final.get("assets", []):
        print(f"  {a['name']}  {a['size']:,} bytes")
    print(f"\nRelease 页面：{final['html_url']}")


main()
