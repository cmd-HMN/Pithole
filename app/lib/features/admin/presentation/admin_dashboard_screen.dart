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
  String _sevFilter = 'All';
  String _statusFilter = 'All';

  @override
  Widget build(BuildContext context) {
    final all = [...ref.watch(reportsProvider)]..sort((a, b) => b.priority.score.compareTo(a.priority.score));
    final filtered = all.where((r) {
      final sevOk = _sevFilter == 'All' || r.severity.label == _sevFilter;
      final stOk = _statusFilter == 'All' || r.status == _statusFilter;
      return sevOk && stOk;
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Admin Priority Queue')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _sevFilter,
                    decoration: const InputDecoration(labelText: 'Severity', isDense: true, border: OutlineInputBorder()),
                    items: ['All', 'High', 'Medium', 'Low'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                    onChanged: (v) => setState(() => _sevFilter = v ?? 'All'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _statusFilter,
                    decoration: const InputDecoration(labelText: 'Status', isDense: true, border: OutlineInputBorder()),
                    items: ['All', 'Submitted', 'Analyzed', 'Assigned', 'Resolved']
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (v) => setState(() => _statusFilter = v ?? 'All'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const StateView(kind: ViewStateKind.empty, title: 'No matching reports', subtitle: 'Adjust severity or status filters.')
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
                              backgroundColor: Theme.of(context).colorScheme.primary,
                              child: Text('#${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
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
