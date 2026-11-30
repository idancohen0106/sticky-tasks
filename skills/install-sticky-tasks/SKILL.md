---
name: install-sticky-tasks
description: Install or update Sticky Tasks, a small always-on-top Mac app with to-do lists and a live view of your open Claude chats (one-line summary, status, groups) and routines. Use when someone asks to install, set up, update or reinstall Sticky Tasks, or asks for "the sticky note app for Claude agents".
---

# Install Sticky Tasks

Builds the app from source on this Mac and puts it in `~/Applications`. Building locally means macOS
does not block it as an unsigned download. Takes about 2 minutes.

## Steps

1. **Check the Mac.** Run `sw_vers -productVersion`. It needs macOS 14 or later; if older, stop and say so.
2. **Check the Command Line Tools.** Run `xcode-select -p`.
   If it fails, run `xcode-select --install`, tell the person to click **Install** in the dialog that
   opens (it takes a few minutes), and wait for them to say it finished before going on.
3. **Get the code.**
   - If `~/dev/sticky-tasks/.git` exists: `git -C ~/dev/sticky-tasks pull --ff-only`
   - Otherwise: `git clone https://github.com/idancohen0106/sticky-tasks.git ~/dev/sticky-tasks`
4. **Build and install.** Run `~/dev/sticky-tasks/build.sh` (allow up to 5 minutes the first time).
   It ends with `Installed: ~/Applications/Sticky Tasks.app`. If it fails, show the last lines of the
   output; the most common cause is missing Command Line Tools (step 2).
5. **Launch it.** If it is already running, quit it first (`pkill -x StickyTasks`), then
   `open ~/Applications/"Sticky Tasks.app"`.

## Tell the person

- Where the window is (a small floating window; the pin button keeps it on top).
- **Agents** tab: their open Claude chats. Click the status to mark a chat *Parked* or
  *Waiting for someone else*; use **+ New group** to make groups, and right-click a group →
  *Edit group…* to add keywords that file new chats automatically.
- Privacy: the app only reads Claude's local files and makes no network calls.
- To update later, ask Claude to "update Sticky Tasks" (this skill again).
