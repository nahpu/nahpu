# Repository Guidelines

## Project Structure & Module Organization

NAHPU is a Flutter app with Rust via Flutter Rust Bridge. Dart lives in `lib/`: screens in `lib/screens/`, services/providers in `lib/services/`, styling in `lib/styles/`, and generated bridge Dart in `lib/src/rust/`. Rust wrappers live in `rust/src/api/`; keep core logic upstream. Tests are in `test/` and `integration_test/`. Assets are under `assets/`; platforms are `android/`, `ios/`, `linux/`, `macos/`, `web/`, and `windows/`.

## Build, Test, and Development Commands

- `flutter analyze`: analyze.
- `flutter test`: test.
- `flutter pub run build_runner build --delete-conflicting-outputs`: codegen.
- `flutter_rust_bridge_codegen generate`: bridge codegen.
- `cargo check`: check rust code in `rust/`.
- `cargo clippy`: Rust linting.

## Coding Style & Naming Conventions

Use 2-space Dart formatting; run `dart format lib test integration_test`. Follow `flutter_lints` and `custom_lint`. Name Dart files in `snake_case.dart` and classes/widgets in `PascalCase`.

Always use cross-platform filesystem paths throughout application code, tests, and tooling, including fixtures, mocks, native-library paths, temporary files, and assertions. In Dart/Flutter, import `package:path/path.dart` as `p` and use `p.join`, `p.basename`, `p.dirname`, and `p.extension`. In Rust, use `std::path::Path` and `PathBuf`; use equivalent path APIs in other languages. Never concatenate or split filesystem path separators manually or hard-code `/tmp` or drive-letter paths. Create temporary directories through platform APIs such as `Directory.systemTemp.createTemp`, and clean up test directories in teardown. Code and tests intentionally handling Windows or POSIX path syntax must declare that syntax explicitly, such as with `p.Context(style: ...)`, instead of assuming the host platform.

## Rust Best Practices

Keep Rust code, comments, and docstrings to 100 characters per line; wrap long signatures cleanly. Follow `rustfmt` and Rust API Guidelines. Prefer `struct` plus `impl` over loose globals. In `impl` blocks, put `pub fn` methods first and private helpers last. Use `?`, pattern matching, references over clones, and no `.unwrap()` unless justified. Use `snake_case` for functions/variables, `PascalCase` for types/traits/enums, and `SCREAMING_SNAKE_CASE` for constants.

## Flutter Best Practices

Keep screens as thin UI wrappers under `lib/screens/`. Put business logic in `lib/services/` and reusable UI in `lib/screens/shared/`. Do not place UI in services or return widgets from helpers; create widget classes, no functions return widgets. In widget classes, only `@override` methods go before `build`; keep `build` near the top and helpers below. Prefer `const`, immutable models, and Riverpod over mutable globals. Keep `build` side-effect free; do IO, database, and bridge work in services/providers. Guard async UI updates with `context.mounted`. Use theme values.

Use the NAHPU design tokens from `lib/styles/design_tokens.dart` for UI styling. Prefer `NahpuSpacing`, `NahpuRadius`, `NahpuStroke`, `NahpuElevation`, `NahpuControlSize`, `NahpuBreakpoints`, and the content-width tokens over hard-coded spacing, radii, borders, elevations, control sizes, breakpoints, or layout widths. Use the active `Theme.of(context)` and `ColorScheme` for colors and typography; add or update shared theme values in `lib/styles/themes.dart` when a value is not already available.

## Testing Guidelines

Add focused `*_test.dart` files in `test/`. Prefer service tests for import/export, persistence, validation, and migrations; add widget tests for regressions. Run integration tests for startup, navigation, IO, or bridge changes.

## Agent-Specific Instructions

Preserve user changes and avoid unrelated refactors. Always write the product name as `NAHPU`. Agents must not create commits, branches, pushes, or pull requests; leave Git under user control. After bridge API edits, regenerate bindings and verify analysis plus `cargo check` and `cargo clippy`. Add assets to `pubspec.yaml` only when needed.

The bundled Cookbook under `assets/docs/cookbook/` is generated from the `nahpu-docs` how-to recipes; Day One lives only on the website. Edit the website copy, then run `dart run tool/sync_cookbook.dart --docs-root ../nahpu-docs --write`; never hand-edit files under `assets/docs/cookbook/`. `assets/docs/info/` is app-only and is edited here.

The `NahpuIcons` font (`assets/fonts/nahpu_font.ttf`) and `lib/services/types/nahpu_icons.dart` are generated together by `sika icons build` in the `sika` repo, as are the catalog-format SVGs (`sika icons catalog`) and store screenshots (`sika mockup compose`). Never hand-edit the font or Dart class; regenerate and replace both.

Any change to `lib/services/database/tables.drift` must also update the mirrored `crates/nahpu_db/schema/tables.drift` in `nahpu_api`. Review every added, removed, or renamed table and column in `nahpu_dwc`, update its schema-field classifications and tests, and update the Darwin Core audit in the Persistence data documentation in the same change.
