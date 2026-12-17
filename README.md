# StatusVault

Production-ready, offline-first Android application for viewing, saving (lossless HD), and sharing WhatsApp and WhatsApp Business statuses. Built with Flutter, Riverpod, Clean Architecture, and a native Kotlin Storage Access Framework (SAF) + MediaStore bridge compliant with Android 11 through Android 16.

## Option 1: Build APK in the Cloud (Zero Local Install — GitHub Actions)

You do **not** need Flutter, Android Studio, or Java on your PC:

1. Create a new GitHub repository (e.g., `statusvault`).
2. Upload all files inside this `statusvault/` folder to the repository (including `.github/workflows/build_apk.yml`).
3. Open the **Actions** tab on GitHub — the **Build StatusVault Android APK** workflow runs automatically (or click **Run workflow**).
4. After ~4–5 minutes, open the finished run and download **StatusVault-Android-APK** (`StatusVault-release.apk`).

*(Optional)* For Play Store / custom release signing in GitHub Actions, add four Repository Secrets under **Settings → Secrets and variables → Actions**: `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD`, and `KEY_ALIAS`.

## Option 2: Deploy Download Page to Vercel

1. Copy the downloaded `StatusVault-release.apk` into `vercel-site/downloads/StatusVault-release.apk`.
2. Go to [vercel.com](https://vercel.com) → **Add New Project** → import your GitHub repository.
3. Set **Root Directory** to `vercel-site` and click **Deploy**.
4. Open your live Vercel URL on any Android phone to download and install StatusVault.

## Option 3: Build Locally (If Flutter Is Installed)

```bash
flutter create --platforms=android .
flutter pub get
flutter build apk --release
```
