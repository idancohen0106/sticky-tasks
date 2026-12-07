# Sticky Tasks

A small, always-on-top Mac window for your to-do lists and your Claude chats.

<p>
  <img src="docs/agents.png" width="380" alt="Agents tab">
  <img src="docs/lists.png" width="380" alt="Lists tab">
</p>

- **Lists:** To do, Projects, or any list you add. Paste a link and it turns into a clickable chip
  (Google Slides, Sheets and Docs, Jira, GitHub PRs, Slack, Figma and more get their own icon).
- **Agents:** every open Claude Code chat, with a one-line summary of where it stands.
  - Click **↗** to jump into the chat in Claude, or **✓** to mark it done.
  - Click the status to switch between **Waiting for you**, **Waiting for someone else** and **Parked**.
    Only "Waiting for you" counts in the orange badge.
  - Make **groups** (the **+** next to *All*) and file chats into them: drag a card onto a group,
    or click the small icon on the card. Give a group keywords (right-click it → *Edit group…*)
    and new chats whose title or first message match are filed automatically, but only when
    exactly one group matches.
- **Routines:** your Claude routines (scheduled tasks), with a button that opens each one in Claude.
  - On top, the runs from the last 14 days that Claude flagged: red when a run needs you, orange when
    it's worth a look, with its links. **Open in Claude** jumps to the run's chat; **Got it** hides it
    (find it again under *Handled*). The tab badge counts the runs still waiting on you.
- **Looks:** the palette button switches between a native macOS look, a dark graphite look, and sticky-note colors.
  The pin keeps the window on top.

## Privacy

Everything stays on your Mac. The app only **reads** files Claude already keeps locally
(`~/.claude/sessions`, `~/.claude/projects`, and Claude's routines file) and stores its own data in
`~/Library/Application Support/StickyTasks`. It makes no network calls.

## Install

Needs macOS 14 or later and Apple's Command Line Tools.

```bash
xcode-select --install          # skip if already installed
git clone https://github.com/idancohen0106/sticky-tasks.git ~/dev/sticky-tasks
~/dev/sticky-tasks/build.sh
open ~/Applications/"Sticky Tasks.app"
```

It is built on your own Mac, so macOS does not block it as a downloaded app.
Or ask Claude: the `skills/install-sticky-tasks` skill does all of this for you.

**Update:** `cd ~/dev/sticky-tasks && git pull && ./build.sh`

**Uninstall:** delete `~/Applications/Sticky Tasks.app` and `~/Library/Application Support/StickyTasks`.

## Development

`build.sh` compiles `Sources/StickyTasks/*.swift` with `swiftc` (no Xcode project, no SwiftPM),
packages the `.app`, signs it ad hoc and copies it to `~/Applications`.

To check the UI without clicking around, render the window to a PNG:

```bash
STICKY_DATA_DIR=/tmp/sticky-demo STICKY_NO_SCAN=1 STICKY_SNAPSHOT=/tmp/shot \
  ~/Applications/"Sticky Tasks.app"/Contents/MacOS/StickyTasks
```

`STICKY_DATA_DIR` points the app at a scratch data folder, `STICKY_NO_SCAN` hides your real chats,
and the tab shown is set with `defaults write local.stickytasks tab -string agents` (or `lists`, `routines`).
