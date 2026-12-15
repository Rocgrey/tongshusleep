# 0.6.15 (49): device backfill and shared membership

## Delivered

- The production API at `https://sleep.tongshugene.net:8443/api/v1` now accepts temperature snapshots. The server had older device-sync schemas and UI files despite GitHub already containing temperature support. A client snapshot that includes temperature was retained for retry as a whole, delaying its sleep records as well.
- Deployed the existing temperature-capable API and dashboard files. Verified the requested two dates were backfilled, temperature samples are stored, and the phone's pending-date queue is empty. No measurements or personal exports are included in this repository.
- Added a native membership screen under User Center and Account: month CNY 29 / 30 days, year CNY 249 / 365 days, lifetime CNY 899.
- Website membership is resolved server-side for the current account's verified phone. A completed SMS password reset also proves ownership; registering or merely requesting an SMS does not. Other users verify their phone once in the membership screen.
- The requested account was already a lifetime website member. Verified the production HTTPS API returns its active lifetime entitlement without creating a duplicate membership.
- Existing paid website series use a membership check before playback, including chapter switching. The complete first lesson remains free. Health records, monitoring, assessments, tools, articles and physical products are unaffected.
- Native StoreKit purchase, restore, account binding and Apple-signed transaction verification paths are implemented. Payments remain disabled until the Apple configuration below is complete. No App payment uses the website's WeChat checkout.

## Configuration Still Required For Apple Purchases

1. Create the App Store Connect app for the existing bundle identifier and complete agreements, banking and tax setup.
2. Create non-renewing subscriptions `com.rocgrey.sleeptongshu.membership.month` and `.year`, and a non-consumable `.lifetime`. Configure the intended China storefront prices; the App shows Apple's actual localized product price when available. The fixed 30/365-day durations match the website and are not automatic renewals.
3. Install the Web repository's optional `requirements-apple.txt`. Configure `APP_STORE_APP_ID`, environment and official Apple root certificate paths using its `.env.membership.example`. Keep runtime configuration and credentials outside Git.
4. Set the App Store Server Notifications V2 URL to `https://sleep.tongshugene.net:8443/api/v1/membership/apple/notifications`. Enable purchases only after sandbox purchase, restore and refund tests succeed, then use production configuration for release.
5. Apple purchases are bound to the App account; website purchases are read from the existing website membership source. Publishing App purchases back into the website's membership table is not implemented in this release.

The existing media CDN exposes the supplied playback URLs. This release adds native playback entitlement checks; it does not claim to add CDN DRM or signed-URL protection. Those require configuring the resource origin/CDN and a protected URL service.

## Local Build

App: `/Users/ts/Documents/Codex/2026-10-23/app-10pro-app-ios-app-app`.

```sh
DEVELOPER_DIR=/Users/ts/Downloads/Xcode.app/Contents/Developer xcodebuild build \
  -project sleeptongshu.xcodeproj -scheme sleeptongshu-Health -configuration Debug \
  -destination 'generic/platform=iOS' SLEEP_GATEWAY_SHARE_CODE=
```

Use the existing development team and bundle identifier for an update that preserves the installed container. Do not uninstall the App.

Web: `/Users/ts/Documents/Codex/2026-10-23/sleep-tongshu-web-enhanced`; see `docs/MEMBERSHIP_SYNC.md` in that repository for API configuration and deployment details.

## Validation

- iOS: 45 focused unit tests passed (membership, account recovery, temperature and automatic sync).
- Web: 54 contract/regression tests passed (membership, device sync, password reset and login sessions).
- Two simulator UI tests passed: all three plan prices, website lifetime state, disabled unconfigured purchases, light/dark appearance, blocking a paid chapter for a nonmember, and switching back to the complete free first lesson. Screenshots use an explicit DEBUG-only synthetic membership and a visible test label.
- Signed device build installed and launched on the connected iPhone using the existing identifier and team.
- Actual Apple payment, refund callback and App Store restoration remain untested until App Store Connect is configured.

## Files

- `Membership.swift`: account-scoped entitlement state, refresh, SMS verification, StoreKit purchase/restore and lifecycle.
- `MembershipView.swift`: native plan and entitlement UI using existing Canopy components and semantic colors.
- `SleepTongshuApp.swift`, `SleepGroveViews.swift`, `AccountView.swift`: shared store and membership entry points.
- `ClassroomContent.swift`, `SleepClassroomView.swift`: website paid-series scope and playback gate.
- Build version files and focused membership unit/UI tests.

Existing uncommitted local signing, Info.plist, scheme and unrelated screenshot changes were preserved and excluded from this change.
