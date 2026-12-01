import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/equipment.dart';

class WaiverDialog extends StatefulWidget {
  final BorrowRecord record;
  const WaiverDialog({super.key, required this.record});

  @override
  State<WaiverDialog> createState() => _WaiverDialogState();
}

class _WaiverDialogState extends State<WaiverDialog> {
  final SupabaseClient _db = Supabase.instance.client;
  final _remarksController = TextEditingController();
  bool _isSubmitting = false;

  Future<void> _decide(bool approve) async {
    if (_isSubmitting) return;
    final prof = currentUserNotifier.value;
    if (prof == null) return;

    setState(() => _isSubmitting = true);

    final rec = widget.record;
    final remark = _remarksController.text.trim();

    if (approve) {
      rec.waiverStatus = 'Approved';
      rec.status = 'Awaiting Lab Permit';
    } else {
      rec.waiverStatus = 'Declined';
      rec.status = 'Waiver Declined';

      final eq = globalEquipmentList.cast<Equipment?>().firstWhere(
            (e) => e!.id == rec.equipmentId,
            orElse: () => null,
          );
      if (eq != null) {
        eq.borrowedStock =
            (eq.borrowedStock - rec.quantity).clamp(0, eq.totalStock);
        eq.availableStock = (eq.totalStock - eq.borrowedStock - eq.brokenStock)
            .clamp(0, eq.totalStock);
        if (eq.availableStock > 0 && !eq.isBroken) {
          eq.status = 'Available';
          notifyWaitlistForEquipment(eq.id, eq.availableStock);
        }
        if (eq.dbId != null) {
          try {
            await _db.from('equipment').update({
              'available_stock': eq.availableStock,
              'borrowed_stock': eq.borrowedStock,
              'status': eq.status,
            }).eq('id', eq.dbId!);
          } catch (_) {}
        }
      }
    }

    final recIdInt = int.tryParse(rec.id);
    if (recIdInt != null) {
      try {
        await _db.from('borrow_records').update({
          'waiver_status': rec.waiverStatus,
          'status': rec.status,
        }).eq('id', recIdInt);
      } catch (_) {}
    }

    final studentNotifTitle =
        approve ? 'Professor Waiver Approved' : 'Professor Waiver Declined';
    final studentNotifMsg = approve
        ? 'Prof. ${prof.fullName} approved your waiver for ${rec.quantity}x ${rec.equipmentName}. Now awaiting Lab Technician permit.'
        : 'Prof. ${prof.fullName} declined your waiver for ${rec.quantity}x ${rec.equipmentName}${remark.isNotEmpty ? " ($remark)" : ""}.';

    addNotification(
      targetUserId: rec.borrowerId,
      labName: rec.labName,
      title: studentNotifTitle,
      message: studentNotifMsg,
    );

    if (approve) {
      addNotification(
        targetUserId: 'LAB_TECH',
        targetRole: 'Lab Technician',
        labName: rec.labName,
        title: 'Waiver Approved — Permit Needed',
        message:
            '${rec.borrowerName}\'s waiver for ${rec.quantity}x ${rec.equipmentName} was approved by Prof. ${prof.fullName}. Ready for permit review.',
      );
    }

    final auditSummary =
        'Prof. ${prof.fullName} ${approve ? "approved" : "declined"} ${rec.borrowerName}\'s waiver for ${rec.quantity}x ${rec.equipmentName}${remark.isNotEmpty ? " • Remark: $remark" : ""}.';

    addAuditLog(
      actorName: prof.fullName,
      actorRole: prof.role,
      labName: rec.labName,
      actionType: approve ? 'WAIVER_APPROVED' : 'WAIVER_DECLINED',
      summary: auditSummary,
    );

    final labId = labIdByName[rec.labName] ?? 1;
    try {
      await _db.from('notifications').insert({
        'target_role': approve ? 'Lab Technician' : 'Student',
        'lab_id': labId,
        'title': studentNotifTitle,
        'message': studentNotifMsg,
        'is_read': false,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}

    try {
      await _db.from('audit_logs').insert({
        'lab_id': labId,
        'action_type': approve ? 'WAIVER_APPROVED' : 'WAIVER_DECLINED',
        'summary': auditSummary,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}

    notifyInventoryChanged();
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          approve
              ? 'Waiver approved for ${rec.borrowerName}.'
              : 'Waiver declined for ${rec.borrowerName}.',
        ),
      ),
    );
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rec = widget.record;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text(
        'Waiver Authorization Decision',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          maxHeight: MediaQuery.sizeOf(context).height * 0.62,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Student: ${rec.borrowerName} (${rec.borrowerId})',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              const SizedBox(height: 4),
              Text(
                'Item: ${rec.quantity}x ${rec.equipmentName} (${rec.modelCode})',
                style: const TextStyle(fontSize: 13),
              ),
              Text(
                'Mode: ${rec.requestMode} • Borrow: ${formatShortDate(rec.borrowDate)} • Due: ${formatShortDate(rec.dueDate)}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
              Text(
                'Purpose: ${rec.purpose}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _remarksController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Remarks / Notes (Optional)',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11)),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          onPressed: _isSubmitting ? null : () => _decide(false),
          style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent),
          child: const Text('Decline'),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : () => _decide(true),
          child: _isSubmitting
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Approve Waiver'),
        ),
      ],
    );
  }
}