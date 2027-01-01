import SwiftUI
import UIKit
import AudioToolbox

// HoldIt launcher layer. Uses the real LiveContainer engine underneath:
// sharedModel.apps are the installed guest apps, launching goes through
// LCAppModel.runApp (signing + guest launch), installing/deleting stays in
// LiveBoard (LCAppListView), SideStore opens via LCUtils.openSideStore.

enum HoldItInterface: String, CaseIterable, Identifiable {
    case iosHome = "iOS Home"
    case cinematic = "Cinematic"
    case bigPicture = "Big Picture"
    case switchboard = "Switchboard"
    case shelf = "Shelf"
    case arcade = "Arcade"
    case coverFlow = "Cover Flow"
    case wheel = "Wheel"
    case theater = "Theater"
    var id: String { rawValue }
}

final class HoldItStore: ObservableObject {
    static let shared = HoldItStore()
    private let defaults = LCUtils.appGroupUserDefault

    @Published var categories: [String] { didSet { save() } }
    @Published var assignments: [String: String] { didSet { save() } }
    @Published var favorites: Set<String> { didSet { save() } }
    @Published var hidden: Set<String> { didSet { save() } }
    @Published var interface: HoldItInterface { didSet { save() } }
    @Published var coverSize: Double { didSet { save() } }
    @Published var playSize: Double { didSet { save() } }
    @Published var navigationSounds: Bool { didSet { save() } }

    private init() {
        categories = defaults.stringArray(forKey: "HoldItCategories") ?? ["Games", "Tools", "Emulators"]
        assignments = (defaults.dictionary(forKey: "HoldItAssignments") as? [String: String]) ?? [:]
        favorites = Set(defaults.stringArray(forKey: "HoldItFavorites") ?? [])
        hidden = Set(defaults.stringArray(forKey: "HoldItHidden") ?? [])
        interface = HoldItInterface(rawValue: defaults.string(forKey: "HoldItInterface") ?? "") ?? .cinematic
        coverSize = defaults.object(forKey: "HoldItCoverSize") as? Double ?? 120
        playSize = defaults.object(forKey: "HoldItPlaySize") as? Double ?? 44
        navigationSounds = defaults.bool(forKey: "HoldItNavigationSounds")
    }

    private func save() {
        defaults.set(categories, forKey: "HoldItCategories")
        defaults.set(assignments, forKey: "HoldItAssignments")
        defaults.set(Array(favorites), forKey: "HoldItFavorites")
        defaults.set(Array(hidden), forKey: "HoldItHidden")
        defaults.set(interface.rawValue, forKey: "HoldItInterface")
        defaults.set(coverSize, forKey: "HoldItCoverSize")
        defaults.set(playSize, forKey: "HoldItPlaySize")
        defaults.set(navigationSounds, forKey: "HoldItNavigationSounds")
    }

    func category(of app: LCAppModel) -> String? { assignments[app.bundleIdentifier] }
    func toggleFavorite(_ app: LCAppModel) {
        if favorites.contains(app.bundleIdentifier) { favorites.remove(app.bundleIdentifier) }
        else { favorites.insert(app.bundleIdentifier) }
    }
    func setHidden(_ app: LCAppModel, _ value: Bool) {
        if value { hidden.insert(app.bundleIdentifier) } else { hidden.remove(app.bundleIdentifier) }
    }
    func assign(_ app: LCAppModel, to category: String?) {
        if let category { assignments[app.bundleIdentifier] = category }
        else { assignments.removeValue(forKey: app.bundleIdentifier) }
    }
    func addCategory(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !categories.contains(trimmed) else { return }
        categories.append(trimmed)
    }
    func deleteCategories(at offsets: IndexSet) {
        let removed = offsets.map { categories[$0] }
        categories.remove(atOffsets: offsets)
        assignments = assignments.filter { !removed.contains($0.value) }
    }
    func moveCategories(from source: IndexSet, to destination: Int) {
        categories.move(fromOffsets: source, toOffset: destination)
    }
    func click() {
        if navigationSounds { AudioServicesPlaySystemSound(1104) }
    }
}

struct HoldItLibraryView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @StateObject private var store = HoldItStore.shared
    @State private var selectedCategory: String? = nil // nil = All, "Favorites" special
    @State private var showManage = false
    @State private var showCustomize = false
    @State private var errorText: String? = nil

    private var visibleApps: [LCAppModel] {
        sharedModel.apps.filter { !store.hidden.contains($0.bundleIdentifier) }
    }
    private var filteredApps: [LCAppModel] {
        switch selectedCategory {
        case nil: return visibleApps
        case "Favorites": return visibleApps.filter { store.favorites.contains($0.bundleIdentifier) }
        case let category?: return visibleApps.filter { store.category(of: $0) == category }
        }
    }

    var body: some View {
        NavigationView {
            ZStack(alignment: .bottom) {
                Color.black.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        categoryChips
                        if filteredApps.isEmpty {
                            emptyState
                        } else {
                            interfaceBody
                        }
                        Spacer(minLength: 90)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                }
                bottomPill
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showManage) { HoldItManageView(store: store) }
        .sheet(isPresented: $showCustomize) { HoldItCustomizeView(store: store) }
        .alert("HoldIt", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) { errorText = nil }
        } message: { Text(errorText ?? "") }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("HoldIt").font(.system(size: 38, weight: .black)).foregroundStyle(.white)
                Text(store.interface.rawValue).font(.subheadline).foregroundStyle(.purple)
            }
            Spacer()
            Button { store.click(); showCustomize = true } label: {
                Image(systemName: "slider.horizontal.3").font(.title3).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Color.purple.opacity(0.35), in: Circle())
            }
            Button { store.click(); showManage = true } label: {
                Image(systemName: "folder.badge.gearshape").font(.title3).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Color.purple.opacity(0.35), in: Circle())
            }
        }
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                chip("All", selected: selectedCategory == nil) { selectedCategory = nil }
                chip("Favorites", selected: selectedCategory == "Favorites") { selectedCategory = "Favorites" }
                ForEach(store.categories, id: \.self) { category in
                    chip(category, selected: selectedCategory == category) { selectedCategory = category }
                }
            }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { store.click(); action() } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(selected ? Color.purple : Color.white.opacity(0.12), in: Capsule())
                .foregroundStyle(.white)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up.slash").font(.system(size: 44)).foregroundStyle(.purple)
            Text("No apps here yet").font(.headline).foregroundStyle(.white)
            Text("Install an IPA in LiveBoard, then assign it a category.")
                .font(.subheadline).foregroundStyle(.gray).multilineTextAlignment(.center)
            Button("Open LiveBoard") { sharedModel.selectedTab = "liveboard" }
                .buttonStyle(.borderedProminent).tint(.purple)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 50)
    }

    // Bottom pill: + (install via LiveBoard) next to SideStore icon.
    private var bottomPill: some View {
        HStack(spacing: 26) {
            Button { store.click(); sharedModel.selectedTab = "liveboard" } label: {
                Image(systemName: "plus").font(.system(size: 26, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 52, height: 52)
            }
            .accessibilityLabel("Install IPA in LiveBoard")
            Button { store.click(); LCUtils.openSideStore() } label: {
                Group {
                    if let icon = BuiltInSideStoreAppInfo.shared.iconIsDarkIcon(true) {
                        Image(uiImage: icon).resizable().scaledToFit()
                    } else {
                        Image(systemName: "bag.fill").font(.title2).foregroundStyle(.purple)
                    }
                }
                .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel("SideStore")
        }
        .padding(.horizontal, 22).padding(.vertical, 8)
        .background(Color.white.opacity(0.14), in: Capsule())
        .padding(.bottom, 14)
    }

    @ViewBuilder private var interfaceBody: some View {
        switch store.interface {
        case .iosHome, .arcade:
            LazyVGrid(columns: [GridItem(.adaptive(minimum: store.coverSize))], spacing: 18) {
                ForEach(filteredApps, id: \.bundleIdentifier) { app in card(app) }
            }
        case .switchboard:
            LazyVStack(spacing: 12) {
                ForEach(filteredApps, id: \.bundleIdentifier) { app in row(app) }
            }
        case .shelf:
            VStack(alignment: .leading, spacing: 22) {
                ForEach(store.categories, id: \.self) { category in
                    let apps = visibleApps.filter { store.category(of: $0) == category }
                    if !apps.isEmpty {
                        Text(category).font(.title3.weight(.bold)).foregroundStyle(.white)
                        carousel(apps)
                    }
                }
                let uncategorized = visibleApps.filter { store.category(of: $0) == nil }
                if !uncategorized.isEmpty {
                    Text("Uncategorized").font(.title3.weight(.bold)).foregroundStyle(.white)
                    carousel(uncategorized)
                }
            }
        case .cinematic, .theater:
            VStack(alignment: .leading, spacing: 18) {
                if let first = filteredApps.first { hero(first) }
                carousel(filteredApps)
            }
        case .bigPicture:
            carousel(filteredApps, scale: 1.6)
        case .coverFlow:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(filteredApps.enumerated()), id: \.element.bundleIdentifier) { index, app in
                        card(app).rotation3DEffect(.degrees(index % 2 == 0 ? 18 : -18), axis: (x: 0, y: 1, z: 0))
                    }
                }.padding(.horizontal, 30)
            }
        case .wheel:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Array(filteredApps.enumerated()), id: \.element.bundleIdentifier) { index, app in
                        card(app).offset(y: CGFloat(abs(index % 5 - 2)) * 14)
                    }
                }.padding(.top, 30)
            }
        }
    }

    private func carousel(_ apps: [LCAppModel], scale: Double = 1) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 16) {
                ForEach(apps, id: \.bundleIdentifier) { app in card(app, scale: scale) }
            }.padding(.vertical, 4)
        }
    }

    private func hero(_ app: LCAppModel) -> some View {
        HStack(spacing: 18) {
            artwork(app, size: store.coverSize * 1.5)
            VStack(alignment: .leading, spacing: 10) {
                Text(app.displayName).font(.title.weight(.black)).foregroundStyle(.white).lineLimit(2)
                if let category = store.category(of: app) {
                    Text(category).font(.caption.weight(.bold)).foregroundStyle(.purple)
                }
                playButton(app)
            }
            Spacer()
        }
        .padding(18)
        .background(LinearGradient(colors: [.purple.opacity(0.55), .black], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 24))
    }

    private func card(_ app: LCAppModel, scale: Double = 1) -> some View {
        VStack(spacing: 10) {
            artwork(app, size: store.coverSize * scale)
            Text(app.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                .lineLimit(1).frame(width: store.coverSize * scale)
            playButton(app)
        }
        .contextMenu { appMenu(app) }
    }

    private func row(_ app: LCAppModel) -> some View {
        HStack(spacing: 14) {
            artwork(app, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.displayName).font(.headline).foregroundStyle(.white).lineLimit(1)
                Text(store.category(of: app) ?? app.bundleIdentifier).font(.caption).foregroundStyle(.gray).lineLimit(1)
            }
            Spacer()
            if store.favorites.contains(app.bundleIdentifier) {
                Image(systemName: "star.fill").foregroundStyle(.purple)
            }
            playButton(app)
        }
        .padding(12)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .contextMenu { appMenu(app) }
    }

    private func artwork(_ app: LCAppModel, size: Double) -> some View {
        Group {
            if let icon = app.appInfo.iconIsDarkIcon(true) {
                Image(uiImage: icon).resizable().scaledToFill()
            } else {
                Image(systemName: "app.fill").resizable().scaledToFit().foregroundStyle(.purple).padding(size * 0.2)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
        .overlay(RoundedRectangle(cornerRadius: size * 0.22).stroke(Color.purple.opacity(0.5), lineWidth: 1))
    }

    private func playButton(_ app: LCAppModel) -> some View {
        Button { launch(app) } label: {
            HStack(spacing: 6) {
                Image(systemName: "play.fill")
                Text("Play").font(.subheadline.weight(.bold))
            }
            .foregroundStyle(.white)
            .frame(minWidth: store.playSize * 1.8, minHeight: store.playSize * 0.8)
            .background(Color.purple, in: Capsule())
        }
        .disabled(app.isAppRunning || app.isSigningInProgress)
    }

    @ViewBuilder private func appMenu(_ app: LCAppModel) -> some View {
        Button { store.toggleFavorite(app) } label: {
            Label(store.favorites.contains(app.bundleIdentifier) ? "Remove Favorite" : "Favorite", systemImage: "star")
        }
        Menu {
            Button("None") { store.assign(app, to: nil) }
            ForEach(store.categories, id: \.self) { category in
                Button(category) { store.assign(app, to: category) }
            }
        } label: { Label("Category", systemImage: "folder") }
        Button(role: .destructive) { store.setHidden(app, true) } label: {
            Label("Hide from Library", systemImage: "eye.slash")
        }
    }

    private func launch(_ app: LCAppModel) {
        store.click()
        Task {
            do {
                if app.appInfo.isLocked || app.appInfo.isHidden {
                    guard try await LCUtils.authenticateUser() else { return }
                }
                try await app.runApp()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}

struct HoldItManageView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: HoldItStore
    @State private var newCategory = ""

    var body: some View {
        NavigationView {
            Form {
                Section("Categories") {
                    ForEach(store.categories, id: \.self) { Text($0) }
                        .onDelete { store.deleteCategories(at: $0) }
                        .onMove { store.moveCategories(from: $0, to: $1) }
                    HStack {
                        TextField("New category", text: $newCategory)
                        Button("Add") { store.addCategory(newCategory); newCategory = "" }
                    }
                }
                Section("Categories & visibility") {
                    ForEach(sharedModel.apps, id: \.bundleIdentifier) { app in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(app.displayName).lineLimit(1)
                                Spacer()
                                Toggle("Visible", isOn: Binding(
                                    get: { !store.hidden.contains(app.bundleIdentifier) },
                                    set: { store.setHidden(app, !$0) }
                                )).labelsHidden()
                            }
                            Picker("Category", selection: Binding(
                                get: { store.category(of: app) ?? "" },
                                set: { store.assign(app, to: $0.isEmpty ? nil : $0) }
                            )) {
                                Text("None").tag("")
                                ForEach(store.categories, id: \.self) { Text($0).tag($0) }
                            }
                            Toggle("Favorite", isOn: Binding(
                                get: { store.favorites.contains(app.bundleIdentifier) },
                                set: { _ in store.toggleFavorite(app) }
                            ))
                        }
                    }
                }
            }
            .navigationTitle("Manage Library")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct HoldItCustomizeView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: HoldItStore

    var body: some View {
        NavigationView {
            Form {
                Section("Interface") {
                    ForEach(HoldItInterface.allCases) { item in
                        Button {
                            store.interface = item
                        } label: {
                            HStack {
                                Text(item.rawValue).foregroundStyle(.primary)
                                Spacer()
                                if store.interface == item {
                                    Image(systemName: "checkmark").foregroundStyle(.purple)
                                }
                            }
                        }
                    }
                }
                Section("Customize layout") {
                    VStack(alignment: .leading) {
                        Text("Cover size \(Int(store.coverSize))")
                        Slider(value: $store.coverSize, in: 72...180, step: 4).tint(.purple)
                    }
                    VStack(alignment: .leading) {
                        Text("Play size \(Int(store.playSize))")
                        Slider(value: $store.playSize, in: 32...64, step: 2).tint(.purple)
                    }
                    Toggle("Navigation sounds", isOn: $store.navigationSounds).tint(.purple)
                }
            }
            .navigationTitle("Customize")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}
