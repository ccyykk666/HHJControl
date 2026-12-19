#import "SettingsBridge.h"

@interface PSLocationServicesSettingsDetail : NSObject
@end

static id destination;
@implementation PSLocationServicesSettingsDetail
+ (id)preferencesURL { return destination; }
@end

@interface PSAirplaneModeSettingsDetail : NSObject
@end

static BOOL enabled;
static BOOL rejected;
@implementation PSAirplaneModeSettingsDetail
+ (BOOL)isEnabled { return enabled; }
+ (void)setEnabled:(BOOL)value {
    if (rejected) [NSException raise:@"TestDenied" format:@"Denied"];
    enabled = value;
}
@end

int main(void) {
    @autoreleasepool {
        destination = @"prefs:root=Privacy&path=LOCATION";
        NSCAssert([HHJSettingsDestination(NO).absoluteString isEqual:destination], @"string route");
        destination = [NSURL URLWithString:@"settings-navigation://com.apple.Settings.PrivacyAndSecurity/LOCATION"];
        NSCAssert([HHJSettingsDestination(NO) isEqual:destination], @"URL route");
        destination = @"https://example.org";
        NSCAssert(!HHJSettingsDestination(NO), @"reject unrelated schemes");
        NSCAssert(!HHJSettingsDestination(YES), @"missing selector");
        NSCAssert(HHJRequestAirplaneMode(YES) && HHJReadAirplaneMode().boolValue, @"enable");
        rejected = YES;
        NSCAssert(!HHJRequestAirplaneMode(NO) && HHJReadAirplaneMode().boolValue, @"denied");
        rejected = NO;
        NSCAssert(HHJRequestAirplaneMode(NO) && [HHJReadAirplaneMode() isEqual:@NO], @"disable");
    }
    return 0;
}
