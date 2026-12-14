#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <unistd.h>
#import "MediaRemoteBridge.h"

typedef void (*MRRegister)(dispatch_queue_t);
typedef void (*MRGetInfo)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*MRGetPlaying)(dispatch_queue_t, void (^)(Boolean));
typedef Boolean (*MRSend)(int, CFDictionaryRef);
typedef void (*MRGetPID)(dispatch_queue_t, void (^)(int));

static void *mr(const char *symbol) {
    static void *handle;
    if (!handle) handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    return handle ? dlsym(handle, symbol) : NULL;
}

static NSString *lastKey;
static NSString *artTitle, *artBase64;
static NSString *sentArt; // the artwork in the last line printed

/// Prints one JSON line describing what's playing, or {} when nothing is.
static void emit(void) {
    MRGetInfo getInfo = (MRGetInfo)mr("MRMediaRemoteGetNowPlayingInfo");
    MRGetPlaying getPlaying = (MRGetPlaying)mr("MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    MRGetPID getPID = (MRGetPID)mr("MRMediaRemoteGetNowPlayingApplicationPID");
    if (!getInfo || !getPlaying) return;
    dispatch_queue_t q = dispatch_get_main_queue();
    void (^withPID)(void (^)(int)) = ^(void (^next)(int)) {
        if (getPID) getPID(q, next); else next(0);
    };
    withPID(^(int pid) {
    getPlaying(q, ^(Boolean playing) {
        getInfo(q, ^(CFDictionaryRef ref) {
            NSDictionary *info = (__bridge NSDictionary *)ref;
            NSMutableDictionary *out = [NSMutableDictionary dictionary];
            NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
            if (title.length) {
                out[@"title"] = title;
                out[@"artist"] = info[@"kMRMediaRemoteNowPlayingInfoArtist"] ?: @"";
                out[@"playing"] = @(playing);
                if (pid > 0) out[@"pid"] = @(pid); // the app resolves it to a bundle id
                NSNumber *duration = info[@"kMRMediaRemoteNowPlayingInfoDuration"];
                if (duration) out[@"duration"] = duration;
                NSNumber *elapsed = info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"];
                NSDate *stamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                double rate = [info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] doubleValue];
                if (elapsed) {
                    double e = elapsed.doubleValue;
                    if (playing && stamp) e += -[stamp timeIntervalSinceNow] * (rate > 0 ? rate : 1);
                    out[@"elapsed"] = @(e);
                }
                // MediaRemote sometimes reports a track without its artwork; keep the last one for that track.
                NSData *art = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                if (art.length) {
                    artTitle = title;
                    artBase64 = [art base64EncodedStringWithOptions:0];
                }
                if ([title isEqualToString:artTitle] && artBase64) out[@"artwork"] = artBase64;
            }
            // Only report real changes; elapsed time moves every second and the app extrapolates it.
            NSMutableDictionary *keyDict = [out mutableCopy];
            [keyDict removeObjectForKey:@"elapsed"];
            keyDict[@"artwork"] = @([keyDict[@"artwork"] length]);
            NSString *key = [keyDict description];
            if ([key isEqualToString:lastKey]) return;
            lastKey = key;
            // The app keeps the last artwork: don't resend ~150 KB for a play, pause or seek.
            NSString *art = out[@"artwork"];
            if (art && [art isEqualToString:sentArt]) {
                [out removeObjectForKey:@"artwork"];
                out[@"artworkUnchanged"] = @YES;
            } else {
                sentArt = art;
            }
            NSData *json = [NSJSONSerialization dataWithJSONObject:out options:0 error:nil];
            NSString *line = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
            printf("%s\n", line.UTF8String);
            fflush(stdout);
        });
    });
    });
}

void anotch_stream(void *cv) {
    MRRegister reg = (MRRegister)mr("MRMediaRemoteRegisterForNowPlayingNotifications");
    if (!reg) { fprintf(stderr, "MediaRemote unavailable\n"); exit(2); }
    reg(dispatch_get_main_queue());
    for (NSString *symbol in @[ @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                                @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                                @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification" ]) {
        CFStringRef *constant = (CFStringRef *)mr(symbol.UTF8String);
        NSString *name = constant ? (__bridge NSString *)*constant : symbol;
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil
                                                    usingBlock:^(NSNotification *n) { emit(); }];
    }
    emit();
    // Backup poll: notifications are not always delivered to this process.
    dispatch_source_t poll = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(poll, DISPATCH_TIME_NOW, NSEC_PER_SEC, NSEC_PER_SEC / 4);
    dispatch_source_set_event_handler(poll, ^{ emit(); });
    dispatch_resume(poll);
    pid_t parent = getppid();
    // Quit when the app goes away.
    dispatch_source_t t = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(t, DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC, NSEC_PER_SEC);
    dispatch_source_set_event_handler(t, ^{ if (getppid() != parent) exit(0); });
    dispatch_resume(t);
    CFRunLoopRun();
}

/// Sends the MediaRemote command number in $ANOTCH_CMD (2 toggle, 4 next, 5 previous).
void anotch_command(void *cv) {
    MRSend send = (MRSend)mr("MRMediaRemoteSendCommand");
    const char *cmd = getenv("ANOTCH_CMD");
    if (send && cmd) send(atoi(cmd), NULL);
    // The command goes out asynchronously; let it leave before perl exits.
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.5, false);
}
