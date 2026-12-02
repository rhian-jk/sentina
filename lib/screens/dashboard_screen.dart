import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/equipment.dart';
import '../widgets/borrow_dialog.dart';
import '../widgets/return_dialog.dart';
import '../widgets/waiver_dialog.dart';
import 'audit_logs_screen.dart';
import 'login_screen.dart';
import 'notifications_screen.dart';

class _RoleThemePalette {
  final Color primary;
  final Color secondary;
  final Color accent;
  final Color surfaceTint;
  final Color bgTint;
  final String label;

  const _RoleThemePalette({
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.surfaceTint,
    required this.bgTint,
    required this.label,
  });
}

final Map<String, bool> _labAvailabilityOverrideById = <String, bool>{};

bool _isEquipmentSelectableForBorrow(Equipment eq) {
  final override = eq.availabilityOverride ?? _labAvailabilityOverrideById[eq.id];
  if (override != null) {
    return override && eq.availableStock > 0;
  }
  return eq.availableStock > 0;
}

String _availabilityChoiceValue(Equipment eq) {
  final override = eq.availabilityOverride ?? _labAvailabilityOverrideById[eq.id];
  if (override != null) {
    return override ? 'Available' : 'Unavailable';
  }
  return eq.availableStock > 0 ? 'Available' : 'Unavailable';
}

int _estimatedBrokenCount(Equipment eq) {
  if (eq.brokenStock > 0) return eq.brokenStock;
  final lower = eq.conditionStatus.toLowerCase();
  if (!lower.contains('broken') && !lower.contains('damaged')) {
    return 0;
  }
  final unavailableTotal = (eq.totalStock - eq.availableStock - eq.borrowedStock)
      .clamp(0, eq.totalStock);
  return unavailableTotal > 0 ? unavailableTotal : 1;
}

Color _statusBadgeColor(String status) {
  final s = status.toLowerCase();
  if (s.contains('delinquent') || s.contains('overdue')) {
    return Colors.red.shade700;
  }
  if (s.contains('on hold') ||
      s.contains('to be checked') ||
      s.contains('discrepancy') ||
      s.contains('pending return check') ||
      s.contains('pending final return check') ||
      s.contains('requires payment')) {
    return Colors.deepOrange.shade700;
  }
  if (s.contains('reserv')) return Colors.blueGrey.shade700;
  if (s.contains('waitlist')) return Colors.orange.shade700;
  if (s.contains('return')) return Colors.green.shade700;
  if (s.contains('borrow')) return Colors.blue.shade700;
  if (s.contains('declin')) return Colors.redAccent;
  return Colors.amber.shade700;
}

Widget _modeBadgePill(String requestMode) {
  final isUrgent = requestMode.toLowerCase().contains('urgent');
  if (isUrgent) {
    return _buildBadgePill(requestMode, Colors.red.shade700);
  }
  return _buildBadgePill(requestMode, Colors.blueGrey.shade700);
}

bool _isRecordOverdueNow(BorrowRecord rec) {
  return rec.isDelinquent;
}

bool _isReturnOnHoldOrPendingCheck(BorrowRecord rec) {
  return rec.status == 'On Hold' ||
      rec.status == 'To be checked' ||
      rec.status == 'Pending Return Check' ||
      rec.status == 'Pending Final Return Check' ||
      rec.status == 'Requires payment';
}

String _extractGivenName(String fullName) {
  final parts = fullName.trim().split(RegExp(r'\s+'));
  return parts.isEmpty ? '' : parts.first.toLowerCase();
}

bool _recordMatchesFacultyStrict(BorrowRecord rec, AppUser facultyUser) {
  final recEmail = (rec.professorEmail ?? '').trim().toLowerCase();
  final userEmail = facultyUser.email.trim().toLowerCase();
  if (recEmail.isNotEmpty && userEmail.isNotEmpty) {
    return recEmail == userEmail;
  }

  final recProfName = (rec.professorName ?? '').trim().toLowerCase();
  final userFullName = facultyUser.fullName.trim().toLowerCase();
  if (recProfName.isNotEmpty && userFullName.isNotEmpty) {
    if (recProfName == userFullName) return true;
    final recGivenName = _extractGivenName(recProfName);
    final userGivenName = _extractGivenName(userFullName);
    if (recGivenName.isNotEmpty && recGivenName == userGivenName) {
      return true;
    }
  }

  return recordMatchesFaculty(rec, facultyUser);
}

List<String> _candidateImagePaths(String rawPath) {
  final trimmed = rawPath.trim();
  if (trimmed.isEmpty) return const [];
  final normalized = trimmed.replaceAll('\\', '/');
  final withoutLeadingSlash =
      normalized.startsWith('/') ? normalized.substring(1) : normalized;
  final withAssetsPrefix = withoutLeadingSlash.startsWith('assets/')
      ? withoutLeadingSlash
      : 'assets/$withoutLeadingSlash';

  return {
    trimmed,
    normalized,
    withoutLeadingSlash,
    withAssetsPrefix,
  }.where((p) => p.isNotEmpty).toList();
}

Widget _buildEquipmentAssetWithFallback(
  List<String> candidates,
  int index, {
  required double iconSize,
}) {
  if (index >= candidates.length) {
    return Icon(
      Icons.inventory_2_outlined,
      color: Colors.blueGrey.shade400,
      size: iconSize,
    );
  }

  return Image.asset(
    candidates[index],
    fit: BoxFit.contain,
    cacheWidth: 280,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => _buildEquipmentAssetWithFallback(
      candidates,
      index + 1,
      iconSize: iconSize,
    ),
  );
}

Widget _buildEquipmentPhoto(
  String imagePath, {
  double width = 110,
  double height = 110,
  double pad = 6,
}) {
  final candidates = _candidateImagePaths(imagePath);
  final minDim = width.isFinite && height.isFinite
      ? (width < height ? width : height)
      : 64.0;

  return Container(
    width: width,
    height: height,
    padding: EdgeInsets.all(pad),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.grey.shade200),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ColoredBox(
        color: Colors.white,
        child: _buildEquipmentAssetWithFallback(
          candidates,
          0,
          iconSize: minDim * 0.45,
        ),
      ),
    ),
  );
}

Widget _buildBadgePill(String text, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10.5, vertical: 4.5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.45)),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w800,
        color: color,
      ),
    ),
  );
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  final SupabaseClient _db = Supabase.instance.client;
  RealtimeChannel? _realtimeChannel;
  Timer? _pollingTimer;
  bool _isRefreshing = false;
  bool _pendingRefresh = false;

  bool _showNotifBubble = false;
  String _techFilterTab = 'All';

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

  void _safeNotifyAndRefresh({bool syncServer = false}) {
    notifyInventoryChanged();
    if (mounted) {
      setState(() {});
    }
    if (syncServer) {
      unawaited(_refreshFromSupabase());
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshFromSupabase());
    _subscribeToRealtime();
    _startFallbackPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollingTimer?.cancel();
    if (_realtimeChannel != null) {
      unawaited(_db.removeChannel(_realtimeChannel!));
      _realtimeChannel = null;
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshFromSupabase());
    }
  }

  void _startFallbackPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) {
        unawaited(_refreshFromSupabase());
      }
    });
  }

  void _subscribeToRealtime() {
    try {
      if (_realtimeChannel != null) {
        unawaited(_db.removeChannel(_realtimeChannel!));
      }

      _realtimeChannel = _db
          .channel(
              'sentina-live-dashboard-${DateTime.now().millisecondsSinceEpoch}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'equipment',
            callback: (_) {
              if (mounted) unawaited(_refreshFromSupabase());
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'borrow_records',
            callback: (_) {
              if (mounted) unawaited(_refreshFromSupabase());
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notifications',
            callback: (_) {
              if (mounted) unawaited(_refreshFromSupabase());
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'audit_logs',
            callback: (_) {
              if (mounted) unawaited(_refreshFromSupabase());
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'users',
            callback: (_) {
              if (mounted) unawaited(_refreshFromSupabase());
            },
          )
          .subscribe((status, [error]) {
            if (error != null) {
              debugPrint('Realtime subscription error: $error');
            } else {
              debugPrint('Realtime channel status: $status');
            }
          });
    } catch (e) {
      debugPrint('Failed to subscribe to realtime: $e');
    }
  }

  Future<void> _refreshFromSupabase() async {
    if (!mounted) return;
    if (_isRefreshing) {
      _pendingRefresh = true;
      return;
    }

    _isRefreshing = true;
    try {
      await syncLabsAndEquipmentFromSupabase(_db);

      final Map<int, Map<String, dynamic>> usersByDbId = {};
      final List<dynamic> userRows = await _db.from('users').select('*');
      final fetchedUsers = <AppUser>[];

      for (final r in userRows) {
        if (r is Map<String, dynamic>) {
          final dbId = _parseInt(r['id']);
          if (dbId != null) usersByDbId[dbId] = r;

          final code =
              ((r['user_code'] ?? r['user_id'] ?? r['id'] ?? '').toString())
                  .trim();
          final labId = _parseInt(r['lab_id']);
          final labName = ((r['lab_name'] as String?) ?? '').trim().isNotEmpty
              ? (r['lab_name'] as String).trim()
              : (labNameById[labId] ?? 'Medical Lab');
          final email = ((r['email'] ?? '').toString()).trim();
          if (email.isNotEmpty || code.isNotEmpty) {
            fetchedUsers.add(AppUser(
              userId: code,
              fullName: ((r['full_name'] ?? '').toString()).trim(),
              email: email,
              password: r['password']?.toString(),
              role: ((r['role'] ?? 'Student').toString()).trim(),
              labName: labName,
              department: r['department']?.toString(),
              securityPin: r['security_pin']?.toString(),
            ));
          }
        }
      }
      if (fetchedUsers.isNotEmpty) {
        registeredUsers
          ..clear()
          ..addAll(fetchedUsers);
      }

      final Map<int, Equipment> eqByDbId = {};
      for (final eq in globalEquipmentList) {
        if (eq.dbId != null) eqByDbId[eq.dbId!] = eq;
      }

      final List<dynamic> borrowRows =
          await _db.from('borrow_records').select('*');
      final fetchedBorrows = <BorrowRecord>[];
      for (final r in borrowRows) {
        if (r is! Map<String, dynamic>) continue;
        final borrowerDbId = _parseInt(r['borrower_id']);
        final borrowerRow =
            borrowerDbId != null ? usersByDbId[borrowerDbId] : null;

        final profDbId = _parseInt(r['professor_id']);
        final profRow = profDbId != null ? usersByDbId[profDbId] : null;

        final eqDbIdInt = _parseInt(r['equipment_id']);
        final eqObj = eqDbIdInt != null ? eqByDbId[eqDbIdInt] : null;

        final labId = _parseInt(r['lab_id']);
        final labName =
            labNameById[labId] ?? eqObj?.labName ?? 'Medical Lab';

        final qty = _parseInt(r['quantity']) ?? 1;
        final returnedQty = _parseInt(r['returned_quantity']) ?? 0;
        final pendingReturnQty = _parseInt(r['pending_return_quantity']) ?? 0;

        fetchedBorrows.add(BorrowRecord(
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
          labName: labName,
          professorName:
              (r['professor_name'] ?? profRow?['full_name'])?.toString(),
          professorEmail:
              (r['professor_email'] ?? profRow?['email'])?.toString(),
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
          quantity: qty,
          returnedQuantity: returnedQty,
          pendingReturnQuantity: pendingReturnQty,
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

      globalBorrowHistory
        ..clear()
        ..addAll(fetchedBorrows);

      notifyInventoryChanged();
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('Error refreshing from Supabase: $e');
    } finally {
      _isRefreshing = false;
      if (_pendingRefresh && mounted) {
        _pendingRefresh = false;
        unawaited(_refreshFromSupabase());
      }
    }
  }

  Future<void> _persistEquipmentToSupabase(Equipment eq) async {
    try {
      if (eq.dbId == null) return;
      await _db.from('equipment').update({
        'status': eq.status,
        'availability_override': eq.availabilityOverride,
        'condition_status': eq.conditionStatus,
        'available_stock': eq.availableStock,
        'borrowed_stock': eq.borrowedStock,
        'broken_stock': eq.brokenStock,
      }).eq('id', eq.dbId!);
    } catch (_) {}
  }

  Future<void> _persistBorrowRecordToSupabase(BorrowRecord rec) async {
    try {
      final recIdInt = int.tryParse(rec.id);
      final payload = <String, dynamic>{
        'returned_quantity': rec.returnedQuantity,
        'pending_return_quantity': rec.pendingReturnQuantity,
        'return_date': rec.returnDate?.toIso8601String(),
        'return_condition': rec.returnCondition,
        'tech_note': rec.techNote,
        'payment_waiver_status': rec.paymentWaiverStatus,
        'payment_note': rec.paymentNote,
        'payment_waiver_updated_at':
            rec.paymentWaiverUpdatedAt?.toIso8601String(),
        'professor_confirmed_by': rec.professorConfirmedBy,
        'waiver_status': rec.waiverStatus,
        'lab_permitted': rec.labPermitted,
        'status': rec.status,
      };
      if (recIdInt != null) {
        await _db.from('borrow_records').update(payload).eq('id', recIdInt);
      }
    } catch (_) {}
  }

  void _persistNotificationAndAudit({
    required String targetUserId,
    String? targetRole,
    String? targetProfessorEmail,
    required String labName,
    required String notifTitle,
    required String notifMessage,
    required String actorName,
    required String actorRole,
    required String actionType,
    required String auditSummary,
  }) {
    addNotification(
      targetUserId: targetUserId,
      targetRole: targetRole,
      targetProfessorEmail: targetProfessorEmail,
      labName: labName,
      title: notifTitle,
      message: notifMessage,
    );
    addAuditLog(
      actorName: actorName,
      actorRole: actorRole,
      labName: labName,
      actionType: actionType,
      summary: auditSummary,
    );

    final labId = labIdByName[labName] ?? 1;
    unawaited(_db.from('notifications').insert({
      'target_role': targetRole,
      'lab_id': labId,
      'title': notifTitle,
      'message': notifMessage,
      'is_read': false,
      'created_at': DateTime.now().toIso8601String(),
    }).catchError((_) {}));

    unawaited(_db.from('audit_logs').insert({
      'lab_id': labId,
      'action_type': actionType,
      'summary': auditSummary,
      'created_at': DateTime.now().toIso8601String(),
    }).catchError((_) {}));
  }

  _RoleThemePalette _paletteForRole(String role) {
    switch (role) {
      case 'Faculty':
        return _RoleThemePalette(
          primary: const Color(0xFF7E22CE),
          secondary: const Color(0xFF9333EA),
          accent: const Color(0xFFA855F7),
          surfaceTint: const Color(0xFFF3E8FF).withValues(alpha: 0.72),
          bgTint: const Color(0xFFFAF5FF),
          label: 'Faculty Workspace',
        );
      case 'Lab Technician':
        return _RoleThemePalette(
          primary: const Color(0xFF047857),
          secondary: const Color(0xFF0F766E),
          accent: const Color(0xFF059669),
          surfaceTint: const Color(0xFFCCFBF1).withValues(alpha: 0.6),
          bgTint: const Color(0xFFF0FDFA),
          label: 'Lab Technician Control',
        );
      default:
        return _RoleThemePalette(
          primary: const Color(0xFFC026D3),
          secondary: const Color(0xFFEC4899),
          accent: const Color(0xFFD946EF),
          surfaceTint: const Color(0xFFFAE8FF).withValues(alpha: 0.68),
          bgTint: const Color(0xFFFDF4FF),
          label: 'Student Hub',
        );
    }
  }

  void _openCatalog(BuildContext context, _RoleThemePalette palette) {
    setState(() => _showNotifBubble = false);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _EquipmentCatalogScreen(palette: palette),
      ),
    );
  }

  void _openLabLogs(BuildContext context) {
    setState(() => _showNotifBubble = false);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AuditLogsScreen()),
    );
  }

  void _logout(BuildContext context) {
    setState(() => _showNotifBubble = false);
    currentUserNotifier.value = null;
    try {
      _db.auth.signOut();
    } catch (_) {}
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  void _openSettingsDialog(
      BuildContext context, AppUser user, _RoleThemePalette palette) {
    bool dueAlerts = labSettings.showDueDateAlerts;
    bool compactCards = labSettings.compactWebCards;
    bool condAlerts = labSettings.notifyOnConditionChange;
    bool autoReserved = labSettings.autoConfirmReservedSlots;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              title: Row(
                children: [
                  Icon(Icons.settings, color: palette.primary, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('${user.role} Settings',
                        style: const TextStyle(
                            fontSize: 18.5, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 440,
                  maxHeight: MediaQuery.sizeOf(context).height * 0.65,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Due-date & delinquency alerts',
                            style: TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w600)),
                        value: dueAlerts,
                        onChanged: (v) => setModalState(() => dueAlerts = v),
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Compact web card spacing',
                            style: TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w600)),
                        value: compactCards,
                        onChanged: (v) => setModalState(() => compactCards = v),
                      ),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Equipment condition notifications',
                            style: TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w600)),
                        value: condAlerts,
                        onChanged: (v) => setModalState(() => condAlerts = v),
                      ),
                      if (user.role != 'Student')
                        SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Highlight reserved dates',
                              style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600)),
                          value: autoReserved,
                          onChanged: (v) =>
                              setModalState(() => autoReserved = v),
                        ),
                      const Divider(),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _logout(context);
                          },
                          icon:
                              const Icon(Icons.logout, color: Colors.redAccent),
                          label: const Text('Log out',
                              style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.redAccent),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    labSettings.showDueDateAlerts = dueAlerts;
                    labSettings.compactWebCards = compactCards;
                    labSettings.notifyOnConditionChange = condAlerts;
                    labSettings.autoConfirmReservedSlots = autoReserved;
                    Navigator.pop(ctx);
                    _safeNotifyAndRefresh();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Settings saved.')),
                    );
                  },
                  child: const Text('Save',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _openMemberProfileDialog(
      BuildContext context, AppUser member, _RoleThemePalette palette) {
    final recs = globalBorrowHistory.where((r) {
      if (member.role == 'Faculty') {
        return _recordMatchesFacultyStrict(r, member) ||
            r.borrowerId.toLowerCase() == member.userId.toLowerCase();
      }
      return r.borrowerId.toLowerCase() == member.userId.toLowerCase();
    }).toList();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: palette.primary.withValues(alpha: 0.14),
                child: Text(
                  member.initials,
                  style: TextStyle(
                      color: palette.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.fullName,
                      style: const TextStyle(
                          fontSize: 17.5, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${member.role} • ${member.labName}',
                      style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade700,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 460,
              maxHeight: MediaQuery.sizeOf(context).height * 0.65,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.surfaceTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: palette.primary.withValues(alpha: 0.2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ID: ${member.userId}',
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 3),
                        Text('Email: ${member.email}',
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w500)),
                        if (member.department != null &&
                            member.department!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                              member.role == 'Faculty'
                                  ? 'Department: ${member.department}'
                                  : 'Course & Section: ${member.department}',
                              style: const TextStyle(
                                  fontSize: 13.5, fontWeight: FontWeight.w500)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Borrowing & Waiver Records (${recs.length})',
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  if (recs.isEmpty)
                    Text('No borrowing records found for this member.',
                        style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w500))
                  else
                    ...recs.map((r) => _rowItem(
                          title:
                              '${r.quantity}x ${r.equipmentName} (${r.requestMode})',
                          subtitle:
                              'Borrowed ${formatShortDate(r.borrowDate)} • Due ${formatShortDate(r.dueDate)} • ${r.status}',
                          badgeText:
                              _isRecordOverdueNow(r) ? 'Delinquent' : r.status,
                          badgeColor: _isRecordOverdueNow(r)
                              ? Colors.red.shade700
                              : _statusBadgeColor(r.status),
                        )),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            ),
          ],
        );
      },
    );
  }

  void _openMemberDirectoryDialog(
      BuildContext context, String labName, _RoleThemePalette palette) {
    final students = registeredUsers
        .where((u) => u.role == 'Student' && u.labName == labName)
        .toList();
    final teachers = registeredUsers
        .where((u) => u.role == 'Faculty' && u.labName == labName)
        .toList();

    showDialog(
      context: context,
      builder: (ctx) {
        return DefaultTabController(
          length: 2,
          child: AlertDialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
            backgroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Text(
              '$labName • Members',
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 480,
                maxHeight: MediaQuery.sizeOf(context).height * 0.55,
              ),
              child: SizedBox(
                width: 460,
                height: MediaQuery.sizeOf(context).height * 0.48,
                child: Column(
                  children: [
                    TabBar(
                      labelColor: palette.primary,
                      unselectedLabelColor: Colors.grey.shade600,
                      indicatorColor: palette.primary,
                      labelStyle: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w800),
                      tabs: [
                        Tab(text: 'Students (${students.length})'),
                        Tab(text: 'Teachers (${teachers.length})'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _memberListView(context, students, 'Student', palette),
                          _memberListView(context, teachers, 'Faculty', palette),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close',
                    style:
                        TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _memberListView(BuildContext context, List<AppUser> list, String role,
      _RoleThemePalette palette) {
    if (list.isEmpty) {
      return Center(
        child: Text(
            'No registered ${role == 'Faculty' ? 'teachers' : 'students'} yet.',
            style: TextStyle(
                fontSize: 13.5,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w500)),
      );
    }
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, _) => const Divider(height: 10),
      itemBuilder: (_, idx) {
        final m = list[idx];
        final recs = globalBorrowHistory.where((r) {
          if (role == 'Faculty') {
            return _recordMatchesFacultyStrict(r, m) ||
                r.borrowerId.toLowerCase() == m.userId.toLowerCase();
          }
          return r.borrowerId.toLowerCase() == m.userId.toLowerCase();
        }).toList();

        final borrowedSummary = recs
            .map((r) => '${r.quantity}x ${r.equipmentName} (${r.status})')
            .toSet()
            .take(3)
            .join(', ');

        return ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(
            backgroundColor: palette.primary.withValues(alpha: 0.14),
            child: Text(
              m.initials,
              style: TextStyle(
                  color: palette.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5),
            ),
          ),
          title: Text(
            '${m.fullName} • ${m.userId}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          subtitle: Text(
            '${m.email} • ${m.department ?? "No Dept/Section"} • ${borrowedSummary.isEmpty ? "No borrows" : borrowedSummary}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 12.5,
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w500),
          ),
          trailing: TextButton(
            onPressed: () => _openMemberProfileDialog(context, m, palette),
            child: Text(
              'View Info',
              style: TextStyle(
                  color: palette.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5),
            ),
          ),
        );
      },
    );
  }

  void _setAvailabilityOverride(
    BuildContext context,
    Equipment eq,
    AppUser tech,
    String choice,
  ) {
    final makeAvailable = choice == 'Available';
    _labAvailabilityOverrideById[eq.id] = makeAvailable;
    eq.availabilityOverride = makeAvailable;

    if (!makeAvailable) {
      eq.status = 'Unavailable';
    } else if (eq.availableStock > 0) {
      eq.status = 'Available';
      notifyWaitlistForEquipment(eq.id, eq.availableStock);
    }

    unawaited(_persistEquipmentToSupabase(eq));

    _persistNotificationAndAudit(
      targetUserId: 'ALL_FACULTY_AND_STUDENTS',
      targetRole: 'Student & Faculty',
      labName: eq.labName,
      notifTitle: makeAvailable
          ? 'Equipment Marked Available'
          : 'Equipment Marked Unavailable',
      notifMessage: makeAvailable
          ? '${tech.fullName} set ${eq.name} (${eq.modelCode}) to Available.'
          : '${tech.fullName} set ${eq.name} (${eq.modelCode}) to Unavailable.',
      actorName: tech.fullName,
      actorRole: tech.role,
      actionType: 'CONDITION',
      auditSummary:
          '${tech.fullName} set ${eq.name} (${eq.modelCode}) availability to $choice.',
    );

    _safeNotifyAndRefresh(syncServer: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${eq.name} set to $choice.'),
        backgroundColor:
            makeAvailable ? Colors.teal.shade700 : Colors.grey.shade800,
      ),
    );
  }

  void _handleConditionSelection(
    BuildContext context,
    Equipment eq,
    AppUser tech,
    String newCondition,
    _RoleThemePalette palette,
  ) {
    final lower = newCondition.toLowerCase();
    final isIssue = lower.contains('broken') ||
        lower.contains('damaged') ||
        lower.contains('clean');

    if (!isIssue) {
      _applyEquipmentCondition(
        context,
        eq,
        tech,
        newCondition,
        affectedCount: 0,
      );
      return;
    }

    final maxAffected =
        (eq.totalStock - eq.borrowedStock).clamp(1, eq.totalStock);
    int selectedCount = 1;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              title: Text(
                'How many ${eq.name} are "$newCondition"?',
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total stock: ${eq.totalStock} • Available: ${eq.availableStock}',
                    style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Affected unit(s):',
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      DropdownButton<int>(
                        value: selectedCount.clamp(1, maxAffected),
                        items: List.generate(
                          maxAffected,
                          (i) => DropdownMenuItem<int>(
                            value: i + 1,
                            child: Text('${i + 1}'),
                          ),
                        ),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => selectedCount = val);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _applyEquipmentCondition(
                      context,
                      eq,
                      tech,
                      newCondition,
                      affectedCount: selectedCount,
                    );
                  },
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _applyEquipmentCondition(
    BuildContext context,
    Equipment eq,
    AppUser tech,
    String newCondition, {
    int affectedCount = 0,
  }) {
    final lower = newCondition.toLowerCase();
    final isBroken = lower.contains('broken') || lower.contains('damaged');
    final isNeedsCleaning = lower.contains('clean');

    eq.conditionStatus = newCondition;

    if (isBroken) {
      final count = affectedCount > 0
          ? affectedCount.clamp(1, eq.totalStock - eq.borrowedStock)
          : 1;
      eq.brokenStock = count;
      eq.availableStock = (eq.totalStock - eq.borrowedStock - eq.brokenStock)
          .clamp(0, eq.totalStock);
      eq.status = eq.availableStock > 0 ? 'Available' : 'Unavailable';
    } else if (isNeedsCleaning) {
      final count = affectedCount > 0
          ? affectedCount.clamp(1, eq.totalStock - eq.borrowedStock)
          : 1;
      eq.brokenStock = 0;
      eq.availableStock =
          (eq.totalStock - eq.borrowedStock - count).clamp(0, eq.totalStock);
      eq.status = eq.availableStock > 0 ? 'Available' : 'Unavailable';
    } else {
      eq.brokenStock = 0;
      eq.availableStock =
          (eq.totalStock - eq.borrowedStock).clamp(0, eq.totalStock);
      if (eq.availableStock > 0) {
        eq.status = 'Available';
      }
      notifyWaitlistForEquipment(eq.id, eq.availableStock);
    }

    unawaited(_persistEquipmentToSupabase(eq));

    final countLabel = (isBroken || isNeedsCleaning) && affectedCount > 0
        ? ' ($affectedCount unit${affectedCount > 1 ? 's' : ''})'
        : '';

    _persistNotificationAndAudit(
      targetUserId: 'ALL_FACULTY_AND_STUDENTS',
      targetRole: 'Student & Faculty',
      labName: eq.labName,
      notifTitle: isBroken
          ? 'Broken Equipment Alert'
          : (isNeedsCleaning ? 'Equipment Needs Cleaning' : 'Equipment Ready'),
      notifMessage: isBroken
          ? '${tech.fullName} marked $countLabel ${eq.name} (${eq.modelCode}) as $newCondition in ${eq.labName}.'
          : (isNeedsCleaning
              ? '${tech.fullName} marked $countLabel ${eq.name} (${eq.modelCode}) as $newCondition in ${eq.labName}.'
              : '${tech.fullName} updated ${eq.name} (${eq.modelCode}) to $newCondition.'),
      actorName: tech.fullName,
      actorRole: tech.role,
      actionType: isBroken ? 'CONDITION_ALERT' : 'CONDITION',
      auditSummary:
          '${tech.fullName} set ${eq.name} (${eq.modelCode})$countLabel condition to $newCondition.',
    );

    _safeNotifyAndRefresh(syncServer: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Updated ${eq.name}$countLabel condition: $newCondition'),
        backgroundColor: isBroken ? Colors.redAccent : Colors.teal.shade700,
      ),
    );
  }

  void _openPermitWaiverDialog(BuildContext context, BorrowRecord rec,
      AppUser tech, _RoleThemePalette palette) {
    final borrowerUser = registeredUsers.cast<AppUser?>().firstWhere(
          (u) =>
              u != null &&
              u.userId.toLowerCase() == rec.borrowerId.toLowerCase(),
          orElse: () => null,
        );
    final profLabel =
        (rec.professorName != null && rec.professorName!.trim().isNotEmpty)
            ? rec.professorName!.trim()
            : 'N/A (Direct Faculty / Lab Request)';

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(Icons.verified_outlined, color: palette.primary, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Lab Permit Waiver & Approval',
                  style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 470,
              maxHeight: MediaQuery.sizeOf(context).height * 0.65,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.surfaceTint,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: palette.primary.withValues(alpha: 0.22)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildEquipmentPhoto(
                          getEquipmentImagePath(rec.equipmentId),
                          width: 78,
                          height: 78,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                rec.equipmentName,
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${rec.modelCode} • Qty: ${rec.quantity} unit(s)',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey.shade800,
                                    fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Borrower: ${rec.borrowerName} (${rec.borrowerId})',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                'Role & Profile: ${rec.borrowerRole}${borrowerUser?.department != null ? " • ${borrowerUser!.department}" : ""}',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey.shade700,
                                    fontWeight: FontWeight.w500),
                              ),
                              Text(
                                'Professor / Faculty: $profLabel',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Borrow Date: ${formatShortDate(rec.borrowDate)} • Deadline: ${formatShortDate(rec.dueDate)} (${rec.durationDays}d)',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700),
                              ),
                              Text(
                                'Mode: ${rec.requestMode} • Purpose: ${rec.purpose}',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey.shade700,
                                    fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Text(
                      'Permit Statement: By approving this waiver record, ${rec.borrowerName} (${rec.borrowerRole}) is authorized to take ${rec.quantity}x ${rec.equipmentName} starting ${formatShortDate(rec.borrowDate)} until deadline ${formatShortDate(rec.dueDate)}. Will be approved by Ms./Mr. ${tech.fullName}.',
                      style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _permitBorrow(context, rec, tech);
                  },
                  icon: const Icon(Icons.check_circle_outline, size: 17),
                  label: Text('Approve as Ms./Mr. ${tech.fullName}'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  void _permitBorrow(BuildContext context, BorrowRecord rec, AppUser tech) {
    final approverLabel = 'Ms./Mr. ${tech.fullName}';
    rec.labPermitted = true;
    rec.status = 'Borrowed';

    unawaited(_persistBorrowRecordToSupabase(rec));
    _persistNotificationAndAudit(
      targetUserId: rec.borrowerId,
      labName: rec.labName,
      notifTitle: 'Request Approved',
      notifMessage:
          'Approved by $approverLabel for ${rec.quantity}x ${rec.equipmentName} (${rec.modelCode}) • Due ${formatShortDate(rec.dueDate)}.',
      actorName: tech.fullName,
      actorRole: tech.role,
      actionType: 'PERMIT',
      auditSummary:
          'Approved by $approverLabel: ${rec.quantity}x ${rec.equipmentName} for ${rec.borrowerName} (${rec.requestMode}, Due ${formatShortDate(rec.dueDate)}).',
    );

    _safeNotifyAndRefresh(syncServer: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Approved by $approverLabel (${rec.borrowerName}).'),
        backgroundColor: Colors.blue.shade700,
      ),
    );
  }

  void _openFacultyWaiverReviewDialog(
      BuildContext context, BorrowRecord rec, _RoleThemePalette palette) {
    final studentUser = registeredUsers.cast<AppUser?>().firstWhere(
          (u) =>
              u != null &&
              u.userId.toLowerCase() == rec.borrowerId.toLowerCase(),
          orElse: () => null,
        );

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(Icons.assignment_ind_outlined,
                  color: palette.primary, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Student Waiver Review',
                  style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 460,
              maxHeight: MediaQuery.sizeOf(context).height * 0.65,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.surfaceTint,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: palette.primary.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildEquipmentPhoto(
                          getEquipmentImagePath(rec.equipmentId),
                          width: 76,
                          height: 76,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${rec.quantity}x ${rec.equipmentName}',
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                '${rec.modelCode} • ${rec.requestMode} • ${rec.durationDays}d',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey.shade700,
                                    fontWeight: FontWeight.w500),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Student Profile: ${rec.borrowerName}',
                                style: const TextStyle(
                                    fontSize: 13.5, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                'ID: ${rec.borrowerId} • Section: ${studentUser?.department ?? "N/A"}',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey.shade700,
                                    fontWeight: FontWeight.w500),
                              ),
                              if (studentUser != null)
                                Text(
                                  'Email: ${studentUser.email}',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: Colors.grey.shade700,
                                      fontWeight: FontWeight.w500),
                                ),
                              const SizedBox(height: 6),
                              Text(
                                'Borrowed: ${formatShortDate(rec.borrowDate)} • Due: ${formatShortDate(rec.dueDate)}',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700),
                              ),
                              Text(
                                'Purpose: ${rec.purpose}',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey.shade800,
                                    fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    showDialog(
                      context: context,
                      builder: (_) => WaiverDialog(record: rec),
                    ).then((_) => _safeNotifyAndRefresh(syncServer: true));
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Proceed to Waiver Decision'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  void _openFacultyBorrowWaiverDialog(
      BuildContext context, AppUser facultyUser, _RoleThemePalette palette) {
    final searchController = TextEditingController();
    AppUser? selectedProf;

    final labFaculty = registeredUsers
        .where((u) => u.role == 'Faculty' && u.labName == facultyUser.labName)
        .toList();

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final query = searchController.text.trim().toLowerCase();
            final hasQuery = query.isNotEmpty;
            final matchingFaculty = !hasQuery
                ? const <AppUser>[]
                : labFaculty.where((u) {
                    final full = u.fullName.toLowerCase();
                    final parts = full.split(RegExp(r'\s+'));
                    final email = u.email.toLowerCase();
                    return parts.any((p) => p.startsWith(query)) ||
                        full.contains(query) ||
                        email.startsWith(query);
                  }).toList();

            return AlertDialog(
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              title: Row(
                children: [
                  Icon(Icons.fact_check_outlined,
                      color: palette.primary, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Faculty Borrowing Waiver & Permit Queue',
                      style: TextStyle(
                          fontSize: 17.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 460,
                  maxHeight: MediaQuery.sizeOf(context).height * 0.65,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: searchController,
                        onChanged: (_) => setModalState(() {}),
                        decoration: InputDecoration(
                          labelText: "Professor's Name",
                          hintText: 'Type name first...',
                          prefixIcon: const Icon(Icons.search),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(11)),
                        ),
                      ),
                      if (hasQuery) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Matching Registered Professors:',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        if (matchingFaculty.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'No registered professor matches "${searchController.text.trim()}".',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w500),
                            ),
                          )
                        else
                          Container(
                            constraints: const BoxConstraints(maxHeight: 150),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: matchingFaculty.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, idx) {
                                final prof = matchingFaculty[idx];
                                final isPicked =
                                    selectedProf?.email == prof.email;
                                return ListTile(
                                  dense: true,
                                  selected: isPicked,
                                  selectedTileColor: palette.surfaceTint,
                                  title: Text(
                                    prof.fullName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5),
                                  ),
                                  subtitle: Text(
                                    prof.email,
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500),
                                  ),
                                  trailing: isPicked
                                      ? Icon(Icons.check_circle,
                                          color: palette.primary, size: 18)
                                      : null,
                                  onTap: () => setModalState(() {
                                    selectedProf = prof;
                                    searchController.text = prof.fullName;
                                  }),
                                );
                              },
                            ),
                          ),
                      ],
                      if (selectedProf != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: palette.surfaceTint,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: palette.primary.withValues(alpha: 0.22)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Selected Professor: ${selectedProf!.fullName}',
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Email: ${selectedProf!.email}',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'ID: ${selectedProf!.userId} • Dept: ${selectedProf!.department ?? "Faculty"} • Lab: ${selectedProf!.labName}',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        showDialog(
                          context: context,
                          builder: (_) => const BorrowDialog(),
                        ).then((_) => _safeNotifyAndRefresh(syncServer: true));
                      },
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: const Text('Continue to Borrow Form'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _openStudentPaymentWaiverModal(
    BuildContext context,
    BorrowRecord rec,
    AppUser student,
    _RoleThemePalette palette, {
    bool forcePaymentConfirmed = false,
  }) {
    final pledgeController = TextEditingController(
      text: rec.paymentNote ??
          'I confirm responsibility to pay for the broken/damaged ${rec.equipmentName} (${rec.modelCode}).',
    );
    final isProfAcknowledgedOrBeyond =
        rec.paymentWaiverStatus == 'Prof Acknowledged' ||
            rec.paymentWaiverStatus == 'Student Payment Confirmed' ||
            rec.paymentWaiverStatus == 'Sent to Lab Tech';
    bool studentConfirmedPayment = isProfAcknowledgedOrBeyond &&
        (forcePaymentConfirmed ||
            rec.paymentWaiverStatus == 'Student Payment Confirmed' ||
            rec.paymentWaiverStatus == 'Sent to Lab Tech');
    bool agreesToWaiverTerms = true;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              title: Row(
                children: [
                  Icon(Icons.payments_outlined, color: palette.primary, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      forcePaymentConfirmed && isProfAcknowledgedOrBeyond
                          ? 'Update Waiver to "Payment Confirmed"'
                          : 'Send Payment Waiver to Professor',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 470,
                  maxHeight: MediaQuery.sizeOf(context).height * 0.68,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: palette.surfaceTint,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: palette.primary.withValues(alpha: 0.22)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Broken Item: ${rec.quantity}x ${rec.equipmentName} (${rec.modelCode})',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Professor Authorization: ${rec.professorName ?? "Assigned Faculty"} (${rec.professorEmail ?? "faculty"})',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade800,
                                  fontWeight: FontWeight.w500),
                            ),
                            if (rec.techNote != null &&
                                rec.techNote!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Lab Technician Note: ${rec.techNote}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.red.shade800,
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              'Current Waiver Stage: ${rec.paymentWaiverStatus}',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: palette.primary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: agreesToWaiverTerms,
                        onChanged: (v) => setModalState(
                            () => agreesToWaiverTerms = v ?? true),
                        title: const Text(
                          'Student confirmation: I will pay / settle the broken item fee and request my professor\'s waiver authorization.',
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w500),
                        ),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: studentConfirmedPayment,
                        onChanged: isProfAcknowledgedOrBeyond
                            ? (v) => setModalState(
                                () => studentConfirmedPayment = v ?? false)
                            : null,
                        title: Text(
                          'Mark waiver status as "Payment Confirmed" (paid/settled by student)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: isProfAcknowledgedOrBeyond
                                ? Colors.black87
                                : Colors.grey.shade500,
                          ),
                        ),
                        subtitle: !isProfAcknowledgedOrBeyond
                            ? Text(
                                'Disabled until acknowledged by your professor.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.deepOrange.shade700,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Waiver Confirmation Note:',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: pledgeController,
                        maxLines: 3,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        final noteText = pledgeController.text.trim().isEmpty
                            ? (studentConfirmedPayment
                                ? 'Student updated waiver to Payment Confirmed.'
                                : 'Student confirmed payment pledge for broken item.')
                            : pledgeController.text.trim();

                        rec.paymentNote = noteText;
                        rec.paymentWaiverUpdatedAt = DateTime.now();

                        if (studentConfirmedPayment &&
                            isProfAcknowledgedOrBeyond) {
                          rec.paymentWaiverStatus = 'Student Payment Confirmed';
                          unawaited(_persistBorrowRecordToSupabase(rec));
                          _persistNotificationAndAudit(
                            targetUserId: 'FACULTY_MATCH',
                            targetRole: 'Faculty',
                            targetProfessorEmail: rec.professorEmail,
                            labName: rec.labName,
                            notifTitle: 'Student Waiver: Payment Confirmed',
                            notifMessage:
                                '${student.fullName} updated waiver to "Payment Confirmed" for ${rec.equipmentName} (${rec.modelCode}). Ready for your Confirm button to send to Lab Tech.',
                            actorName: student.fullName,
                            actorRole: student.role,
                            actionType: 'PAYMENT_WAIVER',
                            auditSummary:
                                '${student.fullName} updated waiver to "Payment Confirmed" for ${rec.equipmentName} ("$noteText").',
                          );
                        } else {
                          if (rec.paymentWaiverStatus != 'Prof Acknowledged') {
                            rec.paymentWaiverStatus = 'Sent to Prof';
                          }
                          unawaited(_persistBorrowRecordToSupabase(rec));
                          _persistNotificationAndAudit(
                            targetUserId: 'FACULTY_MATCH',
                            targetRole: 'Faculty',
                            targetProfessorEmail: rec.professorEmail,
                            labName: rec.labName,
                            notifTitle: 'Payment Waiver Sent by Student',
                            notifMessage:
                                '${student.fullName} sent a payment waiver for broken ${rec.equipmentName} (${rec.modelCode}): "$noteText".',
                            actorName: student.fullName,
                            actorRole: student.role,
                            actionType: 'PAYMENT_WAIVER',
                            auditSummary:
                                '${student.fullName} sent payment waiver to ${rec.professorName ?? "Professor"} for ${rec.equipmentName} ("$noteText").',
                          );
                        }

                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.pop(ctx);
                        _safeNotifyAndRefresh(syncServer: true);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                                (studentConfirmedPayment &&
                                        isProfAcknowledgedOrBeyond)
                                    ? 'Waiver updated to "Payment Confirmed" for your professor.'
                                    : 'Payment waiver sent to your professor.'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.send, size: 16),
                      label: Text(
                          (studentConfirmedPayment && isProfAcknowledgedOrBeyond)
                              ? 'Save "Payment Confirmed"'
                              : 'Send Waiver to Prof'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _acknowledgeWaiverByProfessor(
    BuildContext context,
    BorrowRecord rec,
    AppUser prof,
  ) {
    rec.paymentWaiverStatus = 'Prof Acknowledged';
    rec.paymentWaiverUpdatedAt = DateTime.now();

    unawaited(_persistBorrowRecordToSupabase(rec));
    _persistNotificationAndAudit(
      targetUserId: rec.borrowerId,
      labName: rec.labName,
      notifTitle: 'Professor Acknowledged Payment Waiver',
      notifMessage:
          'Prof. ${prof.fullName} acknowledged your payment waiver for ${rec.equipmentName} (not yet sent to Lab Tech). Update waiver to "Payment Confirmed" once settled.',
      actorName: prof.fullName,
      actorRole: prof.role,
      actionType: 'WAIVER_ACK',
      auditSummary:
          'Prof. ${prof.fullName} acknowledged ${rec.borrowerName}\'s payment waiver for ${rec.equipmentName} (pending student "Payment Confirmed" before Lab Tech).',
    );

    _safeNotifyAndRefresh(syncServer: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Waiver acknowledged for ${rec.borrowerName} (not yet sent to Lab Tech).'),
        backgroundColor: Colors.purple.shade700,
      ),
    );
  }

  void _confirmAndSendWaiverToLabTech(
    BuildContext context,
    BorrowRecord rec,
    AppUser prof,
  ) {
    rec.paymentWaiverStatus = 'Sent to Lab Tech';
    rec.professorConfirmedBy = prof.fullName;
    rec.paymentWaiverUpdatedAt = DateTime.now();
    rec.status = 'Pending Final Return Check';

    unawaited(_persistBorrowRecordToSupabase(rec));
    _persistNotificationAndAudit(
      targetUserId: 'LAB_TECH',
      targetRole: 'Lab Technician',
      labName: rec.labName,
      notifTitle: 'Confirmed Payment Waiver from Prof. ${prof.fullName}',
      notifMessage:
          'Prof. ${prof.fullName} confirmed ${rec.borrowerName}\'s payment waiver for ${rec.quantity}x ${rec.equipmentName} (${rec.modelCode}). Waiver ready in Lab Tech queue to update status.',
      actorName: prof.fullName,
      actorRole: prof.role,
      actionType: 'PAYMENT_CONFIRMED',
      auditSummary:
          'Prof. ${prof.fullName} confirmed ${rec.borrowerName}\'s payment waiver for ${rec.equipmentName} and sent it to Lab Technician.',
    );

    _safeNotifyAndRefresh(syncServer: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Confirmed and sent ${rec.borrowerName}\'s waiver to Lab Technician.'),
        backgroundColor: Colors.teal.shade700,
      ),
    );
  }

  void _openLabTechWaiverActionDialog(
    BuildContext context,
    BorrowRecord rec,
    AppUser tech,
    _RoleThemePalette palette,
  ) {
    final noteController = TextEditingController(text: rec.techNote ?? '');
    String nextStatus = 'Returned';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              title: Row(
                children: [
                  Icon(Icons.verified_user_outlined,
                      color: palette.primary, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Lab Tech Waiver & Status Update',
                      style: TextStyle(
                          fontSize: 17.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 470,
                  maxHeight: MediaQuery.sizeOf(context).height * 0.65,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: palette.surfaceTint,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: palette.primary.withValues(alpha: 0.22)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Borrower: ${rec.borrowerName} (${rec.borrowerId})',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            Text(
                              'Item: ${rec.quantity}x ${rec.equipmentName} (${rec.modelCode})',
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              'Waiver Status: ${rec.paymentWaiverStatus}',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: palette.primary),
                            ),
                            Text(
                              'Confirmed by Teacher: ${rec.professorConfirmedBy ?? rec.professorName ?? "Faculty"}',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                            if (rec.paymentNote != null &&
                                rec.paymentNote!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Student Waiver Note: "${rec.paymentNote}"',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontStyle: FontStyle.italic,
                                    fontWeight: FontWeight.w500),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Update Record Status:',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: nextStatus,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: const [
                          DropdownMenuItem(
                              value: 'Returned', child: Text('Returned')),
                          DropdownMenuItem(
                              value: 'To be checked',
                              child: Text('To be checked')),
                          DropdownMenuItem(
                              value: 'Requires payment',
                              child: Text('Requires payment')),
                        ],
                        onChanged: (v) {
                          if (v != null) setModalState(() => nextStatus = v);
                        },
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Lab Technician Note:',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: noteController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: 'Add final inspection or payment note...',
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () {
                        final note = noteController.text.trim();
                        if (note.isNotEmpty) rec.techNote = note;
                        Navigator.pop(ctx);

                        if (nextStatus == 'Returned') {
                          _finalizeReturnAfterPayment(context, rec, tech);
                        } else {
                          rec.status = nextStatus;
                          unawaited(_persistBorrowRecordToSupabase(rec));
                          _persistNotificationAndAudit(
                            targetUserId: rec.borrowerId,
                            labName: rec.labName,
                            notifTitle: 'Return Status Updated: $nextStatus',
                            notifMessage:
                                '${tech.fullName} updated your ${rec.equipmentName} status to "$nextStatus"${note.isNotEmpty ? " • Note: $note" : ""}.',
                            actorName: tech.fullName,
                            actorRole: tech.role,
                            actionType: 'RETURN_STATUS',
                            auditSummary:
                                '${tech.fullName} updated ${rec.borrowerName}\'s ${rec.equipmentName} status to "$nextStatus"${note.isNotEmpty ? " • Lab Technician Note: $note" : ""}.',
                          );
                          _safeNotifyAndRefresh(syncServer: true);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(
                                    'Status updated to "$nextStatus" for ${rec.equipmentName}.')),
                          );
                        }
                      },
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: const Text('Update Status'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _finalizeReturnAfterPayment(
    BuildContext context,
    BorrowRecord rec,
    AppUser tech,
  ) {
    final qtyToComplete =
        rec.remainingToReturn > 0 ? rec.remainingToReturn : rec.quantity;
    rec.returnedQuantity =
        (rec.returnedQuantity + qtyToComplete).clamp(0, rec.quantity);
    rec.pendingReturnQuantity = 0;
    rec.returnDate = DateTime.now();
    rec.status = 'Returned';

    final eq = globalEquipmentList.cast<Equipment?>().firstWhere(
          (e) => e != null && e.id == rec.equipmentId,
          orElse: () => null,
        );
    if (eq != null) {
      eq.borrowedStock =
          (eq.borrowedStock - qtyToComplete).clamp(0, eq.totalStock);
      eq.availableStock = (eq.totalStock - eq.borrowedStock - eq.brokenStock)
          .clamp(0, eq.totalStock);
      if (eq.availableStock > 0) {
        eq.status = 'Available';
        notifyWaitlistForEquipment(eq.id, eq.availableStock);
      }
      unawaited(_persistEquipmentToSupabase(eq));
    }

    unawaited(_persistBorrowRecordToSupabase(rec));
    _persistNotificationAndAudit(
      targetUserId: rec.borrowerId,
      labName: rec.labName,
      notifTitle: 'Item Marked Returned',
      notifMessage:
          '${tech.fullName} finalized ${rec.quantity}x ${rec.equipmentName} (${rec.modelCode}) as Returned.',
      actorName: tech.fullName,
      actorRole: tech.role,
      actionType: 'RETURN',
      auditSummary:
          '${tech.fullName} marked ${rec.borrowerName}\'s ${rec.equipmentName} as "Returned" (Waiver: ${rec.paymentWaiverStatus}).',
    );

    _safeNotifyAndRefresh(syncServer: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${rec.equipmentName} is now marked Returned.'),
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  void _openReturnWaiverReviewDialog(
    BuildContext context,
    BorrowRecord rec,
    AppUser tech,
    _RoleThemePalette palette,
  ) {
    final declaredCond =
        (rec.returnCondition != null && rec.returnCondition!.trim().isNotEmpty)
            ? rec.returnCondition!.trim()
            : 'Good / Intact';

    const inspectionOptions = [
      'Good / Intact',
      'Needs Cleaning',
      'Broken / Damaged',
    ];

    String selectedCondition = inspectionOptions.firstWhere(
      (opt) =>
          declaredCond.toLowerCase().contains(opt.toLowerCase().split(' ').first),
      orElse: () => 'Good / Intact',
    );
    String followUpAction = 'To be checked';
    final techNotesController = TextEditingController(text: rec.techNote ?? '');
    final profLabel =
        (rec.professorName != null && rec.professorName!.trim().isNotEmpty)
            ? rec.professorName!.trim()
            : 'N/A (Direct Faculty / Lab Request)';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final condLower = selectedCondition.toLowerCase();
            final declaredLower = declaredCond.toLowerCase();
            final isBrokenSelected =
                condLower.contains('broken') || condLower.contains('damaged');
            final isGoodAndMatches = !isBrokenSelected &&
                (declaredLower.contains(condLower.split(' ').first));

            return AlertDialog(
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              title: Row(
                children: [
                  Icon(Icons.fact_check_outlined,
                      color: palette.primary, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Inspect Returned Equipment',
                      style: TextStyle(
                          fontSize: 17.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 495,
                  maxHeight: MediaQuery.sizeOf(context).height * 0.68,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: palette.surfaceTint,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: palette.primary.withValues(alpha: 0.22)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildEquipmentPhoto(
                              getEquipmentImagePath(rec.equipmentId),
                              width: 76,
                              height: 76,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${rec.pendingReturnQuantity > 0 ? rec.pendingReturnQuantity : rec.quantity}x ${rec.equipmentName} (${rec.modelCode})',
                                    style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Borrower: ${rec.borrowerName} (${rec.borrowerRole} • ${rec.borrowerId})',
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    'Professor / Dept: $profLabel',
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        color: Colors.grey.shade700,
                                        fontWeight: FontWeight.w500),
                                  ),
                                  Text(
                                    'Borrowed: ${formatShortDate(rec.borrowDate)} • Due: ${formatShortDate(rec.dueDate)}',
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        color: Colors.grey.shade800,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Student Claimed Condition: $declaredCond',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: palette.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Inspected Condition:',
                        style: TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: selectedCondition,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(11)),
                        ),
                        items: inspectionOptions
                            .map((opt) => DropdownMenuItem(
                                value: opt, child: Text(opt)))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() {
                              selectedCondition = val;
                              if ((val.toLowerCase().contains('broken') ||
                                      val.toLowerCase().contains('damaged')) &&
                                  techNotesController.text.trim().isEmpty) {
                                techNotesController.text = 'Broken / Damage';
                              }
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Lab Technician Note:',
                        style: TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: techNotesController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText:
                              'e.g., Broken / Damage, crack observed, to be checked...',
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(11)),
                        ),
                      ),
                      if (!isGoodAndMatches) ...[
                        const SizedBox(height: 10),
                        const Text(
                          'Discrepancy / Follow-up Status:',
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          value: followUpAction,
                          isExpanded: true,
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(11)),
                          ),
                          items: const [
                            DropdownMenuItem(
                                value: 'To be checked',
                                child: Text('To be checked')),
                            DropdownMenuItem(
                                value: 'Requires payment',
                                child: Text('Requires payment')),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() => followUpAction = val);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    if (!isGoodAndMatches)
                      OutlinedButton.icon(
                        onPressed: () {
                          final note = techNotesController.text.trim().isEmpty
                              ? (followUpAction == 'To be checked'
                                  ? 'To be checked during lab inspection'
                                  : 'Broken / Damage')
                              : techNotesController.text.trim();
                          Navigator.pop(ctx);
                          _flagReturnForAction(
                            context,
                            rec,
                            tech,
                            declaredCond: declaredCond,
                            inspectedCondition: selectedCondition,
                            actionStatus: followUpAction,
                            note: note,
                          );
                        },
                        icon: Icon(Icons.flag_outlined,
                            size: 16, color: Colors.deepOrange.shade700),
                        label: Text(
                          'Save ($followUpAction)',
                          style: TextStyle(
                              color: Colors.deepOrange.shade700,
                              fontWeight: FontWeight.w800),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: Colors.deepOrange.shade400),
                        ),
                      ),
                    ElevatedButton.icon(
                      onPressed: isGoodAndMatches
                          ? () {
                              final note = techNotesController.text.trim();
                              Navigator.pop(ctx);
                              _markReturnedByTech(
                                context,
                                rec,
                                tech,
                                selectedCondition,
                                declaredCondition: declaredCond,
                                note: note,
                              );
                            }
                          : null,
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: const Text('Approve Returned'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _flagReturnForAction(
    BuildContext context,
    BorrowRecord rec,
    AppUser tech, {
    required String declaredCond,
    required String inspectedCondition,
    required String actionStatus,
    String note = '',
  }) {
    rec.status = actionStatus;
    rec.returnCondition = inspectedCondition;
    rec.techNote = note.isNotEmpty ? note : 'Broken / Damage';

    final isBroken = inspectedCondition.toLowerCase().contains('broken') ||
        inspectedCondition.toLowerCase().contains('damaged');
    final qtyAffected = rec.pendingReturnQuantity > 0
        ? rec.pendingReturnQuantity
        : rec.remainingToReturn;

    final eq = globalEquipmentList.cast<Equipment?>().firstWhere(
          (e) => e != null && e.id == rec.equipmentId,
          orElse: () => null,
        );
    if (eq != null && isBroken && actionStatus == 'Requires payment') {
      eq.brokenStock = (eq.brokenStock + qtyAffected).clamp(0, eq.totalStock);
      eq.borrowedStock =
          (eq.borrowedStock - qtyAffected).clamp(0, eq.totalStock);
      eq.availableStock = (eq.totalStock - eq.borrowedStock - eq.brokenStock)
          .clamp(0, eq.totalStock);
      eq.conditionStatus = 'Broken / Damaged';
      if (eq.availableStock <= 0) {
        eq.status = 'Unavailable';
      }
      rec.returnedQuantity =
          (rec.returnedQuantity + qtyAffected).clamp(0, rec.quantity);
      rec.pendingReturnQuantity = 0;
      unawaited(_persistEquipmentToSupabase(eq));
    }

    unawaited(_persistBorrowRecordToSupabase(rec));

    final noteLabel = 'Lab Technician Note: ${rec.techNote}';
    _persistNotificationAndAudit(
      targetUserId: rec.borrowerId,
      labName: rec.labName,
      notifTitle: 'Return Inspection: $actionStatus',
      notifMessage:
          '${tech.fullName} inspected ${rec.quantity}x ${rec.equipmentName} (${rec.modelCode}) — Claimed: $declaredCond, Inspected: $inspectedCondition ($noteLabel).',
      actorName: tech.fullName,
      actorRole: tech.role,
      actionType: 'CONDITION_ALERT',
      auditSummary:
          '${tech.fullName} set ${rec.borrowerName}\'s ${rec.equipmentName} return to "$actionStatus" (Claimed: $declaredCond, Found: $inspectedCondition) • $noteLabel.',
    );

    _safeNotifyAndRefresh(syncServer: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'Saved "$actionStatus" with $noteLabel for ${rec.borrowerName}.'),
        backgroundColor: Colors.deepOrange.shade700,
      ),
    );
  }

  void _markReturnedByTech(
    BuildContext context,
    BorrowRecord rec,
    AppUser tech,
    String condition, {
    String? declaredCondition,
    String note = '',
  }) {
    final wasLate = _isRecordOverdueNow(rec);
    final qtyToReturn = rec.pendingReturnQuantity > 0
        ? rec.pendingReturnQuantity
        : (rec.remainingToReturn > 0 ? rec.remainingToReturn : rec.quantity);
    final condLower = condition.toLowerCase();
    final isBroken =
        condLower.contains('broken') || condLower.contains('damaged');
    final priorDeclared = (declaredCondition ??
            ((rec.returnCondition != null &&
                    rec.returnCondition!.trim().isNotEmpty)
                ? rec.returnCondition!.trim()
                : 'Good / Intact'))
        .trim();
    final hasConditionDiscrepancy = priorDeclared.toLowerCase() != condLower;

    rec.returnedQuantity =
        (rec.returnedQuantity + qtyToReturn).clamp(0, rec.quantity);
    rec.pendingReturnQuantity = 0;
    rec.returnDate = DateTime.now();
    rec.returnCondition = condition;
    if (note.isNotEmpty) {
      rec.techNote = note;
    }
    rec.status = rec.remainingToReturn == 0 ? 'Returned' : 'Partially Returned';

    final eq = globalEquipmentList.cast<Equipment?>().firstWhere(
          (e) => e != null && e.id == rec.equipmentId,
          orElse: () => null,
        );
    if (eq != null) {
      eq.borrowedStock =
          (eq.borrowedStock - qtyToReturn).clamp(0, eq.totalStock);
      if (isBroken) {
        eq.brokenStock = (eq.brokenStock + qtyToReturn).clamp(0, eq.totalStock);
        eq.conditionStatus = 'Broken / Damaged';
      } else {
        eq.availableStock = (eq.totalStock - eq.borrowedStock - eq.brokenStock)
            .clamp(0, eq.totalStock);
        if (condLower.contains('clean') && !eq.isBroken) {
          eq.conditionStatus = 'Needs Cleaning';
        } else if (!eq.isBroken && eq.availableStock > 0) {
          eq.conditionStatus = 'Good / Ready';
        }
      }

      if (eq.availableStock > 0) {
        eq.status = 'Available';
        notifyWaitlistForEquipment(eq.id, eq.availableStock);
      } else {
        eq.status = 'Unavailable';
      }
      unawaited(_persistEquipmentToSupabase(eq));
    }

    unawaited(_persistBorrowRecordToSupabase(rec));

    final noteSuffix = note.isNotEmpty ? ' • Lab Technician Note: $note' : '';
    _persistNotificationAndAudit(
      targetUserId: rec.borrowerId,
      labName: rec.labName,
      notifTitle: 'Return Verified: ${rec.status}',
      notifMessage:
          '${tech.fullName} verified your return of $qtyToReturn x ${rec.equipmentName} as "$condition"$noteSuffix.',
      actorName: tech.fullName,
      actorRole: tech.role,
      actionType: isBroken
          ? 'CONDITION_ALERT'
          : (wasLate ? 'DELINQUENCY' : 'RETURN'),
      auditSummary:
          '${tech.fullName} approved return of $qtyToReturn x ${rec.equipmentName} from ${rec.borrowerName} as "${rec.status}" ($condition${hasConditionDiscrepancy ? ", Claimed: $priorDeclared" : ""})$noteSuffix.',
    );

    _safeNotifyAndRefresh(syncServer: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Verified return for ${rec.equipmentName} ($condition).',
        ),
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  String _labHoursFor(String labName) {
    switch (labName) {
      case 'Computer Lab':
        return 'Mon–Sat • 7:30 AM – 6:00 PM';
      case 'Culinary Lab':
        return 'Mon–Sat • 7:00 AM – 5:30 PM';
      default:
        return 'Mon–Sat • 7:00 AM – 6:00 PM';
    }
  }

  List<AppNotification> _visibleNotificationsFor(AppUser user) {
    return globalNotifications.where((n) {
      if (n.targetUserId.toLowerCase() == user.userId.toLowerCase()) {
        return true;
      }
      if (n.targetUserId == 'ALL_LAB' && n.labName == user.labName) {
        return true;
      }
      if (user.role != 'Lab Technician' &&
          n.targetUserId == 'ALL_FACULTY_AND_STUDENTS' &&
          n.labName == user.labName) {
        return true;
      }
      if (user.role == 'Faculty' &&
          n.targetRole == 'Faculty' &&
          n.labName == user.labName &&
          n.targetProfessorEmail != null &&
          n.targetProfessorEmail!.trim().toLowerCase() ==
              user.email.trim().toLowerCase()) {
        return true;
      }
      if (user.role == 'Lab Technician' &&
          n.targetRole == 'Lab Technician' &&
          n.labName == user.labName) {
        return true;
      }
      return false;
    }).toList();
  }

  List<String> _studentRequestUpdates(
    List<BorrowRecord> myRecords,
    List<WaitlistEntry> myWaitlist,
  ) {
    final items = <String>[];

    for (final rec in myRecords) {
      final dueText = formatShortDate(rec.dueDate);
      final techNoteText = (rec.techNote != null && rec.techNote!.isNotEmpty)
          ? ' • Lab Technician Note: ${rec.techNote}'
          : '';
      if (rec.status == 'On Hold') {
        items.add(
            'On Hold (Awaiting Lab Tech Inspection): ${rec.pendingReturnQuantity > 0 ? rec.pendingReturnQuantity : rec.quantity}x ${rec.equipmentName}.');
      } else if (rec.status == 'Requires payment') {
        items.add(
            'Requires payment: ${rec.quantity}x ${rec.equipmentName} [Waiver: ${rec.paymentWaiverStatus}]$techNoteText.');
      } else if (rec.status == 'Pending Final Return Check') {
        items.add(
            'Waiver sent to Lab Tech (${rec.paymentWaiverStatus}): ${rec.quantity}x ${rec.equipmentName} — Awaiting final status update.');
      } else if (rec.status == 'To be checked' ||
          rec.status == 'Pending Return Check') {
        items.add(
            'To be checked: ${rec.quantity}x ${rec.equipmentName} (${rec.conditionDisplay})$techNoteText.');
      } else if (rec.status == 'Returned') {
        items.add(
            'Returned: ${rec.quantity}x ${rec.equipmentName} (${rec.conditionDisplay})$techNoteText.');
      } else if (rec.waiverStatus == 'Pending Prof Waiver') {
        items.add(
            'Approval status: ${rec.quantity}x ${rec.equipmentName} is waiting for professor waiver.');
      } else if (rec.waiverStatus == 'Declined' ||
          rec.waiverStatus == 'Waiver Declined' ||
          rec.status == 'Waiver Declined') {
        items.add(
            'Status update: ${rec.quantity}x ${rec.equipmentName} waiver was declined.');
      } else if (!rec.labPermitted) {
        items.add(
            'Approval status: ${rec.quantity}x ${rec.equipmentName} is pending lab approval • Deadline $dueText.');
      } else if (rec.requestMode == 'Reserved') {
        items.add(
            'Reserved & approved: ${rec.quantity}x ${rec.equipmentName} • Deadline $dueText.');
      } else {
        items.add(
            'Approved & borrowed: ${rec.quantity}x ${rec.equipmentName} • Deadline $dueText.');
      }
    }

    for (final w in myWaitlist) {
      items.add(w.notified
          ? 'Ready / Available notification: ${w.requestedQuantity}x ${w.equipmentName} is now ready.'
          : 'Notify when ready queued: ${w.requestedQuantity}x ${w.equipmentName}.');
    }

    return items;
  }

  List<String> _studentDueUpdates(List<BorrowRecord> myRecords) {
    final items = <String>[];

    for (final rec in myRecords) {
      if (rec.status == 'Returned' ||
          rec.status == 'Waiver Declined' ||
          rec.status == 'On Hold' ||
          rec.status == 'Requires payment' ||
          rec.status == 'Pending Final Return Check') {
        continue;
      }
      final dueText = formatShortDate(rec.dueDate);
      if (_isRecordOverdueNow(rec)) {
        items.add(
            'DELINQUENT / PAST DUE: ${rec.quantity}x ${rec.equipmentName} (Borrowed ${formatShortDate(rec.borrowDate)}, Deadline $dueText).');
      } else {
        items.add(
            'Due $dueText: ${rec.quantity}x ${rec.equipmentName} (${rec.requestMode} • ${rec.status}).');
      }
    }

    return items;
  }

  String _cleanLogSummary(AuditLogEntry log) {
    final raw = log.summary.trim();
    final cleaned = raw.replaceAll(RegExp(r'^\[[^\]]+\]\s*'), '');
    return cleaned.isEmpty ? raw : cleaned;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: inventoryRevision,
      builder: (context, _, _) {
        final user = currentUserNotifier.value;
        if (user == null) {
          return const LoginScreen();
        }

        final palette = _paletteForRole(user.role);
        final labItems =
            globalEquipmentList.where((e) => e.labName == user.labName).toList();
        final equipmentTypesCount = labItems.length;
        final availableEquipmentTypesCount =
            labItems.where(_isEquipmentSelectableForBorrow).length;
        final totalUnits =
            labItems.fold(0, (sum, item) => sum + item.totalStock);
        final availableUnits =
            labItems.fold(0, (sum, item) => sum + item.availableStock);
        final brokenUnitsCount = labItems.fold(
            0, (sum, item) => sum + _estimatedBrokenCount(item));

        final myRecords = globalBorrowHistory
            .where((rec) =>
                rec.borrowerId.toLowerCase() == user.userId.toLowerCase())
            .toList();

        final myWaitlist = globalWaitlist
            .where((w) =>
                w.labName == user.labName &&
                w.userId.toLowerCase() == user.userId.toLowerCase())
            .toList();

        final labWaitlist =
            globalWaitlist.where((w) => w.labName == user.labName).toList();

        final pendingWaivers = globalBorrowHistory
            .where((rec) =>
                user.role == 'Faculty' &&
                rec.waiverStatus.trim().toLowerCase() == 'pending prof waiver' &&
                _recordMatchesFacultyStrict(rec, user))
            .toList();

        final studentsUnderProf = globalBorrowHistory
            .where((rec) =>
                user.role == 'Faculty' &&
                _recordMatchesFacultyStrict(rec, user))
            .toList();

        final labRecords = globalBorrowHistory
            .where((rec) => rec.labName == user.labName)
            .toList();

        final delinquentRecords =
            labRecords.where((rec) => _isRecordOverdueNow(rec)).toList();

        final visibleNotifs = _visibleNotificationsFor(user);
        final unreadNotifCount = visibleNotifs.where((n) => !n.isRead).length;

        final hasOverdue = labSettings.showDueDateAlerts &&
            (user.role == 'Student'
                ? myRecords.any((r) => _isRecordOverdueNow(r))
                : (myRecords.any((r) => _isRecordOverdueNow(r)) ||
                    delinquentRecords.isNotEmpty));

        return Scaffold(
          backgroundColor: palette.bgTint,
          body: LayoutBuilder(
            builder: (context, viewport) {
              final isDesktop =
                  viewport.maxWidth >= 960 && viewport.maxHeight >= 640;
              final outerPadding = EdgeInsets.fromLTRB(
                isDesktop ? 22 : 12,
                isDesktop ? 16 : 12,
                isDesktop ? 22 : 12,
                isDesktop ? 16 : 18,
              );

              final headerBar = Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  isDesktop ? 22 : 12,
                  isDesktop ? 14 : 10,
                  isDesktop ? 24 : 12,
                  isDesktop ? 14 : 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.96),
                  border: Border(
                    bottom: BorderSide(
                        color: palette.primary.withValues(alpha: 0.14)),
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 8,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isDesktop
                            ? (viewport.maxWidth * 0.45)
                            : viewport.maxWidth - 24,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: EdgeInsets.all(isDesktop ? 9 : 7),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [palette.primary, palette.secondary],
                              ),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(Icons.science,
                                color: Colors.white,
                                size: isDesktop ? 21 : 18),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'SENTINA',
                                      style: TextStyle(
                                          fontSize: isDesktop ? 19 : 16.5,
                                          fontWeight: FontWeight.w800),
                                    ),
                                    _buildBadgePill(
                                        user.role.toUpperCase(),
                                        palette.primary),
                                  ],
                                ),
                                Text(
                                  '${user.labName} • ${palette.label}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: isDesktop ? 13 : 12,
                                      color: Colors.grey.shade700,
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => _openCatalog(context, palette),
                          icon: const Icon(Icons.grid_view_rounded,
                              size: 16.5, color: Colors.white),
                          label: Text(
                            'Equipment',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: isDesktop ? 13.5 : 12.5),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: palette.primary,
                            padding: EdgeInsets.symmetric(
                                horizontal: isDesktop ? 14 : 10,
                                vertical: isDesktop ? 10 : 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        if (user.role == 'Lab Technician') ...[
                          OutlinedButton.icon(
                            onPressed: () => _openMemberDirectoryDialog(
                                context, user.labName, palette),
                            icon: Icon(Icons.people_alt_outlined,
                                size: 16.5, color: palette.primary),
                            label: Text('Member',
                                style: TextStyle(
                                    fontSize: isDesktop ? 13.5 : 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: palette.primary)),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                  color:
                                      palette.primary.withValues(alpha: 0.35)),
                              padding: EdgeInsets.symmetric(
                                  horizontal: isDesktop ? 13 : 10,
                                  vertical: isDesktop ? 10 : 8),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _openLabLogs(context),
                            icon: Icon(Icons.fact_check_outlined,
                                size: 16.5, color: palette.secondary),
                            label: Text('Audit & Delinquency',
                                style: TextStyle(
                                    fontSize: isDesktop ? 13.5 : 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: palette.secondary)),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                  color: palette.secondary
                                      .withValues(alpha: 0.35)),
                              padding: EdgeInsets.symmetric(
                                  horizontal: isDesktop ? 13 : 10,
                                  vertical: isDesktop ? 10 : 8),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ],
                        if (user.role != 'Lab Technician')
                          ElevatedButton.icon(
                            onPressed: () async {
                              await showDialog(
                                context: context,
                                builder: (_) => const ReturnDialog(),
                              );
                              _safeNotifyAndRefresh(syncServer: true);
                            },
                            icon: const Icon(Icons.assignment_return,
                                size: 16.5, color: Colors.white),
                            label: Text(
                              'Return',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: isDesktop ? 13.5 : 12.5),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green.shade700,
                              padding: EdgeInsets.symmetric(
                                  horizontal: isDesktop ? 14 : 10,
                                  vertical: isDesktop ? 10 : 8),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            IconButton(
                              tooltip: 'Notifications',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.notifications_outlined,
                                  color: palette.primary,
                                  size: isDesktop ? 23 : 21),
                              onPressed: () {
                                setState(() {
                                  _showNotifBubble = !_showNotifBubble;
                                });
                              },
                            ),
                            if (unreadNotifCount > 0)
                              Positioned(
                                right: 4,
                                top: 4,
                                child: CircleAvatar(
                                  radius: 7.5,
                                  backgroundColor: Colors.redAccent,
                                  child: Text(
                                    '$unreadNotifCount',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        IconButton(
                          tooltip: 'Settings',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.settings_outlined,
                              color: palette.primary,
                              size: isDesktop ? 23 : 21),
                          onPressed: () =>
                              _openSettingsDialog(context, user, palette),
                        ),
                        CircleAvatar(
                          radius: isDesktop ? 16.5 : 15.5,
                          backgroundColor:
                              palette.primary.withValues(alpha: 0.14),
                          child: Text(
                            user.initials,
                            style: TextStyle(
                                color: palette.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: isDesktop ? 12.5 : 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );

              final overdueBanner = hasOverdue
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      margin: EdgeInsets.only(bottom: isDesktop ? 14 : 12),
                      decoration: BoxDecoration(
                        color: Colors.red.shade100,
                        borderRadius: BorderRadius.circular(10),
                        border:
                            Border.all(color: Colors.red.shade600, width: 1.2),
                      ),
                      child: Text(
                        user.role == 'Student'
                            ? 'OVERDUE / DELINQUENT ALERT: You have passed your return deadline.'
                            : 'OVERDUE / DELINQUENT ALERT: ${delinquentRecords.length} past-deadline record(s) in ${user.labName}.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Colors.red.shade900,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5),
                      ),
                    )
                  : const SizedBox.shrink();

              Widget rolePortal = const SizedBox.shrink();
              if (user.role == 'Student') {
                rolePortal = _buildStudentPortal(
                  context,
                  user,
                  palette,
                  equipmentTypesCount,
                  availableEquipmentTypesCount,
                  availableUnits,
                  totalUnits,
                  myRecords,
                  myWaitlist,
                  brokenUnitsCount,
                  isDesktop: isDesktop,
                );
              } else if (user.role == 'Faculty') {
                rolePortal = _buildFacultyPortal(
                  context,
                  user,
                  palette,
                  equipmentTypesCount,
                  availableEquipmentTypesCount,
                  availableUnits,
                  totalUnits,
                  pendingWaivers,
                  studentsUnderProf,
                  myRecords,
                  brokenUnitsCount,
                  isDesktop: isDesktop,
                );
              } else if (user.role == 'Lab Technician') {
                rolePortal = _buildLabTechPortal(
                  context,
                  user,
                  palette,
                  labItems,
                  equipmentTypesCount,
                  availableEquipmentTypesCount,
                  availableUnits,
                  totalUnits,
                  labRecords,
                  labWaitlist,
                  delinquentRecords,
                  brokenUnitsCount,
                  isDesktop: isDesktop,
                );
              }

              return Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          palette.bgTint,
                          Colors.white,
                          palette.surfaceTint,
                        ],
                      ),
                    ),
                    child: isDesktop
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              headerBar,
                              Expanded(
                                child: Padding(
                                  padding: outerPadding,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (hasOverdue) overdueBanner,
                                      Expanded(child: rolePortal),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          )
                        : SingleChildScrollView(
                            physics: const ClampingScrollPhysics(),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                headerBar,
                                Padding(
                                  padding: outerPadding,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (hasOverdue) overdueBanner,
                                      rolePortal,
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  if (_showNotifBubble)
                    Positioned(
                      right: 14,
                      top: 58,
                      child: Material(
                        elevation: 10,
                        borderRadius: BorderRadius.circular(14),
                        color: Colors.white,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth:
                                (viewport.maxWidth - 28).clamp(240.0, 335.0),
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color:
                                      palette.primary.withValues(alpha: 0.25)),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Notifications',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15)),
                                    InkWell(
                                      onTap: () {
                                        setState(() => _showNotifBubble = false);
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  const NotificationsScreen()),
                                        );
                                      },
                                      child: Text('See all',
                                          style: TextStyle(
                                              color: palette.primary,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800)),
                                    ),
                                  ],
                                ),
                                const Divider(height: 12),
                                if (visibleNotifs.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8),
                                    child: Text('No notifications yet.',
                                        style: TextStyle(
                                            fontSize: 13.5,
                                            color: Colors.grey,
                                            fontWeight: FontWeight.w500)),
                                  )
                                else
                                  ...visibleNotifs.take(4).map((n) {
                                    n.isRead = true;
                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 7),
                                      padding: const EdgeInsets.all(9),
                                      decoration: BoxDecoration(
                                        color: palette.surfaceTint,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        n.message,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600),
                                      ),
                                    );
                                  }),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildStudentPortal(
    BuildContext context,
    AppUser user,
    _RoleThemePalette palette,
    int equipmentTypesCount,
    int availableEquipmentTypesCount,
    int availableUnits,
    int totalUnits,
    List<BorrowRecord> myRecords,
    List<WaitlistEntry> myWaitlist,
    int brokenUnitsCount, {
    required bool isDesktop,
  }) {
    final activeUnits = getUserActiveBorrowedUnits(user.userId);
    final remainingQuota = getRemainingOverallQuota(user.userId, overallCap: 8);
    final activeItems = myRecords
        .where((r) =>
            r.status != 'Waiver Declined' &&
            r.status != 'Returned' &&
            r.remainingToReturn > 0)
        .toList();
    final reservedCount =
        myRecords.where((r) => r.requestMode == 'Reserved').length;
    final quotaRatio = (activeUnits / 8).clamp(0.0, 1.0);
    final requestUpdates = _studentRequestUpdates(myRecords, myWaitlist);
    final dueUpdates = _studentDueUpdates(myRecords);
    final gap = isDesktop ? 16.0 : 12.0;

    final hero = _heroBanner(
      palette: palette,
      isDesktop: isDesktop,
      badge: 'STUDENT PORTAL • ${user.labName} • ${_labHoursFor(user.labName)}',
      title: 'Hi ${user.fullName}, Ready for Lab?',
      subtitle:
          'ID: ${user.userId} • Section: ${user.department ?? "Student"} • Quota: $activeUnits/8 ($remainingQuota left) • Max 3/item • Up to ${user.maxBorrowDays} days',
      actions: [
        ElevatedButton.icon(
          onPressed: remainingQuota > 0
              ? () async {
                  await showDialog(
                    context: context,
                    builder: (_) => const BorrowDialog(),
                  );
                  _safeNotifyAndRefresh(syncServer: true);
                }
              : null,
          icon: const Icon(Icons.add_circle_outline, size: 17.5),
          label: Text(
            remainingQuota > 0 ? 'Borrow / Reserve' : 'Quota Full (8/8)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
            style: TextStyle(
                fontWeight: FontWeight.w800, fontSize: isDesktop ? 13.5 : 13),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: palette.primary,
            padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 16 : 12, vertical: isDesktop ? 11 : 8),
          ),
        ),
      ],
    );

    final progress = _progressCard(
      palette: palette,
      isDesktop: isDesktop,
      title: 'My Borrowing Quota (Max 3/Item • Max 8 Total)',
      centerLabel: '$activeUnits / 8',
      subLabel: remainingQuota == 0
          ? 'Limit reached—return items to borrow more'
          : '$remainingQuota units remaining across all equipment',
      progress: quotaRatio,
      footerText:
          'Lab equipment ready: $availableEquipmentTypesCount/$equipmentTypesCount types ($availableUnits/$totalUnits units) • Broken qty: $brokenUnitsCount',
    );

    final metrics = _compactMetricsGrid(
      isDesktop: isDesktop,
      cards: [
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'My Borrowed Units',
          value: '$activeUnits / 8',
          subtitle: 'Max 3 per item',
        ),
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'My Active & Reserved',
          value: '${activeItems.length} / $reservedCount',
          subtitle: 'Notify queue: ${myWaitlist.length}',
        ),
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'Lab Ready Units',
          value: '$availableUnits / $totalUnits',
          subtitle: 'Broken/Damaged qty: $brokenUnitsCount',
        ),
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'Max Loan Window',
          value: '${user.maxBorrowDays} days',
          subtitle: 'Urgent or Reserved',
        ),
      ],
    );

    final notesCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Student Guide & Payment Waiver Steps',
      trailing: _buildBadgePill('Student Guide', palette.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bulletText(
              'Pick Urgent for right-now borrowing or Reserved with a calendar date (Max 3/item, 8 total).',
              palette.primary,
              isDesktop: isDesktop),
          _bulletText(
              'If an item shows "Requires payment", tap "Send Waiver to Prof" beside it to confirm your payment pledge.',
              palette.secondary,
              isDesktop: isDesktop),
          _bulletText(
              'Once acknowledged by your professor, update to "Payment Confirmed" so your professor can confirm and send to Lab Tech.',
              palette.primary,
              isDesktop: isDesktop),
        ],
      ),
    );

    final updatesCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'My Request & Due Updates',
      trailing: _buildBadgePill(
          '${requestUpdates.length + dueUpdates.length} items',
          palette.secondary),
      child: _studentTabbedUpdates(
        palette: palette,
        requestUpdates: requestUpdates,
        dueUpdates: dueUpdates,
        isDesktop: isDesktop,
      ),
    );

    final activeCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'My Active Borrowed & Reserved Items',
      trailing:
          _buildBadgePill('${activeItems.length} active', palette.primary),
      child: _recordsCompactList(
        context: context,
        user: user,
        palette: palette,
        emptyText: 'No active borrowed or reserved items.',
        records: activeItems,
        isDesktop: isDesktop,
      ),
    );

    final historyCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Lab Taken & Borrowing History',
      trailing: _buildBadgePill('${myRecords.length} total', palette.primary),
      child: _recordsCompactList(
        context: context,
        user: user,
        palette: palette,
        emptyText: 'No borrowing records yet.',
        records: myRecords,
        isDesktop: isDesktop,
      ),
    );

    if (isDesktop) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: hero),
                SizedBox(width: gap),
                Expanded(child: progress),
              ],
            ),
          ),
          SizedBox(height: gap),
          metrics,
          SizedBox(height: gap),
          Expanded(
            flex: 4,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: notesCard),
                SizedBox(width: gap),
                Expanded(child: updatesCard),
              ],
            ),
          ),
          SizedBox(height: gap),
          Expanded(flex: 3, child: activeCard),
          SizedBox(height: gap),
          Expanded(flex: 3, child: historyCard),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _twoColumnOrStack(left: hero, right: progress),
        const SizedBox(height: 12),
        metrics,
        const SizedBox(height: 12),
        _twoColumnOrStack(left: notesCard, right: updatesCard),
        const SizedBox(height: 12),
        activeCard,
        const SizedBox(height: 12),
        historyCard,
      ],
    );
  }

  Widget _studentTabbedUpdates({
    required _RoleThemePalette palette,
    required List<String> requestUpdates,
    required List<String> dueUpdates,
    required bool isDesktop,
  }) {
    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: palette.primary,
            unselectedLabelColor: Colors.grey.shade600,
            indicatorColor: palette.primary,
            labelStyle: TextStyle(
                fontSize: isDesktop ? 13.5 : 13, fontWeight: FontWeight.w800),
            unselectedLabelStyle: TextStyle(
                fontSize: isDesktop ? 13.5 : 13, fontWeight: FontWeight.w600),
            tabs: [
              Tab(text: 'Your Requests (${requestUpdates.length})'),
              Tab(text: 'Your Due Items (${dueUpdates.length})'),
            ],
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: isDesktop ? 150 : 140),
            child: TabBarView(
              children: [
                SingleChildScrollView(
                  child: _studentUpdatesList(requestUpdates,
                      emptyMessage: 'No request updates yet.',
                      isDesktop: isDesktop),
                ),
                SingleChildScrollView(
                  child: _studentUpdatesList(dueUpdates,
                      emptyMessage: 'No active due items.',
                      isDesktop: isDesktop),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFacultyPortal(
    BuildContext context,
    AppUser user,
    _RoleThemePalette palette,
    int equipmentTypesCount,
    int availableEquipmentTypesCount,
    int availableUnits,
    int totalUnits,
    List<BorrowRecord> pendingWaivers,
    List<BorrowRecord> studentsUnderProf,
    List<BorrowRecord> myRecords,
    int brokenUnitsCount, {
    required bool isDesktop,
  }) {
    final myActiveUnits = getUserActiveBorrowedUnits(user.userId);
    final overdueUnderProf =
        studentsUnderProf.where((r) => _isRecordOverdueNow(r)).length;
    final approvedCount =
        studentsUnderProf.where((r) => r.waiverStatus == 'Approved').length;
    final approvalRate = studentsUnderProf.isEmpty
        ? 1.0
        : (approvedCount / studentsUnderProf.length).clamp(0.0, 1.0);

    final paymentWaiversUnderProf = studentsUnderProf
        .where((r) =>
            r.status == 'Requires payment' ||
            r.paymentWaiverStatus != 'None')
        .toList();

    final facultyActivityUpdates = globalAuditLogs
        .where((l) =>
            l.labName == user.labName &&
            l.actionType != 'SIGNUP' &&
            !l.summary.toLowerCase().contains('registered in'))
        .take(6)
        .toList();
    final gap = isDesktop ? 16.0 : 12.0;

    final hero = _heroBanner(
      palette: palette,
      isDesktop: isDesktop,
      badge: 'FACULTY PORTAL • ${user.labName} • Authorization & Class Hub',
      title: 'Prof. ${user.fullName} — Faculty Desk',
      subtitle:
          'Dept: ${user.department ?? "Faculty"} • Quota: $myActiveUnits/8 total (Max 3/item) • Payment Waivers: ${paymentWaiversUnderProf.length}',
      actions: [
        ElevatedButton.icon(
          onPressed: () =>
              _openFacultyBorrowWaiverDialog(context, user, palette),
          icon: const Icon(Icons.fact_check_outlined, size: 17.5),
          label: Text('Borrow Waiver / Request',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: isDesktop ? 13.5 : 13)),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: palette.primary,
            padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 16 : 12, vertical: isDesktop ? 11 : 8),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () {
            unawaited(_refreshFromSupabase());
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text('Refreshing records from Supabase...')),
            );
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: Colors.white70),
            padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 14 : 11, vertical: isDesktop ? 11 : 8),
          ),
          icon: const Icon(Icons.refresh, size: 16.5),
          label: Text('Refresh',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: isDesktop ? 13.5 : 13)),
        ),
      ],
    );

    final progress = _progressCard(
      palette: palette,
      isDesktop: isDesktop,
      title: 'Class Waiver Authorization Rate',
      centerLabel: '${(approvalRate * 100).round()}%',
      subLabel:
          '$approvedCount approved of ${studentsUnderProf.length} student requests',
      progress: approvalRate,
      footerText:
          'Total units: $availableUnits/$totalUnits • Broken/Damaged qty: $brokenUnitsCount • Overdue: $overdueUnderProf',
    );

    final metrics = _compactMetricsGrid(
      isDesktop: isDesktop,
      cards: [
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'Pending Waivers',
          value: '${pendingWaivers.length}',
          subtitle: 'Needs approval',
        ),
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'Payment Waivers',
          value: '${paymentWaiversUnderProf.length}',
          subtitle: 'Acknowledge & Confirm',
        ),
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'Students Under Me',
          value: '${studentsUnderProf.length}',
          subtitle: '$overdueUnderProf overdue',
        ),
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'Faculty Quota',
          value: '$myActiveUnits / 8',
          subtitle: 'Max 3/item • 14d max',
        ),
      ],
    );

    final paymentWaiverDeskCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Broken Item Payment Waiver Authorization',
      trailing: _buildBadgePill(
          '${paymentWaiversUnderProf.length} waivers', palette.primary),
      child: paymentWaiversUnderProf.isEmpty
          ? Text('No broken-item payment waivers under your name.',
              style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: isDesktop ? 14 : 13.5,
                  fontWeight: FontWeight.w500))
          : Column(
              children: paymentWaiversUnderProf.map((rec) {
                final canAcknowledge =
                    rec.paymentWaiverStatus == 'Sent to Prof' ||
                        rec.paymentWaiverStatus == 'None';
                final canConfirmToLabTech =
                    rec.paymentWaiverStatus == 'Student Payment Confirmed';

                Widget actionWidget;
                if (canAcknowledge) {
                  actionWidget = OutlinedButton(
                    onPressed: () =>
                        _acknowledgeWaiverByProfessor(context, rec, user),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.primary,
                      side: BorderSide(color: palette.primary),
                    ),
                    child: const Text('Acknowledge Waiver',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w800)),
                  );
                } else if (canConfirmToLabTech) {
                  actionWidget = ElevatedButton(
                    onPressed: () =>
                        _confirmAndSendWaiverToLabTech(context, rec, user),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: palette.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Confirm & Send to Lab Tech',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w800)),
                  );
                } else {
                  actionWidget = _buildBadgePill(
                      rec.paymentWaiverStatus, palette.secondary);
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.surfaceTint,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                        color: palette.primary.withValues(alpha: 0.25)),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${rec.borrowerName} • ${rec.quantity}x ${rec.equipmentName} (${rec.modelCode})',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 13.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Stage: ${rec.paymentWaiverStatus}${rec.paymentNote != null ? " • ${rec.paymentNote}" : ""}',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade800,
                                  fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      actionWidget,
                    ],
                  ),
                );
              }).toList(),
            ),
    );

    final studentsCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Students Under My Name',
      trailing: _buildBadgePill(
          '${studentsUnderProf.length} records', palette.primary),
      child: _recordsCompactList(
        context: context,
        user: user,
        palette: palette,
        emptyText: 'No student records under your name yet.',
        records: studentsUnderProf,
        isDesktop: isDesktop,
      ),
    );

    final recentUpdatesCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Borrow & Waiver Updates',
      trailing: _buildBadgePill(
          '${facultyActivityUpdates.length} latest', palette.secondary),
      child: _recentUpdatesList(facultyActivityUpdates, isDesktop: isDesktop),
    );

    final pendingWaiversContent = pendingWaivers.isEmpty
        ? Align(
            alignment: Alignment.topLeft,
            child: Text('No pending waivers.',
                style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: isDesktop ? 14 : 13.5,
                    fontWeight: FontWeight.w500)),
          )
        : Column(
            children: pendingWaivers.map((rec) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: palette.surfaceTint,
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: palette.primary.withValues(alpha: 0.2)),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Row(
                        children: [
                          _buildEquipmentPhoto(
                            getEquipmentImagePath(rec.equipmentId),
                            width: 60,
                            height: 60,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${rec.borrowerName} (${rec.borrowerId}) • ${rec.quantity}x ${rec.equipmentName}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14),
                                ),
                                Text(
                                  '${rec.requestMode} • Borrowed ${formatShortDate(rec.borrowDate)} • Due ${formatShortDate(rec.dueDate)} • ${rec.purpose}',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: Colors.grey.shade700,
                                      fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () =>
                          _openFacultyWaiverReviewDialog(context, rec, palette),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Review',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          softWrap: false,
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              );
            }).toList(),
          );

    final pendingWaiversCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Pending Student Waiver Requests',
      trailing: _buildBadgePill(
          '${pendingWaivers.length} pending', _statusBadgeColor('Pending')),
      child: pendingWaiversContent,
    );

    final myFacultyRecordsCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'My Faculty Borrowing Records',
      trailing:
          _buildBadgePill('${myRecords.length} records', palette.secondary),
      child: _recordsCompactList(
        context: context,
        user: user,
        palette: palette,
        emptyText: 'No faculty borrowing records yet.',
        records: myRecords,
        isDesktop: isDesktop,
      ),
    );

    if (isDesktop) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: hero),
                SizedBox(width: gap),
                Expanded(child: progress),
              ],
            ),
          ),
          SizedBox(height: gap),
          metrics,
          SizedBox(height: gap),
          Expanded(
            flex: 3,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: paymentWaiverDeskCard),
                SizedBox(width: gap),
                Expanded(child: studentsCard),
              ],
            ),
          ),
          SizedBox(height: gap),
          Expanded(
            flex: 6,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: recentUpdatesCard),
                SizedBox(width: gap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: pendingWaiversCard),
                      SizedBox(height: gap),
                      Expanded(child: myFacultyRecordsCard),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _twoColumnOrStack(left: hero, right: progress),
        const SizedBox(height: 12),
        metrics,
        const SizedBox(height: 12),
        paymentWaiverDeskCard,
        const SizedBox(height: 12),
        _twoColumnOrStack(left: studentsCard, right: recentUpdatesCard),
        const SizedBox(height: 12),
        pendingWaiversCard,
        const SizedBox(height: 12),
        myFacultyRecordsCard,
      ],
    );
  }

  Widget _buildLabTechPortal(
    BuildContext context,
    AppUser user,
    _RoleThemePalette palette,
    List<Equipment> labItems,
    int equipmentTypesCount,
    int availableEquipmentTypesCount,
    int availableUnits,
    int totalUnits,
    List<BorrowRecord> labRecords,
    List<WaitlistEntry> labWaitlist,
    List<BorrowRecord> delinquentRecords,
    int brokenUnitsCount, {
    required bool isDesktop,
  }) {
    final awaitingPermit = labRecords
        .where((r) =>
            r.waiverStatus != 'Pending Prof Waiver' &&
            r.status != 'Waiver Declined' &&
            !r.labPermitted &&
            r.remainingToReturn > 0)
        .toList();

    final outForReturnInspection = labRecords
        .where((r) =>
            r.status != 'Returned' &&
            r.status != 'Waiver Declined' &&
            r.labPermitted &&
            (r.remainingToReturn > 0 ||
                r.status == 'Requires payment' ||
                r.status == 'Pending Final Return Check'))
        .toList();

    final sentWaiversForTech = labRecords
        .where((r) => r.paymentWaiverStatus == 'Sent to Lab Tech')
        .toList();

    final toBeCheckedCount =
        outForReturnInspection.where(_isReturnOnHoldOrPendingCheck).length;

    final recentUpdates = globalAuditLogs
        .where((l) => l.labName == user.labName)
        .take(5)
        .toList();

    final unitRatio =
        totalUnits == 0 ? 0.0 : (availableUnits / totalUnits).clamp(0.0, 1.0);
    final gap = isDesktop ? 16.0 : 12.0;

    final filteredSummaryRecords = labRecords.where((r) {
      switch (_techFilterTab) {
        case 'Permit':
          return !r.labPermitted && r.status != 'Waiver Declined';
        case 'On Hold':
          return _isReturnOnHoldOrPendingCheck(r);
        case 'Payments':
          return r.status == 'Requires payment' ||
              r.paymentWaiverStatus != 'None';
        case 'Delinquent':
          return _isRecordOverdueNow(r);
        default:
          return true;
      }
    }).toList();

    final hero = _heroBanner(
      palette: palette,
      isDesktop: isDesktop,
      badge:
          'LAB TECH OPERATIONS • ${user.labName} • ${_labHoursFor(user.labName)}',
      title: '${user.fullName} — Lab Operations Console',
      subtitle:
          'Units: $availableUnits/$totalUnits ($availableEquipmentTypesCount/$equipmentTypesCount types) • Permit: ${awaitingPermit.length} • On Hold/Check: $toBeCheckedCount • Prof Waivers: ${sentWaiversForTech.length} • Delinquent: ${delinquentRecords.length}',
      actions: [
        ElevatedButton.icon(
          onPressed: () => _openCatalog(context, palette),
          icon: const Icon(Icons.grid_view_rounded, size: 17.5),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: palette.primary,
            padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 16 : 12, vertical: isDesktop ? 11 : 8),
          ),
          label: Text('Browse Equipment',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: isDesktop ? 13.5 : 13)),
        ),
        OutlinedButton.icon(
          onPressed: () =>
              _openMemberDirectoryDialog(context, user.labName, palette),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: Colors.white70),
            padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 15 : 12, vertical: isDesktop ? 11 : 8),
          ),
          icon: const Icon(Icons.people_alt_outlined, size: 16.5),
          label: Text('Members',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: isDesktop ? 13.5 : 13)),
        ),
      ],
    );

    final progress = _progressCard(
      palette: palette,
      isDesktop: isDesktop,
      title: 'Lab Total Units Availability',
      centerLabel: '$availableUnits / $totalUnits',
      subLabel:
          '$availableEquipmentTypesCount/$equipmentTypesCount equipment types ready (${(unitRatio * 100).round()}% units)',
      progress: unitRatio,
      footerText:
          'Broken/Damaged qty: $brokenUnitsCount • On hold/Check: $toBeCheckedCount • Confirmed Waivers: ${sentWaiversForTech.length}',
    );

    final metrics = _compactMetricsGrid(
      isDesktop: isDesktop,
      cards: [
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'Total Units',
          value: '$availableUnits / $totalUnits',
          subtitle:
              '$availableEquipmentTypesCount/$equipmentTypesCount types ready',
        ),
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'Permit Queue',
          value: '${awaitingPermit.length}',
          subtitle: '${outForReturnInspection.length} active out',
        ),
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'Confirmed Waivers',
          value: '${sentWaiversForTech.length}',
          subtitle: 'Ready for status update',
        ),
        _metricBox(
          palette: palette,
          isDesktop: isDesktop,
          title: 'On Hold / Broken',
          value: '$toBeCheckedCount / $brokenUnitsCount',
          subtitle: 'Delinquent: ${delinquentRecords.length}',
        ),
      ],
    );

    final confirmedWaiversCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Confirmed Payment Waivers (From Professors)',
      trailing: _buildBadgePill(
          '${sentWaiversForTech.length} ready', palette.primary),
      child: sentWaiversForTech.isEmpty
          ? Text(
              'No teacher-confirmed payment waivers awaiting status update yet.',
              style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: isDesktop ? 14 : 13.5,
                  fontWeight: FontWeight.w500))
          : Column(
              children: sentWaiversForTech.map((rec) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.surfaceTint,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                        color: palette.primary.withValues(alpha: 0.25)),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${rec.borrowerName} • ${rec.quantity}x ${rec.equipmentName} (${rec.modelCode})',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 13.5),
                            ),
                            Text(
                              'Confirmed by Prof. ${rec.professorConfirmedBy ?? rec.professorName ?? "Faculty"} • "${rec.paymentNote ?? ""}"',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade800,
                                  fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () => _openLabTechWaiverActionDialog(
                            context, rec, user, palette),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: palette.primary,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Update Status',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            style: TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );

    final notesCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'All Lab Updates & Operations Notes',
      trailing:
          _buildBadgePill('${recentUpdates.length} latest', palette.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bulletText(
              'Payment waivers arrive here only after the student updates to "Payment Confirmed" and the professor clicks "Confirm".',
              palette.secondary,
              isDesktop: isDesktop),
          const SizedBox(height: 6),
          _recentUpdatesList(recentUpdates, isDesktop: isDesktop),
        ],
      ),
    );

    final conditionList = Column(
      children: labItems.map((eq) {
        final availChoice = _availabilityChoiceValue(eq);
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildEquipmentPhoto(eq.imagePath,
                        width: 42, height: 42, pad: 3),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${eq.name} (${eq.availableStock}/${eq.totalStock})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: isDesktop ? 13.5 : 13,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DropdownButton<String>(
                    value: eq.conditionStatus,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    style: TextStyle(
                      fontSize: isDesktop ? 12.5 : 12,
                      fontWeight: FontWeight.w800,
                      color: eq.isBroken
                          ? Colors.redAccent
                          : Colors.teal.shade800,
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: 'Good / Ready', child: Text('Good / Ready')),
                      DropdownMenuItem(
                          value: 'Needs Cleaning',
                          child: Text('Needs Cleaning')),
                      DropdownMenuItem(
                          value: 'Broken / Damaged',
                          child: Text('Broken / Damaged')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        _handleConditionSelection(
                            context, eq, user, val, palette);
                      }
                    },
                  ),
                  DropdownButton<String>(
                    value: availChoice,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    style: TextStyle(
                      fontSize: isDesktop ? 12.5 : 12,
                      fontWeight: FontWeight.w800,
                      color: availChoice == 'Available'
                          ? Colors.green.shade700
                          : Colors.grey.shade700,
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: 'Available', child: Text('Available')),
                      DropdownMenuItem(
                          value: 'Unavailable', child: Text('Unavailable')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        _setAvailabilityOverride(context, eq, user, val);
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );

    final conditionCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Equipment Condition & Stock Editor',
      trailing:
          _buildBadgePill('Live Stock Control', Colors.teal.shade700),
      child: conditionList,
    );

    final permitCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Requests Awaiting Permit',
      trailing: _buildBadgePill(
          '${awaitingPermit.length} pending', _statusBadgeColor('Pending')),
      child: awaitingPermit.isEmpty
          ? Text('No pending permit requests.',
              style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: isDesktop ? 14 : 13.5,
                  fontWeight: FontWeight.w500))
          : Column(
              children: awaitingPermit
                  .map((rec) => _techDetailedCard(
                        palette: palette,
                        rec: rec,
                        trailing: ElevatedButton(
                          onPressed: () => _openPermitWaiverDialog(
                              context, rec, user, palette),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: palette.primary),
                          child: const Text('Review & Approve',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ))
                  .toList(),
            ),
    );

    final returnCheckCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Return Waiver & Condition Check',
      trailing: _buildBadgePill(
        toBeCheckedCount > 0
            ? '$toBeCheckedCount on hold'
            : '${outForReturnInspection.length} active',
        toBeCheckedCount > 0
            ? Colors.deepOrange.shade700
            : _statusBadgeColor('Borrowed'),
      ),
      child: outForReturnInspection.isEmpty
          ? Text('No active items currently out.',
              style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: isDesktop ? 14 : 13.5,
                  fontWeight: FontWeight.w500))
          : Column(
              children: outForReturnInspection.map((rec) {
                final needsCheck = _isReturnOnHoldOrPendingCheck(rec);
                final readyToFinalize =
                    rec.status == 'Pending Final Return Check' ||
                        rec.paymentWaiverStatus == 'Sent to Lab Tech';
                return _techDetailedCard(
                  palette: palette,
                  rec: rec,
                  trailing: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (readyToFinalize)
                        ElevatedButton(
                          onPressed: () => _openLabTechWaiverActionDialog(
                              context, rec, user, palette),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                          ),
                          child: const Text(
                            'Update Status',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            style: TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w800),
                          ),
                        )
                      else
                        OutlinedButton(
                          onPressed: () => _openReturnWaiverReviewDialog(
                              context, rec, user, palette),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: needsCheck
                                ? Colors.deepOrange.shade700
                                : palette.primary,
                            side: BorderSide(
                              color: needsCheck
                                  ? Colors.deepOrange.shade400
                                  : palette.primary.withValues(alpha: 0.45),
                            ),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                          ),
                          child: const Text(
                            'Inspect',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            softWrap: false,
                            style: TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );

    final summaryCard = _panelCard(
      palette: palette,
      isDesktop: isDesktop,
      fillHeight: isDesktop,
      title: 'Lab Records Matrix ($_techFilterTab)',
      trailing: _buildBadgePill(
          '${filteredSummaryRecords.length} records', palette.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['All', 'Permit', 'On Hold', 'Payments', 'Delinquent']
                  .map((tab) {
                final active = _techFilterTab == tab;
                return Padding(
                  padding: const EdgeInsets.only(right: 6, bottom: 8),
                  child: ChoiceChip(
                    label: Text(tab,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: active ? Colors.white : Colors.black87)),
                    selected: active,
                    selectedColor: palette.primary,
                    onSelected: (_) => setState(() => _techFilterTab = tab),
                  ),
                );
              }).toList(),
            ),
          ),
          _recordsCompactList(
            context: context,
            user: user,
            palette: palette,
            emptyText: 'No records match "$_techFilterTab".',
            records: filteredSummaryRecords,
            isDesktop: isDesktop,
          ),
        ],
      ),
    );

    if (isDesktop) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: hero),
                SizedBox(width: gap),
                Expanded(child: progress),
              ],
            ),
          ),
          SizedBox(height: gap),
          metrics,
          SizedBox(height: gap),
          Expanded(
            flex: 4,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: confirmedWaiversCard),
                SizedBox(width: gap),
                Expanded(child: notesCard),
              ],
            ),
          ),
          SizedBox(height: gap),
          Expanded(
            flex: 4,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: permitCard),
                SizedBox(width: gap),
                Expanded(child: returnCheckCard),
              ],
            ),
          ),
          SizedBox(height: gap),
          Expanded(
            flex: 4,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: conditionCard),
                SizedBox(width: gap),
                Expanded(child: summaryCard),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _twoColumnOrStack(left: hero, right: progress),
        const SizedBox(height: 12),
        metrics,
        const SizedBox(height: 12),
        confirmedWaiversCard,
        const SizedBox(height: 12),
        _twoColumnOrStack(left: notesCard, right: conditionCard),
        const SizedBox(height: 12),
        _twoColumnOrStack(left: permitCard, right: returnCheckCard),
        const SizedBox(height: 12),
        summaryCard,
      ],
    );
  }

  Widget _bulletText(String text, Color color, {bool isDesktop = false}) {
    return Padding(
      padding: EdgeInsets.only(bottom: isDesktop ? 8 : 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: EdgeInsets.only(top: isDesktop ? 7.5 : 6.5),
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 9),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      fontSize: isDesktop ? 14 : 13,
                      fontWeight: FontWeight.w500,
                      height: 1.38))),
        ],
      ),
    );
  }

  Widget _studentUpdatesList(
    List<String> updates, {
    String emptyMessage =
        'No personal request or due-date updates yet. Borrow or reserve an item to track status here.',
    bool isDesktop = false,
  }) {
    if (updates.isEmpty) {
      return Text(emptyMessage,
          style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: isDesktop ? 14 : 13,
              fontWeight: FontWeight.w500));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: updates
          .map((item) => Padding(
                padding: EdgeInsets.only(bottom: isDesktop ? 7 : 5),
                child: Text(
                  '• $item',
                  style: TextStyle(
                      fontSize: isDesktop ? 14 : 13,
                      fontWeight: FontWeight.w600,
                      height: 1.38),
                ),
              ))
          .toList(),
    );
  }

  Widget _recentUpdatesList(List<AuditLogEntry> logs,
      {bool isDesktop = false}) {
    if (logs.isEmpty) {
      return Text('No recent updates yet.',
          style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: isDesktop ? 14 : 13,
              fontWeight: FontWeight.w500));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: logs
          .map((l) => Padding(
                padding: EdgeInsets.only(bottom: isDesktop ? 7 : 6),
                child: Text(
                  '• ${_cleanLogSummary(l)}',
                  style: TextStyle(
                      fontSize: isDesktop ? 14 : 13,
                      fontWeight: FontWeight.w600,
                      height: 1.38),
                ),
              ))
          .toList(),
    );
  }

  Widget _techDetailedCard({
    required _RoleThemePalette palette,
    required BorrowRecord rec,
    required Widget trailing,
  }) {
    final toBeChecked = _isReturnOnHoldOrPendingCheck(rec);
    final overdue = _isRecordOverdueNow(rec);
    final badgeText =
        toBeChecked ? rec.status : (overdue ? 'Delinquent' : rec.status);
    final badgeCol = toBeChecked
        ? Colors.deepOrange.shade700
        : (overdue ? Colors.red.shade700 : _statusBadgeColor(rec.status));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: toBeChecked
            ? Colors.orange.shade50
            : (overdue ? Colors.red.shade50 : Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: toBeChecked
                ? Colors.deepOrange.shade400
                : (overdue
                    ? Colors.red.shade500
                    : palette.primary.withValues(alpha: 0.16))),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildEquipmentPhoto(
                  getEquipmentImagePath(rec.equipmentId),
                  width: 60,
                  height: 60,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${rec.borrowerName} (${rec.borrowerRole}) • ${rec.quantity}x ${rec.equipmentName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: toBeChecked
                                ? Colors.deepOrange.shade900
                                : (overdue
                                    ? Colors.red.shade900
                                    : Colors.black87)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${rec.requestMode} • Borrowed ${formatShortDate(rec.borrowDate)} • Due ${formatShortDate(rec.dueDate)} • ${rec.purpose}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: toBeChecked
                                ? Colors.deepOrange.shade800
                                : (overdue
                                    ? Colors.red.shade800
                                    : Colors.grey.shade700)),
                      ),
                      if (rec.techNote != null && rec.techNote!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Lab Technician Note: ${rec.techNote}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Colors.red.shade800),
                        ),
                      ],
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          _buildBadgePill(badgeText, badgeCol),
                          _modeBadgePill(rec.requestMode),
                          _buildBadgePill(
                              rec.conditionDisplay, Colors.teal.shade700),
                          if (rec.paymentWaiverStatus != 'None')
                            _buildBadgePill(
                                'Waiver: ${rec.paymentWaiverStatus}',
                                palette.primary),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }

  Widget _recordsCompactList({
    required BuildContext context,
    required AppUser user,
    required _RoleThemePalette palette,
    required String emptyText,
    required List<BorrowRecord> records,
    bool isDesktop = false,
  }) {
    if (records.isEmpty) {
      return Text(emptyText,
          style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: isDesktop ? 14 : 13.5,
              fontWeight: FontWeight.w500));
    }

    return Column(
      children: records.map((r) {
        final toBeChecked = _isReturnOnHoldOrPendingCheck(r);
        final overdue = _isRecordOverdueNow(r);
        final badgeText =
            toBeChecked ? r.status : (overdue ? 'Delinquent' : r.status);
        final badgeCol = toBeChecked
            ? Colors.deepOrange.shade700
            : (overdue ? Colors.red.shade700 : _statusBadgeColor(badgeText));
        final noteSuffix = (r.techNote != null && r.techNote!.isNotEmpty)
            ? ' • Lab Technician Note: ${r.techNote}'
            : '';
        final waiverSuffix = r.paymentWaiverStatus != 'None'
            ? ' • Waiver: ${r.paymentWaiverStatus}'
            : '';

        Widget? actionBtn;
        if (user.role == 'Student' && r.status == 'Requires payment') {
          final isProfAck = r.paymentWaiverStatus == 'Prof Acknowledged';
          final isAlreadyConfirmed =
              r.paymentWaiverStatus == 'Student Payment Confirmed' ||
                  r.paymentWaiverStatus == 'Sent to Lab Tech';
          actionBtn = ElevatedButton(
            onPressed: () => _openStudentPaymentWaiverModal(
              context,
              r,
              user,
              palette,
              forcePaymentConfirmed: isProfAck || isAlreadyConfirmed,
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            child: Text(
              isProfAck ? 'Payment Confirmed' : 'Send Waiver to Prof',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          );
        } else if (user.role == 'Faculty' &&
            (r.status == 'Requires payment' ||
                r.paymentWaiverStatus != 'None')) {
          if (r.paymentWaiverStatus == 'Sent to Prof' ||
              r.paymentWaiverStatus == 'None') {
            actionBtn = OutlinedButton(
              onPressed: () => _acknowledgeWaiverByProfessor(context, r, user),
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.primary,
                side: BorderSide(color: palette.primary),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              child: const Text('Acknowledge',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            );
          } else if (r.paymentWaiverStatus == 'Student Payment Confirmed') {
            actionBtn = ElevatedButton(
              onPressed: () => _confirmAndSendWaiverToLabTech(context, r, user),
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              child: const Text('Confirm',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            );
          }
        } else if (user.role == 'Lab Technician' &&
            (r.status == 'Pending Final Return Check' ||
                r.paymentWaiverStatus == 'Sent to Lab Tech')) {
          actionBtn = ElevatedButton(
            onPressed: () =>
                _openLabTechWaiverActionDialog(context, r, user, palette),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            child: const Text('Update Status',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          );
        }

        return _rowItem(
          title:
              '${r.borrowerName} • ${r.quantity}x ${r.equipmentName} (${r.requestMode})',
          subtitle:
              'Borrowed ${formatShortDate(r.borrowDate)} • Due ${formatShortDate(r.dueDate)} • Cond: ${r.conditionDisplay}$waiverSuffix$noteSuffix',
          badgeText: badgeText,
          badgeColor: badgeCol,
          trailingAction: actionBtn,
          isOverdue: overdue || toBeChecked,
          isDesktop: isDesktop,
        );
      }).toList(),
    );
  }

  Widget _rowItem({
    required String title,
    required String subtitle,
    required String badgeText,
    required Color badgeColor,
    Widget? trailingAction,
    bool isOverdue = false,
    bool isDesktop = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.symmetric(
          horizontal: isDesktop ? 13 : 11, vertical: isDesktop ? 10 : 9),
      decoration: BoxDecoration(
        color: isOverdue ? Colors.red.shade50 : const Color(0xFFFAFBFD),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
            color: isOverdue ? Colors.red.shade400 : Colors.grey.shade200),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: isDesktop ? 14 : 13.5,
                        color:
                            isOverdue ? Colors.red.shade900 : Colors.black87)),
                const SizedBox(height: 2),
                Text(subtitle,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: isDesktop ? 12.5 : 12,
                        fontWeight: FontWeight.w500,
                        color: isOverdue
                            ? Colors.red.shade800
                            : Colors.grey.shade700)),
              ],
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ?trailingAction,
              _buildBadgePill(badgeText, badgeColor),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroBanner({
    required _RoleThemePalette palette,
    required String badge,
    required String title,
    required String subtitle,
    required List<Widget> actions,
    bool isDesktop = false,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 22 : 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.primary, palette.secondary],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11.5, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(badge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: Colors.white,
                    fontSize: isDesktop ? 12.5 : 11.5,
                    fontWeight: FontWeight.w700)),
          ),
          SizedBox(height: isDesktop ? 10 : 8),
          Text(title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Colors.white,
                  fontSize: isDesktop ? 24.5 : 20,
                  fontWeight: FontWeight.w800)),
          SizedBox(height: isDesktop ? 6 : 4),
          Text(subtitle,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.96),
                  fontSize: isDesktop ? 14 : 13,
                  fontWeight: FontWeight.w500)),
          if (actions.isNotEmpty) ...[
            SizedBox(height: isDesktop ? 14 : 12),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }

  Widget _progressCard({
    required _RoleThemePalette palette,
    required String title,
    required String centerLabel,
    required String subLabel,
    required double progress,
    required String footerText,
    bool isDesktop = false,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 22 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.primary.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: isDesktop ? 17 : 15,
                  fontWeight: FontWeight.w800)),
          SizedBox(height: isDesktop ? 12 : 10),
          Row(
            children: [
              Text(centerLabel,
                  style: TextStyle(
                      fontSize: isDesktop ? 32 : 25.5,
                      fontWeight: FontWeight.w800,
                      color: palette.primary)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(subLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: isDesktop ? 14 : 13,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: isDesktop ? 11 : 9,
                        backgroundColor: palette.primary.withValues(alpha: 0.12),
                        valueColor:
                            AlwaysStoppedAnimation<Color>(palette.secondary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: isDesktop ? 12 : 10),
          Text(footerText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: isDesktop ? 13 : 12.5,
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _compactMetricsGrid({
    required List<Widget> cards,
    bool isDesktop = false,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 560 ? 2 : 4;
        final spacing = isDesktop ? 16.0 : 10.0;
        final itemWidth =
            (constraints.maxWidth - (spacing * (columns - 1))) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards
              .map((card) => SizedBox(
                    width: itemWidth > 0 ? itemWidth : constraints.maxWidth,
                    child: card,
                  ))
              .toList(),
        );
      },
    );
  }

  Widget _metricBox({
    required _RoleThemePalette palette,
    required String title,
    required String value,
    required String subtitle,
    bool isDesktop = false,
  }) {
    return Container(
      padding: EdgeInsets.all(isDesktop ? 17 : 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.primary.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Colors.grey.shade700,
                  fontSize: isDesktop ? 13.5 : 12,
                  fontWeight: FontWeight.w700)),
          SizedBox(height: isDesktop ? 5 : 3),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: isDesktop ? 24.5 : 19.5,
                  fontWeight: FontWeight.w800,
                  color: palette.primary)),
          SizedBox(height: isDesktop ? 4 : 2),
          Text(subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: isDesktop ? 12.5 : 11.5,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _panelCard({
    required _RoleThemePalette palette,
    required String title,
    required Widget child,
    Widget? trailing,
    bool isDesktop = false,
    bool fillHeight = false,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 19 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.primary.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: fillHeight ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: isDesktop ? 17 : 15,
                      fontWeight: FontWeight.w800)),
              ?trailing,
            ],
          ),
          SizedBox(height: isDesktop ? 11 : 8),
          if (fillHeight)
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: child,
              ),
            )
          else
            child,
        ],
      ),
    );
  }

  Widget _twoColumnOrStack({
    required Widget left,
    required Widget right,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 820) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              const SizedBox(height: 12),
              right,
            ],
          );
        }

        const gap = 14.0;
        final halfWidth = (constraints.maxWidth - gap) / 2;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: halfWidth, child: left),
            const SizedBox(width: gap),
            SizedBox(width: halfWidth, child: right),
          ],
        );
      },
    );
  }
}

class _EquipmentCatalogScreen extends StatefulWidget {
  final _RoleThemePalette palette;
  const _EquipmentCatalogScreen({required this.palette});

  @override
  State<_EquipmentCatalogScreen> createState() =>
      _EquipmentCatalogScreenState();
}

class _EquipmentCatalogScreenState extends State<_EquipmentCatalogScreen> {
  String _selectedCategory = 'All';
  String _searchQuery = '';

  void _showCenterDetailsDialog(
      BuildContext context, Equipment eq, AppUser? user) {
    final remainingItem = user != null
        ? getRemainingItemQuota(user.userId, eq.id,
            perItemCap: 3, overallCap: 8)
        : 3;
    final remainingOverall =
        user != null ? getRemainingOverallQuota(user.userId, overallCap: 8) : 8;
    final hasAvailableUnits = _isEquipmentSelectableForBorrow(eq);
    final brokenQty = _estimatedBrokenCount(eq);
    final showBrokenQty =
        user != null && user.role != 'Lab Technician' && brokenQty > 0;

    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 480,
              maxHeight: MediaQuery.sizeOf(context).height * 0.78,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildBadgePill(eq.modelCode, widget.palette.primary),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  Center(
                    child: _buildEquipmentPhoto(
                      eq.imagePath,
                      width: 190,
                      height: 190,
                      pad: 10,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    eq.name,
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${eq.category} • ${eq.location}',
                    style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildBadgePill(
                        'Available: ${eq.availableStock}/${eq.totalStock}',
                        hasAvailableUnits
                            ? _statusBadgeColor('Returned')
                            : _statusBadgeColor('Waitlisted'),
                      ),
                      _buildBadgePill(
                        eq.conditionStatus,
                        eq.isBroken ? Colors.redAccent : Colors.teal.shade700,
                      ),
                      if (showBrokenQty)
                        _buildBadgePill(
                          'Broken / Damaged qty: $brokenQty',
                          Colors.redAccent,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('Purpose',
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 3),
                  Text(eq.description,
                      style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          height: 1.35)),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.amber.shade200),
                    ),
                    child: Text(
                      'Safety: ${eq.safetyNote}',
                      style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.amber.shade900,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ...eq.specifications.entries.map((e) => _buildBadgePill(
                          '${e.key}: ${e.value}', widget.palette.secondary)),
                      if (user != null && user.role != 'Lab Technician')
                        _buildBadgePill(
                          'Left: $remainingItem/3 item • $remainingOverall/8 total',
                          widget.palette.primary,
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (user != null && user.role != 'Lab Technician')
                    SizedBox(
                      width: double.infinity,
                      child: hasAvailableUnits
                          ? ElevatedButton.icon(
                              onPressed: remainingItem > 0
                                  ? () async {
                                      Navigator.pop(ctx);
                                      await showDialog(
                                        context: context,
                                        builder: (_) =>
                                            BorrowDialog(initialEquipment: eq),
                                      );
                                      if (mounted) {
                                        WidgetsBinding.instance
                                            .addPostFrameCallback((_) {
                                          if (mounted) {
                                            notifyInventoryChanged();
                                            setState(() {});
                                          }
                                        });
                                      }
                                    }
                                  : null,
                              icon: const Icon(Icons.add_shopping_cart,
                                  size: 16),
                              label: Text(
                                remainingItem > 0
                                    ? 'Borrow / Reserve (Max $remainingItem)'
                                    : 'Quota Reached (Max 3/item • 8 total)',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: widget.palette.primary,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                            )
                          : OutlinedButton.icon(
                              onPressed: () {
                                final messenger = ScaffoldMessenger.of(context);
                                joinEquipmentWaitlist(
                                  user: user,
                                  equipment: eq,
                                  quantity: 1,
                                );
                                Navigator.pop(ctx);
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        'You will be notified when ${eq.name} is ready/available.'),
                                  ),
                                );
                              },
                              icon: const Icon(
                                  Icons.notifications_active_outlined),
                              label: const Text('Notify Me When Ready',
                                  style: TextStyle(fontWeight: FontWeight.w800)),
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: inventoryRevision,
      builder: (context, _, _) {
        final user = currentUserNotifier.value;
        final labName = user?.labName ?? 'Medical Lab';
        final allItems =
            globalEquipmentList.where((e) => e.labName == labName).toList();
        final categories = ['All', ...{for (final e in allItems) e.category}];

        final filtered = allItems.where((e) {
          final matchesCat =
              _selectedCategory == 'All' || e.category == _selectedCategory;
          final q = _searchQuery.trim().toLowerCase();
          final matchesSearch = q.isEmpty ||
              e.name.toLowerCase().contains(q) ||
              e.modelCode.toLowerCase().contains(q) ||
              e.description.toLowerCase().contains(q);
          return matchesCat && matchesSearch;
        }).toList();

        return Scaffold(
          backgroundColor: widget.palette.bgTint,
          appBar: AppBar(
            backgroundColor: widget.palette.primary,
            foregroundColor: Colors.white,
            title: Text('$labName • Equipment',
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          body: Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w500),
                      decoration: InputDecoration(
                        hintText: 'Search equipment name, code, or purpose...',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        filled: true,
                        fillColor: widget.palette.bgTint,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: categories.map((cat) {
                          final selected = _selectedCategory == cat;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(cat,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? Colors.white
                                          : Colors.black87)),
                              selected: selected,
                              selectedColor: widget.palette.primary,
                              onSelected: (_) =>
                                  setState(() => _selectedCategory = cat),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final crossAxisCount = constraints.maxWidth < 560
                        ? 2
                        : (constraints.maxWidth < 960 ? 3 : 4);
                    return GridView.builder(
                      padding: const EdgeInsets.all(14),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio: 0.72,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final eq = filtered[index];
                        final avail = _isEquipmentSelectableForBorrow(eq);
                        final brokenQty = _estimatedBrokenCount(eq);
                        final showBrokenQty = user != null &&
                            user.role != 'Lab Technician' &&
                            brokenQty > 0;
                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () =>
                              _showCenterDetailsDialog(context, eq, user),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: widget.palette.primary
                                      .withValues(alpha: 0.16)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: _buildBadgePill(
                                          eq.modelCode, widget.palette.primary),
                                    ),
                                    const SizedBox(width: 4),
                                    _buildBadgePill(
                                      '${eq.availableStock}/${eq.totalStock}',
                                      avail
                                          ? _statusBadgeColor('Returned')
                                          : _statusBadgeColor('Waitlisted'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Expanded(
                                  child: _buildEquipmentPhoto(
                                    eq.imagePath,
                                    width: double.infinity,
                                    height: double.infinity,
                                    pad: 4,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  eq.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  showBrokenQty
                                      ? '${eq.conditionStatus} • $brokenQty broken/damaged'
                                      : eq.conditionStatus,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: eq.isBroken
                                        ? Colors.redAccent
                                        : widget.palette.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}