import SwiftUI
import SpendlyCore

/// Small status strip: "Synced", "3 changes pending", "Offline", "Sync failed".
struct SyncBannerView: View {
    @Environment(SyncCoordinator.self) private var sync

    var body: some View {
        HStack(spacing: 8) {
            if sync.status == .syncing { ProgressView().controlSize(.small) }
            else { Image(systemName: symbol) }
            Text(label).font(Typography.footnoteMedium)
            Spacer()
            if case .failed = sync.status {
                Button("Retry") { Task { await sync.syncNow() } }
                    .buttonStyle(PressableStyle())
                    .font(Typography.footnoteSemibold)
            }
        }
        .padding(.horizontal, Metrics.pageMargin).padding(.vertical, 8)
        .foregroundStyle(tint)
        .background(tint.opacity(0.12))
        .animation(.easeOut(duration: 0.2), value: sync.status)
        .accessibilityElement(children: .combine)
    }

    private var label: String {
        switch sync.status {
        case .syncing: "Syncing…"
        case .offline: sync.pendingCount > 0 ? "Offline · \(sync.pendingCount) pending" : "Offline"
        case .failed: "Sync failed · \(sync.pendingCount) pending"
        case .idle: sync.pendingCount > 0 ? "\(sync.pendingCount) change\(sync.pendingCount == 1 ? "" : "s") pending" : "All changes synced"
        }
    }

    private var symbol: String {
        switch sync.status {
        case .offline: "wifi.slash"
        case .failed: "exclamationmark.triangle.fill"
        default: sync.pendingCount > 0 ? "arrow.triangle.2.circlepath" : "checkmark.circle.fill"
        }
    }

    private var tint: Color {
        switch sync.status {
        case .offline: .orange
        case .failed: .dangerColor
        default: sync.pendingCount > 0 ? .brand : .success
        }
    }
}
