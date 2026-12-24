# DeskList (DayPlan)

A native macOS desktop application built with **Swift (SwiftUI + AppKit)** that turns high-level goals into a day-by-day roadmap and pins **today's interactive checklist** directly onto your macOS desktop.

---

## Core Concept

1. **Goal-to-Roadmap:** Enter a goal and timeframe (e.g., *"Cover Python in 30 days"*).
2. **AI Planning:** An integrated AI agent breaks the goal into a structured multi-day JSON roadmap saved locally.
3. **Desktop Checklist:** Only **today's tasks** appear in a frosted-glass widget pinned to your desktop wallpaper behind normal app windows, with interactive checkboxes and a menu bar controller.

---

## Project Skeleton

```text
DeskList/
├── .gitignore
├── README.md
├── build.sh                     # Compiles Swift sources into build/DayPlan.app
├── Resources/
│   └── Info.plist               # App bundle metadata (LSUIElement = true)
└── Sources/
    ├── DayPlanApp.swift         # @main entry point, MenuBarExtra, AppDelegate, onboarding trigger
    ├── DesktopWindow.swift      # Borderless DesktopWidgetPanel & NSVisualEffectView (.hudWindow)
    ├── PlanStore.swift          # Roadmap data models, UserDefaults settings, roadmap.json persistence
    ├── AIAgentService.swift     # Ollama (/api/chat) & OpenAI-compatible (/chat/completions) client
    ├── ContentView.swift        # Frosted-glass desktop checklist UI & day navigation
    ├── GoalCreatorSheet.swift   # Goal + timeframe input modal & offline sample fallback
    ├── SettingsSheet.swift      # AI provider configuration & connection tester
    └── OnboardingView.swift     # First-launch desktop overlay & launch-at-login modal
```

---

## Current Progress

### Completed
- [x] **Project & Bundle Setup:** Configured `Resources/Info.plist` and `build.sh` to compile a standalone `.app` bundle via `swiftc`.
- [x] **Desktop Overlay Window:** Implemented `DesktopWidgetPanel` (`NSPanel`) with `NSVisualEffectView` (`.hudWindow`), toggleable between **Pin to Desktop** (`CGWindowLevelForKey(.desktopIconWindow) + 1`) and **Float on Top** (`.floating`), plus draggable positioning and **Lock Position** from the menu bar.
- [x] **Onboarding & Launch at Login:** Added first-launch `OnboardingView` with `SMAppService.mainApp` registration.
- [x] **Data Models & Persistence:** Implemented `GoalRoadmap`, `PlanDay`, `PlanTask`, and `PlanStore` persisting to `~/Library/Application Support/DayPlan/roadmap.json`.
- [x] **AI Agent Integration:** Implemented `AIAgentService` supporting local **Ollama** (`http://localhost:11434/api/chat`, default `llama3.2`) and **OpenAI-compatible** endpoints (OpenAI, OpenRouter, Groq) with strict JSON parsing and an offline sample plan fallback.
- [x] **Build & Launch Verified:** Successfully compiled `build/DayPlan.app` and verified the running process.

### Next Steps
- [ ] Install/start Ollama (`ollama pull llama3.2`) or configure an OpenAI-compatible API key in **AI Provider Settings** to test live AI roadmap generation.
- [ ] Optional: Add GitHub remote (`git remote add origin <url> && git push -u origin main`).

---

## Build & Run

```bash
./build.sh
open build/DayPlan.app
```
