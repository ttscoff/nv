#import <Cocoa/Cocoa.h>
#import <stdio.h>
#import "DefaultAppearance.h"
#import "NVTheme.h"

static int gFailures = 0;

static void expectLight(NSColor *color, BOOL wantLight, const char *what) {
	BOOL light = NVThemeColorIsLight(color);
	if (light != wantLight) {
		fprintf(stderr, "FAIL %s (light %d, want %d)\n", what, light, wantLight);
		gFailures++;
	}
}

int main(void) {
	NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
	NSAppearance *aqua = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
	NSAppearance *dark = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];

	expectLight(NVAppearanceTextColor(aqua), NO, "light appearance uses dark text");
	expectLight(NVAppearanceTextBackgroundColor(aqua), YES, "light appearance uses a light text background");
	expectLight(NVAppearanceTextColor(dark), YES, "dark appearance uses light text");
	expectLight(NVAppearanceTextBackgroundColor(dark), NO, "dark appearance uses a dark text background");

	NSData *themeData = [@"{\"textView\":{\"foregroundColor\":\"#112233\",\"backgroundColor\":\"#f4efe4\"}}" dataUsingEncoding:NSUTF8StringEncoding];
	NVEditorTheme *theme = [NVEditorTheme themeWithData:themeData filename:@"Paper.theme"];
	expectLight([theme editorForegroundColor], NO, "a named theme keeps its own dark text");
	expectLight([theme editorBackgroundColor], YES, "a named theme keeps its own light background");
	if (NVThemeColorIsLight([theme editorForegroundColor]) != NVThemeColorIsLight(NVAppearanceTextColor(dark))) {
		/* Theme text stays dark even though the dark appearance text is light. */
	} else {
		fprintf(stderr, "FAIL named theme text followed the dark appearance\n");
		gFailures++;
	}

	expectLight(NVUnfocusedSelectionTextColor(NVAppearanceTextBackgroundColor(aqua)), NO,
		"an unfocused selected row on a light Default list uses dark text");
	expectLight(NVUnfocusedSelectionTextColor(NVAppearanceTextBackgroundColor(dark)), YES,
		"an unfocused selected row on a dark Default list uses light text");

	if (!gFailures)
		printf("test-ok\n");
	[pool drain];
	return gFailures ? 1 : 0;
}
