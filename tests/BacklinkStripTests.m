#import <Foundation/Foundation.h>
#import <stdio.h>
#import "BacklinkStrip.h"

static int gFailures = 0;
static void expectTrue(BOOL cond, const char *what) {
	if (!cond) {
		fprintf(stderr, "FAIL %s\n", what);
		gFailures++;
	}
}

int main(void) {
	expectTrue(NVBacklinkDefaultStripHeight() == 110.0, "four rows under a 22 point header");
	expectTrue(NVBacklinkClampedStripHeight(0, 800, NO) == 110.0, "a zero pref uses the default");
	expectTrue(NVBacklinkClampedStripHeight(200, 800, YES) == 22.0, "collapsed is the header");
	expectTrue(NVBacklinkClampedStripHeight(400, 500, NO) == 380.0, "the body keeps 120 points");
	expectTrue(NVBacklinkClampedStripHeight(10, 800, NO) == 22.0, "below the header rises to the header");
	expectTrue(NVBacklinkClampedStripHeight(200, 100, NO) == 22.0, "a tiny pane keeps the header");
	if (gFailures) {
		fprintf(stderr, "%d backlink strip tests failed\n", gFailures);
		return 1;
	}
	printf("backlink strip tests passed\n");
	return 0;
}
