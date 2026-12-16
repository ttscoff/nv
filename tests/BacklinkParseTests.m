#import <Foundation/Foundation.h>
#import <stdio.h>
#import "BacklinkParse.h"

static int gFailures = 0;

static void expectTrue(BOOL cond, const char *what) {
	if (!cond) {
		fprintf(stderr, "FAIL %s\n", what);
		gFailures++;
	}
}

static NSDictionary *linkFor(NSArray *links, NSString *target) {
	NSString *key = NVBacklinkKeyForTitle(target);
	NSUInteger i;
	for (i = 0; i < [links count]; i++) {
		NSDictionary *link = [links objectAtIndex:i];
		if ([[link objectForKey:@"target"] isEqualToString:key])
			return link;
	}
	return nil;
}

int main(void) {
	NSArray *cats = NVBacklinkLinksInText(@"See [[Cats]] today.");
	expectTrue([cats count] == 1, "one exact link");
	expectTrue([[[cats objectAtIndex:0] objectForKey:@"target"] isEqualToString:NVBacklinkKeyForTitle(@"Cats")], "exact key");
	expectTrue([[[cats objectAtIndex:0] objectForKey:@"count"] unsignedIntegerValue] == 1, "exact count");

	NSArray *folded = NVBacklinkLinksInText(@"[[cats]]");
	expectTrue([[[folded objectAtIndex:0] objectForKey:@"target"] isEqualToString:NVBacklinkKeyForTitle(@"Cats")], "case folds to the same key");

	NSDictionary *frag = linkFor(NVBacklinkLinksInText(@"[[Cats#habits]] and [[Cats#habits|label]]"), @"Cats");
	expectTrue(frag && [[frag objectForKey:@"count"] unsignedIntegerValue] == 2, "fragment and fragment-label both count");

	NSDictionary *pipe = linkFor(NVBacklinkLinksInText(@"[[Cats|felines]]"), @"Cats|felines");
	expectTrue(pipe != nil, "a pipe with no hash stays in the target");
	expectTrue(linkFor(NVBacklinkLinksInText(@"[[Cats|felines]]"), @"Cats") == nil, "a pipe with no hash is not the bare title");

	expectTrue([NVBacklinkLinksInText(@"[[#section]]") count] == 0, "empty target points nowhere");
	expectTrue([NVBacklinkLinksInText(@"[[ Cats]]") count] == 0, "leading space is rejected");
	expectTrue([NVBacklinkLinksInText(@"[[Cats ]]") count] == 0, "trailing space is rejected");
	expectTrue([NVBacklinkLinksInText(@"[[foo[bar]]") count] == 0, "a bracket inside is rejected");

	NSString *fenced = @"Before [[Cats]]\n```objc\n[[Cats]]\n```\n~~~\n[[Cats]]\n~~~\nAfter [[Dogs]]";
	NSArray *fenceLinks = NVBacklinkLinksInText(fenced);
	expectTrue(linkFor(fenceLinks, @"Cats") != nil && [[linkFor(fenceLinks, @"Cats") objectForKey:@"count"] unsignedIntegerValue] == 1, "fences skip backticks and tildes");
	expectTrue(linkFor(fenceLinks, @"Dogs") != nil, "a link after a closed fence remains");
	expectTrue([NVBacklinkLinksInText(@"```\n[[Cats]]\nno close") count] == 0, "an unclosed fence runs to the end");
	expectTrue([NVBacklinkLinksInText(@"`[[Cats]]`") count] == 1, "inline code still counts");

	NSArray *lines = NVBacklinkLinksInText(@"[[Cats]] first\nsecond [[Cats]] [[Cats]]");
	NSDictionary *first = linkFor(lines, @"Cats");
	expectTrue([[first objectForKey:@"line"] isEqualToString:@"[[Cats]] first"], "the first line is kept");
	expectTrue([[first objectForKey:@"count"] unsignedIntegerValue] == 3, "later links and two on one line are counted");

	NSString *longLine = [[@"[[" stringByAppendingString:[@"x" stringByPaddingToLength:300 withString:@"x" startingAtIndex:0]] stringByAppendingString:@"]]"];
	NSDictionary *cut = [NVBacklinkLinksInText(longLine) objectAtIndex:0];
	expectTrue([[cut objectForKey:@"line"] length] == 243, "a long line is 240 characters plus ...");
	expectTrue([[cut objectForKey:@"line"] hasSuffix:@"..."], "the cut line ends with ...");

	if (gFailures) {
		fprintf(stderr, "%d backlink parse tests failed\n", gFailures);
		return 1;
	}
	printf("backlink parse tests passed\n");
	return 0;
}
