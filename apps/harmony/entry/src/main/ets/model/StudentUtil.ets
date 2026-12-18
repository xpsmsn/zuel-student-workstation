// 学生记录的读取工具。列名归一规则、字段分组、导入与合并规则沿用电脑版的设计。

import { FieldEntry, GradeRecord, ImportPlan, ImportResult, SheetTable, StudentRecord } from './Types';
import { Pinyin } from './Pinyin';

export interface FieldGroup {
  name: string;
  keys: string[];
}

// 常用列的名称
export const KEY_NAME: string = '姓名';
export const KEY_NAME_ALT: string = '姓名1';
export const KEY_SID: string = '学号';
export const KEY_SID_ALT: string = '考生号';
export const KEY_CLASS: string = '班级';
export const KEY_POLITICS: string = '政治面貌';
export const KEY_OFFICER: string = '班委';
export const KEY_GENDER: string = '性别';
export const KEY_MAJOR: string = '专业';
export const KEY_DORM: string = '宿舍楼';
export const KEY_ETHNIC: string = '民族';
export const KEY_REMARK: string = '备注（保密）';

// 表头别名：不同系统对同一件事叫法不同，读入时归一。
// v1.5 起一类信息只留一个标准名：手机号 / 联系电话 / 电话 → 学生电话，
// 身份证件号 / 身份证号 → 证件号码，父亲电话 → 家长电话、母亲电话 → 家庭电话。
// 旧名字都留在别名表里，老文件照样能导入；同一名学生里两列归一后撞车时保留第一个非空值。
const FIELD_ALIAS_PAIRS: string[][] = [
  ['班干部', '班委'],
  ['班级委员', '班委'],
  ['班级职务', '班委'],
  ['职务', '班委'],
  ['担任职务', '班委'],
  ['学号/职工号', '学号'],
  ['学号（职工号）', '学号'],
  ['学号(职工号)', '学号'],
  ['职工号', '学号'],
  ['姓名1', '姓名'],
  // v1.5：一类信息一个标准名，旧写法全部收进别名
  ['手机号', '学生电话'],
  ['联系电话', '学生电话'],
  ['电话', '学生电话'],
  ['手机', '学生电话'],
  ['家长联系方式', '家庭电话'],   // 与电脑端 v2.8.0 同口径：这是第二联系人，不是家长本人
  ['父亲电话', '家长电话'],
  ['家长手机', '家长电话'],
  ['家庭联系方式', '家庭电话'],
  ['住宅电话', '家庭电话'],
  ['第二家长电话', '家庭电话'],
  ['母亲电话', '家庭电话'],
  ['母亲手机', '家庭电话'],
  ['监护人电话', '家庭电话'],
  ['监护人手机', '家庭电话'],
  ['第二联系人电话', '家庭电话'],
  ['床位', '床位号'],
  ['身份证件号', '证件号码'],
  ['身份证号', '证件号码'],
  ['身份证', '证件号码'],
  ['在籍状态', '学籍状态'],
  ['预计毕业年份', '预计毕业时间'],
  ['预计毕业日期', '预计毕业时间'],
  ['入学时间', '入学年月'],
  ['学院', '院系'],
  ['所在院系', '院系'],
  ['邮箱', '电子信箱'],
  ['电子邮箱', '电子信箱'],
  ['行政班', '班级'],
  ['家庭住址', '家庭地址'],
  ['户籍所在地', '户口所在地'],
  ['户口性质', '入学前户口性质'],
  ['走读', '外宿情况'],
  ['备注', '备注（保密）'],
  ['辅导员', '管理老师'],
  ['班主任', '管理老师']
];

// 字段分组：全部列原样保留，详情页按用途归类展示。
const FIELD_GROUPS: FieldGroup[] = [
  { name: '身份与学籍', keys: ['考生号', '通知书编号', '籍贯', '港澳台侨', '学生类别', '培养层次', '现在年级',
    '学制', '入学年月', '预计毕业时间', '预计毕业年份', '预计毕业日期', '学籍状态', '在籍状态', '是否在校',
    '毕业学校'] },
  { name: '院系与班级', keys: ['管理老师', '校区'] },
  { name: '联系方式', keys: ['电子信箱', 'QQ号', '微信号'] },
  { name: '家庭与户籍', keys: ['户口所在地', '入学前户口性质', '录取通知书邮寄地址'] },
  { name: '住宿信息', keys: ['住宿地址', '室友', '外宿情况'] },
  { name: '在校表现', keys: ['班委', '挂科情况', '转专业报名', '转专业意向'] }
];

/* 电脑端 v2.8.0 起这几列不再进详情页：老数据原样留档、导出里还在，只是不展示。
   手机端同步过来同样不展示，否则两端翻同一个人看到的字段对不上。
   「加权平均成绩」不在此列 —— 手机端的名次和排序要靠它。 */
export const RETIRED_KEYS: string[] = ['军训备注', '国际班报名', '专业排名', '年级排名'];

/* 评选那几列：电脑端已经从学生详情移到「评选」页，手机端不办评选。
   同步入口会直接丢掉它们，但「从备份文件恢复」不走同步，会漏进来，
   所以展示层再兜一道 —— 数据还在，只是不在档案里堆一排看不懂的分数。 */
export const AWARD_HIDDEN_KEYS: string[] = ['总成绩', '知识水平评价', '智力水平评价', '基本素质评价', '能力评价',
  '科研创新B1', '专业技能B2', '文体特长B3', '社会工作B4', '社会实践B5',
  'B1科研创新', 'B2专业技能', 'B3文体特长', 'B4社会工作', 'B5社会实践',
  '志愿', '志愿顺序', '推荐奖学金', '体测成绩'];

// 把表头归一：去掉首尾空白，按别名表替换
export function normalizeHeader(raw: string): string {
  const k: string = raw.trim();
  const squashed: string = k.replace(/\s+/g, '');
  for (let i = 0; i < FIELD_ALIAS_PAIRS.length; i++) {
    const pair = FIELD_ALIAS_PAIRS[i];
    if (pair[0] === k || pair[0] === squashed) {
      return pair[1];
    }
  }
  if (squashed !== k) {
    return squashed;
  }
  return k;
}

// 把老列名一次性改成标准名（v1.5）。同一名学生里两列归并成一列时，保留第一个非空值。
// 返回是否发生过改动，调用方据此决定要不要存盘。
export function migrateFieldKeys(students: StudentRecord[]): boolean {
  let changed: boolean = false;
  for (let i = 0; i < students.length; i++) {
    const s: StudentRecord = students[i];
    const out: FieldEntry[] = [];
    const pos: Map<string, number> = new Map();
    for (let j = 0; j < s.fields.length; j++) {
      const oldKey: string = s.fields[j].key;
      const newKey: string = normalizeHeader(oldKey);
      const value: string = s.fields[j].value;
      if (newKey !== oldKey) {
        changed = true;
      }
      const idx: number | undefined = pos.get(newKey);
      if (idx !== undefined) {
        const at: number = idx as number;
        if (out[at].value.length === 0 && value.length > 0) {
          const merged: FieldEntry = { key: newKey, value: value };
          out[at] = merged;
        }
        continue;
      }
      pos.set(newKey, out.length);
      const entry: FieldEntry = { key: newKey, value: value };
      out.push(entry);
    }
    s.fields = out;
  }
  return changed;
}

// 读取一名学生的某一列，没有这一列或内容为空时返回空字符串
export function fieldValue(s: StudentRecord, key: string): string {
  for (let i = 0; i < s.fields.length; i++) {
    if (s.fields[i].key === key) {
      return s.fields[i].value;
    }
  }
  return '';
}

// 写入一名学生的某一列，没有这一列时新建
export function setFieldValue(s: StudentRecord, key: string, value: string): void {
  // 列表、详情标题、室友标签、宿舍页、搜索读的都是 s.name，
  // 只写 fields 会让这几处继续显示旧名字
  if (key === '姓名') {
    s.name = value;
  }
  for (let i = 0; i < s.fields.length; i++) {
    if (s.fields[i].key === key) {
      s.fields[i].value = value;
      return;
    }
  }
  const entry: FieldEntry = { key: key, value: value };
  s.fields.push(entry);
}

// 是否重点关注
export function isStar(s: StudentRecord): boolean {
  return s.star === true;
}

// 政治面貌的简称，用在列表里
export function politicsShort(value: string): string {
  if (value === '中共党员') {
    return '党员';
  }
  if (value === '中共预备党员') {
    return '预备党员';
  }
  if (value === '共青团员') {
    return '团员';
  }
  return value;
}

// 一名学生不及格的门数。成绩表里没有这一项时按 0 处理。
export function failedCount(grades: GradeRecord[], sid: string): number {
  const fields: FieldEntry[] = gradesOf(grades, sid);
  for (let i = 0; i < fields.length; i++) {
    if (fields[i].key === '不及格门数' || fields[i].key === '不及格课程数') {
      const n: number = Number(fields[i].value);
      return Number.isFinite(n) && n > 0 ? Math.floor(n) : 0;
    }
  }
  return 0;
}

export const KEY_GRADE: string = '加权平均成绩';

// 排序方式
export const SORT_CLASS: string = 'class';
export const SORT_GRADE: string = 'grade';
export const SORT_MAJOR: string = 'major';
export const SORT_SID: string = 'sid';
export const SORT_NAME: string = 'name';

// 加权平均成绩的原始写法（如「85.32」），没有成绩时为空字符串
export function gradeText(grades: GradeRecord[], sid: string): string {
  const fields: FieldEntry[] = gradesOf(grades, sid);
  for (let i = 0; i < fields.length; i++) {
    if (fields[i].key === KEY_GRADE) {
      return fields[i].value;
    }
  }
  return '';
}

// 加权平均成绩的数值，没有成绩或不是数字时返回 -1
export function gradeValue(grades: GradeRecord[], sid: string): number {
  const text: string = gradeText(grades, sid);
  // 空字符串会被当成 0，这里先排除，否则没有成绩的学生会被排到最后并占一个名次
  if (text.trim().length === 0) {
    return -1;
  }
  const n: number = Number(text);
  return Number.isFinite(n) ? n : -1;
}

// 每名学生的加权平均成绩名次，按全部有成绩的学生从高到低排列，同分同名次。没有成绩的学生不在其中。
export function buildRanks(students: StudentRecord[], grades: GradeRecord[]): Map<string, number> {
  const sids: string[] = [];
  const values: number[] = [];
  for (let i = 0; i < students.length; i++) {
    const v: number = gradeValue(grades, students[i].sid);
    if (v >= 0) {
      sids.push(students[i].sid);
      values.push(v);
    }
  }
  // 选择排序：人数不多，直接从高到低排
  const order: number[] = [];
  for (let i = 0; i < sids.length; i++) {
    order.push(i);
  }
  for (let i = 0; i < order.length; i++) {
    let best: number = i;
    for (let j = i + 1; j < order.length; j++) {
      if (values[order[j]] > values[order[best]]) {
        best = j;
      }
    }
    const tmp: number = order[i];
    order[i] = order[best];
    order[best] = tmp;
  }
  const out: Map<string, number> = new Map<string, number>();
  let rank: number = 0;
  let last: number = -1;
  for (let i = 0; i < order.length; i++) {
    const v: number = values[order[i]];
    if (i === 0 || v !== last) {
      rank = i + 1;
      last = v;
    }
    out.set(sids[order[i]], rank);
  }
  return out;
}

// 按某一列（如专业）分组，各组内部再按加权平均成绩排名。没有成绩的学生不进名次表。
export function groupRanks(students: StudentRecord[], grades: GradeRecord[], keyField: string): Map<string, number> {
  const keys: string[] = [];
  for (let i = 0; i < students.length; i++) {
    const k: string = fieldValue(students[i], keyField);
    if (keys.indexOf(k) < 0) {
      keys.push(k);
    }
  }
  const out: Map<string, number> = new Map<string, number>();
  for (let g = 0; g < keys.length; g++) {
    const sub: StudentRecord[] = students.filter((s: StudentRecord): boolean => fieldValue(s, keyField) === keys[g]);
    const ranks: Map<string, number> = buildRanks(sub, grades);
    ranks.forEach((rank: number, sid: string): void => {
      out.set(sid, rank);
    });
  }
  return out;
}

// 一组学生里有成绩的人数
export function gradedCount(list: StudentRecord[], grades: GradeRecord[]): number {
  let n: number = 0;
  for (let i = 0; i < list.length; i++) {
    if (gradeValue(grades, list[i].sid) >= 0) {
      n++;
    }
  }
  return n;
}

// 按指定方式给学生排序，不改动原名单。按班级排序时保持名单原有顺序。
export function sortStudents(list: StudentRecord[], sort: string, grades: GradeRecord[]): StudentRecord[] {
  const out: StudentRecord[] = list.slice();
  if (sort === SORT_GRADE) {
    // 有成绩的按成绩从高到低排在前，没有成绩的按原顺序排在后
    const withGrade: StudentRecord[] = [];
    const withoutGrade: StudentRecord[] = [];
    for (let i = 0; i < out.length; i++) {
      if (gradeValue(grades, out[i].sid) >= 0) {
        withGrade.push(out[i]);
      } else {
        withoutGrade.push(out[i]);
      }
    }
    for (let i = 0; i < withGrade.length; i++) {
      let best: number = i;
      for (let j = i + 1; j < withGrade.length; j++) {
        if (gradeValue(grades, withGrade[j].sid) > gradeValue(grades, withGrade[best].sid)) {
          best = j;
        }
      }
      const tmp: StudentRecord = withGrade[i];
      withGrade[i] = withGrade[best];
      withGrade[best] = tmp;
    }
    return withGrade.concat(withoutGrade);
  }
  if (sort === SORT_SID) {
    out.sort((a: StudentRecord, b: StudentRecord): number => {
      return a.sid < b.sid ? -1 : (a.sid > b.sid ? 1 : 0);
    });
    return out;
  }
  if (sort === SORT_NAME) {
    // 按拼音排列，拼音相同的按学号
    out.sort((a: StudentRecord, b: StudentRecord): number => {
      const ka: string = Pinyin.key(a.name) + ' ' + a.sid;
      const kb: string = Pinyin.key(b.name) + ' ' + b.sid;
      return ka < kb ? -1 : (ka > kb ? 1 : 0);
    });
    return out;
  }
  return out;
}

export function hasGrade(grades: GradeRecord[], sid: string): boolean {
  return gradesOf(grades, sid).length > 0;
}

// 名单里某一列出现过的全部取值，按名单里的先后顺序
export function distinctValues(students: StudentRecord[], key: string): string[] {
  const out: string[] = [];
  for (let i = 0; i < students.length; i++) {
    const v: string = fieldValue(students[i], key);
    if (v.length > 0 && out.indexOf(v) < 0) {
      out.push(v);
    }
  }
  return out;
}

// 列表的筛选条件，全部来自「筛选」面板。
// 每一项都可以选多个值，选中的值之间是「或」的关系，不同项之间是「与」的关系；列表为空表示不限。
export interface StudentFilter {
  cls: string[];
  major: string[];
  gender: string[];
  politics: string[];
  dorm: string[];
  ethnic: string[];
  gradeState: string[];
  star: boolean;
  remark: boolean;
}

export function emptyFilter(): StudentFilter {
  return { cls: [], major: [], gender: [], politics: [], dorm: [], ethnic: [], gradeState: [], star: false,
    remark: false };
}

// 某一项里有没有选中这个值
function hit(list: string[], value: string): boolean {
  return list.indexOf(value) >= 0;
}

// 「筛选」面板里已选的条件个数
export function advancedCount(f: StudentFilter): number {
  let n: number = 0;
  if (f.cls.length > 0) {
    n++;
  }
  if (f.major.length > 0) {
    n++;
  }
  if (f.gender.length > 0) {
    n++;
  }
  if (f.politics.length > 0) {
    n++;
  }
  if (f.dorm.length > 0) {
    n++;
  }
  if (f.ethnic.length > 0) {
    n++;
  }
  if (f.gradeState.length > 0) {
    n++;
  }
  if (f.star) {
    n++;
  }
  if (f.remark) {
    n++;
  }
  return n;
}

// 判断一名学生是否符合全部筛选条件
export function matchStudent(s: StudentRecord, grades: GradeRecord[], f: StudentFilter): boolean {
  if (f.star && !isStar(s)) {
    return false;
  }
  if (f.remark && !hasRemark(s)) {
    return false;
  }
  if (f.cls.length > 0 && !hit(f.cls, fieldValue(s, KEY_CLASS))) {
    return false;
  }
  if (f.major.length > 0 && !hit(f.major, fieldValue(s, KEY_MAJOR))) {
    return false;
  }
  if (f.gender.length > 0 && !hit(f.gender, fieldValue(s, KEY_GENDER))) {
    return false;
  }
  if (f.politics.length > 0 && !hit(f.politics, fieldValue(s, KEY_POLITICS))) {
    return false;
  }
  if (f.dorm.length > 0 && !hit(f.dorm, fieldValue(s, KEY_DORM))) {
    return false;
  }
  if (f.ethnic.length > 0) {
    const ethnic: string = fieldValue(s, KEY_ETHNIC);
    if (ethnic.length === 0) {
      return false;
    }
    if (!hit(f.ethnic, ethnic === '汉族' ? '汉族' : '少数民族')) {
      return false;
    }
  }
  if (f.gradeState.length > 0) {
    const failed: number = failedCount(grades, s.sid);
    let ok: boolean = false;
    if (hit(f.gradeState, '没有成绩') && !hasGrade(grades, s.sid)) {
      ok = true;
    }
    if (hit(f.gradeState, '不及格 1 门') && failed === 1) {
      ok = true;
    }
    if (hit(f.gradeState, '不及格 2 门及以上') && failed >= 2) {
      ok = true;
    }
    if (!ok) {
      return false;
    }
  }
  return true;
}

export function isOfficer(s: StudentRecord): boolean {
  return fieldValue(s, KEY_OFFICER).length > 0;
}

export function hasRemark(s: StudentRecord): boolean {
  return fieldValue(s, KEY_REMARK).length > 0;
}

// 按电脑版的分组返回某位学生的全部列；不属于任何分组的列放在最后。
// 返回的是「显示名称 → 内容」的列表。
export function groupedFields(s: StudentRecord): FieldEntry[] {
  const used: boolean[] = new Array<boolean>(s.fields.length);
  const out: FieldEntry[] = [];
  for (let g = 0; g < FIELD_GROUPS.length; g++) {
    let wroteTitle = false;
    const keys = FIELD_GROUPS[g].keys;
    for (let k = 0; k < keys.length; k++) {
      const value: string = fieldValue(s, keys[k]);
      if (value.length === 0) {
        continue;
      }
      for (let i = 0; i < s.fields.length; i++) {
        if (s.fields[i].key === keys[k]) {
          used[i] = true;
        }
      }
      if (!wroteTitle) {
        const title: FieldEntry = { key: '分组', value: FIELD_GROUPS[g].name };
        out.push(title);
        wroteTitle = true;
      }
      const item: FieldEntry = { key: keys[k], value: value };
      out.push(item);
    }
  }
  // 备注在详情页上方单独显示；旧的关注标签不再显示，已换成「重点关注」开关
  for (let i = 0; i < s.fields.length; i++) {
    if (!used[i] && s.fields[i].value.length > 0 && s.fields[i].key !== KEY_REMARK && s.fields[i].key !== '关注标签') {
      out.push(s.fields[i]);
    }
  }
  return out;
}

// 表格转成学生记录的结果：list 是有效的记录，skippedRows 是因为没有学号而不导入的行（表格里的行号）
export interface TableStudents {
  list: StudentRecord[];
  skippedRows: number[];
}

// 成绩表的列名，与电脑版一致。表里出现两列或以上就认作成绩表。
const GRADE_COL_KEYS: string[] = ['加权平均成绩', '平均学分绩点', '学业成绩', '平均分', '总分', '所得学分', '课程门数',
  '不及格门数', '专业排名', '排名'];

// 判断一张表是不是成绩表
export function isGradeSheet(table: SheetTable): boolean {
  let hit: number = 0;
  for (let i = 0; i < table.header.length; i++) {
    if (GRADE_COL_KEYS.indexOf(normalizeHeader(table.header[i])) >= 0) {
      hit++;
    }
  }
  return hit >= 2;
}

// 学号被表格存成科学计数法（如 2.024211E+11）时还原成完整数字，否则和已有学生对不上。
// 只处理位数足够长的，避免误改其他数字。
export function normalizeSid(raw: string): string {
  const s: string = raw.trim();
  const m: RegExpMatchArray | null = s.match(/^([+-]?)(\d+)(?:\.(\d+))?[eE]([+-]?\d+)$/);
  if (!m) {
    return s;
  }
  const digits: string = m[2] + (m[3] ? m[3] : '');
  const point: number = m[2].length + Number(m[4]);
  let out: string = '';
  if (point <= 0) {
    out = '0.' + '0'.repeat(-point) + digits;
  } else if (point >= digits.length) {
    out = digits + '0'.repeat(point - digits.length);
  } else {
    out = digits.substring(0, point) + '.' + digits.substring(point);
  }
  const bare: string = out.replace('.', '').replace(/^0+/, '');
  if (bare.length < 6 || bare.length > 20) {
    return s;
  }
  return m[1] + bare;
}

// 把表格的表头归一，空表头用「列N」代替
function normalizedHeader(table: SheetTable): string[] {
  const header: string[] = [];
  for (let c = 0; c < table.header.length; c++) {
    const h: string = normalizeHeader(table.header[c]);
    header.push(h.length > 0 ? h : '列' + (c + 1));
  }
  return header;
}

// 第 r 条数据行在表格里的行号
function excelRowNo(table: SheetTable, r: number): number {
  return r < table.rowNos.length ? table.rowNos[r] : r + 2;
}

// 把读出的表格转换成学生记录。规则与电脑版一致：
// 只按学号认人；学号和姓名都没有的行（合计行、说明行）直接忽略；有姓名但没有学号的行不导入，记下行号。
export function studentsFromTable(table: SheetTable): TableStudents {
  const out: TableStudents = { list: [], skippedRows: [] };
  const header: string[] = normalizedHeader(table);
  for (let r = 0; r < table.rows.length; r++) {
    const row: string[] = table.rows[r];
    const fields: FieldEntry[] = [];
    let hasContent: boolean = false;
    for (let c = 0; c < header.length && c < row.length; c++) {
      const v: string = row[c];
      if (v.length > 0) {
        hasContent = true;
        const entry: FieldEntry = { key: header[c], value: v };
        fields.push(entry);
      }
    }
    if (!hasContent) {
      continue;
    }
    const s: StudentRecord = {
      sid: '',
      name: '',
      fields: fields,
      star: false
    };
    s.name = fieldValue(s, KEY_NAME) || fieldValue(s, KEY_NAME_ALT);
    s.sid = normalizeSid(fieldValue(s, KEY_SID));
    if (s.sid.length === 0 && s.name.length === 0) {
      continue;
    }
    if (s.sid.length === 0) {
      out.skippedRows.push(excelRowNo(table, r));
      continue;
    }
    out.list.push(s);
  }
  return out;
}

// 把成绩表转换成成绩记录。学号用于对应到学生；姓名、班级只用于核对，不保存。
export function gradesFromTable(table: SheetTable): TableStudents {
  const out: TableStudents = { list: [], skippedRows: [] };
  const header: string[] = normalizedHeader(table);
  for (let r = 0; r < table.rows.length; r++) {
    const row: string[] = table.rows[r];
    const fields: FieldEntry[] = [];
    let sid: string = '';
    let hasName: boolean = false;
    for (let c = 0; c < header.length && c < row.length; c++) {
      const v: string = row[c];
      if (v.length === 0) {
        continue;
      }
      if (header[c] === KEY_SID) {
        sid = normalizeSid(v);
      } else if (header[c] === KEY_NAME || header[c] === KEY_NAME_ALT) {
        hasName = true;
      } else if (header[c] !== KEY_CLASS) {
        const entry: FieldEntry = { key: header[c], value: v };
        fields.push(entry);
      }
    }
    // 学号和姓名都没有的行是合计行、说明行，直接忽略
    if (sid.length === 0 && !hasName) {
      continue;
    }
    if (sid.length === 0) {
      out.skippedRows.push(excelRowNo(table, r));
      continue;
    }
    if (fields.length === 0) {
      continue;
    }
    const g: StudentRecord = { sid: sid, name: '', fields: fields, star: false };
    out.list.push(g);
  }
  return out;
}

// 导入前先算出这次会发生什么，给用户确认
export function buildImportPlan(table: SheetTable, existing: StudentRecord[], grades: GradeRecord[]): ImportPlan {
  const isGrade: boolean = isGradeSheet(table);
  const parsed: TableStudents = isGrade ? gradesFromTable(table) : studentsFromTable(table);
  const plan: ImportPlan = {
    isGrade: isGrade,
    total: parsed.list.length,
    added: 0,
    updated: 0,
    skippedRows: parsed.skippedRows,
    unmatchedRows: [],
    withoutGrade: 0,
    fields: [],
    students: [],
    grades: []
  };
  if (parsed.list.length > 0) {
    const seen: string[] = [];
    for (let i = 0; i < parsed.list[0].fields.length; i++) {
      const k: string = parsed.list[0].fields[i].key;
      if (seen.indexOf(k) < 0) {
        seen.push(k);
        plan.fields.push(k);
      }
    }
  }
  if (isGrade) {
    const gradeSids: string[] = [];
    for (let g = 0; g < grades.length; g++) {
      gradeSids.push(grades[g].sid);
    }
    const rowOfSid: string[] = [];
    for (let i = 0; i < parsed.list.length; i++) {
      const g: StudentRecord = parsed.list[i];
      let matched: boolean = false;
      for (let j = 0; j < existing.length; j++) {
        if (existing[j].sid === g.sid) {
          matched = true;
          break;
        }
      }
      if (!matched) {
        plan.unmatchedRows.push(rowNumberOfGrade(table, g.sid));
        continue;
      }
      if (rowOfSid.indexOf(g.sid) >= 0) {
        continue;
      }
      rowOfSid.push(g.sid);
      plan.grades.push({ sid: g.sid, fields: g.fields });
      if (gradeSids.indexOf(g.sid) >= 0) {
        plan.updated++;
      } else {
        plan.added++;
      }
    }
    // 导入之后仍然没有成绩的学生数
    for (let j = 0; j < existing.length; j++) {
      if (gradeSids.indexOf(existing[j].sid) < 0 && rowOfSid.indexOf(existing[j].sid) < 0) {
        plan.withoutGrade++;
      }
    }
  } else {
    plan.students = parsed.list;
    for (let i = 0; i < parsed.list.length; i++) {
      let matched: boolean = false;
      for (let j = 0; j < existing.length; j++) {
        if (existing[j].sid === parsed.list[i].sid) {
          matched = true;
          break;
        }
      }
      if (matched) {
        plan.updated++;
      } else {
        plan.added++;
      }
    }
  }
  return plan;
}

// 某个学号的成绩在表格里的行号（用于提示「第几行的学号不在名单里」）
function rowNumberOfGrade(table: SheetTable, sid: string): number {
  const header: string[] = normalizedHeader(table);
  for (let r = 0; r < table.rows.length; r++) {
    for (let c = 0; c < header.length && c < table.rows[r].length; c++) {
      if (header[c] === KEY_SID && normalizeSid(table.rows[r][c]) === sid) {
        return excelRowNo(table, r);
      }
    }
  }
  return 0;
}

// 读取一名学生的成绩，没有成绩时返回空列表
export function gradesOf(grades: GradeRecord[], sid: string): FieldEntry[] {
  for (let i = 0; i < grades.length; i++) {
    if (grades[i].sid === sid) {
      return grades[i].fields;
    }
  }
  return [];
}

// 把一批学生并入现有名单。只按学号匹配：学号相同的逐项合并，其余新增。
export function mergeStudents(existing: StudentRecord[], incoming: StudentRecord[]): ImportResult {
  const result: ImportResult = { added: 0, updated: 0 };
  for (let i = 0; i < incoming.length; i++) {
    const s: StudentRecord = incoming[i];
    let replaced: boolean = false;
    if (s.sid.length > 0) {
      for (let j = 0; j < existing.length; j++) {
        if (existing[j].sid === s.sid) {
          // 逐项合并，规则与电脑版一致：表格里有内容的项更新，空着的项和表里没有的列保留；
          // 辅导员备注是本机填写的，永不被表格覆盖。
          const merged: StudentRecord = existing[j];
          if (s.name.length > 0) {
            merged.name = s.name;
          }
          for (let f = 0; f < s.fields.length; f++) {
            const key: string = s.fields[f].key;
            if (s.fields[f].value.length > 0 && key !== KEY_REMARK) {
              setFieldValue(merged, key, s.fields[f].value);
            }
          }
          replaced = true;
          result.updated++;
          break;
        }
      }
    }
    if (!replaced) {
      const copy: StudentRecord = { sid: s.sid, name: s.name, fields: s.fields.slice(), star: false };
      existing.push(copy);
      result.added++;
    }
  }
  return result;
}

// 详情页直接展示的核心字段（按展示顺序）。其余字段收进「更多信息」。
export const CORE_KEYS: string[] = ['姓名', '学号', '性别', '出生日期', '证件号码', '民族', '政治面貌',
  '院系', '专业', '班级', '学生电话', '家长电话', '家庭电话', '家长姓名', '生源地', '家庭地址', '宿舍楼', '房间号'];

// 核心字段里，顶部已经显示过的，不再在列表里重复
export const CORE_HEAD_KEYS: string[] = ['姓名', '学号', '专业', '班级'];

// 住宿相关：详情页单独一块显示，不算进「更多信息」
export const DORM_FIELD_KEYS: string[] = ['宿舍', '宿舍楼', '房间号', '床位', '床位号', '住宿地址', '室友', '外宿情况',
  '外宿'];

export function coreFields(s: StudentRecord): FieldEntry[] {
  const out: FieldEntry[] = [];
  for (let i = 0; i < CORE_KEYS.length; i++) {
    const v: string = fieldValue(s, CORE_KEYS[i]);
    if (v.length === 0) {
      continue;
    }
    out.push({ key: CORE_KEYS[i], value: v });
  }
  return out;
}

export function moreFields(s: StudentRecord): FieldEntry[] {
  const out: FieldEntry[] = [];
  const known: string[] = [];
  for (let g = 0; g < FIELD_GROUPS.length; g++) {
    const gkeys: string[] = FIELD_GROUPS[g].keys;
    const items: FieldEntry[] = [];
    for (let k = 0; k < gkeys.length; k++) {
      known.push(gkeys[k]);
      if (CORE_KEYS.indexOf(gkeys[k]) >= 0 || DORM_FIELD_KEYS.indexOf(gkeys[k]) >= 0) {
        continue;
      }
      const v: string = fieldValue(s, gkeys[k]);
      if (v.length === 0) {
        continue;
      }
      items.push({ key: gkeys[k], value: v });
    }
    if (items.length > 0) {
      out.push({ key: '分组', value: FIELD_GROUPS[g].name });
      for (let i = 0; i < items.length; i++) {
        out.push(items[i]);
      }
    }
  }
  // 表格里没有的、自己补录的字段统一放最后
  const extra: FieldEntry[] = [];
  for (let i = 0; i < s.fields.length; i++) {
    const f: FieldEntry = s.fields[i];
    if (f.value.length === 0 || f.key === KEY_REMARK || f.key === '关注标签') {
      continue;
    }
    if (known.indexOf(f.key) >= 0 || CORE_KEYS.indexOf(f.key) >= 0 || DORM_FIELD_KEYS.indexOf(f.key) >= 0) {
      continue;
    }
    if (f.key === '分组') {
      continue;
    }
    if (RETIRED_KEYS.indexOf(f.key) >= 0) {
      continue;
    }
    if (AWARD_HIDDEN_KEYS.indexOf(f.key) >= 0) {
      continue;
    }
    extra.push({ key: f.key, value: f.value });
  }
  if (extra.length > 0) {
    out.push({ key: '分组', value: '自己补的' });
    for (let i = 0; i < extra.length; i++) {
      out.push(extra[i]);
    }
  }
  return out;
}
