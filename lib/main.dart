import 'dart:async';

import 'package:eunoia/features/timeline/presentation/screens/timeline_screen.dart';
import 'package:eunoia/features/reports/reports_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/settings/app_preferences.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/brand_colors.dart';
import 'core/widgets/aurora.dart';
import 'features/auth/auth_service.dart';
import 'features/auth/presentation/screens/auth_screen.dart';
import 'features/care/care_service.dart';
import 'features/care/presentation/screens/add_patient_screen.dart';
import 'features/care/presentation/screens/patient_shell.dart';
import 'features/care/presentation/widgets/account_switcher.dart';
import 'features/chat/presentation/screens/chat_screen.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/notifications/notification_service.dart';
import 'features/settings/presentation/screens/settings_screen.dart';
import 'features/settings/presentation/screens/share_with_caretaker_screen.dart';
import 'features/timeline/timeline_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: BrandColors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: BrandColors.chatBackground,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  await UpcomingNotificationService.instance.init();
  await AppPreferences.instance.load();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final AuthService _authService = AuthService();
  final TimelineService _timelineService = TimelineService();
  AuthTokens? _tokens;
  int? _conversationId;
  bool _isRestoringSession = true;

  @override
  void initState() {
    super.initState();
    _restoreRememberedSession();
  }

  Future<void> _restoreRememberedSession() async {
    AuthTokens? restored = await _authService.loadRememberedSession();
    if (!mounted) return;

    try {
      if (restored != null) {
        try {
          await _ensureConversation(restored);
        } catch (_) {
          // The access token has probably expired: renew it once with the refresh token.
          final refreshed = await _authService.refresh(restored);
          await _authService.saveSession(tokens: refreshed, rememberMe: true);
          await _ensureConversation(refreshed);
          restored = refreshed;
        }
      }
    } catch (_) {
      restored = null;
      await _authService.clearSavedSession();
    }

    setState(() {
      _tokens = restored;
      _isRestoringSession = false;
    });
  }

  Future<void> _ensureConversation(AuthTokens tokens) async {
    if (tokens.accessToken.isEmpty || tokens.refreshToken.isEmpty) {
      return;
    }

    final conversationId = await _timelineService.ensureConversation(
      accessToken: tokens.accessToken,
    );
    if (!mounted) return;
    setState(() {
      _conversationId = conversationId;
    });
  }

  Future<void> _onLoggedIn(AuthTokens tokens, bool rememberMe) async {
    if (tokens.accessToken.isEmpty || tokens.refreshToken.isEmpty) {
      return;
    }

    await _authService.saveSession(tokens: tokens, rememberMe: rememberMe);
    await _ensureConversation(tokens);
    if (!mounted) return;
    setState(() {
      _tokens = tokens;
    });
  }

  void _onNameChanged(String name) {
    final tokens = _tokens;
    if (tokens == null) return;
    unawaited(_authService.updateSavedName(name));
    setState(() => _tokens = tokens.copyWith(userName: name));
  }

  void _onLoggedOut() {
    unawaited(_authService.clearSavedSession());
    UpcomingNotificationService.instance.reset(); // clear scheduled reminders on logout
    setState(() {
      _tokens = null;
      _conversationId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isRestoringSession) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const AuroraPage(child: Center(child: CircularProgressIndicator())),
      );
    }

    return MaterialApp(
      title: 'Eunoia',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // Settings → Display → Text size
      builder: (context, child) => ValueListenableBuilder<TextSizeOption>(
        valueListenable: AppPreferences.instance.textSize,
        builder: (context, size, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(size.scale)),
          child: child!,
        ),
      ),
      home: _tokens == null
          ? AuthScreen(
              authService: _authService,
              onLoggedIn: _onLoggedIn,
            )
          : LoggedInShell(
              tokens: _tokens!,
              conversationId: _conversationId,
              onLogout: _onLoggedOut,
              onNameChanged: _onNameChanged,
            ),
    );
  }
}

class LoggedInShell extends StatefulWidget {
  const LoggedInShell({
    super.key,
    required this.tokens,
    required this.conversationId,
    required this.onLogout,
    required this.onNameChanged,
  });

  final AuthTokens tokens;
  final int? conversationId;
  final VoidCallback onLogout;
  final ValueChanged<String> onNameChanged;

  @override
  State<LoggedInShell> createState() => _LoggedInShellState();
}

class _LoggedInShellState extends State<LoggedInShell> with WidgetsBindingObserver {
  int _currentIndex = 1;
  StreamSubscription<String>? _tapSub;

  /// The person you care for whose account is open, or null for your own.
  CareLink? _viewing;

  // switches to the Home tab when a notification is tapped and re-syncs when the app resumes
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final notifications = UpcomingNotificationService.instance;
    _tapSub = notifications.taps.listen((_) => _openHome());
    // ask for notification permission once, then schedule reminders
    notifications.requestPermissionOnce().whenComplete(
      () => notifications.sync(widget.tokens, conversationId: widget.conversationId),
    );
    notifications.consumeLaunchPayload().then((payload) {
      if (payload != null && mounted) _openHome();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      UpcomingNotificationService.instance.sync(widget.tokens, conversationId: widget.conversationId);
    }
  }

  void _openHome() => setState(() {
        _viewing = null;
        _currentIndex = 0;
      });

  /// Instagram-style switcher: you, people you care for, add patient, share.
  Future<void> _openAccounts() async {
    final choice = await showAccountSwitcher(
      context: context,
      tokens: widget.tokens,
      viewingPatientId: _viewing?.userId,
    );
    if (!mounted || choice == null) return;

    switch (choice) {
      case SelfAccount():
        setState(() => _viewing = null);
      case PatientAccount(:final link):
        setState(() => _viewing = link);
      case AddPatientChoice():
        await _addPatient();
      case ShareAccountChoice():
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ShareWithCaretakerScreen(tokens: widget.tokens)),
        );
    }
  }

  Future<void> _addPatient() async {
    final link = await Navigator.of(context).push<CareLink>(
      MaterialPageRoute(builder: (_) => AddPatientScreen(tokens: widget.tokens)),
    );
    if (link != null && mounted) setState(() => _viewing = link);
  }

  void _openPatient(CareLink link) => setState(() => _viewing = link);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tapSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewing = _viewing;
    if (viewing != null) {
      return PatientShell(
        key: ValueKey(viewing.userId),
        tokens: widget.tokens,
        link: viewing,
        onSwitchAccount: _openAccounts,
        onBackToSelf: () => setState(() => _viewing = null),
      );
    }

    final pages = [
      HomeScreen(
        tokens: widget.tokens,
        onLogout: widget.onLogout,
        onOpenAccounts: _openAccounts,
      ),
      ChatScreen(
        tokens: widget.tokens,
        conversationId: widget.conversationId,
        onLogout: widget.onLogout,
      ),
      TimelineScreen(
        tokens: widget.tokens,
        conversationId: widget.conversationId,
      ),
      ReportsScreen(tokens: widget.tokens),
      SettingsScreen(
        tokens: widget.tokens,
        onLogout: widget.onLogout,
        onNameChanged: widget.onNameChanged,
        onOpenAccounts: _openAccounts,
        onOpenPatient: _openPatient,
        onAddPatient: _addPatient,
      ),
    ];

    // The keyboard is handled by each page; hide the floating bar while typing.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      backgroundColor: BrandColors.chatBackground,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          IndexedStack(
            index: _currentIndex,
            children: pages,
          ),
          if (!keyboardOpen)
            Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNavBar(
                currentIndex: _currentIndex,
                onTap: (index) => setState(() => _currentIndex = index),
                items: const [
                  (icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Home'),
                  (icon: Icons.chat_bubble_outline_rounded, activeIcon: Icons.chat_bubble_rounded, label: 'Chat'),
                  (icon: Icons.timeline_rounded, activeIcon: Icons.timeline_rounded, label: 'Timeline'),
                  (icon: Icons.insights_outlined, activeIcon: Icons.insights_rounded, label: 'Reports'),
                  (icon: Icons.settings_outlined, activeIcon: Icons.settings_rounded, label: 'Settings'),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
