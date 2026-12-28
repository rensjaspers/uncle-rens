# Uncle Rens' Content Blocker

A free, open-source app for iPhone and iPad that blocks ads, trackers and other unwanted websites. Everything happens on your own device. No account, no subscription, no tracking.

In Dutch the app is called Oom Rens' Content Blocker.

## What it does

- Blocks in your apps and browsers, on Wi-Fi and cellular
- You choose what to block: ads and trackers, scams and malware, social media, gambling, porn
- Pause with one tap, or always allow a website
- Widget, Control Center button and Shortcuts
- Your own filter lists, rules and DNS server, if you want them
- Dutch and English

## How it works

The app adds a local VPN profile that receives only DNS requests: the question which address belongs to a name. Names on a list you turned on get an answer that leads nowhere. Your other traffic never enters the app, and there is no VPN server.

## What it cannot do

- Work together with another VPN. iOS allows one at a time.
- Block ads that come from the same address as the content, such as in YouTube.
- Change web pages. For Safari you can add a content blocker such as uBlock Origin Lite.
- Stop apps that use their own encrypted DNS, or iCloud Private Relay if you allow it.

## Build

```bash
swift test --package-path Packages/StillhedgeKit
open Stillhedge.xcodeproj
```

The code uses the internal name Stillhedge. See [development](docs/development.md) and [architecture](ARCHITECTURE.md).

## More

- [Help and privacy policy](https://rensjaspers.github.io/uncle-rens/)
- [Privacy](PRIVACY.md), [security](SECURITY.md), [contributing](CONTRIBUTING.md)

## License

[GPL-3.0](LICENSE). Filter lists are downloaded from their maintainers and keep their own licenses.
