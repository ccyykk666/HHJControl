#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSURL * _Nullable HHJSettingsDestination(BOOL airplane);
FOUNDATION_EXPORT NSNumber * _Nullable HHJReadAirplaneMode(void);
// YES only means the setter returned; check the state separately.
FOUNDATION_EXPORT BOOL HHJRequestAirplaneMode(BOOL enabled);
