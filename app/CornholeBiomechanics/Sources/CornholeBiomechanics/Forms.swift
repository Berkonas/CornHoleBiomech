import AppKit
import SwiftUI

struct ImportBatch: Identifiable {
    let id = UUID()
    let urls: [URL]
}

struct ImportTrialForm: View {
    @EnvironmentObject private var store: ProjectStore
    @EnvironmentObject private var analysis: AnalysisService
    @Environment(\.dismiss) private var dismiss
    let videoURLs: [URL]
    var markAsReference = false
    @State private var analyzeAutomatically = true
    @State private var athleteID: UUID?
    @State private var cameraView: CameraView = .side
    @State private var throwingSide: ThrowingSide = .right
    @State private var targetDirection: TargetDirection = .leftToRight
    @State private var sourceURL = ""
    @State private var sourceAttribution = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text(videoURLs.count == 1 ? "Import throw video" : "Import \(videoURLs.count) throw videos").font(.title2.weight(.semibold))
            Label(videoURLs.count == 1 ? videoURLs[0].lastPathComponent : "\(videoURLs[0].lastPathComponent) … \(videoURLs[videoURLs.count - 1].lastPathComponent)",
                  systemImage: videoURLs.count == 1 ? "film" : "film.stack").foregroundStyle(.secondary)
            Form {
                Picker("Athlete", selection: $athleteID) {
                    Text("Choose…").tag(UUID?.none)
                    ForEach(store.project?.athletes ?? []) { Text($0.displayName).tag(Optional($0.id)) }
                }
                Picker("Camera view", selection: $cameraView) {
                    ForEach(CameraView.allCases) { Text($0.label).tag($0) }
                }
                Picker("Throwing side", selection: $throwingSide) {
                    ForEach(ThrowingSide.allCases) { Text($0.label).tag($0) }
                }
                Picker("Direction toward target", selection: $targetDirection) {
                    ForEach(TargetDirection.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Analyze automatically (body tracking, bag flight, release)", isOn: $analyzeAutomatically)
                TextField("Source URL (optional)", text: $sourceURL)
                TextField("Source attribution / permission note", text: $sourceAttribution, axis: .vertical)
            }.formStyle(.grouped)
            GroupBox("Source and rights") {
                Text("The app stores a source URL and attribution but does not download from YouTube. Only analyze recordings you created or have permission to use. Public video is useful for software testing, not a replacement for project participant data.")
                    .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            if cameraView != .side {
                Label("This view is exploratory. Side view is the primary Stage 1 configuration, and incompatible views cannot be compared.", systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button(videoURLs.count == 1 ? "Import copy" : "Import \(videoURLs.count) copies") {
                    var imported: [Trial] = []
                    do {
                        for url in videoURLs {
                            imported.append(try store.importVideo(ImportDraft(
                                videoURL: url, athleteID: athleteID, cameraView: cameraView,
                                throwingSide: throwingSide, targetDirection: targetDirection,
                                sourceURL: sourceURL, sourceAttribution: sourceAttribution,
                                sessionID: store.project?.sessions?.first(where: { $0.id == store.selectedSessionID && $0.athleteID == athleteID })?.id, isReference: markAsReference
                            )))
                        }
                    } catch { store.errorMessage = error.localizedDescription }
                    if let first = imported.first { store.destination = .throwReport(first.id) }
                    dismiss()
                    if analyzeAutomatically && !imported.isEmpty {
                        // Queued: one throw at a time, end to end without clicks (never several at once).
                        analysis.enqueue(imported, store: store, showLastWhenDone: true)
                    }
                }.buttonStyle(.borderedProminent).disabled(athleteID == nil)
            }
        }.padding(24).frame(width: 600)
        .onAppear {
            if let session = store.project?.sessions?.first(where: { $0.id == store.selectedSessionID && $0.athleteID == store.selectedAthleteID }) {
                athleteID = session.athleteID; cameraView = session.cameraView; throwingSide = session.throwingSide; targetDirection = session.targetDirection
                return
            }
            if let previous = store.project?.trials.last(where: { $0.athleteID == store.selectedAthleteID }) {
                cameraView = previous.cameraView; throwingSide = previous.throwingSide; targetDirection = previous.targetDirection
            }
            athleteID = store.selectedAthleteID ?? store.project?.athletes.first?.id
            if let athlete = store.project?.athletes.first(where: { $0.id == athleteID }) {
                throwingSide = athlete.dominantHand
            }
        }
    }
}

struct AnalysisSettingsView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var settings = AnalysisSettings()
    @EnvironmentObject private var analysis: AnalysisService
    @State private var engineStatus = "Checking local analysis engines…"

    /// The Settings window's Analysis tab: Save keeps the window open, Revert discards edits.
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text("These values are saved in every analysis manifest. Reanalyze a corrected trial to update derived kinematics.")
                .foregroundStyle(.secondary)
            Text(engineStatus).font(.callout).foregroundStyle(.secondary)
            Form {
                Picker("Analysis engine", selection: Binding(get: { settings.poseBackend ?? "sports2d" }, set: { settings.poseBackend = $0 })) {
                    Text("Sports2D · RTMPose").tag("sports2d")
                    Text("RTMPose · direct fallback").tag("rtmpose")
                    Text("MediaPipe · fallback").tag("mediapipe")
                }
                if (settings.poseBackend ?? "sports2d") == "sports2d" {
                    Picker("Pose model", selection: Binding(get: { settings.poseModel ?? "body_with_feet" }, set: { settings.poseModel = $0 })) {
                        Text("Body with feet").tag("body_with_feet")
                        Text("Whole body").tag("whole_body")
                        Text("Body").tag("body")
                    }
                    Picker("Model mode", selection: Binding(get: { settings.poseMode ?? "balanced" }, set: { settings.poseMode = $0 })) {
                        Text("Balanced").tag("balanced"); Text("Lightweight").tag("lightweight"); Text("Performance").tag("performance")
                    }
                    Text("CPU is the reproducible default. Sports2D exports use image coordinates; inferred 3D, camera scale, and inverse kinematics are disabled.").font(.caption).foregroundStyle(.secondary)
                }
                LabeledContent("Pose confidence threshold") {
                    HStack { Slider(value: $settings.confidenceThreshold, in: 0...1, step: 0.05); Text(settings.confidenceThreshold, format: .number.precision(.fractionLength(2))).monospacedDigit().frame(width: 42) }
                }
                Stepper("Maximum interpolated gap: \(settings.maxInterpolationGapFrames) frames", value: $settings.maxInterpolationGapFrames, in: 0...12)
                Toggle("Zero-phase Butterworth low-pass filter", isOn: $settings.filterEnabled)
                Stepper("Filter order: \(settings.filterOrder)", value: $settings.filterOrder, in: 1...8)
                LabeledContent("Cutoff frequency") {
                    HStack { Slider(value: $settings.filterCutoffHz, in: 1...15, step: 0.5); Text("\(settings.filterCutoffHz.formatted()) Hz").frame(width: 60) }
                }
                Stepper("Time-normalized samples: \(settings.normalizationSamples)", value: $settings.normalizationSamples, in: 51...201, step: 10)
                Stepper("Minimum paired trials: \(settings.minimumRelationshipTrials)", value: $settings.minimumRelationshipTrials, in: 8...30)
                LabeledContent("Fallback throwing distance") {
                    HStack {
                        Slider(value: Binding(get: { settings.releaseToBoardMeters ?? 7.7 },
                                              set: { settings.releaseToBoardMeters = ($0 * 20).rounded() / 20 }), in: 3...9)
                        Text("\(number(settings.releaseToBoardMeters ?? 7.7, digits: 2)) m · \(number((settings.releaseToBoardMeters ?? 7.7) / 0.3048, digits: 1)) ft")
                            .monospacedDigit().frame(width: 120, alignment: .trailing)
                    }
                }
                Text("Release point to the front of the board. Used only until at least three throws have this distance measured from the video; the measured distance always wins. The regulation 27 ft pitch is about 7.7 m from a typical release point.")
                    .font(.caption).foregroundStyle(.secondary)
            }.formStyle(.grouped)
            Text("The 6 Hz default is a documented starting point, not a universal optimum. Cutoff validity depends on frame rate, movement content, and markerless noise; the engine rejects values above Nyquist.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Revert") { settings = store.project?.analysisSettings ?? AnalysisSettings() }
                    .disabled(settings == (store.project?.analysisSettings ?? AnalysisSettings()))
                Button("Save") {
                    do { try store.updateSettings(settings) }
                    catch { store.errorMessage = error.localizedDescription }
                }.buttonStyle(.borderedProminent)
                    .disabled(store.project == nil || settings == (store.project?.analysisSettings ?? AnalysisSettings()))
            }
        }.padding(Space.xl).frame(width: 620)
        .onAppear { settings = store.project?.analysisSettings ?? AnalysisSettings() }
        .onChange(of: store.project?.id) { settings = store.project?.analysisSettings ?? AnalysisSettings() }
        .task {
            do {
                let info = try await analysis.probe()
                if let sports = info["sports2d"] as? [String: Any] { engineStatus = sports["message"] as? String ?? "Sports2D status unavailable" }
            } catch { engineStatus = error.localizedDescription }
        }
    }
}
