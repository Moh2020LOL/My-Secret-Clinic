import '../../core/i18n.dart';

import 'package:flutter/material.dart';
import 'package:powersync/powersync.dart' show SyncStatus;
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../../core/config.dart';
import '../../data/app_services.dart';
import '../../data/backup.dart';
import '../../data/local/database.dart';
import '../home/home_shell.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!AppConfig.isCloud) {
      return StreamBuilder<StaffMember?>(
        stream: app.clinic.watchMe(app.userId),
        builder: (context, me) {
          if (me.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return me.data == null
              ? const CreateClinicScreen()
              : HomeShell(me: me.data!);
        },
      );
    }
    return StreamBuilder(
      stream: app.supabase.auth.onAuthStateChange,
      builder: (context, _) {
        final user = app.supabase.auth.currentUser;
        if (user == null) return const LoginScreen();
        return _ClinicGate(userId: user.id);
      },
    );
  }
}

class _ClinicGate extends StatelessWidget {
  const _ClinicGate({required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return StreamBuilder<StaffMember?>(
      stream: app.clinic.watchMe(userId),
      builder: (context, me) {
        if (me.data != null) return HomeShell(me: me.data!);
        return StreamBuilder<SyncStatus>(
          stream: app.powersync.statusStream,
          initialData: app.powersync.currentStatus,
          builder: (context, status) {
            if (status.data?.hasSynced != true) {
              return Scaffold(
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('بانتظار المزامنة الأولى (تحتاج إنترنت)…'.tr),
                    ],
                  ),
                ),
              );
            }
            return const CreateClinicScreen();
          },
        );
      },
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).supabase.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on AuthException catch (e) {
      _error = 'تعذر الدخول: {0}'.trp([e.message]);
    } catch (_) {
      _error = 'تعذر الاتصال. تسجيل الدخول الأول يحتاج إنترنت.'.tr;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Image.asset('assets/images/icon.png', width: 140),
              ),
              const SizedBox(height: 8),
              Text(
                'My Secret Clinic',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _email,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: 'البريد الإلكتروني'.tr),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                onSubmitted: (_) => _login(),
                decoration: InputDecoration(labelText: 'كلمة المرور'.tr),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _login,
                child: Text('دخول'.tr),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CreateClinicScreen extends StatefulWidget {
  const CreateClinicScreen({super.key});
  @override
  State<CreateClinicScreen> createState() => _CreateClinicScreenState();
}

class _CreateClinicScreenState extends State<CreateClinicScreen> {
  final _clinic = TextEditingController();
  final _name = TextEditingController();
  String? _message;

  @override
  void dispose() {
    _clinic.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_clinic.text.trim().isEmpty || _name.text.trim().isEmpty) return;
    final app = AppScope.of(context);
    if (!AppConfig.isCloud) {
      await app.clinic.createLocalClinic(
        _clinic.text.trim(),
        _name.text.trim(),
        app.userId,
      );
      return;
    }
    try {
      await app.supabase.rpc(
        'create_clinic',
        params: {
          'p_clinic_name': _clinic.text.trim(),
          'p_full_name': _name.text.trim(),
        },
      );
      _message = 'تم الإنشاء، جارٍ التحميل…'.tr;
    } catch (e) {
      _message =
          'تعذر الإنشاء. إن كانت العيادة موجودة فاطلب من المدير إضافتك.\n{0}'
              .trp([e]);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('إعداد العيادة'.tr)),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TextField(
          controller: _clinic,
          decoration: InputDecoration(labelText: 'اسم العيادة'.tr),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          decoration: InputDecoration(labelText: 'اسمك (مدير العيادة)'.tr),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _create, child: Text('إنشاء'.tr)),
        if (AppConfig.isCloud)
          TextButton(
            onPressed: () => AppScope.of(context).signOut(),
            child: Text('تسجيل الخروج'.tr),
          )
        else
          TextButton(
            onPressed: () =>
                pickAndRestore(context, AppScope.of(context).powersync),
            child: Text('عندي نسخة احتياطية'.tr),
          ),
        if (_message != null) Text(_message!),
      ],
    ),
  );
}
