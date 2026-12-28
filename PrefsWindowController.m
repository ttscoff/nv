/*Copyright (c) 2010, Zachary Schneirov. All rights reserved.
  Redistribution and use in source and binary forms, with or without modification, are permitted 
  provided that the following conditions are met:
   - Redistributions of source code must retain the above copyright notice, this list of conditions 
     and the following disclaimer.
   - Redistributions in binary form must reproduce the above copyright notice, this list of 
	 conditions and the following disclaimer in the documentation and/or other materials provided with
     the distribution.
   - Neither the name of Notational Velocity nor the names of its contributors may be used to endorse 
     or promote products derived from this software without specific prior written permission. */

#import "AppController.h"
#import "PrefsWindowController.h"
#import "PTKeyComboPanel.h"
#import "PTKeyCombo.h"
#import "NotationPrefsViewController.h"
#import "ExternalEditorListController.h"
#import "NSData_transformations.h"
#import "NSString_NV.h"
#import "NSFileManager_NV.h"
#import "NSBezierPath_NV.h"
#import "NotationPrefs.h"
#import "GlobalPrefs.h"
#import "BufferUtils.h"
#import "NVThemeManager.h"
#import "NoteLineHeight.h"
#import "NVTheme.h"
#import "DefaultAppearance.h"

@interface PrefsWindowController () <NSTableViewDataSource, NSTableViewDelegate>
{
	NSTableView *sidebarTable;
	NSView *detailView;
	NSArray *settingsPanes;
	NSView *debugView;
	NSButton *logErrorsAndWarningsButton;
	NSButton *logAllDiagnosticMessagesButton;
}
@end

@implementation PrefsWindowController

- (id)init {
    if (self=[super init]) {
		prefsController = [GlobalPrefs defaultPrefs];
		fontPanelWasOpen = NO;
      // remove opacity slider from color pickers -bt
    [[NSColorPanel sharedColorPanel] setShowsAlpha:NO];
		[prefsController registerWithTarget:self forChangesInSettings:
		 @selector(resolveNoteBodyFontFromNotationPrefsFromSender:), 
//		 @selector(setCheckSpellingAsYouType:sender:), 
		 @selector(setConfirmNoteDeletion:sender:),
		 @selector(setNoteBodyLineHeight:sender:),
		 @selector(setLogsErrorsAndWarnings:sender:),
		 @selector(setLogsAllDiagnosticMessages:sender:), nil];
    }
    return self;
}

- (void)showWindow:(id)sender {
	if (!window) {
		if (![NSBundle loadNibNamed:@"Preferences" owner:self])  {
			NVLogError(@"Failed to load Preferences.nib");
			return;
		}
	}
	[checkSpellingButton setState:[prefsController checkSpellingAsYouType]];
	[self syncColorControls];
	if (![window isVisible])
		[window center];
	
	[window makeKeyAndOrderFront:self];
    if (!NSApp.isActive) {
        [NSApp activateIgnoringOtherApps:YES];
    }
}

- (void)windowWillClose:(NSNotification *)aNotification {
	[prefsController performSelector:@selector(synchronize) withObject:nil afterDelay:0.0];
	
	[[NSFontPanel sharedFontPanel] close];
}
- (void)windowDidResignMain:(NSNotification *)aNotification {
	//hide the font panel--don't want to confuse people into thinking it will affect some other part of the program
	fontPanelWasOpen = [[NSFontPanel sharedFontPanel] isVisible];
	[[NSFontPanel sharedFontPanel] orderOut:nil];
}
- (void)windowDidBecomeMain:(NSNotification *)aNotification {
	if (fontPanelWasOpen) {
		[self changeBodyFont:self];
	}
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
	NVLogInfo(@"I need an update: %@", [menu description]);
}

- (IBAction)setAppShortcut:(id)sender {
	[[PTKeyComboPanel sharedPanel] showSheetForHotkey:[prefsController appActivationHotKey] forWindow:window modalDelegate:self];
}

- (void)keyComboPanelEnded:(PTKeyComboPanel*)panel {
	PTKeyCombo *oldKeyCombo = [[prefsController appActivationKeyCombo] retain];
	[prefsController setAppActivationKeyCombo:[panel keyCombo] sender:self];
	
	[appShortcutField setStringValue:[[prefsController appActivationKeyCombo] description]];
		
	if (![prefsController registerAppActivationKeystrokeWithTarget:[NSApp delegate] selector:@selector(toggleNVActivation:)]) {
		[prefsController setAppActivationKeyCombo:oldKeyCombo sender:self];
		NVLogWarning(@"reverting to old (hopefully working key combo");
	}
	
	[oldKeyCombo release];
}

- (IBAction)changeBodyFont:(id)sender {
	fontPanelTarget = 0;
	[[NSFontManager sharedFontManager] setSelectedFont:[prefsController noteBodyFont] isMultiple:NO];
    [[NSFontManager sharedFontManager] orderFrontFontPanel:self];
}

- (IBAction)changeListFont:(id)sender {
	fontPanelTarget = 1;
	[[NSFontManager sharedFontManager] setSelectedFont:[prefsController tableFont] isMultiple:NO];
	[[NSFontManager sharedFontManager] orderFrontFontPanel:self];
}

- (void)changeFont:(id)sender {
	NSFontManager *fontMan = [NSFontManager sharedFontManager];
	NSFont *panelFont = [fontMan convertFont:[fontMan selectedFont]];
	if (fontPanelTarget == 1) {
		[prefsController setTableFont:panelFont sender:self];
		[self previewNoteBodyFont];
		return;
	}
	
	if (/*![fontMan fontNamed:[panelFont fontName] hasTraits:NSUnboldFontMask | NSUnitalicFontMask]*/
	([fontMan traitsOfFont:panelFont] & NSItalicFontMask) == NSItalicFontMask ||
	([fontMan traitsOfFont:panelFont] & NSBoldFontMask) == NSBoldFontMask) {
		//revert the font--using a bold or italic variant as the default could cause some notes to lose styles
	//	NSLog(@"traits: %u", [fontMan traitsOfFont:panelFont]); 
		
		[self performSelector:@selector(changeBodyFont:) withObject:sender afterDelay:0.0];
		NSBeep();
	} else {
		[prefsController setNoteBodyFont:panelFont sender:self];
	
		[self previewNoteBodyFont];
	}
}

- (NSUInteger)validModesForFontPanel:(NSFontPanel *)fontPanel {
	
	return NSFontPanelSizeModeMask | NSFontPanelCollectionModeMask;
}

static void NVStyleFontSampleField(NSTextField *field) {
	/* Follow system Light/Dark colors instead of hardcoding black-on-white (#621). */
	if (!field)
		return;
	[field setAppearance:nil];
	[field setDrawsBackground:YES];
	[field setBackgroundColor:[NSColor textBackgroundColor]];
	[[field cell] setBackgroundColor:[NSColor textBackgroundColor]];
	[[field cell] setDrawsBackground:YES];
	[[field cell] setTextColor:[NSColor labelColor]];
}

- (void)previewNoteBodyFont {

	if (!centerStyle) {
		centerStyle = [[NSMutableParagraphStyle alloc] init];
		[centerStyle setAlignment:NSCenterTextAlignment];
	}

	NSFont *font = [prefsController noteBodyFont];
    CGFloat lh=[font pointSize];
    if (lh<27.0) {
        lh=floorf(27.0-((27.0-lh)/2));
    }
    [centerStyle setMaximumLineHeight:lh];
	NSColor *ink = [NSColor labelColor];
	NSDictionary *attributes = [NSDictionary dictionaryWithObjectsAndKeys:font ? font : [NSFont systemFontOfSize:12.0],
		NSFontAttributeName, ink, NSForegroundColorAttributeName, centerStyle, NSParagraphStyleAttributeName, nil];

	NSString *fontNameAndSize = font ? [NSString stringWithFormat:@"%@ %g", [font displayName], [font pointSize]] : @"Unknown";
	NSAttributedString *attributedString = [[NSAttributedString alloc] initWithString:fontNameAndSize attributes:attributes];

	NVStyleFontSampleField(bodyTextFontField);
	[[bodyTextFontField cell] setAttributedStringValue:attributedString];
    [bodyTextFontField updateCell:[bodyTextFontField cell]];
	
	[attributedString autorelease];

	if (tableTextMenuButton) {
		float listSize = [prefsController tableFontSize];
		int fontButtonIndex = 3;
		if (listSize == [NSFont smallSystemFontSize]) fontButtonIndex = 0;
		else if (fabsf(listSize - (float)[NSFont systemFontSize]) < 0.01f) fontButtonIndex = 1;
		[tableTextMenuButton selectItemAtIndex:fontButtonIndex];
		[tableTextSizeField setFloatValue:listSize];
		[tableTextSizeField setHidden:(fontButtonIndex != 3)];
	}

	NSFont *listFont = [prefsController tableFont];
	if (listTextFontField && listFont) {
		NSDictionary *listAttributes = [NSDictionary dictionaryWithObjectsAndKeys:listFont, NSFontAttributeName, ink, NSForegroundColorAttributeName, centerStyle, NSParagraphStyleAttributeName, nil];
		NSString *listName = [NSString stringWithFormat:@"%@ %g", [listFont displayName], [listFont pointSize]];
		NSAttributedString *listSample = [[NSAttributedString alloc] initWithString:listName attributes:listAttributes];
		NVStyleFontSampleField(listTextFontField);
		[[listTextFontField cell] setAttributedStringValue:listSample];
		[listSample release];
	}
}

- (NSTextField *)listTextSizeLabel {
	if (!generalView || !tableTextMenuButton)
		return nil;
	for (NSView *subview in [generalView subviews]) {
		if (![subview isKindOfClass:[NSTextField class]] || [[(NSTextField *)subview cell] isEditable])
			continue;
		if (fabs(NSMidY([subview frame]) - NSMidY([tableTextMenuButton frame])) < 16.0 &&
			NSMaxX([subview frame]) <= NSMinX([tableTextMenuButton frame]) + 8.0)
			return (NSTextField *)subview;
	}
	return nil;
}

- (void)moveListTextSizeControlsBelowPreview:(NSRect)previewFrame labelRight:(CGFloat)labelRight {
	if (!tableTextMenuButton || [tableTextMenuButton superview] != generalView)
		return;
	NSTextField *sizeLabel = [self listTextSizeLabel];
	CGFloat oldHeight = NSHeight([generalView frame]);
	CGFloat oldMaxY = 0;
	CGFloat remainingMaxY = 0;
	for (NSView *subview in [generalView subviews]) {
		CGFloat maxY = NSMaxY([subview frame]);
		if (maxY > oldMaxY)
			oldMaxY = maxY;
		if (subview == tableTextMenuButton || subview == tableTextSizeField || subview == sizeLabel)
			continue;
		if (maxY > remainingMaxY)
			remainingMaxY = maxY;
	}

	NSRect popupFrame = [tableTextMenuButton frame];
	popupFrame.origin.x = NSMinX(previewFrame);
	popupFrame.origin.y = NSMidY(previewFrame) - 40.0 - NSHeight(popupFrame) / 2.0;
	[tableTextMenuButton removeFromSuperview];
	[tableTextMenuButton setFrame:popupFrame];
	[tableTextMenuButton setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[fontsColorsView addSubview:tableTextMenuButton];

	if (tableTextSizeField) {
		NSRect sizeFrame = [tableTextSizeField frame];
		sizeFrame.origin.x = NSMaxX(popupFrame) + 8.0;
		sizeFrame.origin.y = NSMidY(popupFrame) - NSHeight(sizeFrame) / 2.0;
		[tableTextSizeField removeFromSuperview];
		[tableTextSizeField setFrame:sizeFrame];
		[tableTextSizeField setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
		[fontsColorsView addSubview:tableTextSizeField];
	}
	if (sizeLabel) {
		NSRect labelFrame = [sizeLabel frame];
		CGFloat width = NSWidth(labelFrame);
		BOOL narrowed = labelRight - width < 4.0;
		if (narrowed)
			width = MAX(40.0, labelRight - 4.0);
		labelFrame.size.width = width;
		labelFrame.origin.x = labelRight - width;
		if (narrowed) {
			[[sizeLabel cell] setWraps:YES];
			[[sizeLabel cell] setLineBreakMode:NSLineBreakByWordWrapping];
			if (NSHeight(labelFrame) < 32.0)
				labelFrame.size.height = 32.0;
		}
		labelFrame.origin.y = NSMidY(popupFrame) - NSHeight(labelFrame) / 2.0;
		[sizeLabel removeFromSuperview];
		[sizeLabel setFrame:labelFrame];
		[sizeLabel setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
		[fontsColorsView addSubview:sizeLabel];
	}

	if (remainingMaxY > 0.0 && oldMaxY > remainingMaxY) {
		NSRect generalFrame = [generalView frame];
		generalFrame.size.height = remainingMaxY + (oldHeight - oldMaxY);
		[generalView setFrame:generalFrame];
	}
}

- (void)addListFontControls {
	if (!fontsColorsView || !bodyTextFontField || [fontsColorsView viewWithTag:7303])
		return;
	CGFloat listRow = 34.0;
	CGFloat shift = listRow + 40.0;
	NSButton *bodyButton = nil;
	NSTextField *bodyLabel = nil;
	NSRect bodyFrame = [bodyTextFontField frame];
	NSArray *subviews = [[fontsColorsView subviews] copy];
	NSMutableArray *savedMasks = [[NSMutableArray alloc] initWithCapacity:[subviews count]];
	for (NSView *subview in subviews) {
		[savedMasks addObject:[NSNumber numberWithUnsignedInteger:[subview autoresizingMask]]];
		[subview setAutoresizingMask:NSViewNotSizable];
		if (subview == bodyTextFontField)
			continue;
		if ([subview isKindOfClass:[NSButton class]] && [(NSButton *)subview action] == @selector(changeBodyFont:))
			bodyButton = (NSButton *)subview;
		else if ([subview isKindOfClass:[NSTextField class]] && ![[(NSTextField *)subview cell] isEditable] &&
				 NSMaxX([subview frame]) <= NSMinX(bodyFrame) + 8 &&
				 fabs(NSMidY([subview frame]) - NSMidY(bodyFrame)) < 14)
			bodyLabel = (NSTextField *)subview;
	}
	for (NSView *subview in subviews) {
		NSRect frame = [subview frame];
		if (NSMaxY(frame) <= NSMinY(bodyFrame) + 1.0)
			frame.origin.y -= shift;
		frame.origin.y += shift;
		[subview setFrame:frame];
	}
	NSRect viewFrame = [fontsColorsView frame];
	viewFrame.size.height += shift;
	[fontsColorsView setFrame:viewFrame];
	NSUInteger maskIndex = 0;
	for (NSView *subview in subviews)
		[subview setAutoresizingMask:[[savedMasks objectAtIndex:maskIndex++] unsignedIntegerValue]];
	[savedMasks release];
	[subviews release];

	bodyFrame = [bodyTextFontField frame];
	NSRect previewFrame = bodyFrame;
	previewFrame.origin.y -= listRow;
	NSTextField *preview = [[NSTextField alloc] initWithFrame:previewFrame];
	[preview setEditable:NO];
	[preview setSelectable:NO];
	[preview setBezeled:YES];
	[preview setAlignment:NSTextAlignmentCenter];
	[preview setTag:7303];
	[preview setAutoresizingMask:[bodyTextFontField autoresizingMask]];
	NVStyleFontSampleField(preview);
	[fontsColorsView addSubview:preview];
	listTextFontField = preview;
	[preview release];

	CGFloat labelRight = NSMinX(previewFrame);
	if (bodyLabel) {
		NSRect labelFrame = [bodyLabel frame];
		labelFrame.origin.y -= listRow;
		NSTextField *label = [[NSTextField alloc] initWithFrame:labelFrame];
		[label setEditable:NO];
		[label setSelectable:NO];
		[label setBezeled:NO];
		[label setDrawsBackground:NO];
		[label setAlignment:NSTextAlignmentRight];
		[label setFont:[bodyLabel font]];
		[label setStringValue:NSLocalizedString(@"List Font:", @"Fonts settings label")];
		[label setAutoresizingMask:[bodyLabel autoresizingMask]];
		[fontsColorsView addSubview:label];
		labelRight = NSMaxX(labelFrame);
		[label release];
	}
	if (bodyButton) {
		NSRect buttonFrame = [bodyButton frame];
		buttonFrame.origin.y -= listRow;
		NSButton *button = [[NSButton alloc] initWithFrame:buttonFrame];
		[button setButtonType:NSButtonTypeMomentaryPushIn];
		[button setBezelStyle:[bodyButton bezelStyle]];
		[button setTitle:[bodyButton title]];
		[button setFont:[bodyButton font]];
		[button setTarget:self];
		[button setAction:@selector(changeListFont:)];
		[button setAutoresizingMask:[bodyButton autoresizingMask]];
		[fontsColorsView addSubview:button];
		[button release];
	}
	[self moveListTextSizeControlsBelowPreview:previewFrame labelRight:labelRight];
}

- (NSTextField *)themeLabelWithFrame:(NSRect)frame title:(NSString *)title {
	NSTextField *label = [[NSTextField alloc] initWithFrame:frame];
	[label setEditable:NO];
	[label setSelectable:NO];
	[label setBezeled:NO];
	[label setDrawsBackground:NO];
	[label setAlignment:NSTextAlignmentRight];
	[label setFont:[NSFont systemFontOfSize:[NSFont systemFontSize]]];
	[label setStringValue:title];
	[label setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	return label;
}

- (void)fillThemePopup:(NSPopUpButton *)popup filenames:(NSArray *)filenames selected:(NSString *)selected {
	[popup removeAllItems];
	NSMenuItem *fallback = [[popup menu] addItemWithTitle:NSLocalizedString(@"Default", @"built-in editor or preview theme") action:NULL keyEquivalent:@""];
	[fallback setRepresentedObject:@""];
	if ([filenames count])
		[[popup menu] addItem:[NSMenuItem separatorItem]];
	NSInteger selectedIndex = 0;
	for (NSString *filename in filenames) {
		NSString *title = [filename stringByDeletingPathExtension];
		if ([popup itemWithTitle:title])
			title = filename;
		NSMenuItem *item = [[popup menu] addItemWithTitle:title action:NULL keyEquivalent:@""];
		[item setRepresentedObject:filename];
		if ([filename isEqualToString:selected])
			selectedIndex = [popup indexOfItem:item];
	}
	[popup selectItemAtIndex:selectedIndex];
}

- (void)reloadThemePopups {
	NVThemeManager *themes = [NVThemeManager sharedManager];
	NSPopUpButton *editorPopup = (NSPopUpButton *)[fontsColorsView viewWithTag:7310];
	NSPopUpButton *previewPopup = (NSPopUpButton *)[fontsColorsView viewWithTag:7311];
	if ([editorPopup isKindOfClass:[NSPopUpButton class]])
		[self fillThemePopup:editorPopup filenames:[themes editorThemeFilenames] selected:[themes editorThemeFilename]];
	if ([previewPopup isKindOfClass:[NSPopUpButton class]])
		[self fillThemePopup:previewPopup filenames:[themes previewThemeFilenames] selected:[themes previewThemeFilename]];
}

- (void)themesDidChange:(NSNotification *)note {
	[self performSelector:@selector(reloadThemePopups) withObject:nil afterDelay:0];
	[self performSelector:@selector(syncNoteBodyLineHeightControls) withObject:nil afterDelay:0];
}

- (NSInteger)noteBodyLineHeightMenuIndex {
	CGFloat pref = [prefsController noteBodyLineHeight];
	if (NVNoteLineHeightIsFollowTheme(pref))
		return 0;
	if (fabs(pref - NVNoteLineHeightSmall) < 0.001)
		return 1;
	if (fabs(pref - NVNoteLineHeightRegular) < 0.001)
		return 2;
	if (fabs(pref - NVNoteLineHeightLarge) < 0.001)
		return 3;
	return 4;
}

- (void)syncNoteBodyLineHeightControls {
	NSPopUpButton *popup = (NSPopUpButton *)[fontsColorsView viewWithTag:7320];
	NSTextField *field = (NSTextField *)[fontsColorsView viewWithTag:7321];
	if (![popup isKindOfClass:[NSPopUpButton class]] || ![field isKindOfClass:[NSTextField class]])
		return;
	NSInteger index = [self noteBodyLineHeightMenuIndex];
	[popup selectItemAtIndex:index];
	[field setFloatValue:[prefsController effectiveNoteBodyLineHeight]];
	[field setEnabled:YES];
}

- (IBAction)changedNoteBodyLineHeight:(id)sender {
	NSPopUpButton *popup = (NSPopUpButton *)[fontsColorsView viewWithTag:7320];
	NSTextField *field = (NSTextField *)[fontsColorsView viewWithTag:7321];
	if (sender == popup) {
		switch ([popup indexOfSelectedItem]) {
			case 0:
				[prefsController setNoteBodyLineHeight:NVNoteLineHeightFollowTheme sender:self];
				break;
			case 1:
				[prefsController setNoteBodyLineHeight:NVNoteLineHeightSmall sender:self];
				break;
			case 2:
				[prefsController setNoteBodyLineHeight:NVNoteLineHeightRegular sender:self];
				break;
			case 3:
				[prefsController setNoteBodyLineHeight:NVNoteLineHeightLarge sender:self];
				break;
			default:
				[prefsController setNoteBodyLineHeight:[field floatValue] sender:self];
				break;
		}
		[self syncNoteBodyLineHeightControls];
		return;
	}
	if (sender == field || [sender isKindOfClass:[NSNotification class]]) {
		[prefsController setNoteBodyLineHeight:[field floatValue] sender:self];
		[self syncNoteBodyLineHeightControls];
	}
}

- (void)addLineHeightControls {
	if (!fontsColorsView || !bodyTextFontField || [fontsColorsView viewWithTag:7320])
		return;
	NSView *anchor = bodyTextFontField;
	if (tableTextMenuButton && [tableTextMenuButton superview] == fontsColorsView)
		anchor = tableTextMenuButton;
	else if (listTextFontField)
		anchor = listTextFontField;
	NSRect anchorFrame = [anchor frame];
	CGFloat rowHeight = 34.0;
	CGFloat rowY = NSMinY(anchorFrame) - rowHeight - 4.0;
	NSArray *subviews = [[fontsColorsView subviews] copy];
	NSMutableArray *savedMasks = [[NSMutableArray alloc] initWithCapacity:[subviews count]];
	for (NSView *subview in subviews) {
		[savedMasks addObject:[NSNumber numberWithUnsignedInteger:[subview autoresizingMask]]];
		[subview setAutoresizingMask:NSViewNotSizable];
	}
	for (NSView *subview in subviews) {
		NSRect frame = [subview frame];
		if (NSMaxY(frame) <= rowY + rowHeight)
			frame.origin.y -= rowHeight;
		[subview setFrame:frame];
	}
	NSRect viewFrame = [fontsColorsView frame];
	viewFrame.size.height += rowHeight;
	[fontsColorsView setFrame:viewFrame];
	NSUInteger maskIndex = 0;
	for (NSView *subview in subviews)
		[subview setAutoresizingMask:[[savedMasks objectAtIndex:maskIndex++] unsignedIntegerValue]];
	[savedMasks release];
	[subviews release];

	anchorFrame = [anchor frame];
	rowY = NSMinY(anchorFrame) - rowHeight - 4.0;
	CGFloat labelRight = NSMinX(anchorFrame);
	NSTextField *label = [self themeLabelWithFrame:NSMakeRect(labelRight - 112.0, rowY + 4.0, 108.0, 17.0)
											 title:NSLocalizedString(@"Line Height:", @"Fonts settings line height label")];
	[fontsColorsView addSubview:label];
	[label release];

	NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(NSMinX(anchorFrame), rowY, 160.0, 26.0) pullsDown:NO];
	[popup setTag:7320];
	[popup addItemWithTitle:NSLocalizedString(@"Follow Theme", @"line height follows editor theme")];
	[popup addItemWithTitle:NSLocalizedString(@"Small", @"line height preset")];
	[popup addItemWithTitle:NSLocalizedString(@"Regular", @"line height preset")];
	[popup addItemWithTitle:NSLocalizedString(@"Large", @"line height preset")];
	[popup addItemWithTitle:NSLocalizedString(@"Custom", @"line height custom value")];
	[popup setTarget:self];
	[popup setAction:@selector(changedNoteBodyLineHeight:)];
	[popup setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	NSRect popupFrame = [popup frame];
	[fontsColorsView addSubview:popup];
	[popup release];

	NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(NSMaxX(popupFrame) + 8.0, rowY + 2.0, 56.0, 22.0)];
	[field setTag:7321];
	[field setAlignment:NSTextAlignmentRight];
	NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
	[formatter setNumberStyle:NSNumberFormatterDecimalStyle];
	[formatter setMinimum:[NSNumber numberWithDouble:NVNoteLineHeightMinimum]];
	[formatter setMaximum:[NSNumber numberWithDouble:NVNoteLineHeightMaximum]];
	[formatter setMinimumFractionDigits:1];
	[formatter setMaximumFractionDigits:2];
	[field setFormatter:formatter];
	[formatter release];
	[field setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[fontsColorsView addSubview:field];
	[field release];

	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changedNoteBodyLineHeight:)
												 name:NSControlTextDidEndEditingNotification object:field];
	[self syncNoteBodyLineHeightControls];
}

- (void)addThemeControls {
	if (!fontsColorsView || [fontsColorsView viewWithTag:7310])
		return;
	CGFloat extra = 128.0;
	NSArray *subviews = [[fontsColorsView subviews] copy];
	NSMutableArray *savedMasks = [[NSMutableArray alloc] initWithCapacity:[subviews count]];
	for (NSView *subview in subviews) {
		[savedMasks addObject:[NSNumber numberWithUnsignedInteger:[subview autoresizingMask]]];
		[subview setAutoresizingMask:NSViewNotSizable];
	}
	for (NSView *subview in subviews) {
		NSRect frame = [subview frame];
		frame.origin.y += extra;
		[subview setFrame:frame];
	}
	NSRect viewFrame = [fontsColorsView frame];
	viewFrame.size.height += extra;
	[fontsColorsView setFrame:viewFrame];
	NSUInteger maskIndex = 0;
	for (NSView *subview in subviews)
		[subview setAutoresizingMask:[[savedMasks objectAtIndex:maskIndex++] unsignedIntegerValue]];
	[savedMasks release];
	[subviews release];

	NSTextField *heading = [self themeLabelWithFrame:NSMakeRect(18, 100, 220, 18) title:NSLocalizedString(@"Themes", @"Fonts and Colors theme section")];
	[heading setAlignment:NSTextAlignmentLeft];
	[heading setFont:[NSFont boldSystemFontOfSize:[NSFont systemFontSize]]];
	[fontsColorsView addSubview:heading];
	[heading release];

	NSTextField *editorLabel = [self themeLabelWithFrame:NSMakeRect(8, 70, 112, 17) title:NSLocalizedString(@"Editor Theme:", @"editor theme popup label")];
	[fontsColorsView addSubview:editorLabel];
	[editorLabel release];
	NSPopUpButton *editorPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(124, 64, 280, 26) pullsDown:NO];
	[editorPopup setTag:7310];
	[editorPopup setTarget:self];
	[editorPopup setAction:@selector(changedEditorTheme:)];
	[editorPopup setAutoresizingMask:NSViewMaxYMargin | NSViewWidthSizable];
	[fontsColorsView addSubview:editorPopup];
	[editorPopup release];

	NSTextField *previewLabel = [self themeLabelWithFrame:NSMakeRect(8, 38, 112, 17) title:NSLocalizedString(@"Preview Theme:", @"preview theme popup label")];
	[fontsColorsView addSubview:previewLabel];
	[previewLabel release];
	NSPopUpButton *previewPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(124, 32, 280, 26) pullsDown:NO];
	[previewPopup setTag:7311];
	[previewPopup setTarget:self];
	[previewPopup setAction:@selector(changedPreviewTheme:)];
	[previewPopup setAutoresizingMask:NSViewMaxYMargin | NSViewWidthSizable];
	[fontsColorsView addSubview:previewPopup];
	[previewPopup release];

	NSButton *importButton = [[NSButton alloc] initWithFrame:NSMakeRect(124, 2, 90, 24)];
	[importButton setButtonType:NSButtonTypeMomentaryPushIn];
	[importButton setBezelStyle:NSBezelStyleRounded];
	[importButton setTitle:NSLocalizedString(@"Import…", @"import themes button")];
	[importButton setTarget:self];
	[importButton setAction:@selector(importThemes:)];
	[importButton setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[fontsColorsView addSubview:importButton];
	[importButton release];

	NSButton *openButton = [[NSButton alloc] initWithFrame:NSMakeRect(220, 2, 184, 24)];
	[openButton setButtonType:NSButtonTypeMomentaryPushIn];
	[openButton setBezelStyle:NSBezelStyleRounded];
	[openButton setTitle:NSLocalizedString(@"Open Themes Folder", @"reveal themes folder button")];
	[openButton setTarget:self];
	[openButton setAction:@selector(openThemesFolder:)];
	[openButton setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[fontsColorsView addSubview:openButton];
	[openButton release];

	[self reloadThemePopups];
}

- (NSPopUpButton *)markdownMarkerPopupWithFrame:(NSRect)frame tag:(NSInteger)tag titles:(NSArray *)titles values:(NSArray *)values selected:(NSString *)selected {
	NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:frame pullsDown:NO];
	[popup setTag:tag];
	[popup setTarget:self];
	[popup setAction:@selector(changedMarkdownMarker:)];
	[popup setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	NSInteger index = 0;
	NSInteger selectedIndex = 0;
	for (NSString *title in titles) {
		NSString *value = [values objectAtIndex:index];
		NSMenuItem *item = [[popup menu] addItemWithTitle:title action:NULL keyEquivalent:@""];
		[item setRepresentedObject:value];
		if ([value isEqualToString:selected] || [title isEqualToString:selected])
			selectedIndex = index;
		index++;
	}
	[popup selectItemAtIndex:selectedIndex];
	return popup;
}

- (void)addMarkdownMarkerControls {
	if (!editingView || [editingView viewWithTag:7320])
		return;
	CGFloat extra = 132.0;
	NSArray *subviews = [[editingView subviews] copy];
	NSMutableArray *savedMasks = [[NSMutableArray alloc] initWithCapacity:[subviews count]];
	for (NSView *subview in subviews) {
		[savedMasks addObject:[NSNumber numberWithUnsignedInteger:[subview autoresizingMask]]];
		[subview setAutoresizingMask:NSViewNotSizable];
	}
	for (NSView *subview in subviews) {
		NSRect frame = [subview frame];
		frame.origin.y += extra;
		[subview setFrame:frame];
	}
	NSRect viewFrame = [editingView frame];
	viewFrame.size.height += extra;
	[editingView setFrame:viewFrame];
	NSUInteger maskIndex = 0;
	for (NSView *subview in subviews)
		[subview setAutoresizingMask:[[savedMasks objectAtIndex:maskIndex++] unsignedIntegerValue]];
	[savedMasks release];
	[subviews release];

	NSTextField *heading = [self themeLabelWithFrame:NSMakeRect(18, 104, 220, 18) title:NSLocalizedString(@"Markdown", @"Editing settings marker section")];
	[heading setAlignment:NSTextAlignmentLeft];
	[heading setFont:[NSFont boldSystemFontOfSize:[NSFont systemFontSize]]];
	[editingView addSubview:heading];
	[heading release];

	NSArray *emphasisTitles = [NSArray arrayWithObjects:@"*", @"_", nil];
	NSTextField *boldLabel = [self themeLabelWithFrame:NSMakeRect(8, 78, 136, 17) title:NSLocalizedString(@"Bold:", @"bold marker popup label")];
	[editingView addSubview:boldLabel];
	[boldLabel release];
	NSPopUpButton *boldPopup = [self markdownMarkerPopupWithFrame:NSMakeRect(148, 72, 72, 26) tag:7320 titles:[NSArray arrayWithObjects:@"**", @"__", nil] values:emphasisTitles selected:[prefsController markdownBoldMarker]];
	[editingView addSubview:boldPopup];
	[boldPopup release];

	NSTextField *italicLabel = [self themeLabelWithFrame:NSMakeRect(8, 46, 136, 17) title:NSLocalizedString(@"Italic:", @"italic marker popup label")];
	[editingView addSubview:italicLabel];
	[italicLabel release];
	NSPopUpButton *italicPopup = [self markdownMarkerPopupWithFrame:NSMakeRect(148, 40, 72, 26) tag:7321 titles:emphasisTitles values:emphasisTitles selected:[prefsController markdownItalicMarker]];
	[editingView addSubview:italicPopup];
	[italicPopup release];

	NSTextField *listLabel = [self themeLabelWithFrame:NSMakeRect(8, 14, 136, 17) title:NSLocalizedString(@"Unordered List:", @"list marker popup label")];
	[editingView addSubview:listLabel];
	[listLabel release];
	NSArray *listMarkers = [NSArray arrayWithObjects:@"-", @"*", @"+", nil];
	NSPopUpButton *listPopup = [self markdownMarkerPopupWithFrame:NSMakeRect(148, 8, 72, 26) tag:7322 titles:listMarkers values:listMarkers selected:[prefsController markdownListMarker]];
	[editingView addSubview:listPopup];
	[listPopup release];
}

- (void)addEnterInListControl {
	if (!editingView || [editingView viewWithTag:7330])
		return;
	CGFloat extra = 28.0;
	NSArray *subviews = [[editingView subviews] copy];
	NSMutableArray *savedMasks = [[NSMutableArray alloc] initWithCapacity:[subviews count]];
	for (NSView *subview in subviews) {
		[savedMasks addObject:[NSNumber numberWithUnsignedInteger:[subview autoresizingMask]]];
		[subview setAutoresizingMask:NSViewNotSizable];
	}
	for (NSView *subview in subviews) {
		NSRect frame = [subview frame];
		frame.origin.y += extra;
		[subview setFrame:frame];
	}
	NSRect viewFrame = [editingView frame];
	viewFrame.size.height += extra;
	[editingView setFrame:viewFrame];
	NSUInteger maskIndex = 0;
	for (NSView *subview in subviews)
		[subview setAutoresizingMask:[[savedMasks objectAtIndex:maskIndex++] unsignedIntegerValue]];
	[savedMasks release];
	[subviews release];

	NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(18, 6, 330, 18)];
	[button setButtonType:NSButtonTypeSwitch];
	[button setTitle:NSLocalizedString(@"Enter in list renames note", @"Editing settings checkbox")];
	[button setFont:[NSFont systemFontOfSize:[NSFont systemFontSize]]];
	[button setTag:7330];
	[button setTarget:self];
	[button setAction:@selector(changedEnterInListRenamesNote:)];
	[button setState:[prefsController enterInListRenamesNote]];
	[button setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[editingView addSubview:button];
	[button release];
}

- (void)addAutoFormatListsControl {
	if (!editingView || [editingView viewWithTag:7331])
		return;
	CGFloat extra = 28.0;
	NSArray *subviews = [[editingView subviews] copy];
	NSMutableArray *savedMasks = [[NSMutableArray alloc] initWithCapacity:[subviews count]];
	for (NSView *subview in subviews) {
		[savedMasks addObject:[NSNumber numberWithUnsignedInteger:[subview autoresizingMask]]];
		[subview setAutoresizingMask:NSViewNotSizable];
	}
	for (NSView *subview in subviews) {
		NSRect frame = [subview frame];
		frame.origin.y += extra;
		[subview setFrame:frame];
	}
	NSRect viewFrame = [editingView frame];
	viewFrame.size.height += extra;
	[editingView setFrame:viewFrame];
	NSUInteger maskIndex = 0;
	for (NSView *subview in subviews)
		[subview setAutoresizingMask:[[savedMasks objectAtIndex:maskIndex++] unsignedIntegerValue]];
	[savedMasks release];
	[subviews release];

	NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(18, 6, 360, 18)];
	[button setButtonType:NSButtonTypeSwitch];
	[button setTitle:NSLocalizedString(@"Automatically format lists", @"Editing settings checkbox")];
	[button setFont:[NSFont systemFontOfSize:[NSFont systemFontSize]]];
	[button setTag:7331];
	[button setTarget:self];
	[button setAction:@selector(changedAutoFormatsListBullets:)];
	[button setState:[prefsController autoFormatsListBullets]];
	[button setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[editingView addSubview:button];
	[button release];
}

- (void)addListTitleFromHeadingControl {
	if (!editingView || [editingView viewWithTag:7332])
		return;
	CGFloat extra = 28.0;
	NSArray *subviews = [[editingView subviews] copy];
	NSMutableArray *savedMasks = [[NSMutableArray alloc] initWithCapacity:[subviews count]];
	for (NSView *subview in subviews) {
		[savedMasks addObject:[NSNumber numberWithUnsignedInteger:[subview autoresizingMask]]];
		[subview setAutoresizingMask:NSViewNotSizable];
	}
	for (NSView *subview in subviews) {
		NSRect frame = [subview frame];
		frame.origin.y += extra;
		[subview setFrame:frame];
	}
	NSRect viewFrame = [editingView frame];
	viewFrame.size.height += extra;
	[editingView setFrame:viewFrame];
	NSUInteger maskIndex = 0;
	for (NSView *subview in subviews)
		[subview setAutoresizingMask:[[savedMasks objectAtIndex:maskIndex++] unsignedIntegerValue]];
	[savedMasks release];
	[subviews release];

	NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(18, 6, 330, 18)];
	[button setButtonType:NSButtonTypeSwitch];
	[button setTitle:NSLocalizedString(@"Use title: or an H1 as the list title", @"Editing settings checkbox")];
	[button setFont:[NSFont systemFontOfSize:[NSFont systemFontSize]]];
	[button sizeToFit];
	NSRect fitted = [button frame];
	fitted.origin = NSMakePoint(18, 6);
	fitted.size.height = 18;
	CGFloat maxWidth = NSWidth([editingView frame]) - 28;
	if (fitted.size.width > maxWidth)
		fitted.size.width = maxWidth;
	[button setFrame:fitted];
	[button setTag:7332];
	[button setTarget:self];
	[button setAction:@selector(changedListTitleFromHeading:)];
	[button setState:[prefsController listTitleFromHeading]];
	[button setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[editingView addSubview:button];
	[button release];
}

- (void)addTrackBacklinksControl {
	if (!editingView || [editingView viewWithTag:7333])
		return;
	CGFloat extra = 28.0;
	NSArray *subviews = [[editingView subviews] copy];
	NSMutableArray *savedMasks = [[NSMutableArray alloc] initWithCapacity:[subviews count]];
	for (NSView *subview in subviews) {
		[savedMasks addObject:[NSNumber numberWithUnsignedInteger:[subview autoresizingMask]]];
		[subview setAutoresizingMask:NSViewNotSizable];
	}
	for (NSView *subview in subviews) {
		NSRect frame = [subview frame];
		frame.origin.y += extra;
		[subview setFrame:frame];
	}
	NSRect viewFrame = [editingView frame];
	viewFrame.size.height += extra;
	[editingView setFrame:viewFrame];
	NSUInteger maskIndex = 0;
	for (NSView *subview in subviews)
		[subview setAutoresizingMask:[[savedMasks objectAtIndex:maskIndex++] unsignedIntegerValue]];
	[savedMasks release];
	[subviews release];

	NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(18, 6, 330, 18)];
	[button setButtonType:NSButtonTypeSwitch];
	[button setTitle:NSLocalizedString(@"Track Backlinks", @"Editing settings checkbox")];
	[button setToolTip:NSLocalizedString(@"Show a list of other notes that link back to the current note", @"Editing settings checkbox tooltip")];
	[button setFont:[NSFont systemFontOfSize:[NSFont systemFontSize]]];
	[button sizeToFit];
	NSRect fitted = [button frame];
	fitted.origin = NSMakePoint(18, 6);
	fitted.size.height = 18;
	CGFloat maxWidth = NSWidth([editingView frame]) - 28;
	if (fitted.size.width > maxWidth)
		fitted.size.width = maxWidth;
	[button setFrame:fitted];
	[button setTag:7333];
	[button setTarget:self];
	[button setAction:@selector(changedTrackBacklinks:)];
	[button setState:[prefsController trackBacklinks]];
	[button setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[editingView addSubview:button];
	[button release];
}

- (IBAction)changedTrackBacklinks:(id)sender {
	[prefsController setTrackBacklinks:[(NSButton *)sender state] sender:self];
}

/* The Debug pane: what the app writes to the system log, and a way to look at it.
   Built here like the other added controls, so the six localized nibs stay as they are. */
- (NSView *)debugView {
	if (debugView)
		return debugView;
	debugView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 480, 120)];

	NSTextField *heading = [self themeLabelWithFrame:NSMakeRect(8, 89, 150, 17) title:NSLocalizedString(@"Write to system log:", @"Debug settings heading")];
	[debugView addSubview:heading];
	[heading release];

	logAllDiagnosticMessagesButton = [[NSButton alloc] initWithFrame:NSMakeRect(166, 89, 300, 18)];
	[logAllDiagnosticMessagesButton setButtonType:NSButtonTypeSwitch];
	[logAllDiagnosticMessagesButton setTitle:NSLocalizedString(@"All Diagnostic Messages", @"Debug settings checkbox")];
	[logAllDiagnosticMessagesButton setFont:[NSFont systemFontOfSize:[NSFont systemFontSize]]];
	[logAllDiagnosticMessagesButton setTag:7341];
	[logAllDiagnosticMessagesButton setTarget:self];
	[logAllDiagnosticMessagesButton setAction:@selector(changedLogAllDiagnosticMessages:)];
	[logAllDiagnosticMessagesButton setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[debugView addSubview:logAllDiagnosticMessagesButton];

	logErrorsAndWarningsButton = [[NSButton alloc] initWithFrame:NSMakeRect(166, 65, 300, 18)];
	[logErrorsAndWarningsButton setButtonType:NSButtonTypeSwitch];
	[logErrorsAndWarningsButton setTitle:NSLocalizedString(@"Errors and Warnings Only", @"Debug settings checkbox")];
	[logErrorsAndWarningsButton setFont:[NSFont systemFontOfSize:[NSFont systemFontSize]]];
	[logErrorsAndWarningsButton setTag:7340];
	[logErrorsAndWarningsButton setTarget:self];
	[logErrorsAndWarningsButton setAction:@selector(changedLogErrorsAndWarnings:)];
	[logErrorsAndWarningsButton setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[debugView addSubview:logErrorsAndWarningsButton];

	NSButton *consoleButton = [[NSButton alloc] initWithFrame:NSMakeRect(160, 22, 160, 24)];
	[consoleButton setBezelStyle:NSBezelStyleRounded];
	[consoleButton setTitle:NSLocalizedString(@"Open in Console", @"Debug settings button")];
	[consoleButton setFont:[NSFont systemFontOfSize:[NSFont systemFontSize]]];
	[consoleButton setTag:7342];
	[consoleButton setTarget:self];
	[consoleButton setAction:@selector(openConsole:)];
	[consoleButton setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[debugView addSubview:consoleButton];
	[consoleButton release];

	[self updateDebugControls];
	return debugView;
}

//every diagnostic message includes the errors and warnings, so that box is shown
//checked and cannot be turned off while the other is on
- (void)updateDebugControls {
	if (!debugView)
		return;
	BOOL all = [prefsController logsAllDiagnosticMessages];
	[logAllDiagnosticMessagesButton setState:all];
	[logErrorsAndWarningsButton setState:all || [prefsController logsErrorsAndWarnings]];
	[logErrorsAndWarningsButton setEnabled:!all];
}

- (IBAction)changedLogErrorsAndWarnings:(id)sender {
	[prefsController setLogsErrorsAndWarnings:[sender state] sender:self];
	[self updateDebugControls];
}

- (IBAction)changedLogAllDiagnosticMessages:(id)sender {
	[prefsController setLogsAllDiagnosticMessages:[sender state] sender:self];
	[self updateDebugControls];
}

- (IBAction)openConsole:(id)sender {
	NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
	NSURL *console = [workspace URLForApplicationWithBundleIdentifier:@"com.apple.Console"];
	if (!console) {
		NVLogWarning(@"Console.app was not found, so it cannot be opened from the Debug settings");
		NSBeep();
		return;
	}
	[workspace openApplicationAtURL:console configuration:[NSWorkspaceOpenConfiguration configuration] completionHandler:nil];
}

- (IBAction)changedEnterInListRenamesNote:(id)sender {
	[prefsController setEnterInListRenamesNote:[sender state] sender:self];
}

- (IBAction)changedAutoFormatsListBullets:(id)sender {
	[prefsController setAutoFormatsListBullets:[sender state] sender:self];
}

- (IBAction)changedListTitleFromHeading:(id)sender {
	[prefsController setListTitleFromHeading:[sender state] sender:self];
}

- (IBAction)changedMarkdownMarker:(id)sender {
	NSString *value = [[sender selectedItem] representedObject];
	NSInteger tag = [sender tag];
	if (tag == 7320)
		[prefsController setMarkdownBoldMarker:value];
	else if (tag == 7321)
		[prefsController setMarkdownItalicMarker:value];
	else if (tag == 7322)
		[prefsController setMarkdownListMarker:value];
}

- (IBAction)changedEditorTheme:(id)sender {
	[[NVThemeManager sharedManager] setEditorThemeFilename:[[sender selectedItem] representedObject] ?: @""];
}

- (IBAction)changedPreviewTheme:(id)sender {
	[[NVThemeManager sharedManager] setPreviewThemeFilename:[[sender selectedItem] representedObject] ?: @""];
}

- (IBAction)importThemes:(id)sender {
	[[NVThemeManager sharedManager] beginImportPanelForWindow:window];
}

- (IBAction)openThemesFolder:(id)sender {
	[[NVThemeManager sharedManager] openThemesFolder];
}

- (void)addSystemColorsControl {
	if (!fontsColorsView || !backgroundColorWell || [fontsColorsView viewWithTag:7330])
		return;
	NSRect wellFrame = [backgroundColorWell frame];
	NSTextField *hint = nil;
	for (NSView *subview in [fontsColorsView subviews]) {
		if (![subview isKindOfClass:[NSTextField class]] || [[(NSTextField *)subview cell] isEditable])
			continue;
		CGFloat gap = NSMinY(wellFrame) - NSMaxY([subview frame]);
		if (gap >= -2.0 && gap < 16.0 && NSWidth([subview frame]) > 200.0) {
			hint = (NSTextField *)subview;
			break;
		}
	}
	[hint setHidden:YES];

	CGFloat shift = 12.0;
	NSArray *subviews = [[fontsColorsView subviews] copy];
	NSMutableArray *savedMasks = [[NSMutableArray alloc] initWithCapacity:[subviews count]];
	for (NSView *subview in subviews) {
		[savedMasks addObject:[NSNumber numberWithUnsignedInteger:[subview autoresizingMask]]];
		[subview setAutoresizingMask:NSViewNotSizable];
	}
	for (NSView *subview in subviews) {
		NSRect frame = [subview frame];
		if (NSMaxY(frame) > NSMinY(wellFrame) + 1.0)
			frame.origin.y += shift;
		[subview setFrame:frame];
	}
	NSRect viewFrame = [fontsColorsView frame];
	viewFrame.size.height += shift;
	[fontsColorsView setFrame:viewFrame];
	NSUInteger maskIndex = 0;
	for (NSView *subview in subviews)
		[subview setAutoresizingMask:[[savedMasks objectAtIndex:maskIndex++] unsignedIntegerValue]];
	[savedMasks release];
	[subviews release];

	wellFrame = [backgroundColorWell frame];
	NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
	[button setTag:7330];
	[button setButtonType:NSButtonTypeMomentaryPushIn];
	[button setBezelStyle:NSBezelStyleRounded];
	[[button cell] setControlSize:NSControlSizeSmall];
	[button setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
	[button setTitle:NSLocalizedString(@"Use System Colors", @"restore system light and dark colors button")];
	[button setToolTip:NSLocalizedString(@"Follow the macOS light and dark appearance", @"restore system colors tooltip")];
	[button setTarget:self];
	[button setAction:@selector(useSystemColors:)];
	[button sizeToFit];
	NSRect frame = [button frame];
	frame.size.width += 12.0;
	frame.origin.x = NSMaxX(wellFrame) - frame.size.width;
	frame.origin.y = NSMinY(wellFrame) - frame.size.height - 4.0;
	[button setFrame:frame];
	[button setAutoresizingMask:[backgroundColorWell autoresizingMask]];
	[fontsColorsView addSubview:button];
	[button release];
}

- (void)syncColorControls {
	if (!foregroundColorWell || !backgroundColorWell)
		return;
	AppController *app = (AppController *)[NSApp delegate];
	NVEditorTheme *theme = [[NVThemeManager sharedManager] currentEditorTheme];
	NSInteger scheme = [[NSUserDefaults standardUserDefaults] integerForKey:@"ColorScheme"];
	NSColor *foreground = [app foregrndColor];
	NSColor *background = [app backgrndColor];
	if (theme) {
		foreground = [theme editorForegroundColor] ?: foreground;
		background = [theme editorBackgroundColor] ?: background;
	}
	if (theme) {
		[foregroundColorWell deactivate];
		[backgroundColorWell deactivate];
	}
	if (foreground && !NVDefaultColorsMatch([foregroundColorWell color], foreground))
		[foregroundColorWell setColor:foreground];
	if (background && !NVDefaultColorsMatch([backgroundColorWell color], background))
		[backgroundColorWell setColor:background];
	[foregroundColorWell setEnabled:theme == nil];
	[backgroundColorWell setEnabled:theme == nil];
	NSString *tip = theme ? NSLocalizedString(@"The selected editor theme sets this color", @"disabled color well tooltip") : nil;
	[foregroundColorWell setToolTip:tip];
	[backgroundColorWell setToolTip:tip];
	NSButton *button = (NSButton *)[fontsColorsView viewWithTag:7330];
	[button setEnabled:theme == nil && !NVDefaultColorSchemeFollowsSystem(scheme)];
}

- (void)colorSchemeDidChange:(NSNotification *)note {
	[self syncColorControls];
}

- (IBAction)useSystemColors:(id)sender {
	[foregroundColorWell deactivate];
	[backgroundColorWell deactivate];
	[(AppController *)[NSApp delegate] setBWColorScheme:self];
	[self syncColorControls];
}

/* Returns NO when the well only reports the color already on screen. */
- (BOOL)prepareCustomColor:(NSColor *)color background:(BOOL)isBackground {
	if ([[NVThemeManager sharedManager] currentEditorTheme])
		return NO;
	NSInteger scheme = [[NSUserDefaults standardUserDefaults] integerForKey:@"ColorScheme"];
	if (scheme == 2)
		return YES;
	NSAppearance *appearance = [NSApp effectiveAppearance];
	NSColor *shownForeground = NVDefaultTextColor(scheme, nil, appearance);
	NSColor *shownBackground = NVDefaultTextBackgroundColor(scheme, nil, appearance);
	if (NVDefaultColorsMatch(color, isBackground ? shownBackground : shownForeground))
		return NO;
	if (NVCustomColorsAreFactoryDefaults([prefsController foregroundTextColor], [prefsController backgroundTextColor])) {
		/* Keep the untouched color as it looks now. Passing prefsController skips the change callbacks. */
		if (isBackground)
			[prefsController setForegroundTextColor:shownForeground sender:prefsController];
		else
			[prefsController setBackgroundTextColor:shownBackground sender:prefsController];
	}
	return YES;
}

- (IBAction)changedBackgroundTextColorWell:(id)sender {
	NSColor *color = [backgroundColorWell color];
	if ([self prepareCustomColor:color background:YES])
		[prefsController setBackgroundTextColor:color sender:self];
}
- (IBAction)changedForegroundTextColorWell:(id)sender {
	NSColor *color = [foregroundColorWell color];
	if ([self prepareCustomColor:color background:NO])
		[prefsController setForegroundTextColor:color sender:self];
}
- (IBAction)changedSearchHighlightColorWell:(id)sender {
	[prefsController setSearchTermHighlightColor:[searchHighlightColorWell color] sender:self];
}
- (IBAction)changedHighlightSearchTerms:(id)sender {
	[prefsController setShouldHighlightSearchTerms:[highlightSearchTermsButton state] sender:self];
}
- (IBAction)changedStyledTextBehavior:(id)sender {
    [prefsController setPastePreservesStyle:[styledTextButton state] sender:self];
}
- (IBAction)changedAutoSuggestLinks:(id)sender {
    [prefsController setLinksAutoSuggested:[autoSuggestLinksButton state] sender:self];
}

- (IBAction)changedMakeURLsClickable:(id)sender {
	[prefsController setMakeURLsClickable:[makeURLsClickable state] sender:self];
}

- (IBAction)changedNoteDeletion:(id)sender {
	[prefsController setConfirmNoteDeletion:[confirmDeletionButton state] sender:self];
}

- (IBAction)changedPreserveFileIdentityWhenSaving:(id)sender {
	[prefsController setPreserveFileIdentityWhenSaving:[(NSButton *)sender state] sender:self];
}

- (void)addPreserveFileIdentityControl {
	if (!databaseView || [databaseView viewWithTag:7340])
		return;
	if (!notationPrefsView || [notationPrefsView superview] != databaseView)
		return;

	/* Leave the Notation prefs pane alone; shrinking it scrambled the
	   Synchronization/Storage/Security tabs. Grow the Notes page and park
	   the checkbox between the folder row and that pane. */
	CGFloat row = 28.0;
	NSRect viewFrame = [databaseView frame];
	viewFrame.size.height += row;
	[databaseView setFrame:viewFrame];

	for (NSView *subview in [databaseView subviews]) {
		if (subview == notationPrefsView)
			continue;
		NSRect frame = [subview frame];
		frame.origin.y += row;
		[subview setFrame:frame];
	}

	NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(18, NSMaxY([notationPrefsView frame]) + 6.0, 332, 18)];
	[button setButtonType:NSButtonTypeSwitch];
	[button setTitle:NSLocalizedString(@"Preserve file identity when saving", @"Notes settings checkbox")];
	[button setToolTip:NSLocalizedString(@"Keeps bookmarks, aliases, and extended attributes on note files across saves. A crash during save can leave a note file partly written; the text remains in nvALT's database. The Notes & Settings database is always saved atomically.", @"Notes settings checkbox tooltip")];
	[button setFont:[NSFont systemFontOfSize:[NSFont systemFontSize]]];
	[button setTag:7340];
	[button setTarget:self];
	[button setAction:@selector(changedPreserveFileIdentityWhenSaving:)];
	[button setState:[prefsController preserveFileIdentityWhenSaving]];
	[button setAutoresizingMask:NSViewMaxYMargin | NSViewMaxXMargin];
	[databaseView addSubview:button];
	[button release];
}

- (IBAction)changedNotesFolderLocation:(id)sender {
    NVLogInfo(@"Changed notes folder menu");
}

- (IBAction)changedQuitBehavior:(id)sender {
    [prefsController setQuitWhenClosingWindow:[quitWhenClosingButton state] sender:self];
}

- (IBAction)changedSpellChecking:(id)sender {
    [prefsController setCheckSpellingAsYouType:[checkSpellingButton state] sender:self];
}


- (IBAction)changedTabBehavior:(id)sender {
    if (sender != self)
	[self performSelector:@selector(changedTabBehavior:) withObject:self afterDelay:0.0];
    else
	[prefsController setTabIndenting:[[tabKeyRadioMatrix cellAtRow:0 column:0] state] sender:self];
}

- (IBAction)changedExternalEditorsMenu:(id)sender {
  //not currently called as an action in practice
  [self _selectDefaultExternalEditor];
}

- (void)_selectDefaultExternalEditor {
  ExternalEditor *ed = [[ExternalEditorListController sharedInstance] defaultExternalEditor];
  NSInteger idx = ed ? [externalEditorMenuButton indexOfItemWithRepresentedObject:ed] : 0;
  if (idx > -1) {
    [externalEditorMenuButton selectItemAtIndex:idx];
  }
}

- (IBAction)changedTableText:(id)sender {
	if (sender == tableTextMenuButton) {
		if ([tableTextSizeField selectedTag] != 3) [tableTextSizeField setFloatValue:[prefsController tableFontSize]];
		[self performSelector:@selector(changedTableText:) withObject:nil afterDelay:0.0];
	} else {
		[window makeFirstResponder:window];
		float newFontSize = 0.0;
		switch ([tableTextMenuButton selectedTag]) {
			case 1:
				newFontSize = [NSFont smallSystemFontSize];
				break;
			case 2:
				newFontSize = [NSFont systemFontSize];
				break;
			case 3:
				newFontSize = [tableTextSizeField floatValue];
		}
		[tableTextSizeField setHidden:([tableTextMenuButton selectedTag] != 3)];
		if (![tableTextSizeField isHidden])
			[tableTextSizeField selectText:sender];
		
		[prefsController setTableFontSize:newFontSize sender:self];
		[self previewNoteBodyFont];
	}
}

- (IBAction)changedTitleCompletion:(id)sender {
    [prefsController setAutoCompleteSearches:[completeNoteTitlesButton state] sender:self];
}

- (IBAction)changedSoftTabs:(id)sender {
	[prefsController setSoftTabs:[softTabsButton state] sender:self];
}

- (void)settingChangedForSelectorString:(NSString*)selectorString {
    if ([selectorString isEqualToString:SEL_STR(resolveNoteBodyFontFromNotationPrefsFromSender:)]) {
		[self previewNoteBodyFont];
//	} else if ([selectorString isEqualToString:SEL_STR(setCheckSpellingAsYouType:sender:)]) {
//		[checkSpellingButton setState:[prefsController checkSpellingAsYouType]];
	} else if ([selectorString isEqualToString:SEL_STR(setConfirmNoteDeletion:sender:)]) {
		[confirmDeletionButton setState:[prefsController confirmNoteDeletion]];
	} else if ([selectorString isEqualToString:SEL_STR(setNoteBodyLineHeight:sender:)]) {
		[self syncNoteBodyLineHeightControls];
	} else if ([selectorString isEqualToString:SEL_STR(setLogsErrorsAndWarnings:sender:)] ||
			   [selectorString isEqualToString:SEL_STR(setLogsAllDiagnosticMessages:sender:)]) {
		[self updateDebugControls];
	}
}

- (NSMenu*)directorySelectionMenu {
    NSMenu *theMenu = [[[NSMenu alloc] initWithTitle:@"Note Directory Menu"] autorelease];
    
    FSRef targetRef = {{0}};
    NSString *name = [prefsController displayNameForDefaultDirectoryWithFSRef:&targetRef];
    if (!name)
		name = NSLocalizedString(@"<Directory unknown>", nil);
	
	NSImage *iconImage = nil;
	if (!IsZeros(&targetRef, sizeof(FSRef)) || [[prefsController aliasDataForDefaultDirectory] fsRefAsAlias:&targetRef])
	    iconImage = [NSImage smallIconForFSRef:&targetRef];
	
    NSMenuItem *theMenuItem = [[[NSMenuItem alloc] initWithTitle:name action:nil keyEquivalent:@""] autorelease];
    
    if (iconImage)
		[theMenuItem setImage:iconImage];
    
    [theMenu addItem:theMenuItem];
    
    [theMenu addItem:[NSMenuItem separatorItem]];
    
    theMenuItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Other...", @"title of menu item for selecting a different notes folder")
											  action:@selector(changeDefaultDirectory) keyEquivalent:@""] autorelease];
    [theMenuItem setTarget:self];
    [theMenu addItem:theMenuItem];
    
    return theMenu;
}

- (void)changeDefaultDirectory {
	FSRef notesDirectoryRef;
	NSData *aliasData = nil;
	NSString *directoryPath = nil;

	if ([self getNewNotesRefFromOpenPanel:&notesDirectoryRef returnedPath:&directoryPath]) {
		
		//make sure we're not choosing the same folder as what we started with, because:
		//-[NotationController initWithAliasData:] might attempt to initialize journaling, which will already be in use
		FSRef currentNotesDirectoryRef;
		[[prefsController aliasDataForDefaultDirectory] fsRefAsAlias:&currentNotesDirectoryRef];
		if (FSCompareFSRefs(&notesDirectoryRef, &currentNotesDirectoryRef) != noErr) {
			
			if ((aliasData = [NSData aliasDataForFSRef:&notesDirectoryRef])) {
				[prefsController setAliasDataForDefaultDirectory:aliasData sender:self];
				[[prefsController notationPrefs] checkForKnownRedundantSyncConduitsAtPath:directoryPath];
			}
		} else {
			NVLogWarning(@"This folder is already chosen!");
		}
		
	}

	[folderLocationsMenuButton setMenu:[self directorySelectionMenu]];

	if ([folderLocationsMenuButton numberOfItems] > 0)
		[folderLocationsMenuButton selectItemAtIndex:0];
}

- (IBAction)changedRTL:(id)sender {
	[prefsController setRTL:[rtlButton state] sender:self];
	[[NSApp delegate] updateRTL];
}

- (BOOL)getNewNotesRefFromOpenPanel:(FSRef*)notesDirectoryRef returnedPath:(NSString**)path {
    NSString *startingDirectory = nil;
	
    if (!notesDirectoryRef) {
		NVLogError(@"notesDirectoryRef is NULL!");
		return NO;
    }
    
    FSRef currentNotesDirectoryRef;
    //resolve alias to fsref; get path from fsref
    if ([[prefsController aliasDataForDefaultDirectory] fsRefAsAlias:&currentNotesDirectoryRef]) {
		NSString *resolvedPath = [[NSFileManager defaultManager] pathWithFSRef:&currentNotesDirectoryRef];
		if (resolvedPath) startingDirectory = resolvedPath;
    }
    
    NSOpenPanel *openPanel = [NSOpenPanel openPanel];
    [openPanel setCanCreateDirectories:YES];
    [openPanel setCanChooseFiles:NO];
    [openPanel setCanChooseDirectories:YES];
    [openPanel setResolvesAliases:YES];
    [openPanel setAllowsMultipleSelection:NO];
    [openPanel setTreatsFilePackagesAsDirectories:NO];
    [openPanel setTitle:NSLocalizedString(@"Select a folder",@"title of open panel for selecting a notes folder")];
    [openPanel setPrompt:NSLocalizedString(@"Select", @"title of open panel button to select a folder")];
    [openPanel setMessage:NSLocalizedString(@"Select the folder that Notational Velocity should use for reading and storing notes.",nil)];
    /* A missing notes folder (a Dropbox path that was moved, for example) leaves startingDirectory nil.
       fileURLWithPath: throws on nil and the panel never appears. */
    if ([startingDirectory length]) {
		@try {
			[openPanel setDirectoryURL:[NSURL fileURLWithPath:startingDirectory isDirectory:YES]];
		} @catch (NSException *exception) {
			NVLogInfo(@"Opening the notes folder picker without a starting directory (%@)", [exception reason]);
		}
    }
    [openPanel setAllowedFileTypes:nil];
    if ([openPanel runModal]==NSFileHandlingPanelOKButton) {
        
		CFStringRef filename = (CFStringRef)[[openPanel URL]path];
		if (!filename)
			return NO;
		
		if (path)
			*path = [[[[openPanel URL]path] copy] autorelease];
		
		//yes, I know that navigation services uses uses FSRefs, but NSSavePanel saves us much more work
		CFURLRef url = CFURLCreateWithFileSystemPath(kCFAllocatorDefault, filename, kCFURLPOSIXPathStyle, true);
		[(id)url autorelease];
		if (!url || !CFURLGetFSRef(url, notesDirectoryRef))
			return NO;
		
		return YES;
    }
    
    return NO;
}

- (NotationPrefsViewController*)notationPrefsViewController {
	if (!notationPrefsViewController) {
		notationPrefsViewController = [[NotationPrefsViewController alloc] init];
	}
	return notationPrefsViewController;
}

- (NSView*)databaseView {
    if (![notationPrefsView subviews] || ![[notationPrefsView subviews] count])
		[notationPrefsView addSubview:[[self notationPrefsViewController] view]];
	[self addPreserveFileIdentityControl];
    return databaseView;
}

- (void)addToolbarItemWithName:(NSString*)name {
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:name];
	
	NSString *localizedTitle = [[NSBundle mainBundle] localizedStringForKey:name value:@"" table:nil];
    [item setPaletteLabel:localizedTitle];
    [item setLabel:localizedTitle];
    //[item setToolTip:@"General settings: appearance and behavior"];
    [item setImage:[[[NSImage alloc] initWithContentsOfFile:[[NSBundle mainBundle] pathForResource:name ofType:@"tiff"]] autorelease]];
    [item setTarget:self];
    [item setAction:@selector(switchViews:)];
    [items setObject:item forKey:name];
    [item release];
}

- (void)awakeFromNib {
	
	[window setDelegate:self];
	
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changedTableText:)
												 name:NSControlTextDidEndEditingNotification object:tableTextSizeField];
    
    [tabKeyRadioMatrix setState:[prefsController tabKeyIndents] atRow:0 column:0];
    [tabKeyRadioMatrix setState:![prefsController tabKeyIndents] atRow:1 column:0];
    
    float fontSize = [prefsController tableFontSize];
    int fontButtonIndex = 3;
    if (fontSize == [NSFont smallSystemFontSize]) fontButtonIndex = 0;
    else if (fabsf(fontSize - (float)[NSFont systemFontSize]) < 0.01f) fontButtonIndex = 1;
    [tableTextMenuButton selectItemAtIndex:fontButtonIndex];
    [tableTextSizeField setFloatValue:fontSize];
    [tableTextSizeField setHidden:(fontButtonIndex != 3)];
    
    [externalEditorMenuButton setMenu:[[ExternalEditorListController sharedInstance] addEditorPrefsMenu]];
    [self _selectDefaultExternalEditor];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changedExternalEditorsMenu:) 
                           name:ExternalEditorsChangedNotification object:nil];
    
    [completeNoteTitlesButton setState:[prefsController autoCompleteSearches]];
//    [checkSpellingButton setState:[prefsController checkSpellingAsYouType]];
    [confirmDeletionButton setState:[prefsController confirmNoteDeletion]];
    [quitWhenClosingButton setState:[prefsController quitWhenClosingWindow]];
    [styledTextButton setState:[prefsController pastePreservesStyle]];
    [autoSuggestLinksButton setState:[prefsController linksAutoSuggested]];
	[softTabsButton setState:[prefsController softTabs]];
	[makeURLsClickable setState:[prefsController URLsAreClickable]];
    [rtlButton setState:[prefsController rtl]];
    [self addListFontControls];
    [self addLineHeightControls];
    [self addSystemColorsControl];
    [self addThemeControls];
    [self addMarkdownMarkerControls];
    [self addEnterInListControl];
    [self addAutoFormatListsControl];
    [self addListTitleFromHeadingControl];
    [self addTrackBacklinksControl];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themesDidChange:) name:NVThemesDidChangeNotification object:nil];
    [self previewNoteBodyFont];
	[appShortcutField setStringValue:[[prefsController appActivationKeyCombo] description]];
	[searchHighlightColorWell setColor:[prefsController searchTermHighlightColorRaw:YES]];
	[highlightSearchTermsButton setState:[prefsController highlightSearchTerms]];
	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(colorSchemeDidChange:) name:NVColorSchemeDidChangeNotification object:nil];
	[self syncColorControls];
    [maxWidthSlider setDoubleValue:[[NSUserDefaults standardUserDefaults] doubleForKey:@"NoteBodyMaxWidth"]];
	//for elasticthreads' hide dock icon option, check if OS compatible
	if (IsSnowLeopardOrLater) {
		[togDockButton setEnabled:YES];
		
		if ([[NSUserDefaults standardUserDefaults] boolForKey:@"ShowDockIcon"]) {
            [togDockButton setTitle:@"Hide Dock Icon"];
//			[togDockLabel setStringValue:@"This will immediately restart NV"];		
		}else {
            [togDockButton setTitle:@"Show Dock Icon"];
//			[togDockLabel setStringValue:@""];
		}

	}else {	
		[togDockButton setEnabled:NO];
		[togDockButton setHidden:YES];
//		[togDockLabel setHidden:YES];
	}
    //for Brett's Markdownify/Readability import
	[useMarkdownImportButton setState:[prefsController useMarkdownImport]];
	[useReadabilityButton setState:[prefsController useReadability]];
	[useReadabilityButton setEnabled:[useMarkdownImportButton state]];
	
    [altRowsButton setState:[prefsController alternatingRows]];
    [showGridButton setState:[prefsController showGrid]];
    [autoPairButton setState:[prefsController useAutoPairing]];
    items = [[NSMutableDictionary alloc] init];
    [self installSettingsSplitView];
}


- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSString *)itemIdentifier willBeInsertedIntoToolbar:(BOOL)flag {
    return [items objectForKey:itemIdentifier];
}

- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar*)theToolbar {
    return [self toolbarDefaultItemIdentifiers:theToolbar];
}

- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar*)theToolbar {
    return [NSArray arrayWithObjects:@"General", @"Notes", @"Editing", @"Fonts & Colors", @"Debug", nil];
}

- (NSArray *)toolbarSelectableItemIdentifiers: (NSToolbar *)toolbar {
    //make all of them selectable. This puts that little grey outline thing around an item when you select it.
    return [items allKeys];
}

- (NSArray *)settingsPaneNames {
	return [NSArray arrayWithObjects:@"General", @"Notes", @"Editing", @"Fonts & Colors", @"Debug", nil];
}

- (NSArray *)settingsPaneSymbols {
	return [NSArray arrayWithObjects:@"gearshape", @"note.text", @"square.and.pencil", @"textformat", @"ladybug", nil];
}

- (NSString *)localizedSettingsTitleForPane:(NSString *)name {
	return [[NSBundle mainBundle] localizedStringForKey:name value:name table:nil];
}

- (NSView *)settingsViewForPane:(NSString *)name {
	if ([name isEqualToString:@"General"])
		return generalView;
	if ([name isEqualToString:@"Notes"])
		return [self databaseView];
	if ([name isEqualToString:@"Editing"])
		return editingView;
	if ([name isEqualToString:@"Fonts & Colors"])
		return fontsColorsView;
	if ([name isEqualToString:@"Debug"])
		return [self debugView];
	return nil;
}

- (void)installSettingsSplitView {
	CGFloat sidebarWidth = 196;
	CGFloat paneWidth = 0;
	CGFloat paneHeight = 0;
	NSView *notesPane = [self databaseView];
	NSArray *panes = [NSArray arrayWithObjects:generalView, notesPane, editingView, fontsColorsView, [self debugView], nil];
	for (NSView *pane in panes) {
		paneWidth = MAX(paneWidth, NSWidth([pane frame]));
		paneHeight = MAX(paneHeight, NSHeight([pane frame]));
	}
	settingsPanes = [panes retain];
	CGFloat inset = 16;
	NSSize contentSize = NSMakeSize(sidebarWidth + paneWidth + inset * 2, paneHeight + inset * 2);

	detailView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, paneWidth + inset * 2, contentSize.height)];

	NSVisualEffectView *sidebarBackground = [[NSVisualEffectView alloc] initWithFrame:NSMakeRect(0, 0, sidebarWidth, contentSize.height)];
	[sidebarBackground setMaterial:NSVisualEffectMaterialSidebar];
	[sidebarBackground setBlendingMode:NSVisualEffectBlendingModeBehindWindow];
	[sidebarBackground setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];

	NSScrollView *sidebarScroll = [[NSScrollView alloc] initWithFrame:[sidebarBackground bounds]];
	[sidebarScroll setDrawsBackground:NO];
	[sidebarScroll setBorderType:NSNoBorder];
	[sidebarScroll setHasVerticalScroller:NO];
	[sidebarScroll setAutohidesScrollers:YES];
	[sidebarScroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];

	sidebarTable = [[NSTableView alloc] initWithFrame:[sidebarScroll bounds]];
	NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"pane"];
	[column setWidth:sidebarWidth - 8];
	[column setResizingMask:NSTableColumnAutoresizingMask];
	[sidebarTable addTableColumn:column];
	[column release];
	[sidebarTable setHeaderView:nil];
	[sidebarTable setRowHeight:32];
	[sidebarTable setIntercellSpacing:NSMakeSize(0, 4)];
	[sidebarTable setStyle:NSTableViewStyleSourceList];
	[sidebarTable setSelectionHighlightStyle:NSTableViewSelectionHighlightStyleSourceList];
	[sidebarTable setBackgroundColor:[NSColor clearColor]];
	[sidebarTable setAllowsEmptySelection:NO];
	[sidebarTable setFocusRingType:NSFocusRingTypeNone];
	[sidebarTable setDataSource:self];
	[sidebarTable setDelegate:self];
	[sidebarScroll setDocumentView:sidebarTable];
	[sidebarBackground addSubview:sidebarScroll];
	[sidebarScroll release];

	NSViewController *sidebarController = [[NSViewController alloc] init];
	[sidebarController setView:sidebarBackground];
	[sidebarBackground release];
	NSViewController *detailController = [[NSViewController alloc] init];
	[detailController setView:detailView];

	NSSplitViewController *split = [[NSSplitViewController alloc] init];
	NSSplitViewItem *sidebarItem = [NSSplitViewItem sidebarWithViewController:sidebarController];
	[sidebarItem setMinimumThickness:sidebarWidth];
	[sidebarItem setMaximumThickness:sidebarWidth];
	[sidebarItem setCanCollapse:NO];
	NSSplitViewItem *detailItem = [NSSplitViewItem splitViewItemWithViewController:detailController];
	[split addSplitViewItem:sidebarItem];
	[split addSplitViewItem:detailItem];
	[sidebarController release];
	[detailController release];

	[window setTitle:NSLocalizedString(@"Settings", @"settings window title")];
	[window setContentMinSize:contentSize];
	[window setContentMaxSize:contentSize];
	[window setContentViewController:split];
	[window setContentSize:contentSize];
	[split release];

	NSString *selected = [prefsController lastSelectedPreferencesPane];
	NSUInteger index = [[self settingsPaneNames] indexOfObject:selected];
	if (index == NSNotFound)
		index = 0;
	/* Row 0 is already selected by the time the delegate exists: attaching the
	   data source selects it because an empty selection is not allowed, and that
	   happens before setDelegate:. Selecting General again sends no notification,
	   so the pane would stay empty until another row is chosen. */
	[sidebarTable selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
	[self showSettingsPaneNamed:[[self settingsPaneNames] objectAtIndex:index]];
}

- (void)showSettingsPaneNamed:(NSString *)name {
	NSView *prefsView = [self settingsViewForPane:name];
	if (!prefsView)
		return;
	if (prefsView == databaseView)
		[folderLocationsMenuButton setMenu:[self directorySelectionMenu]];

	[[NSFontPanel sharedFontPanel] close];

	NSArray *existing = [[detailView subviews] copy];
	for (NSView *subview in existing)
		[subview removeFromSuperview];
	[existing release];

	CGFloat inset = 16;
	NSRect paneFrame = [prefsView frame];
	CGFloat hostHeight = NSHeight([detailView bounds]);
	paneFrame.origin.x = inset;
	paneFrame.origin.y = hostHeight - NSHeight(paneFrame) - inset;
	[prefsView setFrame:paneFrame];
	[prefsView setAutoresizingMask:NSViewMinYMargin | NSViewMaxXMargin];
	[detailView addSubview:prefsView];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
	return (NSInteger)[[self settingsPaneNames] count];
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
	NSTableCellView *cell = [tableView makeViewWithIdentifier:@"SettingsPane" owner:self];
	if (!cell) {
		cell = [[[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 180, 32)] autorelease];
		[cell setIdentifier:@"SettingsPane"];
		NSImageView *imageView = [[NSImageView alloc] initWithFrame:NSMakeRect(10, 6, 20, 20)];
		[imageView setImageScaling:NSImageScaleProportionallyUpOrDown];
		NSTextField *label = [[NSTextField alloc] initWithFrame:NSMakeRect(36, 6, 140, 18)];
		[label setBezeled:NO];
		[label setDrawsBackground:NO];
		[label setEditable:NO];
		[label setSelectable:NO];
		[label setFont:[NSFont systemFontOfSize:13]];
		[label setTextColor:[NSColor labelColor]];
		[label setAutoresizingMask:NSViewWidthSizable];
		[cell setImageView:imageView];
		[cell setTextField:label];
		[cell addSubview:imageView];
		[cell addSubview:label];
		[imageView release];
		[label release];
	}
	NSString *name = [[self settingsPaneNames] objectAtIndex:(NSUInteger)row];
	NSString *title = [self localizedSettingsTitleForPane:name];
	[[cell textField] setStringValue:title];
	NSImage *symbol = [NSImage imageWithSystemSymbolName:[[self settingsPaneSymbols] objectAtIndex:(NSUInteger)row] accessibilityDescription:title];
	[symbol setTemplate:YES];
	[[cell imageView] setImage:symbol];
	return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
	NSInteger row = [sidebarTable selectedRow];
	if (row < 0)
		return;
	NSString *name = [[self settingsPaneNames] objectAtIndex:(NSUInteger)row];
	[prefsController setLastSelectedPreferencesPane:name sender:self];
	[self showSettingsPaneNamed:name];
}

- (void)switchViews:(NSToolbarItem *)item {
	NSString *sender = item ? [item itemIdentifier] : [prefsController lastSelectedPreferencesPane];
	NSUInteger index = [[self settingsPaneNames] indexOfObject:sender];
	if (index == NSNotFound)
		index = 0;
	[sidebarTable selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
}

//elasticwork

- (IBAction)toggleHideDockIcon:(id)sender{
    NSUserDefaults *stdDefaults=[NSUserDefaults standardUserDefaults];
    BOOL showIt=![stdDefaults boolForKey:@"ShowDockIcon"];
    if (showIt) {
        [stdDefaults setBool:YES forKey:@"ShowDockIcon"];
        [togDockButton setTitle:@"Hide Dock Icon"];        
//        [togDockLabel setStringValue:@"This will immediately restart NV"];	
    }else{
        [stdDefaults setBool:YES forKey:@"StatusBarItem"];
        [stdDefaults setBool:NO forKey:@"ShowDockIcon"];
        [togDockButton setTitle:@"Show Dock Icon"];
    }
    [stdDefaults synchronize];
	[[NSNotificationCenter defaultCenter]postNotificationName:@"AppShouldToggleDockIcon" object:[NSNumber numberWithBool:showIt]];
}

- (IBAction)toggleStatusItem:(id)sender{
    BOOL show = ([sender state] == NSOnState);
    [[NSUserDefaults standardUserDefaults] setBool:show forKey:@"StatusBarItem"];
	[[NSNotificationCenter defaultCenter] postNotificationName:@"AppShouldToggleStatusItem" object:[NSNumber numberWithBool:show]];
}


- (IBAction)toggleKeepsTextWidthInWindow:(id)sender{
   
    [prefsController setManagesTextWidthInWindow:[sender state] sender:self];
//		[[NSApp delegate] setMaxNoteBodyWidth];
}

- (IBAction)setMaxWidth:(id)sender{
	CGFloat dbWidth = [maxWidthSlider floatValue];	
	dbWidth = dbWidth - fmod(dbWidth,2.0);
	[prefsController setMaxNoteBodyWidth:dbWidth sender:self];
//	[[NSApp delegate] setMaxNoteBodyWidth];
}

- (IBAction)changedUseMarkdownImport:(id)sender {
	[prefsController setUseMarkdownImport:[useMarkdownImportButton state] sender:self];
	[useReadabilityButton setEnabled:[useMarkdownImportButton state]];
}

- (IBAction)changedUseReadability:(id)sender {
	[prefsController setUseReadability:[useReadabilityButton state] sender:self];
}

- (IBAction)changedAltRows:(id)sender {
	[prefsController setAlternatingRows:[altRowsButton state] sender:self];
    [[NSApp delegate] refreshNotesList];
}

- (IBAction)changedAutoPairing:(id)sender{
	[prefsController setUseAutoPairing:[autoPairButton state]];
    //  [[NSApp delegate] refreshNotesList];
}

- (IBAction)changedShowGrid:(id)sender {
	[prefsController setShowGrid:[showGridButton state] sender:self];
    [[NSApp delegate] refreshNotesList];
}

@end
