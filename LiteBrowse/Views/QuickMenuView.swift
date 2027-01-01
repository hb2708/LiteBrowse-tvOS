import SwiftUI

struct QuickMenuView: View {
    @EnvironmentObject private var store: BrowserStore

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.62)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                // Address bar row
                Button {
                    store.showURLInput = true
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "globe")
                            .font(.system(size: 24, weight: .semibold))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.activeTab.isBlankStartPage ? "Enter Website or Search" : store.activeTab.title)
                                .font(.system(size: 22, weight: .semibold))
                                .lineLimit(1)
                            if !store.activeTab.isBlankStartPage {
                                Text(store.activeTab.urlString)
                                    .font(.system(size: 16))
                                    .opacity(0.75)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Text("Edit URL")
                            .font(.system(size: 19, weight: .semibold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.22), in: Capsule())
                    }
                    .padding(.horizontal, 26)
                    .frame(height: 78)
                }
                .buttonStyle(TVPillButtonStyle(prominent: true))

                // Navigation row
                HStack(spacing: 16) {
                    menuTile(icon: "chevron.left", title: "Back", enabled: store.activeTab.canGoBack) {
                        store.goBack()
                        store.showQuickMenu = false
                    }
                    menuTile(icon: "chevron.right", title: "Forward", enabled: store.activeTab.canGoForward) {
                        store.goForward()
                        store.showQuickMenu = false
                    }
                    menuTile(
                        icon: store.activeTab.isLoading ? "xmark" : "arrow.clockwise",
                        title: store.activeTab.isLoading ? "Stop" : "Reload"
                    ) {
                        store.reloadOrStop()
                        store.showQuickMenu = false
                    }
                    menuTile(icon: "house.fill", title: "Home") {
                        store.goHome()
                    }
                    menuTile(
                        icon: store.isCurrentPageBookmarked ? "bookmark.fill" : "bookmark",
                        title: store.isCurrentPageBookmarked ? "Saved" : "Bookmark",
                        enabled: !store.activeTab.isBlankStartPage
                    ) {
                        store.toggleBookmarkForCurrentPage()
                    }
                }

                // Controls row
                HStack(spacing: 16) {
                    menuTile(
                        icon: store.controlMode.systemImage,
                        title: "\(store.controlMode.label) Mode"
                    ) {
                        store.toggleControlMode()
                    }
                    menuTile(icon: "qrcode", title: "Phone Remote") {
                        store.showPhoneSender = true
                    }
                    menuTile(icon: "square.on.square", title: "Tabs (\(store.tabs.count))") {
                        store.showTabsSheet = true
                    }
                    menuTile(
                        icon: store.userAgentMode == .desktop ? "desktopcomputer" : "iphone",
                        title: store.userAgentMode.label
                    ) {
                        let next: UserAgentMode = (store.userAgentMode == .desktop) ? .mobile : .desktop
                        store.setUserAgent(next)
                    }
                }

                // Zoom, Clear Data, Close row
                HStack(spacing: 16) {
                    menuTile(icon: "minus.magnifyingglass", title: "Zoom Out") {
                        store.stepZoom(delta: -1)
                    }
                    Text(ZoomLevel.percentageString(store.zoomScale))
                        .font(.system(size: 23, weight: .bold))
                        .foregroundColor(.cyan)
                        .frame(width: 110, height: 74)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                    menuTile(icon: "plus.magnifyingglass", title: "Zoom In") {
                        store.stepZoom(delta: 1)
                    }
                    menuTile(icon: "trash", title: "Clear Data", destructive: true) {
                        store.clearBrowsingData()
                    }
                    menuTile(icon: "xmark.circle.fill", title: "Close") {
                        store.showQuickMenu = false
                        store.bumpHintBadge()
                    }
                }
            }
            .padding(34)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(red: 0.05, green: 0.09, blue: 0.18).opacity(0.95))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.65), radius: 36, y: 14)
            .padding(.horizontal, 90)
            .padding(.top, 52)
        }
        .onExitCommand {
            store.showQuickMenu = false
        }
        .onPlayPauseCommand {
            store.showQuickMenu = false
        }
    }

    private func menuTile(
        icon: String,
        title: String,
        enabled: Bool = true,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 21, weight: .semibold))
                Text(title)
                    .font(.system(size: 20, weight: .semibold))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 74)
        }
        .buttonStyle(TVPillButtonStyle(destructive: destructive))
        .disabled(!enabled)
        .opacity(enabled ? 1.0 : 0.4)
    }
}
