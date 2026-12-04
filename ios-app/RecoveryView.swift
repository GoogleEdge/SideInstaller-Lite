import SwiftUI
import UniformTypeIdentifiers

struct RecoveryView: View {
    @Environment(Engine.self) private var engine
    @AppStorage(Engine.recoveryCheckpointKey) private var recoveryCheckpoint = ""
    @State private var choosingFile = false
    @State private var working = false
    @State private var appleID = ""
    @State private var password = ""
    @State private var signedIn = false
    @State private var error: String?

    private let stages: [Step] = [.download, .connect, .sign, .install, .writePairing]

    var body: some View {
        NavigationStack {
            Form {
                Section("1. 本机配对文件") {
                    if engine.hasPairingFile, let name = engine.importedPairingName {
                        Label(name, systemImage: "checkmark.shield")
                    }
                    Button(engine.hasPairingFile ? "替换配对文件" : "从文件导入") {
                        choosingFile = true
                    }
                    Text("导入前请连接 LocalDevVPN。应用会先向本机验证配对，再保存文件。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .disabled(working)

                Section("2. Apple ID") {
                    if signedIn {
                        Label(appleID, systemImage: "person.crop.circle.badge.checkmark")
                        Button("切换账号") {
                            signedIn = false
                            engine.forgetAppleSession()
                        }
                    } else {
                        TextField("Apple ID 邮件地址", text: $appleID)
                            .keyboardType(.emailAddress)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField("Apple ID 密码", text: $password)
                            .textContentType(.password)
                        Button("登录") {
                            perform {
                                defer { password = "" }
                                try await engine.signInForRecovery(appleID: appleID, password: password)
                                signedIn = true
                            }
                        }
                        .disabled(appleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
                    }
                }
                .disabled(working || !engine.hasPairingFile || engine.importedPairingName == nil)

                Section {
                    Button(engine.finished ? "重新安装官方合并版" : "下载、签名并安装") {
                        perform { try await engine.installRecoveryBundle() }
                    }
                    .disabled(working || !signedIn || !engine.hasPairingFile)

                    if working { ProgressView() }
                    if !working, !recoveryCheckpoint.isEmpty {
                        Label("上次中断于：\(recoveryCheckpoint)", systemImage: "clock.arrow.circlepath")
                            .foregroundStyle(.secondary)
                    }
                    if engine.isRunning || engine.finished || error != nil {
                        ForEach(stages) { step in
                            if let state = engine.stepStates[step], state != .pending {
                                Label(step.title(for: .liveContainer), systemImage: symbol(for: state))
                            }
                        }
                        if engine.stepStates[.install] == .active, engine.installProgress > 0 {
                            ProgressView(value: engine.installProgress)
                        }
                    }
                    if engine.finished {
                        Label("合并版已安装", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("如系统提示，请在「设置 → 通用 → VPN 与设备管理」信任开发者后启动。")
                        Text("如果内置 SideStore 登录时闪退，请在 Settings → User Customizations 关闭 On-Device Anisette。")
                        Link("合并版首次设置", destination: URL(string: "https://livecontainer.github.io/docs/installation/lc_sidestore")!)
                    }
                } header: {
                    Text("3. LiveContainer + SideStore")
                } footer: {
                    Text("请使用原签名的账号和开发团队。独立 SideStore 的旧数据会留在原应用中。")
                }

                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("SideInstaller Lite")
            .sheet(isPresented: $choosingFile) {
                FileImporterRepresentableView(allowedContentTypes: [.mobileDevicePairing, .propertyList]) { urls in
                    choosingFile = false
                    guard let url = urls.first else { return }
                    perform { try await engine.importRecoveryPairing(url) }
                }
            }
            .sheet(isPresented: Binding(
                get: { engine.twoFactor != nil || engine.teamQuestion != nil },
                set: { _ in }
            )) {
                Group {
                    if let phase = engine.twoFactor {
                        TwoFactorSheet(phase: phase)
                    } else if let question = engine.teamQuestion {
                        TeamSheet(question: question)
                    }
                }
                .interactiveDismissDisabled()
            }
        }
        .onAppear { appleID = engine.appleID }
    }

    private func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !working else { return }
        working = true
        error = nil
        Task { @MainActor in
            defer { working = false }
            do {
                try await operation()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func symbol(for state: StepState) -> String {
        switch state {
        case .pending: "circle"
        case .active, .waiting: "arrow.clockwise"
        case .done: "checkmark.circle"
        case .failed: "xmark.circle"
        }
    }
}
