import SwiftUI

struct LoginView: View {
    @StateObject private var viewModel = AuthViewModel()
    @FocusState private var focusedField: Field?

    enum Field {
        case server, email, password
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 16) {
                Image(systemName: "music.note.house.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(.linearGradient(
                        colors: [.blue, .purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))

                Text("Muzakily")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                Text("Sign in to your music library")
                    .foregroundColor(.secondary)
            }
            .padding(.bottom, 40)

            // Form
            VStack(spacing: 20) {
                // Server URL
                VStack(alignment: .leading, spacing: 6) {
                    Text("Server URL")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    TextField("https://music.example.com", text: $viewModel.serverURL)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedField, equals: .server)
                        .textContentType(.URL)
                        .autocorrectionDisabled()
                        .onSubmit { focusedField = .email }
                }

                // Email
                VStack(alignment: .leading, spacing: 6) {
                    Text("Email")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    TextField("email@example.com", text: $viewModel.email)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedField, equals: .email)
                        .textContentType(.emailAddress)
                        .autocorrectionDisabled()
                        .onSubmit { focusedField = .password }
                }

                // Password
                VStack(alignment: .leading, spacing: 6) {
                    Text("Password")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    HStack {
                        Group {
                            if viewModel.showPassword {
                                TextField("Password", text: $viewModel.password)
                                    .textContentType(.password)
                            } else {
                                SecureField("Password", text: $viewModel.password)
                                    .textContentType(.password)
                            }
                        }
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedField, equals: .password)
                        .onSubmit { login() }

                        Button(action: {
                            viewModel.showPassword.toggle()
                            focusedField = .password
                        }) {
                            Image(systemName: viewModel.showPassword ? "eye.slash" : "eye")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(viewModel.showPassword ? "Hide password" : "Show password")
                    }
                }

                // Error message
                if let error = viewModel.error {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Login button
                Button(action: login) {
                    HStack {
                        if viewModel.isLoading {
                            ProgressView()
                                .scaleEffect(0.7)
                                .progressViewStyle(.circular)
                        }
                        Text(viewModel.isLoading ? "Signing in..." : "Sign In")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.isValid || viewModel.isLoading)
            }
            .frame(width: 300)
        }
        .padding(60)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.windowBackgroundColor))
        .onAppear {
            focusedField = .server
        }
    }

    private func login() {
        Task {
            await viewModel.login()
        }
    }
}

#Preview {
    LoginView()
}
