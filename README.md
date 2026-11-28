# Shot

**Keep what matters.**

Shot is a local-first screenshot management app for Android and iOS, built with Flutter.

The goal is simple: make screenshot cleanup faster and more deliberate. Instead of manually selecting hundreds of screenshots, users can review them one at a time using intuitive swipe gestures.

## Project Status

**Early development — foundation and core data/reconciliation infrastructure.**

The current implementation includes the Flutter application foundation, local database layer, review-state models, media library services, permission handling, and deletion reconciliation logic.

The complete screenshot-review experience is still under development.

## Product Vision

Shot is designed around a simple interaction model:

- **Swipe right:** Keep a screenshot.
- **Swipe left:** Mark a screenshot for deletion.
- **Undo:** Reverse a recent review action.
- **Review deletions:** Inspect screenshots marked for deletion before proceeding.
- **Confirm deletion:** Explicitly approve batch deletion.
- **Completion summary:** See the outcome of a cleanup session.

Deletion is deliberately non-destructive until the user confirms it.

## Design Philosophy

Shot follows a minimal, editorial visual direction.

| Element | Design choice |
|---|---|
| Background | Warm off-white `#F7F5F0` |
| Primary text | Near-black `#171717` |
| Accent | Muted olive `#71816A` |
| Headings | Libre Baskerville |
| Interface | Inter |

The interface prioritizes clarity, restraint, and usability.

## Tech Stack

- **Framework:** Flutter
- **Language:** Dart
- **Database:** SQLite through Drift
- **State management:** Riverpod (planned application-wide integration)
- **Navigation:** GoRouter
- **Media access:** photo_manager
- **Code generation:** build_runner and Drift

The application is designed to operate locally, without requiring user accounts, a backend, or cloud synchronization.

## Architecture

The project follows a layered architecture:

```text
lib/
├── main.dart
│
├── app/
│   ├── app.dart
│   ├── router.dart
│   └── theme/
│       ├── colors.dart
│       ├── theme.dart
│       └── typography.dart
│
├── data/
│   ├── database/
│   │   ├── app_database.dart
│   │   ├── daos/
│   │   └── tables/
│   └── repositories/
│
├── domain/
│   ├── models/
│   └── repositories/
│
└── services/
    ├── media_library_service.dart
    ├── permission_service.dart
    └── reconciliation_service.dart
```

### Architectural responsibilities

- **App:** Application initialization, navigation, and visual theming.
- **Data:** Local persistence, database access, and repository implementations.
- **Domain:** Core models, review states, and repository contracts.
- **Services:** Device media access, permissions, and deletion reconciliation.

## Getting Started

### Prerequisites

- Flutter SDK
- Dart SDK (included with Flutter)
- Android Studio or an Android device/emulator
- Git

### Clone the repository

```bash
git clone https://github.com/Pbaba/Shot.git
cd Shot
```

### Install dependencies

```bash
flutter pub get
```

### Run the application

```bash
flutter run
```

### Run static analysis

```bash
flutter analyze
```

### Run tests

```bash
flutter test
```

## Testing

The current automated test suite includes unit tests for deletion reconciliation.

The reconciliation service handles outcomes such as:

- Confirmed deletion
- Already-missing media
- Inconclusive media lookups
- Inaccessible media
- Assets that remain after a deletion attempt

All current automated tests pass.

Physical-device validation is still required, particularly for platform-specific media permissions and deletion behavior.

## Roadmap

- [x] Flutter project foundation
- [x] Initial application theme and typography
- [x] Local database foundation using Drift
- [x] Review-state models
- [x] Media library and permission service foundations
- [x] Deletion reconciliation service
- [x] Initial reconciliation unit tests
- [ ] Screenshot discovery and filtering
- [ ] Screenshot review interface
- [ ] Swipe gestures and undo
- [ ] Deletion review screen
- [ ] Confirmed batch deletion
- [ ] Cleanup completion summary
- [ ] Android device validation
- [ ] iOS device validation
- [ ] Initial release

## Development

Shot is currently under active development.

Contributions, bug reports, and suggestions are welcome as the project evolves.

---

**Shot — Keep what matters.**