#import "GPSRootListController.h"
#import <notify.h>
#import <spawn.h>

@implementation GPSRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)resetDailyDistance {
    CFPreferencesSetAppValue(CFSTR("dailyDistanceMeters"), (__bridge CFNumberRef)@(0.0), CFSTR("com.user.gpsspeedhud"));
    CFPreferencesAppSynchronize(CFSTR("com.user.gpsspeedhud"));
    notify_post("com.user.gpsspeedhud/ReloadPrefs");
}

- (void)resetPosition {
    CFPreferencesSetAppValue(CFSTR("posX"), NULL, CFSTR("com.user.gpsspeedhud"));
    CFPreferencesSetAppValue(CFSTR("posY"), NULL, CFSTR("com.user.gpsspeedhud"));
    CFPreferencesAppSynchronize(CFSTR("com.user.gpsspeedhud"));
    notify_post("com.user.gpsspeedhud/ReloadPrefs");
}

- (void)respring {
    pid_t pid;
    const char *args[] = {"killall", "-9", "SpringBoard", NULL};
    posix_spawn(&pid, "/var/jb/usr/bin/killall", NULL, NULL, (char *const *)args, NULL);
    if (pid <= 0) {
        posix_spawn(&pid, "/usr/bin/killall", NULL, NULL, (char *const *)args, NULL);
    }
}

@end
