# Gobbo

Stretch, drink, walk, repeat.

A small macOS menu bar app that reminds you to stretch and to drink water, with two mascots who need it more than you do:

- **Nonno** peeks out from behind the edge of your screen, then walks across the top, bent over his cane. He straightens up as he goes, tosses the cane, and gets decades younger.
- **Cactus** peeks out too, steps in so dry that even a cactus gave up, drinks a glass, and blooms.

Gobbo is Italian for hunchback. There's a second pack, **Don**, in two outfits: **Settings › Appearance**.

They never steal focus, and everything around them stays clickable. Prefer something calmer? **Settings › Style › Notification card**.

## Install

Needs macOS 13 or later and the Xcode command line tools.

```bash
scripts/install.sh
```

This builds `Gobbo.app`, puts it in `~/Applications`, and opens it. On first launch it also sets itself to open at login. You can turn that off in Settings.

To uninstall, turn off **Settings › Open at login**, quit Gobbo, and drag it to the Trash. Its settings are in `~/Library/Application Support/Gobbo`.

## How it works

- A stretch every 20 minutes and water every 60. Change either, or switch either off, under **Settings** in the menu bar.
- Point at a mascot and they wait for you. Click one for its card: **Start** times the stretch, **Drank it** logs a glass, **Snooze** brings them back in 10 minutes.
- Ignore them and they leave. An ignored card leaves after a minute.
- With Reduce motion on, you always get the card.
- Five minutes away counts as a stretch break, so that clock starts over. The water clock keeps going, and waits until you're back.
- Two reminders never come within five minutes of each other.
- No cards while an app uses your mic or camera. You can also hold them during calendar events or quiet hours.

Everything stays on your Mac: no account, no network, no analytics.

## Battery

- No polling loop. One timer sleeps until the next moment that matters, with tolerance so macOS can batch it. At most it wakes about every five minutes while you work, and every minute or so while a card is on hold or you're away.
- Nothing is scheduled while the display sleeps.
- The web view behind a mascot or card exists only while it's on screen.
- The walk is stepped like stop motion, in a window just big enough for the mascot.

## Settings file

`~/Library/Application Support/Gobbo/config.json` (**Settings › Edit config file…**)

| key | default | what it does |
|---|---|---|
| `remindStretch`, `remindWater` | `true` | turn each reminder on or off |
| `stretchMinutes` | `20` | time between stretches |
| `waterMinutes` | `60` | time between glasses |
| `snoozeMinutes` | `10` | how long Snooze waits |
| `position` | `top-right` | `top-right`, `top-left`, `bottom-right`, `bottom-left` |
| `inset` | `16` | distance from the screen edge |
| `quietHours` | off, `22:00` to `07:00` | no cards in this window when `enabled` is true |
| `enabledExercises` | all | ids from `exercises.json`, in the order you want them |
| `focus` | `all` | `neck`, `hips`, `all`, or `custom` |
| `pack` | `nonno` | `nonno` (Nonno and Cactus) or `don` |
| `look` | `random` | for `don`: `biker`, `mask`, or `random` for a new one each time |
| `style` | `walk` | `walk` (across the top of the screen) or `card` (notification) |
| `expandSteps` | `false` | open How to on every stretch |
| `announce` | `false` | open each card with "It's time to stretch!" or "drink!" |
| `holdDuringCalls` | `true` | no cards while the mic or camera is in use |
| `holdDuringCalendarEvents` | `false` | no cards during busy events (asks for calendar access) |

## Working on it

```bash
scripts/test.sh           # checks, no Xcode needed
scripts/dev.sh water      # test, rebuild, run with throwaway settings, and show a card
                          # (stretch, water, intro, or home)
```

To add an exercise, add an entry to `app/Resources/exercises.json`, draw `app/figures/<id>.svg` with the same tagged parts as an existing pose, and run `scripts/build-figures.py` to dress it as Nonno. `card.html` and `walk.html` (add `#water` for Cactus) run as demos in a browser: `python3 -m http.server --bind 127.0.0.1 -d app/Resources`.

## Credits

Built on [Noodle](https://github.com/pcybriwsky/noodle) by Pete Cybriwsky: the app's foundation, the stretch poses and the card started there. MIT, see [LICENSE](LICENSE).
