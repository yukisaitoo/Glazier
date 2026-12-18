# App icon

How the app icon is made and compiled without an Xcode project.

## An Icon Composer document is a folder of SVG layers and one settings file

- **Rule:** A `.icon` document is a folder holding `icon.json` and an `Assets` folder of layer images. Each layer image is drawn on a 1024 by 1024 canvas. `icon.json` has a `fill` (the plate behind the layers), a list of `groups` from front to back, each with `layers` (`image-name`, `name`, `glass`), a `shadow` and an optional `translucency`, and `supported-platforms`. macOS draws the rounded-square plate, the glass edges and the shadows itself. An SVG's own `fill-opacity` is kept.
- **Evidence:** Xcode's template at `Platforms/MacOSX.platform/Developer/Library/Xcode/Templates/File Templates/macOS/Resource/Icon Composer Icon.xctemplate`, and `Rectangle: Rectangle/AppIcon.icon`. The three documents in `Resources/icon-candidates` were written by hand to this layout.
- **How verified:** `VERIFIED (command)`: `scripts/icon.sh Resources/icon-candidates` renders all three, with the plate, glass and shadows, and both renditions.
- **Verified on:** macOS 27.2.1, Xcode 27.2, 2026-12-17.
- **Recheck when:** an Xcode update. The format has no published specification.
- **Relied on by:** `Resources/icon-candidates`, `scripts/icon.sh`.

## ictool renders an icon document to a PNG with no window

- **Rule:** `ictool`, inside Xcode at `Contents/Applications/Icon Composer.app/Contents/Executables/ictool`, draws a `.icon` document to a PNG as macOS will show it: `ictool <document> --export-image --output-file <png> --platform macOS --rendition <name> --width <points> --height <points> --scale <n>`. The renditions `Default` and `Dark` both work. It opens no window.
- **Evidence:** `ictool --help`, and the renders in `build/icon`.
- **How verified:** `VERIFIED (command)`: `scripts/icon.sh Resources/icon-candidates`.
- **Verified on:** macOS 27.2.1, Xcode 27.2, 2026-12-17.
- **Recheck when:** an Xcode update.
- **Relied on by:** `scripts/icon.sh`.

## actool compiles an icon document straight into a bundle's resources

- **Rule:** `actool` takes a `.icon` document directly, with no asset catalog around it: `xcrun actool <name>.icon --compile <folder> --app-icon <name> --platform macosx --minimum-deployment-target 27.0 --output-partial-info-plist <plist>`. It writes `<name>.icns` and `Assets.car` into the folder. The partial plist says what the app's `Info.plist` needs: `CFBundleIconFile` and `CFBundleIconName`, both set to the name. `actool` ships with Xcode, not with the command line tools.
- **Evidence:** `man actool` for the arguments. Apple's own Calculator ships the same pair of files in its `Resources`.
- **How verified:** `VERIFIED (command)` that it compiles: the command above on a copy of `Resources/icon-candidates/TwoPanes.icon` named `AppIcon.icon` wrote both files and the two keys. `UNVERIFIED (inferred)` that a bundle built this way shows the icon in Finder and in the permission lists: no build has carried one yet.
- **Verified on:** macOS 27.2.1, Xcode 27.2, 2026-12-17.
- **Recheck when:** an Xcode update, and when `scripts/build.sh` first bundles an icon.
- **Relied on by:** nothing yet. `scripts/build.sh` will, once the owner has chosen an icon.
