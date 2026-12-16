- (BOOL)canInsertAgentCallout {
    return ![self isJSONDocument] && ![self isFeatureDocument] && ![self isMermaidDocument];
}

- (void)inlineAgentStatus:(NSString *)status request:(NSString *)request generation:(NSUInteger)generation {
    if (generation != self.previewGeneration) return;
    [self.preview callAsyncJavaScript:@"window.agentMDInlineStatus?.(request,status)"
        arguments:@{@"request":request,@"status":status} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
}

- (NSString *)plainInlineAgentMarkdown:(NSString *)text {
    NSString *normalized=[[text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
    NSMutableString *escaped=[NSMutableString string];
    NSCharacterSet *markdown=[NSCharacterSet characterSetWithCharactersInString:@"\\`*_{}[]<>()#+-.!|~^=$>"];
    for (NSUInteger i=0;i<normalized.length;i++) {
        unichar c=[normalized characterAtIndex:i];
        if ([markdown characterIsMember:c]) [escaped appendString:@"\\"];
        [escaped appendString:[normalized substringWithRange:NSMakeRange(i,1)]];
    }
    return [escaped stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (void)submitInlineAgentDraft:(NSDictionary *)body {
    NSString *idValue=body[@"id"], *agent=body[@"agent"], *prompt=body[@"prompt"], *token=body[@"token"];
    if (self.mode!=2 || ![self canInsertAgentCallout] || ![idValue isKindOfClass:NSString.class] || idValue.length>100 ||
        ![@[@"@codex",@"@claude"] containsObject:agent] || ![prompt isKindOfClass:NSString.class] ||
        ![token isKindOfClass:NSString.class] || ![token isEqual:[NSString stringWithFormat:@"%@ %@",agent,prompt]] ||
        ![body[@"location"] isKindOfClass:NSNumber.class]) return;
    NSUInteger generation=self.previewGeneration;
    void (^status)(NSString *)=^(NSString *message){ [self inlineAgentStatus:message request:idValue generation:generation]; };
    if (self.agentProcess || self.reviewWeb || self.window.attachedSheet) { status(@"Wait for the other agent request to finish."); return; }
    if (!prompt.length || prompt.length>12000) { status(@"Enter a prompt of up to 12,000 characters."); return; }
    NSString *source=self.editor.string.copy;
    NSUInteger location=[body[@"location"] unsignedIntegerValue];
    if (location>source.length || token.length>source.length-location ||
        ![[source substringWithRange:NSMakeRange(location,token.length)] isEqual:token]) {
        status(@"The prompt changed. Send it again."); return;
    }
    NSRange range=NSMakeRange(location,token.length);
    NSString *context=[source stringByReplacingCharactersInRange:range withString:@""];
    if (context.length>120000) { status(@"This request supports up to 120,000 document characters."); return; }
    NSURL *file=self.fileURL;
    BOOL callout=[body[@"callout"] isEqual:@YES];
    [self performAssistant:agent prompt:prompt context:context
        instruction:@"Return only the requested reply or revised passage as plain text. The editor will insert the reply after the original text. Do not edit files."
        completion:^(NSString *answer, NSString *error) {
            if (error) { status(error); return; }
            NSString *reply=[self plainInlineAgentMarkdown:answer];
            if (!reply.length) { status(@"The agent returned an empty reply. Try again."); return; }
            [self flushPreviewThen:^{
                BOOL sameFile=self.fileURL==file || [self.fileURL isEqual:file];
                BOOL diskMatches=!file || [[NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:nil] isEqual:self.lastSavedText];
                if (!sameFile || generation!=self.previewGeneration || ![self.editor.string isEqual:source] || !diskMatches) {
                    status(@"The document changed. Send the prompt again when ready."); return;
                }
                NSString *insert=reply;
                if (callout) {
                    NSString *name=[agent isEqual:@"@codex"]?@"CODEX":@"CLAUDE";
                    NSString *title=[self usesPortableMarkdown]?[NSString stringWithFormat:@"**%@**\n\n",name.capitalizedString]:[NSString stringWithFormat:@"[!%@]\n",name];
                    NSString *content=[NSString stringWithFormat:@"%@%@\n\n%@",title,[self plainInlineAgentMarkdown:prompt],reply];
                    NSMutableArray *lines=[NSMutableArray array];
                    for (NSString *line in [content componentsSeparatedByString:@"\n"])
                        [lines addObject:line.length ? [@"> " stringByAppendingString:line] : @">"];
                    insert=[lines componentsJoinedByString:@"\n"];
                }
                [self applyLiveMarkdown:[source stringByReplacingCharactersInRange:range withString:insert]];
                [self updatePreview];
            } ifPreviewChanged:^{ status(@"The document changed. Send the prompt again when ready."); }];
        }];
}

- (void)textViewDidChangeSelection:(NSNotification *)note {
    if (note.object!=self.editor) return;
    if (self.sourceMentions && (self.editor.selectedRange.length || self.editor.selectedRange.location!=NSMaxRange(self.mentionRange))) [self dismissSourceMentions];
    self.selectionAsk.hidden=YES;
    NSRange range=self.editor.selectedRange;
    if (self.mode!=0 || !range.length || self.syncingPreview || self.reviewWeb || self.window.firstResponder!=self.editor) return;
    NSRect rect=[self.editor firstRectForCharacterRange:range actualRange:NULL];
    if (NSIsEmptyRect(rect)) return;
    rect=[self.editor convertRect:[self.window convertRectFromScreen:rect] fromView:nil];
    if (!self.selectionAsk) {
        self.selectionAsk=[NSButton buttonWithTitle:@"@ Ask" target:self action:@selector(askAgent:)];
        self.selectionAsk.bezelStyle=NSBezelStyleRounded;
        self.selectionAsk.bezelColor=NSColor.controlAccentColor;
        self.selectionAsk.toolTip=@"Ask about the selected text";
        [self.editor addSubview:self.selectionAsk];
    }
    NSRect visible=self.editor.visibleRect;
    self.selectionAsk.frame=NSMakeRect(MAX(0,MIN(rect.origin.x,NSMaxX(visible)-78)),
        rect.origin.y-31<NSMinY(visible)?NSMaxY(rect)+2:rect.origin.y-31,76,30);
    self.selectionAsk.hidden=NO;
}

- (void)openAgentCallout:(NSRange)range agent:(NSString *)agent anchor:(NSRect)rect view:(NSView *)view {
    if (self.reviewWeb || self.window.attachedSheet || ![self canInsertAgentCallout] || self.mode==1) return;
    self.calloutAgent=agent.length?agent:([NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.lastAssistant"]?:@"@codex");
    self.calloutComposer=[NSPopover new];
    self.calloutComposer.behavior=NSPopoverBehaviorApplicationDefined;
    self.calloutComposer.animates=NO;
    [self presentAgentSheet:range entry:nil stale:NO];
    NSViewController *vc=[NSViewController new];
    vc.view=self.reviewWeb;
    self.calloutComposer.contentViewController=vc;
    self.calloutComposer.contentSize=NSMakeSize(430,268);
    [self.calloutComposer showRelativeToRect:rect ofView:view preferredEdge:NSRectEdgeMaxY];
    [self.reviewWeb.window makeFirstResponder:self.reviewWeb];
}

- (void)openSourceCallout:(NSRange)range agent:(NSString *)agent {
    NSRect rect=[self.editor firstRectForCharacterRange:NSMakeRange(range.location,0) actualRange:NULL];
    rect=[self.editor convertRect:[self.window convertRectFromScreen:rect] fromView:nil];
    rect.size.width=MAX(1,rect.size.width);
    [self openAgentCallout:range agent:agent anchor:rect view:self.editor];
}

- (void)handleAgentUI:(NSDictionary *)body {
    if (![body[@"generation"] isKindOfClass:NSNumber.class] || [body[@"generation"] unsignedIntegerValue]!=self.previewGeneration) return;
    if ([body[@"inline"] isEqual:@YES]) { [self submitInlineAgentDraft:body]; return; }
    if (self.reviewWeb || self.agentProcess) return;
    if ([body[@"direct"] isKindOfClass:NSString.class] && self.mode!=1 && [self canInsertAgentCallout]) {
        NSString *prefill=body[@"prefill"];
        self.agentRequestPrefill=[prefill isKindOfClass:NSString.class] && prefill.length<=12000 ? prefill : nil;
        [self startDirectRequest:body[@"direct"]];
        if (!self.reviewWeb) self.agentRequestPrefill=nil;
        return;
    }
    if ([body[@"ask"] isEqual:@YES]) { [self askAgent:self.preview]; return; }
    NSString *token=body[@"token"], *agent=body[@"agent"];
    if (![token isKindOfClass:NSString.class] || ![agent isKindOfClass:NSString.class] ||
        ![body[@"location"] isKindOfClass:NSNumber.class] || ![body[@"x"] isKindOfClass:NSNumber.class] || ![body[@"y"] isKindOfClass:NSNumber.class]) return;
    if (agent.length ? (![@[@"@codex",@"@claude"] containsObject:agent] || ![agent isEqual:token.lowercaseString]) : ![token hasPrefix:@"/"]) return;
    NSUInteger location=[body[@"location"] unsignedIntegerValue];
    if (location>self.editor.string.length || token.length>self.editor.string.length-location) return;
    NSRange range=NSMakeRange(location,token.length);
    if (![[self.editor.string substringWithRange:range] isEqual:token]) return;
    CGFloat y=[body[@"y"] doubleValue];
    [self openAgentCallout:range agent:agent anchor:NSMakeRect([body[@"x"] doubleValue],self.preview.isFlipped?y:NSHeight(self.preview.bounds)-y-18,1,18) view:self.preview];
}

- (void)storeAgentAnswer {
    if (!self.reviewResult.length || !self.calloutQuestion.length || ![self canInsertAgentCallout] || self.reviewEditing) return;
    if (![self.reviewSource isEqual:self.editor.string] || !(self.fileURL==self.reviewFile || [self.fileURL isEqual:self.reviewFile]) ||
        (self.fileURL && ![[NSString stringWithContentsOfURL:self.fileURL encoding:NSUTF8StringEncoding error:nil] isEqual:self.lastSavedText])) {
        [self sendToReview:@{@"answer":self.reviewResult}];
        [self sendToReview:@{@"error":@"Document changed. Copy the answer instead."}];
        return;
    }
    NSString *name=[self.calloutAgent isEqual:@"@claude"]?@"Claude":@"Codex";
    NSString *title=[self usesPortableMarkdown]?[NSString stringWithFormat:@"**%@**\n\n",name]:[NSString stringWithFormat:@"[!%@]\n",name.uppercaseString];
    NSString *content=[NSString stringWithFormat:@"%@%@\n\n%@",title,self.calloutQuestion,self.reviewResult];
    content=[[content stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
    NSMutableArray *lines=[NSMutableArray array];
    for (NSString *line in [content componentsSeparatedByString:@"\n"]) [lines addObject:line.length?[@"> " stringByAppendingString:line]:@">"];
    NSRange insertion=self.reviewRange;
    if (self.calloutComposer && insertion.location && [self.reviewSource characterAtIndex:insertion.location-1]==' ') {
        insertion.location--; insertion.length++;
    }
    if (!self.calloutComposer) {
        // Keep the passage intact, including any Markdown table or fenced block.
        NSUInteger at=self.reviewSource.length, offset=0;
        NSString *fence=nil;
        for (NSString *line in [self.reviewSource componentsSeparatedByString:@"\n"]) {
            NSString *trimmed=[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (fence) {
                if ([trimmed isEqual:fence]) fence=nil;
            } else if ([trimmed hasPrefix:@"```"] || [trimmed hasPrefix:@"~~~"]) {
                NSUInteger length=3;
                while (length<trimmed.length && [trimmed characterAtIndex:length]==[trimmed characterAtIndex:0]) length++;
                fence=[trimmed substringToIndex:length];
            } else if (!trimmed.length && offset>=NSMaxRange(insertion)) {
                at=offset; break;
            }
            offset+=line.length+1;
        }
        if (fence) { [self sendToReview:@{@"error":@"Close the code fence before saving a callout."}]; return; }
        insertion=NSMakeRange(at,0);
    }
    NSString *prefix=[self.reviewSource substringToIndex:insertion.location];
    NSString *suffix=[self.reviewSource substringFromIndex:NSMaxRange(insertion)];
    NSString *before=!prefix.length || [prefix hasSuffix:@"\n\n"]?@"":[prefix hasSuffix:@"\n"]?@"\n":@"\n\n";
    NSString *after=[suffix hasPrefix:@"\n\n"]?@"":[suffix hasPrefix:@"\n"]?@"\n":@"\n\n";
    NSString *replacement=[NSString stringWithFormat:@"%@%@%@",before,[lines componentsJoinedByString:@"\n"],after];
    [self.editor breakUndoCoalescing];
    [self.editor insertText:replacement replacementRange:insertion];
    [self.editor breakUndoCoalescing];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updatePreview) object:nil];
    [self closeReview];
    [self updatePreview];
    [self.window makeFirstResponder:self.mode==0?self.editor:self.preview];
    if (self.fileURL) [self writeToURL:self.fileURL];
}
