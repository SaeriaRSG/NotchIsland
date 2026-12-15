// Petit pont vers MediaRemote, chargé dans /usr/bin/perl (binaire Apple autorisé à lire la lecture en cours
// depuis macOS 15.4). Même principe que github.com/ungive/mediaremote-adapter.
// Sortie : une ligne JSON par événement sur stdout. Entrée : commandes "toggle", "next", "prev" sur stdin.
#import <Foundation/Foundation.h>
#import <dlfcn.h>

typedef void (*MRGetInfoFn)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*MRGetIsPlayingFn)(dispatch_queue_t, void (^)(BOOL));
typedef void (*MRRegisterFn)(dispatch_queue_t);
typedef Boolean (*MRSendCommandFn)(int, NSDictionary *);
typedef void (*MRGetClientFn)(dispatch_queue_t, void (^)(id));
typedef NSString *(*MRClientStringFn)(id);

static MRGetInfoFn getInfo;
static MRGetIsPlayingFn getIsPlaying;
static MRSendCommandFn sendCommand;
static MRGetClientFn getClient;
static MRClientStringFn clientBundle;
static MRClientStringFn clientParentBundle;

static void emit(NSDictionary *object) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!data) return;
    fwrite(data.bytes, 1, data.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static void copyString(NSDictionary *info, NSString *key, NSMutableDictionary *out, NSString *name) {
    id value = info[key];
    if ([value isKindOfClass:NSString.class]) out[name] = value;
}

static void copyNumber(NSDictionary *info, NSString *key, NSMutableDictionary *out, NSString *name) {
    id value = info[key];
    if ([value isKindOfClass:NSNumber.class]) out[name] = value;
}

static void sendInfo(NSString *bundle) {
    getInfo(dispatch_get_main_queue(), ^(NSDictionary *info) {
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        out[@"type"] = @"info";
        if (info.count == 0) {
            out[@"empty"] = @YES;
            emit(out);
            return;
        }
        copyString(info, @"kMRMediaRemoteNowPlayingInfoTitle", out, @"title");
        copyString(info, @"kMRMediaRemoteNowPlayingInfoArtist", out, @"artist");
        copyString(info, @"kMRMediaRemoteNowPlayingInfoAlbum", out, @"album");
        copyNumber(info, @"kMRMediaRemoteNowPlayingInfoDuration", out, @"duration");
        copyNumber(info, @"kMRMediaRemoteNowPlayingInfoElapsedTime", out, @"elapsed");
        copyNumber(info, @"kMRMediaRemoteNowPlayingInfoPlaybackRate", out, @"rate");
        id timestamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
        if ([timestamp isKindOfClass:NSDate.class]) out[@"timestamp"] = @([(NSDate *)timestamp timeIntervalSince1970]);
        id artwork = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
        if ([artwork isKindOfClass:NSData.class] && [(NSData *)artwork length] > 0) {
            out[@"artwork"] = [(NSData *)artwork base64EncodedStringWithOptions:0];
        }
        if (bundle.length > 0) out[@"bundle"] = bundle;
        emit(out);
    });
}

static void refresh(void) {
    if (getClient && clientBundle) {
        getClient(dispatch_get_main_queue(), ^(id client) {
            NSString *bundle = nil;
            if (client) {
                if (clientParentBundle) bundle = clientParentBundle(client);
                if (bundle.length == 0) bundle = clientBundle(client);
            }
            sendInfo(bundle);
        });
    } else {
        sendInfo(nil);
    }
    getIsPlaying(dispatch_get_main_queue(), ^(BOOL playing) {
        emit(@{ @"type": @"playing", @"playing": @(playing) });
    });
}

__attribute__((visibility("default")))
void adapter_run(void) {
    void *handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    if (!handle) {
        emit(@{ @"type": @"error", @"message": @"MediaRemote introuvable" });
        exit(1);
    }
    getInfo = (MRGetInfoFn)dlsym(handle, "MRMediaRemoteGetNowPlayingInfo");
    getIsPlaying = (MRGetIsPlayingFn)dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    MRRegisterFn registerFn = (MRRegisterFn)dlsym(handle, "MRMediaRemoteRegisterForNowPlayingNotifications");
    sendCommand = (MRSendCommandFn)dlsym(handle, "MRMediaRemoteSendCommand");
    getClient = (MRGetClientFn)dlsym(handle, "MRMediaRemoteGetNowPlayingClient");
    clientBundle = (MRClientStringFn)dlsym(handle, "MRNowPlayingClientGetBundleIdentifier");
    clientParentBundle = (MRClientStringFn)dlsym(handle, "MRNowPlayingClientGetParentAppBundleIdentifier");
    if (!getInfo || !getIsPlaying || !registerFn || !sendCommand) {
        emit(@{ @"type": @"error", @"message": @"Symboles MediaRemote manquants" });
        exit(1);
    }

    registerFn(dispatch_get_main_queue());
    NSArray *names = @[ @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                        @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
                        @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification" ];
    for (NSString *name in names) {
        [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *note) { refresh(); }];
    }

    // Commandes sur stdin ; fin de stdin = l'app est partie → on quitte.
    [NSThread detachNewThreadWithBlock:^{
        char line[128];
        while (fgets(line, sizeof line, stdin)) {
            NSString *command = [[NSString stringWithUTF8String:line]
                                 stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            int code = -1;
            if ([command isEqualToString:@"toggle"]) code = 2;
            else if ([command isEqualToString:@"next"]) code = 4;
            else if ([command isEqualToString:@"prev"]) code = 5;
            if (code >= 0) {
                dispatch_async(dispatch_get_main_queue(), ^{ sendCommand(code, nil); });
            }
        }
        exit(0);
    }];

    emit(@{ @"type": @"ready" });
    refresh();
    CFRunLoopRun();
}
