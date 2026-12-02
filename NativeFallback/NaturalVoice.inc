- (NSURL *)naturalVoiceDirectory {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [support URLByAppendingPathComponent:@"Agent MD/Natural Voice" isDirectory:YES];
}

- (BOOL)isNaturalVoiceFolder:(NSURL *)folder {
    if (!folder.isFileURL) return NO;
    NSFileManager *files = NSFileManager.defaultManager;
    return [files isExecutableFileAtPath:[folder URLByAppendingPathComponent:@"bin/node"].path] &&
        [files fileExistsAtPath:[folder URLByAppendingPathComponent:@"speak.mjs"].path] &&
        [files fileExistsAtPath:[folder URLByAppendingPathComponent:@"model/onnx/model_quantized.onnx"].path];
}

- (void)installNaturalVoice:(id)sender {
    NSWindow *host = [sender isKindOfClass:NSView.class] ? [sender window] : self.window;
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = @"Install Natural Voice";
    panel.message = @"Unzip the separate Agent MD Natural Voice add-on, then select the extracted folder.";
    panel.prompt = @"Install";
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    [panel beginSheetModalForWindow:host completionHandler:^(NSModalResponse response) {
        if (response != NSModalResponseOK) return;
        NSURL *source = panel.URL;
        if (![self isNaturalVoiceFolder:source]) {
            [self showError:@"Select the extracted Agent MD Natural Voice folder."];
            return;
        }
        NSURL *destination = [self naturalVoiceDirectory];
        if ([source.URLByStandardizingPath isEqual:destination.URLByStandardizingPath]) return;
        [self stopReadAloud:nil];
        self.readAloudButton.enabled = NO;
        self.readAloudButton.title = @"Installing…";
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSFileManager *files = NSFileManager.defaultManager;
            NSURL *parent = destination.URLByDeletingLastPathComponent;
            NSURL *staging = [parent URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
            NSError *error = nil;
            BOOL copied = [files createDirectoryAtURL:parent withIntermediateDirectories:YES attributes:nil error:&error] &&
                [files copyItemAtURL:source toURL:staging error:&error];
            BOOL installed = NO;
            if (copied) {
                if ([files fileExistsAtPath:destination.path]) {
                    installed = [files replaceItemAtURL:destination withItemAtURL:staging backupItemName:nil options:0 resultingItemURL:nil error:&error];
                } else installed = [files moveItemAtURL:staging toURL:destination error:&error];
            }
            if (!installed) [files removeItemAtURL:staging error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{
                self.readAloudButton.enabled = YES;
                if (!installed) {
                    self.readAloudButton.title = @"Read Aloud";
                    [self showError:error.localizedDescription ?: @"Could not install Natural Voice."];
                    return;
                }
                [NSUserDefaults.standardUserDefaults setObject:@"kokoro:af_heart" forKey:@"AgentMD.readVoice"];
                self.readAloudButton.title = @"Read Aloud";
                NSAlert *done = [NSAlert new];
                done.messageText = @"Natural Voice is ready";
                done.informativeText = @"Heart is selected. You can switch to Michael or a system voice from the Voice menu.";
                [done beginSheetModalForWindow:host completionHandler:nil];
            });
        });
    }];
}

- (void)stopNaturalVoice {
    self.naturalActive = NO;
    self.naturalPaused = NO;
    [self.naturalTimer invalidate];
    self.naturalTimer = nil;
    [self.naturalPlayer stop];
    self.naturalPlayer = nil;
    self.naturalPipe.fileHandleForReading.readabilityHandler = nil;
    self.naturalPipe = nil;
    if (self.naturalTask.running) [self.naturalTask terminate];
    self.naturalTask = nil;
    self.naturalChunks = nil;
    self.naturalOutput = nil;
    self.naturalWords = nil;
}

- (void)advanceNaturalVoice {
    if (!self.naturalActive || self.naturalPaused || self.naturalPlayer) return;
    if (!self.naturalChunks.count) {
        if (self.naturalFinished) [self stopReadAloud:nil];
        else self.readAloudButton.title = @"Preparing…";
        return;
    }
    NSDictionary *chunk = self.naturalChunks.firstObject;
    [self.naturalChunks removeObjectAtIndex:0];
    NSData *data = [[NSData alloc] initWithBase64EncodedString:chunk[@"audio"] options:0];
    NSError *error = nil;
    self.naturalPlayer = [[AVAudioPlayer alloc] initWithData:data error:&error];
    if (!self.naturalPlayer) {
        [self stopReadAloud:nil];
        [self showError:error.localizedDescription ?: @"Natural Voice returned no audio."];
        return;
    }
    self.naturalPlayer.delegate = self;
    self.naturalWords = chunk[@"words"];
    self.naturalWordIndex = 0;
    self.readAloudButton.title = @"Pause";
    [self.naturalPlayer play];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if (player != self.naturalPlayer) return;
    self.naturalPlayer = nil;
    [self advanceNaturalVoice];
}

- (void)consumeNaturalOutput:(NSData *)piece {
    [self.naturalOutput appendData:piece];
    const char newline = '\n';
    NSData *delimiter = [NSData dataWithBytes:&newline length:1];
    while (self.naturalOutput.length) {
        NSRange line = [self.naturalOutput rangeOfData:delimiter options:0 range:NSMakeRange(0, self.naturalOutput.length)];
        if (line.location == NSNotFound) break;
        NSData *json = [self.naturalOutput subdataWithRange:NSMakeRange(0, line.location)];
        [self.naturalOutput replaceBytesInRange:NSMakeRange(0, NSMaxRange(line)) withBytes:NULL length:0];
        NSDictionary *chunk = [NSJSONSerialization JSONObjectWithData:json options:0 error:nil];
        if (![chunk isKindOfClass:NSDictionary.class]) continue;
        if ([chunk[@"error"] isKindOfClass:NSString.class]) {
            [self stopReadAloud:nil];
            [self showError:chunk[@"error"]];
            return;
        }
        if ([chunk[@"audio"] isKindOfClass:NSString.class]) [self.naturalChunks addObject:chunk];
    }
    [self advanceNaturalVoice];
}

- (void)speakNaturalVoice:(NSString *)identifier from:(NSUInteger)offset {
    [self stopNaturalVoice];
    NSURL *folder = [self naturalVoiceDirectory];
    self.naturalActive = YES;
    self.naturalFinished = NO;
    self.naturalChunks = [NSMutableArray array];
    self.naturalOutput = [NSMutableData data];
    self.readOffset = self.readPosition = offset;
    NSTask *task = [NSTask new];
    task.currentDirectoryURL = folder;
    task.executableURL = [folder URLByAppendingPathComponent:@"bin/node"];
    task.arguments = @[@"speak.mjs"];
    NSPipe *input = NSPipe.pipe;
    NSPipe *output = NSPipe.pipe;
    task.standardInput = input;
    task.standardOutput = output;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    self.naturalTask = task;
    self.naturalPipe = output;
    static const double rates[] = {.75, 1, 1.25, 1.5, 2};
    NSInteger speed = MAX(0, MIN(4, self.readSpeed.indexOfSelectedItem));
    NSData *request = [NSJSONSerialization dataWithJSONObject:@{
        @"text":[self.readText substringFromIndex:offset], @"voice":[identifier substringFromIndex:7], @"speed":@(rates[speed])
    } options:0 error:nil];
    __weak AgentMarkDelegate *owner = self;
    output.fileHandleForReading.readabilityHandler = ^(NSFileHandle *handle) {
        NSData *piece = handle.availableData;
        if (!piece.length) handle.readabilityHandler = nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            AgentMarkDelegate *app = owner;
            if (app.naturalTask != task) return;
            if (piece.length) [app consumeNaturalOutput:piece];
            else if (app.naturalActive) {
                app.naturalFinished = YES;
                if (!app.naturalPlayer && !app.naturalChunks.count && app.readPosition == offset) {
                    [app stopReadAloud:nil];
                    [app showError:@"Natural Voice could not start. Try reinstalling the add-on."];
                } else [app advanceNaturalVoice];
            }
        });
    };
    NSError *error = nil;
    if (![task launchAndReturnError:&error]) {
        [self stopReadAloud:nil];
        [self showError:error.localizedDescription ?: @"Natural Voice could not start."];
        return;
    }
    self.readStopButton.enabled = YES;
    self.readAloudButton.title = @"Preparing…";
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [input.fileHandleForWriting writeData:request error:nil];
        [input.fileHandleForWriting closeFile];
    });
    self.naturalTimer = [NSTimer scheduledTimerWithTimeInterval:.03 repeats:YES block:^(NSTimer *timer) {
        AgentMarkDelegate *app = owner;
        if (!app.naturalPlayer.isPlaying) return;
        NSDictionary *word = nil;
        while (app.naturalWordIndex < app.naturalWords.count) {
            NSDictionary *next = app.naturalWords[app.naturalWordIndex];
            if ([next[@"at"] doubleValue] > app.naturalPlayer.currentTime) break;
            word = next;
            app.naturalWordIndex++;
        }
        if (!word) return;
        app.readPosition = app.readOffset + [word[@"location"] unsignedIntegerValue];
        [app.preview evaluateJavaScript:[NSString stringWithFormat:@"window.agentMDHighlightSpokenWord?.(%lu,%lu)",
            (unsigned long)app.readPosition, (unsigned long)[word[@"length"] unsignedIntegerValue]] completionHandler:nil];
    }];
}
