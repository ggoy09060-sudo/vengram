# Vengram

Vengram is an unofficial Telegram client for iOS, built on the official
[Telegram iOS](https://github.com/TelegramMessenger/Telegram-iOS) source code (13.5). It is not affiliated
with Telegram.

All Vengram features live in one menu: **Settings → Vengram**.

## Sources and credits

Vengram combines features from several open-source Telegram clients for iOS. Each feature is taken once
(no duplicates), checked, and moved into Vengram's own modules (`Vengram/`, prefix `VG`).

| Source | License | What Vengram takes (status) |
|---|---|---|
| [Telegram iOS](https://github.com/TelegramMessenger/Telegram-iOS) 13.5 | GPL-2.0 | The base app (done) |
| [Ghostgram](https://github.com/ichmagmaus111/ghostgram) | GPL-2.0 | Module framework and settings menu; ghost mode, deleted/edited messages, chat protection, voice, calls & media, interface, export (done) |
| [Wraithgram](https://github.com/yyqyu/Wraithgram) | GPL-2.0 | Account session backup (Keychain) (done) |
| [AstraGram](https://github.com/dedsec-reth0/astragram) | GPL-2.0 | AI with your own key (OpenAI-compatible: OpenAI, OpenRouter, Groq, DeepSeek, Gemini, xAI, Anthropic), JavaScript plugins (Astra/AyuGram API), message templates, CI workflow (done); hide stories, bookmarks, user ID, keyword filter — already in Ghostgram |
| [FullGram](https://github.com/shermanko/FullGram) | see repo | Anti-scam warnings and risky-file check, song lyrics (LRCLIB / lyrics.ovh, synced with the player) (done); profanity bleep — removed at the owner's request; settings search — already in Ghostgram's menu |
| [TrollGram](https://github.com/vnikolas2009/TrollGram) | see repo | Privacy toggles — already covered by Ghostgram's ghost mode |
| [ViboGram](https://github.com/vibeDN/ViboGram) | see repo | Text effects in Margelet's format: rainbow, big, small, dim (done); message archive — covered by anti-delete; Python plugins — not taken: ViboGram's runtime only runs a file once (no plugin API), adds ~70 MB, and exteraGram plugins need Android's Java classes |
| [Darkgram](https://github.com/leshaed/darkgra) | see repo | Password encryption of messages (done, rewritten: AES-GCM; reads DGE1); voice lab — covered by the voice changer |
| [TGExtra](https://github.com/Aj3radi/TGExtra), [Mx](https://github.com/fightroad/mxgram) | see repo | Contacts' profile change log, keyword alerts, mute all, ghost-mode schedule, online alerts, sound of a video/music as a voice message, keeping deleted stories until their expiry, fast videos saved at 30 fps (done); download boost and call confirmation — already in Ghostgram |

### What Vengram leaves out on purpose

- Hiding screenshots from the other person and keeping view-once / self-destructing media: they override
  the other person's explicit choice.
- Anything that talks to the source projects' own servers (badges, cosmetics, streaks, mask catalogs,
  TikTok downloads). Vengram runs no servers; network features go only to Telegram or to services whose
  keys you enter yourself.
- Unlocking paid Telegram Premium / Pro features.
- Importing someone else's session (auth key) and fake GPS: risky for the account; Telegram already lets you
  send any point on the map.

## Building

GitHub Actions builds an unsigned IPA when started by hand (Actions → Build → Run workflow) or on a push whose
commit message contains `[build]` (`.github/workflows/build.yml`).
Add two repository secrets first (Settings → Secrets and variables → Actions):

- `TELEGRAM_API_ID` — the numeric api_id from <https://my.telegram.org/apps>
- `TELEGRAM_API_HASH` — the api_hash from the same page

The IPA appears under Releases. Install it with SideStore, AltStore or Sideloadly.

## License

GPL-2.0, like Telegram iOS and the projects above (`LICENSE`).
