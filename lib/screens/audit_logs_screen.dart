import 'package:flutter/material.dart';
import '../models/equipment.dart';

class AuditLogsScreen extends StatefulWidget {
  const AuditLogsScreen({super.key});

  @override
  State<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends State<AuditLogsScreen> {
  String _selectedFilter = 'All'; // 'All', 'Delinquent', 'Waivers', 'Conditions'
  String _searchQuery = '';

  Color _badgeColorForType(String type) {
    switch (type) {
      case 'DELINQUENCY':
        return Colors.red.shade700;
      case 'CONDITION_ALERT':
      case 'CONDITION':
        return Colors.deepOrange.shade700;
      case 'PAYMENT_WAIVER':
      case 'WAIVER_ACK':
      case 'PAYMENT_CONFIRMED':
        return Colors.purple.shade700;
      case 'RETURN':
      case 'RETURN_STATUS':
        return Colors.green.shade700;
      default:
        return Colors.teal.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: inventoryRevision,
      builder: (context, _, _) {
        final user = currentUserNotifier.value;
        final labName = user?.labName ?? 'Medical Lab';
        final labLogs =
            globalAuditLogs.where((l) => l.labName == labName).toList();
        final delinquentRecs = globalBorrowHistory
            .where((r) => r.labName == labName && r.isDelinquent)
            .toList();

        final q = _searchQuery.trim().toLowerCase();
        final filteredLogs = labLogs.where((log) {
          final matchesFilter = switch (_selectedFilter) {
            'Delinquent' => log.actionType == 'DELINQUENCY',
            'Waivers' => log.actionType == 'PAYMENT_WAIVER' ||
                log.actionType == 'WAIVER_ACK' ||
                log.actionType == 'PAYMENT_CONFIRMED',
            'Conditions' => log.actionType == 'CONDITION' ||
                log.actionType == 'CONDITION_ALERT',
            _ => true,
          };
          final matchesSearch = q.isEmpty ||
              log.summary.toLowerCase().contains(q) ||
              log.actorName.toLowerCase().contains(q) ||
              log.actionType.toLowerCase().contains(q);
          return matchesFilter && matchesSearch;
        }).toList();

        return Scaffold(
          backgroundColor: const Color(0xFFF0FDFA),
          appBar: AppBar(
            backgroundColor: const Color(0xFF047857),
            foregroundColor: Colors.white,
            title: Text('$labName • Audit & Delinquency'),
          ),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (delinquentRecs.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.shade400),
                    ),
                    child: Text(
                      'Delinquent / Past-Due Items in $labName: ${delinquentRecs.map((r) => "${r.borrowerName} (${r.quantity}x ${r.equipmentName}, Due ${formatShortDate(r.dueDate)})").join(" • ")}',
                      style: TextStyle(
                        color: Colors.red.shade900,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search audit logs by borrower, item, or action...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.teal.shade200),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['All', 'Delinquent', 'Waivers', 'Conditions']
                        .map((chip) {
                      final active = _selectedFilter == chip;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(chip,
                              style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      active ? Colors.white : Colors.black87)),
                          selected: active,
                          selectedColor: const Color(0xFF047857),
                          onSelected: (_) =>
                              setState(() => _selectedFilter = chip),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: filteredLogs.isEmpty
                      ? Center(
                          child: Text(
                            'No matching audit logs found.',
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        )
                      : ListView.separated(
                          itemCount: filteredLogs.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final log = filteredLogs[idx];
                            final col = _badgeColorForType(log.actionType);
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: col.withValues(alpha: 0.25)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: col.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      log.actionType,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: col,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          log.summary,
                                          style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${log.actorName} (${log.actorRole}) • ${formatShortDate(log.timestamp)}',
                                          style: TextStyle(
                                              fontSize: 11.5,
                                              color: Colors.grey.shade600),
                                        ),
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
          ),
        );
      },
    );
  }
}