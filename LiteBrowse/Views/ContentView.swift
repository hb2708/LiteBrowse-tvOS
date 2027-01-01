import SwiftUI

struct TVPillButtonStyle: ButtonStyle {
    var prominent: Bool = false
    var destructive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        TVPillButtonBody(configuration: configuration, prominent: prominent, destructive: destructive)
    }
}

private struct TVPillButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let prominent: Bool
    let destructive: Bool
    @Environment(\.isFocused) private var isFocused

    private var backgroundColor: Color {
        if destructive {
            return isFocused ? Color.red.opacity(0.9) : Color.red.opacity(0.22)
        }
        if prominent {
            return isFocused ? Color(red: 0.22, green: 0.74, blue: 0.97) : Color(red: 0.05, green: 0.65, blue: 0.91)
        }
        return isFocused ? Color.white.opacity(0.22) : Color.white.opacity(0.09)
    }

    private var foregroundColor: Color {
        if prominent && !destructive {
            return Color(red: 0.02, green: 0.07, blue: 0.14)
        }
        return .white
    }

    var body: some View {
        configuration.label
            .foregroundColor(foregroundColor)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isFocused ? Color(red: 0.49, green: 0.83, blue: 0.99) : Color.white.opacity(0.14),
                        lineWidth: isFocused ? 3 : 1
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.96 : (isFocused ? 1.04 : 1.0))
            .shadow(color: isFocused ? Color.cyan.opacity(0.35) : .clear, radius: 14, y: 6)
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: BrowserStore
    @EnvironmentObject private var phoneServer: PhoneRemoteServer

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.05, blue: 0.10)
                .ignoresSafeArea()

            // Always-mounted web stage so pages stay loaded when switching overlays
            WebViewStage(store: store)
                .ignoresSafeArea()

            // Fallback warning if WebKit runtime is unavailable
            if !store.isWebAvailable && !store.isAnyOverlayPresented {
                webUnavailableBanner
            }

            // Load error pill (when page fails)
            if let errorMsg = store.activeTab.errorMessage,
               !store.isAnyOverlayPresented,
               !store.activeTab.isBlankStartPage {
                errorBanner(errorMsg)
            }

            // Ultra-thin loading progress bar along top edge
            if store.activeTab.isLoading && !store.showStartPage {
                VStack {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Color.clear
                            LinearGradient(
                                colors: [Color.cyan, Color.blue],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: max(12, geo.size.width * max(0.05, store.activeTab.progress)))
                        }
                    }
                    .frame(height: 4)
                    Spacer()
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }

            // Floating virtual cursor in Cursor mode
            if !store.isAnyOverlayPresented && store.controlMode == .cursor && store.isWebAvailable {
                CursorPointer(isHoveringClickable: store.isHoveringClickable)
                    .position(store.cursorPosition)
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
            }

            // Minimalist bottom-right control hint badge
            if !store.isAnyOverlayPresented && store.showHintBadge {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        HStack(spacing: 12) {
                            Image(systemName: store.controlMode.systemImage)
                                .foregroundColor(.cyan)
                            Text("\(store.controlMode.label)  •  Play/Pause: Menu  •  Hold Select: Switch Mode")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundColor(.white.opacity(0.9))
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                        .padding(.trailing, 42)
                        .padding(.bottom, 30)
                    }
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }

            // Center-top transient toast
            if let toast = store.hudToast {
                VStack {
                    Text(toast)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .background(Color(red: 0.05, green: 0.12, blue: 0.24).opacity(0.92), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.cyan.opacity(0.65), lineWidth: 1.5))
                        .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                        .padding(.top, 36)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .move(edge: .top)))
                .zIndex(90)
            }

            // Overlays
            if store.showStartPage {
                StartPageView()
                    .disabled(store.showQuickMenu || store.showTabsSheet || store.showPhoneSender || store.showURLInput || store.activeTextInput != nil)
                    .transition(.opacity)
                    .zIndex(20)
            }

            if store.showQuickMenu {
                QuickMenuView()
                    .disabled(store.showTabsSheet || store.showPhoneSender || store.showURLInput || store.activeTextInput != nil)
                    .transition(.opacity)
                    .zIndex(30)
            }

            if store.showTabsSheet {
                TabsSheetView()
                    .disabled(store.showPhoneSender || store.showURLInput || store.activeTextInput != nil)
                    .transition(.opacity)
                    .zIndex(40)
            }

            if store.showPhoneSender {
                PhoneSenderSheet()
                    .disabled(store.showURLInput || store.activeTextInput != nil)
                    .transition(.opacity)
                    .zIndex(50)
            }

            if store.showURLInput {
                WebInputSheet(
                    title: "Open Website or Search",
                    subtitle: "Enter a URL (like apple.com) or search terms",
                    placeholder: "https://example.com or search...",
                    initialValue: store.activeTab.isBlankStartPage ? "" : store.activeTab.urlString,
                    isPassword: false,
                    submitButtonTitle: "Go",
                    onSubmit: { value in
                        store.showURLInput = false
                        store.open(value)
                    },
                    onCancel: {
                        store.showURLInput = false
                    }
                )
                .zIndex(60)
            }

            if let inputReq = store.activeTextInput {
                WebInputSheet(
                    title: inputReq.label,
                    subtitle: "Press Submit to fill this field on the web page",
                    placeholder: inputReq.placeholder.isEmpty ? "Type here..." : inputReq.placeholder,
                    initialValue: inputReq.initialValue,
                    isPassword: inputReq.isPassword,
                    submitButtonTitle: "Submit",
                    onSubmit: { value in
                        store.submitWebTextInput(inputReq, value: value, submitForm: true)
                    },
                    onCancel: {
                        store.activeTextInput = nil
                    }
                )
                .zIndex(70)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: store.showStartPage)
        .animation(.easeInOut(duration: 0.18), value: store.showQuickMenu)
        .animation(.easeInOut(duration: 0.18), value: store.showTabsSheet)
        .animation(.easeInOut(duration: 0.18), value: store.showPhoneSender)
        .animation(.easeInOut(duration: 0.16), value: store.hudToast)
        .animation(.easeInOut(duration: 0.25), value: store.showHintBadge)
    }

    private var webUnavailableBanner: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 46))
                .foregroundColor(.yellow)
            Text("WebKit Unavailable on This tvOS Version")
                .font(.system(size: 32, weight: .bold))
            Text("LiteBrowse loads Apple's built-in WKWebView at runtime. This system build did not expose WebKit.")
                .font(.system(size: 22))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 780)
        }
        .padding(44)
        .background(Color(red: 0.06, green: 0.10, blue: 0.20).opacity(0.96), in: RoundedRectangle(cornerRadius: 28))
    }

    private func errorBanner(_ message: String) -> some View {
        VStack {
            HStack(spacing: 14) {
                Image(systemName: "wifi.exclamationmark")
                    .foregroundColor(.orange)
                    .font(.system(size: 24))
                Text(message)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(2)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
            .background(Color(red: 0.14, green: 0.08, blue: 0.08).opacity(0.94), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.orange.opacity(0.55), lineWidth: 1.5))
            .padding(.top, 92)
            Spacer()
        }
        .allowsHitTesting(false)
    }
}

private struct CursorPointer: View {
    let isHoveringClickable: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isHoveringClickable ? Color.cyan.opacity(0.35) : Color.white.opacity(0.22))
                .frame(width: isHoveringClickable ? 44 : 32, height: isHoveringClickable ? 44 : 32)
            Circle()
                .strokeBorder(isHoveringClickable ? Color.cyan : Color.white.opacity(0.9), lineWidth: 3)
                .frame(width: isHoveringClickable ? 38 : 26, height: isHoveringClickable ? 38 : 26)
            Circle()
                .fill(isHoveringClickable ? Color.white : Color.cyan)
                .frame(width: 8, height: 8)
        }
        .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
        .animation(.easeOut(duration: 0.12), value: isHoveringClickable)
    }
}
