# Wholesale Search (iOS)

Native iOS wrapper for the Wholesale Search page: type a product (or scan a barcode
with the live camera scanner) and jump to the matching search on Parfetts, Booker
and Bestway. Store links open in Safari so your wholesaler logins keep working.
The scanner is native (AVFoundation): it reads EAN-13/8, UPC-E, ITF, Code 128/39/93
and QR codes, has a torch button, and searches as soon as it sees a code.

## Getting the .ipa

The GitHub Actions workflow `.github/workflows/wholesale-ios-ipa.yml` builds it on a
macOS runner on every push that touches this folder (or run it by hand from the
Actions tab). It produces `WholesaleSearch-unsigned.ipa`, attached to a GitHub
release named `wholesale-ios-<run number>` and as a workflow artifact.

The .ipa is **unsigned**. iPhones only install signed apps, so install it with
one of these, which sign it with your own Apple ID:

- **Sideloadly** (Windows/Mac): drag the .ipa in, enter your Apple ID, plug in the phone.
- **AltStore**: open the .ipa from the Files app with AltStore.

With a free Apple ID the app has to be re-signed every 7 days (AltStore does this
automatically). A paid Apple Developer account ($99/yr) lasts a year and allows
TestFlight / App Store.

## Building locally on a Mac

```sh
brew install xcodegen
cd wholesale-search-ios
xcodegen generate
open WholesaleSearch.xcodeproj   # pick your team under Signing, then Run on your phone
```

Change `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml` to something unique to you if
Xcode complains the ID is taken.
