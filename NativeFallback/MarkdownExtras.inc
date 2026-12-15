static NSTextCheckingResult *AgentMDMatch(NSRegularExpression *pattern, NSString *line) {
    return [pattern firstMatchInString:line options:0 range:NSMakeRange(0, line.length)];
}

static NSString *AgentMDGroup(NSString *line, NSTextCheckingResult *match, NSUInteger group) {
    NSRange range = [match rangeAtIndex:group];
    return range.location == NSNotFound ? @"" : [line substringWithRange:range];
}

static BOOL AgentMDFence(NSString *line) {
    return [line hasPrefix:@"```"] || [line hasPrefix:@"[code]"] || [line hasPrefix:@"[/code]"];
}

static NSUInteger AgentMDIndent(NSString *line) {
    NSUInteger count = 0;
    while (count < line.length && [line characterAtIndex:count] == ' ') count++;
    return count;
}

static NSString *AgentMDUnindentCode(NSString *line) {
    if (AgentMDIndent(line) >= 4) return [line substringFromIndex:4];
    if ([line hasPrefix:@"\t"]) return [line substringFromIndex:1];
    return nil;
}

static BOOL AgentMDBlank(NSString *line) {
    return [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length == 0;
}

static NSString *AgentMDReferenceKey(NSString *label) {
    return [[[label componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" "].lowercaseString;
}

- (NSString *)markdownAttribute:(NSString *)value {
    return [[[self escape:value ?: @""] stringByReplacingOccurrencesOfString:@"\"" withString:@"&quot;"]
        stringByReplacingOccurrencesOfString:@"\n" withString:@"&#10;"];
}

- (NSString *)markdownSourceAttribute:(NSString *)source {
    return [NSString stringWithFormat:@"data-md-source=\"%@\"", [self markdownAttribute:source]];
}

- (NSString *)sourceForMarkdownLines:(NSArray<NSString *> *)lines start:(NSUInteger)start end:(NSUInteger)end {
    return [[lines subarrayWithRange:NSMakeRange(start, end - start)] componentsJoinedByString:@"\n"];
}

- (NSString *)markdownTitle:(NSString *)title {
    return title.length ? [NSString stringWithFormat:@" title=\"%@\"", [self markdownAttribute:title]] : @"";
}

- (NSString *)markdownHeadingID:(NSString *)value {
    NSString *lowercase = value.lowercaseString;
    NSString *name = [[lowercase stringByReplacingOccurrencesOfString:@"[^\\p{L}\\p{M}\\p{N} _-]" withString:@""
        options:NSRegularExpressionSearch range:NSMakeRange(0, lowercase.length)] stringByReplacingOccurrencesOfString:@" " withString:@"-"];
    if (!name.length) name = @"heading";
    NSString *candidate = name;
    NSUInteger suffix = 1;
    while ([self.markdownHeadingIDs containsObject:candidate]) candidate = [NSString stringWithFormat:@"%@-%lu", name, (unsigned long)suffix++];
    [self.markdownHeadingIDs addObject:candidate];
    return candidate;
}

static NSRegularExpression *AgentMDDefinitionPattern(void) {
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        pattern = [NSRegularExpression regularExpressionWithPattern:@"^ {0,3}\\[([^\\]]+)\\]:[ \\t]*(.*)$" options:0 error:nil];
    });
    return pattern;
}

static NSRegularExpression *AgentMDDestinationPattern(void) {
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        pattern = [NSRegularExpression regularExpressionWithPattern:@"^(?:<([^<>]+)>|([^\\s<>]+?))(?:[ \\t]+(?:\"([^\"]*)\"|'([^']*)'|\\(([^()]*)\\)))?[ \\t]*$" options:0 error:nil];
    });
    return pattern;
}

- (NSArray<NSString *> *)markdownReferenceDestination:(NSString *)raw {
    NSTextCheckingResult *match = AgentMDMatch(AgentMDDestinationPattern(), raw);
    if (!match) return nil;
    NSUInteger destination = [match rangeAtIndex:1].location != NSNotFound ? 1 : 2;
    NSString *title = @"";
    for (NSUInteger index = 3; index <= 5; index++) {
        if ([match rangeAtIndex:index].location != NSNotFound) { title = AgentMDGroup(raw, match, index); break; }
    }
    return @[AgentMDGroup(raw, match, destination), title];
}

- (void)indexMarkdownDefinitions:(NSArray<NSString *> *)lines {
    BOOL fenced = NO;
    for (NSUInteger index = 0; index < lines.count; index++) {
        NSString *line = lines[index];
        if (AgentMDFence(line)) { fenced = !fenced; continue; }
        if (fenced) continue;
        NSTextCheckingResult *match = AgentMDMatch(AgentMDDefinitionPattern(), line);
        if (!match) continue;
        NSString *label = AgentMDReferenceKey(AgentMDGroup(line, match, 1));
        NSString *body = AgentMDGroup(line, match, 2);
        NSUInteger start = index;
        NSString *raw = line;
        if ([label hasPrefix:@"^"] && label.length > 1) {
            if ([self usesPortableMarkdown]) continue;
            NSMutableArray *content = [NSMutableArray arrayWithObject:body];
            while (index + 1 < lines.count) {
                NSString *continuation = AgentMDUnindentCode(lines[index + 1]);
                if (!continuation && index + 2 < lines.count && AgentMDBlank(lines[index + 1]) &&
                    AgentMDUnindentCode(lines[index + 2])) continuation = @"";
                if (!continuation) break;
                [content addObject:continuation];
                index++;
            }
            raw = [self sourceForMarkdownLines:lines start:start end:index + 1];
            if (!self.markdownFootnotes[label]) self.markdownFootnotes[label] = content;
        } else {
            NSArray *destination = [self markdownReferenceDestination:body];
            if (!destination) continue;
            if (!self.markdownReferences[label]) self.markdownReferences[label] = destination;
        }
        self.markdownDefinitionLines[@(start)] = @{@"end": @(index), @"source": raw};
    }
}

- (NSString *)markdownFootnoteReference:(NSString *)key source:(NSString *)source {
    if (!self.markdownFootnotes[key]) return nil;
    [self.markdownFootnoteOrder addObject:key];
    NSUInteger number = [self.markdownFootnoteOrder indexOfObject:key] + 1;
    NSUInteger count = [self.markdownFootnoteUses[key] unsignedIntegerValue] + 1;
    self.markdownFootnoteUses[key] = @(count);
    return [NSString stringWithFormat:@"<sup class='md-footnote-ref' %@ contenteditable='false'><a id='agentmd-fnref-%lu-%lu' href='#agentmd-fn-%lu' role='doc-noteref'>%lu</a></sup>",
        [self markdownSourceAttribute:source], (unsigned long)number, (unsigned long)count, (unsigned long)number, (unsigned long)number];
}

- (void)appendMarkdownFootnotes:(NSMutableString *)html {
    if (!self.markdownFootnoteOrder.count) return;
    [html appendString:@"<section class='md-footnotes' contenteditable='false' role='doc-endnotes'><h2>Footnotes</h2><ol>"];
    for (NSUInteger index = 0; index < self.markdownFootnoteOrder.count; index++) {
        NSString *key = self.markdownFootnoteOrder[index];
        NSUInteger number = index + 1;
        [html appendFormat:@"<li id='agentmd-fn-%lu'>", (unsigned long)number];
        [self appendMarkdownBlocks:self.markdownFootnotes[key] output:html depth:1];
        NSUInteger uses = [self.markdownFootnoteUses[key] unsignedIntegerValue];
        if ([html hasSuffix:@"</p>"]) [html deleteCharactersInRange:NSMakeRange(html.length - 4, 4)];
        else [html appendString:@"<p class=\'md-footnote-links\'>"];
        for (NSUInteger count = 1; count <= uses; count++) {
            [html appendFormat:@" <a class='md-footnote-back' href='#agentmd-fnref-%lu-%lu' aria-label='Back to reference %lu'>↩</a>",
                (unsigned long)number, (unsigned long)count, (unsigned long)number];
        }
        [html appendString:@"</p></li>"];
    }
    [html appendString:@"</ol></section>"];
}

static NSTextCheckingResult *AgentMDListMarker(NSString *line) {
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        pattern = [NSRegularExpression regularExpressionWithPattern:
            @"^( *)(?:([0-9]{1,9})[.)]|[-*+])[ \\t]+(?:\\[([ xX])\\](?:[ \\t]|$))?(.*)$" options:0 error:nil];
    });
    return AgentMDMatch(pattern, line);
}

- (void)appendMarkdownList:(NSArray<NSString *> *)lines index:(NSUInteger *)index output:(NSMutableString *)html depth:(NSUInteger)depth {
    NSString *first = lines[*index];
    NSTextCheckingResult *marker = AgentMDListMarker(first);
    NSUInteger indentation = [marker rangeAtIndex:1].length;
    NSString *number = AgentMDGroup(first, marker, 2);
    BOOL ordered = number.length != 0;
    BOOL portable = [self usesPortableMarkdown];
    BOOL task = !portable && !ordered && [marker rangeAtIndex:3].location != NSNotFound;
    if (ordered) [html appendFormat:@"<ol start='%ld'>", (long)number.integerValue];
    else [html appendString:task ? @"<ul class='task-list'>" : @"<ul>"];
    while (*index < lines.count) {
        NSString *line = lines[*index];
        marker = AgentMDListMarker(line);
        if (!marker || [self isDividerLine:AgentMDIndent(line) ? [line substringFromIndex:AgentMDIndent(line)] : line]) break;
        NSUInteger currentIndent = [marker rangeAtIndex:1].length;
        if (currentIndent != indentation || ([marker rangeAtIndex:2].location != NSNotFound) != ordered ||
            (!portable && !ordered && ([marker rangeAtIndex:3].location != NSNotFound) != task)) break;
        NSRange body = [marker rangeAtIndex:4];
        if (portable && [marker rangeAtIndex:3].location != NSNotFound)
            body = NSMakeRange([marker rangeAtIndex:3].location - 1, line.length - [marker rangeAtIndex:3].location + 1);
        NSString *text = [self inlineHTML:[line substringWithRange:body]];
        [html appendString:@"<li>"];
        if (task) [html appendFormat:@"<input type='checkbox' disabled%@><span class='task-text'>%@</span>",
            [AgentMDGroup(line, marker, 3).lowercaseString isEqualToString:@"x"] ? @" checked" : @"", text.length ? text : @"<br>"];
        else [html appendString:text.length ? text : @"<br>"];
        (*index)++;
        while (*index < lines.count && depth < 24) {
            NSString *child = lines[*index];
            NSUInteger indent = AgentMDIndent(child);
            if (indent <= indentation || !AgentMDListMarker(child) || [self isDividerLine:[child substringFromIndex:indent]]) break;
            [self appendMarkdownList:lines index:index output:html depth:depth + 1];
        }
        [html appendString:@"</li>"];
    }
    [html appendString:ordered ? @"</ol>" : @"</ul>"];
}

- (NSString *)markdownMath:(NSString *)formula source:(NSString *)source display:(BOOL)display {
    NSString *tag = display ? @"div" : @"span";
    return [NSString stringWithFormat:@"<%@ class='md-math%@' contenteditable='false' %@ data-md-tex=\"%@\">%@</%@>",
        tag, display ? @" md-math-display" : @"", [self markdownSourceAttribute:source],
        [self markdownAttribute:formula], [self escape:source], tag];
}

- (BOOL)appendMarkdownSpecialBlock:(NSArray<NSString *> *)lines index:(NSUInteger *)index output:(NSMutableString *)html depth:(NSUInteger)depth {
    NSUInteger start = *index, end = start + 1;
    NSString *line = lines[start];
    if (depth == 0) {
        NSDictionary *definition = self.markdownDefinitionLines[@(start)];
        if (definition) {
            [html appendFormat:@"<div class='md-definition-source' hidden contenteditable='false' %@></div>",
                [self markdownSourceAttribute:definition[@"source"]]];
            *index = [definition[@"end"] unsignedIntegerValue];
            return YES;
        }
    }
    if ([self isDividerLine:line]) {
        [html appendFormat:@"<hr class='markdown-divider' %@>", [self markdownSourceAttribute:line]];
        return YES;
    }
    if (![self usesPortableMarkdown] && [line isEqualToString:@"$$"]) {
        while (end < lines.count && ![lines[end] isEqualToString:@"$$"]) end++;
        if (end < lines.count) {
            [html appendString:[self markdownMath:[self sourceForMarkdownLines:lines start:start + 1 end:end]
                source:[self sourceForMarkdownLines:lines start:start end:end + 1] display:YES]];
            *index = end;
            return YES;
        }
    }
    if (AgentMDUnindentCode(line) && !AgentMDBlank(line)) {
        NSMutableArray *content = [NSMutableArray array];
        for (end = start; end < lines.count; end++) {
            NSString *code = AgentMDUnindentCode(lines[end]);
            if (!code && end + 1 < lines.count && AgentMDBlank(lines[end]) && AgentMDUnindentCode(lines[end + 1])) code = @"";
            if (!code) break;
            [content addObject:code];
        }
        [html appendFormat:@"<pre class='md-indented-code' %@ contenteditable='false'>%@</pre>",
            [self markdownSourceAttribute:[self sourceForMarkdownLines:lines start:start end:end]], [self escape:[content componentsJoinedByString:@"\n"]]];
        *index = end - 1;
        return YES;
    }
    if (depth >= 24) return NO;
    if ([line hasPrefix:@">"]) {
        NSMutableArray *quoted = [NSMutableArray array];
        for (end = start; end < lines.count && [lines[end] hasPrefix:@">"]; end++) {
            NSString *text = [lines[end] substringFromIndex:1];
            if ([text hasPrefix:@" "]) text = [text substringFromIndex:1];
            [quoted addObject:text];
        }
        NSString *marker = quoted.firstObject;
        NSDictionary *labels = @{@"codex":@"Codex", @"claude":@"Claude", @"note":@"Note", @"tip":@"Tip", @"important":@"Important", @"warning":@"Warning", @"caution":@"Caution"};
        NSString *type = [marker hasPrefix:@"[!"] && [marker hasSuffix:@"]"] ?
            [marker substringWithRange:NSMakeRange(2, marker.length - 3)].lowercaseString : nil;
        if (![self usesPortableMarkdown] && type && labels[type]) {
            [quoted removeObjectAtIndex:0];
            [html appendFormat:@"<aside class='md-callout md-callout-%@' data-md-callout=\"%@\"><div class='md-callout-title' contenteditable='false'>%@</div>",
                type, [self markdownAttribute:marker], labels[type]];
            [self appendMarkdownBlocks:quoted output:html depth:depth + 1];
            [html appendString:@"</aside>"];
        } else if ([quoted indexOfObjectPassingTest:^BOOL(NSString *text, NSUInteger i, BOOL *stop) {
            return [text hasPrefix:@">"] || AgentMDBlank(text);
        }] != NSNotFound) {
            [html appendString:@"<blockquote class='md-structured-quote'>"];
            [self appendMarkdownBlocks:quoted output:html depth:depth + 1];
            [html appendString:@"</blockquote>"];
        } else {
            [html appendString:@"<blockquote>"];
            for (NSUInteger i = 0; i < quoted.count; i++) {
                if (i) [html appendString:@"<br>"];
                [html appendString:[self inlineHTML:quoted[i]]];
            }
            [html appendString:@"</blockquote>"];
        }
        *index = end - 1;
        return YES;
    }
    return ![self usesPortableMarkdown] && [self appendMarkdownExtendedBlock:lines index:index output:html depth:depth];
}

- (BOOL)appendMarkdownExtendedBlock:(NSArray<NSString *> *)lines index:(NSUInteger *)index output:(NSMutableString *)html depth:(NSUInteger)depth {
    NSUInteger start = *index, end = start + 1;
    NSString *line = lines[start];
    static NSRegularExpression *admonition, *summary, *definition;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        admonition = [NSRegularExpression regularExpressionWithPattern:@"^!!![ \\t]+(note|tip|important|warning|caution)(?:[ \\t]+\"([^\"]*)\")?[ \\t]*$" options:NSRegularExpressionCaseInsensitive error:nil];
        summary = [NSRegularExpression regularExpressionWithPattern:@"^\\s*<summary>\\s*([^<>]+?)\\s*</summary>\\s*$" options:NSRegularExpressionCaseInsensitive error:nil];
        definition = [NSRegularExpression regularExpressionWithPattern:@"^ {0,3}:[ \\t]+(.+)$" options:0 error:nil];
    });
    NSTextCheckingResult *alert = AgentMDMatch(admonition, line);
    if (alert && end < lines.count && AgentMDUnindentCode(lines[end])) {
        NSMutableArray *body = [NSMutableArray array];
        for (; end < lines.count; end++) {
            NSString *text = AgentMDUnindentCode(lines[end]);
            if (!text && end + 1 < lines.count && AgentMDBlank(lines[end]) && AgentMDUnindentCode(lines[end + 1])) text = @"";
            if (!text) break;
            [body addObject:text];
        }
        NSString *kind = AgentMDGroup(line, alert, 1).lowercaseString;
        NSString *title = AgentMDGroup(line, alert, 2);
        [html appendFormat:@"<aside class='md-callout md-callout-%@' %@ contenteditable='false'><div class='md-callout-title'>%@</div>",
            kind, [self markdownSourceAttribute:[self sourceForMarkdownLines:lines start:start end:end]],
            [self escape:title.length ? title : kind.capitalizedString]];
        [self appendMarkdownBlocks:body output:html depth:depth + 1];
        [html appendString:@"</aside>"];
        *index = end - 1;
        return YES;
    }
    BOOL centered = [@[@"<div align=\"center\">", @"<div align='center'>", @"<div align=center>"] containsObject:line.lowercaseString];
    NSString *opening = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
    BOOL details = [@[@"<details>", @"<details open>", @"<details open=\"\" >",@"<details open=\"\">"] containsObject:opening];
    if (centered || details) {
        NSString *tag = centered ? @"div" : @"details";
        NSString *closing = [NSString stringWithFormat:@"</%@>", tag];
        BOOL fenced = NO;
        for (; end < lines.count; end++) {
            if (AgentMDFence(lines[end])) fenced = !fenced;
            if (!fenced && [[lines[end] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] caseInsensitiveCompare:closing] == NSOrderedSame) break;
        }
        if (end < lines.count) {
            NSUInteger bodyStart = start + 1;
            NSString *label = nil, *summarySource = nil;
            if (details) {
                while (bodyStart < end && AgentMDBlank(lines[bodyStart])) bodyStart++;
                NSUInteger firstSummaryLine = bodyStart;
                while (bodyStart < end && [lines[bodyStart++] rangeOfString:@"</summary>" options:NSCaseInsensitiveSearch].location == NSNotFound) {}
                summarySource = [self sourceForMarkdownLines:lines start:firstSummaryLine end:bodyStart];
                NSTextCheckingResult *match = AgentMDMatch(summary, summarySource);
                if (!match) return NO;
                label = AgentMDGroup(summarySource, match, 1);
            }
            if (details) [html appendFormat:@"<details class='md-details'%@ data-md-opening=\"%@\"><summary contenteditable='false' %@>%@</summary>",
                [opening containsString:@" open"] ? @" open" : @"", [self markdownAttribute:line],
                [self markdownSourceAttribute:summarySource], [self inlineHTML:label]];
            else [html appendFormat:@"<div class='md-centered-html' contenteditable='false' %@>",
                [self markdownSourceAttribute:[self sourceForMarkdownLines:lines start:start end:end + 1]]];
            [self appendMarkdownBlocks:[lines subarrayWithRange:NSMakeRange(bodyStart, end - bodyStart)] output:html depth:depth + 1];
            [html appendFormat:@"</%@>", tag];
            *index = end;
            return YES;
        }
    }
    if ([@[@"<br>", @"<br/>", @"<br />"] containsObject:line.lowercaseString]) {
        [html appendFormat:@"<div %@ contenteditable='false'><br></div>", [self markdownSourceAttribute:line]];
        return YES;
    }
    if (AgentMDBlank(line) || end >= lines.count || !AgentMDMatch(definition, lines[end])) return NO;
    NSMutableString *entries = [NSMutableString string];
    while (end <= lines.count) {
        NSString *term = lines[end - 1];
        [entries appendFormat:@"<dt>%@</dt>", [self inlineHTML:term]];
        while (end < lines.count) {
            NSTextCheckingResult *match = AgentMDMatch(definition, lines[end]);
            if (!match) break;
            [entries appendFormat:@"<dd>%@</dd>", [self inlineHTML:AgentMDGroup(lines[end], match, 1)]];
            end++;
        }
        if (end + 2 >= lines.count || !AgentMDBlank(lines[end]) || AgentMDBlank(lines[end + 1]) ||
            !AgentMDMatch(definition, lines[end + 2])) break;
        end += 2;
    }
    [html appendFormat:@"<dl class='md-definition-list' %@ contenteditable='false'>%@</dl>",
        [self markdownSourceAttribute:[self sourceForMarkdownLines:lines start:start end:end]], entries];
    *index = end - 1;
    return YES;
}

- (NSString *)markdownEmoji:(NSString *)name {
    static NSDictionary *emoji;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *resources = self.renderResources ?: NSBundle.mainBundle.resourceURL;
        NSData *bytes = [NSData dataWithContentsOfURL:[resources URLByAppendingPathComponent:@"icons/catalog.json"]];
        NSDictionary *catalog = bytes ? [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil] : nil;
        NSMutableDictionary *names = [NSMutableDictionary dictionary];
        for (NSDictionary *entry in catalog[@"emoji"]) {
            NSString *key = [entry[@"name"] stringByReplacingOccurrencesOfString:@"[^a-zA-Z0-9]+" withString:@"_" options:NSRegularExpressionSearch
                range:NSMakeRange(0, [entry[@"name"] length])].lowercaseString;
            if (key.length && entry[@"emoji"] && !names[key]) names[key] = entry[@"emoji"];
        }
        [names addEntriesFromDictionary:@{@"smile":@"😄", @"tada":@"🎉", @"white_check_mark":@"✅", @"heart":@"❤️", @"thumbsup":@"👍"}];
        emoji = [names copy];
    });
    return emoji[name.lowercaseString];
}

- (NSString *)markdownLinkWithLabel:(NSString *)label destination:(NSString *)source title:(NSString *)title image:(BOOL)image original:(NSString *)original {
    NSString *destination = [self resolvedMarkdownDestination:source image:image];
    NSURL *url = [NSURL URLWithString:destination];
    NSString *scheme = url.scheme.lowercaseString;
    NSArray *valid = image ? @[@"http",@"https",@"agentmd-file"] : @[@"http",@"https",@"mailto",@"file"];
    BOOL inlineImage = image && [destination.lowercaseString hasPrefix:@"data:image/"];
    if (!inlineImage && ![destination hasPrefix:@"#"] && (!scheme || ![valid containsObject:scheme])) return nil;
    NSString *raw = original ? [@" " stringByAppendingString:[self markdownSourceAttribute:original]] : @"";
    if (image) return [NSString stringWithFormat:@"<img src=\"%@\" alt=\"%@\" data-markdown-src=\"%@\"%@%@>",
        [self markdownAttribute:destination], [self markdownAttribute:label], [self markdownAttribute:source], [self markdownTitle:title], raw];
    NSString *iconAttribute = @"";
    if (url.isFileURL && [@[@"md",@"markdown",@"mmd",@"feature"] containsObject:url.pathExtension.lowercaseString] &&
        ([self isURLInVault:url] || (self.fileURL && [self resourceURL:url isInside:self.fileURL.URLByDeletingLastPathComponent]))) {
        NSString *icon = [self pageIconForURL:url] ?: @"📄";
        NSDictionary *ph = [self phosphorInfo:icon];
        if (ph) {
            NSArray *codes = ph[@"codes"];
            NSString *first = [self characterForIconCode:codes.firstObject];
            NSString *second = codes.count > 1 ? [self characterForIconCode:codes[1]] : @"";
            iconAttribute = [NSString stringWithFormat:@" data-page-icon=\"%@\" data-phosphor=\"%@\" data-icon-second=\"%@\" style=\"--ph-color:#%@\"", first, ph[@"style"], second, ph[@"color"]];
        } else iconAttribute = [NSString stringWithFormat:@" data-page-icon=\"%@\"", [self markdownAttribute:icon]];
    }
    return [NSString stringWithFormat:@"<a href=\"%@\" data-markdown-href=\"%@\"%@%@%@>%@</a>",
        [self markdownAttribute:destination], [self markdownAttribute:source], [self markdownTitle:title], iconAttribute, raw, label];
}

- (NSString *)markdownInlineToken:(NSString *)raw at:(NSUInteger *)position {
    NSUInteger start = *position;
    unichar character = [raw characterAtIndex:start];
    if (character != '[' && character != '!' && character != '<' && character != ':' &&
        character != '~' && character != '^' && character != '=' && character != '$') return nil;
    BOOL portable = [self usesPortableMarkdown];
    if (portable && character != '[' && character != '!' && character != '<') return nil;
    NSRange remaining = NSMakeRange(start, raw.length - start);
    static NSRegularExpression *link, *reference, *autoLink, *literalTag, *emoji, *inlineSpan;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        link = [NSRegularExpression regularExpressionWithPattern:
            @"(!?)\\[([^\\]\\n]*)\\]\\(((?:<[^<>\\n]+>|(?:[^\\s()<>]|\\([^()\\n]*\\))+)(?:[ \\t]+(?:\"[^\"\\n]*\"|'[^'\\n]*'|\\([^()\\n]*\\)))?)[ \\t]*\\)" options:0 error:nil];
        reference = [NSRegularExpression regularExpressionWithPattern:@"(!?)\\[([^\\]\\n]+)\\](?:\\[([^\\]\\n]*)\\])?" options:0 error:nil];
        autoLink = [NSRegularExpression regularExpressionWithPattern:
            @"<((?:https?://[^<>\\s]+)|(?:[A-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Z0-9.-]+\\.[A-Z]{2,}))>" options:NSRegularExpressionCaseInsensitive error:nil];
        literalTag = [NSRegularExpression regularExpressionWithPattern:
            @"<(mark|kbd|sub|sup|strong|em)>([^\\n]*?)</\\1>|<br[ \\t]*/?>" options:NSRegularExpressionCaseInsensitive error:nil];
        emoji = [NSRegularExpression regularExpressionWithPattern:@":([A-Za-z0-9_+-]{1,48}):" options:0 error:nil];
        inlineSpan = [NSRegularExpression regularExpressionWithPattern:
            @"(~~)(?=\\S)([^\\n]+?)(?<=\\S)~~|(==)(?=\\S)([^\\n]+?)(?<=\\S)==|(~)([^\\s~]+)~|(\\^)([^\\s^]+)\\^|(\\$)(?![\\s$])([^$\\n]+?)(?<=\\S)\\$(?![0-9$])" options:0 error:nil];
    });
    NSTextCheckingResult *match = nil;
    NSString *markup = nil;
    if (character == '[' || character == '!') {
        match = [link firstMatchInString:raw options:NSMatchingAnchored range:remaining];
        if (match) {
            BOOL image = [match rangeAtIndex:1].length > 0;
            NSString *label = AgentMDGroup(raw, match, 2);
            NSArray *destination = [self markdownReferenceDestination:AgentMDGroup(raw, match, 3)];
            if (destination) markup = [self markdownLinkWithLabel:image ? label : [self inlineHTML:label]
                destination:destination[0] title:destination[1] image:image original:nil];
        } else {
            match = [reference firstMatchInString:raw options:NSMatchingAnchored range:remaining];
            if (match) {
                BOOL image = [match rangeAtIndex:1].length > 0;
                NSString *label = AgentMDGroup(raw, match, 2);
                NSString *target = AgentMDGroup(raw, match, 3);
                NSString *key = AgentMDReferenceKey(target.length ? target : label);
                NSString *original = [raw substringWithRange:match.range];
                if (!image && [match rangeAtIndex:3].location == NSNotFound && [key hasPrefix:@"^"]) {
                    markup = [self markdownFootnoteReference:key source:original];
                } else {
                    NSArray *destination = self.markdownReferences[key];
                    if (destination) markup = [self markdownLinkWithLabel:image ? label : [self inlineHTML:label]
                        destination:destination[0] title:destination[1] image:image original:original];
                }
            }
        }
    } else if (character == '<') {
        match = [autoLink firstMatchInString:raw options:NSMatchingAnchored range:remaining];
        if (match) {
            NSString *text = AgentMDGroup(raw, match, 1);
            NSString *destination = [text containsString:@"://"] ? text : [@"mailto:" stringByAppendingString:text];
            markup = [self markdownLinkWithLabel:[self escape:text] destination:destination title:@"" image:NO original:[raw substringWithRange:match.range]];
        } else if (!portable) {
            match = [literalTag firstMatchInString:raw options:NSMatchingAnchored range:remaining];
            if (match) {
                NSString *tag = AgentMDGroup(raw, match, 1).lowercaseString;
                markup = tag.length ? [NSString stringWithFormat:@"<%@ data-md-literal-tag>%@</%@>", tag,
                    [self inlineHTML:AgentMDGroup(raw, match, 2)], tag] :
                    [NSString stringWithFormat:@"<br %@>", [self markdownSourceAttribute:[raw substringWithRange:match.range]]];
            }
        }
    } else if (character == ':') {
        match = [emoji firstMatchInString:raw options:NSMatchingAnchored range:remaining];
        NSString *symbol = match ? [self markdownEmoji:AgentMDGroup(raw, match, 1)] : nil;
        if (symbol) markup = [NSString stringWithFormat:@"<span class='md-emoji' %@ contenteditable='false'>%@</span>",
            [self markdownSourceAttribute:[raw substringWithRange:match.range]], symbol];
    } else {
        match = [inlineSpan firstMatchInString:raw options:NSMatchingAnchored range:remaining];
        if (match) {
            NSArray *tags = @[@"del", @"mark", @"sub", @"sup", @"math"];
            for (NSUInteger i = 0; i < tags.count; i++) {
                NSString *text = AgentMDGroup(raw, match, i * 2 + 2);
                if (!text.length) continue;
                NSString *tag = tags[i];
                markup = i == 4 ? [self markdownMath:text source:[raw substringWithRange:match.range] display:NO] :
                    [NSString stringWithFormat:@"<%@>%@</%@>", tag, [self inlineHTML:text], tag];
                break;
            }
        }
    }
    if (markup) *position = NSMaxRange(match.range);
    return markup;
}

- (NSString *)markdownTableAlignment:(NSArray<NSString *> *)markers column:(NSUInteger)column {
    if (column >= markers.count) return @"";
    NSString *marker = markers[column];
    BOOL start = [marker hasPrefix:@":"], end = [marker hasSuffix:@":"];
    if (!start && !end) return @"";
    return [NSString stringWithFormat:@" data-md-align='%@'", start ? (end ? @"center" : @"left") : @"right"];
}
