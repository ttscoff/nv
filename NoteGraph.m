#import "NoteGraph.h"
#import "BacklinkIndex.h"
#import "BacklinkParse.h"

static NSArray *NVNoteGraphSortedNoteIDs(NSSet *noteIDs, NSDictionary *titlesByNoteID) {
	return [[noteIDs allObjects] sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
		NSString *ta = [titlesByNoteID objectForKey:a];
		NSString *tb = [titlesByNoteID objectForKey:b];
		NSComparisonResult cmp;
		if (!ta) ta = @"";
		if (!tb) tb = @"";
		cmp = [ta localizedCaseInsensitiveCompare:tb];
		if (cmp != NSOrderedSame)
			return cmp;
		return [(NSString *)a compare:(NSString *)b];
	}];
}

static NSString *NVNoteGraphPairKey(NSString *a, NSString *b) {
	if ([a compare:b] == NSOrderedAscending)
		return [NSString stringWithFormat:@"%@\t%@", a, b];
	return [NSString stringWithFormat:@"%@\t%@", b, a];
}

NSDictionary *NVNoteGraphForCenter(NVBacklinkIndex *index,
                                   NSString *centerID,
                                   NSDictionary *titlesByNoteID,
                                   NSUInteger maxNodes) {
	NSMutableDictionary *noteIDsByTitleKey;
	NSMutableDictionary *visitedHop;
	NSMutableArray *queue;
	NSMutableArray *orderedIDs;
	NSMutableArray *nodes;
	NSMutableArray *edges;
	NSMutableDictionary *edgeIndexByPair;
	NSEnumerator *idEnum;
	NSString *liveID;
	NSUInteger head = 0;
	BOOL truncated = NO;
	NSUInteger i, j;

	if (!index || !centerID || ![titlesByNoteID objectForKey:centerID])
		return nil;
	if (maxNodes == 0)
		maxNodes = NVNoteGraphDefaultNodeCap;

	noteIDsByTitleKey = [NSMutableDictionary dictionary];
	idEnum = [titlesByNoteID keyEnumerator];
	while ((liveID = [idEnum nextObject])) {
		NSString *title = [titlesByNoteID objectForKey:liveID];
		NSString *key = NVBacklinkKeyForTitle(title);
		NSMutableArray *bucket;
		if (![key length])
			continue;
		bucket = [noteIDsByTitleKey objectForKey:key];
		if (!bucket) {
			bucket = [NSMutableArray array];
			[noteIDsByTitleKey setObject:bucket forKey:key];
		}
		[bucket addObject:liveID];
	}

	visitedHop = [NSMutableDictionary dictionary];
	queue = [NSMutableArray array];
	orderedIDs = [NSMutableArray array];

	[visitedHop setObject:[NSNumber numberWithUnsignedInteger:0] forKey:centerID];
	[queue addObject:centerID];
	[orderedIDs addObject:centerID];

	while (head < [queue count]) {
		NSString *currID = [queue objectAtIndex:head++];
		NSUInteger currHop = [[visitedHop objectForKey:currID] unsignedIntegerValue];
		NSString *currTitle = [titlesByNoteID objectForKey:currID];
		NSMutableSet *candidates = [NSMutableSet set];
		NSArray *outgoing = [index outgoingTargetsForNoteID:currID];
		NSArray *incoming = [index incomingNoteIDsForTitle:currTitle];
		NSArray *sortedCandidates;

		for (i = 0; i < [outgoing count]; i++) {
			NSArray *matches = [noteIDsByTitleKey objectForKey:[outgoing objectAtIndex:i]];
			for (j = 0; j < [matches count]; j++) {
				NSString *targetID = [matches objectAtIndex:j];
				if (![targetID isEqualToString:currID])
					[candidates addObject:targetID];
			}
		}

		for (i = 0; i < [incoming count]; i++) {
			NSString *sourceID = [incoming objectAtIndex:i];
			if (![sourceID isEqualToString:currID] && [titlesByNoteID objectForKey:sourceID])
				[candidates addObject:sourceID];
		}

		sortedCandidates = NVNoteGraphSortedNoteIDs(candidates, titlesByNoteID);
		for (i = 0; i < [sortedCandidates count]; i++) {
			NSString *neighborID = [sortedCandidates objectAtIndex:i];
			if ([visitedHop objectForKey:neighborID])
				continue;
			if ([orderedIDs count] >= maxNodes) {
				truncated = YES;
				continue;
			}
			[visitedHop setObject:[NSNumber numberWithUnsignedInteger:currHop + 1] forKey:neighborID];
			[orderedIDs addObject:neighborID];
			[queue addObject:neighborID];
		}
	}

	nodes = [NSMutableArray arrayWithCapacity:[orderedIDs count]];
	for (i = 0; i < [orderedIDs count]; i++) {
		NSString *nid = [orderedIDs objectAtIndex:i];
		NSString *title = [titlesByNoteID objectForKey:nid];
		[nodes addObject:[NSDictionary dictionaryWithObjectsAndKeys:
			nid, @"id",
			title ? title : @"", @"title",
			[visitedHop objectForKey:nid], @"hop",
			nil]];
	}

	/* Collect one edge per connected pair of included notes. If both directions
	   exist, mark the single edge bidirectional instead of drawing duplicates. */
	edges = [NSMutableArray array];
	edgeIndexByPair = [NSMutableDictionary dictionary];
	for (i = 0; i < [orderedIDs count]; i++) {
		NSString *fromID = [orderedIDs objectAtIndex:i];
		NSArray *outgoing = [index outgoingTargetsForNoteID:fromID];
		for (j = 0; j < [outgoing count]; j++) {
			NSArray *matches = [noteIDsByTitleKey objectForKey:[outgoing objectAtIndex:j]];
			NSUInteger k;
			for (k = 0; k < [matches count]; k++) {
				NSString *toID = [matches objectAtIndex:k];
				NSString *pairKey;
				NSNumber *existingIdx;
				if ([toID isEqualToString:fromID] || ![visitedHop objectForKey:toID])
					continue;
				pairKey = NVNoteGraphPairKey(fromID, toID);
				existingIdx = [edgeIndexByPair objectForKey:pairKey];
				if (existingIdx) {
					NSMutableDictionary *existing = [edges objectAtIndex:[existingIdx unsignedIntegerValue]];
					if ([[existing objectForKey:@"from"] isEqualToString:toID] &&
						[[existing objectForKey:@"to"] isEqualToString:fromID]) {
						[existing setObject:[NSNumber numberWithBool:YES] forKey:@"bidirectional"];
					}
				} else {
					NSMutableDictionary *edge = [NSMutableDictionary dictionaryWithObjectsAndKeys:
						fromID, @"from",
						toID, @"to",
						[NSNumber numberWithBool:NO], @"bidirectional",
						nil];
					[edgeIndexByPair setObject:[NSNumber numberWithUnsignedInteger:[edges count]] forKey:pairKey];
					[edges addObject:edge];
				}
			}
		}
	}

	return [NSDictionary dictionaryWithObjectsAndKeys:
		centerID, @"centerID",
		nodes, @"nodes",
		edges, @"edges",
		[NSNumber numberWithBool:truncated], @"truncated",
		nil];
}
