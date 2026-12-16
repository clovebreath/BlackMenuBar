#import <Cocoa/Cocoa.h>
#import <ServiceManagement/ServiceManagement.h>
static NSString *localized(NSString *zh, NSString *en) {
    NSString *choice=[NSUserDefaults.standardUserDefaults stringForKey:@"Language"];
    if (!choice.length) choice=NSLocale.preferredLanguages.firstObject;
    return [choice hasPrefix:@"zh"] ? zh : en;
}

#import "Wallpaper.h"

// AppKit otherwise pushes windows below the menu bar when their level is lower.
@interface BackgroundWindow : NSWindow @end
@implementation BackgroundWindow
- (NSRect)constrainFrameRect:(NSRect)frame toScreen:(NSScreen *)screen { return frame; }
@end

@interface Bar : NSObject
@property NSWindow *background;
@end
@implementation Bar
- (void)stop { [self.background orderOut:nil]; }
- (void)start:(NSScreen *)screen height:(CGFloat)h {
    NSRect frame=screen.frame;
    frame.origin.y=NSMaxY(frame)-h;
    frame.size.height=h;
    NSWindow *back=[[BackgroundWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    back.level=NSMainMenuWindowLevel-1;
    back.ignoresMouseEvents=YES;
    back.hasShadow=NO;
    back.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorStationary|NSWindowCollectionBehaviorIgnoresCycle;
    back.backgroundColor=NSColor.blackColor;
    self.background=back;
    [back orderFrontRegardless];
}
@end

@interface App : NSObject <NSApplicationDelegate,NSMenuDelegate>
@property NSStatusItem *item;
@property NSMutableArray<Bar *> *bars;
@property BOOL paused;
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
    if (self.paused) return;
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
    if ([ids isEqual:self.ids]) return;
    [self clear];
    self.ids=ids;
    for (NSScreen *screen in NSScreen.screens) {
        if ([NSUserDefaults.standardUserDefaults boolForKey:@"MainOnly"] && screen!=NSScreen.screens.firstObject) continue;
        CGFloat h=[heights[screen.deviceDescription[@"NSScreenNumber"]] doubleValue];
        if (!h) continue;
        Bar *bar=[Bar new];
        [self.bars addObject:bar];
        [bar start:screen height:h];
    }
}
- (void)updateStatus {
    NSString *symbol=@"menubar.rectangle";
    NSString *state=localized(@"等待菜单栏",@"Waiting for menu bar");
    if (self.paused) {
        symbol=@"pause.circle";
        state=localized(@"已暂停",@"Paused");
    } else if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency) {
        symbol=@"exclamationmark.circle";
        state=localized(@"请关闭降低透明度",@"Turn off Reduce Transparency");
    } else if (self.bars.count) {
        state=localized(@"原生背景",@"Native backdrop");
    }
    if ([self.state isEqual:state]) return;
    self.state=state;
    NSImage *image=[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:@"BlackMenuBar"];
    self.item.button.image=image;
    self.item.button.title=image?@"":@"BM";
    self.item.button.toolTip=[@"BlackMenuBar · " stringByAppendingString:state];
}
- (void)tick {
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency) {
        if (self.bars.count) [self clear];
    } else if (!self.paused) [self refresh];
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
- (void)wallpaper:(NSMenuItem *)sender {
    NSScreen *screen=sender.representedObject;
    if ([NSScreen.screens containsObject:screen]) changeWallpaper(screen);
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    [self updateStatus];
    NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    [menu addItem:[NSMenuItem sectionHeaderWithTitle:[NSString stringWithFormat:@"BlackMenuBar %@  ·  %@",version,self.state]]];
    [self add:self.paused?localized(@"恢复纯黑菜单栏",@"Resume Black Menu Bar"):localized(@"暂停纯黑菜单栏",@"Pause Black Menu Bar") action:@selector(toggle:) symbol:self.paused?@"play.fill":@"pause.fill"];
    if (!self.paused)
        [self add:localized(@"重新连接显示器",@"Reconnect Displays") action:@selector(reconnect:) symbol:@"arrow.clockwise"];
    [menu addItem:NSMenuItem.separatorItem];
    SMAppServiceStatus status=SMAppService.mainAppService.status;
    NSMenuItem *login=[self add:status==SMAppServiceStatusRequiresApproval?localized(@"登录时自动启动（待批准）…",@"Open at Login (Approval Needed)…"):localized(@"登录时自动启动",@"Open at Login") action:@selector(login:) symbol:nil];
    login.state=status==SMAppServiceStatusEnabled?NSControlStateValueOn:
        (status==SMAppServiceStatusRequiresApproval?NSControlStateValueMixed:NSControlStateValueOff);
    NSMenuItem *mainOnly=[self add:localized(@"仅在主显示器启用",@"Main Display Only") action:@selector(toggleOption:) symbol:nil];
    mainOnly.representedObject=@"MainOnly";
    mainOnly.state=[NSUserDefaults.standardUserDefaults boolForKey:@"MainOnly"];
    for (NSScreen *screen in NSScreen.screens) {
        NSURL *url=[NSWorkspace.sharedWorkspace desktopImageURLForScreen:screen];
        BOOL restore=isCopy(url,[NSUserDefaults.standardUserDefaults dictionaryForKey:url.path ?: @""]);
        if (!restore && (self.paused || NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency ||
            (mainOnly.state && screen!=NSScreen.screens.firstObject))) continue;
        NSString *title=restore?localized(@"恢复原墙纸",@"Restore Original Wallpaper"):
            localized(@"浅色墙纸白字辅助…",@"White Text for Light Wallpaper…");
        if (NSScreen.screens.count>1) title=[title stringByAppendingFormat:@" · %@",screen.localizedName];
        [self add:title action:@selector(wallpaper:) symbol:@"photo"].representedObject=screen;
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
