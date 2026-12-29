import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_providers.dart';
import 'application_providers.dart';

class CustomerStatusScreen extends ConsumerStatefulWidget {
  const CustomerStatusScreen({super.key, required this.user});

  final AppUser user;

  @override
  ConsumerState<CustomerStatusScreen> createState() =>
      _CustomerStatusScreenState();
}

class _CustomerStatusScreenState extends ConsumerState<CustomerStatusScreen> {
  bool _openingPayment = false;

  Future<void> _openPayment() async {
    if (_openingPayment) return;
    setState(() => _openingPayment = true);
    try {
      final response = await ref
          .read(apiClientProvider)
          .post('/api/payments/create');
      final url = Uri.tryParse(response['paymentUrl']?.toString() ?? '');
      if (url == null || url.scheme != 'https' || url.host.isEmpty) {
        throw const AppException(
          'The server returned an invalid payment link.',
        );
      }
      await const MethodChannel('car_insurance_app/open_url')
          .invokeMethod<bool>('open', url.toString());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(mapErrorToMessage(error))));
      }
    } finally {
      if (mounted) setState(() => _openingPayment = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final theme = Theme.of(context);
    final plan = AppConfig.findPlan(user.planId);
    final status = user.applicationStatus;

    IconData icon;
    Color accent;
    String headline;
    String message;

    switch (status) {
      case ApplicationStatus.pending:
        icon = Icons.hourglass_top_rounded;
        accent = theme.colorScheme.primary;
        headline = 'Application Under Review';
        message =
            'Our team is reviewing your vehicle details. Once approved, we will email your payment link to ${user.email}.';
        break;
      case ApplicationStatus.approvedAwaitingPayment:
        icon = Icons.mark_email_read_outlined;
        accent = Colors.orange;
        headline = 'Approved — Awaiting Payment';
        message = 'Your application is approved. Open a fresh payment link below to activate your policy.';
        break;
      case ApplicationStatus.rejected:
        icon = Icons.cancel_outlined;
        accent = theme.colorScheme.error;
        headline = 'Application Rejected';
        message = user.rejectionReason?.isNotEmpty == true
            ? 'Reason: ${user.rejectionReason}'
            : 'Your application was not approved.';
        break;
      case ApplicationStatus.active:
        icon = Icons.verified_outlined;
        accent = Colors.green;
        headline = 'Policy Active';
        message = 'Your policy is active.';
        break;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Application Status'),
        actions: [
          IconButton(
            tooltip: 'Sign Out',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(child: Icon(icon, size: 56, color: accent)),
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          headline,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(message, textAlign: TextAlign.center),
                      if (status ==
                          ApplicationStatus.approvedAwaitingPayment) ...[
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _openingPayment ? null : _openPayment,
                          child: _openingPayment
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Open payment'),
                        ),
                      ],
                      const Divider(height: 28),
                      Text('Applicant: ${user.name}'),
                      if (plan != null)
                        Text('Plan: ${plan.name} (EGP ${plan.priceEgp}/yr)'),
                      if (user.vehicle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Vehicle: ${user.vehicle!.model} (${user.vehicle!.year}) • ${user.vehicle!.color} • Plate ${user.vehicle!.plate}',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
