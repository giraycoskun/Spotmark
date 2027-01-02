import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: SpotmarkStore
    let options: LaunchOptions
    @State private var selectedTab: RootTab
    @State private var incomingShare: IncomingShare?

    init(options: LaunchOptions) {
        self.options = options
        _selectedTab = State(initialValue: options.tab)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            PlacesView(
                initialSearch: options.search,
                openPlaceName: options.openPlaceName,
                onOpenImport: { selectedTab = .importData },
                onIncomingLink: { text in incomingShare = IncomingShare(text: text) }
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
        .sheet(item: $incomingShare) { share in
            IncomingShareSheet(text: share.text) {
                incomingShare = nil
            }
            .environmentObject(store)
        }
        .onOpenURL { url in
            if let text = IncomingShareParser.text(from: url) {
                incomingShare = IncomingShare(text: text)
            }
        }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            guard let url = activity.webpageURL, let text = IncomingShareParser.text(from: url) else { return }
            incomingShare = IncomingShare(text: text)
        }
    }
}

private struct IncomingShareSheet: View {
    @EnvironmentObject private var store: SpotmarkStore
    @StateObject private var model: ShareInputModel
    let onFinish: () -> Void

    init(text: String, onFinish: @escaping () -> Void) {
        _model = StateObject(wrappedValue: ShareInputModel(inputText: text))
        self.onFinish = onFinish
    }

    var body: some View {
        ShareSaveView(model: model, store: store, onCancel: onFinish, onSaved: onFinish)
    }
}
