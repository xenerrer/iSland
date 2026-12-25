# Changelog
Format: [Keep a Changelog](https://keepachangelog.com/). Versions follow SemVer.

## [Unreleased]

- Cloud sessions (claude.ai/code) can be pinned by link from the settings menu; a click opens them in the Claude app. They show "No status": Claude Code has no supported way for another app to list them or read their state.

- Removed the live video preview: it recorded the player's window, which made Netflix and similar services black out the video. The app no longer records the screen.

- Says hello under the notch when it starts, so you can tell it is running even with no chat active.
### Added
- The island can grow into a window: every project grouped by what it needs and, for the chosen one, what you asked, the last answer, files changed and each step. The projects are a bento grid filed into sections by folder, by the names in the titles and, for the rest, by Apple's on-device model; right-click a card to move it, and the choice is remembered and teaches the next ones. Each card says where the project stands, and the chats that stopped waiting for you are gathered on top. Minimising or closing it goes back to the notch.
- Favorites, and a finished-job toast.

## [0.5.0]
### Added
- Bento tiles: the open island redesigned as a grid of rounded tiles; approval as one big tile; long commands scroll and can be approved.
- Multi-display support: island on the main display by default; all displays or one specific display from Settings → Displays.
- Codex CLI and Gemini CLI support with each agent's own spinner; guided first run; Macs without a notch.
- Mirror, photo, pomodoro, agenda scrolling, new-chat shortcut, hide in full-screen video.
### Changed
- Closing animation sequenced (content leaves, then the container closes).
### Security
- Hardened local socket, display-text sanitization, review gate for long approvals, pinned adapter checksums. See docs/SECURITY.md.
