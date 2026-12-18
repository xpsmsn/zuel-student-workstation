// 鹿晓南辅导员工作台 · 鸿蒙版
// 数据类型定义。

import { LibTemplateItem, NavLinkItem } from './LibData';

// 表格中的一列。key 是归一后的表头（如「联系电话」），value 是表格里的原始内容。
export interface FieldEntry {
  key: string;
  value: string;
}

// 一名学生的记录。与电脑版一致：表格的原始各列全部保留，不拆成固定字段。
// 「备注（保密）」在电脑版里是一列，这里保持相同做法。
export interface StudentRecord {
  sid: string;
  name: string;
  fields: FieldEntry[];
  // 重点关注：由辅导员在本机设置的开关，不来自表格
  star: boolean;
}

// 导入表格的结果
export interface ImportResult {
  added: number;
  updated: number;
}

// 一名学生的成绩。成绩单独存放，不写进学生档案，与电脑版一致。
export interface GradeRecord {
  sid: string;
  fields: FieldEntry[];
}

// 从表格文件中读出的一张表：表头和数据行
export interface SheetTable {
  header: string[];
  rows: string[][];
  // 每一条数据行在表格里的真实行号，用于告诉用户「第几行有问题」
  rowNos: number[];
}

// 导入前的确认信息，以及这次要写入的内容
export interface ImportPlan {
  // true 表示这是成绩表
  isGrade: boolean;
  // 表格里的有效记录数
  total: number;
  added: number;
  updated: number;
  // 因为没有学号而不导入的行
  skippedRows: number[];
  // 成绩表里有、学生名单里却没有的学号所在的行
  unmatchedRows: number[];
  // 名单里没有成绩的学生数（只在成绩表时有意义）
  withoutGrade: number;
  // 本次会写入的各项内容的名称
  fields: string[];
  students: StudentRecord[];
  grades: GradeRecord[];
}

// 一条待办或课表安排。date 为「年-月-日」，没有指定日期时为空字符串。
export interface TodoItem {
  id: string;
  text: string;
  date: string;
  startTime: string;
  endTime: string;
  priority: string;
  done: boolean;
}

// 应用保存的全部业务数据。主题、锁屏等本机设置不在这里，也不参与同步。
export interface DormNote {
  room: string;
  bed: number;
  // external = 其他学院的人在住；empty = 确实空着
  kind: string;
  text: string;
}

export interface WorkData {
  students: StudentRecord[];
  // 本机改过的列：学号 → 列名数组。桌面同步整份替换时，这些列用手机上的值还原。
  // 老数据没有这个字段，按没有处理。
  localEdits?: Record<string, string[]>;
  grades: GradeRecord[];
  todos: TodoItem[];
  navLinks: NavLinkItem[];
  templates: LibTemplateItem[];
  dormNotes: DormNote[];
}

// 教师名片。只存在本机，不参与同步与备份
export interface ProfileInfo {
  name: string;
  dept: string;
  title: string;
  cohort: string;
}

// 与同步有关的两项时间记录
export interface StoreMeta {
  dataModifiedAt: number;
  lastSyncAt: number;
}

// 导出的备份文件的内容
export interface BackupFile {
  app: string;
  kind: string;
  ver: string;
  exportedAt: string;
  data: WorkData;
}
