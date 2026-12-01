import 'package:flutter/material.dart';
import '../models/equipment.dart';
import '../widgets/waiver_dialog.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _isForCurrentUser(AppNotification n, AppUser user) {
    if (n.targetUserId.toLowerCase() == user.userId.toLowerCase()) return true;
    if (n.targetUserId == 'ALL_LAB' && n.labName == user.labName) return true;
    if (user.role != 'Lab Technician' &&
        n.targetUserId == 'ALL_FACULTY_AND_STUDENTS' &&
        n.labName == user.labName) {
      return true;
    }
    if (user.role == 'Faculty' &&
        n.targetRole == 'Faculty' &&
        n.labName == user.labName) {
      if (n.targetProfessorEmail != null &&
          n.targetProfessorEmail!.trim().isNotEmpty) {
        return n.targetProfessorEmail!.trim().toLowerCase() ==
            user.email.trim().toLowerCase();
      }
      return true;
    }
    if (user.role == 'Lab Technician' &&
        n.targetRole == 'Lab Technician' &&
        n.labName == user.labName) {
      return true;
    }
    return false;
  }

  BorrowRecord? _findMatchingPendingWaiver(AppNotification n, AppUser user) {
    if (user.role != 'Faculty') return null;
    try {
      return globalBorrowHistory.firstWhere(
        (rec) =>
            rec.labName == user.labName &&
            rec.waiverStatus == 'Pending Prof Waiver' &&
            recordMatchesFaculty(rec, user) &&
            n.message.startsWith(rec.borrowerName),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: inventoryRevision,
      builder: (context, _, _) {
        final user = currentUserNotifier.value;
        final visibleNotifs = user == null
            ? <AppNotification>[]
            : globalNotifications
                .where((n) => _isForCurrentUser(n, user))
                .toList();

        return Scaffold(
          backgroundColor: const Color(0xFFF4F7FC),
          appBar: AppBar(
            title: const Text('Notifications'),
            actions: [
              if (visibleNotifs.isNotEmpty)
                TextButton(
                  onPressed: () {
                    for (final n in visibleNotifs) {
                      n.isRead = true;
                    }
                    notifyInventoryChanged();
                  },
                  child: const Text('Mark all read'),
                ),
            ],
          ),
          body: visibleNotifs.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_none_rounded,
                          size: 52, color: Colors.blueGrey.shade300),
                      const SizedBox(height: 10),
                      Text(
                        'No notifications yet.',
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 15),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: visibleNotifs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final n = visibleNotifs[index];
                    final linkedWaiver =
                        user != null ? _findMatchingPendingWaiver(n, user) : null;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: n.isRead ? Colors.white : Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.blue.shade100),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  n.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                formatShortDate(n.createdAt),
                                style: TextStyle(
                                    color: Colors.grey.shade600, fontSize: 12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            n.message,
                            style: const TextStyle(fontSize: 13, height: 1.35),
                          ),
                          if (linkedWaiver != null) ...[
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: ElevatedButton(
                                onPressed: () {
                                  n.isRead = true;
                                  showDialog(
                                    context: context,
                                    builder: (_) =>
                                        WaiverDialog(record: linkedWaiver),
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1565C0),
                                ),
                                child: const Text(
                                  'Review Waiver',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}