# Frontend Development



## Overview

The frontend is a native macOS application built with **Swift 6.2** and **SwiftUI**. It renders as a notch overlay that seamlessly integrates with the Mac's display notch, providing a unique AI assistant experience.

## Technology Stack

| Component | Technology |
|-----------|-----------|
| Language | Swift 6.2 (strict concurrency) |
| UI Framework | SwiftUI |
| Window Management | AppKit (NSWindow) |
| Architecture | MVVM |
| State Management | Combine + ObservableObject |
| Networking | URLSession + SSE |
| Auto-Update | Sparkle 2.7+ |
| Build System | Swift Package Manager + Xcode |

## Project Structure

```
Sources/JarvisOS/
├── JarvisOSApp.swift              # @main entry point
├── AppDelegate.swift              # NSApplicationDelegate — lifecycle, bridges
├── NotchWindow.swift              # Custom NSWindow (overlay, click-through)
├── NotchView.swift                # Root SwiftUI view inside the notch
├── NotchViewModel.swift           # Notch state machine
├── NotchShape.swift               # Custom Shape for notch clipping
├── NotificationNames.swift        # Notification name constants
├── JarvisOS.entitlements           # App sandbox + permissions
│
├── DesignSystem/                  # Design tokens and system
│   ├── JarvisColors.swift         # Color palette (light/dark)
│   ├── JarvisTypography.swift     # Font styles and sizes
│   ├── JarvisSpacing.swift        # Spacing units
│   ├── JarvisAnimation.swift      # Animation curves and durations
│   └── JarvisModifiers.swift      # ViewModifier extensions
│
├── Views/                         # SwiftUI Views
│   ├── Chat/                      # Message list, bubbles, input field
│   ├── Components/                # Reusable UI components
│   ├── Effects/                   # Glow, particles, shimmer effects
│   ├── Header/                    # Notch header bar
│   ├── History/                   # Conversation history sidebar
│   ├── Onboarding/                # First-launch setup wizard
│   ├── QuickActions/              # Quick actions panel
│   ├── Settings/                  # Settings panel
│   └── Voice/                     # Voice input interface
│
├── ViewModels/
│   └── ChatViewModel.swift        # Chat state, streaming, HITL, SSE
│
├── Services/
│   ├── BackendConfig.swift        # Backend URL + port config
│   ├── BackendManager.swift       # Backend process lifecycle (start/stop)
│   ├── BackendService.swift       # HTTP + SSE client for backend API
│   ├── StreamingService.swift     # SSE event parser
│   ├── DisplayService.swift       # Screen detection, multi-display
│   ├── FeedbackService.swift      # Haptic/visual feedback
│   ├── NotificationService.swift  # macOS notifications
│   └── PermissionService.swift    # Permission requests
│
├── Managers/
│   ├── SettingsManager.swift      # UserDefaults-backed settings
│   └── KeyboardShortcutManager.swift  # Global keyboard shortcuts
│
├── Models/
│   ├── ConversationModel.swift    # Conversation + Message data
│   ├── DocumentModel.swift        # File/document references
│   └── SettingsModel.swift        # Settings data model
│
└── Resources/
    └── Info.plist                 # App metadata + permissions
```

## Core Concepts

### Notch Window System

JARVIS uses a custom `NSWindow` subclass (`NotchWindow`) that:

- Renders as a borderless overlay at the top of the screen
- Aligns precisely with the Mac's physical notch
- Supports click-through in collapsed state
- Becomes key window when expanded
- Follows the cursor across multiple displays

### State Machine

The `NotchViewModel` manages four states:

| State | Description | Interaction |
|-------|-------------|-------------|
| `closed` | Minimal notch — idle | Hover to peek, ⌥Space to open |
| `open` | Expanded header visible | Click to expand, type to chat |
| `expanded` | Full chat interface | Full keyboard input, scrollable |
| `working` | AI processing indicator | Animated progress, HITL prompts |

### MVVM Architecture

```
┌──────────┐    binds    ┌──────────────┐    calls    ┌──────────────┐
│   View   │◄───────────►│  ViewModel   │────────────►│   Service    │
│ (SwiftUI)│             │(@Observable) │             │ (API Client) │
└──────────┘             └──────────────┘             └──────────────┘
```

- **Views** — Pure SwiftUI, no business logic
- **ViewModels** — State + behavior, `@Observable` / `ObservableObject`
- **Services** — Network calls, system interactions
- **Managers** — Singleton services (settings, shortcuts)

### Streaming Bridge

The `AppDelegate` bridges `ChatViewModel` → `NotchViewModel` using Combine:

1. `ChatViewModel.isStreaming` → `NotchViewModel.isAIProcessing`
2. `ChatViewModel.streamingContent` → Working state text ticker
3. `ChatViewModel.activePhases` → Working state phase indicator
4. `ChatViewModel.pendingHITLRequests` → Working state HITL overlay
5. `ChatViewModel.connectionState` → Breathing glow indicator

## Development Workflow

### Building

```bash
# Via Xcode
open JarvisOS.xcodeproj
# ⌘R to build and run

# Via SPM
swift build

# Via Make
make build     # Debug
make release   # Release
```

### Design System

Use the design system tokens instead of hardcoded values:

```swift
// Colors
Text("Hello").foregroundColor(JarvisColors.primary)

// Typography
Text("Title").font(JarvisTypography.headline)

// Spacing
VStack(spacing: JarvisSpacing.medium) { ... }

// Animations
withAnimation(JarvisAnimation.spring) { ... }
```

### Adding a New View

1. Create the view in the appropriate `Views/` subfolder
2. Use design system tokens for styling
3. Connect to the relevant ViewModel
4. If the view needs backend data, add methods to `BackendService`

### Adding a New Service

1. Create a new file in `Services/`
2. Use `async/await` for all asynchronous work
3. Mark `@MainActor` if the service updates UI state
4. Register in `AppDelegate` if it needs lifecycle management

### Concurrency

Swift 6.2 strict concurrency is enabled. Follow these rules:

- Use `@MainActor` for all UI-related classes
- Use `Sendable` conformance for data passed across isolation boundaries
- Prefer `async/await` over callbacks
- Use `Task { }` for fire-and-forget async work
- Use `Combine` for reactive state observation (bridging to existing patterns)

## Key Files to Understand

| File | Why It Matters |
|------|----------------|
| `AppDelegate.swift` | The nervous system — wires everything together |
| `NotchViewModel.swift` | Controls all notch state transitions |
| `ChatViewModel.swift` | Manages chat, streaming, HITL, conversations |
| `BackendManager.swift` | Starts/stops the Python backend process |
| `BackendService.swift` | All HTTP + SSE communication with backend |
| `NotchWindow.swift` | Window rendering, click-through, key input |

## Bundle Structure

The final `.app` bundle includes the Python backend:

```
JARVIS.app/
├── Contents/
│   ├── MacOS/
│   │   └── JarvisOS              # Swift executable
│   ├── Resources/
│   │   └── Backend/              # Python backend (rsync'd)
│   │       ├── jarvis/
│   │       ├── skills/
│   │       ├── pyproject.toml
│   │       └── startup.sh
│   └── Info.plist
```

The Swift app launches the backend as a subprocess using `BackendManager`.
