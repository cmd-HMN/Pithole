import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/state/app_providers.dart';
import '../../../core/widgets/soft_widgets.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  String _queueTab = 'Active';
  String _sevFilter = 'All';

  @override
  Widget build(BuildContext context) {
    final all = [...ref.watch(reportsProvider)]..sort((a, b) => b.priority.score.compareTo(a.priority.score));
    final activeList = all.where((r) => r.status != 'Resolved').toList();
    final resolvedList = all.where((r) => r.status == 'Resolved').toList();
    final highCount = activeList.where((r) => r.severity.label == 'High').length;

    final baseList = _queueTab == 'Active' ? activeList : resolvedList;
    final filtered = _sevFilter == 'All'
        ? baseList
        : baseList.where((r) => r.severity.label == _sevFilter).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Admin Priority Queue')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Row(
              children: [
                Expanded(child: _KpiBox(label: 'Active', value: '${activeList.length}', color: Theme.of(context).colorScheme.primary)),
                const SizedBox(width: 10),
                Expanded(child: _KpiBox(label: 'High Risk', value: '$highCount', color: Theme.of(context).colorScheme.error)),
                const SizedBox(width: 10),
                Expanded(child: _KpiBox(label: 'Resolved', value: '${resolvedList.length}', color: Colors.green.shade700)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<String>(
                    segments: [
                      ButtonSegment(value: 'Active', label: Text('Active (${activeList.length})')),
                      ButtonSegment(value: 'Resolved', label: Text('Resolved (${resolvedList.length})')),
                    ],
                    selected: {_queueTab},
                    onSelectionChanged: (s) => setState(() => _queueTab = s.first),
                  ),
                ),
                const SizedBox(width: 10),
                DropdownButton<String>(
                  value: _sevFilter,
                  underline: const SizedBox.shrink(),
                  items: ['All', 'High', 'Medium', 'Low']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontWeight: FontWeight.w600))))
                      .toList(),
                  onChanged: (v) => setState(() => _sevFilter = v ?? 'All'),
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? StateView(
                    kind: ViewStateKind.empty,
                    title: _queueTab == 'Active' ? 'All caught up!' : 'No resolved reports yet',
                    subtitle: _queueTab == 'Active'
                        ? 'Zero active reports match this filter.'
                        : 'Resolved reports will appear here after maintenance.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final r = filtered[i];
                      return SoftCard(
                        onTap: () => context.push('/admin/report/${r.id}'),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: _queueTab == 'Resolved' ? Colors.green.shade700 : Theme.of(context).colorScheme.primary,
                              child: _queueTab == 'Resolved'
                                  ? const Icon(Icons.check, color: Colors.white)
                                  : Text('#${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('${r.id} • P=${r.priority.score.toStringAsFixed(1)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                      SeverityBadge(label: r.severity.label),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text('${r.roadType}  •  ${r.status}  •  Nearby: ${r.priority.nearbyCount}'),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _KpiBox extends StatelessWidget {
  const _KpiBox({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      child: Column(
        children: [
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
