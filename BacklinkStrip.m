#import "BacklinkStrip.h"

@implementation BacklinkStripView

- (id)initWithFrame:(NSRect)frame {
	NSTableColumn *column;
	if ((self = [super initWithFrame:frame])) {
		openHeight = NVBacklinkDefaultStripHeight();
		rows = [[NSArray alloc] init];
		disclosure = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, NVBacklinkHeaderHeight, NVBacklinkHeaderHeight)];
		[disclosure setBordered:NO];
		[disclosure setButtonType:NSButtonTypeMomentaryChange];
		[disclosure setImagePosition:NSImageOnly];
		[disclosure setTitle:@""];
		[disclosure setImage:[NSImage imageWithSystemSymbolName:@"chevron.down" accessibilityDescription:@"Collapse backlinks"]];
		[disclosure setTarget:self];
		[disclosure setAction:@selector(toggle:)];
		[self addSubview:disclosure];
		titleField = [[NSTextField alloc] initWithFrame:NSZeroRect];
		[titleField setEditable:NO];
		[titleField setSelectable:NO];
		[titleField setBezeled:NO];
		[titleField setDrawsBackground:NO];
		[titleField setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
		[titleField setTextColor:[NSColor labelColor]];
		[titleField setStringValue:@"Backlinks"];
		[self addSubview:titleField];
		statusField = [[NSTextField alloc] initWithFrame:NSZeroRect];
		[statusField setEditable:NO];
		[statusField setSelectable:NO];
		[statusField setBezeled:NO];
		[statusField setDrawsBackground:NO];
		[statusField setStringValue:@""];
		if ([NSColor respondsToSelector:@selector(secondaryLabelColor)])
			[statusField setTextColor:[NSColor secondaryLabelColor]];
		else
			[statusField setTextColor:[NSColor disabledControlTextColor]];
		[self addSubview:statusField];
		scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
		[scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
		[scroll setDrawsBackground:NO];
		[scroll setBorderType:NSNoBorder];
		[scroll setHasVerticalScroller:YES];
		[scroll setAutohidesScrollers:YES];
		table = [[NSTableView alloc] initWithFrame:NSZeroRect];
		column = [[NSTableColumn alloc] initWithIdentifier:@"backlink"];
		[column setWidth:NSWidth(frame)];
		[column setEditable:NO];
		[column setResizingMask:NSTableColumnAutoresizingMask];
		{
			NSTextFieldCell *cell = [[NSTextFieldCell alloc] init];
			[cell setEditable:NO];
			[cell setSelectable:NO];
			[cell setWraps:NO];
			[cell setUsesSingleLineMode:YES];
			[cell setLineBreakMode:NSLineBreakByTruncatingTail];
			[cell setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
			[column setDataCell:cell];
			[cell release];
		}
		[table addTableColumn:column];
		[column release];
		[table setHeaderView:nil];
		[table setRowHeight:NVBacklinkRowHeight];
		[table setDataSource:self];
		[table setDelegate:self];
		[scroll setDocumentView:table];
		[self addSubview:scroll];
	}
	return self;
}

- (void)dealloc {
	[rows release];
	[status release];
	[disclosure release];
	[titleField release];
	[statusField release];
	[table release];
	[scroll release];
	[super dealloc];
}

- (void)setDelegate:(id<BacklinkStripDelegate>)aDelegate {
	stripDelegate = aDelegate;
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
	NSRect bounds = [self bounds];
	NSRect body = bounds;
	CGFloat headerY = NSHeight(bounds) - NVBacklinkHeaderHeight;
	[disclosure setFrame:NSMakeRect(2, headerY, NVBacklinkHeaderHeight, NVBacklinkHeaderHeight)];
	[titleField setFrame:NSMakeRect(NVBacklinkHeaderHeight + 4, headerY, MAX(0, NSWidth(bounds) - NVBacklinkHeaderHeight - 8), NVBacklinkHeaderHeight)];
	body.size.height = MAX(0, NSHeight(bounds) - NVBacklinkHeaderHeight);
	[statusField setFrame:NSInsetRect(body, 8, 4)];
	[scroll setFrame:body];
}

- (void)showRows:(NSArray *)rowDicts status:(NSString *)statusText count:(NSUInteger)count collapsed:(BOOL)isCollapsed {
	[rows release];
	rows = [rowDicts copy];
	if (!rows)
		rows = [[NSArray alloc] init];
	[status release];
	status = [statusText copy];
	linkCount = count;
	collapsed = isCollapsed;
	if (status || linkCount == 0)
		[titleField setStringValue:@"Backlinks"];
	else
		[titleField setStringValue:[NSString stringWithFormat:@"Backlinks (%lu)", (unsigned long)linkCount]];
	[disclosure setImage:[NSImage imageWithSystemSymbolName:(collapsed ? @"chevron.right" : @"chevron.down")
								 accessibilityDescription:(collapsed ? @"Expand backlinks" : @"Collapse backlinks")]];
	[statusField setStringValue:status ? status : @""];
	[statusField setHidden:status == nil];
	[scroll setHidden:status != nil];
	[table reloadData];
	[self resizeSubviewsWithOldSize:[self bounds].size];
}

- (void)toggle:(id)sender {
	if (!collapsed && NSHeight([self bounds]) > NVBacklinkHeaderHeight)
		openHeight = NSHeight([self bounds]);
	[stripDelegate backlinkStrip:self changedCollapsed:!collapsed height:openHeight];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTable {
	return status ? 0 : (NSInteger)[rows count];
}

- (id)tableView:(NSTableView *)aTable objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
	NSDictionary *item = [rows objectAtIndex:(NSUInteger)row];
	NSString *title = [item objectForKey:@"title"];
	NSUInteger count = [[item objectForKey:@"count"] unsignedIntegerValue];
	if (count > 1)
		return [NSString stringWithFormat:@"%@ (%lu)", title ? title : @"", (unsigned long)count];
	return title ? title : @"";
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
	NSInteger row = [table selectedRow];
	NSString *noteID;
	if (row < 0 || (NSUInteger)row >= [rows count])
		return;
	noteID = [[rows objectAtIndex:(NSUInteger)row] objectForKey:@"noteID"];
	[table deselectAll:nil];
	[stripDelegate backlinkStrip:self openNoteID:noteID];
}

@end
