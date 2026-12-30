import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../profile/presentation/customer_profile_screen.dart';
import 'accident_detail_screen.dart';
import 'accident_providers.dart';
import 'report_accident_screen.dart';

class CustomerHomeScreen extends ConsumerStatefulWidget {
  const CustomerHomeScreen({super.key, required this.user});

  final AppUser user;

  @override
  ConsumerState<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends ConsumerState<CustomerHomeScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final accidentsAsync = ref.watch(
      customerAccidentsProvider(widget.user.uid),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _tabIndex == 0
              ? 'Cairo Auto Shield'
              : _tabIndex == 1
              ? 'Claim History'
              : 'Profile',
        ),
        actions: [
          IconButton(
            tooltip: 'Sign Out',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: _tabIndex == 2
          ? CustomerProfileScreen(user: widget.user)
          : accidentsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(message: mapErrorToMessage(e)),
              data: (accidents) {
                if (_tabIndex == 1) {
                  if (accidents.isEmpty) {
                    return const EmptyView(
                      icon: Icons.history,
                      title: 'No accident reports yet',
                    );
                  }
                  return ListView.separated(
                    key: const PageStorageKey('customer-claim-history'),
                    padding: const EdgeInsets.all(16),
                    itemCount: accidents.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final a = accidents[i];
                      return Card(
                        child: ListTile(
                          title: Text(
                            a.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(formatDateTime(a.incidentAt)),
                          trailing: Chip(label: Text(a.status.label)),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AccidentDetailScreen(
                                accidentId: a.id,
                                viewerRole: UserRole.customer,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }

                final activeClaim = accidents
                    .where((a) => !a.status.isTerminal)
                    .firstOrNull;
                return SingleChildScrollView(
                  key: const PageStorageKey('customer-home'),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Welcome, ${widget.user.name}',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Insurance ID: ${widget.user.insuranceId ?? "-"}',
                              ),
                              if (widget.user.vehicle != null)
                                Text(
                                  'Vehicle: ${widget.user.vehicle!.model} • ${widget.user.vehicle!.plate}',
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: widget.user.isPolicyExpired
                            ? null
                            : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ReportAccidentScreen(
                              customerId: widget.user.uid,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.car_crash_outlined),
                        label: Text(
                          widget.user.isPolicyExpired
                              ? 'Policy expired'
                              : 'Report an Accident',
                        ),
                      ),
                      if (activeClaim != null) ...[
                        const SizedBox(height: 20),
                        Card(
                          child: ListTile(
                            title: const Text('Active Claim'),
                            subtitle: Text(
                              '${activeClaim.status.label} • ${activeClaim.description}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => AccidentDetailScreen(
                                  accidentId: activeClaim.id,
                                  viewerRole: UserRole.customer,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
