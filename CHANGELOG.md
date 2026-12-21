# Changelog
Format: [Keep a Changelog](https://keepachangelog.com/). Versions follow SemVer.

## [Unreleased]
### Added
- The island can grow into a window: every project grouped by what it needs and, for the chosen one, what you asked, the last answer, files changed and each step. Minimising or closing it goes back to the notch.
- Favorites, a finished-job toast and an optional live video preview.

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
