//
//  NVTheme.h
//  Notation
//
//  MultiMarkdown Composer editor themes (.theme JSON or property list).

#import <Cocoa/Cocoa.h>

enum {
	NVThemeStyleForeground = 1 << 0,
	NVThemeStyleBackground = 1 << 1,
	NVThemeStyleMarkupForeground = 1 << 2,
	NVThemeStyleBold = 1 << 3,
	NVThemeStyleItalic = 1 << 4,
	NVThemeStyleStrikethrough = 1 << 5,
	NVThemeStyleMono = 1 << 6,
	NVThemeStyleFontName = 1 << 7,
	NVThemeStyleFontScale = 1 << 8
};

@interface NVThemeStyle : NSObject <NSCopying> {
	NSUInteger presentMask;
	NSColor *foregroundColor;
	NSColor *backgroundColor;
	NSColor *markupForegroundColor;
	NSString *fontName;
	CGFloat fontScale;
	BOOL bold;
	BOOL italic;
	BOOL strikethrough;
	BOOL mono;
}

+ (NVThemeStyle *)styleWithDictionary:(NSDictionary *)dict;
+ (NVThemeStyle *)styleWithForegroundColor:(NSColor *)color;
+ (NVThemeStyle *)styleWithForegroundColor:(NSColor *)foreground backgroundColor:(NSColor *)background;
+ (NVThemeStyle *)highlightStyleFromThemeStyle:(NVThemeStyle *)themeStyle;
+ (NVThemeStyle *)criticStyleForKind:(NSString *)kind fromThemeStyle:(NVThemeStyle *)themeStyle;
- (NVThemeStyle *)styleByOverlayingStyle:(NVThemeStyle *)overlay;
- (NSColor *)foregroundColor;
- (NSColor *)backgroundColor;
- (NSColor *)markupForegroundColor;
- (BOOL)isBold;
- (BOOL)isItalic;
- (BOOL)isStrikethrough;
- (NSFont *)fontBasedOnFont:(NSFont *)baseFont;

@end

@interface NVEditorTheme : NSObject {
	NSString *name;
	NSString *filename;
	NSColor *backgroundColor;
	NSColor *foregroundColor;
	NSColor *windowBackgroundColor;
	NSColor *windowForegroundColor;
	NSColor *caretColor;
	NSColor *selectionBackgroundColor;
	CGFloat editorLineHeight;
	NSDictionary *styles;
}

+ (NVEditorTheme *)themeWithData:(NSData *)data filename:(NSString *)filename;
- (NSString *)name;
- (NSString *)filename;
- (NVThemeStyle *)styleForKey:(NSString *)key;
- (NVThemeStyle *)styleForHeadingLevel:(NSUInteger)level;
- (NSColor *)windowBackgroundColor;
- (NSColor *)windowForegroundColor;
- (NSColor *)editorBackgroundColor;
- (NSColor *)editorForegroundColor;
- (NSColor *)editorCaretColor;
- (NSColor *)editorSelectionColor;
/* textView.lineHeight from the theme, or 0 when unset. */
- (CGFloat)editorLineHeight;
- (NSColor *)listBackgroundColor;
- (NSColor *)listForegroundColor;
- (NSColor *)listSelectionColor;
- (NSColor *)listInactiveSelectionColor;
- (NSColor *)listSelectionForegroundColor;
- (NSColor *)listInactiveSelectionForegroundColor;
- (BOOL)isDynamic;
/* Resolved theme for one appearance. A static theme returns itself. */
- (NVEditorTheme *)themeForDarkAppearance:(BOOL)dark;

@end

BOOL NVThemeColorIsLight(NSColor *color);
NSColor *NVReadableTextColor(NSColor *preferred, NSColor *background);
NSColor *NVColorResolvedInAppearance(NSColor *color, NSAppearance *appearance);
NSColor *NVWindowChromeColor(void);
BOOL NVSystemAppearanceIsDark(void);
/* A theme window background decides field contrast. With none, the system appearance decides. */
BOOL NVFieldEditorContrastIsDark(NSColor *themeWindowBackground);
