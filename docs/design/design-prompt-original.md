# 原始提示词（可直接复制调用）

> 这是辅导员提供的**设计提示词原文**，一字未改。
> 需要改界面时，把下面整段连同末尾的具体需求一起发给 AI 即可。
>
> 整理版（带本项目落地说明）见 [`visual-design-spec.md`](visual-design-spec.md)。

---

## 提示词原文

```
# 任务：Zuel学工工作台 Notion风格视觉迭代 项目仓库：https://github.com/xpsmsn/zuel-student-workstation 硬性铁律，任何情况都不能违反：1. 【禁止修改逻辑与DOM】只修改CSS样式。不改动HTML/Vue组件结构、不增删DOM节点、不修改原有class/id名称、不改动事件绑定、路由、表单校验、接口请求、表格渲染逻辑，不能删除原有功能。只输出CSS变量、class样式片段。2. 【栅格锁死】所有间距必须基于8px栅格，只能使用 8px / 16px / 24px / 32px /40px，禁止 5/7/10/14px这类非8倍数。3. 【阴影规则】卡片默认无阴影；仅弹窗、下拉悬浮菜单允许使用极轻阴影：0 1px 3px rgba(0,0,0,0.06), 0 1px 2px rgba(0,0,0,0.08)。禁止多层阴影、大模糊阴影。4. 【表格强制规则】表格只保留水平分割线，移除所有竖边框；表头使用浅灰底色；行hover仅背景变色。5. 【圆角规范】按钮/输入框/下拉：6px；卡片/弹窗面板：12px；表格单元格：0px。禁止胶囊大圆角。6. 【文字层级严格遵守】全局字体栈：Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif - Page大标题：24px，字重600，行高1.3 - 区块小标题/卡片标题：18px，字重600，行高1.35 - 正文（表格、表单文字）：15px，字重400，行高1.5 - 辅助小字（备注、时间）：13px，字重400，行高1.4 禁止无意义加粗；仅标题使用600，正文一律400。7. 【色彩系统，使用CSS变量，浅色默认】:root {--bg-page: #ffffff;--bg-card: #ffffff;--bg-sidebar: #fbfbfa;--bg-hover: #f7f6f3;--text-primary: #37352f;--text-secondary: #787774;--border: #e9e9e7;--accent: #2383e2;--success-bg: #e6f4ea;--success-text: #2ea866;--warn-bg: #fef3e6;--warn-text: #df7b00;--danger-bg: #fdebeb;--danger-text: #e03e3e;--radius-card: 12px;--radius-btn: 6px;--space-sm: 8px;--space-md: 16px;--space-lg: 24px;}暗黑模式 :root.dark 变量：:root.dark {--bg-page: #2f3437;--bg-card: #373c3f;--bg-sidebar: #2b2f31;--bg-hover: #42474a;--text-primary: #e3e2e0;--text-secondary: #9b9a97;--border: #4a4f52;--accent: #3b94e8;}色彩规则：大面积使用中性灰；强调色只用于交互元素；状态Tag统一为【浅色底色 + 深色文字】，禁止深色底色配白色字。8. 【交互限制】hover效果只允许背景色变化；禁止悬浮放大、旋转、发光、渐变动画。按钮hover仅加深强调色。输入框聚焦仅边框变色，取消外发光outline。9. 【组件规范】按钮：- 主按钮：背景var(--accent)，白色文字，圆角6px，padding:8px 14px - 次要按钮：白底，边框var(--border)，文字var(--accent)- 文字按钮：无边框无背景，hover仅浅灰背景 输入框/Select：高度36px，圆角6px，边框var(--border)，内边距左右10px。Tag标签：圆角6px，无描边，padding:3px 8px，字号13px。弹窗：遮罩rgba(0,0,0,0.22)，容器圆角12px，内padding16px。侧边导航：背景var(--bg-sidebar)；选中项浅底色 + 左侧短主色竖线；hover浅灰底色；菜单图标单色线性20px，图标文字间距8px。10. 【页面布局】页面为区块垂直堆叠，Notion式留白。区块垂直间距 var(--space-lg)；卡片内边距 var(--space-md)。页面支持两种宽度模式：正常宽度max-width:900px居中；全宽max-width:1200px，用于大表格。11. 【禁用项，绝对不能出现】渐变背景、卡片默认阴影、彩色大块背景、过多装饰图标、炫酷加载动画、发光效果、粗边框。12. 输出规则：优先输出CSS变量和class样式片段，不要重写完整组件代码；如果需要微调，仅调整色彩/间距，不新增页面模块。业务场景说明：学工工作台，包含学生信息、审批流程、通知公告、待办任务、数据表格、表单。风格要克制，不花哨，阅读优先，不破坏原有功能。接下来执行需求：【在这里粘贴你本次具体需求，例如：优化首页区块 / 重写表格样式 / 调整侧边栏】
```

---

## 用法示例

把上面整段复制，末尾的「接下来执行需求」替换成你要做的事，例如：

```
接下来执行需求：把学生列表的表格行高再放松一点
```

```
接下来执行需求：优化奖学金评选页的进度卡片
```

```
接下来执行需求：调整侧边栏选中态
```

---

## 三条实操提醒

1. **暗色模式要写两处**：本项目主题用的是 `html[data-theme="dark"]`，
   提示词里的 `:root.dark` 直接抄会不生效。
2. **样式加在最末尾**：`<style id="award-notion-fix">` 覆盖层里追加，
   不要去改前面分散的旧样式块。
3. **改完要实测**：浏览器里读 computed style 量数值，
   「看着没对齐」这类问题常常只差 10px，肉眼会漏。
