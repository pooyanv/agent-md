static NSArray<NSDictionary *> *AgentVaultMatches(NSURL *root, NSString *query, BOOL (^cancelled)(void)) {
    NSMutableArray *titles = [NSMutableArray array], *contents = [NSMutableArray array];
    NSDirectoryEnumerator *files = [NSFileManager.defaultManager enumeratorAtURL:root
        includingPropertiesForKeys:@[NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey]
        options:NSDirectoryEnumerationSkipsHiddenFiles | NSDirectoryEnumerationSkipsPackageDescendants errorHandler:nil];
    NSString *prefix = [root.path.stringByStandardizingPath.stringByResolvingSymlinksInPath stringByAppendingString:@"/"];
    for (NSURL *url in files) {
        if (cancelled()) return @[];
        if (![@[@"md",@"markdown",@"mmd",@"feature",@"json"] containsObject:url.pathExtension.lowercaseString]) continue;
        NSDictionary *attributes = [url resourceValuesForKeys:@[NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey] error:nil];
        if (![attributes[NSURLIsRegularFileKey] boolValue] || [attributes[NSURLIsSymbolicLinkKey] boolValue]) continue;
        NSString *path = url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
        if (![path hasPrefix:prefix]) continue;
        NSString *relative = [path substringFromIndex:prefix.length];
        if ([relative localizedStandardContainsString:query]) {
            [titles addObject:@{@"url":url, @"detail":relative}];
            continue;
        }
        @autoreleasepool {
            NSString *document = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
            NSRange match = [document rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch];
            if (!document || match.location == NSNotFound || contents.count >= 200) continue;
            NSRange line = [document lineRangeForRange:match];
            NSUInteger start = MAX(line.location, match.location > 35 ? match.location - 35 : 0);
            NSRange excerpt = [document rangeOfComposedCharacterSequencesForRange:NSMakeRange(start, MIN(170, NSMaxRange(line)-start))];
            NSString *snippet = [[document substringWithRange:excerpt] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            [contents addObject:@{@"url":url, @"detail":[NSString stringWithFormat:@"%@  ·  %@",relative,snippet]}];
        }
    }
    [titles sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"detail"] localizedStandardCompare:b[@"detail"]];
    }];
    [titles addObjectsFromArray:contents];
    return [titles subarrayWithRange:NSMakeRange(0, MIN(titles.count, 200))];
}

@interface AgentVaultSearch : NSWindowController <NSTableViewDataSource,NSTableViewDelegate,NSTextFieldDelegate>
@property(nonatomic,strong) NSURL *root;
@property(nonatomic,strong) NSSearchField *field;
@property(nonatomic,strong) NSTableView *table;
@property(nonatomic,strong) NSTextField *status;
@property(nonatomic,strong) NSArray<NSDictionary *> *matches;
@property(nonatomic,strong) NSOperationQueue *queue;
@property(nonatomic,copy) void (^openResult)(NSURL *);
@property(nonatomic,copy) NSString *(^displayTitle)(NSURL *);
@end

@implementation AgentVaultSearch
- (instancetype)init {
    NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,650,430)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    if (!(self = [super initWithWindow:panel])) return nil;
    panel.releasedWhenClosed = NO;
    panel.title = @"Search Vault";
    panel.contentMinSize = NSMakeSize(450,280);
    self.queue = [NSOperationQueue new];
    self.queue.maxConcurrentOperationCount = 1;
    self.queue.qualityOfService = NSQualityOfServiceUserInitiated;

    self.field = [NSSearchField new];
    self.field.placeholderString = @"Search titles and contents";
    self.field.delegate = self;
    self.status = [NSTextField labelWithString:@"Search saved documents in this vault."];
    self.status.textColor = NSColor.secondaryLabelColor;
    self.table = [NSTableView new];
    self.table.headerView = nil;
    self.table.rowHeight = 40;
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.target = self;
    self.table.action = @selector(openSelected:);
    self.table.accessibilityLabel = @"Vault search results";
    [self.table addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"Result"]];
    NSScrollView *scroll = [NSScrollView new];
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.documentView = self.table;
    NSStackView *stack = [NSStackView stackViewWithViews:@[self.field,scroll,self.status]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.edgeInsets = NSEdgeInsetsMake(14,14,12,14);
    stack.spacing = 9;
    stack.alignment = NSLayoutAttributeWidth;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [panel.contentView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:panel.contentView.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:panel.contentView.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:panel.contentView.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:panel.contentView.bottomAnchor]
    ]];
    return self;
}
- (void)search {
    [self.queue cancelAllOperations];
    self.matches = @[];
    [self.table reloadData];
    NSString *query = [self.field.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!query.length) { self.status.stringValue = @"Search saved documents in this vault."; return; }
    self.status.stringValue = @"Searching…";
    NSURL *root = self.root;
    NSBlockOperation *job = [NSBlockOperation new];
    __weak NSBlockOperation *weakJob = job;
    __weak AgentVaultSearch *weakSelf = self;
    [job addExecutionBlock:^{
        NSArray *results = AgentVaultMatches(root,query,^BOOL{ return !weakJob || weakJob.cancelled; });
        NSBlockOperation *completed = weakJob;
        dispatch_async(dispatch_get_main_queue(), ^{
            AgentVaultSearch *search = weakSelf;
            if (!search || !completed || completed.cancelled || ![search.root isEqual:root]) return;
            search.matches = results;
            [search.table reloadData];
            if (results.count) [search.table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
            search.status.stringValue = results.count == 200 ? @"Showing the first 200 results" :
                (results.count ? [NSString stringWithFormat:@"%lu results",(unsigned long)results.count] : @"No matching documents");
        });
    }];
    [self.queue addOperation:job];
}
- (void)controlTextDidChange:(NSNotification *)note {
    [self.queue cancelAllOperations];
    self.matches = @[];
    [self.table reloadData];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(search) object:nil];
    [self performSelector:@selector(search) withObject:nil afterDelay:.18];
}
- (BOOL)control:(NSControl *)control textView:(NSTextView *)text doCommandBySelector:(SEL)command {
    if (command == @selector(insertNewline:)) { [self openSelected:nil]; return YES; }
    if (command == @selector(cancelOperation:)) { [self close]; return YES; }
    if (command != @selector(moveUp:) && command != @selector(moveDown:)) return NO;
    if (self.matches.count) {
        NSInteger row = MAX(0, MIN((NSInteger)self.matches.count - 1, self.table.selectedRow + (command == @selector(moveUp:) ? -1 : 1)));
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        [self.table scrollRowToVisible:row];
    }
    return YES;
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)table { return self.matches.count; }
- (NSView *)tableView:(NSTableView *)table viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSDictionary *match = self.matches[row];
    NSURL *url = match[@"url"];
    NSString *name = self.displayTitle ? self.displayTitle(url) : url.lastPathComponent.stringByDeletingPathExtension;
    NSTextField *title = [NSTextField labelWithString:name ?: url.lastPathComponent];
    title.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    NSTextField *detail = [NSTextField labelWithString:match[@"detail"]];
    detail.font = [NSFont systemFontOfSize:11];
    detail.textColor = NSColor.secondaryLabelColor;
    title.lineBreakMode = detail.lineBreakMode = NSLineBreakByTruncatingTail;
    NSStackView *cell = [NSStackView stackViewWithViews:@[title,detail]];
    cell.orientation = NSUserInterfaceLayoutOrientationVertical;
    cell.alignment = NSLayoutAttributeWidth;
    cell.spacing = 2;
    cell.edgeInsets = NSEdgeInsetsMake(3,7,3,7);
    return cell;
}
- (void)openSelected:(id)sender {
    NSInteger row = self.table.selectedRow;
    if (row < 0 || row >= (NSInteger)self.matches.count) return;
    if (sender == self.table && self.table.clickedRow < 0) return;
    [self close];
    if (self.openResult) self.openResult(self.matches[row][@"url"]);
}
@end
