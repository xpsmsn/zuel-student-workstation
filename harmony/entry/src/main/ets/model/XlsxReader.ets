// 读取 Excel 表格文件（.xlsx）。只读取第一张工作表。
// xlsx 是一个压缩包，这里先用系统功能解压，再自己读取其中的文本内容，不依赖第三方库。

import { zlib } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { SheetTable } from './Types';
import { normalizeHeader } from './StudentUtil';

// 把表格内部文本中的特殊写法还原成普通文字，例如「&#22995;」还原成「姓」
function decodeEntities(src: string): string {
  if (src.indexOf('&') < 0) {
    return src;
  }
  return src.replace(/&#x([0-9a-fA-F]+);|&#(\d+);|&lt;|&gt;|&quot;|&apos;|&amp;/g,
    (whole: string, hex: string, dec: string): string => {
      if (hex) {
        return String.fromCharCode(Number.parseInt(hex, 16));
      }
      if (dec) {
        return String.fromCharCode(Number.parseInt(dec, 10));
      }
      if (whole === '&lt;') {
        return '<';
      }
      if (whole === '&gt;') {
        return '>';
      }
      if (whole === '&quot;') {
        return '"';
      }
      if (whole === '&apos;') {
        return '\'';
      }
      return '&';
    });
}

// 从一段「<标签 属性="值" …>」里取出某个属性的值
function attrValue(tagText: string, attrName: string): string {
  const key: string = attrName + '="';
  let i: number = tagText.indexOf(key);
  if (i < 0) {
    const key2: string = attrName + '=\'';
    i = tagText.indexOf(key2);
    if (i < 0) {
      return '';
    }
    const start2: number = i + key2.length;
    const end2: number = tagText.indexOf('\'', start2);
    return end2 > start2 ? tagText.substring(start2, end2) : '';
  }
  const start: number = i + key.length;
  const end: number = tagText.indexOf('"', start);
  return end > start ? tagText.substring(start, end) : '';
}

// 取出一段内容里所有 <t>…</t> 中的文字并拼接（一段文字可能被拆成多个 <t>）
function richText(src: string): string {
  let out: string = '';
  let from: number = 0;
  while (true) {
    const open: number = src.indexOf('<t', from);
    if (open < 0) {
      break;
    }
    const openEnd: number = src.indexOf('>', open);
    const close: number = src.indexOf('</t>', open);
    if (openEnd < 0 || close < 0 || close < openEnd) {
      break;
    }
    // 「<t>」或「<t 属性>」才算文字标签，避免误认其他以 t 开头的标签
    const ch: string = src.charAt(open + 2);
    if (ch === '>' || ch === ' ') {
      out += decodeEntities(src.substring(openEnd + 1, close));
    }
    from = close + 4;
  }
  return out;
}

export class XlsxReader {
  // path 是表格文件的完整路径；workDir 是可以存放临时文件的目录
  static read(path: string, workDir: string): Promise<SheetTable> {
    const stamp: number = Date.now();
    const zipPath: string = workDir + '/' + stamp + '_roster_src.xlsx';
    const outDir: string = workDir + '/' + stamp + '_roster_unzip';
    // 读取文件可能失败（文件不存在、无权读取等），这里统一转成「失败」的结果交给调用方提示
    try {
      const src = fs.openSync(path, fs.OpenMode.READ_ONLY);
      try {
        fs.copyFileSync(src.fd, zipPath);
      } finally {
        fs.closeSync(src);
      }
    } catch (err) {
      return Promise.reject(new Error('无法读取这个文件，请重新选择'));
    }
    // 解压的目标目录必须事先存在
    try {
      fs.mkdirSync(outDir);
    } catch (err) {
      return Promise.reject(new Error('手机存储空间不足或无法写入，请清理后重试'));
    }
    return zlib.decompressFile(zipPath, outDir).then((): SheetTable => {
      try {
        const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
        const shared: string[] = XlsxReader.loadStrings(XlsxReader.readText(outDir + '/xl/sharedStrings.xml', decoder));
        return XlsxReader.loadSheet(XlsxReader.readText(outDir + '/xl/worksheets/sheet1.xml', decoder), shared);
      } finally {
        // 源表副本与解压目录都是一次性的，读完就删，不然每导一次就留在手机上占空间
        XlsxReader.cleanup(zipPath, outDir);
      }
    }).catch((err: Error): Promise<SheetTable> => {
      XlsxReader.cleanup(zipPath, outDir);
      return Promise.reject(new Error('这个文件可能不是 Excel 表格（.xlsx），请确认后重新选择'));
    });
  }

  // 删掉这次用的源表副本和解压目录。删不掉（已被系统清掉、正被占用）不影响读取结果。
  private static cleanup(zipPath: string, outDir: string): void {
    try {
      fs.unlinkSync(zipPath);
    } catch (err) {
      // 已经不在了，忽略
    }
    try {
      XlsxReader.removeDir(outDir);
    } catch (err) {
      // 同上
    }
  }

  private static removeDir(dir: string): void {
    const items: string[] = fs.listFileSync(dir);
    for (let i = 0; i < items.length; i++) {
      const p: string = dir + '/' + items[i];
      const st = fs.statSync(p);
      if (st.isDirectory()) {
        XlsxReader.removeDir(p);
      } else {
        fs.unlinkSync(p);
      }
    }
    fs.rmdirSync(dir);
  }

  // 把一个文本文件的全部内容读成文字；文件不存在时返回空字符串
  private static readText(path: string, decoder: util.TextDecoder): string {
    let file: fs.File;
    try {
      file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    } catch (err) {
      return '';
    }
    const stat: fs.Stat = fs.statSync(file.fd);
    const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
    fs.readSync(file.fd, buffer);
    fs.closeSync(file);
    return decoder.decodeToString(new Uint8Array(buffer));
  }

  // 共享字符串表：表格中的文字大多集中存在这里。每个条目在 <si> 里。
  private static loadStrings(src: string): string[] {
    const list: string[] = [];
    let from: number = 0;
    while (from < src.length) {
      const open: number = src.indexOf('<si', from);
      if (open < 0) {
        break;
      }
      const openEnd: number = src.indexOf('>', open);
      const close: number = src.indexOf('</si>', open);
      if (openEnd < 0 || close < 0) {
        break;
      }
      if (src.charAt(open + 3) === '>' || src.charAt(open + 3) === ' ') {
        list.push(richText(src.substring(openEnd + 1, close)));
        from = close + 5;
      } else {
        from = open + 3;
      }
    }
    return list;
  }

  private static loadSheet(src: string, shared: string[]): SheetTable {
    const bodyStart: number = src.indexOf('<sheetData');
    const bodyEnd: number = src.indexOf('</sheetData>');
    if (bodyStart < 0 || bodyEnd < 0) {
      throw new Error('表格里没有内容');
    }
    const body: string = src.substring(bodyStart, bodyEnd);
    const rows: string[][] = [];
    const rowNos: number[] = [];
    let from: number = 0;
    while (from < body.length) {
      const rowOpen: number = body.indexOf('<row', from);
      if (rowOpen < 0) {
        break;
      }
      const rowOpenEnd: number = body.indexOf('>', rowOpen);
      const rowClose: number = body.indexOf('</row>', rowOpen);
      if (rowOpenEnd < 0 || rowClose < 0) {
        break;
      }
      const rowNoText: string = attrValue(body.substring(rowOpen, rowOpenEnd), 'r');
      const rowNo: number = rowNoText.length > 0 ? Number.parseInt(rowNoText, 10) : rows.length + 1;
      const rowText: string = body.substring(rowOpenEnd + 1, rowClose);
      const cells: string[] = [];
      let cursor: number = 0;
      let nextCol: number = 0;
      while (cursor < rowText.length) {
        const cOpen: number = rowText.indexOf('<c', cursor);
        if (cOpen < 0) {
          break;
        }
        const ch: string = rowText.charAt(cOpen + 2);
        if (ch !== ' ' && ch !== '>') {
          cursor = cOpen + 2;
          continue;
        }
        const cOpenEnd: number = rowText.indexOf('>', cOpen);
        if (cOpenEnd < 0) {
          break;
        }
        const headText: string = rowText.substring(cOpen, cOpenEnd);
        let content: string = '';
        let cursorNext: number = cOpenEnd + 1;
        // 以「/>」结尾表示空单元格，没有内容
        if (!headText.endsWith('/')) {
          const cClose: number = rowText.indexOf('</c>', cOpenEnd);
          if (cClose < 0) {
            break;
          }
          content = rowText.substring(cOpenEnd + 1, cClose);
          cursorNext = cClose + 4;
        }
        // 列位置：有坐标（如「BC12」）时按坐标，没有时按出现的先后顺序
        const ref: string = attrValue(headText, 'r');
        let col: number = nextCol;
        if (ref.length > 0) {
          col = XlsxReader.columnIndex(ref);
        }
        nextCol = col + 1;
        const value: string = XlsxReader.cellValue(headText, content, shared);
        if (value.length > 0) {
          while (cells.length < col) {
            cells.push('');
          }
          if (cells.length === col) {
            cells.push(value);
          } else {
            cells[col] = value;
          }
        }
        cursor = cursorNext;
      }
      rows.push(cells);
      rowNos.push(rowNo);
      from = rowClose + 6;
    }
    if (rows.length === 0) {
      throw new Error('表格里没有内容');
    }
    const headerIndex: number = XlsxReader.findHeaderRow(rows);
    if (headerIndex < 0) {
      throw new Error('表格里没有内容');
    }
    const header: string[] = rows[headerIndex];
    const data: string[][] = [];
    const dataNos: number[] = [];
    for (let i = headerIndex + 1; i < rows.length; i++) {
      data.push(rows[i]);
      dataNos.push(rowNos[i]);
    }
    const table: SheetTable = { header: header, rows: data, rowNos: dataNos };
    return table;
  }

  // 找出表头所在行，规则与电脑版一致。学校导出的表前面常有一到三行大标题，
  // 所以在前 20 行里找：① 同时有「学号」和「姓名」的行；② 有「学号」的行；③ 都没有时用第 1 行。
  private static findHeaderRow(rows: string[][]): number {
    const limit: number = Math.min(20, rows.length);
    let onlyId: number = -1;
    for (let i = 0; i < limit; i++) {
      let hasId: boolean = false;
      let hasName: boolean = false;
      for (let c = 0; c < rows[i].length; c++) {
        const k: string = normalizeHeader(rows[i][c]);
        if (k === '学号') {
          hasId = true;
        } else if (k === '姓名' || k === '姓名1') {
          hasName = true;
        }
      }
      if (hasId && hasName) {
        return i;
      }
      if (hasId && onlyId < 0) {
        onlyId = i;
      }
    }
    return onlyId >= 0 ? onlyId : 0;
  }

  // 单元格坐标（如「BC12」）中的列序号，从 0 开始
  private static columnIndex(ref: string): number {
    let col: number = 0;
    for (let i = 0; i < ref.length; i++) {
      const ch: string = ref.charAt(i);
      if (ch >= 'A' && ch <= 'Z') {
        col = col * 26 + (ch.charCodeAt(0) - 64);
      } else if (ch >= 'a' && ch <= 'z') {
        col = col * 26 + (ch.charCodeAt(0) - 96);
      } else {
        break;
      }
    }
    return col - 1;
  }

  // 根据单元格的类型和内容得出显示用的文字
  private static cellValue(headText: string, content: string, shared: string[]): string {
    const type: string = attrValue(headText, 't');
    if (type === 'inlineStr') {
      return richText(content);
    }
    const vOpen: number = content.indexOf('<v');
    if (vOpen < 0) {
      return '';
    }
    const vOpenEnd: number = content.indexOf('>', vOpen);
    const vClose: number = content.indexOf('</v>', vOpen);
    if (vOpenEnd < 0 || vClose < 0) {
      return '';
    }
    const raw: string = decodeEntities(content.substring(vOpenEnd + 1, vClose));
    if (type === 's') {
      const idx: number = Number.parseInt(raw, 10);
      return idx >= 0 && idx < shared.length ? shared[idx] : '';
    }
    if (type === 'b') {
      return raw === '1' ? '是' : '否';
    }
    // 数字在表格里可能存成「2.024211E+9」这样的形式，这里还原成普通写法
    if (/^-?\d+\.0+$/.test(raw)) {
      return raw.substring(0, raw.indexOf('.'));
    }
    if (/^-?\d+(\.\d+)?[Ee]\+?\d+$/.test(raw)) {
      const n: number = Number(raw);
      if (!Number.isNaN(n)) {
        return Number.isInteger(n) ? n.toFixed(0) : String(n);
      }
    }
    return raw;
  }
}
