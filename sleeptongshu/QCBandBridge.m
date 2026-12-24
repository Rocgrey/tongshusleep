#import "QCBandBridge.h"
#import <TargetConditionals.h>

#if !TARGET_OS_SIMULATOR && !TARGET_OS_MACCATALYST && __has_include(<QCBandSDK/QCSDKManager.h>)
#define SLEEP_QCBAND 1
#import <QCBandSDK/QCSDKManager.h>
#import <QCBandSDK/QCSDKCmdCreator.h>
#import <QCBandSDK/QCSleepModel.h>
#endif

@interface STQCBandBridge ()
@property (nonatomic, strong) CBPeripheral *peripheral;
@property (nonatomic, strong) NSObject *operation;
@property (nonatomic, weak) id<CBPeripheralDelegate> previousDelegate;
@end

@implementation STQCBandBridge
+ (BOOL)isAvailable {
#if SLEEP_QCBAND
    return YES;
#else
    return NO;
#endif
}

+ (BOOL)matchesServices:(NSArray<NSString *> *)services {
#if SLEEP_QCBAND
    return [services containsObject:[CBUUID UUIDWithString:QCBANDSDKSERVERUUID1].UUIDString]
        || [services containsObject:[CBUUID UUIDWithString:QCBANDSDKSERVERUUID2].UUIDString];
#else
    return NO;
#endif
}

- (void)readPeripheral:(CBPeripheral *)peripheral
              completed:(void (^)(NSArray<NSArray<NSDictionary<NSString *, id> *> *> * _Nullable, NSString * _Nullable))completed {
#if SLEEP_QCBAND
    if (self.operation || peripheral.state != CBPeripheralStateConnected) {
        completed(nil, @"设备未就绪，请重新连接后再试。");
        return;
    }
    self.peripheral = peripheral;
    self.previousDelegate = peripheral.delegate;
    NSObject *operation = [NSObject new];
    self.operation = operation;
    QCSDKManager *manager = [QCSDKManager shareInstance];
    manager.debug = NO;
    __weak typeof(self) weakSelf = self;
    void (^finish)(NSArray * _Nullable, NSString * _Nullable) = ^(NSArray * _Nullable rows, NSString * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            STQCBandBridge *owner = weakSelf;
            if (owner.operation != operation) return;
            [owner cancel];
            completed(rows, error);
        });
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 45 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        finish(nil, @"HK90 读取超时，请保持戒指靠近并重试。");
    });
    [manager addPeripheral:peripheral finished:^(BOOL ready) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.operation != operation) return;
            if (!ready) { finish(nil, @"HK90 数据通道未就绪，请重新连接。"); return; }
            NSArray *(^rowsFromDays)(NSDictionary<NSString *, NSArray<QCSleepModel *> *> *) = ^NSArray *(NSDictionary *days) {
                NSMutableArray *rows = [NSMutableArray array];
                for (NSInteger day = 0; day <= 6; day++) {
                    NSArray<QCSleepModel *> *night = days[[@(day) stringValue]];
                    if (!night.count) continue;
                    NSMutableArray *segments = [NSMutableArray array];
                    if (night.count <= 1440) {
                        for (QCSleepModel *segment in night) {
                            if (segment.isMidday) continue;
                            // The bulk APIs provide segment timestamps directly; the real*
                            // helpers are documented for the separate indexed-detail API.
                            [segments addObject:@{@"start": segment.happenDate ?: @"",
                                                  @"end": segment.endTime ?: @"",
                                                  @"type": @(segment.type)}];
                        }
                    }
                    [rows addObject:segments];
                }
                return rows;
            };
            void (^fallback)(BOOL) = ^(BOOL fullDayAnswered) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (weakSelf.operation != operation) return;
                    [QCSDKCmdCreator getSleepDetailDataFromDay:6 sleepDatas:^(NSDictionary *details) {
                        finish(rowsFromDays(details), nil);
                    } fail:^{
                        if (fullDayAnswered) finish(@[], nil);
                        else finish(nil, @"HK90 未能读取睡眠历史，请重试。");
                    }];
                });
            };
            [QCSDKCmdCreator getFulldaySleepDetailDataFromDay:6
                sleepDatas:^(NSDictionary<NSString *, NSArray<QCSleepModel *> *> *sleeps,
                             NSDictionary<NSString *, NSArray<QCSleepModel *> *> *naps) {
                    (void)naps;
                    NSArray *rows = rowsFromDays(sleeps);
                    if (rows.count) { finish(rows, nil); return; }
                    fallback(YES);
                } fail:^{ fallback(NO); }];
        });
    }];
#else
    completed(nil, @"当前安装包未包含 HK90 SDK。");
#endif
}

- (void)cancel {
    self.operation = nil;
#if SLEEP_QCBAND
    if (self.peripheral) {
        [[QCSDKManager shareInstance] removePeripheral:self.peripheral];
        self.peripheral.delegate = self.previousDelegate;
    }
#endif
    self.peripheral = nil;
    self.previousDelegate = nil;
}
@end
