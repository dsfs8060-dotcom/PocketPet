#include "apps.h"

// Launcher order. Adding an app: one new file in src/apps/<name>/ plus one line here.
extern const App timetableApp, badgeApp, notesApp, remindersApp, clockApp, gamesApp, petApp, scriptsApp, settingsApp, voiceChatApp;

const App *const APPS[] = {&timetableApp, &notesApp, &remindersApp, &clockApp,   &petApp,
                           &badgeApp,     &gamesApp, &scriptsApp,   &settingsApp, &voiceChatApp};
const int APP_COUNT = sizeof(APPS) / sizeof(APPS[0]);
