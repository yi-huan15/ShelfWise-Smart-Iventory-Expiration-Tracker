# ShelfWise - Smart Inventory & Expiry Tracker for Small Shops
CSS3344 Mobile Application Development - Group Assignment (Domain T6)

* `flutter_app/` - Android app (Flutter, MVVM with Provider, SQLite offline cache)
* `web_admin/index.html` - Admin Panel for Super Admins and Store Managers (plain HTML/JS, no build step)
* `supabase/schema.sql` - database, security rules, image storage
* Backend = **Supabase** (open-source Firebase alternative): provides Auth (JWT tokens), a REST API generated from the database, and file storage. No server code to write - this is how the team meets the "Limited Technical Expertise" constraint.

## Roles (who can do what)
| Role (name used in the app) | Who | Mobile app | Admin Panel |
|---|---|---|---|
| **Super Admin** | Project owner / head office. Only the Super Admin appoints Store Managers. | All stores, switch between them | Everything: create/edit/delete stores, see *admin in charge* + all accounts, appoint/demote managers, edit any account's details, **edit locations**, arrange stock of any store |
| **Store Manager** (the "normal admin") | Appointed by the Super Admin, can manage one or more outlets | Switch between the outlets they belong to | **Stock** and **staff accounts of their own store(s) only**: sees shop + accounts, edits staff details, adds/removes staff. Cannot edit locations, stores or other managers |
| **Staff** | Shop worker | Own store(s): dashboard, inventory, nearby, contact admins | No access |

How a person gets into a store: they register in the app, then either (a) enter the **store code** shown in the Admin Panel, or (b) a Super Admin / Store Manager adds their email in the Admin Panel.

## Step 1 - Backend (about 15 minutes)
1. Create a free project at https://supabase.com. Wait until it is ready.
2. **SQL Editor -> New query**, paste all of `supabase/schema.sql`, click **Run**.
3. **Authentication -> Providers -> Email**: turn **off** "Confirm email" (so registration logs in directly; fine for a course project).
4. **Project Settings -> API**: copy the **Project URL** and the **anon public** key.
5. Paste them into **two places**: `flutter_app/lib/config.dart` and the top of `web_admin/index.html`.
   (The anon key is designed to be public; data is protected by Row Level Security. Never use the `service_role` key.)

## Step 2 - Run the Flutter app
Requirements: Flutter SDK (3.22+), Android Studio with an emulator or a real phone with USB debugging.

```bash
cd flutter_app
flutter create . --platforms=android --org com.example --project-name shelfwise   # generates the android/ folder
flutter pub get
```
`flutter create .` keeps the existing `lib/` and `pubspec.yaml` and only adds the missing platform files.

### Android configuration (needed once)
**a) `android/app/src/main/AndroidManifest.xml`** - add inside `<manifest>` (above `<application>`):
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
```
and inside `<application>` (needed so scheduled alerts survive a reboot):
```xml
<receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"/>
<receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
  <intent-filter>
    <action android:name="android.intent.action.BOOT_COMPLETED"/>
    <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
  </intent-filter>
</receiver>
```
**b) `android/app/build.gradle(.kts)`** - required by flutter_local_notifications:
* inside `android { compileOptions { ... } }` add `isCoreLibraryDesugaringEnabled = true` (Kotlin DSL) / `coreLibraryDesugaringEnabled true` (Groovy)
* inside `android { defaultConfig { ... } }` set `minSdk = 23` (Kotlin) / `minSdkVersion 23` (Groovy)
* in `dependencies { }` add `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")` (Groovy: `coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'`)

**c)** The map uses OpenStreetMap tiles, so the `applicationId` should match `userAgentPackageName` in `facility_page.dart` (`com.example.shelfwise` if you used the command above).

```bash
flutter analyze        # should report no errors
flutter run            # emulator or phone
```
Emulator tip: set a location in the emulator's "Extended controls -> Location" to test the nearest-facility feature.

## Step 3 - Create the Super Admin and open the Admin Panel
1. Register a normal account in the app (this will be the Super Admin). The app will say it has no store yet - that is expected.
2. Supabase **SQL Editor**: `update public.profiles set role = 'super_admin' where email = 'your@email.com';`
3. Open `web_admin/index.html` in a browser (double-click) and log in with that account.
4. **Stores & Accounts -> + New store** (one per outlet). Each store shows a 6-character **store code**.
5. Staff register in the app and enter the store code (or you add their email under the store). To appoint a Store Manager: add the account, then press **Appoint manager** (Super Admin only).
6. Log out of the Super Admin app session and test with a Store Manager and a Staff account to confirm each role sees the right things.
To publish the panel online for free, use GitHub Pages / Netlify Drop (drag the `web_admin` folder).

## Step 4 - Build the APK for submission
```bash
flutter build apk --release
# output: build/app/outputs/flutter-apk/app-release.apk
```
(For Play Store bonus marks you need a signing key and an app bundle: `flutter build appbundle`.)

## Demo script (for the 3 weekly check-ins / final demo)
1. Admin Panel: Super Admin creates two outlets, appoints a Store Manager, shows *admin in charge* + accounts under each shop.
2. Mobile: staff registers -> enters store code -> dashboard. Open the sidebar: role badge, store switcher, **Contact admins** (Store Manager + Super Admin).
3. Add products with camera photo and different expiry dates (one yesterday, one in 2 days). Dashboard updates instantly; expiry notification fires.
4. Flight mode -> add/edit a product (cloud-off icon) -> turn flight mode off -> it syncs automatically (toast).
5. Nearby tab -> nearest food bank / recycling point sorted by distance.
6. Log in as the Store Manager in the app: switch between outlets from the app-bar title.
7. Admin Panel as Store Manager: only *Stock* and *My Stores & Accounts* tabs; no Locations tab. As Super Admin: edit a location and edit a user's details; Store Manager cannot.
8. Edit your own details in the app (Account -> pencil) and see them updated in the Admin Panel.

## 6 essential features -> where in the code
| Requirement | Implementation |
|---|---|
| a) Secure authentication | `services/auth_service.dart` (JWT login/register/refresh, tokens in Android Keystore), `services/api_client.dart` (auto-refresh on 401), role-based access via Row Level Security in `supabase/schema.sql` |
| b) MVVM dashboard | `viewmodels/inventory_viewmodel.dart` + `views/dashboard_page.dart` (Provider, reactive) |
| c) Location-aware | `viewmodels/facility_viewmodel.dart` (GPS + distance sort) + `views/facility_page.dart` (OpenStreetMap map) |
| d) Data submission | `views/product_form_page.dart` (camera/gallery, validation) -> `product_repository.dart` (upload to Storage) |
| e) Offline caching | `services/local_db.dart` (SQLite) + sync queue in `product_repository.dart` |
| f) Notifications | `services/notification_service.dart` (scheduled local alerts) + SnackBar toasts (`utils/net.dart`) |

## Troubleshooting
* *"Invalid API key"* -> check URL/key in `config.dart`. * *Login works but lists are empty* -> schema not run, or the account has no store yet (enter a store code / ask an admin to add the email).
* *Admin Panel says "not an administrator"* -> the account is neither a Super Admin (SQL step) nor a Store Manager of a store.
* *Uninstall any earlier build of the app before installing this version* (local database layout changed).
* *Notifications do nothing* -> allow notifications for the app; Android 12+ may delay inexact alarms by a few minutes.
* *Gradle desugaring error* -> redo step 2b.
