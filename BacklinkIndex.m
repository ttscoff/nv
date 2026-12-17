#import "BacklinkIndex.h"
#import "BacklinkParse.h"
#import <CommonCrypto/CommonDigest.h>
#import <CoreFoundation/CFUUID.h>

@implementation NVBacklinkIndex

- (id)init {
	if ((self = [super init])) {
		linksByNoteID = [[NSMutableDictionary alloc] init];
		modifiedByNoteID = [[NSMutableDictionary alloc] init];
		noteIDsByTarget = [[NSMutableDictionary alloc] init];
	}
	return self;
}

- (void)dealloc {
	[linksByNoteID release];
	[modifiedByNoteID release];
	[noteIDsByTarget release];
	[super dealloc];
}

- (void)removeNoteID:(NSString *)noteID {
	NSArray *links;
	NSUInteger i;
	if (!noteID)
		return;
	links = [linksByNoteID objectForKey:noteID];
	for (i = 0; i < [links count]; i++) {
		NSString *target = [[links objectAtIndex:i] objectForKey:@"target"];
		NSMutableArray *ids = [noteIDsByTarget objectForKey:target];
		[ids removeObject:noteID];
		if (target && [ids count] == 0)
			[noteIDsByTarget removeObjectForKey:target];
	}
	[linksByNoteID removeObjectForKey:noteID];
	[modifiedByNoteID removeObjectForKey:noteID];
}

- (void)setLinks:(NSArray *)links forNoteID:(NSString *)noteID modified:(NSTimeInterval)modified {
	NSMutableArray *stored;
	NSUInteger i;
	if (!noteID)
		return;
	[self removeNoteID:noteID];
	stored = [NSMutableArray array];
	for (i = 0; i < [links count]; i++) {
		NSDictionary *link = [links objectAtIndex:i];
		NSString *target = [link objectForKey:@"target"];
		NSMutableArray *ids;
		if (![target length])
			continue;
		[stored addObject:[[link copy] autorelease]];
		ids = [noteIDsByTarget objectForKey:target];
		if (!ids) {
			ids = [NSMutableArray array];
			[noteIDsByTarget setObject:ids forKey:target];
		}
		[ids addObject:noteID];
	}
	[linksByNoteID setObject:stored forKey:noteID];
	[modifiedByNoteID setObject:[NSNumber numberWithDouble:modified] forKey:noteID];
}

- (NSArray *)rowsForTitle:(NSString *)title excludingNoteID:(NSString *)excluding {
	NSString *key = NVBacklinkKeyForTitle(title);
	NSArray *ids = [noteIDsByTarget objectForKey:key];
	NSMutableArray *rows = [NSMutableArray array];
	NSUInteger i, j;
	for (i = 0; i < [ids count]; i++) {
		NSString *noteID = [ids objectAtIndex:i];
		NSArray *links;
		if (excluding && [noteID isEqualToString:excluding])
			continue;
		links = [linksByNoteID objectForKey:noteID];
		for (j = 0; j < [links count]; j++) {
			NSDictionary *link = [links objectAtIndex:j];
			if ([[link objectForKey:@"target"] isEqualToString:key]) {
				[rows addObject:[NSDictionary dictionaryWithObjectsAndKeys:
					noteID, @"noteID",
					[link objectForKey:@"line"], @"line",
					[link objectForKey:@"count"], @"count",
					nil]];
				break;
			}
		}
	}
	return rows;
}

- (NSArray *)outgoingTargetsForNoteID:(NSString *)noteID {
	NSArray *links;
	NSMutableArray *targets;
	NSUInteger i;
	if (!noteID)
		return [NSArray array];
	links = [linksByNoteID objectForKey:noteID];
	if (![links count])
		return [NSArray array];
	targets = [NSMutableArray arrayWithCapacity:[links count]];
	for (i = 0; i < [links count]; i++) {
		NSString *target = [[links objectAtIndex:i] objectForKey:@"target"];
		if ([target length])
			[targets addObject:target];
	}
	return targets;
}

- (NSArray *)incomingNoteIDsForTitle:(NSString *)title {
	NSString *key = NVBacklinkKeyForTitle(title);
	NSArray *ids;
	if (![key length])
		return [NSArray array];
	ids = [noteIDsByTarget objectForKey:key];
	return ids ? [[ids copy] autorelease] : [NSArray array];
}

- (NSDictionary *)propertyList {
	NSMutableDictionary *notes = [NSMutableDictionary dictionary];
	NSEnumerator *keys = [linksByNoteID keyEnumerator];
	NSString *noteID;
	while ((noteID = [keys nextObject])) {
		[notes setObject:[NSDictionary dictionaryWithObjectsAndKeys:
			[modifiedByNoteID objectForKey:noteID], @"modified",
			[linksByNoteID objectForKey:noteID], @"links",
			nil] forKey:noteID];
	}
	return [NSDictionary dictionaryWithObjectsAndKeys:
		[NSNumber numberWithInt:1], @"version",
		notes, @"notes",
		nil];
}

- (BOOL)loadPropertyList:(NSDictionary *)plist {
	NSDictionary *notes;
	NSEnumerator *keys;
	NSString *noteID;
	if (![[plist objectForKey:@"version"] isKindOfClass:[NSNumber class]] || [[plist objectForKey:@"version"] integerValue] != 1)
		return NO;
	notes = [plist objectForKey:@"notes"];
	if (![notes isKindOfClass:[NSDictionary class]])
		return NO;
	[linksByNoteID removeAllObjects];
	[modifiedByNoteID removeAllObjects];
	[noteIDsByTarget removeAllObjects];
	keys = [notes keyEnumerator];
	while ((noteID = [keys nextObject])) {
		NSDictionary *entry = [notes objectForKey:noteID];
		[self setLinks:[entry objectForKey:@"links"] forNoteID:noteID modified:[[entry objectForKey:@"modified"] doubleValue]];
	}
	return YES;
}

- (NSArray *)noteIDsMissingOrStaleAgainstModified:(NSDictionary *)modifiedByLiveID {
	NSMutableArray *stale = [NSMutableArray array];
	NSEnumerator *keys = [modifiedByLiveID keyEnumerator];
	NSString *noteID;
	while ((noteID = [keys nextObject])) {
		NSNumber *stored = [modifiedByNoteID objectForKey:noteID];
		double live = [[modifiedByLiveID objectForKey:noteID] doubleValue];
		if (!stored || fabs([stored doubleValue] - live) > 0.001)
			[stale addObject:noteID];
	}
	return stale;
}

- (void)dropNoteIDsNotIn:(NSSet *)liveIDs {
	NSArray *ids = [[linksByNoteID allKeys] copy];
	NSUInteger i;
	for (i = 0; i < [ids count]; i++) {
		if (![liveIDs containsObject:[ids objectAtIndex:i]])
			[self removeNoteID:[ids objectAtIndex:i]];
	}
	[ids release];
}

@end

NSArray *NVBacklinkSortedRows(NSArray *rows, NSDictionary *titlesByNoteID) {
	return [rows sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
		NSString *ta = [titlesByNoteID objectForKey:[a objectForKey:@"noteID"]];
		NSString *tb = [titlesByNoteID objectForKey:[b objectForKey:@"noteID"]];
		NSComparisonResult cmp;
		if (!ta) ta = @"";
		if (!tb) tb = @"";
		cmp = [ta localizedCaseInsensitiveCompare:tb];
		if (cmp != NSOrderedSame)
			return cmp;
		return [[a objectForKey:@"noteID"] compare:[b objectForKey:@"noteID"]];
	}];
}

NSString *NVBacklinkLibraryPath(NSString *notesDirectory, BOOL singleDatabase) {
	if (singleDatabase)
		return [notesDirectory stringByAppendingPathComponent:@"Notes & Settings"];
	return notesDirectory;
}

NSString *NVBacklinkIndexFilePath(NSString *applicationSupport, NSString *libraryPath) {
	NSData *bytes = [libraryPath dataUsingEncoding:NSUTF8StringEncoding];
	unsigned char digest[CC_SHA256_DIGEST_LENGTH];
	NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
	int i;
	CC_SHA256([bytes bytes], (CC_LONG)[bytes length], digest);
	for (i = 0; i < CC_SHA256_DIGEST_LENGTH; i++)
		[hex appendFormat:@"%02x", digest[i]];
	return [[applicationSupport stringByAppendingPathComponent:@"Backlinks"] stringByAppendingPathComponent:[hex stringByAppendingPathExtension:@"plist"]];
}

NSDictionary *NVBacklinkPlistFromData(NSData *data) {
	id plist;
	if (!data)
		return nil;
	plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
	if (![plist isKindOfClass:[NSDictionary class]])
		return nil;
	if (![[plist objectForKey:@"version"] isKindOfClass:[NSNumber class]] || [[plist objectForKey:@"version"] integerValue] != 1)
		return nil;
	return plist;
}

BOOL NVBacklinkWritePlist(NSDictionary *plist, NSString *path, NSError **error) {
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListXMLFormat_v1_0 options:0 error:error];
	if (!data)
		return NO;
	[[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:NULL];
	return [data writeToFile:path options:NSDataWritingAtomic error:error];
}

NSString *NVBacklinkIDForUUIDBytes(CFUUIDBytes bytes) {
	CFUUIDRef uuid = CFUUIDCreateFromUUIDBytes(NULL, bytes);
	NSString *string = [(NSString *)CFUUIDCreateString(NULL, uuid) autorelease];
	CFRelease(uuid);
	return string;
}
