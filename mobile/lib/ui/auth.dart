// Login, sign-up and the setting for the server address.
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/styles.dart';

/// Accounts for demonstrations on your own computer. The online version does not have them.
const demoAccounts = {
  'Student': ('student@eventiq.test', 'Student123!'),
  'Organizer': ('organizer@eventiq.test', 'Organize123!'),
  'Ticket checker': ('member@eventiq.test', 'Member123!'),
  'Admin': ('admin@eventiq.test', 'Admin123!'),
};

class AuthPage extends StatefulWidget {
  final VoidCallback onSuccess;
  const AuthPage({required this.onSuccess, super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  bool newAccount = false;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    final api = EventApi.instance;
    final success = await attempt(
      () => newAccount
          ? api.signUp(name.text.trim(), email.text.trim(), password.text)
          : api.login(email.text.trim(), password.text),
      'Welcome to EventIQ!',
    );
    if (success) widget.onSuccess();
  }

  void useDemoAccount((String, String) account) {
    setState(() => newAccount = false);
    email.text = account.$1;
    password.text = account.$2;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.event_available, size: 64, color: ocean),
                    const Text(
                      'EventIQ',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: ink),
                    ),
                    const SizedBox(height: 24),
                    if (newAccount) ...[
                      TextFormField(
                        controller: name,
                        decoration: const InputDecoration(labelText: 'Full name'),
                        validator: (text) =>
                            text!.trim().length < 2 ? 'Enter your full name' : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'E-mail'),
                      validator: (text) => !text!.contains('@') ? 'Enter a valid e-mail' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: password,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Password'),
                      validator: (text) => text!.length < 8 ? 'Use at least 8 characters' : null,
                    ),
                    const SizedBox(height: 16),
                    ActionButton(newAccount ? 'Create account' : 'Log in', onPressed: submit),
                    TextButton(
                      onPressed: () => setState(() => newAccount = !newAccount),
                      child: Text(newAccount ? 'I already have an account' : 'Create an account'),
                    ),
                    if (isOnlineVersion)
                      const Text(
                        'The first login of the day can take up to one minute.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      )
                    else ...[
                      const Divider(height: 32),
                      const Text('Demo accounts', textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          for (final account in demoAccounts.entries)
                            ActionChip(
                              label: Text(account.key),
                              onPressed: () => useDemoAccount(account.value),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: () => showServerDialog(context),
                        icon: const Icon(Icons.settings_ethernet),
                        label: const Text('Set backend address'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets the user change the address of the back end and tests the connection.
Future<void> showServerDialog(BuildContext context) {
  var address = EventApi.instance.baseUrl;
  return showDialog(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Backend address'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            initialValue: address,
            keyboardType: TextInputType.url,
            onChanged: (text) => address = text,
          ),
          const SizedBox(height: 12),
          const Text(
            'Real phone: use http://(computer IP):8000 on the same Wi-Fi.\n'
            'Android emulator: use http://10.0.2.2:8000.',
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Close')),
        FilledButton(
          onPressed: () async {
            final success = await attempt(
              () => EventApi.instance.changeServer(address),
              'Connected. The address was saved.',
            );
            if (success && dialog.mounted) Navigator.pop(dialog);
          },
          child: const Text('Test and save'),
        ),
      ],
    ),
  );
}
