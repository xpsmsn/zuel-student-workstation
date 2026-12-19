# 补丁：撤销条 hover 右移 · 双提示遮挡（2026-10-17）

> 用户报告原文：「撤销条 鼠标移上去 会右移 而且貌似有两个提示 有遮挡的情况 检查一下。」
>
> 结论：两个都是真 bug，都在 CSS / 提示策略层，与第二轮加的可访问性属性无关。
> 已修，落点 `workstation.html`（源）+ 重建产物 `apps/desktop/src/index.html`。

---

## ⓿ 症状与根因对照

| 症状 | 根因 | 落点 |
|---|---|---|
| 鼠标移到撤销条上，整条向右平移约半个身位 | 居中靠 `transform: translateX(-50%)`，而规范层有一条 `[class]:hover{transform:none}` 把它抹掉 | `workstation.html:1869`（历史规则）+ 旧 `.undo-bar.show`（原 953 行） |
| 一次删除后出现两条深色提示、互相遮挡 | toast 与撤销条同为 `bottom:26px; left:50%`，`z-index` 510 / 500；四条删除路径在 `snapshotForUndo()` 之后又各调了一次内容几乎相同的 `toast()` | 旧 `.toast`（原 943）/ 旧 `.undo-bar`（原 949）+ 四个调用点 |

---

## ① 右移：用 transform 做布局，撞上「用 transform 做禁令」

`[class]:hover{transform:none;text-shadow:none;filter:none}` 是第 06 章「禁止一切 hover 位移」的
兜底规则（`workstation.html:1869`）。它的特异性是 `[class]` + `:hover` = **(0,2,0)**，
和 `.undo-bar.show` 的 (0,2,0) 打平；打平就比先后，而它在文件里更靠后 → **hover 时 `transform` 变 `none`**。

撤销条靠 `left:50%` + `translateX(-50%)` 居中。`transform` 一没，位移没了，元素左边缘就停在
视口 50% 处 —— 于是整条右移自身宽度的一半（1440px 视口下实测 **+190px**）。

empirical 复刻（`scripts/test/hover-check.mjs` 的 `[rootcause]` 段，把旧写法按同样的特异性、
同样的先后位置注入当前页面后 hover）：

```
[rootcause] INFO 旧写法 hover 前 x=599.67 → hover 后 x=720（位移 120.33px，transform=none，hovered=true）
```

探针条宽 240.66px，位移正好是一半；`x` 落在 720 = 1440 的 50%，与「居中位移被抹掉」完全吻合。

### 怎么改的：把居中从 transform 里挪出去

最外层新增 `.toast-stack`（`workstation.html:947`）：

```css
.toast-stack{position:fixed;bottom:26px;left:0;right:0;width:fit-content;margin:0 auto;
  display:flex;flex-direction:column;align-items:center;gap:8px;z-index:510;pointer-events:none}
```

- **不用 `transform` 居中**：`left:0;right:0;width:fit-content;margin:0 auto` 是纯布局居中，
  那条 hover 规则再怎么改都抹不掉它。
- `.undo-bar` / `.toast` 去掉 `position/left/bottom/z-index`，只保留 `transform:translateY(12px) → 0`
  的纵向淡入。hover 时被改成 `none` 与 `translateY(0)` **视觉等价**，不跳。

> 为什么不「加更高的特异性把 `[class]:hover` 压回去」：那只是让两套意图继续在同一属性上打架，
> 下一个写浮层的人还会再踩一次。把居中从 `transform` 里挪走，冲突在结构上就消失了。

---

## ② 双提示：不是叠在一起的问题，是「同一件事说了两遍」

原来 toast 与撤销条各自 `position:fixed; bottom:26px; left:50%`，`z-index` 510 / 500。
四条删除路径都是「先 `snapshotForUndo()`（弹撤销条），再 `toast()`（弹提示条）」，
两条完全重合 2.2 秒，长的那条从短的那条两侧露出来 —— 看起来像「两个提示互相遮挡」。

改法分两层：

**结构层（兜底）**：两者进同一个 `.toast-stack`，`flex-direction:column; gap:8px`。
真需要同时出现时（例如撤销条还挂着 30 秒，用户又触发了别的 toast）自动上下排开，
高度随文案换行自适应，不靠 `z-index` 硬压。

**策略层（去重）**：四条路径去掉重复的 `toast()`，撤销条成为这类操作的唯一确认面：

| 位置 | 删掉的 toast | 说明 |
|---|---|---|
| `workstation.html:3683` | `已删除 ${nm}` | 撤销条已写「已删除学生：X · 30 秒内可撤销」 |
| `3720` | `已删除 ${arr.length} 名学生` | 同上，换成人次 |
| `7001` | `批次已删除` | 撤销条已写「已删除批次「X」」 |
| `11303` | `已清理评选数据，学生名册与成绩未动` | 「名册与成绩未动」并进撤销条文案：`snapshotForUndo('已清理评选数据（学生名册与成绩未动）')`（`:11299`） |

`undoRestore()` 里那条 `toast('已撤销，数据恢复到删除前')` **保留** —— 点撤销时撤销条正在隐藏，
toast 是唯一反馈。

---

## ③ 验证

`scripts/test/hover-check.mjs`（新增，CDP 真实鼠标事件；`--screenshot` 模式压根没法注入 hover，所以走
`--remote-debugging-port`）：

```
node scripts/test/hover-check.mjs --shots
```

**23 项全过**，三组：

| 组 | 测什么 | 关键数字 |
|---|---|---|
| `wide` 1440×900 | 两条提示同时出现：不相交、撤销条在上、容器无 transform、真实 hover 后位置尺寸不变 | `bar.bottom=823.75 / toast.y=831.75`（8px 间距）；hover 前后 `x=529.86 y=780.75 w=380.28` 完全不变；`:hover` 确认真实命中 |
| `narrow` 420×740 | 窄屏同样不相交、不出视口、hover 不右移 | `bar 19.86..400.14`、`toast 131.77..288.22`，居中 `center=210 = vw/2` |
| `delete-flow` | **真删除**：`deleteStudent()` → 点确认 → 只出一条提示 → 点撤销 → toast 接管 | 名单 `71 → 70 → 71`，删除后 `bar.show=true / toast.show=false`，文案「已删除学生：演示学生 01 · 30 秒内可撤销」 |

窄屏那组一开始写成 `--window-size=420`，实测视口仍是 510（Windows 给窗口设了最小宽度）——
改用 `Emulation.setDeviceMetricsOverride` 才拿到真 420 视口。

证据图：

- `docs/design/assets/round3-patch-undo-toast.png`（两条提示纵向排开，2×）
- `docs/design/assets/round3-patch-undo-toast-narrow.png`（420px，2×）
- `.verify/shot-delete-flow.png`（真实删除后：只有一条撤销条）

回归面已复核：`spec-check` 的焦点环压制仍是 `losers: 0`，第二轮探针的语义升级数量未变
（本轮只挪动了浮层的容器，`#undoBar` / `#toast` 的 id、role、aria-live 全部保留）。

---

## ④ 已核查、确认不是本轮造成的

- 全库 `transform:translateX(-50%)` 只有 toast 与撤销条两处（改写前 `:943` / `:949`），
  现在都已移除；其它固定居中元素没有同类隐患。
- 撤销条与 toast 的 `id` / `role` / `aria-live` 未变，第二轮读屏行为不变。

---

## ⑤ 复现与回归

```powershell
cd D:\Develop\Counselorworkstation
node scripts/test/hover-check.mjs --shots      # 23 项：hover 不位移 + 不遮挡 + 真删除流程
node scripts/test/spec-check.mjs               # 焦点环压制 18 条 / 对比度 35 项（1 项已知残留）
node .build\sync\build-desktop.js         # 原型 → 产物（改完原型必须重建）
```
