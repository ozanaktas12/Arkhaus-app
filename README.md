# Arkhaus iOS App (SwiftUI) — *ogrenme*

A community iOS app built with **SwiftUI** and a **Supabase** backend: event
discovery with **QR-based ticketing & check-in**, a server-side **points /
rewards** system, news, announcements & polls, profiles, and an in-app word
game — with role-based admin tools and full TR/EN localization.

> **Repo note:** The Xcode project folder is named `ogrenme`; the app
> concept/branding is **Arkhaus**.

---

## Screenshots

| Home | Events | News |
|---|---|---|
| ![Home](screenshots/arkhaus_home.png) | ![Events](screenshots/arkhaus_events.png) | ![News](screenshots/arkhaus_news.png) |

| Profile | Settings | Word Quiz |
|---|---|---|
| ![Profile](screenshots/arkhaus_profile.png) | ![Settings](screenshots/arkhaus_settings.png) | ![Word Quiz](screenshots/arkhaus_wordquiz.png) |

---

## Features

- **Events** — browse events, add to calendar (EventKit), cover images
  (PhotosUI); admins create and manage events.
- **QR event check-in** — users register for an event and receive a **QR
  ticket** (generated with CoreImage); admins **scan it by camera**
  (AVFoundation) to approve attendance. Registrations move through
  `pending → approved / rejected` and are stored in Supabase
  (`event_registrations`).
- **Points & rewards** — a server-side points system via Supabase **RPC +
  database triggers**: daily-login, session, daily-game, and event-attendance
  rewards.
- **News** — article feed backed by Supabase.
- **Announcements & polls** — created by admins, secured with **Row-Level
  Security**; users vote once per poll.
- **Profile & account** — profile editing and full **account deletion**
  (Supabase SQL flow).
- **Word Quiz mini-game** — an in-app vocabulary game (SpriteKit + SwiftUI).
- **Notifications** — in-app / local notifications (`UserNotifications`), with
  the APNs remote-push layer scaffolded.
- **Localization** — full **Turkish / English** support.
- **Role-based admin** — admin panel for announcements and user roles.

---

## Tech stack

- **Language / UI:** Swift, SwiftUI, SpriteKit
- **Backend:** Supabase (Auth, PostgreSQL, Row-Level Security, RPC, triggers,
  Storage)
- **Apple frameworks:** CoreImage (QR generation), AVFoundation (QR scanning),
  EventKit, PhotosUI, UserNotifications
- **Dependencies:** Swift Package Manager (`supabase-swift`)
- **Config:** environment values injected via `.xcconfig` → `Info.plist`

---

## Architecture

```
ogrenme/
├── Core/            # SupabaseManager (client, auth/session)
├── Services/        # Auth, Profile, EventRegistration, Points
├── Models/          # Codable domain models (Profile, …)
├── News/            # Article model + service + view
├── Notifications/   # NotificationManager, PushTokenManager
├── mini_game/       # Word Quiz game (ViewModel, Views, questions JSON)
├── Config/          # Development.xcconfig (not committed)
└── *.swift          # Feature screens (Events, Announcements, Admin, Profile…)
supabase_*.sql       # Schema & RLS: events, registrations, polls, points
```

Modular feature files with a dedicated **Services** layer over a single
`SupabaseManager`; a small design system (`DesignSystem.swift`) keeps the UI
consistent.

---

## Getting started

1. Clone the repo and open `ogrenme.xcodeproj` in Xcode.
2. Create your own **Supabase** project and run the `supabase_*.sql` scripts
   (events, `event_registrations`, polls/announcements, points system, storage
   policies, account deletion).
3. Add `ogrenme/Config/Development.xcconfig` with your keys (this file is
   git-ignored):
   ```
   SUPABASE_URL = https://YOUR-PROJECT.supabase.co
   SUPABASE_ANON_KEY = your-anon-key
   ```
4. Build & run on iOS 16+ (QR camera scanning needs a real device).

---

## Author

**Ozan Aktaş** — Software Engineering student & developer.
Built as the ArkHaus community app.
