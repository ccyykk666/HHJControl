#import "MapBlur.h"
#import <CoreImage/CoreImage.h>

@protocol MapFilterFactory
+ (id)filterWithType:(NSString *)type;
@end

CALayer *MotusMapBlurLayer(void) {
    Class<MapFilterFactory> factory = NSClassFromString(@"CAFilter");
    Class backdrop = NSClassFromString(@"CABackdropLayer");
    if (![backdrop isSubclassOfClass:CALayer.class] ||
        ![(Class)factory respondsToSelector:@selector(filterWithType:)]) return nil;

    // Private filter keys can change independently of the class name.
    @try {
        NSObject *filter = [factory filterWithType:@"variableBlur"];
        if (!filter) return nil;
        CIFilter *gradient = [CIFilter filterWithName:@"CILinearGradient"];
        [gradient setValue:[CIVector vectorWithX:0 Y:192] forKey:@"inputPoint0"];
        [gradient setValue:[CIVector vectorWithX:0 Y:0] forKey:@"inputPoint1"];
        [gradient setValue:[CIColor colorWithRed:0 green:0 blue:0 alpha:1] forKey:@"inputColor0"];
        [gradient setValue:[CIColor colorWithRed:0 green:0 blue:0 alpha:0] forKey:@"inputColor1"];
        CIImage *image = gradient.outputImage;
        if (!image) return nil;
        CGImageRef mask = [[CIContext contextWithOptions:nil] createCGImage:image
                                                                  fromRect:CGRectMake(0, 0, 8, 256)];
        if (!mask) return nil;
        [filter setValue:CFBridgingRelease(mask) forKey:@"inputMaskImage"];
        [filter setValue:@10 forKey:@"inputRadius"];
        [filter setValue:@YES forKey:@"inputNormalizeEdges"];
        CALayer *layer = [backdrop layer];
        layer.filters = @[filter];
        return layer;
    } @catch (NSException *exception) {
        return nil;
    }
}
