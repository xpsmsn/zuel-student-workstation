// 页签二 · 日程：日历看板、待办、校历作息
import { EmptyHint, PageHeader, SHEET_PANEL_T, SHEET_SCRIM_T } from '../../common/Widgets';
import { WorkStore } from '../../model/Store';
import { TodoItem } from '../../model/Types';
import { openExternalLink, showToast } from '../../common/UiHelper';
import { BackGate, BackCloser } from '../../model/BackGate';
import { SemesterSetting, fullDateCn, parseDate, toText, weekNoOf, weekRangeOf, weekStartOf, weekdayCn } from '../../model/Semester';

const WEEK_HEAD: string[] = ['日', '一', '二', '三', '四', '五', '六'];
const PRIORITY_LEVELS: string[] = ['普通', '重要', '紧急'];
const EMPTY_DATE: string = '9999-12-31';

function pad2(n: number): string {
  return n < 10 ? '0' + n : '' + n;
}

// 今天前后若干天的日期
function dateOf(offsetDays: number): string {
  const d: Date = new Date();
  d.setDate(d.getDate() + offsetDays);
  return d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
}

// 日期必须是「年-月-日」的形式，月份和日期在合理范围内
function isValidDate(text: string): boolean {
  if (text.length !== 10 || text.charAt(4) !== '-' || text.charAt(7) !== '-') {
    return false;
  }
  const year: string = text.substring(0, 4);
  const month: string = text.substring(5, 7);
  const day: string = text.substring(8, 10);
  if (!/^\d+$/.test(year) || !/^\d+$/.test(month) || !/^\d+$/.test(day)) {
    return false;
  }
  const m: number = Number.parseInt(month, 10);
  const d: number = Number.parseInt(day, 10);
  return m >= 1 && m <= 12 && d >= 1 && d <= 31;
}

@ComponentV2
export struct ScheduleTab {
  @Local todos: TodoItem[] = [];
  @Local adding: boolean = false;
  @Local draftText: string = '';
  @Local draftDate: string = dateOf(0);
  @Local draftPriority: string = '普通';
  @Local draftStart: string = '';
  @Local draftEnd: string = '';
  // 校历作息页
  @Local calShow: boolean = false;
  // 校准周次
  @Local calibShow: boolean = false;
  // 学期设置在本组件的副本：改完立即按新值重算周次
  @Local sem: SemesterSetting = WorkStore.get().semester;
  @Local calibWeek: number = 1;
  @Local calibName: string = '';
  @Local calibWeeks: string = '18';
  // 全屏看图片：'' 表示没打开，'xiaoli' / 'kecheng'
  @Local zoomImg: string = '';
  // 双周日历：窗口第一天（周日）与选中的日期
  @Local winStart: string = toText(weekStartOf(new Date()));
  @Local selDate: string = dateOf(0);

  // ── 返回键联动：有弹层时，返回键先关弹层（见 model/BackGate）──
  private gateOpen: boolean = false;
  private readonly backCloser: BackCloser = (): boolean => {
    // 全屏看图是最上面一层，先关它
    if (this.zoomImg.length > 0) {
      this.zoomImg = '';
      return true;
    }
    this.adding = false;
    this.calShow = false;
    this.calibShow = false;
    return true;
  };

  @Monitor('adding', 'calShow', 'calibShow', 'zoomImg')
  onSheetsChanged(): void {
    const open: boolean = this.adding || this.calShow || this.calibShow || this.zoomImg.length > 0;
    if (open && !this.gateOpen) {
      BackGate.get().push(this.backCloser);
      this.gateOpen = true;
    } else if (!open && this.gateOpen) {
      BackGate.get().remove(this.backCloser);
      this.gateOpen = false;
    }
  }

  aboutToAppear(): void {
    this.reload();
    WorkStore.get().addListener((): void => {
      this.reload();
    });
  }

  private reload(): void {
    this.todos = WorkStore.get().data.todos;
    this.sem = WorkStore.get().semester;
  }

  private subtitleText(): string {
    let count = 0;
    this.todos.forEach((t: TodoItem) => {
      if (!t.done) {
        count++;
      }
    });
    if (this.todos.length === 0) {
      return '还没有待办';
    }
    if (count === 0) {
      return '待办都已完成';
    }
    return '还有 ' + count + ' 项待办未完成';
  }

  // 未完成的排在前面；同为未完成时日期早的排在前面
  private sorted(): TodoItem[] {
    return this.todos.slice().sort((a: TodoItem, b: TodoItem): number => {
      if (a.done !== b.done) {
        return a.done ? 1 : -1;
      }
      const da: string = a.date.length === 0 ? EMPTY_DATE : a.date;
      const db: string = b.date.length === 0 ? EMPTY_DATE : b.date;
      if (da !== db) {
        return da < db ? -1 : 1;
      }
      if (a.id === b.id) {
        return 0;
      }
      return a.id < b.id ? 1 : -1;
    });
  }

  // 日期在列表中的显示文字
  private dateLabel(t: TodoItem): string {
    if (t.date.length === 0) {
      return '未设日期';
    }
    if (t.date === dateOf(0)) {
      return '今天';
    }
    if (t.date === dateOf(1)) {
      return '明天';
    }
    if (t.date === dateOf(-1)) {
      return '昨天';
    }
    const month: string = t.date.substring(5, 7);
    const day: string = t.date.substring(8, 10);
    return Number.parseInt(month, 10) + '月' + Number.parseInt(day, 10) + '日';
  }

  // 已过期的未完成待办显示为红色
  private dateColor(t: TodoItem): ResourceColor {
    if (t.done) {
      return $r('app.color.text_tertiary');
    }
    if (t.date.length === 10 && t.date < dateOf(0)) {
      return Color.Red;
    }
    return $r('app.color.text_secondary');
  }

  private priorityColor(p: string): ResourceColor {
    if (p === '紧急') {
      return Color.Red;
    }
    // 圆点与芯片里「重要」是橙色，这里原来给的是品牌青，两处对不上
    if (p === '重要') {
      return $r('app.color.priority_mid');
    }
    return $r('app.color.brand');
  }

  private chipBg(p: string): ResourceColor {
    if (p === this.draftPriority) {
      if (p === '紧急') {
        return $r('app.color.danger_soft');
      }
      if (p === '重要') {
        return $r('app.color.accent_soft');
      }
      return $r('app.color.brand_soft');
    }
    return $r('app.color.page_bg');
  }

  private chipText(p: string): ResourceColor {
    if (p === '紧急') {
      return $r('app.color.danger');
    }
    if (p === '重要') {
      return $r('app.color.accent');
    }
    if (p === this.draftPriority) {
      return $r('app.color.brand');
    }
    return $r('app.color.text_primary');
  }

  // 今天是第几周，未设置时返回 0
  private weekNo(): number {
    return weekNoOf(this.sem, new Date());
  }

  private weekLabel(): string {
    const n: number = this.weekNo();
    return n > 0 ? '第 ' + n + ' 周' : '未设置学期';
  }

  private weekRangeText(): string {
    const sem: SemesterSetting = this.sem;
    const n: number = this.weekNo();
    if (n <= 0) {
      return '点右边「校准」填上第 1 周的日期';
    }
    return weekRangeOf(sem, n) + ' · 共 ' + sem.weeks + ' 周';
  }

  // 周次超出学期或还没开学时，给一句提示
  private weekHint(): string {
    const sem: SemesterSetting = this.sem;
    const n: number = this.weekNo();
    if (n <= 0) {
      return '还没设置学期，点「校准」填上今天的周次';
    }
    if (n > sem.weeks) {
      return '已超过本学期 ' + sem.weeks + ' 周，可能已经放假；新学期开学后记得校准';
    }
    return '';
  }

  private todayLine(): string {
    return '今天 ' + fullDateCn(new Date());
  }

  // 校准面板里预览：把今天定成第 N 周后，第 1 周从哪天开始
  private calibStart(): Date {
    const d: Date = weekStartOf(new Date());
    d.setDate(d.getDate() - (this.calibWeek - 1) * 7);
    return d;
  }

  private calibStartText(): string {
    return toText(this.calibStart());
  }

  private openCalib(): void {
    const sem: SemesterSetting = WorkStore.get().semester;
    const n: number = this.weekNo();
    this.calibWeek = n > 0 ? n : 1;
    this.calibName = sem.name;
    this.calibWeeks = '' + sem.weeks;
    this.calibShow = true;
  }

  private saveCalib(): void {
    const weeks: number = Number.parseInt(this.calibWeeks.trim(), 10);
    if (Number.isNaN(weeks) || weeks < 1 || weeks > 30) {
      showToast(this.getUIContext(), '总周数填 1 到 30 之间的数字');
      return;
    }
    const name: string = this.calibName.trim().length > 0 ? this.calibName.trim() : '本学期';
    const start: string = this.calibStartText();
    WorkStore.get().setSemester(name, start, weeks);
    this.sem = { name: name, start: start, weeks: weeks };
    this.calibShow = false;
    showToast(this.getUIContext(), '已设为第 ' + this.calibWeek + ' 周');
  }

  private openAdd(): void {
    this.draftText = '';
    this.draftStart = '';
    this.draftEnd = '';
    this.draftDate = this.selDate;
    this.draftPriority = '普通';
    this.adding = true;
  }

  // ── 时间（可选，默认全天） ──

  private hmNow(plusMin: number): Date {
    const d: Date = new Date();
    d.setHours(9 + plusMin, 0, 0, 0);
    return d;
  }

  private toHm(hour: number, minute: number): string {
    const h: string = hour < 10 ? '0' + hour : '' + hour;
    const m: string = minute < 10 ? '0' + minute : '' + minute;
    return h + ':' + m;
  }

  private pickTime(isStart: boolean): void {
    const cur: string = isStart ? this.draftStart : this.draftEnd;
    let d: Date = this.hmNow(isStart ? 0 : 1);
    if (cur.length === 5 && cur.charAt(2) === ':') {
      d = new Date();
      d.setHours(Number.parseInt(cur.substring(0, 2), 10), Number.parseInt(cur.substring(3, 5), 10), 0, 0);
    }
    this.getUIContext().showTimePickerDialog({
      selected: d,
      useMilitaryTime: true,
      onAccept: (value: TimePickerResult): void => {
        const hm: string = this.toHm(value.hour, value.minute);
        if (isStart) {
          this.draftStart = hm;
          if (this.draftEnd.length > 0 && this.draftEnd < hm) {
            this.draftEnd = '';
          }
        } else {
          this.draftEnd = hm;
        }
      }
    });
  }

  private clearTime(): void {
    this.draftStart = '';
    this.draftEnd = '';
  }

  // 时间摘要：14:00-14:45 / 14:00 起 / 到 14:45 / 全天
  private timeLabel(t: TodoItem): string {
    if (t.startTime.length > 0 && t.endTime.length > 0) {
      return t.startTime + '-' + t.endTime;
    }
    if (t.startTime.length > 0) {
      return t.startTime + ' 起';
    }
    if (t.endTime.length > 0) {
      return '到 ' + t.endTime;
    }
    return '';
  }

  private draftTimeText(): string {
    if (this.draftStart.length > 0 && this.draftEnd.length > 0) {
      return this.draftStart + '-' + this.draftEnd;
    }
    if (this.draftStart.length > 0) {
      return this.draftStart + ' 起';
    }
    if (this.draftEnd.length > 0) {
      return '到 ' + this.draftEnd;
    }
    return '全天';
  }

  private saveDraft(): void {
    const text: string = this.draftText.trim();
    if (text.length === 0) {
      showToast(this.getUIContext(), '请先填写待办内容');
      return;
    }
    if (!isValidDate(this.draftDate.trim())) {
      showToast(this.getUIContext(), '日期格式应为「年-月-日」，例如 2026-12-20');
      return;
    }
    const st: string = this.draftStart.trim();
    const et: string = this.draftEnd.trim();
    if (st.length > 0 && et.length > 0 && et < st) {
      showToast(this.getUIContext(), '结束时间不能早于开始时间');
      return;
    }
    WorkStore.get().addTodo(text, this.draftDate.trim(), this.draftPriority, st, et);
    this.adding = false;
  }

  private confirmDelete(t: TodoItem): void {
    const ui = this.getUIContext();
    const title: string = t.text;
    ui.showAlertDialog({
      message: '删除这项待办？删除后无法恢复。',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: Color.Red,
        action: (): void => {
          WorkStore.get().deleteTodo(t.id);
          showToast(ui, '已删除「' + title + '」');
        }
      }
    });
  }

  // ── 双周日历看板 ──

  private shiftDays(ds: string, n: number): string {
    const d: Date | undefined = parseDate(ds);
    if (d === undefined) {
      return ds;
    }
    d.setDate(d.getDate() + n);
    return toText(d);
  }

  // 窗口内 14 天
  private winDates(): string[] {
    const list: string[] = [];
    for (let i = 0; i < 14; i++) {
      list.push(this.shiftDays(this.winStart, i));
    }
    return list;
  }

  private mdCn(ds: string): string {
    return Number.parseInt(ds.substring(5, 7), 10) + '月' + Number.parseInt(ds.substring(8, 10), 10) + '日';
  }

  private dayNum(ds: string): number {
    return Number.parseInt(ds.substring(8, 10), 10);
  }

  private winTitle(): string {
    return this.mdCn(this.winStart) + ' — ' + this.mdCn(this.shiftDays(this.winStart, 13));
  }

  private weekNoOfDate(ds: string): number {
    const d: Date | undefined = parseDate(ds);
    return d === undefined ? 0 : weekNoOf(this.sem, d);
  }

  // 窗口跨第几周，如「第 14-15 周」
  private winWeekText(): string {
    const a: number = this.weekNoOfDate(this.winStart);
    const b: number = this.weekNoOfDate(this.shiftDays(this.winStart, 13));
    if (a <= 0 || b <= 0) {
      return '';
    }
    return a === b ? '第 ' + a + ' 周' : '第 ' + a + '-' + b + ' 周';
  }

  private isTodayDay(ds: string): boolean {
    return ds === dateOf(0);
  }

  // 某天的事项：未完成在前；有时间按时间排，全天的排在有时间之后；再按紧急程度
  private dayItems(ds: string): TodoItem[] {
    return this.todos.filter((t: TodoItem): boolean => t.date === ds)
      .sort((a: TodoItem, b: TodoItem): number => {
        if (a.done !== b.done) {
          return a.done ? 1 : -1;
        }
        const sa: string = a.startTime.length > 0 ? a.startTime : '99:99';
        const sb: string = b.startTime.length > 0 ? b.startTime : '99:99';
        if (sa !== sb) {
          return sa < sb ? -1 : 1;
        }
        return this.priRank(a.priority) - this.priRank(b.priority);
      });
  }

  private priRank(p: string): number {
    if (p === '紧急') {
      return 0;
    }
    return p === '重要' ? 1 : 2;
  }

  private kindOf(t: TodoItem): string {
    if (t.done) {
      return 'done';
    }
    if (t.priority === '紧急') {
      return 'high';
    }
    return t.priority === '重要' ? 'mid' : 'normal';
  }

  // 日期格里最多三个小点
  private dotKinds(ds: string): string[] {
    const list: string[] = [];
    const items: TodoItem[] = this.dayItems(ds);
    for (let i = 0; i < items.length && i < 3; i++) {
      list.push(this.kindOf(items[i]) + i);
    }
    return list;
  }

  private dotColor(k: string): ResourceColor {
    if (k.startsWith('done')) {
      return $r('app.color.text_tertiary');
    }
    if (k.startsWith('high')) {
      return $r('app.color.danger');
    }
    if (k.startsWith('mid')) {
      return $r('app.color.priority_mid');
    }
    return $r('app.color.brand');
  }

  private pickDay(ds: string): void {
    this.selDate = ds;
  }

  // 前/后翻一周
  private moveWin(n: number): void {
    this.winStart = this.shiftDays(this.winStart, n);
    const first: string = this.winStart;
    const last: string = this.shiftDays(first, 13);
    if (this.selDate < first || this.selDate > last) {
      this.selDate = first;
    }
  }

  private goToday(): void {
    this.winStart = toText(weekStartOf(new Date()));
    this.selDate = dateOf(0);
  }

  private selTitle(): string {
    const d: Date | undefined = parseDate(this.selDate);
    const week: string = d === undefined ? '' : ' ' + weekdayCn(d);
    const tail: string = this.isTodayDay(this.selDate) ? ' · 今天' : '';
    return this.mdCn(this.selDate) + week + tail;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        PageHeader({ title: '日程', subtitle: this.subtitleText() })
        Row({ space: 8 }) {
          Button('校历作息 · ' + this.weekLabel())
            .height(40)
            .borderRadius(10)
            .fontSize(14)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.card_bg'))
            .onClick(() => {
              this.calShow = true;
            })
          Button('新建待办')
            .height(40)
            .borderRadius(10)
            .fontSize(14)
            .fontColor($r('app.color.card_bg'))
            .backgroundColor($r('app.color.brand'))
            .onClick(() => {
              this.openAdd();
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })

        // ── 双周日历看板 ──
        Column() {
          Column() {
            Row() {
              Button('‹')
                .width(30)
                .height(30)
                .fontSize(20)
                .padding(0)
                .responseRegion({ x: -7, y: -7, width: 44, height: 44 })
                .fontColor($r('app.color.text_primary'))
                .backgroundColor($r('app.color.page_bg'))
                .onClick(() => {
                  this.moveWin(-7);
                })
              Column() {
                Text(this.winTitle())
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                if (this.winWeekText().length > 0) {
                  Text(this.winWeekText())
                    .fontSize(13)
                    .fontColor($r('app.color.text_tertiary'))
                    .margin({ top: 2 })
                }
              }
              .alignItems(HorizontalAlign.Center)
              .layoutWeight(1)
              Button('今天')
                .height(28)
                .borderRadius(10)
                .fontSize(13)
                .fontColor($r('app.color.brand'))
                .backgroundColor($r('app.color.brand_soft'))
                .onClick(() => {
                  this.goToday();
                })
              Button('›')
                .width(30)
                .height(30)
                .fontSize(20)
                .padding(0)
                .responseRegion({ x: -7, y: -7, width: 44, height: 44 })
                .fontColor($r('app.color.text_primary'))
                .backgroundColor($r('app.color.page_bg'))
                .margin({ left: 6 })
                .onClick(() => {
                  this.moveWin(7);
                })
            }
            .width('100%')

            Row() {
              ForEach(WEEK_HEAD, (d: string) => {
                Text(d)
                  .fontSize(13)
                  .fontColor($r('app.color.text_tertiary'))
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
              }, (d: string) => d)
            }
            .width('100%')
            .margin({ top: 8 })

            Grid() {
              ForEach(this.winDates(), (ds: string) => {
                GridItem() {
                  Column({ space: 4 }) {
                    Text('' + this.dayNum(ds))
                      .fontSize(15)
                      .fontColor(this.selDate === ds ? Color.White :
                        (this.isTodayDay(ds) ? $r('app.color.brand') : $r('app.color.text_primary')))
                    Row({ space: 3 }) {
                      ForEach(this.dotKinds(ds), (k: string) => {
                        Circle({ width: 5, height: 5 })
                          .fill(this.selDate === ds ? Color.White : this.dotColor(k))
                      }, (k: string) => k)
                    }
                    .height(6)
                    .justifyContent(FlexAlign.Center)
                  }
                  .width('100%')
                  .height('100%')
                  .justifyContent(FlexAlign.Center)
                  .backgroundColor(this.selDate === ds ? $r('app.color.brand') :
                    (this.isTodayDay(ds) ? $r('app.color.brand_soft') : Color.Transparent))
                  .border({
                    width: this.isTodayDay(ds) ? (this.selDate === ds ? 2 : 1) : 0,
                    color: this.selDate === ds ? $r('app.color.accent') : $r('app.color.brand')
                  })
                  .borderRadius(10)
                  .onClick(() => {
                    this.pickDay(ds);
                  })
                }
              }, (ds: string) => ds + '|' + this.selDate + '|' + this.dayItems(ds).length)
            }
            .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
            .rowsTemplate('1fr 1fr')
            .rowsGap(4)
            .columnsGap(2)
            .width('100%')
            .height(120)
            .margin({ top: 4 })
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)

          // 选中那天的安排
          Column() {
            Row() {
              Text(this.selTitle())
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text('＋ 加安排')
                .fontSize(13)
                .fontColor($r('app.color.brand'))
                .padding({ left: 8, right: 8, top: 10, bottom: 10 })
                .onClick(() => {
                  this.openAdd();
                })
            }
            .width('100%')
            if (this.dayItems(this.selDate).length === 0) {
              Text('这天还没有安排，点右上角添加')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
                .margin({ top: 8 })
            } else {
              Column({ space: 8 }) {
                ForEach(this.dayItems(this.selDate), (t: TodoItem) => {
                  Row({ space: 8 }) {
                    Circle({ width: 7, height: 7 })
                      .fill(this.dotColor(this.kindOf(t)))
                    Text(t.text)
                      .fontSize(14)
                      .fontColor(t.done ? $r('app.color.text_tertiary') : $r('app.color.text_primary'))
                      .decoration({ type: t.done ? TextDecorationType.LineThrough : TextDecorationType.None })
                      .layoutWeight(1)
                    if (this.timeLabel(t).length > 0) {
                      Text(this.timeLabel(t))
                        .fontSize(13)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    Text('⋯')
                      .fontSize(20)
                      .fontColor($r('app.color.text_tertiary'))
                      .padding({ left: 6, right: 2 })
                      .onClick(() => {
                        this.confirmDelete(t);
                      })
                  }
                  .width('100%')
                  .onClick(() => {
                    WorkStore.get().toggleTodo(t.id);
                  })
                }, (t: TodoItem) => t.id + '|' + (t.done ? '1' : '0'))
              }
              .width('100%')
              .margin({ top: 10 })
            }
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ top: 10 })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 12 })

        Text('全部待办')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
          .padding({ left: 20, right: 20, top: 20, bottom: 8 })
        if (this.todos.length === 0) {
          Column() {
            EmptyHint({ title: '暂无待办', desc: '点击上方「新建待办」添加安排' })
          }
          .padding({ left: 20, right: 20 })
        } else {
          List({ space: 8 }) {
            ForEach(this.sorted(), (t: TodoItem) => {
              ListItem() {
                Row() {
                  Checkbox()
                    .select(t.done)
                    .selectedColor($r('app.color.brand'))
                    .shape(CheckBoxShape.CIRCLE)
                    .onChange((value: boolean) => {
                      if (value !== t.done) {
                        WorkStore.get().toggleTodo(t.id);
                      }
                    })
                  Column() {
                    Text(t.text)
                      .fontSize(17)
                      .fontColor($r('app.color.text_primary'))
                      .decoration({ type: t.done ? TextDecorationType.LineThrough : TextDecorationType.None })
                      .width('100%')
                    Row({ space: 6 }) {
                      Text(this.dateLabel(t))
                        .fontSize(13)
                        .fontColor(this.dateColor(t))
                      if (this.timeLabel(t).length > 0) {
                        Text(this.timeLabel(t))
                          .fontSize(13)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      if (t.priority !== '普通') {
                        Text(t.priority)
                          .fontSize(13)
                          .fontColor(this.priorityColor(t.priority))
                      }
                    }
                    .margin({ top: 4 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Text('⋯')
                    .fontSize(20)
                    .fontColor($r('app.color.text_tertiary'))
                    .padding({ left: 10, right: 2, top: 8, bottom: 8 })
                    .onClick(() => {
                      this.confirmDelete(t);
                    })
                }
                .width('100%')
                .padding({ left: 12, right: 6, top: 12, bottom: 12 })
                .backgroundColor($r('app.color.card_bg'))
                .borderRadius(10)
                .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
                .gesture(
                  LongPressGesture()
                    .onAction(() => {
                      this.confirmDelete(t);
                    })
                )
              }
            }, (t: TodoItem) => t.id)
          }
          .layoutWeight(1)
          .padding({ left: 20, right: 20, bottom: 16 })
          .scrollBar(BarState.Off)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.page_bg'))

      if (this.adding) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.adding = false;
          })
          .transition(SHEET_SCRIM_T)
      }
      if (this.adding) {
        Column() {
          Text('新建待办')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .margin({ bottom: 14 })
            .width('100%')
          TextArea({ text: this.draftText, placeholder: '要做什么' })
            .height(80)
            .fontSize(17)
            .backgroundColor($r('app.color.card_bg_soft'))
            .borderRadius(10)
            .onChange((value: string) => {
              this.draftText = value;
            })
          TextInput({ text: this.draftDate, placeholder: '日期，如 2026-12-20' })
            .height(42)
            .fontSize(15)
            .backgroundColor($r('app.color.card_bg_soft'))
            .borderRadius(10)
            .margin({ top: 10 })
            .onChange((value: string) => {
              this.draftDate = value;
            })
          Row({ space: 8 }) {
            Text('时间')
              .fontSize(15)
              .fontColor($r('app.color.text_secondary'))
            Text('全天')
              .fontSize(13)
              .fontColor(this.draftStart.length === 0 && this.draftEnd.length === 0 ?
                $r('app.color.brand') : $r('app.color.text_secondary'))
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(this.draftStart.length === 0 && this.draftEnd.length === 0 ?
                $r('app.color.brand_soft') : $r('app.color.page_bg'))
              .borderRadius(10)
              .onClick(() => {
                this.clearTime();
              })
            Text(this.draftStart.length > 0 ? this.draftStart : '开始')
              .fontSize(13)
              .fontColor(this.draftStart.length > 0 ? $r('app.color.brand') : $r('app.color.text_secondary'))
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(this.draftStart.length > 0 ?
                $r('app.color.brand_soft') : $r('app.color.page_bg'))
              .borderRadius(10)
              .onClick(() => {
                this.pickTime(true);
              })
            Text(this.draftEnd.length > 0 ? this.draftEnd : '结束')
              .fontSize(13)
              .fontColor(this.draftEnd.length > 0 ? $r('app.color.brand') : $r('app.color.text_secondary'))
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(this.draftEnd.length > 0 ?
                $r('app.color.brand_soft') : $r('app.color.page_bg'))
              .borderRadius(10)
              .onClick(() => {
                this.pickTime(false);
              })
          }
          .margin({ top: 12 })
          .width('100%')

          Row({ space: 8 }) {
            Text('优先级')
              .fontSize(15)
              .fontColor($r('app.color.text_secondary'))
            ForEach(PRIORITY_LEVELS, (p: string) => {
              Button(p)
                .height(30)
                .fontSize(13)
                .backgroundColor(this.chipBg(p))
                .fontColor(this.chipText(p))
                .onClick(() => {
                  this.draftPriority = p;
                })
            }, (p: string) => p)
          }
          .margin({ top: 12 })
          .width('100%')
          Row({ space: 12 }) {
            Button('取消')
              .layoutWeight(1)
              .height(40)
              .fontSize(15)
              .borderRadius(10)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor(Color.Transparent)
              .border({ width: 1, color: $r('app.color.line') })
              .onClick(() => {
                this.adding = false;
              })
            Button('保存')
              .layoutWeight(1)
              .height(40)
              .fontSize(15)
              .borderRadius(10)
              .fontColor($r('app.color.card_bg'))
              .backgroundColor($r('app.color.brand'))
              .onClick(() => {
                this.saveDraft();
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

      // ── 校历作息 ──
      if (this.calShow) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.calShow = false;
          })
          .transition(SHEET_SCRIM_T)
        Column() {
          Row() {
            Text('校历作息')
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Button('收起')
              .height(30)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor($r('app.color.page_bg'))
              .onClick(() => {
                this.calShow = false;
              })
          }
          .width('100%')

          Scroll() {
            Column() {
              Column() {
                Row() {
                  Column() {
                    Text(this.weekLabel())
                      .fontSize(26)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.brand'))
                    Text(this.weekRangeText())
                      .fontSize(13)
                      .fontColor($r('app.color.text_secondary'))
                      .margin({ top: 4 })
                    Text(this.sem.name)
                      .fontSize(13)
                      .fontColor($r('app.color.text_tertiary'))
                      .margin({ top: 2 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Button('校准')
                    .height(30)
                    .fontSize(13)
                    .fontColor($r('app.color.brand'))
                    .backgroundColor($r('app.color.card_bg'))
                    .onClick(() => {
                      this.openCalib();
                    })
                }
                .width('100%')

                Text(this.todayLine())
                  .fontSize(13)
                  .fontColor($r('app.color.text_tertiary'))
                  .width('100%')
                  .margin({ top: 10 })
                if (this.weekHint().length > 0) {
                  Text(this.weekHint())
                    .fontSize(13)
                    .fontColor($r('app.color.danger'))
                    .width('100%')
                    .margin({ top: 4 })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .width('100%')
              .padding(14)
              .backgroundColor($r('app.color.brand_soft'))
              .borderRadius(10)
              .margin({ top: 12 })

              Text('2026-2027 学年校历')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
                .margin({ top: 18 })
              Image($rawfile('xiaoli-2026-2027.png'))
                .width('100%')
                .borderRadius(10)
                .margin({ top: 8 })
                .onClick(() => {
                  this.zoomImg = 'xiaoli';
                })
              Text('点图片放大，能看清每天的安排')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
                .margin({ top: 6 })

              Text('课堂时间表（作息）')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
                .margin({ top: 18 })
              Image($rawfile('ketang-shijianbiao.png'))
                .width('100%')
                .borderRadius(10)
                .margin({ top: 8 })
                .onClick(() => {
                  this.zoomImg = 'kecheng';
                })

              Text('来源：中南财经政法大学教务部（jwc.zuel.edu.cn，2026-06-03 发布）。学校发布新校历后，以官网最新版为准。')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
                .margin({ top: 16 })
              Button('打开教务部校历发布页')
                .height(36)
                .fontSize(13)
                .fontColor($r('app.color.brand'))
                .backgroundColor($r('app.color.card_bg'))
                .margin({ top: 8, bottom: 24 })
                .onClick(() => {
                  openExternalLink(this.getUIContext(), 'https://jwc.zuel.edu.cn/5822/list.htm');
                })
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .align(Alignment.Top)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .height('92%')
        .padding({ left: 20, right: 20, top: 18 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius({ topLeft: 20, topRight: 20 })
        .transition(SHEET_PANEL_T)
        .onClick(() => {
        })
      }

      // ── 校准周次 ──
      if (this.calibShow) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.calibShow = false;
          })
          .transition(SHEET_SCRIM_T)
        Column() {
          Text('校准周次')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text('学校临时调课、放假日程变化时，周次会对不上。把今天定成第几周，软件自己反推第 1 周从哪天开始。')
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .margin({ top: 8 })
          Row({ space: 16 }) {
            Button('−')
              .width(44)
              .height(40)
              .fontSize(20)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.page_bg'))
              .onClick(() => {
                if (this.calibWeek > 1) {
                  this.calibWeek = this.calibWeek - 1;
                }
              })
            Text('第 ' + this.calibWeek + ' 周')
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.brand'))
            Button('＋')
              .width(44)
              .height(40)
              .fontSize(20)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.page_bg'))
              .onClick(() => {
                if (this.calibWeek < 30) {
                  this.calibWeek = this.calibWeek + 1;
                }
              })
          }
          .margin({ top: 18 })
          Text('第 1 周从 ' + this.calibStartText() + ' 开始')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .margin({ top: 12 })
          TextInput({ text: this.calibName, placeholder: '学期名称，如 2026-2027 学年第一学期' })
            .height(42)
            .fontSize(14)
            .backgroundColor($r('app.color.page_bg'))
            .borderRadius(10)
            .margin({ top: 14 })
            .onChange((value: string) => {
              this.calibName = value;
            })
          TextInput({ text: this.calibWeeks, placeholder: '一学期共几周' })
            .height(42)
            .fontSize(14)
            .backgroundColor($r('app.color.page_bg'))
            .borderRadius(10)
            .margin({ top: 10 })
            .onChange((value: string) => {
              this.calibWeeks = value;
            })
          Row({ space: 12 }) {
            Button('取消')
              .layoutWeight(1)
              .height(42)
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.page_bg'))
              .onClick(() => {
                this.calibShow = false;
              })
            Button('保存')
              .layoutWeight(1)
              .height(42)
              .fontSize(15)
              .backgroundColor($r('app.color.brand'))
              .onClick(() => {
                this.saveCalib();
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

      // ── 全屏看校历图片 ──
      if (this.zoomImg.length > 0) {
        Column() {
          Row() {
            Column() {
              Text(this.zoomImg === 'xiaoli' ? '2026-2027 学年校历' : '课堂时间表（作息）')
                .fontSize(17)
                .fontColor(Color.White)
              Text('上下滑动查看整张表')
                .fontSize(13)
                .fontColor($r('app.color.text_on_dark_secondary'))
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Button('关闭')
              .height(32)
              .fontSize(14)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.fill_on_dark'))
              .onClick(() => {
                this.zoomImg = '';
              })
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 14, bottom: 10 })

          Scroll() {
            Column() {
              if (this.zoomImg === 'xiaoli') {
                Image($rawfile('xiaoli-2026-2027.png'))
                  .width('100%')
                  .interpolation(ImageInterpolation.High)
              } else {
                Image($rawfile('ketang-shijianbiao.png'))
                  .width('100%')
                  .interpolation(ImageInterpolation.High)
              }
            }
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .align(Alignment.Top)

        }
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.scrim_heavy'))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
