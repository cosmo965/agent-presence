<img src="assets/art/app-icon.png" width="96" height="96" alt="">

# Agent Presence

A macOS menu bar app that shows what your coding agents are doing in [T3 Code](https://t3.codes) as your Discord activity, in the style of the VS Code presence extensions.

> Unofficial. Not made by, endorsed by or affiliated with T3 Tools, Inc. or Discord.

```text
T3 Code
Cooking... 🔥
my-game · Opus 5.6 · +2 agents
04:12 elapsed
```

## Why

T3 Code has no Discord activity of its own and no plugin system to add one. Agent Presence reads the state T3 Code already keeps on your Mac, so friends can see what you're building without T3 Code being changed. You decide what they see.

## Set up

Needs macOS 14 or newer, the Discord desktop app, T3 Code, and the Xcode Command Line Tools (`xcode-select --install`).

1. Build and install to `/Applications`:
   ```sh
   scripts/build-app.sh --install
   ```
2. Create an application in the [Discord Developer Portal](https://discord.com/developers/applications).
3. Paste its **Application ID** into the app's settings.
4. Optional: on the application's **Rich Presence → Art Assets** page, upload `working`, `waiting` and `idle` from [`assets/art`](assets/art), keeping those names. They add status badges. Reconnect afterwards by switching Rich Presence off and on.

If nothing appears, turn on **Share your detected activities with others** in Discord's **Activity Privacy** settings.

## Use

Click the antenna icon in the menu bar to switch Rich Presence on or off and preview the card. The app keeps running in the background and opens when you log in. You can turn off **Open at login** in its settings.

If several threads are running, one waiting for you is shown first, then the newest.

| Status | Meaning |
| --- | --- |
| Thinking... 🧠 | Reasoning or starting up |
| Cooking... 🔥 | Writing, editing, running commands or using tools |
| Idle 🤔 | Finished, or waiting for you |

## Restarts and updates

- **After a restart** the app opens by itself with the same settings and reconnects once Discord is running. If macOS has lost the login item, the app adds it back the next time it opens. It stays off if you switched it off.
- **After an update** macOS still sees the same app. Every build is signed with the same certificate, which [`sign-local.sh`](scripts/sign-local.sh) makes once on your Mac. Keep `~/Library/Application Support/Local App Signing`.

## Privacy

| | |
| --- | --- |
| Shown by default | Status, language icon, project name, model, run time, number of other agents |
| Off until you turn it on | File name, branch, thread title, repository link |
| Never sent | Prompts, replies, commands, code, full paths |

You can also hide whole projects. Everything passes through [`CardBuilder`](Sources/PresenceCore/CardBuilder.swift), which drops any value you have turned off.

## How it works

Every 3 seconds the app opens T3 Code's local database read-only, builds a card and sends it to Discord's local socket if it changed, at most once every 5 seconds. That database is internal to T3 Code and may change in an update. If it does, the card disappears and the menu says **Can't read this version**. All the queries are in [`T3Store.swift`](Sources/PresenceCore/T3Store.swift).

## Develop

```sh
scripts/test.sh                            # tests, using a fake Discord
swift run AgentPresence --preview          # print the current card, send nothing
swift scripts/make-art.swift               # redraw assets/art
```

## License

[MIT](LICENSE).

Language icons are loaded from [VSCord](https://github.com/leonardssh/vscord) (MIT). The T3 Code name and icon belong to T3 Tools, Inc. They are used only to show which app the activity comes from, and the title can be changed in settings.
