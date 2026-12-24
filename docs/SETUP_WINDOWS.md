# Windows setup for FairNex

Do this once per PC. Claude Code runs the command-line steps. You do the steps marked **OWNER**,
because they need a window, a click, or your agreement.

Before you start, you need Git for Windows, VS Code with the Claude Code extension, and a clone of
this repo.

## How to start
Open the FairNex folder in VS Code, open the Claude Code panel in normal mode (not Plan mode),
and send:

> Read docs/SETUP_WINDOWS.md and follow it from Step 1. Stop at every OWNER step and tell me
> exactly what to do.

## Rules for Claude Code during this setup
- Before each command that installs or changes something, say in one line what it does and wait
  for the owner's approval.
- Run everything as the normal user. Never run anything as administrator, and never change
  system-wide settings.
- Never accept a license or agreement for the owner. At an OWNER step, stop and explain it.
- Run PowerShell scripts from Git Bash like this:
  `powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/windows/install-tools.ps1`
- Until jq is installed and VS Code is restarted, the file-protection hook blocks your file
  edits. This setup only runs commands, so that is expected. Never work around the hook.
- If a command fails, show the error and stop. Do not try a different installer without asking.
- After each step, report ✓ or ✗ with the one output line that proves it.

## Step 1: See what is missing (Claude Code)
Run `bash scripts/bootstrap.sh` and `docker info` (only to see whether Docker runs). Report which
tools are missing.

## Step 2: Install the command-line tools (Claude Code)
Run:
```bash
powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/windows/install-tools.ps1
```
It skips anything already installed. In order, it:
1. turns on Git long paths (`git config --global core.longpaths true`),
2. installs Scoop for the owner's user account,
3. installs jq and Node.js through Scoop,
4. installs the Supabase CLI through Scoop,
5. downloads Flutter (which includes Dart) into `C:\dev\flutter`, in the exact version that the root
   `pubspec.yaml` asks for,
6. adds Scoop and Flutter to the owner's user PATH.

The Flutter download takes several minutes, so run the command with a long timeout (up to 10
minutes) or in the background and wait for it. It is safe to run again if it stops halfway.
Report the "Check" section it prints at the end.

## Step 3: Android Studio and Docker (OWNER)
1. Download Android Studio from developer.android.com/studio and install it with the default
   options.
2. Open it once and finish the setup wizard (choose Standard). It downloads the Android SDK.
3. In Android Studio: More Actions → SDK Manager → SDK Tools tab → tick
   **Android SDK Command-line Tools (latest)** → Apply. Flutter needs it to accept licenses.
4. In the same tab tick **Show Package Details**, then **NDK (Side by side)** → **28.2.13676358** →
   Apply. Flutter can fail when it installs the NDK by itself on Windows.
5. Download Docker Desktop from docs.docker.com/desktop/setup/install/windows-install, install it
   with the WSL 2 option and accept its agreement.
6. Start Docker Desktop and leave it running.

## Step 4: Restart (OWNER)
New PATH entries only reach programs started after the install. Fully quit VS Code (File → Exit),
close every terminal, then reopen the FairNex folder. Start a new Claude Code conversation and send:

> Continue docs/SETUP_WINDOWS.md from Step 5.

## Step 5: Verify (Claude Code)
Run these and report a table of results:
- `bash scripts/bootstrap.sh` should say **All tools found**.
- `flutter doctor`: Flutter ✓ and Chrome ✓ are required. Android toolchain may only complain
  about licenses until Step 6. A ✗ for "Visual Studio" is fine: FairNex has no Windows desktop app.
- `jq --version`, `node --version`, `supabase --version`, `docker info`
- Hook test: `echo '{"tool_input":{"file_path":"test.dart"}}' | jq -r '.tool_input.file_path'`
  must print `test.dart`.

## Step 6: Android licenses (OWNER)
In Git Bash run `flutter doctor --android-licenses`, read each license and accept it with `y`.
Then run `flutter doctor` again; the Android toolchain should show ✓.

## Step 7: Finish (Claude Code)
Report the installed versions in the chat. Then say that setup is done, and that `docs/WORKFLOW.md`
continues with step 4 of its one-time setup. The commands that start the apps are in the root
[README](../README.md#quick-start).

## Troubleshooting
| Problem | Fix |
| --- | --- |
| `scoop` is not recognized right after installing | Close and reopen the terminal, or restart VS Code |
| Set-ExecutionPolicy says the policy is overridden | The PC is managed by an organisation; ask its admin |
| `flutter doctor`: cmdline-tools component is missing | Do Step 3.3 |
| Flutter says it cannot find git | Restart VS Code so it sees the PATH |
| `supabase start`: cannot connect to the Docker daemon | Start Docker Desktop |
| A hook says "can't read hook input (is jq installed?)" | jq is not on PATH yet: do Step 4 |
| `flutter pub get` says the project requires another Flutter version | Use the version in the root `pubspec.yaml`: `git -C /c/dev/flutter fetch --tags`, `git -C /c/dev/flutter checkout <version>`, then `flutter doctor` |
| `flutter build apk` fails on the NDK, for example "did not have a source.properties file" | Delete that version's folder in the SDK's `ndk` folder, then do Step 3.4 |
| Android Studio does not install the NDK, or `sdkmanager` says "Package ndk not found" | In Git Bash, from the SDK folder: `cmdline-tools/latest/bin/android.exe --sdk=. sdk install ndk/28.2.13676358` |
| Drive C: is almost full | Move the folders to another internal drive and set these user variables: `ANDROID_HOME`, `ANDROID_AVD_HOME`, `GRADLE_USER_HOME`, `PUB_CACHE`. Run `flutter config --android-sdk <folder>`, correct Flutter's entry in PATH, restart VS Code. Docker: Settings, Resources, Disk image location |
| `flutter build apk`: "this and base files have different roots" | The repo and the pub cache are on different drives. Check that `apps/user_app/android/gradle.properties` has `kotlin.incremental=false`, run `flutter clean`, build again |
| The app does not start in Chrome because port 3000 or 3001 is in use | Stop the other `flutter run`. Do not change the port, see the root README |
| No mail arrives with the sign-in code, or a change in `supabase/config.jsonc` does nothing | See [supabase/README.md](../supabase/README.md) |
| `supabase start`: a port is "forbidden by its access permissions" | Windows reserved it. In an administrator terminal: `net stop winnat`, then `net start winnat` |
| `check.sh` warns that Node.js is not installed | `scoop install nodejs-lts`, then restart VS Code |
| Generated files vanish after copying the project folder | Never copy a folder that contains `.dart_tool`: running Flutter in the copy deletes files in the original. Use `git clone` or `git worktree` |
| The script says `C:\dev\flutter` exists but has no Flutter in it | A download was interrupted: delete that folder, then run Step 2 again |
