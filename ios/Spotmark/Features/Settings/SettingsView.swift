import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: SpotmarkStore

    @AppStorage(SmartSuggestions.enabledDefaultsKey) private var aiEnabled = false
    @AppStorage(SmartSuggestions.endpointDefaultsKey) private var aiEndpoint = SmartSuggestions.defaultEndpoint
    @AppStorage(SmartSuggestions.modelDefaultsKey) private var aiModel = SmartSuggestions.defaultModel

    @State private var apiKey = ""
    @State private var didLoadKey = false
    @State private var newListName = ""
    @State private var editingCategory: Category?
    @State private var showResetConfirm = false

    private var sortedCategories: [Category] {
        store.catalog.categories
    }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        NavigationStack {
            ZStack {
                SpotmarkTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        smartCard
                        listsCard
                        dataCard
                        aboutCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 34)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editingCategory) { category in
                NavigationStack {
                    CategoryEditorView(category: category)
                }
                .environmentObject(store)
            }
            .confirmationDialog(
                "Reset Spotmark?",
                isPresented: $showResetConfirm,
                titleVisibility: .visible
            ) {
                Button("Reset everything", role: .destructive) {
                    store.resetAll()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes all places and custom lists on this device and restores the starter lists. It cannot be undone. Google Maps and Takeout files are not changed.")
            }
            .onAppear {
                if !didLoadKey {
                    apiKey = APIKeyStore.read()
                    didLoadKey = true
                }
            }
            .onChange(of: apiKey) { _, newValue in
                guard didLoadKey else { return }
                APIKeyStore.write(newValue.trimmed)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Settings")
                .font(.system(size: 29, weight: .bold, design: .rounded))
                .foregroundStyle(SpotmarkTheme.ink)
            Text("Local-first controls, optional AI, and your lists.")
                .font(.subheadline)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
        }
    }

    private var smartCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            SpotmarkSectionLabel(text: "Smart categories (optional)")
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.headline)
                    .foregroundStyle(SpotmarkTheme.teal)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Suggest lists with AI")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SpotmarkTheme.ink)
                    Text("Adds a “Suggest lists with AI” button in Edit place. Off by default; every core feature works without it.")
                        .font(.footnote)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Toggle("", isOn: $aiEnabled)
                    .labelsHidden()
                    .tint(SpotmarkTheme.accent)
                    .accessibilityLabel("Enable smart suggestions")
                    .accessibilityIdentifier("settings.ai.enabled")
            }

            if aiEnabled {
                VStack(alignment: .leading, spacing: 11) {
                    settingField("Provider", text: .constant("OpenAI-compatible · /chat/completions"), isLocked: true)
                    settingField("Base URL", text: $aiEndpoint, placeholder: "https://api.openai.com/v1", keyboard: .URL, identifier: "settings.ai.endpoint")
                    settingField("Model", text: $aiModel, placeholder: "gpt-4o-mini", identifier: "settings.ai.model")
                    VStack(alignment: .leading, spacing: 5) {
                        Text("API key")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SpotmarkTheme.secondaryInk)
                        SecureField("Required for OpenAI; optional for local servers", text: $apiKey)
                            .font(.subheadline)
                            .foregroundStyle(SpotmarkTheme.ink)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .formFieldBackground()
                            .accessibilityIdentifier("settings.ai.key")
                    }
                    Text("Stored in the iOS Keychain on this device and sent only to the endpoint above when you tap Suggest. The default OpenAI model needs a paid OpenAI API key; any compatible endpoint works, including a local server where the key can be empty. Smart suggestions were not exercised with a live paid key in this MVP build.")
                        .font(.caption)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            } else {
                Text("To use OpenAI, add a paid API key, base URL https://api.openai.com/v1 and a model such as gpt-4o-mini. For a local server, use its /v1 base URL with an empty key. Without this setup the Suggest button stays hidden and nothing is sent anywhere.")
                    .font(.caption)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spotmarkCard(cornerRadius: 20)
    }

    private func settingField(
        _ label: String,
        text: Binding<String>,
        placeholder: String = "",
        keyboard: UIKeyboardType = .default,
        identifier: String = "",
        isLocked: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(SpotmarkTheme.secondaryInk)
            TextField(placeholder, text: text)
                .font(.subheadline)
                .foregroundStyle(isLocked ? SpotmarkTheme.secondaryInk : SpotmarkTheme.ink)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(isLocked)
                .formFieldBackground()
                .accessibilityIdentifier(identifier)
        }
    }

    private var listsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SpotmarkSectionLabel(text: "Lists & colors")
            Text("Tap a list to rename it or change its color. Deleting a list removes it from places but keeps the places themselves.")
                .font(.footnote)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            if sortedCategories.isEmpty {
                Text("No lists yet. Create one below.")
                    .font(.footnote)
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
            } else {
                VStack(spacing: 0) {
                    ForEach(sortedCategories) { category in
                        Button {
                            editingCategory = category
                        } label: {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(category.color)
                                    .frame(width: 14, height: 14)
                                Text(category.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(SpotmarkTheme.ink)
                                    .lineLimit(1)
                                Spacer(minLength: 6)
                                Text("\(placeCount(for: category))")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(SpotmarkTheme.secondaryInk)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(SpotmarkTheme.tertiaryInk)
                            }
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("settings.list.\(category.name)")
                        if category.id != sortedCategories.last?.id {
                            Divider().overlay(SpotmarkTheme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 13)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(SpotmarkTheme.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(SpotmarkTheme.hairline, lineWidth: 1)
                        )
                )
            }

            HStack(spacing: 8) {
                TextField("New list name", text: $newListName)
                    .font(.subheadline)
                    .foregroundStyle(SpotmarkTheme.ink)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { addList() }
                    .formFieldBackground()
                    .accessibilityIdentifier("settings.newList")
                Button {
                    addList()
                } label: {
                    Image(systemName: "plus")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 46, height: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(SpotmarkTheme.accent.opacity(newListName.trimmed.isEmpty ? 0.4 : 1))
                        )
                }
                .buttonStyle(.plain)
                .disabled(newListName.trimmed.isEmpty)
                .accessibilityLabel("Create list")
                .accessibilityIdentifier("settings.addList")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spotmarkCard(cornerRadius: 20)
    }

    private func placeCount(for category: Category) -> Int {
        store.catalog.places.filter { $0.categoryIds.contains(category.id) }.count
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SpotmarkSectionLabel(text: "Data")
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "internaldrive")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SpotmarkTheme.teal)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text("On this device")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SpotmarkTheme.ink)
                    Text(SpotmarkStore.usingSharedContainer()
                         ? "Stored in the Spotmark App Group so the share extension and app see the same library."
                         : "Stored in Spotmark's local app container. The share extension could not use the shared container on this build.")
                        .font(.footnote)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider().overlay(SpotmarkTheme.hairline)
            Button(role: .destructive) {
                showResetConfirm = true
            } label: {
                HStack {
                    Label("Reset library", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
                .foregroundStyle(SpotmarkTheme.danger)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.reset")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spotmarkCard(cornerRadius: 20)
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SpotmarkSectionLabel(text: "About Spotmark")
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(SpotmarkTheme.ink)
                        .frame(width: 38, height: 38)
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(SpotmarkTheme.accentSoft)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Spotmark \(Self.appVersion)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(SpotmarkTheme.ink)
                    Text("Local-first MVP · iOS")
                        .font(.caption)
                        .foregroundStyle(SpotmarkTheme.secondaryInk)
                }
            }
            aboutLine("No Google sign-in, no live two-way sync with Google Saved Lists, and no scraping or automation of private lists.")
            aboutLine("Public maps.app.goo.gl links are expanded once to read the place. Ambiguous or inactive links ask for a name instead of guessing.")
            aboutLine("Google Maps buttons use universal links. If Google Maps is not installed, the link opens in your default browser.")
            aboutLine("Places, lists, tags and notes live in a local JSON file; the optional AI provider is the only outbound request besides public Google Maps links.")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .spotmarkCard(cornerRadius: 20)
    }

    private func aboutLine(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(SpotmarkTheme.accent)
                .frame(width: 4, height: 4)
                .padding(.top, 6)
            Text(text)
                .font(.footnote)
                .foregroundStyle(SpotmarkTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func addList() {
        let name = newListName.trimmed
        guard !name.isEmpty else { return }
        let before = store.category(named: name)
        if let existing = before {
            editingCategory = existing
        } else {
            _ = store.addCategory(named: name)
        }
        newListName = ""
    }
}

struct CategoryEditorView: View {
    @EnvironmentObject private var store: SpotmarkStore
    @Environment(\.dismiss) private var dismiss

    let category: Category
    @State private var name: String
    @State private var colorHex: String
    @State private var errorMessage: String?
    @State private var showDeleteConfirm = false

    init(category: Category) {
        self.category = category
        _name = State(initialValue: category.name)
        _colorHex = State(initialValue: category.colorHex)
    }

    var body: some View {
        ZStack {
            SpotmarkTheme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        SpotmarkSectionLabel(text: "Preview")
                        HStack(spacing: 10) {
                            SpotmarkCategoryPill(name: name.trimmed.isEmpty ? "List name" : name.trimmed, colorHex: colorHex, selected: true)
                            Text("\(placeCount) \(placeCount == 1 ? "place" : "places")")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SpotmarkTheme.secondaryInk)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("List name")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SpotmarkTheme.secondaryInk)
                        TextField("List name", text: $name)
                            .font(.subheadline)
                            .foregroundStyle(SpotmarkTheme.ink)
                            .formFieldBackground()
                            .accessibilityIdentifier("category.name")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SpotmarkSectionLabel(text: "Color")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                            ForEach(CategoryPalette.colors, id: \.self) { hex in
                                Button {
                                    colorHex = hex
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(Color(hex: hex))
                                            .frame(width: 46, height: 46)
                                        if colorHex.lowercased() == hex.lowercased() {
                                            Circle()
                                                .stroke(SpotmarkTheme.ink, lineWidth: 2.5)
                                                .frame(width: 54, height: 54)
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(Color.white)
                                        }
                                    }
                                    .frame(width: 58, height: 58)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Color \(hex)")
                                .accessibilityIdentifier("category.color.\(hex)")
                            }
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(SpotmarkTheme.danger)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("Edit list")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Cancel") { dismiss() }
                    .foregroundStyle(SpotmarkTheme.secondaryInk)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 9) {
                Button {
                    save()
                } label: {
                    Label("Save list", systemImage: "checkmark")
                }
                .buttonStyle(SpotmarkPrimaryButtonStyle())
                .accessibilityIdentifier("category.save")

                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label("Delete list", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SpotmarkTheme.danger)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .accessibilityIdentifier("category.delete")
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 10)
            .background(
                SpotmarkTheme.background
                    .overlay(alignment: .top) { Divider().overlay(SpotmarkTheme.hairline) }
            )
        }
        .confirmationDialog(
            "Delete “\(category.name)”?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete list", role: .destructive) {
                store.deleteCategory(id: category.id)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The list is removed from \(placeCount) \(placeCount == 1 ? "place" : "places"). The places themselves stay in your library.")
        }
    }

    private var placeCount: Int {
        store.catalog.places.filter { $0.categoryIds.contains(category.id) }.count
    }

    private func save() {
        errorMessage = nil
        let clean = name.trimmed
        guard !clean.isEmpty else {
            errorMessage = "Add a list name before saving."
            return
        }
        if store.catalog.categories.contains(where: { $0.id != category.id && TextNormalizer.fold($0.name) == TextNormalizer.fold(clean) }) {
            errorMessage = "Another list already uses that name."
            return
        }
        var updated = category
        updated.name = clean
        updated.colorHex = colorHex
        store.updateCategory(updated)
        dismiss()
    }
}
