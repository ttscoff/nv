#import <Foundation/Foundation.h>

@class NVBacklinkIndex;

static const NSUInteger NVNoteGraphDefaultNodeCap = 50;

/* Builds a neighborhood graph around centerID using both outgoing links and
   incoming backlinks, walking breadth-first by hop up to maxNodes notes.
   Returns @{ @"centerID": ..., @"nodes": @[ @{@"id", @"title", @"hop"} ],
              @"edges": @[ @{@"from", @"to", @"bidirectional"} ],
              @"truncated": @(YES/NO) }, or nil if centerID is missing. */
NSDictionary *NVNoteGraphForCenter(NVBacklinkIndex *index,
                                   NSString *centerID,
                                   NSDictionary *titlesByNoteID,
                                   NSUInteger maxNodes);
