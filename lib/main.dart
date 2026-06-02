import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  if (supabaseUrl.isEmpty || supabasePublishableKey.isEmpty) {
    runApp(
      const MaterialApp(
        home: MissingConfigPage(),
      ),
    );
    return;
  }

  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabasePublishableKey,
  );

  runApp(const ManagerAuthApp());
}

class MissingConfigPage extends StatelessWidget {
  const MissingConfigPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Missing SUPABASE_URL or SUPABASE_PUBLISHABLE_KEY.\n'
            'Pass both with --dart-define when running the app.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

class ManagerAuthApp extends StatelessWidget {
  const ManagerAuthApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Manager Auth',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      initialData: AuthState(AuthChangeEvent.initialSession, auth.currentSession),
      builder: (context, snapshot) {
        final session = snapshot.data?.session;
        if (session == null) return const LoginPage();
        return const ProfileGate();
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isSignUp = false;
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      if (_isSignUp) {
        await auth.signUp(email: _email.text.trim(), password: _password.text);
      } else {
        await auth.signInWithPassword(email: _email.text.trim(), password: _password.text);
      }
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manager Login')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _loading ? null : _submit,
              child: Text(_loading ? 'Please wait...' : (_isSignUp ? 'Sign up' : 'Sign in')),
            ),
            TextButton(
              onPressed: _loading ? null : () => setState(() => _isSignUp = !_isSignUp),
              child: Text(_isSignUp ? 'Already have account? Sign in' : 'Need account? Sign up'),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileGate extends StatefulWidget {
  const ProfileGate({super.key});

  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  Future<Map<String, dynamic>?> _loadProfile() async {
    final uid = Supabase.instance.client.auth.currentUser!.id;
    final data = await Supabase.instance.client
        .from('manager_profiles')
        .select()
        .eq('user_id', uid)
        .maybeSingle();
    return data;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _loadProfile(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final profile = snapshot.data;
        if (profile == null) return const OnboardingPage();
        return ProfilePage(profile: profile);
      },
    );
  }
}

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _loginKey = TextEditingController();
  final _phone = TextEditingController();
  Uint8List? _imageBytes;
  bool _loading = false;
  String? _error;

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _imageBytes = bytes);
  }

  Future<String> _uploadProfileImage(Uint8List bytes) async {
    final uid = Supabase.instance.client.auth.currentUser!.id;
    final path = '$uid/profile.jpg';
    await Supabase.instance.client.storage.from('manager-profile-images').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );
    return Supabase.instance.client.storage.from('manager-profile-images').getPublicUrl(path);
  }

  Future<void> _claim() async {
    if (_imageBytes == null) {
      setState(() => _error = 'Profile image is required.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final imageUrl = await _uploadProfileImage(_imageBytes!);
      await Supabase.instance.client.rpc(
        'claim_manager_login_key',
        params: {
          'p_login_key': _loginKey.text.trim(),
          'p_profile_image_url': imageUrl,
          'p_phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        },
      );
      if (mounted) setState(() {});
    } on PostgrestException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Complete Manager Profile'),
        actions: [
          IconButton(
            onPressed: () => Supabase.instance.client.auth.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            const Text('Use your manager login key to activate this account.'),
            const SizedBox(height: 12),
            TextField(
              controller: _loginKey,
              decoration: const InputDecoration(labelText: 'Manager login key'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone number (optional)'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _loading ? null : _pickImage,
              icon: const Icon(Icons.image),
              label: Text(_imageBytes == null ? 'Upload profile image (required)' : 'Change image'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _loading ? null : _claim,
              child: Text(_loading ? 'Activating...' : 'Activate account'),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.profile});

  final Map<String, dynamic> profile;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _otp = TextEditingController();
  bool _sendingOtp = false;
  bool _verifyingOtp = false;
  String? _message;
  String? _error;

  String? get _phone => widget.profile['phone'] as String?;

  Future<void> _sendOtp() async {
    if (_phone == null || _phone!.isEmpty) {
      setState(() => _error = 'No phone number available in your profile.');
      return;
    }
    setState(() {
      _sendingOtp = true;
      _error = null;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithOtp(phone: _phone!);
      setState(() => _message = 'OTP sent to $_phone');
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sendingOtp = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (_phone == null || _phone!.isEmpty) {
      setState(() => _error = 'No phone number available.');
      return;
    }
    setState(() {
      _verifyingOtp = true;
      _error = null;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.verifyOTP(
        phone: _phone!,
        token: _otp.text.trim(),
        type: OtpType.sms,
      );
      await Supabase.instance.client
          .from('manager_profiles')
          .update({'phone_otp_enabled': true}).eq('user_id', Supabase.instance.client.auth.currentUser!.id);
      setState(() => _message = 'Phone OTP verified and enabled.');
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _verifyingOtp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fullName = widget.profile['full_name'] as String? ?? '';
    final memberId = widget.profile['member_id'] as String? ?? '';
    final imageUrl = widget.profile['profile_image_url'] as String? ?? '';
    final otpEnabled = widget.profile['phone_otp_enabled'] == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manager Profile'),
        actions: [
          IconButton(
            onPressed: () => Supabase.instance.client.auth.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            CircleAvatar(
              radius: 44,
              backgroundImage: imageUrl.isNotEmpty ? NetworkImage(imageUrl) : null,
              child: imageUrl.isEmpty ? const Icon(Icons.person, size: 40) : null,
            ),
            const SizedBox(height: 16),
            Text('Name: $fullName', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Member ID: $memberId', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Phone: ${_phone ?? "Not provided"}'),
            const SizedBox(height: 24),
            Text(
              'Phone OTP (optional)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(otpEnabled ? 'OTP already enabled.' : 'Enable OTP verification on your phone number.'),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _sendingOtp ? null : _sendOtp,
              child: Text(_sendingOtp ? 'Sending OTP...' : 'Send OTP'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _otp,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Enter OTP'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _verifyingOtp ? null : _verifyOtp,
              child: Text(_verifyingOtp ? 'Verifying...' : 'Verify OTP'),
            ),
            if (_message != null) ...[
              const SizedBox(height: 10),
              Text(_message!, style: const TextStyle(color: Colors.green)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
    );
  }
}
