import 'dart:async';
import 'dart:convert';

import 'package:eunoia/features/timeline/presentation/screens/timeline_screen.dart';
import 'package:eunoia/features/reports/reports_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/offline/api_cache.dart';
import 'core/settings/app_preferences.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/brand_colors.dart';
import 'core/widgets/refresh_bar.dart';
import 'core/widgets/aurora.dart';
import 'features/auth/auth_service.dart';
import 'features/auth/presentation/screens/auth_screen.dart';
import 'features/care/care_service.dart';
import 'features/care/domain/care_models.dart';
import 'features/care/presentation/widgets/reminder_dialog.dart';
import 'features/care/presentation/screens/add_patient_screen.dart';
import 'features/care/presentation/screens/patient_shell.dart';
import 'features/care/presentation/widgets/account_switcher.dart';
import 'features/chat/chat_service.dart' show isNetworkError;
import 'features/chat/data/message_queue.dart';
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

  static const String _prefConversationId = 'last_conversation_id';
  /// Only when reopening the app: a server this slow is treated as offline (messages get queued).
  /// Signing in has no limit: creating a new account's conversation can take a while.
  static const Duration _startupTimeout = Duration(seconds: 8);

  Future<void> _restoreRememberedSession() async {
    AuthTokens? restored = await _authService.loadRememberedSession();
    if (!mounted) return;

    // The usual reopen: the access token is still good and the conversation is known. Open
    // straight onto the saved pages (also offline) and check the session behind them.
    if (restored != null && !_accessTokenExpired(restored.accessToken)) {
      final prefs = await SharedPreferences.getInstance();
      final savedConversation = prefs.getInt(_prefConversationId);
      if (!mounted) return;
      if (savedConversation != null) {
        setState(() {
          _conversationId = savedConversation;
          _tokens = restored;
          _isRestoringSession = false;
        });
        unawaited(_checkSessionBehind(restored));
        return;
      }
    }

    try {
      if (restored != null) {
        try {
          await _ensureConversation(restored, timeout: _startupTimeout);
        } catch (e) {
          // Offline: stay signed in with the last conversation so messages can be queued.
          if (isNetworkError(e)) {
            final prefs = await SharedPreferences.getInstance();
            if (!mounted) return;
            setState(() {
              _conversationId = prefs.getInt(_prefConversationId);
              _tokens = restored;
              _isRestoringSession = false;
            });
            return;
          }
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

    // Opened signed out ("Remember me" was off, or the session expired): the last user's
    // reminders must not keep ringing on this phone.
    if (restored == null) unawaited(UpcomingNotificationService.instance.reset());

    if (!mounted) return;
    setState(() {
      _tokens = restored;
      _isRestoringSession = false;
    });
  }

  /// Reads the expiry out of the access token (a JWT). Unreadable counts as expired.
  bool _accessTokenExpired(String accessToken) {
    try {
      final parts = accessToken.split('.');
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))) as Map<String, dynamic>;
      final expires = DateTime.fromMillisecondsSinceEpoch((payload['exp'] as num).toInt() * 1000);
      return !expires.isAfter(DateTime.now().add(const Duration(minutes: 1)));
    } catch (_) {
      return true;
    }
  }

  /// After opening on saved data: confirm the session with the server. Offline changes nothing;
  /// a rejected session is renewed once, and signed out only if that is refused too.
  Future<void> _checkSessionBehind(AuthTokens tokens) async {
    bool stillThisSession() => mounted && _tokens?.refreshToken == tokens.refreshToken;
    try {
      await _ensureConversation(tokens);
    } catch (e) {
      if (isNetworkError(e)) return;
      try {
        final refreshed = await _authService.refresh(tokens);
        if (!stillThisSession()) return;
        await _authService.saveSession(tokens: refreshed, rememberMe: true);
        await _ensureConversation(refreshed);
        if (!stillThisSession()) return;
        setState(() => _tokens = refreshed.copyWith(userName: _tokens!.userName));
      } catch (e) {
        if (isNetworkError(e)) return;
        if (stillThisSession()) _onLoggedOut();
      }
    }
  }

  Future<void> _ensureConversation(AuthTokens tokens, {Duration? timeout}) async {
    if (tokens.accessToken.isEmpty || tokens.refreshToken.isEmpty) {
      return;
    }

    final request = _timelineService.ensureConversation(accessToken: tokens.accessToken);
    final conversationId = await (timeout == null ? request : request.timeout(timeout));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefConversationId, conversationId);
    if (!mounted) return;
    setState(() {
      _conversationId = conversationId;
    });
  }

  Future<void> _onLoggedIn(AuthTokens tokens, bool rememberMe) async {
    if (tokens.accessToken.isEmpty || tokens.refreshToken.isEmpty) {
      return;
    }

    // a new sign-in never starts from the previous user's saved conversation
    await (await SharedPreferences.getInstance()).remove(_prefConversationId);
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
    unawaited(UpcomingNotificationService.instance.reset()); // clear scheduled reminders on logout
    unawaited(MessageQueue.instance.clear()); // unsent messages belong to this user
    unawaited(ApiCache.instance.clear()); // saved pages too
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
          child: Stack(
            children: [
              child!,
              const Positioned(top: 0, left: 0, right: 0, child: RefreshBar()),
            ],
          ),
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

  /// One per tab, bumped when that tab is opened so its page fetches the latest.
  final List<ValueNotifier<int>> _tabOpened = List.generate(5, (_) => ValueNotifier<int>(0));
  StreamSubscription<String>? _tapSub;
  Timer? _syncTimer;
  final CareService _careService = CareService();

  /// The person you care for whose account is open, or null for your own.
  CareLink? _viewing;

  // switches to the Home tab when a notification is tapped (and opens the reminder screen for
  // a care reminder) and re-syncs when the app resumes
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final notifications = UpcomingNotificationService.instance;
    _tapSub = notifications.taps.listen(_onNotificationTap);
    // send anything written while offline (also after an app restart)
    MessageQueue.instance.start(widget.tokens);
    // ask for notification permission once, then schedule reminders
    notifications.requestPermissionOnce().whenComplete(() {
      if (mounted) notifications.sync(widget.tokens, conversationId: widget.conversationId);
    });
    notifications.consumeLaunchPayload().then((payload) {
      if (payload != null && mounted) {
        _onNotificationTap(payload);
      } else if (mounted) {
        _showRingingReminder();
      }
    });
    // Picks up reminders a caretaker added while the app stays open.
    _syncTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      notifications.sync(widget.tokens, conversationId: widget.conversationId);
    });
  }

  /// A care reminder's notification opens its reminder screen on top of Home.
  void _onNotificationTap(String payload) {
    _openHome();
    final care = UpcomingNotificationService.parseCarePayload(payload);
    if (care != null) _openCareReminder(care.reminderId, care.scheduledFor);
  }

  String? _openReminderKey; // the reminder screen that is open now, so it isn't shown twice

  /// The alarm can bring the app up by itself (full-screen over the lock screen); show its screen.
  Future<void> _showRingingReminder() async {
    if (_openReminderKey != null) return; // a reminder screen is already open
    final notifications = UpcomingNotificationService.instance;
    for (final ringing in await notifications.ringingCareReminders()) {
      if (!mounted) return;
      final opened = await _openCareReminder(ringing.reminderId, ringing.day);
      if (opened) return;
      // the reminder was deleted after its alarm was set: stop that alarm and try the next one
      await notifications.cancelCareReminder(ringing.reminderId, ringing.day);
    }
  }

  /// Opens the reminder screen for [reminderId] at [scheduledFor]; a date with no time
  /// (from a ringing alarm's id) matches that reminder's occurrence on that day.
  /// Returns false if the reminder no longer exists (e.g. deleted by the caretaker).
  Future<bool> _openCareReminder(int reminderId, DateTime scheduledFor) async {
    final key = '$reminderId|${scheduledFor.toIso8601String()}';
    if (_openReminderKey == key) return true;
    _openReminderKey = key;
    try {
      final (schedule, fromServer) = await _scheduleFor(scheduledFor);
      final dayOnly = scheduledFor.hour == 0 && scheduledFor.minute == 0;
      final occurrence = schedule
          .where((o) =>
              o.reminderId == reminderId &&
              // a saved "today" list may hold other days; the server's answer is already that day's
              (dayOnly ? fromServer || DateUtils.isSameDay(o.scheduledFor, scheduledFor) : o.scheduledFor == scheduledFor))
          .firstOrNull;
      if (!mounted) return true;
      if (occurrence == null) {
        if (fromServer) return false; // deleted since the alarm was set
        // offline and not in what was saved: it may well still exist, so leave its alarm alone
        throw Exception("You're offline and this reminder isn't saved on this phone yet.");
      }
      setState(() {
        _viewing = null;
        _currentIndex = 0;
      });
      await showCareReminderDialog(context: context, tokens: widget.tokens, occurrence: occurrence);
      return true;
    } catch (e) {
      if (!mounted) return true;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Could not open the reminder: ${e.toString().replaceFirst('Exception: ', '')}')),
      );
      return true;
    } finally {
      _openReminderKey = null;
    }
  }

  /// That day's reminders from the server, or from what was saved when it can't be reached
  /// (so an alarm still opens its reminder offline). The bool says which.
  Future<(List<ReminderOccurrence>, bool)> _scheduleFor(DateTime day) async {
    final token = widget.tokens.accessToken;
    try {
      return (await _careService.getSchedule(accessToken: token, day: day), true);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
    }
    try {
      return (await _careService.getSchedule(accessToken: token, day: day, cacheOnly: true), false);
    } on CacheMiss {
      // Home saves "today" without a date
      try {
        return (await _careService.getSchedule(accessToken: token, cacheOnly: true), false);
      } on CacheMiss {
        return (const <ReminderOccurrence>[], false);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      careReminderChanges.value++; // Home reloads today's reminders
      if (_viewing == null) _tabOpened[_currentIndex].value++; // coming back counts as opening the page
      _showRingingReminder();
      MessageQueue.instance.flush();
      UpcomingNotificationService.instance.sync(widget.tokens, conversationId: widget.conversationId);
    }
  }

  void _openHome() {
    final wasOpen = _viewing == null && _currentIndex == 0;
    setState(() {
      _viewing = null;
      _currentIndex = 0;
    });
    if (!wasOpen) _tabOpened[0].value++;
  }

  void _openTab(int index) {
    if (index == _currentIndex) return;
    setState(() => _currentIndex = index);
    _tabOpened[index].value++;
  }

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
    _syncTimer?.cancel();
    MessageQueue.instance.stop();
    for (final opened in _tabOpened) {
      opened.dispose();
    }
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
        conversationId: widget.conversationId,
        onLogout: widget.onLogout,
        onOpenAccounts: _openAccounts,
        opened: _tabOpened[0],
      ),
      ChatScreen(
        tokens: widget.tokens,
        conversationId: widget.conversationId,
        onLogout: widget.onLogout,
        opened: _tabOpened[1],
      ),
      TimelineScreen(
        tokens: widget.tokens,
        conversationId: widget.conversationId,
        opened: _tabOpened[2],
      ),
      ReportsScreen(tokens: widget.tokens, opened: _tabOpened[3]),
      SettingsScreen(
        tokens: widget.tokens,
        onLogout: widget.onLogout,
        onNameChanged: widget.onNameChanged,
        onOpenAccounts: _openAccounts,
        onOpenPatient: _openPatient,
        onAddPatient: _addPatient,
        opened: _tabOpened[4],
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
                onTap: _openTab,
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
