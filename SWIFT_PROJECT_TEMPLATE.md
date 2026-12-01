# SwiftUI Project Template

A reusable structure and set of conventions based on **JellyPlayerSwift**.
It is a feature-first MVVM layout for SwiftUI apps (iOS 18+, Swift Concurrency, `@Observable`).

Replace `AppName` with your project name.

---

## 1. Folder Structure

```
AppName/
├── AppName.xcodeproj
├── AppName/
│   ├── AppNameApp.swift            # @main entry; starts long-lived singletons
│   ├── ContentView.swift           # Root view; injects environment (theme, locale, etc.)
│   ├── Info.plist
│   ├── Assets.xcassets
│   │
│   ├── Features/                   # One folder per feature / screen group
│   │   └── <FeatureName>/
│   │       ├── Models/             # Codable DTOs, enums, value types
│   │       ├── Services/           # Feature-specific data access / logic
│   │       ├── ViewModels/         # <ViewName>-ViewModel.swift
│   │       └── Views/
│   │           ├── <Screen>View.swift
│   │           └── UI/             # Small subviews used only by this feature
│   │
│   ├── Services/                   # App-wide services (networking, playback, cache, ...)
│   ├── UI/                         # Reusable design-system components (buttons, text styles, ...)
│   ├── Extensions/                 # <Type>-<Purpose>.swift
│   ├── Storage/
│   │   ├── Keys.swift              # UserDefaults / Keychain keys
│   │   └── Constants.swift         # Layout + config constants
│   └── Localization/
│       └── Localizable.xcstrings   # String Catalog
│
├── AppNameTests/                   # Swift Testing (`import Testing`)
├── AppNameUITests/
├── Images/                         # README screenshots / icon
├── .gitignore
├── LICENSE
└── README.md
```

### Typical features (adapt as needed)

| Folder           | Purpose                                         |
|------------------|-------------------------------------------------|
| `Authentication` | Login / server setup                            |
| `Availability`   | Offline / not-configured fallback screens       |
| `Tabs`           | Root `TabView` (`TabsScreen.swift`)             |
| `Home`           | Landing screen                                  |
| `Search`         | Global search                                   |
| `Settings`       | Theme, language and preference services + view  |
| `<Domain>`       | One per domain entity (e.g. Albums, Songs)      |

**Rule of thumb:** if only one feature uses it, it goes in that feature's folder. If two or more use it, move it to the top-level `Services/`, `UI/` or `Extensions/`.

---

## 2. Naming Conventions

| Kind               | Pattern                         | Example                              |
|--------------------|---------------------------------|--------------------------------------|
| Screen view        | `<Name>View.swift`              | `GenresView.swift`                   |
| Root/tab container | `<Name>Screen.swift`            | `TabsScreen.swift`                   |
| View model         | `<Name>View-ViewModel.swift`    | `GenresView-ViewModel.swift`         |
| Feature subview    | `Views/UI/<Name>.swift`         | `AlbumCard.swift`, `SongRow.swift`   |
| Service            | `<Name>Service.swift`           | `GenresService.swift`                |
| Model              | `<Entity>.swift`                | `Genre.swift`                        |
| Extension          | `<Type>-<Purpose>.swift`        | `UIImage-DominantColor.swift`        |

---

## 3. Code Templates

### 3.1 App entry

```swift
import SwiftUI

@main
struct AppNameApp: App {
    init() {
        // Start long-lived services that must exist before any view
        // e.g. AnalyticsService.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

### 3.2 Root view (environment injection)

```swift
import SwiftUI

struct ContentView: View {
    @State private var themeService = ThemeService()
    @State private var languageService = LanguageService()

    var body: some View {
        TabsScreen()
            .id(languageService.selectedLanguage)          // force refresh on language change
            .preferredColorScheme(themeService.colorScheme)
            .tint(themeService.accentColor)
            .environment(themeService)
            .environment(languageService)
            .environment(\.locale, Locale(identifier: languageService.selectedLanguage.rawValue))
            .task {
                await LibraryService.shared.loadAll()
            }
    }
}

#Preview {
    ContentView()
}
```

### 3.3 Model

```swift
import Foundation

struct ItemResponse: Codable {
    let items: [Item]
}

struct Item: Codable, Identifiable, Hashable {
    let id: String
    let name: String
}
```

> If the API uses PascalCase keys (`Id`, `Name`), add a `CodingKeys` enum
> rather than using PascalCase property names. This keeps Swift style consistent.

### 3.4 Service

```swift
import Foundation

final class ItemsService {
    static let shared = ItemsService()
    private init() {}

    private let api = APIService.shared

    func fetchItems() async throws -> [Item] {
        let data = try await api.get("Items", query: [
            URLQueryItem(name: "SortBy", value: "Name")
        ])
        return try JSONDecoder().decode(ItemResponse.self, from: data).items
    }
}
```

### 3.5 ViewModel (nested in its view)

```swift
import SwiftUI

extension ItemsView {
    @Observable
    final class ViewModel {
        enum State: Equatable {
            case loading
            case failed(String)
            case loaded
        }

        private(set) var items: [Item] = []
        private(set) var state: State = .loading
        var filterText = ""

        private let service: ItemsService

        init(service: ItemsService = .shared) {
            self.service = service
        }

        var filteredItems: [Item] {
            filterText.isEmpty ? items : items.filter {
                $0.name.localizedCaseInsensitiveContains(filterText)
            }
        }

        func load() async {
            state = .loading
            do {
                items = try await service.fetchItems()
                state = .loaded
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }
}
```

### 3.6 View

```swift
import SwiftUI

struct ItemsView: View {
    @State private var viewModel = ViewModel()

    var body: some View {
        AsyncView(isLoading: viewModel.state == .loading) {
            List(viewModel.filteredItems) { item in
                NavigationLink(value: item) {
                    Headline(item.name)
                }
                .accessibilityLabel("Item: \(item.name)")
            }
            .navigationTitle("Items")
            .searchable(text: $viewModel.filterText, prompt: "Search...")
        }
        .task { await viewModel.load() }
    }
}

#Preview {
    NavigationStack { ItemsView() }
}
```

### 3.7 Reusable UI component (`UI/`)

```swift
import SwiftUI

struct AsyncView<Content: View>: View {
    var isLoading: Bool
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if isLoading {
                ProgressView().accessibilityLabel("Loading...")
            } else {
                content.transition(.opacity)
            }
        }
        .animation(.default, value: isLoading)
    }
}

struct Heading: View {
    private let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text).font(.title).fontWeight(.bold)
    }
}
```

Suggested starter set: `AsyncView`, `Heading`, `Headline`, `Subheadline`, `Title`,
`IconButton`, `InputField`, `Cover` (async image), `StretchableHeader`.

### 3.8 Settings-backed service

```swift
import SwiftUI

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
}

@Observable
final class ThemeService {
    var mode: ThemeMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: StorageKey.themeMode) }
    }

    init() {
        let raw = UserDefaults.standard.string(forKey: StorageKey.themeMode)
        mode = raw.flatMap(ThemeMode.init) ?? .system
    }

    var colorScheme: ColorScheme? {
        switch mode {
        case .system: nil
        case .light:  .light
        case .dark:   .dark
        }
    }
}
```

### 3.9 Storage

```swift
// Storage/Keys.swift
enum StorageKey {
    static let serverURL   = "serverUrl"
    static let accessToken = "accessToken"   // ⚠️ prefer Keychain for secrets
    static let themeMode   = "mode"
    static let language    = "language"
}

// Storage/Constants.swift
import CoreGraphics

enum Layout {
    static let miniPlayerPadding: CGFloat = 90
    static let iPhonePadding: CGFloat = 45
}
```

### 3.10 Extensions

```swift
// Extensions/Notification-ItemFinished.swift
import Foundation

extension Notification.Name {
    static let itemFinished = Notification.Name("itemFinished")
}
```

### 3.11 Tests (Swift Testing)

```swift
import Testing
@testable import AppName

struct ItemsViewModelTests {
    @Test func filtersByName() async throws {
        let vm = ItemsView.ViewModel()
        // arrange, act
        #expect(vm.filteredItems.isEmpty)
    }
}
```

---

## 4. Architecture Rules

1. **Views** handle layout only. They own their ViewModel with `@State private var viewModel = ViewModel()`.
2. **ViewModels** are `@Observable` classes nested as `extension <View> { class ViewModel }`. They hold UI state and call services.
3. **Services** handle I/O and business logic. Use a `static let shared` singleton for app-wide state (playback, library cache, network monitor) and plain instances for stateless API wrappers. Inject them through `init` so they can be tested.
4. **Shared state** goes in a singleton service. ViewModels expose it through computed properties (`var genres: [Genre] { LibraryService.shared.genres }`).
5. **Async**: use `async/await` and `.task {}`. Avoid `DispatchQueue.main.async` in new code; use `@MainActor` instead.
6. **Localization**: every user-facing string goes through `LocalizedStringKey` / the String Catalog.
7. **Accessibility**: give every interactive row or button an `.accessibilityLabel`.
8. **Previews**: every view file ends with `#Preview`.

---

## 5. Lessons from JellyPlayerSwift (apply in new projects)

- **Pick one observation system.** The project mixes `ObservableObject`/`@Published` (`ThemeService`, `NetworkService`) with `@Observable`. Use `@Observable` everywhere on iOS 17+.
- **Use typed errors.** Make an `enum AppError: LocalizedError` instead of `extension String: @retroactive Error`.
- **Don't fail silently.** Services that return `[]` when decoding fails (`try?`) hide bugs. Use `throws`, or at least log the error.
- **Keep secrets out of UserDefaults.** Store access tokens in the Keychain.
- **Namespace your globals.** Put keys and constants in `enum StorageKey` / `enum Layout` instead of top-level `let`s.
- **Use Swift naming for model properties** (`id`, `name`), with `CodingKeys` to map API keys.
- **Remove debug `print`s** before committing (e.g. in `AsyncView`), or use `os.Logger`.
- **Use a consistent file header**, or remove the Xcode header entirely.

---

## 6. Project Setup Checklist

- [ ] Create Xcode project (SwiftUI, Swift Testing), deployment target iOS 18+
- [ ] Create folders: `Features/`, `Services/`, `UI/`, `Extensions/`, `Storage/`, `Localization/`
- [ ] Add `Localizable.xcstrings`
- [ ] Add `Keys.swift`, `Constants.swift`
- [ ] Add base UI components (`AsyncView`, text styles, buttons)
- [ ] Add `ThemeService` + `LanguageService` under `Features/Settings/Services`
- [ ] Add `NetworkService` (NWPathMonitor) and `Availability` fallback views
- [ ] Configure `Info.plist` (background modes, usage descriptions)
- [ ] Add SPM dependencies (e.g. Kingfisher for image caching, the API SDK)
- [ ] Add `.gitignore` (include `.DS_Store`, `xcuserdata/`, `DerivedData/`)
- [ ] Write README with screenshots in `Images/`
