- (NSView *)buildReadAloudControls {
    self.readAloudButton = [self button:@"Read Aloud" action:@selector(toggleReadAloud:)];
    self.readStopButton = [self button:@"Stop" action:@selector(stopReadAloud:)];
    self.readStopButton.enabled = NO;
    self.readSpeed = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.readSpeed.accessibilityLabel = @"Speech speed";
    [self.readSpeed addItemsWithTitles:@[@"0.75×", @"1×", @"1.25×", @"1.5×", @"2×"]];
    NSInteger stored = [NSUserDefaults.standardUserDefaults objectForKey:@"AgentMD.readSpeed"] ?
        [NSUserDefaults.standardUserDefaults integerForKey:@"AgentMD.readSpeed"] : 1;
    [self.readSpeed selectItemAtIndex:MAX(0, MIN(4, stored))];
    self.readSpeed.target = self;
    self.readSpeed.action = @selector(changeReadSpeed:);
    NSButton *voices = [self button:@"Voice ▾" action:@selector(showReadVoices:)];
    voices.accessibilityLabel = @"English reading voice";
    self.readAloudButton.toolTip = @"Select a word to start there. Press Space to pause or resume.";
    if ([self.window isKindOfClass:AgentMDWindow.class]) {
        __weak AgentMarkDelegate *owner = self;
        ((AgentMDWindow *)self.window).speechSpaceHandler = ^BOOL(BOOL repeated) {
            AgentMarkDelegate *app = owner;
            if (app.mode != 1 || (!app.readUtterance && !app.naturalActive)) return NO;
            if (!repeated) [app toggleReadAloud:nil];
            return YES;
        };
    }
    NSStackView *controls = [NSStackView stackViewWithViews:@[self.readAloudButton, self.readStopButton, self.readSpeed, voices]];
    controls.spacing = 6;
    controls.hidden = YES;
    return controls;
}

- (NSArray<AVSpeechSynthesisVoice *> *)installedEnglishVoices {
    NSMutableArray<AVSpeechSynthesisVoice *> *voices = [NSMutableArray array];
    for (AVSpeechSynthesisVoice *voice in AVSpeechSynthesisVoice.speechVoices) {
        if ([voice.language isEqualToString:@"en"] || [voice.language hasPrefix:@"en-"]) [voices addObject:voice];
    }
    [voices sortUsingComparator:^NSComparisonResult(AVSpeechSynthesisVoice *left, AVSpeechSynthesisVoice *right) {
        if (left.quality != right.quality) return left.quality > right.quality ? NSOrderedAscending : NSOrderedDescending;
        BOOL leftUS = [left.language isEqualToString:@"en-US"], rightUS = [right.language isEqualToString:@"en-US"];
        if (leftUS != rightUS) return leftUS ? NSOrderedAscending : NSOrderedDescending;
        return [left.name localizedStandardCompare:right.name];
    }];
    return voices;
}

- (void)showReadVoices:(NSButton *)sender {
    NSMenu *menu = [NSMenu new];
    NSString *identifier = [NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.readVoice"];
    NSMenuItem *automatic = [menu addItemWithTitle:@"Automatic (best installed)" action:@selector(changeReadVoice:) keyEquivalent:@""];
    automatic.target = self;
    automatic.state = identifier.length ? NSControlStateValueOff : NSControlStateValueOn;
    [menu addItem:[NSMenuItem separatorItem]];
    if ([self isNaturalVoiceFolder:[self naturalVoiceDirectory]]) {
        for (NSArray *choice in @[@[@"Natural Voice: Heart", @"kokoro:af_heart"], @[@"Natural Voice: Michael", @"kokoro:am_michael"]]) {
            NSMenuItem *item = [menu addItemWithTitle:choice[0] action:@selector(changeReadVoice:) keyEquivalent:@""];
            item.target = self;
            item.representedObject = choice[1];
            item.state = [identifier isEqualToString:choice[1]] ? NSControlStateValueOn : NSControlStateValueOff;
        }
    }
    [menu addItemWithTitle:@"Install Natural Voice…" action:@selector(installNaturalVoice:) keyEquivalent:@""].target = self;
    [menu addItem:[NSMenuItem separatorItem]];
    for (AVSpeechSynthesisVoice *voice in [self installedEnglishVoices]) {
        NSString *quality = voice.quality == AVSpeechSynthesisVoiceQualityPremium ? @"Premium" :
            voice.quality == AVSpeechSynthesisVoiceQualityEnhanced ? @"Enhanced" : @"Standard";
        NSString *label = [NSString stringWithFormat:@"%@ (%@, %@)", voice.name, voice.language, quality];
        NSMenuItem *item = [menu addItemWithTitle:label action:@selector(changeReadVoice:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = voice.identifier;
        item.state = [identifier isEqualToString:voice.identifier] ? NSControlStateValueOn : NSControlStateValueOff;
    }
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(sender.bounds)) inView:sender];
}

- (void)changeReadVoice:(NSMenuItem *)sender {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (sender.representedObject) [defaults setObject:sender.representedObject forKey:@"AgentMD.readVoice"];
    else [defaults removeObjectForKey:@"AgentMD.readVoice"];
    if (!self.readUtterance && !self.naturalActive) return;
    if (self.readSynthesizer.isPaused || self.naturalPaused) self.readSpeedChangedWhilePaused = YES;
    else [self speakReadTextFrom:self.readPosition];
}

- (void)stopReadAloud:(id)sender {
    ++self.readRequest;
    [self stopNaturalVoice];
    self.readUtterance = nil;
    self.readText = nil;
    [self.readSynthesizer stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    self.readAloudButton.title = @"Read Aloud";
    self.readStopButton.enabled = NO;
    if (self.preview) [self.preview evaluateJavaScript:@"window.agentMDClearSpokenWord?.()" completionHandler:nil];
}

- (void)speakReadTextFrom:(NSUInteger)offset {
    if (offset >= self.readText.length) { [self stopReadAloud:nil]; return; }
    [self stopNaturalVoice];
    NSString *selected = [NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.readVoice"];
    if ([selected hasPrefix:@"kokoro:"] && [self isNaturalVoiceFolder:[self naturalVoiceDirectory]]) {
        self.readUtterance = nil;
        [self.readSynthesizer stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
        [self speakNaturalVoice:selected from:offset];
        return;
    }
    if (!self.readSynthesizer) {
        self.readSynthesizer = [AVSpeechSynthesizer new];
        self.readSynthesizer.delegate = self;
    }
    NSString *identifier = [NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.readVoice"];
    AVSpeechSynthesisVoice *voice = identifier.length ? [AVSpeechSynthesisVoice voiceWithIdentifier:identifier] : nil;
    self.readVoice = voice ?: [self installedEnglishVoices].firstObject ?: [AVSpeechSynthesisVoice voiceWithLanguage:@"en-US"];
    self.readUtterance = nil;
    [self.readSynthesizer stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    self.readOffset = offset;
    self.readPosition = offset;
    static const float rates[] = {0.75f, 1.0f, 1.25f, 1.5f, 2.0f};
    NSInteger speed = MAX(0, MIN(4, self.readSpeed.indexOfSelectedItem));
    AVSpeechUtterance *utterance = [[AVSpeechUtterance alloc] initWithString:[self.readText substringFromIndex:offset]];
    utterance.voice = self.readVoice;
    utterance.rate = MIN(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * rates[speed]);
    self.readUtterance = utterance;
    self.readAloudButton.title = @"Pause";
    self.readStopButton.enabled = YES;
    [self.readSynthesizer speakUtterance:utterance];
}

- (void)toggleReadAloud:(id)sender {
    if (self.mode != 1) return;
    if (self.naturalActive) {
        self.naturalPaused = !self.naturalPaused;
        if (self.naturalPaused) {
            [self.naturalPlayer pause];
            self.readAloudButton.title = @"Resume";
        } else if (self.readSpeedChangedWhilePaused) {
            self.readSpeedChangedWhilePaused = NO;
            [self speakReadTextFrom:self.readPosition];
        } else if (self.naturalPlayer) {
            [self.naturalPlayer play];
            self.readAloudButton.title = @"Pause";
        } else [self advanceNaturalVoice];
        return;
    }
    if (self.readSynthesizer.isPaused) {
        if (self.readSpeedChangedWhilePaused) [self speakReadTextFrom:self.readPosition];
        else [self.readSynthesizer continueSpeaking];
        self.readSpeedChangedWhilePaused = NO;
        self.readAloudButton.title = @"Pause";
        return;
    }
    if (self.readUtterance) {
        if ([self.readSynthesizer pauseSpeakingAtBoundary:AVSpeechBoundaryImmediate]) self.readAloudButton.title = @"Resume";
        return;
    }
    NSUInteger request = ++self.readRequest;
    NSUInteger generation = self.previewGeneration;
    [self.preview evaluateJavaScript:@"window.agentMDPrepareSpeech?.() ?? ''" completionHandler:^(id value, NSError *error) {
        if (request != self.readRequest || self.mode != 1 || generation != self.previewGeneration) return;
        if (![value isKindOfClass:NSString.class] || ![value length]) { NSBeep(); return; }
        self.readText = value;
        self.readSpeedChangedWhilePaused = NO;
        [self speakReadTextFrom:0];
    }];
}

- (void)changeReadSpeed:(id)sender {
    [NSUserDefaults.standardUserDefaults setInteger:self.readSpeed.indexOfSelectedItem forKey:@"AgentMD.readSpeed"];
    [self syncWorkspaceSettings];
    if (!self.readUtterance && !self.naturalActive) return;
    if (self.readSynthesizer.isPaused || self.naturalPaused) self.readSpeedChangedWhilePaused = YES;
    else [self speakReadTextFrom:self.readPosition];
}

- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer willSpeakRangeOfSpeechString:(NSRange)range utterance:(AVSpeechUtterance *)utterance {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.readUtterance != utterance || self.mode != 1) return;
        self.readPosition = self.readOffset + range.location;
        NSString *script = [NSString stringWithFormat:@"window.agentMDHighlightSpokenWord?.(%lu,%lu)",
            (unsigned long)self.readPosition, (unsigned long)range.length];
        [self.preview evaluateJavaScript:script completionHandler:nil];
    });
}

- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didFinishSpeechUtterance:(AVSpeechUtterance *)utterance {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.readUtterance == utterance) [self stopReadAloud:nil];
    });
}
