#import "VirtualDisplayBridge.h"

// Selectors of the private classes (CoreGraphics, macOS 11+). Declared as protocols so that
// no private class symbol is referenced at link time.
@protocol DLPrivateVirtualDisplayMode <NSObject>
- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(double)refreshRate;
@end

@protocol DLPrivateVirtualDisplaySettings <NSObject>
@property (retain, nonatomic) NSArray *modes;
@property (nonatomic) unsigned int hiDPI;
@end

@protocol DLPrivateVirtualDisplayDescriptor <NSObject>
@property (retain, nonatomic) NSString *name;
@property (nonatomic) unsigned int maxPixelsWide;
@property (nonatomic) unsigned int maxPixelsHigh;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) unsigned int serialNum;
@property (nonatomic) unsigned int productID;
@property (nonatomic) unsigned int vendorID;
@property (copy, nonatomic) void (^terminationHandler)(id, id);
- (void)setDispatchQueue:(dispatch_queue_t)queue;
@end

@protocol DLPrivateVirtualDisplay <NSObject>
- (instancetype)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
@property (readonly, nonatomic) CGDirectDisplayID displayID;
@end

@implementation DLVirtualDisplay {
    id<DLPrivateVirtualDisplay> _display;
}

+ (BOOL)isSupported {
    return NSClassFromString(@"CGVirtualDisplay") != nil
        && NSClassFromString(@"CGVirtualDisplayDescriptor") != nil
        && NSClassFromString(@"CGVirtualDisplaySettings") != nil
        && NSClassFromString(@"CGVirtualDisplayMode") != nil;
}

- (nullable instancetype)initWithName:(NSString *)name
                        maxPixelsWide:(unsigned int)maxPixelsWide
                        maxPixelsHigh:(unsigned int)maxPixelsHigh
                    sizeInMillimeters:(CGSize)sizeInMillimeters
                           modeWidths:(NSArray<NSNumber *> *)modeWidths
                          modeHeights:(NSArray<NSNumber *> *)modeHeights
                          refreshRate:(double)refreshRate
                                hiDPI:(BOOL)hiDPI
                             vendorID:(unsigned int)vendorID
                            productID:(unsigned int)productID {
    if (![DLVirtualDisplay isSupported] || modeWidths.count != modeHeights.count) {
        return nil;
    }
    self = [super init];
    if (!self) {
        return nil;
    }

    id<DLPrivateVirtualDisplayDescriptor> descriptor =
        (id<DLPrivateVirtualDisplayDescriptor>)[[NSClassFromString(@"CGVirtualDisplayDescriptor") alloc] init];
    [descriptor setDispatchQueue:dispatch_get_main_queue()];
    descriptor.name = name;
    descriptor.maxPixelsWide = maxPixelsWide;
    descriptor.maxPixelsHigh = maxPixelsHigh;
    descriptor.sizeInMillimeters = sizeInMillimeters;
    descriptor.vendorID = vendorID;
    descriptor.productID = productID;
    descriptor.serialNum = 1;
    descriptor.terminationHandler = ^(id first, id second) {};

    id<DLPrivateVirtualDisplay> display =
        (id<DLPrivateVirtualDisplay>)[(id<DLPrivateVirtualDisplay>)[NSClassFromString(@"CGVirtualDisplay") alloc]
                                      initWithDescriptor:descriptor];
    if (display == nil || display.displayID == kCGNullDirectDisplay) {
        return nil;
    }

    NSMutableArray *modes = [NSMutableArray arrayWithCapacity:modeWidths.count];
    for (NSUInteger i = 0; i < modeWidths.count; i++) {
        id mode = [(id<DLPrivateVirtualDisplayMode>)[NSClassFromString(@"CGVirtualDisplayMode") alloc]
                   initWithWidth:modeWidths[i].unsignedIntegerValue
                          height:modeHeights[i].unsignedIntegerValue
                     refreshRate:refreshRate];
        if (mode != nil) {
            [modes addObject:mode];
        }
    }

    id<DLPrivateVirtualDisplaySettings> settings =
        (id<DLPrivateVirtualDisplaySettings>)[[NSClassFromString(@"CGVirtualDisplaySettings") alloc] init];
    settings.hiDPI = hiDPI ? 1 : 0;
    settings.modes = modes;

    if (![display applySettings:settings]) {
        return nil;
    }
    _display = display;
    return self;
}

- (CGDirectDisplayID)displayID {
    return _display != nil ? _display.displayID : kCGNullDirectDisplay;
}

- (void)invalidate {
    _display = nil;
}

@end
