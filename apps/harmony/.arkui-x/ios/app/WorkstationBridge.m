/*
 * 鹿晓南辅导员工作台 iOS 原生桥接实现。
 * ArkTS 传来的参数是 Record<string, string>（映射为 NSDictionary），取第一个值。
 * UI 相关操作统一回主线程执行。
 */
#import "WorkstationBridge.h"
#import <UIKit/UIKit.h>

@implementation WorkstationBridge

// 参数可能是 NSDictionary（Record）或 NSArray（可变参数），取第一个字符串值
static NSString *FirstString(id param) {
    if ([param isKindOfClass:[NSDictionary class]]) {
        for (id v in [(NSDictionary *)param allValues]) {
            return v ? [NSString stringWithFormat:@"%@", v] : @"";
        }
        return @"";
    }
    if ([param isKindOfClass:[NSArray class]]) {
        NSArray *arr = (NSArray *)param;
        return arr.count > 0 ? FirstString(arr.firstObject) : @"";
    }
    return param ? [NSString stringWithFormat:@"%@", param] : @"";
}

- (NSString *)copyText:(id)param {
    NSString *text = FirstString(param);
    dispatch_async(dispatch_get_main_queue(), ^{
        [UIPasteboard generalPasteboard].string = text;
    });
    return @"ok";
}

- (NSString *)openUrl:(id)param {
    NSString *url = FirstString(param);
    dispatch_async(dispatch_get_main_queue(), ^{
        NSURL *u = [NSURL URLWithString:url];
        if (u) {
            [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
        }
    });
    return @"ok";
}

- (NSString *)dial:(id)param {
    NSString *number = FirstString(param);
    dispatch_async(dispatch_get_main_queue(), ^{
        NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"tel:%@", number]];
        if (u) {
            [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:nil];
        }
    });
    return @"ok";
}

@end