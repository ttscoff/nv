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

static void expectTrue(BOOL condition, const char *what) {
	if (!condition) {
		fprintf(stderr, "FAIL %s\n", what);
		gFailures++;
	}
}

static void expectColor(NSColor *color, NSColor *want, const char *what) {
	expectTrue(NVDefaultColorsMatch(color, want), what);
}

static void testDefaultColorSchemes(NSAppearance *aqua, NSAppearance *dark) {
	NSColor *cream = [NSColor colorWithSRGBRed:0.98 green:0.95 blue:0.86 alpha:1.0];
	NSColor *ink = [NSColor colorWithSRGBRed:0.1 green:0.1 blue:0.2 alpha:1.0];

	expectColor(NVDefaultTextBackgroundColor(0, cream, dark), NVAppearanceTextBackgroundColor(dark),
		"system scheme follows the dark appearance");
	expectColor(NVDefaultTextColor(0, ink, aqua), NVAppearanceTextColor(aqua),
		"system scheme follows the light appearance");
	expectColor(NVDefaultTextBackgroundColor(2, cream, dark), cream, "custom background stays in dark mode");
	expectColor(NVDefaultTextBackgroundColor(2, cream, aqua), cream, "custom background stays in light mode");
	expectColor(NVDefaultTextColor(2, ink, dark), ink, "custom text stays in dark mode");
	expectLight(NVDefaultTextBackgroundColor(1, nil, dark), YES, "low contrast keeps its light background in dark mode");
	expectLight(NVDefaultTextColor(1, nil, dark), NO, "low contrast keeps its dark text in dark mode");

	expectTrue(NVCustomColorsAreFactoryDefaults([NSColor blackColor], [NSColor whiteColor]), "black on white is the factory pair");
	expectTrue(NVCustomColorsAreFactoryDefaults(nil, nil), "missing colors count as the factory pair");
	expectTrue(!NVCustomColorsAreFactoryDefaults([NSColor blackColor], cream), "a cream background is a custom pair");

	NSString *suite = @"NVDefaultAppearanceTests";
	NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
	[defaults removePersistentDomainForName:suite];

	[defaults setInteger:2 forKey:@"ColorScheme"];
	NVMigrateColorScheme(defaults);
	expectTrue([defaults integerForKey:@"ColorScheme"] == 0, "untouched legacy colors migrate to the system scheme");
	expectTrue(NVDefaultFixedBackgroundColor(defaults) == nil, "the system scheme has no fixed background");

	[defaults setInteger:2 forKey:@"ColorScheme"];
	NVMigrateColorScheme(defaults);
	expectTrue([defaults integerForKey:@"ColorScheme"] == 2, "migration runs only once");

	[defaults removePersistentDomainForName:suite];
	[defaults setInteger:2 forKey:@"ColorScheme"];
	[defaults setObject:[NSArchiver archivedDataWithRootObject:cream] forKey:@"BackgroundTextColor"];
	NVMigrateColorScheme(defaults);
	expectTrue([defaults integerForKey:@"ColorScheme"] == 2, "custom legacy colors stay custom");
	expectColor(NVDefaultFixedBackgroundColor(defaults), cream, "custom colors supply the fixed background");

	[defaults removePersistentDomainForName:suite];
	[defaults release];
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

	testDefaultColorSchemes(aqua, dark);

	if (!gFailures)
		printf("test-ok\n");
	[pool drain];
	return gFailures ? 1 : 0;
}
