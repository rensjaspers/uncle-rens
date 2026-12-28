# Contributing

- Keep the principles: local decisions, no telemetry, no backend, no third-party dependencies, public Apple APIs only.
- Put logic in the package, with tests that run on Linux. Keep the app and extension targets thin.
- Logic lives in types with injected dependencies, not in free functions. Name code so that it needs no comments.
- Add Dutch and English text for every new string in `Shared/Localizable.xcstrings`.
- Run `xcodegen generate` after changing `project.yml` and commit the project.
- Record any new network request in `PRIVACY.md`.
- Say in the pull request what you tested and on which kind of device.

## License of contributions

Contributions are licensed under GPL-3.0. By contributing you also give the additional permission, under section 7 of that license, to distribute the app through Apple's App Store under its terms.
