// 页签五 · 我的：本机设置与数据管理
import { PageHeader, SHEET_PANEL_T, SHEET_SCRIM_T, SheetShell } from '../../common/Widgets';
import { WorkStore } from '../../model/Store';
import { ImportPlan, ProfileInfo, SheetTable } from '../../model/Types';
import { buildImportPlan } from '../../model/StudentUtil';
import { XlsxReader } from '../../model/XlsxReader';
import { DesktopParseResult, parseDesktopData } from '../../model/DesktopBridge';
import { SyncResult, normalizeUrl, sizeText, syncFrom } from '../../model/SyncClient';
import { openExternalLink, showToast } from '../../common/UiHelper';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackGate, BackCloser } from '../../model/BackGate';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { bundleManager, common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { SemesterSetting, fullDateCn, toText, weekNoOf, weekStartOf } from '../../model/Semester';
import { NavBus } from '../../model/NavBus';

// 电脑版软件的下载页。用 /releases/latest 而不是写死某个版本号，
// 以后每次发新版这里都不用改，点开永远是最新的那一版。
const COMPUTER_DOWNLOAD_URL: string = 'https://github.com/xpsmsn/zuel-student-workstation/releases/latest';

function pad2(n: number): string {
  return n < 10 ? '0' + n : '' + n;
}

@ComponentV2
export struct MineTab {
  @Local studentCount: number = 0;

  private aboutSub(): string {
    const v: string = this.appVersion();
    return v.length > 0 ? '版本 ' + v + ' · 数据只保存在本机，不联网上传' : '数据只保存在本机，不联网上传';
  }

  // 版本号直接读安装包，不在代码里写死，免得和 app.json5 脱节
  private appVersion(): string {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      return info.versionName;
    } catch (err) {
      return '';
    }
  }
  @Local todoCount: number = 0;
  @Local modifiedText: string = '';
  @Local hasUndo: boolean = false;
  @Local hasUndoImport: boolean = false;
  @Local planShow: boolean = false;
  @Local calibShow: boolean = false;
  @Local calibWeek: number = 1;
  @Local calibName: string = '';
  @Local calibWeeks: string = '18';
  @Local semTip: string = '';
  @Local tipShow: boolean = false;
  @Local tipTitle: string = '';
  @Local tipBody: string = '';
  @Local tipExport: boolean = false;
  @Local planLines: string[] = [];
  @Local deskShow: boolean = false;
  @Local profShow: boolean = false;
  @Local profName: string = '';
  @Local profDept: string = '';
  @Local profTitle: string = '';
  @Local profCohort: string = '';
  @Local deskLines: string[] = [];
  // 扫码同步：正在取数据时按钮行给出反馈
  @Local syncBusy: boolean = false;
  @Local urlShow: boolean = false;
  @Local urlText: string = '';
  private deskFromSync: string = '';
  private pendingDeskRaw: string = '';
  private pendingPlan: ImportPlan | undefined = undefined;

  // ── 返回键联动：有弹层时，返回键先关弹层（见 model/BackGate）──
  private gateOpen: boolean = false;
  private readonly backCloser: BackCloser = (): boolean => {
    this.planShow = false;
    this.calibShow = false;
    this.tipShow = false;
    this.deskShow = false;
    this.profShow = false;
    this.urlShow = false;
    return true;
  };

  @Monitor('planShow', 'calibShow', 'tipShow', 'deskShow', 'profShow', 'urlShow')
  onSheetsChanged(): void {
    const open: boolean = this.planShow || this.calibShow || this.tipShow || this.deskShow || this.urlShow ||
      this.profShow;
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
    const store: WorkStore = WorkStore.get();
    this.studentCount = store.data.students.length;
    this.todoCount = store.data.todos.length;
    this.hasUndo = store.hasPreRestore();
    this.hasUndoImport = store.hasUndoImport();
    const sem: SemesterSetting = store.semester;
    this.semTip = sem.name + ' · 第 ' + weekNoOf(sem, new Date()) + ' 周';
    const prof: ProfileInfo = store.profile;
    this.profName = prof.name;
    this.profDept = prof.dept;
    this.profTitle = prof.title;
    this.profCohort = prof.cohort;
    if (store.meta.dataModifiedAt === 0) {
      this.modifiedText = '尚未修改';
    } else {
      this.modifiedText = this.formatTime(store.meta.dataModifiedAt);
    }
  }

  private formatTime(ts: number): string {
    const d: Date = new Date(ts);
    return d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate()) + ' ' +
      pad2(d.getHours()) + ':' + pad2(d.getMinutes());
  }

  // ── 导出备份 ──

  // 空白模板：给人一张能填的表，填好从「导入学生表格」进来。
  // 模板随包放在 rawfile 里（student_template.xlsx，由词条规范生成，50 列 8 组），
  // 点一下让用户选存到哪，选完把字节写进去。
  private downloadTemplate(): void {
    const ui = this.getUIContext();
    const host: common.Context | undefined = ui.getHostContext();
    if (!host) {
      showToast(ui, '暂时无法保存，请重试');
      return;
    }
    const ctx: common.Context = host as common.Context;
    try {
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = ['学生信息模板（全量版）.xlsx'];
      // fileSuffixChoices 未标记跨平台，用 ESObject 赋值；安卓端文件选择器会忽略此项
      (options as ESObject).fileSuffixChoices = ['Excel 工作簿|.xlsx'];
      const documentPicker = new picker.DocumentViewPicker(ctx);
      documentPicker.save(options).then((result: Array<string>) => {
        if (result.length === 0) {
          return;
        }
        ctx.resourceManager.getRawFileContent('student_template.xlsx').then((buf: Uint8Array) => {
          try {
            // Uint8Array.buffer 可能带着偏移，直接写会写出多余字节甚至空文件 —— 复制一份干净的
            const ab: ArrayBuffer = new ArrayBuffer(buf.length);
            new Uint8Array(ab).set(buf);
            const file = fs.openSync(result[0], fs.OpenMode.READ_WRITE);
            try {
              fs.writeSync(file.fd, ab);
            } finally {
              fs.closeSync(file);
            }
            hilog.info(0x0001, 'Template', '写入模板 %{public}d 字节 -> %{public}s', buf.length, result[0]);
            showToast(ui, '模板已保存，填好后在「导入学生表格」里选它');
          } catch (err) {
            const e = err as BusinessError;
            showToast(ui, '写入失败：' +
            (e.message !== undefined && e.message.length > 0 ? e.message : '换个位置再试'));
          }
        }).catch((err: BusinessError) => {
          showToast(ui, '读取模板失败：' +
          (err.message !== undefined && err.message.length > 0 ? err.message : '请重装应用'));
        });
      }).catch((err: BusinessError) => {
        const e = err as BusinessError;
        if (e.code !== 13900042) {
          showToast(ui, '未能打开保存位置');
        }
      });
    } catch (err) {
      showToast(ui, '暂时无法保存模板');
    }
  }

  private exportBackup(): void {
    const ui = this.getUIContext();
    const host: common.Context | undefined = ui.getHostContext();
    if (!host) {
      showToast(ui, '暂时无法导出，请重试');
      return;
    }
    const ctx: common.Context = host as common.Context;
    const d: Date = new Date();
    const name: string = '鹿晓南工作台备份_' + d.getFullYear() + pad2(d.getMonth() + 1) + pad2(d.getDate()) + '.json';
    try {
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [name];
      (options as ESObject).fileSuffixChoices = ['JSON|.json'];
      const documentPicker = new picker.DocumentViewPicker(ctx);
      documentPicker.save(options).then((result: Array<string>) => {
        if (result.length === 0) {
          return;
        }
        try {
          const file = fs.openSync(result[0], fs.OpenMode.READ_WRITE);
          try {
            fs.writeSync(file.fd, WorkStore.get().exportJson());
          } finally {
            fs.closeSync(file);
          }
          showToast(ui, '备份文件已导出');
        } catch (err) {
          const e = err as BusinessError;
          showToast(ui, '写入备份文件失败：' +
          (e.message !== undefined && e.message.length > 0 ? e.message : '换个位置再试'));
        }
      }).catch((err: BusinessError) => {
        this.pickerError('导出备份', err);
      });
    } catch (err) {
      showToast(ui, '导出失败，请重试');
    }
  }

  // ── 从备份恢复 ──

  private pickBackup(): void {
    const ui = this.getUIContext();
    const host: common.Context | undefined = ui.getHostContext();
    if (!host) {
      showToast(ui, '暂时无法读取文件，请重试');
      return;
    }
    const ctx: common.Context = host as common.Context;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['JSON|.json'];
      const documentPicker = new picker.DocumentViewPicker(ctx);
      documentPicker.select(options).then((uris: Array<string>) => {
        if (uris.length === 0) {
          return;
        }
        let raw: string = '';
        try {
          const file = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
          let buffer: ArrayBuffer = new ArrayBuffer(0);
          try {
            const stat = fs.statSync(file.fd);
            buffer = new ArrayBuffer(stat.size);
            fs.readSync(file.fd, buffer);
          } finally {
            fs.closeSync(file);
          }
          const decoder = util.TextDecoder.create('utf-8');
          raw = decoder.decodeToString(new Uint8Array(buffer));
        } catch (err) {
          const e = err as BusinessError;
          showToast(ui, '读取备份文件失败：' +
          (e.message !== undefined && e.message.length > 0 ? e.message : '文件可能已损坏'));
          return;
        }
        if (!WorkStore.get().isBackupFile(raw)) {
          showToast(ui, '这不是工作台的备份文件');
          return;
        }
        this.confirmRestore(raw);
      }).catch((err: BusinessError) => {
        this.pickerError('读取备份', err);
      });
    } catch (err) {
      showToast(ui, '读取文件失败，请重试');
    }
  }

  private confirmRestore(raw: string): void {
    const ui = this.getUIContext();
    ui.showAlertDialog({
      message: '用备份文件的内容替换本机当前的全部数据？替换前的数据会保留，可以撤销一次。',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '替换',
        action: (): void => {
          if (WorkStore.get().restoreFromJson(raw)) {
            this.hasUndo = true;
            showToast(ui, '已替换为本机所选备份的内容');
          } else {
            showToast(ui, '恢复失败，本机数据没有变化');
          }
        }
      }
    });
  }

  private undoRestore(): void {
    const ui = this.getUIContext();
    if (WorkStore.get().undoRestore()) {
      showToast(ui, '已换回替换前的数据');
    } else {
      showToast(ui, '没有可撤销的替换');
      this.reload();
    }
  }

  // ── 学生数据管理：导入、撤销、清空 ──
  // 这几个操作一学期只用几次，所以放在这里，不占用学生页的位置。

  private pickFile(): void {
    const ui = this.getUIContext();
    const host: common.Context | undefined = ui.getHostContext();
    if (!host) {
      showToast(ui, '暂时无法读取文件，请重试');
      return;
    }
    const ctx: common.Context = host as common.Context;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['Excel表格|.xlsx'];
      const documentPicker = new picker.DocumentViewPicker(ctx);
      documentPicker.select(options).then((uris: Array<string>) => {
        if (uris.length === 0) {
          return;
        }
        this.readAndImport(uris[0], ctx.tempDir);
      }).catch(() => {
        // 用户取消选择时不提示
      });
    } catch (err) {
      showToast(ui, '选择文件失败，请重试');
    }
  }

  private readAndImport(uri: string, workDir: string): void {
    const ui = this.getUIContext();
    showToast(ui, '正在读取表格…');
    let reading: Promise<SheetTable> | undefined = undefined;
    try {
      reading = XlsxReader.read(uri, workDir);
    } catch (err) {
      showToast(ui, '读取失败：无法读取这个文件，请重新选择');
      return;
    }
    reading.then((table: SheetTable) => {
      const store: WorkStore = WorkStore.get();
      const plan: ImportPlan = buildImportPlan(table, store.data.students, store.data.grades);
      if (plan.total === 0) {
        showToast(ui, plan.skippedRows.length > 0 ? '表格里的行都没有学号，没有可导入的内容' : '表格里没有读到学生数据');
        return;
      }
      this.pendingPlan = plan;
      this.planLines = this.planLinesOf(plan);
      this.planShow = true;
    }).catch((err: Error) => {
      const msg: string = err && err.message ? err.message : '这个文件可能不是 Excel 表格（.xlsx）';
      showToast(ui, '读取失败：' + msg);
    });
  }

  // 导入确认页上显示的内容
  private planLinesOf(plan: ImportPlan): string[] {
    const lines: string[] = [];
    lines.push('识别为：' + (plan.isGrade ? '成绩表' : '学生信息表'));
    lines.push('表格里的有效记录：' + plan.total + ' 条');
    if (plan.isGrade) {
      lines.push('将新增 ' + plan.added + ' 名学生的成绩，更新 ' + plan.updated + ' 名学生的成绩');
      if (plan.withoutGrade > 0) {
        lines.push('导入后名单里有 ' + plan.withoutGrade + ' 名学生没有成绩，其档案不受影响');
      }
    } else {
      lines.push('将新增 ' + plan.added + ' 名学生，更新 ' + plan.updated + ' 名学生的信息');
      lines.push('表格里空着的项保留原有内容；辅导员备注和重点关注保持不变');
    }
    if (plan.skippedRows.length > 0) {
      lines.push('有 ' + plan.skippedRows.length + ' 行因为没有学号不会导入');
    }
    if (plan.unmatchedRows.length > 0) {
      lines.push('有 ' + plan.unmatchedRows.length + ' 行的学号不在名单里，不会导入');
    }
    lines.push('本次写入的内容：' + plan.fields.join('、'));
    return lines;
  }

  // 把行号写成「第 3、5 行」，最多列 12 个
  private rowsText(nums: number[]): string {
    let out: string = '';
    const limit: number = Math.min(12, nums.length);
    for (let i = 0; i < limit; i++) {
      out += (i === 0 ? '第 ' : '、') + nums[i];
    }
    if (nums.length > limit) {
      out += ' 等';
    }
    return out + ' 行';
  }

  private doImport(): void {
    const ui = this.getUIContext();
    const plan: ImportPlan | undefined = this.pendingPlan;
    this.pendingPlan = undefined;
    if (!plan) {
      return;
    }
    WorkStore.get().applyImport(plan);
    const what: string = plan.isGrade ? ' 名学生的成绩' : ' 名学生';
    showToast(ui, '导入完成：新增 ' + plan.added + what + '，更新 ' + plan.updated + what);
    if (plan.skippedRows.length === 0 && plan.unmatchedRows.length === 0) {
      return;
    }
    let detail: string = '';
    if (plan.skippedRows.length > 0) {
      detail += '没有学号、未导入：' + this.rowsText(plan.skippedRows);
    }
    if (plan.unmatchedRows.length > 0) {
      detail += (detail.length > 0 ? '\n' : '') + '学号不在名单里、未导入：' + this.rowsText(plan.unmatchedRows);
    }
    ui.showAlertDialog({
      title: '部分行没有导入',
      message: detail,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      confirm: {
        value: '知道了',
        action: (): void => {
        }
      }
    });
  }

  // 撤销上一次导入或清空
  private undoImport(): void {
    const ui = this.getUIContext();
    ui.showAlertDialog({
      message: '撤销上一次导入或清空？学生名单和成绩会恢复到那之前的样子。',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '撤销',
        action: (): void => {
          // 等弹窗消失、这次点击结束后再恢复数据，避免数据刷新时干扰界面
          setTimeout((): void => {
            if (WorkStore.get().undoLastImport()) {
              showToast(ui, '已恢复到上一次导入之前');
            } else {
              showToast(ui, '没有可以撤销的操作');
            }
            this.reload();
          }, 400);
        }
      }
    });
  }

  // 清空全部学生和成绩
  private clearStudents(): void {
    const ui = this.getUIContext();
    ui.showAlertDialog({
      title: '清空学生数据',
      message: '将删除全部 ' + this.studentCount + ' 名学生和他们的成绩。清空后可以点「撤销上一次导入」恢复一次，' +
        '也可以用备份文件恢复。是否清空？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '清空',
        action: (): void => {
          setTimeout((): void => {
            WorkStore.get().clearStudents();
            showToast(ui, '已清空学生数据');
          }, 400);
        }
      }
    });
  }

  @Builder
  planPanel() {
    Column() {
      Text('确认导入')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      ForEach(this.planLines, (line: string) => {
        Text(line)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
          .margin({ top: 10 })
      }, (line: string, index: number) => line + index)
      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .fontSize(15)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.page_bg'))
          .onClick(() => {
            this.planShow = false;
          })
        Button('确认导入')
          .layoutWeight(1)
          .fontSize(15)
          .backgroundColor($r('app.color.brand'))
          .fontColor($r('app.color.card_bg'))
          .onClick(() => {
            // 先收起面板，等这次点击结束后再写入数据
            this.planShow = false;
            setTimeout(() => {
              this.doImport();
            }, 400);
          })
      }
      .width('100%')
      .margin({ top: 20 })
    }
    .width('100%')
    .padding(20)
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(10)
  }

  // 导入行的人数要随数据变化，所以在 builder 内直接读状态，
  // 不能当参数传进来——List 里的行会被缓存，参数不会刷新
  @Builder
  studentImportRow() {
    Row() {
      Column() {
        Text('导入学生表格')
          .fontSize(17)
          .fontColor($r('app.color.text_primary'))
        Text('共 ' + this.studentCount + ' 名学生 · 导入学生信息表或成绩表（.xlsx）')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .margin({ top: 3 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ right: 10 })
      Text('›')
        .fontSize(20)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .padding({ left: 0, right: 0, top: 13, bottom: 13 })
    .border({ width: { bottom: 1 }, color: $r('app.color.line') })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .onClick(() => {
      this.pickFile();
    })
  }

  @Builder
  groupTitle(text: string) {
    Text(text)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_tertiary'))
      .width('100%')
      .padding({ left: 0, right: 0, top: 18, bottom: 4 })
  }

  @Builder
  rowItem(label: string, tip: string, action: () => void, danger: boolean = false,
    onHold: () => void = (): void => {}) {
    Row() {
      Column() {
        Text(label)
          .fontSize(17)
          .fontColor(danger ? $r('app.color.danger') : $r('app.color.text_primary'))
        if (tip.length > 0) {
          Text(tip)
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .margin({ top: 3 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ right: 10 })
      Text('›')
        .fontSize(20)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .padding({ left: 0, right: 0, top: 13, bottom: 13 })
    .border({ width: { bottom: 1 }, color: $r('app.color.line') })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .onClick(() => {
      action();
    })
    // 长按：扫码不方便时可粘贴地址
    .gesture(
      LongPressGesture()
        .onAction(() => {
          onHold();
        })
    )
  }


  // 文件选择器出错：用户取消（13900042）不该弹错，其余要把原因说出来
  private pickerError(label: string, err: BusinessError): void {
    const code: number = err === undefined || err === null || err.code === undefined ? -1 : err.code;
    if (code === 13900042) {
      return;
    }
    const msg: string = err !== undefined && err !== null && err.message !== undefined && err.message.length > 0 ?
      err.message : '请重试';
    showToast(this.getUIContext(), label + '：' + msg);
  }

  // ── 从电脑版数据文件导入 ──
  // 电脑版的数据文件叫 workstation-data.json，里面有批次、名单和成绩。
  // 这里只取当前批次，用来替换手机上的名单与成绩；待办、链接、模板不动。

  // 电脑版还没装的人，先在这里拿到安装包；扫码同步的前提是电脑上开着这个软件
  private openComputerDownload(): void {
    const ui = this.getUIContext();
    openExternalLink(ui, COMPUTER_DOWNLOAD_URL).catch((): void => {
    });
  }

  // ── 扫码同步：电脑上开着同步、手机与电脑同一 WiFi 时可用 ──
  private async syncByScan(): Promise<void> {
    const ui = this.getUIContext();
    const host: common.Context | undefined = ui.getHostContext();
    if (!host) {
      showToast(ui, '暂时无法扫码，请重试');
      return;
    }
    if (this.syncBusy) {
      return;
    }
    // ScanKit 是鸿蒙专有服务，安卓/iOS 上没有：动态加载，缺模块时提示改用手动输入网址
    let scanKit: ESObject | undefined = undefined;
    try {
      scanKit = await import('@kit.ScanKit');
    } catch (e) {
      scanKit = undefined;
    }
    if (!scanKit) {
      showToast(ui, '这台设备暂不支持扫码，请用「手动输入网址」同步');
      return;
    }
    let scanned: string = '';
    try {
      const res: ESObject =
        await scanKit.scanBarcode.startScanForResult(host as common.Context, { scanTypes: [scanKit.scanCore.ScanType.QR_CODE] });
      scanned = res.originalValue;
    } catch (e) {
      return; // 用户取消了扫码
    }
    const base: string = normalizeUrl(scanned);
    if (base.length === 0) {
      showToast(ui, '这不是同步二维码，请扫电脑上「手机同步」里的那张');
      return;
    }
    this.syncBusy = true;
    const got: SyncResult = await syncFrom(base);
    this.syncBusy = false;
    if (!got.ok) {
      showToast(ui, got.message);
      return;
    }
    this.deskFromSync = '来自电脑同步：' + this.dataTimeText(got.summary.modified) + '，' +
      sizeText(got.summary.size) + '，电脑上共 ' + got.summary.batches + ' 批数据';
    this.previewDesktop(got.raw);
  }

  private syncByUrl(): void {
    const ui = this.getUIContext();
    const base: string = normalizeUrl(this.urlText);
    if (base.length === 0) {
      showToast(ui, '地址要以 http:// 开头，例如 http://192.168.1.8:51234/s/9f3a2c');
      return;
    }
    this.urlShow = false;
    this.syncBusy = true;
    syncFrom(base).then((got: SyncResult) => {
      this.syncBusy = false;
      if (!got.ok) {
        showToast(ui, got.message);
        return;
      }
      this.deskFromSync = '来自电脑同步：' + this.dataTimeText(got.summary.modified) + '，' +
        sizeText(got.summary.size) + '，电脑上共 ' + got.summary.batches + ' 批数据';
      this.previewDesktop(got.raw);
    }).catch(() => {
      this.syncBusy = false;
      showToast(ui, '同步失败，请重试');
    });
  }

  private dataTimeText(ms: number): string {
    if (ms <= 0) {
      return '电脑上的数据';
    }
    const d: Date = new Date(ms);
    const mm: string = (d.getMonth() + 1).toString().padStart(2, '0');
    const dd: string = d.getDate().toString().padStart(2, '0');
    const hh: string = d.getHours().toString().padStart(2, '0');
    const mi: string = d.getMinutes().toString().padStart(2, '0');
    return mm + '-' + dd + ' ' + hh + ':' + mi;
  }

  private pickDesktop(): void {
    const ui = this.getUIContext();
    const host: common.Context | undefined = ui.getHostContext();
    if (!host) {
      showToast(ui, '暂时无法读取文件，请重试');
      return;
    }
    const ctx: common.Context = host as common.Context;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['数据文件|.json'];
      const documentPicker = new picker.DocumentViewPicker(ctx);
      documentPicker.select(options).then((uris: Array<string>) => {
        if (uris.length === 0) {
          return;
        }
        let raw: string = '';
        try {
          const file = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
          let buffer: ArrayBuffer = new ArrayBuffer(0);
          try {
            const stat = fs.statSync(file.fd);
            buffer = new ArrayBuffer(stat.size);
            fs.readSync(file.fd, buffer);
          } finally {
            fs.closeSync(file);
          }
          const decoder = util.TextDecoder.create('utf-8');
          raw = decoder.decodeToString(new Uint8Array(buffer));
        } catch (err) {
          const e = err as BusinessError;
          showToast(ui, '读取数据文件失败：' +
          (e.message !== undefined && e.message.length > 0 ? e.message : '文件可能已损坏'));
          return;
        }
        this.previewDesktop(raw);
      }).catch((err: BusinessError) => {
        this.pickerError('读取数据文件', err);
      });
    } catch (err) {
      showToast(ui, '读取文件失败，请重试');
    }
  }

  private previewDesktop(raw: string): void {
    const ui = this.getUIContext();
    const res: DesktopParseResult = parseDesktopData(raw, WorkStore.get().data.students);
    if (!res.ok) {
      showToast(ui, res.message);
      return;
    }
    const lines: string[] = [];
    lines.push('批次：' + (res.batchName.length > 0 ? res.batchName : '未命名批次'));
    if (res.importedAt.length > 0) {
      lines.push('电脑上的导入时间：' + res.importedAt);
    }
    lines.push('学生 ' + res.students.length + ' 名，有成绩 ' + res.grades.length + ' 名');
    lines.push('学生的信息共 ' + res.fieldCount + ' 项');
    if (res.skipped > 0) {
      lines.push('有 ' + res.skipped + ' 行没有学号，已跳过');
    }
    if (res.duplicates > 0) {
      lines.push('有 ' + res.duplicates + ' 个学号重复，保留后一条');
    }
    if (res.gradeOnly > 0) {
      lines.push('有 ' + res.gradeOnly + ' 个成绩的学号不在名单里，已跳过');
    }
    if (this.deskFromSync.length > 0) {
      lines.push(this.deskFromSync);
      this.deskFromSync = '';
    }
    if (res.keptEdits > 0) {
      lines.push('会用这份数据替换手机上的名单与成绩；你在这台手机上改过的 ' + res.keptEdits +
        ' 处会保留，其余以电脑为准');
    } else {
      lines.push('会用这份数据替换手机上的名单与成绩；重点关注、备注保留');
    }
    lines.push('替换后可以撤销一次');
    this.pendingDeskRaw = raw;
    this.deskLines = lines;
    this.deskShow = true;
  }

  private doDesktopImport(): void {
    const ui = this.getUIContext();
    const res: DesktopParseResult = WorkStore.get().importDesktopData(this.pendingDeskRaw);
    if (!res.ok) {
      showToast(ui, res.message);
      return;
    }
    this.pendingDeskRaw = '';
    showToast(ui, '已导入 ' + res.students.length + ' 名学生');
  }

// ── 教师名片 ──

  private openProfile(): void {
    const pf: ProfileInfo = WorkStore.get().profile;
    this.profName = pf.name;
    this.profDept = pf.dept;
    this.profTitle = pf.title;
    this.profCohort = pf.cohort;
    this.profShow = true;
  }

  private saveProfile(): void {
    const name: string = this.profName.trim();
    if (name.length === 0) {
      showToast(this.getUIContext(), '先填姓名');
      return;
    }
    const pf: ProfileInfo = {
      name: name,
      dept: this.profDept.trim(),
      title: this.profTitle.trim(),
      cohort: this.profCohort.trim()
    };
    WorkStore.get().saveProfile(pf);
    this.profName = pf.name;
    this.profDept = pf.dept;
    this.profTitle = pf.title;
    this.profCohort = pf.cohort;
    this.profShow = false;
    showToast(this.getUIContext(), '名片已保存');
  }

  private profLine1(): string {
    const parts: string[] = [];
    if (this.profDept.length > 0) {
      parts.push(this.profDept);
    }
    if (this.profTitle.length > 0) {
      parts.push(this.profTitle);
    }
    return parts.length > 0 ? parts.join(' · ') : '还没填学院与职务';
  }

  private profLine2(): string {
    const head: string = this.profCohort.length > 0 ? '带班 ' + this.profCohort + ' 级 · ' : '';
    return head + '共 ' + this.studentCount + ' 名学生';
  }

// ── 学期与周次 ──

  private openTerm(): void {
    const sem: SemesterSetting = WorkStore.get().semester;
    const n: number = weekNoOf(sem, new Date());
    this.calibWeek = n > 0 ? n : 1;
    this.calibName = sem.name;
    this.calibWeeks = '' + sem.weeks;
    this.calibShow = true;
  }

  private calibStart(): Date {
    const d: Date = weekStartOf(new Date());
    d.setDate(d.getDate() - (this.calibWeek - 1) * 7);
    return d;
  }

  private saveTerm(): void {
    const weeks: number = Number.parseInt(this.calibWeeks.trim(), 10);
    if (Number.isNaN(weeks) || weeks < 1 || weeks > 30) {
      showToast(this.getUIContext(), '总周数填 1 到 30 之间的数字');
      return;
    }
    const name: string = this.calibName.trim().length > 0 ? this.calibName.trim() : '本学期';
    const start: string = toText(this.calibStart());
    WorkStore.get().setSemester(name, start, weeks);
    this.semTip = name + ' · 第 ' + this.calibWeek + ' 周';
    this.calibShow = false;
    showToast(this.getUIContext(), '已设为第 ' + this.calibWeek + ' 周');
  }

  // ── 说明面板 ──

  private showTip(title: string, body: string, withExport: boolean): void {
    this.tipTitle = title;
    this.tipBody = body;
    this.tipExport = withExport;
    this.tipShow = true;
  }

  private pending(name: string): void {
    showToast(this.getUIContext(), name + '正在开发');
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
    Column() {
      PageHeader({ title: '我的', subtitle: '数据只在本机，记得定期导出备份' })
      List() {
        ListItem() {
          // 教师名片：这是谁在用、带着几个学生。存在本机，点卡片可编辑
          Row() {
            Column() {
              Text(this.profName.length > 0 ? this.profName.substring(0, 1) : '设')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.brand'))
            }
            .width(44)
            .height(44)
            .borderRadius(22)
            .backgroundColor($r('app.color.brand_soft'))
            .justifyContent(FlexAlign.Center)
            Column() {
              if (this.profName.length > 0) {
                Text(this.profName)
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text(this.profLine1())
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                  .margin({ top: 4 })
                Text(this.profLine2())
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                  .margin({ top: 3 })
              } else {
                Text('设置我的名片')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                Text('让 App 记住你是谁、带哪个班，只要填一次')
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                  .margin({ top: 4 })
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 14 })
            Text(this.profName.length > 0 ? '编辑' : '去填写')
              .fontSize(13)
              .fontColor($r('app.color.brand'))
              .height(44)
              .padding({ left: 12, right: 12 })
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 16, bottom: 16 })
          .margin({ left: 0, right: 0, top: 0 })
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
          .onClick(() => {
            this.openProfile();
          })
        }

        if (this.studentCount === 0) {
          ListItem() {
            Column() {
              this.groupTitle('第一次用，两步就够')
              this.rowItem('第一步 · 填写我的名片', '让 App 记住你是谁、带哪个班', (): void => {
                this.openProfile();
              })
              this.rowItem('第二步 · 导入学生表格', '从 .xlsx 读入名单和成绩', (): void => {
                this.pickFile();
              })
            }
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(10)
            .margin({ left: 20, right: 20 })
          }
        }

        ListItem() {
          Column() {
            this.groupTitle('数据')
            this.studentImportRow()
            this.rowItem('下载空白模板',
              '没有现成的表？下载一份照着填，50 列只用填姓名和学号', (): void => {
                this.downloadTemplate();
              })
            this.rowItem('电脑端软件下载',
              '扫码同步要先在电脑上装好这个软件；Windows、Mac 版都在 GitHub 免费下载', (): void => {
                this.openComputerDownload();
              })
            this.rowItem('扫码从电脑同步',
              this.syncBusy ? '正在从电脑取数据…' : '电脑上打开软件点「手机同步」，再扫它显示的二维码', (): void => {
                this.syncByScan().catch((): void => {
                });
              }, false, (): void => {
                this.urlShow = true;
              })
            this.rowItem('从电脑数据文件导入', '选电脑上的数据文件，一次读入名单和成绩', (): void => {
              this.pickDesktop();
            })
            if (this.hasUndoImport) {
              this.rowItem('撤销上一次导入', '把学生名单和成绩恢复到那之前的样子', (): void => {
                this.undoImport();
              })
            }
          }
          .margin({ left: 0, right: 0 })
        }

        ListItem() {
          Column() {
            this.groupTitle('备份与恢复')
            this.rowItem('导出备份文件', '把本机数据保存为一个文件，建议定期导出', (): void => {
              this.exportBackup();
            })
            this.rowItem('从备份文件恢复', '用备份文件替换本机的全部数据', (): void => {
              this.pickBackup();
            })
            if (this.hasUndo) {
              this.rowItem('撤销上一次恢复', '换回替换前的数据', (): void => {
                this.undoRestore();
              })
            }
          }
          .margin({ left: 0, right: 0 })
        }

        ListItem() {
          Column() {
            this.groupTitle('换设备')
            this.rowItem('换手机、或在电脑上打开', '用备份文件把数据搬过去，三步就能完成', (): void => {
              this.showTip('把数据搬到另一台设备',
                '1. 在这台手机上点「导出备份文件」，存到手机里；\n' +
                  '2. 用微信、数据线或网盘把这个文件发到另一台设备；\n' +
                  '3. 在另一台设备上点「从备份文件恢复」，选这个文件。\n\n' +
                  '注意：恢复会用备份文件整份替换那边的数据，两端各自改过之后不会自动合并，' +
                  '所以搬之前先想清楚以哪一边为准。', true);
            })
          }
          .margin({ left: 0, right: 0 })
        }

        ListItem() {
          Column() {
            this.groupTitle('设置')
            Row() {
              Column() {
                Text('学期与周次')
                  .fontSize(17)
                  .fontColor($r('app.color.text_primary'))
                Text(this.semTip)
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                  .margin({ top: 3 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Text('›')
                .fontSize(20)
                .fontColor($r('app.color.text_tertiary'))
            }
            .width('100%')
            .padding({ left: 0, right: 0, top: 13, bottom: 13 })
            .border({ width: { bottom: 1 }, color: $r('app.color.line') })
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
            .onClick(() => {
              this.openTerm();
            })
            this.rowItem('学生名单', '共 ' + this.studentCount + ' 人 · 待办 ' + this.todoCount + ' 项',
              (): void => {
                showToast(this.getUIContext(), '数据都在本机，可在上面导出备份');
              })
          }
          .margin({ left: 0, right: 0 })
        }

        ListItem() {
          Column() {
            this.groupTitle('其他')
            this.rowItem('隐私政策', '数据存在哪、传到哪、怎么删', (): void => {
              NavBus.get().openPolicy();
            })
            this.rowItem('关于', this.aboutSub(), (): void => {
              this.showTip('关于',
                '鹿晓南辅导员工作台 · 鸿蒙手机版 ' + this.appVersion() + '\n\n' +
                  '学生信息、成绩、待办和备注只存在这台手机和你的电脑上，不经过任何第三方服务器。' +
                  '从电脑取数时，手机与电脑需在同一无线网络下，取完即断。\n\n' +
                  '换手机或重装应用之前，记得先「导出备份文件」，否则数据会跟着应用一起没掉。\n\n' +
                  '备份文件是普通文本（JSON），里面是完整的名单，转发给别人时请留意。', false);
            })
          }
          .margin({ left: 0, right: 0, bottom: 12 })
        }

        if (this.studentCount > 0) {
          ListItem() {
            Column() {
              this.groupTitle('危险操作')
              this.rowItem('清空学生数据', '删除全部学生和成绩，清空后可撤销一次', (): void => {
                this.clearStudents();
              }, true)
            }
            .margin({ left: 0, right: 0, bottom: 40 })
          }
        }
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .padding({ left: 20, right: 20, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))

    if (this.deskShow) {
      Column() {
        Column() {
          Text('从电脑导入')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          ForEach(this.deskLines, (line: string) => {
            Text(line)
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
              .width('100%')
              .margin({ top: 9 })
          }, (line: string, index: number) => line + index)
          Row({ space: 12 }) {
            Button('取消')
              .layoutWeight(1)
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
              .backgroundColor($r('app.color.page_bg'))
              .onClick(() => {
                this.deskShow = false;
              })
            Button('用这份替换')
              .layoutWeight(1)
              .fontSize(15)
              .backgroundColor($r('app.color.brand'))
              .fontColor($r('app.color.card_bg'))
              .onClick(() => {
                this.deskShow = false;
                setTimeout(() => {
                  this.doDesktopImport();
                }, 400);
              })
          }
          .width('100%')
          .margin({ top: 20 })
        }
        .width('100%')
        .padding(20)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(10)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 24, right: 24 })
      .backgroundColor($r('app.color.scrim'))
      .onClick(() => {
        this.deskShow = false;
      })
      .transition(SHEET_SCRIM_T)
    }

    if (this.planShow) {
      Column() {
        this.planPanel()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 24, right: 24 })
      .backgroundColor($r('app.color.scrim'))
      .onClick(() => {
        this.planShow = false;
      })
      .transition(SHEET_SCRIM_T)
    }

    SheetShell({
      show: this.calibShow,
      onDragClose: (): void => {
        this.calibShow = false;
      }
    }) {
      Column() {
        Row() {
          Text('学期与周次')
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
              this.calibShow = false;
            })
        }
        .width('100%')

        Text('今天 ' + fullDateCn(new Date()))
          .fontSize(13)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .margin({ top: 6 })

        Text('今天是第几周')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 16 })
        Row() {
          Button('−')
            .width(48)
            .height(42)
            .fontSize(17)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.page_bg'))
            .onClick(() => {
              if (this.calibWeek > 1) {
                this.calibWeek = this.calibWeek - 1;
              }
            })
          Text('第 ' + this.calibWeek + ' 周')
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
          Button('＋')
            .width(48)
            .height(42)
            .fontSize(17)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.page_bg'))
            .onClick(() => {
              if (this.calibWeek < 30) {
                this.calibWeek = this.calibWeek + 1;
              }
            })
        }
        .width('100%')
        .margin({ top: 8 })

        Text('第 1 周从 ' + toText(this.calibStart()) + ' 开始')
          .fontSize(13)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .margin({ top: 8 })

        Text('学期名称')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 16 })
        TextInput({ text: this.calibName, placeholder: '如 2026-2027 学年第一学期' })
          .height(44)
          .fontSize(15)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.calibName = value;
          })

        Text('一共几周')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 14 })
        TextInput({ text: this.calibWeeks, placeholder: '18' })
          .type(InputType.Number)
          .height(44)
          .fontSize(15)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.calibWeeks = value;
          })

        Button('保存')
          .width('100%')
          .height(46)
          .fontSize(17)
          .backgroundColor($r('app.color.brand'))
          .margin({ top: 20 })
          .onClick(() => {
            this.saveTerm();
          })
      }
    }

    SheetShell({
      show: this.profShow,
      onDragClose: (): void => {
        this.profShow = false;
      }
    }) {
      Column() {
        Row() {
          Text('我的名片')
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
              this.profShow = false;
            })
        }
        .width('100%')

        Text('只保存在这台手机上，不参与同步与备份')
          .fontSize(13)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .margin({ top: 6 })

        Text('姓名')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 16 })
        TextInput({ text: this.profName, placeholder: '你的姓名' })
          .height(44)
          .fontSize(15)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.profName = value;
          })

        Text('学院')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 14 })
        TextInput({ text: this.profDept, placeholder: '如 外国语学院' })
          .height(44)
          .fontSize(15)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.profDept = value;
          })

        Text('职务')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 14 })
        TextInput({ text: this.profTitle, placeholder: '如 辅导员、分团委书记' })
          .height(44)
          .fontSize(15)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.profTitle = value;
          })

        Text('带班年级')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 14 })
        TextInput({ text: this.profCohort, placeholder: '如 2024，可不填' })
          .height(44)
          .fontSize(15)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ top: 6 })
          .onChange((value: string) => {
            this.profCohort = value;
          })

        Button('保存')
          .width('100%')
          .height(46)
          .fontSize(17)
          .backgroundColor($r('app.color.brand'))
          .margin({ top: 20 })
          .onClick(() => {
            this.saveProfile();
          })
      }
    }

    if (this.tipShow) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.scrim'))
        .onClick(() => {
          this.tipShow = false;
        })
        .transition(SHEET_SCRIM_T)
      Column() {
        Text(this.tipTitle)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text(this.tipBody)
          .fontSize(14)
          .lineHeight(22)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 10 })
        if (this.tipExport) {
          Button('马上导出备份')
            .width('100%')
            .height(46)
            .fontSize(17)
            .backgroundColor($r('app.color.brand'))
            .margin({ top: 18 })
            .onClick(() => {
              this.tipShow = false;
              this.exportBackup();
            })
        }
        Button('知道了')
          .width('100%')
          .height(46)
          .fontSize(17)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.page_bg'))
          .margin({ top: 10 })
          .onClick(() => {
            this.tipShow = false;
          })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: 26 })
      .backgroundColor($r('app.color.card_bg'))
      .borderRadius({ topLeft: 20, topRight: 20 })
      .transition(SHEET_PANEL_T)
    }

    // 扫码不方便时，粘贴电脑上的地址
    SheetShell({
      show: this.urlShow,
      onDragClose: (): void => {
        this.urlShow = false;
      }
    }) {
      Column() {
        Text('粘贴同步地址')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text('在电脑上打开「手机同步」，地址就在二维码下面，形如 http://192.168.1.8:51234/s/9f3a2c')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 6 })
        TextInput({ text: this.urlText, placeholder: 'http://' })
          .height(44)
          .fontSize(14)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ top: 14 })
          .onChange((value: string) => {
            this.urlText = value;
          })
        Button('开始同步')
          .width('100%')
          .height(46)
          .fontSize(17)
          .backgroundColor($r('app.color.brand'))
          .margin({ top: 18 })
          .onClick(() => {
            this.syncByUrl();
          })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 20, right: 20, top: 18 })
    }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
