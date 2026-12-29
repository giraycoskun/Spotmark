import SwiftUI

struct RootView: View {
    let options: LaunchOptions
    @State private var selectedTab: RootTab

    init(options: LaunchOptions) {
        self.options = options
        _selectedTab = State(initialValue: options.tab)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            PlacesView(
                initialSearch: options.search,
                openPlaceName: options.openPlaceName,
                onOpenImport: { selectedTab = .importData }
            )
                .tabItem { Label("Places", systemImage: "mappin.and.ellipse") }
                .tag(RootTab.places)

            PlaceMapView(initialTag: options.mapTag, initialPlaceName: options.mapPlaceName)
                .tabItem { Label("Map", systemImage: "map") }
                .tag(RootTab.map)

            ImportView()
                .tabItem { Label("Import", systemImage: "square.and.arrow.down") }
                .tag(RootTab.importData)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "slider.horizontal.3") }
                .tag(RootTab.settings)
        }
        .tint(SpotmarkTheme.accent)
    }
}
