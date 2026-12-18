/*
 * 最小 @kit.ScanKit 声明（CI 专用替身，非华为官方 SDK 文件）。
 * 本工程只在 MineTab.syncByScan 里通过 ESObject 动态调用 scanBarcode/scanCore，
 * 编译期只需要模块可解析；安卓/iOS 运行时没有该模块，动态 import 失败后走提示分支。
 * 鸿蒙真机构建使用完整官方 SDK，不受此替身影响。
 */
declare namespace scanCore {
  enum ScanType {
    QR_CODE = 1,
  }
}
declare namespace scanBarcode {
  function startScanForResult(context: object, options: object): Promise<object>;
}
export { scanCore, scanBarcode };