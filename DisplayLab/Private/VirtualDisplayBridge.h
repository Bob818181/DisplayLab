#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Thin wrapper around the PRIVATE CoreGraphics class CGVirtualDisplay.
/// The private classes are looked up at runtime with NSClassFromString, so the app
/// still launches if a future macOS removes them: `isSupported` then returns NO.
/// The virtual display exists only while this object is alive (and DisplayLab is running).
@interface DLVirtualDisplay : NSObject

@property (class, readonly) BOOL isSupported;
@property (readonly) CGDirectDisplayID displayID;

- (nullable instancetype)initWithName:(NSString *)name
                        maxPixelsWide:(unsigned int)maxPixelsWide
                        maxPixelsHigh:(unsigned int)maxPixelsHigh
                    sizeInMillimeters:(CGSize)sizeInMillimeters
                           modeWidths:(NSArray<NSNumber *> *)modeWidths
                          modeHeights:(NSArray<NSNumber *> *)modeHeights
                          refreshRate:(double)refreshRate
                                hiDPI:(BOOL)hiDPI
                             vendorID:(unsigned int)vendorID
                            productID:(unsigned int)productID;

- (instancetype)init NS_UNAVAILABLE;

/// Removes the virtual display.
- (void)invalidate;

@end

NS_ASSUME_NONNULL_END
