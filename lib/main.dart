import 'dart:async';

import 'package:eunoia/features/timeline/presentation/screens/timeline_screen.dart';
import 'package:flutter/material.dart';

import 'features/auth/auth_service.dart';
import 'features/auth/presentation/screens/auth_screen.dart';
import 'features/chat/presentation/screens/chat_screen.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/notifications/notification_service.dart';
import 'features/timeline/timeline_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await UpcomingNotificationService.instance.init();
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
        await _ensureConversation(restored);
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
      return const MaterialApp(
        home: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return MaterialApp(
      title: 'Eunoia Auth',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E7490)),
        scaffoldBackgroundColor: const Color(0xFFF2F2F2),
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
  });

  final AuthTokens tokens;
  final int? conversationId;
  final VoidCallback onLogout;

  @override
  State<LoggedInShell> createState() => _LoggedInShellState();
}

class _LoggedInShellState extends State<LoggedInShell> with WidgetsBindingObserver {
  int _currentIndex = 1;
  StreamSubscription<String>? _tapSub;

  // switches to the Home tab when a notification is tapped and re-syncs when the app resumes
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final notifications = UpcomingNotificationService.instance;
    _tapSub = notifications.taps.listen((_) => _openHome());
    notifications.sync(widget.tokens, conversationId: widget.conversationId);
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

  void _openHome() => setState(() => _currentIndex = 0);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tapSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        tokens: widget.tokens,
        onLogout: widget.onLogout,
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
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.timeline_outlined),
            selectedIcon: Icon(Icons.timeline),
            label: 'Timeline',
          ),
        ],
      ),
    );
  }
}
