#import "DefaultAppearance.h"
#import "NVTheme.h"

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
