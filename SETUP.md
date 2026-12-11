# Kreedum CRM app – stage 1 setup

Copy everything from this zip into your `kreedum_crm_app` folder (overwrite when asked):
- `lib/` (replaces the counter demo app)
- `android/settings.gradle.kts`, `android/app/build.gradle.kts` (Firebase plugin, minSdk 26)
- `android/app/src/debug/AndroidManifest.xml` (lets debug builds reach your laptop over http)

Make sure `android/app/google-services.json` (from Firebase) is in place.

## 1. Add the packages
```powershell
flutter pub add dio flutter_secure_storage provider firebase_core firebase_messaging android_id intl
```

## 2. Let your phone reach the backend on your laptop
1. Find your laptop's Wi-Fi IP: `ipconfig` → "IPv4 Address" under Wi-Fi (e.g. 192.168.1.5)
2. Allow port 5001 through Windows Firewall (PowerShell **as Administrator**):
   `New-NetFirewallRule -DisplayName "Kreedum CRM dev" -Direction Inbound -Protocol TCP -LocalPort 5001 -Action Allow -Profile Private`
   and make sure your Wi-Fi is set to **Private network** (Settings → Network → Wi-Fi → your network).
3. Phone and laptop must be on the **same Wi-Fi**. Test on the phone's browser: http://192.168.1.5:5001/api/health

## 3. Run
Backend running (`npm run dev`), phone plugged in with USB debugging on:
```powershell
flutter run --dart-define=API_URL=http://192.168.1.5:5001/api
```

## 4. What to test
- Log in as admin → Dashboard with real numbers
- Settings tab → "Send me a test notification" → banner in the app
- Press home, send the test again from another phone/Postman → it should appear in the notification bar
- Create an employee (via API for now), log in on the phone → employee tabs
- Bell icon shows unread count; tap → list
