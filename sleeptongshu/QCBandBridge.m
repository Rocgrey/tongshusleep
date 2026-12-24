#import "QCBandBridge.h"
#import <TargetConditionals.h>

#if !TARGET_OS_SIMULATOR && !TARGET_OS_MACCATALYST && __has_include(<QCBandSDK/QCSDKManager.h>)
#define SLEEP_QCBAND 1
#import <QCBandSDK/QCSDKManager.h>
#import <QCBandSDK/QCSDKCmdCreator.h>
#import <QCBandSDK/QCSleepModel.h>
#import <QCBandSDK/QCSchedualHeartRateModel.h>
#import <QCBandSDK/QCHRVDayModel.h>
#import <QCBandSDK/QCHRVSampleModel.h>
#import <QCBandSDK/QCPressureDayModel.h>
#import <QCBandSDK/QCPressureSampleModel.h>
#import <QCBandSDK/QCTemperatureModel.h>
#import <QCBandSDK/QCDFU_Utils.h>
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

#if SLEEP_QCBAND
static void STAddVital(NSMutableArray *rows, NSString *kind, NSDate *time, NSNumber *value) {
    if (time && [value isKindOfClass:NSNumber.class] && value.doubleValue > 0)
        [rows addObject:@{@"kind": kind, @"date": time, @"value": value}];
}

static void STAddVitalGrid(NSMutableArray *rows, NSString *kind, NSDate *day, NSDate *nextDay,
                           NSInteger seconds, NSArray *values) {
    if (!day || !nextDay || seconds < 1 || seconds > 86400 || values.count > 1440) return;
    for (NSUInteger i = 0; i < values.count; i++) {
        NSDate *time = [day dateByAddingTimeInterval:i * seconds];
        if ([time compare:nextDay] != NSOrderedAscending) break;
        id value = values[i];
        // The oxygen callback may represent numeric slots as strings.
        if ([value isKindOfClass:NSString.class]) {
            NSScanner *scanner = [NSScanner scannerWithString:value];
            double number;
            value = [scanner scanDouble:&number] && scanner.isAtEnd ? @(number) : nil;
        }
        STAddVital(rows, kind, time, value);
    }
}

typedef void (^STQCVitalStep)(void (^)(NSArray * _Nullable));

- (void)readVitalSteps:(NSArray<STQCVitalStep> *)steps index:(NSUInteger)index
                 token:(NSObject *)token rows:(NSMutableArray *)rows issues:(NSMutableOrderedSet *)issues
                labels:(NSArray<NSString *> *)labels done:(dispatch_block_t)done {
    if (self.operation != token) return;
    if (index == steps.count) { done(); return; }
    __weak typeof(self) weakSelf = self;
    __block BOOL advanced = NO;
    steps[index](^(NSArray * _Nullable points) {
        dispatch_async(dispatch_get_main_queue(), ^{
            STQCBandBridge *owner = weakSelf;
            if (owner.operation != token || advanced) return;
            advanced = YES;
            if (points) [rows addObjectsFromArray:points];
            else [issues addObject:labels[index]];
            [owner readVitalSteps:steps index:index + 1 token:token rows:rows issues:issues labels:labels done:done];
        });
    });
}
#endif

- (void)readVitalsForPeripheral:(CBPeripheral *)peripheral
                      completed:(void (^)(NSArray<NSDictionary<NSString *, id> *> *, NSArray<NSString *> *))completed {
#if SLEEP_QCBAND
    if (self.operation || peripheral.state != CBPeripheralStateConnected) {
        completed(@[], @[@"设备未就绪，请重新连接"]);
        return;
    }
    NSObject *token = [NSObject new];
    self.operation = token;
    self.peripheral = peripheral;
    self.previousDelegate = peripheral.delegate;
    QCSDKManager *manager = [QCSDKManager shareInstance];
    manager.debug = NO;
    NSMutableArray *rows = [NSMutableArray array];
    NSMutableOrderedSet<NSString *> *issues = [NSMutableOrderedSet orderedSet];
    __weak typeof(self) weakSelf = self;
    dispatch_block_t done = ^{
        STQCBandBridge *owner = weakSelf;
        if (owner.operation != token) return;
        [owner cancel];
        completed([rows copy], issues.array);
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 90 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (weakSelf.operation != token) return;
        [issues addObject:@"部分读取超时"];
        done();
    });
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDate *today = [calendar startOfDayForDate:[NSDate date]];
    [manager addPeripheral:peripheral finished:^(BOOL ready) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.operation != token) return;
            if (!ready) { [issues addObject:@"数据通道未就绪"]; done(); return; }
            NSArray *days = @[@0, @1, @2, @3, @4, @5, @6];
            NSMutableArray<STQCVitalStep> *steps = [NSMutableArray array];
            NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithArray:@[@"心率", @"HRV", @"压力"]];
            [steps addObject:^(void (^next)(NSArray *)) {
                [QCSDKCmdCreator getSchedualHeartRateDataWithDayIndexs:days success:^(NSArray<QCSchedualHeartRateModel *> *models) {
                    NSDateFormatter *formatter = [NSDateFormatter new];
                    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
                    formatter.calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
                    formatter.timeZone = calendar.timeZone;
                    formatter.dateFormat = @"yyyy-MM-dd";
                    NSMutableArray *points = [NSMutableArray array];
                    for (QCSchedualHeartRateModel *model in models) {
                        if (!model.date.length) continue;
                        NSDate *day = [formatter dateFromString:model.date];
                        if (!day || ![[formatter stringFromDate:day] isEqualToString:model.date]) continue;
                        NSDate *end = [calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:day options:0];
                        STAddVitalGrid(points, @"heart", day, end, model.secondInterval, model.heartRates);
                    }
                    next(points);
                } fail:^{ next(nil); }];
            }];
            [steps addObject:^(void (^next)(NSArray *)) {
                [QCSDKCmdCreator getHRVSamplesWithDayIndexes:days finished:^(NSArray<QCHRVDayModel *> *history, NSError *error) {
                    if (error) { next(nil); return; }
                    NSMutableArray *points = [NSMutableArray array];
                    for (QCHRVDayModel *day in history)
                        for (QCHRVSampleModel *sample in day.samples)
                            STAddVital(points, @"hrv", sample.time, @(sample.value));
                    next(points);
                }];
            }];
            [steps addObject:^(void (^next)(NSArray *)) {
                [QCSDKCmdCreator getPressureSamplesWithDayIndexes:days finished:^(NSArray<QCPressureDayModel *> *history, NSError *error) {
                    if (error) { next(nil); return; }
                    NSMutableArray *points = [NSMutableArray array];
                    for (QCPressureDayModel *day in history)
                        for (QCPressureSampleModel *sample in day.samples)
                            STAddVital(points, @"stress", sample.time, @(sample.value));
                    next(points);
                }];
            }];
            for (NSInteger offset = 0; offset <= 6; offset++) {
                [labels addObject:@"血氧"];
                [steps addObject:^(void (^next)(NSArray *)) {
                    [QCSDKCmdCreator getBloodOxygenDataWithIntervalByDayIndex:offset finished:^(NSInteger minutes, NSArray *values, NSError *error) {
                        if (error) { next(nil); return; }
                        NSDate *day = [calendar dateByAddingUnit:NSCalendarUnitDay value:-offset toDate:today options:0];
                        NSDate *end = [calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:day options:0];
                        NSMutableArray *points = [NSMutableArray array];
                        if (minutes > 0 && minutes <= 1440)
                            STAddVitalGrid(points, @"oxygen", day, end, minutes * 60, values);
                        next(points);
                    }];
                }];
            }
            __block BOOL supportsTemperature = NO;
            [labels addObject:@"设备功能"];
            [steps addObject:^(void (^next)(NSArray *)) {
                [QCSDKCmdCreator getDeviceFeatureConfigSuccess:^(NSDictionary *features) {
                    supportsTemperature = [features[QCBandFeatureTemperature] boolValue];
                    next(@[]);
                } fail:^{ next(nil); }];
            }];
            for (NSInteger offset = 0; offset <= 6; offset++) {
                [labels addObject:@"体温"];
                [steps addObject:^(void (^next)(NSArray *)) {
                    if (!supportsTemperature) { next(@[]); return; }
                    [QCSDKCmdCreator getSchedualTemperatureDataByDayIndex:offset finished:^(NSArray *values, NSError *error) {
                        if (error) { next(nil); return; }
                        NSMutableArray *points = [NSMutableArray array];
                        for (QCTemperatureModel *sample in values)
                            if ([sample isKindOfClass:QCTemperatureModel.class])
                                STAddVital(points, @"temperature", sample.time, @(sample.temperature));
                        next(points);
                    }];
                }];
            }
            [weakSelf readVitalSteps:steps index:0 token:token rows:rows issues:issues labels:labels done:done];
        });
    }];
#else
    completed(@[], @[@"当前安装包未包含 HK90 SDK"]);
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
