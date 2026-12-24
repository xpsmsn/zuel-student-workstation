# -*- coding: utf-8 -*-
"""把一个版本的产物传到 GitHub Release（桌面三件套 + 安卓 APK + 安装说明 + 模板 + 校验清单）。

版本号从 `apps/desktop/src-tauri/tauri.conf.json` 读；Release 正文由本脚本拼：
  简介 → 本版内容（从 `scripts/release-notes.md` 里取当前版本那一段）→ 附件怎么选 → 校验哈希
附件用 ASCII 英文文件名（GitHub 不支持中文附件名，会被清成 `-.exe`），中文改名对照写在正文表格里。

用法：
    python scripts/pack/publish-release.py                 # 建（或复用）当前版本的 Release 并传附件
    python scripts/pack/publish-release.py --dry           # 只打印打算做什么
    python scripts/pack/publish-release.py --drop-old v1.9 # 顺带删掉指定旧 Release（含附件）

令牌：`GH_TOKEN` / `GITHUB_TOKEN` 环境变量 → `gh auth token`（本机已 `gh auth login` 时最省事）
      → `~/.git-credentials` → `git credential fill`（最后兜底，GCM 刷新令牌时可能卡很久）。
"""
import hashlib
import json
import os
import re
import shutil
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
RELEASE_DIR = os.path.join(ROOT, "release")

DRY = "--dry" in sys.argv
TOKEN = ""


def opt(flag):
    return sys.argv[sys.argv.index(flag) + 1] if flag in sys.argv else None


def find_token():
    """按「最稳 → 最慢」的顺序找令牌。"""
    for key in ("GH_TOKEN", "GITHUB_TOKEN"):
        v = os.environ.get(key, "").strip()
        if v:
            return v
    # `gh auth login` 存的是 keyring 里的 token，`gh auth token` 直接吐出来
    try:
        r = subprocess.run(["gh", "auth", "token"], capture_output=True, text=True,
                           encoding="utf-8", timeout=30)
        t = (r.stdout or "").strip()
        if r.returncode == 0 and t:
            return t
    except (OSError, subprocess.SubprocessError):
        pass
    # 兜底一：直接读本机已存好的 git 凭据（本机走 GCM 会卡死，别调它）
    cred_path = os.path.join(os.path.expanduser("~"), ".git-credentials")
    if os.path.isfile(cred_path):
        with open(cred_path, encoding="utf-8", errors="ignore") as f:
            for line in f:
                m = re.match(r"https?://([^:@/]*):([^@]*)@github\.com/?\s*$", line.strip())
                if m and m.group(2):
                    return m.group(2)
    # 兜底二：问 git（可能很慢，尽量别走到这里）
    try:
        out = subprocess.run(
            ["git", "credential", "fill"],
            input="protocol=https\nhost=github.com\n\n",
            capture_output=True, text=True, encoding="utf-8", timeout=30,
        ).stdout
        for line in out.splitlines():
            if line.startswith("password="):
                return line[len("password="):].strip()
    except (OSError, subprocess.SubprocessError):
        pass
    sys.exit("找不到 GitHub token：设置 GH_TOKEN / GITHUB_TOKEN，或先跑 `gh auth login`，"
             "或确认 ~/.git-credentials 里有 github.com 的凭据")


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


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def android_version():
    """安卓壳有自己的版本线（2.4.x），从 build.sh 的 --version-name 读。"""
    try:
        bs = open(os.path.join(ROOT, "apps", "android-webview", "build.sh"), encoding="utf-8").read()
        m = re.search(r"--version-name\s+([\w.\-]+)", bs)
        if m:
            return m.group(1)
    except OSError:
        pass
    return "unknown"


def release_section(ver):
    """从 scripts/release-notes.md 里取出 `## v{ver}` 那一段（到下一个 `## v` 或文件末尾）。"""
    path = os.path.join(ROOT, "scripts", "release-notes.md")
    text = open(path, encoding="utf-8").read()
    m = re.search(rf"^## v{re.escape(ver)}\s*$(.*?)(?=^## v|\Z)", text, re.M | re.S)
    if not m:
        print(f"⚠️ scripts/release-notes.md 里没有 v{ver} 的段落，正文只写简介")
        return ""
    body = m.group(1).strip()
    body = re.sub(r"^-{3,}\s*$", "", body, flags=re.M).strip()
    # 段落内的 `###` 保持原级别，正文外层是 `## ZUEL 辅导员工作台 vX`
    return body


def main():
    global TOKEN
    ver = json.load(
        open(os.path.join(ROOT, "apps", "desktop", "src-tauri", "tauri.conf.json"), encoding="utf-8")
    )["version"]
    tag = f"v{ver}"
    av = android_version()

    # (本地路径, GitHub 附件名, 正文里的中文名/说明)
    files = [
        (os.path.join(RELEASE_DIR, f"ZUEL 辅导员工作台-{tag}-安装程序.exe"),
         f"ZUEL-StudentWorkstation-{tag}-Setup.exe",
         f"ZUEL 辅导员工作台-{tag}-安装程序.exe", "**多数人选这个**：按向导安装，不需管理员权限"),
        (os.path.join(RELEASE_DIR, f"ZUEL 辅导员工作台-{tag}-绿色版.exe"),
         f"ZUEL-StudentWorkstation-{tag}-Portable.exe",
         f"ZUEL 辅导员工作台-{tag}-绿色版.exe", "免安装，复制到任意文件夹双击即用"),
        (os.path.join(RELEASE_DIR, f"ZUEL 辅导员工作台-{tag}-单位部署.msi"),
         f"ZUEL-StudentWorkstation-{tag}-Deploy.msi",
         f"ZUEL 辅导员工作台-{tag}-单位部署.msi", "学校信息办统一推送，通常需管理员权限"),
    ]
    # 安卓 WebView 轻量壳：先跑 apps/android-webview/build.sh 再发版；APK 有自己的版本线
    apk_local = os.path.join(ROOT, "apps", "android-webview", "鹿晓南工作台-Android-WebView.apk")
    if os.path.isfile(apk_local):
        files.append((apk_local, f"ZUEL-StudentWorkstation-Android-v{av}.apk",
                      "鹿晓南工作台-Android-WebView.apk",
                      f"安卓 5.0+（APK 版本 {av}），debug 签名；装新版前先卸载旧版"))
    else:
        print("⚠️ 没有找到安卓 APK（先跑 apps/android-webview/build.sh），这次跳过")

    files += [
        (os.path.join(RELEASE_DIR, "install-notes.txt"), "install-notes.txt", "安装说明.txt", "打印版说明"),
        (os.path.join(ROOT, "shared", "templates", "student-template-full.xlsx"),
         "ZUEL-StudentWorkstation-Template.xlsx", "（按原名使用）", "学生信息导入模板"),
    ]
    # 校内根证书：只在 release/ 里放了 .cer 时上传（未签名的版本不需要）
    for name in sorted(os.listdir(RELEASE_DIR)) if os.path.isdir(RELEASE_DIR) else []:
        if name.lower().endswith(".cer"):
            files.append((os.path.join(RELEASE_DIR, name), name, "（保持原名）",
                          "校内根证书（公钥），供信办部署到受信任根；不含私钥"))
    # macOS dmg 不在本机产出（Windows 编不出 Mac 程序），有就一起上传，没有只提醒、不中断
    mac = (os.path.join(RELEASE_DIR, f"ZUEL 辅导员工作台-{tag}-macOS.dmg"),
           f"ZUEL-StudentWorkstation-{tag}-macOS.dmg",
           f"ZUEL 辅导员工作台-{tag}-macOS.dmg", "macOS 10.15+（Intel / Apple 芯片通用）")
    if os.path.isfile(mac[0]):
        files.append(mac)
    else:
        print(f"⚠️ 没有 macOS 的 dmg（{os.path.basename(mac[0])}），这次跳过")

    missing = [p for p, _en, _cn, _d in files if not os.path.isfile(p)]
    for p in missing:
        print(f"⚠️ 缺少文件：{p}")
    if len(missing) >= 3:  # 桌面三件套缺一个就说明还没打包
        sys.exit("桌面安装包不全，先跑 `python scripts/pack/pack-release.py`")

    # 校验清单：文件名用**用户改名后的中文名**，下载后改名再 `sha256sum -c SHA256SUMS.txt`
    sums = []
    for local, _en, cn, _d in files:
        if local.endswith("install-notes.txt"):
            continue  # 说明文件不校验
        sums.append(f"{sha256(local)}  {cn}")
    sums_path = os.path.join(RELEASE_DIR, "SHA256SUMS.txt")
    with open(sums_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("# ZUEL 辅导员工作台 " + tag + " · SHA-256\n")
        f.write("# 先按 Release 正文的对照表把附件改名，再在本目录执行：sha256sum -c SHA256SUMS.txt\n")
        f.write("\n".join(sums) + "\n")
    files.append((sums_path, "SHA256SUMS.txt", "（保持原名）", "哈希校验清单（内为中文文件名）"))

    # 正文
    sec = release_section(ver)
    rows = ["| 附件（下载得到的名字） | 改名成 | 说明 |", "|---|---|---|"]
    for _local, en, cn, desc in files:
        rows.append(f"| `{en}` | {('`'+cn+'`') if cn.startswith('ZUEL') else cn} | {desc} |")
    body = "\n".join([
        f"## ZUEL 辅导员工作台 {tag}",
        "",
        "面向高校辅导员的本机学生工作台。**数据只存本机，全程不联网、不上传服务器。**",
        "",
        "### 本版内容",
        "",
        sec or "（待补充）",
        "",
        "### 附件怎么选",
        "",
        "GitHub 附件不支持中文名，Windows 三件套下载后按下表改名；APK 改名后即可直装。",
        "",
        "\n".join(rows),
        "",
        "### 校验哈希",
        "",
        "先改名，再在放附件的目录里执行：",
        "",
        "```bash",
        "sha256sum -c SHA256SUMS.txt",
        "```",
        "",
        "```powershell",
        "Get-Content .\\SHA256SUMS.txt | Where-Object { $_ -notmatch '^(#|$)' } | ForEach-Object { "
        "$h,$n = $_ -split '\\s+',2; $f=(Get-ChildItem -LiteralPath $n.Trim()); "
        "if (-not $f) { \"MISS $n\" } elseif ((Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash -eq $h.Trim()) "
        "{ \"OK  $n\" } else { \"BAD $n\" } }",
        "```",
        "",
    ])

    print(f"版本：{tag}（安卓 APK {av}）  附件 {len(files)} 件")
    if DRY:
        for local, en, _cn, _d in files:
            print(f"  {en}  ({os.path.getsize(local):,} bytes)  ←  {os.path.relpath(local, ROOT)}")
        print("\n—— Release 正文 ——\n" + body)
        return

    TOKEN = find_token()

    # 1) 取（或建）当前版本的 Release
    rel = api(f"/repos/{REPO}/releases/tags/{tag}")
    payload = json.dumps({"body": body}, ensure_ascii=False).encode("utf-8")
    ctype = {"Content-Type": "application/json; charset=utf-8"}
    if rel:
        print(f"复用已有 Release：{rel['html_url']}")
        rel = api(f"/repos/{REPO}/releases/{rel['id']}", "PATCH", payload, ctype)
    else:
        rel = api(
            f"/repos/{REPO}/releases", "POST",
            json.dumps({"tag_name": tag, "name": tag, "body": body,
                        "draft": False, "prerelease": False}, ensure_ascii=False).encode("utf-8"),
            ctype,
        )
        print(f"已创建 Release：{rel['html_url']}")

    # 2) 删掉同名旧资产（重传会 422）
    for a in rel.get("assets", []):
        if a["name"] in {en for _l, en, _c, _d in files}:
            req = urllib.request.Request(
                f"https://api.github.com/repos/{REPO}/releases/assets/{a['id']}",
                method="DELETE",
                headers={"Authorization": f"Bearer {TOKEN}", "User-Agent": "zuel-release"},
            )
            urllib.request.urlopen(req, timeout=60)
            print(f"  已删除同名旧附件：{a['name']}")

    # 3) 上传（大附件偶尔中断，重试三次）
    upload = rel["upload_url"].split("{")[0]
    bad = []
    for local, en, _cn, _d in files:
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
            bad.append(en)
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
    if bad:
        sys.exit("有附件没传上去：" + ", ".join(bad))


main()
