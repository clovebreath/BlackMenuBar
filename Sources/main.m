#import <Cocoa/Cocoa.h>
#import <ServiceManagement/ServiceManagement.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <CoreVideo/CoreVideo.h>

static NSString *localized(NSString *zh, NSString *en) {
    NSString *choice=[NSUserDefaults.standardUserDefaults stringForKey:@"Language"];
    if (!choice.length) choice=NSLocale.preferredLanguages.firstObject;
    return [choice hasPrefix:@"zh"] ? zh : en;
}

// AppKit otherwise pushes windows below the menu bar when their level is lower.
@interface BackgroundWindow : NSWindow @end
@implementation BackgroundWindow
- (NSRect)constrainFrameRect:(NSRect)frame toScreen:(NSScreen *)screen { return frame; }
@end

static BOOL colored(const uint8_t *p) {
    return MAX(MAX(p[0],p[1]),p[2])-MIN(MIN(p[0],p[1]),p[2])>45;
}

// Use the most common shade in each short section as the background.
// Leave saturated system indicators and colored status items recognizable.
static void monochrome(uint8_t *pixels, size_t width, size_t height, size_t stride) {
    // Keep the white glyphs enclosed by colored status badges in their original color.
    uint8_t *badge=calloc(width*height,1);
    if (!badge) return;
    for (size_t x=0;x<width;x++) {
        size_t first=height,last=0;
        for (size_t y=0;y<height;y++) {
            if (colored(pixels+y*stride+x*4)) {
                first=MIN(first,y);
                last=y;
            }
        }
        if (first<last && last-first>=height/3)
            for (size_t y=first;y<=last;y++) badge[y*width+x]=1;
    }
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
                if (badge[y*width+x] || colored(p)) continue;
                int range=MAX(64,l>base?255-base:base);
                int value=MAX(0,abs(l-base)-10)*300/(range-10);
                p[0]=p[1]=p[2]=MIN(255,value);
                p[3]=255;
            }
        }
    }
    free(badge);
}

@interface Bar : NSObject <SCStreamOutput,SCStreamDelegate>
@property NSWindow *window, *background;
@property SCStream *stream;
@property BOOL stopped;
@end

@implementation Bar
- (void)stop {
    self.stopped=YES;
    [self.window orderOut:nil];
    [self.background orderOut:nil];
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
    NSWindow *back=[[BackgroundWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    back.level=NSMainMenuWindowLevel-1;
    back.ignoresMouseEvents=YES;
    back.hasShadow=NO;
    back.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorStationary|NSWindowCollectionBehaviorIgnoresCycle;
    back.backgroundColor=display?NSColor.grayColor:NSColor.blackColor;
    self.background=back;
    [back orderFrontRegardless];
    if (!display) return;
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
    config.minimumFrameInterval=CMTimeMake(1,[NSUserDefaults.standardUserDefaults boolForKey:@"PowerSaving"]?8:20);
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

@interface App : NSObject <NSApplicationDelegate,NSMenuDelegate>
@property NSStatusItem *item;
@property NSMutableArray<Bar *> *bars;
@property BOOL paused, busy, authorized, native;
@property NSString *state;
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
    NSMutableDictionary *heights=[NSMutableDictionary dictionary];
    NSArray *list=CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly,kCGNullWindowID));
    for (NSDictionary *info in list) {
        int level=[info[(__bridge id)kCGWindowLayer] intValue];
        if (level!=NSMainMenuWindowLevel) continue;
        CGRect bounds;
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)info[(__bridge id)kCGWindowBounds], &bounds)) continue;
        for (NSScreen *screen in NSScreen.screens) {
            CGRect display=CGDisplayBounds([screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue]);
            if (CGRectIntersectsRect(display,bounds) && fabs(bounds.origin.y-display.origin.y)<1 &&
                bounds.size.width>=display.size.width-1 && bounds.size.height>=16 && bounds.size.height<=80) {
                [ids addObject:info[(__bridge id)kCGWindowNumber]];
                heights[screen.deviceDescription[@"NSScreenNumber"]]=@(bounds.size.height);
            }
        }
    }
    for (Bar *bar in self.bars) if (bar.stopped) self.ids=nil;
    if ([ids isEqual:self.ids]) return;
    if (self.native) {
        [self clear];
        self.ids=ids;
        for (NSScreen *screen in NSScreen.screens) {
            if ([NSUserDefaults.standardUserDefaults boolForKey:@"MainOnly"] && screen!=NSScreen.screens.firstObject) continue;
            CGFloat h=[heights[screen.deviceDescription[@"NSScreenNumber"]] doubleValue];
            if (!h) continue;
            Bar *bar=[Bar new];
            [self.bars addObject:bar];
            [bar start:screen display:nil height:h];
        }
        return;
    }
    self.busy=YES;
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content,NSError *error){
        dispatch_async(dispatch_get_main_queue(), ^{
            self.busy=NO;
            if (self.paused || self.native || !self.authorized) return;
            [self clear];
            if (error) { NSLog(@"%@",error); return; }
            self.ids=ids;
            if (ids.count == 0) return;
            for (NSScreen *screen in NSScreen.screens) {
                if ([NSUserDefaults.standardUserDefaults boolForKey:@"MainOnly"] && screen!=NSScreen.screens.firstObject) continue;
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
- (void)updateStatus {
    NSString *symbol=@"menubar.rectangle";
    NSString *state=localized(@"等待菜单栏",@"Waiting for menu bar");
    if (self.paused) {
        symbol=@"pause.circle";
        state=localized(@"已暂停",@"Paused");
    } else if (!self.native && !self.authorized) {
        symbol=@"exclamationmark.circle";
        state=localized(@"需要屏幕录制权限",@"Screen recording permission needed");
    } else {
        NSUInteger active=0;
        for (Bar *bar in self.bars)
            if (!bar.stopped && (self.native || bar.window.alphaValue==1)) active++;
        if (active) state=[NSString stringWithFormat:localized(@"%@ · %lu 块屏幕",active==1?@"%@ · %lu display":@"%@ · %lu displays"),self.native?localized(@"原生背景",@"Native backdrop"):localized(@"兼容模式",@"Compatibility mode"),(unsigned long)active];
        else if (self.busy || self.bars.count) state=localized(@"正在连接菜单栏",@"Connecting to menu bar");
    }
    if ([self.state isEqual:state]) return;
    self.state=state;
    NSImage *image=[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:@"BlackMenuBar"];
    self.item.button.image=image;
    self.item.button.title=image?@"":@"BM";
    self.item.button.toolTip=[@"BlackMenuBar · " stringByAppendingString:state];
}
- (void)tick {
    BOOL native=NO;
    if (@available(macOS 26.0,*)) {
        native=!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency &&
            ![NSUserDefaults.standardUserDefaults boolForKey:@"ForceCapture"];
    }
    if (native!=self.native) {
        [self clear];
        self.native=native;
        self.authorized=NO;
    }
    if (self.native && !self.paused) [self refresh];
    else if (!self.paused) {
        if (!self.authorized || !self.bars.count || self.bars.firstObject.stopped)
            self.authorized=CGPreflightScreenCaptureAccess();
        if (self.authorized) [self refresh];
        else if (self.bars.count) [self clear];
    }
    [self updateStatus];
}
- (void)toggle:(id)sender {
    self.paused=!self.paused;
    [NSUserDefaults.standardUserDefaults setBool:self.paused forKey:@"Paused"];
    [self clear];
    [self tick];
}
- (void)toggleOption:(NSMenuItem *)sender {
    NSString *key=sender.representedObject;
    NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
    [prefs setBool:![prefs boolForKey:key] forKey:key];
    [self clear];
    [self tick];
}
- (void)login:(id)sender {
    SMAppService *service=SMAppService.mainAppService;
    if (service.status==SMAppServiceStatusRequiresApproval) {
        [SMAppService openSystemSettingsLoginItems];
        return;
    }
    NSError *error=nil;
    BOOL enabling=service.status!=SMAppServiceStatusEnabled;
    BOOL ok=enabling?[service registerAndReturnError:&error]:[service unregisterAndReturnError:&error];
    if (!ok) {
        NSAlert *alert=[NSAlert new];
        alert.messageText=enabling?localized(@"无法开启登录时自动启动",@"Could not enable Open at Login"):localized(@"无法关闭登录时自动启动",@"Could not disable Open at Login");
        alert.informativeText=[NSString stringWithFormat:localized(@"请将 BlackMenuBar 放入「应用程序」文件夹后重试，或前往系统登录项检查。\n%@",@"Move BlackMenuBar to Applications and try again, or check Login Items in System Settings.\n%@"),error.localizedDescription ?: @""];
        [alert addButtonWithTitle:localized(@"打开登录项",@"Open Login Items")];
        [alert addButtonWithTitle:localized(@"取消",@"Cancel")];
        if ([alert runModal]==NSAlertFirstButtonReturn) [SMAppService openSystemSettingsLoginItems];
    } else if (service.status==SMAppServiceStatusRequiresApproval) {
        [SMAppService openSystemSettingsLoginItems];
    }
}
- (void)authorize:(id)sender {
    if (!CGPreflightScreenCaptureAccess() && !CGRequestScreenCaptureAccess())
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"]];
    [self tick];
}
- (void)reconnect:(id)sender {
    [self clear];
    [self tick];
}
- (NSMenuItem *)add:(NSString *)title action:(SEL)action symbol:(NSString *)symbol {
    NSMenuItem *entry=[self.item.menu addItemWithTitle:title action:action keyEquivalent:@""];
    entry.target=self;
    if (symbol) entry.image=[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
    return entry;
}
- (void)chooseLanguage:(NSMenuItem *)sender {
    [NSUserDefaults.standardUserDefaults setObject:sender.representedObject forKey:@"Language"];
    [self updateStatus];
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    [self updateStatus];
    NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    [menu addItem:[NSMenuItem sectionHeaderWithTitle:[NSString stringWithFormat:@"BlackMenuBar %@  ·  %@",version,self.state]]];
    if (!self.native && !self.authorized && !self.paused)
        [self add:localized(@"允许屏幕录制…",@"Allow Screen Recording…") action:@selector(authorize:) symbol:@"lock.open"];
    [self add:self.paused?localized(@"恢复纯黑菜单栏",@"Resume Black Menu Bar"):localized(@"暂停纯黑菜单栏",@"Pause Black Menu Bar") action:@selector(toggle:) symbol:self.paused?@"play.fill":@"pause.fill"];
    if ((self.native || self.authorized) && !self.paused)
        [self add:localized(@"重新连接显示器",@"Reconnect Displays") action:@selector(reconnect:) symbol:@"arrow.clockwise"];
    [menu addItem:NSMenuItem.separatorItem];
    SMAppServiceStatus status=SMAppService.mainAppService.status;
    NSMenuItem *login=[self add:status==SMAppServiceStatusRequiresApproval?localized(@"登录时自动启动（待批准）…",@"Open at Login (Approval Needed)…"):localized(@"登录时自动启动",@"Open at Login") action:@selector(login:) symbol:nil];
    login.state=status==SMAppServiceStatusEnabled?NSControlStateValueOn:
        (status==SMAppServiceStatusRequiresApproval?NSControlStateValueMixed:NSControlStateValueOff);
    if (@available(macOS 26.0,*)) {
        if (!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency) {
            NSMenuItem *force=[self add:localized(@"使用兼容模式（需要录屏）",@"Compatibility Mode (Uses Screen Recording)") action:@selector(toggleOption:) symbol:nil];
            force.representedObject=@"ForceCapture";
            force.state=!self.native;
            force.toolTip=localized(@"系统文字为黑色或菜单栏不透明时启用",@"Use when text is dark or the menu bar is opaque");
        }
    }
    for (NSArray *option in @[@[@"MainOnly",localized(@"仅在主显示器启用",@"Main Display Only"),localized(@"关闭后应用到所有显示器",@"Turn off to use all displays")],
                              @[@"PowerSaving",localized(@"节能模式",@"Low Power Mode"),localized(@"将最高刷新率从 20 帧/秒降至 8 帧/秒",@"Reduce the frame rate limit from 20 to 8 fps")]]) {
        if (self.native && [option[0] isEqual:@"PowerSaving"]) continue;
        NSMenuItem *entry=[self add:option[1] action:@selector(toggleOption:) symbol:nil];
        entry.representedObject=option[0];
        entry.toolTip=option[2];
        entry.state=[NSUserDefaults.standardUserDefaults boolForKey:option[0]];
    }
    NSMenu *languages=[NSMenu new];
    NSString *choice=[NSUserDefaults.standardUserDefaults stringForKey:@"Language"] ?: @"";
    for (NSArray *pair in @[@[@"",localized(@"跟随系统",@"System Default")],@[@"zh-Hans",@"简体中文"],@[@"en",@"English"]]) {
        NSMenuItem *entry=[languages addItemWithTitle:pair[1] action:@selector(chooseLanguage:) keyEquivalent:@""];
        entry.target=self;
        entry.representedObject=pair[0];
        entry.state=[choice isEqual:pair[0]];
    }
    [self add:localized(@"语言",@"Language") action:NULL symbol:@"globe"].submenu=languages;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:localized(@"退出 BlackMenuBar",@"Quit BlackMenuBar") action:@selector(terminate:) keyEquivalent:@"q"];
}
- (void)applicationDidChangeScreenParameters:(NSNotification *)note {
    if (self.item) [self reconnect:nil];
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    [self.item.button performClick:nil];
    return NO;
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    self.bars=[NSMutableArray array];
    self.paused=[NSUserDefaults.standardUserDefaults boolForKey:@"Paused"];
    self.item=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    self.item.autosaveName=@"BlackMenuBar";
    self.item.menu=[NSMenu new];
    self.item.menu.delegate=self;
    [self tick];
    [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer){ [self tick]; }];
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
