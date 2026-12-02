import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/equipment.dart';

class ReturnDialog extends StatefulWidget {
  const ReturnDialog({super.key});

  @override
  State<ReturnDialog> createState() => _ReturnDialogState();
}

class _ReturnDialogState extends State<ReturnDialog> {
  final SupabaseClient _db = Supabase.instance.client;

  BorrowRecord? _selectedRecord;
  int _returnQty = 1;
  String _condition = 'Good / Intact';
  final _notesController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final user = currentUserNotifier.value;
    final active = globalBorrowHistory.where((r) {
      if (user == null) return false;
      final isOwner = r.borrowerId.toLowerCase() == user.userId.toLowerCase();
      return isOwner &&
          r.status != 'Returned' &&
          r.status != 'Waiver Declined' &&
          r.status != 'On Hold' &&
          r.status != 'Pending Final Return Check' &&
          r.remainingToReturn > 0;
    }).toList();
    if (active.isNotEmpty) {
      _selectedRecord = active.first;
      _returnQty = active.first.remainingToReturn.clamp(1, 3);
    }
  }

  Future<void> _submitReturn() async {
    if (_isSubmitting) return;
    final user = currentUserNotifier.value;
    final rec = _selectedRecord;
    if (user == null || rec == null) return;

    setState(() => _isSubmitting = true);

    final qty = _returnQty.clamp(1, rec.remainingToReturn);
    final note = _notesController.text.trim();

    rec.pendingReturnQuantity = qty;
    rec.returnCondition = _condition;
    if (note.isNotEmpty) {
      rec.techNote = note;
    }
    rec.status = 'On Hold';

    final recIdInt = int.tryParse(rec.id);
    if (recIdInt != null) {
      try {
        await _db.from('borrow_records').update({
          'pending_return_quantity': rec.pendingReturnQuantity,
          'return_condition': rec.returnCondition,
          'tech_note': rec.techNote,
          'status': rec.status,
        }).eq('id', recIdInt);
      } catch (_) {}
    }

    final notifTitle = 'Return Submitted — Awaiting Inspection';
    final notifMessage =
        '${user.fullName} submitted $qty x ${rec.equipmentName} (${rec.modelCode}) claiming "$_condition" (Status: On Hold).';
    final auditSummary =
        '${user.fullName} submitted return of $qty x ${rec.equipmentName} claiming "$_condition"${note.isNotEmpty ? " • Note: $note" : ""}.';

    addNotification(
      targetUserId: 'LAB_TECH',
      targetRole: 'Lab Technician',
      labName: rec.labName,
      title: notifTitle,
      message: notifMessage,
    );
    addAuditLog(
      actorName: user.fullName,
      actorRole: user.role,
      labName: rec.labName,
      actionType: 'RETURN_REQUEST',
      summary: auditSummary,
    );

    final labId = labIdByName[rec.labName] ?? 1;
    try {
      await _db.from('notifications').insert({
        'target_role': 'Lab Technician',
        'lab_id': labId,
        'title': notifTitle,
        'message': notifMessage,
        'is_read': false,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}

    try {
      await _db.from('audit_logs').insert({
        'lab_id': labId,
        'action_type': 'RETURN_REQUEST',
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
            'Return submitted for ${rec.equipmentName} (On Hold for Lab Tech check).'),
      ),
    );
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = currentUserNotifier.value;
    final active = globalBorrowHistory.where((r) {
      if (user == null) return false;
      final isOwner = r.borrowerId.toLowerCase() == user.userId.toLowerCase();
      return isOwner &&
          r.status != 'Returned' &&
          r.status != 'Waiver Declined' &&
          r.status != 'On Hold' &&
          r.status != 'Pending Final Return Check' &&
          r.remainingToReturn > 0;
    }).toList();

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text(
        'Return Equipment',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          maxHeight: MediaQuery.sizeOf(context).height * 0.62,
        ),
        child: active.isEmpty
            ? const Text(
                'You have no active borrowed items eligible for return submission right now.',
                style: TextStyle(fontSize: 13),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<BorrowRecord>(
                      initialValue: _selectedRecord ?? active.first,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Borrowed Item',
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(11)),
                      ),
                      items: active
                          .map((r) => DropdownMenuItem(
                                value: r,
                                child: Text(
                                  '${r.remainingToReturn}x ${r.equipmentName} (Due ${formatShortDate(r.dueDate)})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedRecord = val;
                            _returnQty = val.remainingToReturn.clamp(1, 3);
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: _returnQty.clamp(
                                1,
                                (_selectedRecord?.remainingToReturn ?? 1)
                                    .clamp(1, 8)),
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Return Qty',
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(11)),
                            ),
                            items: List.generate(
                              (_selectedRecord?.remainingToReturn ?? 1)
                                  .clamp(1, 8),
                              (i) => DropdownMenuItem(
                                value: i + 1,
                                child: Text('${i + 1}'),
                              ),
                            ),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _returnQty = val);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _condition,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Condition',
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(11)),
                            ),
                            items: const [
                              DropdownMenuItem(
                                  value: 'Good / Intact',
                                  child: Text('Good / Intact')),
                              DropdownMenuItem(
                                  value: 'Needs Cleaning',
                                  child: Text('Needs Cleaning')),
                              DropdownMenuItem(
                                  value: 'Broken / Damaged',
                                  child: Text('Broken / Damaged')),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _condition = val);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _notesController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Notes (Optional)',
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
        if (active.isNotEmpty)
          ElevatedButton(
            onPressed: _isSubmitting ? null : _submitReturn,
            child: _isSubmitting
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Submit Return'),
          ),
      ],
    );
  }
}