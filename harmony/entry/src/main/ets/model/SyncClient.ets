// 与电脑版的局域网同步：手机扫电脑上显示的二维码，取回数据文件。
//
// 电脑版在本机起一个只在本轮有效的 HTTP 服务，地址形如
//   http://192.168.1.8:51234/s/9f3a2c.../
// 其中 /s/<口令>/ 是前缀，后面接 summary（概览）与 data（整份数据）。
// 二维码里编的就是这个地址，口令随每次启动变化，过期即失效。
//
// 这里只做两件事：取概览、取数据。回传不做——手机的数据不全（待办、模板、
// 评优都在电脑上），回写会把电脑端独有的内容冲掉。

import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';

// 电脑端 /summary 返回的概览
export interface SyncSummary {
  ok: boolean;
  students: number;
  batches: number;
  todos: number;
  size: number;
  modified: number;
}

export interface SyncResult {
  ok: boolean;
  message: string;
  summary: SyncSummary;
  // 取回的整份数据原文，交给 DesktopBridge 解析
  raw: string;
}

function emptySummary(): SyncSummary {
  return { ok: false, students: 0, batches: 0, todos: 0, size: 0, modified: 0 };
}

// 地址规范化：允许扫到的是 http://ip:port/s/令牌 或 http://ip:port/s/令牌/
export function normalizeUrl(input: string): string {
  let url: string = input.trim();
  if (url.length === 0) {
    return '';
  }
  const lower: string = url.toLowerCase();
  if (lower.indexOf('http://') !== 0 && lower.indexOf('https://') !== 0) {
    return '';
  }
  while (url.endsWith('/')) {
    url = url.substring(0, url.length - 1);
  }
  return url;
}

function getText(url: string): Promise<string> {
  return new Promise<string>((resolve: (v: string) => void, reject: (e: Error) => void) => {
    const req = http.createHttp();
    req.request(url, {
      method: http.RequestMethod.GET,
      connectTimeout: 6000,
      readTimeout: 15000,
      expectDataType: http.HttpDataType.STRING
    }, (err: BusinessError, res: http.HttpResponse) => {
      req.destroy();
      if (err) {
        reject(new Error('连不上电脑，确认在同一 WiFi、且电脑上的同步还开着'));
        return;
      }
      const code: number = res.responseCode;
      const body: string = typeof res.result === 'string' ? res.result : '';
      if (code === 403) {
        reject(new Error('口令不对或已过期，在电脑上重新打开同步再扫'));
        return;
      }
      if (code !== 200) {
        reject(new Error('电脑返回了 ' + code + '，稍后再试'));
        return;
      }
      resolve(body);
    });
  });
}

export async function fetchSummary(base: string): Promise<SyncSummary> {
  const text: string = await getText(base + '/summary');
  const obj: Record<string, Object> = JSON.parse(text) as Record<string, Object>;
  const s: SyncSummary = emptySummary();
  s.ok = true;
  s.students = Number(obj.students === undefined ? 0 : obj.students);
  s.batches = Number(obj.batches === undefined ? 0 : obj.batches);
  s.todos = Number(obj.todos === undefined ? 0 : obj.todos);
  s.size = Number(obj.size === undefined ? 0 : obj.size);
  s.modified = Number(obj.modified === undefined ? 0 : obj.modified);
  return s;
}

export async function fetchData(base: string): Promise<string> {
  return await getText(base + '/data');
}

// 一次性取回：先概览确认是这一份，再拉整份
export async function syncFrom(base: string): Promise<SyncResult> {
  const out: SyncResult = { ok: false, message: '', summary: emptySummary(), raw: '' };
  try {
    out.summary = await fetchSummary(base);
    out.raw = await fetchData(base);
    out.ok = true;
    out.message = 'ok';
  } catch (e) {
    const err = e as Error;
    out.message = err.message !== undefined && err.message.length > 0 ? err.message : '同步失败，请重试';
  }
  return out;
}

// 文件大小显示
export function sizeText(bytes: number): string {
  if (bytes <= 0) {
    return '';
  }
  if (bytes < 1024) {
    return bytes + ' B';
  }
  if (bytes < 1024 * 1024) {
    return (bytes / 1024).toFixed(0) + ' KB';
  }
  return (bytes / 1024 / 1024).toFixed(1) + ' MB';
}
