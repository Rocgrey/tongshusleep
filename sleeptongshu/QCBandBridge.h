#import <Foundation/Foundation.h>
#import <CoreBluetooth/CoreBluetooth.h>

NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSInteger, STQCSleepEvent) {
    STQCSleepEventReady,
    STQCSleepEventRefresh,
    STQCSleepEventMovement,
    STQCSleepEventPulse,
    STQCSleepEventWear
};
typedef NS_ENUM(NSInteger, STQCMeasurement) {
    STQCMeasurementHeart,
    STQCMeasurementOxygen,
    STQCMeasurementStress
};
@interface STQCBandBridge : NSObject
+ (BOOL)isAvailable;
+ (BOOL)matchesServices:(NSArray<NSString *> *)services NS_SWIFT_NAME(matches(services:));
- (void)prepareBand:(CBPeripheral *)peripheral completed:(void (^)(BOOL))completed NS_SWIFT_NAME(prepareBand(peripheral:completed:));
- (BOOL)watchSleep:(CBPeripheral *)peripheral event:(void (^)(STQCSleepEvent, NSInteger))event
    NS_SWIFT_NAME(watchSleep(peripheral:event:));
- (void)readPlaybackSleep:(void (^)(NSArray<NSArray<NSDictionary<NSString *, id> *> *> * _Nullable))completed;
- (void)readBatteryForPeripheral:(CBPeripheral *)peripheral
                      completed:(void (^)(NSNumber * _Nullable, BOOL))completed NS_SWIFT_NAME(readBattery(peripheral:completed:));
- (void)locatePeripheral:(CBPeripheral *)peripheral
               completed:(void (^)(BOOL))completed NS_SWIFT_NAME(locate(peripheral:completed:));
- (void)measurePeripheral:(CBPeripheral *)peripheral kind:(STQCMeasurement)kind
                completed:(void (^)(NSNumber * _Nullable, NSInteger))completed NS_SWIFT_NAME(measure(peripheral:kind:completed:));
- (void)readPeripheral:(CBPeripheral *)peripheral
              completed:(void (^)(NSArray<NSArray<NSDictionary<NSString *, id> *> *> * _Nullable, NSString * _Nullable))completed NS_SWIFT_NAME(read(peripheral:completed:));
- (void)readVitalsForPeripheral:(CBPeripheral *)peripheral
                         hkBand:(BOOL)hkBand
                      completed:(void (^)(NSArray<NSDictionary<NSString *, id> *> *, NSArray<NSString *> *))completed NS_SWIFT_NAME(readVitals(peripheral:hkBand:completed:));
- (void)cancel;
@end
NS_ASSUME_NONNULL_END
