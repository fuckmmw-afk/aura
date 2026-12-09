// «Лёгкий режим»: for phones with little memory (an iPhone 12 has 4 GB). iOS kills a backgrounded Spotify the
// moment the system runs short, and Aura's work (models, LaMa, the lock screen's clips) is what tipped it over: with
// Aura removed, Spotify on such a phone played on. In the lite mode nothing heavy is done while Spotify is in the
// background — what a track needs is made when Spotify is opened again — and all Aura can let go of is let go of.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Aura Lite (a build of its own, AURA_LITE=1, for the 4 GB phones): the lite mode always, with no switch.
#ifndef AURA_LITE
#define AURA_LITE 0
#endif

#define AUKeyLite @"aura.lite"   // written out at the first start: on for phones under 6 GB

BOOL AULowMemoryDevice(void);   // under 6 GB of RAM
BOOL AULite(void);
BOOL AUInBackground(void);      // from the app's notifications; read from any queue
// Memory is short: a pressure warning came in the last minute, or less than 300 MB is left to the process.
BOOL AUMemoryTight(void);
// Heavy work (models, scenes, lock screen clips) should wait: lite and in the background, or memory is short.
BOOL AUHoldBack(void);
// Posted on the main queue when Aura should let go of all it can: Spotify went to the background in the lite mode,
// or memory came under pressure.
extern NSNotificationName const AUShedNotification;
// Posted on the main queue when Spotify comes back to the front after work was held back.
extern NSNotificationName const AUResumeNotification;
// Free memory before the process's limit (os_proc_available_memory), bytes.
uint64_t AUAvailableMemory(void);
void AULiteStart(void);

NS_ASSUME_NONNULL_END
