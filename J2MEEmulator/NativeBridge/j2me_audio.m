//
// j2me_audio.m — Audio bridge: AVAudioPlayer (WAV/MP3) + AVMIDIPlayer (MIDI)
//
// Maps J2ME media API to iOS AVFoundation.
// Analogous to J2ME-Loader's mapping to Android MediaPlayer + MidiDriver.
//

#import <AVFoundation/AVFoundation.h>
#include "j2me_audio.h"
#include "jvm.h"
#include "jvm_util.h"
#include "jvm_bridge.h"
#import <objc/runtime.h>
#include <stdio.h>

// ============================================================
// Audio session setup
// ============================================================

static void ensureAudioSession(void) {
    static BOOL initialized = NO;
    if (!initialized) {
        NSError *error = nil;
        [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:&error];
        [[AVAudioSession sharedInstance] setActive:YES error:&error];
        if (error) {
            printf("[J2ME Audio] Audio session error: %s\n",
                   [[error localizedDescription] UTF8String]);
        }
        initialized = YES;
    }
}

// ============================================================
// SoundFont path for MIDI
// ============================================================

static NSURL *getSoundFontURL(void) {
    // The module's Runtime resource folder (res_root), not the app bundle's own paths as in JarBox.
    const char *root = jvm_bridge_res_root();
    if (!root) return nil;
    NSString *path = [[NSString stringWithUTF8String:root] stringByAppendingPathComponent:@"gs_instruments.sf2"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        jvm_bridge_log("audio: SoundFont missing");
        return nil;
    }
    return [NSURL fileURLWithPath:path];
}

// ============================================================
// Audio completion delegate
// ============================================================

// Event type for END_OF_MEDIA posted to input queue
#define J2ME_AUDIO_END_OF_MEDIA 13

@interface J2MEAudioDelegate : NSObject <AVAudioPlayerDelegate>
@end

@implementation J2MEAudioDelegate
- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    // Post END_OF_MEDIA event to input queue
    j2me_input_post_key(J2ME_AUDIO_END_OF_MEDIA, 0);
}
@end

static J2MEAudioDelegate *g_audioDelegate = nil;

static J2MEAudioDelegate *getAudioDelegate(void) {
    if (!g_audioDelegate) {
        g_audioDelegate = [[J2MEAudioDelegate alloc] init];
    }
    return g_audioDelegate;
}

// ============================================================
// Active player tracking (for cleanup between game sessions)
// ============================================================

static NSMutableSet *g_active_audio_players = nil;
static NSMutableSet *g_active_midi_players = nil;

static void track_audio_player(AVAudioPlayer *player) {
    @synchronized ([AVAudioSession class]) {
        if (!g_active_audio_players) g_active_audio_players = [NSMutableSet new];
        [g_active_audio_players addObject:player];
    }
}

static void untrack_audio_player(AVAudioPlayer *player) {
    @synchronized ([AVAudioSession class]) {
        [g_active_audio_players removeObject:player];
    }
}

static void track_midi_player(AVMIDIPlayer *player) {
    @synchronized ([AVAudioSession class]) {
        if (!g_active_midi_players) g_active_midi_players = [NSMutableSet new];
        [g_active_midi_players addObject:player];
    }
}

static void untrack_midi_player(AVMIDIPlayer *player) {
    @synchronized ([AVAudioSession class]) {
        [g_active_midi_players removeObject:player];
    }
}

// ---- mute and pause (spec 051 R11, R7) ----

static BOOL g_muted = NO;
static char kGameVolumeKey;              // the volume the game asked for (the player's own is 0 while muted)
static NSMutableSet *g_midi_intent = nil;   // MIDI players the game has started and not stopped
static NSMutableSet *g_paused_audio = nil;  // players paused by j2me_audio_pause_all
static NSMutableSet *g_paused_midi = nil;

static float game_volume(AVAudioPlayer *p) {
    NSNumber *v = objc_getAssociatedObject(p, &kGameVolumeKey);
    return v ? v.floatValue : 1.0f;
}

static void apply_volume(AVAudioPlayer *p) { p.volume = g_muted ? 0.0f : game_volume(p); }

static void midi_play_if_audible(AVMIDIPlayer *p) {
    if (!g_muted) [p play:nil];
}

void j2me_audio_set_muted(int muted) {
    @synchronized ([AVAudioSession class]) {
        g_muted = muted != 0;
        for (AVAudioPlayer *p in [g_active_audio_players copy]) apply_volume(p);
        for (AVMIDIPlayer *p in [g_active_midi_players copy]) {
            if (g_muted) {
                if (p.isPlaying) [p stop];
            } else if ([g_midi_intent containsObject:p] && !p.isPlaying && p.currentPosition < p.duration) {
                [p play:nil];
            }
        }
    }
}

void j2me_audio_pause_all(void) {
    @synchronized ([AVAudioSession class]) {
        if (!g_paused_audio) g_paused_audio = [NSMutableSet new];
        if (!g_paused_midi) g_paused_midi = [NSMutableSet new];
        for (AVAudioPlayer *p in [g_active_audio_players copy]) {
            if (p.isPlaying) { [p pause]; [g_paused_audio addObject:p]; }
        }
        for (AVMIDIPlayer *p in [g_active_midi_players copy]) {
            if (p.isPlaying) { [p stop]; [g_paused_midi addObject:p]; }
        }
    }
}

void j2me_audio_resume_all(void) {
    @synchronized ([AVAudioSession class]) {
        for (AVAudioPlayer *p in [g_paused_audio copy]) {
            if ([g_active_audio_players containsObject:p]) [p play];
        }
        for (AVMIDIPlayer *p in [g_paused_midi copy]) {
            if ([g_active_midi_players containsObject:p]) midi_play_if_audible(p);
        }
        [g_paused_audio removeAllObjects];
        [g_paused_midi removeAllObjects];
    }
}

void j2me_audio_stop_all(void) {
    NSSet *midiSnapshot = nil;

    @synchronized ([AVAudioSession class]) {
        [g_midi_intent removeAllObjects];
        [g_paused_audio removeAllObjects];
        [g_paused_midi removeAllObjects];
        if (g_active_audio_players) {
            for (AVAudioPlayer *p in [g_active_audio_players copy]) {
                [p stop];
                CFRelease((__bridge CFTypeRef)p);
            }
            [g_active_audio_players removeAllObjects];
        }
        if (g_active_midi_players) {
            // Take a snapshot and clear the tracking set while holding the lock.
            // Actual stop+release of MIDI players must happen on the main thread
            // because AVMIDIPlayer's internal AUGraph asserts during dealloc if
            // the AudioUnit is still in a render callback on another thread.
            midiSnapshot = [g_active_midi_players copy];
            [g_active_midi_players removeAllObjects];
        }
    }

    if (midiSnapshot.count > 0) {
        if ([NSThread isMainThread]) {
            for (AVMIDIPlayer *p in midiSnapshot) {
                [p stop];
                CFRelease((__bridge CFTypeRef)p);
            }
        } else {
            dispatch_sync(dispatch_get_main_queue(), ^{
                for (AVMIDIPlayer *p in midiSnapshot) {
                    [p stop];
                    CFRelease((__bridge CFTypeRef)p);
                }
            });
        }
    }

    
}

// ============================================================
// WAV/MP3 — AVAudioPlayer
// ============================================================

static s32 n_audioCreatePlayer(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    Instance *arr = env->localvar_getRefer(runtime->localvar, 0);

    if (!arr) { env->push_long(runtime->stack, 0); return RUNTIME_STATUS_NORMAL; }

    ensureAudioSession();

    s32 length = jarray_length(arr);
    NSData *data = [NSData dataWithBytes:jarray_body(arr) length:length];

    NSError *error = nil;
    AVAudioPlayer *player = [[AVAudioPlayer alloc] initWithData:data error:&error];
    if (error || !player) {
        printf("[J2ME Audio] AVAudioPlayer init error: %s\n",
               error ? [[error localizedDescription] UTF8String] : "nil");
        env->push_long(runtime->stack, 0);
        return RUNTIME_STATUS_NORMAL;
    }

    player.delegate = getAudioDelegate();
    [player prepareToPlay];
    apply_volume(player); // 0 when started while muted
    // Prevent ARC from releasing — bridge retain
    CFRetain((__bridge CFTypeRef)player);
    track_audio_player(player);
    env->push_long(runtime->stack, (s64)(intptr_t)(__bridge void *)player);
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioStart(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    if (handle) {
        AVAudioPlayer *player = (__bridge AVAudioPlayer *)(void *)(intptr_t)handle;
        [player play];
    }
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioStop(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    if (handle) {
        AVAudioPlayer *player = (__bridge AVAudioPlayer *)(void *)(intptr_t)handle;
        [player pause];
    }
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioClose(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    if (handle) {
        AVAudioPlayer *player = (__bridge AVAudioPlayer *)(void *)(intptr_t)handle;
        [player stop];
        untrack_audio_player(player);
        CFRelease((__bridge CFTypeRef)player);
    }
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioSetLoop(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    s32 count = env->localvar_getInt(runtime->localvar, 2);
    if (handle) {
        AVAudioPlayer *player = (__bridge AVAudioPlayer *)(void *)(intptr_t)handle;
        player.numberOfLoops = count; // -1 = infinite, 0 = play once
    }
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioSetVolume(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    // float is passed as int bits in localvar slot 2
    s32 bits = env->localvar_getInt(runtime->localvar, 2);
    float volume;
    memcpy(&volume, &bits, sizeof(float));
    if (handle) {
        AVAudioPlayer *player = (__bridge AVAudioPlayer *)(void *)(intptr_t)handle;
        objc_setAssociatedObject(player, &kGameVolumeKey, @(volume), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        apply_volume(player);
    }
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioGetDuration(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    s64 duration = -1;
    if (handle) {
        AVAudioPlayer *player = (__bridge AVAudioPlayer *)(void *)(intptr_t)handle;
        duration = (s64)(player.duration * 1000000.0); // microseconds
    }
    env->push_long(runtime->stack, duration);
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioGetTime(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    s64 time = 0;
    if (handle) {
        AVAudioPlayer *player = (__bridge AVAudioPlayer *)(void *)(intptr_t)handle;
        time = (s64)(player.currentTime * 1000000.0); // microseconds
    }
    env->push_long(runtime->stack, time);
    return RUNTIME_STATUS_NORMAL;
}

// ============================================================
// MIDI — AVMIDIPlayer + gs_instruments.sf2
// ============================================================

static s32 n_audioCreateMidiPlayer(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    Instance *arr = env->localvar_getRefer(runtime->localvar, 0);

    if (!arr) { env->push_long(runtime->stack, 0); return RUNTIME_STATUS_NORMAL; }

    ensureAudioSession();

    s32 length = jarray_length(arr);
    NSData *data = [NSData dataWithBytes:jarray_body(arr) length:length];
    NSURL *sfURL = getSoundFontURL();

    NSError *error = nil;
    AVMIDIPlayer *player = [[AVMIDIPlayer alloc] initWithData:data
                                                 soundBankURL:sfURL
                                                        error:&error];
    if (error || !player) {
        printf("[J2ME Audio] AVMIDIPlayer init error: %s\n",
               error ? [[error localizedDescription] UTF8String] : "nil");
        env->push_long(runtime->stack, 0);
        return RUNTIME_STATUS_NORMAL;
    }

    [player prepareToPlay];
    CFRetain((__bridge CFTypeRef)player);
    track_midi_player(player);
    env->push_long(runtime->stack, (s64)(intptr_t)(__bridge void *)player);
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioMidiStart(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    if (handle) {
        AVMIDIPlayer *player = (__bridge AVMIDIPlayer *)(void *)(intptr_t)handle;
        @synchronized ([AVAudioSession class]) {
            if (!g_midi_intent) g_midi_intent = [NSMutableSet new];
            [g_midi_intent addObject:player];
        }
        midi_play_if_audible(player);
    }
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioMidiStop(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    if (handle) {
        AVMIDIPlayer *player = (__bridge AVMIDIPlayer *)(void *)(intptr_t)handle;
        @synchronized ([AVAudioSession class]) { [g_midi_intent removeObject:player]; }
        [player stop];
    }
    return RUNTIME_STATUS_NORMAL;
}

static s32 n_audioMidiClose(Runtime *runtime, JClass *clazz) {
    JniEnv *env = runtime->jnienv;
    s64 handle = env->localvar_getLong_2slot(runtime->localvar, 0);
    if (handle) {
        AVMIDIPlayer *player = (__bridge AVMIDIPlayer *)(void *)(intptr_t)handle;
        @synchronized ([AVAudioSession class]) { [g_midi_intent removeObject:player]; }
        [player stop];
        untrack_midi_player(player);
        CFRelease((__bridge CFTypeRef)player);
    }
    return RUNTIME_STATUS_NORMAL;
}

// ============================================================
// Tone — convenience (not used directly, Java uses ToneManager)
// ============================================================

static s32 n_audioPlayTone(Runtime *runtime, JClass *clazz) {
    // This is a fallback — normally ToneManager handles playTone via TonePlayer
    JniEnv *env = runtime->jnienv;
    s32 note = env->localvar_getInt(runtime->localvar, 0);
    s32 duration = env->localvar_getInt(runtime->localvar, 1);
    s32 volume = env->localvar_getInt(runtime->localvar, 2);
    printf("[J2ME Audio] playTone: note=%d duration=%d volume=%d\n", note, duration, volume);
    // Tone is handled by Java ToneManager → ToneSequence → MIDI → AVMIDIPlayer
    return RUNTIME_STATUS_NORMAL;
}

// ============================================================
// Native method table
// ============================================================

#define CLS "javax/microedition/lcdui/NativeBridge"

static java_native_method j2me_audio_methods[] = {
    // WAV/MP3
    {CLS, "audioCreatePlayer",     "([B)J",   n_audioCreatePlayer},
    {CLS, "audioStart",            "(J)V",    n_audioStart},
    {CLS, "audioStop",             "(J)V",    n_audioStop},
    {CLS, "audioClose",            "(J)V",    n_audioClose},
    {CLS, "audioSetLoop",          "(JI)V",   n_audioSetLoop},
    {CLS, "audioSetVolume",        "(JF)V",   n_audioSetVolume},
    {CLS, "audioGetDuration",      "(J)J",    n_audioGetDuration},
    {CLS, "audioGetTime",          "(J)J",    n_audioGetTime},
    // MIDI
    {CLS, "audioCreateMidiPlayer", "([B)J",   n_audioCreateMidiPlayer},
    {CLS, "audioMidiStart",        "(J)V",    n_audioMidiStart},
    {CLS, "audioMidiStop",         "(J)V",    n_audioMidiStop},
    {CLS, "audioMidiClose",        "(J)V",    n_audioMidiClose},
    // Tone
    {CLS, "audioPlayTone",         "(III)V",  n_audioPlayTone},
};

#undef CLS

void j2me_audio_reg_natives(MiniJVM *jvm) {
    native_reg_lib(jvm, j2me_audio_methods,
                   sizeof(j2me_audio_methods) / sizeof(java_native_method));
    printf("[J2ME Audio] Registered %lu native methods\n",
           sizeof(j2me_audio_methods) / sizeof(java_native_method));
}
