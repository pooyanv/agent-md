// Direct requests use installed CLI adapters. MCP servers grant vault access separately.
- (NSArray<NSString *> *)availableAssistants {
    NSMutableArray *names=[NSMutableArray array];
    for (NSString *name in @[@"codex",@"claude"]) {
        if ([self agentExecutable:name]) [names addObject:[@"@" stringByAppendingString:name]];
    }
    return names;
}

- (void)startDirectRequest:(NSString *)name {
    if (self.reviewWeb || self.window.attachedSheet) return;
    if ([name isEqual:@"@setup"]) { [self showMCPSetup:nil]; return; }
    NSArray *available=self.availableAssistants;
    if ([name isEqual:@"ask-agent"]) {
        NSString *last=[NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.lastAssistant"];
        name=last && [available containsObject:last]?last:available.firstObject;
    }
    if (!name || ![available containsObject:name]) { [self showMCPSetup:nil]; return; }
    self.calloutAgent=name;
    [self presentAgentSheet:NSMakeRange(0,self.editor.string.length) entry:nil stale:NO];
    if (!self.reviewWeb) self.calloutAgent=nil;
}

- (void)dismissSourceMentions {
    [self.sourceMentions removeFromSuperview];
    self.sourceMentions=nil;
    self.mentionToken=nil;
}

- (void)chooseSourceAgent:(NSButton *)button {
    NSRange range=self.mentionRange;
    if (!self.sourceMentions || self.mode!=0 || NSMaxRange(range)>self.editor.string.length ||
        ![[self.editor.string substringWithRange:range] isEqual:self.mentionToken]) {
        [self dismissSourceMentions]; return;
    }
    NSString *name=button.identifier;
    [self dismissSourceMentions];
    [self.editor insertText:@"" replacementRange:range];
    [self startDirectRequest:name];
}

- (BOOL)showSourceMentionsForLine:(NSString *)line start:(NSUInteger)start {
    [self dismissSourceMentions];
    if (self.mode!=0 || self.reviewWeb || self.editor.selectedRange.length || ![self canInsertAgentCallout]) return NO;
    NSRange at=[line rangeOfString:@"@" options:NSBackwardsSearch];
    if (at.location==NSNotFound || (at.location && ![NSCharacterSet.whitespaceCharacterSet characterIsMember:[line characterAtIndex:at.location-1]])) return NO;
    NSString *token=[line substringFromIndex:at.location];
    BOOL space=[token hasSuffix:@" "];
    NSString *query=space?[token substringToIndex:token.length-1]:token;
    if (query.length>7 || [[query substringFromIndex:1] rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet.invertedSet].location!=NSNotFound) return NO;
    if ([[self.editor.string substringToIndex:start] componentsSeparatedByString:@"```"].count%2==0 ||
        [[line substringToIndex:at.location] componentsSeparatedByString:@"`"].count%2==0) return NO;
    NSMutableArray *names=[NSMutableArray array];
    for (NSString *name in self.availableAssistants) if ([name hasPrefix:query.lowercaseString]) [names addObject:name];
    if (space && ![names containsObject:query.lowercaseString]) return NO;
    self.mentionRange=NSMakeRange(start+at.location,token.length);
    self.mentionToken=token;
    [names addObject:@"@setup"];
    NSRect rect=[self.editor firstRectForCharacterRange:NSMakeRange(self.mentionRange.location,0) actualRange:NULL];
    rect=[self.editor convertRect:[self.window convertRectFromScreen:rect] fromView:nil];
    NSRect bounds=self.editor.visibleRect;
    CGFloat height=names.count*30+10;
    CGFloat y=NSMaxY(rect)+5;
    if (y+height>NSMaxY(bounds)) y=MAX(NSMinY(bounds),NSMinY(rect)-height-5);
    NSView *menu=[[NSView alloc] initWithFrame:NSMakeRect(MAX(NSMinX(bounds),MIN(NSMinX(rect),NSMaxX(bounds)-206)),y,202,height)];
    menu.wantsLayer=YES;
    menu.layer.cornerRadius=10;
    menu.layer.backgroundColor=NSColor.windowBackgroundColor.CGColor;
    menu.layer.borderColor=NSColor.separatorColor.CGColor;
    menu.layer.borderWidth=1;
    self.sourceMentions=menu;
    for (NSUInteger i=0;i<names.count;i++) {
        NSString *name=names[i];
        NSButton *item=[NSButton buttonWithTitle:[name isEqual:@"@setup"]?@"MCP Setup…":name target:self action:@selector(chooseSourceAgent:)];
        item.identifier=name;
        item.frame=NSMakeRect(6,height-35-30*i,190,30);
        item.bordered=NO;
        item.alignment=NSTextAlignmentLeft;
        item.font=[NSFont systemFontOfSize:14 weight:NSFontWeightMedium];
        item.contentTintColor=i==0?NSColor.controlAccentColor:NSColor.labelColor;
        [menu addSubview:item];
    }
    [self.editor addSubview:menu];
    if (space) [self chooseSourceAgent:menu.subviews.firstObject];
    return YES;
}

- (BOOL)textView:(NSTextView *)view doCommandBySelector:(SEL)command {
    if (view!=self.editor || !self.sourceMentions) return NO;
    if (command==@selector(cancelOperation:)) { [self dismissSourceMentions]; return YES; }
    if ((command==@selector(insertTab:) || command==@selector(insertNewline:)) && self.sourceMentions.subviews.count>1) {
        [self chooseSourceAgent:self.sourceMentions.subviews.firstObject]; return YES;
    }
    [self dismissSourceMentions];
    return NO;
}
