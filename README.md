

# Arkhaus iOS App (SwiftUI) — *ogrenme*

An iOS community app prototype built with **SwiftUI**. The project focuses on a clean UI, modular feature screens, and real-world integrations (auth, backend, push notifications, localization).

> **Repo note:** The Xcode project folder name is `ogrenme`, while the app concept/branding is **Arkhaus**.

---

## Screenshots

| Home | Events | News |
|---|---|---|
| ![Home](screenshots/arkhaus_home.png) | ![Events](screenshots/arkhaus_events.png) | ![News](screenshots/arkhaus_news.png) |

| Profile | Settings | About |
|---|---|---|
| ![Profile](screenshots/arkhaus_profile.png) | ![Settings](screenshots/arkhaus_settings.png) | ![About](screenshots/arkhaus_about.png) |

| Word Quiz |
|---|
| ![Word Quiz](screenshots/arkhaus_wordquiz.png) |

---

## What’s inside

### Core product features
- **Home feed**: entry point to key modules and community content.
- **Events**: event discovery / listing UI.
- **News**: dedicated news module (model + service + SwiftUI views).
- **Profile**: user profile UI and related data handling.
- **Settings**: app settings screen + preferences UX.
- **About**: brand/community info screen.
- **Mini-game (Word Quiz)**: a lightweight in-app game module.

### Engineering highlights (what this repo demonstrates)
- **SwiftUI-first architecture** with reusable UI components.
- **Service layer pattern** for backend/data operations.
- **Authentication integration** (Google Sign-In flow in app).
- **Supabase integration** (client-side backend usage for auth/data).
- **Push notification plumbing** (client-side token handling and app hooks).
- **Localization (TR/EN)** using `Localizable.strings`.
- **Config separation** via `.xcconfig` (environment-style configuration).
- **Swift Package Manager** dependency management.

---

## Tech Stack
- **Swift**, **SwiftUI**
- **Supabase** (Auth + Database)
- **GoogleSignIn**
- **APNs** (client-side handling)
- **Swift Package Manager (SPM)**

---

## Project Structure (high-level)

> Exact folder names may vary, but the code is organized by feature + shared core utilities.

- `Core/` — app-wide managers (e.g., backend manager)
- `Services/` — network/backend services (auth, profile, etc.)
- `Models/` — app models
- `News/` — news feature (models/services/views)
- `Notifications/` — push notification related code
- `mini_game/` — word quiz module
- `Config/` — build configuration (xcconfig)
- `tr.lproj/` / `en.lproj/` — localization resources

---

## Getting Started

### Requirements
- Xcode (recommended: latest stable)
- iOS Simulator or a physical device

### Run
1. Open `ogrenme.xcodeproj` in Xcode
2. Resolve Swift package dependencies (Xcode will prompt if needed)
3. Select a simulator/device
4. `⌘R` to run

---

## Configuration Notes
This project is structured to support external services (Supabase, Google Sign-In, push notifications). If you want to run it with your own backend credentials:
- Prefer setting values through **`.xcconfig`** / build settings.
- Avoid committing secrets to the repo.

---

## Why this project matters (skills snapshot)
This repository showcases:
- Building a **multi-screen SwiftUI app** with consistent UI/UX
- Integrating **real services** (auth + backend) instead of mock-only apps
- Keeping code maintainable with **feature separation** and a **service layer**
- Handling app concerns like **localization** and **notifications**

---

## Roadmap (nice next steps)
- UI polish & accessibility pass
- Cleaner environment configuration (Debug/Release)
- Expanded event interactions (RSVP, filtering)
- Improved news pipeline (caching, pagination)

---

## License
Personal / educational project.