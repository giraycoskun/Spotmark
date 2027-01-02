import UIKit
import SwiftUI
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let inputModel = ShareInputModel()
    private var hasStartedLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(SpotmarkTheme.background)
        showShareView()
        startLoadingIfNeeded()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startLoadingIfNeeded()
    }

    private func startLoadingIfNeeded() {
        guard !hasStartedLoading else { return }
        hasStartedLoading = true
        loadSharedInput()
    }

    private func loadSharedInput() {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        var captions: [String] = []
        for item in items {
            if let text = item.attributedContentText?.string.trimmed, !text.isEmpty {
                captions.append(text)
            } else if let title = item.attributedTitle?.string.trimmed, !title.isEmpty {
                captions.append(title)
            }
        }
        let providers = items.flatMap { $0.attachments ?? [] }

        Task { [weak self] in
            var parts: [String] = []
            for provider in providers {
                var loadedURL = false
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let value = await Self.loadItem(provider, type: UTType.url.identifier) {
                    if let url = value as? URL {
                        parts.append(url.absoluteString)
                        loadedURL = true
                    } else if let url = value as? NSURL, let absolute = url.absoluteString {
                        parts.append(absolute)
                        loadedURL = true
                    } else if let text = value as? String, !text.trimmed.isEmpty {
                        parts.append(text)
                        loadedURL = true
                    } else if let data = value as? Data,
                              let text = String(data: data, encoding: .utf8),
                              !text.trimmed.isEmpty {
                        parts.append(text)
                        loadedURL = true
                    }
                }
                // A URL provider can advertise plain text too; asking it again can stall the
                // extension sheet, so only fall back to plain text when no URL was loaded.
                if !loadedURL, provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                   let value = await Self.loadItem(provider, type: UTType.plainText.identifier) {
                    if let text = value as? String, !text.trimmed.isEmpty {
                        parts.append(text)
                    } else if let text = value as? NSString {
                        let string = text as String
                        if !string.trimmed.isEmpty { parts.append(string) }
                    } else if let url = value as? URL {
                        parts.append(url.absoluteString)
                    }
                }
            }
            parts.append(contentsOf: captions)
            let combined = parts
                .map(\.trimmed)
                .filter { !$0.isEmpty }
                .reduce(into: [String]()) { result, value in
                    if !result.contains(value) { result.append(value) }
                }
                .joined(separator: "\n")
            await MainActor.run {
                self?.inputModel.inputText = combined
            }
        }
    }

    private static func loadItem(_ provider: NSItemProvider, type: String) async -> NSSecureCoding? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }

    @MainActor
    private func showShareView() {
        let store = SpotmarkStore()
        let root = ShareSaveView(
            model: inputModel,
            store: store,
            onCancel: { [weak self] in self?.finish() },
            onSaved: { [weak self] in self?.finish() }
        )
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = UIColor(SpotmarkTheme.background)
        addChild(host)
        view.addSubview(host.view)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
    }
}
