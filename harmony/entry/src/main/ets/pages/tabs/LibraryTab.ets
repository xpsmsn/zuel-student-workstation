// 页签四 · 内容库：校务导航、常用模板、AI 助理
import { EmptyHint, PageHeader } from '../../common/Widgets';
import { WorkStore } from '../../model/Store';
import { BOT_ENTRIES, BotEntry, LibTemplateItem, NavLinkItem } from '../../model/LibData';
import { openExternalLink, showToast } from '../../common/UiHelper';
import { pasteboard } from '@kit.BasicServicesKit';

@ComponentV2
export struct LibraryTab {
  @Local section: number = 0;
  @Local navKeyword: string = '';
  @Local navCat: string = '';
  @Local tplKeyword: string = '';
  @Local tplTag: string = '';
  @Local expandedTplId: string = '';

  aboutToAppear(): void {
    WorkStore.get().addListener((): void => {
    });
  }

  // 条目的第二行：有说明时显示「分类 · 说明」，没有说明时只显示分类
  private navSubtitle(x: NavLinkItem): string {
    return x.desc;
  }

  private navCats(): string[] {
    const cats: string[] = [];
    WorkStore.get().data.navLinks.forEach((x: NavLinkItem) => {
      if (cats.indexOf(x.cat) < 0) {
        cats.push(x.cat);
      }
    });
    return cats;
  }

  private tplTags(): string[] {
    const tags: string[] = [];
    WorkStore.get().data.templates.forEach((x: LibTemplateItem) => {
      if (tags.indexOf(x.tag) < 0) {
        tags.push(x.tag);
      }
    });
    return tags;
  }

  private navFiltered(): NavLinkItem[] {
    const kw: string = this.navKeyword.trim();
    return WorkStore.get().data.navLinks.filter((x: NavLinkItem): boolean => {
      const catOk: boolean = this.navCat.length === 0 || x.cat === this.navCat;
      const kwOk: boolean = kw.length === 0 || x.name.includes(kw) || x.desc.includes(kw);
      return catOk && kwOk;
    });
  }

  private tplFiltered(): LibTemplateItem[] {
    const kw: string = this.tplKeyword.trim();
    return WorkStore.get().data.templates.filter((x: LibTemplateItem): boolean => {
      const tagOk: boolean = this.tplTag.length === 0 || x.tag === this.tplTag;
      const kwOk: boolean = kw.length === 0 || x.title.includes(kw) || x.body.includes(kw);
      return tagOk && kwOk;
    });
  }

  private chipBg(selected: boolean): ResourceColor {
    if (selected) {
      return $r('app.color.brand_soft');
    }
    return $r('app.color.card_bg_soft');
  }

  private chipText(selected: boolean): ResourceColor {
    if (selected) {
      return $r('app.color.brand');
    }
    return $r('app.color.text_primary');
  }

  private segmentBg(index: number): ResourceColor {
    if (this.section === index) {
      return $r('app.color.brand');
    }
    return $r('app.color.card_bg');
  }

  private segmentText(index: number): ResourceColor {
    if (this.section === index) {
      return $r('app.color.card_bg');
    }
    return $r('app.color.text_primary');
  }

  private copyBody(item: LibTemplateItem): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, item.body);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      showToast(this.getUIContext(), '全文已复制');
    }).catch((err: Error) => {
      showToast(this.getUIContext(), '复制失败，请重试');
    });
  }

  @Builder
  chipsRow(values: string[], selected: string, onSelect: (v: string) => void) {
    Scroll() {
      Row({ space: 8 }) {
        Button('全部')
          .type(ButtonType.Normal)
          .height(36)
          .borderRadius(10)
          .fontSize(13)
          .padding({ left: 12, right: 12 })
          .backgroundColor(this.chipBg(selected.length === 0))
          .fontColor(this.chipText(selected.length === 0))
          .onClick(() => {
            onSelect('');
          })
        ForEach(values, (v: string) => {
          Button(v)
            .type(ButtonType.Normal)
            .height(36)
            .borderRadius(10)
            .fontSize(13)
            .padding({ left: 12, right: 12 })
            .backgroundColor(this.chipBg(selected === v))
            .fontColor(this.chipText(selected === v))
            .onClick(() => {
              onSelect(v);
            })
        }, (v: string) => v)
      }
      .padding({ left: 20, right: 20 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(36)
  }

  @Builder
  segTab(label: string, idx: number) {
    Text(label)
      .fontSize(15)
      .fontWeight(this.section === idx ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.section === idx ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      .padding({ bottom: 9 })
      .border({
        width: { bottom: 3 },
        color: this.section === idx ? $r('app.color.brand') : Color.Transparent
      })
      .margin({ right: 24 })
      .onClick(() => {
        this.section = idx;
      })
  }

  build() {
    Column() {
      PageHeader({ title: '内容库', subtitle: '校内系统、常用文本与 AI 助理入口' })
      Row() {
        this.segTab('校务导航', 0)
        this.segTab('常用模板', 1)
        this.segTab('AI 助理', 2)
        Blank()
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 4 })
      .border({ width: { bottom: 1 }, color: $r('app.color.line') })

      if (this.section === 0) {
        Search({ value: this.navKeyword, placeholder: '搜索名称或说明' })
          .height(38)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ left: 22, right: 22, top: 12 })
          .onChange((value: string) => {
            this.navKeyword = value;
          })
        Column() {
          this.chipsRow(this.navCats(), this.navCat, (v: string) => {
            this.navCat = v;
          })
        }
        .margin({ top: 10 })
        List({ space: 0 }) {
          ForEach(this.navFiltered(), (x: NavLinkItem) => {
            ListItem() {
              Row() {
                Column() {
                  Text(x.name)
                    .fontSize(17)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                    .width('100%')
                  if (this.navSubtitle(x).length > 0) {
                    Text(this.navSubtitle(x))
                      .fontSize(13)
                      .fontColor($r('app.color.text_secondary'))
                      .margin({ top: 3 })
                      .width('100%')
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text('›')
                  .fontSize(20)
                  .fontColor($r('app.color.text_tertiary'))
                  .margin({ left: 12 })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .padding({ top: 12, bottom: 12 })
              .border({ width: { bottom: 1 }, color: $r('app.color.line') })
              .onClick(() => {
                openExternalLink(this.getUIContext(), x.url);
              })
            }
          }, (x: NavLinkItem) => x.id)
        }
        .layoutWeight(1)
        .padding({ left: 20, right: 20, top: 4, bottom: 16 })
        .scrollBar(BarState.Off)
      }

      if (this.section === 1) {
        Search({ value: this.tplKeyword, placeholder: '搜索标题或内容' })
          .height(38)
          .backgroundColor($r('app.color.card_bg_soft'))
          .borderRadius(10)
          .margin({ left: 22, right: 22, top: 12 })
          .onChange((value: string) => {
            this.tplKeyword = value;
          })
        Column() {
          this.chipsRow(this.tplTags(), this.tplTag, (v: string) => {
            this.tplTag = v;
          })
        }
        .margin({ top: 10 })
        List({ space: 8 }) {
          ForEach(this.tplFiltered(), (t: LibTemplateItem) => {
            ListItem() {
              Column() {
                Row() {
                  Text(t.title)
                    .fontSize(17)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                  Blank()
                  Text(t.tag)
                    .fontSize(13)
                    .fontColor($r('app.color.brand'))
                    .backgroundColor($r('app.color.brand_soft'))
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .borderRadius(10)
                }
                .width('100%')
                if (this.expandedTplId === t.id) {
                  Text(t.body)
                    .fontSize(14)
                    .fontColor($r('app.color.text_primary'))
                    .lineHeight(22)
                    .margin({ top: 10 })
                    .width('100%')
                  Button('复制全文')
                    .height(32)
                    .fontSize(13)
                    .backgroundColor($r('app.color.brand'))
                    .margin({ top: 10 })
                    .onClick(() => {
                      this.copyBody(t);
                    })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .padding(14)
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius(10)
              .onClick(() => {
                if (this.expandedTplId === t.id) {
                  this.expandedTplId = '';
                } else {
                  this.expandedTplId = t.id;
                }
              })
            }
          }, (t: LibTemplateItem) => t.id)
        }
        .layoutWeight(1)
        .padding({ left: 20, right: 20, top: 4, bottom: 16 })
        .scrollBar(BarState.Off)
      }

      if (this.section === 2) {
        List({ space: 12 }) {
          ListItem() {
            Text('机器人在企业微信里，鸿蒙上外部链接无法一键直达。两条可靠路径：用企业微信「扫一扫」扫下方二维码；或复制链接，粘到企业微信任意聊天里点开。')
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .lineHeight(20)
              .width('100%')
          }
          ForEach(BOT_ENTRIES, (bot: BotEntry) => {
            ListItem() {
              Column() {
                Text(bot.title)
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                Text(bot.tag)
                  .fontSize(13)
                  .fontColor($r('app.color.brand'))
                  .margin({ top: 4 })
                  .width('100%')
                Image(bot.qr)
                  .width(160)
                  .height(160)
                  .objectFit(ImageFit.Contain)
                  .margin({ top: 12 })
                Text('打开企业微信「扫一扫」扫码直接用')
                  .fontSize(12)
                  .fontColor($r('app.color.text_tertiary'))
                  .margin({ top: 6 })
                Column() {
                  ForEach(bot.points, (p: string) => {
                    Text('· ' + p)
                      .fontSize(13)
                      .fontColor($r('app.color.text_secondary'))
                      .lineHeight(20)
                      .width('100%')
                  }, (p: string) => p)
                }
                .alignItems(HorizontalAlign.Start)
                .margin({ top: 10 })
                .width('100%')
                Button('复制链接')
                  .height(36)
                  .fontSize(14)
                  .backgroundColor($r('app.color.brand'))
                  .margin({ top: 12 })
                  .onClick(() => {
                    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, bot.url);
                    pasteboard.getSystemPasteboard().setData(data).then(() => {
                      showToast(this.getUIContext(), '已复制，到企业微信粘进任意聊天点开');
                    }).catch(() => {
                      showToast(this.getUIContext(), '复制失败，请重试');
                    });
                  })
              }
              .alignItems(HorizontalAlign.Start)
              .padding(16)
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius(10)
            }
          }, (bot: BotEntry) => bot.key)
        }
        .layoutWeight(1)
        .padding({ left: 20, right: 20, top: 10, bottom: 16 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
