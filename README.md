# Masroofy

Local-first personal finance application built with Flutter, Drift (SQLite), `flutter_bloc` (Cubit), `GetIt`, and `go_router`.

## Development Setup

1. Ensure Flutter (`3.38+`) and Dart (`3.10+`) are installed:
   ```powershell
   flutter --version
   ```
2. Install dependencies:
   ```powershell
   flutter pub get
   ```
3. Run Drift / `build_runner` code generation (when database tables are added):
   ```powershell
   dart run build_runner build --delete-conflicting-outputs
   ```
4. Verify formatting, static analysis, and tests:
   ```powershell
   dart format .
   flutter analyze
   flutter test
   ```

## Documentation

Project specifications, business rules, architecture, database schema, and roadmap live in [`docs/`](docs/).
