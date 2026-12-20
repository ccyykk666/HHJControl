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

CALayer *MotusSoftTopBlurLayer(void) {
    Class<MapFilterFactory> factory = NSClassFromString(@"CAFilter");
    Class backdrop = NSClassFromString(@"CABackdropLayer");
    if (![backdrop isSubclassOfClass:CALayer.class] ||
        ![(Class)factory respondsToSelector:@selector(filterWithType:)]) return nil;

    @try {
        NSObject *filter = [factory filterWithType:@"variableBlur"];
        if (!filter) return nil;

        const size_t width = 4;
        const size_t height = 256;
        uint8_t pixels[width * height * 4];
        // Top 70% full blur, bottom 30% cubic smoothstep ramp to 0 (no Mach band seam).
        for (size_t y = 0; y < height; y++) {
            double fracFromTop = (double)y / (double)(height - 1);
            double alpha;
            if (fracFromTop <= 0.68) {
                alpha = 1.0;
            } else {
                double t = (fracFromTop - 0.68) / 0.32;
                double s = t * t * (3.0 - 2.0 * t);
                alpha = 1.0 - s;
            }
            uint8_t a = (uint8_t)llround(fmax(0.0, fmin(1.0, alpha)) * 255.0);
            for (size_t x = 0; x < width; x++) {
                size_t idx = (y * width + x) * 4;
                pixels[idx + 0] = 0;
                pixels[idx + 1] = 0;
                pixels[idx + 2] = 0;
                pixels[idx + 3] = a;
            }
        }

        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(
            pixels,
            width,
            height,
            8,
            width * 4,
            cs,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big
        );
        CGColorSpaceRelease(cs);
        if (!ctx) return nil;
        CGImageRef mask = CGBitmapContextCreateImage(ctx);
        CGContextRelease(ctx);
        if (!mask) return nil;

        [filter setValue:CFBridgingRelease(mask) forKey:@"inputMaskImage"];
        [filter setValue:@12 forKey:@"inputRadius"];
        [filter setValue:@YES forKey:@"inputNormalizeEdges"];
        CALayer *layer = [backdrop layer];
        layer.filters = @[filter];
        return layer;
    } @catch (NSException *exception) {
        return nil;
    }
}
