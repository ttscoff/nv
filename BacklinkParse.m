#import "BacklinkParse.h"

NSString *NVBacklinkKeyForTitle(NSString *title) {
	if (![title length])
		return @"";
	CFMutableStringRef folded = CFStringCreateMutableCopy(NULL, 0, (CFStringRef)title);
	CFStringLowercase(folded, NULL);
	NSString *key = [[(NSString *)folded copy] autorelease];
	CFRelease(folded);
	return key;
}

static BOOL NVLineIsFence(NSString *line) {
	NSUInteger i = 0, n = 0;
	unichar marker;
	while (i < [line length] && [[NSCharacterSet whitespaceCharacterSet] characterIsMember:[line characterAtIndex:i]])
		i++;
	if (i >= [line length])
		return NO;
	marker = [line characterAtIndex:i];
	if (marker != '`' && marker != '~')
		return NO;
	while (i < [line length] && [line characterAtIndex:i] == marker) {
		n++;
		i++;
	}
	return n >= 3;
}

static NSString *NVStoredLine(NSString *line) {
	NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	if ([trimmed length] > 240)
		trimmed = [[trimmed substringToIndex:240] stringByAppendingString:@"..."];
	return trimmed;
}

static void NVAddLink(NSMutableDictionary *byTarget, NSMutableArray *order, NSString *target, NSString *line) {
	NSString *key = NVBacklinkKeyForTitle(target);
	NSMutableDictionary *existing = [byTarget objectForKey:key];
	if (existing) {
		[existing setObject:[NSNumber numberWithUnsignedInteger:[[existing objectForKey:@"count"] unsignedIntegerValue] + 1] forKey:@"count"];
		return;
	}
	existing = [NSMutableDictionary dictionaryWithObjectsAndKeys:
				key, @"target",
				NVStoredLine(line), @"line",
				[NSNumber numberWithUnsignedInteger:1], @"count",
				nil];
	[byTarget setObject:existing forKey:key];
	[order addObject:key];
}

static void NVScanLine(NSString *line, NSMutableDictionary *byTarget, NSMutableArray *order) {
	NSUInteger i = 0;
	while (i + 1 < [line length]) {
		NSRange open = [line rangeOfString:@"[[" options:NSLiteralSearch range:NSMakeRange(i, [line length] - i)];
		NSRange close;
		NSString *interior;
		NSString *target;
		NSRange hash;
		unichar first, last;
		if (open.location == NSNotFound)
			return;
		close = [line rangeOfString:@"]]" options:NSLiteralSearch range:NSMakeRange(NSMaxRange(open), [line length] - NSMaxRange(open))];
		if (close.location == NSNotFound)
			return;
		interior = [line substringWithRange:NSMakeRange(NSMaxRange(open), close.location - NSMaxRange(open))];
		i = NSMaxRange(close);
		if (![interior length])
			continue;
		if ([interior rangeOfString:@"["].location != NSNotFound || [interior rangeOfString:@"]"].location != NSNotFound)
			continue;
		first = [interior characterAtIndex:0];
		last = [interior characterAtIndex:[interior length] - 1];
		if ([[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:first] ||
			[[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:last])
			continue;
		hash = [interior rangeOfString:@"#"];
		if (hash.location == NSNotFound) {
			NVAddLink(byTarget, order, interior, line);
			continue;
		}
		target = [[interior substringToIndex:hash.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
		if ([target length])
			NVAddLink(byTarget, order, target, line);
	}
}

NSArray *NVBacklinkLinksInText(NSString *text) {
	NSMutableDictionary *byTarget = [NSMutableDictionary dictionary];
	NSMutableArray *order = [NSMutableArray array];
	NSMutableArray *links = [NSMutableArray array];
	NSArray *lines;
	NSUInteger i;
	BOOL fenced = NO;
	if (![text length])
		return [NSArray array];
	lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
	for (i = 0; i < [lines count]; i++) {
		NSString *line = [lines objectAtIndex:i];
		if (NVLineIsFence(line)) {
			fenced = !fenced;
			continue;
		}
		if (!fenced)
			NVScanLine(line, byTarget, order);
	}
	for (i = 0; i < [order count]; i++)
		[links addObject:[byTarget objectForKey:[order objectAtIndex:i]]];
	return links;
}
