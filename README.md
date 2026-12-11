<div align="center">

<img src="docs/images/banner.png" alt="Claude Touchbar: Claude Code, alive on your MacBook's Touch Bar" width="100%">

<br>

<p>See what Claude is doing at a glance. Approve tools, switch models and watch your plan limits, without leaving your keyboard.</p>

<a href="https://github.com/FrasIrfan/claude-touchbar/releases/latest/download/Claude-Touchbar.pkg"><img src="https://img.shields.io/badge/Download_for_Mac-Claude--Touchbar.pkg-D97757?style=for-the-badge&logo=apple&logoColor=white&labelColor=1c1c1f" alt="Download Claude-Touchbar.pkg" height="40"></a>&nbsp;&nbsp;<a href="#install"><img src="https://img.shields.io/badge/Install_guide-2_minutes-1c1c1f?style=for-the-badge&labelColor=1c1c1f&color=2c2c31" alt="Install guide" height="40"></a>

<p>
<img src="https://img.shields.io/badge/macOS-12+-D97757?style=flat-square&logo=apple&logoColor=white&labelColor=1c1c1f" alt="macOS 12+">
<img src="https://img.shields.io/badge/MacBook_Pro-Touch_Bar-D97757?style=flat-square&labelColor=1c1c1f" alt="MacBook Pro with Touch Bar">
<img src="https://img.shields.io/badge/Swift-native-D97757?style=flat-square&logo=swift&logoColor=white&labelColor=1c1c1f" alt="Native Swift">
<img src="https://img.shields.io/badge/Apple_silicon_+_Intel-universal-D97757?style=flat-square&labelColor=1c1c1f" alt="Universal">
<img src="https://img.shields.io/badge/license-MIT-D97757?style=flat-square&labelColor=1c1c1f" alt="MIT license">
</p>

<br>

<img src="docs/images/launch.gif" alt="Claude Touchbar launch video" width="100%">

<sub>▶ <a href="https://github.com/user-attachments/assets/981e5fe5-0f3a-45c5-b614-f55d02ffa5ab">Watch with sound</a></sub>

<br><br>

<img src="docs/images/hero.gif" alt="Claude Touchbar in action: idle, working, status, permission prompt, model and effort pickers, plan usage" width="100%">

<sub>Real captures from a MacBook Pro Touch Bar &nbsp;·&nbsp; made by <a href="https://www.linkedin.com/in/frasirfan/"><b>Fras Irfan</b></a></sub>

</div>

<br>

## Features

<table>
<tr>
<td width="50%" valign="top">
<img src="docs/images/icons/critter.svg" width="48" alt=""><br>
<b>Lives in the Control Strip</b><br>
<sub>A pixel Claude appears next to brightness and volume while a session runs. The rest of your Touch Bar stays untouched.</sub>
</td>
<td width="50%" valign="top">
<img src="docs/images/icons/status.svg" width="48" alt=""><br>
<b>Status at a glance</b><br>
<sub>Still when idle, spinning while Claude works, blinking when it needs you. Tap for the live timer.</sub>
</td>
</tr>
<tr>
<td valign="top">
<img src="docs/images/icons/permission.svg" width="48" alt=""><br>
<b>One-tap permissions</b><br>
<sub>The bar opens the moment Claude asks: Allow Once, Always Allow or Reject, and it names the tool.</sub>
</td>
<td valign="top">
<img src="docs/images/icons/model.svg" width="48" alt=""><br>
<b>Model and effort</b><br>
<sub>Switch between Fable, Opus, Sonnet and Haiku, from auto to max effort, right from the bar.</sub>
</td>
</tr>
<tr>
<td valign="top">
<img src="docs/images/icons/usage.svg" width="48" alt=""><br>
<b>Plan usage</b><br>
<sub>A tiny ring tracks your 5-hour and weekly limits, with reset times. It turns red past 80%.</sub>
</td>
<td valign="top">
<img src="docs/images/icons/haptics.svg" width="48" alt=""><br>
<b>Haptic nudges</b><br>
<sub>Your trackpad taps twice when Claude needs you and once when it's done.</sub>
</td>
</tr>
<tr>
<td valign="top">
<img src="docs/images/icons/terminal.svg" width="48" alt=""><br>
<b>Works where you work</b><br>
<sub>Terminal, iTerm2, Warp, Ghostty, kitty, WezTerm, Alacritty, Hyper, Cursor and VS Code.</sub>
</td>
<td valign="top">
<img src="docs/images/icons/private.svg" width="48" alt=""><br>
<b>Completely local</b><br>
<sub>No network, no accounts, no analytics. It never reads your Claude login.</sub>
</td>
</tr>
</table>

## A closer look

**Tap the icon** for the full picture: what Claude is doing and for how long, the model and effort you're on, and your usage ring.

<img src="docs/images/status.png" alt="Status view: Thinking 2s, Opus 5.5, high effort, usage ring" width="100%">

**When Claude asks for permission**, the bar opens by itself with a double tap on your trackpad. One tap answers, and the bar closes again.

<img src="docs/images/permission.png" alt="Permission view: Needs permission · Bash, Allow Once, Always Allow, Reject" width="100%">

**Switch model or effort** while Claude is idle. The whole Touch Bar becomes a picker, with your current choice highlighted.

<img src="docs/images/model-picker.png" alt="Model picker: Fable 5.2, Opus 5.5, Sonnet 5.5, Haiku 5.5" width="100%">
<img src="docs/images/effort-picker.png" alt="Effort picker: auto, low, medium, high, xhigh, max" width="100%">

**Know where you stand on your plan.** The ring <img src="docs/images/usage-ring.png" alt="usage ring" height="28" align="center"> fills as you use Claude: outer ring for the 5-hour limit, inner ring for the week. Tap it for the numbers, any time, even while Claude is working.

<img src="docs/images/usage.png" alt="Usage view: 5-hour and weekly usage with reset times" width="100%">
<img src="docs/images/usage-high.png" alt="Usage view with the 5-hour bar in red past 80%" width="100%">

<sub>Plan usage is shown on Claude Pro, Max and Ultra plans. It matches <code>/usage</code> in Claude Code and updates each time Claude replies.</sub>

## Install

**You need** a MacBook Pro with a Touch Bar, macOS 12 or later, and [Claude Code](https://docs.anthropic.com/en/docs/claude-code).

<table>
<tr>
<td width="56" valign="top"><img src="docs/images/icons/step-1.svg" width="36" alt="1"></td>
<td><b>Download the installer</b><br>
<a href="https://github.com/FrasIrfan/claude-touchbar/releases/latest/download/Claude-Touchbar.pkg">Claude-Touchbar.pkg</a>, or pick a version from <a href="https://github.com/FrasIrfan/claude-touchbar/releases">Releases</a>.</td>
</tr>
<tr>
<td valign="top"><img src="docs/images/icons/step-2.svg" width="36" alt="2"></td>
<td><b>Open it</b><br>
The first time, macOS says it <i>could not verify</i> the package. Click <b>Done</b>, open <b>System Settings → Privacy & Security</b>, scroll down and click <b>Open Anyway</b>. You only do this once.</td>
</tr>
<tr>
<td valign="top"><img src="docs/images/icons/step-3.svg" width="36" alt="3"></td>
<td><b>Click through the installer</b><br>
It puts the app in Applications, connects it to Claude Code (a few hooks and a status line in <code>~/.claude/settings.json</code>, backed up first), starts it at login, and opens it.</td>
</tr>
<tr>
<td valign="top"><img src="docs/images/icons/step-4.svg" width="36" alt="4"></td>
<td><b>Allow typing</b><br>
When macOS asks, turn on <b>Claude Touchbar</b> in <b>System Settings → Privacy & Security → Accessibility</b>. This lets the buttons type <code>/model</code>, <code>/effort</code>, <code>1</code>, <code>2</code> or Esc for you.</td>
</tr>
</table>

That's it. Start `claude`, and look down.

> [!NOTE]
> The installer isn't signed with a paid Apple developer account yet, which is why step 2 is needed. [All the code is here](Sources/ClaudeTouchbar) if you'd like to check it, or build it yourself below.

<details>
<summary><b>Other ways to install</b></summary>
<br>

**Ask Claude Code to do it.** Paste this into Claude Code:

```text
Install Claude Touchbar on my Mac from https://github.com/FrasIrfan/claude-touchbar
Clone it, then follow its AGENTS.md step by step.
```

**Build it yourself.** Needs only Apple's Command Line Tools:

```bash
xcode-select --install            # once, if you don't have them
git clone https://github.com/FrasIrfan/claude-touchbar.git
cd claude-touchbar
make signing-cert                  # once: keeps the Accessibility permission across rebuilds
make pkg && open build/Claude-Touchbar.pkg
```

A package you build yourself skips the "could not verify" step, because macOS only checks downloaded files.

</details>

## Using it

| To… | Do this |
|---|---|
| See what Claude is doing | Glance at the Control Strip, or tap the icon. The bar opens by itself when a Claude session starts, and starts the app if it isn't running |
| Close the bar | Tap **✕** on the left |
| Approve a tool | Tap **Allow Once** or **Always Allow** when the bar pops up |
| Switch model or effort | While Claude is idle: tap the icon, tap the model or effort, pick one |
| Check your plan usage | Tap the icon, then the ring at the end |
| Go back to a session | Tap the status or the session name: its app comes forward, and in Terminal its own tab |
| Switch sessions | Tap the stack button next to **esc** (it shows how many are running) and pick one. Sessions that need you are red |
| Stop Grok mid-turn | Tap **stop** (it sends Ctrl+C) |
| See what the app is doing | Menu bar **✳** → **Show Activity Log** |

The bar stays up when you switch to Chrome or any other app, so you can keep an eye on a session from anywhere. Next to the status it shows the session's project, and while Claude works, what it's doing (`$ npm test`, `Edit · main.swift`, or the current task of its to-do list). A small number on the icon counts the other sessions that are working; it turns red when one needs you, and the Touch Bar taps once when a session in the background finishes.

VoiceOver reads the status, the session, the usage ring and the switcher. With **Reduce Motion** on (System Settings → Accessibility → Display), the icon stops spinning and a prompt blinks more slowly. Sessions are kept in `~/.claude-touchbar/sessions.json`, so a restart doesn't forget them.

> [!TIP]
> The buttons type into the app Claude runs in. In Cursor or VS Code, keep Claude's terminal panel focused so the keys land in the right place.

## Other agents

The icon follows the app in front:

- **T3 Code:** shows the agent of the thread you're in. It reads T3's database, so Thinking lasts for the whole turn. When T3 waits for your answer, the icon blinks. Plan usage comes from T3's cache.
- **Grok (`agent` in Terminal):** shows the cube with Thinking, Needs you, Done, Stopped or Failed and the turn time. These come from Grok's hooks (it runs the ones in `~/.claude/settings.json`, plus `~/.grok/hooks/claude-touchbar.json`) and from its log, `~/.grok/logs/unified.jsonl`. Tap the model or effort to switch: the list comes from Grok's model cache, and the bar types `/model` or `/effort` into the tab. The effort list has a **fast** switch when the model offers it. The ring shows your weekly Grok limit from `agent usage`, checked every 2 minutes while the tab is in front.
- A Terminal tab at a shell prompt shows nothing, even when Claude runs in another tab.

Each agent keeps its own color and its own usage numbers.
- **Cursor:** shows the cube.

To read Terminal's selected tab, macOS asks once to let Claude Touchbar control Terminal.

## Settings

**What the bar shows** is switched from the menu bar **✳** → **Show on the Touch Bar**: session name, what it's doing, cost and context, a permission mode button, a compact button (when the context is 70% full) and the session switcher. Cost, mode and compact are off at first to keep the bar short.

**The pickers** are optional. Create `~/.claude-touchbar/config.json` to change what the pickers offer, then quit the app from the **✳** menu and open it again:

```json
{
  "models": ["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"],
  "efforts": ["low", "medium", "high", "max"]
}
```

## How it works

```mermaid
%%{init: {'theme':'base','themeVariables':{'primaryColor':'#1c1c1f','primaryTextColor':'#f4f4f5','primaryBorderColor':'#D97757','lineColor':'#D97757','edgeLabelBackground':'#2c2c31','fontFamily':'-apple-system, Segoe UI, Helvetica, Arial, sans-serif'}}}%%
flowchart LR
    A["Claude Code<br>any terminal"] -- "hook events" --> B["relay script"]
    A -- "status line: plan usage" --> F["status line script"]
    B -- "local socket" --> C["Claude Touchbar"]
    F -- "local socket" --> C
    C --> D["Control Strip icon"]
    C --> E["status · permissions · pickers · usage"]
    E -- "keystrokes: /model, 1, 2, Esc" --> A
```

- **[Claude Code hooks](https://docs.anthropic.com/en/docs/claude-code/hooks)** run a tiny script on each event (session start, prompt, tool use, permission request, subagents, compaction, stop). It forwards the event to the app over a local socket. If the app isn't running, the script does nothing, so your sessions are never affected.
- **Claude Code's [status line](https://code.claude.com/docs/en/statusline)** gives the app your plan usage, the same numbers as `/usage`. If you already had a status line, it keeps showing exactly as before.
- **The session transcript** is read only to learn the current model and effort.
- **Buttons send keystrokes**, exactly like typing them yourself.
- **The Control Strip icon** and full-width bars use the same Touch Bar functions as [MTMR](https://github.com/Toxblh/MTMR) and [Pock](https://github.com/pock/pock). Apple doesn't document them, so a future macOS could change them; the app simply does nothing if they disappear.

## Privacy

- **Nothing leaves your Mac.** There is no network code at all.
- **It never reads your Claude login.** Usage comes from Claude Code's documented status line.
- **What it changes:** `~/.claude/settings.json` (adds hooks and a status line, keeps everything else, and saves a backup as `settings.json.before-claude-touchbar`), the folder `~/.claude-touchbar/`, and a login item in `~/Library/LaunchAgents/com.frasirfan.claudetouchbar.plist`.
- **It only types when you tap a button**, and only into the app your Claude session runs in.

## Troubleshooting

<details>
<summary><b>The icon never shows up</b></summary>
<br>

- Make sure a Claude Code session is running, and send it a message.
- Check the hooks are installed: `grep claude-touchbar-relay ~/.claude/settings.json`. If not, run `"/Applications/Claude Touchbar.app/Contents/MacOS/ClaudeTouchbar" --install-hooks`.
- Your Touch Bar must show the **Control Strip** (System Settings → Keyboard → Touch Bar Settings).
</details>

<details>
<summary><b>Buttons don't type anything, or the Mac beeps</b></summary>
<br>

- Accessibility permission is missing. `cat ~/.claude-touchbar/accessibility.txt` should say `trusted`.
- **Toggle is on but it still asks?** The toggle belongs to an older copy of the app. Run `tccutil reset Accessibility com.frasirfan.claudetouchbar`, quit Claude Touchbar from the **✳** menu, open it again and allow it when asked.
- Open **Show Activity Log** from the **✳** menu and tap again. A line starting with `STOP:` says exactly why it gave up.
</details>

<details>
<summary><b>There's no usage ring</b></summary>
<br>

- Plan usage is only reported on **Pro, Max and Ultra** plans, not with an API key.
- It appears after Claude's first reply in a session.
- Check the status line is set: `grep claude-touchbar-statusline ~/.claude/settings.json`.
</details>

<details>
<summary><b>The model didn't change</b></summary>
<br>

- Pickers only work while Claude is idle (the pixel Claude is still).
- Keep Claude's prompt empty; the command is typed there and Return is pressed.
- The model label updates after Claude's next reply.
</details>

## Uninstall

Menu bar **✳** → **Uninstall Claude Touchbar…**

It removes the hooks, puts back the status line you had before (if any), removes the login item and `~/.claude-touchbar`, then moves the app to the Trash. If macOS needs your password for that, it shows the app in Finder so you can drag it there. Your other Claude settings stay exactly as they were.

## Development

```bash
make signing-cert   # once: free self-signed certificate, so Accessibility survives rebuilds
make                # build build/Claude Touchbar.app (universal)
./install.sh        # install your build to /Applications and connect it
make pkg            # build the installer package
make icon           # redraw the app icon from scripts/make-icon.swift
```

No Xcode needed, just Apple's Command Line Tools. The code is plain Swift and AppKit in [`Sources/ClaudeTouchbar/`](Sources/ClaudeTouchbar):

| File | What it does |
|---|---|
| `AppDelegate.swift` | Receives hook events, tracks sessions, the **✳** menu |
| `TouchBarController.swift` | Control Strip icon, status view, permission buttons, pickers |
| `ClaudeGlyphView.swift` | The pixel Claude and the animated starburst |
| `PlanUsage.swift` | Plan usage from the status line, the ring and the meters |
| `HookInstaller.swift` | `--install-hooks` and `--uninstall-hooks` |
| `SessionInfo.swift` | Reads model and effort from the session transcript |
| `KeySender.swift` | Types into the terminal |
| `SystemModalTouchBar.swift` | The undocumented Touch Bar functions |
| `HookSocketServer.swift` | The local socket the scripts talk to |

### Publishing a release

Always sign releases with the **same** certificate (`make` tells you which one it used). macOS links your users' Accessibility permission to it, so a release signed with a different one makes everyone allow the app again. Keep a private backup of `~/Library/Application Support/Claude Touchbar Signing/`.

```bash
# bump CFBundleShortVersionString in packaging/Info.plist, then:
make pkg
gh release create v0.1.1 build/Claude-Touchbar.pkg --title "Claude Touchbar 0.1.1" --notes "What's new…"
```

Keep the file name `Claude-Touchbar.pkg`: the download buttons point to `releases/latest/download/Claude-Touchbar.pkg`, which always serves the newest release.

Pull requests are welcome. Using an AI agent? Point it at [AGENTS.md](AGENTS.md).

## Support

Hi, I'm **Fras Irfan**. I built Claude Touchbar because my Touch Bar deserved better than a row of buttons I never use, and Claude Code deserved a place to live on it.

If it makes your days with Claude a little nicer:

- **Star this repo**, so more Touch Bar owners find it
- **Connect with me on LinkedIn**, I'd love to hear how you use it
- **Open an issue** with bugs or ideas

<a href="https://www.linkedin.com/in/frasirfan/"><img src="https://img.shields.io/badge/Connect_with_Fras_Irfan-LinkedIn-0A66C2?style=for-the-badge&logo=linkedin&logoColor=white&labelColor=1c1c1f" alt="Connect with Fras Irfan on LinkedIn" height="36"></a>

## License

[MIT](LICENSE) © 2026 [Fras Irfan](https://www.linkedin.com/in/frasirfan/)

<sub>Not affiliated with or endorsed by Anthropic. Claude and Claude Code are trademarks of Anthropic.</sub>
