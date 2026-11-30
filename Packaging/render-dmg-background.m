#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>

static const CGFloat canvasHeight = 500.0;

static NSColor *Color(uint32_t hex) {
    return [NSColor colorWithSRGBRed:((hex >> 16) & 0xff) / 255.0
                              green:((hex >> 8) & 0xff) / 255.0
                               blue:(hex & 0xff) / 255.0
                              alpha:1.0];
}

static NSRect RectFromTop(CGFloat x, CGFloat top, CGFloat width, CGFloat height) {
    return NSMakeRect(x, canvasHeight - top - height, width, height);
}

static void DrawText(NSString *value, CGFloat x, CGFloat top, CGFloat width, CGFloat height,
                     NSFont *font, NSColor *foreground) {
    [value drawInRect:RectFromTop(x, top, width, height)
       withAttributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: foreground}];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 4) {
            fprintf(stderr, "Usage: render-dmg-background <assets directory> <output PNG> <version>\n");
            return 1;
        }

        NSString *assetsPath = [NSString stringWithUTF8String:argv[1]];
        NSString *outputPath = [NSString stringWithUTF8String:argv[2]];
        NSString *version = [NSString stringWithUTF8String:argv[3]];
        for (NSString *name in @[@"Fraunces-Variable.ttf", @"Inter-Variable.ttf"]) {
            NSURL *fontURL = [NSURL fileURLWithPath:[assetsPath stringByAppendingPathComponent:name]];
            CTFontManagerRegisterFontsForURL((__bridge CFURLRef)fontURL, kCTFontManagerScopeProcess, NULL);
        }

        NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes:NULL pixelsWide:760 pixelsHigh:500
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
            colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        if (!bitmap) return 1;
        NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:context];

        [Color(0xF9F8F3) setFill];
        NSRectFill(RectFromTop(0, 0, 760, 500));
        [Color(0x00A693) setFill];
        NSRectFill(RectFromTop(0, 0, 7, 500));

        NSFont *fraunces = [NSFont fontWithName:@"Fraunces" size:40] ?: [NSFont fontWithName:@"Georgia" size:40];
        NSFont *inter = [NSFont fontWithName:@"Inter" size:15] ?: [NSFont systemFontOfSize:15];
        NSFont *interMedium = [NSFont fontWithName:@"Inter Medium" size:17] ?: [NSFont systemFontOfSize:17 weight:NSFontWeightMedium];
        NSFont *interSmall = [NSFont fontWithName:@"Inter" size:13] ?: [NSFont systemFontOfSize:13];
        NSFont *mono = [NSFont fontWithName:@"Cascadia Code" size:13] ?: [NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular];

        DrawText(@"Install Agent MD", 42, 30, 670, 56, fraunces, Color(0x00A693));
        DrawText([NSString stringWithFormat:@"A calm place for your Markdown files.  ·  Version %@", version], 44, 91, 670, 25, inter, Color(0x75736A));

        [Color(0xD8D5C9) setStroke];
        NSBezierPath *divider = [NSBezierPath bezierPath];
        divider.lineWidth = 1;
        [divider moveToPoint:NSMakePoint(44, canvasHeight - 129)];
        [divider lineToPoint:NSMakePoint(716, canvasHeight - 129)];
        [divider stroke];

        DrawText(@"01", 45, 150, 38, 25, mono, Color(0x00A693));
        DrawText(@"Drag Agent MD to Applications", 87, 148, 615, 30, interMedium, Color(0x185F53));

        // Finder places the app and Applications icons on either side of this arrow.
        NSBezierPath *arrow = [NSBezierPath bezierPath];
        arrow.lineWidth = 2;
        arrow.lineCapStyle = NSLineCapStyleRound;
        [arrow moveToPoint:NSMakePoint(320, canvasHeight - 272)];
        [arrow lineToPoint:NSMakePoint(436, canvasHeight - 272)];
        [Color(0xB39122) setStroke];
        [arrow stroke];
        NSBezierPath *arrowTip = [NSBezierPath bezierPath];
        [arrowTip moveToPoint:NSMakePoint(436, canvasHeight - 272)];
        [arrowTip lineToPoint:NSMakePoint(426, canvasHeight - 265)];
        [arrowTip lineToPoint:NSMakePoint(426, canvasHeight - 279)];
        [arrowTip closePath];
        [Color(0xB39122) setFill];
        [arrowTip fill];

        DrawText(@"02", 45, 379, 38, 25, mono, Color(0x00A693));
        DrawText(@"Open Agent MD from Applications", 87, 377, 615, 30, interMedium, Color(0x185F53));

        NSBezierPath *note = [NSBezierPath bezierPathWithRoundedRect:RectFromTop(43, 419, 674, 65)
                                                            xRadius:8 yRadius:8];
        [Color(0xF8EFE3) setFill];
        [note fill];
        [Color(0xB39122) setFill];
        NSRectFill(RectFromTop(43, 419, 4, 65));
        DrawText(@"If macOS blocks the first launch", 61, 430, 630, 18, interSmall, Color(0x5F5D55));
        DrawText(@"System Settings  →  Privacy & Security  →  Open Anyway", 61, 451, 630, 21,
                 interSmall, Color(0x185F53));

        [NSGraphicsContext restoreGraphicsState];
        NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        if (![png writeToFile:outputPath atomically:YES]) {
            fprintf(stderr, "Could not write the installer background\n");
            return 1;
        }
        return 0;
    }
}
