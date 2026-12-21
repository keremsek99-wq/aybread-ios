# AybRead

[![iOS tests](https://github.com/keremsek99-wq/aybread-ios/actions/workflows/ios-check.yml/badge.svg)](https://github.com/keremsek99-wq/aybread-ios/actions/workflows/ios-check.yml)

SwiftUI · iPhone · iOS 17+ · 0.3.0

AybRead teaches Armenian reading through 30 short lessons and 103 words and expressions. The [course](Sources/course.json) starts with an exit sign and progresses to short everyday texts.

## Read the first sign

1. Open **Journey** and select **Read your first sign**.
2. Match the three letters, then read **ԵԼՔ** and answer the direction question.
3. Retry any missed checks. In **Practice**, compare the Eastern and Western reading guides or build words from letter tiles.

The lessons, dictionary, pronunciation practice, bookmarks and spaced review are free. **Reading workshop** is the optional Pro feature. Fill in missing words in up to five passages per round and retry missed texts separately from lesson progress.

The interface is in English. Word meanings are available in English, French, Russian and Turkish. Both written pronunciation guides use the same modern spelling and approximate the sounds. Playback depends on installed Armenian voices. Voice recordings are optional and temporary.

## Run locally

1. Open [AybRead.xcodeproj](AybRead.xcodeproj) in Xcode on macOS. Select the **AybRead** scheme and an iPhone simulator running iOS 17 or later.
2. Press **⌘R** to run or **⌘U** to run the [XCTest suite](Tests).
3. To test the one-time Pro purchase locally, check **Edit Scheme → Run → Options → StoreKit Configuration** and select [Pro.storekit](Pro.storekit). Use **Restore purchases** to check access after relaunch.

For a separate Turkish browser demo, download [AybRead.html](preview/AybRead.html) and open it in a browser with JavaScript enabled. The demo and the iOS app have independent local data.

## Checks

Run `python3 tools/check.py` to validate the project and purchase configuration. GitHub Actions runs these checks and the XCTest suite on an iPhone simulator for pushes and pull requests to `main`.

With Node.js 22 or newer, run `node --test tools/*.test.cjs` for the browser demo tests. These tests use only built-in Node modules.
