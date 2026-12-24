import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    let result = super.application(application, didFinishLaunchingWithOptions: launchOptions)

    // Main.storyboard 先创建 FlutterViewController；这里把它交给原生
    // UITabBarController 托管，让 iOS 26 直接使用系统 Liquid Glass TabBar。
    if let window = self.window,
       let flutterViewController = window.rootViewController as? FlutterViewController {
      let rootController = CourseHelperTabBarController(flutterViewController: flutterViewController)
      window.rootViewController = rootController
      window.makeKeyAndVisible()
    }

    return result
  }
}

/// 只负责显示原生 TabBar 的容器。
/// 整个 App 仍然只有一个 Flutter 引擎：FlutterViewController 始终挂在
/// UITabBarController 自己下面，切换 Tab 时只切原生 Tab 并通知 Flutter
/// 切换 IndexedStack，绝不移动 FlutterViewController，避免 FlutterView
/// 被移除再加回后渲染表面丢失、页面变白。
final class CourseHelperTabBarController: UITabBarController, UITabBarControllerDelegate {
  private static let channelName = "com.anerycoft.course_helper/native_tab_bar"

  private let flutterViewController: FlutterViewController
  private let tabChannel: FlutterMethodChannel
  private let coursesController = UIViewController()
  private let accountsController = UIViewController()

  private var isNativeTabBarVisible = true
  private var isChangingTabBarVisibility = false
  private var lastReportedInset: CGFloat = -1
  private var lastReportedTopInset: CGFloat = -1

  init(flutterViewController: FlutterViewController) {
    self.flutterViewController = flutterViewController
    self.tabChannel = FlutterMethodChannel(
      name: CourseHelperTabBarController.channelName,
      binaryMessenger: flutterViewController.binaryMessenger
    )
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()

    view.backgroundColor = .systemBackground
    coursesController.view.backgroundColor = .clear
    accountsController.view.backgroundColor = .clear
    coursesController.view.isUserInteractionEnabled = false
    accountsController.view.isUserInteractionEnabled = false

    configureTabs()
    delegate = self
    setupChannel()
    attachFlutter()
  }

  private func configureTabs() {
    // 与 Flutter 端 ColorScheme.fromSeed(Colors.deepPurple) 的 primary 保持一致。
    tabBar.tintColor = UIColor { trait in
      if trait.userInterfaceStyle == .dark {
        return UIColor(red: 0xD0 / 255.0, green: 0xBC / 255.0, blue: 0xFF / 255.0, alpha: 1)
      }
      return UIColor(red: 0x67 / 255.0, green: 0x50 / 255.0, blue: 0xA4 / 255.0, alpha: 1)
    }

#if compiler(>=6.0)
    if #available(iOS 18.0, *) {
      mode = .tabBar
    }

    if #available(iOS 18.0, *) {
      let courses = coursesController
      let accounts = accountsController
      let coursesTab = UITab(
        title: "课程",
        image: UIImage(systemName: "graduationcap.fill"),
        identifier: "courses"
      ) { _ in courses }
      let accountsTab = UITab(
        title: "账号",
        image: UIImage(systemName: "person.crop.circle.fill"),
        identifier: "accounts"
      ) { _ in accounts }

      tabs = [coursesTab, accountsTab]
      selectedIndex = 0
      return
    }
#endif

    // iOS 15 - 17 的兼容路径（同样走系统 UITabBarController）。
    coursesController.tabBarItem = UITabBarItem(
      title: "课程",
      image: UIImage(systemName: "graduationcap.fill"),
      tag: 0
    )
    accountsController.tabBarItem = UITabBarItem(
      title: "账号",
      image: UIImage(systemName: "person.crop.circle.fill"),
      tag: 1
    )
    viewControllers = [coursesController, accountsController]
    selectedIndex = 0
  }

  private func setupChannel() {
    tabChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }

      switch call.method {
      case "getTabBarHeight":
        result(Double(self.currentTabBarInset()))
      case "getSafeAreaTop":
        result(Double(self.currentSafeAreaTop()))
      case "setTabBarVisible":
        let visible = (call.arguments as? Bool) ?? true
        self.setNativeTabBarVisible(visible, animated: true)
        result(nil)
      case "selectTab":
        guard let index = call.arguments as? Int,
              let controllers = self.viewControllers,
              index >= 0,
              index < controllers.count else {
          result(nil)
          return
        }
        self.selectedIndex = index
        self.ensureFlutterBehindTabBar()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - UITabBarControllerDelegate

  func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
    ensureFlutterBehindTabBar()
    DispatchQueue.main.async { [weak self] in
      self?.ensureFlutterBehindTabBar()
    }
    tabChannel.invokeMethod("selectTab", arguments: selectedIndex)
    reportTabBarInset(force: true)
  }

  // MARK: - Flutter 宿主

  private func attachFlutter() {
    guard flutterViewController.parent !== self else { return }

    addChild(flutterViewController)
    let flutterView = flutterViewController.view!
    flutterView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(flutterView)
    NSLayoutConstraint.activate([
      flutterView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      flutterView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      flutterView.topAnchor.constraint(equalTo: view.topAnchor),
      flutterView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
    flutterViewController.didMove(toParent: self)
    ensureFlutterBehindTabBar()
    reportSafeAreaTop(force: true)
  }

  /// 找到 UITabBarController 内部承载悬浮 TabBar 的最外层容器。
  /// iOS 26 的 Liquid Glass TabBar 不是直接挂在 controller.view 上，
  /// 直接 bringSubviewToFront(tabBar) 只会调整容器内部层级，容器本身仍被 FlutterView 盖住。
  private func topLevelTabBarContainer() -> UIView? {
    var current: UIView? = tabBar
    while let v = current, let parent = v.superview {
      if parent === view { return v }
      current = parent
    }
    return nil
  }

  private func ensureFlutterBehindTabBar() {
    guard isViewLoaded else { return }
    let flutterView = flutterViewController.view!
    guard let container = topLevelTabBarContainer() else {
      view.bringSubviewToFront(flutterView)
      return
    }
    if view.subviews.last !== container {
      view.bringSubviewToFront(container)
    }
    let subs = view.subviews
    if let fi = subs.firstIndex(of: flutterView),
       let ci = subs.firstIndex(of: container),
       fi == ci - 1 {
      return
    }
    // Flutter 必须位于系统占位内容容器之上（否则点击事件被占位页容器拦截），
    // 同时又必须在悬浮 TabBar 容器之下（否则 TabBar 被盖住）。
    view.insertSubview(flutterView, belowSubview: container)
  }

  // MARK: - 安全区

  private func currentSafeAreaTop() -> CGFloat {
    guard isViewLoaded else { return 0 }
    return max(view.safeAreaInsets.top, view.window?.safeAreaInsets.top ?? 0)
  }

  private func reportSafeAreaTop(force: Bool = false) {
    guard isViewLoaded else { return }
    let top = currentSafeAreaTop()
    if force || abs(top - lastReportedTopInset) > 0.5 {
      lastReportedTopInset = top
      tabChannel.invokeMethod("setSafeAreaTop", arguments: Double(top))
    }
  }

  // MARK: - 高度同步与显隐

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    ensureFlutterBehindTabBar()
    reportSafeAreaTop()
    reportTabBarInset()
  }

  private func currentTabBarInset() -> CGFloat {
    guard isViewLoaded,
          isNativeTabBarVisible,
          !tabBar.isHidden,
          view.bounds.height > 0 else {
      return 0
    }

    let tabFrame = tabBar.convert(tabBar.bounds, to: view)
    guard tabFrame.minY > 0 else { return 0 }
    return max(0, view.bounds.height - tabFrame.minY)
  }

  private func reportTabBarInset(force: Bool = false) {
    guard isViewLoaded else { return }
    if isChangingTabBarVisibility && !force { return }
    let inset = currentTabBarInset()
    if force || abs(inset - lastReportedInset) > 0.5 {
      lastReportedInset = inset
      tabChannel.invokeMethod("setTabBarHeight", arguments: Double(inset))
    }
  }

  private func setNativeTabBarVisible(_ visible: Bool, animated: Bool) {
    let changed = isNativeTabBarVisible != visible
    isNativeTabBarVisible = visible

    if changed {
      isChangingTabBarVisibility = animated
      if #available(iOS 18.0, *) {
        setTabBarHidden(!visible, animated: animated)
      } else if animated {
        UIView.animate(withDuration: 0.2, animations: {
          self.tabBar.alpha = visible ? 1 : 0
        }, completion: { _ in
          self.tabBar.isHidden = !visible
        })
      } else {
        tabBar.alpha = 1
        tabBar.isHidden = !visible
      }
    }

    if !visible {
      isChangingTabBarVisibility = false
      reportTabBarInset(force: true)
    } else {
      let delay = animated ? 0.35 : 0.0
      DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
        guard let self = self else { return }
        self.isChangingTabBarVisibility = false
        self.reportTabBarInset(force: true)
      }
    }
  }
}
