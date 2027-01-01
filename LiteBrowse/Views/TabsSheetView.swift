import SwiftUI

struct TabsSheetView: View {
    @EnvironmentObject private var store: BrowserStore

    private let columns = [
        GridItem(.adaptive(minimum: 340, maximum: 460), spacing: 24)
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.76)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 28) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Tabs (\(store.tabs.count))")
                            .font(.system(size: 38, weight: .bold))
                            .foregroundColor(.white)
                        Text("Switch between open websites or open a new tab")
                            .font(.system(size: 20))
                            .foregroundColor(.white.opacity(0.65))
                    }
                    Spacer()
                    Button {
                        store.newTab()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus")
                                .font(.system(size: 22, weight: .bold))
                            Text("New Tab")
                                .font(.system(size: 22, weight: .semibold))
                        }
                        .padding(.horizontal, 26)
                        .frame(height: 66)
                    }
                    .buttonStyle(TVPillButtonStyle(prominent: true))

                    Button {
                        store.showTabsSheet = false
                    } label: {
                        Text("Done")
                            .font(.system(size: 22, weight: .semibold))
                            .padding(.horizontal, 26)
                            .frame(height: 66)
                    }
                    .buttonStyle(TVPillButtonStyle())
                }

                ScrollView {
                    LazyVGrid(columns: columns, spacing: 24) {
                        ForEach(store.tabs) { tab in
                            let isActive = (tab.id == store.activeTabID)
                            VStack(alignment: .leading, spacing: 12) {
                                Button {
                                    store.switchToTab(tab.id)
                                } label: {
                                    VStack(alignment: .leading, spacing: 10) {
                                        HStack {
                                            Image(systemName: tab.isBlankStartPage ? "house.fill" : "globe")
                                                .foregroundColor(isActive ? Color(red: 0.02, green: 0.08, blue: 0.16) : .cyan)
                                            Text(tab.hostDisplay)
                                                .font(.system(size: 18, weight: .semibold))
                                                .opacity(0.85)
                                                .lineLimit(1)
                                            Spacer()
                                            if isActive {
                                                Text("ACTIVE")
                                                    .font(.system(size: 14, weight: .bold))
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 4)
                                                    .background(Color.black.opacity(0.2), in: Capsule())
                                            }
                                        }
                                        Text(tab.isBlankStartPage ? "Start Page" : tab.title)
                                            .font(.system(size: 24, weight: .bold))
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(22)
                                    .frame(maxWidth: .infinity, minHeight: 138, alignment: .topLeading)
                                }
                                .buttonStyle(TVPillButtonStyle(prominent: isActive))

                                Button {
                                    store.closeTab(tab.id)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 17, weight: .semibold))
                                        Text("Close Tab")
                                            .font(.system(size: 18, weight: .semibold))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 50)
                                }
                                .buttonStyle(TVPillButtonStyle(destructive: true))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding(44)
            .frame(maxWidth: 1460, maxHeight: 860)
            .background(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color(red: 0.05, green: 0.09, blue: 0.18).opacity(0.96))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1.5)
            )
        }
        .onExitCommand {
            store.showTabsSheet = false
        }
    }
}
