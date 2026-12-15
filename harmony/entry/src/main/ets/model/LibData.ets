// 内容库预置数据：由电脑版程序中的预置内容生成，请勿手工逐条修改。
// 重新生成方式见工作区说明。生成时间：2026-12-12。

export interface NavLinkItem {
  id: string;
  name: string;
  cat: string;
  url: string;
  desc: string;
}

export interface LibTemplateItem {
  id: string;
  title: string;
  tag: string;
  body: string;
}

export interface BotEntry {
  key: string;
  title: string;
  tag: string;
  url: string;
  qr: Resource;
  points: string[];
}

export const PRESET_NAV_LINKS: NavLinkItem[] = [
  { id: 'nav001', name: "智慧学工（学生系统）", cat: "常用系统", url: "https://istu.zuel.edu.cn/xsfw/sys/xggzptapp/*default/index.do?min=1#/gzzm", desc: "学生信息、资助、迎新等学工业务，辅导员审核也在里面" },
  { id: 'nav002', name: "信息门户（融合门户）", cat: "常用系统", url: "http://i.zuel.edu.cn/", desc: "统一身份认证后进入，全校应用入口" },
  { id: 'nav003', name: "办公系统", cat: "常用系统", url: "https://ioa.zuel.edu.cn/", desc: "OA 公文与办公流程" },
  { id: 'nav004', name: "智慧教务（教务系统）", cat: "常用系统", url: "https://jwxt.zuel.edu.cn/jsxsd/sso.jsp", desc: "选课、课表、成绩、考试安排" },
  { id: 'nav005', name: "研究生管理系统", cat: "常用系统", url: "http://xyjs.zuel.edu.cn/", desc: "研究生选课与成绩" },
  { id: 'nav006', name: "科研服务平台", cat: "常用系统", url: "https://kypt.zuel.edu.cn/userAction!do_casLogin.action", desc: "科研项目申报" },
  { id: 'nav007', name: "邮件系统", cat: "常用系统", url: "https://mailserver.zuel.edu.cn/", desc: "教师邮箱登录" },
  { id: 'nav008', name: "图书馆", cat: "常用系统", url: "http://library.zuel.edu.cn", desc: "馆藏检索、借阅、座位预约" },
  { id: 'nav009', name: "学生事务大厅", cat: "常用系统", url: "http://a.zuel.edu.cn", desc: "学生事务一站式办理" },
  { id: 'nav010', name: "学生资助管理中心", cat: "学工线", url: "http://xszz.zuel.edu.cn/", desc: "困难认定、奖助贷" },
  { id: 'nav011', name: "就业指导中心", cat: "学工线", url: "http://jyzx.zuel.edu.cn/", desc: "招聘信息、就业手续" },
  { id: 'nav012', name: "党委学生工作部", cat: "学工线", url: "http://xgb.zuel.edu.cn/", desc: "学工文件与通知" },
  { id: 'nav013', name: "保卫部", cat: "学工线", url: "https://bwc.zuel.edu.cn", desc: "户籍、校园安全" },
  { id: 'nav014', name: "团委", cat: "学工线", url: "https://tw.zuel.edu.cn/", desc: "团组织与第二课堂" },
  { id: 'nav015', name: "心理咨询中心", cat: "学工线", url: "http://xlzx.zuel.edu.cn", desc: "预约咨询与心理科普" },
  { id: 'nav016', name: "校历与作息发布页", cat: "教学线", url: "https://jwc.zuel.edu.cn/5822/list.htm", desc: "最新学年校历、课堂时间表（工作台「校历作息」页的数据来源）" },
  { id: 'nav017', name: "教务部（本科教育）", cat: "教学线", url: "http://jwc.zuel.edu.cn/", desc: "教学文件、通知、校历发布" },
  { id: 'nav018', name: "教学督导与评估中心", cat: "教学线", url: "https://jxdpzx.zuel.edu.cn/", desc: "教学质量督导评估" },
  { id: 'nav019', name: "教育技术网", cat: "教学线", url: "http://jyjs.zuel.edu.cn", desc: "在线教学与课程资源" },
  { id: 'nav020', name: "研究生院", cat: "研究生", url: "http://yjsy.zuel.edu.cn/", desc: "研究生培养与学位" },
  { id: 'nav021', name: "党委研究生工作部", cat: "研究生", url: "https://ygb.zuel.edu.cn", desc: "" },
  { id: 'nav022', name: "党委办公室、学校办公室、督察办公室", cat: "党群机构", url: "https://office.zuel.edu.cn", desc: "学校公文与综合事务" },
  { id: 'nav023', name: "政策研究与法治办公室", cat: "党群机构", url: "https://zyfz.zuel.edu.cn", desc: "" },
  { id: 'nav024', name: "纪委办公室、监察工作部党委巡察办公室", cat: "党群机构", url: "https://jw.zuel.edu.cn/", desc: "" },
  { id: 'nav025', name: "党委组织部", cat: "党群机构", url: "https://zzb.zuel.edu.cn/", desc: "干部与组织工作" },
  { id: 'nav026', name: "党校", cat: "党群机构", url: "https://wsdx.zuel.edu.cn/", desc: "" },
  { id: 'nav027', name: "党委宣传部", cat: "党群机构", url: "https://xcb.zuel.edu.cn/", desc: "新闻宣传与校园文化" },
  { id: 'nav028', name: "党委统战部", cat: "党群机构", url: "https://tzb.zuel.edu.cn/", desc: "" },
  { id: 'nav029', name: "党委教师工作部", cat: "党群机构", url: "https://dwjsgzb.zuel.edu.cn/", desc: "" },
  { id: 'nav030', name: "离退休人员党委、离退休人员工作部", cat: "党群机构", url: "https://ltxgzc.zuel.edu.cn", desc: "" },
  { id: 'nav031', name: "机关党委", cat: "党群机构", url: "https://jgdw.zuel.edu.cn", desc: "" },
  { id: 'nav032', name: "工会、妇女委员会", cat: "党群机构", url: "https://labour.zuel.edu.cn", desc: "" },
  { id: 'nav033', name: "信息公开", cat: "行政部处", url: "https://xxgk.zuel.edu.cn/", desc: "" },
  { id: 'nav034', name: "出访公示", cat: "行政部处", url: "http://gjc.zuel.edu.cn/5673/", desc: "" },
  { id: 'nav035', name: "人事部", cat: "行政部处", url: "https://rsb.zuel.edu.cn/", desc: "" },
  { id: 'nav036', name: "人民武装部", cat: "行政部处", url: "https://wzb.zuel.edu.cn/", desc: "" },
  { id: 'nav037', name: "首义校区党委、首义校区综合管理办公室", cat: "行政部处", url: "https://sygwh.zuel.edu.cn/", desc: "" },
  { id: 'nav038', name: "发展规划与学科建设办公室", cat: "行政部处", url: "https://xkb.zuel.edu.cn", desc: "" },
  { id: 'nav039', name: "科学研究部、期刊管理中心", cat: "行政部处", url: "https://science.zuel.edu.cn", desc: "" },
  { id: 'nav040', name: "校友工作与社会合作部", cat: "行政部处", url: "https://xygzb.zuel.edu.cn/", desc: "" },
  { id: 'nav041', name: "国际交流部、港澳台办公室", cat: "行政部处", url: "https://gjc.zuel.edu.cn", desc: "交换项目与出访管理" },
  { id: 'nav042', name: "财务部", cat: "行政部处", url: "https://cwc.zuel.edu.cn/", desc: "缴费、报销、奖助发放" },
  { id: 'nav043', name: "资产管理部", cat: "行政部处", url: "https://zcc.zuel.edu.cn/", desc: "" },
  { id: 'nav044', name: "审计部", cat: "行政部处", url: "https://sjc.zuel.edu.cn/", desc: "" },
  { id: 'nav045', name: "采购与招投标管理中心", cat: "行政部处", url: "https://cgzx.zuel.edu.cn/", desc: "" },
  { id: 'nav046', name: "信息管理部", cat: "行政部处", url: "https://xxglb.zuel.edu.cn/", desc: "统一身份认证、校园网、邮箱服务" },
  { id: 'nav047', name: "校园建设部", cat: "行政部处", url: "https://xyjsb.zuel.edu.cn", desc: "" },
  { id: 'nav048', name: "后勤保障部", cat: "行政部处", url: "https://hqjt.zuel.edu.cn", desc: "宿舍报修、水电缴费" },
  { id: 'nav049', name: "MBA教育", cat: "学院与培养单位", url: "http://mba.zuel.edu.cn/", desc: "" },
  { id: 'nav050', name: "继续教育", cat: "学院与培养单位", url: "http://sce.zuel.edu.cn/", desc: "" },
  { id: 'nav051', name: "国际教育学院", cat: "学院与培养单位", url: "http://ies.zuel.edu.cn/", desc: "" },
  { id: 'nav052', name: "建行学院", cat: "学院与培养单位", url: "https://jhxy.zuel.edu.cn/", desc: "" },
  { id: 'nav053', name: "资产经营有限责任公司", cat: "学院与培养单位", url: "https://zcjygs.zuel.edu.cn", desc: "" },
  { id: 'nav054', name: "马克思主义学院", cat: "学院与培养单位", url: "https://mkszyxy.zuel.edu.cn", desc: "" },
  { id: 'nav055', name: "哲学院", cat: "学院与培养单位", url: "https://zxy.zuel.edu.cn", desc: "" },
  { id: 'nav056', name: "经济学院", cat: "学院与培养单位", url: "https://jjxy.zuel.edu.cn", desc: "" },
  { id: 'nav057', name: "财政税务学院", cat: "学院与培养单位", url: "https://csxy.zuel.edu.cn", desc: "" },
  { id: 'nav058', name: "金融学院", cat: "学院与培养单位", url: "https://finance.zuel.edu.cn", desc: "" },
  { id: 'nav059', name: "文澜学院", cat: "学院与培养单位", url: "https://wls.zuel.edu.cn", desc: "" },
  { id: 'nav060', name: "法学院", cat: "学院与培养单位", url: "https://law.zuel.edu.cn", desc: "" },
  { id: 'nav061', name: "法学实验教学中心", cat: "学院与培养单位", url: "https://fxsyzx.zuel.edu.cn", desc: "" },
  { id: 'nav062', name: "法律专业学位教育中心", cat: "学院与培养单位", url: "https://fszx.zuel.edu.cn", desc: "" },
  { id: 'nav063', name: "刑事司法学院", cat: "学院与培养单位", url: "https://cjs.zuel.edu.cn", desc: "" },
  { id: 'nav064', name: "纪检监察学院（国家治理学院）", cat: "学院与培养单位", url: "https://gjzlxy.zuel.edu.cn", desc: "" },
  { id: 'nav065', name: "知识产权学院", cat: "学院与培养单位", url: "https://iprcn.zuel.edu.cn", desc: "" },
  { id: 'nav066', name: "法与经济学院", cat: "学院与培养单位", url: "https://fyjjxy.zuel.edu.cn", desc: "" },
  { id: 'nav067', name: "工商管理学院", cat: "学院与培养单位", url: "https://gsxy.zuel.edu.cn", desc: "" },
  { id: 'nav068', name: "会计学院", cat: "学院与培养单位", url: "https://kjxy.zuel.edu.cn", desc: "" },
  { id: 'nav069', name: "会硕中心", cat: "学院与培养单位", url: "https://mpacc.zuel.edu.cn", desc: "" },
  { id: 'nav070', name: "公共管理学院", cat: "学院与培养单位", url: "https://ggglxy.zuel.edu.cn", desc: "" },
  { id: 'nav071', name: "MPA中心", cat: "学院与培养单位", url: "https://mpa.zuel.edu.cn", desc: "" },
  { id: 'nav072', name: "外国语学院", cat: "学院与培养单位", url: "https://wgyxy.zuel.edu.cn", desc: "" },
  { id: 'nav073', name: "新闻与文化传播学院", cat: "学院与培养单位", url: "https://xwcb.zuel.edu.cn", desc: "" },
  { id: 'nav074', name: "中韩新媒体学院", cat: "学院与培养单位", url: "https://zhxmt.zuel.edu.cn", desc: "" },
  { id: 'nav075', name: "统计与数学学院", cat: "学院与培养单位", url: "https://tsxy.zuel.edu.cn", desc: "" },
  { id: 'nav076', name: "信息工程学院", cat: "学院与培养单位", url: "https://xagx.zuel.edu.cn", desc: "" },
  { id: 'nav077', name: "体育部", cat: "学院与培养单位", url: "https://tyb.zuel.edu.cn", desc: "" },
  { id: 'nav078', name: "档案馆、校史馆", cat: "生活服务", url: "https://archive.zuel.edu.cn", desc: "" },
  { id: 'nav079', name: "校医院", cat: "生活服务", url: "https://xyy.zuel.edu.cn", desc: "门诊、体检、医保" },
  { id: 'nav080', name: "博物馆", cat: "生活服务", url: "http://museum.zuel.edu.cn", desc: "" },
  { id: 'nav081', name: "电子地图", cat: "生活服务", url: "https://gis.zuel.edu.cn", desc: "校内地图与导航" },
  { id: 'nav082', name: "学报", cat: "传媒与专题", url: "http://xuebao.zuel.edu.cn/", desc: "" },
  { id: 'nav083', name: "法商研究", cat: "传媒与专题", url: "http://fsyj.zuel.edu.cn/", desc: "" },
  { id: 'nav084', name: "新闻中心", cat: "传媒与专题", url: "https://wellan.zuel.edu.cn", desc: "" },
  { id: 'nav085', name: "教育基金会", cat: "传媒与专题", url: "http://fund.zuel.edu.cn", desc: "" },
  { id: 'nav086', name: "网络校报", cat: "传媒与专题", url: "https://zuel.ihwrm.com", desc: "" },
  { id: 'nav087', name: "校园微博", cat: "传媒与专题", url: "http://weibo.com/zuel", desc: "" },
];

export const PRESET_TEMPLATES: LibTemplateItem[] = [
  { id: 'tpl001', title: "学生请假准假条", tag: "日常事务", body: "请假条\n本人系XX学院XX专业XX班学生【姓名】（学号：XXXXXXXX），因【事由】，需请假【X】天，\n请假时间：X月X日至X月X日。离校期间联系方式：XXXXXXXXXXX，\n家长已知情（家长电话：XXXXXXXXXXX）。\n\n学生签名：              日期：\n辅导员意见：            签字：        日期：" },
  { id: 'tpl002', title: "谈心谈话记录", tag: "谈心谈话", body: "谈心谈话记录\n时间：        地点：        谈话对象：        方式：面谈/电话/线上\n\n一、谈话背景（为什么谈）：\n二、学生反映的主要情况：\n三、辅导员的意见与建议：\n四、后续跟进计划（何时再谈 / 是否上报）：\n\n谈话人签名：" },
  { id: 'tpl003', title: "主题班会策划案", tag: "班级建设", body: "主题班会策划案\n班会主题：        时间：        地点：        参与人员：\n\n一、班会目的：\n二、流程安排（含主持、发言、互动环节及时间分配）：\n三、需准备的材料 / PPT / 场地：\n四、预期效果与后续跟进：" },
  { id: 'tpl004', title: "家长沟通短信", tag: "家校沟通", body: "【家校沟通短信模板】\n尊敬的【学生姓名】家长：您好！我是XX学院XX班辅导员【姓名】。\n今天想与您沟通的事项是：【事项简述】。\n建议：【希望家长配合的事项】。\n如有疑问欢迎随时与我联系（电话：XXXXXXXXXXX）。感谢您的支持！" },
  { id: 'tpl005', title: "宿舍走访记录", tag: "走访排查", body: "宿舍走访记录\n走访时间：        楼栋-宿舍：        走访人：\n\n一、卫生与安全情况（违规电器 / 晚归 / 卫生）：\n二、学生思想与生活状态：\n三、发现的问题及处理：\n四、需复查事项：" },
  { id: 'tpl006', title: "心理关怀约谈提纲", tag: "心理关怀", body: "心理关怀约谈提纲（内部使用，注意保密）\n约谈对象：        时间：        缘由（学业/情感/家庭/人际/其他）：\n\n一、开场：近期状态如何？睡眠、食欲、上课情况？\n二、核心话题：发生了什么？持续多久？有没有寻求过帮助？\n三、风险评估：是否有自我伤害的念头？（如实记录原话）\n四、处置：一般关注 / 重点关注 / 转介心理中心（电话预约）\n五、后续：X 天内再次回访；必要时按学校流程联系家长。" },
  { id: 'tpl007', title: "困难认定谈话提纲", tag: "资助评优", body: "家庭经济困难认定谈话提纲\n\n一、家庭基本情况：家庭人口、主要收入来源、有无重大支出（医疗 / 多子女上学）。\n二、已享受的资助情况（助学贷款 / 助学金 / 勤工俭学）。\n三、本人在校消费情况沟通（是否与申报一致）。\n四、告知：认定流程、可申请的资助项目与诚信承诺要求。\n五、记录与签字。" },
  { id: 'tpl008', title: "奖学金推荐意见", tag: "资助评优", body: "奖学金推荐意见（辅导员用）\n【姓名】，XX学院XX专业XX班学生，学号XXXXXXXX。\n该生本学年综合测评排名 X/XX，学业排名 X/XX，无违纪记录。\n在校期间：【担任职务 / 获奖 / 志愿服务简述】。\n经班级民主评议与学院审核，同意推荐其参评【奖学金名称】。\n\n辅导员签名：            日期：" },
  { id: 'tpl009', title: "班会考勤与情况通报", tag: "班级建设", body: "【班会考勤与情况通报（群通知模板）】\n各位同学：X月X日「XXX」主题班会应到XX人，实到XX人。\n缺勤名单及原因：【名单】。无故缺勤的同学请于 X 日内向我说明情况。\n本次班会要点回顾：1. …  2. …  3. …" },
  { id: 'tpl010', title: "违纪情况谈话记录", tag: "谈心谈话", body: "违纪情况谈话记录\n时间：        地点：        当事学生：        在场人：\n\n一、事实经过（学生自述）：\n二、核实情况（监控 / 证人 / 其他材料）：\n三、告知：学校相关纪律规定、可能的处理程序与学生申诉权利。\n四、学生认识与表态：\n五、处理建议与上报安排：" },
  { id: 'tpl011', title: "就业进度提醒短信", tag: "就业", body: "【就业提醒短信模板】\n【姓名】同学你好，我是辅导员【姓名】。\n提醒你：【三方协议 / 就业推荐表 / 网签】的办理截止时间为 X月X日，请尽快登录【系统/平台】完成。\n如果求职中遇到困难，欢迎随时来办公室聊一聊，我们一起来想办法。" },
  { id: 'tpl012', title: "晚点名 / 查寝通知", tag: "日常事务", body: "【晚点名通知模板】\n各位同学：今晚 XX:XX 进行宿舍晚点名，请全体同学在宿舍等候，各宿舍长提前清点人数。\n因实习 / 请假不在校的同学，请提前向我报备所在位置与联系方式，逾期未报备将按晚归 / 未归处理。" },
];

// 三个企业微信机器人入口，链接与电脑版保持一致
export const BOT_ENTRIES: BotEntry[] = [
  {
    key: 'luxiaonan',
    title: 'AI 辅导员 · 鹿晓南',
    tag: '制度 · 流程 · 材料',
    url: "https://work.weixin.qq.com/wework_admin/common/openBotProfile/24e2c0d19f4e8fee5bcfc17372ce897e8b",
    qr: $r('app.media.qr_xiaolunan'),
    points: ['请假、销假、晚归报备等制度细则与办理流程', '奖助学金、困难认定的政策口径与申请材料', '考试、缓考、学籍等教务类常见问题']
  },
  {
    key: 'robot',
    title: '综合评定答疑机器人',
    tag: '综合测评 · 评奖评优',
    url: "https://work.weixin.qq.com/wework_admin/common/openBotProfile/24d1d5d6dbbc9966888e83992af4e857fc",
    qr: $r('app.media.qr_robot'),
    points: ['加分细则、材料要求、时间节点', '学生自己也能使用，重复的口径问答不必再找您', '有争议的判断，仍由您把关']
  },
  {
    key: 'xsgzzl',
    title: '学工工作助理',
    tag: '辅导员专用',
    url: "https://work.weixin.qq.com/wework_admin/common/openBotProfile/249890243394250fb32122a8eb23103ecc",
    qr: $r('app.media.qr_xsgzzl'),
    points: ['辅导员本职工作中的问题都可以问它', '答复更专业、更讲依据，适合核对口径、起草文本', '涉及具体学生的处置判断，仍由您决定']
  }
];
