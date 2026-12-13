import AppKit
import SwiftUI

/// Three columns: athletes (sidebar) → the athlete's throws → take screen, throw report or athlete summary.
/// Launch Lab and the "Needs your eye" inbox are not one athlete's views, so they use a two-column split.
struct ContentView: View {
    @EnvironmentObject private var store: ProjectStore
    @EnvironmentObject private var analysis: AnalysisService
    @EnvironmentObject private var glances: ThrowGlanceStore
    @AppStorage("appearance") private var appearance = "system"
    @State private var columnVisibility = NavigationSplitViewVisibility.all
    @State private var showsAthleteSheet = false
    @State private var importBatch: ImportBatch?
    @State private var takeImport: TakeImportRequest?
    @State private var outcomeTrial: Trial?
    @State private var showsRecordingGuide = false

    var body: some View {
        Group {
            if store.destination == .launchLab {
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    sidebar
                } detail: {
                    LaunchLabView().navigationTitle("Launch Lab")
                }
            } else if store.destination == .reviewInbox {
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    sidebar
                } detail: {
                    ReviewInboxView()
                }
            } else {
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    sidebar
                } content: {
                    throwList
                } detail: {
                    detail
                }
            }
        }
        .tint(Color.accentColor)
        .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
        .sheet(isPresented: $showsAthleteSheet) { AthleteForm() }
        .sheet(item: $importBatch) { ImportTrialForm(videoURLs: $0.urls) }
        .sheet(item: $takeImport) { TakeImportForm(folder: $0.folder) }
        .sheet(item: $outcomeTrial) { OutcomeEditor(trial: $0) }
        .sheet(isPresented: $showsRecordingGuide) { RecordingGuideSheet() }
        .alert(applicationName, isPresented: errorPresented) {
            Button("OK") { store.errorMessage = nil; analysis.errorMessage = nil }
        } message: { Text(store.errorMessage ?? analysis.errorMessage ?? "Unknown error") }
        .safeAreaInset(edge: .bottom) { QueuePanel() }
        // A queue saved in this library (quit or restart mid-import) carries on.
        .task(id: store.projectURL) { analysis.restoreQueue(store: store) }
        // Engine readings for the take screens, the throw list and the inbox; re-read when analyses change.
        .task(id: glanceKey) { await glances.refresh(store: store) }
        .onChange(of: store.selectedAthleteID) { _, id in
            if store.project?.sessions?.first(where: { $0.id == store.selectedSessionID })?.athleteID != id {
                store.selectedSessionID = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .createStudyProject)) { _ in store.createProject() }
        .onReceive(NotificationCenter.default.publisher(for: .openStudyProject)) { _ in store.openProject() }
        .onReceive(NotificationCenter.default.publisher(for: .importLegacyProject)) { _ in store.importLegacyProject() }
        .onReceive(NotificationCenter.default.publisher(for: .addAthlete)) { _ in addAthlete() }
        .onReceive(NotificationCenter.default.publisher(for: .importTrialVideo)) { _ in beginImport() }
        .onReceive(NotificationCenter.default.publisher(for: .importTakes)) { _ in beginTakeImport() }
        .onReceive(NotificationCenter.default.publisher(for: .analyzeSelectedTrial)) { _ in analyzeSelected() }
        .onReceive(NotificationCenter.default.publisher(for: .addTrialOutcome)) { _ in outcomeTrial = shownTrial }
        .onReceive(NotificationCenter.default.publisher(for: .exportSelectedTrial)) { _ in
            if let trial = shownTrial { store.exportAnalysis(for: trial) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showRecordingGuide)) { _ in showsRecordingGuide = true }
    }

    private var sidebar: some View {
        SidebarView(selection: sidebarSelection, addAthlete: addAthlete)
    }

    @ViewBuilder private var throwList: some View {
        if store.project == nil {
            EmptyState("No library", symbol: "externaldrive.badge.questionmark", message: "Choose or create an athlete library.")
        } else if let athleteID = store.selectedAthleteID, store.selectedAthlete != nil {
            ThrowListView(athleteID: athleteID, beginImport: beginImport, beginTakeImport: beginTakeImport,
                          importFolder: { takeImport = TakeImportRequest(folder: $0) })
        } else if store.project?.athletes.isEmpty == true {
            EmptyState("No athletes", symbol: "person.2", message: "Add an athlete, then import videos of their throws.",
                       action: ("Add athlete", addAthlete))
        } else {
            EmptyState("No athlete selected", symbol: "person.2", message: "Choose an athlete in the sidebar.")
        }
    }

    @ViewBuilder private var detail: some View {
        if store.project == nil {
            LibraryRecoveryView()
        } else {
            switch store.destination {
            case .summary(let athleteID):
                AthleteSummaryView(athleteID: athleteID).id(athleteID)
            case .throwReport(let trialID):
                if let trial = store.project?.trials.first(where: { $0.id == trialID }) {
                    ThrowReportView(trial: trial).id(trial.id)
                } else {
                    EmptyState("Throw not found", symbol: "questionmark.video", message: "This throw is no longer in the library.")
                }
            case .take(let key):
                TakeView(key: key).id(key)
            case .reviewInbox:
                ReviewInboxView()
            case .launchLab:
                LaunchLabView()
            case nil:
                EmptyState("No throw selected", symbol: "video", message: "Choose a throw or the athlete summary.")
            }
        }
    }

    /// Sidebar rows map onto the detail destination; picking an athlete opens their summary
    /// unless one of their throws is already showing.
    private var sidebarSelection: Binding<SidebarItem?> {
        Binding(get: {
            if store.destination == .launchLab { return .launchLab }
            if store.destination == .reviewInbox { return .reviewInbox }
            return store.selectedAthleteID.map { .athlete($0) }
        }, set: { item in
            switch item {
            case .launchLab: store.destination = .launchLab
            case .reviewInbox: store.destination = .reviewInbox
            case .athlete(let id):
                if case .throwReport(let trialID) = store.destination,
                   store.project?.trials.first(where: { $0.id == trialID })?.athleteID == id { return }
                if case .take(let key) = store.destination, key.athleteID == id { return }
                store.destination = .summary(id)
            case nil: break
            }
        })
    }

    /// Changes whenever a throw's analysis, outcome or the running job changes (glances are re-read then).
    private var glanceKey: String {
        let trials = store.project?.trials ?? []
        return trials.map { "\($0.id.uuidString.prefix(8))\($0.analysisRelativePath == nil ? "-" : "+")\($0.analysisStatus.count)" }
            .joined() + "|\(store.projectURL?.path ?? "")|\(analysis.isRunning)|\(analysis.activeTrialID?.uuidString ?? "")"
    }

    private var errorPresented: Binding<Bool> {
        Binding(get: { store.errorMessage != nil || analysis.errorMessage != nil }, set: { value in
            if !value { store.errorMessage = nil; analysis.errorMessage = nil }
        })
    }

    /// The throw in the detail column; Throw menu commands act on it.
    private var shownTrial: Trial? {
        guard case .throwReport(let id) = store.destination else { return nil }
        return store.project?.trials.first { $0.id == id }
    }

    private func addAthlete() {
        // Allowed while the queue runs: a new athlete touches no queued job.
        guard store.project != nil else { return }
        showsAthleteSheet = true
    }

    private func beginImport() {
        guard store.project != nil, !analysis.isRunning else { return }
        guard store.project?.athletes.isEmpty == false else { showsAthleteSheet = true; return }
        store.chooseVideos { importBatch = ImportBatch(urls: $0) }
    }

    /// The take import queues behind any running analysis, so it is open while the queue runs.
    private func beginTakeImport() {
        guard store.project != nil else { return }
        guard store.project?.athletes.isEmpty == false else { showsAthleteSheet = true; return }
        takeImport = TakeImportRequest(folder: nil)
    }

    private func analyzeSelected() {
        guard let trial = shownTrial, !analysis.isRunning else { return }
        Task { await analysis.analyze(trial: trial, store: store) }
    }
}

struct LibraryRecoveryView: View {
    @EnvironmentObject private var store: ProjectStore

    var body: some View {
        VStack(spacing: Space.xl) {
            if let icon = NSImage(named: NSImage.applicationIconName) {
                Image(nsImage: icon).resizable().frame(width: 100, height: 100).accessibilityLabel("Cornhole Biomechanics Lab")
            }
            VStack(spacing: Space.s) {
                Text("Athlete library").font(.largeTitle.weight(.semibold))
                Text(store.missingLibraryURL == nil
                     ? "Choose a visible data folder for athletes, throws, and biomechanics results."
                     : "The saved athlete library could not be found. Locate it without losing its records.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 580)
            }
            HStack {
                Button(store.missingLibraryURL == nil ? "Create athlete library…" : "Locate library…") {
                    if store.missingLibraryURL == nil { store.createProject() } else { store.openProject() }
                }.buttonStyle(.borderedProminent)
                if store.missingLibraryURL == nil { Button("Choose existing library…") { store.openProject() } }
                Button("Import legacy project…") { store.importLegacyProject() }
            }
            if let missing = store.missingLibraryURL {
                Text("Expected location: \(missing.path)").font(.caption.monospaced()).textSelection(.enabled)
            }
            Text("Videos and scientific results remain in the selected library folder. Repository builds keep their preferences in the repository too.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 540)
        }
        .padding(48)
    }
}

struct StatusPill: View {
    let text: String
    var color: Color = .secondary
    var body: some View {
        Text(text).font(.caption.weight(.medium)).padding(.horizontal, 8).padding(.vertical, 4)
            .background(color.opacity(0.13), in: Capsule()).foregroundStyle(color)
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}
