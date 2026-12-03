import UIKit
import WebKit

/// A normal browser that lives only on the iPad, so the iPad can be used on its own while the monitor
/// keeps showing the AirPlay pages. It is kept alive between openings, so the page is still there next time.
final class IPadBrowserViewController: UIViewController, UITextFieldDelegate, WKNavigationDelegate {
    private let webView: WKWebView
    private let urlField = UITextField()
    private let backButton = UIButton(type: .system)
    private let forwardButton = UIButton(type: .system)
    private let reloadButton = UIButton(type: .system)
    private let progress = UIProgressView(progressViewStyle: .bar)
    private var observers: [NSKeyValueObservation] = []
    /// Called after the browser is closed (the trackpad screen gets the keyboard back).
    var onClose: (() -> Void)?

    init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.preferences.isElementFullscreenEnabled = true
        webView = WKWebView(frame: .zero, configuration: config)
        // Same browser identity as the monitor pages. A bare web view has no "Safari" in its name, so Google
        // thinks it is an old browser and sends its plain basic page.
        webView.customUserAgent = DisplayController.desktopUserAgent
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = self
        // JavaScript alerts, camera and microphone questions are shown on the iPad like everywhere else.
        webView.uiDelegate = PermissionBridge.shared
        view.addSubview(webView)

        let closeButton = UIButton(type: .system)
        closeButton.setTitle("Close", for: .normal)
        closeButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        configure(backButton, symbol: "chevron.left", action: #selector(goBack))
        configure(forwardButton, symbol: "chevron.right", action: #selector(goForward))
        configure(reloadButton, symbol: "arrow.clockwise", action: #selector(reloadOrStop))

        urlField.placeholder = "Search or enter address (iPad only)"
        urlField.borderStyle = .roundedRect
        urlField.autocapitalizationType = .none
        urlField.autocorrectionType = .no
        urlField.keyboardType = .webSearch
        urlField.returnKeyType = .go
        urlField.clearButtonMode = .whileEditing
        urlField.delegate = self

        let bar = UIStackView(arrangedSubviews: [closeButton, backButton, forwardButton, urlField, reloadButton])
        bar.axis = .horizontal
        bar.spacing = 14
        bar.alignment = .center
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)

        progress.translatesAutoresizingMaskIntoConstraints = false
        progress.isHidden = true
        view.addSubview(progress)

        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            bar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            bar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            bar.heightAnchor.constraint(equalToConstant: 40),
            progress.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 6),
            progress.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progress.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.topAnchor.constraint(equalTo: progress.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        ])

        observers = [
            webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] web, _ in self?.backButton.isEnabled = web.canGoBack },
            webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] web, _ in self?.forwardButton.isEnabled = web.canGoForward },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] web, _ in self?.progress.setProgress(Float(web.estimatedProgress), animated: true) },
            webView.observe(\.isLoading, options: [.initial, .new]) { [weak self] web, _ in
                self?.progress.isHidden = !web.isLoading
                let symbol = web.isLoading ? "xmark" : "arrow.clockwise"
                self?.reloadButton.setImage(UIImage(systemName: symbol), for: .normal)
            },
            webView.observe(\.url, options: [.new]) { [weak self] web, _ in
                guard let self = self, !self.urlField.isFirstResponder, let address = web.url?.absoluteString else { return }
                self.urlField.text = address
            }
        ]

        if webView.url == nil, let start = URL(string: "https://www.google.com") {
            webView.load(URLRequest(url: start))
        }
    }

    private func configure(_ button: UIButton, symbol: String, action: Selector) {
        button.setImage(UIImage(systemName: symbol), for: .normal)
        button.setPreferredSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold), forImageIn: .normal)
        button.addTarget(self, action: action, for: .touchUpInside)
        button.widthAnchor.constraint(equalToConstant: 36).isActive = true
    }

    @objc private func closeTapped() {
        urlField.resignFirstResponder()
        dismiss(animated: true) { [weak self] in self?.onClose?() }
    }

    @objc private func goBack() { webView.goBack() }
    @objc private func goForward() { webView.goForward() }
    @objc private func reloadOrStop() {
        if webView.isLoading { webView.stopLoading() } else { webView.reload() }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        guard let text = textField.text?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return true }
        var address = text
        if !address.hasPrefix("http://") && !address.hasPrefix("https://") {
            if address.contains(".") && !address.contains(" ") {
                address = "https://" + address
            } else {
                let encoded = address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? address
                address = "https://www.google.com/search?q=\(encoded)"
            }
        }
        if let url = URL(string: address) { webView.load(URLRequest(url: url)) }
        return true
    }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        DispatchQueue.main.async { textField.selectAll(nil) }
    }
}
