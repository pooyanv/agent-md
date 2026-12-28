static NSString *const AgentUpdateRepository = @"pooyanv/agent-md";

static NSString *AgentUpdateVersion(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *version = [value hasPrefix:@"v"] ? [value substringFromIndex:1] : value;
    return [version rangeOfString:@"^[0-9]{1,6}\\.[0-9]{1,6}\\.[0-9]{1,6}$"
                          options:NSRegularExpressionSearch].location == NSNotFound ? nil : version;
}

static NSArray<NSString *> *AgentUpdateNotes(id body) {
    if (![body isKindOfClass:NSString.class]) return @[];
    NSMutableArray<NSString *> *notes = [NSMutableArray array];
    BOOL fenced = NO;
    for (NSString *line in [body componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *text = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if ([text hasPrefix:@"```"] || [text hasPrefix:@"~~~"]) { fenced = !fenced; continue; }
        if (fenced) continue;
        NSRange marker = [text rangeOfString:@"^([-*+]|[0-9]+[.)])\\s+" options:NSRegularExpressionSearch];
        if (marker.location == NSNotFound) continue;
        text = [text substringFromIndex:NSMaxRange(marker)];
        text = [text stringByReplacingOccurrencesOfString:@"\\[([^\\]]+)\\]\\([^)]*\\)" withString:@"$1"
                                                   options:NSRegularExpressionSearch range:NSMakeRange(0, text.length)];
        for (NSString *markup in @[@"**", @"__", @"`"]) text = [text stringByReplacingOccurrencesOfString:markup withString:@""];
        if (!text.length) continue;
        if (text.length > 150) {
            NSUInteger end = [text rangeOfComposedCharacterSequenceAtIndex:149].location;
            text = [[text substringToIndex:end] stringByAppendingString:@"…"];
        }
        [notes addObject:[@"•  " stringByAppendingString:text]];
        if (notes.count == 5) break;
    }
    return notes;
}

static NSURL *AgentUpdateInstallerURL(NSDictionary *release, NSString *version) {
    NSString *name = [NSString stringWithFormat:@"AgentMD-%@.dmg", version];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://github.com/%@/releases/download/v%@/%@",
                                      AgentUpdateRepository, version, name]];
    id assets = release[@"assets"];
    if (![assets isKindOfClass:NSArray.class]) return nil;
    for (id asset in assets) {
        if ([asset isKindOfClass:NSDictionary.class] && [asset[@"name"] isEqual:name] &&
            [asset[@"state"] isEqual:@"uploaded"] && [asset[@"browser_download_url"] isEqual:url.absoluteString]) return url;
    }
    return nil;
}

- (void)showUpdateAlert:(NSAlert *)alert completion:(void (^)(NSModalResponse))completion {
    NSWindow *window = NSApp.keyWindow ?: self.window;
    if (window.visible && !window.attachedSheet) [alert beginSheetModalForWindow:window completionHandler:completion];
    else {
        NSModalResponse result = [alert runModal];
        if (completion) completion(result);
    }
}

- (void)showUpdateStatus:(NSString *)title detail:(NSString *)detail {
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = detail;
    [self showUpdateAlert:alert completion:nil];
}

- (void)showUpdateVersion:(NSString *)version notes:(NSArray<NSString *> *)notes installer:(NSURL *)url {
    NSAlert *alert = [NSAlert new];
    alert.messageText = [NSString stringWithFormat:@"Agent MD %@ is available", version];
    alert.informativeText = notes.count ? [notes componentsJoinedByString:@"\n"] : @"This release has no change summary.";
    [alert addButtonWithTitle:@"Download Update"];
    [alert addButtonWithTitle:@"Later"];
    [self showUpdateAlert:alert completion:^(NSModalResponse result) {
        if (result == NSAlertFirstButtonReturn) [NSWorkspace.sharedWorkspace openURL:url];
    }];
}

- (void)fetchAgentUpdateManually:(BOOL)manual {
    if (self.checkingForUpdate) return;
    self.checkingForUpdate = YES;
    if (manual) [self updateStatus:@"Checking for updates…"];
    NSURL *endpoint = [NSURL URLWithString:[NSString stringWithFormat:@"https://api.github.com/repos/%@/releases/latest", AgentUpdateRepository]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:endpoint
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [request setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    NSURLSession *session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration];
    [[session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.checkingForUpdate = NO;
            if (manual) [self updateStatus:@"Ready"];
            NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
            NSInteger status = http.statusCode;
            if (status != 200 || error || !data.length) {
                if (manual) [self showUpdateStatus:@"Could not check for updates" detail:@"Try again when GitHub is reachable."];
                return;
            }
            id result = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            NSDictionary *release = [result isKindOfClass:NSDictionary.class] ? result : nil;
            NSString *version = AgentUpdateVersion(release[@"tag_name"]);
            NSString *installed = AgentUpdateVersion([NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]);
            if (!version || !installed || ![release[@"draft"] isEqual:@NO] || ![release[@"prerelease"] isEqual:@NO]) {
                if (manual) [self showUpdateStatus:@"Could not read the latest release" detail:@"Open GitHub Releases to check the available versions."];
                return;
            }
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            if ([version compare:installed options:NSNumericSearch] != NSOrderedDescending) {
                if (manual) [self showUpdateStatus:@"Agent MD is up to date" detail:[@"Installed version " stringByAppendingString:installed]];
                return;
            }
            NSURL *url = AgentUpdateInstallerURL(release, version);
            if (!url) {
                if (manual) [self showUpdateStatus:@"The new installer is pending" detail:@"Try checking for updates again later."];
                return;
            }
            if (!manual && (!self.window.visible || self.window.attachedSheet ||
                [[defaults stringForKey:@"AgentMD.lastNotifiedVersion"] isEqualToString:version])) return;
            [defaults setObject:version forKey:@"AgentMD.lastNotifiedVersion"];
            [self showUpdateVersion:version notes:AgentUpdateNotes(release[@"body"]) installer:url];
        });
    }] resume];
    [session finishTasksAndInvalidate];
}

- (void)checkForUpdates:(id)sender {
    [self fetchAgentUpdateManually:YES];
}

- (void)checkForUpdatesWhenActive {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (!self.workspaceLaunchComplete || !self.window.visible || self.checkingForUpdate) return;
    NSDate *lastCheck = [defaults objectForKey:@"AgentMD.lastAutomaticUpdateCheck"];
    if ([lastCheck isKindOfClass:NSDate.class] && -lastCheck.timeIntervalSinceNow < 24 * 60 * 60) return;
    [defaults setObject:NSDate.date forKey:@"AgentMD.lastAutomaticUpdateCheck"];
    [self fetchAgentUpdateManually:NO];
}
