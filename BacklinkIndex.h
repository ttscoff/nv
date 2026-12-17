#import <Foundation/Foundation.h>
#import <CoreFoundation/CFUUID.h>

@interface NVBacklinkIndex : NSObject {
	NSMutableDictionary *linksByNoteID;
	NSMutableDictionary *modifiedByNoteID;
	NSMutableDictionary *noteIDsByTarget;
}
- (void)setLinks:(NSArray *)links forNoteID:(NSString *)noteID modified:(NSTimeInterval)modified;
- (void)removeNoteID:(NSString *)noteID;
- (NSArray *)rowsForTitle:(NSString *)title excludingNoteID:(NSString *)noteID;
- (NSArray *)outgoingTargetsForNoteID:(NSString *)noteID;
- (NSArray *)incomingNoteIDsForTitle:(NSString *)title;
- (NSDictionary *)propertyList;
- (BOOL)loadPropertyList:(NSDictionary *)plist;
- (NSArray *)noteIDsMissingOrStaleAgainstModified:(NSDictionary *)modifiedByNoteID;
- (void)dropNoteIDsNotIn:(NSSet *)liveIDs;
@end

NSString *NVBacklinkIDForUUIDBytes(CFUUIDBytes bytes);
NSArray *NVBacklinkSortedRows(NSArray *rows, NSDictionary *titlesByNoteID);
NSString *NVBacklinkLibraryPath(NSString *notesDirectory, BOOL singleDatabase);
NSString *NVBacklinkIndexFilePath(NSString *applicationSupport, NSString *libraryPath);
NSDictionary *NVBacklinkPlistFromData(NSData *data);
BOOL NVBacklinkWritePlist(NSDictionary *plist, NSString *path, NSError **error);
