#import <Foundation/Foundation.h>
#import <stdio.h>
#import "BacklinkIndex.h"
#import "BacklinkParse.h"

static int gFailures = 0;

static void expectTrue(BOOL cond, const char *what) {
	if (!cond) {
		fprintf(stderr, "FAIL %s\n", what);
		gFailures++;
	}
}

static NSArray *rowsWithID(NSArray *rows, NSString *noteID) {
	NSMutableArray *found = [NSMutableArray array];
	NSUInteger i;
	for (i = 0; i < [rows count]; i++) {
		if ([[[rows objectAtIndex:i] objectForKey:@"noteID"] isEqualToString:noteID])
			[found addObject:[rows objectAtIndex:i]];
	}
	return found;
}

int main(void) {
	NVBacklinkIndex *index = [[NVBacklinkIndex alloc] init];
	NSArray *links = NVBacklinkLinksInText(@"See [[Cats]]\nAgain [[Cats#nap]]");
	NSArray *replaced;
	NSArray *rows;
	NSDictionary *plist;
	NVBacklinkIndex *loaded;
	NSString *dir;
	NSString *path;
	NSDictionary *bad;
	CFUUIDRef uuid;
	CFUUIDBytes bytes;
	NSString *noteID;

	[index setLinks:links forNoteID:@"B" modified:10];
	[index setLinks:NVBacklinkLinksInText(@"[[Cats]] me") forNoteID:@"A" modified:11];
	rows = [index rowsForTitle:@"cats" excludingNoteID:@"A"];
	expectTrue([rowsWithID(rows, @"B") count] == 1, "an edit target is found case-insensitively");
	expectTrue([rowsWithID(rows, @"A") count] == 0, "the open note is omitted even when it links to itself");
	expectTrue([[[rowsWithID(rows, @"B") objectAtIndex:0] objectForKey:@"count"] unsignedIntegerValue] == 2, "both links on B are counted");

	replaced = NVBacklinkLinksInText(@"[[Dogs]] only");
	[index setLinks:replaced forNoteID:@"B" modified:12];
	expectTrue([[index rowsForTitle:@"Cats" excludingNoteID:nil] count] == 1, "replacing B drops B from Cats and leaves A");
	expectTrue([[[[index rowsForTitle:@"Cats" excludingNoteID:nil] objectAtIndex:0] objectForKey:@"noteID"] isEqualToString:@"A"], "A still links to Cats");
	expectTrue([[[[index rowsForTitle:@"Dogs" excludingNoteID:nil] objectAtIndex:0] objectForKey:@"noteID"] isEqualToString:@"B"], "B now links to Dogs");

	[index removeNoteID:@"A"];
	expectTrue([[index rowsForTitle:@"Cats" excludingNoteID:nil] count] == 0, "delete removes that note's links");

	[index setLinks:NVBacklinkLinksInText(@"[[Old]]") forNoteID:@"B" modified:13];
	expectTrue([[index rowsForTitle:@"Old" excludingNoteID:nil] count] == 1, "the old title still has its link");
	expectTrue([[index rowsForTitle:@"New" excludingNoteID:nil] count] == 0, "a rename does not move other notes onto the new title");

	plist = [index propertyList];
	expectTrue([[plist objectForKey:@"version"] integerValue] == 1, "plist version is 1");
	loaded = [[NVBacklinkIndex alloc] init];
	expectTrue([loaded loadPropertyList:plist], "a version 1 plist loads");
	expectTrue([[loaded rowsForTitle:@"Old" excludingNoteID:nil] count] == 1, "loaded index keeps the link");
	expectTrue(![loaded loadPropertyList:[NSDictionary dictionaryWithObject:[NSNumber numberWithInt:2] forKey:@"version"]], "version 2 is refused");
	expectTrue([[loaded rowsForTitle:@"Old" excludingNoteID:nil] count] == 1, "a refused plist leaves the index in place");

	expectTrue([[loaded noteIDsMissingOrStaleAgainstModified:[NSDictionary dictionaryWithObject:[NSNumber numberWithDouble:99] forKey:@"B"]] containsObject:@"B"], "a changed modified time is stale");
	expectTrue([[loaded noteIDsMissingOrStaleAgainstModified:[NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithDouble:13], @"B", [NSNumber numberWithDouble:1], @"C", nil]] containsObject:@"C"], "a missing note id is stale");
	[loaded dropNoteIDsNotIn:[NSSet setWithObject:@"nobody"]];
	expectTrue([[loaded rowsForTitle:@"Old" excludingNoteID:nil] count] == 0, "notes that are gone are dropped");

	expectTrue(NVBacklinkPlistFromData([@"not a plist" dataUsingEncoding:NSUTF8StringEncoding]) == nil, "unreadable data is nil");
	bad = [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInt:2], @"version", [NSDictionary dictionary], @"notes", nil];
	expectTrue(NVBacklinkPlistFromData([NSPropertyListSerialization dataWithPropertyList:bad format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL]) == nil, "an unknown version is nil");

	rows = [NSArray arrayWithObjects:
			[NSDictionary dictionaryWithObjectsAndKeys:@"b", @"noteID", @"line", @"line", [NSNumber numberWithInt:1], @"count", nil],
			[NSDictionary dictionaryWithObjectsAndKeys:@"a", @"noteID", @"line", @"line", [NSNumber numberWithInt:1], @"count", nil],
			nil];
	rows = NVBacklinkSortedRows(rows, [NSDictionary dictionaryWithObjectsAndKeys:@"Bee", @"b", @"ant", @"a", nil]);
	expectTrue([[[rows objectAtIndex:0] objectForKey:@"noteID"] isEqualToString:@"a"], "rows sort by title, ignoring case");

	dir = NSTemporaryDirectory();
	expectTrue([[NVBacklinkLibraryPath(dir, NO) stringByStandardizingPath] isEqualToString:[dir stringByStandardizingPath]], "a folder library uses the notes folder");
	expectTrue([[NVBacklinkLibraryPath(dir, YES) lastPathComponent] isEqualToString:@"Notes & Settings"], "a database library uses Notes & Settings");
	path = NVBacklinkIndexFilePath(dir, @"/Notes");
	expectTrue([[path lastPathComponent] length] == 70, "sha256 hex plus .plist");
	expectTrue([[path lastPathComponent] hasSuffix:@".plist"], "plist suffix");
	expectTrue([[[path stringByDeletingLastPathComponent] lastPathComponent] isEqualToString:@"Backlinks"], "the file lives in Backlinks");

	expectTrue(NVBacklinkWritePlist(plist, path, NULL), "atomic write succeeds");
	expectTrue(NVBacklinkPlistFromData([NSData dataWithContentsOfFile:path]) != nil, "the written file reads back as version 1");

	uuid = CFUUIDCreate(NULL);
	bytes = CFUUIDGetUUIDBytes(uuid);
	CFRelease(uuid);
	noteID = NVBacklinkIDForUUIDBytes(bytes);
	expectTrue(noteID != nil && [noteID isEqualToString:NVBacklinkIDForUUIDBytes(bytes)], "a note id is stable");

	[index release];
	[loaded release];
	if (gFailures) {
		fprintf(stderr, "%d backlink index tests failed\n", gFailures);
		return 1;
	}
	printf("backlink index tests passed\n");
	return 0;
}
