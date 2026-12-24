# OneUI StatusBar More Icons

A lightweight, zero-dependency LSPosed / Xposed module for **Samsung One UI 9 (Android 17)** that removes the hardcoded **3-icon limit** in the status bar so notification icons fill all available space up to the camera cutout before showing the overflow dot (`•`).

> **Türkçe özet:** Samsung One UI 9'da durum çubuğunda en fazla 3 bildirim simgesi gösterilip sonrakilerin nokta (`•`) olarak gizlenmesi kısıtlamasını kaldırır. Durum çubuğuna fiziksel olarak sığabildiği kadar bildirim simgesi yan yana görünür; nokta yalnızca gerçekten yer kalmadığında çıkar.

---

## Features / Özellikler

- **Dynamic fit up to the cutout:** Removes the artificial 3-icon cap and lets SystemUI's native layout measurement (`isOverflowing`) automatically display as many icons as physically fit in portrait and landscape.
- **Preserves native settings:** Samsung's built-in **"Dot only"** (`simple_status_bar = 0`) and **"None"** (`simple_status_bar = 2`) modes continue to work normally.
- **Status bar only:** Leaves **AOD**, **Lock Screen**, and the **Notification Shelf** completely untouched.
- **Clean & reversible:** No system APK patching or system partition edits — toggle on/off anytime in LSPosed / Vector Manager.
- **Tiny footprint:** ~13 KB APK, compiled directly with Android SDK build-tools and JDK (no Gradle required).

---

## How It Works

In One UI 9's `SystemUI.apk`, the 3-icon limit is enforced in two places:

1. **`NotificationIconContainerStatusBarViewModel.<init>`** initializes `this.maxIcons` from `R.integer.max_notif_static_icons` (default `3`), which limits how wide `NotificationIconContainer.onMeasure()` grows.
2. **`NotificationIconContainer.calculateIconXTranslations()`** overrides the limit with a hardcoded `3` when `!mOnKeyguardStatusBar` and `SettingsHelper.getStatusBarNotificationStyle() != 0`, passing it to `shouldForceOverflow(int index, float iconAppearAmount, int maxIcons)`.

This module hooks both points in `com.android.systemui`:
- Raises `NotificationIconContainerStatusBarViewModel.maxIcons` to `25` so `NotificationIconContainer` can expand to fill the entire available width of `samsung_notification_indicator_container`.
- Hooks `NotificationIconContainer.shouldForceOverflow(int, float, int)` for containers whose `mLogTag` starts with `"statusbar"` (when `!mOnKeyguardStatusBar` and `maxIcons > 0`) to return `false`, delegating overflow strictly to `NotificationIconContainer.isOverflowing(...)` based on physical pixel width.

---

## Requirements / Gereksinimler

- Rooted Samsung device running **One UI 9** (tested on Galaxy S23 Ultra, Android 17 / One UI 9.0)
- **LSPosed** or **Vector Framework** (Zygisk)

---

## Installation / Kurulum

1. Download `OneUIStatusBarMoreIcons.apk` from the [**Releases**](https://github.com/mmorcali3/OneUI-StatusBar-More-Icons/releases/latest) page (or build it from source) and install it on your device:
   ```bash
   adb install -r OneUIStatusBarMoreIcons.apk
   ```
2. Open **LSPosed / Vector Manager** → **Modules** → enable **OneUI StatusBar More Icons**.
3. Ensure **System UI** (`com.android.systemui`) is checked in the module scope.
4. Restart System UI (or reboot your phone):
   ```bash
   adb shell su -c "killall com.android.systemui"
   ```

*(Alternatively, with Vector CLI:)*
```bash
adb shell su -c "/data/adb/lspd/cli modules enable com.oneui.statusbaricons && /data/adb/lspd/cli scope set com.oneui.statusbaricons com.android.systemui/0 && killall com.android.systemui"
```

---

## Building from Source / Kaynaktan Derleme

Requires **JDK 11+** and **Android SDK** (`build-tools` + `platforms/android-34+`). No Gradle or external dependencies are needed (minimal compile-only Xposed API stubs are included in `stubs/`).

```powershell
.\build.ps1
```

The script compiles `HookEntry.java`, packages `classes.dex` and resources with `d8` & `aapt2`, aligns with `zipalign`, and signs `OneUIStatusBarMoreIcons.apk` using a locally generated keystore (`module.jks`, git-ignored).

---

## Project Structure

```text
├── AndroidManifest.xml          # Xposed module metadata & scope declaration
├── assets/xposed_init           # Xposed entry class pointer
├── res/values/arrays.xml        # Default scope (com.android.systemui)
├── src/com/oneui/statusbaricons/
│   └── HookEntry.java           # SystemUI hooks
├── stubs/                       # Minimal compile-only Xposed API stubs
└── build.ps1                    # Standalone Windows build script
```

---

## License

MIT License — see [LICENSE](LICENSE).
