#import "AULite.h"
#import "AUCore.h"
#import <UIKit/UIKit.h>
#import <os/proc.h>
#import <stdatomic.h>
#import <sys/resource.h>

NSNotificationName const AUShedNotification = @"AUShedNotification";
NSNotificationName const AUResumeNotification = @"AUResumeNotification";

static _Atomic BOOL sBackground;
static _Atomic double sPressureAt;   // CACurrentMediaTime() of the last pressure warning

BOOL AULowMemoryDevice(void) {
    return NSProcessInfo.processInfo.physicalMemory < 6ull * 1000 * 1000 * 1000;
}

BOOL AULite(void) {
    return AURA_LITE || AUFlag(AUKeyLite);
}

BOOL AUInBackground(void) {
    return sBackground;
}

uint64_t AUAvailableMemory(void) {
    if (@available(iOS 13.0, *)) return os_proc_available_memory();
    return UINT64_MAX;
}

BOOL AUMemoryTight(void) {
    double at = sPressureAt;
    if (at > 0 && CACurrentMediaTime() - at < 60) return YES;
    uint64_t available = AUAvailableMemory();
    return available > 0 && available < 300ull * 1024 * 1024;
}

BOOL AUHoldBack(void) {
    return (AULite() && AUInBackground()) || AUMemoryTight();
}

static void shed(NSString *why) {
    dispatch_async(dispatch_get_main_queue(), ^{
        AULog(@"letting go (%@): footprint %@, %@ left", why, AUBytes(AUFootprint()), AUBytes(AUAvailableMemory()));
        [NSNotificationCenter.defaultCenter postNotificationName:AUShedNotification object:why];
    });
}

// CPU time of the whole process since the last call, as a share of one core.
static double cpuShare(void) {
    static double lastCPU, lastWall;
    struct rusage usage;
    getrusage(RUSAGE_SELF, &usage);
    double cpu = usage.ru_utime.tv_sec + usage.ru_utime.tv_usec / 1e6 + usage.ru_stime.tv_sec + usage.ru_stime.tv_usec / 1e6;
    double wall = CACurrentMediaTime();
    double share = lastWall > 0 && wall > lastWall ? (cpu - lastCPU) / (wall - lastWall) * 100 : 0;
    lastCPU = cpu;
    lastWall = wall;
    return share;
}

void AULiteStart(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        if (![defaults objectForKey:AUKeyLite]) [defaults setBool:AULowMemoryDevice() forKey:AUKeyLite];
        AULog(@"memory: %@ RAM, %@ left to Spotify, lite mode %@%@", AUBytes(NSProcessInfo.processInfo.physicalMemory),
              AUBytes(AUAvailableMemory()), AULite() ? @"on" : @"off", AURA_LITE ? @" (Aura Lite: always)" : @"");

        sBackground = UIApplication.sharedApplication.applicationState == UIApplicationStateBackground;
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(NSNotification *n) {
            sBackground = YES;
            cpuShare();
            if (AULite()) shed(@"in the background");
        }];
        [center addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(NSNotification *n) {
            sBackground = NO;
            [NSNotificationCenter.defaultCenter postNotificationName:AUResumeNotification object:nil];
        }];

        static dispatch_source_t pressure;
        pressure = dispatch_source_create(DISPATCH_SOURCE_TYPE_MEMORYPRESSURE, 0,
                                          DISPATCH_MEMORYPRESSURE_WARN | DISPATCH_MEMORYPRESSURE_CRITICAL, dispatch_get_main_queue());
        dispatch_source_set_event_handler(pressure, ^{
            unsigned long level = dispatch_source_get_data(pressure);
            sPressureAt = CACurrentMediaTime();
            shed(level & DISPATCH_MEMORYPRESSURE_CRITICAL ? @"memory pressure: critical" : @"memory pressure");
        });
        dispatch_resume(pressure);

        // In the background a line every 15 s: what was left to Spotify before iOS let it go, and what it was doing.
        static dispatch_source_t timer;
        timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC), 15 * NSEC_PER_SEC, 3 * NSEC_PER_SEC);
        dispatch_source_set_event_handler(timer, ^{
            if (!sBackground) return;
            AULog(@"background: footprint %@, %@ left, cpu %.0f%%, thermal %@", AUBytes(AUFootprint()), AUBytes(AUAvailableMemory()),
                  cpuShare(), AUThermalName());
        });
        dispatch_resume(timer);
    });
}
