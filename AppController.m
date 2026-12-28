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
//ET NV4

//#import "NSTextFinder.h"
#import "AppController.h"
#import "NoteObject.h"
#import "GlobalPrefs.h"
#import "AlienNoteImporter.h"
#import "AppController_Importing.h"
#import "NotationPrefs.h"
#import "PrefsWindowController.h"
#import "NoteAttributeColumn.h"
#import "NotationSyncServiceManager.h"
#import "NotationDirectoryManager.h"
#import "NotationFileManager.h"
#import "NSString_NV.h"
#import "TagSearch.h"
#import "SearchHighlight.h"
#import "NoteShare.h"
#import "SearchFieldLayout.h"
#import "LinkReferenceCompletion.h"
#import "BacklinkStrip.h"
#import "BacklinkIndex.h"
#import "NoteGraphController.h"

@interface AppController (BacklinkStripHosting) <BacklinkStripDelegate>
@end
#import "NSString_CustomTruncation.h"
#import "NSFileManager_NV.h"
#import "EncodingsManager.h"
#import "ExporterManager.h"
#import "ExternalEditorListController.h"
#import "NSData_transformations.h"
#import "BufferUtils.h"
#import "LinkingEditor.h"
#import "NoteLayout.h"
#import "ListSplit.h"
#import "MarkdownHighlight.h"
#import "EmptyView.h"
#import "DualField.h"
#import "TitlebarButton.h"
#import "RBSplitView/RBSplitView.h"
#import "BookmarksController.h"
#import "SyncSessionController.h"
#import "MultiplePageView.h"
#import "NVThemeManager.h"
#import "DefaultAppearance.h"
#import "InvocationRecorder.h"
#import "LinearDividerShader.h"
#import "SecureTextEntryManager.h"
#import "TagEditingManager.h"
#import "NotesTableHeaderCell.h"
#import "DFView.h"
#import "ETContentView.h"
#import "PreviewController.h"
#import "ETClipView.h"
#import "ETScrollView.h"
#import "NSFileManager+DirectoryLocations.h"
#import "nvaDevConfig.h"
#import <Sparkle/Sparkle.h>

#define NSApplicationPresentationAutoHideMenuBar (1 <<  2)
#define NSApplicationPresentationHideMenuBar (1 <<  3)
//#define NSApplicationPresentationAutoHideDock (1 <<  0)
#define NSApplicationPresentationHideDock (1 <<  1)
//#define NSApplicationActivationPolicyAccessory

#define kSplitViewExpandedDividerThickness 8.0f
#define kSplitViewCollapsedDividerThickness 5.0f

//#define NSTextViewChangedNotification @"TextViewHasChangedContents"
//#define kDefaultMarkupPreviewMode @"markupPreviewMode"
#define kDualFieldHeight 35.0

#define k_FinderTaggingReset 0

NSWindow *normalWindow;
NSInteger ModFlagger;
NSInteger popped;
BOOL splitViewAwoke;


@interface AppController (NVDividerChrome)
- (void)applyWindowChrome;
- (void)refreshListEditorDivider;
@end

static BOOL nvApplyingWindowChrome;

@implementation RBSplitView (NVSystemAppearance)

- (void)viewDidChangeEffectiveAppearance {
	[super viewDidChangeEffectiveAppearance];
	if ([[self delegate] respondsToSelector:@selector(refreshListEditorDivider)])
		[[self delegate] performSelector:@selector(refreshListEditorDivider)];
}

@end

@interface AppController ()
- (void)applyImportURLMenuShortcut;
- (void)installNoteGraphMenuItem;
- (void)refreshNoteGraph;
@end

@implementation AppController

@synthesize isEditing;

//an instance of this class is designated in the nib as the delegate of the window, nstextfield and two nstextviews
/*
 + (void)initialize
 {
 NSDictionary *appDefaults = [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:MultiMarkdownPreview] forKey:kDefaultMarkupPreviewMode];
 
 [[NSUserDefaults standardUserDefaults] registerDefaults:appDefaults];
 } // initialize*/


- (id)init {
    self = [super init];
    if (self) {

        if (floor(NSAppKitVersionNumber) > NSAppKitVersionNumber10_11) {
            [NSWindow setAllowsAutomaticWindowTabbing:NO];
        }
#if k_FinderTaggingReset
        [[NSUserDefaults standardUserDefaults]removeObjectForKey:@"UseFinderTags"];
#endif
        
        hasLaunched=NO;
        
        if (![[NSUserDefaults standardUserDefaults] boolForKey:@"ShowDockIcon"]){
            if (IsLionOrLater) {
                ProcessSerialNumber psn = { 0, kCurrentProcess };
                OSStatus returnCode = TransformProcessType(&psn, kProcessTransformToUIElementApplication);
                if( returnCode != 0) {
                    NVLogWarning(@"Could not bring the application to front. Error %d", returnCode);
                }                
            }
            if (![[NSUserDefaults standardUserDefaults] boolForKey:@"StatusBarItem"]) {
                [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"StatusBarItem"];
            }
        }else{
            if (!IsLionOrLater) {
                enum {NSApplicationActivationPolicyRegular};
                [[NSApplication sharedApplication] setActivationPolicy:NSApplicationActivationPolicyRegular];
            }
        
        }
        
        splitViewAwoke = NO;
        windowUndoManager = [[NSUndoManager alloc] init];
        
        previewController = [[PreviewController alloc] init];
        
        NSFileManager *fileManager = [NSFileManager defaultManager];
        
        
        NSString *folder = [fileManager applicationSupportDirectory];
        
        if ([fileManager fileExistsAtPath: folder] == NO)
        {
            [fileManager createFolderAtPath:folder];
            
//            [fileManager createDirectoryAtPath: folder attributes: nil];
            
        }
        
        NSNotificationCenter *nc=[NSNotificationCenter defaultCenter];
        [nc addObserver:previewController selector:@selector(requestPreviewUpdate:) name:@"TextViewHasChangedContents" object:self];
        [nc addObserver:self selector:@selector(togDockIcon:) name:@"AppShouldToggleDockIcon" object:nil];
        [nc addObserver:self selector:@selector(toggleStatusItem:) name:@"AppShouldToggleStatusItem" object:nil];
        
        [nc addObserver:self selector:@selector(resetModTimers:) name:@"ModTimersShouldReset" object:nil];
        [nc addObserver:self selector:@selector(themesDidChange:) name:NVThemesDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(appearanceDidChange:) name:NSSystemColorsDidChangeNotification object:nil];
        [[NSDistributedNotificationCenter defaultCenter] addObserver:self selector:@selector(appearanceDidChange:) name:@"AppleInterfaceThemeChangedNotification" object:nil];
        [nc addObserver:self selector:@selector(releaseTagEditor:) name:@"TagEditorShouldRelease" object:nil];
        // Setup URL Handling
        NSAppleEventManager *appleEventManager = [NSAppleEventManager sharedAppleEventManager];
        [appleEventManager setEventHandler:self andSelector:@selector(handleGetURLEvent:withReplyEvent:) forEventClass:kInternetEventClass andEventID:kAEGetURL];
        
        //	dividerShader = [[LinearDividerShader alloc] initWithStartColor:[NSColor colorWithCalibratedWhite:0.988 alpha:1.0]
        //														   endColor:[NSColor colorWithCalibratedWhite:0.875 alpha:1.0]];
        dividerShader = [[[LinearDividerShader alloc] initWithBaseColors:self] retain];
        isCreatingANote = isFilteringFromTyping = typedStringIsCached = NO;
        typedString = @"";
        self.isEditing=NO;
    }
    return self;
}

- (void)awakeFromNib {
    splitViewIsChangingLayout=NO;
    theFieldEditor = [[[NSTextView alloc]initWithFrame:[window frame]] retain];
	[theFieldEditor setFieldEditor:YES];
    // [theFieldEditor setDelegate:self];
    [self updateFieldAttributes];
    
	[NSApp setDelegate:self];
	[window setDelegate:self];
    
    //ElasticThreads>> set up the rbsplitview programatically to remove dependency on IBPlugin
    splitView = [[[RBSplitView alloc] initWithFrame:[mainView frame] andSubviews:2] retain];
    [splitView setAutosaveName:@"centralSplitView" recursively:NO];
    [splitView setDelegate:self];
//here
    NSImage *image = [[[NSImage alloc] initWithSize:NSMakeSize(1.0,1.0)] autorelease];
    [image lockFocus];
    [[NSColor clearColor] set];
    NSRectFill(NSMakeRect(0.0,0.0,1.0,1.0));
    [image unlockFocus];
//    [image setFlipped:YES];
    [splitView setDivider:image];
    
//    [splitView setDividerThickness:kSplitViewExpandedDividerThickness];
    [splitView setAutoresizesSubviews:YES];
    [splitView setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
    [mainView addSubview:splitView];
    //[mainView setNextResponder:field];//<<--
    [splitView setNextKeyView:notesTableView];
    notesSubview = [[splitView subviewAtPosition:0] retain];
	[notesSubview setMinDimension: 80.0
                  andMaxDimension:600.0];
    [notesSubview setCanCollapse:YES];
    [notesSubview setAutoresizesSubviews:YES];
    if ([notesSubview respondsToSelector:@selector(setClipsToBounds:)])
        [notesSubview setClipsToBounds:YES];
    [notesSubview addSubview:notesScrollView];
    splitSubview = [[splitView subviewAtPosition:1] retain];
    [notesScrollView setFrame:[notesSubview frame]];
    [notesScrollView setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
    [splitSubview setMinDimension:1 andMaxDimension:0];
    [splitSubview setCanCollapse:NO];
    [splitSubview setAutoresizesSubviews:YES];
    if ([splitSubview respondsToSelector:@selector(setClipsToBounds:)])
        [splitSubview setClipsToBounds:YES];
    [splitSubview addSubview:textScrollView];
    
    id docView = [[textScrollView documentView] retain];
    ETClipView *newClipView = [[ETClipView alloc] initWithFrame:[[textScrollView contentView] frame]];
    [newClipView setDrawsBackground:NO];
    //    [newClipView setBackgroundColor:[self backgrndColor]];
    [textScrollView setContentView:(ETClipView *)newClipView];
    [newClipView release];
    [textScrollView setDocumentView:textView];
    [docView release];
    
    [textScrollView setFrame:[splitSubview frame]];
    //    [textScrollView setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];

	/* The strip lives under the note. Its frame uses the pane bounds: the
	   subview's frame origin is its place in the list split, not inside itself. */
	backlinkSplit = [[RBSplitView alloc] initWithFrame:[splitSubview bounds] andSubviews:2];
	[backlinkSplit setVertical:NO];
	[backlinkSplit setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
	[backlinkSplit setDelegate:self];
	{
		NSImage *divider = [[[NSImage alloc] initWithSize:NSMakeSize(1.0, 1.0)] autorelease];
		[divider lockFocus];
		[[NSColor clearColor] set];
		NSRectFill(NSMakeRect(0.0, 0.0, 1.0, 1.0));
		[divider unlockFocus];
		[backlinkSplit setDivider:divider];
		[backlinkSplit setDividerThickness:kSplitViewExpandedDividerThickness];
	}
	{
		RBSplitSubview *notePane = [backlinkSplit subviewAtPosition:0];
		RBSplitSubview *stripPane = [backlinkSplit subviewAtPosition:1];
		NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
		[notePane addSubview:(NSView *)textScrollView];
		[(NSView *)textScrollView setFrame:[notePane bounds]];
		[(NSView *)textScrollView setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
		backlinkStrip = [[BacklinkStripView alloc] initWithFrame:[stripPane bounds]];
		[(NSView *)backlinkStrip setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
		[backlinkStrip setDelegate:self];
		[stripPane addSubview:backlinkStrip];
		[notePane setMinDimension:NVBacklinkBodyMinimum andMaxDimension:0];
		[stripPane setCanCollapse:NO];
		[splitSubview addSubview:backlinkSplit];
		backlinkOpenHeight = [defaults floatForKey:@"BacklinksStripHeight"];
		/* Stay out of the note until a note actually has backlinks. */
		[backlinkSplit setDividerThickness:0];
		[stripPane setMinDimension:0 andMaxDimension:0];
		[stripPane setDimension:0];
		[backlinkSplit adjustSubviews];
	}
    
    [splitView adjustSubviews];
    [splitView needsDisplay];
    [mainView setNeedsDisplay:YES];
    splitViewAwoke = YES;
    
	[notesScrollView setBorderType:NSNoBorder];
	[textScrollView setBorderType:NSNoBorder];
	prefsController = [GlobalPrefs defaultPrefs];
	[NSColor setIgnoresAlpha:NO];
	
	//For ElasticThreads' fullscreen implementation.
	[self setDualFieldInToolbar];
	[notesTableView setDelegate:self];
	[field setDelegate:self];
	[textView setDelegate:self];
    
	//set up temporary FastListDataSource containing false visible notes
    
	//this will not make a difference
	
    
	//[window makeKeyAndOrderFront:self];
	//[self setEmptyViewState:YES];
    if (!IsYosemiteOrLater) {
        [window useOptimizedDrawing:YES];
    }
   
    
	// Create elasticthreads' NSStatusItem.
	if ( [[NSUserDefaults standardUserDefaults] boolForKey:@"StatusBarItem"]) {
		[self setUpStatusBarItem];
	}
	
	currentPreviewMode = [[NSUserDefaults standardUserDefaults] integerForKey:@"markupPreviewMode"];
    if (currentPreviewMode == MarkdownPreview) {
        [multiMarkdownPreview setState:NSOnState];
    } else if (currentPreviewMode == MultiMarkdownPreview) {
        [multiMarkdownPreview setState:NSOnState];
    } else if (currentPreviewMode == TextilePreview) {
        [textilePreview setState:NSOnState];
    }
	
	outletObjectAwoke(self);
}

//really need make AppController a subclass of NSWindowController and stick this junk in windowDidLoad
- (void)setupViewsAfterAppAwakened {
	static BOOL awakenedViews = NO;
	if (!awakenedViews) {
		//NSLog(@"all (hopefully relevant) views awakend!");
		[self _configureDividerForCurrentLayout];
		BOOL restoredSplit = [splitView restoreState:YES];
		/* A saved height under 200 is still a real list. Replacing it made a
		   100 or 150 point list come back as the default, about 125 points
		   in a shorter window, while 225 was left alone. */
		if (NVShouldApplyDefaultListDimension(restoredSplit, [notesSubview dimension])) {
			if ([splitView isVertical]) {   ///vertical means "Horiz layout"/notes list is to the left of the note body
				if (([splitView frame].size.width < 600.0) && ([splitView frame].size.width - 400 > [notesSubview dimension])) {
					[notesSubview setDimension:[splitView frame].size.width-400.0];
				}else if ([splitView frame].size.width >= 600.0) {
					[notesSubview setDimension:200.0];
				}
			}else{
				if (([splitView frame].size.height < 600.0) && ([splitView frame].size.height - 400 > [notesSubview dimension])) {
					[notesSubview setDimension:[splitView frame].size.height-450.0];
				}else if ([splitView frame].size.height >= 600.0){
					[notesSubview setDimension:150.0];
				}
			}
		}
		{
			CGFloat splitSize = [splitView isVertical] ? NSWidth([splitView frame]) : NSHeight([splitView frame]);
			CGFloat clamped = NVClampedListDimension([notesSubview dimension], splitSize, NVListBodyMinimumDimension);
			if (fabs(clamped - [notesSubview dimension]) > 0.5)
				[notesSubview setDimension:clamped];
		}
		[splitView adjustSubviews];
		[self clampBacklinkStripHeight];
		{
			NSView *notePane = [textScrollView superview];
			[notePane addSubview:editorStatusView positioned:NSWindowAbove relativeTo:(NSView *)textScrollView];
			[editorStatusView setFrame:[notePane bounds]];
			[editorStatusView setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
		}
		
		[notesTableView restoreColumns];
		
		[field setNextKeyView:textView];
		[textView setNextKeyView:field];
		[window setAutorecalculatesKeyViewLoop:NO];
		
        [self updateRTL];
        
		
		[self setEmptyViewState:YES];
		ModFlagger = 0;
        popped = 0;
		userScheme = [[NSUserDefaults standardUserDefaults] integerForKey:@"ColorScheme"];
		if (userScheme==0) {
			[self setBWColorScheme:self];
		}else if (userScheme==1) {
			[self setLCColorScheme:self];
		}else if (userScheme==2) {
			[self setUserColorScheme:self];
		}
		//this is necessary on 10.3; keep just in case
		[splitView display];
        
        
        //        if (![NSApp isActive]) {  probably a mistake to have put this in the begin with
        //            [NSApp activateIgnoringOtherApps:YES];
        //        }
		awakenedViews = YES;
	}
}

//what a hack
void outletObjectAwoke(id sender) {
	static NSMutableSet *awokenOutlets = nil;
	if (!awokenOutlets) awokenOutlets = [[NSMutableSet alloc] initWithCapacity:5];
    
    
	[awokenOutlets addObject:sender];
	
	AppController* appDelegate = (AppController*)[NSApp delegate];
	
	if ((appDelegate) && ([awokenOutlets containsObject:appDelegate] &&
                          [awokenOutlets containsObject:appDelegate->notesTableView] &&
                          [awokenOutlets containsObject:appDelegate->textView] &&
                          [awokenOutlets containsObject:appDelegate->editorStatusView]) &&(splitViewAwoke)) {
		// && [awokenOutlets containsObject:appDelegate->splitView])
		[appDelegate setupViewsAfterAppAwakened];
	}
}

- (void)runDelayedUIActionsAfterLaunch {
	[[prefsController bookmarksController] setAppController:self];
	[[prefsController bookmarksController] restoreWindowFromSave];
	[[prefsController bookmarksController] updateBookmarksUI];
    [self updateNoteMenus];
    [textView setupFontMenu];
    [prefsController registerAppActivationKeystrokeWithTarget:self selector:@selector(toggleNVActivation:)];
    [self applyImportURLMenuShortcut];
    [self installNoteGraphMenuItem];
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"NoteGraphVisible"]) {
        if (!noteGraphController) {
            noteGraphController = [[NoteGraphController alloc] init];
            [noteGraphController setDelegate:(id<NoteGraphControllerDelegate>)self];
        }
        [noteGraphController showGraphWindow];
        [self refreshNoteGraph];
    }
    [notationController updateLabelConnectionsAfterDecoding];
    [notationController checkIfNotationIsTrashed];
    [[SecureTextEntryManager sharedInstance] checkForIncompatibleApps];

    // Start Sparkle after clearing any feed URL saved by the old setFeedURL: API.
    // That defaults value overrides SUFeedURL in Info.plist.
    SPUStandardUpdaterController *controller = [[SPUStandardUpdaterController alloc] initWithStartingUpdater:NO updaterDelegate:nil userDriverDelegate:nil];
    sparkleController = controller;
    [controller.updater clearFeedURLFromUserDefaults];
    if (![[prefsController notationPrefs] firstTimeUsed])
        [controller.updater setAutomaticallyChecksForUpdates:YES];
    [sparkleUpdateItem setTarget:controller];
    [sparkleUpdateItem setAction:@selector(checkForUpdates:)];
    NSMenuItem *siSparkle = [statBarMenu itemWithTag:902];
    [siSparkle setTarget:controller];
    [siSparkle setAction:@selector(checkForUpdates:)];
    NSError *startError = nil;
    if (![controller.updater startUpdater:&startError])
        NVLogError(@"Sparkle failed to start: %@", startError);
    else
        NVLogInfo(@"Sparkle started");
    // add elasticthreads' menuitems
    if(IsLeopardOrLater){
        [fsMenuItem setEnabled:YES];
        [fsMenuItem setHidden:NO];

#if MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_X_VERSION_10_7
        if (IsLionOrLater) {
            //  [window setCollectionBehavior:NSWindowCollectionBehaviorTransient|NSWindowCollectionBehaviorMoveToActiveSpace];
            //
            [window setCollectionBehavior:NSWindowCollectionBehaviorFullScreenPrimary];
            //            [window setCollectionBehavior:NSWindowCollectionBehaviorFullScreenAuxiliary];
            //            [NSApp setPresentationOptions:[NSApp currentSystemPresentationOptions]|NSApplicationPresentationFullScreen];


        }else{
#endif
            [fsMenuItem setTarget:self];
            [fsMenuItem setAction:@selector(switchFullScreen:)];
            
#if MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_X_VERSION_10_7
        }
#endif

        NSMenuItem *theMenuItem = [fsMenuItem copy];
        [statBarMenu insertItem:theMenuItem atIndex:14];
        [theMenuItem release];
    }
    [wordCounter setHidden:[prefsController showWordCount]];

	//
	[NSApp setServicesProvider:self];
    if (!hasLaunched) {
        hasLaunched=YES;
        [self focusControlField:self activate:NO];

    }
    
//    self.isEditing=NO;
    
    
    //    [NSApp activateIgnoringOtherApps:NO];
    //    [window makeKeyAndOrderFront:self];
}

//
//- (void)applicationWillFinishLaunching:(NSNotification *)aNotification{
//  
//}


- (void)applicationDidFinishLaunching:(NSNotification*)aNote {
	//on tiger dualfield is often not ready to add tracking tracks until this point:
	
	[field setTrackingRect];
    NSDate *before = [NSDate date];
	prefsWindowController = [[PrefsWindowController alloc] init];
	
	OSStatus err = noErr;
	NotationController *newNotation = nil;
	NSData *aliasData = [prefsController aliasDataForDefaultDirectory];
	
	NSString *subMessage = @"";
	
	//if the option key is depressed, go straight to picking a new notes folder location
	if (kCGEventFlagMaskAlternate == (CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) & NSDeviceIndependentModifierFlagsMask)) {
		goto showOpenPanel;
	}
	
	if (aliasData) {
	    newNotation = [[[NotationController alloc] initWithAliasData:aliasData error:&err] autorelease];
	    subMessage = NSLocalizedString(@"Please choose a different folder in which to store your notes.",nil);
	} else {
	    newNotation = [[[NotationController alloc] initWithDefaultDirectoryReturningError:&err] autorelease];
	    subMessage = NSLocalizedString(@"Please choose a folder in which your notes will be stored.",nil);
	}
	//no need to display an alert if the error wasn't real
	if (err == kPassCanceledErr)
		goto showOpenPanel;
	
	NSString *location = (aliasData ? [[NSFileManager defaultManager] pathCopiedFromAliasData:aliasData] : NSLocalizedString(@"your Application Support directory",nil));
	if (!location) { //fscopyaliasinfo sucks
		FSRef locationRef;
		if ([aliasData fsRefAsAlias:&locationRef] && LSCopyDisplayNameForRef(&locationRef, (CFStringRef*)&location) == noErr) {
			[location autorelease];
		} else {
			location = NSLocalizedString(@"its current location",nil);
		}
	}
	
	while (!newNotation) {
	    location = [location stringByAbbreviatingWithTildeInPath];
	    NSString *reason = [NSString reasonStringFromCarbonFSError:err];
		
	    if (NSRunAlertPanel([NSString stringWithFormat:NSLocalizedString(@"Unable to initialize notes database in \n%@ because %@.",nil), location, reason],
							subMessage, NSLocalizedString(@"Choose another folder",nil),NSLocalizedString(@"Quit",nil),NULL) == NSAlertDefaultReturn) {
			//show nsopenpanel, defaulting to current default notes dir
			FSRef notesDirectoryRef;
		showOpenPanel:
			if (![prefsWindowController getNewNotesRefFromOpenPanel:&notesDirectoryRef returnedPath:&location]) {
				//they cancelled the open panel, or it was unable to get the path/FSRef of the file
//                [newNotation release];
				goto terminateApp;
			} else if ((newNotation = [[[NotationController alloc] initWithDirectoryRef:&notesDirectoryRef error:&err] autorelease])) {
				//have to make sure alias data is saved from setNotationController
				[newNotation setAliasNeedsUpdating:YES];
				break;
			}
	    } else {
			goto terminateApp;
	    }
	}
	
	[self setNotationController:newNotation];
	
	NVLogInfo(@"load time: %g, ",[[NSDate date] timeIntervalSinceDate:before]);
	//	NSLog(@"version: %s", PRODUCT_NAME);
	
	//import old database(s) here if necessary
	[AlienNoteImporter importBlorOrHelpFilesIfNecessaryIntoNotation:newNotation];
	
//	[newNotation release];
	if (pathsToOpenOnLaunch) {
		[notationController openFiles:[pathsToOpenOnLaunch autorelease]];//autorelease
		pathsToOpenOnLaunch = nil;
	}
	
	if (URLToInterpretOnLaunch) {
		[self interpretNVURL:[NSURL URLWithString:URLToInterpretOnLaunch]];
		[URLToInterpretOnLaunch release];
		URLToInterpretOnLaunch = nil;
	}
	
	//tell us..
	[prefsController registerWithTarget:self forChangesInSettings:
	 @selector(setAliasDataForDefaultDirectory:sender:),  //when someone wants to load a new database
	 @selector(setSortedTableColumnKey:reversed:sender:),  //when sorting prefs changed
	 @selector(setNoteBodyFont:sender:),  //when to tell notationcontroller to restyle its notes
	 @selector(setNoteBodyLineHeight:sender:),
	 @selector(setForegroundTextColor:sender:),  //ditto
	 @selector(setBackgroundTextColor:sender:),  //ditto
	 @selector(setTableFontSize:sender:),  //when to tell notationcontroller to regenerate the (now potentially too-short) note-body previews
	 @selector(setTableFont:sender:),
	 @selector(addTableColumn:sender:),  //ditto
	 @selector(removeTableColumn:sender:),  //ditto
	 @selector(setTableColumnsShowPreview:sender:),  //when to tell notationcontroller to generate or disable note-body previews
	 @selector(setConfirmNoteDeletion:sender:),  //whether "delete note" should have an ellipsis
     @selector(setUseFinderTags:),  //whether nvalt should use findertags
	 @selector(setTrackBacklinks:sender:),  //start or hide the backlinks strip without relaunching
	 @selector(setAutoCompleteSearches:sender:), nil];   //when to tell notationcontroller to build its title-prefix connections
	
	[self performSelector:@selector(runDelayedUIActionsAfterLaunch) withObject:nil afterDelay:0.0];
	[self performSelector:@selector(offerMarkdownConversionIfNeeded) withObject:nil afterDelay:0.6];
	[self setMenuBarIconVisible:[[NSUserDefaults standardUserDefaults] boolForKey:@"StatusBarItem"]];
    
	
    
	return;
terminateApp:
	[NSApp terminate:self];
}

- (void)themesDidChange:(NSNotification *)note {
	[self updateColorScheme];
	/* Follow Theme line height must pick up the new theme's textView.lineHeight. */
	[[GlobalPrefs defaultPrefs] invalidateNoteBodyParagraphStyle];
	if (notationController)
		[notationController restyleAllNotes];
	if (currentNote)
		[self contentsUpdatedForNote:currentNote];
	if (textView)
		[textView setTypingAttributes:[[GlobalPrefs defaultPrefs] noteBodyAttributes]];
	if (previewController)
		[previewController themesDidChange:note];
}

- (void)appearanceDidChange:(NSNotification *)note {
	[[GlobalPrefs defaultPrefs] invalidateNoteBodyParagraphStyle];
	[self updateColorScheme];
	if (notationController)
		[notationController restyleAllNotes];
	/* Repaint the open editor in place. Replacing the note body would drop
	   in-progress input-method composition and lay the whole note out again.
	   updateTextColors uses the existing Default paint path, including the
	   long-note path when Markdown highlighting is skipped. */
	if (textView) {
		[textView setTypingAttributes:[[GlobalPrefs defaultPrefs] noteBodyAttributes]];
		[textView updateTextColors];
	}
}

- (void)handleGetURLEvent:(NSAppleEventDescriptor *)event withReplyEvent:(NSAppleEventDescriptor *)replyEvent {
	
	NSURL *fullURL = [NSURL URLWithString:[[event paramDescriptorForKeyword:keyDirectObject] stringValue]];

	if ([[fullURL host] isEqualToString:@"share-auth"]) {
		[previewController handleShareAuthURL:fullURL];
		return;
	}
	NSString *themeCommand = [[fullURL host] lowercaseString];
	if ([themeCommand isEqualToString:@"add-theme"] || [themeCommand isEqualToString:@"import-theme"]) {
		[[NVThemeManager sharedManager] importThemeFromAppURL:fullURL];
		return;
	}
	
	if (notationController) {
		if (![self interpretNVURL:fullURL])
			NSBeep();
	} else {
		[URLToInterpretOnLaunch release];
		URLToInterpretOnLaunch = [[fullURL absoluteString] retain];
	}
}

- (void)setNotationController:(NotationController*)newNotation {
	
    if (newNotation) {
		if (notationController) {
			[notationController closeAllResources];
			[[NSNotificationCenter defaultCenter] removeObserver:self name:SyncSessionsChangedVisibleStatusNotification
														  object:[notationController syncSessionController]];
		}
		
		NotationController *oldNotation = notationController;
		notationController = [newNotation retain];
		
		if (oldNotation) {
			[[NSNotificationCenter defaultCenter] removeObserver:self name:NVBacklinkIndexDidChangeNotification object:oldNotation];
			[notesTableView abortEditing];
			[prefsController setLastSearchString:[self fieldSearchString] selectedNote:currentNote
						scrollOffsetForTableView:notesTableView sender:self];
			//if we already had a notation, appController should already be bookmarksController's delegate
			[[prefsController bookmarksController] performSelector:@selector(updateBookmarksUI) withObject:nil afterDelay:0.0];
		}
		[notationController setSortColumn:[notesTableView noteAttributeColumnForIdentifier:[prefsController sortedTableColumnKey]]];
		[notesTableView setDataSource:[notationController notesListDataSource]];
		[notesTableView setLabelsListSource:[notationController labelsListDataSource]];
		[notationController setDelegate:self];
		
		//allow resolution of UUIDs to NoteObjects from saved searches
		[[prefsController bookmarksController] setDataSource:notationController];
		
		//update the list using the new notation and saved settings
		[self restoreListStateUsingPreferences];
		
		//window's undomanager could be referencing actions from the old notation object
		[[window undoManager] removeAllActions];
		[notationController setUndoManager:[window undoManager]];
		
		if ([notationController aliasNeedsUpdating]) {
			[prefsController setAliasDataForDefaultDirectory:[notationController aliasDataForNoteDirectory] sender:self];
		}
		if ([prefsController tableColumnsShowPreview] || [prefsController horizontalLayout]) {
			[self _forceRegeneratePreviewsForTitleColumn];
			[notesTableView setNeedsDisplay:YES];
		}
		[titleBarButton setMenu:[[notationController syncSessionController] syncStatusMenu]];
		[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(syncSessionsChangedVisibleStatus:)
													 name:SyncSessionsChangedVisibleStatusNotification
												   object:[notationController syncSessionController]];
		[notationController performSelector:@selector(startSyncServices) withObject:nil afterDelay:0.0];
		
		if ([[notationController notationPrefs] secureTextEntry]) {
			[[SecureTextEntryManager sharedInstance] enableSecureTextEntry];
		} else {
			[[SecureTextEntryManager sharedInstance] disableSecureTextEntry];
		}
		
		[field selectText:nil];
		
		[oldNotation autorelease];

		[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshBacklinks)
													 name:NVBacklinkIndexDidChangeNotification object:notationController];
		if ([prefsController trackBacklinks])
			[notationController startBacklinkIndex];
		else
			[self refreshBacklinks];
    }
}

- (BOOL)applicationOpenUntitledFile:(NSApplication *)sender {
    if ((![prefsController quitWhenClosingWindow])&&(hasLaunched)) {
        [self bringFocusToControlField:nil];
        return YES;
    }
    
    return NO;
}

- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSString *)itemIdentifier willBeInsertedIntoToolbar:(BOOL)flag {
	return [itemIdentifier isEqualToString:@"DualField"] ? dualFieldItem : nil;
}

- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar*)theToolbar {
	return [self toolbarDefaultItemIdentifiers:theToolbar];
}

- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar*)theToolbar {
	return [NSArray arrayWithObject:@"DualField"];
}


- (BOOL)validateMenuItem:(NSMenuItem*)menuItem {
	SEL selector = [menuItem action];
	NSInteger numberSelected = [notesTableView numberOfSelectedRows];
	NSInteger tag = [menuItem tag];
    
    if ((tag == TextilePreview) || (tag == MarkdownPreview) || (tag == MultiMarkdownPreview)) {
        // Allow only one Preview mode to be selected at every one time
        [menuItem setState:((tag == currentPreviewMode) ? NSOnState : NSOffState)];
        return YES;
    } else if (selector == @selector(printNote:) ||
               selector == @selector(deleteNote:) ||
               selector == @selector(exportNote:) ||
               selector == @selector(tagNote:)) {
		
		return (numberSelected > 0);
		
	} else if (selector == @selector(renameNote:) ||
			   selector == @selector(copyNoteLink:)) {
		
		return (numberSelected == 1);
		
	} else if (selector == @selector(revealNote:)) {
        
		return (numberSelected == 1) && [notationController currentNoteStorageFormat] != SingleDatabaseFormat;
		
        //	} else if (selector == @selector(openFileInEditor:)) {
        //		NSString *defApp = [prefsController textEditor];
        //		if (![[self getTxtAppList] containsObject:defApp]) {
        //			defApp = @"Default";
        //			[prefsController setTextEditor:@"Default"];
        //		}
        //		if (([defApp isEqualToString:@"Default"])||(![[NSFileManager defaultManager] fileExistsAtPath:[[NSWorkspace sharedWorkspace] fullPathForApplication:defApp]])) {
        //
        //			if (![defApp isEqualToString:@"Default"]) {
        //				[prefsController setTextEditor:@"Default"];
        //			}
        //			CFStringRef cfFormat = (CFStringRef)noteFormat;
        //			defApp = [(NSString *)LSCopyDefaultRoleHandlerForContentType(cfFormat,kLSRolesEditor) autorelease];
        //			defApp = [[NSWorkspace sharedWorkspace] absolutePathForAppBundleWithIdentifier: defApp];
        //			defApp = [[NSFileManager defaultManager] displayNameAtPath: defApp];
        //		}
        //		if ((!defApp)||([defApp isEqualToString:@"Safari"])) {
        //			defApp = @"TextEdit";
        //		}
        //		[menuItem setTitle:[@"Open Note in " stringByAppendingString:defApp]];
        //		return (numberSelected == 1) && [notationController currentNoteStorageFormat] != SingleDatabaseFormat;
	} else if (selector == @selector(toggleCollapse:)) {
        if ([notesSubview isCollapsed]) {
            [menuItem setTitle:NSLocalizedString(@"Expand Notes List",@"menu item title for expanding notes list")];
        }else{
            
            [menuItem setTitle:NSLocalizedString(@"Collapse Notes List",@"menu item title for collapsing notes list")];
            
            if (!currentNote){
                return NO;
            }
        }
	} else if ((selector == @selector(toggleFullScreen:))||(selector == @selector(switchFullScreen:))) {
        
        if (IsLeopardOrLater) {
            
            if([NSApp presentationOptions]>0){
                [menuItem setTitle:NSLocalizedString(@"Exit Full Screen",@"menu item title for exiting fullscreen")];
            }else{
                
                [menuItem setTitle:NSLocalizedString(@"Enter Full Screen",@"menu item title for entering fullscreen")];
                
            }
            
        }
        
        
	} else if (selector == @selector(fixFileEncoding:)) {
		
		return (currentNote != nil && storageFormatOfNote(currentNote) == PlainTextFormat && ![currentNote contentsWere7Bit]);
    } else if (selector == @selector(editNoteExternally:)) {
        return (numberSelected > 0) && [[menuItem representedObject] canEditAllNotes:[notationController notesAtIndexes:[notesTableView selectedRowIndexes]]];
	}else if (selector == @selector(previewNoteWithMarked:) || selector == @selector(openMarkedStreamingPreview:)){
        BOOL gotMarked=[[[NSWorkspace sharedWorkspace]URLForApplicationWithBundleIdentifier:@"com.brettterpstra.marky"] isFileURL] || [[[NSWorkspace sharedWorkspace]URLForApplicationWithBundleIdentifier:@"com.brettterpstra.marked2"] isFileURL]
            || [[[NSWorkspace sharedWorkspace]URLForApplicationWithBundleIdentifier:@"com.brettterpstra.marked2.beta"] isFileURL]
            || [[[NSWorkspace sharedWorkspace]URLForApplicationWithBundleIdentifier:@"com.brettterpstra.marked-setapp"] isFileURL];
        if ([menuItem isHidden]==gotMarked) {
            [menuItem setHidden:!gotMarked];
        }
        if (selector == @selector(openMarkedStreamingPreview:))
            return gotMarked;
        return gotMarked&&([[notesTableView selectedRowIndexes]count]>0);
    }else if (selector==@selector(togglePreview:)){        
          return (currentNote != nil);
    }else if (selector==@selector(toggleNoteGraph:)){
          [menuItem setState:(noteGraphController && [noteGraphController isVisible]) ? NSControlStateValueOn : NSControlStateValueOff];
          return YES;
    }
	return YES;
}

- (void)updateNoteMenus {
	NSMenu *notesMenu = [[[NSApp mainMenu] itemWithTag:NOTES_MENU_ID] submenu];
	
	NSInteger menuIndex = [notesMenu indexOfItemWithTarget:self andAction:@selector(deleteNote:)];
	NSMenuItem *deleteItem = nil;
	if (menuIndex > -1 && (deleteItem = [notesMenu itemAtIndex:menuIndex]))	{
		NSString *trailingQualifier = [prefsController confirmNoteDeletion] ? NSLocalizedString(@"...", @"ellipsis character") : @"";
		[deleteItem setTitle:[NSString stringWithFormat:@"%@%@",
							  NSLocalizedString(@"Delete", nil), trailingQualifier]];
	}
	
    [notesMenu setSubmenu:[[ExternalEditorListController sharedInstance] addEditNotesMenu] forItem:[notesMenu itemWithTag:88]];
	NSMenu *viewMenu = [[[NSApp mainMenu] itemWithTag:VIEW_MENU_ID] submenu];
	
	menuIndex = [viewMenu indexOfItemWithTarget:notesTableView andAction:@selector(toggleNoteBodyPreviews:)];
	NSMenuItem *bodyPreviewItem = nil;
	if (menuIndex > -1 && (bodyPreviewItem = [viewMenu itemAtIndex:menuIndex])) {
		[bodyPreviewItem setTitle: [prefsController tableColumnsShowPreview] ?
		 NSLocalizedString(@"Hide Note Previews in Title", @"menu item in the View menu to turn off note-body previews in the Title column") :
		 NSLocalizedString(@"Show Note Previews in Title", @"menu item in the View menu to turn on note-body previews in the Title column")];
	}
	menuIndex = [viewMenu indexOfItemWithTarget:self andAction:@selector(switchViewLayout:)];
	NSMenuItem *switchLayoutItem = nil;
	NSString *switchStr = [prefsController horizontalLayout] ?
	NSLocalizedString(@"Switch to Vertical Layout", @"title of alternate view layout menu item") :
	NSLocalizedString(@"Switch to Horizontal Layout", @"title of view layout menu item");
	
	if (menuIndex > -1 && (switchLayoutItem = [viewMenu itemAtIndex:menuIndex])) {
		[switchLayoutItem setTitle:switchStr];
	}
	// add to elasticthreads' statusbar menu
	menuIndex = [statBarMenu indexOfItemWithTarget:self andAction:@selector(switchViewLayout:)];
	if (menuIndex>-1) {
		NSMenuItem *anxItem = [statBarMenu itemAtIndex:menuIndex];
		[anxItem setTitle:switchStr];
	}
}

- (void)_forceRegeneratePreviewsForTitleColumn {
	[notationController regeneratePreviewsForColumn:[notesTableView noteAttributeColumnForIdentifier:NoteTitleColumnString]
								visibleFilteredRows:[notesTableView rowsInRect:[notesTableView visibleRect]] forceUpdate:YES];
    
}

- (void)_configureDividerForCurrentLayout {
    splitViewIsChangingLayout=YES;
    self.isEditing = NO;
	BOOL horiz = [prefsController horizontalLayout];
	if ([notesSubview isCollapsed]) {
		[notesSubview expand];
		[splitView setVertical:horiz];
        [splitView setDividerThickness:kSplitViewCollapsedDividerThickness];
		[notesSubview collapse];
	}else {
        [splitView setVertical:horiz];
//        if (!verticalDividerImg && [splitView divider]) verticalDividerImg = [[splitView divider] retain];
//        [splitView setDivider: verticalDividerImg];
		[splitView setDividerThickness:kSplitViewExpandedDividerThickness];
        if (![self dualFieldIsVisible]) {
            [self setDualFieldIsVisible:YES];
        }
	}
    splitViewIsChangingLayout=NO;
    if (horiz) {
        [splitSubview setMinDimension:100.0 andMaxDimension:0.0];
    }
    [notesScrollView setHidden:[notesSubview isCollapsed]];
}

- (IBAction)switchViewLayout:(id)sender {
    if ([self isInFullScreen]) {
        wasVert = YES;
    }
	ViewLocationContext ctx = [notesTableView viewingLocation];
	ctx.pivotRowWasEdge = NO;
	CGFloat colW = [notesSubview dimension];
    if (![splitView isVertical]) {
        colW += 30.0f;
    }else{
        colW -= 30.0f;
    }
	
	[prefsController setHorizontalLayout:![prefsController horizontalLayout] sender:self];
	[notationController updateDateStringsIfNecessary];
	[self _configureDividerForCurrentLayout];
    //	[notesTableView noteFirstVisibleRow];
    [notesSubview setDimension:colW];
	[notationController regenerateAllPreviews];
	[splitView adjustSubviews];
	[self clampBacklinkStripHeight];
    
	[notesTableView setViewingLocation:ctx];
	[notesTableView makeFirstPreviouslyVisibleRowVisibleIfNecessary];
	
	[self updateNoteMenus];
	[self applyNotesListChrome];
	[self alignSearchFieldWithEditor];
}

- (void)createFromSelection:(NSPasteboard *)pboard userData:(NSString *)userData error:(NSString **)error {
	if (!notationController || ![self addNotesFromPasteboard:pboard]) {
		*error = NSLocalizedString(@"Error: Couldn't create a note from the selection.", @"error message to set during a Service call when adding a note failed");
	}
}



- (IBAction)renameNote:(id)sender {
    if ([notesSubview isCollapsed]) {
        [self toggleCollapse:sender];
    }
    //edit the first selected note
    self.isEditing = YES;
    
	[notesTableView editRowAtColumnWithIdentifier:NoteTitleColumnString];
}
//
- (void)deleteAlertDidEnd:(NSAlert *)alert returnCode:(NSInteger)returnCode contextInfo:(NSIndexSet *)contextInfo {
    if ((returnCode == NSAlertFirstButtonReturn)&&(contextInfo!=nil)&&([contextInfo count]>0)) {
        if ([[alert suppressionButton] state] == NSOnState)
            [prefsController setConfirmNoteDeletion:NO sender:self];
        [notationController removeNotesAtIndexes:contextInfo];
    }
    [contextInfo release];
    [alert release];
}

//
//	id retainedDeleteObj = (id)contextInfo;
//	
//	if (returnCode == NSAlertDefaultReturn) {
//		//delete! nil-msgsnd-checking
//		
//		//ensure that there are no pending edits in the tableview,
//		//lest editing end with the same field editor and a different selected note
//		//resulting in the renaming of notes in adjacent rows
//		[notesTableView abortEditing];
//		
//		if ([retainedDeleteObj isKindOfClass:[NSArray class]]) {
//			[notationController removeNotes:retainedDeleteObj];
//		} else if ([retainedDeleteObj isKindOfClass:[NoteObject class]]) {
//			[notationController removeNote:retainedDeleteObj];
//		}
//		
//		if (IsLeopardOrLater && [[alert suppressionButton] state] == NSOnState) {
//			[prefsController setConfirmNoteDeletion:NO sender:self];
//		}
//	}
//	[retainedDeleteObj release];
//}


- (IBAction)deleteNote:(id)sender {
	NSIndexSet *indexes = [notesTableView selectedRowIndexes];
	if ([indexes count] > 0) {
		
		if ([prefsController confirmNoteDeletion]) {
//			[deleteObj retain];
			NSString *warningSingleFormatString = NSLocalizedString(@"Delete the note titled quotemark%@quotemark?", @"alert title when asked to delete a note");
			NSString *warningMultipleFormatString = NSLocalizedString(@"Delete %d notes?", @"alert title when asked to delete multiple notes");
			NSString *warnString = currentNote ? [NSString stringWithFormat:warningSingleFormatString, titleOfNote(currentNote)] :
			[NSString stringWithFormat:warningMultipleFormatString, [indexes count]];
			
            NSAlert *alert=[NSAlert new];
            alert.messageText=warnString;
            alert.informativeText=NSLocalizedString(@"Press Command-Z to undo this action later.", @"informational delete-this-note? text");
            [alert addButtonWithTitle:NSLocalizedString(@"Delete", @"name of delete button")];
            [alert addButtonWithTitle:NSLocalizedString(@"Cancel", @"name of cancel button")];
            [alert setShowsSuppressionButton:YES];
            [[alert suppressionButton] setTitle:NSLocalizedString(@"Don't Ask Again", @"delete confirmation suppression checkbox")];
            if (IsMavericksOrLater) {
                /* Keep the alert until the sheet finishes so the suppression
                   checkbox can still be read. Releasing it here left Don't Ask
                   Again with nowhere to write. */
                [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse returnCode) {
                    if (returnCode == NSAlertFirstButtonReturn) {
                        if ([[alert suppressionButton] state] == NSOnState)
                            [prefsController setConfirmNoteDeletion:NO sender:self];
                        [notationController removeNotesAtIndexes:indexes];
                    }
                    [alert release];
                }];
            }else{
                [indexes retain];
                [alert beginSheetModalForWindow:window modalDelegate:self didEndSelector:@selector(deleteAlertDidEnd:returnCode:contextInfo:) contextInfo:indexes];
            }
            
		} else {
            //just delete the notes outright
            [notationController removeNotesAtIndexes:indexes];
		}
	}
}

- (IBAction)copyNoteLink:(id)sender {
	NSIndexSet *indexes = [notesTableView selectedRowIndexes];
	
	if ([indexes count] == 1) {
		[[[[[notationController notesAtIndexes:indexes] lastObject]
		   uniqueNoteLink] absoluteString] copyItemToPasteboard:nil];
	}
}

- (IBAction)exportNote:(id)sender {
	NSIndexSet *indexes = [notesTableView selectedRowIndexes];
	
	NSArray *notes = [notationController notesAtIndexes:indexes];
	
	[notationController synchronizeNoteChanges:nil];
	[[ExporterManager sharedManager] exportNotes:notes forWindow:window];
}

- (IBAction)revealNote:(id)sender {
	NSIndexSet *indexes = [notesTableView selectedRowIndexes];
	NSString *path = nil;
	
	if ([indexes count] != 1 || !(path = [[notationController noteObjectAtFilteredIndex:[indexes lastIndex]] noteFilePath])) {
		NSBeep();
		return;
	}
	[[NSWorkspace sharedWorkspace] selectFile:path inFileViewerRootedAtPath:@""];
}

- (IBAction)editNoteExternally:(id)sender {
    ExternalEditor *ed = [sender representedObject];
    if ([ed isKindOfClass:[ExternalEditor class]]) {
        NSIndexSet *indexes = [notesTableView selectedRowIndexes];
        if (kCGEventFlagMaskAlternate == (CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState) & NSDeviceIndependentModifierFlagsMask)) {
            //allow changing the default editor directly from Notes menu
            [[ExternalEditorListController sharedInstance] setDefaultEditor:ed];
        }
        //force-write any queued changes to disk in case notes are being stored as separate files which might be opened directly by the method below
        [notationController synchronizeNoteChanges:nil];
        [[notationController notesAtIndexes:indexes] makeObjectsPerformSelector:@selector(editExternallyUsingEditor:) withObject:ed];
    } else {
        NSBeep();
    }
}

- (IBAction)openMarkedStreamingPreview:(id)sender {
    NSString *rawString = [[textView textStorage] string];
    if ([rawString length]) {
        NSPasteboard *pb = [NSPasteboard pasteboardWithName:@"mkStreamingPreview"];
        [pb clearContents];
        [pb setString:rawString forType:(NSString *)kUTTypeUTF8PlainText];
    }
    NSURL *streamURL = [NSURL URLWithString:@"x-marked://stream/"];
    if (![[NSWorkspace sharedWorkspace] openURL:streamURL]) {
        NSBeep();
        NVLogWarning(@"Could not open Marked streaming preview");
    }
}

- (IBAction)previewNoteWithMarked:(id)sender {
    if (![[[NSWorkspace sharedWorkspace]URLForApplicationWithBundleIdentifier:@"com.brettterpstra.marked2"] isFileURL] && ![[[NSWorkspace sharedWorkspace]URLForApplicationWithBundleIdentifier:@"com.brettterpstra.marky"] isFileURL] && ![[[NSWorkspace sharedWorkspace]URLForApplicationWithBundleIdentifier:@"com.brettterpstra.marked-setapp"] isFileURL] && ![[[NSWorkspace sharedWorkspace]URLForApplicationWithBundleIdentifier:@"com.brettterpstra.marked2.beta"] isFileURL])
    {
        NSBeep();
        NVLogWarning(@"Marked not found");
    } else {
        NSIndexSet *indexes = [notesTableView selectedRowIndexes];
        //force-write any queued changes to disk in case notes are being stored as separate files which might be opened directly by the method below
        [notationController synchronizeNoteChanges:nil];
        [[notationController notesAtIndexes:indexes] makeObjectsPerformSelector:@selector(previewUsingMarked)];
    }
}

- (IBAction)printNote:(id)sender {
	NSIndexSet *indexes = [notesTableView selectedRowIndexes];
	
	[MultiplePageView printNotes:[notationController notesAtIndexes:indexes] forWindow:window];
}

- (IBAction)tagNote:(id)sender {
    
    if ([notesSubview isCollapsed]) {
        [self toggleCollapse:sender];
    }
	//if single note, add the tag column if necessary and then begin editing
	
	NSIndexSet *selIndexes = [notesTableView selectedRowIndexes];
	
	if ([selIndexes count] > 1) {
        
        NSRect linkingFrame=[textScrollView convertRect:[textScrollView frame] toView:nil];
        
        if (IsLionOrLater) {
            linkingFrame=[window convertRectToScreen:linkingFrame];
        }else{
            linkingFrame.origin=[window convertBaseToScreen:linkingFrame.origin];
        }
        NSPoint cPoint=NSMakePoint(NSMidX(linkingFrame), NSMaxY(linkingFrame));
        
        //Multiple Notes selected, use ElasticThreads' multitagging implementation
        NSArray *notes = [notationController notesAtIndexes:selIndexes];
        tagEditor = [[TagEditingManager alloc] initWithDelegate:self notes:notes labelsSource:[notationController labelsListDataSource] atPoint:cPoint];
        
		//Multiple Notes selected, use ElasticThreads' multitagging implementation
	} else if ([selIndexes count] == 1) {
        self.isEditing = YES;
		[notesTableView editRowAtColumnWithIdentifier:NoteLabelsColumnString];
	}
}

- (void)noteImporter:(AlienNoteImporter*)importer importedNotes:(NSArray*)notes {
	NoteObject *importedNote = nil;
	if ([importer focusesImportedNote] && [notes count] == 1)
		importedNote = [notes lastObject];

	[notationController addNotes:notes];

	if (importedNote) {
		[self focusSearchOnImportedNote:importedNote];
		[self revealNote:importedNote options:NVOrderFrontWindow];
		[field setSnapbackString:nil];
	}
}

- (void)focusSearchOnImportedNote:(NoteObject *)note {
	NSString *title = titleOfNote(note);
	if (![title length])
		return;

	[typedString release];
	typedString = [title copy];
	typedStringIsCached = YES;
	isFilteringFromTyping = NO;

	NSText *editor = [field currentEditor];
	if ([editor isKindOfClass:[NSText class]])
		[editor setString:title];
	[field setStringValue:title];
	[[field cell] setShowsClearButton:YES];
	[field setSnapbackString:nil];
	[notationController filterNotesFromString:title];
}
- (IBAction)importNotes:(id)sender {
	AlienNoteImporter *importer = [[AlienNoteImporter alloc] init];
	[importer importNotesFromDialogAroundWindow:window receptionDelegate:self];
	[importer autorelease];
}

static NSURL *NVHTTPURLFromImportString(NSString *entered) {
	if (![entered length])
		return nil;
	NSString *candidate = entered;
	if ([candidate rangeOfString:@"://"].location == NSNotFound)
		candidate = [@"https://" stringByAppendingString:candidate];
	NSURL *url = [NSURL URLWithString:candidate];
	NSString *scheme = [[url scheme] lowercaseString];
	if (![url host] || !([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"] || [scheme isEqualToString:@"ftp"]))
		return nil;
	return url;
}

- (void)applyImportURLMenuShortcut {
	NSMenu *mainMenu = [NSApp mainMenu];
	for (NSInteger i = 0; i < [mainMenu numberOfItems]; i++) {
		NSMenu *submenu = [[mainMenu itemAtIndex:i] submenu];
		for (NSInteger j = 0; j < [submenu numberOfItems]; j++) {
			NSMenuItem *item = [submenu itemAtIndex:j];
			if ([item action] == @selector(importURL:)) {
				[item setKeyEquivalent:@"U"];
				[item setKeyEquivalentModifierMask:NSEventModifierFlagCommand];
			}
		}
	}
}

- (IBAction)importURL:(id)sender {
	(void)sender;
	NSAlert *alert = [[NSAlert alloc] init];
	[alert setMessageText:NSLocalizedString(@"Import URL", @"title of import URL dialog")];
	[alert setInformativeText:NSLocalizedString(@"Enter the address of a web page to import as a note.", @"message of import URL dialog")];
	[alert addButtonWithTitle:NSLocalizedString(@"Import", @"title of button in import dialog")];
	[alert addButtonWithTitle:NSLocalizedString(@"Cancel", nil)];

	NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 360, 24)];
	[field setPlaceholderString:@"https://example.com"];
	NSString *clip = [[[NSPasteboard generalPasteboard] stringForType:NSStringPboardType] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	if ([clip rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location == NSNotFound && [clip superficiallyResemblesAnHTTPURL])
		[field setStringValue:clip];
	[alert setAccessoryView:field];
	[alert layout];
	[[alert window] makeFirstResponder:field];

	NSModalResponse response = [alert runModal];
	NSString *entered = [[field stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	[field release];
	[alert release];

	if (response != NSAlertFirstButtonReturn || ![entered length])
		return;

	NSURL *url = NVHTTPURLFromImportString(entered);
	if (!url) {
		NSAlert *badURLAlert = [[NSAlert alloc] init];
		[badURLAlert setMessageText:NSLocalizedString(@"That address could not be imported.", @"title when an import URL is invalid")];
		[badURLAlert setInformativeText:entered];
		[badURLAlert addButtonWithTitle:NSLocalizedString(@"OK", nil)];
		[badURLAlert runModal];
		[badURLAlert release];
		return;
	}

	AlienNoteImporter *importer = [[[AlienNoteImporter alloc] init] autorelease];
	if (([[NSApp currentEvent] modifierFlags] & NSAlternateKeyMask) != 0)
		[importer setShouldUseReadability:YES];
	[importer importURLInBackground:url linkTitle:nil receptionDelegate:self];
}

- (void)settingChangedForSelectorString:(NSString*)selectorString {
    if ([selectorString isEqualToString:SEL_STR(setAliasDataForDefaultDirectory:sender:)]) {
		//defaults changed for the database location -- load the new one!
		
		OSStatus err = noErr;
		NotationController *newNotation = nil;
		NSData *newData = [prefsController aliasDataForDefaultDirectory];
		if (newData) {
#if kUseCachesFolderForInterimNoteChanges
            if (notationController&&[notationController flushAllNoteChanges]) {
                [notationController closeJournal];
            }
#endif
			if ((newNotation = [[NotationController alloc] initWithAliasData:newData error:&err])) {
				[self setNotationController:newNotation];
				[newNotation release];
				
			} else {
				
				//set alias data back
				NSData *oldData = [notationController aliasDataForNoteDirectory];
				[prefsController setAliasDataForDefaultDirectory:oldData sender:self];
				
				//display alert with err--could not set notation directory
				NSString *location = [[[NSFileManager defaultManager] pathCopiedFromAliasData:newData] stringByAbbreviatingWithTildeInPath];
				NSString *oldLocation = [[[NSFileManager defaultManager] pathCopiedFromAliasData:oldData] stringByAbbreviatingWithTildeInPath];
				NSString *reason = [NSString reasonStringFromCarbonFSError:err];
				NSRunAlertPanel([NSString stringWithFormat:NSLocalizedString(@"Unable to initialize notes database in \n%@ because %@.",nil), location, reason],
								[NSString stringWithFormat:NSLocalizedString(@"Reverting to current location of %@.",nil), oldLocation],
								NSLocalizedString(@"OK",nil), NULL, NULL);
			}
		}
    } else if ([selectorString isEqualToString:SEL_STR(setSortedTableColumnKey:reversed:sender:)]) {
		NoteAttributeColumn *oldSortCol = [notationController sortColumn];
		NoteAttributeColumn *newSortCol = [notesTableView noteAttributeColumnForIdentifier:[prefsController sortedTableColumnKey]];
		BOOL changedColumns = oldSortCol != newSortCol;
		
		ViewLocationContext ctx;
		if (changedColumns) {
			ctx = [notesTableView viewingLocation];
			ctx.pivotRowWasEdge = NO;
		}
		
		[notationController setSortColumn:newSortCol];
		
		if (changedColumns) [notesTableView setViewingLocation:ctx];
		
	} else if ([selectorString isEqualToString:SEL_STR(setNoteBodyFont:sender:)] ||
			   [selectorString isEqualToString:SEL_STR(setNoteBodyLineHeight:sender:)]) {
		
		[notationController restyleAllNotes];
		if (currentNote) {
			[self contentsUpdatedForNote:currentNote];
		}
	} else if ([selectorString isEqualToString:SEL_STR(setForegroundTextColor:sender:)]) {
		if (userScheme!=2) {
			[self setUserColorScheme:self];
		}else {
			[self setForegrndColor:[prefsController foregroundTextColor]];
			[self updateColorScheme];
		}
	} else if ([selectorString isEqualToString:SEL_STR(setBackgroundTextColor:sender:)]) {
		if (userScheme!=2) {
			[self setUserColorScheme:self];
		}else {
			[self setBackgrndColor:[prefsController backgroundTextColor]];
			[self updateColorScheme];
		}
		
	} else if ([selectorString isEqualToString:SEL_STR(setTableFontSize:sender:)] || [selectorString isEqualToString:SEL_STR(setTableFont:sender:)] || [selectorString isEqualToString:SEL_STR(setTableColumnsShowPreview:sender:)] || [selectorString isEqualToString:SEL_STR(setListTitleFromHeading:sender:)]) {
		
		ResetFontRelatedTableAttributes();
		[notesTableView updateTitleDereferencorState];
		[[notationController labelsListDataSource] invalidateCachedLabelImages];
		[self _forceRegeneratePreviewsForTitleColumn];
        
		if ([selectorString isEqualToString:SEL_STR(setTableColumnsShowPreview:sender:)]) [self updateNoteMenus];
		
		[notesTableView performSelector:@selector(reloadData) withObject:nil afterDelay:0];
	} else if ([selectorString isEqualToString:SEL_STR(addTableColumn:sender:)] || [selectorString isEqualToString:SEL_STR(removeTableColumn:sender:)]) {
		
		ResetFontRelatedTableAttributes();
		[self _forceRegeneratePreviewsForTitleColumn];
		[notesTableView performSelector:@selector(reloadDataIfNotEditing) withObject:nil afterDelay:0];
		
	} else if ([selectorString isEqualToString:SEL_STR(setConfirmNoteDeletion:sender:)]) {
		[self updateNoteMenus];
	} else if ([selectorString isEqualToString:SEL_STR(setTrackBacklinks:sender:)]) {
		if ([prefsController trackBacklinks])
			[notationController startBacklinkIndex];
		[self refreshBacklinks];
	} else if ([selectorString isEqualToString:SEL_STR(setAutoCompleteSearches:sender:)]) {
		if ([prefsController autoCompleteSearches])
			[notationController updateTitlePrefixConnections];
		
	}else if ([selectorString isEqualToString:SEL_STR(setUseFinderTags:)]) {
        if(IsMavericksOrLater&&(([notationController currentNoteStorageFormat] != SingleDatabaseFormat))){
            [notationController mirrorAllOMToFinderTags];
        }
    }
	
}

- (void)tableView:(NSTableView *)tableView didClickTableColumn:(NSTableColumn *)tableColumn {
    if (tableView == notesTableView) {
		//this sets global prefs options, which ultimately calls back to us
		[notesTableView setStatusForSortedColumn:tableColumn];
    }
}

- (BOOL)tableView:(NSTableView *)tableView shouldShowCellExpansionForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
	return ![[tableColumn identifier] isEqualToString:NoteTitleColumnString];
}

- (void)showKeyboardShortcuts {
	NSString *path = [[NSBundle mainBundle] pathForResource:@"Excruciatingly Useful Shortcuts" ofType:@"nvhelp"];
	NSData *data = [NSData dataWithContentsOfFile:path];
	NSMutableAttributedString *text = data ? [[[NSMutableAttributedString alloc] initWithRTF:data documentAttributes:NULL] autorelease] : nil;
	if (![text length]) {
		NSBeep();
		return;
	}
	NSRange fullRange = NSMakeRange(0, [text length]);
	[text removeAttribute:NSBackgroundColorAttributeName range:fullRange];
	[text addAttribute:NSForegroundColorAttributeName value:[NSColor labelColor] range:fullRange];
	[text addAttribute:NSFontAttributeName value:[NSFont systemFontOfSize:13.0] range:fullRange];

	if (!shortcutsHelpWindow) {
		shortcutsHelpWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 560, 640)
														   styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
															 backing:NSBackingStoreBuffered
															   defer:NO];
		[shortcutsHelpWindow setTitle:NSLocalizedString(@"Keyboard Shortcuts", nil)];
		[shortcutsHelpWindow setDelegate:self];
		[shortcutsHelpWindow setReleasedWhenClosed:NO];
		[shortcutsHelpWindow setMinSize:NSMakeSize(420, 320)];
		[shortcutsHelpWindow setContentMinSize:NSMakeSize(420, 320)];
		[shortcutsHelpWindow center];

		NSScrollView *scrollView = [[[NSScrollView alloc] initWithFrame:[[shortcutsHelpWindow contentView] bounds]] autorelease];
		[scrollView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
		[scrollView setHasVerticalScroller:YES];
		[scrollView setHasHorizontalScroller:NO];
		[scrollView setBorderType:NSNoBorder];
		[scrollView setDrawsBackground:NO];

		NSTextView *helpView = [[[NSTextView alloc] initWithFrame:[scrollView bounds]] autorelease];
		[helpView setEditable:NO];
		[helpView setSelectable:YES];
		[helpView setRichText:YES];
		[helpView setImportsGraphics:NO];
		[helpView setDrawsBackground:YES];
		[helpView setBackgroundColor:[NSColor textBackgroundColor]];
		[helpView setTextContainerInset:NSMakeSize(18, 16)];
		[helpView setAutoresizingMask:NSViewWidthSizable];
		[helpView setHorizontallyResizable:NO];
		[helpView setVerticallyResizable:YES];
		[helpView setUsesFindPanel:YES];
		[[helpView textContainer] setWidthTracksTextView:YES];
		[[helpView textContainer] setContainerSize:NSMakeSize(0, FLT_MAX)];
		[scrollView setDocumentView:helpView];
		[shortcutsHelpWindow setContentView:scrollView];
	}

	NSTextView *helpView = (NSTextView *)[(NSScrollView *)[shortcutsHelpWindow contentView] documentView];
	[[helpView textStorage] setAttributedString:text];
	[helpView setBackgroundColor:[NSColor textBackgroundColor]];
	[helpView scrollRangeToVisible:NSMakeRange(0, 0)];
	[shortcutsHelpWindow makeKeyAndOrderFront:self];
}

- (IBAction)showHelpDocument:(id)sender {
	NSString *path = nil;
	
	switch ([sender tag]) {
		case 1:		//shortcuts
			[self showKeyboardShortcuts];
			return;
		case 2:		//acknowledgments
			if (!path) path = [[NSBundle mainBundle] pathForResource:@"Acknowledgments" ofType:@"txt" inDirectory:nil];
			[[NSWorkspace sharedWorkspace] openURLs:[NSArray arrayWithObject:[NSURL fileURLWithPath:path]] withAppBundleIdentifier:@"com.apple.TextEdit"
											options:NSWorkspaceLaunchDefault additionalEventParamDescriptor:nil launchIdentifiers:NULL];
			break;
		case 3:		//product site
			[[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:NSLocalizedString(@"SiteURL", nil)]];
			break;
		case 4:		//development site
			[[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"https://github.com/ttscoff/nv/wiki"]];
			break;
        case 5:     //nvALT home
            [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"http://brettterpstra.com/project/nvalt/"]];
            break;
        case 6:     //ElasticThreads
            [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"http://elasticthreads.tumblr.com/nv"]];
            break;
        case 7:     //Brett Terpstra
            [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"http://brettterpstra.com"]];
            break;
		default:
			NSBeep();
	}
}

- (void)application:(NSApplication *)sender openFiles:(NSArray *)filenames {
	
	if (notationController)
		[notationController openFiles:filenames];
	else
		pathsToOpenOnLaunch = [filenames mutableCopyWithZone:nil];
	
	[NSApp replyToOpenOrPrint:[filenames count] ? NSApplicationDelegateReplySuccess : NSApplicationDelegateReplyFailure];
}

//- (void)applicationWillBecomeActive:(NSNotification *)aNotification {
//	
//	if (IsLeopardOrLater) {
//		SpaceSwitchingContext thisSpaceSwitchCtx;
//        if ([window windowNumber]!=-1) {
//            CurrentContextForWindowNumber([window windowNumber], &thisSpaceSwitchCtx);
//            
//        }
//		//what if the app is switched-to in another way? then the last-stored spaceSwitchCtx will cause us to return to the wrong app
//		//unfortunately this notification occurs only after NV has become the front process, but we can still verify the space number
//		
//		if ((thisSpaceSwitchCtx.userSpace != spaceSwitchCtx.userSpace) ||
//			(thisSpaceSwitchCtx.windowSpace != spaceSwitchCtx.windowSpace)) {
//			//forget the last space-switch info if it's effectively different from how we're switching into the app now
//			bzero(&spaceSwitchCtx, sizeof(SpaceSwitchingContext));
//		}
//	}
//}

- (void)applicationDidBecomeActive:(NSNotification *)aNotification {
	[notationController checkJournalExistence];
	
    if ([notationController currentNoteStorageFormat] != SingleDatabaseFormat)
		[notationController performSelector:@selector(synchronizeNotesFromDirectory) withObject:nil afterDelay:0.0];
	[notationController updateDateStringsIfNecessary];
}

- (void)applicationWillResignActive:(NSNotification *)aNotification {
	//sync note files when switching apps so user doesn't have to guess when they'll be updated
	[notationController synchronizeNoteChanges:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"ModTimersShouldReset" object:nil];
    
}

- (NSMenu *)applicationDockMenu:(NSApplication *)sender {
	static NSMenu *dockMenu = nil;
	if (!dockMenu) {
		dockMenu = [[NSMenu alloc] initWithTitle:@"NV Dock Menu"];
		[[dockMenu addItemWithTitle:NSLocalizedString(@"Add New Note from Clipboard", @"menu item title in dock menu")
							 action:@selector(paste:) keyEquivalent:@""] setTarget:notesTableView];
	}
	return dockMenu;
}

- (void)cancel:(id)sender {
	//fallback for when other views are hidden/removed during toolbar collapse
	[self cancelOperation:sender];
}

- (void)clearSearchFilterAndDeselect:(BOOL)deselect {
	[field setStringValue:@""];
	NSText *searchEditor = [field currentEditor];
	if ([searchEditor isKindOfClass:[NSText class]])
		[searchEditor setString:@""];
	typedStringIsCached = NO;
	[typedString release];
	typedString = nil;
	[self refreshVisibleSearchHighlights];
	
	if (deselect)
		[notesTableView deselectAll:nil];
	[notationController filterNotesFromString:@""];
	/* Refilter can restore a viewing location from the short filtered
	   list into the oldest end of the full list. Land at the top. */
	[notesTableView scrollRowToVisible:0];
	[[field cell] setShowsClearButton:NO];
}

- (void)cancelOperation:(id)sender {
	//simulate a search for nothing
	if ([window isKeyWindow]) {
		if (IsLionOrLater&&([textView textFinderIsVisible])) {
            [[NSNotificationCenter defaultCenter] postNotificationName:@"TextFinderShouldHide" object:self];
            return;
        }
		[self clearSearchFilterAndDeselect:YES];
		//was here
        [self setDualFieldIsVisible:YES];
        //		[self _expandToolbar];
		
		[field selectText:sender];
	}
}



- (BOOL)control:(NSControl *)control textView:(NSTextView *)aTextView doCommandBySelector:(SEL)command {
	if (control == (NSControl*)field) {
		
        self.isEditing=NO;
		//backwards-searching is slow enough as it is, so why not just check this first?
		if (command == @selector(deleteBackward:))
			return NO;
		
		if (command == @selector(moveDown:) || command == @selector(moveUp:) ||
			//catch shift-up/down selection behavior
			command == @selector(moveDownAndModifySelection:) ||
			command == @selector(moveUpAndModifySelection:) ||
			command == @selector(moveToBeginningOfDocumentAndModifySelection:) ||
			command == @selector(moveToEndOfDocumentAndModifySelection:)) {
			
			BOOL singleSelection = ([notesTableView numberOfRows] == 1 && [notesTableView numberOfSelectedRows] == 1);
			[notesTableView keyDown:[window currentEvent]];
			
			NSUInteger strLen = [[aTextView string] length];
			if (!singleSelection && [aTextView selectedRange].length != strLen) {
				[aTextView setSelectedRange:NSMakeRange(0, strLen)];
			}
			
			return YES;
		}
		
		if ((command == @selector(insertTab:) || command == @selector(insertTabIgnoringFieldEditor:))) {
			//[self setEmptyViewState:NO];
			if (![[aTextView string] length]) {
				return YES;
			}
			if (!currentNote && [notationController preferredSelectedNoteIndex] != NSNotFound && [prefsController autoCompleteSearches]) {
				//if the current note is deselected and re-searching would auto-complete this search, then allow tab to trigger it
				[self searchForString:[self fieldSearchString]];
				return YES;
			} else if ([textView isHidden]) {
				return YES;
			}
			
			[window makeFirstResponder:textView];
			
			//don't eat the tab!
			return NO;
		}
		if (command == @selector(moveToBeginningOfDocument:)) {
		    [notesTableView selectRowAndScroll:0];
		    return YES;
		}
		if (command == @selector(moveToEndOfDocument:)) {
		    [notesTableView selectRowAndScroll:[notesTableView numberOfRows]-1];
		    return YES;
		}
		
		if (command == @selector(moveToBeginningOfLine:) || command == @selector(moveToLeftEndOfLine:)) {
			[aTextView moveToBeginningOfDocument:nil];
			return YES;
		}
		if (command == @selector(moveToEndOfLine:) || command == @selector(moveToRightEndOfLine:)) {
			[aTextView moveToEndOfDocument:nil];
			return YES;
		}
		
		if (command == @selector(moveToBeginningOfLineAndModifySelection:) || command == @selector(moveToLeftEndOfLineAndModifySelection:)) {
			
			if ([aTextView respondsToSelector:@selector(moveToBeginningOfDocumentAndModifySelection:)]) {
				[(id)aTextView performSelector:@selector(moveToBeginningOfDocumentAndModifySelection:)];
				return YES;
			}
		}
		if (command == @selector(moveToEndOfLineAndModifySelection:) || command == @selector(moveToRightEndOfLineAndModifySelection:)) {
			if ([aTextView respondsToSelector:@selector(moveToEndOfDocumentAndModifySelection:)]) {
				[(id)aTextView performSelector:@selector(moveToEndOfDocumentAndModifySelection:)];
				return YES;
			}
		}
		
		//we should make these two commands work for linking editor as well
		if (command == @selector(deleteToMark:)) {
			[aTextView deleteWordBackward:nil];
			return YES;
		}
		if (command == @selector(noop:)) {
			//control-U is not set to anything by default, so we have to check the event itself for noops
			NSEvent *event = [window currentEvent];
			if ([event modifierFlags] & NSControlKeyMask) {
				if ([event firstCharacterIgnoringModifiers] == 'u') {
					//in 1.1.1 this deleted the entire line, like tcsh. this is more in-line with bash
					[aTextView deleteToBeginningOfLine:nil];
					return YES;
				}
			}
		}
		
	} else if (control == (NSControl*)notesTableView) {
		
		if (command == @selector(insertNewline:)) {
			//hit return in cell
            self.isEditing=NO;
			[window makeFirstResponder:textView];
			return YES;
		}
	} else if (control == [tagEditor tagField]) {
		if ((command == @selector(insertNewline:))||(command == @selector(insertTab:))) {
            if ([aTextView selectedRange].length>0) {
                NSString *fieldStr=[aTextView string];
                NSInteger len=fieldStr.length;
                if ((![fieldStr hasSuffix:@","])&&![fieldStr hasSuffix:@" "]) {
                    [aTextView insertText:@"," replacementRange:NSMakeRange(len, 0)];
                    len++;
                }
                [aTextView setSelectedRange:NSMakeRange(len, 0)];
                return YES;
            }
		}else {
            if ((command == @selector(deleteBackward:))||(command == @selector(deleteForward:))) {
                wasDeleting = YES;
            }
            return NO;
		}
	} else{
        
		NVLogInfo(@"%@/%@ got %@", [control description], [aTextView description], NSStringFromSelector(command));
        self.isEditing=NO;
    }
	
	return NO;
}

- (void)_setCurrentNote:(NoteObject*)aNote {
	//save range of old current note
	//we really only want to save the insertion point position if it's currently invisible
	//how do we test that?
	BOOL wasAutomatic = NO;
	NSRange currentRange = [textView selectedRangeWasAutomatic:&wasAutomatic];
	if (!wasAutomatic) [currentNote setSelectedRange:currentRange];
	
	//and the top line, unless the user was only looking around the matches of a search
	[self rememberScrollPositionOfCurrentNote];
	
	//regenerate content cache before switching to new note
	[currentNote updateContentCacheCStringIfNecessary];
	
	
	[currentNote release];
	currentNote = [aNote retain];
}

- (NoteObject*)selectedNoteObject {
	return currentNote;
}

- (void)rememberScrollPositionOfCurrentNote {
	//the line at the top of the view becomes the note's remembered position when the user moved it there;
	//while a search is on, the note has to be claimed first (see -noteBodyWasClaimed:)
	BOOL scrollWasAutomatic = NO;
	NSUInteger topCharIndex = [textView firstVisibleCharIndexWasAutomatic:&scrollWasAutomatic];
	if (!scrollGuarded && !scrollWasAutomatic)
		[currentNote setFirstVisibleCharIndex:topCharIndex];
}

- (void)noteBodyWasClaimed:(LinkingEditor*)editor {
	//a click or an edit in the body makes the current view the note's remembered position,
	//and from here on the user's own scrolling keeps updating it
	if (editor != textView || !currentNote)
		return;
	scrollGuarded = NO;
	[currentNote setFirstVisibleCharIndex:NVFirstVisibleCharIndex(textView)];
	[textView markScrollPositionAutomatic];
}

- (NSString*)fieldSearchString {
	NSString *typed = [self typedString];
	if (typed) return typed;
	
	if (!currentNote) return [field stringValue];
	
	return nil;
}

- (NSString*)typedString {
	if (typedStringIsCached)
		return typedString;
	
	return nil;
}

- (NSString*)searchStringForHighlighting {
	NSText *editor = [field currentEditor];
	NSString *fieldString = editor ? [editor string] : [field stringValue];
	NSRange selection = editor ? [editor selectedRange] : NSMakeRange(0, [fieldString length]);
	BOOL bodyFocused = textView && [window firstResponder] == textView;
	NSString *highlight = NVSearchHighlightQuery(bodyFocused, isFilteringFromTyping, typedStringIsCached,
												 editor != nil, selection, typedString, fieldString,
												 currentNote ? titleOfNote(currentNote) : nil);
	if (![highlight length])
		return nil;
	return NVHighlightStringByRemovingTagWords(highlight);
}

- (void)refreshVisibleSearchHighlights {
	if (!textView)
		return;
	NSString *query = [self searchStringForHighlighting];
	if (![query length]) {
		[textView discardSearchHighlights];
		//with no search on, scrolling counts again from wherever the view is now
		if (currentNote) {
			[textView markScrollPositionAutomatic];
			scrollGuarded = NO;
		}
		return;
	}
	if (![prefsController highlightSearchTerms]) {
		[textView discardSearchHighlights];
		return;
	}
	[textView removeSearchTermHighlights];
	NSArray *ranges = [textView highlightTermsTemporarily:query avoidHighlight:NO];
	if (!currentNote)
		return;
	//the search changed under the selected note: show the match nearest to the view, and treat the
	//scrolling that follows as looking around until the user clicks or types in the note
	if ([ranges count] && [notationController indexInFilteredListForNoteIdenticalTo:currentNote] != [notationController preferredSelectedNoteIndex]) {
		NVScrollToShowNearestRange(textView, ranges);
		[textView markScrollPositionAutomatic];
		scrollGuarded = YES;
	}
}

- (void)cacheTypedStringIfNecessary:(NSString*)aString {
	if (!typedStringIsCached) {
		[typedString release];
		typedString = [(aString ? aString : [field stringValue]) copy];
		typedStringIsCached = YES;
	}
}

//from fieldeditor
- (void)controlTextDidChange:(NSNotification *)aNotification {
    
	if ([aNotification object] == field) {
		typedStringIsCached = NO;
		isFilteringFromTyping = YES;
		
		NSTextView *fieldEditor = [[aNotification userInfo] objectForKey:@"NSFieldEditor"];
		NSString *fieldString = [fieldEditor string];
		
		BOOL didFilter = [notationController filterNotesFromString:fieldString];
		
		if ([fieldString length] > 0) {
//             [[NSNotificationCenter defaultCenter] postNotificationName:@"TextFindContextShouldReset" object:self];
			[field setSnapbackString:nil];
			
            
			NSUInteger preferredNoteIndex = [notationController preferredSelectedNoteIndex];
			
			//lastLengthReplaced depends on textView:shouldChangeTextInRange:replacementString: being sent before controlTextDidChange: runs
			if ([prefsController autoCompleteSearches] && preferredNoteIndex != NSNotFound && ([field lastLengthReplaced] > 0)) {
				
				[notesTableView selectRowAndScroll:preferredNoteIndex];
				
				if (didFilter) {
					//current selection may be at the same row, but note at that row may have changed
					[self displayContentsForNoteAtIndex:preferredNoteIndex];
				}
				
				NSAssert(currentNote != nil, @"currentNote must not--cannot--be nil!");
				
				NSRange typingRange = [fieldEditor selectedRange];
				
				//fill in the remaining characters of the title and select
				if ([field lastLengthReplaced] > 0 && typingRange.location < [titleOfNote(currentNote) length]) {
					
					[self cacheTypedStringIfNecessary:fieldString];
					
					NSAssert([fieldString isEqualToString:[fieldEditor string]], @"I don't think it makes sense for fieldString to change");
					
					NSString *remainingTitle = [titleOfNote(currentNote) substringFromIndex:typingRange.location];
					typingRange.length = [fieldString length] - typingRange.location;
					typingRange.length = MAX(typingRange.length, 0U);
					
					[fieldEditor replaceCharactersInRange:typingRange withString:remainingTitle];
					typingRange.length = [remainingTitle length];
					[fieldEditor setSelectedRange:typingRange];
				}
				
			} else {
				//auto-complete is off, search string doesn't prefix any title, or part of the search string is being removed
				goto selectNothing;
			}
		} else {
			//selecting nothing; nothing typed
		selectNothing:
			isFilteringFromTyping = NO;
			[notesTableView deselectAll:nil];
			
			//reloadData could have already de-selected us, and hence this notification would not be sent from -deselectAll:
			[self processChangedSelectionForTable:notesTableView];
		}
		
		isFilteringFromTyping = NO;
		[self refreshVisibleSearchHighlights];
	}
}

- (void)tableViewSelectionIsChanging:(NSNotification *)aNotification {
	
    if (IsLionOrLater) {
        [[NSNotificationCenter defaultCenter] postNotificationName:@"TextFindContextShouldReset" object:self];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:@"ModTimersShouldReset" object:nil];
    
	BOOL allowMultipleSelection = NO;
	NSEvent *event = [window currentEvent];
    
	NSEventType type = [event type];
	/* Down-arrow from the search field posts this before the new row exists.
	   An empty selection here is the gap between rows. Treating it as "no
	   note" clears the body, and turning multiple selection off to put it
	   back can drop the row that was just shown. The did-change notification
	   is the one that lands on a note. */
	if (type != NSLeftMouseDragged && type != NSLeftMouseDown)
		return;

	//do not allow drag-selections unless a modifier is pressed
	NSUInteger flags = [event modifierFlags];
	if ((flags & NSShiftKeyMask) || (flags & NSCommandKeyMask))
		allowMultipleSelection = YES;
	
	if (allowMultipleSelection != [notesTableView allowsMultipleSelection]) {
		//we may need to hack some hidden NSTableView instance variables to improve mid-drag flags-changing
		//NSLog(@"set allows mult: %d", allowMultipleSelection);
		
		[notesTableView setAllowsMultipleSelection:allowMultipleSelection];
		
		//we need this because dragging a selection back to the same note will nto trigger a selectionDidChange notification
		[self performSelector:@selector(setTableAllowsMultipleSelection) withObject:nil afterDelay:0];
	}
    
	if ([window firstResponder] != notesTableView) {
		//occasionally changing multiple selection ability in-between selecting multiple items causes total deselection
		[window makeFirstResponder:notesTableView];
	}
	
	[self processChangedSelectionForTable:[aNotification object]];
}

- (void)setTableAllowsMultipleSelection {
	[notesTableView setAllowsMultipleSelection:YES];
	//NSLog(@"allow mult: %d", [notesTableView allowsMultipleSelection]);
	//[textView setNeedsDisplay:YES];
}

- (void)tableViewSelectionDidChange:(NSNotification *)aNotification {
    if (IsLionOrLater) {
        [[NSNotificationCenter defaultCenter] postNotificationName:@"TextFindContextShouldUpdate" object:self];
    }
    self.isEditing = NO;
	NSEventType type = [[window currentEvent] type];
	if (type != NSKeyDown && type != NSKeyUp) {
		[self performSelector:@selector(setTableAllowsMultipleSelection) withObject:nil afterDelay:0];
	}
	
	[self processChangedSelectionForTable:[aNotification object]];
}

- (void)processChangedSelectionForTable:(NSTableView*)table {
	NSInteger selectedRow = [table selectedRow];
	NSInteger numberSelected = [table numberOfSelectedRows];
	
	NSTextView *fieldEditor = (NSTextView*)[field currentEditor];
	
	if (table == (NSTableView*)notesTableView) {
		
		if (selectedRow > -1 && numberSelected == 1) {
			//if it is uncached, cache the typed string only if we are selecting a note
			
			[self cacheTypedStringIfNecessary:[fieldEditor string]];
			
			//add snapback-button here?
			if (!isFilteringFromTyping && !isCreatingANote)
				[field setSnapbackString:typedString];
			
			if ([self displayContentsForNoteAtIndex:(NSUInteger)selectedRow]) {
				
				[[field cell] setShowsClearButton:YES];
				
				//there doesn't seem to be any situation in which a note will be selected
				//while the user is typing and auto-completion is disabled, so should be OK
                
				if (!isFilteringFromTyping) {
                    //	if ([toolbar isVisible]) {
                    if ([self dualFieldIsVisible]) {
						//the field keeps the text the user typed to find this note, so the search they were
						//running stays in view; after an auto-completion that means the typed prefix, not
						//the completed title. The note's title shows in the list.
						NSString *typed = typedString ? typedString : @"";
						if (fieldEditor) {
							if (![[fieldEditor string] isEqualToString:typed]) {
								[fieldEditor setString:typed];
								[fieldEditor setSelectedRange:NSMakeRange([typed length], 0)];
							}
						} else if (![[field stringValue] isEqualToString:typed]) {
							[field setStringValue:typed];
						}
					} else {
						[window setTitle:titleOfNote(currentNote)];
					}
					[self refreshVisibleSearchHighlights];
				}
			}
			return;
		}
	} else { //tags
#if 0
		if (numberSelected == 1)
			[notationController filterNotesFromLabelAtIndex:selectedRow];
		else if (numberSelected > 1)
			[notationController filterNotesFromLabelIndexSet:[table selectedRowIndexes]];
#endif
	}
	
	if (!isFilteringFromTyping) {
		if (currentNote) {
			//selected nothing and something is currently selected
			
			[self _setCurrentNote:nil];
			[self refreshBacklinks];
			[field setShowsDocumentIcon:NO];
			
			if (typedStringIsCached) {
				//restore the un-selected state, but only if something had been first selected to cause that state to be saved
				[field setStringValue:typedString];
			}
			[textView setString:@""];
			[textView redisplayAfterNoteChange];
			[self refreshEditorShareButton];
		}
		//[self _expandToolbar];
        [self setDualFieldIsVisible:YES];
        [mainView setNeedsDisplay:YES];
		if (!currentNote) {
			if (selectedRow == -1 && (!fieldEditor || [window firstResponder] != fieldEditor)) {
				//don't select the field if we're already there
				[window makeFirstResponder:field];
				fieldEditor = (NSTextView*)[field currentEditor];
			}
			if (fieldEditor && [fieldEditor selectedRange].length)
				[fieldEditor setSelectedRange:NSMakeRange([[fieldEditor string] length], 0)];
			
			
			//remove snapback-button from dual field here?
			[field setSnapbackString:nil];
			
			if (!numberSelected && savedSelectedNotes) {
				//savedSelectedNotes needs to be empty after de-selecting all notes,
				//to ensure that any delayed list-resorting does not re-select savedSelectedNotes
                
				[savedSelectedNotes release];
				savedSelectedNotes = nil;
			}
		}
	}
	[self setEmptyViewState:currentNote == nil];
	[field setShowsDocumentIcon:currentNote != nil];
	[[field cell] setShowsClearButton:currentNote != nil || [[field stringValue] length]];
}


- (BOOL)setNoteIfNecessary{
    if (currentNote==nil) {
        [notesTableView selectRowAndScroll:0];
        return (currentNote!=nil);
    }
    return YES;
}

- (void)setEmptyViewState:(BOOL)state {
    //return;
	
	//int numberSelected = [notesTableView numberOfSelectedRows];
	//BOOL enable = /*numberSelected != 1;*/ state;
    
	[self postTextUpdate];
    [self updateWordCount:![prefsController showWordCount]];
	[textView setHidden:state];
	[editorStatusView setHidden:!state];
	
	if (state) {
        [[NSNotificationCenter defaultCenter] postNotificationName:@"TextFinderShouldHide" object:self];
		[editorStatusView setLabelStatus:[notesTableView numberOfSelectedRows]];
        if ([notesSubview isCollapsed]) {
            [self toggleCollapse:self];
        }
	}
}

- (BOOL)displayContentsForNoteAtIndex:(NSUInteger)noteIndex {
	NoteObject *note = [notationController noteObjectAtFilteredIndex:noteIndex];
	if (note == currentNote) {
		/* The body is already this note. A clip left in the previous note's
		   tail stays blank until the note changes, so correct that here. */
		NVRevealNoteTextIfScrolledPastIt(textView);
		return NO;
	}

	[self setEmptyViewState:NO];
	[field setShowsDocumentIcon:YES];
	
	//actually load the new note
	[self _setCurrentNote:note];
	
	NSRange noteSelectionRange = [currentNote lastSelectedRange];
	
	if (noteSelectionRange.location == NSNotFound ||
		NSMaxRange(noteSelectionRange) > [[note contentString] length]) {
		//revert to the top; selection is invalid
		noteSelectionRange = NSMakeRange(0,0);
	}
	
	//[textView beginInhibitingUpdates];
	//scroll to the top first in the old note body if necessary, because the text will (or really ought to) have already been laid-out
	//if ([textView visibleRect].origin.y > 0)
	//	[textView scrollRangeToVisible:NSMakeRange(0,0)];
	
	if (![textView didRenderFully]) {
		//NSLog(@"redisplay because last note was too long to finish before we switched");
		[textView setNeedsDisplayInRect:[textView visibleRect] avoidAdditionalLayout:YES];
	}
	
	//restore string
	[[textView textStorage] setAttributedString:[note contentString]];
	NVLayOutEntireNote(textView);
	[self postTextUpdate];
	[self updateWordCount:(![prefsController showWordCount])];
	//[textView setAutomaticallySelectedRange:NSMakeRange(0,0)];
	
	// The search that found this note stays marked across notes.
	// Focusing the note body clears it.
	[textView removeSearchTermHighlights];
	NSString *highlightString = [self searchStringForHighlighting];
	NSArray *foundRanges = nil;
	if (highlightString)
		foundRanges = [textView highlightTermsTemporarily:highlightString avoidHighlight:![prefsController highlightSearchTerms]];
	//matches in the body only count when the note was not reached by typing its title
	if (![foundRanges count] || (unsigned)noteIndex == [notationController preferredSelectedNoteIndex])
		foundRanges = nil;
	
	//scroll, then select: the note comes back to the line it was left at (or to its selection when it has
	//none), then, while a search is on, moves the least distance that shows the nearest match. A bare caret
	//goes on that match, the one on screen. The selection is set last and without moving the view, so the
	//saved position is what stays on screen.
	if (!NVScrollCharIndexToTop(textView, [note firstVisibleCharIndex]))
		NVScrollRangeIntoView(textView, noteSelectionRange);
	NSRange shownMatch = NVScrollToShowNearestRange(textView, foundRanges);
	if (!noteSelectionRange.length && shownMatch.location != NSNotFound)
		noteSelectionRange = shownMatch;
	NVRevealNoteTextIfScrolledPastIt(textView);
	[textView setAutomaticallySelectedRange:noteSelectionRange];
	[textView markScrollPositionAutomatic];
	//looking around the matches is not remembered until the user clicks or types in the note;
	//a note reached by typing its title, or one with no match in its body, is not being looked around
	scrollGuarded = foundRanges != nil;
	[textView redisplayAfterNoteChange];
	
	//NSString *words = noteIndex != [notationController preferredSelectedNoteIndex] ? typedString : nil;
	//[textView setFutureSelectionRange:noteSelectionRange highlightingWords:words];
	
        [self updateRTL];
	[self refreshEditorShareButton];
	[self refreshBacklinks];
        
	return YES;
}

//from linkingeditor
- (void)textDidChange:(NSNotification *)aNotification {
	id textObject = [aNotification object];
    //[self resetModTimers];
	if (textObject == textView) {
		[currentNote setContentString:[textView textStorage]];
		if (currentNote && [prefsController trackBacklinks])
			[notationController scheduleBacklinkEditForNote:currentNote];
		[self postTextUpdate];
		[self updateWordCount:(![prefsController showWordCount])];
		[self refreshEditorShareButton];
        if (IsLionOrLater) {
            [[NSNotificationCenter defaultCenter] postNotificationName:@"TextFindContextShouldUpdate" object:self];
        }
	}
    
    
}

- (void)textViewDidChangeSelection:(NSNotification *)notification {
	if ([notification object] != textView)
		return;
	[self refreshEditorShareButton];
	[previewController scrollPreviewToEditIfSynced];
}

- (void)textDidBeginEditing:(NSNotification *)aNotification {
	if ([aNotification object] == textView) {
		[textView discardSearchHighlights];
	    [self createNoteIfNecessary];
	}/*else if ([aNotification object] == notesTableView) {
      NVLogInfo(@"ntv tdbe2");
      }*/
}

- (BOOL)textShouldBeginEditing:(NSText *)aTextObject {
    if (IsLionOrLater) {
        if (aTextObject==textView) {
            [[NSNotificationCenter defaultCenter]postNotificationName:@"TextFindContextShouldNoteChanges" object:nil];
            
        }else{
            
            NVLogInfo(@"not textview should begin with to:%@",[aTextObject description]);
        }
    }
    return YES;
    
}

/*
 - (void)controlTextDidBeginEditing:(NSNotification *)aNotification{
 NVLogInfo(@"controltextdidbegin");
 }
*/
- (void)textDidEndEditing:(NSNotification *)aNotification {
	if ([aNotification object] == textView) {
		//save last selection range for currentNote?
		//[currentNote setSelectedRange:[textView selectedRange]];
		
		//we need to set this here as we could return to searching before changing notes
		//and the next time the note would change would be when searching had triggered it
		//which would be too late
		[currentNote updateContentCacheCStringIfNecessary];
	}
}

- (NSMenu *)textView:(NSTextView *)view menu:(NSMenu *)menu forEvent:(NSEvent *)event atIndex:(NSUInteger)charIndex {
    //    NSLog(@"textview menu for event");
	NSInteger idx;
	if ((idx = [menu indexOfItemWithTarget:nil andAction:@selector(_removeLinkFromMenu:)]) > -1)
		[menu removeItemAtIndex:idx];
	if ((idx = [menu indexOfItemWithTarget:nil andAction:@selector(orderFrontLinkPanel:)]) > -1)
		[menu removeItemAtIndex:idx];
	/* AppKit's Open Link item calls clickedOnLink:, which does nothing while
	   URLs are not clickable. Point it at an action that always opens. */
	if (charIndex != NSNotFound && [view respondsToSelector:@selector(nv_openLinkFromMenu:)] &&
		(idx = [menu indexOfItemWithTarget:nil andAction:@selector(_openLinkFromMenu:)]) > -1) {
		NSMenuItem *openItem = [menu itemAtIndex:idx];
		[openItem setTarget:view];
		[openItem setAction:@selector(nv_openLinkFromMenu:)];
		[openItem setRepresentedObject:[NSNumber numberWithUnsignedInteger:charIndex]];
	}
	return menu;
}

- (NSArray *)textView:(NSTextView *)aTextView completions:(NSArray *)words
  forPartialWordRange:(NSRange)charRange indexOfSelectedItem:(NSInteger *)anIndex {
	NSString *document = [aTextView string];
	if (aTextView == textView && charRange.location != NSNotFound && NSMaxRange(charRange) <= [document length]) {
		NVLinkCompletionContext context = NVLinkCompletionContextAtLocation(document, NSMaxRange(charRange));
		if (context.kind != NVLinkCompletionNone && NSEqualRanges(context.range, charRange)) {
			NSArray *identifiers = NVLinkCompletionCandidates(document, context.kind, [document substringWithRange:charRange]);
			if (anIndex)
				*anIndex = [identifiers count] ? 0 : NSNotFound;
			return identifiers;
		}
	}
	NSArray *noteTitles = [notationController noteTitlesPrefixedByString:[document substringWithRange:charRange] indexOfSelectedItem:anIndex];
	return noteTitles;
}


- (IBAction)fieldAction:(id)sender {
	
	[self createNoteIfNecessary];
	[window makeFirstResponder:textView];
	
}

- (NSUndoManager *)windowWillReturnUndoManager:(NSWindow *)sender {
	
	if ([sender firstResponder] == textView) {
		if ((floor(NSAppKitVersionNumber) > NSAppKitVersionNumber10_3) && currentNote) {
			NVLogWarning(@"windowWillReturnUndoManager should not be called when textView is first responder on Tiger or higher");
		}
		
		NSUndoManager *undoMan = [self undoManagerForTextView:textView];
		if (undoMan)
			return undoMan;
	}
	return windowUndoManager;
}

- (NSUndoManager *)undoManagerForTextView:(NSTextView *)aTextView {
    if (aTextView == textView && currentNote)
		return [currentNote undoManager];
    
    return nil;
}

- (NoteObject*)createNoteIfNecessary {
    
    if (!currentNote) {
		//this assertion not yet valid until labels list changes notes list
		NSAssert([notesTableView numberOfSelectedRows] != 1, @"cannot create a note when one is already selected");
		
		[textView setTypingAttributes:[prefsController noteBodyAttributes]];
		[textView setFont:[prefsController noteBodyFont]];
		
		isCreatingANote = YES;
		NSString *title = [[field stringValue] length] ? [field stringValue] : NSLocalizedString(@"Untitled Note", @"Title of a nameless note");
		NSAttributedString *attributedContents = [textView textStorage] ? [textView textStorage] : [[[NSAttributedString alloc] initWithString:@"" attributes:
																									 [prefsController noteBodyAttributes]] autorelease];
		NoteObject *note = [[[NoteObject alloc] initWithNoteBody:attributedContents title:title delegate:notationController
														  format:[notationController currentNoteStorageFormat] labels:nil] autorelease];
		[notationController addNewNote:note];
		
		isCreatingANote = NO;
		return note;
    }
    
    return currentNote;
}


- (void)restoreListStateUsingPreferences {
	//to be invoked after loading a notationcontroller
	
	NSString *searchString = [prefsController lastSearchString];
	if ([searchString length])
		[self searchForString:searchString];
	else
		[notationController refilterNotes];
    
	CFUUIDBytes bytes = [prefsController UUIDBytesOfLastSelectedNote];
	NSUInteger idx = [self revealNote:[notationController noteForUUIDBytes:&bytes] options:NVDoNotChangeScrollPosition];
	//scroll using saved scrollbar position
	[notesTableView scrollRowToVisible:NSNotFound == idx ? 0 : idx withVerticalOffset:[prefsController scrollOffsetOfLastSelectedNote]];
	//and put the note body back exactly where it was at quit; the note's own remembered position is not touched
	if (idx != NSNotFound && currentNote && NVScrollCharIndexToTop(textView, [prefsController topCharIndexOfLastSelectedNote]))
		[textView markScrollPositionAutomatic];
}

- (NSUInteger)revealNote:(NoteObject*)note options:(NSUInteger)opts {
	if (note) {
		NSUInteger selectedNoteIndex = [notationController indexInFilteredListForNoteIdenticalTo:note];
		
		if (selectedNoteIndex == NSNotFound) {
			NVLogInfo(@"Note was not visible--showing all notes and trying again");
			[self clearSearchFilterAndDeselect:NO];
			
			selectedNoteIndex = [notationController indexInFilteredListForNoteIdenticalTo:note];
		}
		
		if (selectedNoteIndex != NSNotFound) {
			if (opts & NVDoNotChangeScrollPosition) { //select the note only
				[notesTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:selectedNoteIndex] byExtendingSelection:NO];
			} else {
				[notesTableView selectRowAndScroll:selectedNoteIndex];
			}
		}
		
		if (opts & NVEditNoteToReveal) {
			[window makeFirstResponder:textView];
		}
		if (opts & NVOrderFrontWindow) {
			//for external url-handling, often the app will already have been brought to the foreground
			if (![NSApp isActive]) {
				if (IsLeopardOrLater)
//                CurrentContextForWindowNumber([window windowNumber], &spaceSwitchCtx);
				[NSApp activateIgnoringOtherApps:YES];
			}
			if (![window isKeyWindow])
				[window makeKeyAndOrderFront:nil];
		}
		return selectedNoteIndex;
	} else {
		[notesTableView deselectAll:self];
		return NSNotFound;
	}
}

- (void)notation:(NotationController*)notation revealNote:(NoteObject*)note options:(NSUInteger)opts {
	[self revealNote:note options:opts];
}

- (void)notation:(NotationController*)notation revealNotes:(NSArray*)notes {
	
	NSIndexSet *indexes = [notation indexesOfNotes:notes];
	if ([notes count] != [indexes count]) {
		[self cancelOperation:nil];
		
		indexes = [notation indexesOfNotes:notes];
	}
	if ([indexes count]) {
		[notesTableView selectRowIndexes:indexes byExtendingSelection:NO];
		[notesTableView scrollRowToVisible:[indexes firstIndex]];
	}
}

- (void)searchForString:(NSString*)string {
	
	if (string) {
		
		//problem: this won't work when the toolbar (and consequently the searchfield) is hidden;
		//and neither will the controlTextDidChange implementation
		//[self _expandToolbar];
		
        [self setDualFieldIsVisible:YES];
        [mainView setNeedsDisplay:YES];
		[window makeFirstResponder:field];
		NSTextView* fieldEditor = (NSTextView*)[field currentEditor];
		NSRange fullRange = NSMakeRange(0, [[fieldEditor string] length]);
		if ([fieldEditor shouldChangeTextInRange:fullRange replacementString:string]) {
			[fieldEditor replaceCharactersInRange:fullRange withString:string];
			[fieldEditor didChangeText];
		} else {
			NVLogWarning(@"I shouldn't change text?");
		}
	}
}

- (void)bookmarksController:(BookmarksController*)controller restoreNoteBookmark:(NoteBookmark*)aBookmark inBackground:(BOOL)inBG {
	if (aBookmark) {
		[self searchForString:[aBookmark searchString]];
		[self revealNote:[aBookmark noteObject] options:!inBG ? NVOrderFrontWindow : 0];
	}
}

- (NSSize)windowWillResize:(NSWindow *)window toSize:(NSSize)proposedFrameSize {
	if ([prefsController horizontalLayout]) {
		[notesTableView makeFirstPreviouslyVisibleRowVisibleIfNecessary];
	}
	return proposedFrameSize;
}
/*
 - (void)_expandToolbar {
 if (![toolbar isVisible]) {
 [window setTitle:@"Notation"];
 if (currentNote)
 [field setStringValue:titleOfNote(currentNote)];
 [toolbar setVisible:YES];
 //[window toggleToolbarShown:nil];
 //	if (![splitView isDragging])
 //[[splitView subviewAtPosition:0] setDimension:100.0];
 //[[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"ToolbarHidden"];
 }
 //if ([[splitView subviewAtPosition:0] isCollapsed])
 //	[[splitView subviewAtPosition:0] expand];
 
 }
 
 - (void)_collapseToolbar {
 if ([toolbar isVisible]) {
 //	if (currentNote)
 //		[window setTitle:titleOfNote(currentNote)];
 //		[window toggleToolbarShown:nil];
 
 [toolbar setVisible:NO];
 //[[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"ToolbarHidden"];
 }
 }
 */

- (void)tableViewColumnDidResize:(NSNotification *)aNotification {
	NoteAttributeColumn *col = [[aNotification userInfo] objectForKey:@"NSTableColumn"];
	if ([[col identifier] isEqualToString:NoteTitleColumnString]) {
		[notationController regeneratePreviewsForColumn:col visibleFilteredRows:[notesTableView rowsInRect:[notesTableView visibleRect]] forceUpdate:NO];
		
	 	[NSObject cancelPreviousPerformRequestsWithTarget:notesTableView selector:@selector(reloadDataIfNotEditing) object:nil];
		[notesTableView performSelector:@selector(reloadDataIfNotEditing) withObject:nil afterDelay:0.0];
	}
}


//the notationcontroller must call notationListShouldChange: first
//if it's going to do something that could mess up the tableview's field eidtor
- (BOOL)notationListShouldChange:(NotationController*)someNotation {
	
	if (someNotation == notationController) {
		if ([notesTableView currentEditor] || [notesTableView nv_tagEditingRow] >= 0)
			return NO;
	}
	
	return YES;
}

- (void)notationListMightChange:(NotationController*)someNotation {
	
	if (!isFilteringFromTyping) {
		if (someNotation == notationController) {
			//deal with one notation at a time
			
			if ([notesTableView numberOfSelectedRows] > 0) {
				NSIndexSet *indexSet = [notesTableView selectedRowIndexes];
                
				[savedSelectedNotes release];
				savedSelectedNotes = [[someNotation notesAtIndexes:indexSet] retain];
			}
			
			listUpdateViewCtx = [notesTableView viewingLocation];
		}
	}
}

- (void)notationListDidChange:(NotationController*)someNotation {
	
	if (someNotation == notationController) {
		//deal with one notation at a time
        
		[notesTableView reloadData];
		//[notesTableView noteNumberOfRowsChanged];
		
		if (!isFilteringFromTyping) {
			if (savedSelectedNotes) {
				NSIndexSet *indexes = [someNotation indexesOfNotes:savedSelectedNotes];
				[savedSelectedNotes release];
				savedSelectedNotes = nil;
				
				[notesTableView selectRowIndexes:indexes byExtendingSelection:NO];
			}
			
			[notesTableView setViewingLocation:listUpdateViewCtx];
		}
	}
}

- (void)titleUpdatedForNote:(NoteObject*)aNoteObject {
    if (aNoteObject == currentNote) {
        //	if ([toolbar isVisible]) {
        if ([self dualFieldIsVisible]) {
			//only replace a title that was auto-completed into the field, never the text the user typed
			if (!typedStringIsCached || ![[field stringValue] isEqualToString:typedString])
				[field setStringValue:titleOfNote(currentNote)];
		} else {
			[window setTitle:titleOfNote(currentNote)];
		}
    }
	[[prefsController bookmarksController] updateBookmarksUI];
	[self refreshBacklinks];
}

- (BOOL)isComposingInNote:(NoteObject *)note {
	return note == currentNote && [textView hasMarkedText];
}

- (void)contentsUpdatedForNote:(NoteObject*)aNoteObject {
	if (aNoteObject == currentNote) {
		NSString *shown = [textView string];
		NSString *stored = [[aNoteObject contentString] string];
		/* A save is scanned back from the notes folder a few seconds after
		   typing stops. Pushing the same text into the editor clears the
		   spell-check marks and flashes the note. */
		if (shown && stored && [shown isEqualToString:stored])
			return;
		NSArray *selRanges=[textView selectedRanges];
		[[textView textStorage] setAttributedString:[aNoteObject contentString]];
		NVLayOutEntireNote(textView);
		NVRevealNoteTextIfScrolledPastIt(textView);
		[textView redisplayAfterNoteChange];
        if (![selRanges isEqualToArray:[textView selectedRanges]]) {
            NSRange testEnd=[[selRanges lastObject] rangeValue];
            NSUInteger test=testEnd.location+testEnd.length;
            
            if (test<=[textView string].length) {
                [textView setSelectedRanges:selRanges];
            }
        }
		[self postTextUpdate];
		[self updateWordCount:(![prefsController showWordCount])];
	}
}

- (void)rowShouldUpdate:(NSInteger)affectedRow {
	NSRect rowRect = [notesTableView rectOfRow:affectedRow];
	NSRect visibleRect = [notesTableView visibleRect];
	
	if (NSContainsRect(visibleRect, rowRect) || NSIntersectsRect(visibleRect, rowRect)) {
		[notesTableView setNeedsDisplayInRect:rowRect];
	}
}

- (void)syncSessionsChangedVisibleStatus:(NSNotification*)aNotification {
	SyncSessionController *syncSessionController = [aNotification object];
	if ([syncSessionController hasErrors]) {
		[titleBarButton setStatusIconType:AlertIcon];
	} else if ([syncSessionController hasRunningSessions]) {
		[titleBarButton setStatusIconType:SynchronizingIcon];
	} else {
		[titleBarButton setStatusIconType: [[NSUserDefaults standardUserDefaults] boolForKey:@"ShowSyncMenu"] ? DownArrowIcon : NoIcon ];
	}
	/* Showing or hiding the icon changes how wide the search field can be. */
	[self alignSearchFieldWithEditor];
}


- (IBAction)fixFileEncoding:(id)sender {
	if (currentNote) {
		[notationController synchronizeNoteChanges:nil];
		
		[[EncodingsManager sharedManager] showPanelForNote:currentNote];
	}
}


- (void)windowDidResignKey:(NSNotification *)notification{
    [[NSNotificationCenter defaultCenter] postNotificationName:@"ModTimersShouldReset" object:nil];    
}

- (void)windowWillClose:(NSNotification *)aNotification {
    if ([aNotification object] == shortcutsHelpWindow) {
        [shortcutsHelpWindow autorelease];
        shortcutsHelpWindow = nil;
        return;
    }
    
    //	[self resetModTimers];
    [[NSNotificationCenter defaultCenter] postNotificationName:@"ModTimersShouldReset" object:nil];
    if ([prefsController quitWhenClosingWindow]){
		[NSApp terminate:nil];
    }
}

- (void)_finishSyncWait {
	//always post to next runloop to ensure that a sleep-delay response invocation, if one is also queued, runs before this one
	//if the app quits before the sleep-delay response posts, then obviously sleep will be delayed by quite a bit
	[self performSelector:@selector(syncWaitQuit:) withObject:nil afterDelay:0];
}

- (IBAction)syncWaitQuit:(id)sender {
	//need this variable to allow overriding the wait
	waitedForUncommittedChanges = YES;
	NSString *errMsg = [[notationController syncSessionController] changeCommittingErrorMessage];
	if ([errMsg length]) NSRunAlertPanel(NSLocalizedString(@"Changes could not be uploaded.", nil), errMsg, @"Quit", nil, nil);
	
	[NSApp terminate:nil];
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
	//if a sync session is still running, then wait for it to finish before sending terminatereply
	//otherwise, if there are unsynced notes to send, then push them right now and wait until session is no longer running
	//use waitForUncommitedChangesWithTarget:selector: and provide a callback to send NSTerminateNow
	
	InvocationRecorder *invRecorder = [InvocationRecorder invocationRecorder];
	[[invRecorder prepareWithInvocationTarget:self] _finishSyncWait];
	
	if (!waitedForUncommittedChanges &&
		[[notationController syncSessionController] waitForUncommitedChangesWithInvocation:[invRecorder invocation]]) {
		
		[[NSApp windows] makeObjectsPerformSelector:@selector(orderOut:) withObject:nil];
		[syncWaitPanel center];
		[syncWaitPanel makeKeyAndOrderFront:nil];
		[syncWaitSpinner startAnimation:nil];
		//use NSTerminateCancel instead of NSTerminateLater because we need the runloop functioning in order to receive start/stop sync notifications
		return NSTerminateCancel;
	}
	return NSTerminateNow;
}

- (void)applicationWillTerminate:(NSNotification *)aNotification {
	if (notationController) {
		//only save the state if the notation instance has actually loaded; i.e., don't save last-selected-note if we quit from a PW dialog
		BOOL wasAutomatic = NO;
		NSRange currentRange = [textView selectedRangeWasAutomatic:&wasAutomatic];
		if (!wasAutomatic) [currentNote setSelectedRange:currentRange];
		
		[self rememberScrollPositionOfCurrentNote];
		
		[currentNote updateContentCacheCStringIfNecessary];
		
		[prefsController setLastSearchString:[self fieldSearchString] selectedNote:currentNote
					scrollOffsetForTableView:notesTableView sender:self];
		[prefsController setTopCharIndexOfLastSelectedNote:currentNote ? NVFirstVisibleCharIndex(textView) : NSNotFound];
		
		[prefsController saveCurrentBookmarksFromSender:self];
	}
	
	[[NSApp windows] makeObjectsPerformSelector:@selector(close)];
	[notationController stopFileNotifications];
	
	//wait for syncing to finish, showing a progress bar
	
    if ([notationController flushAllNoteChanges])
		[notationController closeJournal];
	else
		NVLogError(@"Could not flush database, so not removing journal");
	
    [prefsController synchronize];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter]removeObserver:self];
    [[NSDistributedNotificationCenter defaultCenter] removeObserver:self];
    [fsMenuItem release];
    [mainView release];
    [dualFieldView release];
    [wordCounter release];
	[editorShareButton removeFromSuperview];
	[editorShareButton release];
	[editorSharePicker release];
    [splitView release];
	[backlinkSplit release];
	[backlinkStrip release];
    [splitSubview release];
    [notesSubview release];
    [notesScrollView release];
    [textScrollView release];
    [previewController release];
    [noteGraphController setDelegate:nil];
    [noteGraphController release];
	[windowUndoManager release];
	[dividerShader release];
	[sparkleController release];
	[[NSStatusBar systemStatusBar] removeStatusItem:statusItem];
    [statusItem release];
    [statBarMenu release];
	[self postTextUpdate];
	
	[super dealloc];
}

- (IBAction)showPreferencesWindow:(id)sender {
	[prefsWindowController showWindow:sender];
}


- (IBAction)makeActiveAndShowWindow:(id)sender{
    [self makeActiveAndShowWindowByFocusingControlField:NO andForcingActivation:YES];
}

- (IBAction)bringFocusToControlField:(id)sender {
    //For ElasticThreads' fullscreen mode use this if/else otherwise uncomment the expand toolbar

    [self focusControlField:sender activate:YES];
}

- (void)focusControlField:(id)sender activate:(BOOL)shouldActivate{
    [self makeActiveAndShowWindowByFocusingControlField:YES andForcingActivation:shouldActivate];
}

- (IBAction)toggleNVActivation:(id)sender {

    if ([NSApp isActive] && [window isMainWindow]&&[window isVisible]) {
        [NSApp hide:sender];
        return;
    }
    [self focusControlField:sender activate:YES];
}

- (void)makeActiveAndShowWindowByFocusingControlField:(BOOL)focus andForcingActivation:(BOOL)activate{

    if (focus) {
        if ([notesSubview isCollapsed]) {
            [self toggleCollapse:self];
        }else if (![self dualFieldIsVisible]){
            [self setDualFieldIsVisible:YES];
        }
    }

    CGFloat delay=0.0f;
    if (activate&&![NSApp isActive]) {
        delay=0.03f;
        [NSApp activateIgnoringOtherApps:YES];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (focus) {
            [field selectText:nil];
        }

        [self setEmptyViewState:currentNote == nil];
        self.isEditing = NO;
        if (!window.isMainWindow||!window.isVisible) {
            [window makeKeyAndOrderFront:nil];
        }
    });
}

- (NSWindow*)window {
	return window;
}



#pragma mark SplitView Delegate methods

static BOOL nvSearchFieldAligning = NO;
static const CGFloat NVEditorShareButtonWidth = 28.0;
static const CGFloat NVEditorShareButtonGap = 6.0;
static const CGFloat NVEditorShareButtonEdge = 6.0;

static void NVRemoveSuperviewConstraintsOnView(NSView *view) {
	NSView *superview = [view superview];
	if (!superview)
		return;
	NSArray *existing = [[superview constraints] copy];
	NSUInteger i;
	for (i = 0; i < [existing count]; i++) {
		NSLayoutConstraint *constraint = [existing objectAtIndex:i];
		if ([constraint firstItem] == view || [constraint secondItem] == view)
			[superview removeConstraint:constraint];
	}
	[existing release];
}

/* A required width constraint captured when the window was created keeps that
   width across later resizes. Point any such constraint at the width we want. */
static void NVRetargetWidthConstraints(NSView *view, CGFloat desiredWidth) {
	NSView *owner = view;
	while (owner) {
		NSArray *existing = [[owner constraints] copy];
		NSUInteger i;
		for (i = 0; i < [existing count]; i++) {
			NSLayoutConstraint *constraint = [existing objectAtIndex:i];
			if ([constraint firstItem] == view && [constraint secondItem] == nil &&
				[constraint firstAttribute] == NSLayoutAttributeWidth &&
				fabs([constraint constant] - desiredWidth) > 0.5)
				[constraint setConstant:desiredWidth];
		}
		[existing release];
		owner = [owner superview];
	}
}

/* The titlebar and the views behind it can stay at the width from when the
   window was created and clip the search field. Stretch the ones that start
   at the left edge, outermost first so a child is not clipped by its parent. */
static void NVStretchFullBleedAncestors(NSView *view, CGFloat targetWidth) {
	NSMutableArray *chain = [NSMutableArray array];
	NSView *ancestor = view;
	while (ancestor) {
		[chain addObject:ancestor];
		ancestor = [ancestor superview];
	}
	NSInteger i;
	for (i = (NSInteger)[chain count] - 1; i >= 0; i--) {
		NSView *item = [chain objectAtIndex:(NSUInteger)i];
		NSRect frame = [item frame];
		CGFloat width = NVFullBleedWidth(NSMinX(frame), NSWidth(frame), targetWidth);
		if (fabs(width - NSWidth(frame)) <= 0.5)
			continue;
		frame.size.width = width;
		NVRetargetWidthConstraints(item, width);
		[item setFrame:frame];
		NVRetargetWidthConstraints(item, width);
	}
}

- (void)refreshEditorShareButton {
	if (!editorShareButton)
		return;
	NSString *body = textView ? [textView string] : @"";
	NSRange selection = textView ? [textView selectedRange] : NSMakeRange(0, 0);
	BOOL hasSelection = selection.length > 0 && selection.location != NSNotFound && NSMaxRange(selection) <= [body length];
	[editorShareButton setEnabled:NVEditorShareText(body, selection) != nil];
	[editorShareButton setToolTip:hasSelection ? @"Share Selection" : @"Share Note"];
}

- (NSButton *)makeEditorShareButton {
	if (editorShareButton)
		return editorShareButton;
	editorShareButton = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, NVEditorShareButtonWidth, 22)];
	[editorShareButton setBordered:NO];
	[editorShareButton setButtonType:NSButtonTypeMomentaryPushIn];
	[editorShareButton setImagePosition:NSImageOnly];
	[editorShareButton setImage:[NSImage imageNamed:NSImageNameShareTemplate]];
	[[editorShareButton cell] setImageScaling:NSImageScaleProportionallyDown];
	[editorShareButton setTarget:self];
	[editorShareButton setAction:@selector(shareEditorNote:)];
	[editorShareButton setAutoresizingMask:NSViewNotSizable];
	[self refreshEditorShareButton];
	return editorShareButton;
}

- (void)placeEditorShareButtonInView:(NSView *)host frameInWindow:(NSRect)desired {
	NSButton *button = [self makeEditorShareButton];
	if ([button superview] != host) {
		[button retain];
		[button removeFromSuperview];
		[host addSubview:button];
		[button release];
	}
	NVRemoveSuperviewConstraintsOnView(button);
	[button setTranslatesAutoresizingMaskIntoConstraints:YES];
	NSRect frame = [host convertRect:desired fromView:nil];
	frame.origin.x = round(frame.origin.x);
	frame.origin.y = round(frame.origin.y);
	frame.size.width = round(NSWidth(frame));
	frame.size.height = round(NSHeight(frame));
	NVRetargetWidthConstraints(button, NSWidth(frame));
	[button setFrame:frame];
	/* Stick to the right edge. A fixed origin is what left the button behind
	   when the titlebar grew. */
	[button setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
	NVRetargetWidthConstraints(button, NSWidth(frame));
}

- (void)placeSyncStatusButtonInTitlebar:(NSView *)titlebar frameInWindow:(NSRect)desired {
	if (!titleBarButton || !titlebar)
		return;
	[titleBarButton retain];
	[titleBarButton removeFromSuperview];
	[titlebar addSubview:titleBarButton];
	[titleBarButton release];
	NVRemoveSuperviewConstraintsOnView(titleBarButton);
	[titleBarButton setTranslatesAutoresizingMaskIntoConstraints:YES];
	NSRect frame = [titlebar convertRect:desired fromView:nil];
	frame.origin.x = round(frame.origin.x);
	frame.origin.y = round(frame.origin.y);
	frame.size.width = round(NSWidth(frame));
	frame.size.height = round(NSHeight(frame));
	[titleBarButton setFrame:frame];
	/* Keep the icon against the share button as the titlebar grows. */
	[titleBarButton setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
}

- (IBAction)shareEditorNote:(id)sender {
	NSString *item = NVEditorShareText(textView ? [textView string] : @"",
									   textView ? [textView selectedRange] : NSMakeRange(0, 0));
	if (![item length] || !editorShareButton)
		return;
	[editorSharePicker release];
	editorSharePicker = [[NSSharingServicePicker alloc] initWithItems:[NSArray arrayWithObject:item]];
	[editorSharePicker setDelegate:self];
	[editorSharePicker showRelativeToRect:[editorShareButton bounds] ofView:editorShareButton preferredEdge:NSMinYEdge];
}

- (void)sharingServicePicker:(NSSharingServicePicker *)sharingServicePicker didChooseSharingService:(NSSharingService *)service {
	if (sharingServicePicker == editorSharePicker) {
		[editorSharePicker release];
		editorSharePicker = nil;
	}
}

- (void)alignSearchFieldWithEditor {
	if (nvSearchFieldAligning || !field || !splitView || !notesSubview || !window)
		return;
	NSView *container = [field superview];
	NSView *titlebar = [[window standardWindowButton:NSWindowCloseButton] superview];
	if (!container || !titlebar || [container window] != window || [notesSubview window] != window)
		return;
	if (NSHeight([container bounds]) < 1.0)
		return;
	// Old fullscreen mode hosts the field in the content view, not the titlebar.
	if (dualFieldView && [container superview] == dualFieldView) {
		NSRect hostInWindow = [dualFieldView convertRect:[dualFieldView bounds] toView:nil];
		NSRect containerInWindow = [container convertRect:[container bounds] toView:nil];
		if (NSHeight(containerInWindow) < 1.0)
			return;
		nvSearchFieldAligning = YES;
		CGFloat buttonLeft = NSMaxX(hostInWindow) - NVEditorShareButtonEdge - NVEditorShareButtonWidth;
		NSRect fieldDesired = containerInWindow;
		fieldDesired.size.width = buttonLeft - NVEditorShareButtonGap - NSMinX(fieldDesired);
		if (NSWidth(fieldDesired) < 1.0)
			fieldDesired.size.width = 1.0;
		NSRect containerFrame = [dualFieldView convertRect:fieldDesired fromView:nil];
		containerFrame.origin.x = round(containerFrame.origin.x);
		containerFrame.origin.y = round(containerFrame.origin.y);
		containerFrame.size.width = round(NSWidth(containerFrame));
		containerFrame.size.height = round(NSHeight(containerFrame));
		[container setFrame:containerFrame];
		NSRect fieldFrame = [field frame];
		fieldFrame.origin.x = 0.0;
		fieldFrame.size.width = NSWidth([container bounds]);
		[field setFrame:fieldFrame];
		[self placeEditorShareButtonInView:dualFieldView frameInWindow:NSMakeRect(buttonLeft, NSMinY(containerInWindow), NVEditorShareButtonWidth, NSHeight(containerInWindow))];
		nvSearchFieldAligning = NO;
		return;
	}

	NSRect titlebarInWindow = [titlebar convertRect:[titlebar bounds] toView:nil];
	CGFloat right = NSMaxX(titlebarInWindow);
	CGFloat leftLimit = NSMinX(titlebarInWindow);
	NSView *content = [window contentView];
	CGFloat contentMaxX = right;
	if (content) {
		NSRect contentInWindow = [content convertRect:[content bounds] toView:nil];
		contentMaxX = NSMaxX(contentInWindow);
		leftLimit = MAX(leftLimit, NSMinX(contentInWindow));
	}
	/* The titlebar and the content view can both keep the width from when the
	   window was created. The window frame is already the new width. */
	NSRect frameOnScreen = [window frame];
	NSRect contentOnScreen = [window contentRectForFrameRect:frameOnScreen];
	NSRect windowContentInWindow = [window convertRectFromScreen:contentOnScreen];
	CGFloat windowMaxX = NSMaxX(windowContentInWindow);
	right = NVSearchFieldRightEdge(right, contentMaxX, windowMaxX);
	if (windowMaxX >= 1.0)
		NVStretchFullBleedAncestors(titlebar, windowMaxX);
	right -= NVEditorShareButtonEdge;
	CGFloat shareButtonRight = right;
	right -= NVEditorShareButtonWidth + NVEditorShareButtonGap;
	/* The sync icon used to be pinned from the close button, which now lands
	   it on the search field's clear button. Park it in the gap instead. */
	BOOL syncStatusVisible = titleBarButton && [titleBarButton isEnabled] && [titleBarButton window] == window;
	right -= NVSearchFieldSyncStatusInset(syncStatusVisible);
	CGFloat left = leftLimit;
	NSButton *zoomButton = [window standardWindowButton:NSWindowZoomButton];
	if (zoomButton && [zoomButton superview]) {
		NSRect zoomInWindow = [[zoomButton superview] convertRect:[zoomButton frame] toView:nil];
		CGFloat minLeft = ceil(NSMaxX(zoomInWindow) + 8.0);
		if (minLeft > left && minLeft < right)
			left = minLeft;
	}
	/* Both layouts start just after the title. The notes column is not part of this
	   measurement, so a tiled or narrow window cannot pull the field over the list.
	   The measured string is narrower than the drawn title, so the extra gap keeps
	   the field off the last letter. */
	if ([[window title] length]) {
		NSFont *titleFont = [NSFont titleBarFontOfSize:0.0];
		NSSize titleSize = [[window title] sizeWithAttributes:[NSDictionary dictionaryWithObject:titleFont forKey:NSFontAttributeName]];
		left += ceil(titleSize.width) + 36.0;
	}
	left = round(left);
	/* Keep the right edge on the window even when the title leaves little room. */
	if (right - left < 50.0)
		left = MAX(leftLimit, right - 50.0);
	if (right - left < 1.0)
		return;

	/* Match the traffic-light row so later titlebar layout leaves the field where it is. */
	CGFloat fieldHeight = NSHeight([container bounds]);
	CGFloat y = NSMinY(titlebarInWindow);
	NSButton *closeButton = [window standardWindowButton:NSWindowCloseButton];
	if (closeButton && [closeButton superview]) {
		NSRect closeInWindow = [[closeButton superview] convertRect:[closeButton frame] toView:nil];
		y = NSMidY(closeInWindow) - (fieldHeight / 2.0);
	}
	y = round(y);

	NSRect shareDesired = NSMakeRect(shareButtonRight - NVEditorShareButtonWidth, y, NVEditorShareButtonWidth, fieldHeight);
	NSRect syncDesired = syncStatusVisible ? NVSyncStatusButtonFrame(right, y, fieldHeight) : NSZeroRect;
	NSRect containerInWindow = [container convertRect:[container bounds] toView:nil];
	NSRect shareInWindow = editorShareButton ? [editorShareButton convertRect:[editorShareButton bounds] toView:nil] : NSZeroRect;
	BOOL sharePinned = editorShareButton && [editorShareButton superview] == titlebar
		&& fabs(NSMinX(shareInWindow) - NSMinX(shareDesired)) <= 0.5
		&& fabs(NSMaxX(shareInWindow) - NSMaxX(shareDesired)) <= 0.5
		&& fabs(NSMinY(shareInWindow) - y) <= 0.5;
	NSRect syncInWindow = (syncStatusVisible && [titleBarButton superview]) ? [titleBarButton convertRect:[titleBarButton bounds] toView:nil] : NSZeroRect;
	BOOL syncPinned = !syncStatusVisible
		|| (fabs(NSMinX(syncInWindow) - NSMinX(syncDesired)) <= 0.5
			&& fabs(NSMinY(syncInWindow) - NSMinY(syncDesired)) <= 0.5
			&& fabs(NSWidth(syncInWindow) - NSWidth(syncDesired)) <= 0.5);
	BOOL alreadyPinned = [container superview] == titlebar
		&& fabs(NSMinX(containerInWindow) - left) <= 0.5
		&& fabs(NSMaxX(containerInWindow) - right) <= 0.5
		&& fabs(NSMinY(containerInWindow) - y) <= 0.5
		&& fabs(NSMinX([field frame])) <= 0.5
		&& fabs(NSWidth([field frame]) - NSWidth([container bounds])) <= 0.5
		&& sharePinned
		&& syncPinned;
	if (alreadyPinned)
		return;

	nvSearchFieldAligning = YES;
	if ([window respondsToSelector:@selector(setTitleVisibility:)])
		[window setTitleVisibility:NSWindowTitleVisible];
	// The toolbar item slot cannot start left of the title. Host the field in the
	// titlebar so it can start just after the title in either layout.
	if ([container superview] != titlebar) {
		[container retain];
		if (dualFieldItem && [dualFieldItem view] == container) {
			NSView *placeholder = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 0, NSHeight(containerInWindow))] autorelease];
			[dualFieldItem setMinSize:NSMakeSize(0, NSHeight(containerInWindow))];
			[dualFieldItem setMaxSize:NSMakeSize(0, NSHeight(containerInWindow))];
			[dualFieldItem setView:placeholder];
		}
		[container removeFromSuperview];
		[titlebar addSubview:container];
		[container release];
	}
	/* The titlebar's width constraint keeps the creation width. Retarget it,
	   then let the field grow with the titlebar instead of pinning that width. */
	NVRemoveSuperviewConstraintsOnView(container);
	[container setTranslatesAutoresizingMaskIntoConstraints:YES];

	NSRect desired = NSMakeRect(left, y, right - left, fieldHeight);
	NSRect frame = [titlebar convertRect:desired fromView:nil];
	frame.origin.x = round(frame.origin.x);
	frame.origin.y = round(frame.origin.y);
	frame.size.width = round(NSWidth(frame));
	NVRetargetWidthConstraints(container, NSWidth(frame));
	[container setFrame:frame];
	[container setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
	NVRetargetWidthConstraints(container, NSWidth(frame));

	NSRect fieldFrame = [field frame];
	fieldFrame.origin.x = 0.0;
	fieldFrame.size.width = NSWidth([container bounds]);
	[field setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
	[field setFrame:fieldFrame];
	[container setNeedsDisplay:YES];
	NSTextView *editor = (NSTextView *)[field currentEditor];
	NSCell *searchCell = [field cell];
	/* Nib load can lay this out before DualField swaps in DualFieldCell. */
	if ([editor isKindOfClass:[NSTextView class]] && [searchCell respondsToSelector:@selector(textAreaForBounds:)])
		[editor setFrame:[(id)searchCell textAreaForBounds:[field bounds]]];
	[self placeEditorShareButtonInView:titlebar frameInWindow:shareDesired];
	if (syncStatusVisible)
		[self placeSyncStatusButtonInTitlebar:titlebar frameInWindow:syncDesired];
	nvSearchFieldAligning = NO;
}

- (void)alignSearchFieldWithEditorAfterLayout {
	if (nvSearchFieldAligning)
		return;
	[NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(alignSearchFieldWithEditor) object:nil];
	[self performSelector:@selector(alignSearchFieldWithEditor) withObject:nil afterDelay:0 inModes:[NSArray arrayWithObject:NSRunLoopCommonModes]];
}

- (void)windowDidLayout:(NSNotification *)notification {
	[self alignSearchFieldWithEditor];
	/* Titlebar layout can run after this and put the field back. Align once more after it. */
	[self alignSearchFieldWithEditorAfterLayout];
}

- (void)windowDidResize:(NSNotification *)notification {
	/* A tiled resize updates the content view before the titlebar view, and
	   does not always send windowDidLayout. Align from the resize itself. */
	[self alignSearchFieldWithEditor];
	[self alignSearchFieldWithEditorAfterLayout];
}

- (void)windowDidEndLiveResize:(NSNotification *)notification {
	[self alignSearchFieldWithEditor];
	[self alignSearchFieldWithEditorAfterLayout];
}

- (void)clampBacklinkStripHeight {
	RBSplitSubview *pane;
	BOOL collapsed;
	CGFloat paneHeight;
	CGFloat open;
	if (!backlinkSplit)
		return;
	pane = [backlinkSplit subviewAtPosition:1];
	if (!pane)
		return;
	if (!backlinkStripShown) {
		[backlinkSplit setDividerThickness:0];
		[pane setMinDimension:0 andMaxDimension:0];
		[pane setDimension:0];
		[backlinkStrip setHidden:YES];
		[backlinkSplit adjustSubviews];
		return;
	}
	[backlinkStrip setHidden:NO];
	[backlinkSplit setDividerThickness:kSplitViewExpandedDividerThickness];
	collapsed = [[NSUserDefaults standardUserDefaults] boolForKey:@"BacklinksStripCollapsed"];
	paneHeight = NSHeight([backlinkSplit frame]);
	if (collapsed) {
		[pane setMinDimension:NVBacklinkHeaderHeight andMaxDimension:NVBacklinkHeaderHeight];
		[pane setDimension:NVBacklinkHeaderHeight];
	} else {
		open = NVBacklinkClampedStripHeight(backlinkOpenHeight, paneHeight, NO);
		[pane setMinDimension:NVBacklinkHeaderHeight andMaxDimension:MAX(NVBacklinkHeaderHeight, paneHeight - NVBacklinkBodyMinimum)];
		[pane setDimension:open];
	}
	[backlinkSplit adjustSubviews];
}

- (void)rememberOpenBacklinkStripHeight:(CGFloat)dim {
	if (dim + 0.5 < NVBacklinkHeaderHeight)
		return;
	backlinkOpenHeight = dim;
	[[NSUserDefaults standardUserDefaults] setFloat:dim forKey:@"BacklinksStripHeight"];
}

- (void)installNoteGraphMenuItem {
	NSMenu *viewMenu = [[[NSApp mainMenu] itemWithTag:VIEW_MENU_ID] submenu];
	if (!viewMenu)
		return;
	if ([viewMenu indexOfItemWithTarget:self andAction:@selector(toggleNoteGraph:)] != -1)
		return;
	NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Toggle Note Graph", @"View menu item to show or hide the Note Graph window")
												  action:@selector(toggleNoteGraph:)
										   keyEquivalent:@"g"];
	[item setKeyEquivalentModifierMask:(NSEventModifierFlagControl | NSEventModifierFlagCommand)];
	[item setTarget:self];
	NSInteger previewIdx = [viewMenu indexOfItemWithTarget:notesTableView andAction:@selector(toggleNoteBodyPreviews:)];
	if (previewIdx != -1) {
		[viewMenu insertItem:item atIndex:previewIdx + 1];
	} else {
		[viewMenu addItem:item];
	}
	[item release];
}

- (IBAction)toggleNoteGraph:(id)sender {
	(void)sender;
	if (!noteGraphController) {
		noteGraphController = [[NoteGraphController alloc] init];
		[noteGraphController setDelegate:(id<NoteGraphControllerDelegate>)self];
	}
	[noteGraphController toggleWindow:self];
	if ([noteGraphController isVisible]) {
		[self refreshNoteGraph];
	}
}

- (void)refreshNoteGraph {
	if (!noteGraphController || ![noteGraphController isVisible])
		return;
	if (![prefsController trackBacklinks]) {
		[noteGraphController showDisabled];
		return;
	}
	if (!currentNote) {
		[noteGraphController showNoSelection];
		return;
	}
	if ([notationController backlinksRebuilding]) {
		[noteGraphController showIndexing];
		return;
	}
	[noteGraphController showGraph:[notationController noteGraphForNote:currentNote] title:titleOfNote(currentNote)];
}

- (void)refreshBacklinks {
	BOOL collapsed = [[NSUserDefaults standardUserDefaults] boolForKey:@"BacklinksStripCollapsed"];
	NSArray *rows = nil;
	[self refreshNoteGraph];
	if (![prefsController trackBacklinks]) {
		backlinkStripShown = NO;
		[self clampBacklinkStripHeight];
		return;
	}
	if (currentNote && notationController && ![notationController backlinksRebuilding])
		rows = [notationController backlinkRowsForNote:currentNote];
	if (![rows count]) {
		backlinkStripShown = NO;
		[self clampBacklinkStripHeight];
		return;
	}
	backlinkStripShown = YES;
	[backlinkStrip showRows:rows status:nil count:[rows count] collapsed:collapsed];
	[self clampBacklinkStripHeight];
}

- (void)backlinkStrip:(BacklinkStripView *)strip changedCollapsed:(BOOL)collapsed height:(CGFloat)height {
	[[NSUserDefaults standardUserDefaults] setBool:collapsed forKey:@"BacklinksStripCollapsed"];
	if (!collapsed && height > NVBacklinkHeaderHeight) {
		backlinkOpenHeight = height;
		[[NSUserDefaults standardUserDefaults] setFloat:height forKey:@"BacklinksStripHeight"];
	}
	[self clampBacklinkStripHeight];
	[self refreshBacklinks];
}

- (void)openBacklinkNoteID:(NSString *)noteID {
	NoteObject *note = nil;
	NSUInteger i;
	NSArray *notes = [notationController notes];
	for (i = 0; i < [notes count]; i++) {
		if ([NVBacklinkIDForUUIDBytes(*[(NoteObject *)[notes objectAtIndex:i] uniqueNoteIDBytes]) isEqualToString:noteID]) {
			note = [notes objectAtIndex:i];
			break;
		}
	}
	if (!note)
		return;
	if (currentNote)
		[field pushFollowedLink:[[[NoteBookmark alloc] initWithNoteObject:currentNote searchString:[self fieldSearchString]] autorelease]];
	[self revealNote:note options:NVDefaultReveal];
}

- (void)backlinkStrip:(BacklinkStripView *)strip openNoteID:(NSString *)noteID {
	(void)strip;
	[self openBacklinkNoteID:noteID];
}

- (void)noteGraphController:(NoteGraphController *)controller openNoteID:(NSString *)noteID {
	(void)controller;
	[self openBacklinkNoteID:noteID];
}

- (void)didAdjustSubviews:(RBSplitView*)sender {
	if (sender == splitView) {
		[self alignSearchFieldWithEditor];
		[self alignSearchFieldWithEditorAfterLayout];
	} else if (sender == backlinkSplit && [sender isDragging]) {
		[self rememberOpenBacklinkStripHeight:[[backlinkSplit subviewAtPosition:1] dimension]];
	}
}

- (void)splitView:(RBSplitView*)sender wasResizedFrom:(CGFloat)oldDimension to:(CGFloat)newDimension {
	if (sender == backlinkSplit) {
		BOOL collapsed;
		if (!backlinkStripShown) {
			[self clampBacklinkStripHeight];
			return;
		}
		collapsed = [[NSUserDefaults standardUserDefaults] boolForKey:@"BacklinksStripCollapsed"];
		CGFloat dim = [[backlinkSplit subviewAtPosition:1] dimension];
		CGFloat preferred = backlinkOpenHeight > 0.0 ? backlinkOpenHeight : NVBacklinkDefaultStripHeight();
		/* The live dimension is still the previous height. A short pane squeezes
		   the strip after this returns; that squeeze is not the saved height. */
		if (!collapsed && dim + 0.5 >= preferred)
			[self rememberOpenBacklinkStripHeight:dim];
		[self clampBacklinkStripHeight];
		return;
	}
	if (sender == splitView) {
		[sender adjustSubviewsExcepting:notesSubview];
		CGFloat splitSize = [sender isVertical] ? NSWidth([sender frame]) : NSHeight([sender frame]);
		CGFloat clamped = NVClampedListDimension([notesSubview dimension], splitSize, NVListBodyMinimumDimension);
		if (fabs(clamped - [notesSubview dimension]) > 0.5) {
			[notesSubview setDimension:clamped];
			[sender adjustSubviews];
		}
		[self clampBacklinkStripHeight];
	}
}

- (BOOL)splitView:(RBSplitView*)sender shouldHandleEvent:(NSEvent*)theEvent inDivider:(NSUInteger)divider
	  betweenView:(RBSplitSubview*)leading andView:(RBSplitSubview*)trailing {
	if (sender != splitView)
		return YES;
	//if upon the first mousedown, the top selected index is visible, snap to it when resizing
	[notesTableView noteFirstVisibleRow];
	if ([theEvent clickCount]>1) {
        if ((currentNote)||([notesSubview isCollapsed])){
            [self toggleCollapse:sender];
        }
		return NO;
	}
	return YES;
}

//mail.app-like resizing behavior wrt item selections
- (void)willAdjustSubviews:(RBSplitView*)sender {
	if (sender != splitView)
		return;
	//problem: don't do this if the horizontal splitview is being resized; in horizontal layout, only do this when resizing the window
	if (![prefsController horizontalLayout]) {
		[notesTableView makeFirstPreviouslyVisibleRowVisibleIfNecessary];
	}
}

- (BOOL)splitView:(RBSplitView*)sender shouldResizeWindowForDivider:(NSUInteger)divider
	  betweenView:(RBSplitSubview*)leading andView:(RBSplitSubview*)trailing willGrow:(BOOL)grow {
    
	if ([sender isDragging]) {
		BOOL toolbarVisible  = [self dualFieldIsVisible];
        //		NSPoint mouse = [sender convertPoint:[[window currentEvent] locationInWindow] fromView:nil];
        //        CGFloat mouseDim = mouse.y;
        //        if ([splitView isVertical]) {
        //            mouseDim = mouse.x - 50.0;
        //        }
		if (!toolbarVisible && grow&&([notesSubview dimension]>80.3f)) {
            //                [self setDualFieldIsVisible:YES];
            
			if ([window firstResponder] == window) {
				//if dualfield had first responder previously, it might need to be restored
				//if it had been removed from the view hierarchy due to hiding the toolbar
				[field selectText:sender];
			}
		}
	}
    
	return NO;
}

- (void)applyWindowChrome {
	if (nvApplyingWindowChrome || !window)
		return;
	nvApplyingWindowChrome = YES;
	NSColor *chrome = NVWindowChromeColor();
	BOOL themedWindow = [[[NVThemeManager sharedManager] currentEditorTheme] windowBackgroundColor] != nil;
	[window setTitlebarAppearsTransparent:YES];
	[window setTitlebarSeparatorStyle:NSTitlebarSeparatorStyleNone];
	[window setToolbarStyle:NSWindowToolbarStyleUnified];
	[toolbar setShowsBaselineSeparator:NO];
	[window setBackgroundColor:chrome];
	if (mainView)
		[mainView setBackgroundColor:chrome];
	NSAppearance *appearance = nil;
	if (themedWindow && chrome)
		appearance = [NSAppearance appearanceNamed:(NVThemeColorIsLight(chrome) ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua)];
	if ([window appearance] != appearance && (!appearance || ![[window appearance] isEqual:appearance]))
		[window setAppearance:appearance];
	nvApplyingWindowChrome = NO;
}

- (void)refreshListEditorDivider {
	[self applyWindowChrome];
	if (notesScrollView && notesSubview)
		[notesScrollView setFrame:[notesSubview bounds]];
	if (textScrollView && [textScrollView superview])
		[textScrollView setFrame:[[textScrollView superview] bounds]];
	if (splitView)
		[splitView setNeedsDisplay:YES];
}

- (NSRect)splitView:(RBSplitView*)sender willDrawDividerInRect:(NSRect)dividerRect betweenView:(RBSplitSubview*)leading
			andView:(RBSplitSubview*)trailing withProposedRect:(NSRect)imageRect {
	NSColor *fill = NVWindowChromeColor();
	if (fill) {
		[fill setFill];
		NSRectFillUsingOperation(dividerRect, NSCompositingOperationSourceOver);
	}
	return NSZeroRect;
}

- (NSUInteger)splitView:(RBSplitView*)sender dividerForPoint:(NSPoint)point inSubview:(RBSplitSubview*)subview {
	//if ([(AugmentedScrollView*)[notesTableView enclosingScrollView] shouldDragWithPoint:point sender:sender]) {
	//	return 0;       // [firstSplit position], which we assume to be zero
	//}
	return NSNotFound;
}

- (BOOL)splitView:(RBSplitView*)sender canCollapse:(RBSplitSubview*)subview {
	if (sender != splitView)
		return NO;
	if ([sender subviewAtPosition:0] == subview) {
		return currentNote != nil;
		//this is the list view; let it collapse in horizontal layout when a note is being edited
		//return [prefsController horizontalLayout] && currentNote != nil;
	}
	return NO;
}


- (void)splitView:(RBSplitView*)sender willCollapse:(RBSplitSubview*)subview{
    if (sender != splitView)
        return;
    if(!splitViewIsChangingLayout){
        [self setDualFieldIsVisible:NO];
        if ([self isInFullScreen]) {
            [sender setMustAdjust];
        }
    }
}

- (void)splitView:(RBSplitView*)sender didCollapse:(RBSplitSubview*)subview{
    if (sender != splitView)
        return;
    if(!splitViewIsChangingLayout){
        if (subview == notesSubview)
            [notesScrollView setHidden:YES];
        [splitView setDividerThickness: kSplitViewCollapsedDividerThickness];
        [window makeFirstResponder:textView];
        [splitView adjustSubviews];
        [mainView setNeedsDisplay:YES];
    }
}

- (void)splitView:(RBSplitView*)sender willExpand:(RBSplitSubview*)subview{
    if (sender != splitView)
        return;
    if(!splitViewIsChangingLayout){
        [self setDualFieldIsVisible:YES];
        if ([self isInFullScreen]) {
            [sender setMustAdjust];
        }
    }
}


- (void)splitView:(RBSplitView*)sender didExpand:(RBSplitSubview*)subview{
    if (sender != splitView)
        return;
    if(!splitViewIsChangingLayout){
        if (subview == notesSubview)
            [notesScrollView setHidden:NO];
        [splitView setDividerThickness:kSplitViewExpandedDividerThickness];
        [splitView adjustSubviews];
        [mainView setNeedsDisplay:YES];
    }
}


#pragma mark nvALT methods

/* The stacked list breaks the title and summary with a newline. The side-by-side
   list keeps them on one line and marks the summary with a color. A theme has to
   dim that same span, or the summary is drawn in the title color. */
static NSUInteger NVListPreviewStart(NSAttributedString *text) {
	NSUInteger length = [text length];
	if (!length)
		return NSNotFound;
	NSRange lineBreak = [[text string] rangeOfString:@"\n"];
	if (lineBreak.location != NSNotFound && lineBreak.location > 0 && lineBreak.location < length)
		return lineBreak.location;
	NSUInteger index = 0;
	while (index < length) {
		NSRange effective = NSMakeRange(0, 0);
		id color = [text attribute:NSForegroundColorAttributeName atIndex:index longestEffectiveRange:&effective inRange:NSMakeRange(0, length)];
		if (color && effective.location > 0)
			return effective.location;
		if (NSMaxRange(effective) <= index)
			break;
		index = NSMaxRange(effective);
	}
	return NSNotFound;
}

- (void)tableView:(NSTableView *)aTableView willDisplayCell:(id)aCell forTableColumn:(NSTableColumn *)aTableColumn row:(NSInteger)rowIndex {
    if (aTableView==notesTableView) {
        NVEditorTheme *listTheme = [[NVThemeManager sharedManager] currentEditorTheme];
        /* Stacked layout paints its own selection. Leaving the cell highlighted
           makes it draw the system accent over that fill. */
        BOOL rowIsSelected = [aCell isHighlighted] || [notesTableView isRowSelected:rowIndex];
        if (rowIsSelected && [notesTableView selectionHighlightStyle] == NSTableViewSelectionHighlightStyleNone)
            [aCell setHighlighted:NO];
        BOOL rowIsFocused = ([window firstResponder]==notesTableView)||(isEditing&&([notesTableView editedRow]==rowIndex))||([notesTableView nv_tagEditingRow]==rowIndex);
        NSColor *rowColor = foregrndColor;
        if (listTheme) {
            if (rowIsSelected)
                rowColor = rowIsFocused ? [listTheme listSelectionForegroundColor] : [listTheme listInactiveSelectionForegroundColor];
            else
                rowColor = [listTheme listForegroundColor] ?: foregrndColor;
        } else if (rowIsSelected) {
            if (rowIsFocused) {
                [aCell setTextColor:[NSColor whiteColor]];
                return;
            }
            [aCell setTextColor:NVUnfocusedSelectionTextColor([notesTableView backgroundColor])];
            return;
        }
        if (!rowColor)
            rowColor = foregrndColor;
        /* Read the summary color before setTextColor can fill the title in. */
        NSAttributedString *shown = [aCell attributedStringValue];
        [aCell setTextColor:rowColor];
        if (listTheme && rowColor && [shown length]) {
            NSMutableAttributedString *colored = [shown mutableCopy];
            NSUInteger previewStart = rowIsSelected ? NSNotFound : NVListPreviewStart(colored);
            if (previewStart == NSNotFound || previewStart >= [colored length]) {
                [colored addAttribute:NSForegroundColorAttributeName value:rowColor range:NSMakeRange(0, [colored length])];
            } else {
                [colored addAttribute:NSForegroundColorAttributeName value:rowColor range:NSMakeRange(0, previewStart)];
                NSColor *previewColor = [[listTheme listBackgroundColor] blendedColorWithFraction:0.45 ofColor:rowColor] ?: rowColor;
                [colored addAttribute:NSForegroundColorAttributeName value:previewColor range:NSMakeRange(previewStart, [colored length] - previewStart)];
            }
            [aCell setAttributedStringValue:colored];
            [colored release];
        }
    }
}

- (NSMenu *)statBarMenu{
	return statBarMenu;
}



#pragma mark multitagging

- (NSArray *)commonLabelsForNotesAtIndexes:(NSIndexSet *)selDexes{
	NSArray *retArray =[NSArray array];
    
	NSEnumerator *noteEnum = [[[notationController notesAtIndexes:selDexes] objectEnumerator] retain];
	NoteObject *aNote;
	aNote = [noteEnum nextObject];
	NSString *existTags = labelsOfNote(aNote);
	if (existTags&&(existTags.length>0)) {
        NSMutableSet *commonTags = [NSMutableSet new];
        
        [commonTags addObjectsFromArray:[existTags labelCompatibleWords]];
		while (((aNote = [noteEnum nextObject]))&&([commonTags count]>0)) {
			existTags = labelsOfNote(aNote);
			if (!existTags||(existTags.length==0)) {
				[commonTags removeAllObjects];
				break;
            }else{
				NSArray *tagArray = [existTags labelCompatibleWords];
                if (tagArray&&([tagArray count]>0)) {
                    NSSet *tagsForNote =[NSSet setWithArray:tagArray];
                    if ([commonTags intersectsSet:tagsForNote]) {
                        [commonTags intersectSet:tagsForNote];
                    }else {
                        [commonTags removeAllObjects];
                        break;
                    }
                }else {
                    [commonTags removeAllObjects];
                    break;
                }
			}
		}
		if (commonTags&&([commonTags count]>0)) {
			retArray = [NSArray arrayWithArray:[commonTags allObjects]];
		}
        [commonTags release];
	}
	[noteEnum release];
	return retArray;
}

- (IBAction)multiTag:(id)sender {
	[tagEditor commitTokens:sender];
}

- (void)releaseTagEditor:(NSNotification *)note{
    TagEditingManager *editor = tagEditor;
    tagEditor = nil;
    [editor release];
}

#pragma mark splitview/toolbar management

- (void)setDualFieldInToolbar {
	NSView *dualSV = [field superview];
	[dualFieldView removeFromSuperviewWithoutNeedingDisplay];
	[dualSV removeFromSuperviewWithoutNeedingDisplay];
	[dualFieldView release];
	dualFieldItem = [[NSToolbarItem alloc] initWithItemIdentifier:@"DualField"];
	[dualFieldItem setView:dualSV];
	// The system rounded border is the horizontal line across the search field.
	[dualFieldItem setBordered:NO];
	[dualFieldItem setMaxSize:NSMakeSize(FLT_MAX, [dualSV frame].size.height)];
	[dualFieldItem setMinSize:NSMakeSize(50.0f, [dualSV frame].size.height)];
    [dualFieldItem setLabel:NSLocalizedString(@"Search or Create", @"placeholder text in search/create field")];
	
	toolbar = [[NSToolbar alloc] initWithIdentifier:@"NVToolbar"];
	[toolbar setAllowsUserCustomization:NO];
	[toolbar setAutosavesConfiguration:NO];
	[toolbar setDisplayMode:NSToolbarDisplayModeIconOnly];
	[toolbar setShowsBaselineSeparator:YES];
    [toolbar setSizeMode:NSToolbarSizeModeSmall];
	[toolbar setDelegate:self];
	[window setToolbar:toolbar];
	
	[window setShowsToolbarButton:NO];
	titleBarButton = [[TitlebarButton alloc] initWithFrame:NSMakeRect(0, 0, 19.0, 19.0) pullsDown:YES];
	[titleBarButton addToWindow:window];
	
	[field setDelegate:self];
    [self setDualFieldIsVisible:[self dualFieldIsVisible]];
}

- (void)setDualFieldInView {
	NSView *dualSV = [field superview];
    [dualSV setAutoresizesSubviews:YES];
    [dualSV setAutoresizingMask:NSViewWidthSizable|NSViewMinYMargin];
    //	BOOL dfIsVis = [self dualFieldIsVisible];
	[dualSV removeFromSuperviewWithoutNeedingDisplay];
	NSSize wSize = [mainView frame].size;
	wSize.height-=kDualFieldHeight;
	[splitView setFrameSize:wSize];
	NSRect dfViewFrame = [splitView frame];
	dfViewFrame.size.height = kDualFieldHeight;
	dfViewFrame.origin.y = [splitView frame].size.height;
	dualFieldView = [[[DFView alloc] initWithFrame:dfViewFrame] retain];
    [dualFieldView setAutoresizingMask:NSViewWidthSizable|NSViewMinYMargin];
    [dualFieldView setAutoresizesSubviews:YES];
    [mainView addSubview:dualFieldView positioned:NSWindowAbove relativeTo:splitView];
	NSRect dsvFrame = [dualSV frame];
	dsvFrame.origin.y +=1.0;
    if (![self isInFullScreen]) {
        dsvFrame.origin.y +=4.0;
    }
	dsvFrame.size.width = roundf(wSize.width * 0.99);
	dsvFrame.origin.x =roundf(wSize.width *0.005);
	[dualSV setFrame:dsvFrame];
	[dualFieldView addSubview:dualSV];
    [field setNextKeyView:textView];
    [textView setNextKeyView:field];
    [self setDualFieldIsVisible:[self dualFieldIsVisible]];
    [toolbar release];
    [titleBarButton release];
}

- (void)setDualFieldIsVisible:(BOOL)isVis{
    if ([self dualFieldIsVisible]!=isVis) {
        if (IsLionOrLater||![self isInFullScreen]) {
            [toolbar setVisible:isVis];
        }else{
            NSSize wSize = [mainView frame].size;
            if (isVis) {
                wSize.height -= kDualFieldHeight;
            }
            [dualFieldView setHidden:!isVis];
            [splitView setFrameSize:wSize];
            //        [splitView adjustSubviews];
            [mainView setNeedsDisplay:YES];
        }
    }
    //        [[NSUserDefaults standardUserDefaults] setBool:!isVis forKey:@"ToolbarHidden"];
    if (isVis) {
        [window setTitle:@"nvALT"];
        if ([window respondsToSelector:@selector(setTitleVisibility:)])
            [window setTitleVisibility:NSWindowTitleVisible];
        if (currentNote&&(![[field stringValue]isEqualToString:titleOfNote(currentNote)]))
            [field setStringValue:titleOfNote(currentNote)];
        
        
        [window setInitialFirstResponder:field];
        
    }else{
        if (currentNote)
            [window setTitle:titleOfNote(currentNote)];
        if ([window respondsToSelector:@selector(setTitleVisibility:)])
            [window setTitleVisibility:NSWindowTitleVisible];
        
        
        [window setInitialFirstResponder:textView];
    }
    
    if (![[NSArray arrayWithObjects:textView,notesTableView,theFieldEditor, nil] containsObject:[window firstResponder]]) {
        if (isVis) {
            [field selectText:self];
        }else{
            [window makeFirstResponder:textView];
        }
    }
    [[NSUserDefaults standardUserDefaults] setBool:!isVis forKey:@"ToolbarHidden"];
}


- (BOOL)dualFieldIsVisible{
    if (!IsLionOrLater&&dualFieldView&&[self isInFullScreen]) {
        return ![dualFieldView isHidden];
    }
    return [toolbar isVisible];
}

- (IBAction)toggleCollapse:(id)sender{
	if ([notesSubview isCollapsed]) {
		[notesSubview expand];
	}else {
        [notesSubview collapse];
	}
}

#pragma mark fullscreen methods

#if MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_X_VERSION_10_7

- (NSApplicationPresentationOptions)window:(NSWindow *)window
      willUseFullScreenPresentationOptions:(NSApplicationPresentationOptions)rect{
    
    BOOL autohideTB=NO;
    wasDFVisible=[self dualFieldIsVisible];
    NSUInteger options=NSApplicationPresentationFullScreen | NSApplicationPresentationAutoHideMenuBar | NSApplicationPresentationAutoHideDock;
    if (autohideTB) {
        return options|NSApplicationPresentationAutoHideToolbar;
    }
    
    return options;
}

- (void)windowWillEnterFullScreen:(NSNotification *)aNotification{
    //   / [window setCollectionBehavior:NSWindowCollectionBehaviorFullScreenPrimary];
    if (![splitView isVertical]) {
        [self switchViewLayout:self];
        wasVert = NO;
    }else {
        wasVert = YES;
        //[splitView adjustSubviews];
    }
    
}

- (void)windowDidEnterFullScreen:(NSNotification *)aNotification{
    
    [self setDualFieldIsVisible:wasDFVisible];
    
//    [self performSelector:@selector(postToggleToolbar:) withObject:[NSNumber numberWithBool:wasDFVisible] afterDelay:0.0001];
    [textView updateInsetAndForceLayout:YES];
}

- (NSArray *)customWindowsToExitFullScreenForWindow:(NSWindow *)aWindow{
    fieldWasFirstResponder = [[NSArray arrayWithObjects:field,theFieldEditor, nil] containsObject:[aWindow firstResponder]];
    return nil;
}

- (void)windowWillExitFullScreen:(NSNotification *)aNotification{
    wasDFVisible=[self dualFieldIsVisible]&&(![notesSubview isCollapsed]);
    if ((!wasVert)&&([splitView isVertical])) {
        [self switchViewLayout:self];
    }
}
- (void)windowDidExitFullScreen:(NSNotification *)notification{
    //  [window setCollectionBehavior:NSWindowCollectionBehaviorFullScreenAuxiliary|NSWindowCollectionBehaviorMoveToActiveSpace];
    
    [self setDualFieldIsVisible:wasDFVisible];
//    [self performSelector:@selector(postToggleToolbar:) withObject:[NSNumber numberWithBool:wasDFVisible] afterDelay:0.0001];
    if (wasDFVisible&&fieldWasFirstResponder) {
        [window makeFirstResponder:field];
    }
    
    [textView updateInsetAndForceLayout:YES];
}

- (void)postToggleToolbar:(NSNumber *)boolNum{
    [self setDualFieldIsVisible:[boolNum boolValue]];
}

#endif

- (BOOL)isInFullScreen{
#if MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_X_VERSION_10_7
    if (IsLionOrLater) {
        return (([window styleMask]&NSFullScreenWindowMask)>0);
    }
#endif
    return [mainView isInFullScreenMode];
    
}

- (IBAction)switchFullScreen:(id)sender
{
#if MAC_OS_X_VERSION_MAX_ALLOWED >= MAC_OS_X_VERSION_10_7
    if (IsLionOrLater) {
        //        BOOL inFS=[self isInFullScreen];
        [window toggleFullScreen:nil];
        return;
	}   
#endif
    if(IsLeopardOrLater){
        
        self.isEditing = NO;
        NSResponder *currentResponder = [window firstResponder];
        NSDictionary* options;
        if (([[NSUserDefaults standardUserDefaults] boolForKey:@"ShowDockIcon"])&&(IsSnowLeopardOrLater)) {
            options = @{@"NSFullScreenModeApplicationPresentationOptions":@(NSApplicationPresentationAutoHideMenuBar | NSApplicationPresentationHideDock)};
        }else {
            options = nil;
        }
        CGFloat colW = [notesSubview dimension];
        
        wasDFVisible=[self dualFieldIsVisible];
        if ([self isInFullScreen]) {
            window = normalWindow;
            [mainView exitFullScreenModeWithOptions:options];
            
            [notesSubview setDimension:colW];
            [self setDualFieldInToolbar];
            [splitView setFrameSize:[mainView frame].size];
            if ((!wasVert)&&([splitView isVertical])) {
                [self switchViewLayout:self];
            }else{
                [splitView adjustSubviews];
            }
            [window makeKeyAndOrderFront:self];
        }else {
            [mainView enterFullScreenMode:[window screen]  withOptions:options];
            [notesSubview setDimension:colW];
            [self setDualFieldInView];
            if (![splitView isVertical]) {
                [self switchViewLayout:self];
                wasVert = NO;
            }else {
                wasVert = YES;
                [splitView adjustSubviews];
            }
            normalWindow = window;
            [normalWindow orderOut:self];
            window = [mainView window];
            //[NSApp setDelegate:self];
            [notesTableView setDelegate:self];
            [window setDelegate:self];
            // [window setInitialFirstResponder:field];
            [field setDelegate:self];
            [textView setDelegate:self];
            [splitView setDelegate:self];
            NSSize wSize = [mainView frame].size;
            wSize.height = [splitView frame].size.height;
            [splitView setFrameSize:wSize];
        }
        [window setBackgroundColor:backgrndColor];
        
        [self setDualFieldIsVisible:wasDFVisible];
        
        [textView updateInsetAndForceLayout:YES];
        if ([[currentResponder description] rangeOfString:@"_NSFullScreenWindow"].length>0){
            currentResponder = textView;
        }
        if (([currentResponder isKindOfClass:[NSTextView class]])&&(![currentResponder isKindOfClass:[LinkingEditor class]])) {
            currentResponder = field;
        }
        
        [splitView setNextKeyView:notesTableView];
        [field setNextKeyView:textView];
        [textView setNextKeyView:field];
        [window setAutorecalculatesKeyViewLoop:NO];
        [window makeFirstResponder:currentResponder];
        
        [mainView setNeedsDisplay:YES];
        if (![NSApp isActive]) {
            [NSApp activateIgnoringOtherApps:YES];
        }
    }
}

#pragma mark color scheme methods
    
    - (IBAction)setBWColorScheme:(id)sender{
        userScheme=0;
        [[NSUserDefaults standardUserDefaults] setInteger:userScheme forKey:@"ColorScheme"];
        
        [self setForegrndColor:[[NSColor colorWithCalibratedWhite:0.02f alpha:1.0f]colorUsingColorSpaceName:NSCalibratedRGBColorSpace]];
        [self setBackgrndColor:[[NSColor colorWithCalibratedWhite:0.98f alpha:1.0f]colorUsingColorSpaceName:NSCalibratedRGBColorSpace]];
        NSMenu *mainM = [NSApp mainMenu];
        NSMenu *viewM = [[mainM itemWithTitle:@"View"] submenu];
        mainM = [[viewM itemWithTitle:@"Color Schemes"] submenu];
        viewM = [[statBarMenu itemWithTitle:@"Color Schemes"] submenu];
        [[mainM itemAtIndex:0] setState:1];
        [[mainM itemAtIndex:1] setState:0];
        [[mainM itemAtIndex:2] setState:0];
        
        [[viewM  itemAtIndex:0] setState:1];
        [[viewM  itemAtIndex:1] setState:0];
        [[viewM  itemAtIndex:2] setState:0];
        [self updateColorScheme];
    }
    
    - (IBAction)setLCColorScheme:(id)sender{
        userScheme=1;
        [[NSUserDefaults standardUserDefaults] setInteger:userScheme forKey:@"ColorScheme"];

        [self setForegrndColor:[NSColor colorWithCalibratedRed:0.2430 green:0.2430 blue:0.2430 alpha:1.0]];
        
        [self setBackgrndColor:[NSColor colorWithCalibratedRed:0.902 green:0.902 blue:0.902 alpha:1.0]];
        NSMenu *mainM = [NSApp mainMenu];
        NSMenu *viewM = [[mainM itemWithTitle:@"View"] submenu];
        mainM = [[viewM itemWithTitle:@"Color Schemes"] submenu];
        viewM = [[statBarMenu itemWithTitle:@"Color Schemes"] submenu];
        [[mainM itemAtIndex:0] setState:0];
        [[mainM itemAtIndex:1] setState:1];
        [[mainM itemAtIndex:2] setState:0];
        
        [[viewM  itemAtIndex:0] setState:0];
        [[viewM  itemAtIndex:1] setState:1];
        [[viewM  itemAtIndex:2] setState:0];
        [self updateColorScheme];
    }
    
    - (IBAction)setUserColorScheme:(id)sender{
        userScheme=2;
        [[NSUserDefaults standardUserDefaults] setInteger:userScheme forKey:@"ColorScheme"];
        [self setForegrndColor:[prefsController foregroundTextColor]];
        [self setBackgrndColor:[prefsController backgroundTextColor]];
        NSMenu *mainM = [NSApp mainMenu];
        NSMenu *viewM = [[mainM itemWithTitle:@"View"] submenu];
        mainM = [[viewM itemWithTitle:@"Color Schemes"] submenu];
        viewM = [[statBarMenu itemWithTitle:@"Color Schemes"] submenu];
        [[mainM itemAtIndex:0] setState:0];
        [[mainM itemAtIndex:1] setState:0];
        [[mainM itemAtIndex:2] setState:1];
        
        [[viewM  itemAtIndex:0] setState:0];
        [[viewM  itemAtIndex:1] setState:0];
        [[viewM  itemAtIndex:2] setState:1];
        [self updateColorScheme];
    }
    
- (void)applyNotesListChrome {
    if ([notesTableView respondsToSelector:@selector(setStyle:)])
        [notesTableView setStyle:[prefsController horizontalLayout] ? NSTableViewStyleAutomatic : NSTableViewStylePlain];
    [notesTableView applySelectionHighlightStyle];
    NVEditorTheme *listTheme = [[NVThemeManager sharedManager] currentEditorTheme];
    NSColor *listBackground = listTheme ? [listTheme listBackgroundColor] : nil;
    NSColor *listForeground = listTheme ? [listTheme listForegroundColor] : nil;
    if (!listBackground)
        listBackground = backgrndColor;
    [notesTableView setBackgroundColor:listBackground];
    NSScrollView *listScroll = [notesTableView enclosingScrollView];
    if (listBackground && listScroll) {
        [listScroll setBackgroundColor:listBackground];
        [[listScroll contentView] setBackgroundColor:listBackground];
    }
    if (listForeground)
        [NotesTableHeaderCell setTxtColor:listForeground];
    else if (foregrndColor)
        [NotesTableHeaderCell setTxtColor:foregrndColor];
    [notesTableView setNeedsDisplay:YES];
    [notesScrollView nv_updateScrollerChrome];
}

- (void)reloadSavedColorSchemeCache {
    /* Named-theme getters return these ivars. Clear them so the Color Scheme
       loaders run again. Saved Color Scheme defaults are left in place. */
    if (foregrndColor) {
        [foregrndColor release];
        foregrndColor = nil;
    }
    if (backgrndColor) {
        [backgrndColor release];
        backgrndColor = nil;
    }
    (void)[self foregrndColor];
    (void)[self backgrndColor];
}

- (void)updateColorScheme{
    /* Paint paths below still read the cached ivars. Default has no editor
       theme, so refresh those caches from the scheme-aware getters.
       A named theme must reload the saved Color Scheme first: Default may
       have stored the system colors in those same ivars. */
    if ([[NVThemeManager sharedManager] currentEditorTheme]) {
        [self reloadSavedColorSchemeCache];
    } else {
        [self setForegrndColor:[self foregrndColor]];
        [self setBackgrndColor:[self backgrndColor]];
    }
    [[GlobalPrefs defaultPrefs] invalidateNoteBodyParagraphStyle];
    if (!IsLionOrLater) {        
        [window setBackgroundColor:backgrndColor];
        [dualFieldView setBackgroundColor:backgrndColor];
    }
    [mainView setBackgroundColor:backgrndColor];
    [notesTableView setGridColor:foregrndColor];
    [self applyNotesListChrome];
    [notationController setForegroundTextColor:foregrndColor];
    
    [textView setBackgroundColor:backgrndColor];
    [textView updateTextColors];
    [self updateFieldAttributes];
    if (currentNote) {
        [self contentsUpdatedForNote:currentNote];
    }
    [dividerShader updateColorsWithBackgroundColor:backgrndColor andForegroundColor:foregrndColor];
    [notesScrollView nv_updateScrollerChrome];
    [textScrollView nv_updateScrollerChrome];
    [self updateWordCounterChrome];
    [self refreshListEditorDivider];
    [notesTableView nv_refreshTagFieldChrome];
    [tagEditor refreshChrome];
    [[NSNotificationCenter defaultCenter] postNotificationName:NVColorSchemeDidChangeNotification object:self];
}

- (void)updateWordCounterChrome {
    if (!wordCounter)
        return;
    NVEditorTheme *theme = [[NVThemeManager sharedManager] currentEditorTheme];
    NSColor *preferred = [[theme styleForKey:@"searchField"] foregroundColor];
    if (!preferred)
        preferred = [theme windowForegroundColor] ?: [theme editorForegroundColor] ?: foregrndColor;
    /* The counter is drawn on the search field, which fills white. A dark window
       appearance would otherwise leave this token in the light control color. */
    NSColor *color = NVReadableTextColor(preferred, [NSColor whiteColor]);
    [wordCounter setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameAqua]];
    [wordCounter applyForegroundColor:color];
}

- (void)updateFieldAttributes{
    if (!foregrndColor) {
        [self setForegrndColor:[self foregrndColor]];
    }
    if (!backgrndColor) {
        [self setBackgrndColor:[self backgrndColor]];
    }
    if (fieldAttributes) {
        [fieldAttributes release];
    }
    fieldAttributes = [[NSDictionary dictionaryWithObject:[textView _selectionColorForForegroundColor:foregrndColor backgroundColor:backgrndColor] forKey:NSBackgroundColorAttributeName] retain];
    
    if (self.isEditing) {
        [theFieldEditor setDrawsBackground:NO];
        [theFieldEditor setSelectedTextAttributes:fieldAttributes];
        if ([notesTableView respondsToSelector:@selector(nv_contrastFieldEditor:)])
            [notesTableView nv_contrastFieldEditor:theFieldEditor];
    }
    
}
    
    - (void)setBackgrndColor:(NSColor *)inColor{
        if (backgrndColor) {
            [backgrndColor release];
        }
        backgrndColor = [inColor retain];
    }
    
    - (void)setForegrndColor:(NSColor *)inColor{
        if (foregrndColor) {
            [foregrndColor release];
        }
        foregrndColor = [inColor retain];
    }
    
    - (NSColor *)backgrndColor {
        if (![[NVThemeManager sharedManager] currentEditorTheme]) {
            GlobalPrefs *prefs = [GlobalPrefs defaultPrefs];
            NSInteger scheme = [[NSUserDefaults standardUserDefaults] integerForKey:@"ColorScheme"];
            NSColor *custom = scheme == 2 ? [prefs backgroundTextColor] : nil;
            return NVDefaultTextBackgroundColor(scheme, custom, [NSApp effectiveAppearance]);
        }
        if (!backgrndColor) {
            NSColor *theColor;
            if (!userScheme) {
                userScheme = [[NSUserDefaults standardUserDefaults] integerForKey:@"ColorScheme"];
            }
            if (userScheme==0) {
                theColor = [NSColor colorWithCalibratedRed:1.0f green:1.0f blue:1.0f alpha:1.0f];
            } else if (userScheme==1) {
                theColor = [NSColor colorWithCalibratedRed:0.874f green:0.874f blue:0.874f alpha:1.0f];
            } else if (userScheme==2) {
                NSData *theData = [[NSUserDefaults standardUserDefaults] dataForKey:@"BackgroundTextColor"];
                if (theData) {
                    theColor = (NSColor *)[NSUnarchiver unarchiveObjectWithData:theData];
                } else {
                    theColor = [prefsController backgroundTextColor];
                }
            } else {
                theColor = [NSColor whiteColor];
            }
            [self setBackgrndColor:theColor];
            return theColor;
        }
        return backgrndColor;
    }
    
    - (NSColor *)foregrndColor {
        if (![[NVThemeManager sharedManager] currentEditorTheme]) {
            GlobalPrefs *prefs = [GlobalPrefs defaultPrefs];
            NSInteger scheme = [[NSUserDefaults standardUserDefaults] integerForKey:@"ColorScheme"];
            NSColor *custom = scheme == 2 ? [prefs foregroundTextColor] : nil;
            return NVDefaultTextColor(scheme, custom, [NSApp effectiveAppearance]);
        }
        if (!foregrndColor) {
            NSColor *theColor = [NSColor blackColor];
            if (!userScheme) {
                userScheme = [[NSUserDefaults standardUserDefaults] integerForKey:@"ColorScheme"];
            }
            if (userScheme==0) {
                theColor = [NSColor colorWithCalibratedRed:0.0f green:0.0f blue:0.0f alpha:1.0f];
            } else if (userScheme==1) {
                theColor = [NSColor colorWithCalibratedRed:0.142f green:0.142f blue:0.142f alpha:1.0f];
            } else if (userScheme==2) {
                NSData *theData = [[NSUserDefaults standardUserDefaults] dataForKey:@"ForegroundTextColor"];
                if (theData) {
                    theColor = (NSColor *)[NSUnarchiver unarchiveObjectWithData:theData];
                } else {
                    theColor = [prefsController foregroundTextColor];
                }
            }
            [self setForegrndColor:theColor];
            return theColor;
        }
        return foregrndColor;
    }
    
#pragma mark control/opt key hold down to pop word count/preview window
    
    - (void)updateWordCount:(BOOL)doIt{
        if (doIt) {
            /* -[NSTextStorage words] splits the whole note. A long note does this on every keystroke, including return. */
            if (!NVMarkdownSyntaxHighlightEnabledForLength([[textView string] length])) {
                [wordCounter setStringValue:@""];
                [self updateWordCounterChrome];
                return;
            }
            NSUInteger theCount = [[[textView textStorage] words] count];

            if (theCount > 0) {
                [wordCounter setStringValue:[[NSString stringWithFormat:@"%lu", (unsigned long)theCount] stringByAppendingString:@" words"]];
            }else {
                [wordCounter setStringValue:@""];
            }
            [self updateWordCounterChrome];
        }
    }
    
    - (void)popWordCount:(BOOL)showIt{
        NSUInteger curEv=[[NSApp currentEvent] type];
        if ((curEv==NSFlagsChanged)||(curEv==NSMouseMoved)||(curEv==NSMouseEntered)||(curEv==NSMouseExited)||(curEv==NSScrollWheel)){
            if (showIt) {
                if (([wordCounter isHidden])&&([prefsController showWordCount])) {
                    [self updateWordCount:YES];
                    [wordCounter setHidden:NO];
                    popped=1;
                }
            }else {
                if ((![wordCounter isHidden])&&([prefsController showWordCount])) {
                    [wordCounter setHidden:YES];
                    [wordCounter setStringValue:@""];
                    popped=0;
                }
            }
        }
    }
    
    - (IBAction)toggleWordCount:(id)sender{
        
        
        [prefsController synchronize];
        if ([prefsController showWordCount]) {
            [self updateWordCount:YES];
            [wordCounter setHidden:NO];
            popped=1;
        }else {
            [wordCounter setHidden:YES];
            [wordCounter setStringValue:@""];
            popped=0;
        }
        
        if (![[sender className] isEqualToString:@"NSMenuItem"]) {
            [prefsController setShowWordCount:![prefsController showWordCount]];
        }
        
    }
    
    - (void)flagsChanged:(NSEvent *)theEvent{
        if ((ModFlagger==0)&&(popped==0)) {            
            NSUInteger flags=[theEvent modifierFlags];
            if (((flags&NSDeviceIndependentModifierFlagsMask)==(flags&NSAlternateKeyMask))&&((flags&NSDeviceIndependentModifierFlagsMask)>0)) { //only option key down
                ModFlagger = 1;
                modifierTimer = [[NSTimer scheduledTimerWithTimeInterval:1.2
                                                                  target:self
                                                                selector:@selector(updateModifier:)
                                                                userInfo:@"option"
                                                                 repeats:NO] retain];
                return;
            }else if (((flags&NSDeviceIndependentModifierFlagsMask)==(flags&NSControlKeyMask))&&((flags&NSDeviceIndependentModifierFlagsMask)>0)) { //only ctrl key is down
                ModFlagger = 2;
                modifierTimer = [[NSTimer scheduledTimerWithTimeInterval:1.2
                                                                  target:self
                                                                selector:@selector(updateModifier:)
                                                                userInfo:@"control"
                                                                 repeats:NO] retain];
                return;
            }
        }
        [[NSNotificationCenter defaultCenter] postNotificationName:@"ModTimersShouldReset" object:nil];
    }
    
    - (void)updateModifier:(NSTimer*)theTimer{
        if ([theTimer isValid]) {
            if((ModFlagger>0)&&(popped==0)){
                if ([[theTimer userInfo] isEqualToString:@"option"]) {
                    [self popWordCount:YES];
                    popped=1;
                }else if ([[theTimer userInfo] isEqualToString:@"control"]) {
                    [self popPreview:YES];
                    popped=2;
                }
            }
            [theTimer invalidate];
        }
    }
    
    - (void)resetModTimers:(NSNotification *)notification{
        
        
        if ((ModFlagger>0)||(popped>0)) {
            ModFlagger = 0;
            if (modifierTimer){
                if ([modifierTimer isValid]) {
                    [modifierTimer invalidate];
                }
                modifierTimer = nil;
                [modifierTimer release];
            }
            if (popped==1) {
                [self performSelector:@selector(popWordCount:) withObject:NO afterDelay:0.1];
            }else if (popped==2) {
                [self performSelector:@selector(popPreview:) withObject:NO afterDelay:0.1];
            }
            popped=0;
        }
    }
    
    
#pragma mark Preview-related and to be extracted into separate files
    
    - (void)popPreview:(BOOL)showIt{
        NSUInteger curEv=[[NSApp currentEvent] type];
        if((curEv==NSFlagsChanged)||(curEv==NSMouseMoved)||(curEv==NSMouseEntered)||(curEv==NSMouseExited)||(curEv==NSScrollWheel)){
            if ([previewToggler state]==0) {
                if (showIt) {
                    if (![previewController previewIsVisible]) {
                        [self togglePreview:self];
                    }
                    popped=2;
                }else {
                    if ([previewController previewIsVisible]) {
                        [self togglePreview:self];
                    }
                    popped=0;
                }
            }
        }
    }
    
    
    - (IBAction)togglePreview:(id)sender
    {
        BOOL doIt = (currentNote != nil);
        if ([previewController previewIsVisible]) {
            doIt = YES;
        }
        if ([[sender className] isEqualToString:@"NSMenuItem"]) {
			[sender setState:![sender state]];
        }
        if (doIt) {
            [previewController togglePreview:self];
        }
    }
    
    - (void)ensurePreviewIsVisible
    {
        if (![[previewController window] isVisible]) {
            [previewController togglePreview:self];
        }
    }
    
    - (IBAction)toggleSourceView:(id)sender
    {
        [self ensurePreviewIsVisible];
        [previewController switchTabs:self];
    }
    
    - (IBAction)savePreview:(id)sender
    {
        [self ensurePreviewIsVisible];
        [previewController saveHTML:self];
    }

    - (IBAction)openCustomPreviewFolder:(id)sender
    {
        [PreviewController createCustomFiles];
        [[NSWorkspace sharedWorkspace] openFile:[[NSFileManager defaultManager] applicationSupportDirectory]];
    }

    - (IBAction)sharePreview:(id)sender
    {
        [self ensurePreviewIsVisible];
        [previewController shareAsk:self];
    }
    
    - (IBAction)lockPreview:(id)sender
    {
        if (![previewController previewIsVisible])
            return;
        if ([previewController isPreviewSticky]) {
            [previewController makePreviewNotSticky:self];
        } else {
            [previewController makePreviewSticky:self];
        }
    }
    
    - (IBAction)printPreview:(id)sender
    {
        [self ensurePreviewIsVisible];
        [previewController printPreview:self];
    }
    
    - (void)postTextUpdate{
        
        [[NSNotificationCenter defaultCenter] postNotificationName:@"TextViewHasChangedContents" object:self];
    }
    
    - (IBAction)selectPreviewMode:(id)sender
    {
        NSMenuItem *previewItem = sender;
        currentPreviewMode = [previewItem tag];
        
        // update user defaults
        [[NSUserDefaults standardUserDefaults] setObject:[NSNumber numberWithInteger:currentPreviewMode]
                                                  forKey:@"markupPreviewMode"];
        
        [self postTextUpdate];
    }
    
static BOOL NVViewIsInFindBar(NSView *view) {
        while (view) {
            NSString *name = [view className];
            if ([name rangeOfString:@"FindBar"].location != NSNotFound ||
                [name rangeOfString:@"FindPattern"].location != NSNotFound ||
                [name rangeOfString:@"NSTextFinder"].location != NSNotFound)
                return YES;
            view = [view superview];
        }
        return NO;
    }

    - (id)windowWillReturnFieldEditor:(NSWindow *)sender toObject:(id)client{
        /* The shared field editor carries the note color. Find and replace
           need their own editor, or the typed text stays white on the white bar. */
        if ([client isKindOfClass:[NSView class]] && NVViewIsInFindBar((NSView *)client)) {
            if ([textView respondsToSelector:@selector(nv_noteFindBarNeedsStyle)])
                [textView performSelector:@selector(nv_noteFindBarNeedsStyle) withObject:nil afterDelay:0];
            return nil;
        }
        
        if (self.isEditing) {
            
            if (!fieldAttributes) {
                [self updateFieldAttributes];
            }else{
                if (!foregrndColor) {
                    [self setForegrndColor:[self foregrndColor]];
                }
                if (!backgrndColor) {
                    [self setBackgrndColor:[self backgrndColor]];
                }
                [theFieldEditor setDrawsBackground:NO];
                // [theFieldEditor setBackgroundColor:backgrndColor];
                [theFieldEditor setSelectedTextAttributes:fieldAttributes];
                if ([notesTableView respondsToSelector:@selector(nv_contrastFieldEditor:)])
                    [notesTableView nv_contrastFieldEditor:theFieldEditor];
                
                // [notesTableView setNeedsDisplay:YES];
            }
        }else {//if (client==field) {
//            [theFieldEditor setDrawsBackground:NO];
//            [theFieldEditor setSelectedTextAttributes:[NSDictionary dictionaryWithObjectsAndKeys:[NSColor selectedTextBackgroundColor], NSBackgroundColorAttributeName, nil]];
            [theFieldEditor setInsertionPointColor:[NSColor blackColor]];
        }
        // NSLog(@"window first is :%@",[window firstResponder]);
        //NSLog(@"client is :%@",client);
        //}
        
        
        return theFieldEditor;
        //[super windowWillReturnFieldEditor:sender toObject:client];
    }
    
    - (void)updateRTL
    {
        if ([prefsController rtl]) {
            [textView setBaseWritingDirection:NSWritingDirectionRightToLeft range:NSMakeRange(0, [[textView string] length])];
        } else {
            [textView setBaseWritingDirection:NSWritingDirectionLeftToRight range:NSMakeRange(0, [[textView string] length])];
        }
    }
    
    - (void)refreshNotesList
    {
        [notesTableView setNeedsDisplay:YES];
    }
    
    
    
#pragma mark toggleDock
    - (void)togDockIcon:(NSNotification *)notification{
        
        [NSApp hide:self];
        BOOL showIt=[[notification object]boolValue];
        if (showIt) {
            [self performSelectorOnMainThread:@selector(showDockIcon) withObject:nil waitUntilDone:NO];
        }else {
            [self performSelectorOnMainThread:@selector(hideDockIconAfterDelay) withObject:nil waitUntilDone:NO];
            
        }
    }
    
    - (void)showDockIcon{
        if (IsLionOrLater) {
            ProcessSerialNumber psn = { 0, kCurrentProcess };
            OSStatus returnCode = TransformProcessType(&psn, kProcessTransformToForegroundApplication);
            if( returnCode != 0) {
                NVLogWarning(@"Could not bring the application to front. Error %d", returnCode);
            }

        }else{
            enum {NSApplicationActivationPolicyRegular};
            [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        }
              [self performSelector:@selector(reActivate:) withObject:self afterDelay:0.16];
    }

    - (void)hideDockIcon{
        //    id fullPath = [[NSBundle mainBundle] executablePath];
        //    NSArray *arg = [NSArray arrayWithObjects:nil];
        //    [NSTask launchedTaskWithLaunchPath:fullPath arguments:arg];
        //    [NSApp terminate:sender];
        if (IsLionOrLater) {
            ProcessSerialNumber psn = { 0, kCurrentProcess };
            OSStatus returnCode = TransformProcessType(&psn, kProcessTransformToUIElementApplication);
            if( returnCode != 0) {
                NVLogWarning(@"Could not bring the application to front. Error %d", returnCode);
            }
            if (!statusItem) {
                [self setUpStatusBarItem];
            }
            
            [self performSelector:@selector(reActivate:) withObject:self afterDelay:0.36];
        }else{
//            NSLog(@"hiding dock incon in snow leopard");
            id fullPath = [[NSBundle mainBundle] executablePath];
//            NSArray *arg = [NSArray arrayWithObjects:nil];
            [NSTask launchedTaskWithLaunchPath:fullPath arguments:@[]];
            [NSApp terminate:self];
        }
        
    }
    
    - (void)reActivate:(id)sender{
        [NSApp activateIgnoringOtherApps:YES];
    }
    
    - (void)hideDockIconAfterDelay{
        
        [self performSelector:@selector(hideDockIcon) withObject:nil afterDelay:0.22];
    }



- (IBAction)statusItemAction:(id)sender{

    NSEvent *curEv=[NSApp currentEvent];
    if ((curEv.type==NSEventTypeRightMouseUp)||((NSEventModifierFlagControl&curEv.modifierFlags)!=0)) {
        [statusItem popUpStatusItemMenu:statBarMenu];
        //        NSPoint og=NSMakePoint(statusItem.button.frame.origin.x, 27.f);//NSMaxY(statusItem.button.frame));
        //        [self.statusMenu popUpMenuPositioningItem:nil atLocation:og inView:statusItem.button];
    }else{
        [self toggleNVActivation:sender];
    }
}


- (NSImage *)menuBarIconImage {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"nvMenuDark" ofType:@"png"];
    NSImage *source = path ? [[NSImage alloc] initWithContentsOfFile:path] : nil;
    if (!source)
        source = [[NSImage imageNamed:@"nvMenuDark"] retain];
    if (!source)
        source = [[NSImage imageWithSystemSymbolName:@"note.text" accessibilityDescription:@"nvALT"] retain];
    NSImage *icon = [[NSImage alloc] initWithSize:NSMakeSize(18, 18)];
    if (source) {
        [icon lockFocus];
        [source drawInRect:NSMakeRect(1, 1, 16, 16) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
        [icon unlockFocus];
        [source release];
    }
    [icon setTemplate:YES];
    return [icon autorelease];
}

- (void)setMenuBarIconVisible:(BOOL)visible {
    if (!visible) {
        if (statusItem) {
            [[NSStatusBar systemStatusBar] removeStatusItem:statusItem];
            [statusItem release];
            statusItem = nil;
        }
        return;
    }

    if (!statusItem) {
        statusItem = [[[NSStatusBar systemStatusBar] statusItemWithLength:NSSquareStatusItemLength] retain];
        statusItem.autosaveName = @"nvALTStatusItem";
        statusItem.button.target = self;
        statusItem.button.action = @selector(statusItemAction:);
        [statusItem.button sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp];
        statusItem.button.imagePosition = NSImageOnly;
        statusItem.button.imageScaling = NSImageScaleProportionallyDown;
        statusItem.button.toolTip = @"nvALT";
    }
    statusItem.button.image = [self menuBarIconImage];
    statusItem.visible = YES;
}

- (void)setUpStatusBarItem {
    [self setMenuBarIconVisible:YES];
}

- (void)toggleStatusItem:(NSNotification *)notification {
    BOOL show = [[NSUserDefaults standardUserDefaults] boolForKey:@"StatusBarItem"];
    if ([[notification object] isKindOfClass:[NSNumber class]])
        show = [[notification object] boolValue];
    [self setMenuBarIconVisible:show];
}
    
    
#pragma mark NSPREDICATE TO FIND MARKDOWN REFERENCE LINKS
//    - (IBAction)testThing:(id)sender{
        //    NSString *testString=@"not []http://sdfas as\n\not [][]\n not [](http://)\n     a   [a ref]: http://nytimes.com \n squirels [another ref]: http://google.com    \n http://squarshit \n how's tthat http his lorem ipsum";
        //    
        //    NSArray *foundLinks=[self referenceLinksInString:testString];
        //    if (foundLinks&&([foundLinks count]>0)) {
        //        NSLog(@"found'em:%@",[foundLinks description]);
        //    }else{
        //        NSLog(@"didn't find shit");
        //    }
//    }
    
    - (NSArray *)referenceLinksInString:(NSString *)contentString{    
        NSString *wildString = @"*[*]:*http*"; //This is where you define your match string.    
        NSPredicate *matchPred = [NSPredicate predicateWithFormat:@"SELF LIKE[cd] %@", wildString]; 
        /*
         Breaking it down:
         SELF is the string your testing
         [cd] makes the test case insensitive
         LIKE is one of the predicate search possiblities. It's NOT regex, but lets you use wildcards '?' for one character and '*' for any number of characters
         MATCH (not used) is what you would use for Regex. And you'd set it up similiar to LIKE. I don't really know regex, and I can't quite get it to work. But that might be because I don't know regex. 
         %@ you need to pass in the search string like this, rather than just embedding it in the format string. so DON'T USE something like [NSPredicate predicateWithFormat:@"SELF LIKE[cd] *[*]:*http*"]
         */
        
        NSMutableArray *referenceLinks=[NSMutableArray new];
        
        //enumerateLinesUsing block seems like a good way to go line by line thru the note and test each line for the regex match of a reference link. Downside is that it uses blocks so requires 10.6+. Let's get it to work and then we can figure out a Leopard friendly way of doing this; which I don't think will be a problem (famous last words).
        [contentString enumerateLinesUsingBlock:^(NSString *line, BOOL *stop) { 
            if([matchPred evaluateWithObject:line]){
                //            NSLog(@"%@ matched",line);
                NSString *theRef=line;
                //theRef=[line substring...]  here you want to parse out and get just the name of the reference link we'd want to offer up to the user in the autocomplete
                //and maybe trim out whitespace
                theRef = [theRef stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                //check to make sure its not empty
                if(![theRef isEqualToString:@""]){
                    [referenceLinks addObject:theRef];
                } 		
            }	
        }];
        //create an immutable array safe for returning
        NSArray *returnArray=[NSArray array];
        //see if we found anything
        if(referenceLinks&&([referenceLinks count]>0))
        {
            returnArray=[NSArray arrayWithArray:referenceLinks];
        }
        [referenceLinks release];
        return returnArray;
    }
    
    @end
