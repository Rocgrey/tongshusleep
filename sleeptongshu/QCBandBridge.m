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
              completed:(void (^)(NSArray<NSArray<NSDictionary<NSString *, id> *> *> * _Nullable))completed {
#if SLEEP_QCBAND
    if (self.operation || peripheral.state != CBPeripheralStateConnected) { completed(nil); return; }
    self.peripheral = peripheral;
    self.previousDelegate = peripheral.delegate;
    NSObject *operation = [NSObject new];
    self.operation = operation;
    QCSDKManager *manager = [QCSDKManager shareInstance];
    manager.debug = NO;
    __weak typeof(self) weakSelf = self;
    void (^finish)(NSArray * _Nullable) = ^(NSArray * _Nullable rows) {
        dispatch_async(dispatch_get_main_queue(), ^{
            STQCBandBridge *owner = weakSelf;
            if (owner.operation != operation) return;
            [owner cancel];
            completed(rows);
        });
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 45 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ finish(nil); });
    [manager addPeripheral:peripheral finished:^(BOOL ready) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.operation != operation) return;
            if (!ready) { finish(nil); return; }
            [QCSDKCmdCreator getSleepDetailDataFromDay:6 sleepDatas:^(NSDictionary<NSString *, NSArray<QCSleepModel *> *> *days) {
                NSMutableArray *rows = [NSMutableArray array];
                if (days.count > 7) { finish(nil); return; }
                for (NSArray<QCSleepModel *> *night in days.allValues) {
                    if (night.count > 1440) continue;
                    NSMutableArray *segments = [NSMutableArray array];
                    for (QCSleepModel *segment in night) {
                        NSString *start = [segment realBeginTime];
                        NSString *end = [segment realEndTime];
                        if (!start.length || !end.length) { [segments removeAllObjects]; break; }
                        [segments addObject:@{@"start": start, @"end": end, @"type": @(segment.type)}];
                    }
                    if (segments.count) [rows addObject:segments];
                }
                finish(rows);
            } fail:^{ finish(nil); }];
        });
    }];
#else
    completed(nil);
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
