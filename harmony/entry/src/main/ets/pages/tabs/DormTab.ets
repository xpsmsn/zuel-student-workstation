// 页签三 · 宿舍：按楼栋看房间、空床位，点开看成员和电话
import { curves } from '@kit.ArkUI';
import { EmptyHint, PageHeader, SHEET_PANEL_T, SHEET_SCRIM_T, SheetShell } from '../../common/Widgets';
import { DormNote, StudentRecord } from '../../model/Types';
import { WorkStore } from '../../model/Store';
import { BedRow, DormGroup, DormRoom, buildRooms, groupRooms, memberNames, outsideOf, outsideNote,
  roomRosterText, unassignedOf } from '../../model/Dorm';
import { NavBus } from '../../model/NavBus';
import { BackGate, BackCloser } from '../../model/BackGate';
import { fieldValue } from '../../model/StudentUtil';
import { cleanPhone, dialNumber, showToast } from '../../common/UiHelper';
import { pasteboard } from '@kit.BasicServicesKit';

const CAP_OPTIONS: number[] = [2, 4, 6, 8];

@ComponentV2
struct DormStat {
  @Require @Param value: string;
  @Require @Param label: string;
  @Param warn: boolean = false;

  build() {
    Column() {
      Text(this.value)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.warn ? $r('app.color.danger') : $r('app.color.text_primary'))
      Text(this.label)
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }
}

@ComponentV2
export struct DormTab {
  // 从学生页跳过来时要打开的房间
  @Param openRoom: string = '';
  @Param openSeq: number = 0;
  @Local students: StudentRecord[] = [];
  @Local rooms: DormRoom[] = [];
  // 数据整份换过时加一，参与列表 key，强制重建
  @Local version: number = 0;
  @Local unassigned: StudentRecord[] = [];
  @Local outsideList: StudentRecord[] = [];
  @Local showOutside: boolean = false;
  @Local cap: number = 4;
  @Local q: string = '';
  // 打开的房间，空字符串表示没打开
  @Local openKey: string = '';
  @Local showUnassigned: boolean = false;
  @Local capShow: boolean = false;
  @Local bedNoteShow: boolean = false;
  @Local showBeds: boolean = false;
  @Local bedRoom: string = '';
  @Local bedIdx: number = 0;
  @Local bedKind: string = '';
  @Local bedText: string = '';
  @Local bedHad: boolean = false;
  // 房间面板跟手拖拽
  @Local roomY: number = 0;
  @Local noExitT: boolean = false;

  // ── 返回键联动：有弹层时，返回键先关弹层（见 model/BackGate）──
  private gateOpen: boolean = false;
  private readonly backCloser: BackCloser = (): boolean => {
    this.openKey = '';
    this.showUnassigned = false;
    this.showOutside = false;
    this.capShow = false;
    this.bedNoteShow = false;
    return true;
  };

  @Monitor('openKey', 'showUnassigned', 'showOutside', 'capShow', 'bedNoteShow')
  onSheetsChanged(): void {
    const open: boolean = this.openKey.length > 0 || this.showUnassigned || this.showOutside || this.capShow;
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
    // 本页刚创建就带着跳转参数时，@Monitor 不会为初始值触发，这里补一次
    if (this.openSeq > 0 && this.openRoom.length > 0) {
      this.openKey = this.openRoom;
    }
    WorkStore.get().addListener((): void => {
      this.version = WorkStore.get().dataVersion;
      this.reload();
    });
  }

  @Monitor('openSeq')
  onOpenRoom(monitor: IMonitor): void {
    if (this.openRoom.length === 0) {
      return;
    }
    this.showBeds = false;
    this.openKey = this.openRoom;
  }

  private reload(): void {
    this.students = WorkStore.get().data.students;
    this.cap = WorkStore.get().dormCap;
    this.rooms = buildRooms(this.students, this.cap);
    this.unassigned = unassignedOf(this.students);
    this.outsideList = outsideOf(this.students);
  }

  // 搜索房间号或人名
  private shown(): DormRoom[] {
    const key: string = this.q.trim();
    if (key.length === 0) {
      return this.rooms;
    }
    return this.rooms.filter((r: DormRoom): boolean => {
      if (r.key.indexOf(key) >= 0 || r.room.indexOf(key) >= 0) {
        return true;
      }
      for (let i = 0; i < r.members.length; i++) {
        if (r.members[i].name.indexOf(key) >= 0) {
          return true;
        }
      }
      return false;
    });
  }

  private groups(): DormGroup[] {
    return groupRooms(this.shown());
  }

  private peopleCount(): number {
    let n: number = 0;
    this.rooms.forEach((r: DormRoom) => {
      n += r.members.length;
    });
    return n;
  }

  private freeCount(): number {
    let n: number = 0;
    this.rooms.forEach((r: DormRoom) => {
      n += r.free;
    });
    return n;
  }

  private subtitleText(): string {
    if (this.students.length === 0) {
      return '还没有学生数据';
    }
    if (this.rooms.length === 0) {
      return '名单里没有宿舍信息';
    }
    return this.rooms.length + ' 间 · ' + this.peopleCount() + ' 人 · 空 ' + this.freeCount() + ' 床';
  }

  private roomOf(key: string): DormRoom | undefined {
    for (let i = 0; i < this.rooms.length; i++) {
      if (this.rooms[i].key === key) {
        return this.rooms[i];
      }
    }
    return undefined;
  }

  // v1.5 标准列名是「学生电话」；手机号 / 手机 / 联系电话 是旧表写法，按顺序回退
  private phoneOf(s: StudentRecord): string {
    let p: string = fieldValue(s, '学生电话');
    if (p.length === 0) {
      p = fieldValue(s, '手机号');
    }
    if (p.length === 0) {
      p = fieldValue(s, '手机');
    }
    if (p.length === 0) {
      p = fieldValue(s, '联系电话');
    }
    return cleanPhone(p);
  }

  private copy(text: string, tip: string): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      showToast(this.getUIContext(), tip);
    });
  }

  private genderText(g: string): string {
    if (g === 'mixed') {
      return '男女混';
    }
    return g;
  }

  @Builder
  groupHeader(title: string) {
    Text(title)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_tertiary'))
      .width('100%')
      .padding({ left: 0, top: 16, bottom: 6 })
  }

  @Builder
  roomRow(r: DormRoom) {
    Row() {
      Column() {
        Row({ space: 6 }) {
          Text(r.room)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          if (r.gender.length > 0) {
            Text(this.genderText(r.gender))
              .fontSize(12)
              .fontColor(r.gender === '男' ? $r('app.color.brand') : $r('app.color.gender_female'))
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .backgroundColor($r('app.color.page_bg'))
              .borderRadius(4)
          }
          if (r.over > 0) {
            Text('超员')
              .fontSize(12)
              .fontColor($r('app.color.danger'))
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .backgroundColor($r('app.color.danger_soft'))
              .borderRadius(4)
          }
        }
        Text(memberNames(r))
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Column() {
        Text(r.members.length + '/' + r.cap)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
        Text(r.free > 0 ? '空 ' + r.free : '满')
          .fontSize(12)
          .fontColor(r.free > 0 ? $r('app.color.text_tertiary') : $r('app.color.brand'))
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.End)
      .margin({ left: 10 })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(10)
  }

  // 房间行：房号只是小字索引，整行主体是住在这间的人
  @Builder
  roomCard(r: DormRoom) {
    Row() {
      Text(r.room)
        .fontSize(13)
        .fontColor($r('app.color.text_tertiary'))
        .width(36)
      Text(r.members.length > 0 ? memberNames(r) : '空房')
        .fontSize(15)
        .fontColor(r.members.length > 0 ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .lineHeight(22)
        .layoutWeight(1)
      if (r.over > 0) {
        Text('超员 ' + r.over)
          .fontSize(12)
          .fontColor($r('app.color.danger'))
          .margin({ left: 8 })
      } else if (r.gender === 'mixed') {
        Text('混住')
          .fontSize(12)
          .fontColor($r('app.color.accent'))
          .margin({ left: 8 })
      }
      Text('›')
        .fontSize(15)
        .fontColor($r('app.color.text_tertiary'))
        .margin({ left: 8 })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: 13, bottom: 13 })
    .border({ width: { bottom: 1 }, color: $r('app.color.line') })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
    .onClick(() => {
      this.showBeds = false;
      this.openKey = r.key;
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        PageHeader({ title: '宿舍', subtitle: this.subtitleText() })

        Row({ space: 8 }) {
          TextInput({ text: this.q, placeholder: '搜房间号或学生姓名' })
            .height(38)
            .fontSize(14)
            .backgroundColor($r('app.color.card_bg_soft'))
            .borderRadius(10)
            .layoutWeight(1)
            .onChange((value: string) => {
              this.q = value;
            })
          Button('每间 ' + this.cap + ' 人 ▾')
            .height(38)
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .borderRadius(10)
            .border({ width: 1, color: $r('app.color.hairline') })
            .backgroundColor($r('app.color.card_bg'))
            .onClick(() => {
              this.capShow = true;
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 2 })

        if (this.students.length === 0) {
          Column() {
            EmptyHint({
              title: '还没有学生数据',
              desc: '先在「我的」页导入学生表格，宿舍会按「宿舍」列自动分好。'
            })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: 20, right: 20 })
        } else if (this.rooms.length === 0) {
          Column() {
            EmptyHint({
              title: '名单里没有宿舍信息',
              desc: '表格里需要有「宿舍」列（例如 100栋-204），或者同时有「宿舍楼」和「房间号」列。'
            })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: 20, right: 20 })
        } else {

          if (this.unassigned.length > 0) {
            Row() {
              Text(this.unassigned.length + ' 人还没有宿舍信息')
                .fontSize(13)
                .fontColor($r('app.color.danger'))
              Blank()
              Text('看看是谁')
                .fontSize(13)
                .fontColor($r('app.color.brand'))
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .backgroundColor($r('app.color.danger_soft'))
            .borderRadius(8)
            .margin({ left: 20, right: 20, bottom: 6 })
            .onClick(() => {
              this.showUnassigned = true;
            })
          }

          if (this.outsideList.length > 0) {
            Row() {
              Text(this.outsideList.length + ' 人走读外宿')
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text('看看是谁')
                .fontSize(13)
                .fontColor($r('app.color.brand'))
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(8)
            .margin({ left: 20, right: 20, bottom: 6 })
            .onClick(() => {
              this.showOutside = true;
            })
          }

          if (this.shown().length === 0) {
            Column() {
              EmptyHint({
                title: '没有找到',
                desc: '换一个房间号或学生姓名试试。'
              })
            }
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
            .padding({ left: 20, right: 20 })
          } else {
            Scroll() {
              Column() {
                ForEach(this.groups(), (g: DormGroup) => {
                  this.groupHeader(g.building + ' · ' + g.rooms.length + ' 间')
                  Column() {
                    ForEach(g.rooms, (r: DormRoom) => {
                      this.roomCard(r)
                    }, (r: DormRoom) => r.key + '|' + r.members.length + '|' + r.cap + '|' + r.free +
                      '#' + this.version)
                  }
                  .width('100%')
                }, (g: DormGroup) => g.building + '|' + g.rooms.length + '|' + this.cap + '#' + this.version)
              }
              .width('100%')
              .padding({ bottom: 16 })
            }
            .layoutWeight(1)
            .padding({ left: 22, right: 22, top: 2 })
            .scrollBar(BarState.Off)
            .align(Alignment.Top)
          }
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.page_bg'))

      // ── 房间详情 ──
      if (this.openKey.length > 0 && this.roomOf(this.openKey) !== undefined) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.closeRoom();
          })
          .transition(SHEET_SCRIM_T)
        Column() {
          // 拖拽把手：往下拖关闭房间详情
          Row() {
            Row()
              .width(36)
              .height(4)
              .borderRadius(2)
              .backgroundColor($r('app.color.hairline'))
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .margin({ bottom: 14 })
          Row() {
            Column() {
              Text(this.roomTitle())
                .fontSize(19)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text(this.roomSubText())
                .fontSize(12)
                .fontColor($r('app.color.text_tertiary'))
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Button('收起')
              .height(30)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor($r('app.color.card_bg_soft'))
              .onClick(() => {
                this.closeRoom();
              })
          }
          .width('100%')

          Scroll() {
            Column() {
              if (this.roomOf(this.openKey) !== undefined) {
                // 这间住了谁：一人一行，点姓名看这个学生
                ForEach(this.openMembers(), (m: StudentRecord) => {
                  Row() {
                    Column() {
                      Row() {
                        Text(m.name)
                          .fontSize(16)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('›')
                          .fontSize(15)
                          .fontColor($r('app.color.text_tertiary'))
                          .margin({ left: 6 })
                      }
                      Text(this.memberSub(m))
                        .fontSize(13)
                        .fontColor($r('app.color.text_tertiary'))
                        .margin({ top: 3 })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                    if (this.phoneOf(m).length >= 7) {
                      Text('拨打')
                        .fontSize(13)
                        .fontColor($r('app.color.brand'))
                        .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                        .backgroundColor($r('app.color.brand_soft'))
                        .borderRadius(10)
                        .onClick(() => {
                          dialNumber(this.getUIContext(), this.phoneOf(m));
                        })
                    }
                  }
                  .width('100%')
                  .padding({ top: 13, bottom: 13 })
                  .border({ width: { bottom: 1 }, color: $r('app.color.line') })
                  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.99 })
                  .onClick(() => {
                    NavBus.get().openStudent(m.sid, this.openKey);
                  })
                }, (m: StudentRecord) => m.sid)

                // 空位收成一行，要登记备注再展开
                if (this.openFree() > 0) {
                  Row() {
                    Text('还有 ' + this.openFree() + ' 个空位')
                      .fontSize(13)
                      .fontColor($r('app.color.text_secondary'))
                    Blank()
                    Text(this.showBeds ? '收起' : '登记备注')
                      .fontSize(13)
                      .fontColor($r('app.color.brand'))
                  }
                  .width('100%')
                  .padding({ top: 11, bottom: 11 })
                  .onClick(() => {
                    this.showBeds = !this.showBeds;
                  })

                  if (this.showBeds) {
                    ForEach(this.emptyBeds(), (b: BedRow) => {
                      Row() {
                        Text('' + b.bed)
                          .width(22)
                          .fontSize(13)
                          .fontColor($r('app.color.text_tertiary'))
                        Column() {
                          Text('空着')
                            .fontSize(15)
                            .fontColor($r('app.color.text_tertiary'))
                          if (b.noteKind.length > 0) {
                            Text(this.bedNoteLabel(b))
                              .fontSize(12)
                              .fontColor($r('app.color.text_secondary'))
                              .margin({ top: 2 })
                          }
                        }
                        .alignItems(HorizontalAlign.Start)
                        .layoutWeight(1)
                        .margin({ left: 6 })
                        Text(b.noteKind.length > 0 ? '改备注' : '备注')
                          .fontSize(13)
                          .fontColor($r('app.color.brand'))
                          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                          .backgroundColor(b.noteKind.length > 0 ? $r('app.color.brand_soft') : $r('app.color.page_bg'))
                          .borderRadius(10)
                          .onClick(() => {
                            this.openBedNote(b.bed);
                          })
                      }
                      .width('100%')
                      .padding({ left: 10, right: 10, top: 10, bottom: 10 })
                      .backgroundColor(b.noteKind.length > 0 ? $r('app.color.brand_soft') : $r('app.color.page_bg'))
                      .borderRadius(10)
                    }, (b: BedRow) => b.key + '|' + b.noteKind + '|' + b.noteText)
                  }
                }
              }
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)

          Row({ space: 12 }) {
            Button('复制名单')
              .layoutWeight(1)
              .height(40)
              .fontSize(15)
              .borderRadius(10)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor(Color.Transparent)
              .border({ width: 1, color: $r('app.color.line') })
              .onClick(() => {
                const room: DormRoom | undefined = this.roomOf(this.openKey);
                if (room !== undefined) {
                  this.copy(roomRosterText(room), '已复制这间的人名');
                }
              })
            Button('关闭')
              .layoutWeight(1)
              .height(40)
              .fontSize(15)
              .borderRadius(10)
              .fontColor($r('app.color.card_bg'))
              .backgroundColor($r('app.color.brand'))
              .onClick(() => {
                this.openKey = '';
              })
          }
          .margin({ top: 10 })
          .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .height('72%')
        .padding({ left: 20, right: 20, top: 18, bottom: 36 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius({ topLeft: 20, topRight: 20 })
        .translate({ y: this.roomY })
        .gesture(PanGesture({ fingers: 1, direction: PanDirection.Vertical, distance: 5 })
          .onActionUpdate((event: GestureEvent) => {
            this.roomY = Math.max(0, event.offsetY);
          })
          .onActionEnd((event: GestureEvent) => {
            if (event.offsetY > 130) {
              this.closeRoom();
            } else {
              this.getUIContext().animateTo({ duration: 250, curve: curves.springMotion(0.38, 0.75) },
                (): void => {
                  this.roomY = 0;
                });
            }
          }))
        .transition(this.noExitT ? TransitionEffect.IDENTITY : SHEET_PANEL_T)
      }

      // ── 未分配宿舍 ──
      if (this.showUnassigned) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.showUnassigned = false;
          })
          .transition(SHEET_SCRIM_T)
        Column() {
          Row() {
            Text(this.unassigned.length + ' 人还没有宿舍')
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Button('收起')
              .height(30)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor($r('app.color.card_bg_soft'))
              .onClick(() => {
                this.showUnassigned = false;
              })
          }
          .width('100%')

          Text('可能是表格里「宿舍」列没填，或者这几位是走读、外宿。')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .margin({ top: 6 })

          Scroll() {
            Column({ space: 6 }) {
              ForEach(this.unassigned, (s: StudentRecord) => {
                Row() {
                  Text(s.name)
                    .fontSize(15)
                    .fontColor($r('app.color.text_primary'))
                  Text(fieldValue(s, '班级'))
                    .fontSize(12)
                    .fontColor($r('app.color.text_tertiary'))
                    .margin({ left: 8 })
                  Blank()
                  Text(fieldValue(s, '专业'))
                    .fontSize(12)
                    .fontColor($r('app.color.text_tertiary'))
                }
                .width('100%')
                .padding({ left: 10, right: 10, top: 10, bottom: 10 })
                .backgroundColor($r('app.color.card_bg_soft'))
                .borderRadius(10)
              }, (s: StudentRecord) => s.sid)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)

          Button('复制这些人名')
            .width('100%')
            .height(40)
            .fontSize(15)
            .backgroundColor($r('app.color.brand'))
            .onClick(() => {
              const names: string[] = [];
              this.unassigned.forEach((s: StudentRecord) => {
                names.push(s.name + '（' + fieldValue(s, '班级') + '）');
              });
              this.copy(names.join('、'), '已复制');
            })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .height('62%')
        .padding({ left: 20, right: 20, top: 18, bottom: 24 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius({ topLeft: 20, topRight: 20 })
        .transition(SHEET_PANEL_T)
      }

      // ── 外宿名单 ──
      if (this.showOutside) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.showOutside = false;
          })
          .transition(SHEET_SCRIM_T)
        Column() {
          Row() {
            Text(this.outsideList.length + ' 人走读外宿')
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Button('收起')
              .height(30)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .backgroundColor($r('app.color.card_bg_soft'))
              .onClick(() => {
                this.showOutside = false;
              })
          }
          .width('100%')

          Text('点一个人可以打开他的详情，写清楚住哪、和谁住、家长是否知情。')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .margin({ top: 6 })

          Scroll() {
            Column({ space: 6 }) {
              ForEach(this.outsideList, (s: StudentRecord) => {
                Column() {
                  Row() {
                    Text(s.name)
                      .fontSize(15)
                      .fontColor($r('app.color.text_primary'))
                    Text(fieldValue(s, '班级'))
                      .fontSize(12)
                      .fontColor($r('app.color.text_tertiary'))
                      .margin({ left: 8 })
                    Blank()
                    Text('详情')
                      .fontSize(13)
                      .fontColor($r('app.color.brand'))
                  }
                  .width('100%')
                  if (outsideNote(s).length > 0) {
                    Text(outsideNote(s))
                      .fontSize(12)
                      .fontColor($r('app.color.text_secondary'))
                      .width('100%')
                      .margin({ top: 4 })
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .width('100%')
                .padding({ left: 10, right: 10, top: 10, bottom: 10 })
                .backgroundColor($r('app.color.card_bg_soft'))
                .borderRadius(10)
                .onClick(() => {
                  this.showOutside = false;
                  NavBus.get().openStudent(s.sid);
                })
              }, (s: StudentRecord) => s.sid)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)

          Button('复制这些人名')
            .width('100%')
            .height(40)
            .fontSize(15)
            .backgroundColor($r('app.color.brand'))
            .onClick(() => {
              const names: string[] = [];
              this.outsideList.forEach((s: StudentRecord) => {
                names.push(s.name + '（' + fieldValue(s, '班级') + '）');
              });
              this.copy(names.join('、'), '已复制');
            })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .height('62%')
        .padding({ left: 20, right: 20, top: 18, bottom: 24 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius({ topLeft: 20, topRight: 20 })
        .transition(SHEET_PANEL_T)
      }

      // ── 每间床位数 ──
      SheetShell({
      show: this.bedNoteShow,
      onDragClose: (): void => {
        this.bedNoteShow = false;
      }
    }) {
      Column() {
        Row() {
          Text('床位 ' + this.bedIdx + ' · ' + this.bedRoom)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Blank()
          Button('收起')
            .height(30)
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .backgroundColor($r('app.color.card_bg_soft'))
            .onClick(() => {
              this.bedNoteShow = false;
            })
        }
        .width('100%')

        Text('记下这张空床的情况，跟着数据一起备份')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .margin({ top: 6 })

        Row({ space: 8 }) {
          Button('其他学院的人在住')
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .borderRadius(8)
            .backgroundColor(this.bedKind === 'external' ? $r('app.color.brand') : $r('app.color.page_bg'))
            .fontColor(this.bedKind === 'external' ? $r('app.color.card_bg') : $r('app.color.text_primary'))
            .onClick(() => {
              this.bedKind = 'external';
            })
          Button('确实是空床')
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .borderRadius(8)
            .backgroundColor(this.bedKind === 'empty' ? $r('app.color.brand') : $r('app.color.page_bg'))
            .fontColor(this.bedKind === 'empty' ? $r('app.color.card_bg') : $r('app.color.text_primary'))
            .onClick(() => {
              this.bedKind = 'empty';
            })
        }
        .width('100%')
        .margin({ top: 16 })

        TextInput({ text: this.bedText, placeholder: '补充说明，如 研究生借住、放假可放行李' })
          .height(44)
          .fontSize(15)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ top: 12 })
          .onChange((value: string) => {
            this.bedText = value;
          })

        Row({ space: 12 }) {
          if (this.bedHad) {
            Button('清除备注')
              .layoutWeight(1)
              .height(44)
              .fontSize(15)
              .fontColor($r('app.color.danger'))
              .backgroundColor($r('app.color.danger_soft'))
              .onClick(() => {
                this.clearBedNote();
              })
          }
          Button('保存')
            .layoutWeight(1)
            .height(44)
            .fontSize(15)
            .backgroundColor($r('app.color.brand'))
            .onClick(() => {
              this.saveBedNote();
            })
        }
        .width('100%')
        .margin({ top: 20 })
      }
    }

    SheetShell({
      show: this.capShow,
      onDragClose: (): void => {
        this.capShow = false;
      }
    }) {
        Column() {
          Text('每间按几个人算')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text('宿舍表里没有写床位总数，空床位按这个数估算。实际床位比它多时，按实际算。')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .margin({ top: 8 })
          Row({ space: 10 }) {
            ForEach(CAP_OPTIONS, (n: number) => {
              Text(n + ' 人')
                .fontSize(15)
                .fontColor(n === this.cap ? Color.White : $r('app.color.text_primary'))
                .padding({ left: 18, right: 18, top: 10, bottom: 10 })
                .backgroundColor(n === this.cap ? $r('app.color.brand') : $r('app.color.page_bg'))
                .borderRadius(8)
                .onClick(() => {
                  WorkStore.get().setDormCap(n);
                  this.reload();
                  this.capShow = false;
                })
            }, (n: number) => '' + n)
          }
          .margin({ top: 14 })
          .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ left: 20, right: 20, top: 6, bottom: 28 })
      }
    }
    .width('100%')
    .height('100%')
  }

  private closeRoom(): void {
    if (this.openKey.length === 0) {
      return;
    }
    this.noExitT = true;
    this.getUIContext().animateTo({
      duration: 240,
      curve: Curve.EaseIn,
      onFinish: (): void => {
        this.openKey = '';
        this.roomY = 0;
        this.noExitT = false;
      }
    }, (): void => {
      this.roomY = 900;
    });
  }

  // 房间详情按床位展开：有人就是学生，空着就显示备注情况
  private bedRows(): BedRow[] {
    const room: DormRoom | undefined = this.roomOf(this.openKey);
    const rows: BedRow[] = [];
    if (room === undefined) {
      return rows;
    }
    for (let i = 0; i < room.cap; i++) {
      const m: StudentRecord | undefined = i < room.members.length ? room.members[i] : undefined;
      const note: DormNote | undefined = WorkStore.get().dormNoteOf(room.key, i + 1);
      if (m !== undefined) {
        rows.push({
          key: 'b' + (i + 1) + '-' + m.sid,
          sid: m.sid,
          name: m.name,
          sub: this.memberSub(m),
          phone: this.phoneOf(m),
          bed: i + 1,
          occupied: true,
          noteKind: '',
          noteText: ''
        });
      } else {
        rows.push({
          key: 'b' + (i + 1) + '-empty',
          sid: '',
          name: '',
          sub: '',
          phone: '',
          bed: i + 1,
          occupied: false,
          noteKind: note !== undefined ? note.kind : '',
          noteText: note !== undefined ? note.text : ''
        });
      }
    }
    return rows;
  }

  private bedNoteLabel(b: BedRow): string {
    let text: string = b.noteKind === 'external' ? '其他学院的人在住' : '确认空床';
    if (b.noteText.length > 0) {
      text += ' · ' + b.noteText;
    }
    return text;
  }

  private openBedNote(bed: number): void {
    const room: DormRoom | undefined = this.roomOf(this.openKey);
    if (room === undefined) {
      return;
    }
    this.bedRoom = room.key;
    this.bedIdx = bed;
    const note: DormNote | undefined = WorkStore.get().dormNoteOf(room.key, bed);
    this.bedHad = note !== undefined;
    this.bedKind = note !== undefined ? note.kind : '';
    this.bedText = note !== undefined ? note.text : '';
    this.bedNoteShow = true;
  }

  private saveBedNote(): void {
    if (this.bedKind.length === 0) {
      showToast(this.getUIContext(), '先选这张床是哪种情况');
      return;
    }
    WorkStore.get().setDormNote(this.bedRoom, this.bedIdx, this.bedKind, this.bedText.trim());
    this.bedNoteShow = false;
    showToast(this.getUIContext(), '床位备注已保存');
  }

  private clearBedNote(): void {
    WorkStore.get().setDormNote(this.bedRoom, this.bedIdx, '', '');
    this.bedNoteShow = false;
    showToast(this.getUIContext(), '已清除这张床的备注');
  }

  private roomTitle(): string {
    const room: DormRoom | undefined = this.roomOf(this.openKey);
    if (room === undefined) {
      return '';
    }
    return room.building + ' ' + room.room;
  }

  private roomSubText(): string {
    const room: DormRoom | undefined = this.roomOf(this.openKey);
    if (room === undefined) {
      return '';
    }
    return room.cap + ' 人间 · 住 ' + room.members.length + ' 人';
  }

  private openMembers(): StudentRecord[] {
    const room: DormRoom | undefined = this.roomOf(this.openKey);
    return room === undefined ? [] as StudentRecord[] : room.members;
  }

  private openFree(): number {
    const room: DormRoom | undefined = this.roomOf(this.openKey);
    return room === undefined ? 0 : room.free;
  }

  private emptyBeds(): BedRow[] {
    return this.bedRows().filter((b: BedRow): boolean => !b.occupied);
  }

  private memberSub(s: StudentRecord): string {
    const cls: string = fieldValue(s, '班级');
    const major: string = fieldValue(s, '专业');
    let phone: string = fieldValue(s, '学生电话');
    if (phone.length === 0) {
      phone = fieldValue(s, '手机号');
    }
    if (phone.length === 0) {
      phone = fieldValue(s, '手机');
    }
    if (phone.length === 0) {
      phone = fieldValue(s, '联系电话');
    }
    let text: string = cls.length > 0 ? cls : major;
    if (phone.length > 0) {
      text += (text.length > 0 ? ' · ' : '') + phone;
    }
    return text;
  }
}
