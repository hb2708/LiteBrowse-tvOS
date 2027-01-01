import SwiftUI

struct StartPageView: View {
    @EnvironmentObject private var store: BrowserStore
    @EnvironmentObject private var phoneServer: PhoneRemoteServer
    @State private var isEditingBookmarks = false

    private let columns = [
        GridItem(.adaptive(minimum: 270, maximum: 340), spacing: 28)
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.05, blue: 0.11),
                    Color(red: 0.06, green: 0.12, blue: 0.24),
                    Color(red: 0.03, green: 0.06, blue: 0.12),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    // Header
                    HStack(alignment: .center, spacing: 18) {
                        ZStack {
                            Circle()
                                .fill(Color.cyan.opacity(0.18))
                                .frame(width: 68, height: 68)
                            Image(systemName: "globe")
                                .font(.system(size: 36, weight: .semibold))
                                .foregroundColor(.cyan)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("LiteBrowse")
                                .font(.system(size: 46, weight: .bold))
                                .foregroundColor(.white)
                            Text("Fast, lightweight Apple TV web browser")
                                .font(.system(size: 22))
                                .foregroundColor(.white.opacity(0.65))
                        }

                        Spacer()

                        if phoneServer.isRunning, let url = phoneServer.serverURL {
                            HStack(spacing: 10) {
                                Circle().fill(Color.green).frame(width: 10, height: 10)
                                Text("Remote: \(url)")
                                    .font(.system(size: 19, weight: .medium))
                                    .foregroundColor(.white.opacity(0.9))
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: Capsule())
                        }
                    }

                    // Primary Action Bar
                    HStack(spacing: 22) {
                        Button {
                            store.showURLInput = true
                        } label: {
                            HStack(spacing: 16) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 26, weight: .semibold))
                                Text("Search or Enter Website URL")
                                    .font(.system(size: 25, weight: .semibold))
                                Spacer()
                            }
                            .padding(.horizontal, 28)
                            .frame(height: 82)
                        }
                        .buttonStyle(TVPillButtonStyle(prominent: true))

                        Button {
                            store.showPhoneSender = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "qrcode")
                                    .font(.system(size: 26, weight: .semibold))
                                Text("Send from Phone")
                                    .font(.system(size: 23, weight: .semibold))
                            }
                            .padding(.horizontal, 28)
                            .frame(height: 82)
                        }
                        .buttonStyle(TVPillButtonStyle())

                        Button {
                            store.showTabsSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "square.on.square")
                                    .font(.system(size: 24, weight: .semibold))
                                Text("Tabs (\(store.tabs.count))")
                                    .font(.system(size: 23, weight: .semibold))
                            }
                            .padding(.horizontal, 26)
                            .frame(height: 82)
                        }
                        .buttonStyle(TVPillButtonStyle())

                        if !store.activeTab.isBlankStartPage {
                            Button {
                                store.showStartPage = false
                                store.bumpHintBadge()
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "arrow.uturn.right")
                                        .font(.system(size: 22, weight: .semibold))
                                    Text("Back to Page")
                                        .font(.system(size: 23, weight: .semibold))
                                }
                                .padding(.horizontal, 26)
                                .frame(height: 82)
                            }
                            .buttonStyle(TVPillButtonStyle())
                        }
                    }

                    // Bookmarks Section
                    VStack(alignment: .leading, spacing: 20) {
                        HStack {
                            Text("Bookmarks")
                                .font(.system(size: 30, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                            Button {
                                isEditingBookmarks.toggle()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: isEditingBookmarks ? "checkmark" : "trash")
                                        .font(.system(size: 19, weight: .semibold))
                                    Text(isEditingBookmarks ? "Done" : "Manage")
                                        .font(.system(size: 20, weight: .semibold))
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 10)
                            }
                            .buttonStyle(TVPillButtonStyle(destructive: isEditingBookmarks))
                        }

                        LazyVGrid(columns: columns, spacing: 26) {
                            ForEach(store.bookmarks) { bm in
                                Button {
                                    if isEditingBookmarks {
                                        store.removeBookmark(bm.id)
                                    } else {
                                        store.open(bm.urlString)
                                    }
                                } label: {
                                    HStack(spacing: 18) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .fill(isEditingBookmarks ? Color.red.opacity(0.35) : Color.cyan.opacity(0.20))
                                                .frame(width: 60, height: 60)
                                            if isEditingBookmarks {
                                                Image(systemName: "trash.fill")
                                                    .font(.system(size: 24))
                                                    .foregroundColor(.white)
                                            } else {
                                                Text(bm.initialLetter)
                                                    .font(.system(size: 28, weight: .bold))
                                                    .foregroundColor(.cyan)
                                            }
                                        }
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(bm.title)
                                                .font(.system(size: 24, weight: .semibold))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            Text(isEditingBookmarks ? "Select to remove" : bm.hostDisplay)
                                                .font(.system(size: 18))
                                                .foregroundColor(isEditingBookmarks ? .red.opacity(0.95) : .white.opacity(0.58))
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 20)
                                    .frame(height: 100)
                                }
                                .buttonStyle(TVPillButtonStyle(destructive: isEditingBookmarks))
                            }
                        }
                    }

                    // Helpful tip footer
                    HStack(spacing: 14) {
                        Image(systemName: "sparkles")
                            .foregroundColor(.cyan)
                        Text("Tip: Press Play/Pause on any website for the Quick Menu. Hold Select to switch between Cursor and Scroll mode.")
                            .font(.system(size: 20))
                            .foregroundColor(.white.opacity(0.6))
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 76)
                .padding(.vertical, 54)
            }
        }
    }
}
