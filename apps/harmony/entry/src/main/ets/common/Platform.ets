// 跨平台能力适配层（ArkUI-X）：
// 鸿蒙上走系统 API；安卓/iOS 上退回原生桥接（宿主工程里的 WorkstationBridge）。
// 未标记 @crossplatform 的系统 API 用「动态 import + ESObject」调用：
// 编译期不做跨平台拦截，运行时模块缺失会自动落到桥接分支。
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0x0001;
const BRIDGE_NAME: string = 'WorkstationBridge';
// 拼接出模块名，避免鸿蒙端编译期静态解析 '@arkui-x.bridge'（鸿蒙 SDK 里没有这个模块）
const BRIDGE_MODULE: string = '@arkui-x.' + 'bridge';

let bridgeMod: ESObject | undefined = undefined;
let bridgeLoaded: boolean = false;

// 取 ArkUI-X 桥接模块；鸿蒙原生端没有这个模块，返回 undefined
async function loadBridge(): Promise<ESObject | undefined> {
  if (bridgeLoaded) {
    return bridgeMod;
  }
  bridgeLoaded = true;
  try {
    bridgeMod = await import(BRIDGE_MODULE);
  } catch (e) {
    bridgeMod = undefined;
  }
  return bridgeMod;
}

// 调用原生桥接方法（单键值参数）；桥接不可用或调用失败返回 false
export async function bridgeCall(method: string, key: string, value: string): Promise<boolean> {
  try {
    const mod: ESObject = await loadBridge();
    if (!mod) {
      return false;
    }
    const params: Record<string, string> = {};
    params[key] = value;
    const b: ESObject = mod.default.createBridge(BRIDGE_NAME);
    await b.callMethod(method, params);
    return true;
  } catch (e) {
    hilog.info(LOG_DOMAIN, 'Platform', '桥接 %{public}s 失败：%{public}s', method, JSON.stringify(e));
    return false;
  }
}

// 复制文本到剪贴板：鸿蒙走系统粘贴板，安卓/iOS 走原生桥接
export async function copyText(text: string): Promise<boolean> {
  try {
    const ns: ESObject = await import('@ohos.pasteboard');
    const pb: ESObject = ns.default ? ns.default : ns;
    const data: ESObject = pb.createData(pb.MIMETYPE_TEXT_PLAIN, text);
    await pb.getSystemPasteboard().setData(data);
    return true;
  } catch (e) {
    hilog.info(LOG_DOMAIN, 'Platform', '系统粘贴板不可用：%{public}s', JSON.stringify(e));
  }
  return bridgeCall('copyText', 'text', text);
}