# Bagsmith

Bag sewing patterns in any size, for iPhone and iPad.

- `Bagsmith/Core` drafts the pieces, folds them in 3D, simulates the cloth and lays out the printed pages. No UIKit, so it builds and tests on Linux: `swift test`
- `Bagsmith/App` is the SwiftUI app
- `tools/strings` holds all texts in seven languages; run `python3 tools/strings/build.py` after changing them
- `tools/gen_xcodeproj.py` writes the Xcode project; run it after adding or removing files
- `release` has the TestFlight guide and store texts
