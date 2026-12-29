import Foundation

enum RootTab: String, Hashable {
    case places
    case map
    case importData = "import"
    case settings
}

struct LaunchOptions {
    var tab: RootTab = .places
    var reset: Bool = false
    var seedSample: Bool = false
    var seedEdgeCases: Bool = false
    var search: String?
    var openPlaceName: String?
    var mapTag: String?
    var mapPlaceName: String?

    static var current: LaunchOptions { LaunchOptions(arguments: ProcessInfo.processInfo.arguments) }

    init(arguments: [String]) {
        reset = arguments.contains("--uitesting-reset")
        seedSample = arguments.contains("--seed-sample")
        seedEdgeCases = arguments.contains("--seed-edge-cases")
        if let index = arguments.firstIndex(of: "--tab"), index + 1 < arguments.count,
           let value = RootTab(rawValue: arguments[index + 1]) {
            tab = value
        }
        if let index = arguments.firstIndex(of: "--search"), index + 1 < arguments.count {
            search = arguments[index + 1]
        }
        if let index = arguments.firstIndex(of: "--open-place"), index + 1 < arguments.count {
            openPlaceName = arguments[index + 1]
        }
        if let index = arguments.firstIndex(of: "--map-tag"), index + 1 < arguments.count {
            mapTag = arguments[index + 1]
        }
        if let index = arguments.firstIndex(of: "--map-place"), index + 1 < arguments.count {
            mapPlaceName = arguments[index + 1]
        }
    }
}
