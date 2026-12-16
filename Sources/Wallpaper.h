// Render a new, screen-sized PNG from a wallpaper file. Never read screen pixels.
static NSData *wallpaperPNG(NSImage *image, NSInteger w, NSInteger h, NSInteger top) {
    NSSize size=image.size;
    if (size.width<=0 || size.height<=0 || w<=0 || h<=top || top<=0) return nil;
    NSBitmapImageRep *bitmap=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:w pixelsHigh:h bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
        isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    if (!bitmap) return nil;
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
    CGFloat scale=MAX(w/size.width,h/size.height);
    CGFloat dw=size.width*scale, dh=size.height*scale;
    [NSColor.blackColor setFill];
    NSRectFill(NSMakeRect(0,0,w,h));
    [image drawInRect:NSMakeRect((w-dw)/2,(h-dh)/2,dw,dh)
             fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
    [NSColor.blackColor setFill];
    NSRectFill(NSMakeRect(0,h-top,w,top));
    [NSGraphicsContext restoreGraphicsState];
    return [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

static BOOL isCopy(NSURL *current, NSDictionary *record) {
    NSString *path=record[@"copy"];
    return path && [current.URLByResolvingSymlinksInPath.path isEqual:
        [NSURL fileURLWithPath:path].URLByResolvingSymlinksInPath.path];
}

static void wallpaperError(NSString *message) {
    NSAlert *alert=[NSAlert new];
    alert.messageText=localized(@"无法调整墙纸",@"Could not update wallpaper");
    alert.informativeText=message;
    [alert runModal];
}

static void changeWallpaper(NSScreen *screen) {
    NSWorkspace *ws=NSWorkspace.sharedWorkspace;
    NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
    NSURL *current=[ws desktopImageURLForScreen:screen];
    NSDictionary *record=[prefs dictionaryForKey:current.path ?: @""];
    NSError *error=nil;
    if (isCopy(current,record)) {
        NSURL *original=[NSURL fileURLWithPath:record[@"original"]];
        NSDictionary *options=[NSKeyedUnarchiver unarchivedObjectOfClasses:
            [NSSet setWithObjects:NSDictionary.class,NSString.class,NSNumber.class,NSColor.class,nil]
            fromData:record[@"options"] error:&error];
        if (![original checkResourceIsReachableAndReturnError:&error] ||
            ![ws setDesktopImageURL:original forScreen:screen options:options ?: @{} error:&error])
            wallpaperError(error.localizedDescription ?: original.path);
        return;
    }
    if (!current.isFileURL || ![current checkResourceIsReachableAndReturnError:&error] ||
        ![[NSFileManager defaultManager] isReadableFileAtPath:current.path]) {
        wallpaperError(localized(@"请先在系统设置中选择一张本地图片墙纸。",@"Choose a local picture in Wallpaper settings first."));
        return;
    }
    NSAlert *confirm=[NSAlert new];
    confirm.messageText=localized(@"为浅色墙纸制作静态副本？",@"Create a static wallpaper copy?");
    confirm.informativeText=localized(
        @"将当前墙纸居中填充，在顶部加黑条，引导系统使用白字。原文件不变。副本会取代当前桌面墙纸，暂停或退出后仍保留。可在菜单中恢复原图。动态效果、轮换和裁剪设置可能需要手动恢复。系统决定最终字色。",
        @"A center-cropped copy with a black strip at the top encourages macOS to use white text. It stays applied after pausing or quitting. Restore the original file from this menu. Motion, rotation and cropping may need manual setup. macOS chooses the final color.");
    [confirm addButtonWithTitle:localized(@"应用副本",@"Apply Copy")];
    [confirm addButtonWithTitle:localized(@"取消",@"Cancel")].keyEquivalent=@"\e";
    if ([confirm runModal]!=NSAlertFirstButtonReturn) return;
    CGFloat top=NSMaxY(screen.frame)-NSMaxY(screen.visibleFrame);
    if (top<16 || top>80) {
        wallpaperError(localized(@"请先将菜单栏设为始终显示。",@"Set the menu bar to always show first."));
        return;
    }
    NSImage *image=[[NSImage alloc] initWithContentsOfURL:current];
    CGFloat scale=screen.backingScaleFactor;
    NSData *data=wallpaperPNG(image,lround(screen.frame.size.width*scale),
        lround(screen.frame.size.height*scale),ceil(top*scale));
    if (!data) {
        wallpaperError(localized(@"无法读取图片，请改用本地 PNG 或 JPEG 墙纸。",@"Select a local PNG or JPEG wallpaper and try again."));
        return;
    }
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *root=[fm URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:&error];
    NSURL *dir=[root URLByAppendingPathComponent:@"BlackMenuBar/Wallpapers" isDirectory:YES];
    if (!dir || ![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&error]) {
        wallpaperError(error.localizedDescription ?: @"Application Support");
        return;
    }
    NSURL *copy=[dir URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingString:@".png"]];
    NSData *options=[NSKeyedArchiver archivedDataWithRootObject:[ws desktopImageOptionsForScreen:screen] ?: @{}
        requiringSecureCoding:YES error:&error];
    if (!options || ![data writeToURL:copy options:NSDataWritingAtomic error:&error]) {
        wallpaperError(error.localizedDescription ?: copy.path);
        return;
    }
    [prefs setObject:@{@"original":current.path,@"copy":copy.path,@"options":options} forKey:copy.path];
    if (![ws setDesktopImageURL:copy forScreen:screen options:@{} error:&error]) {
        [prefs removeObjectForKey:copy.path];
        [fm removeItemAtURL:copy error:NULL];
        wallpaperError(error.localizedDescription ?: copy.path);
    }
}
