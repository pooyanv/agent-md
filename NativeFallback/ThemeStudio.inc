static NSString *const AgentMDActiveThemeKey = @"AgentMD.activeCustomTheme";

- (NSDictionary *)themeStudioManifest {
    NSURL *url = [NSBundle.mainBundle URLForResource:@"theme-studio-roles" withExtension:@"json"];
    NSData *data = url ? [NSData dataWithContentsOfURL:url] : nil;
    return data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : @{};
}

- (NSArray<NSString *> *)builtInThemeNames {
    return @[@"Housh UI", @"Deep Dreams", @"Khesht", @"Midnight Slate", @"macOS Dark", @"Notion", @"Clean", @"Lavender", @"Paper", @"Un8 Light", @"Un8 Dark", @"Garden", @"Classic", @"Chief", @"Chief Dark", @"Old-fashioned", @"Easy to Read", @"Easy to Read Dark", @"Glassy Pioneer", @"Housh Dark", @"Notion Dark"];
}

- (NSDictionary *)activeCustomTheme {
    if (self.renderMarkdown) return nil;
    NSDictionary *theme = [NSUserDefaults.standardUserDefaults dictionaryForKey:AgentMDActiveThemeKey];
    return (self.themeMode >= 0 && self.themeMode < self.builtInThemeNames.count &&
            [theme[@"baseTheme"] isEqual:self.builtInThemeNames[self.themeMode]]) ? theme : nil;
}

- (BOOL)isThemeHex:(id)value {
    return [value isKindOfClass:NSString.class] && [value length] == 7 &&
        [value rangeOfString:@"^#[0-9A-Fa-f]{6}$" options:NSRegularExpressionSearch].location != NSNotFound;
}

- (NSColor *)customThemeColor:(NSString *)role fallback:(NSColor *)fallback {
    NSString *value = self.activeCustomTheme[@"overrides"][role];
    if (![self isThemeHex:value]) return fallback;
    unsigned hex = 0;
    [[NSScanner scannerWithString:[value substringFromIndex:1]] scanHexInt:&hex];
    return [self colorWithHex:hex];
}

- (NSDictionary *)customThemeCSSValues:(id)overrides {
    if (![overrides isKindOfClass:NSDictionary.class] || [overrides count] > 128) return nil;
    NSDictionary *manifest = self.themeStudioManifest;
    NSMutableDictionary *roles = [NSMutableDictionary dictionary];
    for (NSDictionary *group in [manifest[@"groups"] allValues]) [roles addEntriesFromDictionary:group];
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (NSString *key in overrides) {
        NSDictionary *role = roles[key];
        NSString *type = role[@"type"];
        id value = overrides[key];
        NSString *css = nil;
        if ([type isEqual:@"color"] && [self isThemeHex:value]) css = value;
        if ([type isEqual:@"font"] && [value isKindOfClass:NSString.class]) css = manifest[@"fonts"][value];
        if ([value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID()) {
            double number = [value doubleValue];
            if ([type isEqual:@"weight"] && number == trunc(number) && manifest[@"weights"][[value stringValue]]) css = [value stringValue];
            if ([type isEqual:@"number"] && isfinite(number) && number >= [role[@"min"] doubleValue] && number <= [role[@"max"] doubleValue]) {
                NSString *unit = [role[@"prop"] isEqual:@"line-height"] ? @"" : @"px";
                css = [NSString stringWithFormat:@"%.2f%@", number, unit];
            }
        }
        if (!css) return nil;
        result[key] = @{@"target":role[@"target"], @"property":role[@"prop"], @"value":css};
    }
    return result;
}

- (NSString *)activeCustomThemeStyle {
    NSDictionary *changes = [self customThemeCSSValues:self.activeCustomTheme[@"overrides"]];
    if (!changes.count) return @"";
    NSMutableString *css = [NSMutableString stringWithString:@"<style>"];
    for (NSString *key in [[changes allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        NSDictionary *change = changes[key];
        NSString *target = change[@"target"];
        if ([target isEqual:@"chrome-accent"]) {
            [css appendFormat:@"body#agentmd-custom-theme{--agent-custom-accent:%@}",change[@"value"]];
            continue;
        }
        if ([@[@"toolbar", @"sidebar", @"chrome-ink"] containsObject:target]) continue;
        if ([target containsString:@".md-callout-codex"]) {
            target = [target stringByAppendingFormat:@",%@", [target stringByReplacingOccurrencesOfString:@".md-callout-codex" withString:@".md-callout-claude"]];
        }
        NSString *selector = [target isEqual:@"body"] ? @"body#agentmd-custom-theme" :
            [NSString stringWithFormat:@"body#agentmd-custom-theme :is(%@)", target];
        [css appendFormat:@"%@{%@:%@!important}", selector, change[@"property"], change[@"value"]];
    }
    [css appendString:@"</style>"];
    return css;
}

- (void)showThemeStudio:(id)sender {
    if (!self.themeStudioWindow) {
        NSURL *url = [NSBundle.mainBundle URLForResource:@"theme-studio" withExtension:@"html"];
        if (!url) { [self showError:@"Theme Studio could not be loaded."]; return; }
        WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
        [configuration.userContentController addScriptMessageHandler:self name:@"themeStudio"];
        WKWebView *webView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:configuration];
        self.themeStudioWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1120, 760)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        self.themeStudioWindow.title = @"Agent MD Theme Studio";
        self.themeStudioWindow.releasedWhenClosed = NO;
        self.themeStudioWindow.contentMinSize = NSMakeSize(560, 450);
        self.themeStudioWindow.contentView = webView;
        [self.themeStudioWindow center];
        [webView loadFileURL:url allowingReadAccessToURL:url.URLByDeletingLastPathComponent];
    }
    [self.themeStudioWindow makeKeyAndOrderFront:nil];
}

- (void)sendThemeStudioState:(NSDictionary *)state {
    WKWebView *webView = (WKWebView *)self.themeStudioWindow.contentView;
    [webView callAsyncJavaScript:@"window.agentMDThemeStudioState(state)" arguments:@{@"state":state}
        inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
}

- (NSDictionary *)themeStudioResources {
    NSURL *resources = NSBundle.mainBundle.resourceURL;
    NSMutableDictionary *assets = [NSMutableDictionary dictionary];
    NSArray<NSString *> *names = [NSFileManager.defaultManager contentsOfDirectoryAtPath:resources.path error:nil];
    NSArray *designAssets = @[@"icons/Phosphor.woff2", @"AgentUI/user.svg", @"AgentUI/check.svg"];
    for (NSString *name in [names arrayByAddingObjectsFromArray:designAssets]) {
        BOOL bundledFont = [designAssets containsObject:name] || ([name.pathExtension isEqual:@"ttf"] &&
            ([name hasPrefix:@"AzarMehr-DS"] || [@[@"Fraunces-Variable.ttf",@"Inter-Variable.ttf",@"CascadiaCode-Regular.ttf"] containsObject:name]));
        if (!bundledFont) continue;
        NSData *bytes = [NSData dataWithContentsOfURL:[resources URLByAppendingPathComponent:name]];
        if (!bytes) continue;
        NSString *mime = [name.pathExtension isEqual:@"svg"] ? @"image/svg+xml" :
            [name.pathExtension isEqual:@"woff2"] ? @"font/woff2" : @"font/ttf";
        assets[name] = [NSString stringWithFormat:@"data:%@;base64,%@", mime, [bytes base64EncodedStringWithOptions:0]];
    }
    return assets;
}

- (void)exportCustomTheme:(NSDictionary *)theme {
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedContentTypes = @[UTTypeJSON];
    NSString *name = [[theme[@"name"] componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/:\n"]] componentsJoinedByString:@"-"];
    panel.nameFieldStringValue = [name stringByAppendingPathExtension:@"json"];
    [panel beginSheetModalForWindow:self.themeStudioWindow completionHandler:^(NSModalResponse response) {
        if (response != NSModalResponseOK || !panel.URL) return;
        NSData *data = [NSJSONSerialization dataWithJSONObject:theme options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
        if (![data writeToURL:panel.URL options:NSDataWritingAtomic error:nil]) {
            [self sendThemeStudioState:@{@"error":@"The theme file could not be saved."}];
        } else [self sendThemeStudioState:@{@"message":@"Theme exported."}];
    }];
}

- (void)handleThemeStudioMessage:(WKScriptMessage *)message {
    if (message.webView != self.themeStudioWindow.contentView || !message.frameInfo.isMainFrame ||
        ![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *body = message.body;
    if ([body[@"action"] isEqual:@"ready"]) {
        NSInteger index = MAX(0, MIN(self.themeMode, (NSInteger)self.builtInThemeNames.count - 1));
        NSMutableDictionary *state = [@{@"initial":@YES, @"baseTheme":self.builtInThemeNames[index], @"resources":self.themeStudioResources} mutableCopy];
        if (self.activeCustomTheme) state[@"active"] = self.activeCustomTheme;
        [self sendThemeStudioState:state];
        return;
    }
    BOOL apply = [body[@"action"] isEqual:@"apply"];
    BOOL export = [body[@"action"] isEqual:@"export"];
    if (!apply && !export && ![body[@"action"] isEqual:@"builtin"]) return;
    NSDictionary *theme = [body[@"theme"] isKindOfClass:NSDictionary.class] ? body[@"theme"] : nil;
    id base = apply || export ? theme[@"baseTheme"] : body[@"baseTheme"];
    NSUInteger index = [base isKindOfClass:NSString.class] ? [self.builtInThemeNames indexOfObject:base] : NSNotFound;
    id name = theme[@"name"];
    if (index == NSNotFound || ((apply || export) && (![theme[@"schemaVersion"] isEqual:@1] ||
        ![name isKindOfClass:NSString.class] || ![name length] || [name length] > 70 ||
        ![self customThemeCSSValues:theme[@"overrides"]]))) {
        [self sendThemeStudioState:@{@"error":@"This theme contains a value Agent MD cannot apply."}];
        return;
    }
    if (export) { [self exportCustomTheme:@{@"schemaVersion":@1,@"baseTheme":base,@"name":name,@"overrides":theme[@"overrides"]}]; return; }
    [self flushPreviewThen:^{
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        if (apply) [defaults setObject:@{@"schemaVersion":@1,@"baseTheme":base,@"name":name,@"overrides":theme[@"overrides"]} forKey:AgentMDActiveThemeKey];
        else [defaults removeObjectForKey:AgentMDActiveThemeKey];
        self.themeMode = index;
        [defaults setInteger:index forKey:@"AgentMD.theme"];
        [self applyTheme];
        [self updatePreview];
        [self sendThemeStudioState:@{@"message":apply?@"Custom theme applied to MD Pad.":@"Built-in theme restored."}];
    } ifPreviewChanged:^{ [self sendThemeStudioState:@{@"error":@"The document changed. Apply the theme again."}]; }];
}
