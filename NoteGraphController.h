#import <Cocoa/Cocoa.h>

@class NoteGraphController;

@protocol NoteGraphControllerDelegate <NSObject>
- (void)noteGraphController:(NoteGraphController *)controller openNoteID:(NSString *)noteID;
@optional
- (void)noteGraphControllerDidClose:(NoteGraphController *)controller;
@end

@class WKWebView;
@class NVNoteGraphScriptProxy;

@interface NoteGraphController : NSWindowController <NSWindowDelegate> {
	WKWebView *webView;
	NVNoteGraphScriptProxy *scriptProxy;
	BOOL pageLoaded;
	NSString *pendingJSON;
	id<NoteGraphControllerDelegate> graphDelegate;
}

- (void)setDelegate:(id<NoteGraphControllerDelegate>)aDelegate;
- (BOOL)isVisible;
- (void)toggleWindow:(id)sender;
- (void)showGraphWindow;
- (void)hideGraphWindow;

- (void)showGraph:(NSDictionary *)graph title:(NSString *)title;
- (void)showDisabled;
- (void)showIndexing;
- (void)showNoSelection;

@end
