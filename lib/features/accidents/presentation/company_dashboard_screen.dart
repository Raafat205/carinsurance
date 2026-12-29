import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../../application/presentation/company_applications_screen.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/accident.dart';
import 'accident_detail_screen.dart';
import 'accident_providers.dart';

class CompanyDashboardScreen extends ConsumerStatefulWidget {
  const CompanyDashboardScreen({super.key, required this.user});

  final AppUser user;

  @override
  ConsumerState<CompanyDashboardScreen> createState() =>
      _CompanyDashboardScreenState();
}

class _CompanyDashboardScreenState
    extends ConsumerState<CompanyDashboardScreen> {
  int _tabIndex = 0;
  String _search = '';
  AccidentStatus? _statusFilter;

  @override
  Widget build(BuildContext context) {
    final accidentsAsync = ref.watch(allAccidentsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _tabIndex == 0
              ? 'Incoming & Active Claims'
              : _tabIndex == 1
                  ? 'Applications'
                  : 'All Orders',
        ),
        actions: [
          IconButton(
            tooltip: 'Sign Out',
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: _tabIndex == 1
          ? const CompanyApplicationsScreen()
          : accidentsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(message: mapErrorToMessage(e)),
              data: (accidents) {
                if (_tabIndex == 0) {
                  final active = accidents.where((a) => !a.status.isTerminal).toList();
                  if (active.isEmpty) {
                    return const EmptyView(
                      icon: Icons.check_circle_outline,
                      title: 'No active accident claims',
                    );
                  }
                  return _buildAccidentList(active);
                }

                final filtered = accidents.where((a) {
                  if (_statusFilter != null && a.status != _statusFilter) {
                    return false;
                  }
                  if (_search.isNotEmpty) {
                    final q = _search.toLowerCase();
                    return a.customerName.toLowerCase().contains(q) ||
                        a.insuranceId.toLowerCase().contains(q) ||
                        a.description.toLowerCase().contains(q);
                  }
                  return true;
                }).toList();

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Search by customer, ID, or description',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (v) => setState(() => _search = v.trim()),
                      ),
                    ),
                    SizedBox(
                      height: 44,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: const Text('All'),
                              selected: _statusFilter == null,
                              onSelected: (_) =>
                                  setState(() => _statusFilter = null),
                            ),
                          ),
                          ...AccidentStatus.values.map(
                            (s) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                label: Text(s.label),
                                selected: _statusFilter == s,
                                onSelected: (_) =>
                                    setState(() => _statusFilter = s),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? const EmptyView(
                              icon: Icons.search_off,
                              title: 'No matching orders',
                            )
                          : _buildAccidentList(filtered),
                    ),
                  ],
                );
              },
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.car_crash_outlined),
            label: 'Incoming',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            label: 'Applications',
          ),
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            label: 'All Orders',
          ),
        ],
      ),
    );
  }

  Widget _buildAccidentList(List<Accident> list) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final a = list[i];
        return Card(
          child: ListTile(
            title: Text(a.customerName),
            subtitle: Text(
              '${a.insuranceId} • ${a.description}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Chip(label: Text(a.status.label)),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AccidentDetailScreen(
                  accidentId: a.id,
                  viewerRole: UserRole.company,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
