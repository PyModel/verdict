# Verification badge — brand asset kit

A vector reconstruction of the supplied 88 × 82 px reference: rounded eight-point electric-blue verification badge, navy check, bright mint-green status indicator, and navy background. No brand name or lettering was supplied; the mark is intentionally symbol-only. Colors and contours are visually matched, not recovered original source artwork.

## Asset map

| Folder | Use |
|---|---|
| `01-master-svg` | Editable, resolution-independent masters; fixed-color, knockout, mono, reference layout, app tiles |
| `02-transparent-png` | Transparent raster exports at 64–2048 px |
| `03-universal` | Square app icons 16–2048 px and rounded tile exports |
| `04-macos` | AppIcon.icns, conventional .iconset, Xcode asset catalog, monochrome menu bar template |
| `05-ios` | Opaque 1024 px iOS AppIcon catalog, App Store graphic, separate legacy PNG sizes |
| `06-android` | Android adaptive and themed vector resources, legacy launcher PNGs and Play Store graphic |
| `07-web` | SVG/ICO favicons, Apple touch icon, PWA any/maskable images, manifest and HTML fragments |
| `08-desktop-windows-linux` | Multi-size Windows ICO and Linux hicolor assets |
| `09-social` | Profile avatars and a 1200×630 sharing graphic |
| `10-brand-guide` | Color tokens and design usage notes |

## Color palette

- Badge blue `#007BFF`
- Navy `#203F6C` (background and check)
- Green `#00FF8E` (status dot)
- Mint ring `#62F8BA`

The primary color mark uses a fixed navy check for consistent identity. The knockout master allows the check to reveal the background; use it only where the background has sufficient contrast. White and black marks are genuinely transparent through the check. Do not replace the green indicator with an actual status claim unless the underlying state is accurate. For interface accessibility, provide a text label for verification/status rather than relying on color or the icon alone.

## Integration

- **macOS:** add `04-macos/Assets.xcassets/AppIcon.appiconset` to an existing asset catalog or use `AppIcon.icns` in a bundle. The `.iconset` can also be compiled on macOS with `iconutil -c icns AppIcon.iconset`. For an AppKit menu bar item, load `MenuBarTemplate` and set `isTemplate = true`. The icon has a baked-in rounded navy tile with transparent canvas margins.
- **iOS:** add `05-ios/Assets.xcassets/AppIcon.appiconset` to the Xcode asset catalog, select AppIcon in the target, and let iOS apply the device mask. The universal icon is full-bleed and has no alpha. The legacy folder is for projects with older explicit size slots, not a second catalog.
- **Android:** merge `06-android/res/` into your app's `src/main/res/`. Set `android:icon="@mipmap/ic_launcher"` and `android:roundIcon="@mipmap/ic_launcher_round"`. Adaptive layers preserve the central safe zone, and API 33+ adds a monochrome themed icon. `GooglePlay-512.png` is the store listing graphic.
- **Web/PWA:** place the web files at your web root (or adjust paths). Add `head-snippet.html` links to the page head. Merge the manifest icon fragment into your existing manifest; add your actual app name, short name, start URL, scope, and display mode as appropriate. Use maskable images only with the maskable purpose.
- **Windows/Linux:** use the `.ico` in your installer/application; install the hicolor assets into the matching icon-theme directories, renaming `app-icon` consistently to your actual app ID. For Electron/Tauri, point platform build config at the ICNS/ICO/PNG as appropriate.

## Usage

Keep the badge and dot together, preserve their relative positions, do not stretch the artwork, and avoid adding extra effects. Use square artwork for platforms that perform masking themselves; use the macOS or rounded tile only where the platform expects a pre-shaped icon. Use the transparent mark in headers and controls. At small sizes use the supplied dedicated raster exports. No font or wordmark is included.

## Verification and limits

SVG masters and all raster images were generated from the same reconstructed geometry. The macOS ICNS and Windows ICO are actual multi-resolution binary files. JSON and XML resources have been parsed; image files and icon container headers have been checked. Platform builds, store acceptance, trademark availability, and device-level rendering have not been tested in this environment.
