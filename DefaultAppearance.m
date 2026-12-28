#import "DefaultAppearance.h"
#import "NVTheme.h"

NSString * const NVColorSchemeDidChangeNotification = @"NVColorSchemeDidChangeNotification";

NSColor *NVAppearanceTextColor(NSAppearance *appearance) {
	return NVColorResolvedInAppearance([NSColor textColor], appearance);
}

NSColor *NVAppearanceTextBackgroundColor(NSAppearance *appearance) {
	return NVColorResolvedInAppearance([NSColor textBackgroundColor], appearance);
}

NSColor *NVUnfocusedSelectionTextColor(NSColor *background) {
	if (NVThemeColorIsLight(background))
		return [NSColor colorWithSRGBRed:0.0 green:0.0 blue:0.0 alpha:1.0];
	return [NSColor colorWithSRGBRed:1.0 green:1.0 blue:1.0 alpha:1.0];
}

BOOL NVDefaultColorSchemeFollowsSystem(NSInteger scheme) {
	return scheme != 1 && scheme != 2;
}

NSColor *NVDefaultTextColor(NSInteger scheme, NSColor *custom, NSAppearance *appearance) {
	if (scheme == 1)
		return [NSColor colorWithCalibratedRed:0.2430 green:0.2430 blue:0.2430 alpha:1.0];
	if (scheme == 2)
		return NVColorResolvedInAppearance(custom ?: [NSColor blackColor], appearance);
	return NVAppearanceTextColor(appearance);
}

NSColor *NVDefaultTextBackgroundColor(NSInteger scheme, NSColor *custom, NSAppearance *appearance) {
	if (scheme == 1)
		return [NSColor colorWithCalibratedRed:0.902 green:0.902 blue:0.902 alpha:1.0];
	if (scheme == 2)
		return NVColorResolvedInAppearance(custom ?: [NSColor whiteColor], appearance);
	return NVAppearanceTextBackgroundColor(appearance);
}

BOOL NVDefaultColorsMatch(NSColor *a, NSColor *b) {
	NSColor *left = [a colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
	NSColor *right = [b colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
	if (!left || !right)
		return NO;
	CGFloat tolerance = 1.0 / 255.0;
	return fabs([left redComponent] - [right redComponent]) <= tolerance &&
		fabs([left greenComponent] - [right greenComponent]) <= tolerance &&
		fabs([left blueComponent] - [right blueComponent]) <= tolerance;
}

BOOL NVCustomColorsAreFactoryDefaults(NSColor *foreground, NSColor *background) {
	return NVDefaultColorsMatch(foreground ?: [NSColor blackColor], [NSColor blackColor]) &&
		NVDefaultColorsMatch(background ?: [NSColor whiteColor], [NSColor whiteColor]);
}

static NSColor *NVStoredColor(NSUserDefaults *defaults, NSString *key) {
	NSData *data = [defaults dataForKey:key];
	if (!data)
		return nil;
	id color = [NSUnarchiver unarchiveObjectWithData:data];
	return [color isKindOfClass:[NSColor class]] ? color : nil;
}

NSColor *NVDefaultFixedBackgroundColor(NSUserDefaults *defaults) {
	NSInteger scheme = [defaults integerForKey:@"ColorScheme"];
	if (NVDefaultColorSchemeFollowsSystem(scheme))
		return nil;
	NSColor *custom = scheme == 2 ? NVStoredColor(defaults, @"BackgroundTextColor") : nil;
	return NVDefaultTextBackgroundColor(scheme, custom, [NSApp effectiveAppearance]);
}

void NVMigrateColorScheme(NSUserDefaults *defaults) {
	NSString *migratedKey = @"NVColorSchemeMigrated";
	if ([defaults boolForKey:migratedKey])
		return;
	/* ColorScheme used to default to 2 for everyone. Only a changed pair of colors was a real choice. */
	if ([defaults integerForKey:@"ColorScheme"] == 2 &&
		NVCustomColorsAreFactoryDefaults(NVStoredColor(defaults, @"ForegroundTextColor"),
										 NVStoredColor(defaults, @"BackgroundTextColor")))
		[defaults setInteger:0 forKey:@"ColorScheme"];
	[defaults setBool:YES forKey:migratedKey];
}
