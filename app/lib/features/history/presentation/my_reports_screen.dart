import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/state/app_providers.dart';
import '../../../core/widgets/soft_widgets.dart';

class MyReportsScreen extends ConsumerStatefulWidget {
  const MyReportsScreen({super.key});

  @override
  ConsumerState<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends ConsumerState<MyReportsScreen> {
  String _statusFilter = 'All';

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final all = ref.watch(reportsProvider);
    final mine = user == null ? const [] : all.where((r) => r.userId == user.uid).toList();
    final filtered = _statusFilter == 'All' ? mine : mine.where((r) => r.status == _statusFilter).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('My Reports')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: ['All', 'Submitted', 'Analyzed', 'Assigned', 'Resolved', 'Rejected']
                  .map(
                    (s) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(s),
                        selected: _statusFilter == s,
                        onSelected: (_) => setState(() => _statusFilter = s),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? StateView(
                    kind: ViewStateKind.empty,
                    title: 'No reports yet',
                    subtitle: 'Submit a geo-tagged road photo to track municipal repair progress.',
                    actionLabel: 'Create First Report',
                    onAction: () => context.push('/report/new'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final r = filtered[i];
                      return InkWell(
                        onTap: () => context.push('/report/${r.id}'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(r.id, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                  SeverityBadge(label: r.severity.label),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text('Road: ${r.roadType}  •  Area: ${r.areaPercent.toStringAsFixed(1)}%  •  Status: ${r.status}'),
                              const SizedBox(height: 12),
                              StatusTimeline(currentStatus: r.status),
                            ],
                          ),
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
