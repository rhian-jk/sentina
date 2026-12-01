import 'package:flutter/material.dart';
import '../models/equipment.dart';

class BorrowDialog extends StatefulWidget {
  final Equipment? initialEquipment;
  const BorrowDialog({super.key, this.initialEquipment});

  @override
  State<BorrowDialog> createState() => _BorrowDialogState();
}

class _BorrowDialogState extends State<BorrowDialog> {
  Equipment? _selectedEquipment;
  int _quantity = 1;
  int _durationDays = 1;
  String _requestMode = 'Urgent'; // 'Urgent' or 'Reserved'
  DateTime _selectedStartDate = DateTime.now();
  final _professorSearchController = TextEditingController();
  final _purposeController = TextEditingController();
  AppUser? _selectedProfessor;
  String? _errorText;

  List<Equipment> _availableLabEquipments(String labName) {
    return globalEquipmentList
        .where((e) =>
            e.labName == labName &&
            e.availableStock > 0 &&
            e.status != 'Unavailable')
        .toList();
  }

  @override
  void initState() {
    super.initState();
    final user = currentUserNotifier.value;
    if (user != null) {
      final list = _availableLabEquipments(user.labName);
      if (widget.initialEquipment != null &&
          list.any((e) => e.id == widget.initialEquipment!.id)) {
        _selectedEquipment = list.firstWhere(
          (e) => e.id == widget.initialEquipment!.id,
        );
      } else if (list.isNotEmpty) {
        _selectedEquipment = list.first;
      }
      _syncQuantityToLimits(user);
    }
  }

  void _syncQuantityToLimits(AppUser user) {
    final eq = _selectedEquipment;
    if (eq == null) {
      _quantity = 1;
      return;
    }
    final itemLeft = getRemainingItemQuota(
      user.userId,
      eq.id,
      perItemCap: 3,
      overallCap: 8,
    );
    final maxAllowed =
        itemLeft < eq.availableStock ? itemLeft : eq.availableStock;
    if (maxAllowed <= 0) {
      _quantity = 0;
    } else if (_quantity > maxAllowed) {
      _quantity = maxAllowed;
    } else if (_quantity < 1) {
      _quantity = 1;
    }
  }

  Future<void> _pickScheduleDate(BuildContext context) async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year, now.month, now.day);
    final lastDate = firstDate.add(const Duration(days: 60));

    final initialDate = _requestMode == 'Reserved' &&
            _selectedStartDate.isAtSameMomentAs(firstDate)
        ? firstDate.add(const Duration(days: 1))
        : _selectedStartDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isAfter(lastDate) ? firstDate : initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (picked != null) {
      setState(() {
        _selectedStartDate = picked;
        _errorText = null;
      });
    }
  }

  void _submitRequest(AppUser user) {
    final eq = _selectedEquipment;
    if (eq == null) {
      setState(
          () => _errorText = 'No equipment available in ${user.labName}.');
      return;
    }

    final itemLeft = getRemainingItemQuota(
      user.userId,
      eq.id,
      perItemCap: 3,
      overallCap: 8,
    );
    final overallLeft = getRemainingOverallQuota(user.userId, overallCap: 8);

    if (overallLeft <= 0) {
      setState(() => _errorText =
          'Overall borrow cap of 8 units reached. Return an item first.');
      return;
    }
    if (itemLeft <= 0) {
      setState(() =>
          _errorText = 'Per-item cap of 3 units reached for ${eq.name}.');
      return;
    }
    if (_quantity < 1 || _quantity > 3 || _quantity > itemLeft) {
      setState(() => _errorText =
          'Quantity must be between 1 and $itemLeft (Max 3 per item • Max 8 total).');
      return;
    }
    if (_quantity > eq.availableStock) {
      setState(() => _errorText =
          'Only ${eq.availableStock} unit(s) available for ${eq.name}.');
      return;
    }

    String? matchedProfName;
    String? matchedProfEmail;
    if (user.role == 'Student') {
      final profInput = _professorSearchController.text.trim();
      if (_selectedProfessor == null) {
        if (profInput.isEmpty) {
          setState(() => _errorText =
              'Type your professor\'s name in the search bar and select from matching options.');
          return;
        }
        final matches = searchFacultyInLab(profInput, user.labName);
        if (matches.isEmpty) {
          setState(() => _errorText =
              'No registered professor matching "$profInput" found in ${user.labName}.');
          return;
        }
        if (matches.length > 1) {
          setState(() => _errorText =
              'Multiple professors match "$profInput". Select the exact professor & email below.');
          return;
        }
        _selectedProfessor = matches.first;
      }
      matchedProfName = _selectedProfessor!.fullName;
      matchedProfEmail = _selectedProfessor!.email;
    }

    final purpose = _purposeController.text.trim();
    if (purpose.isEmpty) {
      setState(() => _errorText = 'Please enter your purpose or lab activity.');
      return;
    }

    final dueDate = _selectedStartDate.add(Duration(days: _durationDays));
    final requiresWaiver = user.role == 'Student';
    final initialStatus = _requestMode == 'Reserved' ? 'Reserved' : 'Pending';

    final record = BorrowRecord(
      id: 'BRW-${DateTime.now().microsecondsSinceEpoch}',
      borrowerName: user.fullName,
      borrowerId: user.userId,
      borrowerRole: user.role,
      labName: user.labName,
      professorName: matchedProfName,
      professorEmail: matchedProfEmail,
      department: user.department ?? 'General',
      equipmentId: eq.id,
      equipmentName: eq.name,
      modelCode: eq.modelCode,
      quantity: _quantity,
      borrowDate: _selectedStartDate,
      dueDate: dueDate,
      purpose: purpose,
      requestMode: _requestMode,
      waiverStatus: requiresWaiver ? 'Pending Prof Waiver' : 'Not Required',
      labPermitted: false,
      status: initialStatus,
    );

    eq.availableStock = (eq.availableStock - _quantity).clamp(0, eq.totalStock);
    eq.borrowedStock = (eq.borrowedStock + _quantity).clamp(0, eq.totalStock);
    if (eq.availableStock == 0) {
      eq.status = 'On Loan';
    }

    globalBorrowHistory.insert(0, record);

    if (requiresWaiver && matchedProfEmail != null) {
      addNotification(
        targetUserId: 'FACULTY_MATCH',
        targetRole: 'Faculty',
        targetProfessorEmail: matchedProfEmail,
        labName: user.labName,
        title: 'Waiver Request',
        message:
            '${user.fullName} requested $_quantity x ${eq.name} ($_requestMode, $_durationDays d) for $purpose.',
      );
    } else {
      addNotification(
        targetUserId: 'LAB_TECH',
        targetRole: 'Lab Technician',
        labName: user.labName,
        title: 'Borrow / Reservation Request',
        message:
            '${user.fullName} submitted $_quantity x ${eq.name} ($_requestMode, date ${formatShortDate(_selectedStartDate)}).',
      );
    }

    addAuditLog(
      actorName: user.fullName,
      actorRole: user.role,
      labName: user.labName,
      actionType: _requestMode == 'Reserved' ? 'RESERVE' : 'BORROW',
      summary:
          '${user.fullName} (${user.role}) requested $_quantity x ${eq.name} [$_requestMode, ${formatShortDate(_selectedStartDate)} to ${formatShortDate(dueDate)}] for $purpose.',
    );

    final messenger = ScaffoldMessenger.of(context);
    notifyInventoryChanged();
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Submitted $_requestMode request for $_quantity x ${eq.name} (${formatShortDate(_selectedStartDate)}).',
        ),
        backgroundColor: _requestMode == 'Reserved'
            ? Colors.pink.shade600
            : Colors.blue.shade700,
      ),
    );
  }

  @override
  void dispose() {
    _professorSearchController.dispose();
    _purposeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = currentUserNotifier.value;
    if (user == null) return const SizedBox.shrink();

    final items = _availableLabEquipments(user.labName);
    final selected =
        _selectedEquipment ?? (items.isNotEmpty ? items.first : null);
    final itemLeft = selected != null
        ? getRemainingItemQuota(user.userId, selected.id,
            perItemCap: 3, overallCap: 8)
        : 0;
    final overallLeft = getRemainingOverallQuota(user.userId, overallCap: 8);
    final maxQtyForPicker = selected != null
        ? (itemLeft < selected.availableStock ? itemLeft : selected.availableStock)
            .clamp(0, 3)
        : 0;

    final profQuery = _professorSearchController.text.trim();
    final hasTypedProf = profQuery.isNotEmpty && _selectedProfessor == null;
    final matchingProfs = (user.role == 'Student' && hasTypedProf)
        ? searchFacultyInLab(profQuery, user.labName)
        : const <AppUser>[];

    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        'Borrow / Reserve • ${user.labName}',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${user.fullName} (${user.role}) • Max 3/item • $overallLeft/8 overall left',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 10),
              const Text('Request Type',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(
                        child: Text('Urgent (Now)',
                            style: TextStyle(fontSize: 11.5)),
                      ),
                      selected: _requestMode == 'Urgent',
                      selectedColor: Colors.blue.shade100,
                      onSelected: (_) {
                        setState(() {
                          _requestMode = 'Urgent';
                          _selectedStartDate = DateTime.now();
                          _errorText = null;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(
                        child: Text('Reserved (Early / Later)',
                            style: TextStyle(fontSize: 11.5)),
                      ),
                      selected: _requestMode == 'Reserved',
                      selectedColor: Colors.pink.shade100,
                      onSelected: (_) {
                        setState(() {
                          _requestMode = 'Reserved';
                          final now = DateTime.now();
                          _selectedStartDate =
                              DateTime(now.year, now.month, now.day)
                                  .add(const Duration(days: 1));
                          _errorText = null;
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text('Equipment',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
              const SizedBox(height: 4),
              DropdownButtonFormField<Equipment>(
                value: selected,
                isExpanded: true,
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                items: items
                    .map((e) => DropdownMenuItem<Equipment>(
                          value: e,
                          child: Text(
                            '${e.name} (${e.modelCode}) — Avail: ${e.availableStock}/${e.totalStock}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ))
                    .toList(),
                onChanged: (val) {
                  setState(() {
                    _selectedEquipment = val;
                    _syncQuantityToLimits(user);
                    _errorText = null;
                  });
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Qty (Max 3 • Left: $itemLeft)',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 11.5)),
                        const SizedBox(height: 4),
                        Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey.shade400),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: _quantity > 1
                                    ? () => setState(() {
                                          _quantity--;
                                          _errorText = null;
                                        })
                                    : null,
                                icon: const Icon(Icons.remove, size: 16),
                              ),
                              Text('$_quantity',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13)),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: _quantity < maxQtyForPicker
                                    ? () => setState(() {
                                          _quantity++;
                                          _errorText = null;
                                        })
                                    : null,
                                icon: const Icon(Icons.add, size: 16),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Duration (Max ${user.maxBorrowDays}d)',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 11.5)),
                        const SizedBox(height: 4),
                        DropdownButtonFormField<int>(
                          value: _durationDays,
                          isExpanded: true,
                          decoration: InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: List.generate(
                            user.maxBorrowDays,
                            (i) => DropdownMenuItem<int>(
                              value: i + 1,
                              child: Text(
                                  '${i + 1} ${i == 0 ? 'day' : 'days'}',
                                  style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                          onChanged: (d) {
                            if (d != null) setState(() => _durationDays = d);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text('Date (Calendar)',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
              const SizedBox(height: 4),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _pickScheduleDate(context),
                child: InputDecorator(
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.calendar_month, size: 18),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text(
                    '${formatShortDate(_selectedStartDate)}  →  Due ${formatShortDate(_selectedStartDate.add(Duration(days: _durationDays)))}',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (user.role == 'Student') ...[
                const SizedBox(height: 10),
                const Text("Professor's Name (Type to search)",
                    style:
                        TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                const SizedBox(height: 4),
                TextField(
                  controller: _professorSearchController,
                  onChanged: (val) {
                    setState(() {
                      if (_selectedProfessor != null &&
                          _selectedProfessor!.fullName.toLowerCase() !=
                              val.trim().toLowerCase()) {
                        _selectedProfessor = null;
                      }
                      _errorText = null;
                    });
                  },
                  decoration: InputDecoration(
                    hintText: 'Type name (e.g., E, El, Eliza)...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    suffixIcon: _professorSearchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 16),
                            onPressed: () {
                              setState(() {
                                _professorSearchController.clear();
                                _selectedProfessor = null;
                                _errorText = null;
                              });
                            },
                          )
                        : null,
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                if (_selectedProfessor != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: Colors.teal.shade300),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.verified_user,
                            size: 16, color: Colors.teal.shade700),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_selectedProfessor!.fullName} (${_selectedProfessor!.email})',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.teal.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (hasTypedProf) ...[
                  const SizedBox(height: 6),
                  if (matchingProfs.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'No professor starting with or matching "$profQuery" in ${user.labName}.',
                        style: TextStyle(
                            fontSize: 11.5, color: Colors.grey.shade700),
                      ),
                    )
                  else
                    Container(
                      constraints: const BoxConstraints(maxHeight: 140),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Colors.blue.shade200),
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: matchingProfs.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final prof = matchingProfs[idx];
                          return ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            leading: CircleAvatar(
                              radius: 13,
                              backgroundColor: Colors.pink.shade100,
                              child: Text(
                                prof.initials,
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.pink.shade900),
                              ),
                            ),
                            title: Text(
                              prof.fullName,
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              prof.email,
                              style: TextStyle(
                                  fontSize: 11.5, color: Colors.grey.shade700),
                            ),
                            trailing: const Icon(Icons.arrow_drop_down,
                                size: 18),
                            onTap: () {
                              setState(() {
                                _selectedProfessor = prof;
                                _professorSearchController.text = prof.fullName;
                                _errorText = null;
                              });
                            },
                          );
                        },
                      ),
                    ),
                ],
              ],
              const SizedBox(height: 10),
              const Text('Purpose / Activity',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
              const SizedBox(height: 4),
              TextField(
                controller: _purposeController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Lab experiment, class practical, or activity',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorText!,
                  style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600),
                ),
              ],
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
          onPressed: () => _submitRequest(user),
          style: ElevatedButton.styleFrom(
            backgroundColor: _requestMode == 'Reserved'
                ? Colors.pink.shade600
                : Colors.blue.shade700,
            foregroundColor: Colors.white,
          ),
          child: const Text('Submit Request'),
        ),
      ],
    );
  }
}