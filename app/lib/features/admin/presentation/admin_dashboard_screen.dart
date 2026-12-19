import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/live_socket.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/widgets/notification_bell.dart';
import '../../../core/widgets/soft_widgets.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  final _searchCtrl = TextEditingController();
  String _queueTab = 'Pending'; // Pending | Assigned | Resolved | Rejected
  String _sevFilter = 'All';
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final all = [...ref.watch(reportsProvider)]..sort((a, b) => b.priority.score.compareTo(a.priority.score));
    final offline = ref.watch(connectionStatusProvider) == LiveConnectionState.offline;
    final pendingList = all.where((r) => r.status == 'Submitted' || r.status == 'Analyzed').toList();
    final assignedList = all.where((r) => r.status == 'Assigned').toList();
    final resolvedList = all.where((r) => r.status == 'Resolved').toList();
    final rejectedList = all.where((r) => r.status == 'Rejected').toList();

    final baseList = switch (_queueTab) {
      'Assigned' => assignedList,
      'Resolved' => resolvedList,
      'Rejected' => rejectedList,
      _ => pendingList,
    };

    final filtered = baseList.where((r) {
      final sevOk = _sevFilter == 'All' || r.severity.label == _sevFilter;
      if (!sevOk) return false;
      if (_query.isEmpty) return true;
      final hay = '${r.id} ${r.roadType} ${r.status} ${r.adminRemarks} ${r.severity.label}'.toLowerCase();
      return hay.contains(_query);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Priority Queue'),
        actions: [
          IconButton(
            tooltip: 'Sync now',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.read(reportsProvider.notifier).syncFromBackend(),
          ),
          const NotificationBellButton(),
        ],
      ),
      body: Column(
        children: [
          if (offline) const OfflineBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(child: _KpiBox(label: 'Pending', value: '${pendingList.length}', color: cs.primary, onTap: () => setState(() => _queueTab = 'Pending'))),
                  const VerticalDivider(width: 1),
                  Expanded(child: _KpiBox(label: 'Assigned', value: '${assignedList.length}', color: const Color(0xFF92400E), onTap: () => setState(() => _queueTab = 'Assigned'))),
                  const VerticalDivider(width: 1),
                  Expanded(child: _KpiBox(label: 'Resolved', value: '${resolvedList.length}', color: Colors.green.shade700, onTap: () => setState(() => _queueTab = 'Resolved'))),
                  const VerticalDivider(width: 1),
                  Expanded(child: _KpiBox(label: 'Rejected', value: '${rejectedList.length}', color: cs.error, onTap: () => setState(() => _queueTab = 'Rejected'))),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                    decoration: InputDecoration(
                      hintText: 'Search by ID, road, or crew remarks...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      isDense: true,
                      filled: true,
                      fillColor: cs.surface,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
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
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'Pending', label: Text('Pend (${pendingList.length})')),
                ButtonSegment(value: 'Assigned', label: Text('Crew (${assignedList.length})')),
                ButtonSegment(value: 'Resolved', label: Text('Done (${resolvedList.length})')),
                ButtonSegment(value: 'Rejected', label: Text('Rej (${rejectedList.length})')),
              ],
              selected: {_queueTab},
              onSelectionChanged: (s) => setState(() => _queueTab = s.first),
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          Expanded(
            child: filtered.isEmpty
                ? StateView(
                    kind: ViewStateKind.empty,
                    title: 'No $_queueTab reports found',
                    subtitle: _query.isNotEmpty ? 'Try a different search term.' : 'Reports in this stage will appear here.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final r = filtered[i];
                      final isAssigned = r.status == 'Assigned';
                      final isResolved = r.status == 'Resolved';
                      final isRejected = r.status == 'Rejected';
                      return InkWell(
                        onTap: () => context.push('/admin/report/${r.id}'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: isRejected
                                    ? cs.error
                                    : (isResolved
                                        ? Colors.green.shade700
                                        : (isAssigned ? const Color(0xFF92400E) : cs.primary)),
                                child: isRejected
                                    ? const Icon(Icons.close, color: Colors.white)
                                    : (isResolved
                                        ? const Icon(Icons.check, color: Colors.white)
                                        : (isAssigned
                                            ? const Icon(Icons.engineering_rounded, color: Colors.white, size: 20)
                                            : Text('#${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)))),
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
                                    if (r.adminRemarks.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        r.adminRemarks,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12, color: cs.primary, fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded),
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

class _KpiBox extends StatelessWidget {
  const _KpiBox({required this.label, required this.value, required this.color, required this.onTap});
  final String label;
  final String value;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
