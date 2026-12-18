// 页面之间互相跳转：宿舍页点学生 → 学生详情；学生详情点宿舍 → 宿舍页那间房。
// 这里的状态只用于当前这一次跳转，不做持久化。

export class NavBus {
  private static inst?: NavBus;
  private listeners: Array<() => void> = [];
  // 每次请求加一，页面靠它判断是不是新的一次跳转（同一个学生连点两次也能再打开）
  seq: number = 0;
  // 要打开的学生学号，空表示不是跳学生
  sid: string = '';
  // 要打开的房间（如「滨湖1栋-110」），空表示不是跳房间
  room: string = '';
  // 从哪间宿舍跳过来的：看完学生关掉详情，要能回到那间宿舍
  fromRoom: string = '';
  // 请求打开隐私政策全文，每次加一
  policySeq: number = 0;

  static get(): NavBus {
    if (!NavBus.inst) {
      NavBus.inst = new NavBus();
    }
    return NavBus.inst;
  }

  addListener(fn: () => void): void {
    this.listeners.push(fn);
  }

  private emit(): void {
    this.listeners.forEach((fn: () => void) => {
      fn();
    });
  }

  openStudent(sid: string, fromRoom?: string): void {
    if (sid.length === 0) {
      return;
    }
    this.sid = sid;
    this.room = '';
    this.fromRoom = fromRoom !== undefined ? fromRoom : '';
    this.seq++;
    this.emit();
  }

  openPolicy(): void {
    this.policySeq++;
    this.emit();
  }

  openRoom(room: string): void {
    if (room.length === 0) {
      return;
    }
    this.room = room;
    this.sid = '';
    this.fromRoom = '';
    this.seq++;
    this.emit();
  }
}
