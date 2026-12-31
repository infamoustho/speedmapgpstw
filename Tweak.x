#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>
#import <notify.h>

@interface CLLocationManager (Private)
- (instancetype)initWithEffectiveBundleIdentifier:(NSString *)bundleIdentifier;
@end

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
@property (nonatomic, strong) CLLocationManager *locationManager;
@property (nonatomic, assign) BOOL isPaused;
@property (nonatomic, assign) BOOL useMPH;
@property (nonatomic, assign) BOOL isScreenLocked;
@end

static NSString *const kPosXKey = @"GPSSpeedHUD_PosX";
static NSString *const kPosYKey = @"GPSSpeedHUD_PosY";
static NSString *const kUseMPHKey = @"GPSSpeedHUD_UseMPH";

@implementation GPSSpeedHUDController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    self.useMPH = [defaults boolForKey:kUseMPHKey];
    self.isPaused = NO;
    self.isScreenLocked = NO;

    [self setupPillView];
    [self setupLocationManager];
    [self registerLockStateObserver];
}

- (void)setupPillView {
    CGFloat width = 96.0;
    CGFloat height = 32.0;

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    CGFloat defaultX = 16.0;
    CGFloat defaultY = 56.0;
    CGFloat posX = ([defaults objectForKey:kPosXKey] != nil) ? [defaults doubleForKey:kPosXKey] : defaultX;
    CGFloat posY = ([defaults objectForKey:kPosYKey] != nil) ? [defaults doubleForKey:kPosYKey] : defaultY;

    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark];
    self.pillView = [[UIVisualEffectView alloc] initWithEffect:blur];
    self.pillView.frame = CGRectMake(posX, posY, width, height);
    self.pillView.layer.cornerRadius = height / 2.0;
    self.pillView.layer.masksToBounds = YES;
    self.pillView.layer.borderWidth = 0.5;
    self.pillView.layer.borderColor = [[UIColor colorWithWhite:1.0 alpha:0.22] CGColor];

    self.speedLabel = [[UILabel alloc] initWithFrame:self.pillView.bounds];
    self.speedLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.speedLabel.textAlignment = NSTextAlignmentCenter;
    self.speedLabel.textColor = [UIColor whiteColor];
    self.speedLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.speedLabel.text = self.useMPH ? @"-- mph" : @"-- km/h";

    [self.pillView.contentView addSubview:self.speedLabel];
    [self.view addSubview:self.pillView];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.pillView addGestureRecognizer:pan];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    [self.pillView addGestureRecognizer:tap];

    UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
    longPress.minimumPressDuration = 0.5;
    [self.pillView addGestureRecognizer:longPress];
}

- (void)setupLocationManager {
    if ([CLLocationManager instancesRespondToSelector:@selector(initWithEffectiveBundleIdentifier:)]) {
        self.locationManager = [[CLLocationManager alloc] initWithEffectiveBundleIdentifier:@"com.apple.Maps"];
    }
    if (!self.locationManager) {
        self.locationManager = [[CLLocationManager alloc] init];
    }

    self.locationManager.delegate = self;
    self.locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation;
    self.locationManager.distanceFilter = kCLDistanceFilterNone;

    CLAuthorizationStatus status = self.locationManager.authorizationStatus;
    if (status == kCLAuthorizationStatusNotDetermined) {
        [self.locationManager requestAlwaysAuthorization];
    } else if (status == kCLAuthorizationStatusDenied || status == kCLAuthorizationStatusRestricted) {
        self.speedLabel.text = @"NO GPS";
        return;
    }

    [self.locationManager startUpdatingLocation];
}

- (void)registerLockStateObserver {
    int token = 0;
    __weak typeof(self) weakSelf = self;
    notify_register_dispatch("com.apple.springboard.lockstate", &token, dispatch_get_main_queue(), ^(int t) {
        uint64_t state = 0;
        notify_get_state(t, &state);
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        strongSelf.isScreenLocked = (state == 1);
        if (strongSelf.isScreenLocked) {
            [strongSelf.locationManager stopUpdatingLocation];
        } else if (!strongSelf.isPaused) {
            [strongSelf.locationManager startUpdatingLocation];
        }
    });
}

#pragma mark - Gestures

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
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        [defaults setDouble:CGRectGetMinX(self.pillView.frame) forKey:kPosXKey];
        [defaults setDouble:CGRectGetMinY(self.pillView.frame) forKey:kPosYKey];
    }
}

- (void)handleTap:(UITapGestureRecognizer *)gesture {
    self.isPaused = !self.isPaused;
    if (self.isPaused) {
        [self.locationManager stopUpdatingLocation];
        self.speedLabel.text = @"PAUSED";
        self.pillView.alpha = 0.6;
    } else {
        self.pillView.alpha = 1.0;
        self.speedLabel.text = self.useMPH ? @"-- mph" : @"-- km/h";
        if (!self.isScreenLocked) {
            [self.locationManager startUpdatingLocation];
        }
    }
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;

    self.useMPH = !self.useMPH;
    [[NSUserDefaults standardUserDefaults] setBool:self.useMPH forKey:kUseMPHKey];

    if (!self.isPaused) {
        self.speedLabel.text = self.useMPH ? @"-- mph" : @"-- km/h";
    }
}

#pragma mark - CLLocationManagerDelegate

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    if (self.isPaused) return;
    CLLocation *location = locations.lastObject;
    if (!location) return;

    double speedMPS = location.speed;
    if (speedMPS < 0) {
        self.speedLabel.text = self.useMPH ? @"-- mph" : @"-- km/h";
        return;
    }

    if (self.useMPH) {
        double mph = speedMPS * 2.23693629;
        self.speedLabel.text = [NSString stringWithFormat:@"%.0f mph", mph];
    } else {
        double kmh = speedMPS * 3.6;
        self.speedLabel.text = [NSString stringWithFormat:@"%.0f km/h", kmh];
    }
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    CLAuthorizationStatus status = manager.authorizationStatus;
    if (status == kCLAuthorizationStatusDenied || status == kCLAuthorizationStatusRestricted) {
        self.speedLabel.text = @"NO GPS";
    } else if (!self.isPaused && !self.isScreenLocked) {
        [manager startUpdatingLocation];
    }
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    if (error.code == kCLErrorDenied) {
        self.speedLabel.text = @"NO GPS";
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

        speedWindow.windowLevel = UIWindowLevelStatusBar + 100.0;
        speedWindow.backgroundColor = [UIColor clearColor];
        speedWindow.rootViewController = [[GPSSpeedHUDController alloc] init];
        speedWindow.hidden = NO;
    });
}

%end
