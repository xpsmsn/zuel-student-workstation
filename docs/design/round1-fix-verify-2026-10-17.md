# 第一轮整改 · 核验记录（静态）

对象：`index-round1.html`（副本；原 `apps/desktop/src/index.html` 未改动）
依据：`docs/design/ui-review-2026-10-17.md` 的「第 1 轮」范围
口径：只做 CSS 令牌级修复，不动 DOM、不动 JS 逻辑。

> **后续说明（2026-10-17 第二轮追加）**
> 本文写作时改动只在一份副本上。之后发现 `apps/desktop/src/index.html` 是构建产物
> （`workstation.html` 经 `scripts/sync/build-desktop.js` 注入桌面适配层生成），
> 手改产物会在下次构建时被覆盖。第一轮的全部改法已**原样搬回源文件**
> `workstation.html` 并重新构建，`index-round1.html` / `index-round2.html`
> 两份临时副本已删除；历史状态留在 `.backup\`。
> 搬运与复核过程见 `docs/design/round2-keyboard-dialog-2026-10-17.md` 第 ⑥ 节。
> 本文的核验脚本 `scripts/test/spec-check.mjs` 现直接读构建产物，重跑口径不变
> （结果仍为 18 条 offender 全被压过、35 项对比度仅暗色主按钮白字 3.19 不达标）。

## ⓿ 这一轮到底改了什么

| # | 评审项 | 改法 | 落点（`index-round1.html`） |
|---|---|---|---|
| 1 | P0-② 焦点环被关 | 末尾新增 `<style id="round1-a11y">`，` :focus-visible` 统一 2px 实描边；把 `--ring` 从 `transparent` 改成不透明 | 新块 2615–2663 行；`--ring` 在 1712 / 1733 行 |
| 2 | P0-③ 文字对比度 | 浅色/暗色/护眼三套色板按 WCAG AA 重算；新增 `--text-secondary` 修正（原 4.48 不达标） | `:root` 1675–1691、`:root.dark` 1693–1698、`[data-theme="dark"]` 1719–1735、`[data-theme="eye"]` 1738–1745 |
| 3 | P1-③ 窄屏统计条 4 列挤爆 | `@media(max-width:560px)` 强制 `.stats-4` 回到 2 列 | 新块内 |
| 4 | P2-② 无动效降级 | `@media(prefers-reduced-motion:reduce)` 收敛动画/过渡 | 新块内 |
| 5 | 隐患 | 删掉 `:root` 里的自引用 `--warn-text:var(--warn-text)`（custom property 循环，整条失效） | 1709 行已删除 |
| 6 | 契约同步 | `docs/design/visual-design-spec.md` 第 7 条色板与第 8 条「取消外发光 outline」已作废并改写 | 规范文件 |

## ① 焦点环：新规则能否压过历史 12 处 `outline:none`

（12 条声明展开成 18 个选择器，含 `input,select,textarea` 这类选择器列表）

新规则选择器：`:focus-visible:not(#dsh-a11y-guard)`　特异性 **(1,1,0)**

| 历史规则（关掉了焦点环） | 来源 style 块 | 特异性 | !important | 新规则是否压过 |
|---|---|---|---|---|
| `input` | (anonymous) | (0,0,1) | 无 | ✅ 压过 |
| `select` | (anonymous) | (0,0,1) | 无 | ✅ 压过 |
| `textarea` | (anonymous) | (0,0,1) | 无 | ✅ 压过 |
| `.aw-split-row input:focus` | (anonymous) | (0,2,1) | 无 | ✅ 压过 |
| `.aw-q-num:focus` | (anonymous) | (0,2,0) | 无 | ✅ 压过 |
| `.aw-select:focus` | (anonymous) | (0,2,0) | 无 | ✅ 压过 |
| `.aw-select:focus` | (anonymous) | (0,2,0) | 无 | ✅ 压过 |
| `.input` | (anonymous) | (0,1,0) | 无 | ✅ 压过 |
| `.aw-select:focus` | notion-system | (0,2,0) | 无 | ✅ 压过 |
| `table select:focus` | notion-system | (0,1,2) | 无 | ✅ 压过 |
| `input:focus` | notion-system | (0,1,1) | 无 | ✅ 压过 |
| `select:focus` | notion-system | (0,1,1) | 无 | ✅ 压过 |
| `textarea:focus` | notion-system | (0,1,1) | 无 | ✅ 压过 |
| `.input:focus` | notion-system | (0,2,0) | 无 | ✅ 压过 |
| `.input:focus` | award-notion-fix | (0,2,0) | 有 | ✅ 压过 |
| `.lock-input:focus` | lock-screen-style | (0,2,0) | 无 | ✅ 压过 |
| `.aw-bulk-pick:focus` | award-workbench-v2 | (0,2,0) | 无 | ✅ 压过 |
| `.aw-split-row .aw-split-bot input[type="number"]:focus` | award-workbench-v2 | (0,4,1) | 有 | ✅ 压过 |

**结论：全部压过。** 历史规则里特异性最高的是 `.aw-split-row .aw-split-bot input[type="number"]:focus` (0,4,1)，
仍低于新规则 (1,1,0)；两边都是作者样式，层叠按「特异性 → 源序」判定，而 `round1-a11y` 又是文档里最后一个 style 块。

## ② 对比度（WCAG 2.1 AA，正文与辅助文字 ≥ 4.5:1）

| 主题 | 用途 | 前景 | 背景 | 对比度 | 判定 |
|---|---|---|---|---|---|
| light | 二级文字 | #6b6a66 | card #ffffff | 5.41 | ✅ |
| light | 二级文字 | #6b6a66 | thead #f1f1ef | 4.79 | ✅ |
| light | 二级文字 | #6b6a66 | hover #f7f6f3 | 5.01 | ✅ |
| light | 三级/辅助文字 | #616d82 | card #ffffff | 5.23 | ✅ |
| light | 三级/辅助文字 | #616d82 | thead #f1f1ef | 4.62 | ✅ |
| light | 三级/辅助文字 | #616d82 | hover #f7f6f3 | 4.84 | ✅ |
| light | 危险色文字 | #b3302f | 危险浅底 #fdebeb | 5.4 | ✅ |
| light | 警告色文字 | #a35f00 | 警告浅底 #fef3e6 | 4.57 | ✅ |
| light | 成功色文字 | #0f7a3d | 成功浅底 #e6f4ea | 4.78 | ✅ |
| light | 主按钮白字 | #ffffff | accent #1c72c6 | 4.92 | ✅ |
| dark | 二级文字 | #c0bfba | card #373c3f | 6.06 | ✅ |
| dark | 二级文字 | #c0bfba | thead #3d4245 | 5.53 | ✅ |
| dark | 二级文字 | #c0bfba | hover #42474a | 5.11 | ✅ |
| dark | 三级/辅助文字 | #b3bfd1 | card #373c3f | 6.0 | ✅ |
| dark | 三级/辅助文字 | #b3bfd1 | thead #3d4245 | 5.47 | ✅ |
| dark | 三级/辅助文字 | #b3bfd1 | hover #42474a | 5.06 | ✅ |
| dark | 危险色文字 | #f09090 | 危险浅底 #4a2c2c | 5.39 | ✅ |
| dark | 警告色文字 | #e0a94a | 警告浅底 #4a3a24 | 5.17 | ✅ |
| dark | 成功色文字 | #5cc98a | 成功浅底 #2c3f33 | 5.45 | ✅ |
| dark | 主按钮白字 | #ffffff | accent #3b94e8 | 3.19 | ❌ 见下 |
| eye | 二级文字 | #4f5d47 | card #eaefdd | 5.98 | ✅ |
| eye | 二级文字 | #4f5d47 | thead #dde3d0 | 5.34 | ✅ |
| eye | 二级文字 | #4f5d47 | hover #d3dcc6 | 4.96 | ✅ |
| eye | 三级/辅助文字 | #52604a | card #eaefdd | 5.71 | ✅ |
| eye | 三级/辅助文字 | #52604a | thead #dde3d0 | 5.1 | ✅ |
| eye | 三级/辅助文字 | #52604a | hover #d3dcc6 | 4.73 | ✅ |
| eye | 危险色文字 | #9c3f39 | 危险浅底 #efd9d6 | 4.89 | ✅ |
| eye | 警告色文字 | #7a5518 | 警告浅底 #efe3c8 | 5.25 | ✅ |
| eye | 成功色文字 | #3f6a4b | 成功浅底 #d7e3cb | 4.66 | ✅ |

**唯一残留：暗色主题的 `--accent`（#3b94e8）一个令牌干了两件事**——当链接/图标文字用是 3.50:1，
当主按钮底色配白字是 3.19:1，两头都不达标，且互相矛盾（调深救按钮就毁文字，调浅救文字就毁按钮）。
正确修法是拆成 `--accent`（文字）+ `--accent-solid`（实底按钮）两个令牌并迁移用法，
属于第二轮令牌拆分，本轮不动，已写进规范第 7 条的「已知残留」。

## ③ 本机没做成的两项验收

沙箱禁止子进程打开命名管道（`mojo platform_channel: 拒绝访问`），Edge/Chromium 在本会话起不来，
所以「真实截图」和「axe 自动扫描」需要人在浏览器里跑一次。可直接粘贴到 DevTools Console：

```js
// 1) 焦点环是否真的画出来：自动聚焦每个可聚焦元素并读 outline
[...document.querySelectorAll("input,select,textarea,button,a[href],[tabindex]")].forEach((el,i)=>{
  el.focus({focusVisible:true});
  const cs=getComputedStyle(el);
  if(cs.outlineStyle==="none"||parseFloat(cs.outlineWidth)<2) console.warn("焦点不可见 #"+i, el, cs.outlineStyle, cs.outlineWidth);
});
console.log("焦点检查完成：没有 warn 即全部可见");
```

```js
// 2) 窄屏统计条：把窗口调到 412px 宽后执行，期望两列
getComputedStyle(document.querySelector(".stats-4")).gridTemplateColumns
```

```js
// 3) 全站对比度：需要 axe-core（把 axe.min.js 内容粘进来后）
axe.run(document,{runOnly:["color-contrast"]}).then(r=>console.log(r.violations))
```

## ④ 本轮明确没做的事（避免误解）

1. **键盘仍然到不了核心交互**：侧栏项、表格行、统计卡还是 `div + onclick`，没有 `tabindex`/`role`，
   焦点环只对本来就可聚焦的元素（输入框、按钮、链接、select）生效。P0-① 属第二轮 DOM 语义化。
2. **撤销条 / confirm / toast 仍无 `role` / `aria-live` / 焦点陷阱**（P0-④，第二轮）。
3. 触控目标尺寸、hover-only 提示、图表文本等价物、顶栏 ⋯ 菜单分组等 P1 项均未动。

## ⑤ 复现方式

本文件 ①② 的所有数字由 `scripts/test/spec-check.mjs` 生成，可随时重跑：

```powershell
node scripts/test/spec-check.mjs   # 输出聚焦规则特异性对比 + 三主题对比度
```

脚本做两件事：从 `index-round1.html` 里抠出所有 `<style>` 块，算出「带 `outline:none` 的规则」
与 `round1-a11y` 新规则的选择器特异性并逐一比较；再按 `#ffffff / #373c3f / #eaefdd` 等实际背景
重算每个文字令牌的 WCAG 对比度。
