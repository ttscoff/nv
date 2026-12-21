#import <Cocoa/Cocoa.h>
#import <stdio.h>
#import "NVTheme.h"
#import "NVThemeManager.h"
#import "PreviewController.h"

static int gFailures = 0;

static void expectTrue(BOOL condition, const char *what) {
	if (!condition) {
		fprintf(stderr, "FAIL %s\n", what);
		gFailures++;
	}
}

static NSString *hexOf(NSColor *color) {
	NSColor *rgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
	if (!rgb)
		return nil;
	return [NSString stringWithFormat:@"#%02x%02x%02x",
		(int)lround([rgb redComponent] * 255.0),
		(int)lround([rgb greenComponent] * 255.0),
		(int)lround([rgb blueComponent] * 255.0)];
}

static void expectColor(NSColor *color, NSString *hex, const char *what) {
	NSString *actual = hexOf(color);
	if (![actual isEqualToString:hex]) {
		fprintf(stderr, "FAIL %s (got %s, want %s)\n", what, [actual UTF8String] ?: "nil", [hex UTF8String]);
		gFailures++;
	}
}

static NVEditorTheme *themeFromString(NSString *text, NSString *filename) {
	return [NVEditorTheme themeWithData:[text dataUsingEncoding:NSUTF8StringEncoding] filename:filename];
}

static NSString *sourceNamed(NSString *name) {
	return [NSString stringWithContentsOfFile:name encoding:NSUTF8StringEncoding error:NULL];
}

static NSString *methodBody(NSString *source, NSString *signature) {
	NSRange start = [source rangeOfString:signature];
	if (start.location == NSNotFound)
		return nil;
	NSUInteger searchFrom = NSMaxRange(start);
	NSRange next = [source rangeOfString:@"\n- (" options:0 range:NSMakeRange(searchFrom, [source length] - searchFrom)];
	NSUInteger end = next.location == NSNotFound ? [source length] : next.location;
	return [source substringWithRange:NSMakeRange(start.location, end - start.location)];
}

static void expectContains(NSString *haystack, NSString *needle, const char *what) {
	if (!haystack || [haystack rangeOfString:needle].location == NSNotFound) {
		fprintf(stderr, "FAIL %s\n", what);
		gFailures++;
	}
}

static void expectMissing(NSString *haystack, NSString *needle, const char *what) {
	if (haystack && [haystack rangeOfString:needle].location != NSNotFound) {
		fprintf(stderr, "FAIL %s\n", what);
		gFailures++;
	}
}

int main(void) {
	NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

	NVEditorTheme *fixed = themeFromString(@"{\"backgroundColor\":\"#f4f1ea\",\"textView\":{\"foregroundColor\":\"#2c2825\",\"backgroundColor\":\"#fbfaf7\"},\"heading\":{\"foregroundColor\":\"#8c3a32\",\"bold\":1}}", @"Paper.theme");
	expectTrue(![fixed isDynamic], "a theme without light or dark is static");
	expectColor([[fixed themeForDarkAppearance:NO] editorBackgroundColor], @"#fbfaf7", "static theme background in light appearance");
	expectColor([[fixed themeForDarkAppearance:YES] editorBackgroundColor], @"#fbfaf7", "static theme background in dark appearance");
	expectColor([[fixed themeForDarkAppearance:YES] editorForegroundColor], @"#2c2825", "static theme foreground in dark appearance");

	NSString *both = @"{"
		"\"backgroundColor\":\"#eeeeee\","
		"\"foregroundColor\":\"#111111\","
		"\"caretColor\":\"#ff0000\","
		"\"textView\":{\"backgroundColor\":\"#fafafa\",\"foregroundColor\":\"#222222\"},"
		"\"heading\":{\"bold\":1,\"foregroundColor\":\"#80412d\"},"
		"\"light\":{\"textView\":{\"backgroundColor\":\"#f6f2ec\",\"foregroundColor\":\"#233043\"}},"
		"\"dark\":{\"backgroundColor\":\"#04395e\",\"textView\":{\"backgroundColor\":\"#031d44\",\"foregroundColor\":\"#dab785\"},\"heading\":{\"foregroundColor\":\"#d5896f\"}}"
		"}";
	NVEditorTheme *dynamic = themeFromString(both, @"Ocean.theme");
	expectTrue([dynamic isDynamic], "a theme with light and dark sections is dynamic");
	NVEditorTheme *light = [dynamic themeForDarkAppearance:NO];
	NVEditorTheme *dark = [dynamic themeForDarkAppearance:YES];
	expectColor([light editorBackgroundColor], @"#f6f2ec", "light section sets the editor background");
	expectColor([light editorForegroundColor], @"#233043", "light section sets the editor foreground");
	expectColor([dark editorBackgroundColor], @"#031d44", "dark section sets the editor background");
	expectColor([dark editorForegroundColor], @"#dab785", "dark section sets the editor foreground");
	expectColor([dark windowBackgroundColor], @"#04395e", "dark section sets the window background");
	expectColor([light windowBackgroundColor], @"#eeeeee", "light appearance keeps the top-level window background");
	expectColor([dark editorCaretColor], @"#ff0000", "top-level caret remains when the dark section omits it");
	expectColor([[light styleForKey:@"heading"] foregroundColor], @"#80412d", "light appearance keeps the top-level heading color");
	expectColor([[dark styleForKey:@"heading"] foregroundColor], @"#d5896f", "dark section overrides the heading color");
	expectTrue([[dark styleForKey:@"heading"] isBold], "dark heading keeps bold from the top-level heading");
	expectTrue([dynamic styleForKey:@"light"] == nil, "light is not a syntax style");
	expectTrue([dynamic styleForKey:@"dark"] == nil, "dark is not a syntax style");
	expectTrue([dark styleForKey:@"light"] == nil && [dark styleForKey:@"dark"] == nil, "resolved theme has no light or dark style");

	NVEditorTheme *onlyDark = themeFromString(@"{\"textView\":{\"backgroundColor\":\"#f6f2ec\",\"foregroundColor\":\"#233043\"},\"dark\":{\"textView\":{\"backgroundColor\":\"#031d44\",\"foregroundColor\":\"#dab785\"}}}", @"OnlyDark.theme");
	expectTrue([onlyDark isDynamic], "a theme with only dark is dynamic");
	expectColor([[onlyDark themeForDarkAppearance:NO] editorBackgroundColor], @"#f6f2ec", "only dark uses top-level background in light appearance");
	expectColor([[onlyDark themeForDarkAppearance:YES] editorBackgroundColor], @"#031d44", "only dark uses dark background in dark appearance");

	NVEditorTheme *onlyLight = themeFromString(@"{\"textView\":{\"backgroundColor\":\"#031d44\",\"foregroundColor\":\"#dab785\"},\"light\":{\"textView\":{\"backgroundColor\":\"#f6f2ec\",\"foregroundColor\":\"#233043\"}}}", @"OnlyLight.theme");
	expectTrue([onlyLight isDynamic], "a theme with only light is dynamic");
	expectColor([[onlyLight themeForDarkAppearance:NO] editorBackgroundColor], @"#f6f2ec", "only light uses light background in light appearance");
	expectColor([[onlyLight themeForDarkAppearance:YES] editorBackgroundColor], @"#031d44", "only light uses top-level background in dark appearance");

	NVEditorTheme *notDictionary = themeFromString(@"{\"textView\":{\"backgroundColor\":\"#fbfaf7\"},\"dark\":\"night\"}", @"String.theme");
	expectTrue(![notDictionary isDynamic], "a dark key that is not a dictionary leaves the theme static");

	NSString *plist = @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
		"<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">"
		"<plist version=\"1.0\"><dict>"
		"<key>textView</key><dict><key>backgroundColor</key><string>#f6f2ec</string></dict>"
		"<key>dark</key><dict><key>textView</key><dict><key>backgroundColor</key><string>#031d44</string></dict></dict>"
		"</dict></plist>";
	NVEditorTheme *plistTheme = themeFromString(plist, @"Ocean.plist");
	expectTrue([plistTheme isDynamic], "a property-list theme with a dark section is dynamic");
	expectColor([[plistTheme themeForDarkAppearance:NO] editorBackgroundColor], @"#f6f2ec", "property-list theme uses top-level background in light appearance");
	expectColor([[plistTheme themeForDarkAppearance:YES] editorBackgroundColor], @"#031d44", "property-list theme uses dark background in dark appearance");

	BOOL systemDark = NVSystemAppearanceIsDark();
	expectColor([dynamic editorBackgroundColor], systemDark ? @"#031d44" : @"#f6f2ec", "public getter uses the system appearance");

	[NSApplication sharedApplication];
	NSAppearance *previousAppAppearance = [[NSApp appearance] retain];
	NSAppearance *aqua = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
	NSAppearance *darkAqua = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];

	[NSApp setAppearance:aqua];
	expectTrue(!NVSystemAppearanceIsDark(), "Aqua NSApp appearance is light");
	expectColor([dynamic editorBackgroundColor], @"#f6f2ec", "dynamic editor background follows a light NSApp appearance");
	expectColor([dynamic editorForegroundColor], @"#233043", "dynamic editor foreground follows a light NSApp appearance");
	expectColor([dynamic windowBackgroundColor], @"#eeeeee", "dynamic window background follows a light NSApp appearance");
	expectColor([[dynamic styleForKey:@"heading"] foregroundColor], @"#80412d", "dynamic heading color follows a light NSApp appearance");
	expectColor([dynamic listBackgroundColor], @"#eeeeee", "dynamic list background follows a light NSApp appearance");
	expectTrue(NVThemeColorIsLight([dynamic windowBackgroundColor]), "light variant window background is light for window chrome");
	expectColor([fixed editorBackgroundColor], @"#fbfaf7", "static theme ignores a light NSApp appearance");

	[NSApp setAppearance:darkAqua];
	expectTrue(NVSystemAppearanceIsDark(), "Dark Aqua NSApp appearance is dark");
	expectColor([dynamic editorBackgroundColor], @"#031d44", "dynamic editor background follows a dark NSApp appearance");
	expectColor([dynamic editorForegroundColor], @"#dab785", "dynamic editor foreground follows a dark NSApp appearance");
	expectColor([dynamic windowBackgroundColor], @"#04395e", "dynamic window background follows a dark NSApp appearance");
	expectColor([[dynamic styleForKey:@"heading"] foregroundColor], @"#d5896f", "dynamic heading color follows a dark NSApp appearance");
	expectColor([dynamic listBackgroundColor], @"#04395e", "dynamic list background follows a dark NSApp appearance");
	expectTrue(!NVThemeColorIsLight([dynamic windowBackgroundColor]), "dark variant window background is dark for window chrome");
	expectColor([fixed editorBackgroundColor], @"#fbfaf7", "static theme ignores a dark NSApp appearance");

	NSColor *lightWindow = [light windowBackgroundColor];
	NSColor *darkWindow = [dark windowBackgroundColor];
	[NSApp setAppearance:darkAqua];
	expectTrue(!NVFieldEditorContrastIsDark(lightWindow),
		"a light theme window keeps dark field text when NSApp is dark");
	expectTrue(NVFieldEditorContrastIsDark(darkWindow),
		"a dark theme window keeps light field text when NSApp is dark");
	expectTrue(NVFieldEditorContrastIsDark(nil),
		"Default field contrast follows a dark system appearance");
	[NSApp setAppearance:aqua];
	expectTrue(!NVFieldEditorContrastIsDark(lightWindow),
		"a light theme window keeps dark field text when NSApp is light");
	expectTrue(NVFieldEditorContrastIsDark(darkWindow),
		"a dark theme window keeps light field text when NSApp is light");
	expectTrue(!NVFieldEditorContrastIsDark(nil),
		"Default field contrast follows a light system appearance");

	[NSApp setAppearance:previousAppAppearance];
	[previousAppAppearance release];

	NSString *themeSource = sourceNamed(@"NVTheme.m");
	NSString *appearanceFn = methodBody(themeSource, @"BOOL NVSystemAppearanceIsDark(void)");
	expectContains(appearanceFn, @"[NSApp effectiveAppearance]", "NVSystemAppearanceIsDark reads NSApp effectiveAppearance");

	NSString *controller = sourceNamed(@"AppController.m");
	NSString *appearanceHandler = methodBody(controller, @"- (void)appearanceDidChange:(NSNotification *)note {");
	expectContains(appearanceHandler, @"[self updateColorScheme]", "appearanceDidChange refreshes the color scheme");
	expectContains(appearanceHandler, @"[textView updateTextColors]", "appearanceDidChange repaints the open editor");
	expectContains(appearanceHandler, @"invalidateNoteBodyParagraphStyle", "appearanceDidChange invalidates cached note attributes");
	expectContains(controller, @"AppleInterfaceThemeChangedNotification", "system appearance changes call the appearance handler");
	expectContains(controller, @"NSSystemColorsDidChangeNotification", "system color changes call the appearance handler");

	NSString *colorScheme = methodBody(controller, @"- (void)updateColorScheme{");
	expectContains(colorScheme, @"[self applyNotesListChrome]", "color scheme refresh paints the notes list");
	expectContains(colorScheme, @"[textView updateTextColors]", "color scheme refresh paints the editor");
	expectContains(colorScheme, @"[self updateWordCounterChrome]", "color scheme refresh paints the search field chrome");
	expectContains(colorScheme, @"[self refreshListEditorDivider]", "color scheme refresh paints the window chrome");

	NSString *windowChrome = methodBody(controller, @"- (void)applyWindowChrome {");
	expectContains(windowChrome, @"NVWindowChromeColor()", "window chrome reads the current theme window color");
	expectContains(windowChrome, @"NVThemeColorIsLight(chrome)", "window controls follow the current window background lightness");

	NSString *editorPaint = methodBody(sourceNamed(@"LinkingEditor.m"), @"- (void)updateTextColors {");
	expectContains(editorPaint, @"[editorTheme editorForegroundColor]", "editor paint reads the active theme foreground");
	expectContains(editorPaint, @"[editorTheme editorBackgroundColor]", "editor paint reads the active theme background");
	expectContains(editorPaint, @"[editorTheme editorSelectionColor]", "editor paint reads the active theme selection");
	expectContains(editorPaint, @"[self highlightMarkdownSyntax]", "editor paint refreshes syntax highlighting");
	expectContains(editorPaint, @"[self nv_noteFindBarNeedsStyle]", "editor paint refreshes the find bar");

	NSString *syntaxPaint = methodBody(sourceNamed(@"LinkingEditor.m"), @"- (void)highlightMarkdownSyntax {");
	expectContains(syntaxPaint, @"currentEditorTheme", "syntax highlighting reads the current editor theme");
	expectContains(syntaxPaint, @"highlightMarkdownSyntaxWithTheme:editorTheme", "syntax highlighting paints with the current theme");

	NSString *themedSyntax = methodBody(sourceNamed(@"LinkingEditor.m"), @"- (void)highlightMarkdownSyntaxWithTheme:(NVEditorTheme *)theme");
	expectContains(themedSyntax, @"[self reapplySearchHighlights]", "syntax highlighting reapplies search highlights");

	NSString *listChrome = methodBody(controller, @"- (void)applyNotesListChrome {");
	expectContains(listChrome, @"[listTheme listBackgroundColor]", "list chrome reads the active list background");
	expectContains(listChrome, @"[notesTableView setNeedsDisplay:YES]", "list chrome redraws the notes list");

	NSString *listSource = sourceNamed(@"NotesTableView.m");
	NSString *fieldContrast = methodBody(listSource, @"- (void)nv_contrastFieldEditor:(NSTextView *)editor {");
	expectContains(fieldContrast, @"NVFieldEditorContrastIsDark",
		"list field editor contrast uses the theme and system appearance");
	expectMissing(fieldContrast, @"[window appearance]",
		"list field editor contrast does not read a stale window appearance");
	NSString *typingContrast = methodBody(listSource, @"- (NSDictionary *)textView:(NSTextView *)view shouldChangeTypingAttributes:(NSDictionary *)oldTypingAttributes toAttributes:(NSDictionary *)newTypingAttributes {");
	expectContains(typingContrast, @"NVFieldEditorContrastIsDark",
		"list field typing contrast uses the theme and system appearance");
	expectMissing(typingContrast, @"[window appearance]",
		"list field typing contrast does not read a stale window appearance");

	NSString *tagSource = sourceNamed(@"TagEditingManager.m");
	NSString *tagChrome = methodBody(tagSource, @"static void NVApplyTagFieldChrome(NSTokenField *field");
	expectContains(tagChrome, @"NVFieldEditorContrastIsDark",
		"tag field chrome uses the same contrast rule as the list field editor");
	expectMissing(tagChrome, @"[window appearance]",
		"tag field chrome does not read a stale window appearance");
	expectContains(tagChrome, @"[NSColor blackColor]",
		"tag field chrome restores light-mode text");
	expectContains(tagChrome, @"textBackgroundColor",
		"tag field chrome restores a readable field background");
	NSString *tokenContrast = methodBody(tagSource, @"static void NVContrastTokenEditor(NSTokenField *field)");
	expectMissing(tokenContrast, @"!NVThemeColorIsLight(textColor)",
		"tag field editor contrast also restores dark text on a light field");
	expectContains(sourceNamed(@"TagEditingManager.h"), @"refreshChrome",
		"tag editing can reapply chrome after an appearance change");
	expectContains(colorScheme, @"refreshChrome",
		"color scheme refresh reapplies open tag-field chrome");
	expectContains(tagSource, @"NVApplyTagPanelAppearance(tagPanel)",
		"the multi-note tag panel updates its appearance on refresh");

	NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
	id previousPreview = [[defaults objectForKey:@"NVPreviewThemeFilename"] retain];
	NSString *previewName = @"NVDynamicThemeTest.css";
	NSString *previewDirectory = [[NVThemeManager sharedManager] themesDirectory];
	[[NSFileManager defaultManager] createDirectoryAtPath:previewDirectory withIntermediateDirectories:YES attributes:nil error:NULL];
	NSString *previewPath = [previewDirectory stringByAppendingPathComponent:previewName];
	NSString *previewCSS = @"body { background: #fbfaf7; color: #2c2825; }\n"
		"@media (prefers-color-scheme: dark) {\n"
		"  body { background: #031d44; color: #dab785; }\n"
		"}\n";
	[previewCSS writeToFile:previewPath atomically:YES encoding:NSUTF8StringEncoding error:NULL];
	[[NVThemeManager sharedManager] setPreviewThemeFilename:previewName];
	NSString *document = [PreviewController themedHTMLDocumentForTitle:@"Preview" contentHTML:@"<p>Hello</p>"];
	expectTrue([document rangeOfString:@"@media (prefers-color-scheme: dark)"].location != NSNotFound,
		"preview document keeps the dark-mode media query");
	expectTrue([document rangeOfString:@"background: #031d44"].location != NSNotFound,
		"preview document keeps the dark colors");
	expectTrue([document rangeOfString:@"background: #fbfaf7"].location != NSNotFound,
		"preview document keeps the light colors");
	[[NSFileManager defaultManager] removeItemAtPath:previewPath error:NULL];
	[[NVThemeManager sharedManager] setPreviewThemeFilename:previousPreview ?: @""];
	[previousPreview release];
	(void)defaults;

	if (!gFailures)
		printf("test-ok\n");
	[pool drain];
	return gFailures ? 1 : 0;
}
