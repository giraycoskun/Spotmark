import SwiftUI
import UIKit

@main
struct SpotmarkApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = SpotmarkStore.shared
    private let options: LaunchOptions

    init() {
        let options = LaunchOptions.current
        self.options = options
        Self.configureAppearance()

        let store = SpotmarkStore.shared
        if options.reset {
            store.resetAll()
        }
        if options.seedSample {
            let files = SampleLibrary.bundledFiles(includeEdgeCases: options.seedEdgeCases)
            let batch = TakeoutImporter.buildBatch(files: files, sourceOverride: .sample)
            if !batch.places.isEmpty {
                _ = store.importBatch(batch)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(options: options)
                .environmentObject(store)
                .preferredColorScheme(.light)
                .tint(SpotmarkTheme.accent)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        // The share extension writes to the same App Group file.
                        store.reload()
                    }
                }
        }
    }

    private static func configureAppearance() {
        let background = UIColor(SpotmarkTheme.background)
        let surface = UIColor(SpotmarkTheme.surface)
        let ink = UIColor(SpotmarkTheme.ink)
        let secondary = UIColor(SpotmarkTheme.secondaryInk)
        let hairline = UIColor(SpotmarkTheme.hairline)
        let accent = UIColor(SpotmarkTheme.accent)

        let navigation = UINavigationBarAppearance()
        navigation.configureWithOpaqueBackground()
        navigation.backgroundColor = background
        navigation.shadowColor = .clear
        navigation.titleTextAttributes = [.foregroundColor: ink]
        navigation.largeTitleTextAttributes = [.foregroundColor: ink]
        UINavigationBar.appearance().standardAppearance = navigation
        UINavigationBar.appearance().scrollEdgeAppearance = navigation
        UINavigationBar.appearance().compactAppearance = navigation
        UINavigationBar.appearance().tintColor = accent

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = surface
        tab.shadowColor = hairline
        tab.stackedLayoutAppearance.selected.iconColor = accent
        tab.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: accent]
        tab.stackedLayoutAppearance.normal.iconColor = secondary
        tab.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: secondary]
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }
}
