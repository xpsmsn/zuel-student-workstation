// 本机数据存储。数据以一份完整的文本保存在应用自己的存储空间里，不联网、不上传。

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupFile, DormNote, GradeRecord, ImportPlan, ImportResult, ProfileInfo, StudentRecord, TodoItem, WorkData, StoreMeta } from './Types';
import { DesktopParseResult, parseDesktopData } from './DesktopBridge';
import { fieldValue, mergeStudents, migrateFieldKeys, setFieldValue } from './StudentUtil';
import { DEFAULT_SEMESTER, SemesterSetting } from './Semester';
import { PRESET_NAV_LINKS, PRESET_TEMPLATES } from './LibData';

const STORE_NAME: string = 'luxiaonan_workstore';
// 旧版本保存「重点关注」所用的列名
const KEY_FOCUS: string = '关注标签';
const KEY_DATA: string = 'work_data';
const KEY_DATA_MODIFIED_AT: string = 'data_modified_at';
const KEY_LAST_SYNC_AT: string = 'last_sync_at';
// 从备份文件恢复前，先把当前数据存到这里，用于撤销本次恢复
const KEY_PRE_RESTORE: string = 'pre_restore_data';
// 每次导入或清空学生数据之前，先把学生名单和成绩存到这里，用于撤销一次
const KEY_PRE_IMPORT: string = 'pre_import_data';
// 学生页上一次用过的排序方式
const KEY_SORT_MODE: string = 'student_sort_mode';
const KEY_DORM_CAP: string = 'dorm_cap';
// 学期设置（名称、第 1 周开始日期、总周数）。属于本机查看习惯，不同步。
const KEY_SEM_NAME: string = 'semester_name';
const KEY_SEM_START: string = 'semester_start';
const KEY_SEM_WEEKS: string = 'semester_weeks';
// 教师名片（姓名、学院、职务、带班年级）。属于本机个人资料，不同步、不进备份。
const KEY_PROF_NAME: string = 'profile_name';
const KEY_PROF_DEPT: string = 'profile_dept';
const KEY_PROF_TITLE: string = 'profile_title';
const KEY_PROF_COHORT: string = 'profile_cohort';
const BACKUP_APP: string = 'luxiaonan-workstation';
const BACKUP_KIND: string = 'full-backup';
const APP_VERSION: string = '1.0.1';
const LOG_DOMAIN: number = 0x0001;

export class WorkStore {
  private static instance?: WorkStore;
  private prefs?: preferences.Preferences;
  private listeners: Array<() => void> = [];
  data: WorkData = {
    students: [], grades: [], todos: [], navLinks: [], templates: [], dormNotes: [], localEdits: {}
  };
  // 学生页的排序方式，空字符串表示还没选过
  sortMode: string = '';
  // 每间宿舍按几个人算空床位
  dormCap: number = 4;
  // 学期设置，默认用内置校历的第一周
  semester: SemesterSetting = {
    name: DEFAULT_SEMESTER.name,
    start: DEFAULT_SEMESTER.start,
    weeks: DEFAULT_SEMESTER.weeks
  };
  meta: StoreMeta = { dataModifiedAt: 0, lastSyncAt: 0 };
  // 整份数据被换掉时加一。列表页把它带进 key，用来彻底重建，避免旧条目残留
  dataVersion: number = 0;
  // 教师名片，首次使用时填一次，不同步
  profile: ProfileInfo = { name: '', dept: '', title: '', cohort: '' };

  static get(): WorkStore {
    if (!WorkStore.instance) {
      WorkStore.instance = new WorkStore();
    }
    return WorkStore.instance;
  }

  // 在应用启动时调用一次
  init(context: common.Context): void {
    if (this.prefs) {
      return;
    }
    // 本机到底有没有存过数据：决定末尾要不要放预置内容。
    // 读取失败时它是 false，但那种情况下面会直接 return，不会走到 seeding。
    let hasData: boolean = false;
    try {
      this.prefs = preferences.getPreferencesSync(context, { name: STORE_NAME });
      const rawData = this.prefs.getSync(KEY_DATA, '');
      if (typeof rawData === 'string' && rawData.length > 0) {
        const parsed = JSON.parse(rawData) as WorkData;
        hasData = true;
        this.data.students = Array.isArray(parsed.students) ? parsed.students : [];
        this.data.grades = Array.isArray(parsed.grades) ? parsed.grades : [];
        this.data.todos = Array.isArray(parsed.todos) ? parsed.todos : [];
        this.data.navLinks = Array.isArray(parsed.navLinks) ? parsed.navLinks : [];
        this.data.templates = Array.isArray(parsed.templates) ? parsed.templates : [];
        this.data.dormNotes = Array.isArray(parsed.dormNotes) ? parsed.dormNotes : [];
        this.data.localEdits = parsed.localEdits === undefined ? {} : parsed.localEdits;
      }
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '读取本机数据失败：%{public}s', JSON.stringify(err));
      // 读失败就到此为止：不迁移、不 seeding、不 save。
      // 继续往下走会用空数据 save()，把本机原来的名单覆盖掉。
      return;
    }

    // 旧版本把「重点关注」记在「关注标签」一列里，这里改为开关。
    // 只做一次性的数据搬迁，失败也只是一次迁移没做，不该影响启动。
    try {
      for (let i = 0; i < this.data.students.length; i++) {
        const s: StudentRecord = this.data.students[i];
        if (!s.star && fieldValue(s, KEY_FOCUS).length > 0) {
          s.star = true;
        }
      }
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '迁移关注标签失败：%{public}s', JSON.stringify(err));
    }

    // v1.5：老列名改成标准名（手机号 → 学生电话、身份证件号 → 证件号码 等）。
    // 只在启动时做一次，改完立刻存盘，之后读取都是新名字。
    try {
      if (migrateFieldKeys(this.data.students)) {
        this.prefs.putSync(KEY_DATA, JSON.stringify(this.data));
        this.prefs.flush();
        hilog.info(LOG_DOMAIN, 'WorkStore', '已把老列名迁移到 v1.5 标准名');
      }
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '迁移列名失败：%{public}s', JSON.stringify(err));
    }

    // 显示习惯与个人设置：读不到就用默认值，不影响名单
    try {
      const modifiedAt = this.prefs.getSync(KEY_DATA_MODIFIED_AT, 0);
      if (typeof modifiedAt === 'number') {
        this.meta.dataModifiedAt = modifiedAt;
      }
      const semName = this.prefs.getSync(KEY_SEM_NAME, DEFAULT_SEMESTER.name);
      if (typeof semName === 'string') {
        this.semester.name = semName;
      }
      const semStart = this.prefs.getSync(KEY_SEM_START, DEFAULT_SEMESTER.start);
      if (typeof semStart === 'string') {
        this.semester.start = semStart;
      }
      const semWeeks = this.prefs.getSync(KEY_SEM_WEEKS, DEFAULT_SEMESTER.weeks);
      if (typeof semWeeks === 'number') {
        this.semester.weeks = semWeeks;
      }
      const dormCap = this.prefs.getSync(KEY_DORM_CAP, 4);
      if (typeof dormCap === 'number' && dormCap >= 1 && dormCap <= 12) {
        this.dormCap = dormCap;
      }
      const sortMode = this.prefs.getSync(KEY_SORT_MODE, '');
      if (typeof sortMode === 'string') {
        this.sortMode = sortMode;
      }
      const syncedAt = this.prefs.getSync(KEY_LAST_SYNC_AT, 0);
      if (typeof syncedAt === 'number') {
        this.meta.lastSyncAt = syncedAt;
      }
      const profName = this.prefs.getSync(KEY_PROF_NAME, '');
      if (typeof profName === 'string' && profName.length > 0) {
        this.profile.name = profName;
      }
      const profDept = this.prefs.getSync(KEY_PROF_DEPT, '');
      if (typeof profDept === 'string') {
        this.profile.dept = profDept;
      }
      const profTitle = this.prefs.getSync(KEY_PROF_TITLE, '');
      if (typeof profTitle === 'string') {
        this.profile.title = profTitle;
      }
      const profCohort = this.prefs.getSync(KEY_PROF_COHORT, '');
      if (typeof profCohort === 'string') {
        this.profile.cohort = profCohort;
      }
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '读取本机设置失败：%{public}s', JSON.stringify(err));
    }

    // 首次使用：本机确实没有存过数据，才放内容库的预置条目。
    // 用户自己清空过（有数据但内容为空）时不能再塞回来。
    if (!hasData) {
      let seeded = false;
      if (this.data.navLinks.length === 0) {
        this.data.navLinks = PRESET_NAV_LINKS;
        seeded = true;
      }
      if (this.data.templates.length === 0) {
        this.data.templates = PRESET_TEMPLATES;
        seeded = true;
      }
      if (seeded) {
        this.save();
      }
    }
  }

  // 把当前数据写入本机
  save(): void {
    if (!this.prefs) {
      return;
    }
    try {
      this.prefs.putSync(KEY_DATA, JSON.stringify(this.data));
      this.prefs.putSync(KEY_DATA_MODIFIED_AT, this.meta.dataModifiedAt);
      this.prefs.putSync(KEY_LAST_SYNC_AT, this.meta.lastSyncAt);
      this.prefs.flush();
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '写入本机数据失败：%{public}s', JSON.stringify(err));
    }
  }

  // 业务数据发生变化后调用：记录修改时间并保存
  markModified(): void {
    this.meta.dataModifiedAt = Date.now();
    this.save();
    this.notify();
  }

  // ── 学生 ──

  // 确认导入：按导入前算好的结果写入。学生信息表合并进档案，成绩表写入成绩。
  applyImport(plan: ImportPlan): void {
    if (plan.students.length === 0 && plan.grades.length === 0) {
      return;
    }
    this.savePreImport();
    if (plan.isGrade) {
      for (let i = 0; i < plan.grades.length; i++) {
        const g: GradeRecord = plan.grades[i];
        let found: boolean = false;
        for (let j = 0; j < this.data.grades.length; j++) {
          if (this.data.grades[j].sid === g.sid) {
            for (let f = 0; f < g.fields.length; f++) {
              let hit: boolean = false;
              for (let k = 0; k < this.data.grades[j].fields.length; k++) {
                if (this.data.grades[j].fields[k].key === g.fields[f].key) {
                  this.data.grades[j].fields[k].value = g.fields[f].value;
                  hit = true;
                }
              }
              if (!hit) {
                this.data.grades[j].fields.push({ key: g.fields[f].key, value: g.fields[f].value });
              }
            }
            found = true;
            break;
          }
        }
        if (!found) {
          this.data.grades.push({ sid: g.sid, fields: g.fields });
        }
      }
    } else {
      mergeStudents(this.data.students, plan.students);
    }
    this.bumpDataVersion();
    this.markModified();
  }

  // 清空全部学生和成绩。清空前的内容会保留，可以撤销一次。
  clearStudents(): void {
    if (this.data.students.length === 0 && this.data.grades.length === 0) {
      return;
    }
    this.savePreImport();
    this.data.students = [];
    this.data.localEdits = {};
    this.data.grades = [];
    this.bumpDataVersion();
    this.markModified();
  }

  // 记住学生页的排序方式。这只是本机的查看习惯，不算数据改动，不更新修改时间。
  setDormCap(cap: number): void {
    this.dormCap = cap;
    try {
      if (this.prefs) {
        this.prefs.putSync(KEY_DORM_CAP, cap);
        this.prefs.flush();
      }
    } catch (e) {
      hilog.error(LOG_DOMAIN, 'Store', 'save dorm cap failed');
    }
  }

  setSortMode(mode: string): void {
    this.sortMode = mode;
    if (!this.prefs) {
      return;
    }
    try {
      this.prefs.putSync(KEY_SORT_MODE, mode);
      this.prefs.flush();
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '保存排序方式失败：%{public}s', JSON.stringify(err));
    }
  }

  // 保存学期设置（名称、第 1 周开始日期、总周数）
  setSemester(name: string, start: string, weeks: number): void {
    this.semester = { name: name, start: start, weeks: weeks };
    this.notify();
    if (!this.prefs) {
      return;
    }
    try {
      this.prefs.putSync(KEY_SEM_NAME, name);
      this.prefs.putSync(KEY_SEM_START, start);
      this.prefs.putSync(KEY_SEM_WEEKS, weeks);
      this.prefs.flush();
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '保存学期设置失败：%{public}s', JSON.stringify(err));
    }
  }

  // 设置或取消「重点关注」
  setStar(sid: string, on: boolean): void {
    const s: StudentRecord | undefined = this.data.students.find((x: StudentRecord): boolean => x.sid === sid);
    if (s) {
      s.star = on;
      this.markModified();
    }
  }

  // 保存辅导员的备注
  setRemark(sid: string, text: string): void {
    const s: StudentRecord | undefined = this.data.students.find((x: StudentRecord): boolean => x.sid === sid);
    if (s) {
      const old: string[] = [fieldValue(s, '备注（保密）')];
      if (old[0] === text) {
        return;
      }
      for (let i = 0; i < s.fields.length; i++) {
        if (s.fields[i].key === '备注（保密）') {
          s.fields[i].value = text;
          this.markModified();
          return;
        }
      }
      s.fields.push({ key: '备注（保密）', value: text });
      this.markModified();
    }
  }

  // 导入或清空前，记下当时的学生名单和成绩
  private savePreImport(): void {
    if (!this.prefs) {
      return;
    }
    try {
      const snap: string = JSON.stringify({ students: this.data.students, grades: this.data.grades });
      this.prefs.putSync(KEY_PRE_IMPORT, snap);
      this.prefs.flush();
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '记录导入前数据失败：%{public}s', JSON.stringify(err));
    }
  }

  // 是否有可以撤销的上一次导入或清空
  hasUndoImport(): boolean {
    if (!this.prefs) {
      return false;
    }
    const raw = this.prefs.getSync(KEY_PRE_IMPORT, '');
    return typeof raw === 'string' && raw.length > 0;
  }

  // 撤销上一次导入或清空，换回之前的学生名单和成绩
  undoLastImport(): boolean {
    if (!this.prefs) {
      return false;
    }
    try {
      const raw = this.prefs.getSync(KEY_PRE_IMPORT, '');
      if (typeof raw !== 'string' || raw.length === 0) {
        return false;
      }
      const snap = JSON.parse(raw) as WorkData;
      this.data.students = Array.isArray(snap.students) ? snap.students : [];
      this.data.grades = Array.isArray(snap.grades) ? snap.grades : [];
      this.prefs.putSync(KEY_PRE_IMPORT, '');
      this.prefs.flush();
      this.bumpDataVersion();
      this.markModified();
      return true;
    } catch (err) {
      return false;
    }
  }

  // ── 待办 ──

  addTodo(text: string, date: string, priority: string, startTime: string, endTime: string): void {
    const item: TodoItem = {
      // 同一毫秒里连加两条会撞 id，勾选/删除会误伤另一条
      id: 't' + Date.now() + '_' + Math.floor(Math.random() * 100000),
      text: text,
      date: date,
      startTime: startTime,
      endTime: endTime,
      priority: priority,
      done: false
    };
    this.data.todos.unshift(item);
    this.markModified();
  }

  // 改学生档案里的某一项：有这一列就改，没有就新增。空字符串表示清空内容。
  setStudentField(sid: string, key: string, value: string): void {
    const s: StudentRecord | undefined = this.data.students.find((x: StudentRecord): boolean => x.sid === sid);
    if (!s || key.length === 0) {
      return;
    }
    setFieldValue(s, key, value);
    // 记下这一列是手机上改的：下次从电脑同步时用它把电脑的值还原回来
    this.markLocalEdit(sid, key);
    this.markModified();
  }

  // 记一次本机改动（同一列只记一次）
  private markLocalEdit(sid: string, key: string): void {
    if (this.data.localEdits === undefined) {
      this.data.localEdits = {};
    }
    const cur: string[] | undefined = this.data.localEdits[sid];
    const keys: string[] = cur === undefined ? [] : cur;
    if (keys.indexOf(key) < 0) {
      keys.push(key);
    }
    this.data.localEdits[sid] = keys;
  }

  toggleTodo(id: string): void {
    const target = this.data.todos.find((t: TodoItem): boolean => t.id === id);
    if (target) {
      target.done = !target.done;
      this.markModified();
    }
  }

  deleteTodo(id: string): void {
    this.data.todos = this.data.todos.filter((t: TodoItem): boolean => t.id !== id);
    this.markModified();
  }

  // ── 备份与恢复 ──

  // 生成备份文件的内容
  exportJson(): string {
    const file: BackupFile = {
      app: BACKUP_APP,
      kind: BACKUP_KIND,
      ver: APP_VERSION,
      exportedAt: new Date().toISOString(),
      data: this.data
    };
    return JSON.stringify(file, null, 1);
  }

  // 判断一段文本是不是本应用的备份文件
  isBackupFile(raw: string): boolean {
    try {
      const parsed = JSON.parse(raw) as BackupFile;
      return parsed.app === BACKUP_APP && parsed.kind === BACKUP_KIND &&
        !!parsed.data && Array.isArray(parsed.data.students) && Array.isArray(parsed.data.todos);
    } catch (err) {
      return false;
    }
  }

  // 用备份文件的内容替换当前数据。替换前的数据会被保留，可以撤销一次。
  restoreFromJson(raw: string): boolean {
    if (!this.isBackupFile(raw)) {
      return false;
    }
    try {
      const parsed = JSON.parse(raw) as BackupFile;
      if (this.prefs) {
        this.prefs.putSync(KEY_PRE_RESTORE, JSON.stringify(this.data));
        this.prefs.flush();
      }
      const d = parsed.data;
      this.data.students = d.students;
      this.data.grades = Array.isArray(d.grades) ? d.grades : [];
      this.data.todos = Array.isArray(d.todos) ? d.todos : [];
      if (Array.isArray(d.navLinks) && d.navLinks.length > 0) {
        this.data.navLinks = d.navLinks;
      }
      if (Array.isArray(d.templates) && d.templates.length > 0) {
        this.data.templates = d.templates;
      }
      this.data.dormNotes = Array.isArray(d.dormNotes) ? d.dormNotes : [];
      // 改动记录跟着备份走；老备份没有这一项就当作没有
      this.data.localEdits = d.localEdits === undefined ? {} : d.localEdits;
      // 老备份里的列名可能是 v1.5 之前那套（联系电话、住宿地址…）。
      // 恢复后当场迁移一次，否则详情页按新列名读不到，会显示「未填」。
      migrateFieldKeys(this.data.students);
      this.bumpDataVersion();
      this.markModified();
      return true;
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '恢复备份失败：%{public}s', JSON.stringify(err));
      return false;
    }
  }

  // 从电脑版工作台的数据文件（workstation-data.json）导入。
  // 只替换学生名单与成绩，待办、链接、模板这些手机上的内容不动。
  // 替换前的名单会存一份快照，可以用「撤销上一次导入」换回来。
  importDesktopData(raw: string): DesktopParseResult {
    const res: DesktopParseResult = parseDesktopData(raw, this.data.students, this.data.localEdits);
    if (!res.ok) {
      return res;
    }
    this.savePreImport();
    this.data.students = res.students;
    this.data.grades = res.grades;
    this.bumpDataVersion();
    this.markModified();
    return res;
  }

  // 是否有可以撤销的上一次恢复
  hasPreRestore(): boolean {
    if (!this.prefs) {
      return false;
    }
    const raw = this.prefs.getSync(KEY_PRE_RESTORE, '');
    return typeof raw === 'string' && raw.length > 0;
  }

  // 撤销上一次恢复，换回恢复前的数据
  undoRestore(): boolean {
    if (!this.prefs) {
      return false;
    }
    try {
      const raw = this.prefs.getSync(KEY_PRE_RESTORE, '');
      if (typeof raw !== 'string' || raw.length === 0) {
        return false;
      }
      this.data = JSON.parse(raw) as WorkData;
      if (!Array.isArray(this.data.dormNotes)) {
        this.data.dormNotes = [];
      }
      this.prefs.putSync(KEY_PRE_RESTORE, '');
      this.bumpDataVersion();
      this.markModified();
      return true;
    } catch (err) {
      return false;
    }
  }

  // 查某张床的备注
  dormNoteOf(room: string, bed: number): DormNote | undefined {
    const list: DormNote[] = Array.isArray(this.data.dormNotes) ? this.data.dormNotes : [];
    for (let i = 0; i < list.length; i++) {
      if (list[i].room === room && list[i].bed === bed) {
        return list[i];
      }
    }
    return undefined;
  }

  // 写或清一张床的备注。kind 传空字符串表示清除
  setDormNote(room: string, bed: number, kind: string, text: string): void {
    const list: DormNote[] = Array.isArray(this.data.dormNotes) ? this.data.dormNotes : [];
    let found: boolean = false;
    for (let i = 0; i < list.length; i++) {
      if (list[i].room === room && list[i].bed === bed) {
        if (kind.length === 0) {
          list.splice(i, 1);
        } else {
          list[i].kind = kind;
          list[i].text = text;
        }
        found = true;
        break;
      }
    }
    if (!found && kind.length > 0) {
      list.push({ room: room, bed: bed, kind: kind, text: text });
    }
    this.data.dormNotes = list;
    this.markModified();
    this.save();
  }

  // 保存教师名片（本机个人资料，不进同步与备份）
  saveProfile(p: ProfileInfo): void {
    this.profile = p;
    if (!this.prefs) {
      return;
    }
    try {
      this.prefs.putSync(KEY_PROF_NAME, p.name);
      this.prefs.putSync(KEY_PROF_DEPT, p.dept);
      this.prefs.putSync(KEY_PROF_TITLE, p.title);
      this.prefs.putSync(KEY_PROF_COHORT, p.cohort);
      this.prefs.flush();
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'WorkStore', '保存名片失败：%{public}s', JSON.stringify(err));
    }
  }

  // 备份恢复、导入、清空之后调用：通知列表页整表重建
  bumpDataVersion(): void {
    this.dataVersion = this.dataVersion + 1;
  }

  addListener(listener: () => void): void {
    this.listeners.push(listener);
  }

  private notify(): void {
    this.listeners.forEach((listener: () => void) => {
      listener();
    });
  }
}
