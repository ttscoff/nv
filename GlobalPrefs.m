//
//  GlobalPrefs.m
//  Notation
//
//  Created by Zachary Schneirov on 1/31/06.

/*Copyright (c) 2010, Zachary Schneirov. All rights reserved.
    This file is part of Notational Velocity.

    Notational Velocity is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    Notational Velocity is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with Notational Velocity.  If not, see <http://www.gnu.org/licenses/>. */


#import "GlobalPrefs.h"
#import "NSData_transformations.h"
#import "NotationPrefs.h"
#import "BookmarksController.h"
#import "AttributedPlainText.h"
#import "FastListDataSource.h"
#import "NotesTableView.h"
#import "PTHotKey.h"
#import "PTKeyCombo.h"
#import "PTHotKeyCenter.h"
#import "NSString_NV.h"
#import "AppController.h"
#import "SearchHighlight.h"
#import "NVThemeManager.h"
#import "NoteLineHeight.h"
#import "NVTheme.h"
#import "DefaultAppearance.h"

#define SEND_CALLBACKS() sendCallbacksForGlobalPrefs(self, _cmd, sender)

static NSString *TriedToImportBlorKey = @"TriedToImportBlor";
static NSString *DirectoryAliasKey = @"DirectoryAlias";
static NSString *AutoCompleteSearchesKey = @"AutoCompleteSearches";
static NSString *NoteAttributesVisibleKey = @"NoteAttributesVisible";
static NSString *TableFontSizeKey = @"TableFontPointSize";
static NSString *NVFontSizeEpochKey = @"NVFontSizeEpoch";
static BOOL upgradedLegacyBodyFont = NO;
static NSString *TableSortColumnKey = @"TableSortColumn";
static NSString *TableIsReverseSortedKey = @"TableIsReverseSorted";
static NSString *TableColumnsHaveBodyPreviewKey = @"TableColumnsHaveBodyPreview";
static NSString *NoteBodyFontKey = @"NoteBodyFont";
static NSString *NoteBodyLineHeightKey = @"NoteBodyLineHeight";
static NSString *NoteListFontKey = @"NoteListFont";
static NSString *ConfirmNoteDeletionKey = @"ConfirmNoteDeletion";
static NSString *LogErrorsAndWarningsKey = @"LogErrorsAndWarnings";
static NSString *LogAllDiagnosticMessagesKey = @"LogAllDiagnosticMessages";
static NSString *CheckSpellingInNoteBodyKey = @"CheckSpellingInNoteBody";
static NSString *TextReplacementInNoteBodyKey = @"TextReplacementInNoteBody";
static NSString *QuitWhenClosingMainWindowKey = @"QuitWhenClosingMainWindow";
static NSString *TabKeyIndentsKey = @"TabKeyIndents";
static NSString *EnterInListRenamesNoteKey = @"EnterInListRenamesNote";
static NSString *PastePreservesStyleKey = @"PastePreservesStyle";
static NSString *AutoFormatsDoneTagKey = @"AutoFormatsDoneTag";
static NSString *AutoFormatsListBulletsKey = @"AutoFormatsListBullets";
static NSString *AutoSuggestLinksKey = @"AutoSuggestLinks";
static NSString *AutoIndentsNewLinesKey = @"AutoIndentsNewLines";
static NSString *HighlightSearchTermsKey = @"HighlightSearchTerms";
static NSString *SearchTermHighlightColorKey = @"SearchTermHighlightColor";
static NSString *ForegroundTextColorKey = @"ForegroundTextColor";
static NSString *BackgroundTextColorKey = @"BackgroundTextColor";
static NSString *UseSoftTabsKey = @"UseSoftTabs";
static NSString *NumberOfSpacesInTabKey = @"NumberOfSpacesInTab";
static NSString *MakeURLsClickableKey = @"MakeURLsClickable";
static NSString *ListTitleFromHeadingKey = @"ListTitleFromHeading";
static NSString *AppActivationKeyCodeKey = @"AppActivationKeyCode";
static NSString *AppActivationModifiersKey = @"AppActivationModifiers";
static NSString *HorizontalLayoutKey = @"HorizontalLayout";
static NSString *BookmarksKey = @"Bookmarks";
static NSString *LastScrollOffsetKey = @"LastScrollOffset";
static NSString *LastNoteTopCharIndexKey = @"LastNoteTopCharIndex";
static NSString *LastSearchStringKey = @"LastSearchString";
static NSString *LastSelectedNoteUUIDBytesKey = @"LastSelectedNoteUUIDBytes";
static NSString *LastSelectedPreferencesPaneKey = @"LastSelectedPrefsPane";
//elasticthreads prefs
static NSString *StatusBarItem = @"StatusBarItem";
static NSString	*ShowDockIcon = @"ShowDockIcon";
static NSString	*KeepsMaxTextWidth = @"KeepsMaxTextWidth";
static NSString	*NoteBodyMaxWidth = @"NoteBodyMaxWidth";
static NSString	*ColorScheme = @"ColorScheme";
static NSString *UseMarkdownImportKey = @"UseMarkdownImport";
static NSString *UseReadabilityKey = @"UseReadability";
static NSString *ShowGridKey = @"ShowGrid";
static NSString *AlternatingRowsKey = @"AlternatingRows";
static NSString *RTLKey = @"rtl";
static NSString *ShowWordCount = @"ShowWordCount";
static NSString *markupPreviewMode = @"markupPreviewMode";
static NSString *UseAutoPairing = @"UseAutoPairing";
static NSString *MarkdownBoldMarkerKey = @"MarkdownBoldMarker";
static NSString *MarkdownItalicMarkerKey = @"MarkdownItalicMarker";
static NSString *MarkdownListMarkerKey = @"MarkdownListMarker";
static NSString *UsesMarkdownCompletions = @"UsesMarkdownCompletions";
static NSString *UseFinderTagsKey = @"UseFinderTags";
static NSString *UseSmartInsertDeleteKey = @"UseSmartInsertDelete";
static NSString *PreserveFileIdentityWhenSavingKey = @"PreserveFileIdentityWhenSaving";
static NSString *TrackBacklinksKey = @"TrackBacklinks";
//static NSString *PasteClipboardOnNewNoteKey = @"PasteClipboardOnNewNote";

//these 4 strings manually localized
NSString *NoteTitleColumnString = @"Title";
NSString *NoteLabelsColumnString = @"Tags";
NSString *NoteDateModifiedColumnString = @"Date Modified";
NSString *NoteDateCreatedColumnString = @"Date Added";

//virtual column
NSString *NotePreviewString = @"Note Preview";

NSString *NVPTFPboardType = @"Notational Velocity Poor Text Format";

NSString *HotKeyAppToFrontName = @"bring Notational Velocity to the foreground";


@implementation GlobalPrefs

static void sendCallbacksForGlobalPrefs(GlobalPrefs* self, SEL selector, id originalSender) {
	if (originalSender != self) {
		typedef void (*NVPrefsCallback)(id, SEL, SEL, id);
		((NVPrefsCallback)self->runCallbacksIMP)(self, @selector(notifyCallbacksForSelector:excludingSender:),
							 selector, originalSender);
	}
}

- (id)init {
	if (self=[super init]) {
        
		runCallbacksIMP = [self methodForSelector:@selector(notifyCallbacksForSelector:excludingSender:)];
		selectorObservers = [[NSMutableDictionary alloc] init];
		
		defaults = [NSUserDefaults standardUserDefaults];
		
		tableColumns = nil;

		[defaults registerDefaults:[NSDictionary dictionaryWithObjectsAndKeys:
			[NSNumber numberWithBool:YES], UseFinderTagsKey,
			[NSNumber numberWithBool:YES], AutoSuggestLinksKey,
			[NSNumber numberWithBool:YES], AutoFormatsDoneTagKey, 
			[NSNumber numberWithBool:YES], AutoIndentsNewLinesKey, 
			[NSNumber numberWithBool:YES], AutoFormatsListBulletsKey,
			[NSNumber numberWithBool:NO], UseSoftTabsKey,
			[NSNumber numberWithInteger:4], NumberOfSpacesInTabKey,
			[NSNumber numberWithBool:YES], PastePreservesStyleKey,
			[NSNumber numberWithBool:YES], TabKeyIndentsKey,
			[NSNumber numberWithBool:YES], EnterInListRenamesNoteKey,
			[NSNumber numberWithBool:YES], ConfirmNoteDeletionKey,
			[NSNumber numberWithBool:NO], PreserveFileIdentityWhenSavingKey,
			[NSNumber numberWithBool:NO], TrackBacklinksKey,
			[NSNumber numberWithBool:YES], LogErrorsAndWarningsKey,
			[NSNumber numberWithBool:NO], LogAllDiagnosticMessagesKey,
			[NSNumber numberWithBool:YES], CheckSpellingInNoteBodyKey, 
            [NSNumber numberWithBool:NO], TextReplacementInNoteBodyKey,
            [NSNumber numberWithBool:NO], UseSmartInsertDeleteKey,
			[NSNumber numberWithBool:YES], AutoCompleteSearchesKey,
			[NSNumber numberWithBool:YES], QuitWhenClosingMainWindowKey, 
			[NSNumber numberWithBool:NO], TriedToImportBlorKey,
			[NSNumber numberWithBool:NO], HorizontalLayoutKey,
			[NSNumber numberWithBool:YES], MakeURLsClickableKey,
			[NSNumber numberWithBool:NO], ListTitleFromHeadingKey,
			[NSNumber numberWithBool:YES], HighlightSearchTermsKey, 
			[NSNumber numberWithBool:YES], TableColumnsHaveBodyPreviewKey, 
			[NSNumber numberWithDouble:0.0], LastScrollOffsetKey,
			@"General", LastSelectedPreferencesPaneKey, 
			[NSNumber numberWithBool:NO], StatusBarItem, 
			[NSNumber numberWithBool:NO], KeepsMaxTextWidth,
			[NSNumber numberWithFloat:660.0], NoteBodyMaxWidth,
			[NSNumber numberWithInt:0], ColorScheme,
            [NSNumber numberWithBool:YES],ShowDockIcon,
			[NSNumber numberWithBool:NO], RTLKey,
            [NSNumber numberWithBool:YES], ShowWordCount,
            [NSNumber numberWithInt:MultiMarkdownPreview], markupPreviewMode,
			[NSNumber numberWithBool:NO], UseMarkdownImportKey,
			[NSNumber numberWithBool:NO], UseReadabilityKey,
            [NSNumber numberWithBool:YES], ShowGridKey,
            [NSNumber numberWithBool:NO], AlternatingRowsKey,
            [NSNumber numberWithBool:NO], UseAutoPairing,
            @"*", MarkdownBoldMarkerKey,
            @"*", MarkdownItalicMarkerKey,
            @"*", MarkdownListMarkerKey,
            [NSNumber numberWithBool:YES], UsesMarkdownCompletions,

			[NSArchiver archivedDataWithRootObject:
			 [GlobalPrefs defaultNoteBodyFont]], NoteBodyFontKey,
			
			[NSArchiver archivedDataWithRootObject:[NSColor blackColor]], ForegroundTextColorKey,
			[NSArchiver archivedDataWithRootObject:[NSColor whiteColor]], BackgroundTextColorKey,
			
			[NSArchiver archivedDataWithRootObject:
			 [NSColor colorWithCalibratedRed:0.945 green:0.702 blue:0.702 alpha:1.0f]], SearchTermHighlightColorKey,
			
			[NSNumber numberWithFloat:[NSFont systemFontSize]], TableFontSizeKey, 
			[NSArray arrayWithObjects:NoteTitleColumnString, NoteDateModifiedColumnString, nil], NoteAttributesVisibleKey,
			NoteDateModifiedColumnString, TableSortColumnKey,
			[NSNumber numberWithBool:YES], TableIsReverseSortedKey, nil]];
		
		autoCompleteSearches = [defaults boolForKey:AutoCompleteSearchesKey];
		//the logging module starts out writing errors and warnings; the saved settings take over here
		NVLogSetEnabled([defaults boolForKey:LogErrorsAndWarningsKey], [defaults boolForKey:LogAllDiagnosticMessagesKey]);
		[self _upgradeLegacyFontSizesIfNeeded];
		NVMigrateColorScheme(defaults);
	}
	return self;
}

+ (NSFont *)regularSystemFont {
	return [NSFont systemFontOfSize:[NSFont systemFontSize]];
}

+ (NSFont *)nv_fontWithNames:(NSArray *)names size:(CGFloat)size {
	for (NSString *name in names) {
		NSFont *font = [NSFont fontWithName:name size:size];
		if (font)
			return font;
	}
	return [NSFont systemFontOfSize:size];
}

+ (NSFont *)defaultNoteBodyFont {
	return [self nv_fontWithNames:[NSArray arrayWithObjects:@"SFPro-Regular", @"SFProText-Regular", nil] size:16.0];
}

+ (NSFont *)defaultNoteListFont {
	return [self nv_fontWithNames:[NSArray arrayWithObjects:@"SFPro-Regular", @"SFProText-Regular", nil] size:14.0];
}

+ (BOOL)fontIsUnreleasedAvenirListDefault:(NSFont *)font {
	if (!font || ![font isKindOfClass:[NSFont class]])
		return NO;
	NSString *name = [font fontName];
	return [name isEqualToString:@"Avenir-Book"] || [name isEqualToString:@"Avenir-Roman"] || [name isEqualToString:@"AvenirNext-Regular"];
}

+ (BOOL)fontIsLegacyBodyDefault:(NSFont *)font {
	if (!font || ![font isKindOfClass:[NSFont class]])
		return NO;
	NSString *name = [font fontName];
	BOOL helvetica = [name isEqualToString:@"Helvetica"] || [name isEqualToString:@"Helvetica-Regular"];
	if (helvetica && fabs([font pointSize] - 12.0) < 0.01)
		return YES;
	NSFont *system = [NSFont systemFontOfSize:[font pointSize]];
	BOOL systemFace = system && [name isEqualToString:[system fontName]];
	CGFloat size = [font pointSize];
	BOOL stockSize = fabs(size - [NSFont systemFontSize]) < 0.01 || fabs(size - [NSFont smallSystemFontSize]) < 0.01 || fabs(size - 12.0) < 0.01 || fabs(size - 13.0) < 0.01;
	return systemFace && stockSize;
}

- (void)_upgradeLegacyFontSizesIfNeeded {
	if ([defaults integerForKey:NVFontSizeEpochKey] >= 1)
		return;
	/* Old list sizes were the small system font (11) and a hardcoded "regular" of 12. */
	float size = [defaults floatForKey:TableFontSizeKey];
	if (fabsf(size - (float)[NSFont smallSystemFontSize]) < 0.01f || fabsf(size - 12.0f) < 0.01f)
		[defaults setFloat:[NSFont systemFontSize] forKey:TableFontSizeKey];
}

+ (GlobalPrefs *)defaultPrefs {
	static GlobalPrefs *prefs = nil;
	if (!prefs)
		prefs = [[GlobalPrefs alloc] init];
	return prefs;
}

- (void)dealloc {
	
	[tableColumns release];
	[super dealloc];
}

- (void)registerWithTarget:(id)sender forChangesInSettings:(SEL)firstSEL, ... {
	NSAssert(firstSEL != NULL, @"need at least one selector");

	if ([sender respondsToSelector:(@selector(settingChangedForSelectorString:))]) {
	
		va_list argList;
		va_start(argList, firstSEL);
		SEL aSEL = firstSEL;
		do {
			NSString *selectorKey = NSStringFromSelector(aSEL);
			
			NSMutableArray *senders = [selectorObservers objectForKey:selectorKey];
			if (!senders) {
				senders = [[[NSMutableArray alloc] initWithCapacity:1] autorelease];
				[selectorObservers setObject:senders forKey:selectorKey];
			}
			[senders addObject:sender];
//            [senders release];
		} while (( aSEL = va_arg( argList, SEL) ) != nil);
		va_end(argList);
		
	} else {
		NVLogError(@"%@: target %@ does not respond to callback selector!", NSStringFromSelector(_cmd), [sender description]);
	}
}

- (void)registerForSettingChange:(SEL)selector withTarget:(id)sender {
	[self registerWithTarget:sender forChangesInSettings:selector, nil];
}

- (void)unregisterForNotificationsFromSelector:(SEL)selector sender:(id)sender {
	NSString *selectorKey = NSStringFromSelector(selector);
	
	NSMutableArray *senders = [selectorObservers objectForKey:selectorKey];
	if (senders) {
		[senders removeObjectIdenticalTo:sender];
		
		if (![senders count])
			[selectorObservers removeObjectForKey:selectorKey];
	} else {
		NVLogWarning(@"Selector %@ has no observers?", NSStringFromSelector(selector));
	}
}

- (void)notifyCallbacksForSelector:(SEL)selector excludingSender:(id)sender {
	NSArray *observers = nil;
	id observer = nil;
	
	NSString *selectorKey = NSStringFromSelector(selector);
	
	if ((observers = [selectorObservers objectForKey:selectorKey])) {
		unsigned int i;
		
		for (i=0; i<[observers count]; i++) {
			
			if ((observer = [observers objectAtIndex:i]) != sender && observer)
				[observer performSelector:@selector(settingChangedForSelectorString:) withObject:selectorKey];
		}
	}
}

- (void)setNotationPrefs:(NotationPrefs*)newNotationPrefs sender:(id)sender {
	[notationPrefs autorelease];
	notationPrefs = [newNotationPrefs retain];
	
	[self resolveNoteBodyFontFromNotationPrefsFromSender:sender];
	
	SEND_CALLBACKS();
}

- (NotationPrefs*)notationPrefs {
	return notationPrefs;
}

- (BOOL)autoCompleteSearches {
	return autoCompleteSearches;
}

- (void)setAutoCompleteSearches:(BOOL)value sender:(id)sender {
	autoCompleteSearches = value;
	[defaults setBool:value forKey:AutoCompleteSearchesKey];
	
	SEND_CALLBACKS();
}

- (void)setTabIndenting:(BOOL)value sender:(id)sender {
    [defaults setBool:value forKey:TabKeyIndentsKey];
    
    SEND_CALLBACKS();
}
- (BOOL)tabKeyIndents {
    return [defaults boolForKey:TabKeyIndentsKey];
}

//- (void)setUseTextReplacement:(BOOL)value sender:(id)sender {
//    [defaults setBool:value forKey:TextReplacementInNoteBodyKey];
//    
//    SEND_CALLBACKS();
//}
//
//- (BOOL)useTextReplacement {
//    return [defaults boolForKey:TextReplacementInNoteBodyKey];
//}

- (void)setCheckSpellingAsYouType:(BOOL)value sender:(id)sender {
    [defaults setBool:value forKey:CheckSpellingInNoteBodyKey];
    
//    SEND_CALLBACKS();
}

- (BOOL)checkSpellingAsYouType {
    return [defaults boolForKey:CheckSpellingInNoteBodyKey];
}

- (void)setConfirmNoteDeletion:(BOOL)value sender:(id)sender {
    [defaults setBool:value forKey:ConfirmNoteDeletionKey];
    
    SEND_CALLBACKS();
}
- (BOOL)confirmNoteDeletion {
    return [defaults boolForKey:ConfirmNoteDeletionKey];
}

- (void)setPreserveFileIdentityWhenSaving:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:PreserveFileIdentityWhenSavingKey];
	SEND_CALLBACKS();
}

- (BOOL)preserveFileIdentityWhenSaving {
	return [defaults boolForKey:PreserveFileIdentityWhenSavingKey];
}

- (void)setTrackBacklinks:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:TrackBacklinksKey];
	SEND_CALLBACKS();
}

- (BOOL)trackBacklinks {
	return [defaults boolForKey:TrackBacklinksKey];
}

- (void)setLogsErrorsAndWarnings:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:LogErrorsAndWarningsKey];
	NVLogSetEnabled(value, [defaults boolForKey:LogAllDiagnosticMessagesKey]);

	SEND_CALLBACKS();
}

- (BOOL)logsErrorsAndWarnings {
	return [defaults boolForKey:LogErrorsAndWarningsKey];
}

//every diagnostic message includes the errors and warnings, so turning this on
//also records that setting; turning it off again leaves errors and warnings on
- (void)setLogsAllDiagnosticMessages:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:LogAllDiagnosticMessagesKey];
	if (value)
		[defaults setBool:YES forKey:LogErrorsAndWarningsKey];
	NVLogSetEnabled([defaults boolForKey:LogErrorsAndWarningsKey], value);

	SEND_CALLBACKS();
}

- (BOOL)logsAllDiagnosticMessages {
	return [defaults boolForKey:LogAllDiagnosticMessagesKey];
}

- (void)setQuitWhenClosingWindow:(BOOL)value sender:(id)sender {
    [defaults setBool:value forKey:QuitWhenClosingMainWindowKey];
    
    SEND_CALLBACKS();
}
- (BOOL)quitWhenClosingWindow {
    return [defaults boolForKey:QuitWhenClosingMainWindowKey];
}

- (void)setAppActivationKeyCombo:(PTKeyCombo*)aCombo sender:(id)sender {
	if (aCombo) {
		[appActivationKeyCombo release];
		appActivationKeyCombo = [aCombo retain];
		
		[[self appActivationHotKey] setKeyCombo:appActivationKeyCombo];
	
		[defaults setInteger:[aCombo keyCode] forKey:AppActivationKeyCodeKey];
		[defaults setInteger:[aCombo modifiers] forKey:AppActivationModifiersKey];
		
		SEND_CALLBACKS();
	}
}

- (PTHotKey*)appActivationHotKey {
	if (!appActivationHotKey) {
		appActivationHotKey = [[PTHotKey alloc] init];
		[appActivationHotKey setName:HotKeyAppToFrontName];
		[appActivationHotKey setKeyCombo:[self appActivationKeyCombo]];
	}
	
	return appActivationHotKey;
}

- (PTKeyCombo*)appActivationKeyCombo {
	if (!appActivationKeyCombo) {
		appActivationKeyCombo = [[PTKeyCombo alloc] initWithKeyCode:[[defaults objectForKey:AppActivationKeyCodeKey] intValue]
														  modifiers:[[defaults objectForKey:AppActivationModifiersKey] intValue]];
	}
	return appActivationKeyCombo;
}

- (BOOL)registerAppActivationKeystrokeWithTarget:(id)target selector:(SEL)selector {
	PTHotKey *hotKey = [self appActivationHotKey];
	
	[hotKey setTarget:target];
	[hotKey setAction:selector];
	
	[[PTHotKeyCenter sharedCenter] unregisterHotKeyForName:HotKeyAppToFrontName];
	
	return [[PTHotKeyCenter sharedCenter] registerHotKey:hotKey];
}

- (void)setPastePreservesStyle:(BOOL)value sender:(id)sender {
    [defaults setBool:value forKey:PastePreservesStyleKey];
    
	SEND_CALLBACKS();
}

- (BOOL)pastePreservesStyle {
    
    return [defaults boolForKey:PastePreservesStyleKey];
}

- (void)setAutoFormatsDoneTag:(BOOL)value sender:(id)sender {
    [defaults setBool:value forKey:AutoFormatsDoneTagKey];
	
	SEND_CALLBACKS();
}
- (BOOL)autoFormatsDoneTag {
	return [defaults boolForKey:AutoFormatsDoneTagKey];
}
- (BOOL)autoFormatsListBullets {
	return [defaults boolForKey:AutoFormatsListBulletsKey];
}
- (void)setAutoFormatsListBullets:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:AutoFormatsListBulletsKey];
	
	SEND_CALLBACKS();
}

- (BOOL)autoIndentsNewLines {
	return [defaults boolForKey:AutoIndentsNewLinesKey];
}
- (void)setAutoIndentsNewLines:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:AutoIndentsNewLinesKey];
	
	SEND_CALLBACKS();
}

- (void)setLinksAutoSuggested:(BOOL)value sender:(id)sender {
    [defaults setBool:value forKey:AutoSuggestLinksKey];
	
	SEND_CALLBACKS();
}
- (BOOL)linksAutoSuggested {
    return [defaults boolForKey:AutoSuggestLinksKey];
}

- (void)setMakeURLsClickable:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:MakeURLsClickableKey];
	
	SEND_CALLBACKS();
}
- (BOOL)URLsAreClickable {
	return [defaults boolForKey:MakeURLsClickableKey];
}

- (void)setListTitleFromHeading:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:ListTitleFromHeadingKey];

	SEND_CALLBACKS();
}
- (BOOL)listTitleFromHeading {
	return [defaults boolForKey:ListTitleFromHeadingKey];
}

- (void)setRTL:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:RTLKey];
	
	SEND_CALLBACKS();
}
- (BOOL)rtl {
	return [defaults boolForKey:RTLKey];
}

- (BOOL)showWordCount{
	return [defaults boolForKey:ShowWordCount];
}

- (void)setShowWordCount:(BOOL)value{
	[defaults setBool:value forKey:ShowWordCount];
}

- (void)setUseMarkdownImport:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:UseMarkdownImportKey];
	
	SEND_CALLBACKS();
}
- (BOOL)useMarkdownImport {
	return [defaults boolForKey:UseMarkdownImportKey];
}
- (void)setUseReadability:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:UseReadabilityKey];
	
	SEND_CALLBACKS();
}
- (BOOL)useReadability {
	return [defaults boolForKey:UseReadabilityKey];
}

- (void)setShowGrid:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:ShowGridKey];
	
	SEND_CALLBACKS();
}
- (BOOL)showGrid {
	return [defaults boolForKey:ShowGridKey];
}
- (void)setAlternatingRows:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:AlternatingRowsKey];
	
	SEND_CALLBACKS();
}
- (BOOL)alternatingRows {
	return [defaults boolForKey:AlternatingRowsKey];
}

- (void)setUseAutoPairing:(BOOL)value{
    [defaults setBool:value forKey:UseAutoPairing];
}

- (BOOL)useAutoPairing{
	return [defaults boolForKey:UseAutoPairing];
}

static NSString *NVAllowedMarker(NSString *stored, NSString *allowed, NSString *fallback) {
	if ([stored length] == 1 && [allowed rangeOfString:stored].location != NSNotFound)
		return stored;
	return fallback;
}

- (void)setMarkdownBoldMarker:(NSString *)marker {
	NSString *chosen = NVAllowedMarker(marker, @"*_", nil);
	if (chosen)
		[defaults setObject:chosen forKey:MarkdownBoldMarkerKey];
}

- (NSString *)markdownBoldMarker {
	NSString *chosen = NVAllowedMarker([defaults stringForKey:MarkdownBoldMarkerKey], @"*_", @"*");
	return [chosen stringByAppendingString:chosen];
}

- (void)setMarkdownItalicMarker:(NSString *)marker {
	NSString *chosen = NVAllowedMarker(marker, @"*_", nil);
	if (chosen)
		[defaults setObject:chosen forKey:MarkdownItalicMarkerKey];
}

- (NSString *)markdownItalicMarker {
	return NVAllowedMarker([defaults stringForKey:MarkdownItalicMarkerKey], @"*_", @"*");
}

- (void)setMarkdownListMarker:(NSString *)marker {
	NSString *chosen = NVAllowedMarker(marker, @"-*+", nil);
	if (chosen)
		[defaults setObject:chosen forKey:MarkdownListMarkerKey];
}

- (NSString *)markdownListMarker {
	return NVAllowedMarker([defaults stringForKey:MarkdownListMarkerKey], @"-*+", @"*");
}

- (void)setShouldHighlightSearchTerms:(BOOL)shouldHighlight sender:(id)sender {
	[defaults setBool:shouldHighlight forKey:HighlightSearchTermsKey];
	
	SEND_CALLBACKS();
}
- (BOOL)highlightSearchTerms {
	return [defaults boolForKey:HighlightSearchTermsKey];
}

- (void)setSearchTermHighlightColor:(NSColor*)color sender:(id)sender {
	if (color) {
		
		[searchTermHighlightAttributes release];
		searchTermHighlightAttributes = nil;
		
		[defaults setObject:[NSArchiver archivedDataWithRootObject:color] forKey:SearchTermHighlightColorKey];
		
		SEND_CALLBACKS();
	}
}

static BOOL NVColorComponents(NSColor *color, CGFloat *red, CGFloat *green, CGFloat *blue, CGFloat *alpha) {
	NSColor *rgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
	if (!rgb)
		rgb = [color colorUsingColorSpace:[NSColorSpace genericRGBColorSpace]];
	if (!rgb)
		return NO;
	[rgb getRed:red green:green blue:blue alpha:alpha];
	return YES;
}

- (NSColor *)nv_searchHighlightBackdrop {
	NSColor *background = [[[NVThemeManager sharedManager] currentEditorTheme] editorBackgroundColor];
	if (!background)
		background = [(AppController *)[NSApp delegate] backgrndColor];
	return background;
}

- (NSColor*)searchTermHighlightColorRaw:(BOOL)isRaw {
	
	NSData *theData = [defaults dataForKey:SearchTermHighlightColorKey];
	if (theData) {
		NSColor *color = (NSColor *)[NSUnarchiver unarchiveObjectWithData:theData];
		if (isRaw) return color;
		if (color) {
			CGFloat highlightRed, highlightGreen, highlightBlue, highlightAlpha;
			if (!NVColorComponents(color, &highlightRed, &highlightGreen, &highlightBlue, &highlightAlpha))
				return color;
			CGFloat backgroundRed = highlightRed, backgroundGreen = highlightGreen, backgroundBlue = highlightBlue;
			CGFloat unusedAlpha = 1;
			NSColor *backdrop = [self nv_searchHighlightBackdrop];
			if (backdrop)
				NVColorComponents(backdrop, &backgroundRed, &backgroundGreen, &backgroundBlue, &unusedAlpha);
			CGFloat paintedRed, paintedGreen, paintedBlue;
			NVSearchHighlightPaint(highlightRed, highlightGreen, highlightBlue, highlightAlpha,
								   backgroundRed, backgroundGreen, backgroundBlue,
								   &paintedRed, &paintedGreen, &paintedBlue, NULL);
			return [NSColor colorWithSRGBRed:paintedRed green:paintedGreen blue:paintedBlue alpha:1.0];
		}
	}

	return nil;
}

- (NSDictionary*)searchTermHighlightAttributes {
	NSColor *highlightColor = [self searchTermHighlightColorRaw:NO];
	[searchTermHighlightAttributes release];
	searchTermHighlightAttributes = nil;
	if (highlightColor) {
		NSColor *rgb = [highlightColor colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
		CGFloat red = 0, green = 0, blue = 0, alpha = 0;
		NSColor *ink = [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:1];
		if (rgb) {
			[rgb getRed:&red green:&green blue:&blue alpha:&alpha];
			if (NVSearchHighlightLuminance(red, green, blue) <= 0.55)
				ink = [NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1];
		}
		searchTermHighlightAttributes = [[NSDictionary dictionaryWithObjectsAndKeys:
										  highlightColor, NSBackgroundColorAttributeName,
										  ink, NSForegroundColorAttributeName, nil] retain];
	}
	return searchTermHighlightAttributes;
}

- (void)setUseFinderTags:(id)sender {
	if (!IsMavericksOrLater) {
		[defaults setBool:NO forKey:UseFinderTagsKey];
		return;
	}
	[defaults setBool:YES forKey:UseFinderTagsKey];
	SEND_CALLBACKS();
}

- (BOOL)useFinderTags
{
    if (!IsMavericksOrLater) {
        return NO;
    }
	return [defaults boolForKey:UseFinderTagsKey];
}

- (void)setEnterInListRenamesNote:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:EnterInListRenamesNoteKey];
}

- (BOOL)enterInListRenamesNote {
	return [defaults boolForKey:EnterInListRenamesNoteKey];
}

- (void)setSoftTabs:(BOOL)value sender:(id)sender {
	[defaults setBool:value forKey:UseSoftTabsKey];
	
	SEND_CALLBACKS();
}

- (BOOL)softTabs {
	return [defaults boolForKey:UseSoftTabsKey];
}

- (NSInteger)numberOfSpacesInTab {
	return [defaults integerForKey:NumberOfSpacesInTabKey];
}

BOOL ColorsEqualWith8BitChannels(NSColor *c1, NSColor *c2) {
	//sometimes floating point numbers really don't like to be compared to each other

	CGFloat pRed, pGreen, pBlue, gRed, gGreen, gBlue, pAlpha, gAlpha;
	[[c1 colorUsingColorSpaceName:NSCalibratedRGBColorSpace] getRed:&pRed green:&pGreen blue:&pBlue alpha:&pAlpha];
	[[c2 colorUsingColorSpaceName:NSCalibratedRGBColorSpace] getRed:&gRed green:&gGreen blue:&gBlue alpha:&gAlpha];
	
#define SCR(__ch) ((int)roundf(((__ch) * 255.0)))
	
	return (SCR(pRed) == SCR(gRed) && SCR(pBlue) == SCR(gBlue) && SCR(pGreen) == SCR(gGreen) && SCR(pAlpha) == SCR(gAlpha));
}

- (void)resolveNoteBodyFontFromNotationPrefsFromSender:(id)sender {
	
	NSFont *prefsFont = [notationPrefs baseBodyFont];
	if ([defaults integerForKey:NVFontSizeEpochKey] < 2) {
		[self noteBodyFont];
		NSFont *current = [self noteBodyFont];
		BOOL legacyDatabaseFont = [GlobalPrefs fontIsLegacyBodyDefault:prefsFont];
		if (legacyDatabaseFont) {
			NSFont *replacement = upgradedLegacyBodyFont ? [GlobalPrefs defaultNoteBodyFont] : current;
			[notationPrefs setBaseBodyFont:replacement];
			prefsFont = replacement;
		}
		if (upgradedLegacyBodyFont)
			[self setNoteBodyFont:[GlobalPrefs defaultNoteBodyFont] sender:sender];
		upgradedLegacyBodyFont = NO;
		[defaults setInteger:2 forKey:NVFontSizeEpochKey];
	}
	if (prefsFont) {
		NSFont *noteFont = [self noteBodyFont];
		
		if (![[prefsFont fontName] isEqualToString:[noteFont fontName]] || 
			[prefsFont pointSize] != [noteFont pointSize]) {
			
			NVLogWarning(@"archived notationPrefs base font does not match current global default font!");
			[self _setNoteBodyFont:prefsFont];
			
			SEND_CALLBACKS();
		}
	}
}

- (void)_setNoteBodyFont:(NSFont*)aFont {
	NSFont *oldFont = noteBodyFont;
	noteBodyFont = [aFont retain];
	
	[noteBodyParagraphStyle release];
	noteBodyParagraphStyle = nil;
	
	[noteBodyAttributes release];
	noteBodyAttributes = nil; //cause method to re-update
	
	[defaults setObject:[NSArchiver archivedDataWithRootObject:noteBodyFont] forKey:NoteBodyFontKey]; 
	
	//restyle any PTF data on the clipboard to the new font
	NSData *ptfData = [[NSPasteboard generalPasteboard] dataForType:NVPTFPboardType];
	NSMutableAttributedString *newString = [[[NSMutableAttributedString alloc] initWithRTF:ptfData documentAttributes:nil] autorelease];
	
	[newString restyleTextToFont:noteBodyFont usingBaseFont:oldFont];
	
	if ((ptfData = [newString RTFFromRange:NSMakeRange(0, [newString length]) documentAttributes:nil])) {
		[[NSPasteboard generalPasteboard] setData:ptfData forType:NVPTFPboardType];
	}
	[oldFont release];
}

- (void)setNoteBodyFont:(NSFont*)aFont sender:(id)sender {
	
	if (aFont) {
		[self _setNoteBodyFont:aFont];
		
		SEND_CALLBACKS();
	}
}

- (void)invalidateNoteBodyParagraphStyle {
	[noteBodyParagraphStyle release];
	noteBodyParagraphStyle = nil;
	[noteBodyAttributes release];
	noteBodyAttributes = nil;
}

- (CGFloat)noteBodyLineHeight {
	if (![defaults objectForKey:NoteBodyLineHeightKey])
		return NVNoteLineHeightFollowTheme;
	return [defaults floatForKey:NoteBodyLineHeightKey];
}

- (void)setNoteBodyLineHeight:(CGFloat)lineHeight sender:(id)sender {
	CGFloat stored = NVNoteLineHeightIsFollowTheme(lineHeight) ? NVNoteLineHeightFollowTheme : NVClampNoteLineHeight(lineHeight);
	if (fabs([self noteBodyLineHeight] - stored) < 0.0001)
		return;
	[defaults setFloat:stored forKey:NoteBodyLineHeightKey];
	[self invalidateNoteBodyParagraphStyle];
	SEND_CALLBACKS();
}

- (CGFloat)effectiveNoteBodyLineHeight {
	CGFloat themeHeight = 0;
	NVEditorTheme *theme = [[NVThemeManager sharedManager] currentEditorTheme];
	if (theme)
		themeHeight = [theme editorLineHeight];
	return NVResolvedNoteLineHeight([self noteBodyLineHeight], themeHeight);
}

- (NSFont*)noteBodyFont {
	BOOL triedOnce = NO;
	
	if (!noteBodyFont) {
		retry:
		@try {
			noteBodyFont = [[NSUnarchiver unarchiveObjectWithData:[defaults objectForKey:NoteBodyFontKey]] retain];
		} @catch (NSException *e) {
			NVLogError(@"Error trying to unarchive default note body font (%@, %@)", [e name], [e reason]);
		}
		
		if ((!noteBodyFont || ![noteBodyFont isKindOfClass:[NSFont class]]) && !triedOnce) {
			triedOnce = YES;
			[defaults removeObjectForKey:NoteBodyFontKey];
			goto retry;
		}
		if ([defaults integerForKey:NVFontSizeEpochKey] < 2 && [GlobalPrefs fontIsLegacyBodyDefault:noteBodyFont]) {
			[noteBodyFont release];
			noteBodyFont = [[GlobalPrefs defaultNoteBodyFont] retain];
			[defaults setObject:[NSArchiver archivedDataWithRootObject:noteBodyFont] forKey:NoteBodyFontKey];
			upgradedLegacyBodyFont = YES;
		}
	}
	
    return noteBodyFont;
}

- (NSDictionary*)noteBodyAttributes {
	NSFont *bodyFont = [self noteBodyFont];
	if (!noteBodyAttributes && bodyFont) {
		NSMutableDictionary *attrs = [[NSMutableDictionary dictionaryWithObjectsAndKeys:bodyFont, NSFontAttributeName, nil] retain];
		/* Not storing the foreground color in each note keeps the database
		   smaller; black is assumed when drawing text unless overridden. */
		NSColor *fgColor = [(AppController *)[NSApp delegate] foregrndColor];
		NSColor *resolved = NVColorResolvedInAppearance(fgColor, [NSApp effectiveAppearance]);
		if (!ColorsEqualWith8BitChannels([NSColor blackColor], resolved ?: fgColor))
			[attrs setObject:(resolved ?: fgColor) forKey:NSForegroundColorAttributeName];
		/* Paragraph style carries tab stops for mono and line height for all fonts. */
		NSParagraphStyle *pStyle = [self noteBodyParagraphStyle];
		if (pStyle)
			[attrs setObject:pStyle forKey:NSParagraphStyleAttributeName];
		noteBodyAttributes = attrs;
	}
	return noteBodyAttributes;
}

- (BOOL)_bodyFontIsMonospace {
	NSString *name = [noteBodyFont fontName];
	return (([noteBodyFont isFixedPitch] || [name caseInsensitiveCompare:@"Osaka-Mono"] == NSOrderedSame) && 
			[name caseInsensitiveCompare:@"MS-PGothic"] != NSOrderedSame);
}

- (NSParagraphStyle*)noteBodyParagraphStyle {
	NSFont *bodyFont = [self noteBodyFont];

	if (!noteBodyParagraphStyle && bodyFont) {
		NSInteger numberOfSpaces = [self numberOfSpacesInTab];
		NSMutableString *sizeString = [[NSMutableString alloc] initWithCapacity:numberOfSpaces];
		while (numberOfSpaces--) {
			[sizeString appendString:@" "];
		}

		float sizeOfTab = [sizeString sizeWithAttributes:@{NSFontAttributeName:bodyFont}].width;
		[sizeString release];
		
		noteBodyParagraphStyle = [[NSParagraphStyle defaultParagraphStyle] mutableCopy];


        for (NSTextTab *textTabToBeRemoved in [noteBodyParagraphStyle tabStops]) {
            [noteBodyParagraphStyle removeTabStop:textTabToBeRemoved];
        }
		//[paragraphStyle setHeadIndent:sizeOfTab]; //for soft-indents, this would probably have to be applied contextually, and heaven help us for soft tabs

		[noteBodyParagraphStyle setDefaultTabInterval:sizeOfTab];
		[noteBodyParagraphStyle setLineHeightMultiple:[self effectiveNoteBodyLineHeight]];
	}
	
	return noteBodyParagraphStyle;
}

- (void)setForegroundTextColor:(NSColor*)aColor sender:(id)sender {
	if (aColor) {
		[noteBodyAttributes release];
		noteBodyAttributes = nil;
		
		[defaults setObject:[NSArchiver archivedDataWithRootObject:aColor] forKey:ForegroundTextColorKey];
		
		SEND_CALLBACKS();
	}	
}

- (NSColor*)foregroundTextColor {
	NSData *theData = [defaults dataForKey:ForegroundTextColorKey];
	if (theData) return (NSColor *)[NSUnarchiver unarchiveObjectWithData:theData];
	return nil;
}

- (void)setBackgroundTextColor:(NSColor*)aColor sender:(id)sender {
	
	if (aColor) {
		//highlight color is based on blended-alpha version of background color
		//(because nslayoutmanager temporary attributes don't seem to like alpha components)
		//so it's necessary to invalidate the effective cache of that computed highlight color
		[searchTermHighlightAttributes release];
		searchTermHighlightAttributes = nil;

		[defaults setObject:[NSArchiver archivedDataWithRootObject:aColor] forKey:BackgroundTextColorKey];
	
		SEND_CALLBACKS();
	}
}

- (NSColor*)backgroundTextColor {
	//don't need to cache the unarchived color, as it's not used in a random-access pattern
	
	NSData *theData = [defaults dataForKey:BackgroundTextColorKey];
	if (theData) return (NSColor *)[NSUnarchiver unarchiveObjectWithData:theData];

	return nil;	
}

- (BOOL)tableColumnsShowPreview {
	return [defaults boolForKey:TableColumnsHaveBodyPreviewKey];
}

- (void)setTableColumnsShowPreview:(BOOL)showPreview sender:(id)sender {
	[defaults setBool:showPreview forKey:TableColumnsHaveBodyPreviewKey];
	
	SEND_CALLBACKS();
}

- (void)_storeTableFont:(NSFont *)aFont {
	[noteListFont release];
	noteListFont = [aFont retain];
	[defaults setObject:[NSArchiver archivedDataWithRootObject:noteListFont] forKey:NoteListFontKey];
	[defaults setFloat:[noteListFont pointSize] forKey:TableFontSizeKey];
}

- (NSFont *)tableFont {
	if (noteListFont)
		return noteListFont;
	NSData *stored = [defaults dataForKey:NoteListFontKey];
	if (stored) {
		@try {
			noteListFont = [[NSUnarchiver unarchiveObjectWithData:stored] retain];
		} @catch (NSException *exception) {
			NVLogError(@"Error trying to unarchive note list font (%@, %@)", [exception name], [exception reason]);
		}
	}
	BOOL replaceAvenirDefault = [GlobalPrefs fontIsUnreleasedAvenirListDefault:noteListFont];
	if (![noteListFont isKindOfClass:[NSFont class]] || replaceAvenirDefault) {
		CGFloat keptSize = replaceAvenirDefault ? [noteListFont pointSize] : 0.0;
		[noteListFont release];
		noteListFont = nil;
		CGFloat size = keptSize > 0.0 ? keptSize : [defaults floatForKey:TableFontSizeKey];
		BOOL stockSize = size < 1.0 || fabs(size - [NSFont systemFontSize]) < 0.01 || fabs(size - [NSFont smallSystemFontSize]) < 0.01 || fabs(size - 12.0) < 0.01 || fabs(size - 13.0) < 0.01 || fabs(size - 14.0) < 0.01;
		if (stockSize) {
			noteListFont = [[GlobalPrefs defaultNoteListFont] retain];
		} else {
			NSFont *family = [GlobalPrefs defaultNoteListFont];
			noteListFont = [[[NSFontManager sharedFontManager] convertFont:family toSize:size] retain];
			if (!noteListFont)
				noteListFont = [[NSFont systemFontOfSize:size] retain];
		}
		[defaults setObject:[NSArchiver archivedDataWithRootObject:noteListFont] forKey:NoteListFontKey];
	}
	return noteListFont;
}

- (float)tableFontSize {
	return [[self tableFont] pointSize];
}

- (void)setTableFont:(NSFont *)aFont sender:(id)sender {
	if (!aFont)
		return;
	[self _storeTableFont:aFont];
	SEND_CALLBACKS();
}

- (void)setTableFontSize:(float)fontSize sender:(id)sender {
	NSFont *resized = [[NSFontManager sharedFontManager] convertFont:[self tableFont] toSize:fontSize];
	if (!resized)
		resized = [NSFont systemFontOfSize:fontSize];
	[self _storeTableFont:resized];
	SEND_CALLBACKS();
}

- (void)removeTableColumn:(NSString*)columnKey sender:(id)sender {
	[tableColumns removeObject:columnKey];
	tableColsBitmap = 0U;
	
	[defaults setObject:tableColumns forKey:NoteAttributesVisibleKey];
	
	SEND_CALLBACKS();
}
- (void)addTableColumn:(NSString*)columnKey sender:(id)sender {
	if (![tableColumns containsObject:columnKey]) {
		[tableColumns addObject:columnKey];
		tableColsBitmap = 0U;
		
		[defaults setObject:tableColumns forKey:NoteAttributesVisibleKey];
		
		SEND_CALLBACKS();
	}
}

- (NSArray*)visibleTableColumns {
	if (!tableColumns) {
		tableColumns = [[NSMutableArray arrayWithArray:[defaults arrayForKey:NoteAttributesVisibleKey]] retain];
		tableColsBitmap = 0U;
	}
	
	if (![tableColumns count])
		[self addTableColumn:NoteTitleColumnString sender:self];
		
	return tableColumns;
}


- (unsigned int)tableColumnsBitmap {
	if (tableColsBitmap == 0U) {
		if ([tableColumns containsObject:NoteTitleColumnString])
			tableColsBitmap = (tableColsBitmap | (1 << NoteTitleColumn));
		if ([tableColumns containsObject:NoteLabelsColumnString])
			tableColsBitmap = (tableColsBitmap | (1 << NoteLabelsColumn));
		if ([tableColumns containsObject:NoteDateModifiedColumnString])
			tableColsBitmap = (tableColsBitmap | (1 << NoteDateModifiedColumn));
		if ([tableColumns containsObject:NoteDateCreatedColumnString])
			tableColsBitmap = (tableColsBitmap | (1 << NoteDateCreatedColumn));		
	}
	return tableColsBitmap;
}

- (void)setSortedTableColumnKey:(NSString*)sortedKey reversed:(BOOL)reversed sender:(id)sender {
	[defaults setBool:reversed forKey:TableIsReverseSortedKey];
    [defaults setObject:sortedKey forKey:TableSortColumnKey];
    
    SEND_CALLBACKS();
}

- (NSString*)sortedTableColumnKey {
    return [defaults objectForKey:TableSortColumnKey];
}

- (BOOL)tableIsReverseSorted {
    return [defaults boolForKey:TableIsReverseSortedKey];
}

- (void)setHorizontalLayout:(BOOL)value sender:(id)sender {
	if ([self horizontalLayout] != value) {
		[defaults setBool:value forKey:HorizontalLayoutKey];
		
		SEND_CALLBACKS();
	}
}
- (BOOL)horizontalLayout {
	return [defaults boolForKey:HorizontalLayoutKey];
}

- (NSString*)lastSelectedPreferencesPane {
	return [defaults stringForKey:LastSelectedPreferencesPaneKey];
}
- (void)setLastSelectedPreferencesPane:(NSString*)pane sender:(id)sender {
	[defaults setObject:pane forKey:LastSelectedPreferencesPaneKey];
	
	SEND_CALLBACKS();
}

- (void)setLastSearchString:(NSString*)string selectedNote:(id<SynchronizedNote>)aNote scrollOffsetForTableView:(NotesTableView*)tv sender:(id)sender {
	
	NSMutableString *stringMinusBreak = [[string mutableCopy] autorelease];
	[stringMinusBreak replaceOccurrencesOfString:@"\n" withString:@" " options:NSLiteralSearch range:NSMakeRange(0, [stringMinusBreak length])];
	
	[defaults setObject:stringMinusBreak forKey:LastSearchStringKey];
	
	CFUUIDBytes *bytes = [aNote uniqueNoteIDBytes];
	NSString *uuidString = nil;
	if (bytes) uuidString = [NSString uuidStringWithBytes:*bytes];

	[defaults setObject:uuidString forKey:LastSelectedNoteUUIDBytesKey];
	
	double offset = [tv distanceFromRow:[(FastListDataSource*)[tv dataSource] indexOfObjectIdenticalTo:aNote] forVisibleArea:[tv visibleRect]];
	[defaults setDouble:offset forKey:LastScrollOffsetKey];
	
	SEND_CALLBACKS();
}

- (NSString*)lastSearchString {
	return [defaults objectForKey:LastSearchStringKey];
}

- (CFUUIDBytes)UUIDBytesOfLastSelectedNote {
	CFUUIDBytes bytes = {0};
	
	NSString *uuidString = [defaults objectForKey:LastSelectedNoteUUIDBytesKey];
	if (uuidString) bytes = [uuidString uuidBytes];

	return bytes;
}

- (double)scrollOffsetOfLastSelectedNote {
	return [defaults doubleForKey:LastScrollOffsetKey];
}

- (void)setTopCharIndexOfLastSelectedNote:(NSUInteger)charIndex {
	//the first character on the top line of the note body at quit, so the view comes back exactly
	if (charIndex == NSNotFound)
		[defaults removeObjectForKey:LastNoteTopCharIndexKey];
	else
		[defaults setObject:[NSNumber numberWithUnsignedLongLong:charIndex] forKey:LastNoteTopCharIndexKey];
}

- (NSUInteger)topCharIndexOfLastSelectedNote {
	NSNumber *number = [defaults objectForKey:LastNoteTopCharIndexKey];
	return [number isKindOfClass:[NSNumber class]] ? (NSUInteger)[number unsignedLongLongValue] : NSNotFound;
}

- (void)saveCurrentBookmarksFromSender:(id)sender {
	//run this during quit and when saved searches change?
	NSArray *bookmarks = [bookmarksController dictionaryReps];
	if (bookmarks) {
		[defaults setObject:bookmarks forKey:BookmarksKey];
		[defaults setBool:[bookmarksController isVisible] forKey:@"BookmarksVisible"];
	}
		
	SEND_CALLBACKS();
}

- (BookmarksController*)bookmarksController {
	if (!bookmarksController) {
		bookmarksController = [[BookmarksController alloc] initWithBookmarks:[defaults arrayForKey:BookmarksKey]];
	}
	return bookmarksController;
}

- (void)setAliasDataForDefaultDirectory:(NSData*)alias sender:(id)sender {
    [defaults setObject:alias forKey:DirectoryAliasKey];
	
    SEND_CALLBACKS();
}

- (NSData*)aliasDataForDefaultDirectory {
    return [defaults dataForKey:DirectoryAliasKey];
}

- (NSString*)displayNameForDefaultDirectoryWithFSRef:(FSRef*)fsRef {

    if (!fsRef)
	return nil;
    
    if (IsZeros(fsRef, sizeof(FSRef))) {
	if (![[self aliasDataForDefaultDirectory] fsRefAsAlias:fsRef])
	    return nil;
    }
    CFStringRef displayName = NULL;
    if (LSCopyDisplayNameForRef(fsRef, &displayName) == noErr) {
	return [(NSString*)displayName autorelease];
    }
    return nil;
}

- (NSString*)humanViewablePathForDefaultDirectory {
    //resolve alias to fsref
    FSRef targetRef;
    if ([[self aliasDataForDefaultDirectory] fsRefAsAlias:&targetRef]) {	    
	//follow the parent fsrefs up the tree, calling LSCopyDisplayNameForRef, hoping that the root is a drive name
	
	NSMutableArray *directoryNames = [NSMutableArray arrayWithCapacity:4];
	FSRef parentRef, *currentRef = &targetRef;
	
	OSStatus err = noErr;
	
	do {
	    
	    if ((err = FSGetCatalogInfo(currentRef, kFSCatInfoNone, NULL, NULL, NULL, &parentRef)) == noErr) {
		
		CFStringRef displayName = NULL;
		if ((err = LSCopyDisplayNameForRef(currentRef, &displayName)) == noErr) {
		    
		    if (displayName) {
			[directoryNames insertObject:(id)displayName atIndex:0];
			CFRelease(displayName);
		    }
		}
		
		currentRef = &parentRef;
	    }
	} while (err == noErr);
	
	//build new string delimited by triangles like pages in its recent items menu
	return [directoryNames componentsJoinedByString:@" : "];
	
    }
    
    return nil;
}

- (void)setBlorImportAttempted:(BOOL)value {
	[defaults setBool:value forKey:TriedToImportBlorKey];
}

- (BOOL)triedToImportBlor {
	return [defaults boolForKey:TriedToImportBlorKey];
}
- (void)synchronize {
    [defaults synchronize];
}



//elasticthreads' work

- (void)setManagesTextWidthInWindow:(BOOL)manageIt sender:(id)sender{
    [defaults setBool:manageIt forKey:KeepsMaxTextWidth];
	SEND_CALLBACKS();
}

- (BOOL)managesTextWidthInWindow{
	return [defaults boolForKey:KeepsMaxTextWidth];
}

- (CGFloat)maxNoteBodyWidth{	
    
	return [[defaults objectForKey:NoteBodyMaxWidth]floatValue];
}

- (void)setMaxNoteBodyWidth:(CGFloat)maxWidth sender:(id)sender{
	[defaults setObject:[NSNumber numberWithFloat:maxWidth] forKey:NoteBodyMaxWidth];
//	[defaults synchronize];
	SEND_CALLBACKS();
}



@end
