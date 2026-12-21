#include "voicechat.h"

#if UNIDEX_EMU
// The browser emulator has no microphone, speaker or ESP32 TLS stack. Keep the launcher
// entry visible there, but leave the hardware-only implementation out of the WASM build.
#include "../../core/theme.h"

static void draw() {
  drawHeader("Voice Chat");
  drawEmpty("Use on device", "Microphone and speaker", "need ESP32 hardware");
  drawHints("", "", "");
}
static void onEnter() {}
static Redraw onButton(Event e) { return e == Event::AShort ? Redraw::Exit : Redraw::None; }
static Redraw onBack() { return Redraw::Exit; }
extern const App voiceChatApp = {"Voice Chat", ICON_APPS, onEnter, onButton, draw, nullptr, onBack,
                                 nullptr, nullptr, false, nullptr};

#else
#include <Arduino.h>
#include <ArduinoJson.h>
#include <mbedtls/base64.h>
#include <esp_heap_caps.h>
#include <algorithm>
#include <cstring>
#include "../notes/job.h"
#include "../notes/record.h"
#include "../notes/store.h"
#include "../../core/app.h"
#include "../../core/audio.h"
#include "../../core/battery.h"
#include "../../core/credentials.h"
#include "../../core/devtools.h"
#include "../../core/display.h"
#include "../../core/input.h"
#include "../../core/launcher.h"
#include "../../core/net.h"
#include "../../core/power.h"
#include "../../core/theme.h"

static const char *const HOST = "unidex-voice.opik.net";
static const char *const PATH = "/v1/device/turn";
static const uint32_t MAX_RECORD_SECONDS = 12;
static const size_t MAX_REPLY_BYTES = 560000;
static const char BOUNDARY[] = "unidexvoice7MA4YWxkTrZu0gW";

enum Screen : uint8_t { READY, WORKING, ANSWER };
static Screen screen = READY;
static String heard, replyText, progressText;

static const char *const ICON_VOICE[40] = {
  "........................................",
  "..................##....................",
  ".................####...................",
  "................######..................",
  "...............########.................",
  "..............##########................",
  ".............############...............",
  ".............############...............",
  ".............############...............",
  ".............############...............",
  ".............############...............",
  ".............############...............",
  "..............##########................",
  "...............########.................",
  "................######..................",
  ".................####...................",
  "..................##....................",
  "..................##....................",
  "...............########.................",
  "..............##########................",
  "............##############..............",
  "...........################.............",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................",
  "........................................"
};

static void draw() {
  if (screen == WORKING) {
    drawHeader("Voice Chat");
    drawEmpty(progressText.c_str(), heard.length() ? fitText(heard.c_str(), 176).c_str() : "", "");
    drawHints("", "", "");
    return;
  }
  if (screen == READY) {
    drawHeader("Voice Chat");
    drawEmpty("Ready to talk", "Hold B and speak", "Release to send");
    drawHints("done", "", "talk");
    return;
  }
  drawHeader("Voice Chat");
  int16_t y = CONTENT_TOP + 10;
  display.setFont(FONT_TINY);
  if (heard.length()) {
    display.setCursor(MARGIN, y);
    display.print(fitText(("You: " + heard).c_str(), display.width() - 2 * MARGIN));
    y += 17;
  }
  display.setFont(FONT_SMALL);
  String lines[6];
  const int count = min(wrapText(replyText.c_str(), display.width() - 2 * MARGIN, lines, 6), 6);
  for (int i = 0; i < count && y < HINTS_TOP - 4; i++, y += 18) {
    display.setCursor(MARGIN, y);
    display.print(lines[i]);
  }
  drawHints("done", "", "talk again");
}

static void show(Screen s) {
  screen = s;
  if (launcherShowing(&voiceChatApp)) displayShow(draw, false);
  else launcherInterrupt(&voiceChatApp);
}

static const char *httpError(int status) {
  if (status < 0) return "No connection to Voice VPS";
  if (status == 401 || status == 403) return "Voice token rejected";
  if (status == 413) return "Recording too large";
  if (status == 429) return "Voice VPS is busy";
  if (status >= 500) return "Voice VPS error";
  return "Voice request failed";
}

static const char *sendTurn(int16_t *samples, size_t count) {
  const String token = credGet("voice_token");
  if (!token.length()) return "Add Voice token in Setup";
  if (!credWifiAny()) return "Add WiFi in Setup";
  if (jobBusy() || netClaimed()) return "WiFi busy: try again soon";
  if (const char *low = batteryTooLow()) return low;

  powerHold();
  netClaim(true);
  const char *err = netConnect();
  String body;
  if (!err) {
    progressText = "Sending your voice...";
    show(WORKING);
    uint8_t wav[44];
    storeWavHeader(wav, count * sizeof(int16_t));
    String pre = String("--") + BOUNDARY +
                 "\r\nContent-Disposition: form-data; name=\"file\"; filename=\"voice.wav\"\r\n"
                 "Content-Type: audio/wav\r\n\r\n";
    String post = String("\r\n--") + BOUNDARY + "--\r\n";
    NetPart parts[] = {NetPart::text(pre), NetPart::bytes(wav, sizeof wav),
                       NetPart::bytes(samples, count * sizeof(int16_t)), NetPart::text(post)};
    const String headers = "Authorization: Bearer " + token +
                           "\r\nContent-Type: multipart/form-data; boundary=" + BOUNDARY + "\r\n";
    const int status = netHttps(HOST, "POST", PATH, headers, parts, 4, body, MAX_REPLY_BYTES);
    if (status != 200) err = httpError(status);
  }

  if (!err) {
    JsonDocument filter, doc;
    filter["transcript"] = true;
    filter["reply"] = true;
    DeserializationError parseErr = deserializeJson(doc, body, DeserializationOption::Filter(filter));
    if (parseErr) {
      err = "Bad reply from Voice VPS";
    } else {
      heard = asciiText(String(doc["transcript"] | ""));
      replyText = asciiText(String(doc["reply"] | ""));
      heard.trim();
      replyText.trim();
      const char marker[] = "\"audio_base64\":\"";
      const int at = body.indexOf(marker);
      if (at < 0) {
        err = "Voice reply has no audio";
      } else {
        const int from = at + sizeof(marker) - 1;
        const int to = body.indexOf('"', from);
        if (to <= from || (size_t)(to - from) > MAX_REPLY_BYTES) {
          err = "Voice audio is invalid";
        } else {
          const size_t encoded = (size_t)(to - from);
          const size_t capacity = encoded * 3 / 4 + 8;
          uint8_t *audio = (uint8_t *)heap_caps_malloc(capacity, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
          if (!audio) err = "Not enough memory for voice";
          else {
            size_t decoded = 0;
            const int rc = mbedtls_base64_decode(audio, capacity, &decoded,
                                                  (const unsigned char *)body.c_str() + from, encoded);
            if (rc != 0 || decoded < 44 || memcmp(audio, "RIFF", 4) || memcmp(audio + 8, "WAVE", 4)) {
              err = "Voice audio format is invalid";
            } else {
              size_t dataAt = 12;
              while (dataAt + 8 <= decoded && memcmp(audio + dataAt, "data", 4)) {
                const uint32_t chunk = (uint32_t)audio[dataAt + 4] |
                                       (uint32_t)audio[dataAt + 5] << 8 |
                                       (uint32_t)audio[dataAt + 6] << 16 |
                                       (uint32_t)audio[dataAt + 7] << 24;
                dataAt += 8 + chunk + (chunk & 1);
              }
              if (dataAt + 8 > decoded || memcmp(audio + dataAt, "data", 4)) {
                err = "Voice WAV has no audio data";
              } else {
                const uint32_t formatRate = (uint32_t)audio[24] | (uint32_t)audio[25] << 8 |
                                          (uint32_t)audio[26] << 16 | (uint32_t)audio[27] << 24;
                dataAt += 8;
                if (audio[20] != 1 || audio[21] != 0 || audio[22] != 1 || audio[23] != 0 ||
                    audio[34] != 16 || audio[35] != 0 || formatRate != AUDIO_RATE) {
                  err = "Voice WAV must be mono 16 kHz PCM";
                } else if (audioPlayBegin()) {
                  const uint32_t declaredBytes = (uint32_t)audio[dataAt - 4] |
                                                 (uint32_t)audio[dataAt - 3] << 8 |
                                                 (uint32_t)audio[dataAt - 2] << 16 |
                                                 (uint32_t)audio[dataAt - 1] << 24;
                  const size_t available = decoded - dataAt;
                  const size_t dataBytes = min(available, (size_t)declaredBytes);
                  const size_t sampleCount = (dataBytes & ~1U) / sizeof(int16_t);
                  const int16_t *pcm = (const int16_t *)(audio + dataAt);
                  for (size_t sent = 0; sent < sampleCount; sent += 512) {
                    powerAlive();
                    audioPlay(pcm + sent, min((size_t)512, sampleCount - sent));
                  }
                  audioPlayEnd(false);
                } else {
                  err = "Speaker not found";
                }
              }
            }
            heap_caps_free(audio);
          }
        }
      }
    }
  }

  body = "";
  netOff();
  netClaim(false);
  powerRelease();
  return err;
}

static void listen() {
  if (!credHas("voice_token")) {
    replyText = "Add your private Voice Chat token in Setup.";
    heard = "";
    return show(ANSWER);
  }
  if (!credWifiAny()) {
    replyText = "Connect WiFi in Setup first.";
    heard = "";
    return show(ANSWER);
  }
  if (jobBusy() || netClaimed() || !jobCanTake()) {
    replyText = "WiFi or Notes are busy. Try again.";
    heard = "";
    return show(ANSWER);
  }
  if (const char *low = batteryTooLow()) {
    replyText = low;
    heard = "";
    return show(ANSWER);
  }
  int16_t *samples = nullptr;
  size_t count = 0;
  if (const char *why = recordWhileHeld(MAX_RECORD_SECONDS, samples, count)) {
    replyText = why;
    heard = "";
    return show(ANSWER);
  }
  progressText = "Connecting...";
  show(WORKING);
  const char *err = sendTurn(samples, count);
  jobGiveBuffer(samples);
  if (err) {
    replyText = err;
    if (!heard.length()) heard = "";
  }
  if (!replyText.length() && !err) replyText = "The assistant returned an empty reply.";
  show(ANSWER);
}

static void onEnter() {
  screen = READY;
  heard = "";
  replyText = "";
}

static Redraw onButton(Event e) {
  if (e == Event::AShort) return Redraw::Exit;
  if (e == Event::BLong) {
    heard = "";
    replyText = "";
    listen();
    return Redraw::Full;
  }
  if (e == Event::BShort && screen == ANSWER) {
    screen = READY;
    heard = "";
    replyText = "";
    return Redraw::Full;
  }
  return Redraw::None;
}

static Redraw onBack() { return Redraw::Exit; }
extern const App voiceChatApp = {"Voice Chat", ICON_VOICE, onEnter, onButton, draw, nullptr, onBack,
                                 nullptr, nullptr, false, nullptr};

#endif  // !UNIDEX_EMU
