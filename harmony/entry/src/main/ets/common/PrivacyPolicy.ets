// 隐私政策全文：内置在应用里，从「我的 → 其他 → 隐私政策」打开。
// 审核要求不自建首启弹窗（平台已托管隐私声明），所以只留这个可随时查阅的入口。
// 上架时开发者中心填的外部链接应与这里的表述一致。
import { SheetShell } from './Widgets';

interface PolicySection {
  title: string;
  body: string;
}

const SECTIONS: PolicySection[] = [
  {
    title: '一、总则',
    body: '本应用「鹿晓南辅导员工作台」是一款面向高校辅导员的本地学生管理工具。本政策说明应用在使用过程中如何处理涉及的数据。'
  },
  {
    title: '二、我们收集什么',
    body: '不收集。应用不注册账号、不采集设备标识符、不记录使用行为、不向任何服务器上传个人信息，也不集成第三方统计、广告或推送服务。'
  },
  {
    title: '三、你导入的数据',
    body: '你导入的学生名单、成绩、联系方式、宿舍信息、待办与备注，全部保存在这台设备的应用私有目录中。这些数据的处置权属于你，开发者无法访问。'
  },
  {
    title: '四、与电脑同步',
    body: '使用「扫码从电脑同步」时，手机与你自己电脑上的配套程序在同一无线局域网内建立临时连接，传输你已保存在电脑上的数据。数据只在你自己的两台设备之间流动，不经过开发者或任何第三方服务器，同步结束连接即断开。'
  },
  {
    title: '五、系统权限',
    body: '网络权限：仅用于上述局域网同步，以及打开内容库中的校内系统链接。扫码功能调用系统扫码界面，相机权限由系统持有，应用不直接申请相机权限。'
  },
  {
    title: '六、保存与删除',
    body: '数据保存在本机，直到你主动删除。你可以在「我的」中把全部数据导出为备份文件，或一键清空学生数据；卸载应用会删除应用内的全部数据。'
  },
  {
    title: '七、未成年人',
    body: '本应用面向成年使用者，不面向未成年人提供服务。应用中涉及的学生信息由使用者依法依规收集与使用，使用者应遵守相关法律法规与学校管理规定。'
  },
  {
    title: '八、政策更新',
    body: '本政策如有更新，会在新版本应用的同一页面公布。更新后继续使用应用，即表示接受更新后的政策。'
  }
];

@ComponentV2
export struct PrivacyPolicySheet {
  @Require @Param show: boolean;
  @Param onClose: () => void = (): void => {
  };

  build() {
    SheetShell({
      show: this.show,
      fillHeight: true,
      onDragClose: this.onClose
    }) {
      Column() {
        Row() {
          Text('隐私政策')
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
              this.onClose();
            })
        }
        .width('100%')

        Text('更新日期：2026 年 12 月')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .margin({ top: 6 })

        Scroll() {
          Column() {
            ForEach(SECTIONS, (s: PolicySection) => {
              Text(s.title)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
                .margin({ top: 18 })
              Text(s.body)
                .fontSize(14)
                .lineHeight(23)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
                .margin({ top: 7 })
            }, (s: PolicySection) => s.title)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding({ bottom: 12 })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .margin({ top: 10 })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 20, right: 20 })
    }
  }
}
