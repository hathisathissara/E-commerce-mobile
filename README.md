# Lumos Store — Flutter Mobile App

The customer mobile client for **Lumos Store**, built with Flutter for Android. It reuses the store's hosted REST API for catalog, cart, checkout, accounts, order tracking, and Android app updates.

<p>
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter&logoColor=white" />
  <img alt="Dart 3.14" src="https://img.shields.io/badge/Dart-%5E3.14-0175C2?style=flat-square&logo=dart&logoColor=white" />
  <img alt="Android" src="https://img.shields.io/badge/Platform-Android-3DDC84?style=flat-square&logo=android&logoColor=white" />
  <img alt="Version 1.0.4+5" src="https://img.shields.io/badge/Version-1.0.4%2B5-000000?style=flat-square" />
</p>

---

## Table of Contents

- [Project Overview](#project-overview)
- [Features](#features)
  - [Shopping Experience](#shopping-experience)
  - [Authentication](#authentication)
  - [User Profile](#user-profile)
  - [App Update System](#app-update-system)
- [Technology Stack](#technology-stack)
- [Project Structure](#project-structure)
- [Installation and Setup](#installation-and-setup)
- [API Configuration](#api-configuration)
- [Build and Release](#build-and-release)
- [Permissions](#permissions)
- [Testing](#testing)
- [Known Limitations](#known-limitations)

---

## Project Overview

The app is a thin, fast Flutter client over the Lumos Store web API. Authentication, catalog data, cart persistence, checkout, and order state all live on the server; the app stores only session data, a guest cart, checkout drafts, and update preferences locally.

The Android release pipeline is fully wired:

- Release builds are signed with a keystore supplied through environment variables or `android/key.properties`.
- Published releases are registered in the web admin panel and delivered through the site's app-update endpoints.
- Installed apps check for updates on launch and on resume and can require a mandatory update for unsupported builds.

The iOS Runner project is present but has not been configured or verified for release. See [Build and Release](#build-and-release) for details.

```mermaid
flowchart LR
  App[Flutter app] -->|HTTPS + Bearer token| API[Lumos Store API]
  API --> DB[(MongoDB Atlas)]
  API --> Media[Cloudinary]
  App -->|Update check| API
  API -->|APK proxy| GitHub[GitHub Releases]
```

---

## Features

### Shopping Experience

| Area | What is implemented |
|---|---|
| Home Screen | Auto-advancing banner carousel with tap navigation, category shortcuts, flash offers, best sellers, and a 2-column new-arrivals grid loaded from `/mobile/home`. Pull-to-refresh and an error retry state. |
| Categories & Banners | Horizontal category carousel and hero banners with deep-link style route parsing into shop/product/track/cart views. |
| Brands | `/mobile/home` returns featured brands and `ProductDetailScreen` displays the product's brand name when populated; `ShopScreen` does not yet include a dedicated brand filter or brands directory. |
| Search and Filtering | Debounced (300ms) server search (`SearchScreen`) for products and categories, plus `ShopScreen` with inline search and category filter chips. |
| Product Browsing & Details | Swipeable image gallery with pinch-to-zoom, size/color variants, variant-aware price and stock, quantity selector, wishlist toggle, description/specifications/shipping tabs, related products, Add to Cart, and Buy Now. |
| Flash Offers, Best Sellers & New Arrivals | Dedicated sections on `HomeScreen` driven by `/mobile/home`. |
| Shopping Cart | Works for guests with local persistence (`SharedPreferences`) and syncs to the server after sign-in; quantity controls, free-delivery progress, delivery fee, and a checkout summary. |
| Guest & Authenticated Checkout | Three-step checkout (`1. Contact`, `2. Delivery`, `3. Payment & Review`), autofills saved profile data, supports promo codes (`/coupons/validate`), Cash on Delivery, and Bank Transfer with a slip picker (see [Known Limitations](#known-limitations)). Draft progress is saved locally and restored if checkout is interrupted. |
| Order Placement & Success | Submits to `/checkout`, clears cart and checkout draft, and displays `OrderSuccessScreen` with the generated order ID. |
| Order History & Order Details | Order history (`MyOrdersScreen`) with search, status filter pills, pagination, 5-step progress bar, and detail view (`OrderDetailScreen`) with itemized breakdown and cancellation actions. |
| Order Tracking | Track by order number (`TrackOrderScreen`). Signed-in customers are identified by session; guests enter the phone number used at checkout. |
| WhatsApp Order Cancellation Requests | In-app cancellation for `Pending`, `Confirmed`, or `Processing` orders (paid bank transfers submit an approval request), plus a WhatsApp cancellation assistant in `SupportScreen` that verifies the order and opens a pre-filled WhatsApp message. |
| Wishlist | Server-backed wishlist (`WishlistScreen`) for signed-in customers, reachable from the account area. |

### Authentication

- Email and password sign-in (`LoginScreen`) and sign-up (`SignupScreen`).
- Native Google Sign-In (`google_sign_in` v7): obtains a Google ID token and exchanges it with `/mobile/auth/social`.
- Session restoration on launch from locally stored token and profile data (`StartupGate` + `GET /auth/me`).
- Guest User Support: browse catalog, manage a local guest cart, complete guest checkout, track guest orders by order number + phone, and verify guest orders for WhatsApp cancellation without signing in.
- Password recovery inside the app:
  1. `ForgotPasswordScreen`: enter email to request a 6-digit OTP (`POST /auth/forgot-password`).
  2. `OtpVerificationScreen`: enter the 6-digit code with a 60-second resend cooldown (`POST /auth/verify-reset-otp`).
  3. `ResetPasswordScreen`: set a new password (8+ chars, upper/lowercase, number) using the returned reset token (`POST /auth/reset-password`).
- Automatic profile refresh when the app returns to the foreground.
- Sign-out clears the local session and resets cart and wishlist sync.

### User Profile

- **Profile Management (`AccountScreen` & `ProfileScreen`):** Account dashboard with profile header, saved-shipping indicator, quick links to orders, wishlist, and tracking, and editable name, phone, delivery address, city, and postal code (`PUT /auth/profile`).
- **Saved Delivery Information:** Saved profile fields autofill the checkout contact and delivery steps.
- **Order History:** Direct access to `MyOrdersScreen` and `TrackOrderScreen` from the account tab and bottom navigation.
- **WhatsApp Support (`SupportScreen`):** Direct WhatsApp support chat, contact email, order lookup, and WhatsApp order cancellation assistant backed by `/settings`.

### App Update System

- Startup gate checks `/mobile/app-update?platform=android` on launch and when the app resumes.
- Checks are throttled to once every six hours unless the user retries.
- Update dialog shows latest and installed versions, the server update message, and release notes.
- Optional updates can be postponed; the dismissed build number is remembered. Mandatory updates cannot be dismissed.
- APK download runs to the app cache with progress reporting and a five-minute download timeout.
- Integrity checks before installation:
  - SHA-256 must match the published checksum.
  - The native Android channel verifies the APK signature and package compatibility.
- Installation requests the "install unknown apps" permission when required and opens the system installer through a FileProvider.
- Android-only by design: the update check returns immediately on other platforms.

---

## Technology Stack

### Application

| Package | Version | Purpose |
|---|---|---|
| Flutter | SDK with Dart `^3.14.0` | Cross-platform UI framework |
| `material_ui` | `^1.12.0` | Material Design widget library used by the app |
| `provider` | `^6.1.5+1` | Auth, cart, and wishlist state management |
| `http` | `^1.6.0` | REST API calls and APK downloads |
| `shared_preferences` | `^2.5.6` | Session, guest cart, checkout draft, and update preferences |
| `cached_network_image` | `^4.0.7` | Image loading and caching |
| `image_picker` | `^1.2.4` | Bank-slip image selection |
| `url_launcher` | `^6.3.1` | WhatsApp and email links |
| `google_sign_in` | `^7.2.0` | Native Google authentication |
| `package_info_plus` | `^10.2.2` | Installed app version and build number |
| `crypto` | `^3.0.8` | SHA-256 verification of downloaded APKs |
| `path_provider` | `^2.1.6` | Temporary directory for APK downloads |

### Tooling and platform

| Tool | Version/configuration |
|---|---|
| Flutter test | `flutter_test` |
| Lints | `flutter_lints ^6.0.0` |
| Android language | Kotlin, Java 17 source/target |
| Android SDK levels | Flutter defaults (`flutter.compileSdkVersion`, `flutter.minSdkVersion`, `flutter.targetSdkVersion`) |
| App version | `1.0.4+5` from `pubspec.yaml` |

---

## Project Structure

```text
E-commerce-mobile/
├── lib/
│   ├── main.dart                  # App bootstrap, providers, tab navigation, home screen
│   ├── providers/
│   │   ├── auth_provider.dart     # Login, register, Google, session restore, profile updates
│   │   ├── cart_provider.dart     # Guest cart, server sync, totals
│   │   └── wishlist_provider.dart # Authenticated wishlist state
│   ├── screens/
│   │   ├── startup_screen.dart    # Update gate and auth initialization
│   │   ├── login_screen.dart
│   │   ├── signup_screen.dart
│   │   ├── forgot_password_screen.dart
│   │   ├── otp_verification_screen.dart
│   │   ├── reset_password_screen.dart
│   │   ├── shop_screen.dart
│   │   ├── search_screen.dart
│   │   ├── product_detail_screen.dart
│   │   ├── cart_screen.dart
│   │   ├── checkout_screen.dart
│   │   ├── order_success_screen.dart
│   │   ├── my_orders_screen.dart
│   │   ├── order_detail_screen.dart
│   │   ├── track_order_screen.dart
│   │   ├── wishlist_screen.dart
│   │   ├── account_screen.dart
│   │   ├── profile_screen.dart
│   │   └── support_screen.dart
│   ├── services/
│   │   ├── api_service.dart       # Base URL, HTTP helpers, all endpoint calls
│   │   └── app_update_manager.dart# Update check, APK download, integrity checks, install
│   └── widgets/
│       ├── app_update_dialog.dart
│       ├── auth_backdrop.dart
│       ├── liquid_glass.dart
│       ├── otp_input.dart
│       └── product_card.dart
├── assets/
│   └── images/
│       ├── app_icon.png
│       ├── auth_background.jpg
│       └── google_logo.png
├── android/
│   ├── app/
│   │   ├── build.gradle.kts         # App ID, SDK versions, release signing config
│   │   └── src/main/
│   │       ├── AndroidManifest.xml  # Permissions, FileProvider, intent queries
│   │       └── kotlin/.../MainActivity.kt # MethodChannel for APK verification & install
│   └── key.properties               # Release keystore configuration (gitignored)
├── ios/                             # Default iOS Runner scaffold (no Podfile; not release-configured)
├── test/
│   ├── app_update_manager_test.dart # Update manager & dialog unit/widget tests
│   └── widget_test.dart             # App shell & checkout smoke tests
└── pubspec.yaml                     # Package name (lumos_store), version (1.0.4+5), dependencies
```

---

## Installation and Setup

### Prerequisites

- Flutter SDK whose bundled Dart SDK satisfies `sdk: ^3.14.0` (check with `flutter --version`).
- Android Studio or the Android command-line tools with an Android SDK and platform tools.
- JDK 17 for the Android build.
- Internet access to the production API, or a deployment of the web project with the same API contract.

### 1. Clone the repository

```bash
git clone <repository-url>
cd E-commerce-mobile
```

### 2. Install dependencies

```bash
flutter pub get
```

### 3. Configure required settings

- **API base URL:** `lib/services/api_service.dart` points to `https://lumosstore.vercel.app/api`. Update `ApiService.baseUrl` only if targeting a different backend deployment.
- **Google Sign-In:** `lib/providers/auth_provider.dart` initializes `GoogleSignIn` with the project's public Web Client ID (`serverClientId`).
- **Release signing (for release APKs only):** Ensure `android/key.properties` or the `ANDROID_KEYSTORE_*` environment variables are configured.

### 4. Run on an Android emulator

1. Create an AVD in Android Studio (**Device Manager → Create device**) or with `avdmanager`.
2. List available emulators:

   ```bash
   flutter emulators
   ```

3. Start one:

   ```bash
   flutter emulators --launch <emulator_id>
   ```

4. Verify the device is visible and run the app:

   ```bash
   flutter devices
   flutter run
   ```

If more than one device is attached, select the emulator explicitly:

```bash
flutter run -d emulator-5554
```

### 5. Run on a physical Android device

1. Enable **Developer options** and **USB debugging** on the phone.
2. Connect it over USB and authorize the computer when prompted.
3. Confirm the device appears:

   ```bash
   flutter devices
   ```

4. Run the app:

   ```bash
   flutter run -d <device_id>
   ```

The app uses a fixed HTTPS production API, so no `localhost` port forwarding or local MongoDB is required. The device only needs internet access.

### iOS

The `ios/` Runner project exists, but no Podfile, signing configuration, or Google Sign-In URL scheme is committed. iOS builds are not verified and the in-app update system is Android-only.

---

## API Configuration

### Base URL

All requests target the hosted API defined in `lib/services/api_service.dart`:

```dart
class ApiService {
  static const String baseUrl = "https://lumosstore.vercel.app/api";
  static const Duration requestTimeout = Duration(seconds: 15);
}
```

To point the app at another deployment, change `baseUrl` and rebuild. The URL must include the `/api` suffix.

### Endpoints used

| Area | Endpoints |
|---|---|
| Catalog | `GET /mobile/home`, `GET /mobile/catalog`, `GET /settings`, `GET /products/search?q=` |
| Auth | `POST /mobile/auth/login`, `POST /mobile/auth/social`, `POST /auth/register`, `GET /auth/me`, `PUT /auth/profile` |
| Password reset | `POST /auth/forgot-password`, `POST /auth/verify-reset-otp`, `POST /auth/reset-password` |
| Cart | `GET/PUT/POST/DELETE /user/cart` |
| Wishlist | `GET/POST /user/wishlist` |
| Orders | `POST /checkout`, `GET /user/orders`, `POST /orders/track`, `POST /orders/verify`, `POST /orders/cancel`, `POST /orders/whatsapp-cancel-request` |
| Checkout | `POST /coupons/validate`, `POST /admin/upload` for slip images |
| Updates | `GET /mobile/app-update?platform=android` |

### Authentication and token handling

- Login and social endpoints return a JWT, which the app sends as `Authorization: Bearer <token>`.
- The token and cached user JSON are stored in `SharedPreferences` under `lumos_token` and `lumos_user`.
- Stored sessions are validated with `GET /auth/me` on startup; rejected tokens clear the local session.
- Cart and wishlist providers re-sync automatically when the token changes.
- Signing out clears the stored session and returns the cart to guest mode.

> **Security note:** `SharedPreferences` is not encrypted storage. Use platform secure storage (for example `flutter_secure_storage`) if the app handles higher-value accounts or stricter compliance requirements.

### What the app does not hold

- No MongoDB connection string, database driver, Cloudinary secret, email credential, or server key is embedded in the app.
- All database access happens through the HTTPS API.
- The Google **web** client ID in `lib/providers/auth_provider.dart` is a public OAuth identifier used to initialize native Google Sign-In. It must be the Web application client ID registered for this project in Google Cloud; no client secret is stored in the app.
- Push notifications and deep links are not configured.

---

## Build and Release

### Debug build

```bash
flutter build apk --debug
```

Or run directly on a device with `flutter run`.

### Versioning

The app version comes from `pubspec.yaml`:

```yaml
version: 1.0.4+5
```

- `1.0.4` → Android `versionName`
- `5` → Android `versionCode` / build number

The update system compares the installed build number with the server's latest and minimum build numbers, so increment the build number for every published release.

### Release signing

The Gradle build requires release signing credentials and fails a release build if they are missing. Supply either environment variables:

```text
ANDROID_KEYSTORE_PATH
ANDROID_KEYSTORE_PASSWORD
ANDROID_KEY_ALIAS
ANDROID_KEY_PASSWORD
```

or an `android/key.properties` file:

```properties
storeFile=../keystore/lumos-release.jks
storePassword=...
keyAlias=...
keyPassword=...
```

`android/key.properties`, `*.jks`, and `*.keystore` are ignored by Git. Never commit signing material.

### Build a release APK

```bash
flutter build apk --release
```

The default output is:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Flutter may also produce ABI-split APKs when split builds are requested. The build takes `versionCode` and `versionName` from `pubspec.yaml`.

### Publish an update

1. Increment the version and build number in `pubspec.yaml`.
2. Build and sign the release APK.
3. In the web admin panel, open **App updates** and either:
   - upload the APK in chunks (the assembled file is published as a GitHub Release asset), or
   - import an APK asset from an existing GitHub Release.
4. Fill in:
   - latest version and build number,
   - minimum supported version and build number,
   - force-update flag,
   - update message and release notes,
   - SHA-256 checksum and file size.
5. Activate the release. Only one release per platform can be active.

The app then:

1. Reads `/mobile/app-update?platform=android`.
2. Compares its installed build number with `latestBuildNumber`.
3. Treats the update as mandatory when `forceUpdate` is true or the installed build is below `minimumBuildNumber`.
4. Downloads the APK from the returned `apkUrl`.
5. Verifies the SHA-256 and signing certificate, requests install permission if needed, and launches the Android installer.

### GitHub Releases

The server can import a release asset from GitHub and proxy downloads through `/mobile/app-update/download?build=...`. Configure `GITHUB_OWNER`, `GITHUB_REPO` (or `GITHUB_REPOSITORY`), and `GITHUB_TOKEN` on the web deployment. The app never talks to GitHub directly.

### iOS status

The iOS Runner scaffold is included, but it is not configured for distribution:

- No `Podfile` is committed.
- No Google Sign-In URL scheme is present in `Info.plist`.
- The update system is Android-only.

Building for iOS requires Xcode signing, bundle identifier configuration, and Google Sign-In URL scheme setup before it can be validated.

### Before publishing

- Change `applicationId` and the manifest label from the Flutter defaults (`com.example.ecommerce_app` and `ecommerce_app`) to the production identity.
- Replace the launcher icons and store listing metadata before release.
- Test checkout, cancellation, and update installation on a physical device.
- Keep the signing keystore in a secure location; losing it prevents update installation over existing installs.
- There is no CI workflow committed in this repository; builds and release uploads are manual.

---

## Permissions

Declared in `android/app/src/main/AndroidManifest.xml`:

| Permission / component | Purpose |
|---|---|
| `android.permission.INTERNET` | API calls, images, and APK downloads. |
| `android.permission.REQUEST_INSTALL_PACKAGES` | Install downloaded app updates. |
| `FileProvider` (`${applicationId}.fileprovider`) | Safely expose the downloaded APK to the Android installer. |
| `res/xml/app_update_paths.xml` | Grants cache access only to the `app-updates/` directory. |
| `<queries>` for HTTPS and APK MIME types | Allow checking for a browser/installer that can handle downloads and package archives. |
| `<queries>` for `PROCESS_TEXT` | Flutter engine text-processing integration. |

No camera, microphone, contacts, location, or broad storage permissions are requested. Bank-slip selection uses the system image picker.

The app also uses the standard Google Sign-In and `url_launcher` integrations, which rely on the platform browser or installed apps.

### iOS permissions

`ios/Runner/Info.plist` currently contains only the default Flutter template keys. No custom iOS usage descriptions (such as `NSPhotoLibraryUsageDescription` for `image_picker`), Google Sign-In URL schemes (`CFBundleURLTypes`), or `LSApplicationQueriesSchemes` (for WhatsApp/HTTPS) are configured.

---

## Testing

Run the test suite:

```bash
flutter test
```

Current tests:

- `test/app_update_manager_test.dart` exercises update parsing, mandatory/optional decisions, download integrity, and installer behavior with a mocked method channel.
- `test/widget_test.dart` is a smoke test for the app shell and checkout step UI.

Static analysis:

```bash
flutter analyze
```

---

## Known Limitations

- **Token storage:** tokens are kept in `SharedPreferences`, not encrypted storage.
- **Bank-slip upload:** the client posts slip images to the shared `/admin/upload` endpoint. That endpoint is protected by admin authentication in the web deployment, so validate the Bank Transfer flow against your API configuration before enabling it in production.
- **Update support:** the in-app update check and installer are Android-only.
- **iOS:** scaffolded but not configured or verified.
- **App identity:** the Android application ID and label still use Flutter defaults and must be changed before a store release.
- **Catalog features:** the mobile shop supports search and category filtering but does not expose the web storefront's brand/price sorting controls.
- **Reviews:** reading and submitting product reviews is available on the web storefront, not in the mobile app.
- **No automated deployment:** releases are built and published manually; no CI pipeline is committed.
