import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'firestore.dart';
import 'main.dart';

/// Name of the signed in user, taken from their email.
String currentUserName() =>
    nameFromEmail(FirebaseAuth.instance.currentUser!.email!);

/// Shows the login until the user is signed in with a verified email,
/// then registers them and opens the app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        if (user == null) return const LoginPage();
        if (!user.emailVerified) return VerifyEmailPage(user: user);
        return RegisteredApp(key: ValueKey(user.uid), user: user);
      },
    );
  }
}

/// Saves the verified user in the users collection, then shows the app
/// once their data from [UserScope] is there.
class RegisteredApp extends StatefulWidget {
  const RegisteredApp({super.key, required this.user});

  final User user;

  @override
  State<RegisteredApp> createState() => _RegisteredAppState();
}

class _RegisteredAppState extends State<RegisteredApp> {
  late final Future<void> _setup = () async {
    await Firestore().ensureUser(widget.user.uid, widget.user.email!);
    await Firestore().ensureCategories();
  }();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _setup,
      builder: (context, snapshot) => switch (snapshot) {
        AsyncSnapshot(hasError: true) => Scaffold(
          body: EmptyState(
            icon: Icons.error_outline,
            text: 'Fehler: ${snapshot.error}',
          ),
        ),
        AsyncSnapshot(connectionState: ConnectionState.done)
            when UserScope.maybeOf(context) != null =>
          const AppShell(),
        _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
      },
    );
  }
}

/// Provides the signed in user's live data to the whole app, so options are
/// only shown to those allowed to use them. [user] is null while nobody
/// verified is signed in.
///
/// Admins can view the app as another role ([view]); they then get only
/// that role's permissions in the app, while their stored role stays Admin.
class UserScope extends InheritedWidget {
  const UserScope({
    super.key,
    required this.user,
    this.view,
    this.onViewChanged,
    required super.child,
  });

  /// The user as stored, with their real permission.
  final UserData? user;

  /// The role an admin views the app as, null for their own.
  final String? view;
  final ValueChanged<String?>? onViewChanged;

  static UserScope? _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UserScope>();

  /// The signed in user with the permissions the app grants them right
  /// now: those of the viewed role while an admin views the app as one.
  static UserData? maybeOf(BuildContext context) {
    final scope = _of(context);
    final user = scope?.user;
    final view = viewOf(context);
    return view == null ? user : user!.withPermission(view);
  }

  /// The signed in user, for pages only reachable once signed in.
  static UserData of(BuildContext context) => maybeOf(context)!;

  /// The role the signed in admin views the app as, null if none. Only
  /// admins can view the app as another role.
  static String? viewOf(BuildContext context) {
    final scope = _of(context);
    return scope?.user?.isAdmin == true ? scope!.view : null;
  }

  /// Starts viewing the app as [view], or ends it with null.
  static void setView(BuildContext context, String? view) =>
      _of(context)?.onViewChanged?.call(view);

  @override
  bool updateShouldNotify(UserScope oldWidget) =>
      user != oldWidget.user || view != oldWidget.view;
}

/// Puts a [UserScope] above every page and dialog of the app, following
/// sign in and sign out.
class UserScopeProvider extends StatefulWidget {
  const UserScopeProvider({super.key, required this.child});

  final Widget child;

  @override
  State<UserScopeProvider> createState() => _UserScopeProviderState();
}

class _UserScopeProviderState extends State<UserScopeProvider> {
  late final Stream<User?> _auth = FirebaseAuth.instance.userChanges();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _auth,
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user == null || !user.emailVerified) {
          return UserScope(user: null, child: widget.child);
        }
        return _LiveUserScope(
          key: ValueKey(user.uid),
          uid: user.uid,
          child: widget.child,
        );
      },
    );
  }
}

/// [UserScope] with the live data of the user with [uid].
class _LiveUserScope extends StatefulWidget {
  const _LiveUserScope({super.key, required this.uid, required this.child});

  final String uid;
  final Widget child;

  @override
  State<_LiveUserScope> createState() => _LiveUserScopeState();
}

class _LiveUserScopeState extends State<_LiveUserScope> {
  late final Stream<UserData> _user = Firestore().watchUser(widget.uid);

  /// The role this admin views the app as, see [UserScope.view].
  String? _view;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<UserData>(
      stream: _user,
      builder: (context, snapshot) => UserScope(
        user: snapshot.data,
        view: _view,
        onViewChanged: (view) => setState(() => _view = view),
        child: widget.child,
      ),
    );
  }
}

/// Tab listing all members with their role and age groups. Admins can tap
/// a member to change both.
class UsersPage extends StatelessWidget {
  const UsersPage({super.key});

  /// Icon per role, from regular members to admins.
  static const Map<String, IconData> icons = {
    defaultPermission: Icons.person_outline,
    materialteamPermission: Icons.inventory_2_outlined,
    adminPermission: Icons.admin_panel_settings_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final me = UserScope.of(context);
    // Admins edit everyone; while viewing the app as another role, they can
    // still open their own entry to end the view.
    bool canEdit(UserData user) =>
        me.isAdmin || (user.id == me.id && UserScope.viewOf(context) != null);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mitglieder'),
        actions: [
          IconButton(
            tooltip: 'Abmelden',
            icon: const Icon(Icons.logout),
            onPressed: FirebaseAuth.instance.signOut,
          ),
        ],
      ),
      body: StreamBuilder<List<UserData>>(
        stream: Firestore().watchUsers(),
        builder: (context, snapshot) => switch (snapshot) {
          AsyncSnapshot(hasError: true) => EmptyState(
            icon: Icons.error_outline,
            text: 'Fehler: ${snapshot.error}',
          ),
          AsyncSnapshot(hasData: false) => const Center(
            child: CircularProgressIndicator(),
          ),
          _ => ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              for (final user in snapshot.data!)
                ListTile(
                  leading: CircleAvatar(
                    child: Icon(icons[user.permission] ?? Icons.person_outline),
                  ),
                  title: Text(user.name),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(user.permission),
                        for (final ageGroup in ageGroups)
                          if (user.ageGroups.contains(ageGroup))
                            StatusTag(status: ageGroup),
                      ],
                    ),
                  ),
                  trailing: canEdit(user)
                      ? const Icon(Icons.edit_outlined)
                      : null,
                  onTap: canEdit(user)
                      ? () => showDialog<void>(
                          context: context,
                          builder: (context) => UserRoleDialog(user: user),
                        )
                      : null,
                ),
            ],
          ),
        },
      ),
    );
  }
}

/// Lets an admin change a member's role and age groups. For themselves,
/// the role instead picks which role they view the app as.
class UserRoleDialog extends StatefulWidget {
  const UserRoleDialog({super.key, required this.user});

  final UserData user;

  @override
  State<UserRoleDialog> createState() => _UserRoleDialogState();
}

class _UserRoleDialogState extends State<UserRoleDialog> {
  /// Admins never change their own stored role, so there is always at
  /// least one admin left; they only pick the role they view the app as.
  late final bool _isSelf =
      widget.user.id == FirebaseAuth.instance.currentUser!.uid;
  late String _permission = _isSelf
      ? UserScope.viewOf(context) ?? adminPermission
      : widget.user.permission;
  late final Set<String> _ageGroups = {...widget.user.ageGroups};

  /// Age groups are only changed with admin permissions, not while viewing
  /// the app as another role.
  bool get _canEditAgeGroups => UserScope.of(context).isAdmin;

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    if (_canEditAgeGroups) {
      final success = await runWithErrorMessage(
        context,
        () => Firestore().setUserRole(
          widget.user.id,
          _isSelf ? widget.user.permission : _permission,
          ageGroups.where(_ageGroups.contains).toList(),
        ),
      );
      if (!success || !mounted) return;
    }
    if (_isSelf) {
      UserScope.setView(
        context,
        _permission == adminPermission ? null : _permission,
      );
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.user.name),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isSelf ? 'Ansicht' : 'Rolle',
              style: theme.textTheme.titleSmall,
            ),
            if (_isSelf)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Nutze die App mit den Rechten einer anderen Rolle. '
                  'Deine Rolle bleibt Admin, du kannst jederzeit hierher '
                  'zurückkehren.',
                ),
              ),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _permission,
              onChanged: (value) => setState(() => _permission = value!),
              child: Column(
                children: [
                  for (final permission in permissions)
                    RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      title: Text(permission),
                      value: permission,
                    ),
                ],
              ),
            ),
            if (_canEditAgeGroups) ...[
              const SizedBox(height: spacing),
              Text('Stufen', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final ageGroup in ageGroups)
                    FilterChip(
                      label: Text(ageGroup),
                      selected: _ageGroups.contains(ageGroup),
                      onSelected: (selected) => setState(
                        () => selected
                            ? _ageGroups.add(ageGroup)
                            : _ageGroups.remove(ageGroup),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _save, child: const Text('Speichern')),
      ],
    );
  }
}

/// German message for a failed sign in, sign up or verification.
String authErrorMessage(Object error) {
  if (error is! FirebaseAuthException) return 'Fehler: $error';
  return switch (error.code) {
    'invalid-email' => 'Ungültige E-Mail-Adresse',
    'email-already-in-use' =>
      'Für diese E-Mail-Adresse gibt es bereits ein Konto',
    'weak-password' => 'Das Passwort muss mindestens 6 Zeichen lang sein',
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' => 'E-Mail-Adresse oder Passwort falsch',
    'too-many-requests' => 'Zu viele Versuche, bitte später erneut versuchen',
    'network-request-failed' => 'Keine Internetverbindung',
    _ => 'Fehler: ${error.message ?? error.code}',
  };
}

/// Sign in or sign up with a firstname.surname@gruppe81.at address.
/// Signing up sends a verification email.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _passwordRepeat = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  String? _emailError;
  String? _passwordError;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordRepeat.dispose();
    super.dispose();
  }

  String get _localPart => _email.text.trim().toLowerCase();

  /// Sends a Firebase password reset email to the entered address.
  Future<void> _resetPassword() async {
    if (!isValidEmailLocalPart(_localPart)) {
      setState(() => _emailError = 'Bitte im Format vorname.nachname eingeben');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: '$_localPart$emailDomain',
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'E-Mail zum Zurücksetzen des Passworts an '
            '$_localPart$emailDomain gesendet',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(authErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    setState(() {
      _emailError = isValidEmailLocalPart(_localPart)
          ? null
          : 'Bitte im Format vorname.nachname eingeben';
      _passwordError = _signUp && _password.text != _passwordRepeat.text
          ? 'Die Passwörter stimmen nicht überein'
          : null;
    });
    if (_emailError != null || _passwordError != null) return;
    setState(() => _busy = true);
    final auth = FirebaseAuth.instance;
    final email = '$_localPart$emailDomain';
    try {
      if (_signUp) {
        final credential = await auth.createUserWithEmailAndPassword(
          email: email,
          password: _password.text,
        );
        await credential.user!.sendEmailVerification();
      } else {
        await auth.signInWithEmailAndPassword(
          email: email,
          password: _password.text,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _passwordError = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final validEmail = isValidEmailLocalPart(_localPart);
    return Scaffold(
      appBar: AppBar(title: const Text('81er Material App')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(spacing),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _signUp ? 'Registrieren' : 'Anmelden',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: spacing),
                TextField(
                  controller: _email,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'E-Mail',
                    hintText: 'vorname.nachname',
                    suffixText: emailDomain,
                    errorText: _emailError,
                    // The name cannot be chosen, it follows from the email.
                    helperText: _signUp && validEmail
                        ? 'Name: ${nameFromEmail(_localPart)}'
                        : null,
                  ),
                  onChanged: (_) => setState(() => _emailError = null),
                ),
                const SizedBox(height: spacing),
                TextField(
                  controller: _password,
                  obscureText: true,
                  keyboardType: TextInputType.visiblePassword,
                  decoration: InputDecoration(
                    labelText: 'Passwort',
                    errorText: _signUp ? null : _passwordError,
                  ),
                  onSubmitted: _signUp ? null : (_) => _submit(),
                ),
                if (_signUp) ...[
                  const SizedBox(height: spacing),
                  TextField(
                    controller: _passwordRepeat,
                    obscureText: true,
                    keyboardType: TextInputType.visiblePassword,
                    decoration: InputDecoration(
                      labelText: 'Passwort wiederholen',
                      errorText: _passwordError,
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ],
                const SizedBox(height: spacing),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(_signUp ? 'Registrieren' : 'Anmelden'),
                ),
                if (!_signUp)
                  TextButton(
                    onPressed: _busy ? null : _resetPassword,
                    child: const Text('Passwort vergessen?'),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _signUp = !_signUp;
                          _passwordError = null;
                        }),
                  child: Text(
                    _signUp
                        ? 'Bereits registriert? Anmelden'
                        : 'Noch kein Konto? Registrieren',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks the signed in user to confirm their email address via the link
/// Firebase sent them.
class VerifyEmailPage extends StatefulWidget {
  const VerifyEmailPage({super.key, required this.user});

  final User user;

  @override
  State<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends State<VerifyEmailPage> {
  bool _busy = false;

  /// Runs [action] and shows its message, or the error, as a snackbar.
  Future<void> _run(Future<String?> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final message = await action();
      if (message != null) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(authErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Reloads the user; once verified, refreshing the token makes the
  /// [AuthGate] continue into the app.
  Future<String?> _checkVerified() async {
    await widget.user.reload();
    final user = FirebaseAuth.instance.currentUser!;
    if (!user.emailVerified) {
      return 'Die E-Mail-Adresse ist noch nicht bestätigt';
    }
    await user.getIdToken(true);
    return null;
  }

  Future<String?> _resend() async {
    await widget.user.sendEmailVerification();
    return 'Bestätigungs-E-Mail wurde erneut gesendet';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('E-Mail bestätigen')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(spacing),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.mark_email_unread_outlined,
                  size: 64,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: spacing),
                Text(
                  'Wir haben eine Bestätigungs-E-Mail an ${widget.user.email} '
                  'gesendet. Bitte öffne den Link darin und tippe dann auf '
                  '„Weiter".',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: spacing),
                FilledButton(
                  onPressed: _busy ? null : () => _run(_checkVerified),
                  child: const Text('Weiter'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _run(_resend),
                  child: const Text('E-Mail erneut senden'),
                ),
                TextButton(
                  onPressed: _busy ? null : FirebaseAuth.instance.signOut,
                  child: const Text('Abmelden'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
