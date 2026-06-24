# Flutter Clean Architecture + MVVM (Riverpod) — Agent Skill

A reusable [Agent Skill](https://agentskills.io) that teaches Claude (and other
compatible AI coding tools) to scaffold and review **Flutter** apps built with
**Clean Architecture + MVVM** on **Riverpod**. It encodes folder conventions,
layering rules, state management, error handling, theming, and localization so
generated code stays consistent and testable.

The architecture is **domain-neutral** — use it for any kind of app.

## The stack it assumes

- **Riverpod** (`flutter_riverpod`, `riverpod_annotation`, `riverpod_generator`) for state + DI
- **Freezed** + `json_serializable` for immutable models
- **`result_dart`** (`Result<T>`) for all fallible operations
- **GoRouter** for auth-aware navigation
- **Dio** with a silent token-refresh interceptor
- A **custom design-system theme** (`AppTheme`), not Flutter `ThemeData`
- **ARB** localization via `flutter gen-l10n`
- A **Command pattern** for async UI state
- **mocktail** + **golden_toolkit** for tests

## What's inside

```
flutter-clean-mvvm-riverpod/
├── SKILL.md                       # entry point: layer model + rules + navigation
├── reference/
│   ├── architecture.md            # full architecture detail
│   ├── add-feature.md             # 12-step feature walkthrough, copy-paste code
│   └── review-checklist.md        # pre-submit review checklist
└── scripts/
    └── scaffold_feature.dart      # generate a feature's stub files
```

`SKILL.md` stays small; the heavy detail in `reference/` loads only when Claude
needs it (progressive disclosure), so it costs almost nothing until used.

## Install

### Claude Code

Personal (all your projects):

```bash
git clone https://github.com/<you>/flutter-clean-mvvm-riverpod \
  ~/.claude/skills/flutter-clean-mvvm-riverpod
```

Project-scoped (commit it with the repo):

```bash
git clone https://github.com/<you>/flutter-clean-mvvm-riverpod \
  .claude/skills/flutter-clean-mvvm-riverpod
```

Restart Claude Code if the `skills/` directory is newly created, then ask
*"What skills are available?"* to confirm it loaded.

### claude.ai / Claude API

Zip the `flutter-clean-mvvm-riverpod/` folder (the folder as the archive root) and
upload it under **Settings → Capabilities → Skills**, or via the Skills API. The
same skill works across surfaces.

## Use

Once installed, Claude applies it automatically when you work on Flutter code, or
invoke it directly:

```
/flutter-clean-mvvm-riverpod
```

Examples:
- "Add an `Article` feature following our architecture."
- "Review this widget against the layer rules."
- "Wire a repository and provider for `Profile`."

To generate a feature's stub files, from your Flutter project root:

```bash
dart scripts/scaffold_feature.dart Article
```

It reads the package name from `pubspec.yaml`, creates the model, repository
(interface / impl / local), remote service, provider, view-model, and screen, then
prints the remaining manual steps. Afterwards run:

```bash
dart run build_runner build --delete-conflicting-outputs
```

## Customizing

- Replace `app` in examples with your package name (the script does this from `pubspec.yaml`).
- Swap the font, color tokens, and radii in the theme section for your brand.
- Add or remove locales in the ARB setup.

## License

MIT — see [LICENSE](LICENSE).

## Acknowledgements

Distilled from a production Flutter codebase into a portable, domain-neutral
architecture reference.
