#import "SettingsBridge.h"
#import <dlfcn.h>

@protocol SettingsDetail <NSObject>
+ (id)preferencesURL;
+ (BOOL)isEnabled;
+ (void)setEnabled:(BOOL)enabled;
@end

@protocol RadioSettings <NSObject>
- (BOOL)airplaneMode;
- (void)setAirplaneMode:(BOOL)enabled;
- (void)refresh;
@end

// Keep private frameworks optional and only load them after an explicit action.
static Class detailClass(BOOL airplane) {
#if TARGET_OS_IOS
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dlopen("/System/Library/PrivateFrameworks/Preferences.framework/Preferences", RTLD_LAZY | RTLD_LOCAL);
    });
#endif
    return NSClassFromString(airplane ? @"PSAirplaneModeSettingsDetail" : @"PSLocationServicesSettingsDetail");
}

NSURL *HHJSettingsDestination(BOOL airplane) {
    @try {
        Class<SettingsDetail> detail = detailClass(airplane);
        if (![detail respondsToSelector:@selector(preferencesURL)]) return nil;
        id value = [detail preferencesURL];
        NSURL *url = nil;
        if ([value isKindOfClass:NSURL.class]) url = value;
        if ([value isKindOfClass:NSString.class]) url = [NSURL URLWithString:value];
        NSArray *allowed = @[@"prefs", @"app-prefs", @"settings-navigation"];
        return url.scheme.length && [allowed containsObject:url.scheme.lowercaseString] ? url : nil;
    } @catch (NSException *exception) {
        return nil;
    }
}

static id<RadioSettings> radios(void) {
#if TARGET_OS_IOS
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dlopen("/System/Library/PrivateFrameworks/AppSupport.framework/AppSupport", RTLD_LAZY | RTLD_LOCAL);
    });
#endif
    Class cls = NSClassFromString(@"RadiosPreferences");
    if (![cls instancesRespondToSelector:@selector(airplaneMode)] ||
        ![cls instancesRespondToSelector:@selector(setAirplaneMode:)]) return nil;
    return [[cls alloc] init];
}

static Class<SettingsDetail> airplaneDetail(void) {
    Class cls = detailClass(YES);
    return [cls respondsToSelector:@selector(isEnabled)] &&
           [cls respondsToSelector:@selector(setEnabled:)] ? cls : nil;
}

NSNumber *HHJReadAirplaneMode(void) {
    @try {
        Class<SettingsDetail> detail = airplaneDetail();
        if (detail) return @([detail isEnabled]);
        id<RadioSettings> radio = radios();
        if ([radio respondsToSelector:@selector(refresh)]) [radio refresh];
        return radio ? @([radio airplaneMode]) : nil;
    } @catch (NSException *exception) {
        return nil;
    }
}

BOOL HHJRequestAirplaneMode(BOOL enabled) {
    @try {
        Class<SettingsDetail> detail = airplaneDetail();
        if (detail) {
            [detail setEnabled:enabled];
        } else {
            id<RadioSettings> radio = radios();
            if (!radio) return NO;
            [radio setAirplaneMode:enabled];
        }
        return YES;
    } @catch (NSException *exception) {
        return NO;
    }
}
