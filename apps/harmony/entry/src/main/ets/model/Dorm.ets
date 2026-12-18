// 宿舍数据：把学生聚合成「一间宿舍」。
// 划分单位是房间，不是床位：同一间里的几个人必须落在同一张卡上。
// 宿舍列有两种常见写法：
//   「100栋-204」      —— 末段是房间号，整串就是房间标识；
//   「滨湖1栋634-03」  —— 末段是床位号，房间是「滨湖1栋634」。
// 判断依据是独立的「床位号」「床位」列：末段与床位号对得上，才把它当床位剥掉。
// 没有宿舍的人单独归到「未分配」，外宿不算房间。

import { StudentRecord } from './Types';
import { fieldValue } from './StudentUtil';

// 房间详情里一行的床位：有人住就带学生信息，空着就带备注
export interface BedRow {
  key: string;
  sid: string;
  name: string;
  sub: string;
  phone: string;
  bed: number;
  occupied: boolean;
  noteKind: string;
  noteText: string;
}

export interface DormRoom {
  key: string;
  building: string;
  room: string;
  members: StudentRecord[];
  cap: number;
  free: number;
  over: number;
  // 男 / 女 / mixed（男女混住）/ ''（没有性别信息）
  gender: string;
}

export interface DormGroup {
  building: string;
  rooms: DormRoom[];
}

function splitKey(key: string): string[] {
  const text: string = key.replace('－', '-').replace('—', '-').replace('/', '-');
  const idx: number = text.lastIndexOf('-');
  if (idx <= 0) {
    return [text.trim(), text.trim()];
  }
  return [text.substring(0, idx).trim(), text.substring(idx + 1).trim()];
}

// 是否走读外宿：宿舍一栏写了「外宿」或「走读」
export function isOutside(s: StudentRecord): boolean {
  const raw: string = fieldValue(s, '宿舍').trim();
  return raw.indexOf('外宿') >= 0 || raw.indexOf('走读') >= 0;
}

// 外宿情况说明
export function outsideNote(s: StudentRecord): string {
  return fieldValue(s, '外宿情况').trim();
}

// 床位号：优先「床位号」，其次「床位」
function bedNumberOf(s: StudentRecord): string {
  const a: string = fieldValue(s, '床位号').trim();
  if (a.length > 0) {
    return a;
  }
  return fieldValue(s, '床位').trim();
}

// 两个写法是不是同一个床位：只比数字，「03」「3床」「3」都算 3
function sameBed(tail: string, bed: string): boolean {
  const t: string = tail.replace(/[^0-9]/g, '');
  const b: string = bed.replace(/[^0-9]/g, '');
  if (t.length === 0 || b.length === 0) {
    return false;
  }
  return Number.parseInt(t, 10) === Number.parseInt(b, 10);
}

// 宿舍整串里若末段是床位号，剥掉它，只留房间。
// 三条判据（与电脑端同一套）：
//   ① 末段与「床位号」列对得上；
//   ② 段数 ≥ 3（100栋-2-03 这类，末段必是床位）；
//   ③ 没有床位号列时，末段是 1~12 的小数字、且前一段以 3~4 位房号结尾。
// 只有第 ① 条会把「滨湖1栋634」误当成房间 634（634 远超床位范围，安全）；
// 缺 ②③ 会让「滨湖1栋634-03」在没有床位号列时裂成两间房。
function stripBedSuffix(raw: string, s: StudentRecord): string {
  const text: string = raw.replace('－', '-').replace('—', '-').replace('/', '-');
  const idx: number = text.lastIndexOf('-');
  if (idx <= 0) {
    return text;
  }
  const head: string = text.substring(0, idx).trim();
  const tail: string = text.substring(idx + 1).trim();
  const bed: string = bedNumberOf(s);
  if (sameBed(tail, bed)) {
    return head;
  }
  if (bed.length === 0) {
    const num: string[] = tail.match(/^\d{1,2}$/) ?? [];
    if (num.length > 0) {
      const n: number = Number.parseInt(tail, 10);
      if (n >= 1 && n <= 12 && /\d{3,4}$/.test(head)) {
        return head;
      }
    }
  }
  return text;
}

// 一名学生的房间标识，没有则返回空字符串；外宿不算房间
export function dormKeyOf(s: StudentRecord): string {
  if (isOutside(s)) {
    return '';
  }
  // 有独立的楼栋与房间号就用它们，最可靠
  const building: string = fieldValue(s, '宿舍楼').trim();
  const room: string = fieldValue(s, '房间号').trim();
  if (building.length > 0 && room.length > 0) {
    return building + '-' + room;
  }
  const raw: string = fieldValue(s, '宿舍').trim();
  if (raw.length > 0) {
    return stripBedSuffix(raw, s);
  }
  return '';
}

function nameOf(s: StudentRecord): string {
  return s.name.length > 0 ? s.name : '未填姓名';
}

// 房间内成员按姓名排
function sortMembers(list: StudentRecord[]): void {
  list.sort((a: StudentRecord, b: StudentRecord): number => {
    return nameOf(a) < nameOf(b) ? -1 : 1;
  });
}

// 楼栋名里的数字拿出来比较，「100栋」排在「9栋」后面
function numPrefix(text: string): number {
  const m: string[] = text.match(/\d+/) ?? [];
  return m.length > 0 ? Number.parseInt(m[0], 10) : 9999;
}

export function compareRoomKey(a: string, b: string): number {
  const pa: string[] = splitKey(a);
  const pb: string[] = splitKey(b);
  const na: number = numPrefix(pa[0]);
  const nb: number = numPrefix(pb[0]);
  if (na !== nb) {
    return na - nb;
  }
  if (pa[0] !== pb[0]) {
    return pa[0] < pb[0] ? -1 : 1;
  }
  const ra: number = numPrefix(pa[1]);
  const rb: number = numPrefix(pb[1]);
  if (ra !== rb) {
    return ra - rb;
  }
  return pa[1] < pb[1] ? -1 : 1;
}

// 把学生聚合成房间。cap 是每间按几个人算空床位
export function buildRooms(students: StudentRecord[], cap: number): DormRoom[] {
  const map: Map<string, DormRoom> = new Map<string, DormRoom>();
  students.forEach((s: StudentRecord) => {
    const key: string = dormKeyOf(s);
    if (key.length === 0) {
      return;
    }
    let room: DormRoom | undefined = map.get(key);
    if (room === undefined) {
      const parts: string[] = splitKey(key);
      room = {
        key: key,
        building: parts[0],
        room: parts[1],
        members: [],
        cap: cap,
        free: 0,
        over: 0,
        gender: ''
      };
      map.set(key, room);
    }
    room.members.push(s);
  });

  const list: DormRoom[] = Array.from(map.values());
  list.forEach((r: DormRoom) => {
    sortMembers(r.members);
    r.cap = cap;
    r.free = Math.max(0, r.cap - r.members.length);
    r.over = Math.max(0, r.members.length - r.cap);
    const genders: string[] = [];
    r.members.forEach((s: StudentRecord) => {
      const g: string = fieldValue(s, '性别').trim();
      if (g.length > 0 && genders.indexOf(g) < 0) {
        genders.push(g);
      }
    });
    r.gender = genders.length === 1 ? genders[0] : (genders.length === 0 ? '' : 'mixed');
  });

  list.sort((a: DormRoom, b: DormRoom): number => compareRoomKey(a.key, b.key));
  return list;
}

// 按楼栋分组，楼栋顺序按房间顺序
export function groupRooms(rooms: DormRoom[]): DormGroup[] {
  const groups: DormGroup[] = [];
  rooms.forEach((r: DormRoom) => {
    let g: DormGroup | undefined = undefined;
    for (let i = 0; i < groups.length; i++) {
      if (groups[i].building === r.building) {
        g = groups[i];
        break;
      }
    }
    if (g === undefined) {
      g = { building: r.building, rooms: [] };
      groups.push(g);
    }
    g.rooms.push(r);
  });
  return groups;
}

// 既没分宿舍、也没标外宿的学生
export function unassignedOf(students: StudentRecord[]): StudentRecord[] {
  return students.filter((s: StudentRecord): boolean => dormKeyOf(s).length === 0 && !isOutside(s));
}

// 外宿的学生
export function outsideOf(students: StudentRecord[]): StudentRecord[] {
  return students.filter((s: StudentRecord): boolean => isOutside(s));
}

// 房间里的人名，用顿号连接
export function memberNames(r: DormRoom): string {
  const names: string[] = [];
  r.members.forEach((s: StudentRecord) => {
    names.push(nameOf(s));
  });
  return names.join('、');
}

// 复制用的名单文字
export function roomRosterText(r: DormRoom): string {
  const lines: string[] = [r.key + '（' + r.members.length + ' 人）'];
  r.members.forEach((s: StudentRecord) => {
    const cls: string = fieldValue(s, '班级');
    let line: string = '  ' + nameOf(s);
    if (cls.length > 0) {
      line += ' ' + cls;
    }
    lines.push(line);
  });
  return lines.join('\n');
}
