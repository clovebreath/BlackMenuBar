#import <Cocoa/Cocoa.h>
int main(void) {
    for (int size=16; size<=512; size*=2) {
        if (size==64) continue;
        for (int scale=1; scale<=2; scale++) {
            @autoreleasepool {
                int n=size*scale;
                NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil pixelsWide:n pixelsHigh:n bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
                NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
                NSAffineTransform *t=[NSAffineTransform transform];
                [t scaleBy:n/1024.]; [t concat];
                NSBezierPath *tile=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(100,100,824,824) xRadius:186 yRadius:186];
                [[NSColor colorWithWhite:0.07 alpha:1] setFill]; [tile fill];
                [NSColor.whiteColor setFill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(202,285,620,454) xRadius:58 yRadius:58] fill];
                [NSColor.blackColor setFill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(224,575,576,142) xRadius:38 yRadius:38] fill];
                NSRectFill(NSMakeRect(224,570,576,70));
                [NSColor.whiteColor setFill];
                for (int i=0;i<3;i++) [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(273+i*72,620,46,46)] fill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(618,620,128,46) xRadius:23 yRadius:23] fill];
                NSString *path=[NSString stringWithFormat:@".build/AppIcon.iconset/icon_%dx%d%@.png",size,size,scale==2?@"@2x":@""];
                [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES];
            }
        }
    }
}
