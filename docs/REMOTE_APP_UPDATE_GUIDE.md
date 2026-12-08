# មគ្គុទ្ទេសក៍អាប់ដេត Demo Bank App ពីចម្ងាយ (20 Android Devices)

ប្រព័ន្ធនេះប្រើ **២ ស្រទាប់រួមគ្នា** ដើម្បីកុំឱ្យអ្នកចាំបាច់យកទូរស័ព្ទទាំង ២០ មកដោតជាមួយកុំព្យូទ័ររាល់ពេល Update៖

---

## ស្រទាប់ទី ១៖ Shorebird Silent Patch (កែកូដ Dart / UI ស្វ័យប្រវត្តិ ១០០% ស្ងាត់ៗ)
ប្រើនៅពេលអ្នកកែ Screen, Widget, Logic ឬ Theme នៅក្នុង `lib/`៖

1. **ដំឡើង Shorebird លើ Windows (ធ្វើម្តងដំបូង):**
   ```powershell
   Set-ExecutionPolicy RemoteSigned -scope CurrentUser
   iwr -UseBasicParsing 'https://raw.githubusercontent.com/shorebirdtech/install/main/install.ps1' | iex
   shorebird login
   ```
2. **ភ្ជាប់ Shorebird ទៅ Project (ធ្វើម្តងដំបូង):**
   ```powershell
   cd D:\Project\demo_bank_app
   shorebird init
   ```
3. **Build APK ដំបូងសម្រាប់ដំឡើងលើទូរស័ព្ទទាំង ២០ គ្រឿង:**
   *(ចំណាំ៖ ដោយសារ Windows User Folder `C:\Users\ASUS ROG` មាន Space ដែលធ្វើឱ្យ Dart native-assets hook error, សូមប្រើ Shorebird និង `PUB_CACHE` នៅ `D:\Project` ហើយបញ្ជាក់ `--flutter-version=3.47.4` ដើម្បីឱ្យត្រូវនឹង AGP `9.1.0`)*
   ```powershell
   $env:ANDROID_HOME = "D:\Project\android-sdk"
   $env:GRADLE_USER_HOME = "D:\Project\gradle_home"
   $env:PUB_CACHE = "D:\Project\pub_cache"
   $env:PATH = "D:\Project\shorebird\bin;$env:PATH"
   cd D:\Project\demo_bank_app
   shorebird release android --artifact apk --flutter-version=3.47.4
   ```
   *(ឯកសារ `.apk` នឹងចេញនៅ `build\app\outputs\flutter-apk\app-release.apk` — អ្នកអាចបង្ហោះ APK នេះក្នុង Web Admin -> App Releases ដើម្បីចែកចាយទៅ ២០ គ្រឿងបាន។)*
4. **រាល់ពេល Update កូដ Dart លើកក្រោយៗ (ឥតបាច់ដំឡើង APK ថ្មីទេ!):**
   ```powershell
   $env:ANDROID_HOME = "D:\Project\android-sdk"
   $env:GRADLE_USER_HOME = "D:\Project\gradle_home"
   $env:PUB_CACHE = "D:\Project\pub_cache"
   $env:PATH = "D:\Project\shorebird\bin;$env:PATH"
   cd D:\Project\demo_bank_app
   shorebird patch --platforms=android --release-version=1.0.0+1 --track=stable
   ```
   > ទូរស័ព្ទទាំង ២០ នឹង **Download patch ដោយស្វ័យប្រវត្តិស្ងាត់ៗ** នៅពេលបើក App ហើយអនុវត្តកូដថ្មីនៅពេលបើកបន្ទាប់។

---

## ស្រទាប់ទី ២៖ Web Admin APK Release & Force Update
ប្រើនៅពេលអ្នកបន្ថែម Plugin ថ្មីក្នុង `pubspec.yaml`, កែ `android/`, ឬចង់បង្ខំឱ្យទូរស័ព្ទទាំង ២០ ដំឡើង APK ជំនាន់ថ្មី៖

1. ដំឡើងលេខជំនាន់ក្នុង `pubspec.yaml` (ឧ. `version: 1.0.1+2`)។
2. Build APK ថ្មី (`shorebird release android --artifact apk` ឬ `flutter build apk --release`)។
3. ចូល **Web Admin → App Releases (`/app-releases`)**:
   - Upload ឯកសារ `.apk` ទៅ Supabase Storage (`app-releases`)
   - បំពេញ `Version Name` + `Build Number` + `Min Supported Build`
   - បើក **Force Update** ប្រសិនបើចង់បង្ខំឱ្យទូរស័ព្ទទាំង ២០ ទាញយកភ្លាមមុនពេលប្រើប្រាស់បន្ត។

