# Surprise Me

A lightweight World of Warcraft addon for **3.3.5a** that automatically invites players to your group or raid when they whisper a configured trigger phrase.

**Author:** Cinos

---

## Features

- **Multiple trigger strings** — define as many invite phrases as you like
- **Auto party-to-raid conversion** — when your group is full (5 players), the next matching whisper automatically converts the group to a raid before sending the invite
- **Auto response whisper** — optionally send a custom whisper reply whenever an invite is triggered
- **Case-insensitive matching** — optionally ignore letter case when matching whispers
- **Guild-only mode** — optionally restrict invites to guild members only
- **Movable minimap button** — left-click to open config, right-click to toggle invites on/off, drag to reposition
- **Persistent settings** — all configuration is saved between sessions via SavedVariables

---

## Installation

1. Download or clone this repository.
2. Copy the `SurpriseMe` folder into your WoW AddOns directory:
   ```
   World of Warcraft\Interface\AddOns\SurpriseMe
   ```
3. Launch WoW and enable the addon from the AddOns menu on the character select screen.

---

## Usage

### Slash Commands

| Command | Description |
|---|---|
| `/sm` or `/sm config` | Open the configuration window |
| `/sm on` | Enable auto invites |
| `/sm off` | Disable auto invites |
| `/sm add <trigger>` | Add an invite trigger string |
| `/sm remove <trigger>` | Remove an invite trigger string |
| `/sm case on\|off` | Toggle case-insensitive matching |
| `/sm guild on\|off` | Toggle guild-members-only mode |
| `/sm status` | Show current settings summary |
| `/sm help` | List all commands |

### Config Window

Open with `/sm config` or by clicking the minimap button.

- **Enable auto invites** — master on/off toggle
- **Enable auto response whisper** — send a reply when an invite fires
- **Case-insensitive matching** — match whispers regardless of capitalisation
- **Guild members only** — only trigger on whispers from guild members
- **Auto response text** — the message sent back to the player when invited
- **Invite Trigger Strings** — add new triggers via the input box; click a row to select it, double-click to delete it

---

## How It Works

1. A player whispers you with an exact trigger string (e.g. `invite me`).
2. If the addon is enabled and the whisper matches a configured trigger:
   - If guild-only mode is on, the sender is checked against your guild roster.
   - If your current group has fewer than 5 members, `InviteUnit` is called immediately.
   - If your group is full (5/5), `ConvertToRaid` is called first, then the invite is queued.
   - If auto response is enabled, a whisper reply is sent back to the player.

---

## License

This project is released for free use and modification. Credit to **Cinos** is appreciated.
