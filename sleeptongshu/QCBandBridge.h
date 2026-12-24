#import <Foundation/Foundation.h>
#import <CoreBluetooth/CoreBluetooth.h>

NS_ASSUME_NONNULL_BEGIN
@interface STQCBandBridge : NSObject
+ (BOOL)isAvailable;
+ (BOOL)matchesServices:(NSArray<NSString *> *)services NS_SWIFT_NAME(matches(services:));
- (void)readPeripheral:(CBPeripheral *)peripheral
              completed:(void (^)(NSArray<NSArray<NSDictionary<NSString *, id> *> *> * _Nullable, NSString * _Nullable))completed NS_SWIFT_NAME(read(peripheral:completed:));
- (void)readVitalsForPeripheral:(CBPeripheral *)peripheral
                      completed:(void (^)(NSArray<NSDictionary<NSString *, id> *> *, NSArray<NSString *> *))completed NS_SWIFT_NAME(readVitals(peripheral:completed:));
- (void)cancel;
@end
NS_ASSUME_NONNULL_END
