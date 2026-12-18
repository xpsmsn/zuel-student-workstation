// 与电脑版工作台的数据桥。
//
// 电脑版的数据文件是 workstation-data.json，结构为：
//   { batches: [ { id, name, importedAt, students: [ {「姓名」: …, 「学号」: … } ], grades: [ … ] } ],
//     activeBatchId: '…', todos: […], … }
// 学生的每一项都是表格里的原始中文列名，成绩单独一份、按「学号」对应。
//
// 这里只做「读」：把电脑版文件解析成手机端的 StudentRecord / GradeRecord。
// 不做「写」——回传电脑推荐走 Excel（电脑版的导入是按表格设计的），
// 直接改写电脑的 json 会连带影响批次、评优、模板等本机独有的数据，风险更高。
//
// 约定：
//   1. 只导入当前批次（activeBatchId 指向的那一批），不做多批次合并；
//   2. 以「学号」为唯一标识，重复学号后出现的覆盖先出现的；
//   3. 没有学号的行跳过，并计数回报；
//   4. 成绩里出现、名单里没有的学号跳过并计数；
//   5. 重点关注、辅导员备注属于本机数据：同一学号的原值保留，不被电脑端覆盖。

import { FieldEntry, GradeRecord, StudentRecord } from './Types';
import { fieldValue, normalizeHeader, setFieldValue } from './StudentUtil';

// 成绩表里的列。电脑版的 grades 条目只带这些列和学号。
const GRADE_KEYS: string[] = ['排名', '平均学分绩点', '课程门数', '不及格门数', '平均分', '总分', '所得学分', '加权平均成绩'];

// 只声明用得到的字段，其余字段（批次模式、来源文件等）不参与导入。
interface DesktopBatch {
  id?: string;
  name?: string;
  importedAt?: string;
  students?: Record<string, string>[];
  grades?: Record<string, string>[];
}

interface DesktopFile {
  batches?: DesktopBatch[];
  activeBatchId?: string;
}

export interface DesktopParseResult {
  ok: boolean;
  message: string;
  // 批次信息，用于让用户确认「导的是哪一份」
  batchName: string;
  importedAt: string;
  students: StudentRecord[];
  grades: GradeRecord[];
  // 没有学号、跳过的行数
  skipped: number;
  // 学号重复、后者覆盖前者的次数
  duplicates: number;
  // 成绩里有、名单里没有的学号数
  gradeOnly: number;
  // 实际写入的列数（去重后的列名数量）
  fieldCount: number;
  // 手机上改过、这次还原回来的列数
  keptEdits: number;
}

function emptyResult(message: string): DesktopParseResult {
  return {
    ok: false,
    message: message,
    batchName: '',
    importedAt: '',
    students: [],
    grades: [],
    skipped: 0,
    duplicates: 0,
    gradeOnly: 0,
    fieldCount: 0,
    keptEdits: 0
  };
}

// 取一行里的某几列中的第一个非空值
function pick(row: Record<string, string>, keys: string[]): string {
  for (let i = 0; i < keys.length; i++) {
    const v: string = row[keys[i]];
    if (v === undefined || v === null) {
      continue;
    }
    const s: string = String(v).trim();
    if (s.length > 0) {
      return s;
    }
  }
  return '';
}

// 单元格转文字，空值返回空字符串
function cellText(v: string): string {
  if (v === undefined || v === null) {
    return '';
  }
  return String(v).trim();
}

// 解析电脑版数据文件。existing 用于保留本机设置的重点关注与备注。
export function parseDesktopData(raw: string, existing: StudentRecord[],
  edits?: Record<string, string[]>): DesktopParseResult {
  if (raw.length < 10) {
    return emptyResult('文件是空的');
  }
  let root: DesktopFile;
  try {
    root = JSON.parse(raw) as DesktopFile;
  } catch (err) {
    return emptyResult('这个文件不是有效的 JSON');
  }
  if (!root || !Array.isArray(root.batches) || root.batches.length === 0) {
    return emptyResult('这个文件里没有学生批次，应该选电脑版导出的 workstation-data.json');
  }

  // 只取当前批次
  let batch: DesktopBatch = root.batches[0];
  const activeId: string = root.activeBatchId === undefined ? '' : root.activeBatchId;
  if (activeId.length > 0) {
    for (let i = 0; i < root.batches.length; i++) {
      const b: DesktopBatch = root.batches[i];
      if (b.id === activeId) {
        batch = b;
        break;
      }
    }
  }

  const rows: Record<string, string>[] = batch.students === undefined ? [] : batch.students;
  if (rows.length === 0) {
    return emptyResult('这个批次里没有学生，可能还没在电脑上导入名单');
  }

  // 本机已有的重点关注、备注，按学号先记下来
  const keepStar: Map<string, boolean> = new Map();
  const keepRemark: Map<string, string> = new Map();
  // 本机改过的列，还原时要用手机上的旧值
  const oldBySid: Map<string, StudentRecord> = new Map();
  for (let i = 0; i < existing.length; i++) {
    const s: StudentRecord = existing[i];
    oldBySid.set(s.sid, s);
    if (s.star) {
      keepStar.set(s.sid, true);
    }
    for (let j = 0; j < s.fields.length; j++) {
      if (s.fields[j].key === '备注（保密）' && s.fields[j].value.length > 0) {
        keepRemark.set(s.sid, s.fields[j].value);
      }
    }
  }

  /* 电脑端学生档案里可能还躺着奖学金评选的列（早期导入留下的）。
   手机端不做评选板块，这些列推过来只会在「更多信息」里堆一片看不懂的数字，
   不如在入口就丢掉。两套叫法都要认：新表「科研创新B1」，老数据「B1科研创新」。 */
const SYNC_DROP_KEYS: string[] = [
  '总成绩', '知识水平评价', '智力水平评价',
  '科研创新B1', '专业技能B2', '文体特长B3', '社会工作B4', '社会实践B5',
  'B1科研创新', 'B2专业技能', 'B3文体特长', 'B4社会工作', 'B5社会实践',
  '志愿', '志愿顺序', '推荐奖学金', '基本素质评价', '能力评价', '体测成绩'
];
const out: StudentRecord[] = [];
  const bySid: Map<string, StudentRecord> = new Map();
  const allKeys: Set<string> = new Set();
  let skipped: number = 0;
  let duplicates: number = 0;
  let keptEdits: number = 0;

  for (let i = 0; i < rows.length; i++) {
    const row: Record<string, string> = rows[i];
    if (!row) {
      skipped++;
      continue;
    }
    const sid: string = pick(row, ['学号', '考生号']);
    if (sid.length === 0) {
      skipped++;
      continue;
    }
    const name: string = pick(row, ['姓名', '姓名1']);
    const fields: FieldEntry[] = [];
    const keys: string[] = Object.keys(row);
    for (let k = 0; k < keys.length; k++) {
      const rawKey: string = keys[k];
      // v1.5：电脑端可能还是老列名，进手机时就归一，避免两列同名信息并存
      const key: string = normalizeHeader(rawKey);
      if (key === '学号') {
        continue; // 学号单独存，列表和详情都从这里取
      }
      if (SYNC_DROP_KEYS.indexOf(key) >= 0) {
        continue; // 评选列不进手机
      }
      const value: string = cellText(row[rawKey]);
      if (value.length === 0) {
        continue;
      }
      allKeys.add(key);
      fields.push({ key: key, value: value });
    }

    // 本机更认可的信息：重点关注与备注不被电脑端覆盖
    const remark: string | undefined = keepRemark.get(sid);
    if (remark !== undefined) {
      let found: boolean = false;
      for (let j = 0; j < fields.length; j++) {
        if (fields[j].key === '备注（保密）') {
          fields[j].value = remark;
          found = true;
          break;
        }
      }
      if (!found) {
        fields.push({ key: '备注（保密）', value: remark });
      }
    }

    const rec: StudentRecord = {
      sid: sid,
      name: name,
      fields: fields,
      star: keepStar.get(sid) === true
    };

    // 手机改过的列：以手机为准，把电脑那份的值换回来。
    // 只影响这台手机上动过的列，其余仍随电脑走。
    const editKeys: string[] | undefined = edits === undefined ? undefined : edits[sid];
    if (editKeys !== undefined && editKeys.length > 0) {
      const oldRec: StudentRecord | undefined = oldBySid.get(sid);
      if (oldRec !== undefined) {
        for (let e = 0; e < editKeys.length; e++) {
          const k: string = editKeys[e];
          setFieldValue(rec, k, fieldValue(oldRec, k));
          allKeys.add(k);
          keptEdits++;
        }
        // 姓名被改过时要跟着走，列表和标题读的是 name
        rec.name = fieldValue(rec, '姓名').length > 0 ? fieldValue(rec, '姓名') : name;
      }
    }

    const old: StudentRecord | undefined = bySid.get(sid);
    if (old !== undefined) {
      duplicates++;
      const at: number = out.indexOf(old);
      if (at >= 0) {
        out[at] = rec;
      }
    } else {
      out.push(rec);
    }
    bySid.set(sid, rec);
  }

  // 成绩：只保留名单里有的学号
  const gradeRows: Record<string, string>[] = batch.grades === undefined ? [] : batch.grades;
  const grades: GradeRecord[] = [];
  const gradeSids: Set<string> = new Set();
  let gradeOnly: number = 0;
  for (let i = 0; i < gradeRows.length; i++) {
    const row: Record<string, string> = gradeRows[i];
    if (!row) {
      continue;
    }
    const sid: string = pick(row, ['学号']);
    if (sid.length === 0 || !bySid.has(sid)) {
      if (sid.length > 0) {
        gradeOnly++;
      }
      continue;
    }
    if (gradeSids.has(sid)) {
      continue; // 同一名学生只留第一条成绩
    }
    gradeSids.add(sid);
    const fields: FieldEntry[] = [];
    for (let k = 0; k < GRADE_KEYS.length; k++) {
      const value: string = cellText(row[GRADE_KEYS[k]]);
      if (value.length > 0) {
        fields.push({ key: GRADE_KEYS[k], value: value });
      }
    }
    grades.push({ sid: sid, fields: fields });
  }

  const batchName: string = batch.name === undefined ? '' : batch.name;
  const importedAt: string = batch.importedAt === undefined ? '' : batch.importedAt;
  return {
    ok: true,
    message: 'ok',
    batchName: batchName,
    importedAt: importedAt,
    students: out,
    grades: grades,
    skipped: skipped,
    duplicates: duplicates,
    gradeOnly: gradeOnly,
    fieldCount: allKeys.size,
    keptEdits: keptEdits
  };
}
