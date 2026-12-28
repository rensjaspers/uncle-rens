# Development

## Requirements

- Xcode 26 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), only when you change `project.yml`

The package builds and tests without Xcode:

```bash
docker run --rm -v "$PWD":/w -w /w swift:6.4 swift test --package-path Packages/StillhedgeKit
```

Tests that contact public DNS servers run only on Apple platforms with `STILLHEDGE_LIVE_TESTS=1`.

## Signing

1. Copy `Config/Signing.example.xcconfig` to `Config/Signing.local.xcconfig` and fill in your own team ID and bundle identifier. Git ignores that file.
2. Open the project. Xcode registers these capabilities with automatic signing:

| Target | Capabilities |
| --- | --- |
| Stillhedge | App Groups, Network Extensions (Packet Tunnel) |
| PacketTunnel | App Groups, Network Extensions (Packet Tunnel) |
| Widgets | App Groups |

Network Extensions need a paid Apple Developer account. No separate request to Apple is needed.

## Simulator and device

The simulator cannot run packet tunnels. Start a debug build with `-previewTunnel` to use the interface with a simulated tunnel and name lookup. Release builds exclude both simulated clients. The simulator still downloads the selected filter lists. Test the tunnel on a device.

## Change the name

Change `APP_DISPLAY_NAME` and `APP_BUNDLE_IDENTIFIER` in `Config/Base.xcconfig`, and the translated names in `Shared/InfoPlist.xcstrings`. The app group, extensions and texts in the app follow. Do this before the first App Store upload, because the bundle identifier is permanent after that.

## Reproducible builds

The app has no dependencies to pin, and the project file is generated from `project.yml`. Build unsigned with the Xcode version that CI prints and compare the result. Apple signs and encrypts App Store builds, so a downloaded app can never be byte-for-byte equal.
