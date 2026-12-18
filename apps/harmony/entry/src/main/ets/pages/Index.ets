// 应用主页面：底部五个页签
// 页签栏为自绘：图标 + 文字，选中态用品牌深青，未选中用中性灰。
// 五个页签的构建函数都不带参数，直接读 this.currentIndex，切换时才会重绘。
import { StudentsTab } from './tabs/StudentsTab';
import { ScheduleTab } from './tabs/ScheduleTab';
import { DormTab } from './tabs/DormTab';
import { LibraryTab } from './tabs/LibraryTab';
import { MineTab } from './tabs/MineTab';
import { NavBus } from '../model/NavBus';
import { BackGate } from '../model/BackGate';
import { common } from '@kit.AbilityKit';
import { PrivacyPolicySheet } from '../common/PrivacyPolicy';

@Entry
@ComponentV2
struct Index {
  @Local currentIndex: number = 0;
  // 跨页跳转：把「要看哪个学生」「要看哪间房」传给对应页签
  @Local navSeq: number = 0;
  @Local navSid: string = '';
  @Local navRoom: string = '';
  // 有弹层时禁止左右横滑切页签，避免在弹层上滑动误切
  @Local blocksSwipe: boolean = false;
  // 首启弹窗里点「查看全文」打开的隐私政策
  @Local showPolicy: boolean = false;
  @Local policySeq: number = 0;

  aboutToAppear(): void {
    BackGate.get().addListener((): void => {
      this.blocksSwipe = BackGate.get().hasOpen();
    });

    NavBus.get().addListener((): void => {
      const bus: NavBus = NavBus.get();
      this.navSeq = bus.seq;
      this.navSid = bus.sid;
      this.navRoom = bus.room;
      if (bus.policySeq !== this.policySeq) {
        this.policySeq = bus.policySeq;
        this.showPolicy = true;
        return;
      }
      if (bus.sid.length > 0) {
        this.currentIndex = 0;
      } else if (bus.room.length > 0) {
        this.currentIndex = 2;
      }
    });

  }

  // 系统返回键：先关弹层，没有弹层才走系统默认（退出应用前最后确认由系统处理）
  onBackPress(): boolean {
    // 隐私政策全文是弹层，返回键先收它
    if (this.showPolicy) {
      this.showPolicy = false;
      return true;
    }
    return BackGate.get().pop();
  }

  @Builder
  tabStudents() {
    Column() {
      Image(this.currentIndex === 0 ? $r('app.media.tab_students_on') : $r('app.media.tab_students_off'))
        .width(24)
        .height(24)
        .objectFit(ImageFit.Contain)
      Text('学生')
        .fontSize(11)
        .fontColor(this.currentIndex === 0 ? $r('app.color.brand') : $r('app.color.text_tertiary'))
        .fontWeight(this.currentIndex === 0 ? FontWeight.Medium : FontWeight.Normal)
        .margin({ top: 3 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.currentIndex = 0;
    })
  }

  @Builder
  tabSchedule() {
    Column() {
      Image(this.currentIndex === 1 ? $r('app.media.tab_schedule_on') : $r('app.media.tab_schedule_off'))
        .width(24)
        .height(24)
        .objectFit(ImageFit.Contain)
      Text('日程')
        .fontSize(11)
        .fontColor(this.currentIndex === 1 ? $r('app.color.brand') : $r('app.color.text_tertiary'))
        .fontWeight(this.currentIndex === 1 ? FontWeight.Medium : FontWeight.Normal)
        .margin({ top: 3 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.currentIndex = 1;
    })
  }

  @Builder
  tabDorm() {
    Column() {
      Image(this.currentIndex === 2 ? $r('app.media.tab_dorm_on') : $r('app.media.tab_dorm_off'))
        .width(24)
        .height(24)
        .objectFit(ImageFit.Contain)
      Text('宿舍')
        .fontSize(11)
        .fontColor(this.currentIndex === 2 ? $r('app.color.brand') : $r('app.color.text_tertiary'))
        .fontWeight(this.currentIndex === 2 ? FontWeight.Medium : FontWeight.Normal)
        .margin({ top: 3 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.currentIndex = 2;
    })
  }

  @Builder
  tabLibrary() {
    Column() {
      Image(this.currentIndex === 3 ? $r('app.media.tab_library_on') : $r('app.media.tab_library_off'))
        .width(24)
        .height(24)
        .objectFit(ImageFit.Contain)
      Text('内容库')
        .fontSize(11)
        .fontColor(this.currentIndex === 3 ? $r('app.color.brand') : $r('app.color.text_tertiary'))
        .fontWeight(this.currentIndex === 3 ? FontWeight.Medium : FontWeight.Normal)
        .margin({ top: 3 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.currentIndex = 3;
    })
  }

  @Builder
  tabMine() {
    Column() {
      Image(this.currentIndex === 4 ? $r('app.media.tab_me_on') : $r('app.media.tab_me_off'))
        .width(24)
        .height(24)
        .objectFit(ImageFit.Contain)
      Text('我的')
        .fontSize(11)
        .fontColor(this.currentIndex === 4 ? $r('app.color.brand') : $r('app.color.text_tertiary'))
        .fontWeight(this.currentIndex === 4 ? FontWeight.Medium : FontWeight.Normal)
        .margin({ top: 3 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.currentIndex = 4;
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
      Tabs({ barPosition: BarPosition.End, index: this.currentIndex }) {
        TabContent() {
          StudentsTab({
            openSid: this.navSid,
            openSeq: this.navSeq,
            onGoImport: (): void => {
              this.currentIndex = 4;
            }
          })
        }
        .tabBar(this.tabStudents)

        TabContent() {
          ScheduleTab()
        }
        .tabBar(this.tabSchedule)

        TabContent() {
          DormTab({ openRoom: this.navRoom, openSeq: this.navSeq })
        }
        .tabBar(this.tabDorm)

        TabContent() {
          LibraryTab()
        }
        .tabBar(this.tabLibrary)

        TabContent() {
          MineTab()
        }
        .tabBar(this.tabMine)
      }
      // 允许左右滑动切换：由 Tabs 自己做方向判定，纵向拖动归内容滚动，
      // 内层横向滚动（内容库分类条）优先响应，不会翻页。
      .scrollable(!this.blocksSwipe)
      .animationDuration(220)
      // 有弹层时导航高度归零：弹层才能铺到屏幕最底部，不再被导航白条压住
      .barHeight(this.blocksSwipe ? 0 : 60)
      .barBackgroundColor($r('app.color.card_bg'))
      .divider(null)
      .onChange((index: number) => {
        this.currentIndex = index;
      })
    }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.page_bg'))
      PrivacyPolicySheet({
        show: this.showPolicy,
        onClose: (): void => {
          this.showPolicy = false;
        }
      })
    }
    .width('100%')
    .height('100%')
  }
}
