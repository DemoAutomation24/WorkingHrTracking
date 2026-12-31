# Work Hours: offline punch in / punch out tracker

All data stays in SQLite on the phone. No server, no Firebase, no internet permission in the release APK.

**Status: not yet compiled.** The first build is the first real compile. If it stops with an error, send the error text back.

## Get the APK

### Option A: cloud build (nothing to install)
1. Create a **private** repository on github.com.
2. Unzip, then upload the *contents* of the `work_hours` folder to it. Make sure `.github/workflows/build-apk.yml` went up (it is in a hidden folder; if missing, use **Add file > Create new file**, type that path and paste the contents).
3. Open the **Actions** tab and wait for **Build APK**.
4. Open the finished run and download **work-hours-apk**. Unzip it to get `app-release.apk`.

Only the build uses the internet. The app never does.

### Option B: your own PC
Needs Flutter 3.50 or newer, Android Studio (Android SDK) and Python 3.

```bash
cd work_hours
bash setup.sh                  # Windows: use Git Bash
flutter test
flutter build apk --release
```
APK: `build/app/outputs/flutter-apk/app-release.apk`.
On Windows, if `python3` is not found, run the commands in `setup.sh` one by one with `python`.

### Install
Copy the APK to the phone, tap it, and allow "install unknown apps" when asked.

## Keep the signing key
`signing/` holds the key generated for your app. Android only installs an update over the old app if it is signed with the same key; otherwise you must uninstall, which **erases your data**. Keep a copy of the folder and never make the repository public.

## Code walkthrough, in order
| Step | File | What it does |
|---|---|---|
| 1 | `pubspec.yaml` | Packages |
| 2 | `lib/models/work_session.dart` | One Login to Logout record |
| 2 | `lib/data/database_helper.dart` | Schema and all SQL |
| 3 | `lib/state/app_state.dart` | State (provider), double-tap guard |
| 4 | `lib/main.dart` | Themes, 3-tab navigation, reload on resume |
| 4 | `lib/screens/home_screen.dart` | Timer and Login / Logout |
| 4 | `lib/screens/history_screen.dart`, `session_editor.dart` | View, add, edit, delete |
| 4 | `lib/screens/reports_screen.dart` | Daily, monthly, yearly and chart |
| 5 | `lib/services/`, `lib/screens/settings_sheet.dart` | CSV, backup, restore, theme |
| 6 | `test/app_test.dart` | Tests for the rules below |

## Users and totals (version 1.1)
- Pick who is punching from the drop-down on **Home**; add or rename users with the icon beside it. Each user has their own timer.
- **History** and **Reports** can show one user or **All users**, by day, month or year. Tap the date to jump to any period.
- Entries saved with version 1.0 belong to the user **Me**, which you can rename.
- Users are labels, not logins: there are no passwords, so anyone holding the phone can see and edit all entries.

## Payroll and projects (version 1.2)
- **Pay rate:** set it per employee (icon beside the name on Home). Each entry remembers the rate at the time, so a raise does not change old salary. Tick **Also apply to past entries** to price hours logged before rates existed.
- **Salary:** Reports > Salary. Balance = pay for hours + bonus - deductions - advances - payments.
- **Overtime:** gear icon > Overtime pay. Off by default. Changing it recalculates past periods too. Check the threshold and rate that apply to your business.
- **Projects:** Projects tab > New project > Add line. A line is labour (hours x rate) or material/other (fixed amount).
- A hand-typed project line never adds to anyone's salary. Salary comes only from Login/Logout.
- There is **no PIN or password**. Anyone holding the phone can see and change pay data.

## Project tracking and estimates (version 1.3)
- **Login** asks for the project and task. **Switch task** moves to another one without logging out.
- Logged hours count toward the project automatically, at the employee's rate, including overtime. Time logged before this version has no project; open it in **History** and pick one.
- **Estimated hours** are person-hours: 3 people for 2 hours is 6 hours.
- **Cost of extra hours** prices the hours worked after the estimate ran out, taken in order of login time.
- **Profit / loss** = price quoted - (labour + material). Going over the hour estimate is a loss only if cost exceeds the quoted price.
- Hand-typed labour lines still count. Do not type hours that were also logged.

## How edge cases behave
- **Double tap:** buttons disable while saving, taps within 2 seconds of a punch are ignored, and the database allows only one running session.
- **App killed or phone restarted:** the login time is already saved; elapsed time is `now - login`.
- **Midnight:** one session, counted on the day it started.
- **Forgot to log out:** a warning appears after 16 hours; tap it to fix.
- **Overlapping or future manual entries:** rejected with a message.
- **Running session:** not included in report totals until you log out.
- **Changing the phone clock** changes the elapsed time, because there is no server time.

## Backup and CSV
Both open Android's **Save** dialog; choose Downloads or Documents. To move phones: gear icon > **Export full backup**, copy the JSON file across, then **Import backup**. Uninstalling the app deletes its data, so export now and then.

## Check on your phone
1. Login, swipe the app away, wait a minute, reopen: the timer has kept counting.
2. Turn on flight mode and use every screen.
3. Export a backup and a CSV, then import the backup with **Merge** (it should skip everything).
