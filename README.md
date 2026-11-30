# all-apps

A collection of my apps.

## 📱 Y3-PDF (`y3-pdf/`)
A Flutter PDF reader for Android with:
- Library (Recent / Browse all device PDFs / Favorites) with page thumbnails
- Viewer: pinch + button **zoom**, page swipe, **jump to page**
- **Search** in document (highlight + next/prev), **thumbnails** grid, **Contents** (outline)
- **Share** and **Print**
- Opens password-protected PDFs (prompts for the password)
- "Open with Y3-PDF" from any file manager

### Build
```bash
cd y3-pdf
flutter pub get
flutter build apk --release            # universal APK
flutter build apk --release --split-per-abi   # smaller per-device APKs
```
Output: `y3-pdf/build/app/outputs/flutter-apk/`
