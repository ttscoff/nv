#import "NoteGraphController.h"
#import <WebKit/WebKit.h>

static NSString * const NVNoteGraphVisibleKey = @"NoteGraphVisible";
static NSString * const NVNoteGraphWindowAutosaveName = @"NoteGraphWindow";
static NSString * const NVNoteGraphMessageHandlerName = @"noteGraph";

/* Weak-target proxy so WKUserContentController does not retain NoteGraphController. */
@interface NVNoteGraphScriptProxy : NSObject <WKScriptMessageHandler> {
	NoteGraphController *target;
}
- (id)initWithTarget:(NoteGraphController *)aTarget;
- (void)clearTarget;
@end

@interface NoteGraphController () <WKNavigationDelegate>
- (void)handleScriptMessage:(WKScriptMessage *)message;
- (void)pushPayload:(NSDictionary *)payload;
@end

@implementation NVNoteGraphScriptProxy

- (id)initWithTarget:(NoteGraphController *)aTarget {
	if ((self = [super init])) {
		target = aTarget;
	}
	return self;
}

- (void)clearTarget {
	target = nil;
}

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
	(void)userContentController;
	[target handleScriptMessage:message];
}

@end

@implementation NoteGraphController

+ (void)initialize {
	if (self == [NoteGraphController class]) {
		NSDictionary *defaults = [NSDictionary dictionaryWithObjectsAndKeys:
			[NSNumber numberWithBool:NO], NVNoteGraphVisibleKey,
			nil];
		[[NSUserDefaults standardUserDefaults] registerDefaults:defaults];
	}
}

- (id)init {
	NSRect frame = NSMakeRect(0, 0, 640, 480);
	NSWindowStyleMask style = NSWindowStyleMaskTitled |
	                          NSWindowStyleMaskClosable |
	                          NSWindowStyleMaskMiniaturizable |
	                          NSWindowStyleMaskResizable;
	NSWindow *win = [[NSWindow alloc] initWithContentRect:frame
												styleMask:style
												  backing:NSBackingStoreBuffered
													defer:NO];
	[win setTitle:NSLocalizedString(@"Note Graph", @"Note Graph window title")];
	[win setMinSize:NSMakeSize(360, 280)];
	[win setReleasedWhenClosed:NO];
	[win center];
	[win setFrameAutosaveName:NVNoteGraphWindowAutosaveName];

	if ((self = [super initWithWindow:win])) {
		WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
		WKUserContentController *contentController = [[WKUserContentController alloc] init];
		NSURL *htmlURL;

		[win setDelegate:self];

		scriptProxy = [[NVNoteGraphScriptProxy alloc] initWithTarget:self];
		[contentController addScriptMessageHandler:scriptProxy name:NVNoteGraphMessageHandlerName];
		[config setUserContentController:contentController];
		[contentController release];

		webView = [[WKWebView alloc] initWithFrame:[[win contentView] bounds] configuration:config];
		[config release];
		[webView setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
		[webView setNavigationDelegate:self];
		[[win contentView] addSubview:webView];

		htmlURL = [[NSBundle mainBundle] URLForResource:@"note-graph" withExtension:@"html"];
		if (htmlURL) {
			[webView loadFileURL:htmlURL allowingReadAccessToURL:[htmlURL URLByDeletingLastPathComponent]];
		}
	}
	[win release];
	return self;
}

- (void)dealloc {
	[[self window] setDelegate:nil];
	[webView setNavigationDelegate:nil];
	[[[webView configuration] userContentController] removeScriptMessageHandlerForName:NVNoteGraphMessageHandlerName];
	[scriptProxy clearTarget];
	[scriptProxy release];
	[webView release];
	[pendingJSON release];
	[super dealloc];
}

- (void)setDelegate:(id<NoteGraphControllerDelegate>)aDelegate {
	graphDelegate = aDelegate;
}

- (BOOL)isVisible {
	return [[self window] isVisible];
}

- (void)showGraphWindow {
	[[self window] orderFront:self];
	[[NSUserDefaults standardUserDefaults] setBool:YES forKey:NVNoteGraphVisibleKey];
}

- (void)hideGraphWindow {
	[[self window] orderOut:self];
	[[NSUserDefaults standardUserDefaults] setBool:NO forKey:NVNoteGraphVisibleKey];
}

- (void)toggleWindow:(id)sender {
	(void)sender;
	if ([self isVisible]) {
		[self hideGraphWindow];
	} else {
		[self showGraphWindow];
	}
}

- (void)windowWillClose:(NSNotification *)notification {
	(void)notification;
	[[NSUserDefaults standardUserDefaults] setBool:NO forKey:NVNoteGraphVisibleKey];
	if ([graphDelegate respondsToSelector:@selector(noteGraphControllerDidClose:)]) {
		[graphDelegate noteGraphControllerDidClose:self];
	}
}

- (void)showGraph:(NSDictionary *)graph title:(NSString *)title {
	NSArray *nodes = [graph objectForKey:@"nodes"];
	NSString *safeTitle = title ? title : @"";
	if ([safeTitle length]) {
		[[self window] setTitle:[NSString stringWithFormat:@"%@ — %@",
			NSLocalizedString(@"Note Graph", @"Note Graph window title"), safeTitle]];
	} else {
		[[self window] setTitle:NSLocalizedString(@"Note Graph", @"Note Graph window title")];
	}

	if (!graph || [nodes count] <= 1) {
		[self pushPayload:[NSDictionary dictionaryWithObjectsAndKeys:
			@"empty", @"state",
			safeTitle, @"title",
			nil]];
		return;
	}

	[self pushPayload:[NSDictionary dictionaryWithObjectsAndKeys:
		@"ready", @"state",
		safeTitle, @"title",
		graph, @"graph",
		nil]];
}

- (void)showDisabled {
	[[self window] setTitle:NSLocalizedString(@"Note Graph", @"Note Graph window title")];
	[self pushPayload:[NSDictionary dictionaryWithObjectsAndKeys:
		@"disabled", @"state",
		nil]];
}

- (void)showIndexing {
	[[self window] setTitle:NSLocalizedString(@"Note Graph", @"Note Graph window title")];
	[self pushPayload:[NSDictionary dictionaryWithObjectsAndKeys:
		@"indexing", @"state",
		nil]];
}

- (void)showNoSelection {
	[[self window] setTitle:NSLocalizedString(@"Note Graph", @"Note Graph window title")];
	[self pushPayload:[NSDictionary dictionaryWithObjectsAndKeys:
		@"noSelection", @"state",
		nil]];
}

- (void)evaluateJSON:(NSString *)json {
	NSString *js;
	if (!json)
		return;
	js = [NSString stringWithFormat:@"window.nvNoteGraph && window.nvNoteGraph.update(%@);", json];
	[webView evaluateJavaScript:js completionHandler:nil];
}

- (void)pushPayload:(NSDictionary *)payload {
	NSError *error = nil;
	NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&error];
	NSString *json;
	if (!data)
		return;
	json = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
	/* Escape JS line-separator characters so raw JSON is always valid JS syntax. */
	json = [json stringByReplacingOccurrencesOfString:@"\u2028" withString:@"\\u2028"];
	json = [json stringByReplacingOccurrencesOfString:@"\u2029" withString:@"\\u2029"];

	[pendingJSON release];
	pendingJSON = [json copy];
	if (pageLoaded) {
		[self evaluateJSON:pendingJSON];
	}
}

- (void)webView:(WKWebView *)aWebView didFinishNavigation:(WKNavigation *)navigation {
	(void)aWebView;
	(void)navigation;
	pageLoaded = YES;
	if (pendingJSON) {
		[self evaluateJSON:pendingJSON];
	}
}

- (void)webView:(WKWebView *)aWebView
decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction
decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
	(void)aWebView;
	NSURL *url = [[navigationAction request] URL];
	if ([url isFileURL]) {
		decisionHandler(WKNavigationActionPolicyAllow);
	} else {
		decisionHandler(WKNavigationActionPolicyCancel);
	}
}

- (void)handleScriptMessage:(WKScriptMessage *)message {
	id body = [message body];
	if ([body isKindOfClass:[NSDictionary class]]) {
		NSString *noteID = [body objectForKey:@"noteID"];
		if ([noteID isKindOfClass:[NSString class]] && [noteID length]) {
			[graphDelegate noteGraphController:self openNoteID:noteID];
		}
	}
}

@end
