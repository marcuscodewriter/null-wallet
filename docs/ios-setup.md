# iOS Setup and Troubleshooting Guide

## Initial Setup

### Prerequisites
- macOS with Xcode installed
- Xcode Command Line Tools: `xcode-select --install`
- CocoaPods: `sudo gem install cocoapods`
- Flutter SDK properly configured

### First Time Setup

1. **Install dependencies:**
   ```bash
   cd /Users/m3beatz/null-wallet
   flutter pub get
   ```

2. **Launch iOS Simulator:**
   ```bash
   open -a Simulator
   # Or use Flutter command
   flutter emulators --launch apple_ios_simulator
   ```

3. **Run the app:**
   ```bash
   flutter run -d "iPhone 16 Pro Max"
   # Or let Flutter auto-detect
   flutter run
   ```

## Common Issues and Solutions

### Issue 1: CocoaPods RunnerTests Target Error
**Error:**
```
[!] Unable to find a target named `RunnerTests` in project `Runner.xcodeproj`
```

**Solution:**
The Podfile has been configured to only target `Runner` (not `RunnerTests`). If you see this error:

1. Clean the iOS build:
   ```bash
   cd ios
   rm -rf Pods Podfile.lock .symlinks
   cd ..
   ```

2. Clean Flutter build:
   ```bash
   flutter clean
   ```

3. Reinstall dependencies:
   ```bash
   flutter pub get
   ```

4. Run again:
   ```bash
   flutter run
   ```

### Issue 2: Xcode Version Mismatch
**Error:**
```
Xcode version must be at least X.X.X
```

**Solution:**
1. Update Xcode from the App Store
2. Set the correct Xcode path:
   ```bash
   sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
   ```
3. Accept Xcode license:
   ```bash
   sudo xcodebuild -license accept
   ```

### Issue 3: Simulator Not Found
**Error:**
```
No devices found
```

**Solution:**
1. List available simulators:
   ```bash
   xcrun simctl list devices
   ```

2. Boot a simulator:
   ```bash
   xcrun simctl boot "iPhone 16 Pro Max"
   ```

3. Or use Flutter:
   ```bash
   flutter emulators --launch apple_ios_simulator
   ```

### Issue 4: Pod Install Fails
**Error:**
```
Error running pod install
```

**Solution:**
1. Update CocoaPods:
   ```bash
   sudo gem install cocoapods
   pod repo update
   ```

2. Clean and reinstall:
   ```bash
   cd ios
   rm -rf Pods Podfile.lock
   pod install
   cd ..
   flutter run
   ```

### Issue 5: Build Failed in Xcode
**Error:**
```
Xcode build failed
```

**Solution:**
1. Open the project in Xcode:
   ```bash
   open ios/Runner.xcworkspace
   ```

2. Check the following:
   - Signing & Capabilities: Set to "Automatically manage signing"
   - Deployment Target: iOS 12.0 or higher
   - Build Settings: Check for any red errors

3. Clean build in Xcode:
   - Product → Clean Build Folder (Cmd+Shift+K)
   - Close Xcode
   - Run `flutter clean`
   - Try again with `flutter run`

### Issue 6: WebView Not Working
**Error:**
```
WebView crashes or doesn't load
```

**Solution:**
The Info.plist already includes:
```xml
<key>NSAppTransportSecurity</key>
<dict>
    <key>NSAllowsArbitraryLoads</key>
    <true/>
</dict>
<key>io.flutter.embedded_views_preview</key>
<true/>
```

If still not working:
1. Check iOS version (must be 12.0+)
2. Verify WebView is enabled in simulator settings

## Manual Build Steps

If automatic build fails, try manual steps:

1. **Generate iOS files:**
   ```bash
   flutter create --platforms=ios .
   ```

2. **Install pods manually:**
   ```bash
   cd ios
   pod install
   cd ..
   ```

3. **Build with verbose output:**
   ```bash
   flutter run -v
   ```

## Verifying Setup

### Check Flutter Doctor
```bash
flutter doctor -v
```

Should show:
- ✓ Flutter (Channel stable)
- ✓ Xcode - develop for iOS
- ✓ iOS Simulator

### Check Available Devices
```bash
flutter devices
```

Should list iOS simulators and any connected devices.

### Check Xcode Setup
```bash
xcode-select -p
```

Should output: `/Applications/Xcode.app/Contents/Developer`

## Running on Physical Device

1. **Connect iPhone via USB**

2. **Enable Developer Mode on iPhone:**
   - Settings → Privacy & Security → Developer Mode → ON
   - Restart iPhone

3. **Trust Computer:**
   - Unlock iPhone
   - Tap "Trust" when prompted

4. **Run on device:**
   ```bash
   flutter devices  # Note the device ID
   flutter run -d <device-id>
   ```

5. **If signing error:**
   - Open `ios/Runner.xcworkspace` in Xcode
   - Select Runner → Signing & Capabilities
   - Choose your Apple ID team
   - Close Xcode and run again

## Performance Tips

### Speed Up Build Times

1. **Use debug mode for development:**
   ```bash
   flutter run --debug  # Default
   ```

2. **Use profile mode for testing performance:**
   ```bash
   flutter run --profile
   ```

3. **Use release mode for final testing:**
   ```bash
   flutter run --release
   ```

### Hot Reload
While app is running:
- Press `r` for hot reload (fast, preserves state)
- Press `R` for hot restart (slower, resets state)
- Press `q` to quit

## Project Structure (iOS)

```
ios/
├── Flutter/
│   ├── Debug.xcconfig
│   ├── Release.xcconfig
│   └── AppFrameworkInfo.plist
├── Runner/
│   ├── Info.plist          # App configuration
│   ├── AppDelegate.swift   # App entry point
│   └── Base.lproj/         # Storyboards
├── Runner.xcodeproj/       # Xcode project
├── Runner.xcworkspace/     # Xcode workspace (use this!)
└── Podfile                 # CocoaPods dependencies
```

## Important Files

### Info.plist
Contains app configuration:
- Bundle identifier
- Display name
- Permissions (network, etc.)
- iOS version requirements

### Podfile
Manages iOS dependencies:
- Platform version (iOS 12.0)
- Flutter plugins
- CocoaPods configuration

### AppDelegate.swift
App initialization:
- Flutter engine setup
- Plugin registration
- App lifecycle events

## Debugging

### View Logs
```bash
# While app is running
flutter logs
```

### Attach Debugger
```bash
flutter attach
```

### View Device Logs
```bash
# For simulator
xcrun simctl spawn booted log stream --predicate 'processImagePath endswith "Runner"'
```

### Check Build Output
```bash
flutter run -v  # Verbose output
```

## Clean Build (Nuclear Option)

If nothing else works:

```bash
# Clean everything
flutter clean
cd ios
rm -rf Pods Podfile.lock .symlinks
rm -rf ~/Library/Developer/Xcode/DerivedData/*
cd ..

# Reinstall
flutter pub get
flutter run
```

## Current Configuration

The app is configured with:
- **Minimum iOS Version:** 12.0
- **Bundle ID:** com.example.nullWallet
- **Display Name:** Null Wallet
- **Orientation:** Portrait, Landscape Left, Landscape Right
- **Permissions:** Network access (for WebView)
- **Features:** WebView support, embedded views

## Success Indicators

When everything is working, you should see:

```
Launching lib/main.dart on iPhone 16 Pro Max in debug mode...
Running pod install...                                             XXXms
Running Xcode build...
Xcode build done.                                                  XX.Xs
✓ Built build/ios/iphonesimulator/Runner.app
Installing and launching...
Syncing files to device iPhone 16 Pro Max...
Flutter run key commands.
r Hot reload.
R Hot restart.
h List all available interactive commands.
d Detach (terminate "flutter run" but leave application running).
c Clear the screen
q Quit (terminate the application on the device).
```

## Additional Resources

- [Flutter iOS Setup](https://docs.flutter.dev/get-started/install/macos#ios-setup)
- [Xcode Documentation](https://developer.apple.com/xcode/)
- [CocoaPods Guide](https://guides.cocoapods.org/)
- [Flutter Debugging](https://docs.flutter.dev/testing/debugging)

## Support

If you continue to have issues:
1. Run `flutter doctor -v` and check for issues
2. Check Flutter GitHub issues
3. Verify Xcode and iOS SDK are up to date
4. Try creating a new Flutter project to test if it's a system issue

