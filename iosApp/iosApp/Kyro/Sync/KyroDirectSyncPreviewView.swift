#if os(iOS)
import SwiftUI

struct KyroDirectSyncPreviewView: View {
    @State private var model = KyroDirectSyncPreviewModel()

    private var event: KyroDirectSyncPreviewModel.Event? { model.currentEvent }

    var body: some View {
        List {
            Section {
                Label("DEMO PREVIEW — no data will be sent or imported", systemImage: "testtube.2")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                Text("This walkthrough uses three synthetic records. It does not scan a QR code, connect to a device, access your account, or use iCloud.")
                    .font(.footnote)
                    .foregroundStyle(Color.siloSecondaryText)
                Label("Live pairing is not connected yet", systemImage: "lock.shield")
                    .font(.subheadline)
                    .foregroundStyle(Color.siloSecondaryText)
            }
            .listRowBackground(Color.siloGroupedCell)

            Section("Transfer stages") {
                ForEach(KyroDirectSyncPreviewModel.Stage.allCases, id: \.self) { stage in
                    stageRow(stage)
                }
            }
            .listRowBackground(Color.siloGroupedCell)

            if let event, let fraction = event.fraction {
                Section("Fixture progress") {
                    ProgressView(value: fraction)
                        .accessibilityLabel("Demo transfer progress")
                    Text("\(event.completedRecords ?? 0) of \(event.totalRecords ?? 0) sample records")
                        .font(.footnote)
                        .foregroundStyle(Color.siloSecondaryText)
                }
                .listRowBackground(Color.siloGroupedCell)
            }

            Section {
                if !model.isDemo {
                    Button { model.startDemo() } label: {
                        Label("Preview the flow (Demo)", systemImage: "play.fill")
                    }
                    .accessibilityIdentifier("directSync.startDemo")
                } else if model.canAdvance {
                    Button { model.advanceDemo() } label: {
                        Label("Next demo stage", systemImage: "arrow.right")
                    }
                    .accessibilityIdentifier("directSync.advanceDemo")
                } else {
                    Label("Demo finished — no real restore occurred", systemImage: "checkmark.circle")
                        .foregroundStyle(Color.siloSecondaryText)
                    Button("Replay demo") { model.resetDemo() }
                }
            }
            .listRowBackground(Color.siloGroupedCell)
        }
        .settingsListChrome()
        .navigationTitle("Direct Sync")
        .siloNavigationTitleDisplayMode(.inline)
        .siloToolbarColorSchemeDark()
    }

    @ViewBuilder
    private func stageRow(_ stage: KyroDirectSyncPreviewModel.Stage) -> some View {
        let current = event?.stage == stage
        let complete = model.isStageComplete(stage) || (stage == .complete && model.isComplete)
        HStack(spacing: 12) {
            Image(systemName: complete ? "checkmark.circle.fill" : current ? "circle.dotted" : "circle")
                .foregroundStyle(complete ? Color.green : current ? Color.accentColor : Color.siloSecondaryText)
                .accessibilityHidden(true)
            Text(stage.title)
                .foregroundStyle(Color.siloOnSurface)
            Spacer(minLength: 4)
            if current, let event,
               let completed = event.completedRecords, let total = event.totalRecords {
                Text("\(completed)/\(total)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.siloSecondaryText)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(complete ? "Complete" : current ? "In demo" : "Not started")
    }
}
#endif
