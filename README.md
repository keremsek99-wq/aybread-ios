# AybRead

[![iOS tests](https://github.com/keremsek99-wq/aybread-ios/actions/workflows/ios-check.yml/badge.svg)](https://github.com/keremsek99-wq/aybread-ios/actions/workflows/ios-check.yml)

SwiftUI · iPhone · iOS 17+ · 0.8.0 (8)

AybRead teaches Armenian reading through 30 short lessons and 103 words and expressions. The [course](Sources/course.json) starts with an exit sign and progresses to short everyday texts.

## Read your first sign

1. At **Which way is the exit?**, tap the right-pointing **ԵԼՔ** sign. Choosing **ՄՈՒՏՔ** reveals a hint.
2. Choose your **Word meanings** language, then tap **Learn the three letters**.
3. Tap **Start · 5 checks**. Match the three lowercase letters, identify the word and answer the direction question. Tap **See results** and retry any misses to complete the lesson.

## Pick up an unfinished lesson

Answer two checks in an unfinished lesson and tap the pause icon. **Journey** shows your place, including the number left. Open **Refresh my memory** to reread the note or tap **Resume day** to go directly to the next check. Every answer saves your place on this device, even if you close the app before tapping **Next**.

Each unfinished lesson keeps its own place. Journey shows the most recent one first and marks the others with a bookmark on the path. Finish a round with mistakes and leave. **Retry missed checks** returns only the unresolved checks, including the final sign, and preserves your first score. Completed lessons replay from the beginning.

With no paused lessons, **Journey** suggests missed or due cards first, then the next lesson.

The interface is in English. Meanings are available in English, French, Russian and Turkish. The Eastern and Western sound guides approximate pronunciation using the same modern spelling. Playback depends on installed Armenian voices. Optional voice recordings are temporary.

## Try Reading workshop

Open **Practice → Reading workshop**. Choose **ՓԱԿ** or **ԲԱՑ** to complete the sample sign and see the explanation. The example is free. Tap **Continue free** to leave it.

The Pro offer appears once, after the first finished practice. After the first lesson you can also set a daily reminder on **Journey**. It is a local notification.

**Free:** lessons 1 to 14, which teach all 40 letter forms, plus the dictionary, bookmarks, pronunciation practice and spaced review. **Pro, one-time USD 9.99:** lessons 15 to 30 and the reading workshop, with rounds of up to five passages, meaning hints and separate retries. Workshop practice leaves lesson progress unchanged.

A pending approval stays visible when you close and reopen the offer during the session. If a request was declined, the recheck only looks for existing access. It does not initiate another purchase.

## Run locally

1. Open [AybRead.xcodeproj](AybRead.xcodeproj) in Xcode on macOS. Select the **AybRead** scheme and an iPhone simulator running iOS 17 or later.
2. Press **⌘R** to run or **⌘U** to run the [XCTest suite](Tests).
3. To simulate the one-time purchase, open **Edit Scheme → Run → Options → StoreKit Configuration** and select [Pro.storekit](Pro.storekit). Use **Restore purchases** to check access after relaunch.
4. In the simulator, add `--preview-return` to the Debug scheme’s launch arguments to preview a paused Day 2. This example runs in memory. Remove the argument to return to your saved course.

Open the downloaded [Turkish browser demo](preview/AybRead.html) with JavaScript enabled. It stores data separately from the iOS app.

## App Store review requests

A completed first pass through a lesson or practice set counts once, regardless of score. Retries within that attempt add nothing. The app checks eligibility after you leave practice.

The [review logic](Sources/ProAccess.swift) requires four completions at least 30 seconds apart and 24 hours since the first. It pauses for 15 minutes in the current session after viewing an offer or interacting with checkout and waits for a quiet moment with no keyboard, modal or purchase in progress. Requests are limited to one per version, at least 120 days apart, and three per rolling year. StoreKit decides whether to show a prompt. TestFlight suppresses it.

## Checks

`--preview-limit` opens the screen where the free edition ends.

Run `python3 tools/check.py` to validate the project and StoreKit settings. Test the browser demo with `node --test tools/*.test.cjs` on Node.js 22+.

On pushes and pull requests to `main`, the [iOS workflow](.github/workflows/ios-check.yml) runs both checks, verifies an unsigned iPhone Release archive and runs XCTest on a simulator. The `AybRead-launch` artifact keeps four screenshots for 14 days. `AybRead.png` shows first launch, `AybRead-return.png` shows a return visit and `AybRead-pro.png` shows the Pro example. To open that screen directly, pass `--preview-pro` to a Debug build in Simulator.

## Release checks and internal testing

Before external testing, verify the app record for `com.keremsekerci.aybread` and the non-consumable product `com.keremsekerci.aybread.pro` in App Store Connect. Xcode’s local catalog applies only to Debug launches.

Run the [TestFlight workflow](.github/workflows/testflight.yml) manually on `main`. Restrict the `testflight` environment to `main` with a trusted reviewer before adding these credentials.

| Environment secret | Value |
| --- | --- |
| `IOS_DIST_P12_BASE64` | Apple Distribution certificate and private key as base64-encoded PKCS#12 |
| `IOS_DIST_P12_PASSWORD` | Password for the PKCS#12 file |
| `PROFILE_APP_BASE64` | Base64-encoded App Store provisioning profile for this app and certificate |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` | Team App Store Connect API key ID, issuer ID and base64-encoded private key for upload only |

Use an unused build number. `export-only` verifies the signed archive, exports an IPA and discards it. `upload-internal` sends the build to Apple for internal testing. Check processing and manage testers in App Store Connect. The workflow neither invites testers nor submits to App Review.

**First device check** — Complete the first sign, replay its pronunciation, test microphone permission both ways and resume the lesson after relaunch.
