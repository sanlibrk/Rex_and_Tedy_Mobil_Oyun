import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let intro = LaunchIntroViewController { [weak window] in
            guard let window else { return }
            let menu = ModeSelectionViewController()
            if UIAccessibility.isReduceMotionEnabled {
                window.rootViewController = menu
            } else {
                UIView.transition(with: window, duration: 0.28,
                                  options: [.transitionCrossDissolve, .allowAnimatedContent]) {
                    window.rootViewController = menu
                }
            }
        }
        window.rootViewController = intro
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

/// A short, genuine launch-only scene with the game's original character art.
/// This is not an artificial loading screen: the normal interactive menu
/// follows automatically, including when Reduce Motion is enabled.
private final class LaunchIntroViewController: UIViewController {
    private let finished: () -> Void
    private let rex = UIImageView(image: UIImage(named: "Rex"))
    private let teddy = UIImageView(image: UIImage(named: "Teddy"))
    private let titleLabel = UILabel()
    private let glow = UIView()
    private var started = false
    private var ended = false

    init(finished: @escaping () -> Void) {
        self.finished = finished
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.045, green: 0.075, blue: 0.14, alpha: 1)
        view.accessibilityIdentifier = "launch.intro"
        let backdrop = UIImageView(image: UIImage(named: "MainMenuBackdrop"))
        backdrop.contentMode = .scaleAspectFill
        backdrop.clipsToBounds = true
        let veil = UIView()
        veil.backgroundColor = UIColor(red: 0.025, green: 0.05, blue: 0.105, alpha: 0.73)
        for layer in [backdrop as UIView, veil] {
            layer.isAccessibilityElement = false
            layer.isUserInteractionEnabled = false
            layer.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(layer)
            NSLayoutConstraint.activate([
                layer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                layer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                layer.topAnchor.constraint(equalTo: view.topAnchor),
                layer.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }

        let area = view.safeAreaLayoutGuide
        glow.translatesAutoresizingMaskIntoConstraints = false
        glow.backgroundColor = UIColor(red: 0.99, green: 0.78, blue: 0.40, alpha: 0.12)
        glow.layer.cornerRadius = 92
        glow.layer.borderColor = UIColor(red: 1, green: 0.82, blue: 0.48, alpha: 0.23).cgColor
        glow.layer.borderWidth = 2
        glow.isAccessibilityElement = false
        view.addSubview(glow)

        for portrait in [rex, teddy] {
            portrait.translatesAutoresizingMaskIntoConstraints = false
            portrait.contentMode = .scaleAspectFit
            portrait.isAccessibilityElement = false
            portrait.setContentHuggingPriority(.defaultLow, for: .horizontal)
        }
        let portraits = UIStackView(arrangedSubviews: [rex, teddy])
        portraits.axis = .horizontal
        portraits.distribution = .fillEqually
        portraits.alignment = .fill
        portraits.spacing = 12
        let mark = UIImageView(image: UIImage(systemName: "sparkle"))
        mark.tintColor = UIColor(red: 1, green: 0.82, blue: 0.48, alpha: 1)
        mark.contentMode = .scaleAspectFit
        mark.isAccessibilityElement = false

        titleLabel.text = "Rex & Teddy"
        titleLabel.textColor = .white
        titleLabel.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 42, weight: .black))
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 1
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.55
        titleLabel.accessibilityTraits.insert(.header)

        let brand = UIStackView(arrangedSubviews: [mark, portraits, titleLabel])
        brand.axis = .vertical
        brand.alignment = .center
        brand.spacing = 6
        brand.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(brand)
        // Proportional art size keeps the complete brand in very short
        // landscape windows; the 200-point height is only an upper limit.
        let preferred = portraits.heightAnchor.constraint(equalTo: area.heightAnchor, multiplier: 0.46)
        preferred.priority = .defaultHigh
        let titleLimit = titleLabel.heightAnchor.constraint(lessThanOrEqualTo: area.heightAnchor, multiplier: 0.28)
        titleLimit.priority = .defaultHigh
        NSLayoutConstraint.activate([
            brand.centerXAnchor.constraint(equalTo: area.centerXAnchor),
            brand.centerYAnchor.constraint(equalTo: area.centerYAnchor),
            brand.leadingAnchor.constraint(greaterThanOrEqualTo: area.leadingAnchor, constant: 16),
            brand.trailingAnchor.constraint(lessThanOrEqualTo: area.trailingAnchor, constant: -16),
            brand.topAnchor.constraint(greaterThanOrEqualTo: area.topAnchor, constant: 4),
            brand.bottomAnchor.constraint(lessThanOrEqualTo: area.bottomAnchor, constant: -4),
            mark.heightAnchor.constraint(equalToConstant: 22),
            mark.widthAnchor.constraint(equalToConstant: 22),
            portraits.widthAnchor.constraint(equalTo: portraits.heightAnchor, multiplier: 2.15),
            portraits.heightAnchor.constraint(lessThanOrEqualToConstant: 200),
            portraits.widthAnchor.constraint(lessThanOrEqualTo: area.widthAnchor, constant: -44),
            titleLabel.widthAnchor.constraint(lessThanOrEqualTo: area.widthAnchor, constant: -32),
            glow.centerXAnchor.constraint(equalTo: portraits.centerXAnchor),
            glow.centerYAnchor.constraint(equalTo: portraits.centerYAnchor),
            glow.widthAnchor.constraint(equalToConstant: 184),
            glow.heightAnchor.constraint(equalTo: glow.widthAnchor),
            preferred, titleLimit
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard !started, !UIAccessibility.isReduceMotionEnabled else { return }
        rex.transform = CGAffineTransform(translationX: -60, y: 10).scaledBy(x: 0.9, y: 0.9)
        teddy.transform = CGAffineTransform(translationX: 60, y: 10).scaledBy(x: 0.9, y: 0.9)
        titleLabel.transform = CGAffineTransform(translationX: 0, y: 12)
        rex.alpha = 0; teddy.alpha = 0; titleLabel.alpha = 0
        glow.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        GameAudio.shared.beginStartup()
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        if !reduceMotion {
            UIView.animate(withDuration: 0.84, delay: 0,
                           usingSpringWithDamping: 0.78, initialSpringVelocity: 0.16,
                           options: [.curveEaseOut, .allowUserInteraction]) {
                self.rex.transform = .identity
                self.teddy.transform = .identity
                self.rex.alpha = 1
                self.teddy.alpha = 1
                self.glow.transform = .identity
            }
            UIView.animate(withDuration: 0.36, delay: 0.39, options: [.curveEaseOut]) {
                self.titleLabel.alpha = 1
                self.titleLabel.transform = .identity
            }
        } else {
            // A Reduce Motion preference change between appearance events
            // must not accidentally leave the title or portraits transparent.
            rex.transform = .identity; teddy.transform = .identity
            titleLabel.transform = .identity; glow.transform = .identity
            rex.alpha = 1; teddy.alpha = 1; titleLabel.alpha = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 1.10 : 1.65)) { [weak self] in
            self?.showMenu()
        }
    }

    private func showMenu() {
        guard !ended else { return }
        ended = true
        finished()
    }
}
