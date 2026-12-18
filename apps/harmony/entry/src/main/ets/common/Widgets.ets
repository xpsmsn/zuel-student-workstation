import { curves } from '@kit.ArkUI';

// 页面顶部的标题与说明
// 视觉约定：标题 26 号粗体，说明 13 号次级灰。页头不放 IP 形象，
// IP 只出现在启动页、空状态与关于页（见审查报告 A3）。
@ComponentV2
export struct PageHeader {
  @Require @Param title: string;
  @Param subtitle: string = '';

  build() {
    Row() {
      Column() {
        Text(this.title)
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 5 })
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(18)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

    }
    .alignItems(VerticalAlign.Center)
    .padding({ left: 22, right: 22, top: 14, bottom: 10 })
    .width('100%')
  }
}

// 还没有内容时显示的说明
@ComponentV2
export struct EmptyHint {
  @Require @Param title: string;
  @Param desc: string = '';
  @Param buttonLabel: string = '';
  @Param mascot: boolean = true;
  @Event onAction: () => void = (): void => {
  };

  build() {
    Column() {
      if (this.mascot) {
        Stack() {
          Image($r('app.media.ip_head'))
            .width(88)
            .height(88)
            .objectFit(ImageFit.Contain)
        }
        .width(96)
        .height(96)
        .borderRadius(32)
        .backgroundColor($r('app.color.brand_soft'))
        .margin({ bottom: 16 })
      }
      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      if (this.desc.length > 0) {
        Text(this.desc)
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .margin({ top: 8 })
          .textAlign(TextAlign.Center)
          .lineHeight(22)
      }
      if (this.buttonLabel.length > 0) {
        Button(this.buttonLabel)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .height(44)
          .padding({ left: 28, right: 28 })
          .backgroundColor($r('app.color.brand'))
          .fontColor($r('app.color.card_bg'))
          .margin({ top: 20 })
          .onClick(() => {
            this.onAction();
          })
      }
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 36, bottom: 36 })
    .backgroundColor(Color.Transparent)
    .alignItems(HorizontalAlign.Center)
  }
}

// 底部弹层的出入场动效：遮罩淡入淡出，面板从屏幕底部滑入、关时滑出。
// 统一放在这里，所有弹层用同一套时长与曲线，保证各页手感一致。
export const SHEET_SCRIM_T: TransitionEffect =
  TransitionEffect.OPACITY.animation({ duration: 200, curve: Curve.EaseOut });
export const SHEET_PANEL_T: TransitionEffect = TransitionEffect.asymmetric(
  TransitionEffect.translate({ y: 800 }).animation({ duration: 260, curve: Curve.Friction }),
  TransitionEffect.translate({ y: 800 }).animation({ duration: 220, curve: Curve.EaseIn })
);

// 统一弹层壳：遮罩 + 圆角面板 + 把手 + 跟手下滑关闭。
// 各页弹层只写面板里的内容，开合状态仍在页面手里；把手拖过 130 点就关，
// 不足则弹回。用了它的弹层不用再写遮罩、圆角、入场动效和拖拽手势。
@ComponentV2
export struct SheetShell {
  @Require @Param show: boolean;
  // 面板需要固定高（内含滚动的长表单）时置 true，面板占屏幕 78%
  @Param fillHeight: boolean = false;
  // 往下滑关、点遮罩关都走这里，页面在回调里关自己的弹层状态
  @Param onDragClose: () => void = (): void => {};
  @Require @BuilderParam content: () => void;
  @Local sheetY: number = 0;
  @Local noExitT: boolean = false;

  @Monitor('show')
  onShowChange(): void {
    if (this.show) {
      this.noExitT = false;
      this.sheetY = 0;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.show) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.scrim'))
          .onClick(() => {
            this.onDragClose();
          })
          .transition(SHEET_SCRIM_T)
        Column() {
          // 拖拽把手：往下拖关闭，跟手
          Row() {
            Row()
              .width(36)
              .height(4)
              .borderRadius(2)
              .backgroundColor($r('app.color.hairline'))
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ top: 12, bottom: 4 })
          .gesture(
            PanGesture({ fingers: 1, direction: PanDirection.Vertical })
              .onActionUpdate((e: GestureEvent) => {
                if (e.offsetY > 0) {
                  this.sheetY = e.offsetY;
                }
              })
              .onActionEnd((e: GestureEvent) => {
                if (e.offsetY > 130) {
                  this.noExitT = true;
                  this.sheetY = 0;
                  this.onDragClose();
                } else {
                  this.getUIContext().animateTo({ curve: curves.springMotion(0.38, 0.75) }, (): void => {
                    this.sheetY = 0;
                  });
                }
              })
          )
          this.content()
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .height(this.fillHeight ? '78%' : 'auto')
        .padding({ bottom: 24 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius({ topLeft: 20, topRight: 20 })
        .translate({ y: this.sheetY })
        .transition(this.noExitT ? TransitionEffect.IDENTITY : SHEET_PANEL_T)
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(this.show ? HitTestMode.Default : HitTestMode.None)
  }
}
