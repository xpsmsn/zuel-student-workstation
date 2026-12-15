// 页面上共用的小部件和提示方法

import { UIContext } from '@kit.ArkUI';
import { common, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { bridgeCall } from './Platform';

const LOG_DOMAIN: number = 0x0001;

// 在屏幕下方显示一句提示
export function showToast(ui: UIContext, message: string): void {
  ui.getPromptAction().showToast({ message: message, duration: 2200 });
}

// 用其他应用打开一个链接（如校内系统、企业微信）
export async function openExternalLink(ui: UIContext, url: string): Promise<void> {
  const host: common.Context | undefined = ui.getHostContext();
  if (!host) {
    showToast(ui, '暂时无法打开链接');
    return;
  }
  // openLink 未标记跨平台，用 ESObject 动态调用；安卓/iOS 上会落到桥接分支
  const context: ESObject = host as ESObject;
  try {
    await context.openLink(url);
    return;
  } catch (err) {
    hilog.info(LOG_DOMAIN, 'OpenLink', '打开链接未成功：%{public}s', JSON.stringify(err));
  }
  const ok: boolean = await bridgeCall('openUrl', 'url', url);
  if (!ok) {
    showToast(ui, '未能打开，请确认已安装对应的应用');
  }
}

// 打开系统拨号界面，号码已经填好，由用户在拨号盘上按拨打键确认
export async function dialNumber(ui: UIContext, phone: string): Promise<void> {
  const host: common.Context | undefined = ui.getHostContext();
  const number: string = phone.trim();
  if (!host || number.length === 0) {
    showToast(ui, '没有可拨打的号码');
    return;
  }
  // 系统里的「电话」应用声明的是 viewData + tel 协议，用这个才跳得过去
  const want: Want = {
    action: 'ohos.want.action.viewData',
    uri: 'tel:' + number
  };
  // startAbility 未标记跨平台，用 ESObject 动态调用；安卓/iOS 上会落到桥接分支
  const context: ESObject = host as ESObject;
  try {
    await context.startAbility(want);
    return;
  } catch (err) {
    hilog.info(LOG_DOMAIN, 'Dial', '打开拨号未成功：%{public}s', JSON.stringify(err));
  }
  const ok: boolean = await bridgeCall('dial', 'number', number);
  if (!ok) {
    showToast(ui, '未能打开拨号界面');
  }
}

// 把号码里的空格、横线去掉，只留数字和加号
export function cleanPhone(phone: string): string {
  let out: string = '';
  for (let i = 0; i < phone.length; i++) {
    const c: string = phone.charAt(i);
    if ((c >= '0' && c <= '9') || (c === '+')) {
      out += c;
    }
  }
  return out;
}
