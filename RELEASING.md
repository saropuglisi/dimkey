# Releasing DimKey

## Verify the build

Run `./build.sh` on an Apple Silicon Mac. The GitHub Actions workflow verifies the application bundle, architecture, and minimum deployment target. Keyboard behavior requires a physical MacBook.

Record the Mac model and macOS version for each hardware check:

- Open the app and confirm the window and menu bar controls show the same selection.
- Try off, a standard level, and several ultra-dim presets. Check that the keyboard responds and that the lowest presets look dimmer than the lowest standard setting.
- Switch out of ultra-dim using a standard level, Auto Brightness, or Quit. Confirm that DimKey stops holding the ultra-dim level.
- Put the Mac to sleep during ultra-dim. After waking, confirm the displayed brightness reflects macOS and select an ultra-dim preset again.
- Close the window, then reopen it from the Dock. Test both surfaces with the keyboard.
- Move the bundle to Applications and test enabling and disabling Launch at Login. Sign out and back in to verify startup.
- Try a Mac or VM with no supported keyboard. Confirm that DimKey opens and explains the unavailable controls.

## Prepare the public download

Update `CFBundleShortVersionString` and `CFBundleVersion` in `build.sh` for a new version. Use a Developer ID Application identity from your Apple developer account and a saved `notarytool` Keychain profile. Apple's [notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution/) covers setting up these credentials.

```sh
export DIMKEY_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
./build.sh
ditto -c -k --keepParent build/DimKey.app build/DimKey-notary.zip
xcrun notarytool submit build/DimKey-notary.zip --keychain-profile DimKey --wait
```

After Apple accepts the submission, staple the ticket and package the stapled app:

```sh
xcrun stapler staple build/DimKey.app
xcrun stapler validate build/DimKey.app
codesign --verify --strict build/DimKey.app
spctl --assess --type execute --verbose build/DimKey.app

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' build/DimKey.app/Contents/Info.plist)
archive="DimKey-${version}-arm64.zip"
(
    cd build
    ditto -c -k --keepParent DimKey.app "$archive"
    shasum -a 256 "$archive" > "$archive.sha256"
)
```

Create a draft GitHub Release with a matching tag (for example, `v1.0`). Attach the versioned ZIP and SHA-256 checksum, and list the macOS versions and Mac models tested. Download the ZIP on a test Mac and verify first launch through Finder before publishing. Once a public download is available, link to it from the README.

Running `./build.sh` without a Developer ID identity creates an ad hoc signature for local testing. Source builds remain available to users while a notarized download is being prepared.
