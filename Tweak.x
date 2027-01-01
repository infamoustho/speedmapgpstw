#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>
#import <notify.h>

static CFStringRef const kPrefsDomain = CFSTR("com.user.gpsspeedhud");
static NSString *const kReloadPrefsNotification = @"com.user.gpsspeedhud/ReloadPrefs";

@interface CLLocationManager (Private)
+ (void)setAuthorizationStatusByType:(CLAuthorizationStatus)type forBundleIdentifier:(NSString *)bundleIdentifier;
- (instancetype)initWithEffectiveBundleIdentifier:(NSString *)bundleIdentifier;
- (instancetype)initWithEffectiveBundlePath:(NSString *)bundlePath;
@end

static BOOL PrefBool(CFStringRef key, BOOL defaultValue) {
    CFPropertyListRef val = CFPreferencesCopyAppValue(key, kPrefsDomain);
    if (!val) return defaultValue;
    BOOL result = defaultValue;
    if (CFGetTypeID(val) == CFBooleanGetTypeID()) {
        result = CFBooleanGetValue((CFBooleanRef)val);
    } else if (CFGetTypeID(val) == CFNumberGetTypeID()) {
        int num = 0;
        CFNumberGetValue((CFNumberRef)val, kCFNumberIntType, &num);
        result = (num != 0);
    }
    CFRelease(val);
    return result;
}

static NSInteger PrefInt(CFStringRef key, NSInteger defaultValue) {
    CFPropertyListRef val = CFPreferencesCopyAppValue(key, kPrefsDomain);
    if (!val) return defaultValue;
    NSInteger result = defaultValue;
    if (CFGetTypeID(val) == CFNumberGetTypeID()) {
        CFNumberGetValue((CFNumberRef)val, kCFNumberNSIntegerType, &result);
    }
    CFRelease(val);
    return result;
}

static double PrefDouble(CFStringRef key, double defaultValue, BOOL *exists) {
    CFPropertyListRef val = CFPreferencesCopyAppValue(key, kPrefsDomain);
    if (!val) {
        if (exists) *exists = NO;
        return defaultValue;
    }
    double result = defaultValue;
    if (CFGetTypeID(val) == CFNumberGetTypeID()) {
        CFNumberGetValue((CFNumberRef)val, kCFNumberDoubleType, &result);
        if (exists) *exists = YES;
    } else if (exists) {
        *exists = NO;
    }
    CFRelease(val);
    return result;
}

static NSString *PrefString(CFStringRef key, NSString *defaultValue) {
    CFPropertyListRef val = CFPreferencesCopyAppValue(key, kPrefsDomain);
    if (!val) return defaultValue;
    NSString *result = defaultValue;
    if (CFGetTypeID(val) == CFStringGetTypeID()) {
        result = [(__bridge NSString *)val copy];
    }
    CFRelease(val);
    return result;
}

static void SetPrefBool(CFStringRef key, BOOL value) {
    CFPreferencesSetAppValue(key, value ? kCFBooleanTrue : kCFBooleanFalse, kPrefsDomain);
    CFPreferencesAppSynchronize(kPrefsDomain);
}

static void SetPrefDouble(CFStringRef key, double value) {
    CFNumberRef num = CFNumberCreate(kCFAllocatorDefault, kCFNumberDoubleType, &value);
    if (num) {
        CFPreferencesSetAppValue(key, num, kPrefsDomain);
        CFPreferencesAppSynchronize(kPrefsDomain);
        CFRelease(num);
    }
}

static void SetPrefString(CFStringRef key, NSString *value) {
    CFPreferencesSetAppValue(key, (__bridge CFStringRef)value, kPrefsDomain);
    CFPreferencesAppSynchronize(kPrefsDomain);
}

static NSString *TodayDateString(void) {
    static NSDateFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyy-MM-dd";
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    });
    return [formatter stringFromDate:[NSDate date]];
}

@interface GPSSpeedWindow : UIWindow
@end

@implementation GPSSpeedWindow

- (BOOL)_canAffectStatusBarAppearance {
    return NO;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hitView = [super hitTest:point withEvent:event];
    if (hitView == self || hitView == self.rootViewController.view) {
        return nil;
    }
    return hitView;
}

@end

@interface GPSSpeedHUDController : UIViewController <CLLocationManagerDelegate>
@property (nonatomic, strong) UIVisualEffectView *pillView;
@property (nonatomic, strong) UILabel *speedLabel;
@property (nonatomic, strong) UILabel *distanceLabel;
@property (nonatomic, strong) UIView *leftNotchTrigger;
@property (nonatomic, strong) UIView *rightNotchTrigger;
@property (nonatomic, strong) CLLocationManager *locationManager;
@property (nonatomic, assign) NSInteger locationSourceIndex;
@property (nonatomic, strong) CLLocation *lastValidLocation;
@property (nonatomic, strong) NSString *currentDateString;
@property (nonatomic, assign) double dailyDistanceMeters;
@property (nonatomic, assign) NSTimeInterval lastSaveTimestamp;
@property (nonatomic, assign) double targetSpeedMPS;
@property (nonatomic, assign) double displayedSpeedMPS;
@property (nonatomic, assign) BOOL hasValidSpeed;
@property (nonatomic, assign) NSInteger currentColorTier; // -1: none, 0: green, 1: yellow, 2: red
@property (nonatomic, strong) NSTimer *speedTimer;
@property (nonatomic, assign) BOOL isEnabled;
@property (nonatomic, assign) BOOL isPaused;
@property (nonatomic, assign) BOOL useMPH;
@property (nonatomic, assign) BOOL showDailyDistance;
@property (nonatomic, assign) BOOL colorBySpeed;
@property (nonatomic, assign) BOOL notchOverlayMode;
@property (nonatomic, assign) double notchOffsetY;
@property (nonatomic, assign) BOOL autoHideWhenStopped;
@property (nonatomic, assign) BOOL isAutoHidden;
@property (nonatomic, assign) NSTimeInterval stoppedSinceTimestamp;
@property (nonatomic, assign) double hudScale;
@property (nonatomic, strong) UIPanGestureRecognizer *panGesture;
@property (nonatomic, assign) BOOL autoPauseOnLock;
@property (nonatomic, assign) BOOL notchTapEnabled;
@property (nonatomic, assign) NSInteger notchCorner; // 0: Left, 1: Right, 2: Both
@property (nonatomic, assign) BOOL isScreenLocked;
@end

@implementation GPSSpeedHUDController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    self.isPaused = NO;
    self.isScreenLocked = NO;
    self.lastSaveTimestamp = 0;

    [self setupPillView];
    [self setupNotchTriggers];
    [self setupLocationManager];
    [self loadPreferencesAndApply];
    [self registerObservers];
}

- (void)setupPillView {
    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark];
    self.pillView = [[UIVisualEffectView alloc] initWithEffect:blur];
    self.pillView.frame = CGRectMake(16.0, 56.0, 108.0, 46.0);
    self.pillView.layer.cornerRadius = 18.0;
    self.pillView.layer.masksToBounds = YES;
    self.pillView.layer.borderWidth = 0.5;
    self.pillView.layer.borderColor = [[UIColor colorWithWhite:1.0 alpha:0.22] CGColor];

    self.speedLabel = [[UILabel alloc] initWithFrame:CGRectMake(6.0, 4.0, 96.0, 22.0)];
    self.speedLabel.textAlignment = NSTextAlignmentCenter;
    self.speedLabel.textColor = [UIColor whiteColor];
    self.speedLabel.font = [UIFont monospacedDigitSystemFontOfSize:14.0 weight:UIFontWeightHeavy];
    self.speedLabel.text = @"-- km/h";

    self.distanceLabel = [[UILabel alloc] initWithFrame:CGRectMake(6.0, 25.0, 96.0, 16.0)];
    self.distanceLabel.textAlignment = NSTextAlignmentCenter;
    self.distanceLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    self.distanceLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightBold];
    self.distanceLabel.text = @"0.0 km";

    [self.pillView.contentView addSubview:self.speedLabel];
    [self.pillView.contentView addSubview:self.distanceLabel];
    [self.view addSubview:self.pillView];

    self.panGesture = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.pillView addGestureRecognizer:self.panGesture];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    [self.pillView addGestureRecognizer:tap];

    UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
    longPress.minimumPressDuration = 0.5;
    [self.pillView addGestureRecognizer:longPress];
}

- (void)setupNotchTriggers {
    CGFloat screenWidth = CGRectGetWidth(self.view.bounds);
    CGFloat triggerWidth = 96.0;
    CGFloat triggerHeight = 42.0;

    self.leftNotchTrigger = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, triggerWidth, triggerHeight)];
    self.leftNotchTrigger.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.001];
    self.leftNotchTrigger.autoresizingMask = UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleBottomMargin;
    UITapGestureRecognizer *leftTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleNotchCornerTap:)];
    [self.leftNotchTrigger addGestureRecognizer:leftTap];
    [self.view addSubview:self.leftNotchTrigger];

    self.rightNotchTrigger = [[UIView alloc] initWithFrame:CGRectMake(screenWidth - triggerWidth, 0.0, triggerWidth, triggerHeight)];
    self.rightNotchTrigger.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.001];
    self.rightNotchTrigger.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleBottomMargin;
    UITapGestureRecognizer *rightTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleNotchCornerTap:)];
    [self.rightNotchTrigger addGestureRecognizer:rightTap];
    [self.view addSubview:self.rightNotchTrigger];
}

- (void)setupLocationManager {
    self.locationSourceIndex = 0;
    [self initLocationManagerForCurrentSource];
}

- (void)initLocationManagerForCurrentSource {
    if (self.locationManager) {
        [self.locationManager stopUpdatingLocation];
        self.locationManager.delegate = nil;
        self.locationManager = nil;
    }

    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"com.apple.springboard";
    CLLocationManager *mgr = nil;

    @try {
        switch (self.locationSourceIndex) {
            case 0:
                if ([CLLocationManager respondsToSelector:@selector(setAuthorizationStatusByType:forBundleIdentifier:)]) {
                    [CLLocationManager setAuthorizationStatusByType:kCLAuthorizationStatusAuthorizedAlways forBundleIdentifier:bundleID];
                }
                mgr = [[CLLocationManager alloc] init];
                break;
            case 1:
                if ([CLLocationManager instancesRespondToSelector:@selector(initWithEffectiveBundlePath:)]) {
                    mgr = [[CLLocationManager alloc] initWithEffectiveBundlePath:@"/System/Library/LocationBundles/TimeZone.bundle"];
                }
                break;
            case 2:
                if ([CLLocationManager instancesRespondToSelector:@selector(initWithEffectiveBundlePath:)]) {
                    mgr = [[CLLocationManager alloc] initWithEffectiveBundlePath:@"/System/Library/LocationBundles/Traffic.bundle"];
                }
                break;
            case 3:
                if ([CLLocationManager instancesRespondToSelector:@selector(initWithEffectiveBundleIdentifier:)]) {
                    mgr = [[CLLocationManager alloc] initWithEffectiveBundleIdentifier:@"com.apple.weather"];
                }
                break;
            case 4:
                if ([CLLocationManager instancesRespondToSelector:@selector(initWithEffectiveBundleIdentifier:)]) {
                    mgr = [[CLLocationManager alloc] initWithEffectiveBundleIdentifier:@"com.apple.Maps"];
                }
                break;
            default:
                break;
        }
    } @catch (NSException *exception) {
        mgr = nil;
    }

    if (!mgr && self.locationSourceIndex < 4) {
        self.locationSourceIndex++;
        [self initLocationManagerForCurrentSource];
        return;
    }

    if (!mgr) {
        self.speedLabel.text = @"NO GPS";
        self.distanceLabel.text = @"NoAuth";
        return;
    }

    self.locationManager = mgr;
    self.locationManager.delegate = self;
    self.locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation;
    self.locationManager.distanceFilter = kCLDistanceFilterNone;
    self.locationManager.activityType = CLActivityTypeOtherNavigation;
    self.locationManager.pausesLocationUpdatesAutomatically = NO;

    CLAuthorizationStatus status = self.locationManager.authorizationStatus;
    if (status == kCLAuthorizationStatusDenied || status == kCLAuthorizationStatusRestricted) {
        if (self.locationSourceIndex < 4) {
            self.locationSourceIndex++;
            [self initLocationManagerForCurrentSource];
            return;
        }
    } else if (status == kCLAuthorizationStatusNotDetermined) {
        [self.locationManager requestAlwaysAuthorization];
    }
}

- (void)syncDailyDistanceForToday {
    NSString *today = TodayDateString();
    NSString *savedDate = PrefString(CFSTR("dailyDistanceDate"), @"");
    if (![today isEqualToString:savedDate]) {
        self.currentDateString = today;
        self.dailyDistanceMeters = 0.0;
        SetPrefString(CFSTR("dailyDistanceDate"), today);
        SetPrefDouble(CFSTR("dailyDistanceMeters"), 0.0);
    } else {
        self.currentDateString = savedDate;
        BOOL distExists = NO;
        self.dailyDistanceMeters = PrefDouble(CFSTR("dailyDistanceMeters"), 0.0, &distExists);
    }
    [self updateDistanceLabel];
}

- (void)updateDistanceLabel {
    if (self.useMPH) {
        double miles = self.dailyDistanceMeters / 1609.344;
        self.distanceLabel.text = [NSString stringWithFormat:@"%.1f mi", miles];
    } else {
        double km = self.dailyDistanceMeters / 1000.0;
        self.distanceLabel.text = [NSString stringWithFormat:@"%.1f km", km];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.notchOverlayMode) {
        [self updatePillLayout];
    }
}

- (void)updatePillLayout {
    self.pillView.transform = CGAffineTransformIdentity;

    CGPoint oldOrigin = self.pillView.frame.origin;
    if (self.notchOverlayMode) {
        // Compact size & font tailored to fit the left notch ear (time area) on iPhone XR
        if (self.showDailyDistance) {
            self.pillView.bounds = CGRectMake(0.0, 0.0, 86.0, 34.0);
            self.pillView.layer.cornerRadius = 15.0;
            self.speedLabel.frame = CGRectMake(4.0, 2.0, 78.0, 17.0);
            self.speedLabel.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightHeavy];
            self.distanceLabel.frame = CGRectMake(4.0, 18.0, 78.0, 13.0);
            self.distanceLabel.font = [UIFont monospacedDigitSystemFontOfSize:9.5 weight:UIFontWeightBold];
            self.distanceLabel.hidden = NO;
        } else {
            self.pillView.bounds = CGRectMake(0.0, 0.0, 82.0, 24.0);
            self.pillView.layer.cornerRadius = 12.0;
            self.speedLabel.frame = CGRectMake(4.0, 0.0, 74.0, 24.0);
            self.speedLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightHeavy];
            self.distanceLabel.hidden = YES;
        }

        CGFloat scaledWidth = CGRectGetWidth(self.pillView.bounds) * self.hudScale;
        CGFloat scaledHeight = CGRectGetHeight(self.pillView.bounds) * self.hudScale;
        CGFloat screenWidth = CGRectGetWidth(self.view.bounds);
        CGFloat leftEarWidth = MAX(96.0, (screenWidth - 209.0) / 2.0);
        CGFloat centerX = MAX(scaledWidth / 2.0 + 4.0, leftEarWidth / 2.0 + 2.0);
        self.pillView.center = CGPointMake(centerX, self.notchOffsetY + scaledHeight / 2.0);
        [self.view bringSubviewToFront:self.pillView];
    } else {
        if (self.showDailyDistance) {
            self.pillView.bounds = CGRectMake(0.0, 0.0, 108.0, 46.0);
            self.pillView.layer.cornerRadius = 18.0;
            self.speedLabel.frame = CGRectMake(6.0, 4.0, 96.0, 22.0);
            self.speedLabel.font = [UIFont monospacedDigitSystemFontOfSize:14.0 weight:UIFontWeightHeavy];
            self.distanceLabel.frame = CGRectMake(6.0, 25.0, 96.0, 16.0);
            self.distanceLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightBold];
            self.distanceLabel.hidden = NO;
        } else {
            self.pillView.bounds = CGRectMake(0.0, 0.0, 100.0, 34.0);
            self.pillView.layer.cornerRadius = 17.0;
            self.speedLabel.frame = CGRectMake(4.0, 0.0, 92.0, 34.0);
            self.speedLabel.font = [UIFont monospacedDigitSystemFontOfSize:14.0 weight:UIFontWeightHeavy];
            self.distanceLabel.hidden = YES;
        }

        self.pillView.center = CGPointMake(oldOrigin.x + CGRectGetWidth(self.pillView.bounds) / 2.0,
                                           oldOrigin.y + CGRectGetHeight(self.pillView.bounds) / 2.0);
    }
    self.pillView.transform = CGAffineTransformMakeScale(self.hudScale, self.hudScale);
}

- (void)loadPreferencesAndApply {
    CFPreferencesAppSynchronize(kPrefsDomain);

    self.isEnabled = PrefBool(CFSTR("enabled"), YES);
    self.useMPH = PrefBool(CFSTR("useMPH"), NO);
    self.showDailyDistance = PrefBool(CFSTR("showDailyDistance"), YES);
    self.colorBySpeed = PrefBool(CFSTR("colorBySpeed"), YES);
    self.notchOverlayMode = PrefBool(CFSTR("notchOverlayMode"), NO);
    BOOL offsetYExists = NO;
    double offsetY = PrefDouble(CFSTR("notchOffsetY"), 12.0, &offsetYExists);
    self.notchOffsetY = MAX(0.0, MIN(45.0, offsetY));
    self.panGesture.enabled = !self.notchOverlayMode;
    self.autoHideWhenStopped = PrefBool(CFSTR("autoHideWhenStopped"), YES);
    if (!self.autoHideWhenStopped) {
        self.isAutoHidden = NO;
        self.stoppedSinceTimestamp = 0;
    }
    BOOL scaleExists = NO;
    double scale = PrefDouble(CFSTR("hudScale"), 1.0, &scaleExists);
    self.hudScale = MAX(0.75, MIN(1.80, scale));
    self.autoPauseOnLock = PrefBool(CFSTR("autoPauseOnLock"), YES);
    self.notchTapEnabled = PrefBool(CFSTR("notchTapEnabled"), YES);
    self.notchCorner = PrefInt(CFSTR("notchCorner"), 0);

    self.pillView.transform = CGAffineTransformIdentity;
    BOOL hasX = NO, hasY = NO;
    double posX = PrefDouble(CFSTR("posX"), 16.0, &hasX);
    double posY = PrefDouble(CFSTR("posY"), 56.0, &hasY);
    CGRect frame = self.pillView.frame;
    frame.origin.x = hasX ? posX : 16.0;
    frame.origin.y = hasY ? posY : 56.0;
    self.pillView.frame = frame;

    [self updatePillLayout];
    [self syncDailyDistanceForToday];

    if (!self.colorBySpeed) {
        self.speedLabel.textColor = [UIColor whiteColor];
        self.pillView.layer.borderColor = [[UIColor colorWithWhite:1.0 alpha:0.22] CGColor];
    }

    self.leftNotchTrigger.hidden = !(self.notchTapEnabled && (self.notchCorner == 0 || self.notchCorner == 2));
    self.rightNotchTrigger.hidden = !(self.notchTapEnabled && (self.notchCorner == 1 || self.notchCorner == 2));

    [self applyActiveStateAnimated:NO];
}

- (void)persistDailyDistanceIfNeeded:(BOOL)force {
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (force || (now - self.lastSaveTimestamp >= 5.0)) {
        self.lastSaveTimestamp = now;
        SetPrefString(CFSTR("dailyDistanceDate"), self.currentDateString ?: TodayDateString());
        SetPrefDouble(CFSTR("dailyDistanceMeters"), self.dailyDistanceMeters);
    }
}

- (void)applyActiveStateAnimated:(BOOL)animated {
    BOOL shouldShowPill = self.isEnabled && !(self.autoHideWhenStopped && self.isAutoHidden);

    void (^uiBlock)(void) = ^{
        self.pillView.hidden = !shouldShowPill;
        self.pillView.alpha = shouldShowPill ? (self.isPaused ? 0.6 : 1.0) : 0.0;
    };

    if (animated) {
        if (shouldShowPill) {
            self.pillView.hidden = NO;
            self.pillView.alpha = 0.0;
            self.pillView.transform = CGAffineTransformMakeScale(self.hudScale * 0.88, self.hudScale * 0.88);
            [UIView animateWithDuration:0.22 animations:^{
                self.pillView.alpha = self.isPaused ? 0.6 : 1.0;
                self.pillView.transform = CGAffineTransformMakeScale(self.hudScale, self.hudScale);
            }];
        } else {
            [UIView animateWithDuration:0.18 animations:^{
                self.pillView.alpha = 0.0;
            } completion:^(BOOL finished) {
                if (!(self.isEnabled && !(self.autoHideWhenStopped && self.isAutoHidden))) {
                    self.pillView.hidden = YES;
                }
            }];
        }
    } else {
        uiBlock();
    }

    if (!self.isEnabled || self.isPaused || (self.autoPauseOnLock && self.isScreenLocked)) {
        [self stopSpeedInterpolation];
        [self.locationManager stopUpdatingLocation];
        self.lastValidLocation = nil;
        self.hasValidSpeed = NO;
        [self persistDailyDistanceIfNeeded:YES];
        return;
    }

    CLAuthorizationStatus status = self.locationManager.authorizationStatus;
    if (status == kCLAuthorizationStatusDenied || status == kCLAuthorizationStatusRestricted) {
        self.speedLabel.text = @"NO GPS";
        return;
    }

    if (!self.isPaused) {
        self.speedLabel.text = self.useMPH ? @"-- mph" : @"-- km/h";
    }
    self.currentColorTier = -1;
    self.speedLabel.textColor = [UIColor whiteColor];
    self.pillView.layer.borderColor = [[UIColor colorWithWhite:1.0 alpha:0.22] CGColor];
    [self.locationManager startUpdatingLocation];
}

- (void)registerObservers {
    int lockToken = 0;
    __weak typeof(self) weakSelf = self;
    notify_register_dispatch("com.apple.springboard.lockstate", &lockToken, dispatch_get_main_queue(), ^(int t) {
        uint64_t state = 0;
        notify_get_state(t, &state);
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        strongSelf.isScreenLocked = (state == 1);
        if (strongSelf.autoPauseOnLock) {
            [strongSelf applyActiveStateAnimated:NO];
        }
    });

    int prefsToken = 0;
    notify_register_dispatch(kReloadPrefsNotification.UTF8String, &prefsToken, dispatch_get_main_queue(), ^(int t) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf loadPreferencesAndApply];
    });
}

#pragma mark - Gestures

- (void)handleNotchCornerTap:(UITapGestureRecognizer *)gesture {
    self.isEnabled = !self.isEnabled;
    self.isAutoHidden = NO;
    self.stoppedSinceTimestamp = 0;
    SetPrefBool(CFSTR("enabled"), self.isEnabled);
    [self applyActiveStateAnimated:YES];
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    CGPoint translation = [gesture translationInView:self.view];
    CGPoint center = self.pillView.center;
    center.x += translation.x;
    center.y += translation.y;

    CGRect bounds = self.view.bounds;
    CGFloat halfW = CGRectGetWidth(self.pillView.bounds) / 2.0;
    CGFloat halfH = CGRectGetHeight(self.pillView.bounds) / 2.0;
    UIEdgeInsets safe = self.view.safeAreaInsets;

    center.x = MAX(halfW + 4.0, MIN(CGRectGetWidth(bounds) - halfW - 4.0, center.x));
    center.y = MAX(safe.top + halfH + 4.0, MIN(CGRectGetHeight(bounds) - safe.bottom - halfH - 4.0, center.y));

    self.pillView.center = center;
    [gesture setTranslation:CGPointZero inView:self.view];

    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        SetPrefDouble(CFSTR("posX"), CGRectGetMinX(self.pillView.frame));
        SetPrefDouble(CFSTR("posY"), CGRectGetMinY(self.pillView.frame));
    }
}

- (void)handleTap:(UITapGestureRecognizer *)gesture {
    self.isPaused = !self.isPaused;
    if (self.isPaused) {
        self.speedLabel.text = @"PAUSED";
    }
    [self applyActiveStateAnimated:NO];
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;

    self.useMPH = !self.useMPH;
    SetPrefBool(CFSTR("useMPH"), self.useMPH);
    [self updateDistanceLabel];

    if (!self.isPaused) {
        self.speedLabel.text = self.useMPH ? @"-- mph" : @"-- km/h";
    }
}

#pragma mark - Smooth Speed Interpolation

- (void)startSpeedInterpolation {
    if (self.speedTimer) return;
    self.speedTimer = [NSTimer scheduledTimerWithTimeInterval:0.05
                                                       target:self
                                                     selector:@selector(stepSpeedInterpolation)
                                                     userInfo:nil
                                                      repeats:YES];
}

- (void)stopSpeedInterpolation {
    if (self.speedTimer) {
        [self.speedTimer invalidate];
        self.speedTimer = nil;
    }
}

- (void)stepSpeedInterpolation {
    if (!self.isEnabled || self.isPaused || !self.hasValidSpeed) {
        [self stopSpeedInterpolation];
        return;
    }

    double diff = self.targetSpeedMPS - self.displayedSpeedMPS;
    if (fabs(diff) < 0.04) {
        self.displayedSpeedMPS = self.targetSpeedMPS;
        [self renderSpeedValue:self.displayedSpeedMPS];
        [self stopSpeedInterpolation];
        return;
    }

    self.displayedSpeedMPS += diff * 0.28;
    [self renderSpeedValue:self.displayedSpeedMPS];
}

- (void)renderSpeedValue:(double)speedMPS {
    double kmh = speedMPS * 3.6;
    if (self.useMPH) {
        double mph = speedMPS * 2.23693629;
        self.speedLabel.text = [NSString stringWithFormat:@"%.0f mph", mph];
    } else {
        self.speedLabel.text = [NSString stringWithFormat:@"%.0f km/h", kmh];
    }

    if (self.colorBySpeed) {
        NSInteger tier = (kmh < 30.0) ? 0 : ((kmh <= 60.0) ? 1 : 2);
        if (tier != self.currentColorTier) {
            self.currentColorTier = tier;
            UIColor *speedColor = nil;
            if (tier == 0) {
                speedColor = [UIColor colorWithRed:0.25 green:0.90 blue:0.45 alpha:1.0];
            } else if (tier == 1) {
                speedColor = [UIColor colorWithRed:1.00 green:0.84 blue:0.15 alpha:1.0];
            } else {
                speedColor = [UIColor colorWithRed:1.00 green:0.28 blue:0.28 alpha:1.0];
            }
            [UIView transitionWithView:self.speedLabel
                              duration:0.22
                               options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction
                            animations:^{
                                self.speedLabel.textColor = speedColor;
                            }
                            completion:nil];
            self.pillView.layer.borderColor = [[speedColor colorWithAlphaComponent:0.50] CGColor];
        }
    } else if (self.currentColorTier != -1) {
        self.currentColorTier = -1;
        self.speedLabel.textColor = [UIColor whiteColor];
        self.pillView.layer.borderColor = [[UIColor colorWithWhite:1.0 alpha:0.22] CGColor];
    }
}

#pragma mark - CLLocationManagerDelegate

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    if (!self.isEnabled || self.isPaused) return;
    CLLocation *location = locations.lastObject;
    if (!location) return;

    // Reset daily counter at midnight
    NSString *today = TodayDateString();
    if (![today isEqualToString:self.currentDateString]) {
        self.currentDateString = today;
        self.dailyDistanceMeters = 0.0;
        self.lastValidLocation = nil;
        [self persistDailyDistanceIfNeeded:YES];
    }

    // Update speed with EMA smoothing + 20fps interpolation
    double rawSpeed = location.speed;
    if (rawSpeed < 0) {
        [self stopSpeedInterpolation];
        self.hasValidSpeed = NO;
        self.currentColorTier = -1;
        self.speedLabel.text = self.useMPH ? @"-- mph" : @"-- km/h";
        self.speedLabel.textColor = [UIColor whiteColor];
        self.pillView.layer.borderColor = [[UIColor colorWithWhite:1.0 alpha:0.22] CGColor];
    } else {
        double cleanSpeed = (rawSpeed < 0.4) ? 0.0 : rawSpeed;

        // Auto-hide HUD when stopped while keeping GPS running in background
        if (self.autoHideWhenStopped) {
            NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
            if (cleanSpeed >= 0.8) {
                self.stoppedSinceTimestamp = 0;
                if (self.isAutoHidden) {
                    self.isAutoHidden = NO;
                    [self applyActiveStateAnimated:YES];
                }
            } else {
                if (self.stoppedSinceTimestamp == 0) {
                    self.stoppedSinceTimestamp = now;
                } else if (!self.isAutoHidden && (now - self.stoppedSinceTimestamp >= 3.0)) {
                    self.isAutoHidden = YES;
                    [self applyActiveStateAnimated:YES];
                }
            }
        } else if (self.isAutoHidden) {
            self.isAutoHidden = NO;
            self.stoppedSinceTimestamp = 0;
            [self applyActiveStateAnimated:YES];
        }

        if (!self.hasValidSpeed) {
            self.hasValidSpeed = YES;
            self.targetSpeedMPS = cleanSpeed;
            self.displayedSpeedMPS = cleanSpeed;
            [self renderSpeedValue:cleanSpeed];
        } else {
            self.targetSpeedMPS = (self.targetSpeedMPS * 0.35) + (cleanSpeed * 0.65);
            [self startSpeedInterpolation];
        }
    }

    // Accumulate daily distance with anti-jitter filtering
    if (location.horizontalAccuracy >= 0 && location.horizontalAccuracy <= 35.0) {
        if (self.lastValidLocation) {
            CLLocationDistance delta = [location distanceFromLocation:self.lastValidLocation];
            if (delta >= 3.0 && delta < 500.0 && (rawSpeed >= 0.5 || delta >= 15.0)) {
                self.dailyDistanceMeters += delta;
                self.lastValidLocation = location;
                [self updateDistanceLabel];
                [self persistDailyDistanceIfNeeded:NO];
            } else if (delta >= 500.0) {
                self.lastValidLocation = location;
            }
        } else {
            self.lastValidLocation = location;
        }
    }
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    CLAuthorizationStatus status = manager.authorizationStatus;
    if (status == kCLAuthorizationStatusDenied || status == kCLAuthorizationStatusRestricted) {
        if (self.locationSourceIndex < 4) {
            self.locationSourceIndex++;
            [self initLocationManagerForCurrentSource];
            if (self.isEnabled && !self.isPaused && !(self.autoPauseOnLock && self.isScreenLocked)) {
                [self.locationManager startUpdatingLocation];
            }
            return;
        }
        self.speedLabel.text = @"NO GPS";
        self.distanceLabel.text = [NSString stringWithFormat:@"Auth:%d", (int)status];
    } else if (self.isEnabled && !self.isPaused && !(self.autoPauseOnLock && self.isScreenLocked)) {
        [manager startUpdatingLocation];
    }
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    if (error.code == kCLErrorDenied) {
        if (self.locationSourceIndex < 4) {
            self.locationSourceIndex++;
            [self initLocationManagerForCurrentSource];
            if (self.isEnabled && !self.isPaused && !(self.autoPauseOnLock && self.isScreenLocked)) {
                [self.locationManager startUpdatingLocation];
            }
            return;
        }
        self.speedLabel.text = @"NO GPS";
        self.distanceLabel.text = @"Denied";
    }
}

@end

static GPSSpeedWindow *speedWindow = nil;

static UIWindowScene *FindActiveWindowScene(void) {
    UIWindowScene *fallbackScene = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            UIWindowScene *windowScene = (UIWindowScene *)scene;
            if (windowScene.activationState == UISceneActivationStateForegroundActive) {
                return windowScene;
            }
            if (!fallbackScene) {
                fallbackScene = windowScene;
            }
        }
    }
    return fallbackScene;
}

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (speedWindow) return;

        UIWindowScene *scene = FindActiveWindowScene();
        if (scene) {
            speedWindow = [[GPSSpeedWindow alloc] initWithWindowScene:scene];
        } else {
            speedWindow = [[GPSSpeedWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        }

        speedWindow.windowLevel = UIWindowLevelAlert + 500.0;
        speedWindow.backgroundColor = [UIColor clearColor];
        speedWindow.rootViewController = [[GPSSpeedHUDController alloc] init];
        speedWindow.hidden = NO;
    });
}

%end
