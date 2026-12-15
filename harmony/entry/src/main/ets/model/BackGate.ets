// 系统返回键的统一出口：哪个页面开了弹层，就往这里登记一个「关闭动作」。
// Index 的 onBackPress 先问这里；有弹层就关掉最上面那层，没有才交给系统默认行为。
// 顺带通过监听器通知 Index：有弹层时先禁止左右横滑切页签，避免误切。

export type BackCloser = () => boolean;

export class BackGate {
  private static inst?: BackGate;
  private closers: BackCloser[] = [];
  private listeners: Array<() => void> = [];

  static get(): BackGate {
    if (!BackGate.inst) {
      BackGate.inst = new BackGate();
    }
    return BackGate.inst;
  }

  // 开弹层时登记；同一个 closer 只登记一次
  push(c: BackCloser): void {
    const i: number = this.closers.indexOf(c);
    if (i >= 0) {
      return;
    }
    this.closers.push(c);
    this.fire();
  }

  // 关弹层时注销
  remove(c: BackCloser): void {
    const i: number = this.closers.lastIndexOf(c);
    if (i >= 0) {
      this.closers.splice(i, 1);
      this.fire();
    }
  }

  // 返回键按下：关最上层的弹层。返回 true 表示已消费，false 表示没有弹层、走系统默认
  pop(): boolean {
    if (this.closers.length === 0) {
      return false;
    }
    const c: BackCloser = this.closers[this.closers.length - 1];
    return c();
  }

  hasOpen(): boolean {
    return this.closers.length > 0;
  }

  addListener(fn: () => void): void {
    this.listeners.push(fn);
  }

  private fire(): void {
    this.listeners.forEach((fn: () => void) => {
      fn();
    });
  }
}
