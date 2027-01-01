import SwiftUI

struct WebInputSheet: View {
    let title: String
    let subtitle: String
    let placeholder: String
    let initialValue: String
    let isPassword: Bool
    let submitButtonTitle: String
    let onSubmit: (String) -> Void
    let onCancel: () -> Void

    @State private var text: String = ""
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.76)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.system(size: 21))
                        .foregroundColor(.white.opacity(0.68))
                }

                Group {
                    if isPassword {
                        SecureField(placeholder, text: $text)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .submitLabel(.go)
                            .onSubmit {
                                onSubmit(text)
                            }
                    } else {
                        TextField(placeholder, text: $text)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .keyboardType(.URL)
                            .submitLabel(.go)
                            .onSubmit {
                                onSubmit(text)
                            }
                    }
                }
                .font(.system(size: 28))
                .focused($isFieldFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                HStack(spacing: 18) {
                    Button {
                        onSubmit(text)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.right.circle.fill")
                            Text(submitButtonTitle)
                                .font(.system(size: 23, weight: .bold))
                        }
                        .padding(.horizontal, 36)
                        .frame(height: 68)
                    }
                    .buttonStyle(TVPillButtonStyle(prominent: true))

                    if !text.isEmpty {
                        Button {
                            text = ""
                            isFieldFocused = true
                        } label: {
                            Text("Clear")
                                .font(.system(size: 22, weight: .semibold))
                                .padding(.horizontal, 28)
                                .frame(height: 68)
                        }
                        .buttonStyle(TVPillButtonStyle())
                    }

                    Button {
                        onCancel()
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 22, weight: .semibold))
                            .padding(.horizontal, 28)
                            .frame(height: 68)
                    }
                    .buttonStyle(TVPillButtonStyle())

                    Spacer()
                }
            }
            .padding(44)
            .frame(maxWidth: 980)
            .background(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color(red: 0.05, green: 0.09, blue: 0.18).opacity(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.65), radius: 36, y: 14)
        }
        .onAppear {
            text = initialValue
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                isFieldFocused = true
            }
        }
        .onExitCommand {
            onCancel()
        }
    }
}
