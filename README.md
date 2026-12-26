# Anruf

<img src="assets/images/logo.png" width="96" align="right" alt="Anruf logo">

Lena aus Berlin ruft dich jeden Abend an. **Anruf** is a Flutter app for practising
spoken German (B1 → C1) through short phone-call style conversations.

## Features

- **Evening calls, several times a day**: Lena rings at 19:00, 21:00 and 23:00 by default
  (full-screen incoming call). Add, move or remove times in Settings, up to five a day.
- **Welcome tour** on first launch (level pick, call times, permissions) and a
  **"So funktioniert's"** help page explaining every call control, in German with English lines.
- **Words tab, organised**: search, level filter, a topic grid with progress, topic pages grouped
  by word type (Nomen, Verben, Adjektive …) and **flashcards** that start with words you heard in calls.
- **Lena listens**: even without the offline model she reacts to what you said (mood, topic,
  "und du?"), recasts one beginner mistake at a time, asks a fitting follow-up, and gives an
  easier second go when you answer in English or say "Wie bitte?". Logic in `lib/lena.dart`;
  `flutter test test/lena_chat_test.dart --reporter expanded` prints a before/after test chat.
- **Animated Lena**: she blinks and breathes, moves her mouth while talking, tilts her head
  while listening (`lib/lena_avatar.dart`).
- **Beginner-friendly calls**: type and send an answer instead of speaking, "Langsam" repeats her
  last line slower, longer pauses before the mic stops listening.
- **Word of the day** and a "calls today" tracker on the Heute tab.
- **Natural voice (optional)**: a human-sounding female voice (Supertonic 3, offline, about 130 MB),
  with five styles to choose from. The system voice stays the default.
- Offline translation (ML Kit) and an optional offline language model ("Lenas Gehirn").
- **In-app updates**: Settings → "Nach Updates suchen" downloads the newest GitHub release and installs it.

## Releases

Every push runs `.github/workflows/release.yml`, which analyses, tests and builds an arm64 APK.
A push to `master` also publishes a **GitHub Release** tagged `v<major.minor>.<run number>`
(for example `v1.1.12`) with the APK attached. The app compares that number with its own build
number to decide whether an update is available. You can also start the workflow by hand from the
Actions tab ("Run workflow").

### Signing

Android only installs an update over an existing app if both are signed with the same key.

- **Without any setup**, CI makes one signing key and keeps it in the GitHub Actions cache, so
  each release installs over the previous one. GitHub drops a cache that is unused for 7 days,
  so after a week without any build the key changes once and the app has to be reinstalled.
- **For a key that never changes**, add two repository secrets under
  **Settings → Secrets and variables → Actions**: `ANRUF_KEYSTORE_BASE64` and
  `ANRUF_KEYSTORE_PASSWORD` (`ANRUF_KEY_ALIAS` and `ANRUF_KEY_PASSWORD` are optional).
  `tool/signing_secrets.sh` makes a keystore and prints both values. Switching to this key
  needs one reinstall.

Before a reinstall, use **Settings → Back up progress**; after it, **Restore progress**. The
update sheet detects a key change before installing and walks through these steps.

## Natural voice and latency

Supertonic runs through `sherpa-onnx` in its own background isolate, so the UI never stutters.
Lena's text is split into sentences (the first one is kept short) and spoken as a pipeline:
while one sentence plays, the next is already being generated. The model is loaded as soon as a
call starts and unloaded after two idle minutes. On a desktop CPU, one sentence takes roughly
a tenth of its playback time to generate.

## Development

```bash
flutter pub get
flutter analyze && flutter test
flutter run
python3 tool/make_icon.py   # redraws the launcher icon (needs Pillow)
```
