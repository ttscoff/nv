#import <Foundation/Foundation.h>
#import <stdio.h>
#import "BacklinkParse.h"
#import "BacklinkIndex.h"
#import "NoteGraph.h"

static int gFailures = 0;

static void expectTrue(BOOL cond, const char *what) {
	if (!cond) {
		fprintf(stderr, "FAIL %s\n", what);
		gFailures++;
	}
}

static NSDictionary *nodeFor(NSDictionary *graph, NSString *nid) {
	NSArray *nodes = [graph objectForKey:@"nodes"];
	NSUInteger i;
	for (i = 0; i < [nodes count]; i++) {
		NSDictionary *n = [nodes objectAtIndex:i];
		if ([[n objectForKey:@"id"] isEqualToString:nid])
			return n;
	}
	return nil;
}

static NSDictionary *edgeBetween(NSDictionary *graph, NSString *a, NSString *b) {
	NSArray *edges = [graph objectForKey:@"edges"];
	NSUInteger i;
	for (i = 0; i < [edges count]; i++) {
		NSDictionary *e = [edges objectAtIndex:i];
		NSString *from = [e objectForKey:@"from"];
		NSString *to = [e objectForKey:@"to"];
		if (([from isEqualToString:a] && [to isEqualToString:b]) ||
			([from isEqualToString:b] && [to isEqualToString:a]))
			return e;
	}
	return nil;
}

int main(void) {
	NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
	NVBacklinkIndex *index = [[[NVBacklinkIndex alloc] init] autorelease];
	NSDictionary *titles = [NSDictionary dictionaryWithObjectsAndKeys:
		@"Center", @"c",
		@"Outgoing", @"out",
		@"Incoming", @"in",
		@"Mutual", @"mut",
		@"HopTwo", @"h2",
		@"HopThree", @"h3",
		@"Island", @"iso",
		nil];

	/* Center links to Outgoing, Mutual, itself, and a missing note. */
	[index setLinks:NVBacklinkLinksInText(@"See [[outgoing]], [[Outgoing#sec]], [[Mutual]], [[Center]], and [[Ghost]].")
		  forNoteID:@"c" modified:1];
	/* Incoming links to Center. */
	[index setLinks:NVBacklinkLinksInText(@"Back to [[center]].") forNoteID:@"in" modified:1];
	/* Mutual links back to Center. */
	[index setLinks:NVBacklinkLinksInText(@"Also [[Center]].") forNoteID:@"mut" modified:1];
	/* Outgoing links to HopTwo; HopTwo links to HopThree. */
	[index setLinks:NVBacklinkLinksInText(@"Next [[HopTwo]].") forNoteID:@"out" modified:1];
	[index setLinks:NVBacklinkLinksInText(@"Far [[HopThree]].") forNoteID:@"h2" modified:1];
	/* Island links nowhere and nobody links to it. */
	[index setLinks:NVBacklinkLinksInText(@"Alone.") forNoteID:@"iso" modified:1];

	NSDictionary *graph = NVNoteGraphForCenter(index, @"c", titles, 50);
	expectTrue(graph != nil, "graph builds for valid center");
	expectTrue([[graph objectForKey:@"nodes"] count] == 6, "includes center + 5 reachable notes, excludes island and ghost");
	expectTrue([[nodeFor(graph, @"c") objectForKey:@"hop"] unsignedIntegerValue] == 0, "center is hop 0");
	expectTrue([[nodeFor(graph, @"out") objectForKey:@"hop"] unsignedIntegerValue] == 1, "outgoing neighbor is hop 1");
	expectTrue([[nodeFor(graph, @"in") objectForKey:@"hop"] unsignedIntegerValue] == 1, "incoming neighbor is hop 1");
	expectTrue([[nodeFor(graph, @"mut") objectForKey:@"hop"] unsignedIntegerValue] == 1, "mutual neighbor is hop 1");
	expectTrue([[nodeFor(graph, @"h2") objectForKey:@"hop"] unsignedIntegerValue] == 2, "second hop is hop 2");
	expectTrue([[nodeFor(graph, @"h3") objectForKey:@"hop"] unsignedIntegerValue] == 3, "third hop is hop 3");
	expectTrue(nodeFor(graph, @"iso") == nil, "disconnected note is excluded");

	/* Edges: no self-link, multiple links collapsed, mutual is single bidirectional edge. */
	expectTrue([[graph objectForKey:@"edges"] count] == 5, "five unique edges total");
	expectTrue(edgeBetween(graph, @"c", @"c") == nil, "self-link omitted");
	expectTrue(edgeBetween(graph, @"c", @"out") != nil, "center to outgoing edge present");
	expectTrue(![[edgeBetween(graph, @"c", @"out") objectForKey:@"bidirectional"] boolValue], "one-way edge not bidirectional");
	expectTrue(edgeBetween(graph, @"c", @"in") != nil, "incoming to center edge present");
	expectTrue([[edgeBetween(graph, @"c", @"mut") objectForKey:@"bidirectional"] boolValue], "mutual link is one bidirectional edge");
	expectTrue(![[graph objectForKey:@"truncated"] boolValue], "not truncated under cap");

	/* BFS cap prefers closer hops and sets truncated. */
	NSDictionary *capped = NVNoteGraphForCenter(index, @"c", titles, 4);
	expectTrue([[capped objectForKey:@"nodes"] count] == 4, "respects node cap of 4");
	expectTrue(nodeFor(capped, @"c") != nil && nodeFor(capped, @"in") != nil &&
			   nodeFor(capped, @"mut") != nil && nodeFor(capped, @"out") != nil,
			   "keeps center and all hop-1 neighbors before hop-2");
	expectTrue(nodeFor(capped, @"h2") == nil && nodeFor(capped, @"h3") == nil, "omits farther hops past cap");
	expectTrue([[capped objectForKey:@"truncated"] boolValue], "marks truncated when cap hit");

	/* Empty neighborhood contains only the center and zero edges. */
	NSDictionary *alone = NVNoteGraphForCenter(index, @"iso", titles, 50);
	expectTrue([[alone objectForKey:@"nodes"] count] == 1, "island graph has only center node");
	expectTrue([[alone objectForKey:@"edges"] count] == 0, "island graph has zero edges");

	[pool release];
	if (gFailures) {
		fprintf(stderr, "%d note graph tests failed\n", gFailures);
		return 1;
	}
	printf("note graph tests passed\n");
	return 0;
}
