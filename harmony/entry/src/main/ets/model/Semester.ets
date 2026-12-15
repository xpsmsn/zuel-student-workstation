// 学期与周次：只做日期换算，具体设置存在 WorkStore 里。
// 每周从星期日开始（学校的校历也是按周日起算），周次在星期日 0 点翻页。

export interface SemesterSetting {
  // 学期名称，例如「2026-2027 学年第一学期」
  name: string;
  // 第 1 周的开始日期（周日），格式「年-月-日」，空字符串表示还没设置
  start: string;
  // 一学期共几周
  weeks: number;
}

// 首次使用的默认值：第 1 周从 9 月 13 日周日起（与内置校历一致，今天按此算是第 14 周）。
// 学校发布新校历或实际开学日期不同时，在「校历作息」里校准一次即可。
export const DEFAULT_SEMESTER: SemesterSetting = {
  name: '2026-2027 学年第一学期',
  start: '2026-09-13',
  weeks: 18
};

const WEEK_CN: string[] = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];

export function pad2(n: number): string {
  return n < 10 ? '0' + n : '' + n;
}

// 「年-月-日」转成日期，格式不对时返回 undefined
export function parseDate(text: string): Date | undefined {
  if (text.length !== 10 || text.charAt(4) !== '-' || text.charAt(7) !== '-') {
    return undefined;
  }
  const y: number = Number.parseInt(text.substring(0, 4), 10);
  const m: number = Number.parseInt(text.substring(5, 7), 10);
  const d: number = Number.parseInt(text.substring(8, 10), 10);
  if (Number.isNaN(y) || Number.isNaN(m) || Number.isNaN(d)) {
    return undefined;
  }
  if (m < 1 || m > 12 || d < 1 || d > 31) {
    return undefined;
  }
  return new Date(y, m - 1, d);
}

export function toText(d: Date): string {
  return d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
}

// 这一天所在那一周的第一天（星期日）
export function weekStartOf(d: Date): Date {
  const t: Date = new Date(d.getFullYear(), d.getMonth(), d.getDate());
  t.setDate(t.getDate() - t.getDay());
  return t;
}

// 今天是第几周。0 表示还没设置学期开始日期
export function weekNoOf(setting: SemesterSetting, today: Date): number {
  const start: Date | undefined = parseDate(setting.start);
  if (!start) {
    return 0;
  }
  const a: number = weekStartOf(start).getTime();
  const b: number = weekStartOf(today).getTime();
  return Math.floor((b - a) / 86400000 / 7) + 1;
}

// 第 n 周的第一天
export function weekStartOfNo(setting: SemesterSetting, n: number): Date | undefined {
  const start: Date | undefined = parseDate(setting.start);
  if (!start) {
    return undefined;
  }
  const d: Date = weekStartOf(start);
  d.setDate(d.getDate() + (n - 1) * 7);
  return d;
}

// 「12月6日」
export function dayCn(d: Date): string {
  return (d.getMonth() + 1) + '月' + d.getDate() + '日';
}

// 「12月6日 — 12月12日」
export function weekRangeOf(setting: SemesterSetting, n: number): string {
  const first: Date | undefined = weekStartOfNo(setting, n);
  if (!first) {
    return '';
  }
  const last: Date = new Date(first.getFullYear(), first.getMonth(), first.getDate());
  last.setDate(last.getDate() + 6);
  return dayCn(first) + ' — ' + dayCn(last);
}

export function weekdayCn(d: Date): string {
  return WEEK_CN[d.getDay()];
}

// 「2026年12月12日 星期六」
export function fullDateCn(d: Date): string {
  return d.getFullYear() + '年' + dayCn(d) + ' ' + WEEK_CN[d.getDay()];
}
