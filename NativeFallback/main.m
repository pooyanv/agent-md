#import <CommonCrypto/CommonDigest.h>
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CoreText/CoreText.h>
#import <AVFoundation/AVFoundation.h>
#import <fcntl.h>
#import <errno.h>
#import <unistd.h>

@interface AgentModeControl : NSSegmentedControl
@property(nonatomic,assign) BOOL khesht;
@end
@implementation AgentModeControl
- (void)drawRect:(NSRect)dirtyRect {
    if (!self.khesht || self.segmentCount < 2) { [super drawRect:dirtyRect]; return; }
    [[NSColor colorWithSRGBRed:0.18 green:0.19 blue:0.17 alpha:1] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 1, 2) xRadius:7 yRadius:7] fill];
    CGFloat width = NSWidth(self.bounds) / self.segmentCount;
    for (NSInteger index = 0; index < self.segmentCount; index++) {
        NSRect rect = NSMakeRect(index * width + 1, 2, width - 2, NSHeight(self.bounds) - 4);
        BOOL selected = self.selectedSegment == index;
        NSColor *background = selected ? [NSColor colorWithSRGBRed:229.0/255 green:172.0/255 blue:130.0/255 alpha:1] : [NSColor colorWithSRGBRed:0.18 green:0.19 blue:0.17 alpha:1];
        [background setFill]; [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:7 yRadius:7] fill];
        NSColor *foreground = selected ? [NSColor colorWithSRGBRed:24.0/255 green:26.0/255 blue:21.0/255 alpha:1] : NSColor.whiteColor;
        NSDictionary *attributes = @{NSFontAttributeName:self.font ?: [NSFont systemFontOfSize:13], NSForegroundColorAttributeName:foreground};
        NSString *label = [self labelForSegment:index]; NSSize size = [label sizeWithAttributes:attributes];
        [label drawAtPoint:NSMakePoint(NSMidX(rect)-size.width/2, NSMidY(rect)-size.height/2) withAttributes:attributes];
    }
    if (self.window.firstResponder == self) {
        [[NSColor colorWithSRGBRed:229.0/255 green:172.0/255 blue:130.0/255 alpha:1] setStroke];
        NSBezierPath *focus = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5) xRadius:8 yRadius:8];
        focus.lineWidth = 1; [focus stroke];
    }
}
@end

@interface AgentMDPreviewWebView : WKWebView
@end
@implementation AgentMDPreviewWebView
- (void)magnifyWithEvent:(NSEvent *)event {
    NSPoint point=[self convertPoint:event.locationInWindow fromView:nil];
    if(!self.isFlipped)point.y=NSHeight(self.bounds)-point.y;
    NSString *script=[NSString stringWithFormat:@"window.agentMDCanvasMagnify?.(%f,%f,%f) ?? false",1+event.magnification,point.x,point.y];
    [self evaluateJavaScript:script completionHandler:^(id handled,NSError *error){if(![handled boolValue])[super magnifyWithEvent:event];}];
}
- (void)smartMagnifyWithEvent:(NSEvent *)event {
    NSPoint point=[self convertPoint:event.locationInWindow fromView:nil];
    if(!self.isFlipped)point.y=NSHeight(self.bounds)-point.y;
    [self evaluateJavaScript:[NSString stringWithFormat:@"window.agentMDCanvasSmartMagnify?.(%f,%f) ?? false",point.x,point.y] completionHandler:^(id handled,NSError *error){if(![handled boolValue])[super smartMagnifyWithEvent:event];}];
}
@end

@interface AgentDropScrollView : NSScrollView
@property(nonatomic,copy) void (^fileDropHandler)(NSArray<NSURL *> *);
@end
@implementation AgentDropScrollView
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    NSArray *files = [sender.draggingPasteboard readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    return files.count ? NSDragOperationCopy : NSDragOperationNone;
}
- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)sender { return YES; }
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSArray *files = [sender.draggingPasteboard readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
    if (!files.count || !self.fileDropHandler) return NO;
    self.fileDropHandler(files);
    return YES;
}
@end

@interface AgentMDWindow : NSWindow
@property(nonatomic,copy) BOOL (^speechSpaceHandler)(BOOL repeated);
@end
@implementation AgentMDWindow
- (void)sendEvent:(NSEvent *)event {
    const NSEventModifierFlags modifiers = NSEventModifierFlagCommand | NSEventModifierFlagControl |
        NSEventModifierFlagOption | NSEventModifierFlagShift;
    if (event.type == NSEventTypeKeyDown && event.keyCode == 49 && !(event.modifierFlags & modifiers) &&
        ![self.firstResponder isKindOfClass:NSTextView.class] && self.speechSpaceHandler && self.speechSpaceHandler(event.isARepeat)) return;
    if(event.type==NSEventTypeMagnify || event.type==NSEventTypeSmartMagnify){
        NSPoint point=[self.contentView convertPoint:event.locationInWindow fromView:nil];
        NSView *view=[self.contentView hitTest:point];
        while(view && ![view isKindOfClass:AgentMDPreviewWebView.class])view=view.superview;
        if(view){
            if(event.type==NSEventTypeMagnify)[view magnifyWithEvent:event];
            else [view smartMagnifyWithEvent:event];
            return;
        }
    }
    [super sendEvent:event];
}
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    NSEventModifierFlags flags = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    NSString *key = event.charactersIgnoringModifiers.lowercaseString;
    if ([key isEqualToString:@"a"] && (flags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift)) == NSEventModifierFlagCommand) {
        NSView *view = [self.firstResponder isKindOfClass:NSView.class] ? (NSView *)self.firstResponder : nil;
        while (view && ![view isKindOfClass:AgentMDPreviewWebView.class]) view = view.superview;
        if (view) {
            WKWebView *web = (WKWebView *)view;
            NSResponder *responder = self.firstResponder;
            [web evaluateJavaScript:@"window.agentMDSelectAll?.() || false" completionHandler:^(id handled, NSError *error) {
                if (![handled boolValue] && self.firstResponder == responder) [responder tryToPerform:@selector(selectAll:) with:nil];
            }];
            return YES;
        }
    }
    BOOL deleteWord = [key isEqualToString:@"\x7f"] && !(flags & (NSEventModifierFlagShift | NSEventModifierFlagOption));
    if ((flags & NSEventModifierFlagCommand) && !(flags & NSEventModifierFlagControl) &&
        (deleteWord || [@[@"s", @"n", @"o", @"b", @"i", @"k", @"e", @"f", @"g", @"v", @"c", @"\\"] containsObject:key] || ([key isEqualToString:@"v"] && (flags & NSEventModifierFlagShift)) || ([key isEqualToString:@"c"] && (flags & NSEventModifierFlagOption)))) {
        if ([NSApp.mainMenu performKeyEquivalent:event]) return YES;
    }
    return [super performKeyEquivalent:event];
}
@end

@interface AgentVaultCell : NSTableCellView
@property(nonatomic,strong) NSButton *hideButton;
@property(nonatomic,strong) NSTextField *pageIconLabel;
@property(nonatomic,strong) NSButton *moreButton;
@property(nonatomic,assign) BOOL showsPageActions;
@property(nonatomic,strong) NSTrackingArea *hoverArea;
@end
@implementation AgentVaultCell
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (self.hoverArea) [self removeTrackingArea:self.hoverArea];
    self.hoverArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect owner:self userInfo:nil];
    [self addTrackingArea:self.hoverArea];
}
- (void)mouseEntered:(NSEvent *)event { self.hideButton.hidden = NO; self.moreButton.hidden = !self.showsPageActions; }
- (void)mouseExited:(NSEvent *)event { self.hideButton.hidden = YES; self.moreButton.hidden = YES; }
@end

@interface AgentVaultItem : NSObject
@property(nonatomic,strong) NSURL *url;
@property(nonatomic,strong) NSURL *childrenURL;
@property(nonatomic,assign) BOOL directory;
@property(nonatomic,strong) NSArray<AgentVaultItem *> *children;
@end
@implementation AgentVaultItem
@end

@interface AgentPageRow : NSTableRowView
@property(nonatomic,strong) NSColor *pageSelectionColor;
@end
@implementation AgentPageRow
- (void)drawSelectionInRect:(NSRect)dirtyRect {
    if (!self.pageSelectionColor) { [super drawSelectionInRect:dirtyRect]; return; }
    if (!self.selected) return;
    [self.pageSelectionColor setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 7, 2) xRadius:6 yRadius:6] fill];
}
@end

#include "VaultSearch.inc"

typedef NS_ENUM(NSInteger, AgentWorkspaceItem) {
    AgentWorkspaceTabs, AgentWorkspaceBreadcrumbs, AgentWorkspaceTools,
    AgentWorkspaceDocumentControls, AgentWorkspaceReadAloud,
    AgentWorkspaceModeSelector, AgentWorkspaceNavigationSelector, AgentWorkspaceThemePicker,
    AgentWorkspaceDirectionPicker, AgentWorkspaceWrapCode
};

static NSString *const AgentSkipVaultRestore = @"AgentMD.skipVaultRestore";
static NSString *const AgentRestoreTabs = @"AgentMD.restoreTabs";
static NSString *const AgentLastTabs = @"AgentMD.lastTabs";
static NSString *const AgentLastActiveTab = @"AgentMD.lastActiveTab";

enum { AgentThemeUn8Light = 9, AgentThemeUn8Dark = 10, AgentThemeGarden = 11, AgentThemeClassic = 12, AgentThemeChief = 13, AgentThemeChiefDark, AgentThemeOldFashioned, AgentThemeEasyRead, AgentThemeEasyReadDark, AgentThemeGlassy, AgentThemeHoushDark, AgentThemeNotionDark };
static NSString *const AgentHexCodeBackground = @"AgentMD.hexCodeBackground";
BOOL AgentMDUsesHexCodeBackground(void) {
    NSString *domain = NSBundle.mainBundle.bundleIdentifier;
    if ([domain hasSuffix:@".rapidnotes"] || [domain hasSuffix:@".quicklook"]) {
        domain = [domain substringToIndex:[domain rangeOfString:@"." options:NSBackwardsSearch].location];
        CFPreferencesAppSynchronize((__bridge CFStringRef)domain);
        return CFPreferencesGetAppBooleanValue((__bridge CFStringRef)AgentHexCodeBackground, (__bridge CFStringRef)domain, NULL);
    }
    return [NSUserDefaults.standardUserDefaults boolForKey:AgentHexCodeBackground];
}

void AgentMDSampleHexColor(void (^completion)(NSString *)) {
    [[NSColorSampler new] showSamplerWithSelectionHandler:^(NSColor *color) {
        NSColor *rgb = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
        if (!rgb) { completion(nil); return; }
        completion([NSString stringWithFormat:@"#%02x%02x%02x", (unsigned)lround(fmin(1, fmax(0, rgb.redComponent)) * 255),
                    (unsigned)lround(fmin(1, fmax(0, rgb.greenComponent)) * 255), (unsigned)lround(fmin(1, fmax(0, rgb.blueComponent)) * 255)]);
    }];
}

#import "RenderedArtifact.h"

@interface AgentMarkDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate, NSTextViewDelegate, NSTextFieldDelegate, WKScriptMessageHandler, WKScriptMessageHandlerWithReply, NSOutlineViewDataSource, NSOutlineViewDelegate, NSMenuItemValidation, WKNavigationDelegate, WKUIDelegate, WKURLSchemeHandler, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate>
@property(nonatomic,strong) NSButton *agentButton;
@property(nonatomic,strong) NSButton *selectionAsk;
@property(nonatomic,strong) NSView *sourceMentions;
@property(nonatomic,copy) NSString *mentionToken;
@property(nonatomic) NSRange mentionRange;
@property(nonatomic,strong) NSPopover *calloutComposer;
@property(nonatomic,copy) NSString *calloutAgent, *calloutQuestion, *agentRequestPrefill;
@property(nonatomic,strong) NSPanel *reviewPanel;
@property(nonatomic,strong) WKWebView *reviewWeb;
@property(nonatomic,strong) NSTask *agentProcess;
@property(nonatomic,copy) NSString *reviewSource, *reviewResult, *syncPath;
@property(nonatomic,strong) NSURL *reviewFile;
@property(nonatomic,strong) NSDictionary *reviewEntry;
@property(nonatomic) NSRange reviewRange;
@property(nonatomic) BOOL reviewStale, reviewEditing;
@property(nonatomic,strong) NSDate *inboxStamp, *syncStamp;
@property(nonatomic,strong) NSOpenPanel *cloudPanel;
@property(nonatomic,strong) NSTask *naturalTask;
@property(nonatomic,strong) NSPipe *naturalPipe;
@property(nonatomic,strong) AVAudioPlayer *naturalPlayer;
@property(nonatomic,strong) NSTimer *naturalTimer;
@property(nonatomic,strong) NSMutableArray<NSDictionary *> *naturalChunks;
@property(nonatomic,strong) NSMutableData *naturalOutput;
@property(nonatomic,strong) NSArray<NSDictionary *> *naturalWords;
@property(nonatomic,assign) NSUInteger naturalWordIndex;
@property(nonatomic,assign) BOOL naturalActive, naturalPaused, naturalFinished;
@property(nonatomic,strong) NSView *readAloudControls;
@property(nonatomic,strong) NSButton *readAloudButton;
@property(nonatomic,strong) NSButton *readStopButton;
@property(nonatomic,strong) NSPopUpButton *readSpeed;
@property(nonatomic,strong) AVSpeechSynthesizer *readSynthesizer;
@property(nonatomic,strong) AVSpeechSynthesisVoice *readVoice;
@property(nonatomic,strong) AVSpeechUtterance *readUtterance;
@property(nonatomic,copy) NSString *readText;
@property(nonatomic,assign) NSUInteger readRequest, readOffset, readPosition;
@property(nonatomic,assign) BOOL readSpeedChangedWhilePaused;
@property(nonatomic,strong) NSWindow *jsonTableWindow;
@property(nonatomic,strong) NSWindow *linkedJSONWindow;
@property(nonatomic,copy) NSString *linkedJSONToken;
@property(nonatomic,copy) NSString *linkedJSONRevision;
@property(nonatomic,strong) NSURL *linkedJSONFile;
@property(nonatomic,assign) NSRange linkedJSONRange;

@property(nonatomic,strong) NSWindow *agentVaultWindow;
@property(nonatomic,strong) NSURL *agentVaultURL;
@property(nonatomic,strong) NSPopUpButton *agentVaultClient;
@property(nonatomic,strong) NSButton *agentVaultAddButton;
@property(nonatomic,strong) NSStackView *agentVaultList;
@property(nonatomic,strong) NSTextField *agentVaultFolderLabel;
@property(nonatomic,strong) NSTextField *agentVaultStatus;
@property(nonatomic,strong) NSArray<NSControl *> *agentVaultActions;
@property(nonatomic,assign) BOOL agentVaultConnecting;
@property(nonatomic,strong) NSWindow *iconPickerWindow;
@property(nonatomic,strong) NSURL *iconPickerURL;
@property(nonatomic,strong) NSWindow *window;
@property(nonatomic,strong) NSTextView *editor;
@property(nonatomic,strong) WKWebView *preview;
@property(nonatomic,strong) NSSplitView *splitView;
@property(nonatomic,strong) NSView *documentView;
@property(nonatomic,strong) NSArray<NSLayoutConstraint *> *readingConstraints;
@property(nonatomic,strong) NSTextField *fileLabel;
@property(nonatomic,strong) NSTextField *statusLabel;
@property(nonatomic,strong) NSTextField *slashHint;
@property(nonatomic,strong) NSStackView *headerView;
@property(nonatomic,strong) NSView *headerSpacer;
@property(nonatomic,strong) NSLayoutConstraint *headerHeightConstraint;
@property(nonatomic,strong) NSLayoutConstraint *documentTopConstraint;
@property(nonatomic,assign) CGFloat normalHeaderHeight;
@property(nonatomic,assign) BOOL vaultSidebarRequestedVisible;
@property(nonatomic,strong) NSStackView *toolsView;
@property(nonatomic,strong) NSStackView *modeToolbar;
@property(nonatomic,strong) NSArray<NSView *> *modeToolbarControls;
@property(nonatomic,strong) NSButton *saveButton;
@property(nonatomic,strong) NSSegmentedControl *modeSelector;
@property(nonatomic,strong) NSURL *fileURL;
@property(nonatomic,strong) NSMutableArray<NSURL *> *documentTabs;
@property(nonatomic,strong) NSStackView *tabStrip;
@property(nonatomic,strong) NSScrollView *tabScroll;
@property(nonatomic,strong) NSWindow *settingsWindow;
@property(nonatomic,strong) NSWindow *themeStudioWindow;
@property(nonatomic,strong) NSArray<NSView *> *settingsPages;
@property(nonatomic,strong) NSArray<NSButton *> *settingsSections;
@property(nonatomic,strong) NSView *settingsDetail;
@property(nonatomic,strong) NSPopUpButton *settingsStartupMode;
@property(nonatomic,strong) NSPopUpButton *settingsHexColorDisplay;
@property(nonatomic) BOOL samplingPreviewColor;
@property(nonatomic,strong) NSPopUpButton *settingsReadSpeed;
@property(nonatomic,strong) NSPopUpButton *settingsJSONTheme;
@property(nonatomic,strong) NSButton *settingsJSONWrap;
@property(nonatomic,strong) NSButton *settingsJSONSource;
@property(nonatomic,strong) NSArray<NSButton *> *settingsMenuBarVisibility;
@property(nonatomic,strong) NSButton *settingsRapidStartup;
@property(nonatomic,strong) NSButton *settingsRapidEdge;
@property(nonatomic,strong) NSButton *settingsRapidSound;
@property(nonatomic,strong) NSSlider *settingsRapidHeight;
@property(nonatomic,strong) NSTextField *settingsRapidVault;
@property(nonatomic,strong) NSMutableArray<NSString *> *pendingAppCommands;
@property(nonatomic,strong) NSPopUpButton *settingsTheme;
@property(nonatomic,strong) NSPopUpButton *settingsNavigation;
@property(nonatomic,strong) NSPopUpButton *settingsDirection;
@property(nonatomic,strong) NSButton *settingsWrap;
@property(nonatomic,strong) NSButton *wrapCodeButton;
@property(nonatomic,strong) NSButton *settingsSidebar;
@property(nonatomic,strong) NSButton *settingsRestoreVault;
@property(nonatomic,strong) NSButton *settingsRestoreTabs;
@property(nonatomic,strong) NSArray<NSButton *> *settingsVisibility;
@property(nonatomic,assign) BOOL workspaceLaunchComplete;
@property(nonatomic,strong) NSLayoutConstraint *tabHeight;
@property(nonatomic,strong) NSLayoutConstraint *toolsHeight;
@property(nonatomic,assign) CGFloat normalToolsHeight;
@property(nonatomic,assign) BOOL untitledTab;
@property(nonatomic,strong) NSColor *tabSurface;
@property(nonatomic,strong) NSMutableArray<NSURL *> *pendingDocumentURLs;
@property(nonatomic,strong) NSURL *pendingVaultURL;
@property(nonatomic,copy) NSString *lastSavedText;
@property(nonatomic,strong) NSURL *vaultURL;
@property(nonatomic,strong) NSView *vaultSidebar;
@property(nonatomic,strong) NSOutlineView *vaultOutline;
@property(nonatomic,strong) NSTextField *vaultLabel;
@property(nonatomic,strong) NSButton *vaultToggleButton;
@property(nonatomic,strong) NSStackView *vaultList;
@property(nonatomic,strong) NSArray<NSView *> *classicNavigationViews;
@property(nonatomic,strong) NSArray<NSView *> *modernNavigationViews;
@property(nonatomic,strong) NSButton *workspacePicker;
@property(nonatomic,strong) NSPopover *workspacePopover;
@property(nonatomic,strong) NSTextField *pagesHeading;
@property(nonatomic,strong) AgentModeControl *navigationSelector;
@property(nonatomic,strong) NSStackView *pagePath;
@property(nonatomic,strong) NSView *pagePathBar;
@property(nonatomic,strong) NSLayoutConstraint *pagePathHeight;
@property(nonatomic,copy) NSArray<NSString *> *pagePathState;
@property(nonatomic,copy) NSArray *pagePathURLs;
@property(nonatomic,strong) NSColor *pageInk;
@property(nonatomic,strong) NSColor *pageAccent;
@property(nonatomic,strong) NSColor *pageSelectionColor;
@property(nonatomic,assign) BOOL modernNavigation;
@property(nonatomic,strong) NSURL *navigationRoot;
@property(nonatomic,assign) BOOL notionExport;
@property(nonatomic,copy) NSSet<NSString *> *exportPageFolders;
@property(nonatomic,strong) NSPanel *aboutPanel;
@property(nonatomic,strong) NSPanel *mcpGuidePanel;
@property(nonatomic,strong) WKWebView *mcpGuideWeb;
@property(nonatomic,strong) NSWindow *projectBoardWindow;
@property(nonatomic,strong) WKWebView *projectBoardWeb;
@property(nonatomic,strong) AgentVaultSearch *vaultSearch;
@property(nonatomic,strong) WKWebView *exportPreview;
@property(nonatomic,strong) AgentMDRenderedArtifact *artifactRenderer;
@property(nonatomic,strong) NSURL *exportRoot;
@property(nonatomic,copy) NSString *exportDocumentTitle;
@property(nonatomic,copy) void (^exportCompletion)(NSString *, NSError *);
@property(nonatomic,strong) NSMutableArray<NSString *> *vaultPaths;
@property(nonatomic,strong) NSArray<AgentVaultItem *> *vaultItems;
@property(nonatomic,strong) AgentVaultItem *pageMenuItem;
@property(nonatomic,assign) BOOL selectingVaultItem;
@property(nonatomic,assign) NSInteger mode;
@property(nonatomic,assign) BOOL codeWrap;
@property(nonatomic,assign) BOOL slashMenuVisible;
@property(nonatomic,assign) NSRange slashRange;
@property(nonatomic,assign) BOOL syncingPreview;
@property(nonatomic,assign) BOOL darkMode;
@property(nonatomic,assign) NSInteger themeMode;
@property(nonatomic,assign) NSInteger directionMode;
@property(nonatomic,copy) NSString *renderMarkdown;
@property(nonatomic,copy) NSString *draftExtension;
@property(nonatomic,strong) NSURL *draftDirectory;
@property(nonatomic,strong) NSURL *draftParent;
@property(nonatomic,copy) NSString *draftParentRevision;
@property(nonatomic,strong) NSMutableDictionary<NSString *,NSArray<NSString *> *> *markdownReferences;
@property(nonatomic,strong) NSMutableDictionary<NSString *,NSArray<NSString *> *> *markdownFootnotes;
@property(nonatomic,strong) NSMutableDictionary<NSNumber *,NSDictionary *> *markdownDefinitionLines;
@property(nonatomic,strong) NSMutableOrderedSet<NSString *> *markdownFootnoteOrder;
@property(nonatomic,strong) NSMutableDictionary<NSString *,NSNumber *> *markdownFootnoteUses;
@property(nonatomic,strong) NSMutableSet<NSString *> *markdownHeadingIDs;
- (void)appendMarkdownBlocks:(NSArray<NSString *> *)lines output:(NSMutableString *)html depth:(NSUInteger)depth;
- (NSString *)markdownFragment:(NSString *)source;
- (BOOL)usesPortableMarkdown;

@property(nonatomic,strong) NSURL *renderResources;
@property(nonatomic,strong) NSPopUpButton *themePopup;
@property(nonatomic,strong) NSPopUpButton *directionPopup;
@property(nonatomic,strong) NSPanel *findPanel;
@property(nonatomic,strong) NSSearchField *findField;
@property(nonatomic,strong) NSTextField *replaceField;
@property(nonatomic,strong) NSTextField *findStatus;
@property(nonatomic,strong) NSButton *matchCase;
@property(nonatomic,strong) NSButton *replaceButton;
@property(nonatomic,strong) NSButton *replaceAllButton;
@property(nonatomic,strong) NSDictionary *previewState;
@property(nonatomic,copy) NSString *previewDocumentKey;
@property(nonatomic,assign) NSUInteger previewGeneration;
@property(nonatomic,assign) BOOL canvasFullscreen;
@property(nonatomic,assign) BOOL canvasOwnsFullscreen;
@property(nonatomic,assign) CGFloat canvasDividerFraction;
@end

@implementation AgentMarkDelegate
#include "PageResources.inc"
#include "WorkspaceNavigation.inc"
#include "AboutAgentMD.inc"
#include "HTMLExport.inc"
#include "NaturalVoice.inc"
#include "ReadAloud.inc"
#include "DocumentTabs.inc"
#include "ThemeStudio.inc"
#include "WorkspaceSettings.inc"
#include "MCPSetup.inc"
#include "AgentVault.inc"
#include "ProjectBoard.inc"
#include "AgentMentions.inc"
#include "AgentCallouts.inc"
#include "AgentReview.inc"

- (BOOL)application:(NSApplication *)application openFile:(NSString *)filename {
    [self application:application openURLs:@[[NSURL fileURLWithPath:filename]]];
    return YES;
}
- (void)application:(NSApplication *)application openFiles:(NSArray<NSString *> *)filenames {
    NSMutableArray<NSURL *> *urls = [NSMutableArray arrayWithCapacity:filenames.count];
    for (NSString *path in filenames) [urls addObject:[NSURL fileURLWithPath:path]];
    [self application:application openURLs:urls];
    [application replyToOpenOrPrint:NSApplicationDelegateReplySuccess];
}

- (void)application:(NSApplication *)application openURLs:(NSArray<NSURL *> *)urls {
    NSMutableArray<NSURL *> *files = [NSMutableArray array];
    for (NSURL *url in urls) {
        if (url.isFileURL) {
            [files addObject:url];
        } else {
            NSString *command = [self appCommandFromURL:url];
            if (!command) continue;
            if (self.workspaceLaunchComplete) [self runAppCommand:command];
            else {
                if (!self.pendingAppCommands) self.pendingAppCommands = [NSMutableArray array];
                [self.pendingAppCommands addObject:command];
            }
        }
    }
    if (!files.count) return;
    if (self.editor) [self flushPreviewThen:^{ [self openDocumentURLs:files]; }];
    else [self openDocumentURLs:files];
    [self.window makeKeyAndOrderFront:nil];
    [application activateIgnoringOtherApps:YES];
}
- (NSString *)appCommandFromURL:(NSURL *)url {
    NSSet *commands = [NSSet setWithArray:@[@"open", @"settings", @"json", @"canvas", @"project-board", @"agent-vault", @"mcp", @"about"]];
    NSString *command = url.host;
    NSString *expected = [@"agent-md://" stringByAppendingString:command ?: @""];
    return command && [commands containsObject:command] && [url.absoluteString isEqualToString:expected] ? command : nil;
}
- (void)runAppCommand:(NSString *)command {
    [NSApp activateIgnoringOtherApps:YES];
    if ([command isEqualToString:@"open"]) [self openMDPad:nil];
    else if ([command isEqualToString:@"settings"]) [self showWorkspaceSettings:nil];
    else if ([command isEqualToString:@"json"]) [self showJSONTable:nil];
    else if ([command isEqualToString:@"canvas"]) [self showPureCanvas:nil];
    else if ([command isEqualToString:@"project-board"]) [self showProjectBoard:nil];
    else if ([command isEqualToString:@"agent-vault"]) [self showAgentVault:nil];
    else if ([command isEqualToString:@"mcp"]) [self showMCPSetup:nil];
    else if ([command isEqualToString:@"about"]) [self showAboutAgentMD:nil];
}
- (void)openMDPad:(id)sender {
    [self.window makeKeyAndOrderFront:nil];
    [self revealOpenVaultFile];
}
- (void)applicationDidBecomeActive:(NSNotification *)notification {
    [self syncWorkspaceSettings];
    if (self.vaultURL) [self reloadVault];
    [self refreshProjectBoard];
}
- (void)openDocumentURLs:(NSArray<NSURL *> *)urls {
    for (NSURL *url in urls) {
        if (!url.isFileURL) continue;
        BOOL directory = NO;
        [NSFileManager.defaultManager fileExistsAtPath:url.path isDirectory:&directory];
        if (directory) { if (self.editor) [self openVaultAtURL:url]; else self.pendingVaultURL = url; }
        else if (![self openURL:url]) break;
    }
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)application hasVisibleWindows:(BOOL)visible {
    if (!visible) [self.window makeKeyAndOrderFront:nil];
    return YES;
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    if (!self.editor) return NSTerminateNow;
    [self flushPreviewThen:^{
        [sender replyToApplicationShouldTerminate:[self prepareForDocumentSwitch]];
    } ifPreviewChanged:^{
        [sender replyToApplicationShouldTerminate:NO];
    }];
    return NSTerminateLater;
}
- (void)launchRapidNotesInBackground:(BOOL)background {
    NSURL *helper = [NSBundle.mainBundle.bundleURL URLByAppendingPathComponent:@"Contents/Helpers/Rapid Notes.app"];
    if (![NSFileManager.defaultManager fileExistsAtPath:helper.path] && background) return;
    NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration configuration];
    configuration.activates = !background;
    configuration.addsToRecentItems = NO;
    if (background) {
        NSString *identifier = [NSBundle.mainBundle.bundleIdentifier stringByAppendingString:@".rapidnotes"];
        if ([NSRunningApplication runningApplicationsWithBundleIdentifier:identifier].count) return;
        configuration.arguments = @[@"--background"];
    }
    [NSWorkspace.sharedWorkspace openApplicationAtURL:helper configuration:configuration completionHandler:^(NSRunningApplication *app, NSError *error) {
        if (error && !background) dispatch_async(dispatch_get_main_queue(), ^{ [self showError:error.localizedDescription]; });
    }];
}
- (void)openRapidNotes:(id)sender {
    [self launchRapidNotesInBackground:NO];
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    for (NSString *fontName in @[@"Inter-Variable.ttf", @"CascadiaCode-Regular.ttf", @"AzarMehr-DS2-Thin.ttf", @"AzarMehr-DS2-ExtraLight.ttf", @"AzarMehr-DS2-Light.ttf", @"AzarMehr-DS2-Regular.ttf", @"AzarMehr-DS2-Medium.ttf", @"AzarMehr-DS2-SemiBold.ttf", @"AzarMehr-DS2-Bold.ttf", @"AzarMehr-DS2-ExtraBold.ttf", @"AzarMehr-DS2-Black.ttf", @"AzarMehr-DS2-ExtraBlack.ttf", @"AzarMehr-DS3-Regular.ttf"]) {
        NSURL *fontURL = [NSBundle.mainBundle URLForResource:fontName.stringByDeletingPathExtension withExtension:fontName.pathExtension];
        if (fontURL) CTFontManagerRegisterFontsForURL((__bridge CFURLRef)fontURL, kCTFontManagerScopeProcess, NULL);
    }
    [self buildMenu];
    NSNumber *startupMode = [NSUserDefaults.standardUserDefaults objectForKey:@"AgentMD.startupMode"];
    self.mode = startupMode && startupMode.integerValue >= 0 && startupMode.integerValue <= 2 ? startupMode.integerValue : 2;
    self.themeMode = [NSUserDefaults.standardUserDefaults integerForKey:@"AgentMD.theme"];
    if (self.themeMode < 0 || self.themeMode > AgentThemeNotionDark) self.themeMode = 0;
    self.directionMode = MAX(0, MIN(2, [NSUserDefaults.standardUserDefaults integerForKey:@"AgentMD.textDirection"]));
    self.codeWrap = [NSUserDefaults.standardUserDefaults boolForKey:@"AgentMD.wrapCode"];
    self.slashRange = NSMakeRange(NSNotFound, 0);
    self.window = [[AgentMDWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1120, 760) styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable) backing:NSBackingStoreBuffered defer:NO];
    self.window.releasedWhenClosed = NO;
    self.window.title = @"Agent MD";
    self.darkMode = NO;
    self.window.minSize = NSMakeSize(760, 520);
    [self.window center];
    [self buildContent];
    self.lastSavedText = self.editor.string;
    [self applyTheme];
    NSString *savedVaultPath = [NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.lastVaultPath"];
    BOOL savedVaultIsDirectory = NO;
    if (self.pendingVaultURL) [self openVaultAtURL:self.pendingVaultURL];
    else if (![NSUserDefaults.standardUserDefaults boolForKey:AgentSkipVaultRestore] && savedVaultPath.length && [NSFileManager.defaultManager fileExistsAtPath:savedVaultPath isDirectory:&savedVaultIsDirectory] && savedVaultIsDirectory) [self openVaultAtURL:[NSURL fileURLWithPath:savedVaultPath isDirectory:YES]];
    self.pendingVaultURL = nil;
    if (!self.vaultURL && self.vaultPaths.count) [self setVaultSidebarVisible:YES];
    [self restoreStartupTabs];
    for (NSURL *url in self.pendingDocumentURLs) [self openURL:url];
    self.pendingDocumentURLs = nil;
    __weak typeof(self) observer=self;
    [NSTimer scheduledTimerWithTimeInterval:4 repeats:YES block:^(NSTimer *timer){ if (NSApp.active) [observer checkVaultUpdates]; }];
    self.workspaceLaunchComplete = YES;
    [self rememberStartupTabs];
    if (![NSUserDefaults.standardUserDefaults boolForKey:@"AgentMD.skipRapidStartup"]) [self launchRapidNotesInBackground:YES];
    [self.window makeKeyAndOrderFront:nil];
    [self applyWorkspaceMode];
    [self.window makeFirstResponder:self.mode == 0 ? self.editor : self.preview];
    [NSApp activateIgnoringOtherApps:YES];
    for (NSString *command in self.pendingAppCommands) [self runAppCommand:command];
    self.pendingAppCommands = nil;
}

- (void)buildContent {
    id savedNavigation = [NSUserDefaults.standardUserDefaults objectForKey:@"AgentMD.modernNavigation"];
    self.modernNavigation = savedNavigation == nil || [savedNavigation boolValue];
    NSView *root = self.window.contentView;
    NSStackView *workspace = [[NSStackView alloc] initWithFrame:NSZeroRect];
    workspace.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    workspace.distribution = NSStackViewDistributionFill;
    workspace.alignment = NSLayoutAttributeHeight;
    workspace.detachesHiddenViews = YES;
    workspace.spacing = 0;
    workspace.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:workspace];
    [NSLayoutConstraint activateConstraints:@[[workspace.leadingAnchor constraintEqualToAnchor:root.leadingAnchor], [workspace.trailingAnchor constraintEqualToAnchor:root.trailingAnchor], [workspace.topAnchor constraintEqualToAnchor:root.topAnchor], [workspace.bottomAnchor constraintEqualToAnchor:root.bottomAnchor]]];
    NSView *vertical = [[NSView alloc] initWithFrame:NSZeroRect];
    vertical.translatesAutoresizingMaskIntoConstraints = NO;
    self.vaultSidebar = [self buildVaultSidebar];
    [self.vaultSidebar.widthAnchor constraintEqualToConstant:240].active = YES;
    [workspace addArrangedSubview:self.vaultSidebar];
    [workspace addArrangedSubview:vertical];
    [NSLayoutConstraint activateConstraints:@[[vertical.topAnchor constraintEqualToAnchor:workspace.topAnchor], [vertical.bottomAnchor constraintEqualToAnchor:workspace.bottomAnchor]]];
    self.vaultSidebar.hidden = YES;

    NSStackView *header = [[NSStackView alloc] initWithFrame:NSZeroRect];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    header.detachesHiddenViews = YES;
    self.headerView = header;
    header.edgeInsets = NSEdgeInsetsMake(12, 20, 12, 20);
    header.spacing = 12;
    self.fileLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 220, 24)];
    self.fileLabel.stringValue = @"Untitled.md";
    self.fileLabel.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
    self.fileLabel.editable = YES;
    self.fileLabel.selectable = YES;
    self.fileLabel.bordered = NO;
    self.fileLabel.bezeled = NO;
    self.fileLabel.drawsBackground = NO;
    self.fileLabel.focusRingType = NSFocusRingTypeExterior;
    self.fileLabel.delegate = self;
    self.fileLabel.placeholderString = @"Document name.md";
    [self.fileLabel setAccessibilityLabel:@"Document filename"];
    [[self.fileLabel.widthAnchor constraintGreaterThanOrEqualToConstant:170] setActive:YES];
    self.statusLabel = [self label:@"Ready · 0 words" size:11 weight:NSFontWeightRegular];
    NSStackView *identity = [[NSStackView alloc] initWithFrame:NSZeroRect];
    identity.orientation = NSUserInterfaceLayoutOrientationVertical;
    identity.alignment = NSLayoutAttributeLeading;
    identity.spacing = 2;
    [identity addArrangedSubview:self.fileLabel];
    [identity addArrangedSubview:self.statusLabel];
    [header addArrangedSubview:identity];
    self.headerSpacer=[[NSView alloc] initWithFrame:NSZeroRect];
    [header addArrangedSubview:self.headerSpacer];
    [header addArrangedSubview:[self button:@"New" action:@selector(newDocument:)]];
    [header addArrangedSubview:[self button:@"Canvas" action:@selector(insertMermaidCanvas:)]];
    [header addArrangedSubview:[self button:@"Open ▾" action:@selector(showOpenMenu:)]];
    self.saveButton = [self button:@"Save" action:@selector(save:)];
    [header addArrangedSubview:self.saveButton];
    [header addArrangedSubview:[self button:@"Save As…" action:@selector(saveAs:)]];
    NSButton *exportButton = [self button:@"Export ▾" action:@selector(showReadExportMenu:)];
    exportButton.toolTip = @"Export the Read view as HTML or PDF";
    exportButton.accessibilityLabel = @"Export Read view";
    [header addArrangedSubview:exportButton];
    self.agentButton=[self button:@"@ ▾" action:@selector(showAgentMenu:)];
    self.agentButton.toolTip=@"Ask Codex or Claude about selected text (⌘⇧J), or review suggested edits";
    self.agentButton.accessibilityLabel=@"Agent requests and pending edits";
    [header addArrangedSubview:self.agentButton];
    AgentModeControl *modes = [AgentModeControl segmentedControlWithLabels:@[@"Edit", @"Read", @"Live Edit"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(changeMode:)];
    modes.selectedSegment = self.mode;
    self.modeSelector = modes;
    self.readAloudControls = [self buildReadAloudControls];
    [header addArrangedSubview:self.readAloudControls];
    [vertical addSubview:header];

    self.tabScroll = [self buildDocumentTabs];
    [vertical addSubview:self.tabScroll];
    self.tabHeight = [self.tabScroll.heightAnchor constraintEqualToConstant:0];
    [NSLayoutConstraint activateConstraints:@[
        self.tabHeight,
        [self.tabScroll.leadingAnchor constraintEqualToAnchor:vertical.leadingAnchor],
        [self.tabScroll.trailingAnchor constraintEqualToAnchor:vertical.trailingAnchor]
    ]];
    NSStackView *tools = [[NSStackView alloc] initWithFrame:NSZeroRect];
    tools.translatesAutoresizingMaskIntoConstraints = NO;
    self.modeToolbar = tools;
    tools.detachesHiddenViews = YES;
    tools.alignment = NSLayoutAttributeCenterY;
    tools.edgeInsets = NSEdgeInsetsMake(7, 20, 7, 20);
    tools.spacing = 7;
    self.vaultToggleButton = [self button:@"Hide Vault" action:@selector(toggleVaultSidebar:)];
    self.vaultToggleButton.toolTip = @"Hide the vault sidebar without closing the folder";
    self.vaultToggleButton.accessibilityLabel = @"Hide Vault";
    self.vaultToggleButton.hidden = YES;
    self.slashHint = [self label:@"Type / for blocks" size:11 weight:NSFontWeightRegular];
    self.slashHint.textColor = NSColor.secondaryLabelColor;
    self.slashHint.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.slashHint setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.toolsView = [NSStackView stackViewWithViews:@[self.vaultToggleButton, self.slashHint]];
    self.toolsView.spacing = 7;
    self.toolsView.alignment = NSLayoutAttributeCenterY;
    [tools addArrangedSubview:self.toolsView];
    modes.controlSize = NSControlSizeSmall;
    modes.accessibilityLabel = @"Editor mode";
    self.navigationSelector = [AgentModeControl segmentedControlWithLabels:@[@"Classic", @"Modern"]
        trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(changeNavigationLayout:)];
    self.navigationSelector.controlSize = NSControlSizeSmall;
    self.navigationSelector.accessibilityLabel = @"Navigation layout";
    self.navigationSelector.toolTip = @"Classic shows portable Markdown. Modern renders extensions and adds page navigation.";
    [self.navigationSelector setToolTip:@"Classic: Portable Markdown with a folder tree." forSegment:0];
    [self.navigationSelector setToolTip:@"Modern: Rich Markdown, diagrams, and page navigation." forSegment:1];
    NSTextField *themeLabel = [self label:@"Theme" size:11 weight:NSFontWeightRegular];
    self.themePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self populateEditorThemes:self.themePopup];
    self.themePopup.target = self;
    self.themePopup.action = @selector(changeTheme:);
    self.themePopup.accessibilityLabel = @"Theme";
    self.themePopup.controlSize = NSControlSizeSmall;
    NSStackView *themePicker = [NSStackView stackViewWithViews:@[themeLabel, self.themePopup]];
    themePicker.alignment = NSLayoutAttributeCenterY;
    themePicker.spacing = 4;
    NSTextField *directionLabel = [self label:@"Text" size:11 weight:NSFontWeightRegular];
    self.directionPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.directionPopup addItemsWithTitles:@[@"Auto", @"RTL", @"LTR"]];
    self.directionPopup.target = self;
    self.directionPopup.action = @selector(changeDirection:);
    self.directionPopup.accessibilityLabel = @"Document language and direction";
    self.directionPopup.controlSize = NSControlSizeSmall;
    NSStackView *directionPicker = [NSStackView stackViewWithViews:@[directionLabel, self.directionPopup]];
    directionPicker.alignment = NSLayoutAttributeCenterY;
    directionPicker.spacing = 4;
    self.wrapCodeButton = [NSButton checkboxWithTitle:@"Wrap code" target:self action:@selector(toggleWrap:)];
    self.wrapCodeButton.controlSize = NSControlSizeSmall;
    self.wrapCodeButton.state = self.codeWrap;
    self.modeToolbarControls = @[modes, self.navigationSelector, themePicker, directionPicker, self.wrapCodeButton];
    for (NSView *control in @[self.navigationSelector, themePicker, directionPicker, self.wrapCodeButton]) {
        [tools addArrangedSubview:control];
    }
    [tools addArrangedSubview:[NSView new]];
    [tools addArrangedSubview:modes];
    [vertical addSubview:tools];
    self.normalHeaderHeight=MAX(58,ceil(header.fittingSize.height));
    self.normalToolsHeight = MAX(36, ceil(tools.fittingSize.height));
    self.toolsHeight = [tools.heightAnchor constraintEqualToConstant:self.normalToolsHeight];
    self.headerHeightConstraint=[header.heightAnchor constraintEqualToConstant:self.normalHeaderHeight];
    [NSLayoutConstraint activateConstraints:@[
        [header.leadingAnchor constraintEqualToAnchor:vertical.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:vertical.trailingAnchor],
        [header.topAnchor constraintEqualToAnchor:vertical.topAnchor],
        self.headerHeightConstraint,
        [tools.leadingAnchor constraintEqualToAnchor:vertical.leadingAnchor],
        [tools.trailingAnchor constraintEqualToAnchor:vertical.trailingAnchor],
        [tools.topAnchor constraintEqualToAnchor:header.bottomAnchor],
        [self.tabScroll.topAnchor constraintEqualToAnchor:tools.bottomAnchor],
        self.toolsHeight
    ]];

    self.pagePathBar = [NSView new];
    self.pagePathBar.translatesAutoresizingMaskIntoConstraints = NO;
    self.pagePath = [self buildPagePath];
    [vertical addSubview:self.pagePathBar];
    [self.pagePathBar addSubview:self.pagePath];
    self.pagePathHeight = [self.pagePathBar.heightAnchor constraintEqualToConstant:0];
    [NSLayoutConstraint activateConstraints:@[
        [self.pagePathBar.topAnchor constraintEqualToAnchor:self.tabScroll.bottomAnchor],
        [self.pagePathBar.leadingAnchor constraintEqualToAnchor:vertical.leadingAnchor],
        [self.pagePathBar.trailingAnchor constraintEqualToAnchor:vertical.trailingAnchor],
        [self.pagePath.topAnchor constraintEqualToAnchor:self.pagePathBar.topAnchor],
        [self.pagePath.bottomAnchor constraintEqualToAnchor:self.pagePathBar.bottomAnchor],
        [self.pagePath.leadingAnchor constraintEqualToAnchor:self.pagePathBar.leadingAnchor constant:18],
        [self.pagePath.trailingAnchor constraintEqualToAnchor:self.pagePathBar.trailingAnchor constant:-18],
        self.pagePathHeight
    ]];

    NSScrollView *editorScroll = [NSTextView scrollableTextView];
    self.editor = (NSTextView *)editorScroll.documentView;
    self.editor.richText = NO;
    self.editor.importsGraphics = NO;
    self.editor.font = [NSFont fontWithName:@"Cascadia Code" size:14] ?: [NSFont monospacedSystemFontOfSize:14 weight:NSFontWeightRegular];
    self.editor.allowsUndo = YES;
    self.editor.textColor = NSColor.labelColor;
    self.editor.backgroundColor = NSColor.textBackgroundColor;
    self.editor.drawsBackground = YES;
    self.editor.automaticQuoteSubstitutionEnabled = NO;
    self.editor.automaticDashSubstitutionEnabled = NO;
    self.editor.textContainerInset = NSMakeSize(26, 26);
    self.editor.string = @"# Untitled\n\nStart writing in Markdown.\n";
    self.editor.delegate = self;
    editorScroll.hasVerticalScroller = YES;
    editorScroll.autohidesScrollers = YES;
    editorScroll.drawsBackground = NO;
    editorScroll.frame = NSMakeRect(0, 0, 560, 620);
    WKWebViewConfiguration *previewConfiguration = [[WKWebViewConfiguration alloc] init];
    [previewConfiguration setURLSchemeHandler:self forURLScheme:@"agentmd-file"];
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"resourceAction"];
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"openLink"];
    self.window.delegate = self;
    self.window.collectionBehavior |= NSWindowCollectionBehaviorFullScreenPrimary;
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"canvasFullscreen"];
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"exportCanvas"];
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"copyCode"];
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"previewEdited"];
    [previewConfiguration.userContentController addScriptMessageHandlerWithReply:self contentWorld:WKContentWorld.pageWorld name:@"renderMarkdownPaste"];
    [previewConfiguration.userContentController addScriptMessageHandlerWithReply:self contentWorld:WKContentWorld.pageWorld name:@"sampleHexColor"];
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"openLinkedJSON"];
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"mermaidEdited"];
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"agentUI"];
    [previewConfiguration.userContentController addScriptMessageHandler:self name:@"previewSelection"];
    NSString *stateScript = [NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"preview-state" withExtension:@"js"] encoding:NSUTF8StringEncoding error:nil];
    if (stateScript) [previewConfiguration.userContentController addUserScript:[[WKUserScript alloc] initWithSource:stateScript injectionTime:WKUserScriptInjectionTimeAtDocumentEnd forMainFrameOnly:YES]];
    self.preview = [[AgentMDPreviewWebView alloc] initWithFrame:NSZeroRect configuration:previewConfiguration];
    self.preview.navigationDelegate = self;
    self.preview.frame = NSMakeRect(560, 0, 560, 620);
    [self.editor setAccessibilityLabel:@"Markdown editor"];
    [self.editor setAccessibilityRole:NSAccessibilityTextAreaRole];
    self.splitView = [[NSSplitView alloc] initWithFrame:NSMakeRect(0, 0, 1120, 620)];
    self.splitView.vertical = YES;
    self.splitView.autoresizesSubviews = YES;
    self.splitView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    self.splitView.dividerStyle = NSSplitViewDividerStyleThin;
    [self.splitView addArrangedSubview:editorScroll];
    [self.splitView addArrangedSubview:self.preview];
    self.documentView = [[NSView alloc] initWithFrame:self.splitView.frame];
    self.documentView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.documentView addSubview:self.splitView];
    [vertical addSubview:self.documentView];
    self.documentTopConstraint=[self.documentView.topAnchor constraintEqualToAnchor:self.pagePathBar.bottomAnchor];
    [NSLayoutConstraint activateConstraints:@[
        [self.documentView.widthAnchor constraintEqualToAnchor:vertical.widthAnchor],
        [self.documentView.leadingAnchor constraintEqualToAnchor:vertical.leadingAnchor],
        self.documentTopConstraint,
        [self.documentView.bottomAnchor constraintEqualToAnchor:vertical.bottomAnchor]
    ]];
    [self refreshDocumentTabs];
    [self refreshNavigationLayout];
    if (self.modernNavigation) self.vaultSidebarRequestedVisible = YES;
    [self updatePreview];
}

- (NSView *)buildVaultSidebar {
    NSView *sidebar = [[NSView alloc] initWithFrame:NSZeroRect];
    sidebar.translatesAutoresizingMaskIntoConstraints = NO;
    sidebar.wantsLayer = YES;
    NSStackView *stack = [[NSStackView alloc] initWithFrame:NSZeroRect];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.spacing = 0;
    stack.detachesHiddenViews = YES;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [sidebar addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:sidebar.leadingAnchor], [stack.trailingAnchor constraintEqualToAnchor:sidebar.trailingAnchor], [stack.topAnchor constraintEqualToAnchor:sidebar.topAnchor], [stack.bottomAnchor constraintEqualToAnchor:sidebar.bottomAnchor]]];

    self.vaultPaths = [[NSUserDefaults.standardUserDefaults stringArrayForKey:@"AgentMD.vaultPaths"] mutableCopy] ?: [NSMutableArray array];
    NSString *previousVault = [NSUserDefaults.standardUserDefaults stringForKey:@"AgentMD.lastVaultPath"];
    if (previousVault.length && ![self.vaultPaths containsObject:previousVault]) [self.vaultPaths addObject:previousVault];
    NSStackView *vaultHeading = [NSStackView stackViewWithViews:@[[self label:@"Vaults" size:12 weight:NSFontWeightSemibold], [self button:@"Add…" action:@selector(openFolderPanel:)]]];
    vaultHeading.edgeInsets = NSEdgeInsetsMake(12, 12, 6, 12);
    [stack addArrangedSubview:vaultHeading];
    self.vaultList = [[NSStackView alloc] initWithFrame:NSZeroRect];
    self.vaultList.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.vaultList.alignment = NSLayoutAttributeLeading;
    self.vaultList.edgeInsets = NSEdgeInsetsMake(0, 12, 6, 12);
    self.vaultList.spacing = 4;
    [stack addArrangedSubview:self.vaultList];
    [self rebuildVaultList];
    NSStackView *titleBar = [[NSStackView alloc] initWithFrame:NSZeroRect];
    titleBar.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    titleBar.edgeInsets = NSEdgeInsetsMake(17, 15, 12, 12);
    titleBar.spacing = 7;
    self.vaultLabel = [self label:@"Vault" size:13 weight:NSFontWeightSemibold];
    self.vaultLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self.vaultLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [titleBar addArrangedSubview:self.vaultLabel];
    NSButton *add = [self button:@"+" action:@selector(showVaultCreateMenu:)];
    add.toolTip = @"Create a document or folder";
    add.accessibilityLabel = @"Create item in vault";
    [titleBar addArrangedSubview:add];
    [stack addArrangedSubview:titleBar];
    [self addModernNavigationToSidebar:stack];

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.drawsBackground = NO;
    NSOutlineView *outline = [[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, 240, 500)];
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"VaultName"];
    [outline addTableColumn:column];
    outline.outlineTableColumn = column;
    outline.headerView = nil;
    outline.rowHeight = 29;
    outline.indentationPerLevel = 14;
    outline.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;
    outline.dataSource = self;
    outline.delegate = self;
    outline.accessibilityLabel = @"Vault files";
    outline.allowsMultipleSelection = YES;
    NSMenu *sidebarMenu = [[NSMenu alloc] initWithTitle:@"Sidebar Items"];
    NSMenuItem *hide = [sidebarMenu addItemWithTitle:@"Hide from Sidebar" action:@selector(hideClickedSidebarItems:) keyEquivalent:@""];
    NSMenuItem *restore = [sidebarMenu addItemWithTitle:@"Show Hidden Items" action:@selector(showHiddenSidebarItems:) keyEquivalent:@""];
    hide.target = self; restore.target = self;
    [sidebarMenu addItem:[NSMenuItem separatorItem]];
    [sidebarMenu addItemWithTitle:@"Page Icon…" action:@selector(choosePageIcon:) keyEquivalent:@""].target = self;
    [sidebarMenu addItemWithTitle:@"Open in Finder" action:@selector(openVaultFileInFinder:) keyEquivalent:@""].target = self;
    [sidebarMenu addItemWithTitle:@"Copy File Path" action:@selector(copyVaultFilePath:) keyEquivalent:@""].target = self;
    [sidebarMenu addItemWithTitle:@"Copy File" action:@selector(copyVaultFile:) keyEquivalent:@""].target = self;
    [sidebarMenu addItemWithTitle:@"Rename…" action:@selector(renameVaultFile:) keyEquivalent:@""].target = self;
    [sidebarMenu addItemWithTitle:@"Duplicate" action:@selector(duplicateVaultFile:) keyEquivalent:@""].target = self;
    [sidebarMenu addItemWithTitle:@"Move to Trash…" action:@selector(trashVaultFile:) keyEquivalent:@""].target = self;
    [sidebarMenu addItemWithTitle:@"Add to Favorites" action:@selector(togglePageFavorite:) keyEquivalent:@""].target = self;
    outline.menu = sidebarMenu;
    scroll.documentView = outline;
    outline.target = self;
    outline.doubleAction = @selector(renameVaultRow:);
    self.vaultOutline = outline;
    [outline registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    [outline setDraggingSourceOperationMask:NSDragOperationMove | NSDragOperationCopy forLocal:YES];
    [stack addArrangedSubview:scroll];

    NSStackView *footer = [[NSStackView alloc] initWithFrame:NSZeroRect];
    footer.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    footer.edgeInsets = NSEdgeInsetsMake(9, 11, 11, 11);
    footer.spacing = 7;
    [footer addArrangedSubview:[self button:@"Refresh" action:@selector(refreshVault:)]];
    [footer addArrangedSubview:[self button:@"Items ▾" action:@selector(showSidebarItemsMenu:)]];
    [footer addArrangedSubview:[[NSView alloc] initWithFrame:NSZeroRect]];
    [footer addArrangedSubview:[self button:@"Close" action:@selector(closeVault:)]];
    [stack addArrangedSubview:footer];
    self.classicNavigationViews = @[vaultHeading, self.vaultList, titleBar, footer];
    return sidebar;
}

- (BOOL)isURLInVault:(NSURL *)url {
    if (!self.vaultURL || !url) return NO;
    NSString *root = self.vaultURL.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    NSString *path = [NSFileManager.defaultManager fileExistsAtPath:url.path]
        ? url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath
        : [url.URLByDeletingLastPathComponent.path.stringByStandardizingPath.stringByResolvingSymlinksInPath stringByAppendingPathComponent:url.lastPathComponent];
    return [path hasPrefix:[root isEqualToString:@"/"] ? @"/" : [root stringByAppendingString:@"/"]];
}

- (NSArray<AgentVaultItem *> *)itemsInDirectory:(NSURL *)directory {
    return [self itemsInDirectory:directory includeHiddenSidebarItems:NO];
}

- (NSArray<AgentVaultItem *> *)itemsInDirectory:(NSURL *)directory includeHiddenSidebarItems:(BOOL)includeHidden {
    NSArray<NSURL *> *urls = [NSFileManager.defaultManager contentsOfDirectoryAtURL:directory includingPropertiesForKeys:@[NSURLIsDirectoryKey, NSURLIsSymbolicLinkKey, NSURLIsPackageKey] options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    NSMutableArray<AgentVaultItem *> *items = [NSMutableArray array];
    NSString *vaultKey = self.vaultURL.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    NSDictionary *hiddenByVault = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"AgentMD.hiddenSidebarItems"];
    NSArray *hidden = vaultKey && !includeHidden ? hiddenByVault[vaultKey] : nil;
    for (NSURL *url in urls) {
        if ([hidden containsObject:url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath]) continue;
        NSNumber *isDirectory = nil, *isLink = nil, *isPackage = nil;
        [url getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil];
        [url getResourceValue:&isLink forKey:NSURLIsSymbolicLinkKey error:nil];
        [url getResourceValue:&isPackage forKey:NSURLIsPackageKey error:nil];
        if (isLink.boolValue || isPackage.boolValue) continue;
        if (self.notionExport && isDirectory.boolValue && ![self.exportPageFolders containsObject:url.path.stringByResolvingSymlinksInPath]) continue;
        if (!isDirectory.boolValue && ![@[@"md", @"markdown", @"mmd", @"feature", @"json"] containsObject:url.pathExtension.lowercaseString]) continue;
        AgentVaultItem *item = [AgentVaultItem new];
        item.url = url;
        item.directory = isDirectory.boolValue;
        [items addObject:item];
    }
    NSMutableSet *grouped = [NSMutableSet set];
    NSMutableDictionary<NSString *, NSURL *> *directories = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSNumber *> *pageCounts = [NSMutableDictionary dictionary];
    for (AgentVaultItem *item in items) {
        if (item.directory) directories[item.url.lastPathComponent] = item.url;
        else if (self.modernNavigation && [@[@"md",@"markdown"] containsObject:item.url.pathExtension.lowercaseString]) {
            NSString *title = [self pageFolderStem:item.url.lastPathComponent.stringByDeletingPathExtension];
            pageCounts[title] = @([pageCounts[title] integerValue] + 1);
        }
    }
    for (AgentVaultItem *item in items) {
        if (item.directory || ![@[@"md",@"markdown"] containsObject:item.url.pathExtension.lowercaseString]) continue;
        NSString *stem = item.url.lastPathComponent.stringByDeletingPathExtension;
        NSString *title = [self pageFolderStem:stem];
        NSURL *children = self.notionExport ? directories[stem] : nil;
        if (!children && self.modernNavigation && ![title isEqualToString:stem] && [pageCounts[title] integerValue] == 1) children = directories[title];
        if (!children && !self.notionExport) children = directories[[self subpageDirectoryForURL:item.url].lastPathComponent];
        if (!children && self.notionExport) children = directories[[stem stringByAppendingString:@".subpages"]];
        if (children && ![grouped containsObject:children.path]) {
            item.childrenURL = children;
            [grouped addObject:children.path];
        }
    }
    [items filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(AgentVaultItem *item, NSDictionary *bindings) { return !item.directory || ![grouped containsObject:item.url.path]; }]];
    NSArray *order = [NSUserDefaults.standardUserDefaults stringArrayForKey:[@"AgentMD.order." stringByAppendingString:directory.path.stringByResolvingSymlinksInPath]] ?: @[];
    NSMutableDictionary<NSString *, NSNumber *> *rank = [NSMutableDictionary dictionaryWithCapacity:order.count];
    for (NSUInteger i = 0; i < order.count; i++) rank[order[i]] = @(i);
    return [items sortedArrayUsingComparator:^NSComparisonResult(AgentVaultItem *left, AgentVaultItem *right) {
        NSUInteger a = [rank[left.url.path] ?: @(NSNotFound) unsignedIntegerValue];
        NSUInteger b = [rank[right.url.path] ?: @(NSNotFound) unsignedIntegerValue];
        if (a != b) return a < b ? NSOrderedAscending : NSOrderedDescending;
        if (left.directory != right.directory) return left.directory ? NSOrderedAscending : NSOrderedDescending;
        return [left.url.lastPathComponent localizedStandardCompare:right.url.lastPathComponent];
    }];
}

- (NSArray<AgentVaultItem *> *)childrenForVaultItem:(AgentVaultItem *)item {
    if (!item.children) item.children = (item.directory || item.childrenURL) ? [self itemsInDirectory:item.childrenURL ?: item.url] : @[];
    return item.children;
}

- (void)restoreExpandedItems:(NSArray<AgentVaultItem *> *)items paths:(NSSet<NSString *> *)paths {
    for (AgentVaultItem *item in items) {
        if (!(item.directory || item.childrenURL) || ![paths containsObject:item.url.path]) continue;
        [self.vaultOutline expandItem:item];
        [self restoreExpandedItems:[self childrenForVaultItem:item] paths:paths];
    }
}

- (id<NSPasteboardWriting>)outlineView:(NSOutlineView *)outline pasteboardWriterForItem:(AgentVaultItem *)item { return item.url; }
- (AgentVaultItem *)draggedSibling:(id<NSDraggingInfo>)info siblings:(NSArray<AgentVaultItem *> *)siblings {
    NSString *value = [info.draggingPasteboard stringForType:NSPasteboardTypeFileURL];
    NSURL *url = value ? [NSURL URLWithString:value] : nil;
    if (!url.isFileURL) return nil;
    NSString *path = url.path.stringByResolvingSymlinksInPath;
    for (AgentVaultItem *item in siblings) {
        if ([item.url.path.stringByResolvingSymlinksInPath isEqual:path]) return item;
    }
    return nil;
}
- (NSDragOperation)outlineView:(NSOutlineView *)outline validateDrop:(id<NSDraggingInfo>)info proposedItem:(AgentVaultItem *)parent proposedChildIndex:(NSInteger)index {
    if (info.draggingSource != outline || index < 0) return NSDragOperationNone;
    NSArray *siblings = parent ? [self childrenForVaultItem:parent] : self.vaultItems;
    return [self draggedSibling:info siblings:siblings] ? NSDragOperationMove : NSDragOperationNone;
}
- (BOOL)outlineView:(NSOutlineView *)outline acceptDrop:(id<NSDraggingInfo>)info item:(AgentVaultItem *)parent childIndex:(NSInteger)index {
    if (info.draggingSource != outline || index < 0) return NO;
    NSArray *siblings = parent ? [self childrenForVaultItem:parent] : self.vaultItems;
    NSURL *url = [self draggedSibling:info siblings:siblings].url;
    if (!url) return NO;
    NSMutableArray *paths = [[siblings valueForKeyPath:@"url.path"] mutableCopy];
    NSUInteger old = [paths indexOfObject:url.path];
    [paths removeObjectAtIndex:old];
    [paths insertObject:url.path atIndex:MIN(paths.count,index - (old < index))];
    [NSUserDefaults.standardUserDefaults setObject:paths forKey:[@"AgentMD.order." stringByAppendingString:url.URLByDeletingLastPathComponent.path.stringByResolvingSymlinksInPath]];
    [self reloadVault];
    return YES;
}
- (void)reloadVault {
    if (!self.vaultURL) return;
    NSMutableSet<NSString *> *expandedPaths = [NSMutableSet set];
    for (NSInteger row = 0; row < self.vaultOutline.numberOfRows; row++) {
        AgentVaultItem *item = [self.vaultOutline itemAtRow:row];
        if ((item.directory || item.childrenURL) && [self.vaultOutline isItemExpanded:item]) [expandedPaths addObject:item.url.path];
    }
    [self updateModernExportRoot];
    self.vaultItems = [self itemsInDirectory:self.navigationRoot ?: self.vaultURL];
    self.selectingVaultItem = YES;
    [self.vaultOutline reloadData];
    [self restoreExpandedItems:self.vaultItems paths:expandedPaths];
    self.selectingVaultItem = NO;
    [self selectVaultFileAtURL:self.fileURL];
    self.pagePathState = nil;
    [self refreshPagePath];
}

- (BOOL)selectVaultFileAtURL:(NSURL *)url {
    BOOL wasSelecting = self.selectingVaultItem;
    self.selectingVaultItem = YES;
    NSArray<AgentVaultItem *> *trail = [self vaultTrailForURL:url includeHiddenSidebarItems:NO];
    NSString *targetPath = url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    AgentVaultItem *leaf = trail.lastObject;
    for (AgentVaultItem *ancestor in trail) {
        if (ancestor != leaf) [self.vaultOutline expandItem:ancestor];
    }
    BOOL matched = [leaf.url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath isEqualToString:targetPath];
    NSInteger row = matched ? [self.vaultOutline rowForItem:leaf] : -1;
    if (row >= 0) {
        [self.vaultOutline selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
        [self.vaultOutline scrollRowToVisible:row];
    }
    else [self.vaultOutline deselectAll:nil];
    self.selectingVaultItem = wasSelecting;
    return row >= 0;
}

- (NSURL *)vaultForDocumentURL:(NSURL *)url {
    if (!url.isFileURL) return nil;
    NSString *path = url.URLByResolvingSymlinksInPath.URLByStandardizingPath.path;
    NSString *best = nil;
    for (NSString *savedPath in self.vaultPaths) {
        NSString *root = savedPath.stringByStandardizingPath.stringByResolvingSymlinksInPath;
        NSString *prefix = [root hasSuffix:@"/"] ? root : [root stringByAppendingString:@"/"];
        if ([path hasPrefix:prefix] && root.length > best.length) {
            BOOL directory = NO;
            if ([NSFileManager.defaultManager fileExistsAtPath:root isDirectory:&directory] && directory) best = root;
        }
    }
    return best ? [NSURL fileURLWithPath:best isDirectory:YES] : url.URLByDeletingLastPathComponent;
}

- (void)followDocumentVault {
    if (!self.fileURL.isFileURL || [self isURLInVault:self.fileURL]) return;
    NSURL *vault = [self vaultForDocumentURL:self.fileURL];
    if (vault) [self openVaultAtURL:vault];
}

- (void)revealOpenVaultFile {
    if (![self selectVaultFileAtURL:self.fileURL] && [self isURLInVault:self.fileURL]) [self reloadVault];
}

- (void)showOpenMenu:(NSButton *)button {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Open"];
    NSMenuItem *file = [menu addItemWithTitle:@"Open File…" action:@selector(openPanel:) keyEquivalent:@""];
    NSMenuItem *folder = [menu addItemWithTitle:@"Open Folder as Vault…" action:@selector(openFolderPanel:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Open Synced Vault…" action:@selector(chooseCloudVault:) keyEquivalent:@""].target=self;
    file.target = self; folder.target = self;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(button.bounds)) inView:button];
}

- (void)openFolderPanel:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.message = self.modernNavigation ? @"Choose a folder for your workspace pages" : @"Choose a folder to use as a local vault";
    if ([panel runModal] == NSModalResponseOK) [self openVaultAtURL:panel.URL];
}

- (void)openVaultAtURL:(NSURL *)url {
    if (!self.editor) { self.pendingVaultURL = url; return; }
    NSURL *resolved = url.URLByResolvingSymlinksInPath.URLByStandardizingPath;
    BOOL directory = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:resolved.path isDirectory:&directory] || !directory) { [self showError:@"This folder is not available."]; return; }
    NSError *error = nil;
    [NSFileManager.defaultManager contentsOfDirectoryAtURL:resolved includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:&error];
    if (error) { [self showError:error.localizedDescription]; return; }
    self.vaultURL = resolved;
    [self refreshAgentBadge];
    if (![self.vaultPaths containsObject:resolved.path]) [self.vaultPaths addObject:resolved.path];
    [NSUserDefaults.standardUserDefaults setObject:self.vaultPaths forKey:@"AgentMD.vaultPaths"];
    [self rebuildVaultList];
    self.vaultLabel.stringValue = resolved.lastPathComponent.length ? resolved.lastPathComponent : resolved.path;
    self.vaultLabel.toolTip = resolved.path;
    [NSUserDefaults.standardUserDefaults setObject:resolved.path forKey:@"AgentMD.lastVaultPath"];
    [self reloadVault];
    [self setVaultSidebarVisible:YES];
}

- (void)setVaultSidebarVisible:(BOOL)visible {
    visible = visible && [self canShowSidebar];
    self.vaultSidebarRequestedVisible=visible;
    self.vaultSidebar.hidden = self.mode==1 || !visible;
    [self updateSidebarToggle];
    BOOL shown=visible && self.mode!=1;
    self.window.minSize = NSMakeSize(shown ? 1020 : 760, 520);
    if (shown && NSWidth(self.window.frame) < 1020) {
        NSRect frame = self.window.frame;
        frame.origin.x -= (1020 - NSWidth(frame)) / 2;
        frame.size.width = 1020;
        [self.window setFrame:frame display:YES animate:YES];
    }
    [self.window.contentView layoutSubtreeIfNeeded];
    [self applyWorkspaceMode];
}

- (void)toggleVaultSidebar:(id)sender {
    if (![self canShowSidebar]) return;
    [self setVaultSidebarVisible:!self.vaultSidebarRequestedVisible];
}

- (void)closeVault:(id)sender {
    self.vaultURL = nil;
    self.navigationRoot = nil;
    self.notionExport = NO;
    self.vaultItems = nil;
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"AgentMD.lastVaultPath"];
    [self.vaultOutline reloadData];
    self.vaultLabel.stringValue = @"Select a vault";
    [self rebuildVaultList];
    [self setVaultSidebarVisible:self.modernNavigation || self.vaultPaths.count > 0];
    [self refreshPagePath];
}

- (void)rebuildVaultList {
    for (NSView *view in self.vaultList.arrangedSubviews.copy) { [self.vaultList removeArrangedSubview:view]; [view removeFromSuperview]; }
    for (NSUInteger index = 0; index < self.vaultPaths.count; index++) {
        NSString *path = self.vaultPaths[index];
        NSButton *choose = [self button:[NSString stringWithFormat:@"%@%@", [self.vaultURL.path isEqualToString:path] ? @"✓ " : @"", path.lastPathComponent] action:@selector(selectSavedVault:)];
        choose.tag = (NSInteger)index;
        choose.toolTip = path;
        choose.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [choose.widthAnchor constraintEqualToConstant:166].active = YES;
        NSButton *remove = [self button:@"−" action:@selector(removeSavedVault:)];
        remove.tag = (NSInteger)index;
        remove.accessibilityLabel = [@"Remove vault " stringByAppendingString:path.lastPathComponent];
        remove.toolTip = @"Remove from this list. Keep all files.";
        [self.vaultList addArrangedSubview:[NSStackView stackViewWithViews:@[choose, remove]]];
    }
    [self refreshWorkspacePicker];
}
- (void)selectSavedVault:(id)sender {
    NSInteger index = [sender tag];
    if (index >= 0 && (NSUInteger)index < self.vaultPaths.count) [self openVaultAtURL:[NSURL fileURLWithPath:self.vaultPaths[(NSUInteger)index] isDirectory:YES]];
}
- (void)removeSavedVault:(id)sender {
    NSInteger index = [sender tag];
    if (index < 0 || (NSUInteger)index >= self.vaultPaths.count) return;
    NSString *path = self.vaultPaths[(NSUInteger)index];
    [self.vaultPaths removeObjectAtIndex:(NSUInteger)index];
    [NSUserDefaults.standardUserDefaults setObject:self.vaultPaths forKey:@"AgentMD.vaultPaths"];
    if ([self.vaultURL.path isEqualToString:path]) {
        [self closeVault:nil];
        if (self.vaultPaths.count) [self openVaultAtURL:[NSURL fileURLWithPath:self.vaultPaths.firstObject isDirectory:YES]];
    } else [self rebuildVaultList];
}

- (void)refreshVault:(id)sender { [self reloadVault]; }

- (void)showSidebarItemsMenu:(NSButton *)sender {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Sidebar Items"];
    NSMenuItem *hide = [menu addItemWithTitle:@"Hide Selected Items" action:@selector(hideSelectedSidebarItems:) keyEquivalent:@""];
    NSMenuItem *show = [menu addItemWithTitle:@"Show Hidden Items" action:@selector(showHiddenSidebarItems:) keyEquivalent:@""];
    hide.target = self; show.target = self;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(sender.bounds)) inView:sender];
}
- (void)hideClickedSidebarItems:(id)sender {
    if (self.pageMenuItem) {
        NSInteger row = [self.vaultOutline rowForItem:self.pageMenuItem];
        if (row >= 0) [self hideSidebarItemsAtIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row]];
        return;
    }
    NSInteger row = self.vaultOutline.clickedRow;
    NSIndexSet *indexes = row >= 0 && ![self.vaultOutline.selectedRowIndexes containsIndex:(NSUInteger)row] ? [NSIndexSet indexSetWithIndex:(NSUInteger)row] : self.vaultOutline.selectedRowIndexes;
    [self hideSidebarItemsAtIndexes:indexes];
}
- (void)hideSelectedSidebarItems:(id)sender { [self hideSidebarItemsAtIndexes:self.vaultOutline.selectedRowIndexes]; }
- (void)hideSidebarItemsAtIndexes:(NSIndexSet *)indexes {
    if (!self.vaultURL || !indexes.count) return;
    NSString *key = self.vaultURL.path.stringByStandardizingPath.stringByResolvingSymlinksInPath;
    NSMutableDictionary *preferences = [[NSUserDefaults.standardUserDefaults dictionaryForKey:@"AgentMD.hiddenSidebarItems"] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableSet *hidden = [NSMutableSet setWithArray:preferences[key] ?: @[]];
    [indexes enumerateIndexesUsingBlock:^(NSUInteger row, BOOL *stop) {
        AgentVaultItem *item = [self.vaultOutline itemAtRow:(NSInteger)row];
        if (item) [hidden addObject:item.url.path.stringByStandardizingPath.stringByResolvingSymlinksInPath];
    }];
    preferences[key] = hidden.allObjects;
    [NSUserDefaults.standardUserDefaults setObject:preferences forKey:@"AgentMD.hiddenSidebarItems"];
    [self reloadVault];
}
- (void)showHiddenSidebarItems:(id)sender {
    if (!self.vaultURL) return;
    NSMutableDictionary *preferences = [[NSUserDefaults.standardUserDefaults dictionaryForKey:@"AgentMD.hiddenSidebarItems"] mutableCopy] ?: [NSMutableDictionary dictionary];
    [preferences removeObjectForKey:self.vaultURL.path.stringByStandardizingPath.stringByResolvingSymlinksInPath];
    [NSUserDefaults.standardUserDefaults setObject:preferences forKey:@"AgentMD.hiddenSidebarItems"];
    [self reloadVault];
}

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(id)item {
    return item ? [self childrenForVaultItem:item].count : self.vaultItems.count;
}
- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(id)item {
    NSArray *items = item ? [self childrenForVaultItem:item] : self.vaultItems;
    return index >= 0 && index < items.count ? items[(NSUInteger)index] : nil;
}
- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item { return ((AgentVaultItem *)item).directory || ((AgentVaultItem *)item).childrenURL != nil; }
- (NSTableRowView *)outlineView:(NSOutlineView *)outlineView rowViewForItem:(id)item {
    AgentPageRow *row = [outlineView makeViewWithIdentifier:@"AgentPageRow" owner:self];
    if (!row) {
        row = [AgentPageRow new];
        row.identifier = @"AgentPageRow";
    }
    row.pageSelectionColor = self.pageSelectionColor;
    return row;
}
- (NSView *)outlineView:(NSOutlineView *)outlineView viewForTableColumn:(NSTableColumn *)tableColumn item:(id)item {
    AgentVaultCell *cell = [outlineView makeViewWithIdentifier:@"VaultCell" owner:self];
    if (!cell) {
        cell = [[AgentVaultCell alloc] initWithFrame:NSMakeRect(0, 0, 200, 29)];
        cell.identifier = @"VaultCell";
        NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(5, 6.5, 16, 16)];
        icon.imageScaling = NSImageScaleProportionallyDown;
        [cell addSubview:icon];
        cell.imageView = icon;
        cell.pageIconLabel = [self label:@"" size:13 weight:NSFontWeightRegular];
        cell.pageIconLabel.frame = NSMakeRect(2, 6, 22, 17);
        cell.pageIconLabel.alignment = NSTextAlignmentCenter;
        [cell addSubview:cell.pageIconLabel];
        NSButton *iconButton = [self button:@"" action:@selector(choosePageIconFromRow:)];
        iconButton.frame = NSMakeRect(2,2,25,25);
        iconButton.bordered = NO;
        iconButton.toolTip = @"Change page icon";
        iconButton.accessibilityLabel = @"Change page icon";
        [cell addSubview:iconButton];
        NSTextField *name = [NSTextField labelWithString:@""];
        name.frame = NSMakeRect(28, 6, 134, 17);
        name.autoresizingMask = NSViewWidthSizable;
        name.lineBreakMode = NSLineBreakByTruncatingMiddle;
        name.font = [NSFont systemFontOfSize:12];
        [cell addSubview:name];
        cell.textField = name;
        NSButton *hide = [self button:@"−" action:@selector(hideFileRow:)];
        hide.bordered = YES;
        hide.font = [NSFont systemFontOfSize:18];
        hide.hidden = YES;
        cell.hideButton = hide;
        hide.frame = NSMakeRect(166, 3, 28, 24);
        hide.autoresizingMask = NSViewMinXMargin;
        hide.toolTip = @"Hide from Sidebar. Keep the file on disk.";
        [cell addSubview:hide];
        cell.moreButton = [self button:@"⋯" action:@selector(showPageRowMenu:)];
        cell.moreButton.autoresizingMask = NSViewMinXMargin;
        cell.moreButton.accessibilityLabel = @"Page actions";
        cell.moreButton.hidden = YES;
        [cell addSubview:cell.moreButton];
    }
    AgentVaultItem *node = item;
    cell.textField.stringValue = self.modernNavigation ? [self pageTitleForURL:node.url directory:node.directory] : node.url.lastPathComponent;
    cell.textField.textColor = self.modernNavigation ? self.pageInk : NSColor.labelColor;
    cell.showsPageActions = self.modernNavigation && !node.directory;
    cell.moreButton.hidden = YES;
    CGFloat right = NSWidth(cell.bounds);
    cell.moreButton.frame = NSMakeRect(right - 28,3,24,24);
    cell.hideButton.frame = NSMakeRect(right - (cell.showsPageActions ? 54 : 30),3,26,24);
    cell.textField.frame = NSMakeRect(28,6,MAX(10,right - (cell.showsPageActions ? 83 : 61)),17);
    cell.hideButton.hidden = YES;
    cell.hideButton.contentTintColor = cell.textField.textColor;
    cell.hideButton.accessibilityLabel = [@"Hide from Sidebar: " stringByAppendingString:node.url.lastPathComponent];
    cell.toolTip = node.url.path;
    NSString *symbol = node.directory ? @"folder" : ([node.url.pathExtension.lowercaseString isEqualToString:@"feature"] ? @"curlybraces" : @"doc.text");
    cell.imageView.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
    cell.imageView.contentTintColor = self.modernNavigation ? self.pageInk : nil;
    NSString *pageIcon = !node.directory ? [self pageIconForURL:node.url] : nil;
    NSImage *phosphor = [self phosphorImageForIcon:pageIcon size:16];
    cell.pageIconLabel.stringValue = phosphor ? @"" : (pageIcon ?: @"");
    cell.pageIconLabel.hidden = !pageIcon.length || phosphor != nil;
    if (phosphor) cell.imageView.image = phosphor;
    cell.imageView.hidden = pageIcon.length > 0 && phosphor == nil;
    return cell;
}
- (void)hideFileRow:(NSButton *)sender {
    NSInteger row = [self.vaultOutline rowForView:sender];
    if (row >= 0) [self hideSidebarItemsAtIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row]];
}
- (void)showPageRowMenu:(NSButton *)sender {
    NSInteger row = [self.vaultOutline rowForView:sender];
    if (row < 0) return;
    self.pageMenuItem = [self.vaultOutline itemAtRow:row];
    [self.vaultOutline.menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSHeight(sender.bounds)) inView:sender];
    self.pageMenuItem = nil;
}
- (AgentVaultItem *)contextVaultFile {
    if (self.pageMenuItem) return self.pageMenuItem.directory ? nil : self.pageMenuItem;
    NSInteger row = self.vaultOutline.clickedRow >= 0 ? self.vaultOutline.clickedRow : self.vaultOutline.selectedRow;
    AgentVaultItem *item = row >= 0 ? [self.vaultOutline itemAtRow:row] : nil;
    return item && !item.directory ? item : nil;
}
- (BOOL)isActiveFile:(NSURL *)url {
    return self.fileURL && [self.fileURL.path.stringByResolvingSymlinksInPath isEqualToString:url.path.stringByResolvingSymlinksInPath];
}
- (BOOL)renameVaultURL:(NSURL *)url toName:(NSString *)name {
    name = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!name.length || [name hasPrefix:@"."] || [name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/:\n\r"]].location != NSNotFound) { [self showError:@"Use a visible filename without /, :, or line breaks."]; return NO; }
    if (!name.pathExtension.length) name = [name stringByAppendingPathExtension:url.pathExtension];
    if (![@[@"md",@"markdown",@"mmd",@"feature",@"json"] containsObject:name.pathExtension.lowercaseString]) { [self showError:@"Use .md, .markdown, .mmd, .feature, or .json."]; return NO; }
    NSURL *destination = [url.URLByDeletingLastPathComponent URLByAppendingPathComponent:name];
    if ([destination.path isEqualToString:url.path]) return YES;
    NSString *oldIcon = [self customPageIconForURL:url];
    if (![self isURLInVault:url] || ![self isURLInVault:destination]) return NO;
    BOOL active = [self isActiveFile:url];
    NSError *error = nil;
    if (![NSFileManager.defaultManager moveItemAtURL:url toURL:destination error:&error]) { [self showError:error.localizedDescription]; return NO; }
    for (NSString *key in @[@"AgentMD.favoritePages", [@"AgentMD.recent." stringByAppendingString:self.vaultURL.path],
                            [@"AgentMD.order." stringByAppendingString:url.URLByDeletingLastPathComponent.path.stringByResolvingSymlinksInPath]]) {
        NSMutableArray *paths = [[NSUserDefaults.standardUserDefaults stringArrayForKey:key] mutableCopy];
        if (![paths containsObject:url.path]) continue;
        [paths removeObject:destination.path];
        paths[[paths indexOfObject:url.path]] = destination.path;
        [NSUserDefaults.standardUserDefaults setObject:paths forKey:key];
    }
    if (oldIcon.length) { [self setPageIcon:nil forURL:url]; [self setPageIcon:oldIcon forURL:destination]; }
    if (active) { self.fileURL = destination; self.fileLabel.stringValue = name; self.window.title = name; [self updatePreview]; }
    if ([self tabIndexForURL:url] != NSNotFound) [self trackDocumentTab:destination replacing:url];
    [self reloadVault]; return YES;
}
- (void)renameVaultRow:(id)sender {
    self.pageMenuItem = nil;
    [self renameVaultFile:sender];
}
- (void)renameVaultFile:(id)sender {
    NSURL *url = [self contextVaultFile].url; if (!url) return;
    [self flushPreviewThen:^{
        if ([self isActiveFile:url] && ![self writeToURL:url]) return;
        NSString *name = [self requestedVaultName:@"Rename file" suggested:url.lastPathComponent];
        if (name) [self renameVaultURL:url toName:name];
    }];
}
- (NSURL *)duplicateVaultURL:(NSURL *)url {
    if (![self isURLInVault:url]) return nil;
    for (NSUInteger index = 1; index < 10000; index++) {
        NSString *name = index == 1 ? [NSString stringWithFormat:@"%@ copy.%@",url.lastPathComponent.stringByDeletingPathExtension,url.pathExtension] : [NSString stringWithFormat:@"%@ copy %lu.%@",url.lastPathComponent.stringByDeletingPathExtension,(unsigned long)index,url.pathExtension];
        NSURL *destination = [url.URLByDeletingLastPathComponent URLByAppendingPathComponent:name];
        if ([NSFileManager.defaultManager fileExistsAtPath:destination.path]) continue;
        NSError *error = nil;
        if (![NSFileManager.defaultManager copyItemAtURL:url toURL:destination error:&error]) { [self showError:error.localizedDescription]; return nil; }
        [self reloadVault]; return destination;
    }
    return nil;
}
- (void)duplicateVaultFile:(id)sender {
    NSURL *url = [self contextVaultFile].url; if (!url) return;
    [self flushPreviewThen:^{ if (![self isActiveFile:url] || [self writeToURL:url]) [self duplicateVaultURL:url]; }];
}
- (void)openVaultFileInFinder:(id)sender {
    NSURL *url = [self contextVaultFile].url;
    if (!url) return;
    [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[url]];
}
- (void)copyVaultFilePath:(id)sender {
    NSString *path = [self contextVaultFile].url.path;
    if (!path) return;
    NSPasteboard *pasteboard = NSPasteboard.generalPasteboard;
    [pasteboard clearContents];
    if ([pasteboard setString:path forType:NSPasteboardTypeString]) [self updateStatus:@"File path copied."];
}
- (void)copyVaultFile:(id)sender {
    NSURL *url = [self contextVaultFile].url; if (!url) return;
    NSPasteboard *pasteboard = NSPasteboard.generalPasteboard; [pasteboard clearContents]; [pasteboard writeObjects:@[url]];
    [self updateStatus:@"File copied. Paste it in Finder."];
}
- (void)moveVaultURLToTrash:(NSURL *)url completion:(void (^)(BOOL))completion {
    if (![self isURLInVault:url]) { completion(NO); return; }
    [NSWorkspace.sharedWorkspace recycleURLs:@[url] completionHandler:^(NSDictionary<NSURL *,NSURL *> *locations, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) { [self showError:error.localizedDescription]; completion(NO); return; }
            if ([self isActiveFile:url]) {
                [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autosave) object:nil];
                self.fileURL = nil; self.fileLabel.stringValue = @"Untitled.md"; self.window.title = @"Untitled.md"; self.lastSavedText = nil;
                [self updateStatus:@"Moved to Trash. Unsaved copy remains open."];
            }
            NSUInteger tab = [self tabIndexForURL:url];
            if (tab != NSNotFound) [self.documentTabs removeObjectAtIndex:tab];
            [self refreshDocumentTabs];
            [self reloadVault]; completion(YES);
        });
    }];
}
- (void)trashVaultFile:(id)sender {
    NSURL *url = [self contextVaultFile].url; if (!url) return;
    NSAlert *alert = [NSAlert new]; alert.messageText = [NSString stringWithFormat:@"Move %@ to Trash?",url.lastPathComponent];
    alert.informativeText = @"You can restore this file from Finder's Trash."; [alert addButtonWithTitle:@"Move to Trash"]; [alert addButtonWithTitle:@"Cancel"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;
    [self flushPreviewThen:^{ if (![self isActiveFile:url] || [self writeToURL:url]) [self moveVaultURLToTrash:url completion:^(BOOL success) {}]; }];
}
- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
    if (self.selectingVaultItem) return;
    NSInteger row = self.vaultOutline.selectedRow;
    if (row < 0) return;
    AgentVaultItem *item = [self.vaultOutline itemAtRow:row];
    if (self.modernNavigation && item.directory) { [self.vaultOutline expandItem:item]; return; }
    if (item.directory) return;
    if (self.modernNavigation) {
        [self flushPreviewThen:^{
            NSInteger latestRow = self.vaultOutline.selectedRow;
            if (latestRow < 0 || [self.vaultOutline itemAtRow:latestRow] != item) return;
            if (![self openURL:item.url]) [self selectVaultFileAtURL:self.fileURL];
        }];
    } else {
        [self flushPreviewThen:^{ if (![self openURL:item.url]) [self selectVaultFileAtURL:self.fileURL]; }];
    }
}

- (NSURL *)selectedVaultDirectory {
    NSInteger row = self.vaultOutline.selectedRow;
    if (row < 0) return self.navigationRoot ?: self.vaultURL;
    AgentVaultItem *item = [self.vaultOutline itemAtRow:row];
    return item.directory ? item.url : item.url.URLByDeletingLastPathComponent;
}

- (NSMenu *)vaultCreateMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Create in Vault"];
    [menu addItemWithTitle:@"Quick Access" action:nil keyEquivalent:@""].submenu = [self pageShortcutsMenuForFavorites:NO];
    [menu addItemWithTitle:self.modernNavigation ? @"New Page" : @"New Markdown Note" action:@selector(newVaultNote:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"New Subpage" action:@selector(newSubpage:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"New Gherkin Feature" action:@selector(newVaultFeature:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"New Canvas" action:@selector(newVaultCanvas:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"New JSON" action:@selector(newVaultJSON:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"New Audio Note" action:@selector(newAudioNote:) keyEquivalent:@""].target = self;
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"New Folder…" action:@selector(newVaultFolder:) keyEquivalent:@""].target = self;
    return menu;
}
- (void)showVaultCreateMenu:(NSButton *)button {
    [self.vaultCreateMenu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(button.bounds)) inView:button];
}

- (NSString *)requestedVaultName:(NSString *)prompt suggested:(NSString *)suggested {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = prompt;
    alert.informativeText = self.vaultURL.path;
    [alert addButtonWithTitle:@"Create"];
    [alert addButtonWithTitle:@"Cancel"];
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 310, 24)];
    field.stringValue = suggested;
    alert.accessoryView = field;
    if ([alert runModal] != NSAlertFirstButtonReturn) return nil;
    NSString *name = [field.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!name.length || [name isEqualToString:@"."] || [name isEqualToString:@".."] || [name hasPrefix:@"."] || [name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/:\n\r"]].location != NSNotFound) {
        [self showError:@"Use a visible file name without /, :, or a line break."];
        return nil;
    }
    return name;
}

- (void)newVaultNote:(id)sender { [self newDocument:sender]; }
- (void)newVaultFeature:(id)sender {
    [self flushPreviewThen:^{ [self createDraftWithExtension:@"feature" initial:@"" directory:[self selectedVaultDirectory]]; }];
}
- (void)newVaultJSON:(id)sender {
    [self flushPreviewThen:^{ [self createDraftWithExtension:@"json" initial:@"{}" directory:[self selectedVaultDirectory]]; }];
}
- (void)newVaultCanvas:(id)sender {
    [self flushPreviewThen:^{ [self createDraftWithExtension:@"mmd" initial:[self canvasStarterForSequence:NO] directory:[self selectedVaultDirectory]]; }];
}

- (void)newVaultFolder:(id)sender {
    if (!self.vaultURL) return;
    NSURL *directory = [self selectedVaultDirectory];
    NSString *name = [self requestedVaultName:@"New folder" suggested:@"New folder"];
    if (!name) return;
    NSURL *url = [directory URLByAppendingPathComponent:name isDirectory:YES];
    if (![self isURLInVault:url] || [NSFileManager.defaultManager fileExistsAtPath:url.path]) { [self showError:@"This folder name is not available."]; return; }
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:url withIntermediateDirectories:NO attributes:nil error:&error]) { [self showError:error.localizedDescription ?: @"Could not create the folder."]; return; }
    [self reloadVault];
}

- (NSTextField *)label:(NSString *)value size:(CGFloat)size weight:(NSFontWeight)weight { NSTextField *label = [NSTextField labelWithString:value]; label.font = [NSFont systemFontOfSize:size weight:weight]; return label; }
- (NSButton *)button:(NSString *)title action:(SEL)action { NSButton *button = [NSButton buttonWithTitle:title target:self action:action]; button.bezelStyle = NSBezelStyleTexturedRounded; return button; }

- (NSWindow *)newJSONTableWindow:(BOOL)linked {
    NSURL *file = [NSBundle.mainBundle URLForResource:@"json-table" withExtension:@"html"];
    if (!file) { [self showError:@"The JSON to Table tool could not be loaded."]; return nil; }
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 960, 620)
       styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable
       backing:NSBackingStoreBuffered defer:NO];
    window.title = @"JSON to Table";
    window.collectionBehavior |= NSWindowCollectionBehaviorFullScreenPrimary;
    window.releasedWhenClosed = NO;
    window.hidesOnDeactivate = NO;
    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    configuration.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    [configuration.userContentController addScriptMessageHandler:self name:@"exportJSONTable"];
    [configuration.userContentController addScriptMessageHandler:self name:@"jsonTablePreferences"];
    if (linked) [configuration.userContentController addScriptMessageHandler:self name:@"writeLinkedJSON"];
    [configuration.userContentController addUserScript:[[WKUserScript alloc] initWithSource:self.jsonTablePreferencesScript
        injectionTime:WKUserScriptInjectionTimeAtDocumentEnd forMainFrameOnly:YES]];
    WKWebView *web = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:configuration];
    web.UIDelegate = self;
    if (linked) web.navigationDelegate = self;
    window.contentView = web;
    [web loadFileURL:file allowingReadAccessToURL:file.URLByDeletingLastPathComponent];
    NSScreen *screen = self.window.screen ?: NSScreen.mainScreen;
    if (screen) [window setFrame:screen.visibleFrame display:NO];
    return window;
}
- (void)showJSONTable:(id)sender {
    if (!self.jsonTableWindow) self.jsonTableWindow = [self newJSONTableWindow:NO];
    [self.jsonTableWindow makeKeyAndOrderFront:nil];
}

- (void)sendLinkedJSONFunction:(NSString *)function argument:(NSDictionary *)argument {
    NSData *data = [NSJSONSerialization dataWithJSONObject:argument options:0 error:nil];
    if (!data) return;
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    [(WKWebView *)self.linkedJSONWindow.contentView evaluateJavaScript:
        [NSString stringWithFormat:@"window.%@?.(%@)", function, json] completionHandler:nil];
}
- (void)loadLinkedJSON {
    if (!self.linkedJSONToken) return;
    [self sendLinkedJSONFunction:@"agentMDLinkJSON" argument:@{
        @"token":self.linkedJSONToken, @"name":self.linkedJSONFile.lastPathComponent ?: @"Untitled.md",
        @"source":[self.linkedJSONRevision substringWithRange:self.linkedJSONRange]}];
}

- (void)openLinkedJSON:(NSDictionary *)request {
    NSNumber *lineNumber = request[@"line"];
    NSString *block = request[@"source"];
    if (![lineNumber isKindOfClass:NSNumber.class] || lineNumber.integerValue < 0 ||
        ![block isKindOfClass:NSString.class] || ![request[@"generation"] isEqual:@(self.previewGeneration)]) return;
    [self flushPreviewThen:^{
        NSString *source = self.editor.string;
        NSArray<NSString *> *lines = [source componentsSeparatedByString:@"\n"];
        NSUInteger first = lineNumber.unsignedIntegerValue;
        if (first >= lines.count || ![lines[first] hasPrefix:@"```"]) return;
        NSUInteger last = first + 1;
        while (last < lines.count && ![[lines[last] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] isEqualToString:@"```"]) last++;
        if (last == lines.count) { [self showError:@"Close the JSON fence before opening it in JSON to Table."]; return; }
        NSUInteger location = 0, length = 0;
        for (NSUInteger index = 0; index <= first; index++) location += lines[index].length + 1;
        for (NSUInteger index = first + 1; index < last; index++) length += lines[index].length + 1;
        NSRange range = NSMakeRange(location, length);
        NSString *value = [source substringWithRange:range];
        NSCharacterSet *space = NSCharacterSet.whitespaceAndNewlineCharacterSet;
        NSString *normalized = [[value stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByTrimmingCharactersInSet:space];
        if (![normalized isEqualToString:[block stringByTrimmingCharactersInSet:space]] ||
            ![NSJSONSerialization JSONObjectWithData:[value dataUsingEncoding:NSUTF8StringEncoding] options:NSJSONReadingFragmentsAllowed error:nil]) {
            [self showError:@"The JSON block changed. Open it again after checking its contents."];
            return;
        }
        self.linkedJSONToken = NSUUID.UUID.UUIDString;
        self.linkedJSONRevision = source;
        self.linkedJSONFile = self.fileURL;
        self.linkedJSONRange = range;
        if (!self.linkedJSONWindow) self.linkedJSONWindow = [self newJSONTableWindow:YES];
        else [self loadLinkedJSON];
        [self.linkedJSONWindow makeKeyAndOrderFront:nil];
    }];
}

- (void)writeLinkedJSON:(NSDictionary *)request {
    NSString *token = request[@"token"];
    NSString *draft = request[@"source"];
    if (![token isEqual:self.linkedJSONToken] || ![draft isKindOfClass:NSString.class]) return;
    void (^reply)(NSString *) = ^(NSString *problem) {
        [self sendLinkedJSONFunction:@"agentMDLinkedJSONResult" argument:@{@"token":token, @"error":problem ?: @""}];
    };
    if (![NSJSONSerialization JSONObjectWithData:[draft dataUsingEncoding:NSUTF8StringEncoding] options:NSJSONReadingFragmentsAllowed error:nil]) {
        reply(@"Correct the JSON before updating the note.");
        return;
    }
    [self flushPreviewThen:^{
        if (![token isEqual:self.linkedJSONToken]) return;
        if ((self.linkedJSONFile != self.fileURL && ![self.linkedJSONFile isEqual:self.fileURL]) ||
            ![self.linkedJSONRevision isEqualToString:self.editor.string]) {
            reply(@"The note changed. Copy your draft, then reopen the JSON block.");
            return;
        }
        NSString *current = [self.linkedJSONRevision substringWithRange:self.linkedJSONRange];
        BOOL crlf = [current hasSuffix:@"\r\n"];
        NSString *replacement = [[draft stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"]
            stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet];
        replacement = [replacement stringByAppendingString:@"\n"];
        if (crlf) replacement = [replacement stringByReplacingOccurrencesOfString:@"\n" withString:@"\r\n"];
        if (![current isEqualToString:replacement]) {
            self.linkedJSONRevision = [self.linkedJSONRevision stringByReplacingCharactersInRange:self.linkedJSONRange withString:replacement];
            self.linkedJSONRange = NSMakeRange(self.linkedJSONRange.location, replacement.length);
            [self applyLiveMarkdown:self.linkedJSONRevision];
            [self updatePreview];
        }
        reply(nil);
    } ifPreviewChanged:^{ reply(@"The note changed. Copy your draft, then reopen the JSON block."); }];
}

- (BOOL)createPureCanvasAtURL:(NSURL *)url error:(NSError **)error {
    return [self createPureCanvasAtURL:url sequence:NO error:error];
}
- (BOOL)createPureCanvasAtURL:(NSURL *)url sequence:(BOOL)sequence error:(NSError **)error {
    if (![url.pathExtension.lowercaseString isEqualToString:@"mmd"]) {
        if (error) *error = [self resourceError:@"Use the .mmd extension for a Pure Canvas file."];
        return NO;
    }
    NSData *diagram = [[self canvasStarterForSequence:sequence] dataUsingEncoding:NSUTF8StringEncoding];
    return [diagram writeToURL:url options:NSDataWritingWithoutOverwriting error:error];
}

- (NSString *)canvasStarterForSequence:(BOOL)sequence {
    return sequence ? @"sequenceDiagram\n    participant A as Sender\n    participant B as Receiver\n    A->>B: First message\n" :
        @"flowchart LR\n    A[Start] --> B[Next step]\n";
}

- (void)showPureCanvas:(id)sender {
    [self.window makeKeyAndOrderFront:nil];
    [self flushPreviewThen:^{
        NSAlert *prompt = [NSAlert new];
        prompt.messageText = @"New Diagram Canvas";
        [prompt addButtonWithTitle:@"Create"];
        [prompt addButtonWithTitle:@"Cancel"];
        NSPopUpButton *type = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0,0,180,25) pullsDown:NO];
        [type addItemsWithTitles:@[@"Flowchart", @"Sequence diagram"]];
        type.accessibilityLabel = @"Diagram type";
        prompt.accessoryView = type;
        if ([prompt runModal] == NSAlertFirstButtonReturn) {
            [self createDraftWithExtension:@"mmd" initial:[self canvasStarterForSequence:type.indexOfSelectedItem == 1] directory:[self selectedVaultDirectory]];
        }
    }];
}

- (void)saveJSONTableHTML:(NSString *)fragment inWindow:(NSWindow *)window {
    NSString *css = [NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"json-grid" withExtension:@"css"] encoding:NSUTF8StringEncoding error:nil] ?: @"";
    css = [self exportStylesWithEmbeddedFonts:css];
    NSString *html = [NSString stringWithFormat:@"<!doctype html><html lang='en'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width, initial-scale=1'><meta http-equiv='Content-Security-Policy' content='default-src &#39;none&#39;; style-src &#39;unsafe-inline&#39;; font-src data:'><title>JSON Table</title><style>%@ body{font:14px/1.5 system-ui,sans-serif;background:var(--paper);color:var(--ink);margin:20px}#result{overflow:auto;background:var(--paper);color:var(--ink)}</style></head><body>%@</body></html>", css, fragment];
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedContentTypes = @[UTTypeHTML];
    panel.nameFieldStringValue = @"JSON Table.html";
    [panel beginSheetModalForWindow:window completionHandler:^(NSModalResponse response) {
        if (response != NSModalResponseOK) return;
        NSError *error = nil;
        if (![html writeToURL:panel.URL atomically:YES encoding:NSUTF8StringEncoding error:&error]) [self showError:error.localizedDescription];
    }];
}

- (void)webView:(WKWebView *)webView runOpenPanelWithParameters:(WKOpenPanelParameters *)parameters
 initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(NSArray<NSURL *> *))completionHandler {
    if (webView != self.jsonTableWindow.contentView || !frame.isMainFrame) { completionHandler(nil); return; }
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedContentTypes = @[UTTypeJSON];
    [panel beginSheetModalForWindow:self.jsonTableWindow completionHandler:^(NSModalResponse response) {
        completionHandler(response == NSModalResponseOK ? panel.URLs : nil);
    }];
}

- (void)buildMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Main Menu"];
    NSMenuItem *app = [[NSMenuItem alloc] initWithTitle:@"Agent MD" action:nil keyEquivalent:@""];
    NSMenu *appMenu = [[NSMenu alloc] initWithTitle:@"Agent MD"];
    [appMenu addItemWithTitle:@"About Agent MD" action:@selector(showAboutAgentMD:) keyEquivalent:@""].target = self;
    [appMenu addItemWithTitle:@"Settings" action:@selector(showWorkspaceSettings:) keyEquivalent:@","].target = self;
    NSMenuItem *mcpSetup = [appMenu addItemWithTitle:@"MCP Setup" action:@selector(showMCPSetup:) keyEquivalent:@""];
    mcpSetup.target = self;
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:@"Quit Agent MD" action:@selector(terminate:) keyEquivalent:@"q"];
    [menu addItem:app]; [menu setSubmenu:appMenu forItem:app];
    NSMenuItem *file = [[NSMenuItem alloc] initWithTitle:@"File" action:nil keyEquivalent:@""];
    NSMenu *fileMenu = [[NSMenu alloc] initWithTitle:@"File"];
    NSMenuItem *newItem = [fileMenu addItemWithTitle:@"New Document" action:@selector(newDocument:) keyEquivalent:@"n"];
    NSMenuItem *open = [fileMenu addItemWithTitle:@"Open Document…" action:@selector(openPanel:) keyEquivalent:@"o"];
    NSMenuItem *openFolder = [fileMenu addItemWithTitle:@"Open Folder as Vault…" action:@selector(openFolderPanel:) keyEquivalent:@"o"];
    openFolder.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
    NSMenuItem *newVaultNote = [fileMenu addItemWithTitle:@"New Note in Vault…" action:@selector(newVaultNote:) keyEquivalent:@""];
    NSMenuItem *subpage = [fileMenu addItemWithTitle:@"New Subpage…" action:@selector(newSubpage:) keyEquivalent:@""]; subpage.target=self;
    NSMenuItem *attachment = [fileMenu addItemWithTitle:@"Attach Files…" action:@selector(attachFiles:) keyEquivalent:@""]; attachment.target=self;
    NSMenuItem *newVaultFeature = [fileMenu addItemWithTitle:@"New Feature in Vault…" action:@selector(newVaultFeature:) keyEquivalent:@""];
    NSMenuItem *closeVault = [fileMenu addItemWithTitle:@"Close Vault" action:@selector(closeVault:) keyEquivalent:@""];
    [fileMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *save = [fileMenu addItemWithTitle:@"Save" action:@selector(save:) keyEquivalent:@"s"];
    NSMenuItem *saveAs = [fileMenu addItemWithTitle:@"Save As…" action:@selector(saveAs:) keyEquivalent:@"S"];
    NSMenuItem *reload = [fileMenu addItemWithTitle:@"Reload from Disk…" action:@selector(reloadFromDisk:) keyEquivalent:@""];
    reload.target = self;
    [fileMenu addItemWithTitle:@"Close Tab" action:@selector(closeCurrentDocumentTab:) keyEquivalent:@"w"].target = self;
    [fileMenu addItemWithTitle:@"Export as HTML…" action:@selector(exportReadView:) keyEquivalent:@""].target = self;
    [fileMenu addItemWithTitle:@"Export as PDF…" action:@selector(exportReadPDF:) keyEquivalent:@""].target = self;
    newItem.target = self; open.target = self; openFolder.target = self; newVaultNote.target = self; newVaultFeature.target = self; closeVault.target = self; save.target = self; saveAs.target = self;
    [fileMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *defaults = [fileMenu addItemWithTitle:@"Use Agent MD as Default for Markdown and Mermaid…" action:@selector(setDefaultFileHandler:) keyEquivalent:@""];
    defaults.target = self;
    [menu addItem:file]; [menu setSubmenu:fileMenu forItem:file];
    NSMenuItem *edit = [[NSMenuItem alloc] initWithTitle:@"Edit" action:nil keyEquivalent:@""];
    NSMenu *editMenu = [[NSMenu alloc] initWithTitle:@"Edit"];
    [editMenu addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
    [editMenu addItemWithTitle:@"Redo" action:@selector(redo:) keyEquivalent:@"Z"];
    [editMenu addItem:[NSMenuItem separatorItem]];
    [editMenu addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [editMenu addItemWithTitle:@"Copy" action:@selector(copySelection:) keyEquivalent:@"c"].target = self;
    [editMenu addItemWithTitle:@"Paste" action:@selector(pasteFromClipboard:) keyEquivalent:@"v"].target = self;
    NSMenuItem *plainPaste = [editMenu addItemWithTitle:@"Paste Plain Text" action:@selector(pastePlainText:) keyEquivalent:@"V"];
    plainPaste.target = self; plainPaste.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
    [editMenu addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    [editMenu addItemWithTitle:@"Delete Previous Word" action:@selector(deletePreviousWord:) keyEquivalent:@"\x7f"].target = self;
    [editMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *vaultSearch = [editMenu addItemWithTitle:@"Search Vault…" action:@selector(showVaultSearch:) keyEquivalent:@"F"];
    vaultSearch.target = self;
    vaultSearch.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
    NSMenuItem *find = [editMenu addItemWithTitle:@"Find…" action:@selector(showFind:) keyEquivalent:@"f"];
    NSMenuItem *replace = [editMenu addItemWithTitle:@"Find and Replace…" action:@selector(showFindReplace:) keyEquivalent:@"f"];
    replace.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagOption;
    NSMenuItem *next = [editMenu addItemWithTitle:@"Find Next" action:@selector(findNext:) keyEquivalent:@"g"];
    NSMenuItem *previous = [editMenu addItemWithTitle:@"Find Previous" action:@selector(findPrevious:) keyEquivalent:@"G"];
    previous.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
    find.target = self; replace.target = self; next.target = self; previous.target = self;
    [menu addItem:edit]; [menu setSubmenu:editMenu forItem:edit];
    NSMenuItem *format = [[NSMenuItem alloc] initWithTitle:@"Format" action:nil keyEquivalent:@""];
    NSMenu *formatMenu = [[NSMenu alloc] initWithTitle:@"Format"];
    NSArray *formatItems = @[
        @[@"Bold", NSStringFromSelector(@selector(insertBold:)), @"b"],
        @[@"Italic", NSStringFromSelector(@selector(insertItalic:)), @"i"],
        @[@"Link…", NSStringFromSelector(@selector(insertLink:)), @"k"],
        @[@"Inline Code", NSStringFromSelector(@selector(insertInlineCode:)), @"e"],
        @[@"Code Block", NSStringFromSelector(@selector(insertCodeBlock:)), @"c"]
    ];
    for (NSArray *entry in formatItems) {
        NSMenuItem *item = [formatMenu addItemWithTitle:entry[0] action:NSSelectorFromString(entry[1]) keyEquivalent:entry[2]];
        item.target = self;
        item.keyEquivalentModifierMask = NSEventModifierFlagCommand | ([entry[0] isEqualToString:@"Code Block"] ? NSEventModifierFlagOption : 0);
    }
    [menu addItem:format]; [menu setSubmenu:formatMenu forItem:format];
    NSMenuItem *view = [[NSMenuItem alloc] initWithTitle:@"View" action:nil keyEquivalent:@""];
    NSMenu *viewMenu = [[NSMenu alloc] initWithTitle:@"View"];
    NSMenuItem *toggleVault = [viewMenu addItemWithTitle:@"Show/Hide Vault" action:@selector(toggleVaultSidebar:) keyEquivalent:@"\\"];
    toggleVault.target = self;
    for (NSInteger index = 0; index < self.workspaceVisibilityNames.count; index++) {
        NSMenuItem *item = [viewMenu addItemWithTitle:self.workspaceVisibilityNames[index]
            action:@selector(toggleWorkspaceVisibility:) keyEquivalent:@""];
        item.target = self;
        item.tag = index;
    }
    [viewMenu addItem:[NSMenuItem separatorItem]];
    NSArray *editorModes = @[@"Edit", @"Read", @"Live Edit"];
    for (NSUInteger index = 0; index < editorModes.count; index++) {
        NSMenuItem *mode = [viewMenu addItemWithTitle:editorModes[index] action:@selector(chooseEditorMode:) keyEquivalent:@""];
        mode.target = self;
        mode.tag = index;
    }
    [viewMenu addItem:[NSMenuItem separatorItem]];
    for (NSString *title in @[@"Classic Navigation", @"Modern Navigation"]) {
        NSMenuItem *navigation = [viewMenu addItemWithTitle:title action:@selector(chooseNavigationLayout:) keyEquivalent:@""];
        navigation.target = self;
        navigation.tag = [title hasPrefix:@"Modern"] ? 1 : 0;
    }
    [menu addItem:view]; [menu setSubmenu:viewMenu forItem:view];
    NSMenuItem *tools = [[NSMenuItem alloc] initWithTitle:@"Tools" action:nil keyEquivalent:@""];
    NSMenu *toolsMenu = [[NSMenu alloc] initWithTitle:@"Tools"];
    [toolsMenu addItemWithTitle:@"MD Pad" action:@selector(openMDPad:) keyEquivalent:@""].target = self;
    NSMenuItem *ask=[toolsMenu addItemWithTitle:@"Ask Agent…" action:@selector(askAgent:) keyEquivalent:@"j"];
    ask.target=self; ask.keyEquivalentModifierMask=NSEventModifierFlagCommand|NSEventModifierFlagShift;
    [toolsMenu addItemWithTitle:@"Review Agent Edits" action:@selector(showAgentMenu:) keyEquivalent:@""].target=self;
    [toolsMenu addItemWithTitle:@"Open Synced Vault…" action:@selector(chooseCloudVault:) keyEquivalent:@""].target=self;
    [toolsMenu addItemWithTitle:@"Audio Notes" action:@selector(openRecordings:) keyEquivalent:@""].target = self;
    [toolsMenu addItemWithTitle:@"Quick Notes" action:@selector(openRapidNotes:) keyEquivalent:@""].target = self;
    [toolsMenu addItemWithTitle:@"JSON to Table" action:@selector(showJSONTable:) keyEquivalent:@""].target = self;
    [toolsMenu addItemWithTitle:@"Diagram Canvas" action:@selector(showPureCanvas:) keyEquivalent:@""].target = self;
    [toolsMenu addItemWithTitle:@"Agents Board" action:@selector(showProjectBoard:) keyEquivalent:@""].target = self;
    [toolsMenu addItemWithTitle:@"Agentic Vault" action:@selector(showAgentVault:) keyEquivalent:@""].target = self;
    [menu addItem:tools];
    [menu setSubmenu:toolsMenu forItem:tools];
    NSMenuItem *windowItem = [[NSMenuItem alloc] initWithTitle:@"Window" action:nil keyEquivalent:@""];
    NSMenu *windowMenu = [[NSMenu alloc] initWithTitle:@"Window"];
    [windowMenu addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [windowMenu addItem:[NSMenuItem separatorItem]];
    [menu addItem:windowItem];
    [menu setSubmenu:windowMenu forItem:windowItem];
    [NSApp setWindowsMenu:windowMenu];
    NSMenuItem *helpItem = [[NSMenuItem alloc] initWithTitle:@"Help" action:nil keyEquivalent:@""];
    NSMenu *helpMenu = [[NSMenu alloc] initWithTitle:@"Help"];
    [helpMenu addItemWithTitle:@"Agent MD Guide" action:@selector(showAboutAgentMD:) keyEquivalent:@""].target = self;
    [helpMenu addItemWithTitle:@"Agent Vault Setup…" action:@selector(showAgentVault:) keyEquivalent:@""].target = self;
    [menu addItem:helpItem];
    [menu setSubmenu:helpMenu forItem:helpItem];
    NSApp.helpMenu = helpMenu;
    [NSApp setMainMenu:menu];
}

- (void)buildFindPanel {
    if (self.findPanel) return;
    self.findPanel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 600, 168) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskUtilityWindow backing:NSBackingStoreBuffered defer:NO];
    self.findPanel.title = @"Find in Document";
    self.findPanel.releasedWhenClosed = NO;
    NSView *view = self.findPanel.contentView;
    self.findField = [[NSSearchField alloc] initWithFrame:NSMakeRect(16, 124, 330, 26)];
    self.findField.placeholderString = @"Find text";
    self.findField.accessibilityLabel = @"Find text";
    self.findField.target = self; self.findField.action = @selector(findNext:);
    self.findField.sendsWholeSearchString = YES;
    [view addSubview:self.findField];
    NSButton *previous = [self button:@"Previous" action:@selector(findPrevious:)]; previous.frame = NSMakeRect(358, 124, 106, 26); [view addSubview:previous];
    NSButton *next = [self button:@"Next" action:@selector(findNext:)]; next.frame = NSMakeRect(474, 124, 110, 26); [view addSubview:next];
    self.replaceField = [[NSTextField alloc] initWithFrame:NSMakeRect(16, 84, 330, 26)];
    self.replaceField.placeholderString = @"Replace with"; self.replaceField.accessibilityLabel = @"Replace with"; [view addSubview:self.replaceField];
    self.replaceButton = [self button:@"Replace" action:@selector(replaceCurrent:)]; self.replaceButton.frame = NSMakeRect(358, 84, 106, 26); [view addSubview:self.replaceButton];
    self.replaceAllButton = [self button:@"Replace All" action:@selector(replaceAll:)]; self.replaceAllButton.frame = NSMakeRect(474, 84, 110, 26); [view addSubview:self.replaceAllButton];
    self.matchCase = [NSButton checkboxWithTitle:@"Match case" target:nil action:nil]; self.matchCase.frame = NSMakeRect(16, 48, 140, 24); [view addSubview:self.matchCase];
    self.findStatus = [self label:@"Search this document. Replacement is available in Editing mode." size:11 weight:NSFontWeightRegular]; self.findStatus.frame = NSMakeRect(16, 16, 568, 22); [view addSubview:self.findStatus];
}
- (void)copySelection:(id)sender {
    NSResponder *responder = (NSApp.keyWindow ?: self.window).firstResponder;
    if (self.mode == 2 && [responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:self.preview]) {
        NSUInteger generation = self.previewGeneration;
        [self.preview evaluateJavaScript:@"window.agentMDCopyWholeDocument?.() ?? null" completionHandler:^(id value, NSError *error) {
            if (self.previewGeneration != generation) return;
            if ([value isKindOfClass:NSString.class]) {
                NSPasteboard *clipboard = NSPasteboard.generalPasteboard;
                [clipboard clearContents];
                [clipboard setString:value forType:NSPasteboardTypeString];
            } else if (self.window.firstResponder == responder) {
                [responder tryToPerform:@selector(copy:) with:sender];
            }
        }];
        return;
    }
    [NSApp sendAction:@selector(copy:) to:nil from:sender];
}

- (void)pasteFromClipboard:(id)sender {
    NSResponder *responder = self.window.firstResponder;
    if (self.mode == 2 && [responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:self.preview]) {
        NSArray<NSURL *> *files = [NSPasteboard.generalPasteboard readObjectsForClasses:@[NSURL.class]
            options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}];
        for (NSURL *file in files) {
            NSString *extension = file.pathExtension.lowercaseString;
            if (![@[@"md", @"markdown", @"mmd", @"feature", @"json"] containsObject:extension]) continue;
            NSNumber *regular = nil;
            if (![file getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil] || !regular.boolValue) continue;
            NSError *error = nil;
            NSString *source = [NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:&error];
            if (!source) { [self showError:error.localizedDescription]; return; }
            NSData *data = [NSJSONSerialization dataWithJSONObject:@[source, extension] options:0 error:nil];
            NSString *arguments = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            [self.preview evaluateJavaScript:[NSString stringWithFormat:@"window.agentMDPasteDocument?.(...%@)", arguments] completionHandler:nil];
            return;
        }
        NSPasteboard *clipboard = NSPasteboard.generalPasteboard;
        NSString *plain = [clipboard stringForType:NSPasteboardTypeString] ?: @"";
        NSString *html = [clipboard stringForType:NSPasteboardTypeHTML] ?: @"";
        if (plain.length || html.length) {
            NSUInteger generation = self.previewGeneration;
            [self.preview callAsyncJavaScript:@"return window.agentMDPasteClipboard?.(plain, html) ?? false"
                arguments:@{@"plain":plain, @"html":html} inFrame:nil inContentWorld:WKContentWorld.pageWorld
                completionHandler:^(id handled, NSError *error) {
                if (![handled boolValue] && self.previewGeneration == generation && self.window.firstResponder == responder)
                    [responder tryToPerform:@selector(paste:) with:sender];
            }];
            return;
        }
    }
    [NSApp sendAction:@selector(paste:) to:nil from:sender];
}
- (void)pastePlainText:(id)sender {
    NSString *plain = [NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString];
    if (!plain) return;
    NSResponder *responder = self.window.firstResponder;
    if (responder == self.editor && self.mode == 0) {
        [self.editor breakUndoCoalescing]; [self.editor insertText:plain replacementRange:self.editor.selectedRange]; [self.editor breakUndoCoalescing];
    } else if ([responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:self.preview]) {
        if (self.mode != 2) return;
        NSData *data = [NSJSONSerialization dataWithJSONObject:@[plain] options:0 error:nil];
        [self.preview evaluateJavaScript:[NSString stringWithFormat:@"window.agentMDPastePlainText?.(...%@)", [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]] completionHandler:nil];
    } else [NSApp sendAction:@selector(pasteAsPlainText:) to:nil from:sender];
}
- (void)deletePreviousWord:(id)sender {
    NSResponder *responder = (NSApp.keyWindow ?: self.window).firstResponder;
    if ([responder isKindOfClass:NSTextView.class]) {
        [(NSTextView *)responder deleteWordBackward:sender];
    } else if (self.mode != 1 && [responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:self.preview]) {
        [self.preview evaluateJavaScript:@"window.agentMDDeletePreviousWord?.()" completionHandler:nil];
    }
}
- (void)showFind:(id)sender {
    void (^show)(void) = ^{
        [self buildFindPanel];
        self.replaceField.enabled = self.mode == 0; self.replaceButton.enabled = self.mode == 0; self.replaceAllButton.enabled = self.mode == 0;
        self.findPanel.appearance = self.window.appearance;
        [self.findPanel center]; [self.findPanel makeKeyAndOrderFront:nil];
        [self.findPanel makeFirstResponder:self.findField];
    };
    if (self.mode != 1 && ![self isFeatureDocument]) [self flushPreviewThen:show]; else show();
}
- (void)showFindReplace:(id)sender {
    if (self.mode != 0) { self.mode = 0; self.modeSelector.selectedSegment = 0; [self applyWorkspaceMode]; [self updatePreview]; }
    [self showFind:sender];
}
- (NSArray<NSValue *> *)findMatches {
    NSString *query = self.findField.stringValue;
    if (!query.length) return @[];
    NSMutableArray *matches = [NSMutableArray array];
    NSString *source = self.editor.string;
    NSUInteger start = 0;
    NSStringCompareOptions options = self.matchCase.state == NSControlStateValueOn ? 0 : NSCaseInsensitiveSearch;
    while (start < source.length) {
        NSRange range = [source rangeOfString:query options:options range:NSMakeRange(start, source.length - start)];
        if (range.location == NSNotFound) break;
        [matches addObject:[NSValue valueWithRange:range]]; start = NSMaxRange(range);
    }
    return matches;
}
- (void)findNext:(id)sender { [self findBackwards:NO]; }
- (void)findPrevious:(id)sender { [self findBackwards:YES]; }
- (void)findBackwards:(BOOL)backwards {
    [self buildFindPanel];
    NSString *query = self.findField.stringValue;
    if (!query.length) { self.findStatus.stringValue = @"Enter text to find."; return; }
    if (self.mode != 0) {
        WKFindConfiguration *configuration = [WKFindConfiguration new]; configuration.backwards = backwards; configuration.wraps = YES; configuration.caseSensitive = self.matchCase.state == NSControlStateValueOn;
        [self.preview findString:query withConfiguration:configuration completionHandler:^(WKFindResult *result) { self.findStatus.stringValue = result.matchFound ? @"Match found in Reading mode." : @"No matches."; }];
        return;
    }
    NSArray<NSValue *> *matches = [self findMatches];
    if (!matches.count) { self.findStatus.stringValue = @"No matches."; return; }
    NSRange selection = self.editor.selectedRange;
    NSUInteger chosen = backwards ? matches.count - 1 : 0;
    if (backwards) {
        for (NSUInteger index = matches.count; index > 0; index--) if (matches[index - 1].rangeValue.location < selection.location) { chosen = index - 1; break; }
    } else {
        for (NSUInteger index = 0; index < matches.count; index++) if (matches[index].rangeValue.location >= NSMaxRange(selection)) { chosen = index; break; }
    }
    self.editor.selectedRange = matches[chosen].rangeValue; [self.editor scrollRangeToVisible:self.editor.selectedRange];
    self.findStatus.stringValue = [NSString stringWithFormat:@"Match %lu of %lu", (unsigned long)chosen + 1, (unsigned long)matches.count];
}
- (void)replaceCurrent:(id)sender {
    if (self.mode != 0) { self.findStatus.stringValue = @"Switch to Editing mode to replace text."; return; }
    NSArray<NSValue *> *matches = [self findMatches];
    BOOL selectedMatch = NO;
    for (NSValue *match in matches) if (NSEqualRanges(match.rangeValue, self.editor.selectedRange)) { selectedMatch = YES; break; }
    if (!selectedMatch) { [self findNext:nil]; return; }
    [self.editor breakUndoCoalescing]; [self.editor insertText:self.replaceField.stringValue replacementRange:self.editor.selectedRange]; [self.editor breakUndoCoalescing];
    [self findNext:nil];
}
- (void)replaceAll:(id)sender {
    if (self.mode != 0) { self.findStatus.stringValue = @"Switch to Editing mode to replace text."; return; }
    NSArray<NSValue *> *matches = [self findMatches];
    if (!matches.count) { self.findStatus.stringValue = @"No matches."; return; }
    NSMutableString *result = [self.editor.string mutableCopy];
    for (NSValue *match in matches.reverseObjectEnumerator) [result replaceCharactersInRange:match.rangeValue withString:self.replaceField.stringValue];
    [self.editor breakUndoCoalescing]; [self.editor insertText:result replacementRange:NSMakeRange(0, self.editor.string.length)]; [self.editor breakUndoCoalescing];
    self.findStatus.stringValue = [NSString stringWithFormat:@"Replaced %lu matches. Use Command-Z to undo.", (unsigned long)matches.count];
}

- (void)newDocument:(id)sender {
    NSResponder *responder = self.window.firstResponder;
    if ([responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:self.preview]) {
        [self flushPreviewThen:^{ [self createNewDocument]; }];
    } else [self createNewDocument];
}
- (void)createNewDocument {
    [self createDraftWithExtension:@"md" initial:@"" directory:[self selectedVaultDirectory]];
}
- (BOOL)createDraftWithExtension:(NSString *)extension initial:(NSString *)initial directory:(NSURL *)directory {
    if (![self prepareForDocumentSwitch]) return NO;
    [self resetUntitledDocument];
    self.draftExtension = extension;
    self.draftDirectory = directory;
    self.untitledTab = YES;
    if ([extension isEqualToString:@"json"]) self.mode = 0;
    else if ([extension isEqualToString:@"mmd"] || self.mode == 1) self.mode = 2;
    self.modeSelector.selectedSegment = self.mode;
    self.editor.string = initial;
    self.lastSavedText = initial;
    NSString *name = [@"Untitled" stringByAppendingPathExtension:extension];
    self.fileLabel.stringValue = self.window.title = name;
    [self applyWorkspaceMode];
    [self applyDocumentDirection];
    [self refreshDocumentTabs];
    [self updatePreview];
    [self.window makeFirstResponder:self.mode == 0 ? self.editor : self.preview];
    return YES;
}
- (void)clearDraftLocation {
    self.draftExtension = nil;
    self.draftDirectory = nil;
    self.draftParent = nil;
    self.draftParentRevision = nil;
}
- (void)resetUntitledDocument {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autosave) object:nil];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updatePreview) object:nil];
    self.fileURL = nil;
    [self clearDraftLocation];
    self.untitledTab = NO;
    self.lastSavedText = @"";
    self.slashMenuVisible = NO;
    self.slashRange = NSMakeRange(NSNotFound, 0);
    self.fileLabel.stringValue = @"Untitled.md";
    self.editor.string = @"";
    [self.editor.undoManager removeAllActionsWithTarget:self.editor];
    [self refreshDocumentTabs];
    self.window.title = @"Untitled.md";
    [self applyDocumentDirection];
    [self updateStatus:@"Ready"];
    [self updatePreview];
    [self selectVaultFileAtURL:nil];
    [self.window makeFirstResponder:self.mode == 0 ? self.editor : self.preview];
}

- (BOOL)prepareForDocumentSwitch {
    if (!self.editor || [self.editor.string isEqualToString:self.lastSavedText ?: @""]) return YES;
    if (self.fileURL) return [self writeToURL:self.fileURL];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Save this untitled document?";
    alert.informativeText = @"Your changes are not in a file yet.";
    [alert addButtonWithTitle:@"Save…"];
    [alert addButtonWithTitle:@"Discard"];
    [alert addButtonWithTitle:@"Cancel"];
    NSModalResponse choice = [alert runModal];
    if (choice == NSAlertSecondButtonReturn) return YES;
    if (choice != NSAlertFirstButtonReturn) return NO;
    [self finishSave];
    return self.fileURL != nil && [self.editor.string isEqualToString:self.lastSavedText];
}

- (NSString *)normalizedFilename:(NSString *)value {
    NSString *name = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (name.length == 0) name = @"Untitled.md";
    NSString *extension = name.pathExtension.lowercaseString;
    if (![@[@"md", @"markdown", @"mmd", @"feature", @"json"] containsObject:extension]) name = [name stringByAppendingPathExtension:@"md"];
    return name;
}

- (NSColor *)colorWithHex:(NSUInteger)hex {
    return [NSColor colorWithSRGBRed:((hex >> 16) & 0xFF) / 255.0 green:((hex >> 8) & 0xFF) / 255.0 blue:(hex & 0xFF) / 255.0 alpha:1.0];
}
- (NSColor *)systemColor:(NSColor *)color inAppearance:(NSAppearance *)appearance {
    __block NSColor *resolved;
    [appearance performAsCurrentDrawingAppearance:^{ resolved = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace]; }];
    return resolved ?: color;
}

- (void)applyTheme {
    [self syncMCPGuideTheme];
    [self refreshProjectBoard];
    BOOL evening = self.themeMode == 2;
    BOOL un8 = (self.themeMode == AgentThemeUn8Light || self.themeMode == AgentThemeUn8Dark);
    BOOL un8Dark = self.themeMode == AgentThemeUn8Dark;
    self.darkMode = self.themeMode == 1 || self.themeMode == 3 || self.themeMode == 4 || un8Dark || self.themeMode == AgentThemeChiefDark || self.themeMode == AgentThemeEasyReadDark || self.themeMode == AgentThemeHoushDark || self.themeMode == AgentThemeNotionDark;
    self.window.appearance = [NSAppearance appearanceNamed:(!self.darkMode && !evening) ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
    NSColor *canvas = [self colorWithHex:self.themeMode == 0 ? 0xDFDFDA : (evening ? 0x11120F : 0x18171F)];
    NSColor *surface = [self colorWithHex:self.themeMode == 0 ? 0xF9F8F3 : (evening ? 0x181A15 : 0x23212A)];
    NSColor *body = [self colorWithHex:self.themeMode == 0 ? 0x75736A : (evening ? 0xA5A69B : 0xD8D5E0)];
    NSColor *accent = [self colorWithHex:self.themeMode == 0 ? 0x185F53 : (evening ? 0xE5AC82 : 0x866C8D)];
    NSColor *title = [self colorWithHex:self.themeMode == 0 ? 0x00A693 : (evening ? 0xE5AC82 : 0x866C8D)];
    if (self.themeMode == 3) { canvas = [self colorWithHex:0x0F172A]; surface = [self colorWithHex:0x1E293B]; body = [self colorWithHex:0xE2E8F0]; accent = title = [self colorWithHex:0x38BDF8]; }
    if (self.themeMode == 4) {
        NSAppearance *appearance = self.window.appearance;
        canvas = [self systemColor:NSColor.windowBackgroundColor inAppearance:appearance];
        surface = [self systemColor:NSColor.controlBackgroundColor inAppearance:appearance];
        body = [self systemColor:NSColor.labelColor inAppearance:appearance];
        accent = title = [self systemColor:NSColor.controlAccentColor inAppearance:appearance];
    }
    if (self.themeMode == 5) {
        canvas = [self colorWithHex:0xE8E7E2];
        surface = [self colorWithHex:0xFFFFFF];
        body = title = [self colorWithHex:0x373632];
        accent = [self colorWithHex:0x28678C];
    }
    if (self.themeMode == 6) {
        canvas = [self colorWithHex:0xEDF1F3];
        surface = [self colorWithHex:0xFFFFFF];
        body = [self colorWithHex:0x33363A];
        accent = title = [self colorWithHex:0x080808];
    }
    if (self.themeMode == 7) {
        canvas = [self colorWithHex:0xFCFBFF];
        surface = [self colorWithHex:0xFFFFFF];
        body = [self colorWithHex:0x11111A];
        accent = title = [self colorWithHex:0x9580B9];
    }
    if (self.themeMode == 8) {
        canvas = [self colorWithHex:0xF7F6F2];
        surface = [self colorWithHex:0xFFFEFA];
        body = title = [self colorWithHex:0x252821];
        accent = [self colorWithHex:0xAC380E];
    }
    if (un8) {
        canvas = [self colorWithHex:un8Dark ? 0x101725 : 0xF7F8FC];
        surface = [self colorWithHex:un8Dark ? 0x161F32 : 0xFFFFFF];
        body = [self colorWithHex:un8Dark ? 0xE5E8F1 : 0x39445C];
        accent = title = [self colorWithHex:un8Dark ? 0xC0B5FA : 0x5B49C1];
    }
    if (self.themeMode == AgentThemeGarden) {
        canvas = [self colorWithHex:0xF0F2F5];
        surface = [self colorWithHex:0xECE5DD];
        body = [self colorWithHex:0x24352F];
        accent = title = [self colorWithHex:0x075E54];
    }
    if (self.themeMode == AgentThemeClassic) {
        canvas = [self colorWithHex:0xF6F5F4];
        surface = [self colorWithHex:0xFFFFFF];
        body = title = [self colorWithHex:0x37352F];
        accent = [self colorWithHex:0x5645D4];
    }
    if (self.themeMode == AgentThemeChief) {
        canvas = [self colorWithHex:0xECEEF2];
        surface = [self colorWithHex:0xFAFAF8];
        body = title = [self colorWithHex:0x252A35];
        accent = [self colorWithHex:0x34568C];
    }
    if (self.themeMode >= AgentThemeChiefDark && self.themeMode <= AgentThemeNotionDark) {
        const unsigned int palette[][4] = {{0x242c36, 0x191e25, 0xedf0f4, 0xadcaff}, {0xebe0c5, 0xf6eedb, 0x392b22, 0x843b30}, {0xf0ede3, 0xfffcf3, 0x181b20, 0x154c79}, {0x272c32, 0x191c20, 0xf6f2e8, 0xbbdcff}, {0xc8dbe2, 0xe7f1f5, 0x142238, 0x17223f}, {0x252629, 0x191a1c, 0xd1cdbf, 0x8eaaff}, {0x202020, 0x191919, 0xf0efed, 0x2783de}};
        const unsigned int *colors = palette[self.themeMode - AgentThemeChiefDark];
        canvas = [self colorWithHex:colors[0]]; surface = [self colorWithHex:colors[1]];
        body = title = [self colorWithHex:colors[2]]; accent = [self colorWithHex:colors[3]];
    }
    NSColor *editorSurface = [self customThemeColor:@"page" fallback:surface];
    NSColor *editorInk = [self customThemeColor:@"body" fallback:body];
    surface = [self customThemeColor:@"toolbar" fallback:surface];
    body = [self customThemeColor:@"chrome-ink" fallback:body];
    title = [self customThemeColor:@"chrome-ink" fallback:title];
    accent = [self customThemeColor:@"chrome-accent" fallback:accent];
    for (NSView *view in @[self.window.contentView, self.headerView, self.modeToolbar, self.pagePathBar]) {
        view.wantsLayer = YES;
        view.layer.backgroundColor = (view == self.window.contentView ? canvas : surface).CGColor;
    }
    NSColor *sidebarColor = self.themeMode == 5 ? [self colorWithHex:0xF5F5F0] : surface;
    if (self.themeMode == 7 || un8 || self.themeMode == AgentThemeClassic || self.themeMode == AgentThemeGarden || self.themeMode == AgentThemeChief) sidebarColor = canvas;
    if (self.themeMode == AgentThemeNotionDark) sidebarColor = canvas;
    if (self.themeMode == 8) sidebarColor = [self colorWithHex:0xEEEDE7];
    sidebarColor = [self customThemeColor:@"sidebar" fallback:sidebarColor];
    self.vaultSidebar.layer.backgroundColor = sidebarColor.CGColor;
    self.vaultOutline.backgroundColor = sidebarColor;
    self.tabSurface = sidebarColor;
    [self syncWorkspaceSettings];
    self.tabScroll.drawsBackground = YES;
    self.tabScroll.backgroundColor = sidebarColor;
    self.vaultLabel.textColor = title;
    self.pageInk = body;
    self.pageAccent = self.themeMode == 1 ? body : accent;
    self.pageSelectionColor = [surface blendedColorWithFraction:0.17 ofColor:accent] ?: surface;
    if (self.themeMode == 7) self.pageSelectionColor = [self colorWithHex:0xE7E5F2];
    if (self.themeMode == 8) self.pageSelectionColor = [self colorWithHex:0xE5E3D8];
    if (un8) self.pageSelectionColor = [self colorWithHex:un8Dark ? 0x2B224D : 0xEFEDFB];
    [self refreshDocumentTabs];
    self.pagesHeading.textColor = body;
    self.workspacePicker.contentTintColor = accent;
    self.navigationSelector.selectedSegmentBezelColor = accent;
    self.navigationSelector.khesht = evening;
    [self.navigationSelector setNeedsDisplay:YES];
    self.pagePathState = nil;
    [self refreshPagePath];
    [self reloadVault];
    self.editor.backgroundColor = editorSurface;
    [self applyDocumentDirection];
    self.editor.textColor = editorInk;
    self.fileLabel.textColor = title;
    self.statusLabel.textColor = body;
    self.slashHint.textColor = body;
    self.themePopup.contentTintColor = accent;
    self.directionPopup.contentTintColor = accent;
    [self.themePopup selectItemWithTag:self.themeMode];
    [self updateQuickTypographyChecks:self.themePopup.menu];
    [self updateQuickTypographyChecks:self.settingsTheme.menu];
    [self.directionPopup selectItemAtIndex:self.directionMode];
    self.modeSelector.selectedSegmentBezelColor = accent;
    ((AgentModeControl *)self.modeSelector).khesht = evening;
    self.modeSelector.focusRingType = evening ? NSFocusRingTypeNone : NSFocusRingTypeDefault;
    [self.modeSelector setNeedsDisplay:YES];
    self.saveButton.bezelColor = accent;
    self.saveButton.contentTintColor = un8Dark ? [self colorWithHex:0x241843] : (evening ? [self colorWithHex:0x181A15] : NSColor.whiteColor);
    for (NSView *view in self.headerView.arrangedSubviews) {
        if ([view isKindOfClass:NSButton.class] && view != self.saveButton) ((NSButton *)view).contentTintColor = accent;
    }
    self.wrapCodeButton.contentTintColor = accent;
    for (NSStackView *picker in @[self.modeToolbarControls[AgentWorkspaceThemePicker - AgentWorkspaceModeSelector],
                                  self.modeToolbarControls[AgentWorkspaceDirectionPicker - AgentWorkspaceModeSelector]]) {
        ((NSTextField *)picker.arrangedSubviews.firstObject).textColor = body;
    }
    for (NSView *view in self.toolsView.arrangedSubviews) {
        if ([view isKindOfClass:NSButton.class]) ((NSButton *)view).contentTintColor = accent;
        if ([view isKindOfClass:NSTextField.class] && view != self.slashHint) ((NSTextField *)view).textColor = body;
    }
    [self applyDocumentDirection];
}

- (void)populateEditorThemes:(NSPopUpButton *)picker {
    NSArray *titles = self.builtInThemeNames;
    NSArray *groups = @[@[@"Light", @[@0,@5,@6,@7,@8,@9,@11,@12,@13,@15,@16,@18]],
                        @[@"Dark", @[@1,@2,@3,@4,@10,@14,@17,@19,@20]]];
    for (NSArray *group in groups) {
        NSMenuItem *heading = [NSMenuItem sectionHeaderWithTitle:group[0]];
        heading.tag = -1;
        [picker.menu addItem:heading];
        for (NSNumber *item in group[1]) {
            [picker addItemWithTitle:titles[item.unsignedIntegerValue]];
            picker.lastItem.tag = item.integerValue;
        }
    }
    [self appendQuickTypographyMenus:picker.menu];
    [picker selectItemWithTag:0];
}

- (void)changeTheme:(NSPopUpButton *)sender {
    NSInteger theme = sender.selectedTag;
    if (theme < 0 || theme > AgentThemeNotionDark) return;
    [self flushPreviewThen:^{
        self.themeMode = theme;
        [self.themePopup selectItemWithTag:theme];
        [NSUserDefaults.standardUserDefaults removeObjectForKey:AgentMDActiveThemeKey];
        [NSUserDefaults.standardUserDefaults setInteger:theme forKey:@"AgentMD.theme"];
        [self applyTheme];
        [self updatePreview];
    }];
}

- (BOOL)documentIsRTL {
    if (self.directionMode == 1) return YES;
    if (self.directionMode == 2) return NO;
    return [(self.renderMarkdown ?: self.editor.string) rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\u0600\u0601\u0602\u0603\u0604\u0605\u0606\u0607\u0608\u0609\u060A\u060B\u060C\u060D\u060E\u060F\u0610\u0611\u0612\u0613\u0614\u0615\u0616\u0617\u0618\u0619\u061A\u061B\u061C\u061D\u061E\u061F\u0620\u0621\u0622\u0623\u0624\u0625\u0626\u0627\u0628\u0629\u062A\u062B\u062C\u062D\u062E\u062F\u0630\u0631\u0632\u0633\u0634\u0635\u0636\u0637\u0638\u0639\u063A\u063B\u063C\u063D\u063E\u063F\u0640\u0641\u0642\u0643\u0644\u0645\u0646\u0647\u0648\u0649\u064A\u067E\u0686\u0698\u06AF\u06CC\u06F0\u06F9"]].location != NSNotFound;
}

- (NSString *)documentLanguage {
    if (self.directionMode == 1) return @"fa";
    return [self documentIsRTL] ? @"fa" : @"en";
}

- (void)applyDocumentDirection {
    BOOL rtl = [self documentIsRTL];
    self.editor.baseWritingDirection = rtl ? NSWritingDirectionRightToLeft : NSWritingDirectionLeftToRight;
    self.editor.alignment = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
    NSString *persianFont = (self.themeMode == AgentThemeUn8Light || self.themeMode == AgentThemeUn8Dark) ? @"AzarMehr-DS3Regular" : @"AzarMehr-DS2";
    NSFont *font = rtl ? [NSFont fontWithName:persianFont size:16] : [NSFont fontWithName:@"Cascadia Code" size:14];
    if (self.themeMode == AgentThemeEasyRead || self.themeMode == AgentThemeEasyReadDark) font = [NSFont systemFontOfSize:20];
    self.editor.font = font ?: (rtl ? [NSFont systemFontOfSize:16] : [NSFont monospacedSystemFontOfSize:14 weight:NSFontWeightRegular]);
}

- (void)changeDirection:(NSPopUpButton *)sender {
    self.directionMode = sender.indexOfSelectedItem;
    [NSUserDefaults.standardUserDefaults setInteger:self.directionMode forKey:@"AgentMD.textDirection"];
    [self.directionPopup selectItemAtIndex:self.directionMode];
    [self syncWorkspaceSettings];
    [self applyDocumentDirection];
    [self updatePreview];
}

- (NSString *)previewThemeCSS {
    if (self.themeMode == AgentThemeNotionDark) return @"body:focus{outline:none}";
    if (self.themeMode == 3) return @"body{background:#0F172A;color:#E2E8F0;font-family:'Inter Local',Inter,sans-serif}h1,h2,h3,h4,a{color:#38BDF8}h1,h2,h3,h4{font-family:'Fraunces Local',Georgia,serif;font-weight:400}code,pre,blockquote,th{background:#1E293B;color:#E2E8F0}td,th{border-color:#334155}th,.copy-code{color:#7DD3FC}body:focus{outline:none}";
    if (self.themeMode == 2) return @"body{background:#151515;color:#EEEAE5;font-family:'Inter Local',Inter,-apple-system,sans-serif}h1,h2,h3,h4{color:#D86A48;font-family:'Fraunces Local',Georgia,serif;font-weight:400}a{color:#D86A48}code{background:#8D4A35;color:#F7E6DE;font-weight:400}blockquote{background:#211F1D;border-color:#D86A48;color:#EEEAE5}pre{background:#251B18;border-color:#8D4A35;color:#F2D5C9}pre.language-json{background:#202D25;border-color:#3E5848;color:#F2EFEA}th{color:#D86A48;background:#24211F}td,th{border-color:transparent}.copy-code{color:#D86A48;border-color:#8D4A35;background:#211F1D}.notion-table td,.notion-table th{background:#191919}.notion-table th{background:#24211F}.notion-table table{border-color:transparent}.table-add-glyph{background:#191919;border-color:#8D4A35;color:#D86A48}.add-row:hover .table-add-glyph,.add-column:hover .table-add-glyph{background:#24211F;border-color:#D86A48}body:focus{outline:none}";
    if (self.darkMode) return @"body{background:#1F1D24;color:#F4EEF5;font-family:'Inter Local',Inter,-apple-system,sans-serif}h1,h2,h3,h4{color:#866C8D;font-family:'Fraunces Local',Georgia,serif;font-weight:400}a{color:#B99DC2}code{background:#866C8D;color:#FFF8FF;font-weight:400}blockquote{background:#2C2630;border-color:#866C8D;color:#F4EEF5}pre{background:#24202A;border-color:#866C8D;color:#F4EEF5}pre.language-json{background:#302539;border-color:#866C8D;color:#FFF8FF}th{color:#866C8D;background:#2C2630}td,th{border-color:transparent}.copy-code{color:#866C8D;border-color:#866C8D;background:#2C2630}.notion-table td,.notion-table th{background:#1F1D24}.notion-table th{background:#2C2630}.notion-table table{border-color:transparent}.table-add-glyph{background:#1F1D24;border-color:#866C8D;color:#866C8D}.add-row:hover .table-add-glyph,.add-column:hover .table-add-glyph{background:#2C2630;border-color:#866C8D}body:focus{outline:none}";
    return @"body{background:#F9F8F3;color:#75736A;font-family:Inter,-apple-system,sans-serif}h1,h2,h3,h4{color:#00A693;font-family:'Fraunces Local',Georgia,serif;font-weight:400}a{color:#185F53;text-decoration-color:#B39122}code{background:#E6ECD8;color:#00A693;font-weight:400}blockquote{background:#F8EFE3;border-color:#B39122;color:#75736A}pre{background:#FBFAF6;border-color:#D1CDBF;color:#75736A}pre.language-json{background:#183B29;border-color:#183B29;color:#FFFFFF}th{color:#00A693;background:#F2F2F0}td,th{border-color:#D1CDBF}.copy-code{color:#185F53;border-color:#D1CDBF;background:#FFFFFF}.notion-table{position:relative;margin:18px 0;padding:0 0 35px}.table-grid{position:relative;width:100%%}.notion-table table{margin:0;width:100%%;border:1px solid #D1CDBF}.notion-table td,.notion-table th{min-height:42px;border:1px solid #D1CDBF;background:#F9F8F3}.notion-table th{background:#F2F2F0}.add-row,.add-column{display:flex;align-items:center;justify-content:center;position:absolute;opacity:0;border:1px solid #D1CDBF;border-radius:9px;background:#FBFAF6;color:#185F53;font-size:22px;cursor:pointer;transition:opacity 120ms ease,border-color 120ms ease}.add-column{top:0;bottom:0;left:calc(100%% + 9px);width:34px}.add-row{top:calc(100%% + 9px);left:0;width:100%%;height:26px}.add-row:hover,.add-column:hover,.add-row:focus,.add-column:focus{opacity:1;border-color:#B39122}.notion-table:focus-within .add-row,.notion-table:focus-within .add-column{opacity:1}body:focus{outline:none}";
}

- (void)controlTextDidEndEditing:(NSNotification *)notification {
    if (notification.object != self.fileLabel) return;
    NSString *name = [self normalizedFilename:self.fileLabel.stringValue];
    if (!self.fileURL) { self.fileLabel.stringValue = name; self.window.title = name; [self refreshDocumentTabs]; [self updatePreview]; return; }
    NSURL *destination = [self.fileURL.URLByDeletingLastPathComponent URLByAppendingPathComponent:name];
    if ([destination.path isEqualToString:self.fileURL.path]) { self.fileLabel.stringValue = name; return; }
    if ([NSFileManager.defaultManager fileExistsAtPath:destination.path]) {
        [self showError:@"A file with that name already exists in this folder."];
        self.fileLabel.stringValue = self.fileURL.lastPathComponent;
        return;
    }
    NSError *error = nil;
    if (![NSFileManager.defaultManager moveItemAtURL:self.fileURL toURL:destination error:&error]) {
        [self showError:error.localizedDescription ?: @"The file could not be renamed."];
        self.fileLabel.stringValue = self.fileURL.lastPathComponent;
        return;
    }
    NSURL *previousURL = self.fileURL;
    self.fileURL = destination;
    [self trackDocumentTab:destination replacing:previousURL];
    self.fileLabel.stringValue = destination.lastPathComponent;
    self.window.title = destination.lastPathComponent;
    [self updateStatus:@"Renamed"];
    [self updatePreview];
    if ([self isURLInVault:destination]) [self reloadVault];
}

- (void)setDefaultFileHandler:(id)sender {
    NSURL *app = NSBundle.mainBundle.bundleURL;
    for (NSString *identifier in @[@"net.daringfireball.markdown", @"com.agentmark.viewer.mermaid"]) {
        UTType *type = [UTType typeWithIdentifier:identifier];
        if (!type) { [self showError:@"Reinstall Agent MD in Applications, then try again."]; return; }
        [NSWorkspace.sharedWorkspace setDefaultApplicationAtURL:app toOpenContentType:type completionHandler:^(NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error) [self showError:error.localizedDescription];
                else [self updateStatus:@"Default file app updated"];
            });
        }];
    }
}
- (void)changeMode:(NSSegmentedControl *)sender {
    [self selectEditorMode:sender.selectedSegment];
}

- (void)chooseEditorMode:(NSMenuItem *)sender {
    [self selectEditorMode:sender.tag];
}

- (void)selectEditorMode:(NSInteger)requestedMode {
    if (requestedMode == 2 && [self isJSONDocument]) { self.modeSelector.selectedSegment = self.mode; return; }
    if (requestedMode == self.mode) return;
    [self flushPreviewThen:^{
        self.mode = requestedMode;
        self.slashMenuVisible = NO;
        self.slashRange = NSMakeRange(NSNotFound, 0);
        [self applyWorkspaceMode];
        [self updatePreview];
    }];
}
- (void)insertMermaidCanvas:(id)sender {
    if ([self usesPortableMarkdown]) return;
    if ([self isFeatureDocument] || [self isJSONDocument]) { [self showError:@"Create a Markdown note to add a canvas."]; return; }
    [self flushPreviewThen:^{
        self.mode = 0; self.modeSelector.selectedSegment = 0; [self applyWorkspaceMode];
        NSRange range = self.editor.selectedRange;
        NSString *canvas = @"\n\n```mermaid\nflowchart LR\n  A[Start] --> B[Next step]\n```\n\n";
        [self.editor insertText:canvas replacementRange:NSMakeRange(NSMaxRange(range), 0)];
        [self updatePreview];
    }];
}
- (NSString *)previewDocument:(NSString *)html mode:(NSInteger)mode generation:(NSUInteger)generation {
    NSData *sourceData = [NSJSONSerialization dataWithJSONObject:@[self.renderMarkdown ?: self.editor.string] options:0 error:nil];
    NSString *sourceJSON = [[[NSString alloc] initWithData:sourceData encoding:NSUTF8StringEncoding] stringByReplacingOccurrencesOfString:@"<" withString:@"\\u003c"];
    NSMutableString *head = [NSMutableString stringWithString:@"<link rel='stylesheet' href='workspace.css'><link rel='stylesheet' href='json-grid.css'>"];
    if ((self.themeMode == AgentThemeUn8Light || self.themeMode == AgentThemeUn8Dark)) {
        [head appendString:@"<link rel='stylesheet' href='un8.css'>"];
    }
    [head appendString:self.activeCustomThemeStyle];
    [head appendFormat:@"<script type='application/json' id='agentmd-source'>%@</script>", sourceJSON];
    // Keep application assets outside the editable body. The HTML parser moves
    // scripts written after </body> back into the body.
    NSArray<NSString *> *editorScripts = [self isFeatureDocument] ? @[@"preview-editor.js"] :
        @[@"canvas-navigation.js", @"vendor/mermaid.min.js", @"vendor/temml.min.js", @"preview-editor.js"];
    NSArray<NSString *> *tools = @[@"json-table.js", @"canvas-geometry.js", @"canvas-shapes.js",
                                  @"canvas-editor.js", @"sequence-editor.js", @"canvas-export.js"];
    for (NSString *script in [editorScripts arrayByAddingObjectsFromArray:tools]) {
        [head appendFormat:@"<script defer src='%@'></script>", script];
    }
    NSMutableString *attributes = [NSMutableString stringWithFormat:@" data-preview-generation='%lu'", (unsigned long)generation];
    if (self.activeCustomTheme || self.effectiveThemeOverrides.count) [attributes appendString:@" id='agentmd-custom-theme'"];
    NSColor *accent = self.renderMarkdown ? nil : [NSColor.controlAccentColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if (accent) [attributes appendFormat:@" style='--system-accent:rgb(%.0f,%.0f,%.0f)'", accent.redComponent * 255, accent.greenComponent * 255, accent.blueComponent * 255];
    NSMutableString *document = [html mutableCopy];
    [document insertString:attributes atIndex:NSMaxRange([html rangeOfString:@"<body"])];
    [document insertString:head atIndex:[html rangeOfString:@"</head>"].location];
    return document;
}
- (void)loadPreviewHTML:(NSString *)html {
    [self stopReadAloud:nil];
    if (self.canvasFullscreen) {
        [self exitCanvasFullscreen];
        [self restoreCanvasWorkspace];
    }
    NSString *key = self.fileURL.path ?: @"untitled";
    BOOL sameDocument = [key isEqualToString:self.previewDocumentKey];
    self.previewDocumentKey = key;
    NSUInteger generation = ++self.previewGeneration;
    NSString *document = [self previewDocument:html mode:self.mode generation:generation];
    [self.preview evaluateJavaScript:@"window.agentMDViewState?.() ?? null" completionHandler:^(id state, NSError *error) {
        if (generation != self.previewGeneration) return;
        NSMutableDictionary *viewState = sameDocument && [state isKindOfClass:NSDictionary.class] ? [state mutableCopy] : nil;
        if (viewState && self.mode == 0 && self.window.firstResponder == self.editor) viewState[@"sourceLocation"] = @(self.editor.selectedRange.location);
        self.previewState = viewState;
        [self.preview loadHTMLString:document baseURL:NSBundle.mainBundle.resourceURL];
    }];
}
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (webView==self.preview) [webView callAsyncJavaScript:@"window.agentMDInstalledAgents=agents" arguments:@{@"agents":self.availableAssistants} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
    if (webView == self.linkedJSONWindow.contentView) { [self loadLinkedJSON]; return; }
    if (webView == self.projectBoardWeb) { [self refreshProjectBoard]; return; }
    if (webView == self.mcpGuideWeb) { [self syncMCPGuideTheme]; return; }
    if (webView == self.exportPreview) { [self captureExportPreview]; return; }
    if (!self.previewState) return;
    NSData *data = [NSJSONSerialization dataWithJSONObject:self.previewState options:0 error:nil];
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    [webView evaluateJavaScript:[NSString stringWithFormat:@"window.agentMDRestoreView?.(%@)", json] completionHandler:nil];
}
- (void)applyWorkspaceMode {
    if (self.canvasFullscreen) return;
    BOOL reading=self.mode==1;
    for (NSView *view in self.headerView.arrangedSubviews) {
        if (view == self.headerSpacer) continue;
        if (view == self.agentButton) { view.hidden=[self workspaceItemHidden:AgentWorkspaceDocumentControls]; continue; }
        view.hidden = view == self.readAloudControls
            ? !reading || [self workspaceItemHidden:AgentWorkspaceReadAloud]
            : reading || [self workspaceItemHidden:AgentWorkspaceDocumentControls] ||
                ([view isKindOfClass:NSButton.class] && ((NSButton *)view).action == @selector(insertMermaidCanvas:) && [self usesPortableMarkdown]);
    }
    if (!reading && (self.readUtterance || self.naturalActive)) [self stopReadAloud:nil];
    self.toolsView.hidden = reading || [self workspaceItemHidden:AgentWorkspaceTools];
    BOOL hasVisibleControls = !self.toolsView.hidden;
    for (NSUInteger index = 0; index < self.modeToolbarControls.count; index++) {
        NSView *control = self.modeToolbarControls[index];
        control.hidden = [self workspaceItemHidden:AgentWorkspaceModeSelector + index];
        hasVisibleControls |= !control.hidden;
    }
    self.modeSelector.selectedSegment = self.mode;
    self.modeToolbar.hidden = !hasVisibleControls;
    self.toolsHeight.constant = hasVisibleControls ? self.normalToolsHeight : 0;
    self.pagePathBar.hidden = reading || !self.modernNavigation || [self workspaceItemHidden:AgentWorkspaceBreadcrumbs];
    self.pagePath.hidden = self.pagePathBar.hidden;
    self.pagePathHeight.constant = self.pagePathBar.hidden ? 0 : 30;
    BOOL showHeader = reading ? !self.readAloudControls.hidden : ![self workspaceItemHidden:AgentWorkspaceDocumentControls];
    self.headerView.hidden = !showHeader;
    self.headerView.edgeInsets = NSEdgeInsetsMake(reading ? 8 : 12, 20, reading ? 8 : 12, 20);
    self.headerHeightConstraint.constant = showHeader ? (reading ? 44 : self.normalHeaderHeight) : 0;
    self.vaultSidebar.hidden=reading || !self.vaultSidebarRequestedVisible || ![self canShowSidebar];
    [self syncWorkspaceSettings];
    self.window.minSize=NSMakeSize(!self.vaultSidebar.hidden?1020:760,520);
    if(!self.vaultSidebar.hidden && NSWidth(self.window.frame)<1020){NSRect frame=self.window.frame;frame.size.width=1020;[self.window setFrame:frame display:YES];}
    for(NSNumber *kind in @[@(NSWindowCloseButton),@(NSWindowMiniaturizeButton),@(NSWindowZoomButton)]) [self.window standardWindowButton:kind.integerValue].hidden=reading;
    self.window.titleVisibility=reading?NSWindowTitleHidden:NSWindowTitleVisible;
    NSView *editorView = self.editor.enclosingScrollView;
    [self.window.contentView layoutSubtreeIfNeeded];
    NSRect bounds = self.documentView.bounds;
    if (self.mode == 0) {
        BOOL returningToEditing = self.preview.superview != self.splitView;
        if (returningToEditing) {
            [NSLayoutConstraint deactivateConstraints:self.readingConstraints];
            self.readingConstraints = nil;
            [self.preview removeFromSuperview];
            self.preview.translatesAutoresizingMaskIntoConstraints = YES;
            [self.splitView addArrangedSubview:self.preview];
        }
        self.splitView.hidden = NO;
        editorView.hidden = NO;
        self.splitView.frame = bounds;
        self.preview.autoresizingMask = NSViewNotSizable;
        [self.splitView adjustSubviews];
        if (returningToEditing || NSWidth(editorView.frame) <= 0) {
            [self.splitView setPosition:floor((NSWidth(bounds) - self.splitView.dividerThickness) / 2.0) ofDividerAtIndex:0];
        }
    } else {
        self.splitView.hidden = YES;
        editorView.hidden = YES;
        if (self.preview.superview != self.documentView) {
            [self.preview removeFromSuperview];
            [self.splitView adjustSubviews];
            self.preview.translatesAutoresizingMaskIntoConstraints = NO;
            [self.documentView addSubview:self.preview];
            self.readingConstraints = @[
                [self.preview.leadingAnchor constraintEqualToAnchor:self.documentView.leadingAnchor],
                [self.preview.trailingAnchor constraintEqualToAnchor:self.documentView.trailingAnchor],
                [self.preview.topAnchor constraintEqualToAnchor:self.documentView.topAnchor],
                [self.preview.bottomAnchor constraintEqualToAnchor:self.documentView.bottomAnchor]
            ];
            [NSLayoutConstraint activateConstraints:self.readingConstraints];
        }
        self.preview.autoresizingMask = NSViewNotSizable;
        NSResponder *responder = self.window.firstResponder;
        if ([responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:editorView]) [self.window makeFirstResponder:self.preview];
    }
    self.preview.hidden = NO;
    [self.window.contentView layoutSubtreeIfNeeded];
    [self.documentView setNeedsDisplay:YES];
}
- (void)enterCanvasFullscreen {
    if (self.canvasFullscreen) return;
    self.canvasFullscreen = YES;
    self.canvasOwnsFullscreen = !(self.window.styleMask & NSWindowStyleMaskFullScreen);
    self.canvasDividerFraction = NSWidth(self.editor.enclosingScrollView.frame) / MAX(1, NSWidth(self.splitView.bounds) - self.splitView.dividerThickness);
    [NSLayoutConstraint deactivateConstraints:self.readingConstraints];
    self.readingConstraints = nil;
    [self.preview removeFromSuperview];
    NSView *root = self.window.contentView;
    self.preview.translatesAutoresizingMaskIntoConstraints = YES;
    self.preview.frame = root.bounds;
    self.preview.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [root addSubview:self.preview positioned:NSWindowAbove relativeTo:nil];
    [self.window makeFirstResponder:self.preview];
    if (self.canvasOwnsFullscreen) [self.window toggleFullScreen:nil];
}
- (void)restoreCanvasWorkspace {
    if (!self.canvasFullscreen) return;
    self.canvasFullscreen = NO;
    [self applyWorkspaceMode];
    if (self.mode == 0 && self.canvasDividerFraction > 0 && self.canvasDividerFraction < 1) {
        [self.splitView setPosition:self.canvasDividerFraction * (NSWidth(self.splitView.bounds) - self.splitView.dividerThickness) ofDividerAtIndex:0];
    }
    [self.window makeFirstResponder:self.preview];
    [self.preview evaluateJavaScript:@"window.agentMDExitCanvasFullscreen?.()" completionHandler:nil];
}
- (void)exitCanvasFullscreen {
    if (!self.canvasFullscreen) return;
    if (self.canvasOwnsFullscreen && (self.window.styleMask & NSWindowStyleMaskFullScreen)) [self.window toggleFullScreen:nil];
    else [self restoreCanvasWorkspace];
}
- (void)windowDidExitFullScreen:(NSNotification *)notification { [self restoreCanvasWorkspace]; }
- (void)windowDidFailToEnterFullScreen:(NSWindow *)window { [self restoreCanvasWorkspace]; }
- (void)toggleWrap:(NSButton *)sender {
    BOOL wrap = sender.state == NSControlStateValueOn;
    [self flushPreviewThen:^{
        self.codeWrap = wrap;
        [NSUserDefaults.standardUserDefaults setBool:wrap forKey:@"AgentMD.wrapCode"];
        self.wrapCodeButton.state = wrap;
        [self syncWorkspaceSettings];
        [self updatePreview];
    }];
}

- (void)openPanel:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedFileTypes = @[@"md", @"markdown", @"mmd", @"feature", @"json"];
    panel.allowsMultipleSelection = YES; panel.canChooseDirectories = NO;
    if ([panel runModal] == NSModalResponseOK) [self flushPreviewThen:^{ [self openDocumentURLs:panel.URLs]; }];
}
- (BOOL)openURL:(NSURL *)url { return [self openURL:url skipConfirmation:NO]; }
- (BOOL)openURL:(NSURL *)url skipConfirmation:(BOOL)skipConfirmation {
    if (!self.editor) {
        if (!self.pendingDocumentURLs) self.pendingDocumentURLs = [NSMutableArray array];
        [self.pendingDocumentURLs addObject:url];
        return YES;
    }
    if (![@[@"md", @"markdown", @"mmd", @"feature", @"json"] containsObject:url.pathExtension.lowercaseString]) {
        [self showError:@"Open a Markdown, Mermaid, Gherkin, or JSON file."];
        return NO;
    }
    BOOL sameDocument = [self.fileURL.standardizedURL isEqual:url.standardizedURL];
    if (sameDocument && ![self.editor.string isEqualToString:self.lastSavedText]) {
        [self followDocumentVault];
        [self revealOpenVaultFile];
        return YES;
    }
    NSError *error = nil;
    NSString *contents = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:&error];
    if (!contents) { [self showError:error.localizedDescription ?: @"Could not open the document."]; return NO; }
    if (sameDocument && [contents isEqualToString:self.lastSavedText]) {
        [self followDocumentVault];
        [self revealOpenVaultFile];
        return YES;
    }
    if (!skipConfirmation && ![self prepareForDocumentSwitch]) return NO;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autosave) object:nil];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updatePreview) object:nil];
    self.lastSavedText = contents;
    self.untitledTab = NO;
    [self clearDraftLocation];
    self.fileURL = url;
    self.editor.string = contents;
    self.window.title = url.lastPathComponent;
    [self followDocumentVault];
    [self rememberRecentPage:url];
    if ([self isJSONDocument] && self.mode == 2) {
        self.mode = 0;
        [self applyWorkspaceMode];
    }
    [self.editor.undoManager removeAllActionsWithTarget:self.editor];
    [self trackDocumentTab:url replacing:nil];
    [self applyDocumentDirection];
    [self updateStatus:@"Ready"]; [self updatePreview];
    [self revealOpenVaultFile];
    [self.window makeFirstResponder:self.mode == 0 ? self.editor : self.preview];
    return YES;
}
- (void)reloadFromDisk:(id)sender {
    if (!self.fileURL) return;
    [self flushPreviewThen:^{
        if (![self.editor.string isEqualToString:self.lastSavedText]) {
            [self showError:@"Save your edits before reloading. If the file changed on disk, use Save As to keep a separate copy."];
            return;
        }
        [self openURL:self.fileURL];
    }];
}
- (void)save:(id)sender {
    [self flushPreviewThen:^{ [self finishSave]; }];
}
- (void)flushPreviewThen:(void (^)(void))completion {
    [self flushPreviewThen:completion ifPreviewChanged:nil];
}
- (void)flushPreviewThen:(void (^)(void))completion ifPreviewChanged:(void (^)(void))changed {
    NSUInteger generation = self.previewGeneration;
    NSString *script = [NSString stringWithFormat:@"Number(document.body?.dataset.previewGeneration) === %lu ? (window.agentMDFlush?.() ?? null) : null", (unsigned long)generation];
    [self.preview evaluateJavaScript:script completionHandler:^(id result, NSError *error) {
        if (generation != self.previewGeneration) {
            if (changed) changed();
            return;
        }
        if ([result isKindOfClass:NSDictionary.class]) {
            [self applyLiveMarkdown:result[@"markdown"]];
            for (NSDictionary *edit in result[@"diagrams"]) [self applyMermaidEdit:edit];
        }
        completion();
    }];
}
- (NSString *)draftHeadingName {
    if ([@[@"mmd", @"json"] containsObject:self.draftExtension ?: @"md"]) return nil;
    NSString *source = [self.editor.string stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    NSArray<NSString *> *lines = [source componentsSeparatedByString:@"\n"];
    NSUInteger headingLine = 0;
    while (headingLine < lines.count && ![lines[headingLine] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length) headingLine++;
    if (headingLine == lines.count) return nil;
    NSString *first = lines[headingLine];
    NSRegularExpression *pattern = [NSRegularExpression regularExpressionWithPattern:
        [self.draftExtension isEqualToString:@"feature"] ? @"^Feature:[ \\t]*(.+)$" : @"^ {0,3}#{1,6}[ \\t]+(.+?)(?:[ \\t]+#+)?$" options:0 error:NULL];
    NSTextCheckingResult *match = [pattern firstMatchInString:first options:0 range:NSMakeRange(0, first.length)];
    NSString *title = match ? [first substringWithRange:[match rangeAtIndex:1]] : nil;
    if (!title && headingLine + 1 < lines.count && ![first hasPrefix:@"    "] && ![first hasPrefix:@"\t"] && [lines[headingLine + 1] rangeOfString:@"^ {0,3}(?:=+|-+)[ \\t]*$" options:NSRegularExpressionSearch].location == 0 &&
        ![first hasPrefix:@"#"] && ![first hasPrefix:@"```"]) title = first;
    if (!title.length) return nil;
    NSMutableCharacterSet *invalid = [NSCharacterSet.controlCharacterSet mutableCopy];
    [invalid addCharactersInString:@"/:"];
    title = [[title componentsSeparatedByCharactersInSet:invalid] componentsJoinedByString:@" "];
    title = [title stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" .\t"]];
    while ([title lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 220) {
        title = [title substringToIndex:[title rangeOfComposedCharacterSequenceAtIndex:title.length - 1].location];
    }
    return title.length ? title : nil;
}
- (void)finishSave {
    if (self.fileURL) { [self writeToURL:self.fileURL]; return; }
    NSString *name = [self draftHeadingName];
    NSURL *directory = self.draftDirectory;
    if (name.length && directory) {
        NSString *extension = self.draftExtension ?: @"md";
        if ([name.pathExtension.lowercaseString isEqualToString:extension]) name = name.stringByDeletingPathExtension;
        for (NSUInteger number = 1; number < 10000; number++) {
            NSString *stem = number == 1 ? name : [NSString stringWithFormat:@"%@ %lu", name, (unsigned long)number];
            NSURL *url = [directory URLByAppendingPathComponent:[stem stringByAppendingPathExtension:extension]];
            NSError *error = nil;
            if ([self saveNewDraftToURL:url error:&error]) return;
            if (error.code == NSFileWriteFileExistsError && [error.domain isEqualToString:NSCocoaErrorDomain]) continue;
            [self showSaveError:error.localizedDescription ?: @"Could not save this draft."];
            return;
        }
    }
    if (!directory) { [self presentSavePanel]; return; }
    NSString *extension = self.draftExtension ?: @"md";
    NSString *entered = [self requestedVaultName:@"Name this file" suggested:[@"Untitled" stringByAppendingPathExtension:extension]];
    if (!entered) return;
    if (![entered.pathExtension.lowercaseString isEqualToString:extension]) entered = [entered stringByAppendingPathExtension:extension];
    NSError *error = nil;
    if (![self saveNewDraftToURL:[directory URLByAppendingPathComponent:entered] error:&error]) [self showError:error.localizedDescription];
}
- (BOOL)saveNewDraftToURL:(NSURL *)url error:(NSError **)error {
    NSFileManager *files = NSFileManager.defaultManager;
    if (self.draftParent && ![self resourceURL:url isInside:self.draftDirectory]) {
        if (error) *error = [self resourceError:@"Save this draft in its selected folder."];
        return NO;
    }
    NSString *source = self.editor.string;
    NSURL *parent = self.draftParent;
    NSString *revision = self.draftParentRevision;
    if (parent) {
        NSString *current = [NSString stringWithContentsOfURL:parent encoding:NSUTF8StringEncoding error:error];
        if (!current || ![current isEqualToString:revision]) {
            if (error && current) *error = [self resourceError:@"The parent changed on disk. Keep the draft and reopen the parent before adding a subpage."];
            return NO;
        }
        if (![files createDirectoryAtURL:self.draftDirectory withIntermediateDirectories:YES attributes:nil error:error]) return NO;
        NSURL *support = [files URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:error];
        NSURL *history = [support URLByAppendingPathComponent:@"AgentMD/History" isDirectory:YES];
        if (!history || ![files createDirectoryAtURL:history withIntermediateDirectories:YES attributes:nil error:error]) return NO;
        NSString *backup = [NSString stringWithFormat:@"%@-%@", NSUUID.UUID.UUIDString, parent.lastPathComponent];
        if (![files copyItemAtURL:parent toURL:[history URLByAppendingPathComponent:backup] error:error]) return NO;
    }
    if (![[source dataUsingEncoding:NSUTF8StringEncoding] writeToURL:url options:NSDataWritingWithoutOverwriting error:error]) return NO;
    if (parent) {
        NSString *relative = [url.URLByDeletingLastPathComponent.lastPathComponent stringByAppendingPathComponent:url.lastPathComponent];
        NSString *append = [NSString stringWithFormat:@"%@[%@](%@)\n", [revision hasSuffix:@"\n\n"] ? @"" : [revision hasSuffix:@"\n"] ? @"\n" : @"\n\n",
            [self markdownLabel:url.lastPathComponent.stringByDeletingPathExtension], [self encodedResourcePath:relative]];
        NSString *current = [NSString stringWithContentsOfURL:parent encoding:NSUTF8StringEncoding error:NULL];
        if (![current isEqualToString:revision] || ![[revision stringByAppendingString:append] writeToURL:parent atomically:YES encoding:NSUTF8StringEncoding error:error]) {
            [files removeItemAtURL:url error:NULL];
            if (error && !*error) *error = [self resourceError:@"The parent changed before its subpage link could be added."];
            return NO;
        }
    }
    self.untitledTab = NO;
    self.fileURL = url;
    [self clearDraftLocation];
    self.lastSavedText = source;
    self.window.title = url.lastPathComponent;
    [self trackDocumentTab:url replacing:nil];
    [self rememberRecentPage:url];
    [self updateStatus:@"Saved"];
    [self reloadVault];
    [self revealOpenVaultFile];
    [self updatePreview];
    return YES;
}
- (void)saveAs:(id)sender {
    NSResponder *responder = self.window.firstResponder;
    if ([responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:self.preview]) {
        [self flushPreviewThen:^{ [self presentSavePanel]; }];
    } else [self presentSavePanel];
}
- (void)presentSavePanel {
    NSSavePanel *panel = [NSSavePanel savePanel];
    NSString *extension = self.draftExtension;
    NSArray *extensions = extension ? @[extension] : @[@"md", @"markdown", @"mmd", @"feature", @"json"];
    NSMutableArray *types = [NSMutableArray array];
    for (NSString *suffix in extensions) [types addObject:[UTType typeWithFilenameExtension:suffix conformingToType:UTTypePlainText]];
    panel.allowedContentTypes = types;
    panel.directoryURL = self.draftDirectory;
    NSString *heading = [self draftHeadingName];
    panel.nameFieldStringValue = self.fileURL.lastPathComponent ?: (heading.length
        ? [heading stringByAppendingPathExtension:extension ?: @"md"] : [self normalizedFilename:self.fileLabel.stringValue]);
    if ([panel runModal] != NSModalResponseOK) return;
    if (self.fileURL) { [self writeToURL:panel.URL]; return; }
    NSError *error = nil;
    if (![self saveNewDraftToURL:panel.URL error:&error]) [self showError:error.localizedDescription ?: @"Could not save this draft."];
}
- (BOOL)writeToURL:(NSURL *)url {
    BOOL sameFile = [self.fileURL.standardizedURL isEqual:url.standardizedURL];
    if (sameFile && self.lastSavedText) {
        NSString *onDisk = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
        if (![onDisk isEqualToString:self.lastSavedText]) {
            [self updateStatus:[self.editor.string isEqualToString:self.lastSavedText]
                ? @"File changed on disk. Use File > Reload from Disk."
                : @"File changed on disk. Use Save As to keep your edits."];
            return NO;
        }
    }
    if (sameFile && self.lastSavedText && [self.editor.string isEqualToString:self.lastSavedText]) {
        [self updateStatus:@"Saved"];
        return YES;
    }
    BOOL wasFeature = [self isFeatureDocument];
    NSError *error = nil; NSFileManager *fm = NSFileManager.defaultManager;
    if ([fm fileExistsAtPath:url.path]) {
        NSURL *history = [fm URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:&error];
        history = [[history URLByAppendingPathComponent:@"AgentMD/History" isDirectory:YES] URLByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@", NSUUID.UUID.UUIDString, url.lastPathComponent]];
        [fm createDirectoryAtURL:history.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error];
        if (!error) [fm copyItemAtURL:url toURL:history error:&error];
    }
    if (!error) [self.editor.string writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:&error];
    if (error) { [self updateStatus:@"Save failed. Your edits remain open."]; [self showSaveError:error.localizedDescription]; return NO; }
    self.untitledTab = NO;
    self.fileURL = url; self.lastSavedText = self.editor.string; self.window.title = url.lastPathComponent; [self updateStatus:@"Saved"];
    if (!sameFile) [self trackDocumentTab:url replacing:nil];
    if (wasFeature != [self isFeatureDocument]) [self updatePreview];
    if (!sameFile) {
        [self followDocumentVault];
        [self rememberRecentPage:url];
        [self revealOpenVaultFile];
    }
    return YES;
}

- (void)textDidChange:(NSNotification *)note {
    if (self.syncingPreview) return;
    if (self.directionMode == 0) [self applyDocumentDirection];
    [self updateStatus:@"Unsaved changes"];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updatePreview) object:nil];
    [self performSelector:@selector(updatePreview) withObject:nil afterDelay:.18];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autosave) object:nil];
    if (self.fileURL) [self performSelector:@selector(autosave) withObject:nil afterDelay:1.2];
    [self updateSlashMenuState];
}
- (void)autosave { if (self.fileURL) [self writeToURL:self.fileURL]; }
- (void)updateSlashMenuState {
    if ([self isFeatureDocument] || [self isJSONDocument]) { self.slashMenuVisible = NO; return; }
    NSRange selected = self.editor.selectedRange;
    NSString *source = self.editor.string;
    NSUInteger start = selected.location;
    while (start > 0 && [source characterAtIndex:start - 1] != '\n') start--;
    NSString *line = [source substringWithRange:NSMakeRange(start, selected.location - start)];
    if ([self showSourceMentionsForLine:line start:start]) return;
    NSRange slash = [line rangeOfString:@"/" options:NSBackwardsSearch];
    BOOL slashStartsToken = slash.location != NSNotFound && (slash.location == 0 || [[NSCharacterSet whitespaceCharacterSet] characterIsMember:[line characterAtIndex:slash.location - 1]]);
    BOOL active = slashStartsToken && [[line substringFromIndex:slash.location] rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet]].location == NSNotFound;
    self.slashRange = active ? NSMakeRange(start + slash.location, selected.location - (start + slash.location)) : NSMakeRange(NSNotFound, 0);
    if (active && !self.slashMenuVisible) { self.slashMenuVisible = YES; [self showSlashMenu]; }
    if (!active) self.slashMenuVisible = NO;
}
- (BOOL)portableBlock:(NSString *)title {
    return ![@[@"Insert table", @"Checklist", @"Diagram Canvas"] containsObject:title];
}
- (void)showSlashMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Slash commands"];
    NSArray *items = @[
        @[@"Heading 1", @"# "], @[@"Heading 2", @"## "], @[@"Bulleted list", @"- "], @[@"Checklist", @"- [ ] "],
        @[@"Insert table", @"| Column 1 | Column 2 | Column 3 |\n| --- | --- | --- |\n|  |  |  |\n|  |  |  |"],
        @[@"Code block", @"```\n\n```"], @[@"Callout", @"> [!NOTE]\n> "], @[@"Link", @"resource:link"],
        @[@"Divider", @"\n---\n"], @[@"Heading 3", @"### "], @[@"Heading 4", @"#### "],
        @[@"Agent callout", @"agent:callout"], @[@"Ask agent", @"agent:ask"],
        @[@"Diagram Canvas", @"```mermaid\nflowchart LR\n  A[Start] --> B[Work]\n```"],
        @[@"Page (subpage)", @"resource:page"], @[@"Attach files", @"resource:attachment"]
    ];
    for (NSArray *pair in items) {
        BOOL portable = [self usesPortableMarkdown];
        NSString *title = pair[0];
        if (portable && ![self portableBlock:title]) continue;
        BOOL plainQuote = portable && [title isEqualToString:@"Callout"];
        NSMenuItem *item = [menu addItemWithTitle:plainQuote ? @"Blockquote" : title action:@selector(applySlashCommand:) keyEquivalent:@""];
        item.representedObject = plainQuote ? @"> " : pair[1];
        item.target = self;
    }
    NSRect caret = [self.editor firstRectForCharacterRange:self.editor.selectedRange actualRange:NULL];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(caret.origin.x, caret.origin.y - 8) inView:nil];
    self.slashMenuVisible = NO;
}
- (void)applySlashCommand:(NSMenuItem *)item {
    NSRange selected = self.editor.selectedRange;
    NSString *source = self.editor.string;
    NSUInteger start = selected.location;
    while (start > 0 && [source characterAtIndex:start - 1] != '\n') start--;
    NSUInteger length = selected.location - start;
    NSRange replacementRange = self.slashRange.location == NSNotFound ? NSMakeRange(start, length) : self.slashRange;
    if ([item.representedObject isEqual:@"agent:ask"]) {
        [self.editor insertText:@"" replacementRange:replacementRange];
        [self startDirectRequest:@"ask-agent"]; return;
    }
    if ([item.representedObject isEqual:@"agent:callout"]) {
        [self openSourceCallout:replacementRange agent:nil]; return;
    }
    if ([item.representedObject hasPrefix:@"resource:"]) {
        [self.editor insertText:@"" replacementRange:replacementRange];
        if ([item.representedObject isEqualToString:@"resource:page"]) [self newSubpage:nil];
        else if ([item.title isEqualToString:@"Attach files"]) [self attachFiles:nil];
        else [self insertLink:nil];
        return;
    }
    if ([item.title isEqualToString:@"Table"]) {
        NSString *table = [self tableFromBuilder];
        if (table) [self.editor insertText:table replacementRange:replacementRange];
        [self.editor.window makeFirstResponder:self.editor];
        return;
    }
    [self.editor insertText:item.representedObject replacementRange:replacementRange];
    [self.editor.window makeFirstResponder:self.editor];
}
- (void)updateStatus:(NSString *)state {
    NSUInteger words = self.editor.string.length ? [[self.editor.string componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]].count : 0;
    self.statusLabel.stringValue = [NSString stringWithFormat:@"%@ · %lu words", state, (unsigned long)words];
    if (self.fileURL) self.fileLabel.stringValue = self.fileURL.lastPathComponent;
    [self refreshPagePath];
}

- (NSInteger)formattingTarget {
    if (self.mode == 1 || [self isFeatureDocument] || [self isMermaidDocument] || [self isJSONDocument]) return 0;
    NSResponder *responder = self.window.firstResponder;
    if (responder == self.editor) return 1;
    if ([responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:self.preview]) return 2;
    return 0;
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action == @selector(choosePageIcon:)) {
        return self.modernNavigation && [self contextVaultFile] != nil;
    }
    if (item.action == @selector(renameVaultFile:) || item.action == @selector(duplicateVaultFile:) ||
        item.action == @selector(copyVaultFile:) || item.action == @selector(trashVaultFile:) ||
        item.action == @selector(openVaultFileInFinder:) || item.action == @selector(copyVaultFilePath:)) {
        return [self contextVaultFile] != nil;
    }
    SEL action = item.action;
    if (action == @selector(closeCurrentDocumentTab:)) return self.fileURL != nil || self.untitledTab;
    if (action == @selector(toggleWorkspaceVisibility:)) {
        item.title = [NSString stringWithFormat:@"%@ %@", [self workspaceItemHidden:item.tag] ? @"Show" : @"Hide",
            self.workspaceVisibilityNames[item.tag]];
        if (item.tag == AgentWorkspaceReadAloud) return self.mode == 1;
        if (item.tag == AgentWorkspaceBreadcrumbs) return self.mode != 1 && self.modernNavigation;
        return item.tag == AgentWorkspaceTabs || item.tag >= AgentWorkspaceModeSelector || self.mode != 1;
    }
    if (action==@selector(newSubpage:) || action==@selector(attachFiles:)) return self.mode!=1 && ![self isFeatureDocument] && ![self isMermaidDocument] && ![self isJSONDocument];
    if (action == @selector(insertBold:) || action == @selector(insertItalic:) || action == @selector(insertLink:) || action == @selector(insertInlineCode:) || action == @selector(insertCodeBlock:)) return [self formattingTarget] != 0;
    if (action == @selector(toggleVaultSidebar:)) {
        item.title = [NSString stringWithFormat:@"%@ %@", self.vaultSidebar.hidden ? @"Show" : @"Hide",
            self.modernNavigation ? @"Pages" : @"Vault"];
        return self.mode != 1 && [self canShowSidebar];
    }
    if (action == @selector(chooseEditorMode:)) {
        item.state = item.tag == self.mode ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (action == @selector(chooseNavigationLayout:)) {
        item.state = (item.tag == 1) == self.modernNavigation ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (action == @selector(closeVault:) || action == @selector(newVaultNote:) || action == @selector(newVaultFeature:)) return self.vaultURL != nil;
    return YES;
}

- (void)formatPreview:(NSString *)kind argument:(NSString *)argument {
    NSData *data = [NSJSONSerialization dataWithJSONObject:@[kind, argument ?: @""] options:0 error:nil];
    NSString *arguments = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    [self.preview evaluateJavaScript:[NSString stringWithFormat:@"window.agentMDFormat?.(...%@)", arguments] completionHandler:nil];
}

- (void)insertBold:(id)sender {
    NSInteger target = [self formattingTarget];
    if (target == 1) [self wrapSelection:@"**" suffix:@"**" placeholder:@"bold text"];
    else if (target == 2) [self formatPreview:@"bold" argument:nil];
}
- (void)insertItalic:(id)sender {
    NSInteger target = [self formattingTarget];
    if (target == 1) [self wrapSelection:@"_" suffix:@"_" placeholder:@"italic text"];
    else if (target == 2) [self formatPreview:@"italic" argument:nil];
}
- (void)insertLink:(id)sender {
    NSInteger target = [self formattingTarget];
    if (!target) return;
    NSRange selected=self.editor.selectedRange;
    if(target==2)[self.preview evaluateJavaScript:@"window.agentMDRememberResourceSelection?.()" completionHandler:nil];
    NSAlert *alert = [[NSAlert alloc] init];alert.messageText=@"Add a link";
    NSView *fields=[[NSView alloc]initWithFrame:NSMakeRect(0,0,330,68)];
    NSTextField *urlField=[[NSTextField alloc]initWithFrame:NSMakeRect(0,38,330,26)];
    urlField.placeholderString=@"https://example.com or a relative file path";urlField.accessibilityLabel=@"Link URL";
    NSTextField *labelField=[[NSTextField alloc]initWithFrame:NSMakeRect(0,0,330,26)];
    labelField.placeholderString=@"Link text";labelField.accessibilityLabel=@"Link text";
    labelField.stringValue=selected.length && NSMaxRange(selected)<=self.editor.string.length ? [self.editor.string substringWithRange:selected] : @"";
    [fields addSubview:urlField];[fields addSubview:labelField];alert.accessoryView=fields;
    [alert addButtonWithTitle:@"Add Link"];[alert addButtonWithTitle:@"Cancel"];[alert.window setInitialFirstResponder:urlField];
    if([alert runModal]!=NSAlertFirstButtonReturn)return;
    NSString *url=[urlField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!url.length)return;
    url=[url stringByReplacingOccurrencesOfString:@" " withString:@"%20"];
    url=[url stringByReplacingOccurrencesOfString:@")" withString:@"%29"];
    NSString *label=labelField.stringValue.length?labelField.stringValue:@"link text";
    if(target==1){
        [self.editor insertText:[NSString stringWithFormat:@"[%@](%@)",[self markdownLabel:label],url] replacementRange:selected];
        [self.window makeFirstResponder:self.editor];
    }else{
        NSData *data=[NSJSONSerialization dataWithJSONObject:@[url,label] options:0 error:nil];
        [self.preview evaluateJavaScript:[NSString stringWithFormat:@"window.agentMDInsertLink?.(...%@)",[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]] completionHandler:nil];
    }
}
- (void)insertInlineCode:(id)sender {
    NSInteger target = [self formattingTarget];
    if (target == 1) [self wrapSelection:@"`" suffix:@"`" placeholder:@"code"];
    else if (target == 2) [self formatPreview:@"inlineCode" argument:nil];
}
- (void)insertCodeBlock:(id)sender {
    NSInteger target = [self formattingTarget];
    if (target == 1) {
        NSRange range = self.editor.selectedRange;
        NSString *source = self.editor.string;
        BOOL needsLeadingLine = range.location > 0 && [source characterAtIndex:range.location - 1] != '\n';
        BOOL needsTrailingLine = NSMaxRange(range) < source.length && [source characterAtIndex:NSMaxRange(range)] != '\n';
        [self wrapSelection:needsLeadingLine ? @"\n```\n" : @"```\n" suffix:needsTrailingLine ? @"\n```\n" : @"\n```" placeholder:@"code"];
    } else if (target == 2) [self formatPreview:@"codeBlock" argument:nil];
}
- (void)insertBlock:(id)sender {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Block"];
    NSArray *items = @[@[@"Heading 1", @"# "], @[@"Heading 2", @"## "], @[@"Heading 3", @"### "], @[@"Heading 4", @"#### "], @[@"Bulleted list", @"- "], @[@"Checklist", @"- [ ] "], @[@"Insert table", @"| Column 1 | Column 2 | Column 3 |\n| --- | --- | --- |\n|  |  |  |\n|  |  |  |"], @[@"Page (subpage)", @"resource:page"], @[@"Attach files", @"resource:attachment"], @[@"Link", @"resource:link"], @[@"Callout", @"> [!NOTE]\n> "], @[@"Code block", @"```\n\n```"]];
    for (NSArray *pair in items) {
        BOOL portable = [self usesPortableMarkdown];
        NSString *title = pair[0];
        if (portable && ![self portableBlock:title]) continue;
        BOOL plainQuote = portable && [title isEqualToString:@"Callout"];
        NSMenuItem *item = [menu addItemWithTitle:plainQuote ? @"Blockquote" : title action:@selector(applyBlock:) keyEquivalent:@""];
        item.representedObject = plainQuote ? @"> " : pair[1];
        item.target = self;
    }
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMidX(self.window.frame), NSMinY(self.window.frame) + 90) inView:nil];
}
- (void)applyBlock:(NSMenuItem *)item {
    NSString *prefix = item.representedObject; NSRange range = self.editor.selectedRange; NSUInteger lineStart = range.location;
    while (lineStart > 0 && [self.editor.string characterAtIndex:lineStart - 1] != '\n') lineStart--;
    if ([item.title isEqualToString:@"Table"]) {
        NSString *table = [self tableFromBuilder];
        if (table) [self.editor insertText:table replacementRange:NSMakeRange(lineStart, 0)];
        [self.editor.window makeFirstResponder:self.editor];
        return;
    }
    [self.editor insertText:prefix replacementRange:NSMakeRange(lineStart, 0)];
}

- (NSString *)tableFromBuilder {
    return @"| Column 1 | Column 2 | Column 3 |\n| --- | --- | --- |\n|  |  |  |\n|  |  |  |\n|  |  |  |";
}
- (void)wrapSelection:(NSString *)prefix suffix:(NSString *)suffix placeholder:(NSString *)placeholder {
    NSRange range = self.editor.selectedRange;
    NSString *source = self.editor.string;
    if (range.location == NSNotFound || NSMaxRange(range) > source.length) return;
    NSString *value = range.length ? [source substringWithRange:range] : placeholder;
    BOOL removeFormatting = NO;
    if (range.length > prefix.length + suffix.length && [value hasPrefix:prefix] && [value hasSuffix:suffix]) {
        value = [value substringWithRange:NSMakeRange(prefix.length, value.length - prefix.length - suffix.length)];
        removeFormatting = YES;
    } else if (range.length && range.location >= prefix.length && NSMaxRange(range) + suffix.length <= source.length &&
               [[source substringWithRange:NSMakeRange(range.location - prefix.length, prefix.length)] isEqualToString:prefix] &&
               [[source substringWithRange:NSMakeRange(NSMaxRange(range), suffix.length)] isEqualToString:suffix]) {
        range = NSMakeRange(range.location - prefix.length, range.length + prefix.length + suffix.length);
        removeFormatting = YES;
    }
    NSString *replacement = removeFormatting ? value : [NSString stringWithFormat:@"%@%@%@", prefix, value, suffix];
    [self.editor breakUndoCoalescing];
    [self.editor insertText:replacement replacementRange:range];
    [self.editor breakUndoCoalescing];
    self.editor.selectedRange = NSMakeRange(range.location + (removeFormatting ? 0 : prefix.length), value.length);
    [self.editor scrollRangeToVisible:self.editor.selectedRange];
}

- (NSString *)escape:(NSString *)value {
    value = [value stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"];
    value = [value stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    return [value stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
}
- (BOOL)isFeatureDocument {
    return [(self.fileURL.pathExtension.lowercaseString ?: self.draftExtension ?: self.fileLabel.stringValue.pathExtension.lowercaseString) isEqualToString:@"feature"];
}
- (NSString *)featureHTMLForLines:(NSArray<NSString *> *)lines {
    NSMutableString *result = [NSMutableString stringWithString:@"<div class='gherkin-document'>"];
    NSRegularExpression *keyword = [NSRegularExpression regularExpressionWithPattern:@"^([ \\t]*)(Feature|Rule|Background|Scenario Outline|Scenario Template|Scenario|Examples|Example|Given|When|Then|And|But|\\*)(:|[ \\t]+)(.*)$" options:NSRegularExpressionCaseInsensitive error:nil];
    BOOL inDocString = NO;
    for (NSString *line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if ([trimmed hasPrefix:@"\"\"\""] || [trimmed hasPrefix:@"```"]) {
            [result appendFormat:@"<div class='gherkin-line gherkin-docstring'>%@</div>", [self escape:line]];
            inDocString = !inDocString;
            continue;
        }
        if (inDocString) { [result appendFormat:@"<div class='gherkin-line gherkin-docstring'>%@</div>", [self escape:line]]; continue; }
        if (!line.length) { [result appendString:@"<div class='gherkin-line gherkin-empty'><br></div>"]; continue; }
        if ([trimmed hasPrefix:@"#"]) { [result appendFormat:@"<div class='gherkin-line gherkin-comment'>%@</div>", [self escape:line]]; continue; }
        if ([trimmed hasPrefix:@"@"] || [trimmed hasPrefix:@"|"]) {
            [result appendFormat:@"<div class='gherkin-line %@'>%@</div>", [trimmed hasPrefix:@"@"] ? @"gherkin-tag" : @"gherkin-table", [self escape:line]];
            continue;
        }
        NSTextCheckingResult *match = [keyword firstMatchInString:line options:0 range:NSMakeRange(0, line.length)];
        if (match) {
            NSString *label = [line substringWithRange:[match rangeAtIndex:2]];
            NSString *kind = [label.lowercaseString isEqualToString:@"feature"] ? @"gherkin-feature" : ([label.lowercaseString hasPrefix:@"scenario"] || [label.lowercaseString isEqualToString:@"rule"] ? @"gherkin-scenario" : @"gherkin-step");
            NSRange tokenRange = NSMakeRange([match rangeAtIndex:2].location, NSMaxRange([match rangeAtIndex:3]) - [match rangeAtIndex:2].location);
            [result appendFormat:@"<div class='gherkin-line %@'>%@<span class='gherkin-keyword'>%@</span>%@</div>", kind, [self escape:[line substringToIndex:tokenRange.location]], [self escape:[line substringWithRange:tokenRange]], [self escape:[line substringFromIndex:NSMaxRange(tokenRange)]]];
        } else [result appendFormat:@"<div class='gherkin-line'>%@</div>", [self escape:line]];
    }
    [result appendString:@"</div>"];
    return result;
}
- (BOOL)isMermaidDocument { return [(self.fileURL.pathExtension.lowercaseString ?: self.draftExtension) isEqualToString:@"mmd"]; }
- (BOOL)isJSONDocument { return [(self.fileURL.pathExtension.lowercaseString ?: self.draftExtension) isEqualToString:@"json"]; }
- (void)updatePreview {
    self.slashHint.stringValue = [self isFeatureDocument] ? self.mode == 2 ? @"Edit Gherkin text and table cells" : @"Gherkin source" : @"Type / for blocks";
    [self refreshPagePath];
    [self loadPreviewHTML:[self previewHTMLForMode:self.mode]];
}
#include "MarkdownExtras.inc"
- (NSString *)previewHTMLForMode:(NSInteger)mode {
    NSString *source = self.renderMarkdown ?: self.editor.string;
    NSString *renderSource = [self isMermaidDocument] ? [NSString stringWithFormat:@"```mermaid\n%@\n```", source] : source;
    NSArray *lines = [[renderSource stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] componentsSeparatedByString:@"\n"];
    NSMutableString *html = [NSMutableString stringWithFormat:@"<html><head><meta charset='utf-8'><meta name='color-scheme' content='light dark'><style>@font-face{font-family:'Fraunces Local';src:url('Fraunces-Variable.ttf') format('truetype');font-weight:100 900}@font-face{font-family:'Inter Local';src:url('Inter-Variable.ttf') format('truetype');font-weight:100 900}@font-face{font-family:'Cascadia Mono Local';src:url('CascadiaCode-Regular.ttf') format('truetype');font-weight:400}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-Thin.ttf') format('truetype');font-weight:100}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-ExtraLight.ttf') format('truetype');font-weight:200}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-Light.ttf') format('truetype');font-weight:300}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-Regular.ttf') format('truetype');font-weight:400}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-Medium.ttf') format('truetype');font-weight:500}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-SemiBold.ttf') format('truetype');font-weight:600}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-Bold.ttf') format('truetype');font-weight:700}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-ExtraBold.ttf') format('truetype');font-weight:800}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-Black.ttf') format('truetype');font-weight:900}@font-face{font-family:'AzarMehr DS2';src:url('AzarMehr-DS2-ExtraBlack.ttf') format('truetype');font-weight:950}body{font-size:17px;line-height:1.65;max-width:850px;margin:auto;padding:44px}h1,h2,h3{line-height:1.2}pre{border:1px solid;border-radius:9px;padding:16px;overflow-x:auto;white-space:"];
    [html appendString:self.codeWrap ? @"pre-wrap" : @"pre"];
    NSString *previewClass = mode == 0 ? @"split-editor" : (mode == 2 ? @"live-editor" : @"preview-reader");
    if (self.codeWrap) previewClass = [previewClass stringByAppendingString:@" code-soft-wrap"];
    if (self.modernNavigation) previewClass = [previewClass stringByAppendingString:@" modern-navigation"];
    if ([self usesPortableMarkdown]) previewClass = [previewClass stringByAppendingString:@" portable-markdown"];
    NSString *themeClass = self.themeMode == 4 ? @" dark macos" : (self.themeMode == 3 ? @" dark slate" : (self.themeMode == 1 ? @" dark" : (self.themeMode == 2 ? @" evening" : @"")));
    BOOL featureDocument = [self isFeatureDocument];
    if (self.themeMode == 0) themeClass = @" housh-default";
    if (self.themeMode == 5) themeClass = @" notion-light";
    if (self.themeMode == 6) themeClass = @" clean";
    if (self.themeMode == 7) themeClass = @" lavender";
    if (self.themeMode == 8) themeClass = @" paper";
    if (self.themeMode == AgentThemeUn8Light) themeClass = @" un8 un8-light";
    if (self.themeMode == AgentThemeUn8Dark) themeClass = @" un8 un8-dark";
    if (self.themeMode == AgentThemeGarden) themeClass = @" garden";
    if (self.themeMode == AgentThemeClassic) themeClass = @" classic-theme";
    if (self.themeMode >= AgentThemeChiefDark && self.themeMode <= AgentThemeNotionDark) themeClass = [@" " stringByAppendingString:@[@"chief-dark", @"old-fashioned", @"easy-read", @"easy-read-dark", @"glassy-pioneer", @"housh-dark", @"notion-dark"][self.themeMode-AgentThemeChiefDark]];
    if (self.themeMode == AgentThemeChief) themeClass = @" chief";
    NSString *previewBody = [NSString stringWithFormat:@"data-hex-color-display='%@' data-document-url='%@' data-diagram-editable='%@' class='%@%@%@' dir='%@' lang='%@' %@", AgentMDUsesHexCodeBackground() ? @"background" : @"box", [self escape:self.fileURL.absoluteString ?: @""], mode != 1 ? @"true" : @"false", previewClass, themeClass, featureDocument ? @" gherkin-preview" : @"", [self documentIsRTL] ? @"rtl" : @"ltr", [self documentLanguage], (mode == 2 || (mode == 0 && !featureDocument)) && ![self isMermaidDocument] && ![self isJSONDocument] ? @"contenteditable='true' spellcheck='true'" : @"" ];
    NSString *affordanceCSS = @"body:not(.dark):not(.evening) code{font-family:'Cascadia Mono Local','Cascadia Code',monospace;color:#00A693;background:#E6ECD8;font-weight:400;padding:3px 7px;border-radius:7px}.table-add-glyph{position:relative}.table-add-glyph::after{opacity:0;position:absolute;z-index:5;display:grid;place-items:center;pointer-events:none;font:400 15px/1 'Cascadia Mono Local','Cascadia Code',monospace;white-space:nowrap;border-radius:17px;transition:opacity 120ms ease}.add-column:hover .table-add-glyph::after{content:'Add a column';left:34px;top:-1px;height:30px;padding:0 15px}.add-row:hover .table-add-glyph::after{content:'Add a row';left:50%;top:34px;height:30px;padding:0 15px;transform:translateX(-50%)}body:not(.dark):not(.evening) .table-add-glyph::after{color:#00A693;background:#E6ECD8}.dark{background:#23212A!important;color:#D8D5E0!important}.dark h1,.dark h2,.dark h3,.dark h4{color:#C5A6FF!important}.dark a{color:#B9A1FF!important}.dark code{background:#35313F!important;color:#F5F2FF!important}.dark blockquote{background:#2D2938!important;border-color:#8E47FF!important;color:#D8D5E0!important}.dark pre{background:#1F1D26!important;border-color:#464052!important;color:#D8D5E0!important}.dark th{background:#2D2938!important;color:#C5A6FF!important}.dark td,.dark th{border-color:#464052!important}.dark .table-add-glyph{background:#23212A;border-color:#464052;color:#B9A1FF}.dark .table-add-glyph::after{color:#B9A1FF;background:#2D2938}.evening{background:#191919!important;color:#EEEAE5!important}.evening h1,.evening h2,.evening h3,.evening h4{color:#DB7A56!important}.evening h1{font-size:48px;letter-spacing:-0.02em}.evening a{color:#DB7A56!important}.evening code{background:#292522!important;color:#F2EFEA!important}.evening blockquote{background:#211F1D!important;border-color:#DB7A56!important;color:#EEEAE5!important}.evening pre{background:#1C1B1A!important;border-color:#3A3531!important;color:#EEEAE5!important}.evening th{background:#24211F!important;color:#DB7A56!important}.evening td,.evening th{border-color:#3A3531!important}.evening .table-add-glyph{background:#191919;border-color:#3A3531;color:#DB7A56}.evening .table-add-glyph::after{color:#DB7A56;background:#24211F}[dir='rtl']{direction:rtl;text-align:right;font-family:'AzarMehr DS2','Tahoma',sans-serif}[dir='rtl'] code,[dir='rtl'] pre,[dir='rtl'] table,[dir='rtl'] .notion-table{direction:ltr;text-align:left}[dir='rtl'] .notion-table{font-family:'Inter Local',Inter,sans-serif}";
    affordanceCSS = [@".notion-table{position:relative!important;margin:18px 0;padding:0 0 35px}.table-grid{position:relative!important;width:100%!important}.notion-table table{display:table;margin:0;width:100%;border:1px solid #D1CDBF}.add-column{position:absolute!important;top:0!important;bottom:0!important;left:calc(100% + 9px)!important;width:34px!important}.add-row{position:absolute!important;top:calc(100% + 9px)!important;left:0!important;width:100%!important;height:26px!important}" stringByAppendingString:affordanceCSS];
    affordanceCSS = [affordanceCSS stringByAppendingString:@".add-row,.add-column{display:flex!important;align-items:center!important;justify-content:center!important;width:42px!important;height:30px!important;opacity:0!important;border:0!important;background:transparent!important;z-index:5!important;pointer-events:auto!important}.add-row{top:calc(100% + 1px)!important;height:30px!important;width:100%!important}.add-column{left:calc(100% + 1px)!important;top:0!important;bottom:0!important}.add-row:hover,.add-column:hover{opacity:1!important}.add-row:focus:not(:hover),.add-column:focus:not(:hover),.notion-table:focus-within .add-row:not(:hover),.notion-table:focus-within .add-column:not(:hover){opacity:0!important}.table-add-glyph{width:20px!important;height:20px!important;border-radius:6px!important;font-size:15px!important;line-height:20px!important;opacity:0!important;pointer-events:none!important}.add-row:hover .table-add-glyph,.add-column:hover .table-add-glyph{opacity:1!important}.dark .notion-table table,.dark .notion-table td,.dark .notion-table th,.evening .notion-table table,.evening .notion-table td,.evening .notion-table th{border-color:transparent!important}.dark h1,.dark h2,.dark h3,.dark h4{color:#866C8D!important}.dark a{color:#B99DC2!important}.dark blockquote{background:#2C2630!important;border-color:#866C8D!important;color:#F4EEF5!important}.dark th{color:#866C8D!important}.dark code{background:#866C8D!important;color:#FFF8FF!important}.dark pre{background:#24202A!important;border-color:#866C8D!important;color:#F4EEF5!important}.dark .copy-code{color:#866C8D!important;border-color:#866C8D!important;background:#2C2630!important}.dark .table-add-glyph{border-color:#866C8D!important;color:#866C8D!important}.dark .table-add-glyph::after{color:#866C8D!important;background:#2C2630!important}.evening code{background:#8D4A35!important;color:#F7E6DE!important}.evening pre{background:#251B18!important;border-color:#8D4A35!important;color:#F2D5C9!important}.evening th{color:#D86A48!important}.evening .table-add-glyph{border-color:#8D4A35!important;color:#D86A48!important}.evening .table-add-glyph::after{color:#D86A48!important;background:#251B18!important}.slash-command-menu{position:fixed;z-index:40;min-width:220px;max-height:300px;overflow:auto;padding:6px;background:#FFFFFF;border:1px solid #D1CDBF;border-radius:10px;box-shadow:0 10px 28px rgba(0,0,0,.14);font:14px/1.35 'Inter Local',Inter,sans-serif}.slash-command-menu button{display:block;width:100%;padding:8px 10px;border:0;border-radius:7px;background:transparent;color:#75736A;text-align:left;cursor:pointer}.slash-command-menu button:hover,.slash-command-menu button:focus{background:#E6ECD8;color:#00A693;outline:none}.dark .slash-command-menu{background:#2C2630;border-color:#866C8D}.dark .slash-command-menu button{color:#F4EEF5}.dark .slash-command-menu button:hover,.dark .slash-command-menu button:focus{background:#866C8D;color:#FFF8FF}.evening .slash-command-menu{background:#251B18;border-color:#8D4A35}.evening .slash-command-menu button{color:#EEEAE5}.evening .slash-command-menu button:hover,.evening .slash-command-menu button:focus{background:#8D4A35;color:#F7E6DE}"];
    affordanceCSS = [affordanceCSS stringByAppendingString:@"[dir='rtl'],[dir='rtl'] h1,[dir='rtl'] h2,[dir='rtl'] h3,[dir='rtl'] h4,[dir='rtl'] p,[dir='rtl'] li,[dir='rtl'] blockquote,[dir='rtl'] td,[dir='rtl'] th{font-family:'AzarMehr DS2','AzarMehr-DS2','Tahoma',sans-serif!important}"];
    affordanceCSS = [affordanceCSS stringByAppendingString:@"body:not(.dark):not(.evening){font-family:'Inter Local',Inter,-apple-system,sans-serif;font-size:16px;line-height:1.72;max-width:920px;padding:34px 50px;color:#75736A;background:#F9F8F3}body:not(.dark):not(.evening).preview-reader{max-width:920px;padding:34px 50px 58px}body:not(.dark):not(.evening).split-editor{font-size:14px}body:not(.dark):not(.evening) h1,body:not(.dark):not(.evening) h2,body:not(.dark):not(.evening) h3,body:not(.dark):not(.evening) h4{font-family:'Fraunces Local',Georgia,serif;font-weight:400;color:#00A693;line-height:1.24;letter-spacing:0;margin:0 0 .55em}body:not(.dark):not(.evening) h1{font-size:34px}body:not(.dark):not(.evening) h2{font-size:27px;margin-top:1.2em}body:not(.dark):not(.evening) h3{font-size:22px;margin-top:1.15em}body:not(.dark):not(.evening) h4{font-size:18px;margin-top:1.1em}body:not(.dark):not(.evening).preview-reader{font-size:16px}body:not(.dark):not(.evening).preview-reader h1{font-size:43px}body:not(.dark):not(.evening).preview-reader h2{font-size:32px}body:not(.dark):not(.evening) p{margin:0 0 1em}body:not(.dark):not(.evening) a{color:#00A693;text-decoration-thickness:1px;text-underline-offset:3px}body:not(.dark):not(.evening) code{font-family:'Cascadia Mono Local','Cascadia Code',monospace;font-weight:400;font-size:.86em;padding:2px 5px;border-radius:5px;background:#E6ECD8;color:#00A693}body:not(.dark):not(.evening) blockquote{position:relative;display:flex;align-items:center;gap:12px;margin:24px 0;padding:18px 20px;border:0;border-left:4px solid #B39122;border-radius:0 8px 8px 0;background:#F8EFE3;color:#5F5D55}body:not(.dark):not(.evening) blockquote p{margin:0}body:not(.dark):not(.evening) .notion-table th{color:#00A693;background:#F2F2F0}"];
    affordanceCSS = [affordanceCSS stringByAppendingString:@".notion-table{overflow:visible!important}.notion-table>.add-column{right:-35px!important;left:auto!important;top:0!important;bottom:35px!important;width:42px!important;height:auto!important}.notion-table>.add-row{left:0!important;right:0!important;top:auto!important;bottom:0!important;width:auto!important;height:30px!important}"];
    affordanceCSS = [affordanceCSS stringByAppendingString:@".mermaid-block{margin:20px 0;padding:0;border-radius:12px;overflow:auto;background:var(--mermaid-bg,#F6F5EF)}.mermaid-source{display:none}.mermaid-svg{display:block;width:100%;min-width:560px;min-height:180px;background:var(--mermaid-bg,#F6F5EF);border:1px solid color-mix(in srgb,var(--mermaid-stroke,#00A693) 28%,transparent);border-radius:12px}.mermaid-shape{fill:var(--mermaid-surface,#E6ECD8);stroke:var(--mermaid-stroke,#00A693);stroke-width:2}.mermaid-text{fill:var(--mermaid-text,#343832);font:500 15px 'Inter Local',Inter,sans-serif}.mermaid-edge{stroke:var(--mermaid-stroke,#00A693);stroke-width:2;fill:none}.mermaid-edge-label{fill:var(--mermaid-muted,#75736A);font-size:12px}.mermaid-lifeline{stroke:var(--mermaid-muted,#75736A);stroke-width:1;stroke-dasharray:5 5}.mermaid-fallback{padding:18px;color:var(--mermaid-text,#343832);font-family:'Cascadia Mono Local','Cascadia Code',monospace;white-space:pre-wrap}.mermaid-error .mermaid-source{display:block;margin:0;padding:18px;background:transparent;border:0}.dark .mermaid-svg,.evening .mermaid-svg{border-color:color-mix(in srgb,var(--mermaid-stroke) 40%,transparent)}hr.markdown-divider{border:0;border-top:1px solid #D8D5C9;margin:28px 0}.dark hr.markdown-divider{border-top-color:#494251}.evening hr.markdown-divider{border-top-color:#3A3531}"];
    affordanceCSS = [affordanceCSS stringByAppendingString:@".gherkin-preview{--gherkin-accent:#00A693;--gherkin-soft:#E6ECD8;--gherkin-comment:#99978F}.gherkin-preview.dark{--gherkin-accent:#B99DC2;--gherkin-soft:#302A38;--gherkin-comment:#A5A0AD}.gherkin-preview.evening{--gherkin-accent:#D86A48;--gherkin-soft:#29211E;--gherkin-comment:#A99E97}.gherkin-document{margin:0;white-space:pre-wrap;overflow-wrap:anywhere;tab-size:4;font:14px/1.8 'Cascadia Mono Local','Cascadia Code',monospace}.gherkin-line{min-height:1.8em}.gherkin-empty{min-height:1em}.gherkin-feature{font-size:1.35em;margin:0 0 .6em}.gherkin-scenario{font-size:1.08em;margin:1.2em 0 .3em}.gherkin-keyword,.gherkin-tag{color:var(--gherkin-accent);font-weight:600}.gherkin-comment{color:var(--gherkin-comment)}.gherkin-table,.gherkin-docstring{background:var(--gherkin-soft);padding:0 8px}.gherkin-docstring{color:var(--gherkin-accent)}[dir='rtl'] .gherkin-document{font-family:'AzarMehr DS2',Tahoma,sans-serif}"];
    affordanceCSS = [affordanceCSS stringByAppendingString:@".gherkin-preview.preview-reader .gherkin-document{font:400 16px/1.7 'Inter Local',Inter,-apple-system,sans-serif}.gherkin-preview.preview-reader[dir='rtl'] .gherkin-document{font-family:'AzarMehr DS2',Tahoma,sans-serif}.diagram-toolbar{display:flex;align-items:center;gap:6px;padding:10px 12px;border-bottom:1px solid #D8D5C9;background:#FBFAF7}.diagram-toolbar span{flex:1;font:500 12px 'Inter Local',sans-serif;color:#75736A}.diagram-toolbar button{border:1px solid #D8D5C9;border-radius:8px;padding:5px 10px;background:#fff;color:#34303D;font:12px 'Inter Local',sans-serif;cursor:pointer}.mermaid-diagram{overflow:auto;background-image:radial-gradient(#CFC9D9 .8px,transparent .8px);background-size:16px 16px}.mermaid-diagram .mermaid-svg{min-width:0;border:0;border-radius:0;background:transparent}.diagram-editor{box-sizing:border-box;display:block;width:100%;min-height:180px;padding:16px;border:0;border-top:1px solid #D8D5C9;resize:vertical;background:#FBFAF7;color:#34303D;font:13px/1.7 'Cascadia Mono Local',monospace;direction:ltr;text-align:left}.diagram-editor[hidden]{display:none}.dark .diagram-toolbar,.dark .diagram-editor,.evening .diagram-toolbar,.evening .diagram-editor{background:#2A2738;color:#ECE8F5;border-color:#454056}.dark .diagram-toolbar button,.evening .diagram-toolbar button{background:#353044;color:#ECE8F5;border-color:#5E5572}body:not(.dark):not(.evening) .mermaid-shape{stroke:#8B77AA;stroke-width:1.5}body:not(.dark):not(.evening) polygon.mermaid-shape{fill:#FFE0D6}body:not(.dark):not(.evening) circle.mermaid-shape{fill:#FFF1AD}"];
    if (self.themeMode == AgentThemeNotionDark) {
        // The legacy light selector also matches named themes without the .dark class.
        affordanceCSS = [affordanceCSS stringByReplacingOccurrencesOfString:@"body:not(.dark):not(.evening)"
                                                                withString:@"body:not(.dark):not(.evening):not(.notion-dark)"];
    }
    [html appendFormat:@"}.code-wrap{position:relative;margin:18px 0}.code-wrap pre{margin:0}.copy-code{position:absolute;right:10px;top:9px;z-index:2;border:1px solid;border-radius:7px;padding:5px 10px;font:600 12px -apple-system;cursor:pointer}code,pre{font-family:'Cascadia Mono Local','Cascadia Code',ui-monospace,monospace}code{font-size:13px;padding:2px 5px;border-radius:5px}blockquote{border-left:3px solid;padding:10px 14px;margin-left:0;border-radius:0 8px 8px 0}li{margin:4px 0}table{width:100%%;border-collapse:collapse;margin:18px 0}td,th{border-bottom:1px solid;padding:9px 12px;text-align:left}.table-grid,.notion-table table{width:100%%}.add-column{left:calc(100%% + 9px)}.add-row{width:100%%}.preview-reader .add-row,.preview-reader .add-column{display:none}%@h4{font-family:'Fraunces Local',Georgia,serif;font-weight:400;color:#00A693}body{font-family:'Inter Local',Inter,-apple-system,sans-serif}.add-row,.add-column{-webkit-appearance:none!important;appearance:none!important;border:0!important;background:transparent!important;box-shadow:none!important;color:transparent!important;outline:none!important}.table-add-glyph{display:grid;place-items:center;width:28px;height:28px;border:1px solid #D1CDBF;border-radius:8px;background:#F9F8F3;color:#185F53;font:500 21px/1 -apple-system;transition:background 120ms ease,border-color 120ms ease}.add-row:hover .table-add-glyph,.add-column:hover .table-add-glyph,.add-row:focus-visible .table-add-glyph,.add-column:focus-visible .table-add-glyph{background:#FFFFFF;border-color:#00A693}.notion-table:focus-within .add-row,.notion-table:focus-within .add-column{opacity:0}.add-row:focus,.add-column:focus{opacity:1!important}%@</style></head><body %@>", [self previewThemeCSS], affordanceCSS, previewBody];
    if (featureDocument) {
        [html appendString:[self featureHTMLForLines:lines]];
        [html appendString:@"</body></html>"];
        return html;
    }
    if ([self isJSONDocument]) [html appendFormat:@"<div class='code-wrap'><button class='copy-code' aria-label='Copy code'>Copy</button><pre spellcheck='false' class='language-json'>\n%@</pre></div>", [self escape:source]];
    else [html appendString:[self markdownFragment:renderSource]];
    [html appendString:@"</body></html>"];
    return html;
}
- (BOOL)usesPortableMarkdown {
    return !self.modernNavigation && ![self isMermaidDocument] && ![self isFeatureDocument] && ![self isJSONDocument];
}
- (NSString *)markdownFragment:(NSString *)source {
    NSArray *lines = [[source stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] componentsSeparatedByString:@"\n"];
    self.markdownReferences = [NSMutableDictionary dictionary];
    self.markdownFootnotes = [NSMutableDictionary dictionary];
    self.markdownDefinitionLines = [NSMutableDictionary dictionary];
    self.markdownFootnoteOrder = [NSMutableOrderedSet orderedSet];
    self.markdownFootnoteUses = [NSMutableDictionary dictionary];
    self.markdownHeadingIDs = [NSMutableSet set];
    [self indexMarkdownDefinitions:lines];
    NSMutableString *html = [NSMutableString string];
    [self appendMarkdownBlocks:lines output:html depth:0];
    [self appendMarkdownFootnotes:html];
    return html;
}
- (void)appendMarkdownBlocks:(NSArray<NSString *> *)lines output:(NSMutableString *)html depth:(NSUInteger)depth {
    BOOL portable = [self usesPortableMarkdown];
    BOOL code = NO; NSMutableString *codeText = [NSMutableString string]; NSString *codeLanguage = @"";
    for (NSUInteger lineIndex = 0; lineIndex < lines.count; lineIndex++) {
        NSString *line = lines[lineIndex];
        if ([line hasPrefix:@"\x60\x60\x60"] || (!portable && ([line hasPrefix:@"[code]"] || [line hasPrefix:@"[/code]"]))) {
            if (code) {
                NSString *contents = [self escape:codeText];
                if (!portable && [codeLanguage isEqualToString:@"mermaid"]) [html appendFormat:@"<div class='mermaid-block' contenteditable='false'><pre class='mermaid-source'>%@</pre><div class='mermaid-diagram' aria-label='Mermaid diagram'></div></div>", contents];
                else [html appendFormat:@"<div class='code-wrap'><button contenteditable='false' class='copy-code' aria-label='Copy code'>Copy</button><pre spellcheck='false' class='language-%@'>\n%@</pre></div>", codeLanguage, contents];
                [codeText setString:@""]; codeLanguage = @""; code = NO;
            } else {
                code = YES;
                if ([line hasPrefix:@"\x60\x60\x60"] && line.length > 3) codeLanguage = [[[line substringFromIndex:3] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] lowercaseString];
                if (![@[@"gherkin", @"feature", @"json", @"html", @"htm", @"xml", @"swift", @"javascript", @"js", @"jsx", @"mjs", @"cjs", @"python", @"py", @"bash", @"shell", @"sql", @"typescript", @"ts", @"tsx", @"mermaid", @"text", @""] containsObject:codeLanguage]) codeLanguage = @"text";
            }
            continue;
        }
        if (code) { [codeText appendFormat:@"%@\n", line]; continue; }
        if ([self appendMarkdownSpecialBlock:lines index:&lineIndex output:html depth:depth]) continue;
        if (portable && [line hasPrefix:@"|"]) {
            [html appendString:@"<p>"];
            while (lineIndex < lines.count && [lines[lineIndex] hasPrefix:@"|"]) {
                [html appendString:[self escape:lines[lineIndex++]]];
                if (lineIndex < lines.count && [lines[lineIndex] hasPrefix:@"|"]) [html appendString:@"<br>"];
            }
            [html appendString:@"</p>"];
            lineIndex--;
            continue;
        }
        NSString *columnWidths = nil;
        NSString *widthPrefix = @"<!-- agentmd-column-widths: ";
        BOOL headerRow = YES, headerColumn = NO, middle = NO;
        NSString *tableDirection = nil;
        NSUInteger tableIndex = lineIndex;
        while (!portable && tableIndex < lines.count) {
            NSString *marker = lines[tableIndex];
            if ([marker isEqualToString:@"<!-- agentmd-row-headers -->"]) {
                headerRow = YES; headerColumn = YES;
            } else if ([marker isEqualToString:@"<!-- agentmd-vertical-headers -->"]) {
                headerRow = NO; headerColumn = YES;
            } else if ([marker isEqualToString:@"<!-- agentmd-no-headers -->"]) {
                headerRow = NO; headerColumn = NO;
            } else if ([marker isEqualToString:@"<!-- agentmd-cell-align: middle -->"]) {
                middle = YES;
            } else if ([marker isEqualToString:@"<!-- agentmd-table-direction: rtl -->"]) {
                tableDirection = @"rtl";
            } else if ([marker isEqualToString:@"<!-- agentmd-table-direction: ltr -->"]) {
                tableDirection = @"ltr";
            } else if ([marker hasPrefix:widthPrefix] && [marker hasSuffix:@" -->"]) {
                NSString *value = [marker substringWithRange:NSMakeRange(widthPrefix.length, marker.length - widthPrefix.length - 4)];
                if ([value rangeOfString:@"^[1-9][0-9]{0,3}(,[1-9][0-9]{0,3})*$" options:NSRegularExpressionSearch].location != 0) break;
                columnWidths = value;
            } else break;
            tableIndex++;
        }
        if (!portable && tableIndex + 1 < lines.count && [lines[tableIndex] hasPrefix:@"|"] &&
            [lines[tableIndex + 1] hasPrefix:@"|"] && [lines[tableIndex + 1] containsString:@"---"]) {
            lineIndex = tableIndex;
            line = lines[tableIndex];
            [html appendString:@"<div class='notion-table'><div class='table-grid'><table"];
            if (headerColumn) [html appendString:headerRow ? @" data-row-headers" : @" data-vertical-headers"];
            else if (!headerRow) [html appendString:@" data-no-headers"];
            if (middle) [html appendString:@" data-cell-align='middle'"];
            if (tableDirection) [html appendFormat:@" dir='%@'", tableDirection];
            if (columnWidths) {
                NSArray<NSString *> *parts = [columnWidths componentsSeparatedByString:@","];
                NSInteger total = 0;
                for (NSString *part in parts) total += part.integerValue;
                if (total == 10000 && parts.count == [self tableCells:line].count)
                    [html appendFormat:@" data-column-widths='%@'", columnWidths];
            }
            [html appendString:@"><tr>"];
            NSArray<NSString *> *alignment = [self tableCells:lines[lineIndex + 1]];
            NSUInteger firstColumn = 0;
            for (NSString *cell in [self tableCells:line]) {
                NSString *tag = headerRow || (headerColumn && firstColumn == 0) ? @"th" : @"td";
                NSString *scope = headerRow ? @" scope='col'" : headerColumn && firstColumn == 0 ? @" scope='row'" : @"";
                [html appendFormat:@"<%@%@%@>%@</%@>", tag, scope, [self markdownTableAlignment:alignment column:firstColumn++], [self inlineHTML:cell], tag];
            }
            [html appendString:@"</tr>"];
            lineIndex += 2;
            while (lineIndex < lines.count && [lines[lineIndex] hasPrefix:@"|"]) {
                [html appendString:@"<tr>"];
                NSUInteger column = 0;
                for (NSString *cell in [self tableCells:lines[lineIndex]]) {
                    BOOL rowHeader = column == 0 && headerColumn;
                    NSString *tag = rowHeader ? @"th" : @"td";
                    [html appendFormat:@"<%@%@%@>%@</%@>", tag, rowHeader ? @" scope='row'" : @"",
                        [self markdownTableAlignment:alignment column:column++], [self inlineHTML:cell], tag];
                }
                [html appendString:@"</tr>"];
                lineIndex++;
            }
            [html appendString:@"</table></div><button contenteditable='false' class='add-column' aria-label='Add table column' title='Add a column'><span class='table-add-glyph' aria-hidden='true'>+</span></button><button contenteditable='false' class='add-row' aria-label='Add table row' title='Add a row'><span class='table-add-glyph' aria-hidden='true'>+</span></button></div>"];
            if (lineIndex < lines.count) lineIndex--;
            continue;
        }
        if (AgentMDIndent(line) < 4 && AgentMDListMarker(line)) {
            [self appendMarkdownList:lines index:&lineIndex output:html depth:0];
            lineIndex--;
            continue;
        }
        NSUInteger level = 0;
        while (level < line.length && level < 6 && [line characterAtIndex:level] == '#') level++;
        if (level && level < line.length && [line characterAtIndex:level] == ' ') {
            NSString *title = [line substringFromIndex:level + 1];
            [html appendFormat:@"<h%lu id=\"%@\">%@</h%lu>", (unsigned long)level, [self markdownHeadingID:title],
                [self inlineHTML:title], (unsigned long)level];
        } else if (line.length) [html appendFormat:@"<p>%@</p>", [self inlineHTML:line]];
    }
    if (code) {
        NSString *contents = [self escape:codeText];
        if (!portable && [codeLanguage isEqualToString:@"mermaid"]) [html appendFormat:@"<div class='mermaid-block' contenteditable='false'><pre class='mermaid-source'>%@</pre><div class='mermaid-diagram' aria-label='Mermaid diagram'></div></div>", contents];
        else [html appendFormat:@"<div class='code-wrap'><button contenteditable='false' class='copy-code' aria-label='Copy code'>Copy</button><pre spellcheck='false' class='language-%@'>\n%@</pre></div>", codeLanguage, contents];
    }
}
- (void)showError:(NSString *)message { NSAlert *alert = [[NSAlert alloc] init]; alert.messageText = @"Agent MD"; alert.informativeText = message; [alert runModal]; }
- (void)showSaveError:(NSString *)message {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Could not save this document";
    alert.informativeText = [NSString stringWithFormat:@"%@\nYour edits are still open.", message];
    [alert addButtonWithTitle:@"Save As…"];
    [alert addButtonWithTitle:@"Keep Editing"];
    if ([alert runModal] == NSAlertFirstButtonReturn) [self saveAs:nil];
}
- (BOOL)isDividerLine:(NSString *)line {
    NSUInteger leadingSpaces = 0;
    while (leadingSpaces < line.length && [line characterAtIndex:leadingSpaces] == ' ') leadingSpaces++;
    if (leadingSpaces > 3) return NO;
    unichar marker = 0;
    NSUInteger count = 0;
    for (NSUInteger index = leadingSpaces; index < line.length; index++) {
        unichar character = [line characterAtIndex:index];
        if (character == ' ' || character == '\t') continue;
        if (marker == 0) {
            if (character != '-' && character != '*' && character != '_') return NO;
            marker = character;
        } else if (character != marker) return NO;
        count++;
    }
    return count >= 3;
}
- (NSArray<NSString *> *)tableCells:(NSString *)line {
    NSArray *parts = [line componentsSeparatedByString:@"|"];
    if (parts.count < 3) return @[];
    NSMutableArray *cells = [NSMutableArray array];
    for (NSUInteger i = 1; i + 1 < parts.count; i++) [cells addObject:[parts[i] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]];
    return cells;
}
- (NSString *)inlineHTML:(NSString *)raw {
    NSMutableString *html = [NSMutableString string];
    NSUInteger index = 0;
    while (index < raw.length) {
        unichar character = [raw characterAtIndex:index];
        if (character == '\\' && index + 1 < raw.length && [@"\\`*_{}[]()#+-.!<>|~^=$:" rangeOfString:[raw substringWithRange:NSMakeRange(index + 1, 1)]].location != NSNotFound) {
            [html appendFormat:@"<span %@>%@</span>", [self markdownSourceAttribute:[raw substringWithRange:NSMakeRange(index, 2)]],
                [self escape:[raw substringWithRange:NSMakeRange(index + 1, 1)]]];
            index += 2;
            continue;
        }
        if (character == '`') {
            NSUInteger count = 1;
            while (index + count < raw.length && [raw characterAtIndex:index + count] == '`') count++;
            NSString *marker = [raw substringWithRange:NSMakeRange(index, count)];
            NSRange end = [raw rangeOfString:marker options:0 range:NSMakeRange(index + count, raw.length - index - count)];
            if (end.location != NSNotFound) {
                [html appendFormat:@"<code>%@</code>", [self escape:[raw substringWithRange:NSMakeRange(index + count, end.location - index - count)]]];
                index = NSMaxRange(end);
                continue;
            }
        }
        NSString *token = [self markdownInlineToken:raw at:&index];
        if (token) { [html appendString:token]; continue; }
        if (character == '*' || character == '_') {
            NSUInteger count = 1;
            while (index + count < raw.length && count < 3 && [raw characterAtIndex:index + count] == character) count++;
            NSString *marker = [raw substringWithRange:NSMakeRange(index, count)];
            NSRange end = [raw rangeOfString:marker options:0 range:NSMakeRange(index + count, raw.length - index - count)];
            BOOL insideWord = character == '_' && index > 0 && [NSCharacterSet.alphanumericCharacterSet characterIsMember:[raw characterAtIndex:index - 1]];
            if (!insideWord && end.location != NSNotFound && end.location > index + count) {
                NSString *content = [self inlineHTML:[raw substringWithRange:NSMakeRange(index + count, end.location - index - count)]];
                if (count == 3) [html appendFormat:@"<strong><em>%@</em></strong>", content];
                else [html appendFormat:count == 2 ? @"<strong>%@</strong>" : @"<em>%@</em>", content];
                index = NSMaxRange(end);
                continue;
            }
        }
        NSRange composed = [raw rangeOfComposedCharacterSequenceAtIndex:index];
        [html appendString:[self escape:[raw substringWithRange:composed]]];
        index = NSMaxRange(composed);
    }
    return html;
}

- (void)applyMermaidEdit:(NSDictionary *)edit {
    if (![edit isKindOfClass:NSDictionary.class] || ![edit[@"source"] isKindOfClass:NSString.class] || ![edit[@"index"] isKindOfClass:NSNumber.class]) return;
    NSRegularExpression *pattern = [NSRegularExpression regularExpressionWithPattern:@"^```mermaid[^\\n]*\\n([\\s\\S]*?)^```[ \\t]*$" options:NSRegularExpressionAnchorsMatchLines error:nil];
    NSArray<NSTextCheckingResult *> *matches = [pattern matchesInString:self.editor.string options:0 range:NSMakeRange(0, self.editor.string.length)];
    NSInteger index = [edit[@"index"] integerValue];
    if (index < 0 || (![self isMermaidDocument] && (NSUInteger)index >= matches.count)) return;
    NSRange range = [self isMermaidDocument] ? NSMakeRange(0, self.editor.string.length) : [matches[(NSUInteger)index] rangeAtIndex:1];
    NSString *replacement = [edit[@"source"] stringByAppendingString:@"\n"];
    if ([[self.editor.string substringWithRange:range] isEqualToString:replacement]) return;
    self.syncingPreview = YES;
    [self.editor breakUndoCoalescing];
    [self.editor insertText:replacement replacementRange:range];
    [self.editor breakUndoCoalescing];
    self.syncingPreview = NO;
    // Canvas edits update the source without reloading the rendered pane.
    // Refresh the offsets used to map selections below the changed block.
    NSData *data = [NSJSONSerialization dataWithJSONObject:@[@(self.previewGeneration), self.editor.string] options:0 error:nil];
    NSString *arguments = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    [self.preview evaluateJavaScript:[NSString stringWithFormat:@"window.agentMDRefreshSelectionSource?.(...%@)", arguments] completionHandler:nil];
    [self updateStatus:@"Unsaved changes"];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autosave) object:nil];
    if (self.fileURL) [self performSelector:@selector(autosave) withObject:nil afterDelay:0.9];
}
- (void)applyLiveMarkdown:(NSString *)updated {
    if (![updated isKindOfClass:NSString.class] || [updated isEqualToString:self.editor.string]) return;
    self.syncingPreview = YES;
    NSString *old = self.editor.string;
    NSUInteger prefix = 0, limit = MIN(old.length, updated.length);
    while (prefix < limit && [old characterAtIndex:prefix] == [updated characterAtIndex:prefix]) prefix++;
    NSUInteger suffix = 0;
    while (suffix < old.length - prefix && suffix < updated.length - prefix && [old characterAtIndex:old.length - suffix - 1] == [updated characterAtIndex:updated.length - suffix - 1]) suffix++;
    NSRange changed = NSMakeRange(prefix, old.length - prefix - suffix);
    [self.editor insertText:[updated substringWithRange:NSMakeRange(prefix, updated.length - prefix - suffix)] replacementRange:changed];
    [self.editor scrollRangeToVisible:NSMakeRange(prefix, 0)];
    self.syncingPreview = NO;
    [self updateStatus:@"Unsaved changes"];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autosave) object:nil];
    if (self.fileURL) [self performSelector:@selector(autosave) withObject:nil afterDelay:0.9];
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message
                    replyHandler:(void (^)(id, NSString *))reply {
    if ([message.name isEqualToString:@"sampleHexColor"]) {
        if (!message.frameInfo.isMainFrame || message.webView != self.preview || self.mode == 1 || self.samplingPreviewColor ||
            ![message.body isKindOfClass:NSNumber.class] || [message.body unsignedIntegerValue] != self.previewGeneration) {
            reply(nil, @"The editor cannot sample a color now.");
            return;
        }
        self.samplingPreviewColor = YES;
        AgentMDSampleHexColor(^(NSString *color) {
            self.samplingPreviewColor = NO;
            reply(color ?: NSNull.null, nil);
        });
        return;
    }
    NSDictionary *request = [message.body isKindOfClass:NSDictionary.class] ? message.body : nil;
    NSString *source = [request[@"source"] isKindOfClass:NSString.class] ? request[@"source"] : nil;
    NSNumber *generation = [request[@"generation"] isKindOfClass:NSNumber.class] ? request[@"generation"] : nil;
    if (!message.frameInfo.isMainFrame || message.webView != self.preview || self.mode != 2 ||
        !generation || generation.unsignedIntegerValue != self.previewGeneration || !source.length || source.length > 1000000) {
        reply(nil, @"The editor changed before Markdown could be inserted.");
        return;
    }
    reply([self markdownFragment:source], nil);
}
- (void)userContentController:(WKUserContentController *)userContentController didReceiveScriptMessage:(WKScriptMessage *)message {
    if ([message.name isEqual:@"themeStudio"]) { [self handleThemeStudioMessage:message]; return; }
    if ([message.name isEqual:@"agentUI"]) {
        if (message.webView==self.preview && message.frameInfo.mainFrame && [message.body isKindOfClass:NSDictionary.class]) [self handleAgentUI:message.body];
        return;
    }
    if ([message.name isEqual:@"assistant"]) {
        if (self.reviewWeb && message.webView==self.reviewWeb && message.frameInfo.mainFrame && [message.body isKindOfClass:NSDictionary.class]) [self reviewAction:message.body];
        return;
    }
    if ([message.name isEqualToString:@"projectBoard"]) { [self handleProjectBoardMessage:message]; return; }
    if ([message.name isEqualToString:@"iconPicked"]) {
        if (message.webView != self.iconPickerWindow.contentView || !message.frameInfo.isMainFrame || ![message.body isKindOfClass:NSString.class]) return;
        NSString *icon = message.body;
        [self setPageIcon:icon.length ? icon : nil forURL:self.iconPickerURL];
        [self.iconPickerWindow close];
        self.iconPickerURL = nil;
        [self updatePreview];
        return;
    }
    if ([message.name isEqualToString:@"openLinkedJSON"]) {
        if (message.webView == self.preview && message.frameInfo.isMainFrame &&
            [message.body isKindOfClass:NSDictionary.class]) [self openLinkedJSON:message.body];
        return;
    }
    if ([message.name isEqualToString:@"writeLinkedJSON"]) {
        if (message.webView == self.linkedJSONWindow.contentView && message.frameInfo.isMainFrame &&
            [message.body isKindOfClass:NSDictionary.class]) [self writeLinkedJSON:message.body];
        return;
    }
    if ([message.name isEqualToString:@"exportJSONTable"] || [message.name isEqualToString:@"jsonTablePreferences"]) {
        NSWindow *window = message.webView == self.jsonTableWindow.contentView ? self.jsonTableWindow :
            message.webView == self.linkedJSONWindow.contentView ? self.linkedJSONWindow : nil;
        if (!window || !message.frameInfo.isMainFrame) return;
        if ([message.name isEqualToString:@"exportJSONTable"] && [message.body isKindOfClass:NSString.class]) {
            [self saveJSONTableHTML:message.body inWindow:window];
        } else if ([message.name isEqualToString:@"jsonTablePreferences"] && [message.body isKindOfClass:NSDictionary.class]) {
            [self storeJSONTablePreferences:message.body];
        }
        return;
    }
    if ([message.name isEqualToString:@"openLink"]) {
        if(message.frameInfo.isMainFrame && [message.body isKindOfClass:NSString.class]) [self activateResourceLink:message.body];
        return;
    }
    if ([message.name isEqualToString:@"resourceAction"]) {
        if (!message.frameInfo.isMainFrame || self.mode==1) return;
        NSString *action=[message.body isKindOfClass:NSString.class] ? message.body : @"";
        if ([action isEqualToString:@"page"]) [self newSubpage:nil];
        else if ([action isEqualToString:@"attachment"]) [self attachFiles:nil];
        else if ([action isEqualToString:@"link"]) [self insertLink:nil];
        return;
    }
    if ([message.name isEqualToString:@"exportCanvas"]) {
        if (message.webView == self.preview && message.frameInfo.isMainFrame &&
            [message.body isKindOfClass:NSDictionary.class]) [self exportCanvas:message.body];
        return;
    }
    if ([message.name isEqualToString:@"canvasFullscreen"]) {
        if (!message.frameInfo.isMainFrame || ![message.body isKindOfClass:NSNumber.class]) return;
        if ([message.body boolValue]) [self enterCanvasFullscreen]; else [self exitCanvasFullscreen];
        return;
    }
    if ([message.name isEqualToString:@"previewSelection"]) {
        NSResponder *responder = self.window.firstResponder;
        if (self.mode != 1 && !([responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:self.preview])) return;
        NSDictionary *selection = [message.body isKindOfClass:NSDictionary.class] ? message.body : nil;
        if (![selection[@"generation"] isKindOfClass:NSNumber.class] || [selection[@"generation"] unsignedIntegerValue] != self.previewGeneration) return;
        if (![selection[@"location"] isKindOfClass:NSNumber.class] || ![selection[@"length"] isKindOfClass:NSNumber.class]) return;
        NSRange range = NSMakeRange([selection[@"location"] unsignedIntegerValue], [selection[@"length"] unsignedIntegerValue]);
        if (range.location <= self.editor.string.length && range.length <= self.editor.string.length - range.location && [[self.editor.string substringWithRange:range] isEqual:selection[@"text"]]) {
            self.editor.selectedRange = range;
            [self.editor scrollRangeToVisible:range];
        }
        return;
    }
    if ([message.name isEqualToString:@"mermaidEdited"]) { if (self.mode != 1) [self applyMermaidEdit:message.body]; return; }
    if ([message.name isEqualToString:@"previewEdited"]) {
        if (!message.frameInfo.isMainFrame || self.mode == 1 || [self isMermaidDocument] || [self isJSONDocument]) return;
        NSString *updated;
        if ([message.body isKindOfClass:NSDictionary.class]) {
            NSDictionary *edit = message.body;
            if (![edit[@"generation"] isKindOfClass:NSNumber.class] ||
                [edit[@"generation"] unsignedIntegerValue] != self.previewGeneration) return;
            if (edit[@"original"] && ![self.editor.string isEqual:edit[@"original"]]) { [self updatePreview]; return; }
            updated = edit[@"updated"];
        } else updated = message.body;
        [self applyLiveMarkdown:updated];
        return;
    }
    if (![message.name isEqualToString:@"copyCode"] || ![message.body isKindOfClass:NSString.class]) return;
    NSPasteboard *pasteboard = NSPasteboard.generalPasteboard;
    [pasteboard clearContents];
    [pasteboard setString:(NSString *)message.body forType:NSPasteboardTypeString];
    [self updateStatus:@"Copied code"];
}
@end

#ifdef AGENTMD_RAPID_RENDERER
#import "../RapidNotes/MarkdownRenderer.h"

NSString *AgentMDRenderRapidMarkdown(NSString *source, NSURL *file, NSURL *resources,
                                    NSInteger theme, NSInteger direction, NSUInteger generation) {
    AgentMarkDelegate *renderer = [AgentMarkDelegate new];
    renderer.renderMarkdown = source;
    renderer.fileURL = file;
    renderer.renderResources = resources;
    renderer.themeMode = theme;
    renderer.directionMode = direction;
    renderer.darkMode = theme == 1 || theme == 3 || theme == 4;
    renderer.modernNavigation = YES;
    return [renderer previewDocument:[renderer previewHTMLForMode:2] mode:2 generation:generation];
}
NSString *AgentMDRenderMarkdownFragment(NSString *source, NSURL *file, NSURL *resources) {
    AgentMarkDelegate *renderer = [AgentMarkDelegate new];
    renderer.fileURL = file;
    renderer.renderResources = resources;
    renderer.modernNavigation = YES;
    return [renderer markdownFragment:source];
}

#else
int main(int argc, const char *argv[]) {
    @autoreleasepool { NSApplication *app = NSApplication.sharedApplication; AgentMarkDelegate *delegate = [AgentMarkDelegate new]; app.delegate = delegate; app.activationPolicy = NSApplicationActivationPolicyRegular; [app run]; }
    return 0;
}
#endif
