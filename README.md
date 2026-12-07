# Gobbo

Stretch, drink, walk, repeat.

A small macOS menu bar app that reminds you to stretch and to drink water, without stealing focus.

## Install

Needs macOS 13 or later.

1. Download the `.dmg` from [Releases](https://github.com/nicologandini/gobbo/releases/latest), open it, and drag Gobbo onto Applications.
2. Open Gobbo from Applications. macOS blocks it, because it isn't notarized by Apple. [Allow it once](#if-macos-blocks-gobbo).

Or build it yourself with the Xcode command line tools: `scripts/install.sh` puts it in `~/Applications` and opens it.

On first launch it also sets itself to open at login. You can turn that off in Settings.

To update, use **Settings › Check for updates…**. A downloaded Gobbo offers the latest release, and **Update** downloads it and restarts into it. One you built opens Terminal, pulls `main` into your clone, rebuilds, and restarts, so keep the clone where it is.

To uninstall, turn off **Settings › Open at login**, quit Gobbo, and drag it to the Trash. Its settings are in `~/Library/Application Support/Gobbo`.

### If macOS blocks Gobbo

Only do this for a copy you downloaded from [Releases](https://github.com/nicologandini/gobbo/releases/latest).

On macOS 15 or later:

1. Open Gobbo from Applications. macOS says it was not opened. Click **Done**, not **Move to Trash**.
2. Open the Apple menu › **System Settings**.
3. Click **Privacy & Security** in the sidebar.
4. Scroll down to **Security**. Next to the message that Gobbo was blocked, click **Open Anyway**. The button is there for about an hour after step 1. If it's gone, open Gobbo again.
5. Click **Open Anyway** again to confirm, then use Touch ID or your password.

On macOS 13 or 14:

1. In Applications, Control-click (or right-click) Gobbo and choose **Open**.
2. Click **Open** again.

macOS remembers your choice, so Gobbo opens normally from then on. You may need to do it again after downloading a new version. If **Open Anyway** never appears on a work or school Mac, your organization may not allow it.

## How it works

- A stretch every 20 minutes and water every 60. Change either, or switch either off, under **Settings** in the menu bar.
- Click a reminder to open its card: **Start** times the stretch, **Drank it** logs a glass, **Snooze** brings it back in 10 minutes.
- Ignored reminders go away on their own.
- Five minutes away counts as a stretch break, so that clock starts over. The water clock keeps going, and waits until you're back.
- Two automatic reminders never come within five minutes of each other.
- No reminders while an app uses your mic or camera. You can also hold them during quiet hours.

Everything stays on your Mac: no account, no analytics, and no network unless you click Check for updates, which asks GitHub.

## Battery

- No polling loop. One timer sleeps until the next moment that matters, with tolerance so macOS can batch it. It usually wakes about every five minutes while you work, and more often when a reminder is on hold or you're away.
- Nothing is scheduled while the display sleeps.
- The web view behind a reminder exists only while it's on screen.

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
| `expandSteps` | `false` | open How to on every stretch |
| `announce` | `false` | open each card with "It's time to stretch!" or "drink!" |
| `holdDuringCalls` | `true` | no cards while the mic or camera is in use |

## Working on it

```bash
scripts/build-dmg.sh      # the .dmg for a release (set the version in app/Info.plist first)
scripts/test.sh           # checks, no Xcode needed
scripts/dev.sh water      # test, rebuild, run with separate settings, and show a reminder
                          # (stretch, water, intro, or home)
```

To add an exercise, add an entry to `app/Resources/exercises.json`, draw `app/figures/<id>.svg` with the same tagged parts as an existing pose, and run `scripts/build-figures.py`.

## Credits

Built on [Noodle](https://github.com/pcybriwsky/noodle) by Pete Cybriwsky: the app's foundation, the stretch poses and the card started there. MIT, see [LICENSE](LICENSE).
