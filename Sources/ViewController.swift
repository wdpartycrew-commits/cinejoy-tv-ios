import AVKit
import MediaPlayer
import SwiftUI
import UIKit
import WebKit

/**
 * iPadOS/iOS counterpart of Cinejoy-TV-Enhanced MainActivity.
 *
 * Full-screen WKWebView around cinejoy.pk with:
 * - desktop User-Agent (the site hides/breaks some controls on mobile UA)
 * - CSS removal of chat / footer e-mail / sign-in chrome (same selectors as Android v1.11)
 * - auto-hiding player controls, auto-confirm intro dialog, auto-skip recap/intro,
 *   problem recovery and keyboard/HID remote commands (ported 1:1 from TV_REMOTE_JS)
 * - Now Playing / Control Center integration via MPNowPlayingInfoCenter
 * - AirPlay route picker (AVRoutePickerView) for AirPlay-capable receivers
 * - settings sheet for start URL, User-Agent and control hide delay
 */
final class ViewController: UIViewController,
                            WKNavigationDelegate,
                            WKUIDelegate,
                            WKScriptMessageHandler,
                            UIGestureRecognizerDelegate {

    static let desktopUserAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
        + "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    private static let defaultStartURL = "https://cinejoy.pk/"
    private static let defaultHideMs = 3500

    private var webView: WKWebView!
    private var spinner: UIActivityIndicatorView!
    private var errorView: UIView!
    private var controlsStack: UIStackView!
    private var hideControlsTimer: Timer?

    private var startURL: String {
        let value = UserDefaults.standard.string(forKey: "start_url") ?? Self.defaultStartURL
        return value.isEmpty ? Self.defaultStartURL : value
    }

    private var userAgent: String {
        let value = UserDefaults.standard.string(forKey: "user_agent") ?? Self.desktopUserAgent
        return value.isEmpty ? Self.desktopUserAgent : value
    }

    private var hideMs: Int {
        let value = UserDefaults.standard.integer(forKey: "hide_ms")
        return value < 1000 ? Self.defaultHideMs : value
    }

    override func loadView() {
        let root = UIView()
        root.backgroundColor = .black
        view = root

        let config = WKWebViewConfiguration()
        config.applicationNameForUserAgent = "CinejoyTV"
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let preferences = WKPreferences()
        preferences.javaScriptEnabled = true
        preferences.javaScriptCanOpenWindowsAutomatically = true
        config.preferences = preferences

        let contentController = WKUserContentController()
        contentController.add(self, name: "cinejoyMedia")
        contentController.addUserScript(
            WKUserScript(source: cinejoyRemoteJS,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true)
        )
        config.userContentController = contentController

        let web = WKWebView(frame: .zero, configuration: config)
        web.customUserAgent = userAgent
        web.allowsBackForwardNavigationGestures = false
        web.allowsLinkPreview = false
        web.navigationDelegate = self
        web.uiDelegate = self
        web.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(web)
        webView = web

        NSLayoutConstraint.activate([
            web.topAnchor.constraint(equalTo: root.topAnchor),
            web.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            web.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])

        // Small overlay with AirPlay route picker + settings, kept clear of the notch.
        let routePicker = AVRoutePickerView()
        routePicker.activeTintColor = .white
        routePicker.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        routePicker.layer.cornerRadius = 18
        routePicker.clipsToBounds = true
        routePicker.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            routePicker.widthAnchor.constraint(equalToConstant: 44),
            routePicker.heightAnchor.constraint(equalToConstant: 44)
        ])

        let settingsButton = UIButton(type: .system)
        settingsButton.setImage(UIImage(systemName: "gearshape"), for: .normal)
        settingsButton.tintColor = .white
        settingsButton.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        settingsButton.layer.cornerRadius = 18
        settingsButton.accessibilityLabel = "Instellingen"
        settingsButton.addTarget(self, action: #selector(openSettings), for: .touchUpInside)
        NSLayoutConstraint.activate([
            settingsButton.widthAnchor.constraint(equalToConstant: 44),
            settingsButton.heightAnchor.constraint(equalToConstant: 44)
        ])

        let stack = UIStackView(arrangedSubviews: [routePicker, settingsButton])
        stack.axis = .horizontal
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        controlsStack = stack
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.safeAreaLayoutGuide.topAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: root.safeAreaLayoutGuide.trailingAnchor, constant: -8)
        ])

        spinner = UIActivityIndicatorView(style: .large)
        spinner.color = .white
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: root.centerYAnchor)
        ])

        errorView = UIView()
        errorView.backgroundColor = UIColor.black.withAlphaComponent(0.88)
        errorView.isHidden = true
        errorView.translatesAutoresizingMaskIntoConstraints = false
        let errorLabel = UILabel()
        errorLabel.text = "Kan cinejoy.pk niet laden\nTik om opnieuw te proberen"
        errorLabel.textColor = .white
        errorLabel.font = .systemFont(ofSize: 17, weight: .medium)
        errorLabel.textAlignment = .center
        errorLabel.numberOfLines = 0
        errorLabel.translatesAutoresizingMaskIntoConstraints = false
        errorView.addSubview(errorLabel)
        NSLayoutConstraint.activate([
            errorLabel.centerXAnchor.constraint(equalTo: errorView.centerXAnchor),
            errorLabel.centerYAnchor.constraint(equalTo: errorView.centerYAnchor),
            errorLabel.leadingAnchor.constraint(greaterThanOrEqualTo: errorView.leadingAnchor, constant: 24),
            errorLabel.trailingAnchor.constraint(lessThanOrEqualTo: errorView.trailingAnchor, constant: -24)
        ])
        root.addSubview(errorView)
        NSLayoutConstraint.activate([
            errorView.topAnchor.constraint(equalTo: root.topAnchor),
            errorView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            errorView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            errorView.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        errorView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(reloadPage)))

        let tap = UITapGestureRecognizer(target: self, action: #selector(showControls))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        root.addGestureRecognizer(tap)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupRemoteCommands()
        showControls()
        loadStartURL()
    }

    deinit {
        hideControlsTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "cinejoyMedia")
    }

    // MARK: - Navigation

    private func loadStartURL() {
        guard let url = URL(string: startURL) else {
            errorView.isHidden = false
            return
        }
        errorView.isHidden = true
        spinner.startAnimating()
        webView.load(URLRequest(url: url))
    }

    @objc private func reloadPage() {
        loadStartURL()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        spinner.stopAnimating()
        errorView.isHidden = true
        // Re-inject on every navigation/SPA reload; the script is idempotent.
        webView.evaluateJavaScript(cinejoyRemoteJS) { _, error in
            if let error = error {
                print("CinejoyTV-iOS: JS injection failed: \(error)")
            }
        }
        showControls()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        spinner.stopAnimating()
        errorView.isHidden = false
        print("CinejoyTV-iOS: navigation failed: \(error)")
    }

    func webView(_ webView: WKWebView,
                 didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        spinner.stopAnimating()
        errorView.isHidden = false
        print("CinejoyTV-iOS: provisional navigation failed: \(error)")
    }

    /** cinejoy.pk player popups open via target=_blank; mirror Android onCreateWindow. */
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Annuleren", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }

    // MARK: - JS bridge / Now Playing

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.name == "cinejoyMedia",
              let json = message.body as? String,
              let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        let playing = object["playing"] as? Bool ?? false
        let positionMs = (object["position"] as? NSNumber)?.doubleValue ?? 0
        let durationMs = (object["duration"] as? NSNumber)?.doubleValue ?? 0
        let title = object["title"] as? String ?? "Cinejoy"

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: positionMs / 1000.0,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
        if durationMs > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = durationMs / 1000.0
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        UIApplication.shared.isIdleTimerDisabled = playing
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in self?.runCommand("play"); return .success }
        center.pauseCommand.addTarget { [weak self] _ in self?.runCommand("pause"); return .success }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in self?.runCommand("toggle"); return .success }
        center.nextTrackCommand.addTarget { [weak self] _ in self?.runCommand("next"); return .success }
        center.previousTrackCommand.addTarget { [weak self] _ in self?.runCommand("back"); return .success }
        center.seekForwardCommand.addTarget { [weak self] _ in self?.runCommand("fwd"); return .success }
        center.seekBackwardCommand.addTarget { [weak self] _ in self?.runCommand("back"); return .success }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seekTo(event.positionTime)
            return .success
        }
    }

    private func runCommand(_ command: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.webView.evaluateJavaScript("window.__cinejoyTvCommand('\(command)')") { _, error in
                if let error = error {
                    print("CinejoyTV-iOS: command \(command) failed: \(error)")
                }
            }
            self.showControls()
        }
    }

    private func seekTo(_ seconds: TimeInterval) {
        let ms = max(0, Int(seconds * 1000))
        webView.evaluateJavaScript("window.__cinejoyTvSeekTo(\(ms))")
    }

    // MARK: - Overlay controls

    @objc private func showControls() {
        controlsStack.alpha = 1
        hideControlsTimer?.invalidate()
        hideControlsTimer = Timer.scheduledTimer(withTimeInterval: 3.5, repeats: false) { [weak self] _ in
            self?.controlsStack.alpha = 0.25
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    // MARK: - Settings

    @objc private func openSettings() {
        let settings = SettingsView(
            currentURL: startURL,
            currentUA: userAgent,
            currentHideMs: hideMs
        ) { [weak self] in
            guard let self = self else { return }
            self.webView.customUserAgent = self.userAgent
            self.loadStartURL()
        }
        let host = UIHostingController(rootView: settings)
        host.modalPresentationStyle = .formSheet
        host.preferredContentSize = CGSize(width: 460, height: 480)
        present(host, animated: true)
    }
}
