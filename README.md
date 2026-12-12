# Nvirya Browser iOS

Native SwiftUI + WKWebView browser for iOS 18 and iOS 26 (`com.nvirya.browser`) with spring-physics motion, Liquid Glass adaptive surfaces, dual-layer Nvirya Shield (WebKit `WKContentRuleList` + embedded Nvirya AdGuard Lite v2.0.0), Developer Tools, Reader Mode, Download Manager, and zero third-party Swift dependencies.

## Build Unsigned `.ipa` with GitHub Actions (`macos-15-intel`)

1. Push this repository to GitHub (`main` or `master` branch).
2. Open the **Actions** tab and run **Build Unsigned iOS IPA** (or push a commit to trigger automatically).
3. The workflow runs on `macos-15-intel`, installs `xcodegen`, generates `NviryaBrowser.xcodeproj` from `project.yml`, compiles a Release unsigned build, and uploads `NviryaBrowser-unsigned.ipa` as a build artifact.

## Local Xcode Setup

```bash
brew install xcodegen
xcodegen generate --spec project.yml
open NviryaBrowser.xcodeproj
```
