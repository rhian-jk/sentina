import 'package:flutter/material.dart';
import '../models/equipment.dart';

class ReturnDialog extends StatefulWidget {
  final BorrowRecord? initialRecord;

  const ReturnDialog({super.key, this.initialRecord});

  @override
  State<ReturnDialog> createState() => _ReturnDialogState();
}

class _ReturnDialogState extends State<ReturnDialog> {
  final _remarksController = TextEditingController();
  late List<BorrowRecord> activeLoans;
  BorrowRecord? selectedRecord;
  int returnQuantity = 1;
  DateTime returnDate = DateTime.now();
  String selectedCondition = 'Good / Intact';

  final List<String> conditions = [
    'Good / Intact',
    'Cleaned & Sterilized',
    'Needs Cleaning',
    'Chipped / Cracked',
    'Damaged / Broken',
  ];

  @override
  void initState() {
    super.initState();
    final user = currentUserNotifier.value;
    activeLoans = globalBorrowHistory
        .where((rec) =>
            user != null &&
            rec.borrowerId.toLowerCase() == user.userId.toLowerCase() &&
            rec.status != 'Waiver Declined' &&
            rec.status != 'Pending Waiver' &&
            rec.status != 'On Hold' &&
            rec.status != 'Returned' &&
            rec.labPermitted &&
            rec.remainingToReturn > 0)
        .toList();

    if (widget.initialRecord != null &&
        activeLoans.contains(widget.initialRecord)) {
      selectedRecord = widget.initialRecord;
    } else if (activeLoans.isNotEmpty) {
      selectedRecord = activeLoans.first;
    }

    if (selectedRecord != null) {
      returnQuantity = selectedRecord!.remainingToReturn;
    }
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _pickReturnDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: returnDate,
      firstDate: selectedRecord?.borrowDate ??
          DateTime.now().subtract(const Duration(days: 60)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (picked != null && picked != returnDate) {
      setState(() => returnDate = picked);
    }
  }

  void _confirmReturn() {
    if (selectedRecord == null || returnQuantity <= 0) return;

    final record = selectedRecord!;
    final user = currentUserNotifier.value;
    final wasLate = returnDate.isAfter(record.dueDate);

    record.pendingReturnQuantity = returnQuantity;
    record.returnDate = returnDate;
    final extraNote = _remarksController.text.trim();
    record.returnCondition = extraNote.isEmpty
        ? selectedCondition
        : '$selectedCondition ($extraNote)';
    record.status = 'On Hold';

    addNotification(
      targetUserId: 'LAB_TECH',
      targetRole: 'Lab Technician',
      labName: record.labName,
      title: 'Return On Hold for Inspection',
      message:
          '${record.borrowerName} submitted return for $returnQuantity x ${record.equipmentName} (${record.modelCode}) — Claimed: ${record.returnCondition}. Please inspect.',
    );

    addAuditLog(
      actorName: user?.fullName ?? record.borrowerName,
      actorRole: user?.role ?? record.borrowerRole,
      labName: record.labName,
      actionType: wasLate ? 'DELINQUENCY' : 'RETURN_HOLD',
      summary:
          '${record.borrowerName} submitted return of $returnQuantity x ${record.equipmentName} (${record.modelCode}) on ${formatShortDate(returnDate)} [On Hold — Claimed: ${record.returnCondition}]${wasLate ? " [LATE RETURN]" : ""}.',
    );

    final messenger = ScaffoldMessenger.of(context);
    notifyInventoryChanged();
    Navigator.pop(context);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Return submitted for $returnQuantity x ${record.equipmentName} — Status: On Hold (Awaiting Lab Tech Inspection).',
        ),
        backgroundColor: Colors.deepOrange.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final isNarrow = screenW < 520;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.teal.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.assignment_return, color: Colors.teal),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Return Borrowed Equipment',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height * 0.68,
        ),
        child: activeLoans.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline,
                        size: 56, color: Colors.green.shade400),
                    const SizedBox(height: 12),
                    const Text(
                      'All Clear!',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'You currently have no active items to return.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ],
                ),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Select Borrowed Item to Return',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<BorrowRecord>(
                      value: selectedRecord,
                      isExpanded: true,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      items: activeLoans.map((rec) {
                        return DropdownMenuItem(
                          value: rec,
                          child: Text(
                            '${rec.equipmentName} (${rec.modelCode}) — ${rec.remainingToReturn} unreturned',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() {
                          selectedRecord = val;
                          returnQuantity = val?.remainingToReturn ?? 1;
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    if (selectedRecord != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.blue.shade100),
                        ),
                        child: Column(
                          children: [
                            _infoRow('Date Borrowed:',
                                formatShortDate(selectedRecord!.borrowDate)),
                            const SizedBox(height: 4),
                            _infoRow('Return Deadline:',
                                formatShortDate(selectedRecord!.dueDate)),
                            const SizedBox(height: 4),
                            if (selectedRecord!.professorName != null &&
                                selectedRecord!.professorName!.isNotEmpty)
                              _infoRow('Professor:',
                                  selectedRecord!.professorName!)
                            else
                              _infoRow(
                                  'Department:', selectedRecord!.department),
                            const SizedBox(height: 4),
                            _infoRow('Purpose:', selectedRecord!.purpose),
                          ],
                        ),
                      ),
                    const SizedBox(height: 14),
                    if (isNarrow) ...[
                      const Text('Date Returned',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: _pickReturnDate,
                        child: InputDecorator(
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                            suffixIcon:
                                const Icon(Icons.calendar_today, size: 18),
                          ),
                          child: Text(formatShortDate(returnDate)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Qty (Max ${selectedRecord?.remainingToReturn ?? 0})',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      _qtyStepperBox(),
                    ] else
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Date Returned',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w600)),
                                const SizedBox(height: 6),
                                InkWell(
                                  onTap: _pickReturnDate,
                                  child: InputDecorator(
                                    decoration: InputDecoration(
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                      suffixIcon: const Icon(
                                          Icons.calendar_today,
                                          size: 18),
                                    ),
                                    child: Text(formatShortDate(returnDate)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Qty (Max ${selectedRecord?.remainingToReturn ?? 0})',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13),
                                ),
                                const SizedBox(height: 6),
                                _qtyStepperBox(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 14),
                    const Text('Condition Checklist',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: selectedCondition,
                      isExpanded: true,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      items: conditions
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (val) =>
                          setState(() => selectedCondition = val!),
                    ),
                    const SizedBox(height: 14),
                    const Text('Additional Remarks (Optional)',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _remarksController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Notes on condition or inspection...',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
      ),
      actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      actions: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: Text(activeLoans.isEmpty ? 'Close' : 'Cancel'),
            ),
            if (activeLoans.isNotEmpty)
              ElevatedButton.icon(
                onPressed: _confirmReturn,
                icon: const Icon(Icons.check, color: Colors.white, size: 18),
                label: const Text('Submit Return (On Hold)',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal.shade700,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _qtyStepperBox() {
    return Container(
      height: 54,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade400),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          IconButton(
            icon: const Icon(Icons.remove, size: 18),
            onPressed: returnQuantity > 1
                ? () => setState(() => returnQuantity--)
                : null,
          ),
          Text(
            '$returnQuantity',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 18),
            onPressed: (selectedRecord != null &&
                    returnQuantity < selectedRecord!.remainingToReturn)
                ? () => setState(() => returnQuantity++)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: TextStyle(
              color: Colors.grey.shade700,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}