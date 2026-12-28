#define main AgentMDApplicationMain
#import "../NativeFallback/main.m"
#undef main

static void check(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message.UTF8String);
        exit(1);
    }
}

static AgentVaultCell *rowForURL(AgentMarkDelegate *app, NSURL *url) {
    for (NSInteger row = 0; row < app.vaultOutline.numberOfRows; row++) {
        AgentVaultItem *item = [app.vaultOutline itemAtRow:row];
        if ([item.url.path.stringByResolvingSymlinksInPath isEqualToString:url.path.stringByResolvingSymlinksInPath]) {
            return (AgentVaultCell *)[app.vaultOutline viewAtColumn:0 row:row makeIfNecessary:YES];
        }
    }
    return nil;
}

int main(void) {
    @autoreleasepool {
        NSString *version = AgentUpdateVersion(@"v3.10.2");
        check([version isEqualToString:@"3.10.2"] && [version compare:@"3.9.9" options:NSNumericSearch] == NSOrderedDescending,
              @"Update versions compare numerically");
        check(AgentUpdateVersion(@"v3.2.0-beta.1") == nil && AgentUpdateVersion(NSNull.null) == nil,
              @"Pre-release and malformed version strings are rejected");
        NSArray *notes = AgentUpdateNotes(@"## Change summary\n- **Fixed** the sidebar\n```\n- Ignore code\n```\n1. See [the notes](https://example.test)\n");
        check([notes isEqualToArray:@[@"•  Fixed the sidebar", @"•  See the notes"]], @"The update dialog uses plain, compact bullets");
        NSString *assetURL = @"https://github.com/pooyanv/agent-md/releases/download/v3.10.2/AgentMD-3.10.2.dmg";
        NSDictionary *asset = @{@"name": @"AgentMD-3.10.2.dmg", @"browser_download_url": assetURL, @"state": @"uploaded"};
        check([AgentUpdateInstallerURL(@{@"assets": @[asset]}, version).absoluteString isEqualToString:assetURL],
              @"The update button uses the exact GitHub DMG URL");
        check(!AgentUpdateInstallerURL(@{@"assets": @[]}, version) &&
              !AgentUpdateInstallerURL(@{@"assets": @[asset]}, @"3.10.1"), @"Missing and wrong-version installers are rejected");
        NSMutableDictionary *redirect = [asset mutableCopy];
        redirect[@"browser_download_url"] = @"https://example.test/AgentMD-3.10.2.dmg";
        check(!AgentUpdateInstallerURL(@{@"assets": @[redirect]}, version), @"An unrelated release asset host is rejected");

        NSApplication *application = NSApplication.sharedApplication;
        AgentMarkDelegate *app = [AgentMarkDelegate new];
        app.window = [[AgentMDWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1000, 640)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        app.window.releasedWhenClosed = NO;
        [app buildMenu];
        NSMenuItem *update = [application.mainMenu itemAtIndex:0].submenu.itemArray[1];
        check(update.action == @selector(checkForUpdates:) && update.target == app, @"The app menu contains Check for Updates");
        [app buildContent];
        [app setModernLayoutEnabled:YES];
        NSURL *vault = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
        check([NSFileManager.defaultManager createDirectoryAtURL:vault withIntermediateDirectories:YES attributes:nil error:nil],
              @"A temporary vault is available");
        NSURL *page = [vault URLByAppendingPathComponent:@"Notebook.md"];
        NSURL *plain = [vault URLByAppendingPathComponent:@"Plain.md"];
        [@"\uFEFF---\nauthor: Test\n---\n\n# 🇮🇷 Notebook\n" writeToURL:page atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [@"# Plain\n" writeToURL:plain atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [app openVaultAtURL:vault];
        [app setVaultSidebarVisible:YES];
        [app.window makeKeyAndOrderFront:nil];
        [app.window.contentView layoutSubtreeIfNeeded];
        check([[app pageIconForURL:page] isEqualToString:@"🇮🇷"], @"The heading emoji appears after a BOM and front matter");
        AgentVaultCell *row = rowForURL(app, page);
        check(row.pageIconButton.image != nil && !row.pageIconButton.image.isTemplate &&
              row.pageIconButton.image.TIFFRepresentation.length > 0, @"The page row renders a color emoji");
        [row.pageIconButton performClick:nil];
        check([app.iconPickerURL.lastPathComponent isEqualToString:page.lastPathComponent] && app.iconPickerWindow.visible,
              @"Clicking the row icon opens the picker for that page");
        [app.iconPickerWindow orderOut:nil];
        [app setPageIcon:@"ph:regular:996633:star" forURL:page];
        row = rowForURL(app, page);
        check(row.pageIconButton.image != nil && !row.pageIconButton.image.isTemplate &&
              [[app customPageIconForURL:page] isEqualToString:@"ph:regular:996633:star"], @"The row displays the saved custom icon");
        check(rowForURL(app, plain).pageIconButton.image.isTemplate, @"Plain pages show a document symbol");
        [app rememberRecentPage:page];
        NSMenu *recent = [app pageShortcutsMenuForFavorites:NO];
        check([recent itemWithTitle:@"Notebook"].image != nil, @"Quick Access displays the page icon");
        [app setPageIcon:nil forURL:page];
        [NSFileManager.defaultManager removeItemAtURL:vault error:nil];
        puts("PASS: update metadata, menu, and sidebar icons");
    }
    return 0;
}
