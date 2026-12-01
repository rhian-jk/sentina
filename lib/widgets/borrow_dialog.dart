import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/equipment.dart';

class BorrowDialog extends StatefulWidget {
  final Equipment? initialEquipment;
  const BorrowDialog({super.key, this.initialEquipment});

  @override
  State<BorrowDialog> createState() => _BorrowDialogState();
}

class _BorrowDialogState extends State<BorrowDialog> {
  final SupabaseClient _db = Supabase.instance.client;

  late Equipment _selectedEquipment;
  int _quantity = 1;
  String _requestMode = 'Urgent';
  late DateTime _borrowDate;
  late DateTime _dueDate;
  final _purposeController = TextEditingController();
  final _professorSearchController = TextEditingController();
  AppUser? _selectedProfessor;
  String? _errorText;
  bool _isSubmitting = false;

  int? _parseInt(dynamic val) {
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val.trim());
    return null;
  }

  DateTime _parseDate(dynamic val) {
    if (val is DateTime) return val;
    if (val is String && val.trim().isNotEmpty) {
      return DateTime.tryParse(val.trim()) ?? DateTime.now();
    }
    return DateTime.now();
  }

  @override
  void initState() {
    super.initState();
    final user = currentUserNotifier.value;
    final labName = user?.labName ?? 'Medical Lab';
    final labItems =
        globalEquipmentList.where((e) => e.labName == labName).toList();
    final selectable = labItems.where((e) => e.availableStock > 0).toList();

    if (widget.initialEquipment != null &&
        widget.initialEquipment!.labName == labName) {
      _selectedEquipment = widget.initialEquipment!;
    } else if (selectable.isNotEmpty) {
      _selectedEquipment = selectable.first;
    } else if (labItems.isNotEmpty) {
      _selectedEquipment = labItems.first;
    } else {
      _selectedEquipment = globalEquipmentList.first;
    }

    _borrowDate = DateTime.now();
    _dueDate = _defaultDueDateFor(_borrowDate);
  }

  DateTime _defaultDueDateFor(DateTime start) {
    final user = currentUserNotifier.value;
    final maxDays = user?.maxBorrowDays ?? 7;
    final defaultOffset = maxDays >= 3 ? 3 : maxDays;
    return start.add(Duration(days: defaultOffset));
  }

  DateTime _maxAllowedDueDateFor(DateTime start) {
    final user = currentUserNotifier.value;
    final maxDays = user?.maxBorrowDays ?? 7;
    return start.add(Duration(days: maxDays));
  }

  Future<void> _pickBorrowDate() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year, now.month, now.day);
    final lastDate = firstDate.add(const Duration(days: 60));

    final picked = await showDatePicker(
      context: context,
      initialDate: _borrowDate.isBefore(firstDate) ? firstDate : _borrowDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked != null) {
      setState(() {
        _borrowDate = picked;
        final maxDue = _maxAllowedDueDateFor(_borrowDate);
        if (_dueDate.isBefore(_borrowDate)) {
          _dueDate = _defaultDueDateFor(_borrowDate);
        }
        if (_dueDate.isAfter(maxDue)) {
          _dueDate = maxDue;
        }
        _errorText = null;
      });
    }
  }

  Future<void> _pickDueDate() async {
    final start = DateTime(_borrowDate.year, _borrowDate.month, _borrowDate.day);
    final maxDue = _maxAllowedDueDateFor(start);
    final initial = _dueDate.isBefore(start)
        ? start
        : (_dueDate.isAfter(maxDue) ? maxDue : _dueDate);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: start,
      lastDate: maxDue,
    );
    if (picked != null) {
      setState(() {
        _dueDate = picked;
        _errorText = null;
      });
    }
  }

  Future<void> _syncBorrowStateFromSupabase() async {
    try {
      await syncLabsAndEquipmentFromSupabase(_db);
      final Map<int, Map<String, dynamic>> usersByDbId = {};
      final List<dynamic> userRows = await _db.from('users').select('*');
      for (final r in userRows) {
        if (r is Map<String, dynamic>) {
          final id = _parseInt(r['id']);
          if (id != null) usersByDbId[id] = r;
        }
      }

      final Map<int, Equipment> eqByDbId = {};
      for (final eq in globalEquipmentList) {
        if (eq.dbId != null) eqByDbId[eq.dbId!] = eq;
      }

      final List<dynamic> rows = await _db.from('borrow_records').select('*');
      final fetched = <BorrowRecord>[];
      for (final r in rows) {
        if (r is! Map<String, dynamic>) continue;
        final borrowerDbId = _parseInt(r['borrower_id']);
        final borrowerRow =
            borrowerDbId != null ? usersByDbId[borrowerDbId] : null;
        final eqDbIdInt = _parseInt(r['equipment_id']);
        final eqObj = eqDbIdInt != null ? eqByDbId[eqDbIdInt] : null;
        final labId = _parseInt(r['lab_id']);

        fetched.add(BorrowRecord(
          id: (r['id'] ?? '').toString(),
          borrowerName: ((r['borrower_name'] ??
                      borrowerRow?['full_name'] ??
                      'Borrower')
                  .toString())
              .trim(),
          borrowerId: ((r['borrower_code'] ??
                      borrowerRow?['user_code'] ??
                      r['borrower_id'] ??
                      '')
                  .toString())
              .trim(),
          borrowerRole: ((r['borrower_role'] ??
                      borrowerRow?['role'] ??
                      'Student')
                  .toString())
              .trim(),
          labName: labNameById[labId] ?? eqObj?.labName ?? 'Medical Lab',
          professorName: r['professor_name']?.toString(),
          professorEmail: r['professor_email']?.toString(),
          department: ((r['department'] ??
                      borrowerRow?['department'] ??
                      'General')
                  .toString())
              .trim(),
          equipmentId: eqObj?.id ?? (eqDbIdInt?.toString() ?? ''),
          equipmentName:
              ((r['equipment_name'] ?? eqObj?.name ?? 'Equipment').toString())
                  .trim(),
          modelCode:
              ((r['model_code'] ?? eqObj?.modelCode ?? '').toString()).trim(),
          quantity: _parseInt(r['quantity']) ?? 1,
          returnedQuantity: _parseInt(r['returned_quantity']) ?? 0,
          pendingReturnQuantity: _parseInt(r['pending_return_quantity']) ?? 0,
          borrowDate: _parseDate(r['borrow_date'] ?? r['created_at']),
          dueDate:
              _parseDate(r['due_date'] ?? r['borrow_date'] ?? r['created_at']),
          returnDate:
              r['return_date'] != null ? _parseDate(r['return_date']) : null,
          returnCondition: r['return_condition']?.toString(),
          techNote: r['tech_note']?.toString(),
          paymentWaiverStatus:
              (r['payment_waiver_status'] ?? 'None').toString(),
          paymentNote: r['payment_note']?.toString(),
          paymentWaiverUpdatedAt: r['payment_waiver_updated_at'] != null
              ? _parseDate(r['payment_waiver_updated_at'])
              : null,
          professorConfirmedBy: r['professor_confirmed_by']?.toString(),
          purpose: (r['purpose'] ?? '').toString(),
          requestMode: (r['request_mode'] ?? 'Urgent').toString(),
          waiverStatus: (r['waiver_status'] ?? 'Not Required').toString(),
          labPermitted: (r['lab_permitted'] as bool?) ?? false,
          status: (r['status'] ?? 'Pending').toString(),
        ));
      }
      if (fetched.isNotEmpty) {
        globalBorrowHistory
          ..clear()
          ..addAll(fetched);
      }
      notifyInventoryChanged();
    } catch (_) {}
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final user = currentUserNotifier.value;
    if (user == null) return;

    final purpose = _purposeController.text.trim();
    if (purpose.isEmpty) {
      setState(() => _errorText = 'Please state your lab purpose.');
      return;
    }

    if (user.role == 'Student' && _selectedProfessor == null) {
      setState(() => _errorText =
          'Please select your supervising professor from the matching list.');
      return;
    }

    final remainingItem = getRemainingItemQuota(
      user.userId,
      _selectedEquipment.id,
      perItemCap: 3,
      overallCap: 8,
    );
    final remainingOverall =
        getRemainingOverallQuota(user.userId, overallCap: 8);
    final maxAllowedNow = remainingItem < remainingOverall
        ? (remainingItem < _selectedEquipment.availableStock
            ? remainingItem
            : _selectedEquipment.availableStock)
        : (remainingOverall < _selectedEquipment.availableStock
            ? remainingOverall
            : _selectedEquipment.availableStock);

    if (maxAllowedNow <= 0) {
      setState(() => _errorText =
          'Quota limit reached (Max 3 per item • Max 8 total across all items).');
      return;
    }

    final qtyToBorrow = _quantity.clamp(1, maxAllowedNow);
    final startDay =
        DateTime(_borrowDate.year, _borrowDate.month, _borrowDate.day);
    final endDay = DateTime(_dueDate.year, _dueDate.month, _dueDate.day);
    final maxEndDay = _maxAllowedDueDateFor(startDay);

    if (endDay.isBefore(startDay)) {
      setState(() => _errorText = 'Return deadline cannot be before borrow date.');
      return;
    }
    if (endDay.isAfter(maxEndDay)) {
      setState(() => _errorText =
          'Maximum borrow duration for ${user.role} is ${user.maxBorrowDays} days.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    final needsProfWaiver = user.role == 'Student';
    final waiverStatus = needsProfWaiver ? 'Pending Prof Waiver' : 'Not Required';
    final initialStatus =
        needsProfWaiver ? 'Pending Waiver' : 'Pending Lab Permit';

    final labId = labIdByName[_selectedEquipment.labName] ?? 1;

    int? borrowerDbId;
    int? professorDbId;
    try {
      final bRow = await _db
          .from('users')
          .select('id')
          .ilike('user_code', user.userId)
          .maybeSingle();
      borrowerDbId = _parseInt(bRow?['id']);

      if (_selectedProfessor != null) {
        final pRow = await _db
            .from('users')
            .select('id')
            .ilike('email', _selectedProfessor!.email)
            .maybeSingle();
        professorDbId = _parseInt(pRow?['id']);
      }
    } catch (_) {}

    String insertedRecordId =
        'BR-${DateTime.now().millisecondsSinceEpoch}';
    try {
      final insertPayload = <String, dynamic>{
        'lab_id': labId,
        'equipment_id': _selectedEquipment.dbId,
        'equipment_name': _selectedEquipment.name,
        'model_code': _selectedEquipment.modelCode,
        'borrower_id': borrowerDbId,
        'borrower_code': user.userId,
        'borrower_name': user.fullName,
        'borrower_role': user.role,
        'professor_id': professorDbId,
        'professor_name': _selectedProfessor?.fullName,
        'professor_email': _selectedProfessor?.email,
        'department': user.department ?? 'General',
        'quantity': qtyToBorrow,
        'returned_quantity': 0,
        'pending_return_quantity': 0,
        'borrow_date': startDay.toIso8601String(),
        'due_date': endDay.toIso8601String(),
        'purpose': purpose,
        'request_mode': _requestMode,
        'waiver_status': waiverStatus,
        'lab_permitted': false,
        'status': initialStatus,
      };

      final inserted = await _db
          .from('borrow_records')
          .insert(insertPayload)
          .select()
          .maybeSingle();
      if (inserted != null && inserted['id'] != null) {
        insertedRecordId = inserted['id'].toString();
      }
    } catch (_) {}

    final record = BorrowRecord(
      id: insertedRecordId,
      borrowerName: user.fullName,
      borrowerId: user.userId,
      borrowerRole: user.role,
      labName: _selectedEquipment.labName,
      professorName: _selectedProfessor?.fullName,
      professorEmail: _selectedProfessor?.email,
      department: user.department ?? 'General',
      equipmentId: _selectedEquipment.id,
      equipmentName: _selectedEquipment.name,
      modelCode: _selectedEquipment.modelCode,
      quantity: qtyToBorrow,
      borrowDate: startDay,
      dueDate: endDay,
      purpose: purpose,
      requestMode: _requestMode,
      waiverStatus: waiverStatus,
      labPermitted: false,
      status: initialStatus,
    );

    globalBorrowHistory.insert(0, record);

    _selectedEquipment.availableStock =
        (_selectedEquipment.availableStock - qtyToBorrow)
            .clamp(0, _selectedEquipment.totalStock);
    _selectedEquipment.borrowedStock =
        (_selectedEquipment.borrowedStock + qtyToBorrow)
            .clamp(0, _selectedEquipment.totalStock);
    if (_selectedEquipment.availableStock == 0) {
      _selectedEquipment.status = 'Unavailable';
    }

    if (_selectedEquipment.dbId != null) {
      try {
        await _db.from('equipment').update({
          'available_stock': _selectedEquipment.availableStock,
          'borrowed_stock': _selectedEquipment.borrowedStock,
          'status': _selectedEquipment.status,
        }).eq('id', _selectedEquipment.dbId!);
      } catch (_) {}
    }

    final notifTitle = needsProfWaiver
        ? 'New Student Waiver Request'
        : 'New Equipment Request Pending Permit';
    final notifMessage = needsProfWaiver
        ? '${user.fullName} requested $qtyToBorrow x ${_selectedEquipment.name} ($_requestMode, Due ${formatShortDate(endDay)}) under your supervision.'
        : '${user.fullName} (${user.role}) requested $qtyToBorrow x ${_selectedEquipment.name} ($_requestMode, Due ${formatShortDate(endDay)}).';
    final auditSummary =
        '${user.fullName} (${user.role}) requested $qtyToBorrow x ${_selectedEquipment.name} ($_requestMode, Borrow: ${formatShortDate(startDay)}, Due: ${formatShortDate(endDay)}).';

    addNotification(
      targetUserId: needsProfWaiver ? 'FACULTY_MATCH' : 'LAB_TECH',
      targetRole: needsProfWaiver ? 'Faculty' : 'Lab Technician',
      targetProfessorEmail: _selectedProfessor?.email,
      labName: _selectedEquipment.labName,
      title: notifTitle,
      message: notifMessage,
    );
    addAuditLog(
      actorName: user.fullName,
      actorRole: user.role,
      labName: _selectedEquipment.labName,
      actionType: 'BORROW_REQUEST',
      summary: auditSummary,
    );

    try {
      await _db.from('notifications').insert({
        'target_role': needsProfWaiver ? 'Faculty' : 'Lab Technician',
        'target_professor_email': _selectedProfessor?.email,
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
        'action_type': 'BORROW_REQUEST',
        'summary': auditSummary,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}

    await _syncBorrowStateFromSupabase();

    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          needsProfWaiver
              ? 'Request submitted! Sent to ${_selectedProfessor!.fullName} for waiver approval.'
              : 'Request submitted! Awaiting Lab Technician permit approval.',
        ),
      ),
    );
  }

  @override
  void dispose() {
    _purposeController.dispose();
    _professorSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = currentUserNotifier.value;
    final labName = user?.labName ?? 'Medical Lab';
    final labItems =
        globalEquipmentList.where((e) => e.labName == labName).toList();
    final selectable = labItems.where((e) => e.availableStock > 0).toList();
    final itemsForDropdown =
        selectable.isNotEmpty ? selectable : labItems;

    if (!itemsForDropdown.contains(_selectedEquipment) &&
        itemsForDropdown.isNotEmpty) {
      _selectedEquipment = itemsForDropdown.first;
    }

    final remainingItem = user != null
        ? getRemainingItemQuota(user.userId, _selectedEquipment.id,
            perItemCap: 3, overallCap: 8)
        : 3;
    final remainingOverall =
        user != null ? getRemainingOverallQuota(user.userId, overallCap: 8) : 8;
    final maxAllowedNow = remainingItem < remainingOverall
        ? (remainingItem < _selectedEquipment.availableStock
            ? remainingItem
            : _selectedEquipment.availableStock)
        : (remainingOverall < _selectedEquipment.availableStock
            ? remainingOverall
            : _selectedEquipment.availableStock);

    final safeQty = maxAllowedNow <= 0 ? 1 : _quantity.clamp(1, maxAllowedNow);
    final durationDays =
        (_dueDate.difference(_borrowDate).inDays).clamp(1, user?.maxBorrowDays ?? 14);

    final profQuery = _professorSearchController.text.trim().toLowerCase();
    final labFaculty = registeredUsers
        .where((u) => u.role == 'Faculty' && u.labName == labName)
        .toList();
    final matchingProfessors = profQuery.isEmpty
        ? const <AppUser>[]
        : labFaculty.where((p) {
            final full = p.fullName.toLowerCase();
            final parts = full.split(RegExp(r'\s+'));
            final email = p.email.toLowerCase();
            return parts.any((part) => part.startsWith(profQuery)) ||
                full.contains(profQuery) ||
                email.startsWith(profQuery);
          }).toList();

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text(
        'Borrow / Reserve Equipment',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 460,
          maxHeight: MediaQuery.sizeOf(context).height * 0.68,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<Equipment>(
                value: _selectedEquipment,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Equipment ($labName)',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11)),
                ),
                items: itemsForDropdown
                    .map((e) => DropdownMenuItem(
                          value: e,
                          child: Text(
                            '${e.name} (${e.availableStock}/${e.totalStock} avail)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _selectedEquipment = val;
                      _quantity = 1;
                      _errorText = null;
                    });
                  }
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _requestMode,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Request Mode',
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(11)),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Urgent', child: Text('Urgent')),
                        DropdownMenuItem(
                            value: 'Reserved', child: Text('Reserved')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _requestMode = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: safeQty,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Quantity (Max $maxAllowedNow)',
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(11)),
                      ),
                      items: List.generate(
                        maxAllowedNow > 0 ? maxAllowedNow : 1,
                        (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text('${i + 1} unit${i == 0 ? '' : 's'}'),
                        ),
                      ),
                      onChanged: maxAllowedNow > 0
                          ? (val) {
                              if (val != null) setState(() => _quantity = val);
                            }
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickBorrowDate,
                      icon: const Icon(Icons.calendar_today, size: 15),
                      label: Text('Borrow: ${formatShortDate(_borrowDate)}',
                          style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDueDate,
                      icon: const Icon(Icons.event_available, size: 15),
                      label: Text('Due: ${formatShortDate(_dueDate)}',
                          style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Duration: $durationDays day(s) • Item quota left: $remainingItem/3 • Overall quota left: $remainingOverall/8',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
              ),
              if (user?.role == 'Student') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _professorSearchController,
                  onChanged: (_) => setState(() {
                    _selectedProfessor = null;
                    _errorText = null;
                  }),
                  decoration: InputDecoration(
                    labelText: 'Supervising Professor (Required)',
                    hintText: 'Type professor name...',
                    prefixIcon: const Icon(Icons.person_search, size: 19),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11)),
                  ),
                ),
                if (profQuery.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 120),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: matchingProfessors.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              'No registered professor matches "$profQuery".',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade600),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: matchingProfessors.length,
                            itemBuilder: (_, idx) {
                              final p = matchingProfessors[idx];
                              final picked = _selectedProfessor?.email == p.email;
                              return ListTile(
                                dense: true,
                                selected: picked,
                                title: Text(p.fullName,
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(p.email,
                                    style: const TextStyle(fontSize: 11.5)),
                                onTap: () => setState(() {
                                  _selectedProfessor = p;
                                  _professorSearchController.text = p.fullName;
                                  _errorText = null;
                                }),
                              );
                            },
                          ),
                  ),
                ],
                if (_selectedProfessor != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      'Selected: ${_selectedProfessor!.fullName} (${_selectedProfessor!.email})',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.purple.shade700),
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _purposeController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Purpose / Lab Activity',
                  hintText: 'Describe how you will use this equipment...',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11)),
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorText!,
                  style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Submit Request'),
        ),
      ],
    );
  }
}