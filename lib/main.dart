import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:flutter_baidu_mapapi_base/flutter_baidu_mapapi_base.dart';
import 'package:flutter_bmflocation/flutter_bmflocation.dart';

import './pages/accounts.dart';
import './pages/courses/list.dart';
import './pages/login.dart';
import './api/api_service.dart';
import './session/cookie.dart';
import './session/account.dart';
import './platform.dart';
import './utils/storage.dart';
import './utils/logger.dart';
import 'push/easemob.dart';
import 'push/notification.dart';
import 'push/update.dart';

// 赞助对话框显示状态键
const _hasSponsoredKey = 'has_sponsored';

const _baiduMapIosAk = 'ctB8LatQK24AeNLvBo2upeKtmTsYthdQ';

// 全局Navigator Key,用于在无context时显示dialog
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// 与原生 TabBar 通信：切换标签、同步 TabBar 占用的底部高度
const MethodChannel _nativeTabBarChannel =
    MethodChannel('com.anerycoft.course_helper/native_tab_bar');

// 用于感知页面 push/pop，在二级页面隐藏原生 TabBar
final RouteObserver<Route<dynamic>> routeObserver =
    RouteObserver<Route<dynamic>>();

Future<void> _initBaiduMapForIOS() async {
  if (!Platform.isIOS) return;

  BMFMapSDK.setAgreePrivacy(true);
  BMFMapSDK.setApiKeyAndCoordType(_baiduMapIosAk, BMF_COORD_TYPE.BD09LL);

  // 定位 SDK 为独立鉴权
  final locationPlugin = LocationFlutterPlugin();
  await locationPlugin.setAgreePrivacy(true);
  await locationPlugin.authAK(_baiduMapIosAk);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await initLogger();

  FlutterError.onError = (details) {
    logger.e('FlutterError', error: details.exception, stackTrace: details.stack);
  };

  await _initBaiduMapForIOS();

  await StorageManager.initialize();

  await ApiService.initialize();

  await PlatformManager().initialize();

  await AccountManager.initialize();

  await CookieManager.initialize();

  await NotificationService().initialize();

  await EasemobIM().initialize();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  SnackBarThemeData _snackBarTheme(ColorScheme scheme) {
    return SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.secondaryContainer,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      contentTextStyle: TextStyle(
        color: scheme.onSecondaryContainer,
        fontSize: 14,
        height: 1.4
      ),
      actionTextColor: scheme.primary,
      showCloseIcon: false,
      dismissDirection: DismissDirection.horizontal
    );
  }

  ThemeData _buildTheme(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    // iOS 系统分组背景 / 卡片 / 文字颜色，避免沿用 Android 的紫色大面积顶栏。
    final iosBackground =
        isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
    final iosCard = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final iosLabel =
        isDark ? const Color(0xFFF5F5F7) : const Color(0xFF1C1C1E);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: iosBackground,
      canvasColor: iosBackground,
      appBarTheme: AppBarTheme(
        // 参考豆包 iOS 26：系统分组底色、黑色大标题与黑色线性图标，
        // 顶栏与内容同色，不再出现整条品牌色 Material 顶栏。
        backgroundColor: iosBackground,
        foregroundColor: iosLabel,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 16,
        toolbarHeight: 52,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(
          color: iosLabel,
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: iosLabel, size: 24),
        actionsIconTheme: IconThemeData(color: iosLabel, size: 24),
      ),
      cardTheme: CardThemeData(
        color: iosCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      snackBarTheme: _snackBarTheme(scheme),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        final lightScheme = lightDynamic ??
            ColorScheme.fromSeed(seedColor: Colors.deepPurple);
        final darkScheme = darkDynamic ??
            ColorScheme.fromSeed(seedColor: Colors.deepPurple, brightness: Brightness.dark,);

        return MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [routeObserver],
          title: '课程助手',
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [
            Locale('zh', 'CN'),
            Locale('en', 'US')
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate
          ],
          theme: _buildTheme(lightScheme),
          darkTheme: _buildTheme(darkScheme),
          themeMode: ThemeMode.system,
          home: const MyHomePage(),
          routes: {
            '/accounts': (context) => const AccountsPage(),
            '/login': (context) => const LoginPage(),
          },
        );
      }
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  @override
  Widget build(BuildContext context) {
    return const MainPage();
  }
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> with RouteAware {
  int _selectedIndex = 0;
  // iOS 原生 TabBar 顶部到屏幕底部的距离；隐藏时为 0
  double _nativeTabBarHeight = 0;
  // 原生视图直接挂在 UITabBarController 上时，Flutter 侧状态栏安全区可能为 0，
  // 由原生把顶部安全区高度同步过来，避免标题压到状态栏。
  double _nativeSafeAreaTop = 0;

  bool get _usesNativeTabBar => Platform.isIOS;

  @override
  void initState() {
    super.initState();
    if (_usesNativeTabBar) {
      _nativeTabBarChannel.setMethodCallHandler(_handleNativeTabBarCall);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      (coursesPageKey.currentState as dynamic)?.onVisibilityChanged(true);
      Update.checkUpdate();
      _showSponsorDialog();
      _syncNativeTabBarHeight();
      _syncNativeSafeAreaTop();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) {
      routeObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    if (_usesNativeTabBar) {
      _nativeTabBarChannel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  @override
  void didPushNext() {
    // 进入二级页面或弹出对话框/底部弹窗时，原生 TabBar 会盖住 Flutter 内容，
    // 因此暂时隐藏，返回 MainPage 时再恢复。
    _setNativeTabBarVisible(false);
  }

  @override
  void didPopNext() {
    _setNativeTabBarVisible(true);
  }

  Future<dynamic> _handleNativeTabBarCall(MethodCall call) async {
    switch (call.method) {
      case 'selectTab':
        final index = call.arguments;
        if (index is num) {
          _selectTab(index.toInt());
        }
        return null;
      case 'setTabBarHeight':
        final height = call.arguments;
        if (height is num) {
          final value = math.max(0.0, height.toDouble());
          if ((value - _nativeTabBarHeight).abs() > 0.5 && mounted) {
            setState(() {
              _nativeTabBarHeight = value;
            });
          }
        }
        return null;
      case 'setSafeAreaTop':
        final top = call.arguments;
        if (top is num) {
          final value = math.max(0.0, top.toDouble());
          if ((value - _nativeSafeAreaTop).abs() > 0.5 && mounted) {
            setState(() {
              _nativeSafeAreaTop = value;
            });
          }
        }
        return null;
    }
    return null;
  }

  Future<void> _syncNativeSafeAreaTop() async {
    if (!_usesNativeTabBar) return;
    try {
      final top =
          await _nativeTabBarChannel.invokeMethod<num>('getSafeAreaTop');
      if (!mounted || top == null) return;
      final value = math.max(0.0, top.toDouble());
      if ((value - _nativeSafeAreaTop).abs() > 0.5) {
        setState(() {
          _nativeSafeAreaTop = value;
        });
      }
    } on MissingPluginException {
      // 非原生宿主环境忽略
    } catch (e) {
      logger.w('NativeSafeArea', error: e);
    }
  }

  Future<void> _syncNativeTabBarHeight() async {
    if (!_usesNativeTabBar) return;
    try {
      final height =
          await _nativeTabBarChannel.invokeMethod<num>('getTabBarHeight');
      if (!mounted || height == null) return;
      final value = math.max(0.0, height.toDouble());
      if ((value - _nativeTabBarHeight).abs() > 0.5) {
        setState(() {
          _nativeTabBarHeight = value;
        });
      }
    } on MissingPluginException {
      // 非原生 TabBar 宿主（例如测试环境）忽略
    } catch (e) {
      logger.w('NativeTabBar', error: e);
    }
  }

  Future<void> _setNativeTabBarVisible(bool visible) async {
    if (!_usesNativeTabBar) return;
    if (!visible && _nativeTabBarHeight != 0) {
      setState(() {
        _nativeTabBarHeight = 0;
      });
    }
    try {
      await _nativeTabBarChannel.invokeMethod<void>(
        'setTabBarVisible',
        visible,
      );
      if (visible) {
        // 等待原生 TabBar 展开动画结束，再读取它实际占用的高度
        await Future.delayed(const Duration(milliseconds: 400));
      }
    } on MissingPluginException {
      return;
    } catch (e) {
      logger.w('NativeTabBar', error: e);
      return;
    }
    if (visible && mounted) {
      await _syncNativeTabBarHeight();
    }
  }

  void _selectTab(int index) {
    if (index == _selectedIndex || index < 0 || index > 1) return;
    setState(() {
      _selectedIndex = index;
    });
    (coursesPageKey.currentState as dynamic)?.onVisibilityChanged(index == 0);
  }

  void _showSponsorDialog() {
    final hasSponsored = StorageManager.prefs.getBool(_hasSponsoredKey) ?? false;
    if (hasSponsored) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('支持开发者'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'images/mm_reward_qrcode.png',
                width: 250,
                height: 250
              ),
              const SizedBox(height: 16),
              const Text(
                '一款开源软件的开发纯属为爱发电\n如果可以，请您赞助支持，哪怕只是1元，谢谢！',
                style: TextStyle(fontSize: 16)
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              StorageManager.prefs.setBool(_hasSponsoredKey, true);
              Navigator.pop(context);
            },
            child: const Text('我已赞助')
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消')
          ),
          FilledButton(
            onPressed: () => _saveImageAndSponsor(context),
            child: const Text('去赞助')
          ),
        ],
      ),
    );
  }

  Future<void> _saveImageAndSponsor(BuildContext context) async {
    try {
      final imageData = await DefaultAssetBundle.of(context).load('images/mm_reward_qrcode.png');
      final bytes = imageData.buffer.asUint8List();

      await PhotoManager.editor.saveImage(bytes, filename: 'mm_reward_qrcode.png');

      if (context.mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('赞赏码已保存到相册，感谢您的支持！')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final useNativeTabBar = _usesNativeTabBar && _nativeTabBarHeight > 0;

    final scaffold = Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          CoursesPage(key: coursesPageKey),
          const AccountsPage(),
        ]
      ),
      // iOS 使用原生 UITabBarController（iOS 26 下为 Liquid Glass 悬浮 TabBar）
      bottomNavigationBar: _usesNativeTabBar
          ? null
          : BottomNavigationBar(
              items: const <BottomNavigationBarItem>[
                BottomNavigationBarItem(
                  icon: Icon(Icons.school),
                  label: '课程',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.account_circle),
                  label: '账号',
                ),
              ],
              currentIndex: _selectedIndex,
              onTap: _selectTab,
            ),
    );

    if (!useNativeTabBar) {
      if (_nativeSafeAreaTop <= 0) return scaffold;
      return MediaQuery(
        data: mediaQuery.copyWith(
          padding: mediaQuery.padding.copyWith(
            top: math.max(mediaQuery.padding.top, _nativeSafeAreaTop),
          ),
          viewPadding: mediaQuery.viewPadding.copyWith(
            top: math.max(mediaQuery.viewPadding.top, _nativeSafeAreaTop),
          ),
        ),
        child: scaffold,
      );
    }

    // 原生 TabBar 悬浮在 Flutter 视图之上，把它的实际占用高度补进 MediaQuery，
    // 让列表、FAB、SnackBar 自动避开 TabBar，同时背景仍可延伸到玻璃下方。
    final topPadding = math.max(mediaQuery.padding.top, _nativeSafeAreaTop);
    final topViewPadding =
        math.max(mediaQuery.viewPadding.top, _nativeSafeAreaTop);
    final bottomPadding = math.max(
      mediaQuery.padding.bottom,
      _nativeTabBarHeight,
    );
    final bottomViewPadding = math.max(
      mediaQuery.viewPadding.bottom,
      _nativeTabBarHeight,
    );
    return MediaQuery(
      data: mediaQuery.copyWith(
        padding: mediaQuery.padding.copyWith(
          top: topPadding,
          bottom: bottomPadding,
        ),
        viewPadding: mediaQuery.viewPadding.copyWith(
          top: topViewPadding,
          bottom: bottomViewPadding,
        ),
      ),
      child: scaffold,
    );
  }
}
