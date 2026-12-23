import SwiftUI

struct SettingsView: View {
    @State private var startURL: String
    @State private var userAgent: String
    @State private var hideMs: Int
    private let onApply: () -> Void
    @Environment(\.presentationMode) private var presentation

    init(currentURL: String, currentUA: String, currentHideMs: Int, onApply: @escaping () -> Void) {
        _startURL = State(initialValue: currentURL)
        _userAgent = State(initialValue: currentUA)
        _hideMs = State(initialValue: currentHideMs)
        self.onApply = onApply
    }

    var body: some View {
        NavigationView {
            Form {
                Section("Start-URL") {
                    TextField("https://cinejoy.pk/", text: $startURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .disableAutocorrection(true)
                }
                Section("User-Agent") {
                    TextField("User-Agent", text: $userAgent)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                }
                Section("Playerbediening verbergen na") {
                    Stepper(value: $hideMs, in: 1000...10000, step: 500) {
                        Text("\(hideMs) ms")
                    }
                }
                Section {
                    Button("Standaardwaarden herstellen") {
                        startURL = "https://cinejoy.pk/"
                        userAgent = ViewController.desktopUserAgent
                        hideMs = 3500
                    }
                    Button("Opslaan en herladen") {
                        UserDefaults.standard.set(startURL, forKey: "start_url")
                        UserDefaults.standard.set(userAgent, forKey: "user_agent")
                        UserDefaults.standard.set(hideMs, forKey: "hide_ms")
                        presentation.wrappedValue.dismiss()
                        onApply()
                    }
                }
            }
            .navigationTitle("Cinejoy Instellingen")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Sluiten") { presentation.wrappedValue.dismiss() }
                }
            }
        }
    }
}
