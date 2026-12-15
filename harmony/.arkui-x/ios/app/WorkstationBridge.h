/*
 * 鹿晓南辅导员工作台 iOS 原生桥接。
 * ArkTS 侧 common/Platform.ets 的对端（与安卓 WorkstationBridge.java 同名同方法）：
 *   copyText {text}   复制到系统剪贴板
 *   openUrl  {url}    用外部应用打开链接
 *   dial     {number} 打开系统拨号（tel: URL）
 */
#ifndef WorkstationBridge_h
#define WorkstationBridge_h

#import <libarkui_ios/BridgePlugin.h>

@interface WorkstationBridge : BridgePlugin

- (NSString *)copyText:(id)param;
- (NSString *)openUrl:(id)param;
- (NSString *)dial:(id)param;

@end

#endif /* WorkstationBridge_h */