#import <Cocoa/Cocoa.h>

NSColor *NVAppearanceTextColor(NSAppearance *appearance);
NSColor *NVAppearanceTextBackgroundColor(NSAppearance *appearance);
NSColor *NVUnfocusedSelectionTextColor(NSColor *background);

/* ColorScheme values: 0 follows the system, 1 is Low Contrast, 2 is the user's colors. */
BOOL NVDefaultColorSchemeFollowsSystem(NSInteger scheme);
NSColor *NVDefaultTextColor(NSInteger scheme, NSColor *custom, NSAppearance *appearance);
NSColor *NVDefaultTextBackgroundColor(NSInteger scheme, NSColor *custom, NSAppearance *appearance);
BOOL NVCustomColorsAreFactoryDefaults(NSColor *foreground, NSColor *background);
BOOL NVDefaultColorsMatch(NSColor *a, NSColor *b);

/* The fixed Default background, or nil while Default follows the system. */
NSColor *NVDefaultFixedBackgroundColor(NSUserDefaults *defaults);

void NVMigrateColorScheme(NSUserDefaults *defaults);

extern NSString * const NVColorSchemeDidChangeNotification;
