// Starts the app and shows the menu that belongs to the user's role.
import 'dart:async';

import 'package:flutter/material.dart';

import 'core/api.dart';
import 'core/styles.dart';
import 'ui/admin.dart';
import 'ui/auth.dart';
import 'ui/insights.dart';
import 'ui/organizer.dart';
import 'ui/student.dart';

void main() => runApp(const EventIQApp());

class EventIQApp extends StatefulWidget {
  const EventIQApp({super.key});

  @override
  State<EventIQApp> createState() => _EventIQAppState();
}

class _EventIQAppState extends State<EventIQApp> {
  final navigatorKey = GlobalKey<NavigatorState>();
  bool ready = false;

  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    final api = EventApi.instance;
    api.onSessionEnd = (message) {
      showMessage(message, error: true);
      navigatorKey.currentState?.popUntil((route) => route.isFirst);
      if (mounted) setState(() {});
    };
    await api.load();
    if (mounted) setState(() => ready = true);
    // Open the app at once and check the session in the background.
    await api.validateSession();
    if (mounted) setState(() {});
  }

  Future<void> logout() async {
    await EventApi.instance.logout();
    if (mounted) setState(() {});
  }

  Widget firstPage() {
    if (!ready) {
      return const Scaffold(
        backgroundColor: navy,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (EventApi.instance.token == null) return AuthPage(onSuccess: () => setState(() {}));
    return HomePage(onLogout: logout);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EventIQ',
      debugShowCheckedModeBanner: false,
      theme: eventTheme(),
      scaffoldMessengerKey: messengerKey,
      navigatorKey: navigatorKey,
      home: firstPage(),
    );
  }
}

/// One item of the bottom menu.
class MenuTab {
  final String title;
  final IconData icon;
  final Widget page;
  const MenuTab(this.title, this.icon, this.page);
}

class HomePage extends StatefulWidget {
  final Future<void> Function() onLogout;
  const HomePage({required this.onLogout, super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int selected = 0;
  int news = 0; // the number on the bell
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    countNews();
    timer = Timer.periodic(const Duration(seconds: 30), (_) => countNews());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  /// Check again when the user comes back to the app.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) countNews();
  }

  Future<void> countNews() async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return; // app is in the background
    try {
      final result = await EventApi.instance.get('/notifications/count');
      if (mounted && result['new'] != news) setState(() => news = result['new']);
    } on ApiException {
      // Try again in 30 seconds.
    }
  }

  Future<void> openNews() async {
    setState(() => news = 0);
    await openPage(context, const NotificationsPage());
    await countNews();
  }

  @override
  Widget build(BuildContext context) {
    final user = EventApi.instance.user ?? {};
    final isAdmin = user['role'] == 'admin';
    final isStaff = isAdmin || user['role'] == 'organizer';
    final canOrganize = user['can_organize'] ?? isStaff; // false for ticket checkers

    // The server checks the role again, so this list is only for convenience.
    final tabs = [
      const MenuTab('Discover', Icons.explore_outlined, DiscoverPage()),
      const MenuTab('My tickets', Icons.confirmation_num_outlined, TicketsPage()),
      if (isStaff) const MenuTab('Organize', Icons.event_note_outlined, OrganizerPage()),
      if (canOrganize) const MenuTab('Insights', Icons.insights_outlined, InsightsPage()),
      if (isAdmin) const MenuTab('Admin', Icons.admin_panel_settings_outlined, AdminPage()),
      MenuTab('Profile', Icons.person_outline, ProfilePage(onLogout: widget.onLogout)),
    ];

    if (selected >= tabs.length) selected = 0; // the access was changed

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const HeaderArt(),
        centerTitle: false,
        title: const Text('EventIQ', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: TweenAnimationBuilder<double>(
              // The bell moves a little when the number changes.
              key: ValueKey(news),
              tween: Tween(begin: news > 0 ? 0.7 : 1, end: 1),
              duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 500),
              curve: Curves.elasticOut,
              builder: (_, size, child) => Transform.scale(scale: size, child: child),
              child: Badge(
                isLabelVisible: news > 0,
                label: Text(news > 9 ? '9+' : '$news'),
                child: const Icon(Icons.notifications_none_outlined),
              ),
            ),
            onPressed: openNews,
          ),
        ],
      ),
      body: tabs[selected].page,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: (index) {
          setState(() => selected = index);
          countNews();
        },
        destinations: [
          for (final tab in tabs) NavigationDestination(icon: Icon(tab.icon), label: tab.title),
        ],
      ),
    );
  }
}
