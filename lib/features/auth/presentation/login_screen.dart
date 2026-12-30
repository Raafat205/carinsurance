import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_exception.dart';
import '../../application/presentation/register_wizard_screen.dart';
import 'auth_providers.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _useInsuranceId = true;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final notifier = ref.read(authControllerProvider.notifier);
    if (_useInsuranceId) {
      await notifier.signInWithInsuranceId(
        insuranceId: _identifierController.text,
        password: _passwordController.text,
      );
    } else {
      await notifier.signInWithEmail(
        email: _identifierController.text,
        password: _passwordController.text,
      );
    }
  }

  Future<void> _showResetDialog() async {
    var identifier = _identifierController.text;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Password'),
        content: TextFormField(
          initialValue: identifier,
          onChanged: (value) => identifier = value,
          decoration: InputDecoration(
            labelText: _useInsuranceId ? 'Insurance ID' : 'Email Address',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = identifier.trim();
              if (value.isNotEmpty) Navigator.pop(ctx, value);
            },
            child: const Text('Send Reset Link'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;

    try {
      final msg = await ref.read(authControllerProvider.notifier).resetPassword(
            byInsuranceId: _useInsuranceId,
            identifier: result,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapErrorToMessage(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState.isLoading;
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.directions_car_filled,
                      size: 56,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Cairo Auto Shield',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: true,
                          label: Text('Insurance ID'),
                          icon: Icon(Icons.badge_outlined),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text('Email'),
                          icon: Icon(Icons.email_outlined),
                        ),
                      ],
                      selected: {_useInsuranceId},
                      onSelectionChanged: isLoading
                          ? null
                          : (set) {
                        ref
                            .read(authControllerProvider.notifier)
                            .clearError();
                        _formKey.currentState?.reset();
                        setState(() {
                          _useInsuranceId = set.first;
                          _identifierController.clear();
                          _passwordController.clear();
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _useInsuranceId
                          ? 'Active customers: sign in with your Insurance ID'
                          : 'Pending customers, Company & Trucks: sign in with email',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _identifierController,
                      keyboardType: _useInsuranceId
                          ? TextInputType.text
                          : TextInputType.emailAddress,
                      textCapitalization: _useInsuranceId
                          ? TextCapitalization.characters
                          : TextCapitalization.none,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: _useInsuranceId ? 'Insurance ID' : 'Email',
                        hintText: _useInsuranceId ? 'INS-XXXXXXXX' : null,
                        prefixIcon: Icon(
                          _useInsuranceId
                              ? Icons.badge_outlined
                              : Icons.email_outlined,
                        ),
                      ),
                      validator: (v) {
                        final val = v?.trim() ?? '';
                        if (val.isEmpty) {
                          return _useInsuranceId
                              ? 'Enter your Insurance ID'
                              : 'Enter your email address';
                        }
                        if (!_useInsuranceId && !val.contains('@')) {
                          return 'Enter a valid email address';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return 'Enter your password';
                        }
                        return null;
                      },
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: isLoading ? null : _showResetDialog,
                        child: const Text('Forgot Password?'),
                      ),
                    ),
                    if (authState.hasError) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          mapErrorToMessage(authState.error!),
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: isLoading ? null : _submit,
                      child: isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Sign In'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: isLoading
                          ? null
                          : () {
                        ref
                            .read(authControllerProvider.notifier)
                            .clearError();
                        _formKey.currentState?.reset();
                        _identifierController.clear();
                        _passwordController.clear();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const RegisterWizardScreen(),
                          ),
                        );
                      },
                      child: const Text('New Customer? Apply for Insurance'),
                    ),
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
