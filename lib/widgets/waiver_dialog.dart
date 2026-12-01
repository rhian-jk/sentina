import 'package:flutter/material.dart';
import '../models/equipment.dart';

class WaiverDialog extends StatelessWidget {
  final BorrowRecord record;

  const WaiverDialog({super.key, required this.record});

  void _approveWaiver(BuildContext context) {
    final prof = currentUserNotifier.value;
    record.waiverStatus = 'Approved';
    record.status = 'Pending Lab Permit';

    addNotification(
      targetUserId: record.borrowerId,
      labName: record.labName,
      title: 'Professor Waiver Approved',
      message:
          'Prof. ${prof?.fullName ?? record.professorName ?? "Faculty"} approved your waiver for ${record.quantity} x ${record.equipmentName}. Now awaiting Lab Technician permit.',
    );

    addNotification(
      targetUserId: 'LAB_TECH',
      targetRole: 'Lab Technician',
      labName: record.labName,
      title: 'Request Ready for Lab Permit',
      message:
          '${record.borrowerName} (${record.quantity} x ${record.equipmentName}) has an approved waiver from Prof. ${prof?.fullName ?? record.professorName ?? "Faculty"} and awaits lab permit.',
    );

    addAuditLog(
      actorName: prof?.fullName ?? record.professorName ?? 'Faculty',
      actorRole: 'Faculty',
      labName: record.labName,
      actionType: 'WAIVER',
      summary:
          'Approved waiver for ${record.borrowerName} (${record.quantity}x ${record.equipmentName}, ${record.durationDays}d).',
    );

    final messenger = ScaffoldMessenger.of(context);
    notifyInventoryChanged();
    Navigator.pop(context);

    messenger.showSnackBar(
      SnackBar(
        content: Text('Waiver approved for ${record.borrowerName}.'),
        backgroundColor: Colors.teal,
      ),
    );
  }

  void _declineWaiver(BuildContext context) {
    final prof = currentUserNotifier.value;
    record.waiverStatus = 'Declined';
    record.status = 'Waiver Declined';

    final eq = globalEquipmentList.cast<Equipment?>().firstWhere(
          (e) => e!.id == record.equipmentId,
          orElse: () => null,
        );
    if (eq != null) {
      eq.availableStock =
          (eq.availableStock + record.quantity).clamp(0, eq.totalStock);
      eq.borrowedStock =
          (eq.borrowedStock - record.quantity).clamp(0, eq.totalStock);
      if (eq.availableStock > 0) {
        eq.status = 'Available';
      }
      notifyWaitlistForEquipment(eq.id, eq.availableStock);
    }

    addNotification(
      targetUserId: record.borrowerId,
      labName: record.labName,
      title: 'Professor Waiver Declined',
      message:
          'Prof. ${prof?.fullName ?? record.professorName ?? "Faculty"} declined your waiver for ${record.quantity} x ${record.equipmentName}. Reserved stock was released.',
    );

    addAuditLog(
      actorName: prof?.fullName ?? record.professorName ?? 'Faculty',
      actorRole: 'Faculty',
      labName: record.labName,
      actionType: 'WAIVER',
      summary:
          'Declined waiver for ${record.borrowerName} (${record.quantity}x ${record.equipmentName}); stock restored.',
    );

    final messenger = ScaffoldMessenger.of(context);
    notifyInventoryChanged();
    Navigator.pop(context);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
            'Waiver declined for ${record.borrowerName}; stock restored.'),
        backgroundColor: Colors.orange.shade800,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final imgPath = getEquipmentImagePath(record.equipmentId);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Row(
        children: [
          Icon(Icons.verified_user_outlined, color: Color(0xFF1565C0)),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Professor Waiver Review',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F7FC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.blue.shade100),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 78,
                      height: 78,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Image.asset(
                        imgPath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.science_outlined,
                          size: 36,
                          color: Colors.blue.shade700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            record.equipmentName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            'Code: ${record.modelCode} • ${record.labName}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              _miniTag('Qty: ${record.quantity}'),
                              _miniTag('${record.durationDays} day(s)'),
                              _miniTag('Due: ${formatShortDate(record.dueDate)}'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Student: ${record.borrowerName} (ID: ${record.borrowerId})',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text('Department: ${record.department}'),
              const SizedBox(height: 4),
              Text(
                  'Professor Indicated: ${record.professorName ?? "-"} (${record.professorEmail ?? "no email"})'),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Text(
                  'Purpose: ${record.purpose}',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Approving confirms you authorize this student to borrow the equipment above under your name.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => _declineWaiver(context),
          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
          child: const Text('Decline', style: TextStyle(color: Colors.white)),
        ),
        ElevatedButton(
          onPressed: () => _approveWaiver(context),
          style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade700),
          child: const Text('Approve Waiver',
              style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }

  Widget _miniTag(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Colors.blue.shade900,
        ),
      ),
    );
  }
}