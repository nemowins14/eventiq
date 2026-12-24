// Starts the app and shows the menu that belongs to the user's role.
import 'package:flutter/material.dart';

import 'core/api.dart';
import 'core/styles.dart';
import 'ui/admin.dart';
import 'ui/auth.dart';
import 'ui/organizer.dart';
import 'ui/student.dart';

void main() => runApp(const EventIQApp());

class EventIQApp extends StatefulWidget {
  const EventIQApp({super.key});

  @override
  State<EventIQApp> createState() => _EventIQAppState();
}

class _EventIQAppState extends State<EventIQApp> {
  bool ready = false;

  @override
  void initState() {
    super.initState();
    start();
  }

  /// Load the saved session and ask the server if it is still valid.
  Future<void> start() async {
    await EventApi.instance.load();
    await EventApi.instance.validateSession();
    if (mounted) setState(() => ready = true);
  }

  Future<void> logout() async {
    await EventApi.instance.logout();
    if (mounted) setState(() {});
  }

  Widget firstPage() {
    if (!ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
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

class _HomePageState extends State<HomePage> {
  int selected = 0;

  @override
  Widget build(BuildContext context) {
    final role = EventApi.instance.user?['role'];
    final isAdmin = role == 'admin';
    final isStaff = isAdmin || role == 'organizer';

    // The server checks the role again, so this list is only for convenience.
    final tabs = [
      const MenuTab('Discover', Icons.explore_outlined, DiscoverPage()),
      const MenuTab('My tickets', Icons.confirmation_num_outlined, TicketsPage()),
      if (isStaff) const MenuTab('Organize', Icons.event_note_outlined, OrganizerPage()),
      if (isStaff) const MenuTab('Insights', Icons.insights_outlined, InsightsPage()),
      if (isAdmin) const MenuTab('Admin', Icons.admin_panel_settings_outlined, AdminPage()),
      MenuTab('Profile', Icons.person_outline, ProfilePage(onLogout: widget.onLogout)),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('EventIQ', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none),
            onPressed: () => openPage(context, const NotificationsPage()),
          ),
        ],
      ),
      body: tabs[selected].page,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: (index) => setState(() => selected = index),
        destinations: [
          for (final tab in tabs) NavigationDestination(icon: Icon(tab.icon), label: tab.title),
        ],
      ),
    );
  }
}
