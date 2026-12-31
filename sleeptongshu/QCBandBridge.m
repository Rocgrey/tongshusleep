#import "QCBandBridge.h"
#import <TargetConditionals.h>

#if !TARGET_OS_SIMULATOR && !TARGET_OS_MACCATALYST && __has_include(<QCBandSDK/QCSDKManager.h>)
#define SLEEP_QCBAND 1
#import <QCBandSDK/QCSDKManager.h>
#import <QCBandSDK/QCSDKCmdCreator.h>
#import <QCBandSDK/QCSleepModel.h>
#import <QCBandSDK/QCSportModel.h>
#import <QCBandSDK/QCSchedualHeartRateModel.h>
#import <QCBandSDK/QCBloodOxygenModel.h>
#import <QCBandSDK/QCHRVDayModel.h>
#import <QCBandSDK/QCHRVSampleModel.h>
#import <QCBandSDK/QCPressureDayModel.h>
#import <QCBandSDK/QCPressureSampleModel.h>
#import <QCBandSDK/QCStressModel.h>
#import <QCBandSDK/QCTemperatureModel.h>
#import <QCBandSDK/QCDFU_Utils.h>
#endif

@interface STQCBandBridge ()
@property (nonatomic, strong) CBPeripheral *peripheral;
@property (nonatomic, strong) NSObject *operation;
@property (nonatomic, weak) id<CBPeripheralDelegate> previousDelegate;
@property (nonatomic, copy) dispatch_block_t stopMeasurement;
@property (nonatomic) BOOL watchingSleep;
@property (nonatomic) BOOL sleepReady;
@property (nonatomic, strong) NSObject *sleepQuery;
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

#if SLEEP_QCBAND
typedef void (^STQCReply)(NSNumber * _Nullable, BOOL);

// The SDK takes over CBPeripheral.delegate. Release it before starting the next command.
- (void)performCommandOn:(CBPeripheral *)peripheral timeout:(NSInteger)timeout send:(void (^)(STQCReply))send completed:(STQCReply)completed {
    if (self.operation || peripheral.state != CBPeripheralStateConnected) {
        completed(nil, NO);
        return;
    }
    self.peripheral = peripheral;
    self.previousDelegate = peripheral.delegate;
    NSObject *token = [NSObject new];
    self.operation = token;
    QCSDKManager *manager = [QCSDKManager shareInstance];
    manager.debug = NO;
    __weak typeof(self) weakSelf = self;
    STQCReply finish = ^(NSNumber *value, BOOL charging) {
        dispatch_async(dispatch_get_main_queue(), ^{
            STQCBandBridge *owner = weakSelf;
            if (owner.operation != token) return;
            [owner cancel];
            completed(value, charging);
        });
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, timeout * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        finish(nil, NO);
    });
    __block BOOL started = NO;
    [manager addPeripheral:peripheral finished:^(BOOL ready) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.operation != token || started) return;
            started = YES;
            if (!ready || peripheral.state != CBPeripheralStateConnected) { finish(nil, NO); return; }
            send(finish);
        });
    }];
}
#endif

- (void)prepareBand:(CBPeripheral *)peripheral completed:(void (^)(BOOL))completed {
#if SLEEP_QCBAND
    [self performCommandOn:peripheral timeout:15 send:^(STQCReply reply) {
        [QCSDKCmdCreator setTime:NSDate.date success:^(NSDictionary *features) {
            reply(@YES, NO);
        } failed:^{ reply(nil, NO); }];
    } completed:^(NSNumber *ok, BOOL unused) { completed(ok.boolValue); }];
#else
    completed(NO);
#endif
}

- (void)readBatteryForPeripheral:(CBPeripheral *)peripheral completed:(void (^)(NSNumber * _Nullable, BOOL))completed {
#if SLEEP_QCBAND
    [self performCommandOn:peripheral timeout:8 send:^(STQCReply reply) {
        [QCSDKCmdCreator readBatterySuccess:^(int level, BOOL charging) {
            reply(level >= 0 && level <= 100 ? @(level) : nil, charging);
        } failed:^{ reply(nil, NO); }];
    } completed:completed];
#else
    completed(nil, NO);
#endif
}

- (void)locatePeripheral:(CBPeripheral *)peripheral completed:(void (^)(BOOL))completed {
#if SLEEP_QCBAND
    [self performCommandOn:peripheral timeout:8 send:^(STQCReply reply) {
        [QCSDKCmdCreator lookupDeviceSuccess:^{ reply(@YES, NO); } fail:^{ reply(nil, NO); }];
    } completed:^(NSNumber *value, BOOL charging) { completed(value.boolValue); }];
#else
    completed(NO);
#endif
}

- (void)measurePeripheral:(CBPeripheral *)peripheral kind:(STQCMeasurement)kind completed:(void (^)(NSNumber * _Nullable, NSInteger))completed {
#if SLEEP_QCBAND
    QCMeasuringType type;
    switch (kind) {
        case STQCMeasurementHeart: type = QCMeasuringTypeHeartRate; break;
        case STQCMeasurementOxygen: type = QCMeasuringTypeBloodOxygen; break;
        case STQCMeasurementStress: type = QCMeasuringTypeStress; break;
        default: completed(nil, -1); return;
    }
    __weak typeof(self) weakSelf = self;
    __block NSInteger errorCode = -100;
    [self performCommandOn:peripheral timeout:42 send:^(STQCReply reply) {
        QCSDKManager *manager = [QCSDKManager shareInstance];
        NSObject *token = weakSelf.operation;
        weakSelf.stopMeasurement = ^{
            [manager stopToMeasuringWithOperateType:type completedHandle:^(BOOL success, NSError *error) {}];
        };
        __block NSNumber *lastPoint = nil;
        [manager startToMeasuringWithOperateType:type measuringHandle:^(id result) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (weakSelf.operation != token || ![result isKindOfClass:NSNumber.class] ||
                    CFGetTypeID((__bridge CFTypeRef)result) == CFBooleanGetTypeID()) return;
                double value = [result doubleValue];
                if (kind == STQCMeasurementHeart ? (value >= 20 && value <= 250) : (value > 0 && value <= 100)) lastPoint = result;
            });
        } completedHandle:^(BOOL success, id result, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (weakSelf.operation != token) return;
                weakSelf.stopMeasurement = nil;
                errorCode = error.code;
                NSNumber *point = [result isKindOfClass:NSNumber.class] ? result : nil;
                if (point && CFGetTypeID((__bridge CFTypeRef)point) == CFBooleanGetTypeID()) point = nil;
                if (!point && success && !error) point = lastPoint;
                reply(success && !error ? point : nil, NO);
            });
        }];
    } completed:^(NSNumber *value, BOOL unused) { completed(value, errorCode); }];
#else
    completed(nil, -1);
#endif
}

#if SLEEP_QCBAND
// Preserve the SDK's day buckets, including gaps. A V2 summary can carry a
// run-length encoded night instead of one dated model per segment.
static NSArray *STV2Segments(QCSleepModel *model, NSInteger day) {
    NSArray<NSString *> *types = [model.dataTypes componentsSeparatedByString:@","];
    NSArray<NSString *> *minutes = [model.dataMinutes componentsSeparatedByString:@","];
    if (!types.count || types.count != minutes.count || types.count > 1440) return @[];
    NSDateFormatter *clock = [NSDateFormatter new];
    clock.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    clock.timeZone = NSTimeZone.localTimeZone;
    clock.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    NSDate *end = model.endTime.length ? [clock dateFromString:model.endTime] : nil;
    if (!end) {
        if (model.end < 0 || model.end >= 1440) return @[];
        NSCalendar *calendar = NSCalendar.currentCalendar;
        NSDate *date = [calendar dateByAddingUnit:NSCalendarUnitDay value:-day toDate:NSDate.date options:0];
        end = [calendar dateBySettingHour:model.end / 60 minute:model.end % 60 second:0 ofDate:date options:0];
    }
    if (!end) return @[];
    NSMutableArray *rows = [NSMutableArray array];
    NSInteger duration = 0;
    NSCharacterSet *invalid = NSCharacterSet.decimalDigitCharacterSet.invertedSet;
    for (NSInteger i = (NSInteger)types.count - 1; i >= 0; i--) {
        if (!types[i].length || types[i].length > 3 || !minutes[i].length || minutes[i].length > 4 ||
            [types[i] rangeOfCharacterFromSet:invalid].location != NSNotFound ||
            [minutes[i] rangeOfCharacterFromSet:invalid].location != NSNotFound) return @[];
        NSInteger span = minutes[i].integerValue;
        duration += span;
        if (span < 1 || duration > 1440) return @[];
        NSDate *begin = [end dateByAddingTimeInterval:-60 * span];
        [rows addObject:@{@"start": [clock stringFromDate:begin], @"end": [clock stringFromDate:end],
                          @"type": @([QCSleepModel typeForSleepV2:types[i].integerValue])}];
        end = begin;
    }
    return rows.reverseObjectEnumerator.allObjects;
}

static NSArray *STSleepRows(NSDictionary *days, NSInteger oldest, BOOL includeNaps, BOOL v2) {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSInteger day = 0; day <= oldest; day++) {
        NSArray<QCSleepModel *> *night = days[@(day).stringValue];
        if (!night.count) continue;
        NSMutableArray *segments = [NSMutableArray array];
        if (night.count <= 1440) {
            for (QCSleepModel *segment in night) {
                if (!includeNaps && segment.isMidday) continue;
                if (v2 && segment.dataTypes.length && segment.dataMinutes.length &&
                    (!segment.happenDate.length || !segment.endTime.length || segment.dataTypes.length > 1 || !segment.type)) {
                    NSArray *parts = STV2Segments(segment, day);
                    if (!parts.count) { [segments removeAllObjects]; break; }
                    [segments addObjectsFromArray:parts];
                    continue;
                }
                [segments addObject:@{@"start": segment.happenDate ?: @"", @"end": segment.endTime ?: @"",
                                      @"type": @(segment.type)}];
            }
        }
        if (segments.count || night.count > 1440) [rows addObject:segments];
    }
    return rows;
}
#endif

// Keep the SDK delegate only while listening. The sleep-update byte is NOT a stage.
- (BOOL)watchSleep:(CBPeripheral *)peripheral event:(void (^)(STQCSleepEvent, NSInteger))event {
#if SLEEP_QCBAND
    if (self.operation || peripheral.state != CBPeripheralStateConnected) return NO;
    NSObject *token = [NSObject new];
    self.operation = token;
    self.peripheral = peripheral;
    self.previousDelegate = peripheral.delegate;
    self.watchingSleep = YES;
    QCSDKManager *manager = QCSDKManager.shareInstance;
    manager.debug = NO;
    __weak typeof(self) weakSelf = self;
    [manager addPeripheral:peripheral finished:^(BOOL ready) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.operation != token || !ready) return;
            weakSelf.sleepReady = YES;
            QCSDKManager.shareInstance.watchDataUpdateReport = ^(QCDeviceDataUpdateReport type, NSInteger value) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (weakSelf.operation != token) return;
                    switch (type) {
                        case QCDeviceDataUpdateSleep: event(STQCSleepEventRefresh, 0); break;
                        case QCDeviceDataUpdateTriAxisActivitySleep: event(STQCSleepEventMovement, value); break;
                        case QCDeviceDataUpdateDeviceHeartRateResult: event(STQCSleepEventPulse, value); break;
                        case QCDeviceDataUpdateHeartRateWearStatus: event(STQCSleepEventWear, value); break;
                        default: break;
                    }
                });
            };
            event(STQCSleepEventReady, 0);
        });
    }];
    return YES;
#else
    return NO;
#endif
}

- (void)readPlaybackSleep:(void (^)(NSArray<NSArray<NSDictionary<NSString *, id> *> *> * _Nullable))completed {
#if SLEEP_QCBAND
    if (!self.sleepReady || self.sleepQuery) return;
    NSObject *query = [NSObject new];
    self.sleepQuery = query;
    __weak typeof(self) weakSelf = self;
    void (^finish)(NSArray *) = ^(NSArray *rows) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.sleepQuery != query) return;
            weakSelf.sleepQuery = nil;
            completed(rows);
        });
    };
    // Include yesterday for sessions crossing midnight. Never persist these provisional rows.
    void (^fallback)(void) = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.sleepQuery != query) return;
            [QCSDKCmdCreator getSleepDetailDataFromDay:1 sleepDatas:^(NSDictionary *days) {
                finish(STSleepRows(days, 1, YES, NO));
            } fail:^{ finish(nil); }];
        });
    };
    [QCSDKCmdCreator getFulldaySleepDetailDataFromDay:1 sleepDatas:^(NSDictionary *days, NSDictionary *naps) {
        NSArray *rows = [STSleepRows(days, 1, YES, NO) arrayByAddingObjectsFromArray:STSleepRows(naps, 1, YES, NO)];
        if (rows.count) finish(rows);
        else fallback();
    } fail:fallback];
#else
    completed(nil);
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
        finish(nil, @"手环读取超时，请保持手环靠近并重试。");
    });
    [manager addPeripheral:peripheral finished:^(BOOL ready) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.operation != operation) return;
            if (!ready) { finish(nil, @"手环数据通道未就绪，请重新连接。"); return; }
            __block NSArray *primary = @[];
            __block BOOL answered = NO;
            __block BOOL legacyStarted = NO;
            void (^complete)(void) = ^{
                finish(answered ? primary : nil, answered ? nil : @"手环未能读取睡眠历史，请重试。");
            };
            void (^legacy)(void) = ^{
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (weakSelf.operation != operation) return;
                    if (legacyStarted) return;
                    legacyStarted = YES;
                    if (primary.count) { complete(); return; }
                    [QCSDKCmdCreator getSleepDetailDataFromDay:6 sleepDatas:^(NSDictionary *details) {
#if DEBUG
                        printf("HKSync legacy sleep days=%lu\n", (unsigned long)details.count);
#endif
                        finish(STSleepRows(details, 6, NO, NO), nil);
                    } fail:complete];
                });
            };
            void (^supplement)(NSDictionary *) = ^(NSDictionary *sleeps) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (weakSelf.operation != operation) return;
                    answered = sleeps != nil;
                    primary = STSleepRows(sleeps, 6, NO, NO);
#if DEBUG
                    printf("HKSync full sleep days=%lu answered=%d\n", (unsigned long)sleeps.count, answered);
#endif
                    if (![QCSDKCmdCreator respondsToSelector:@selector(getSleepDetailDataV2ByDay:sleepDatas:fail:)]) {
                        legacy();
                        return;
                    }
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                        if (weakSelf.operation == operation && !legacyStarted) legacy();
                    });
                    [QCSDKCmdCreator getSleepDetailDataV2ByDay:6 sleepDatas:^(NSDictionary *details) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            if (weakSelf.operation != operation || legacyStarted) return;
#if DEBUG
                            printf("HKSync V2 sleep days=%lu\n", (unsigned long)details.count);
#endif
                            answered = YES;
                            primary = [primary arrayByAddingObjectsFromArray:STSleepRows(details, 6, NO, YES)];
                            legacy();
                        });
                    } fail:legacy];
                });
            };
            [QCSDKCmdCreator getFulldaySleepDetailDataFromDay:6 sleepDatas:^(NSDictionary *sleeps, NSDictionary *naps) {
                supplement(sleeps ?: @{});
            } fail:^{ supplement(nil); }];
            // A firmware that never answers V2 must not discard a successful first read.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                if (weakSelf.operation == operation && primary.count) complete();
            });
        });
    }];
#else
    completed(nil, @"当前安装包未包含手环 SDK。");
#endif
}

#if SLEEP_QCBAND
static void STAddVital(NSMutableArray *rows, NSString *kind, NSDate *time, NSNumber *value) {
    if ([time isKindOfClass:NSDate.class] && [value isKindOfClass:NSNumber.class] && value.doubleValue > 0 && value.doubleValue != 255)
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

static NSArray *STOxygenPoints(NSArray *values) {
    NSMutableArray *points = [NSMutableArray array];
    for (QCBloodOxygenModel *sample in values) {
        if ([sample isKindOfClass:QCBloodOxygenModel.class])
            STAddVital(points, @"oxygen", sample.date, @(sample.soa2));
    }
    return points;
}

static NSArray *STScheduledPoints(NSArray *models, NSCalendar *calendar, BOOL minuteHistory, BOOL stress) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    formatter.timeZone = calendar.timeZone;
    formatter.dateFormat = @"yyyy-MM-dd";
    NSMutableArray *points = [NSMutableArray array];
    for (id model in models) {
        if (![model isKindOfClass:stress ? QCStressModel.class : QCSchedualHeartRateModel.class]) continue;
        NSString *date = stress ? ((QCStressModel *)model).date : ((QCSchedualHeartRateModel *)model).date;
        if (!date.length) continue;
        NSDate *day = [formatter dateFromString:date];
        if (!day || ![[formatter stringFromDate:day] isEqualToString:date]) continue;
        NSDate *end = [calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:day options:0];
        if (stress) {
            QCStressModel *sample = model;
            STAddVitalGrid(points, @"timedStress", day, end, sample.secondInterval, sample.stresses);
        } else {
            QCSchedualHeartRateModel *sample = model;
            STAddVitalGrid(points, @"heart", day, end, minuteHistory ? 60 : sample.secondInterval, sample.heartRates);
        }
    }
    return points;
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
                         hkBand:(BOOL)hkBand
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
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = NSTimeZone.localTimeZone;
    NSDate *today = [calendar startOfDayForDate:[NSDate date]];
    [manager addPeripheral:peripheral finished:^(BOOL ready) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.operation != token) return;
            if (!ready) { [issues addObject:@"数据通道未就绪"]; done(); return; }
            NSArray *days = @[@0, @1, @2, @3, @4, @5, @6];
            NSMutableArray<STQCVitalStep> *steps = [NSMutableArray array];
            NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithObject:@"今日步数"];
            [steps addObject:^(void (^next)(NSArray *)) {
                [QCSDKCmdCreator getCurrentSportSucess:^(QCSportModel *sport) {
                    if (![sport isKindOfClass:QCSportModel.class]) { next(nil); return; }
                    next(@[@{@"stepDay": [calendar startOfDayForDate:NSDate.date], @"total": @(sport.totalStepCount)}]);
                } failed:^{ next(nil); }];
            }];
            [labels addObjectsFromArray:@[@"心率", @"HRV", @"压力"]];
            [steps addObject:^(void (^next)(NSArray *)) {
                [QCSDKCmdCreator getSchedualHeartRateDataWithDayIndexs:days success:^(NSArray<QCSchedualHeartRateModel *> *models) {
                    next(STScheduledPoints(models, calendar, NO, NO));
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
#if DEBUG
                    printf("HKSync pressureDays=%lu points=%lu\n", (unsigned long)history.count, (unsigned long)points.count);
#endif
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
#if DEBUG
                        if (offset == 0) printf("HKSync scheduledOxygen=%lu points=%lu type=%s\n", (unsigned long)values.count, (unsigned long)points.count, values.count ? NSStringFromClass([values.firstObject class]).UTF8String : "empty");
#endif
                        next(points);
                    }];
                }];
            }
            // The SDK returns per-interval counts, not a running total. Never add them to today's summary.
            for (NSInteger offset = 0; offset <= 6; offset++) {
                [labels addObject:@"步数明细"];
                [steps addObject:^(void (^next)(NSArray *)) {
                    NSDate *day = [calendar dateByAddingUnit:NSCalendarUnitDay value:-offset toDate:today options:0];
                    if (![calendar isDateInToday:today]) { next(nil); return; }
                    if (offset == 0 && [rows indexOfObjectPassingTest:^BOOL(NSDictionary *row, NSUInteger idx, BOOL *stop) {
                        NSInteger total = [row[@"total"] integerValue];
                        return total > 0 && total <= 200000;
                    }] != NSNotFound) { next(@[]); return; }
                    [QCSDKCmdCreator getSportDetailDataByDay:offset sportDatas:^(NSArray<QCSportModel *> *sports) {
                        if (!sports.count) { next(@[]); return; }
                        NSMutableDictionary *intervals = [NSMutableDictionary dictionary];
                        for (QCSportModel *model in sports) {
                            if (![model isKindOfClass:QCSportModel.class] || !model.happenDate.length ||
                                model.totalStepCount < 0 || model.totalStepCount > 200000) { next(nil); return; }
                            NSNumber *count = @(model.totalStepCount);
                            NSNumber *prior = intervals[model.happenDate];
                            if (prior && ![prior isEqual:count]) { next(nil); return; }
                            intervals[model.happenDate] = count;
                        }
                        next(@[@{@"stepDay": day, @"intervals": intervals}]);
                    } fail:^{ next(nil); }];
                }];
            }
            __block BOOL supportsTemperature = NO, supportsManualOxygen = NO, supportsStress = NO;
            [labels addObject:@"设备功能"];
            [steps addObject:^(void (^next)(NSArray *)) {
                [QCSDKCmdCreator getDeviceFeatureConfigSuccess:^(NSDictionary *features) {
                    supportsTemperature = [features[QCBandFeatureTemperature] boolValue];
                    supportsManualOxygen = [features[QCBandFeatureManualBloodOxygen] boolValue];
                    supportsStress = [features[QCBandFeatureStress] boolValue];
#if DEBUG
                    printf("HKSync manualOxygenSupported=%d stressSupported=%d\n", supportsManualOxygen, supportsStress);
#endif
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
            // Prefer scheduled data. Try alternate firmware histories only for missing days,
            // after the main sync so unsupported commands cannot starve other metrics.
            for (NSInteger offset = 0; offset <= 6; offset++) {
                NSDate *day = [calendar dateByAddingUnit:NSCalendarUnitDay value:-offset toDate:today options:0];
                for (NSString *kind in @[@"heart", @"oxygen"]) {
                    [labels addObject:[kind isEqualToString:@"heart"] ? @"分钟心率" : @"血氧历史"];
                    [steps addObject:^(void (^next)(NSArray *)) {
                        for (NSDictionary *row in rows) {
                            if ([row[@"kind"] isEqual:kind] && [calendar isDate:row[@"date"] inSameDayAsDate:day]) {
                                next(@[]);
                                return;
                            }
                        }
                        if ([kind isEqualToString:@"heart"]) {
                            [QCSDKCmdCreator getOneMinuHeartRateDataWithIntervalByDayIndex:offset finished:^(NSArray *models, NSError *error) {
                                next(error ? @[] : STScheduledPoints(models, calendar, YES, NO));
                            }];
                        } else {
                            [QCSDKCmdCreator getBloodOxygenDataByDayIndex:offset finished:^(NSArray *values, NSError *error) {
#if DEBUG
                                if (offset == 0) printf("HKSync oxygenHistory=%lu type=%s\n", (unsigned long)values.count, values.count ? NSStringFromClass([values.firstObject class]).UTF8String : "empty");
#endif
                                next(error ? @[] : STOxygenPoints(values));
                            }];
                        }
                    }];
                }
            }
            // HK50/HK90 may report no stress feature and still return timed samples.
            // A single primary reading must not suppress the rest of that day's history.
            [labels addObject:@"定时压力"];
            [steps addObject:^(void (^next)(NSArray *)) {
                if (!hkBand && !supportsStress) { next(@[]); return; }
                [QCSDKCmdCreator getSchedualStressDataWithDates:days finished:^(NSArray *models, NSError *error) {
                    NSArray *points = error ? @[] : STScheduledPoints(models, calendar, NO, YES);
#if DEBUG
                    printf("HKSync timedStress=%lu points=%lu error=%d\n", (unsigned long)models.count, (unsigned long)points.count, error != nil);
#endif
                    next(points);
                }];
            }];
            for (NSInteger offset = 0; offset <= 6; offset++) {
                [labels addObject:@"手动血氧"];
                [steps addObject:^(void (^next)(NSArray *)) {
                    if (!supportsManualOxygen) { next(@[]); return; }
                    [QCSDKCmdCreator getManualBloodOxygenDataByDayIndex:offset finished:^(NSArray *values, NSError *error) {
                        NSArray *points = error ? @[] : STOxygenPoints(values);
#if DEBUG
                        if (offset == 0) printf("HKSync manualOxygen=%lu points=%lu error=%d type=%s\n", (unsigned long)values.count, (unsigned long)points.count, error != nil, values.count ? NSStringFromClass([values.firstObject class]).UTF8String : "empty");
#endif
                        next(points);
                    }];
                }];
            }
            [weakSelf readVitalSteps:steps index:0 token:token rows:rows issues:issues labels:labels done:done];
        });
    }];
#else
    completed(@[], @[@"当前安装包未包含手环 SDK"]);
#endif
}

- (void)cancel {
    self.operation = nil;
    if (self.stopMeasurement) {
        self.stopMeasurement();
        self.stopMeasurement = nil;
    }
#if SLEEP_QCBAND
    if (self.watchingSleep) {
        QCSDKManager.shareInstance.watchDataUpdateReport = nil;
        self.sleepQuery = nil;
        self.sleepReady = NO;
        self.watchingSleep = NO;
    }
    if (self.peripheral) {
        [[QCSDKManager shareInstance] removePeripheral:self.peripheral];
        self.peripheral.delegate = self.previousDelegate;
    }
#endif
    self.peripheral = nil;
    self.previousDelegate = nil;
}
@end
