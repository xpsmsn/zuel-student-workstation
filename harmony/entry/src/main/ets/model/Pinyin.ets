// 汉字转拼音。用于「按姓名排序」，让姓名按拼音排列，而不是按系统默认的排序规则。
// 对照表放在 resources/rawfile/pinyin.txt，一行一个字：字<Tab>拼音（不带声调）。
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0x0001;

export class Pinyin {
  private static table: Map<string, string> = new Map<string, string>();
  private static loaded: boolean = false;

  // 应用启动后调用一次
  static load(context: common.Context): void {
    if (Pinyin.loaded) {
      return;
    }
    try {
      // getRawFileContentSync 返回二进制内容，先转成字节数组再按 UTF-8 解码
      const bytes: Uint8Array = new Uint8Array(context.resourceManager.getRawFileContentSync('pinyin.txt'));
      const text: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
      const lines: string[] = text.split('\n');
      for (let i = 0; i < lines.length; i++) {
        const line: string = lines[i];
        const tab: number = line.indexOf('\t');
        if (tab > 0) {
          Pinyin.table.set(line.substring(0, tab), line.substring(tab + 1).trim());
        }
      }
      Pinyin.loaded = true;
    } catch (err) {
      hilog.error(LOG_DOMAIN, 'Pinyin', '读取拼音对照表失败：%{public}s', JSON.stringify(err));
    }
  }

  static ready(): boolean {
    return Pinyin.loaded;
  }

  // 一段文字的拼音（逐字拼接，取不到拼音的字原样保留）
  static key(text: string): string {
    let out: string = '';
    for (let i = 0; i < text.length; i++) {
      const ch: string = text.charAt(i);
      const py: string | undefined = Pinyin.table.get(ch);
      out += py === undefined ? ch : py;
    }
    return out.toLowerCase();
  }
}
