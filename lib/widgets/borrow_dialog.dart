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
    } else if (globalEquipmentList.isNotEmpty) {
      _selectedEquipment = globalEquipmentList.first;
    } else {
      _selectedEquipment = Equipment(
        id: 'fallback_eq',
        name: 'Beaker',
        modelCode: 'SNT-MG01',
        labName: labName,
        category: 'General',
        totalStock: 10,
        availableStock: 10,
        location: 'Lab Stockroom',
        imagePath: 'assets/images/beaker.jpg',
        safetyNote: 'Handle with care.',
        specifications: const {},
        description: 'Standard laboratory equipment.',
      );
    }

    _borrowDate = DateTime.now();
    _dueDate = _defaultDueDateFor(_borrowDate);
  }

  DateTime _defaultDueDateFor(DateTime start) {
    final maxDays = currentUserNotifier.value?.maxBorrowDays ?? 7;
    return start.add(Duration(days: maxDays >= 3 ? 3 : maxDays));
  }

  DateTime _maxAllowedDueDateFor(DateTime start) {
    final maxDays = currentUserNotifier.value?.maxBorrowDays ?? 7;
    return start.add(Duration(days: maxDays));
  }

  Future<void> _pickBorrowDate() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _borrowDate.isBefore(firstDate) ? firstDate : _borrowDate,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 60)),
    );
    if (picked != null && mounted) {
      setState(() {
        _borrowDate = picked;
        final maxDue = _maxAllowedDueDateFor(_borrowDate);
        if (_dueDate.isBefore(_borrowDate)) {
          _dueDate = _defaultDueDateFor(_borrowDate);
        }
        if (_dueDate.isAfter(maxDue)) _dueDate = maxDue;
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
    if (picked != null && mounted) {
      setState(() {
        _dueDate = picked;
        _errorText = null;
      });
    }
  }

  Future<int?> _resolveEquipmentDbId(Equipment eq, int labId) async {
    if (eq.dbId != null) return eq.dbId;
    try {
      if (eq.modelCode.trim().isNotEmpty) {
        final row = await _db
            .from('equipment')
            .select('id')
            .eq('model_code', eq.modelCode.trim())
            .maybeSingle();
        final id = _parseInt(row?['id']);
        if (id != null) return id;
      }
      final byName = await _db
          .from('equipment')
          .select('id')
          .eq('lab_id', labId)
          .eq('name', eq.name)
          .maybeSingle();
      return _parseInt(byName?['id']);
    } catch (e) {
      debugPrint('Error resolving equipment id: $e');
      return null;
    }
  }

  Future<void> _syncBorrowStateFromSupabase() async {
    try {
      await syncLabsAndEquipmentFromSupabase(_db);
      final List<dynamic> rows = await _db
          .from('borrow_records')
          .select('*')
          .order('id', ascending: false);

      final fetched = <BorrowRecord>[];
      for (final r in rows) {
        if (r is! Map<String, dynamic>) continue;
        final labId = _parseInt(r['lab_id']);
        final eqId = _parseInt(r['equipment_id']);
        fetched.add(BorrowRecord(
          id: (r['id'] ?? '').toString(),
          borrowerName: (r['borrower_name'] ?? 'Borrower').toString().trim(),
          borrowerId:
              (r['borrower_code'] ?? r['borrower_id'] ?? '').toString().trim(),
          borrowerRole: (r['borrower_role'] ?? 'Student').toString().trim(),
          labName: labNameById[labId] ?? 'Medical Lab',
          professorName: r['professor_name']?.toString(),
          professorEmail: r['professor_email']?.toString(),
          department: (r['department'] ?? 'General').toString().trim(),
          equipmentId: eqId?.toString() ?? '',
          equipmentName: (r['equipment_name'] ?? 'Equipment').toString().trim(),
          modelCode: (r['model_code'] ?? '').toString().trim(),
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
          paymentWaiverStatus: (r['payment_waiver_status'] ?? 'None').toString(),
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
    } catch (e) {
      debugPrint('Error syncing borrow_records: $e');
    }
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
      setState(() => _errorText = 'Please select your supervising professor.');
      return;
    }

    final remainingItem = getRemainingItemQuota(
        user.userId, _selectedEquipment.id,
        perItemCap: 3, overallCap: 8);
    final remainingOverall =
        getRemainingOverallQuota(user.userId, overallCap: 8);
    final maxAllowedNow = [
      remainingItem,
      remainingOverall,
      _selectedEquipment.availableStock,
    ].reduce((a, b) => a < b ? a : b);

    if (maxAllowedNow <= 0) {
      setState(
          () => _errorText = 'Quota limit reached or no stock available.');
      return;
    }

    final qtyToBorrow = _quantity.clamp(1, maxAllowedNow);
    final startDay =
        DateTime(_borrowDate.year, _borrowDate.month, _borrowDate.day);
    final endDay = DateTime(_dueDate.year, _dueDate.month, _dueDate.day);
    if (endDay.isBefore(startDay)) {
      setState(
          () => _errorText = 'Return deadline cannot be before borrow date.');
      return;
    }
    if (endDay.isAfter(_maxAllowedDueDateFor(startDay))) {
      setState(
          () => _errorText = 'Max borrow duration is ${user.maxBorrowDays} days.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    final needsProfWaiver = user.role == 'Student';
    final waiverStatus =
        needsProfWaiver ? 'Pending Prof Waiver' : 'Not Required';
    final initialStatus =
        needsProfWaiver ? 'Pending Waiver' : 'Pending Lab Permit';
    final labId = labIdByName[_selectedEquipment.labName] ?? 1;
    final eqDbId = await _resolveEquipmentDbId(_selectedEquipment, labId);

    String insertedRecordId = 'BR-${DateTime.now().millisecondsSinceEpoch}';
    final payload = <String, dynamic>{
      'lab_id': labId,
      if (eqDbId != null) 'equipment_id': eqDbId,
      'equipment_name': _selectedEquipment.name,
      'model_code': _selectedEquipment.modelCode,
      'borrower_code': user.userId,
      'borrower_name': user.fullName,
      'borrower_role': user.role,
      'professor_name': _selectedProfessor?.fullName,
      'professor_email': _selectedProfessor?.email,
      'department': user.department ?? 'General',
      'quantity': qtyToBorrow,
      'returned_quantity': 0,
      'pending_return_quantity': 0,
      'payment_waiver_status': 'None',
      'borrow_date': startDay.toIso8601String(),
      'due_date': endDay.toIso8601String(),
      'purpose': purpose,
      'request_mode': _requestMode,
      'waiver_status': waiverStatus,
      'lab_permitted': false,
      'status': initialStatus,
    };

    try {
      final inserted = await _db
          .from('borrow_records')
          .insert(payload)
          .select()
          .maybeSingle();
      if (inserted != null && inserted['id'] != null) {
        insertedRecordId = inserted['id'].toString();
      }
    } catch (e) {
      debugPrint('ERROR inserting borrow_records: $e');
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorText = 'Supabase insert error: $e';
      });
      return;
    }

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

    final nextAvail = (_selectedEquipment.availableStock - qtyToBorrow)
        .clamp(0, _selectedEquipment.totalStock);
    final nextBorrowed = (_selectedEquipment.borrowedStock + qtyToBorrow)
        .clamp(0, _selectedEquipment.totalStock);
    _selectedEquipment.availableStock = nextAvail;
    _selectedEquipment.borrowedStock = nextBorrowed;
    if (nextAvail == 0) _selectedEquipment.status = 'Unavailable';

    if (eqDbId != null) {
      try {
        await _db.from('equipment').update({
          'available_stock': nextAvail,
          'borrowed_stock': nextBorrowed,
          'status': _selectedEquipment.status,
        }).eq('id', eqDbId);
      } catch (e) {
        debugPrint('Warning updating equipment stock: $e');
      }
    }

    await _syncBorrowStateFromSupabase();
    if (!globalBorrowHistory.any((r) => r.id == record.id)) {
      globalBorrowHistory.insert(0, record);
      notifyInventoryChanged();
    }

    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Borrow request submitted!')),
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
    final itemsForDropdown = selectable.isNotEmpty ? selectable : labItems;

    if (itemsForDropdown.isNotEmpty &&
        !itemsForDropdown.contains(_selectedEquipment)) {
      _selectedEquipment = itemsForDropdown.first;
    }

    final remainingItem = user != null
        ? getRemainingItemQuota(user.userId, _selectedEquipment.id,
            perItemCap: 3, overallCap: 8)
        : 3;
    final remainingOverall =
        user != null ? getRemainingOverallQuota(user.userId, overallCap: 8) : 8;
    final maxAllowedNow = [
      remainingItem,
      remainingOverall,
      _selectedEquipment.availableStock,
    ].reduce((a, b) => a < b ? a : b);
    final safeQty = maxAllowedNow <= 0 ? 1 : _quantity.clamp(1, maxAllowedNow);

    final profQuery = _professorSearchController.text.trim().toLowerCase();
    final matchingProfessors = profQuery.isEmpty
        ? const <AppUser>[]
        : registeredUsers.where((u) {
            final role = u.role.toLowerCase();
            final uLab = u.labName.toLowerCase();
            final name = u.fullName.toLowerCase();
            final email = u.email.toLowerCase();
            return role == 'faculty' &&
                uLab == labName.toLowerCase() &&
                (name.contains(profQuery) || email.contains(profQuery));
          }).toList();

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('Borrow / Reserve Equipment',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (itemsForDropdown.isNotEmpty)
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
                        DropdownMenuItem(
                            value: 'Urgent', child: Text('Urgent')),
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
                            value: i + 1, child: Text('${i + 1} unit(s)')),
                      ),
                      onChanged: maxAllowedNow > 0
                          ? (val) {
                              if (val != null) {
                                setState(() => _quantity = val);
                              }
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
                if (profQuery.isNotEmpty)
                  Container(
                    height: 110,
                    margin: const EdgeInsets.only(top: 6),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: matchingProfessors.isEmpty
                        ? Center(
                            child: Text(
                              'No professor matches "$profQuery".',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade600),
                            ),
                          )
                        : ListView.builder(
                            itemCount: matchingProfessors.length,
                            itemBuilder: (_, idx) {
                              final p = matchingProfessors[idx];
                              return InkWell(
                                onTap: () => setState(() {
                                  _selectedProfessor = p;
                                  _professorSearchController.text = p.fullName;
                                  _errorText = null;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 7),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.fullName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.bold),
                                      ),
                                      Text(
                                        p.email,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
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