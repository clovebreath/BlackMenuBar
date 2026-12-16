#import <Cocoa/Cocoa.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <CoreVideo/CoreVideo.h>

// Use the most common shade in each short section as the background.
// Leave saturated system indicators and colored status items recognizable.
static void monochrome(uint8_t *pixels, size_t width, size_t height, size_t stride) {
    for (size_t start=0; start<width; start+=128) {
        size_t end=MIN(width,start+128);
        int count[256]={0}, base=0;
        for (size_t y=0; y<height; y++) {
            uint8_t *p=pixels+y*stride+start*4;
            for (size_t x=start; x<end; x++,p+=4) {
                int l=(p[0]+2*p[1]+p[2])/4;
                if (++count[l]>count[base]) base=l;
            }
        }
        for (size_t y=0; y<height; y++) {
            uint8_t *p=pixels+y*stride+start*4;
            for (size_t x=start; x<end; x++,p+=4) {
                int l=(p[0]+2*p[1]+p[2])/4;
                if (MAX(MAX(p[0],p[1]),p[2])-MIN(MIN(p[0],p[1]),p[2])>45 && abs(l-base)>20) continue;
                int range=MAX(64,l>base?255-base:base);
                int value=MAX(0,abs(l-base)-10)*300/(range-10);
                p[0]=p[1]=p[2]=MIN(255,value);
                p[3]=255;
            }
        }
    }
}

@interface Bar : NSObject <SCStreamOutput,SCStreamDelegate>
@property NSWindow *window;
@property SCStream *stream;
@property BOOL stopped;
@end

@implementation Bar
- (void)stop {
    self.stopped=YES;
    [self.window orderOut:nil];
    [self.stream stopCaptureWithCompletionHandler:nil];
    self.stream=nil;
}
- (void)stream:(SCStream *)stream didStopWithError:(NSError *)error {
    dispatch_async(dispatch_get_main_queue(), ^{ [self stop]; });
}
- (void)stream:(SCStream *)stream didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type {
    if (self.stopped || !CMSampleBufferIsValid(sample)) return;
    NSArray *attachments=(__bridge NSArray *)CMSampleBufferGetSampleAttachmentsArray(sample,NO);
    if ([attachments.firstObject[SCStreamFrameInfoStatus] integerValue]!=SCFrameStatusComplete) return;
    CVPixelBufferRef buffer=CMSampleBufferGetImageBuffer(sample);
    if (!buffer || CVPixelBufferLockBaseAddress(buffer,kCVPixelBufferLock_ReadOnly)) return;
    size_t width=CVPixelBufferGetWidth(buffer), height=CVPixelBufferGetHeight(buffer);
    size_t stride=CVPixelBufferGetBytesPerRow(buffer);
    NSMutableData *data=[NSMutableData dataWithBytes:CVPixelBufferGetBaseAddress(buffer) length:stride*height];
    CVPixelBufferUnlockBaseAddress(buffer,kCVPixelBufferLock_ReadOnly);
    monochrome(data.mutableBytes,width,height,stride);
    CGDataProviderRef provider=CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGImageRef image=CGImageCreate(width,height,8,32,stride,space,kCGBitmapByteOrder32Little|kCGImageAlphaNoneSkipFirst,provider,NULL,NO,0);
    self.window.contentView.layer.contents=(__bridge id)image;
    CGImageRelease(image);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(provider);
    if (self.window.alphaValue<1) self.window.alphaValue=1;
}
- (void)start:(NSScreen *)screen display:(SCDisplay *)display height:(CGFloat)h {
    NSRect frame=screen.frame;
    frame.origin.y=NSMaxY(frame)-h;
    frame.size.height=h;
    NSWindow *w=[[NSWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    w.level=NSStatusWindowLevel+1;
    w.ignoresMouseEvents=YES;
    w.hasShadow=NO;
    w.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorStationary|NSWindowCollectionBehaviorIgnoresCycle;
    w.backgroundColor=NSColor.blackColor;
    w.contentView.wantsLayer=YES;
    w.contentView.layer.contentsScale=screen.backingScaleFactor;
    self.window=w;
    // Resolve the actual overlay window before capture to prevent visual feedback.
    w.alphaValue=0.02;
    [w orderFrontRegardless];
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:NO completionHandler:^(SCShareableContent *content,NSError *error){
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.stopped) return;
            for (SCWindow *window in content.windows) {
                if (window.windowID==w.windowNumber) {
                    [self capture:display excluding:window screen:screen];
                    return;
                }
            }
            [self stop];
        });
    }];
}
- (void)capture:(SCDisplay *)display excluding:(SCWindow *)window screen:(NSScreen *)screen {
    NSRect frame=self.window.frame;
    CGFloat h=frame.size.height;
    SCContentFilter *filter=[[SCContentFilter alloc] initWithDisplay:display excludingWindows:@[window]];
    filter.includeMenuBar=YES;
    SCStreamConfiguration *config=[SCStreamConfiguration new];
    config.sourceRect=CGRectMake(0,0,frame.size.width,h);
    config.width=frame.size.width*screen.backingScaleFactor;
    config.height=h*screen.backingScaleFactor;
    config.pixelFormat=kCVPixelFormatType_32BGRA;
    config.showsCursor=NO;
    config.capturesAudio=NO;
    config.minimumFrameInterval=CMTimeMake(1,20);
    self.stream=[[SCStream alloc] initWithFilter:filter configuration:config delegate:self];
    NSError *error=nil;
    if (![self.stream addStreamOutput:self type:SCStreamOutputTypeScreen sampleHandlerQueue:dispatch_get_main_queue() error:&error]) {
        [self stop]; return;
    }
    [self.stream startCaptureWithCompletionHandler:^(NSError *e){
        if (e) dispatch_async(dispatch_get_main_queue(), ^{ NSLog(@"%@",e); [self stop]; });
    }];
}
@end

@interface App : NSObject <NSApplicationDelegate>
@property NSStatusItem *item;
@property NSMutableArray<Bar *> *bars;
@property BOOL paused, busy;
@property NSSet *ids;
@end
@implementation App
- (void)clear {
    for (Bar *bar in self.bars) [bar stop];
    [self.bars removeAllObjects];
    self.ids=nil;
}
- (void)refresh {
    if (self.paused || self.busy) return;
    NSMutableSet *ids=[NSMutableSet set];
    NSArray *list=CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly,kCGNullWindowID));
    for (NSDictionary *info in list) {
        int level=[info[(__bridge id)kCGWindowLayer] intValue];
        if (level!=NSMainMenuWindowLevel) continue;
        CGRect bounds;
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)info[(__bridge id)kCGWindowBounds], &bounds)) continue;
        for (NSScreen *screen in NSScreen.screens) {
            CGRect display=CGDisplayBounds([screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue]);
            if (CGRectIntersectsRect(display,bounds) && fabs(bounds.origin.y-display.origin.y)<1)
                [ids addObject:info[(__bridge id)kCGWindowNumber]];
        }
    }
    for (Bar *bar in self.bars) if (bar.stopped) self.ids=nil;
    if ([ids isEqual:self.ids]) return;
    self.busy=YES;
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content,NSError *error){
        dispatch_async(dispatch_get_main_queue(), ^{
            self.busy=NO;
            if (self.paused) return;
            [self clear];
            if (error) { NSLog(@"%@",error); return; }
            self.ids=ids;
            if (ids.count == 0) return;
            for (NSScreen *screen in NSScreen.screens) {
                for (SCDisplay *display in content.displays) {
                    if (display.displayID!=[screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue]) continue;
                    CGFloat h=0;
                    for (SCWindow *win in content.windows) {
                        if (![ids containsObject:@(win.windowID)] || !CGRectIntersectsRect(win.frame,display.frame)) continue;
                        if (win.windowLayer==NSMainMenuWindowLevel && win.frame.size.width>=display.frame.size.width-1 &&
                            fabs(win.frame.origin.y-display.frame.origin.y)<1) h=win.frame.size.height;
                    }
                    if (h<16 || h>80) continue;
                    Bar *bar=[Bar new];
                    [self.bars addObject:bar];
                    [bar start:screen display:display height:h];
                }
            }
            // A display change may precede the updated ScreenCaptureKit window list.
            if (!self.bars.count) self.ids=nil;
        });
    }];
}
- (void)toggle:(NSMenuItem *)sender {
    self.paused=!self.paused;
    sender.title=self.paused?@"启用纯黑菜单栏":@"暂停纯黑菜单栏";
    [self clear]; [self refresh];
}
- (void)applicationDidChangeScreenParameters:(NSNotification *)note { [self clear]; [self refresh]; }
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    self.bars=[NSMutableArray array];
    self.item=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    self.item.button.image=[NSImage imageWithSystemSymbolName:@"menubar.rectangle" accessibilityDescription:@"OldSchool"];
    NSMenu *menu=[NSMenu new];
    [menu addItemWithTitle:@"OldSchool" action:nil keyEquivalent:@""];
    [menu addItemWithTitle:@"暂停纯黑菜单栏" action:@selector(toggle:) keyEquivalent:@""].target=self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"退出 OldSchool" action:@selector(terminate:) keyEquivalent:@"q"];
    self.item.menu=menu;
    if (!CGPreflightScreenCaptureAccess() && !CGRequestScreenCaptureAccess()) {
        NSAlert *alert=[NSAlert new];
        alert.messageText=@"OldSchool 需要屏幕录制权限";
        alert.informativeText=@"请在系统设置 → 隐私与安全性 → 屏幕与系统音频录制中允许 OldSchool，然后重新打开应用。仅在本机处理菜单栏，不保存或上传画面。";
        [alert runModal]; [NSApp terminate:nil]; return;
    }
    [self refresh];
    [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer){ [self refresh]; }];
}
@end
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        App *delegate=[App new];
        NSApp.delegate=delegate;
        [NSApp run];
    }
}
