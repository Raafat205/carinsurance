import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/app_user.dart';
import 'application_providers.dart';

class CompanyApplicationsScreen extends ConsumerStatefulWidget {
  const CompanyApplicationsScreen({super.key});

  @override
  ConsumerState<CompanyApplicationsScreen> createState() =>
      _CompanyApplicationsScreenState();
}

class _CompanyApplicationsScreenState
    extends ConsumerState<CompanyApplicationsScreen> {
  bool _pendingOnly = true;

  Future<void> _approve(AppUser customer) async {
    final ok = await ref
        .read(applicationControllerProvider.notifier)
        .approve(customer.uid);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Approved ${customer.name}.'
              : mapErrorToMessage(
                  ref.read(applicationControllerProvider).error ?? 'Failed',
                ),
        ),
      ),
    );
  }

  Future<void> _reject(AppUser customer) async {
    final formKey = GlobalKey<FormState>();
    var reasonText = '';
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reject ${customer.name}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            onChanged: (value) => reasonText = value,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Rejection reason (required)',
            ),
            validator: (value) => (value == null || value.trim().length < 3)
                ? 'Please write a reason (at least 3 characters)'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, reasonText.trim());
              }
            },
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (reason == null || !mounted) return;

    final ok = await ref
        .read(applicationControllerProvider.notifier)
        .reject(customer.uid, reason);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Rejected ${customer.name}.'
              : mapErrorToMessage(
                  ref.read(applicationControllerProvider).error ?? 'Failed',
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appsAsync = ref.watch(customerApplicationsProvider);
    final actionLoading = ref.watch(applicationControllerProvider).isLoading;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              FilterChip(
                label: const Text('Pending Only'),
                selected: _pendingOnly,
                onSelected: (v) => setState(() => _pendingOnly = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: appsAsync.when(
            loading: () => const LoadingView(message: 'Loading applications...'),
            error: (e, _) => ErrorView(message: mapErrorToMessage(e)),
            data: (apps) {
              final filtered = _pendingOnly
                  ? apps
                      .where(
                        (a) =>
                            a.applicationStatus == ApplicationStatus.pending,
                      )
                      .toList()
                  : apps;

              if (filtered.isEmpty) {
                return EmptyView(
                  icon: Icons.assignment_turned_in_outlined,
                  title: _pendingOnly
                      ? 'No pending applications'
                      : 'No customer applications yet',
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final customer = filtered[index];
                  final plan = AppConfig.findPlan(customer.planId);
                  final isPending =
                      customer.applicationStatus == ApplicationStatus.pending;

                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  customer.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                              Chip(label: Text(customer.applicationStatus.label)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text('${customer.email} • ${customer.phone}'),
                          if (plan != null)
                            Text('Plan: ${plan.name} (EGP ${plan.priceEgp}/yr)'),
                          if (customer.vehicle != null)
                            Text(
                              'Car: ${customer.vehicle!.model} (${customer.vehicle!.year}) • ${customer.vehicle!.color} • ${customer.vehicle!.plate}',
                            ),
                          if (customer.vehicle?.photoUrls.isNotEmpty == true) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 72,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: customer.vehicle!.photoUrls.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (_, i) => ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.network(
                                    customer.vehicle!.photoUrls[i],
                                    width: 96,
                                    height: 72,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (isPending) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: actionLoading
                                        ? null
                                        : () => _reject(customer),
                                    child: const Text('Reject'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: actionLoading
                                        ? null
                                        : () => _approve(customer),
                                    child: const Text('Approve'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
