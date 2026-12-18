#import <Cocoa/Cocoa.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;

IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef);
int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef, CFDictionaryRef);
CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef);
IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef, int64_t, int32_t, int64_t);
double IOHIDEventGetFloatValue(IOHIDEventRef, int32_t);

enum { ALS_EVENT = 12 };

static NSString *const kDefaultsSuite = @"com.jackrhoa.autodark";
static NSString *const kPausedKey = @"Paused";

static CFNumberRef num(int v) { return CFNumberCreate(NULL, kCFNumberIntType, &v); }

static IOHIDServiceClientRef find_sensor(void) {
    IOHIDEventSystemClientRef client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
    if (!client) return NULL;
    const void *keys[] = { CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage") };
    const void *vals[] = { num(0xff00), num(4) };
    CFDictionaryRef match = CFDictionaryCreate(NULL, keys, vals, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    IOHIDEventSystemClientSetMatching(client, match);
    CFArrayRef services = IOHIDEventSystemClientCopyServices(client);
    if (!services || CFArrayGetCount(services) == 0) return NULL;
    return (IOHIDServiceClientRef)CFRetain(CFArrayGetValueAtIndex(services, 0));
}

static int read_lux(IOHIDServiceClientRef s, double *out) {
    IOHIDEventRef ev = IOHIDServiceClientCopyEvent(s, ALS_EVENT, 0, 0);
    if (!ev) return 0;
    *out = IOHIDEventGetFloatValue(ev, ALS_EVENT << 16);
    CFRelease(ev);
    return 1;
}

static int is_dark(void) {
    CFPreferencesAppSynchronize(kCFPreferencesAnyApplication);
    CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("AppleInterfaceStyle"), kCFPreferencesAnyApplication);
    int dark = v && CFGetTypeID(v) == CFStringGetTypeID() && CFStringCompare((CFStringRef)v, CFSTR("Dark"), 0) == kCFCompareEqualTo;
    if (v) CFRelease(v);
    return dark;
}

static void set_dark(int dark) {
    char cmd[200];
    snprintf(cmd, sizeof cmd, "osascript -e 'tell application \"System Events\" to tell appearance preferences to set dark mode to %s'", dark ? "true" : "false");
    system(cmd);
}

static void usage(const char *argv0) {
    fprintf(stderr, "usage: %s [-d dark_below_lux] [-l light_above_lux] [-i interval_sec] [-c confirm_samples] [-n]\n", argv0);
    exit(2);
}

@interface AutoDark : NSObject <NSApplicationDelegate>
- (instancetype)initWithSensor:(IOHIDServiceClientRef)sensor darkBelow:(double)darkBelow lightAbove:(double)lightAbove interval:(double)interval confirm:(int)confirm dry:(BOOL)dry;
@end

@implementation AutoDark {
    IOHIDServiceClientRef _sensor;
    double _darkBelow, _lightAbove, _interval;
    int _confirm, _streak;
    BOOL _dry, _paused;
    NSUserDefaults *_defaults;
    NSStatusItem *_item;
    NSMenuItem *_reading, *_toggle;
}

- (instancetype)initWithSensor:(IOHIDServiceClientRef)sensor darkBelow:(double)darkBelow lightAbove:(double)lightAbove interval:(double)interval confirm:(int)confirm dry:(BOOL)dry {
    if ((self = [super init])) {
        _sensor = sensor;
        _darkBelow = darkBelow;
        _lightAbove = lightAbove;
        _interval = interval;
        _confirm = confirm;
        _dry = dry;
        _defaults = [[NSUserDefaults alloc] initWithSuiteName:kDefaultsSuite];
        _paused = [_defaults boolForKey:kPausedKey];
    }
    return self;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    NSMenu *menu = [NSMenu new];
    menu.autoenablesItems = NO;
    _reading = [menu addItemWithTitle:@"Ambient light: —" action:nil keyEquivalent:@""];
    _reading.enabled = NO;
    [menu addItem:NSMenuItem.separatorItem];
    _toggle = [menu addItemWithTitle:@"Automatic Dark Mode" action:@selector(toggle:) keyEquivalent:@""];
    _toggle.target = self;
    [menu addItem:NSMenuItem.separatorItem];
    NSMenuItem *quit = [menu addItemWithTitle:@"Quit autodark" action:@selector(terminate:) keyEquivalent:@"q"];
    quit.target = NSApp;

    _item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    _item.menu = menu;
    [self refresh];

    NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:_interval target:self selector:@selector(tick:) userInfo:nil repeats:YES];
    timer.tolerance = _interval * 0.1;
    [self tick:nil];
}

- (void)refresh {
    _toggle.state = _paused ? NSControlStateValueOff : NSControlStateValueOn;
    NSImage *image = [NSImage imageWithSystemSymbolName:(_paused ? @"pause.circle" : @"circle.lefthalf.filled") accessibilityDescription:@"autodark"];
    image.template = YES;
    _item.button.image = image;
    _item.button.toolTip = _paused ? @"autodark: paused" : @"autodark: automatic";
}

- (void)setPaused:(BOOL)paused {
    if (paused == _paused) return;
    _paused = paused;
    _streak = 0;
    printf("%s\n", paused ? "paused" : "resumed");
    [self refresh];
}

- (void)toggle:(id)sender {
    [self setPaused:!_paused];
    [_defaults setBool:_paused forKey:kPausedKey];
}

- (void)tick:(NSTimer *)timer {
    [self setPaused:[_defaults boolForKey:kPausedKey]];

    double lux;
    if (!read_lux(_sensor, &lux)) return;
    _reading.title = [NSString stringWithFormat:@"Ambient light: %.1f lux", lux];
    if (_paused) return;

    int dark = is_dark();
    int want = lux < _darkBelow ? 1 : lux > _lightAbove ? 0 : dark;
    _streak = want != dark ? _streak + 1 : 0;
    if (_dry) printf("lux=%.1f mode=%s want=%s streak=%d\n", lux, dark ? "dark" : "light", want ? "dark" : "light", _streak);
    if (_streak >= _confirm) {
        printf("lux=%.1f -> %s\n", lux, want ? "dark" : "light");
        if (!_dry) set_dark(want);
        _streak = 0;
    }
}

@end

int main(int argc, char **argv) {
    @autoreleasepool {
        double dark_below = 15, light_above = 40;
        double interval = 0.5;
        int confirm = 2, dry = 0, opt;
        while ((opt = getopt(argc, argv, "d:l:i:c:n")) != -1) {
            switch (opt) {
                case 'd': dark_below = atof(optarg); break;
                case 'l': light_above = atof(optarg); break;
                case 'i': interval = atof(optarg); break;
                case 'c': confirm = atoi(optarg); break;
                case 'n': dry = 1; break;
                default: usage(argv[0]);
            }
        }
        if (dark_below >= light_above || interval <= 0 || confirm < 1) usage(argv[0]);
        setvbuf(stdout, NULL, _IOLBF, 0);

        IOHIDServiceClientRef sensor = find_sensor();
        if (!sensor) { fprintf(stderr, "no ambient light sensor found\n"); return 1; }

        NSApplication *app = NSApplication.sharedApplication;
        app.activationPolicy = NSApplicationActivationPolicyAccessory;
        AutoDark *delegate = [[AutoDark alloc] initWithSensor:sensor darkBelow:dark_below lightAbove:light_above interval:interval confirm:confirm dry:dry];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
