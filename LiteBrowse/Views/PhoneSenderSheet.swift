import SwiftUI

struct PhoneSenderSheet: View {
    @EnvironmentObject private var store: BrowserStore
    @EnvironmentObject private var phoneServer: PhoneRemoteServer

    var body: some View {
        ZStack {
            Color.black.opacity(0.78)
                .ignoresSafeArea()

            HStack(spacing: 52) {
                // QR card
                VStack(spacing: 18) {
                    if let url = phoneServer.serverURL,
                       let qrImage = QRCodeGenerator.image(from: url, size: 420) {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 340, height: 340)
                            .padding(24)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(Color.white.opacity(0.1))
                            .frame(width: 388, height: 388)
                            .overlay {
                                if let err = phoneServer.statusError {
                                    Text(err)
                                        .font(.system(size: 18))
                                        .foregroundColor(.orange)
                                        .multilineTextAlignment(.center)
                                        .padding(24)
                                } else {
                                    ProgressView()
                                        .scaleEffect(1.6)
                                }
                            }
                    }

                    if let url = phoneServer.serverURL {
                        Text(url)
                            .font(.system(size: 24, weight: .bold, design: .monospaced))
                            .foregroundColor(.cyan)
                    }
                }

                // Instructions & controls
                VStack(alignment: .leading, spacing: 24) {
                    Text("Send Links from Your Phone")
                        .font(.system(size: 38, weight: .bold))
                        .foregroundColor(.white)

                    VStack(alignment: .leading, spacing: 14) {
                        instructionRow("1", "Connect your phone to the same Wi-Fi network as this Apple TV.")
                        instructionRow("2", "Scan the QR code with your phone camera (or open the address shown).")
                        instructionRow("3", "Paste any link, search Google, save bookmarks, or control scrolling right from your phone.")
                    }

                    if let event = phoneServer.lastClientEvent {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text(event)
                                .font(.system(size: 20, weight: .medium))
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    }

                    HStack(spacing: 18) {
                        Button {
                            phoneServer.keepServerActive.toggle()
                            if phoneServer.keepServerActive && !phoneServer.isRunning {
                                phoneServer.start()
                            } else if !phoneServer.keepServerActive && phoneServer.isRunning {
                                phoneServer.stop()
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: phoneServer.isRunning ? "wifi" : "wifi.slash")
                                Text(phoneServer.isRunning ? "Keep Running: ON" : "Server Stopped")
                                    .font(.system(size: 21, weight: .semibold))
                            }
                            .padding(.horizontal, 26)
                            .frame(height: 68)
                        }
                        .buttonStyle(TVPillButtonStyle())

                        Button {
                            store.showPhoneSender = false
                        } label: {
                            Text("Done")
                                .font(.system(size: 22, weight: .semibold))
                                .padding(.horizontal, 36)
                                .frame(height: 68)
                        }
                        .buttonStyle(TVPillButtonStyle(prominent: true))
                    }
                    .padding(.top, 6)
                }
                .frame(maxWidth: 640)
            }
            .padding(48)
            .background(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(Color(red: 0.05, green: 0.09, blue: 0.18).opacity(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.65), radius: 36, y: 14)
        }
        .onAppear {
            phoneServer.attach(store: store)
            if phoneServer.keepServerActive && !phoneServer.isRunning {
                phoneServer.start()
            }
        }
        .onExitCommand {
            store.showPhoneSender = false
        }
    }

    private func instructionRow(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(number)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(Color(red: 0.02, green: 0.08, blue: 0.16))
                .frame(width: 34, height: 34)
                .background(Color.cyan, in: Circle())
            Text(text)
                .font(.system(size: 22))
                .foregroundColor(.white.opacity(0.84))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
