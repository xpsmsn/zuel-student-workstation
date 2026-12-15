// 页签一 · 学生：查找学生、筛选、排序、查看和编辑学生信息
// 导入、撤销、清空属于不常用的操作，放在「我的」页的「数据」里。
import { curves } from '@kit.ArkUI';
import { EmptyHint, PageHeader, SHEET_PANEL_T, SHEET_SCRIM_T, SheetShell } from '../../common/Widgets';
import { FieldEntry, GradeRecord, StudentRecord } from '../../model/Types';
import { WorkStore } from '../../model/Store';
import { Pinyin } from '../../model/Pinyin';
import { KEY_CLASS, KEY_DORM, KEY_GENDER, KEY_MAJOR, KEY_POLITICS, KEY_REMARK, SORT_CLASS, SORT_GRADE, SORT_MAJOR,
  SORT_NAME, SORT_SID, StudentFilter, advancedCount, buildRanks, distinctValues, emptyFilter, failedCount, fieldValue,
  CORE_HEAD_KEYS, coreFields, gradeText, gradedCount, groupRanks, gradesOf, hasRemark, isStar, matchStudent,
  moreFields,
  sortStudents } from '../../model/StudentUtil';
import { cleanPhone, dialNumber, showToast } from '../../common/UiHelper';
import { BackGate, BackCloser } from '../../model/BackGate';
import { NavBus } from '../../model/NavBus';
import { DormGroup, DormRoom, buildRooms, dormKeyOf, groupRooms, isOutside, outsideNote } from '../../model/Dorm';
import { pasteboard } from '@kit.BasicServicesKit';
import { KeyboardAvoidMode } from '@ohos.arkui.UIContext';
import { common } from '@kit.AbilityKit';

// 排序方式：(标识, 显示名称)。默认按班级分段，班内按加权平均成绩从高到低。
// 宿舍这几项在详情页单独显示成一块，不再出现在学生信息列表里
const DORM_KEYS: string[] = ['宿舍', '宿舍楼', '房间号', '床位', '床位号', '住宿地址', '室友', '外宿情况'];

// 这些字段内容是长文本，详情里占整行，不再挤半宽
const LONG_KEYS: string[] = ['家庭地址', '录取通知书邮寄地址', '住宿地址', '证件号码',
  '家长姓名', '备注', '备注（保密）'];

// 电话类单独成块，固定三行，缺值也留位
const CONTACT_KEYS: string[] = ['学生电话', '家长电话', '家庭电话'];

const SORTS: string[][] = [[SORT_CLASS, '班级'], [SORT_MAJOR, '按专业看成绩'], [SORT_GRADE, '加权平均成绩'],
  [SORT_SID, '学号'], [SORT_NAME, '姓名']];

// 筛选面板里的一个选项。做成独立组件，选中状态变化时立即高亮。
@ComponentV2
struct FilterChip {
  @Param label: string = '';
  @Param on: boolean = false;
  @Event onPick: () => void = (): void => {
  };

  build() {
    Button(this.label)
      .type(ButtonType.Normal)
      .height(36)
      .fontSize(13)
      .padding({ left: 12, right: 12 })
      .borderRadius(10)
      .margin({ right: 8, bottom: 8 })
      .backgroundColor(this.on ? $r('app.color.brand_soft') : $r('app.color.card_bg_soft'))
      .fontColor(this.on ? $r('app.color.brand') : $r('app.color.text_secondary'))
      .fontWeight(this.on ? FontWeight.Medium : FontWeight.Normal)
      .onClick(() => {
        this.onPick();
      })
  }
}

// 筛选面板里的一行：标题加一组可多选的选项
@ComponentV2
struct FilterSection {
  @Param title: string = '';
  @Param values: string[] = [];
  @Param selected: string[] = [];
  @Event onPick: (v: string) => void = (v: string): void => {
  };

  build() {
    Column() {
      Text(this.title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
        .margin({ top: 14 })
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.values, (v: string) => {
          FilterChip({
            label: v, on: this.selected.indexOf(v) >= 0, onPick: (): void => {
              this.onPick(v);
            }
          })
        }, (v: string) => v)
      }
      .width('100%')
      .margin({ top: 8 })
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }
}

// 筛选面板里的一项：类别、可选值、当前选中的值
interface FilterSec {
  kind: string;
  title: string;
  values: string[];
  selected: string[];
}

// 一段学生，带一个标题
interface StudentGroup {
  key: string;
  title: string;
  list: StudentRecord[];
}

@ComponentV2
export struct StudentsTab {
  // 列表为空时，让主页面切换到「我的」页去导入
  @Event onGoImport: () => void = (): void => {
  };
  // 从宿舍页跳过来时要打开的学生；openSeq 每跳一次加一，保证连点同一个也生效
  @Param openSid: string = '';
  @Param openSeq: number = 0;
  @Local students: StudentRecord[] = [];
  // 数据整份换过时加一，参与列表 key，强制重建
  @Local version: number = 0;
  @Local keyword: string = '';
  @Local sort: string = SORT_CLASS;
  @Local fCls: string[] = [];
  @Local fMajor: string[] = [];
  @Local fGender: string[] = [];
  @Local fPolitics: string[] = [];
  @Local fDorm: string[] = [];
  @Local fEthnic: string[] = [];
  @Local fGrade: string[] = [];
  @Local fStar: boolean = false;
  @Local fRemark: boolean = false;
  @Local sheetShow: boolean = false;
  @Local sortShow: boolean = false;
  @Local detailSid: string = '';
  @Local noteDraft: string = '';
  // 宿舍选择面板
  @Local dormShow: boolean = false;
  @Local moreOpen: boolean = false;
  @Local dormQ: string = '';
  @Local newRoom: string = '';
  // 单项编辑
  @Local editShow: boolean = false;
  @Local editKey: string = '';
  @Local editValue: string = '';
  @Local editIsNew: boolean = false;
  // 编辑信息表单：只放带班常用的几项，其余保持原样
  @Local formShow: boolean = false;
  @Local formName: string = '';
  @Local formClass: string = '';
  @Local formGender: string = '';
  @Local formPhone: string = '';
  @Local formPolitics: string = '';
  @Local formPhoneKey: string = '学生电话';
  @Local formErrName: string = '';
  @Local formErrPhone: string = '';
  // 详情面板跟手拖拽：0 = 贴底正常位置，>0 = 正被手指往下拖
  @Local sheetY: number = 0;
  // 滑出关闭时不再播出场转场，避免二次动画
  @Local noExitT: boolean = false;
  @Local noteState: string = '';
  private grades: GradeRecord[] = [];
  private ranks: Map<string, number> = new Map<string, number>();
  private majorRanks: Map<string, number> = new Map<string, number>();
  private noteTimer: number = -1;
  // ── 返回键联动：有弹层时，返回键先关弹层（见 model/BackGate）──
  private gateOpen: boolean = false;
  private readonly backCloser: BackCloser = (): boolean => {
    this.closeDetail();
    this.sheetShow = false;
    this.sortShow = false;
    this.dormShow = false;
    this.editShow = false;
    this.formShow = false;
    return true;
  };

  @Monitor('detailSid', 'sheetShow', 'sortShow', 'dormShow', 'editShow', 'formShow')
  onSheetsChanged(): void {
    const open: boolean = this.detailSid.length > 0 || this.sheetShow || this.sortShow || this.dormShow ||
      this.editShow || this.formShow;
    if (open && !this.gateOpen) {
      BackGate.get().push(this.backCloser);
      this.gateOpen = true;
    } else if (!open && this.gateOpen) {
      BackGate.get().remove(this.backCloser);
      this.gateOpen = false;
    }
  }

  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    // 键盘弹出时压缩页面，而不是盖住页面下方的内容
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE_WITH_CARET);
    const host: common.Context | undefined = this.getUIContext().getHostContext();
    if (host) {
      Pinyin.load(host as common.Context);
    }
    // 用上次选过的排序；第一次打开时按班级
    const saved: string = WorkStore.get().sortMode;
    for (let i = 0; i < SORTS.length; i++) {
      if (SORTS[i][0] === saved) {
        this.sort = saved;
      }
    }
    this.reload();
    // 本页刚创建就带着跳转参数时，@Monitor 不会为初始值触发，这里补一次
    if (this.openSeq > 0 && this.openSid.length > 0) {
      const target: StudentRecord | undefined =
        this.students.find((s: StudentRecord): boolean => s.sid === this.openSid);
      if (target !== undefined) {
        this.openDetail(target);
      }
    }
    WorkStore.get().addListener((): void => {
      this.version = WorkStore.get().dataVersion;
      this.reload();
    });
  }

  aboutToDisappear(): void {
    this.flushNote();
  }

  private reload(): void {
    const store: WorkStore = WorkStore.get();
    this.students = store.data.students.slice();
    this.grades = store.data.grades;
    this.ranks = buildRanks(this.students, this.grades);
    this.majorRanks = groupRanks(this.students, this.grades, KEY_MAJOR);
  }

  private subtitleText(): string {
    if (this.students.length === 0) {
      return '还没有学生数据';
    }
    const n: number = this.filtered().length;
    if (n === this.students.length) {
      return '共 ' + n + ' 名学生';
    }
    return '符合条件 ' + n + ' 名 · 共 ' + this.students.length + ' 名';
  }

  private sortName(): string {
    for (let i = 0; i < SORTS.length; i++) {
      if (SORTS[i][0] === this.sort) {
        return SORTS[i][1];
      }
    }
    return SORTS[0][1];
  }

  private currentFilter(): StudentFilter {
    const f: StudentFilter = emptyFilter();
    f.cls = this.fCls;
    f.major = this.fMajor;
    f.gender = this.fGender;
    f.politics = this.fPolitics;
    f.dorm = this.fDorm;
    f.ethnic = this.fEthnic;
    f.gradeState = this.fGrade;
    f.star = this.fStar;
    f.remark = this.fRemark;
    return f;
  }

  // 搜索时匹配任意一列的内容
  private matchKeyword(s: StudentRecord, kw: string): boolean {
    if (s.name.includes(kw) || s.sid.includes(kw)) {
      return true;
    }
    for (let i = 0; i < s.fields.length; i++) {
      if (s.fields[i].value.includes(kw)) {
        return true;
      }
    }
    return false;
  }

  private filtered(): StudentRecord[] {
    const kw: string = this.keyword.trim();
    const f: StudentFilter = this.currentFilter();
    return this.students.filter((s: StudentRecord): boolean => {
      return matchStudent(s, this.grades, f) && (kw.length === 0 || this.matchKeyword(s, kw));
    });
  }

  // 名单按排序方式分段：班级分段、专业分段，或整份名单作为一段
  private view(): StudentGroup[] {
    const base: StudentRecord[] = this.filtered();
    const out: StudentGroup[] = [];
    if (this.sort === SORT_CLASS) {
      // 班内按加权平均成绩从高到低，没有成绩的排在班内最后
      const sorted: StudentRecord[] = sortStudents(base, SORT_GRADE, this.grades);
      // 班级的先后顺序按名单原本的顺序，不随成绩变化
      const classes: string[] = distinctValues(this.students, KEY_CLASS);
      classes.push('');
      for (let c = 0; c < classes.length; c++) {
        const list: StudentRecord[] = sorted.filter((x: StudentRecord): boolean =>
        fieldValue(x, KEY_CLASS) === classes[c]);
        if (list.length === 0) {
          continue;
        }
        const group: StudentGroup = {
          key: 'c:' + classes[c],
          title: (classes[c].length > 0 ? classes[c] : '未分班级') + '（' + list.length + ' 人）',
          list: list
        };
        out.push(group);
      }
      return out;
    }
    if (this.sort === SORT_MAJOR) {
      // 按专业分段，专业内按成绩从高到低
      const sorted: StudentRecord[] = sortStudents(base, SORT_GRADE, this.grades);
      const multiGrade: boolean = distinctValues(this.students, '现在年级').length > 1;
      // 专业的先后顺序按名单原本的顺序
      const keys: string[] = [];
      for (let i = 0; i < this.students.length; i++) {
        const k: string = fieldValue(this.students[i], KEY_MAJOR) + '|' +
          (multiGrade ? fieldValue(this.students[i], '现在年级') : '');
        if (this.students[i].sid.length > 0 && keys.indexOf(k) < 0) {
          keys.push(k);
        }
      }
      // 有成绩的专业排在前面，全都没有成绩的专业排在后面
      const withGradeKeys: string[] = [];
      const withoutGradeKeys: string[] = [];
      for (let i = 0; i < keys.length; i++) {
        const sub: StudentRecord[] = sorted.filter((x: StudentRecord): boolean => {
          return fieldValue(x, KEY_MAJOR) + '|' + (multiGrade ? fieldValue(x, '现在年级') : '') === keys[i];
        });
        if (sub.length === 0) {
          continue;
        }
        if (gradedCount(sub, this.grades) > 0) {
          withGradeKeys.push(keys[i]);
        } else {
          withoutGradeKeys.push(keys[i]);
        }
      }
      const orderKeys: string[] = withGradeKeys.concat(withoutGradeKeys);
      for (let k = 0; k < orderKeys.length; k++) {
        const list: StudentRecord[] = sorted.filter((x: StudentRecord): boolean => {
          return fieldValue(x, KEY_MAJOR) + '|' + (multiGrade ? fieldValue(x, '现在年级') : '') === orderKeys[k];
        });
        if (list.length === 0) {
          continue;
        }
        const major: string = fieldValue(list[0], KEY_MAJOR);
        const grade: string = fieldValue(list[0], '现在年级');
        let title: string = major.length > 0 ? major : '未填专业';
        if (multiGrade && grade.length > 0) {
          title = grade + '级 · ' + title;
        }
        const group: StudentGroup = { key: 'm:' + orderKeys[k], title: title, list: list };
        out.push(group);
      }
      for (let i = 0; i < out.length; i++) {
        out[i].title = out[i].title + ' · ' + out[i].list.length + ' 人 · ' +
          gradedCount(out[i].list, this.grades) + ' 人有成绩';
      }
      return out;
    }
    let title: string = '';
    if (this.sort === SORT_GRADE) {
      title = '按加权平均成绩从高到低 · ' + this.ranks.size + ' 人有成绩 · ' + base.length + ' 人';
    } else if (this.sort === SORT_SID) {
      title = '按学号排列 · ' + base.length + ' 人';
    } else {
      title = '按姓名排列 · ' + base.length + ' 人';
    }
    const one: StudentGroup = { key: 'all', title: title, list: sortStudents(base, this.sort, this.grades) };
    return [one];
  }

  // 一段学生里「重点关注」和备注的分布。名单里的标记变化时，用它让这一段重新显示。
  private signature(list: StudentRecord[]): string {
    let out: string = '';
    for (let i = 0; i < list.length; i++) {
      out += (isStar(list[i]) ? '1' : '0') + (hasRemark(list[i]) ? '1' : '0');
    }
    return out;
  }

  // 点一下选项：没选过就加上，选过就取消
  private toggleIn(list: string[], v: string): string[] {
    if (v.length === 0) {
      return [];
    }
    if (list.indexOf(v) >= 0) {
      return list.filter((x: string): boolean => x !== v);
    }
    return list.concat([v]);
  }

  // 筛选面板的各项条件，值都从名单里取，换了名单自动跟着变
  private sections(): FilterSec[] {
    return [
      { kind: 'cls', title: '班级', values: distinctValues(this.students, KEY_CLASS), selected: this.fCls },
      { kind: 'major', title: '专业', values: distinctValues(this.students, KEY_MAJOR), selected: this.fMajor },
      { kind: 'gender', title: '性别', values: distinctValues(this.students, KEY_GENDER), selected: this.fGender },
      { kind: 'ethnic', title: '民族', values: ['汉族', '少数民族'], selected: this.fEthnic },
      { kind: 'politics', title: '政治面貌', values: distinctValues(this.students, KEY_POLITICS),
        selected: this.fPolitics },
      { kind: 'dorm', title: '宿舍楼', values: distinctValues(this.students, KEY_DORM), selected: this.fDorm },
      { kind: 'grade', title: '学业情况', values: ['没有成绩', '不及格 1 门', '不及格 2 门及以上'],
        selected: this.fGrade }
    ];
  }

  private setFilter(kind: string, v: string): void {
    if (kind === 'cls') {
      this.fCls = this.toggleIn(this.fCls, v);
    } else if (kind === 'major') {
      this.fMajor = this.toggleIn(this.fMajor, v);
    } else if (kind === 'gender') {
      this.fGender = this.toggleIn(this.fGender, v);
    } else if (kind === 'ethnic') {
      this.fEthnic = this.toggleIn(this.fEthnic, v);
    } else if (kind === 'politics') {
      this.fPolitics = this.toggleIn(this.fPolitics, v);
    } else if (kind === 'dorm') {
      this.fDorm = this.toggleIn(this.fDorm, v);
    } else {
      this.fGrade = this.toggleIn(this.fGrade, v);
    }
  }

  private clearFilters(): void {
    this.fCls = [];
    this.fMajor = [];
    this.fGender = [];
    this.fPolitics = [];
    this.fDorm = [];
    this.fEthnic = [];
    this.fGrade = [];
    this.fStar = false;
    this.fRemark = false;
  }

  // 详情速览与列表统一口径：数值只放数字，单位单独排小字
  // 纯数字（含小数、正负号）右对齐，便于纵向比较
  private isNumeric(v: string): boolean {
    const t: string = v.trim();
    if (t.length === 0) {
      return false;
    }
    for (let i = 0; i < t.length; i++) {
      const c: string = t.charAt(i);
      const ok: boolean = (c >= '0' && c <= '9') || c === '.' || c === '-' || c === '+';
      if (!ok) {
        return false;
      }
    }
    return true;
  }

  private hasGrade(sid: string): boolean {
    return gradeText(this.grades, sid).length > 0;
  }

  private scoreNum(sid: string): string {
    const t: string = gradeText(this.grades, sid);
    if (t.length === 0) {
      return '—';
    }
    const n: number = Number(t);
    return isNaN(n) ? t : n.toFixed(2);
  }

  private rankNum(sid: string): string {
    const r: number | undefined = this.ranks.get(sid);
    return r === undefined ? '—' : '' + r;
  }

  private majorRankNum(sid: string): string {
    const r: number | undefined = this.majorRanks.get(sid);
    return r === undefined ? '—' : '' + r;
  }

  private rankText(s: StudentRecord): string {
    if (this.sort === SORT_MAJOR) {
      const mr: number | undefined = this.majorRanks.get(s.sid);
      return mr === undefined ? '' : '专业 ' + mr + ' 名';
    }
    const r: number | undefined = this.ranks.get(s.sid);
    return r === undefined ? '' : r + ' 名';
  }

  // ── 学生详情 ──

  private detail(): StudentRecord | undefined {
    if (this.detailSid.length === 0) {
      return undefined;
    }
    return this.students.find((s: StudentRecord): boolean => s.sid === this.detailSid);
  }

  private detailSubtitle(): string {
    const s: StudentRecord | undefined = this.detail();
    if (!s) {
      return '';
    }
    const cls: string = fieldValue(s, KEY_CLASS);
    const major: string = fieldValue(s, KEY_MAJOR);
    return s.sid + (cls.length > 0 ? ' · ' + cls : '') + (major.length > 0 && major !== cls ? ' · ' + major : '');
  }

  private labelOf(key: string): string {
    return key;
  }

  // 常用信息：姓名/学号/专业/班级在标题区，宿舍单独一块
  private coreRows(): FieldEntry[] {
    const s: StudentRecord | undefined = this.detail();
    if (!s) {
      return [] as FieldEntry[];
    }
    return coreFields(s).filter((f: FieldEntry): boolean => {
      return CORE_HEAD_KEYS.indexOf(f.key) < 0 && CONTACT_KEYS.indexOf(f.key) < 0 &&
        DORM_KEYS.indexOf(f.key) < 0;
    });
  }

  // 性别、出生日期排在宿舍前面；其余排在宿舍后面
  private coreRowsTop(): FieldEntry[] {
    const top: string[] = ['性别', '出生日期'];
    return this.coreRows().filter((f: FieldEntry): boolean => {
      return top.indexOf(f.key) >= 0;
    });
  }

  private coreRowsBottom(): FieldEntry[] {
    const top: string[] = ['性别', '出生日期'];
    return this.coreRows().filter((f: FieldEntry): boolean => {
      return top.indexOf(f.key) < 0;
    });
  }

  // 联系方式：顺序固定，缺值不跳过，让「没填」看得出来
  private contactRows(): FieldEntry[] {
    const s: StudentRecord | undefined = this.detail();
    if (!s) {
      return [] as FieldEntry[];
    }
    const out: FieldEntry[] = [];
    for (let i = 0; i < CONTACT_KEYS.length; i++) {
      out.push({ key: CONTACT_KEYS[i], value: fieldValue(s, CONTACT_KEYS[i]) });
    }
    return out;
  }

  private contactLabel(key: string): string {
    return key;
  }

  @Builder
  contactBlock() {
    Column() {
      ForEach(this.contactRows(), (f: FieldEntry) => {
        Row() {
          Column() {
            Text(this.contactLabel(f.key))
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
            if (f.key === '家庭电话') {
              Text('另一位家长')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
                .margin({ top: 1 })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .width(118)

          if (f.value.length === 0) {
            Text('未填')
              .fontSize(15)
              .fontColor($r('app.color.text_tertiary'))
              .layoutWeight(1)
          } else {
            Text(f.value)
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('拨打')
              .fontSize(13)
              .fontColor($r('app.color.brand'))
              .margin({ left: 8 })
          }
        }
        .width('100%')
        .height(44)
        .alignItems(VerticalAlign.Center)
        .border({ width: { bottom: 1 }, color: $r('app.color.line') })
        .onClick(() => {
          if (f.value.length > 0) {
            this.dial(f.value);
          }
        })
        .gesture(
          LongPressGesture()
            .onAction(() => {
              if (f.value.length > 0) {
                this.openEdit(f.key, f.value);
              }
            })
        )
      }, (f: FieldEntry) => this.detailSid + '|contact|' + f.key)
    }
    .width('100%')
    .margin({ top: 6 })
  }

  private moreRows(): FieldEntry[] {
    const s: StudentRecord | undefined = this.detail();
    if (!s) {
      return [] as FieldEntry[];
    }
    return moreFields(s);
  }

  private gradeRows(): FieldEntry[] {
    const s: StudentRecord | undefined = this.detail();
    if (!s) {
      return [] as FieldEntry[];
    }
    return gradesOf(this.grades, s.sid);
  }

  private moreCount(): number {
    let n: number = 0;
    const rows: FieldEntry[] = this.moreRows();
    for (let i = 0; i < rows.length; i++) {
      if (rows[i].key !== '分组') {
        n++;
      }
    }
    return n;
  }


  // 表单里的字段标题：名称 + 必填/选填标识
  @Builder
  fieldLabel(label: string, required: boolean) {
    Row({ space: 6 }) {
      Text(label)
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
      Text(required ? '必填' : '选填')
        .fontSize(13)
        .fontColor(required ? $r('app.color.danger') : $r('app.color.text_tertiary'))
        .padding({ left: 5, right: 5, top: 1, bottom: 1 })
        .backgroundColor(required ? $r('app.color.danger_soft') : $r('app.color.page_bg'))
        .borderRadius(4)
    }
    .width('100%')
    .margin({ top: 14, bottom: 5 })
  }

  // ── 单项编辑 ──

  private openEdit(key: string, value: string): void {
    this.editKey = key;
    this.editValue = value;
    this.editIsNew = false;
    this.editShow = true;
  }

  private openAddField(): void {
    this.editKey = '';
    this.editValue = '';
    this.editIsNew = true;
    this.editShow = true;
  }

  private saveEdit(): void {
    const key: string = this.editKey.trim();
    if (key.length === 0) {
      showToast(this.getUIContext(), '先填这一项叫什么');
      return;
    }
    WorkStore.get().setStudentField(this.detailSid, key, this.editValue.trim());
    this.editShow = false;
    showToast(this.getUIContext(), '已保存');
  }

  // ── 编辑信息表单（精简版） ──

  private openForm(): void {
    const me: StudentRecord | undefined = this.detail();
    if (me === undefined) {
      return;
    }
    this.formName = fieldValue(me, '姓名');
    this.formClass = fieldValue(me, '班级');
    this.formGender = fieldValue(me, '性别');
    this.formPolitics = fieldValue(me, '政治面貌');
    // v1.5 只有一个标准列；老数据已在启动时迁移，这里再兜一层旧列名
    let phone: string = fieldValue(me, '学生电话');
    if (phone.length === 0) {
      phone = fieldValue(me, '手机号');
    }
    if (phone.length === 0) {
      phone = fieldValue(me, '联系电话');
    }
    this.formPhoneKey = '学生电话';
    this.formPhone = phone;
    this.formErrName = '';
    this.formErrPhone = '';
    this.formShow = true;
  }

  private isPhoneLoose(v: string): boolean {
    for (let i = 0; i < v.length; i++) {
      const c: string = v.charAt(i);
      const isDigit: boolean = c >= '0' && c <= '9';
      if (!isDigit && c !== '-' && c !== '+' && c !== ' ') {
        return false;
      }
    }
    return true;
  }

  private isPhoneLike(v: string): boolean {
    if (v.length !== 11 || v.charAt(0) !== '1') {
      return false;
    }
    for (let i = 0; i < v.length; i++) {
      const c: string = v.charAt(i);
      if (c < '0' || c > '9') {
        return false;
      }
    }
    return true;
  }

  private saveForm(): void {
    const me: StudentRecord | undefined = this.detail();
    if (me === undefined) {
      return;
    }
    const name: string = this.formName.trim();
    const phone: string = this.formPhone.trim();
    this.formErrName = name.length === 0 ? '姓名是必填项，不能空着' : '';
    // 学生电话可能是手机，也可能是座机（0731-8838xxxx），只做宽松校验：数字、横杠、加号之外的别填
    this.formErrPhone = (phone.length > 0 && !this.isPhoneLoose(phone)) ?
      '电话只能填数字，可以带横杠或加号' : '';
    if (this.formErrName.length > 0 || this.formErrPhone.length > 0) {
      showToast(this.getUIContext(), '有一项需要改一下');
      return;
    }
    const store: WorkStore = WorkStore.get();
    if (name !== fieldValue(me, '姓名')) {
      store.setStudentField(this.detailSid, '姓名', name);
    }
    if (this.formClass.trim() !== fieldValue(me, '班级')) {
      store.setStudentField(this.detailSid, '班级', this.formClass.trim());
    }
    if (this.formGender !== fieldValue(me, '性别')) {
      store.setStudentField(this.detailSid, '性别', this.formGender);
    }
    if (phone !== this.formPhone.trim() || phone !== fieldValue(me, this.formPhoneKey)) {
      store.setStudentField(this.detailSid, this.formPhoneKey, phone);
    }
    if (this.formPolitics.trim() !== fieldValue(me, '政治面貌')) {
      store.setStudentField(this.detailSid, '政治面貌', this.formPolitics.trim());
    }
    this.formShow = false;
    showToast(this.getUIContext(), '已保存');
  }

  private clearEdit(): void {
    WorkStore.get().setStudentField(this.detailSid, this.editKey.trim(), '');
    this.editShow = false;
    showToast(this.getUIContext(), '已清空这一项');
  }

  // ── 宿舍 ──

  // dormText() 是给人看的写法（「滨湖1栋 653」），和房间的 key（「滨湖1栋-653」）不同，
  // 判断「是不是现在这间」必须用原值
  private dormKeyRaw(): string {
    const me: StudentRecord | undefined = this.detail();
    return me === undefined ? '' : dormKeyOf(me);
  }

  private dormText(): string {
    const me: StudentRecord | undefined = this.detail();
    if (me === undefined) {
      return '';
    }
    if (isOutside(me)) {
      return '外宿';
    }
    const key: string = dormKeyOf(me);
    if (key.length === 0) {
      return '未分配';
    }
    // 显示时把楼栋与房号分开，和宿舍页的写法一致
    const idx: number = key.lastIndexOf('-');
    return idx > 0 ? key.substring(0, idx) + ' ' + key.substring(idx + 1) : key;
  }

  private outsideText(): string {
    const me: StudentRecord | undefined = this.detail();
    return me === undefined ? '' : outsideNote(me);
  }

  private detailOutside(): boolean {
    const me: StudentRecord | undefined = this.detail();
    return me !== undefined && isOutside(me);
  }

  // 选宿舍面板里的房间，按楼栋分组
  private dormGroups(): DormGroup[] {
    const rooms: DormRoom[] = buildRooms(this.students, WorkStore.get().dormCap);
    const key: string = this.dormQ.trim();
    const filtered: DormRoom[] = key.length === 0 ? rooms : rooms.filter((r: DormRoom): boolean => {
      return r.key.indexOf(key) >= 0 || r.room.indexOf(key) >= 0;
    });
    return groupRooms(filtered);
  }

  // 写入宿舍：同时维护「宿舍」「宿舍楼」「房间号」三列，避免详情里出现两套
  private applyDorm(value: string): void {
    const key: string = value.trim();
    if (key.length === 0) {
      return;
    }
    const store: WorkStore = WorkStore.get();
    if (key === '外宿') {
      store.setStudentField(this.detailSid, '宿舍', '外宿');
      store.setStudentField(this.detailSid, '宿舍楼', '');
      store.setStudentField(this.detailSid, '房间号', '');
      this.dormShow = false;
      return;
    }
    if (key === '未分配') {
      store.setStudentField(this.detailSid, '宿舍', '');
      store.setStudentField(this.detailSid, '宿舍楼', '');
      store.setStudentField(this.detailSid, '房间号', '');
      this.dormShow = false;
      return;
    }
    const idx: number = key.lastIndexOf('-');
    const building: string = idx > 0 ? key.substring(0, idx).trim() : '';
    const room: string = idx > 0 ? key.substring(idx + 1).trim() : key;
    store.setStudentField(this.detailSid, '宿舍', key);
    store.setStudentField(this.detailSid, '宿舍楼', building);
    store.setStudentField(this.detailSid, '房间号', room);
    this.dormShow = false;
  }

  private openDetail(s: StudentRecord): void {
    this.flushNote();
    this.detailSid = s.sid;
    this.noteDraft = fieldValue(s, KEY_REMARK);
    this.noteState = '';
    this.moreOpen = false;
  }

  // 宿舍页点了某个人 → 直接打开他的详情
  @Monitor('openSeq')
  onOpenFromDorm(monitor: IMonitor): void {
    if (this.openSid.length === 0) {
      return;
    }
    const target: StudentRecord | undefined =
      this.students.find((s: StudentRecord): boolean => s.sid === this.openSid);
    if (target !== undefined) {
      this.openDetail(target);
    }
  }

  // 同宿舍的其他同学
  private roommates(): StudentRecord[] {
    const me: StudentRecord | undefined = this.detail();
    if (me === undefined) {
      return [];
    }
    const key: string = dormKeyOf(me);
    if (key.length === 0) {
      return [];
    }
    return this.students.filter((s: StudentRecord): boolean => s.sid !== me.sid && dormKeyOf(s) === key);
  }

  private detailPhone(): string {
    const me: StudentRecord | undefined = this.detail();
    if (me === undefined) {
      return '';
    }
    let p: string = fieldValue(me, '学生电话');
    if (p.length === 0) {
      p = fieldValue(me, '手机号');
    }
    if (p.length === 0) {
      p = fieldValue(me, '手机');
    }
    return p;
  }

  private dormOfDetail(): string {
    const me: StudentRecord | undefined = this.detail();
    return me === undefined ? '' : dormKeyOf(me);
  }

  private closeDetail(): void {
    this.flushNote();
    if (this.detailSid.length === 0) {
      return;
    }
    // 面板先滑出屏幕再卸载，点「收起」和点遮罩关闭也有动画
    this.noExitT = true;
    this.getUIContext().animateTo({
      duration: 240,
      curve: Curve.EaseIn,
      onFinish: (): void => {
        this.detailSid = '';
        this.sheetY = 0;
        this.noExitT = false;
        // 从宿舍点过来的：关掉详情就回到那间宿舍，不用重新找
        const back: string = NavBus.get().fromRoom;
        if (back.length > 0) {
          NavBus.get().openRoom(back);
        }
      }
    }, (): void => {
      this.sheetY = 900;
    });
  }

  private toggleStar(on: boolean): void {
    if (this.detailSid.length > 0) {
      WorkStore.get().setStar(this.detailSid, on);
    }
  }

  // 备注写完后稍等片刻自动保存，不需要点保存按钮
  private onNoteChange(value: string): void {
    this.noteDraft = value;
    this.noteState = '';
    if (this.noteTimer >= 0) {
      clearTimeout(this.noteTimer);
    }
    this.noteTimer = setTimeout((): void => {
      this.noteTimer = -1;
      this.flushNote();
    }, 600);
  }

  private flushNote(): void {
    if (this.noteTimer >= 0) {
      clearTimeout(this.noteTimer);
      this.noteTimer = -1;
    }
    if (this.detailSid.length > 0) {
      WorkStore.get().setRemark(this.detailSid, this.noteDraft.trim());
      this.noteState = '已自动保存';
    }
  }

  // 点了电话号码：打开系统拨号界面，号码已经填好
  private dial(phone: string): void {
    const number: string = cleanPhone(phone);
    if (number.length < 5) {
      showToast(this.getUIContext(), '这个号码看起来不完整，已复制');
      this.copyValue(phone);
      return;
    }
    dialNumber(this.getUIContext(), number);
  }

  // 名称里带「电话」「手机」，值也像个号码，才给「拨打」
  private isPhoneEntry(f: FieldEntry): boolean {
    if (f.key.indexOf('电话') < 0 && f.key.indexOf('手机') < 0) {
      return false;
    }
    const n: string = cleanPhone(f.value);
    return n.length >= 5 && n.length <= 15;
  }

  private copyValue(value: string): void {
    if (value.length === 0) {
      return;
    }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      showToast(this.getUIContext(), '已复制：' + value);
    }).catch(() => {
      showToast(this.getUIContext(), '复制失败，请重试');
    });
  }

  // ── 界面样式 ──

  private chipBg(on: boolean): ResourceColor {
    return on ? $r('app.color.brand') : $r('app.color.card_bg');
  }

  private chipText(on: boolean): ResourceColor {
    return on ? $r('app.color.card_bg') : $r('app.color.text_primary');
  }

  @Builder
  groupHeader(title: string) {
    Text(title)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_tertiary'))
      .width('100%')
      .padding({ left: 0, right: 0, top: 16, bottom: 6 })
      .backgroundColor($r('app.color.page_bg'))
  }

  @Builder
  markText(text: string, color: ResourceColor) {
    Text('· ' + text)
      .fontSize(13)
      .fontColor(color)
  }

  @Builder
  studentRow(s: StudentRecord) {
    Row() {
      Column() {
        Row({ space: 6 }) {
          Text(s.name.length > 0 ? s.name : '（无姓名）')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (isStar(s)) {
            Text('★')
              .fontSize(14)
              .fontColor($r('app.color.brand'))
          }
        }
        Row({ space: 4 }) {
          Text(fieldValue(s, KEY_CLASS).length > 0 ? fieldValue(s, KEY_CLASS) : '未分班')
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
          Text('· ' + (s.sid.length > 0 ? s.sid : '无学号'))
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
        }
        .margin({ top: 3 })
        if (failedCount(this.grades, s.sid) > 0) {
          this.markText('不及格 ' + failedCount(this.grades, s.sid) + ' 门', $r('app.color.danger'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Column() {
        Text(this.hasGrade(s.sid) ? this.scoreNum(s.sid) : '无成绩')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .fontColor(this.hasGrade(s.sid) ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
        Text(this.rankText(s))
          .fontSize(12)
          .maxLines(1)
          .fontColor($r('app.color.text_tertiary'))
          .margin({ top: 2 })
      }
      .width(76)
      .alignItems(HorizontalAlign.End)
      .margin({ left: 8 })
    }
    .width('100%')
    .padding({ left: 0, right: 0, top: 14, bottom: 14 })
    .border({ width: { bottom: 1 }, color: $r('app.color.line') })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .onClick(() => {
      this.openDetail(s);
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        PageHeader({ title: '学生', subtitle: this.subtitleText() })
        Search({ value: this.keyword, placeholder: '搜索姓名、学号、生源地' })
          .height(38)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ left: 22, right: 22 })
          .onChange((value: string) => {
            this.keyword = value;
          })
        Row() {
          Button('筛选' + (advancedCount(this.currentFilter()) > 0 ? ' · ' + advancedCount(this.currentFilter()) : '') +
          ' ▾')
            .type(ButtonType.Normal)
            .height(40)
            .responseRegion({ x: 0, y: -2, width: '100%', height: 44 })
            .fontSize(13)
            .padding({ left: 0, right: 0 })
            .borderRadius(0)
            .backgroundColor(Color.Transparent)
            .fontColor(advancedCount(this.currentFilter()) > 0 ? $r('app.color.brand') : $r('app.color.text_secondary'))
            .fontWeight(FontWeight.Medium)
            .onClick(() => {
              this.sheetShow = true;
            })
          Blank()
          Button('排序：' + this.sortName() + ' ▾')
            .type(ButtonType.Normal)
            .height(40)
            .responseRegion({ x: 0, y: -2, width: '100%', height: 44 })
            .fontSize(13)
            .padding({ left: 0, right: 0 })
            .borderRadius(0)
            .backgroundColor(Color.Transparent)
            .fontColor($r('app.color.text_secondary'))
            .fontWeight(FontWeight.Medium)
            .onClick(() => {
              this.sortShow = true;
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
        .margin({ top: 10 })

        if (this.students.length === 0) {
          Column() {
            EmptyHint({
              title: '还没有学生数据',
              desc: '在电脑上打开工作台，点「手机同步」，用手机扫二维码即可取数；也可以导入从教务、学工系统导出的表格。',
              buttonLabel: '去导入',
              onAction: (): void => {
                this.onGoImport();
              }
            })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: 20, right: 20 })
        } else if (this.filtered().length === 0) {
          Column() {
            EmptyHint({
              title: '没有符合条件的学生',
              desc: '可以换一个关键词，或在「筛选」里点「重置」查看所有学生。'
            })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: 20, right: 20 })
        } else {
          List({ space: 0, scroller: this.scroller }) {
            ForEach(this.view(), (g: StudentGroup) => {
              ListItemGroup({ header: this.groupHeader(g.title) }) {
                ForEach(g.list, (s: StudentRecord) => {
                  ListItem() {
                    this.studentRow(s)
                  }
                }, (s: StudentRecord) => s.sid + s.name + (s.star ? '1' : '0') + (hasRemark(s) ? '1' : '0') +
                  '#' + this.version)
              }
            }, (g: StudentGroup) => g.key + g.list.length + '|' + this.signature(g.list) + '#' + this.version)
          }
          .layoutWeight(1)
          .padding({ left: 22, right: 22, top: 0, bottom: 16 })
          .scrollBar(BarState.Off)
          .sticky(StickyStyle.Header)
          .backgroundColor($r('app.color.page_bg'))
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.page_bg'))

      // ── 筛选面板 ──
      SheetShell({
        show: this.sheetShow,
        fillHeight: true,
        onDragClose: (): void => {
          this.sheetShow = false;
        }
      }) {
        Column() {
          Row() {
            Text('筛选')
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Button('重置')
              .type(ButtonType.Normal)
              .height(32)
              .fontSize(13)
              .padding({ left: 10, right: 10 })
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor(Color.Transparent)
              .onClick(() => {
                this.clearFilters();
              })
            Button('完成')
              .type(ButtonType.Normal)
              .height(32)
              .fontSize(13)
              .padding({ left: 14, right: 14 })
              .borderRadius(10)
              .backgroundColor($r('app.color.brand'))
              .fontColor($r('app.color.card_bg'))
              .margin({ left: 8 })
              .onClick(() => {
                this.sheetShow = false;
              })
          }
          .width('100%')

          Scroll() {
            Column() {
              ForEach(this.sections(), (sec: FilterSec) => {
                FilterSection({
                  title: sec.title, values: sec.values, selected: sec.selected,
                  onPick: (v: string): void => {
                    this.setFilter(sec.kind, v);
                  }
                })
              }, (sec: FilterSec) => sec.kind + '|' + sec.values.length + '|' + sec.selected.join(','))

              Text('标记')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
                .margin({ top: 14 })
              Flex({ wrap: FlexWrap.Wrap }) {
                FilterChip({
                  label: '重点关注的学生', on: this.fStar, onPick: (): void => {
                    this.fStar = !this.fStar;
                  }
                })
                FilterChip({
                  label: '有备注的学生', on: this.fRemark, onPick: (): void => {
                    this.fRemark = !this.fRemark;
                  }
                })
              }
              .width('100%')
              .margin({ top: 8 })

              Text('同一项里选多个，符合其中一个就会显示；不同项之间要同时符合。再点一次已选的可以取消。' +
                '学业情况按成绩表的「不及格门数」统计。')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
                .margin({ top: 6, bottom: 20 })
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .align(Alignment.Top)
          .edgeEffect(EdgeEffect.Spring)
        }
        .padding({ left: 20, right: 20, top: 4, bottom: 8 })
      }


      // ── 排序面板 ──
      SheetShell({
        show: this.sortShow,
        onDragClose: (): void => {
          this.sortShow = false;
        }
      }) {
        Column() {
          Text('排序')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(SORTS, (item: string[]) => {
              FilterChip({
                label: item[1], on: this.sort === item[0], onPick: (): void => {
                  this.sort = item[0];
                  WorkStore.get().setSortMode(item[0]);
                  this.sortShow = false;
                  // 换一种排序后回到名单顶部
                  setTimeout((): void => {
                    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
                  }, 80);
                }
              })
            }, (item: string[]) => item[0])
          }
          .width('100%')
          .margin({ top: 14 })
          Text('按班级、按专业看成绩时，各段内部按加权平均成绩从高到低；「按专业看成绩」显示专业内名次，' +
            '其余方式显示全部名次，同分同名次。没有成绩的学生排在最后。')
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .margin({ top: 6, bottom: 28 })
        }
        .padding({ left: 20, right: 20, top: 4 })
      }

      // ── 学生详情 ──
      if (this.detailSid.length > 0) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.closeDetail();
          })
          .transition(SHEET_SCRIM_T)
      }
      if (this.detailSid.length > 0) {
        Column() {
          // 拖拽把手：往下拖关闭详情
          Row() {
            Row()
              .width(36)
              .height(4)
              .borderRadius(2)
              .backgroundColor($r('app.color.line'))
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .margin({ bottom: 14 })
          Row() {
            Column() {
              Text(this.detail() ? (this.detail() as StudentRecord).name : '')
                .fontSize(22)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text(this.detailSubtitle())
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .margin({ top: 2 })
                .onClick(() => {
                  this.copyValue(this.detailSid);
                })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Button('收起')
              .height(32)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor($r('app.color.card_bg_soft'))
              .onClick(() => {
                this.closeDetail();
              })
          }
          .width('100%')
          // 头部要挡住下面滚动上来的内容，否则会叠在学号那行上
          .backgroundColor($r('app.color.card_bg'))
          .zIndex(1)

          Scroll() {
            Column() {
              // 成绩速览：三列等宽左对齐，数值只放数字，单位降为 12 号
              Row() {
                Column() {
                  Text('加权成绩')
                    .fontSize(13)
                    .fontColor($r('app.color.text_secondary'))
                  Text() {
                    Span(this.scoreNum(this.detailSid))
                      .fontSize(20)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.hasGrade(this.detailSid) ? $r('app.color.brand') :
                        $r('app.color.text_tertiary'))
                  }
                  .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                .padding({ right: 6 })

                Column() {
                  Text('全部名次')
                    .fontSize(13)
                    .fontColor($r('app.color.text_secondary'))
                  Text() {
                    Span(this.rankNum(this.detailSid))
                      .fontSize(20)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                    Span(this.rankNum(this.detailSid) === '—' ? '' : ' 名')
                      .fontSize(13)
                      .fontColor($r('app.color.text_secondary'))
                  }
                  .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                .padding({ right: 6 })

                Column() {
                  Text('本专业')
                    .fontSize(13)
                    .fontColor($r('app.color.text_secondary'))
                  Text() {
                    Span(this.majorRankNum(this.detailSid))
                      .fontSize(20)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                    Span(this.majorRankNum(this.detailSid) === '—' ? '' : ' 名')
                      .fontSize(13)
                      .fontColor($r('app.color.text_secondary'))
                  }
                  .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
              .padding({ left: 12, right: 12, top: 12, bottom: 12 })
              .backgroundColor($r('app.color.card_bg_soft'))
              .borderRadius(10)

              // 联系方式：三个电话，点一下直接拨
              Row() {
                Text('联系方式')
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                Blank()
              }
              .width('100%')
              .margin({ top: 14, bottom: 2 })

              this.contactBlock()

              // 宿舍与室友
              Column() {
                Row() {
                  Text('宿舍')
                    .fontSize(13)
                    .fontColor($r('app.color.text_secondary'))
                  Blank()
                  Text(this.dormText())
                    .fontSize(15)
                    .fontColor(this.detailOutside() ? $r('app.color.text_secondary') :
                      $r('app.color.text_primary'))
                  if (this.dormOfDetail().length > 0 && !this.detailOutside()) {
                    Text('看这间')
                      .fontSize(13)
                      .fontColor($r('app.color.brand'))
                      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                      .backgroundColor($r('app.color.card_bg'))
                      .borderRadius(10)
                      .margin({ left: 10 })
                      .onClick(() => {
                        // 跨页跳转先关掉本层详情，避免弹层登记残留把底部导航一直压住；
                        // 房间号要在清详情之前取，清完就查不到这个学生了
                        const room: string = this.dormOfDetail();
                        this.detailSid = '';
                        this.sheetY = 0;
                        this.noExitT = false;
                        NavBus.get().openRoom(room);
                      })
                  }
                  Text('修改')
                    .fontSize(13)
                    .fontColor($r('app.color.brand'))
                    .margin({ left: 10 })
                    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                    .backgroundColor($r('app.color.card_bg'))
                    .borderRadius(10)
                    .onClick(() => {
                      setTimeout((): void => {
                        this.dormShow = true;
                      }, 150);
                    })
                }
                .width('100%')

                if (this.detailOutside()) {
                  Divider()
                    .color($r('app.color.line'))
                    .margin({ top: 10 })
                  Row() {
                    Text('外宿情况')
                      .fontSize(13)
                      .fontColor($r('app.color.text_secondary'))
                      .width(72)
                    Text(this.outsideText().length > 0 ? this.outsideText() :
                      '点这里写清楚：住哪、和谁住、家长是否知情')
                      .fontSize(14)
                      .fontColor(this.outsideText().length > 0 ? $r('app.color.text_primary') :
                        $r('app.color.text_tertiary'))
                      .layoutWeight(1)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Top)
                  .padding({ top: 10 })
                  .onClick(() => {
                    const me: StudentRecord | undefined = this.detail();
                    this.openEdit('外宿情况', me === undefined ? '' : outsideNote(me));
                  })
                } else if (this.roommates().length > 0) {
                  Row() {
                    Text('室友 ' + this.roommates().length + ' 人')
                      .fontSize(13)
                      .fontColor($r('app.color.text_tertiary'))
                    Blank()
                    Text('看整间宿舍')
                      .fontSize(13)
                      .fontColor($r('app.color.brand'))
                      .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                      .backgroundColor($r('app.color.card_bg'))
                      .borderRadius(10)
                      .margin({ right: 6 })
                      .onClick(() => {
                        // 跨页跳转先关掉本层详情，避免弹层登记残留把底部导航一直压住；
                        // 房间号要在清详情之前取，清完就查不到这个学生了
                        const room: string = this.dormOfDetail();
                        this.detailSid = '';
                        this.sheetY = 0;
                        this.noExitT = false;
                        NavBus.get().openRoom(room);
                      })
                  }
                  .width('100%')
                  .margin({ top: 12, bottom: 8 })

                  Flex({ wrap: FlexWrap.Wrap }) {
                    ForEach(this.roommates(), (m: StudentRecord) => {
                      Text(m.name)
                        .fontSize(13)
                        .fontColor($r('app.color.text_primary'))
                        .padding({ left: 11, right: 11, top: 5, bottom: 5 })
                        .backgroundColor($r('app.color.card_bg'))
                        .borderRadius(10)
                        .margin({ right: 6, bottom: 6 })
                        .onClick(() => {
                          this.openDetail(m);
                        })
                    }, (m: StudentRecord) => m.sid)
                  }
                  .width('100%')
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding({ left: 12, right: 12, top: 10, bottom: 4 })
              .backgroundColor($r('app.color.card_bg_soft'))
              .borderRadius(10)
              .margin({ top: 8 })

              // 基本信息：两列
              Row() {
                Text('基本信息')
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                Blank()
                Text('编辑信息')
                  .fontSize(13)
                  .fontColor($r('app.color.brand'))
                  .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                  .backgroundColor($r('app.color.brand_soft'))
                  .borderRadius(10)
                  .onClick(() => {
                    this.openForm();
                  })
              }
              .width('100%')
              .margin({ top: 14, bottom: 2 })
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.coreRows(), (f: FieldEntry) => {
                  Column() {
                    Row() {
                      Text(this.labelOf(f.key))
                        .fontSize(13)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    Row() {
                      Text(f.value)
                        .fontSize(15)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(LONG_KEYS.indexOf(f.key) >= 0 ? 2 : 1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)
                      if (this.isPhoneEntry(f)) {
                        Text('拨打')
                          .fontSize(13)
                          .fontColor($r('app.color.brand'))
                          .margin({ left: 10 })
                      }
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)
                    .margin({ top: 3 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .width(LONG_KEYS.indexOf(f.key) >= 0 ? '100%' : '50%')
                  .constraintSize({ minHeight: 40 })
                  .padding({ top: 6, bottom: 6, right: 10 })
                  .onClick(() => {
                    if (this.isPhoneEntry(f)) {
                      this.dial(f.value);
                    } else {
                      this.copyValue(f.value);
                    }
                  })
                  .gesture(
                    LongPressGesture()
                      .onAction(() => {
                        this.openEdit(f.key, f.value);
                      })
                  )
                }, (f: FieldEntry, index: number) => this.detailSid + '|core|' + f.key + index)
              }
              .width('100%')

              // 成绩信息：两列明细
              Row() {
                Text('成绩信息')
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                Blank()
              }
              .width('100%')
              .margin({ top: 14, bottom: 6 })
              Column() {
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(this.gradeRows(), (f: FieldEntry) => {
                    Column() {
                      Text(f.key)
                        .fontSize(13)
                        .fontColor($r('app.color.text_tertiary'))
                      Text(f.value)
                        .fontSize(15)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .margin({ top: 3 })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .width('50%')
                    .padding({ top: 6, bottom: 6, right: 10 })
                    .onClick(() => {
                      this.copyValue(f.value);
                    })
                  }, (f: FieldEntry, index: number) => this.detailSid + '|grade|' + f.key + index)
                }
                .width('100%')
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor($r('app.color.card_bg_soft'))
              .borderRadius(10)

              // 重点关注与备注
              Row() {
                Text('重点关注')
                  .fontSize(15)
                  .fontColor($r('app.color.text_primary'))
                Blank()
                Toggle({ type: ToggleType.Switch, isOn: !!this.detail() && isStar(this.detail() as StudentRecord) })
                  .selectedColor($r('app.color.brand'))
                  .onChange((on: boolean) => {
                    this.toggleStar(on);
                  })
              }
              .width('100%')
              .padding({ top: 18, bottom: 8 })

              Text('辅导员备注（保密，自动保存）')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
              TextArea({ text: this.noteDraft, placeholder: '点这里写备注，只保存在本机' })
                .height(88)
                .fontSize(14)
                .backgroundColor($r('app.color.card_bg_soft'))
                .borderRadius(10)
                .margin({ top: 6 })
                .onChange((value: string) => {
                  this.onNoteChange(value);
                })
              Text(this.noteState)
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
                .margin({ top: 4 })

              // 更多信息
              Row() {
                Text('更多信息')
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                Text('（' + this.moreCount() + ' 项）')
                  .fontSize(13)
                  .fontColor($r('app.color.text_tertiary'))
                  .margin({ left: 2 })
                Blank()
                Text(this.moreOpen ? '收起' : '展开')
                  .fontSize(13)
                  .fontColor($r('app.color.brand'))
                  .padding({ left: 8, right: 8, top: 8, bottom: 8 })
                  .margin({ right: 12 })
              }
              .width('100%')
              .padding({ top: 18, bottom: 10 })
              .onClick(() => {
                this.moreOpen = !this.moreOpen;
              })
              if (this.moreOpen) {
                Column() {
                  ForEach(this.moreRows(), (f: FieldEntry) => {
                    if (f.key === '分组') {
                      Text(f.value)
                        .fontSize(13)
                        .fontColor($r('app.color.text_tertiary'))
                        .width('100%')
                        .margin({ top: 12, bottom: 2 })
                    } else {
                      Row() {
                        Text(this.labelOf(f.key))
                          .fontSize(13)
                          .fontColor($r('app.color.text_secondary'))
                          .width(100)
                        Text(f.value)
                          .fontSize(14)
                          .fontColor($r('app.color.text_primary'))
                          .layoutWeight(1)
                          .maxLines(3)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .onClick(() => {
                            if (this.isPhoneEntry(f)) {
                              this.dial(f.value);
                            } else {
                              this.copyValue(f.value);
                            }
                          })
                        if (this.isPhoneEntry(f)) {
                          Text('拨打')
                            .fontSize(13)
                            .fontWeight(FontWeight.Medium)
                            .fontColor($r('app.color.card_bg'))
                            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                            .backgroundColor($r('app.color.brand'))
                            .borderRadius(10)
                            .margin({ left: 8 })
                            .onClick(() => {
                              this.dial(f.value);
                            })
                        }
                        Text('改')
                          .fontSize(13)
                          .fontColor($r('app.color.brand'))
                          .padding({ left: 8, top: 6, bottom: 6 })
                          .margin({ left: 8 })
                          .onClick(() => {
                            this.openEdit(f.key, f.value);
                          })
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)
                      .padding({ top: 6, bottom: 6 })
                      .gesture(
                        LongPressGesture()
                          .onAction(() => {
                            this.openEdit(f.key, f.value);
                          })
                      )
                    }
                  }, (f: FieldEntry, index: number) => this.detailSid + '|more|' + f.key + index)
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 4, bottom: 10 })
                .backgroundColor($r('app.color.page_bg'))
                .borderRadius(10)
              }

              Row() {
                Text('＋ 添加一项（如 家长姓名、学生类别）')
                  .fontSize(14)
                  .fontColor($r('app.color.brand'))
              }
              .width('100%')
              .padding({ top: 16, bottom: 40 })
              .onClick(() => {
                this.openAddField();
              })

            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)
          .clip(true)
          .edgeEffect(EdgeEffect.Spring)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .height('88%')
        .padding({ left: 22, right: 22, top: 18 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius({ topLeft: 20, topRight: 20 })
        .translate({ y: this.sheetY })
        .gesture(PanGesture({ fingers: 1, direction: PanDirection.Vertical, distance: 5 })
          .onActionUpdate((event: GestureEvent) => {
            this.sheetY = Math.max(0, event.offsetY);
          })
          .onActionEnd((event: GestureEvent) => {
            if (event.offsetY > 130) {
              this.closeDetail();
            } else {
              this.getUIContext().animateTo({ duration: 250, curve: curves.springMotion(0.38, 0.75) },
                (): void => {
                  this.sheetY = 0;
                });
            }
          }))
        .transition(this.noExitT ? TransitionEffect.IDENTITY : SHEET_PANEL_T)
        .onClick(() => {
        })
      }

      // ── 单项编辑 ──
      if (this.editShow) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.editShow = false;
          })
          .transition(SHEET_SCRIM_T)
        Column() {
          Text(this.editIsNew ? '添加一项' : '编辑「' + this.editKey + '」')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          if (this.editIsNew) {
            TextInput({ text: this.editKey, placeholder: '这一项叫什么，如 家长姓名' })
              .height(42)
              .fontSize(15)
              .backgroundColor($r('app.color.card_bg_soft'))
              .borderRadius(10)
              .margin({ top: 14 })
              .onChange((value: string) => {
                this.editKey = value;
              })
          }
          TextArea({ text: this.editValue, placeholder: this.editIsNew ? '内容' : '内容，留空表示清空' })
            .height(96)
            .fontSize(15)
            .backgroundColor($r('app.color.card_bg_soft'))
            .borderRadius(10)
            .margin({ top: 12 })
            .onChange((value: string) => {
              this.editValue = value;
            })
          Row({ space: 12 }) {
            Button(this.editIsNew ? '取消' : '清空')
              .layoutWeight(1)
              .height(40)
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.card_bg_soft'))
              .onClick(() => {
                if (this.editIsNew) {
                  this.editShow = false;
                } else {
                  this.clearEdit();
                }
              })
            Button('保存')
              .layoutWeight(1)
              .height(40)
              .fontSize(15)
              .backgroundColor($r('app.color.brand'))
              .onClick(() => {
                this.saveEdit();
              })
          }
          .margin({ top: 16 })
          .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ left: 20, right: 20, top: 20, bottom: 32 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius({ topLeft: 20, topRight: 20 })
        .transition(SHEET_PANEL_T)
      }

      // ── 编辑信息（精简表单） ──
      if (this.formShow) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.formShow = false;
          })
          .transition(SHEET_SCRIM_T)
        Column() {
          Row() {
            Column() {
              Text('编辑信息')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text('只改带班常用的几项，其余保持原样')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .margin({ top: 3 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Text('关闭')
              .fontSize(14)
              .fontColor($r('app.color.text_secondary'))
              .padding({ left: 10, right: 4, top: 6, bottom: 6 })
              .onClick(() => {
                this.formShow = false;
              })
          }
          .width('100%')

          Scroll() {
            Column() {
              Row() {
                Text('学号')
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                Text(this.detailSid)
                  .fontSize(13)
                  .fontColor($r('app.color.text_tertiary'))
                  .margin({ left: 8 })
                Blank()
                Text('名单主键，不在这里改')
                  .fontSize(13)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .width('100%')
              .margin({ top: 14 })

              this.fieldLabel('姓名', true)
              TextInput({ text: this.formName, placeholder: '学生姓名' })
                .height(42)
                .fontSize(15)
                .backgroundColor($r('app.color.card_bg_soft'))
                .borderRadius(10)
                .borderWidth(this.formErrName.length > 0 ? 1 : 0)
                .borderColor($r('app.color.danger'))
                .onChange((value: string) => {
                  this.formName = value;
                  this.formErrName = '';
                })
              if (this.formErrName.length > 0) {
                Text(this.formErrName)
                  .fontSize(13)
                  .fontColor($r('app.color.danger'))
                  .width('100%')
                  .margin({ top: 4 })
              }

              this.fieldLabel('班级', false)
              TextInput({ text: this.formClass, placeholder: '如 英语2401' })
                .height(42)
                .fontSize(15)
                .backgroundColor($r('app.color.card_bg_soft'))
                .borderRadius(10)
                .onChange((value: string) => {
                  this.formClass = value;
                })

              this.fieldLabel('性别', false)
              Row({ space: 8 }) {
                ForEach(['男', '女'], (g: string) => {
                  Text(g)
                    .fontSize(14)
                    .fontColor(this.formGender === g ? $r('app.color.card_bg') : $r('app.color.text_primary'))
                    .padding({ left: 18, right: 18, top: 8, bottom: 8 })
                    .backgroundColor(this.formGender === g ? $r('app.color.brand') : $r('app.color.page_bg'))
                    .borderRadius(10)
                    .onClick(() => {
                      this.formGender = this.formGender === g ? '' : g;
                    })
                }, (g: string) => g)
              }
              .width('100%')

              this.fieldLabel('学生电话', false)
              TextInput({ text: this.formPhone, placeholder: '手机或座机，可不填' })
                .height(42)
                .fontSize(15)
                .type(InputType.PhoneNumber)
                .backgroundColor($r('app.color.card_bg_soft'))
                .borderRadius(10)
                .borderWidth(this.formErrPhone.length > 0 ? 1 : 0)
                .borderColor($r('app.color.danger'))
                .onChange((value: string) => {
                  this.formPhone = value;
                  this.formErrPhone = '';
                })
              if (this.formErrPhone.length > 0) {
                Text(this.formErrPhone)
                  .fontSize(13)
                  .fontColor($r('app.color.danger'))
                  .width('100%')
                  .margin({ top: 4 })
              }

              this.fieldLabel('政治面貌', false)
              TextInput({ text: this.formPolitics, placeholder: '如 团员、群众、预备党员' })
                .height(42)
                .fontSize(15)
                .backgroundColor($r('app.color.card_bg_soft'))
                .borderRadius(10)
                .onChange((value: string) => {
                  this.formPolitics = value;
                })

              Text('出生日期、家庭地址、家长电话、证件号码等，需要时在详情里长按那一项单独修改。')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
                .margin({ top: 16, bottom: 8 })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)

          Button('保存')
            .width('100%')
            .height(44)
            .fontSize(15)
            .backgroundColor($r('app.color.brand'))
            .margin({ top: 10 })
            .onClick(() => {
              this.saveForm();
            })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .height('74%')
        .padding({ left: 20, right: 20, top: 18, bottom: 24 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius({ topLeft: 20, topRight: 20 })
        .transition(SHEET_PANEL_T)
      }

      // ── 选宿舍 ──
      if (this.dormShow) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.dormShow = false;
          })
          .transition(SHEET_SCRIM_T)
        Column() {
          Row() {
            Column() {
              Text('选宿舍')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text('现在：' + this.dormText())
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .margin({ top: 3 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Button('收起')
              .height(30)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor($r('app.color.page_bg'))
              .onClick(() => {
                this.dormShow = false;
              })
          }
          .width('100%')

          TextInput({ text: this.dormQ, placeholder: '搜楼栋或房间号' })
            .height(38)
            .fontSize(14)
            .backgroundColor($r('app.color.card_bg_soft'))
            .borderRadius(10)
            .margin({ top: 10 })
            .onChange((value: string) => {
              this.dormQ = value;
            })

          Row() {
            Text('外宿')
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
            Text('走读、不住校内')
              .fontSize(13)
              .fontColor($r('app.color.text_tertiary'))
              .margin({ left: 8 })
            Blank()
            Text('选这个')
              .fontSize(13)
              .fontColor($r('app.color.brand'))
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 12, bottom: 12 })
          .backgroundColor($r('app.color.page_bg'))
          .borderRadius(10)
          .margin({ top: 10 })
          .onClick(() => {
            this.applyDorm('外宿');
          })

          Row() {
            Text('未分配')
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
            Text('先不分，留空')
              .fontSize(13)
              .fontColor($r('app.color.text_tertiary'))
              .margin({ left: 8 })
            Blank()
            Text('选这个')
              .fontSize(13)
              .fontColor($r('app.color.brand'))
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 12, bottom: 12 })
          .backgroundColor($r('app.color.page_bg'))
          .borderRadius(10)
          .margin({ top: 8 })
          .onClick(() => {
            this.applyDorm('未分配');
          })

          Row({ space: 8 }) {
            TextInput({ text: this.newRoom, placeholder: '新房间，如 滨湖3栋-501' })
              .height(38)
              .fontSize(14)
              .layoutWeight(1)
              .backgroundColor($r('app.color.card_bg_soft'))
              .borderRadius(10)
              .onChange((value: string) => {
                this.newRoom = value;
              })
            Button('用这间')
              .height(36)
              .fontSize(13)
              .backgroundColor($r('app.color.brand'))
              .onClick(() => {
                const room: string = this.newRoom.trim();
                if (room.length === 0) {
                  showToast(this.getUIContext(), '先填房间号');
                  return;
                }
                this.applyDorm(room);
                this.newRoom = '';
              })
          }
          .width('100%')
          .margin({ top: 10 })

          Scroll() {
            Column() {
              ForEach(this.dormGroups(), (g: DormGroup) => {
                Text(g.building + ' · ' + g.rooms.length + ' 间')
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                  .padding({ left: 4, top: 12, bottom: 6 })
                ForEach(g.rooms, (r: DormRoom) => {
                  Row() {
                    Text(r.room)
                      .fontSize(15)
                      .fontColor($r('app.color.text_primary'))
                    Text(r.members.length + '/' + r.cap)
                      .fontSize(13)
                      .fontColor(r.free > 0 ? $r('app.color.text_tertiary') : $r('app.color.danger'))
                      .margin({ left: 8 })
                    Blank()
                    if (this.dormKeyRaw() === r.key) {
                      Text('当前')
                        .fontSize(13)
                        .fontColor($r('app.color.brand'))
                    } else {
                      Text('选这个')
                        .fontSize(13)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                  }
                  .width('100%')
                  .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                  .backgroundColor($r('app.color.page_bg'))
                  .borderRadius(10)
                  .margin({ bottom: 6 })
                  .onClick(() => {
                    this.applyDorm(r.key);
                  })
                }, (r: DormRoom) => r.key + '|' + r.members.length)
              }, (g: DormGroup) => g.building + '|' + g.rooms.length)
            }
            .width('100%')
          }
          .layoutWeight(1)
          .margin({ top: 6 })
          .scrollBar(BarState.Off)
          .align(Alignment.Top)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .height('82%')
        .padding({ left: 20, right: 20, top: 18, bottom: 20 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius({ topLeft: 20, topRight: 20 })
        .transition(SHEET_PANEL_T)
      }

    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
