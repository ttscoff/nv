#import <Cocoa/Cocoa.h>

static const CGFloat NVBacklinkHeaderHeight = 22.0;
static const CGFloat NVBacklinkRowHeight = 22.0;
static const CGFloat NVBacklinkBodyMinimum = 120.0;

static inline CGFloat NVBacklinkDefaultStripHeight(void) {
	return NVBacklinkHeaderHeight + 4.0 * NVBacklinkRowHeight;
}

static inline CGFloat NVBacklinkClampedStripHeight(CGFloat saved, CGFloat paneHeight, BOOL collapsed) {
	CGFloat height;
	CGFloat maxHeight;
	if (collapsed)
		return NVBacklinkHeaderHeight;
	height = saved > 0.0 ? saved : NVBacklinkDefaultStripHeight();
	maxHeight = paneHeight - NVBacklinkBodyMinimum;
	if (maxHeight < NVBacklinkHeaderHeight)
		maxHeight = NVBacklinkHeaderHeight;
	if (height > maxHeight)
		height = maxHeight;
	if (height < NVBacklinkHeaderHeight)
		height = NVBacklinkHeaderHeight;
	return height;
}

@class BacklinkStripView;
@protocol BacklinkStripDelegate <NSObject>
- (void)backlinkStrip:(BacklinkStripView *)strip openNoteID:(NSString *)noteID;
- (void)backlinkStrip:(BacklinkStripView *)strip changedCollapsed:(BOOL)collapsed height:(CGFloat)height;
@end

@interface BacklinkStripView : NSView <NSTableViewDataSource, NSTableViewDelegate> {
	NSButton *disclosure;
	NSTextField *titleField;
	NSTextField *statusField;
	NSTableView *table;
	NSScrollView *scroll;
	NSArray *rows;
	NSString *status;
	NSUInteger linkCount;
	BOOL collapsed;
	CGFloat openHeight;
	id<BacklinkStripDelegate> stripDelegate;
}
- (void)setDelegate:(id<BacklinkStripDelegate>)aDelegate;
- (void)showRows:(NSArray *)rowDicts status:(NSString *)statusText count:(NSUInteger)count collapsed:(BOOL)isCollapsed;
@end
