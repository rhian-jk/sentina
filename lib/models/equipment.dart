import 'package:flutter/foundation.dart';

class AppUser {
  final String userId;
  final String fullName;
  final String email;
  final String? password;
  final String role; // 'Student', 'Faculty', 'Lab Technician'
  final String labName; // 'Medical Lab', 'Computer Lab', 'Culinary Lab'
  final String? department;
  final String? securityPin;

  AppUser({
    required this.userId,
    required this.fullName,
    required this.email,
    this.password,
    required this.role,
    required this.labName,
    this.department,
    this.securityPin,
  });

  int get maxBorrowLimit => 8;
  int get maxPerItemBorrow => 3;
  int get maxBorrowDays => role == 'Faculty' ? 14 : 5;
  bool get usesPinOnly => role == 'Faculty' || role == 'Lab Technician';
  bool get usesPasswordOnly => role == 'Student';

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}

class BorrowRecord {
  final String id;
  final String borrowerName;
  final String borrowerId;
  final String borrowerRole; // 'Student', 'Faculty'
  final String labName;
  final String? professorName;
  final String? professorEmail;
  final String department;
  final String equipmentId;
  final String equipmentName;
  final String modelCode;
  final int quantity;
  int returnedQuantity;
  int pendingReturnQuantity;
  final DateTime borrowDate;
  final DateTime dueDate;
  DateTime? returnDate;
  String? returnCondition;
  String? techNote;

  /// Payment waiver workflow states for broken/damaged items:
  /// 'None'
  /// 'Sent to Prof' -> Student sent waiver to prof
  /// 'Prof Acknowledged' -> Prof acknowledged (not yet sent to Lab Tech)
  /// 'Student Payment Confirmed' -> Student updated waiver to "Payment Confirmed"
  /// 'Sent to Lab Tech' -> Prof clicked "Confirm" and sent waiver to Lab Tech
  String paymentWaiverStatus;
  String? paymentNote;
  DateTime? paymentWaiverUpdatedAt;
  String? professorConfirmedBy;

  final String purpose;
  final String requestMode; // 'Urgent' or 'Reserved'
  String waiverStatus; // 'Not Required', 'Pending Prof Waiver', 'Approved', 'Declined'
  bool labPermitted;
  String status; // 'Pending', 'Reserved', 'Pending Lab Permit', 'Borrowed', 'On Hold', 'Requires payment', 'To be checked', 'Pending Final Return Check', 'Returned', 'Waiver Declined'

  BorrowRecord({
    required this.id,
    required this.borrowerName,
    required this.borrowerId,
    required this.borrowerRole,
    required this.labName,
    this.professorName,
    this.professorEmail,
    required this.department,
    required this.equipmentId,
    required this.equipmentName,
    required this.modelCode,
    required this.quantity,
    this.returnedQuantity = 0,
    this.pendingReturnQuantity = 0,
    required this.borrowDate,
    required this.dueDate,
    this.returnDate,
    this.returnCondition,
    this.techNote,
    this.paymentWaiverStatus = 'None',
    this.paymentNote,
    this.paymentWaiverUpdatedAt,
    this.professorConfirmedBy,
    required this.purpose,
    this.requestMode = 'Urgent',
    this.waiverStatus = 'Not Required',
    this.labPermitted = false,
    this.status = 'Pending',
  });

  int get remainingToReturn => (quantity - returnedQuantity).clamp(0, quantity);

  int get durationDays {
    final end = returnDate ?? dueDate;
    final days = end.difference(borrowDate).inDays;
    return days < 1 ? 1 : days;
  }

  String get conditionDisplay {
    if (returnCondition != null && returnCondition!.trim().isNotEmpty) {
      return returnCondition!;
    }
    if (status == 'Returned') return 'Good / Intact';
    if (status == 'On Hold') return 'Pending Lab Tech Inspection';
    if (!labPermitted) return 'Pending Release Check';
    return 'Active / In Use';
  }

  bool get isDelinquent {
    if (remainingToReturn <= 0) return false;
    if (status == 'Returned' ||
        status == 'Waiver Declined' ||
        status == 'Pending' ||
        status == 'On Hold' ||
        status == 'Requires payment' ||
        status == 'Pending Final Return Check') {
      return false;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final deadline = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return today.isAfter(deadline);
  }
}

class Equipment {
  final int? dbId;
  final String id;
  final String name;
  final String modelCode;
  final String labName;
  final String category;
  String status;
  bool? availabilityOverride;
  String conditionStatus;
  final int totalStock;
  int availableStock;
  int borrowedStock;
  int brokenStock;
  final String location;
  final String imagePath;
  final String safetyNote;
  final Map<String, String> specifications;
  final String description;

  Equipment({
    this.dbId,
    required this.id,
    required this.name,
    required this.modelCode,
    required this.labName,
    required this.category,
    this.status = 'Available',
    this.availabilityOverride,
    this.conditionStatus = 'Good / Ready',
    required this.totalStock,
    required this.availableStock,
    this.borrowedStock = 0,
    this.brokenStock = 0,
    required this.location,
    required this.imagePath,
    required this.safetyNote,
    required this.specifications,
    required this.description,
  });

  factory Equipment.fromMap(
    Map<String, dynamic> map, {
    required String labName,
    String fallbackImage = 'assets/images/beaker.jpg',
  }) {
    final rawSpecs = map['specifications'];
    final parsedSpecs = <String, String>{};
    if (rawSpecs is Map) {
      for (final entry in rawSpecs.entries) {
        parsedSpecs[entry.key.toString()] = entry.value?.toString() ?? '';
      }
    }

    final rawImage = (map['image_path'] as String?)?.trim() ?? '';

    return Equipment(
      dbId: map['id'] as int?,
      id: (map['id'] ?? map['model_code'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      modelCode: (map['model_code'] ?? '').toString(),
      labName: labName,
      category: (map['category'] ?? 'General').toString(),
      status: (map['status'] ?? 'Available').toString(),
      availabilityOverride: map['availability_override'] as bool?,
      conditionStatus: (map['condition_status'] ?? 'Good / Ready').toString(),
      totalStock: (map['total_stock'] as int?) ?? 0,
      availableStock: (map['available_stock'] as int?) ?? 0,
      borrowedStock: (map['borrowed_stock'] as int?) ?? 0,
      brokenStock: (map['broken_stock'] as int?) ?? 0,
      location: (map['location'] ?? '').toString(),
      imagePath: rawImage.isNotEmpty ? rawImage : fallbackImage,
      safetyNote: (map['safety_note'] ?? '').toString(),
      specifications: parsedSpecs,
      description: (map['description'] ?? '').toString(),
    );
  }

  bool get isBroken =>
      brokenStock > 0 ||
      conditionStatus.toLowerCase().contains('broken') ||
      conditionStatus.toLowerCase().contains('damaged');
}

class WaitlistEntry {
  final String id;
  final String userId;
  final String userName;
  final String userRole;
  final String labName;
  final String equipmentId;
  final String equipmentName;
  final String modelCode;
  final int requestedQuantity;
  final DateTime createdAt;
  bool notified;

  WaitlistEntry({
    required this.id,
    required this.userId,
    required this.userName,
    required this.userRole,
    required this.labName,
    required this.equipmentId,
    required this.equipmentName,
    required this.modelCode,
    required this.requestedQuantity,
    required this.createdAt,
    this.notified = false,
  });
}

class AuditLogEntry {
  final String id;
  final DateTime timestamp;
  final String actorName;
  final String actorRole;
  final String labName;
  final String actionType;
  final String summary;

  AuditLogEntry({
    required this.id,
    required this.timestamp,
    required this.actorName,
    required this.actorRole,
    required this.labName,
    required this.actionType,
    required this.summary,
  });
}

class AppNotification {
  final String id;
  final String targetUserId;
  final String? targetRole;
  final String? targetProfessorEmail;
  final String labName;
  final String title;
  final String message;
  final DateTime createdAt;
  bool isRead;

  AppNotification({
    required this.id,
    required this.targetUserId,
    this.targetRole,
    this.targetProfessorEmail,
    required this.labName,
    required this.title,
    required this.message,
    required this.createdAt,
    this.isRead = false,
  });
}

class LabSettingsConfig {
  bool showDueDateAlerts;
  bool compactWebCards;
  bool notifyOnConditionChange;
  bool autoConfirmReservedSlots;

  LabSettingsConfig({
    this.showDueDateAlerts = true,
    this.compactWebCards = true,
    this.notifyOnConditionChange = true,
    this.autoConfirmReservedSlots = false,
  });
}

final ValueNotifier<int> inventoryRevision = ValueNotifier<int>(0);
final ValueNotifier<AppUser?> currentUserNotifier = ValueNotifier<AppUser?>(null);
final LabSettingsConfig labSettings = LabSettingsConfig();

final List<AppUser> registeredUsers = [];
final List<BorrowRecord> globalBorrowHistory = [];
final List<WaitlistEntry> globalWaitlist = [];
final List<AuditLogEntry> globalAuditLogs = [];
final List<AppNotification> globalNotifications = [];

void notifyInventoryChanged() {
  inventoryRevision.value++;
}

final Map<String, int> labIdByName = {
  'Medical Lab': 1,
  'Computer Lab': 2,
  'Culinary Lab': 3,
};

final Map<int, String> labNameById = {
  1: 'Medical Lab',
  2: 'Computer Lab',
  3: 'Culinary Lab',
};

Future<void> syncLabsAndEquipmentFromSupabase(dynamic client) async {
  try {
    final labsRows = await client.from('labs').select('id, name');
    if (labsRows is List) {
      labIdByName.clear();
      labNameById.clear();
      for (final row in labsRows) {
        if (row is Map<String, dynamic>) {
          final id = row['id'] as int?;
          final name = (row['name'] as String?)?.trim() ?? '';
          if (id != null && name.isNotEmpty) {
            labIdByName[name] = id;
            labNameById[id] = name;
          }
        }
      }
    }

    final eqRows = await client.from('equipment').select('*');
    if (eqRows is List && eqRows.isNotEmpty) {
      final fetched = <Equipment>[];
      for (final row in eqRows) {
        if (row is Map<String, dynamic>) {
          final labId = row['lab_id'] as int?;
          final labName = labNameById[labId] ?? 'Medical Lab';
          fetched.add(Equipment.fromMap(row, labName: labName));
        }
      }
      if (fetched.isNotEmpty) {
        globalEquipmentList
          ..clear()
          ..addAll(fetched);
        notifyInventoryChanged();
      }
    }
  } catch (_) {
    // Keep existing in-memory list if fetch fails or RLS blocks anon access
  }
}

String getEquipmentImagePath(String equipmentId, {String? fallbackPath}) {
  final found = globalEquipmentList.cast<Equipment?>().firstWhere(
        (e) => e!.id == equipmentId,
        orElse: () => null,
      );
  return found?.imagePath ?? fallbackPath ?? 'assets/images/beaker.jpg';
}

void joinEquipmentWaitlist({
  required AppUser user,
  required Equipment equipment,
  required int quantity,
}) {
  final safeQty = quantity.clamp(1, 3);
  final alreadyQueued = globalWaitlist.any((w) =>
      !w.notified &&
      w.equipmentId == equipment.id &&
      w.userId.toLowerCase() == user.userId.toLowerCase());

  if (alreadyQueued) return;

  globalWaitlist.insert(
    0,
    WaitlistEntry(
      id: 'WLT-${DateTime.now().microsecondsSinceEpoch}',
      userId: user.userId,
      userName: user.fullName,
      userRole: user.role,
      labName: equipment.labName,
      equipmentId: equipment.id,
      equipmentName: equipment.name,
      modelCode: equipment.modelCode,
      requestedQuantity: safeQty,
      createdAt: DateTime.now(),
    ),
  );

  addAuditLog(
    actorName: user.fullName,
    actorRole: user.role,
    labName: equipment.labName,
    actionType: 'WAITLIST',
    summary:
        '${user.fullName} waitlisted ${safeQty}x ${equipment.name} (${equipment.modelCode}).',
  );
  notifyInventoryChanged();
}

void notifyWaitlistForEquipment(String equipmentId, int availableStock) {
  if (availableStock <= 0) return;
  for (final entry in globalWaitlist) {
    if (!entry.notified && entry.equipmentId == equipmentId) {
      entry.notified = true;
      addNotification(
        targetUserId: entry.userId,
        labName: entry.labName,
        title: 'Waitlist Ready',
        message:
            '${entry.equipmentName} (${entry.modelCode}) now has $availableStock available in ${entry.labName}.',
      );
    }
  }
}

void addAuditLog({
  required String actorName,
  required String actorRole,
  required String labName,
  required String actionType,
  required String summary,
}) {
  globalAuditLogs.insert(
    0,
    AuditLogEntry(
      id: 'AUD-${DateTime.now().microsecondsSinceEpoch}',
      timestamp: DateTime.now(),
      actorName: actorName,
      actorRole: actorRole,
      labName: labName,
      actionType: actionType,
      summary: summary,
    ),
  );
}

void addNotification({
  required String targetUserId,
  String? targetRole,
  String? targetProfessorEmail,
  required String labName,
  required String title,
  required String message,
}) {
  globalNotifications.insert(
    0,
    AppNotification(
      id: 'NTF-${DateTime.now().microsecondsSinceEpoch}',
      targetUserId: targetUserId,
      targetRole: targetRole,
      targetProfessorEmail: targetProfessorEmail,
      labName: labName,
      title: title,
      message: message,
      createdAt: DateTime.now(),
    ),
  );
}

/// Only matches when user types something so 10+ signed-in teachers won't crowd the form.
List<AppUser> searchFacultyInLab(String queryName, String labName) {
  final q = queryName.trim().toLowerCase();
  if (q.isEmpty) return const [];
  return registeredUsers.where((u) {
    if (u.role != 'Faculty' || u.labName != labName) return false;
    final full = u.fullName.trim().toLowerCase();
    final email = u.email.trim().toLowerCase();
    final parts = full.split(RegExp(r'\s+'));
    final startsWithWord = parts.any((part) => part.startsWith(q));
    return startsWithWord || full.contains(q) || email.startsWith(q);
  }).toList();
}

List<AppUser> findMatchingFacultyInLab(String queryName, String labName) {
  return searchFacultyInLab(queryName, labName);
}

bool recordMatchesFaculty(BorrowRecord rec, AppUser faculty) {
  if (faculty.role != 'Faculty') return false;
  if (rec.professorEmail != null && rec.professorEmail!.trim().isNotEmpty) {
    return rec.professorEmail!.trim().toLowerCase() ==
        faculty.email.trim().toLowerCase();
  }
  if (rec.professorName != null && rec.professorName!.trim().isNotEmpty) {
    return rec.professorName!.trim().toLowerCase() ==
        faculty.fullName.trim().toLowerCase();
  }
  return false;
}

int getUserActiveBorrowedUnits(String userId) {
  return globalBorrowHistory
      .where((rec) =>
          rec.borrowerId.toLowerCase() == userId.toLowerCase() &&
          rec.status != 'Waiver Declined' &&
          rec.status != 'Returned' &&
          rec.remainingToReturn > 0)
      .fold(0, (sum, rec) => sum + rec.remainingToReturn);
}

int getUserActiveUnitsForEquipment(String userId, String equipmentId) {
  return globalBorrowHistory
      .where((rec) =>
          rec.borrowerId.toLowerCase() == userId.toLowerCase() &&
          rec.equipmentId == equipmentId &&
          rec.status != 'Waiver Declined' &&
          rec.status != 'Returned' &&
          rec.remainingToReturn > 0)
      .fold(0, (sum, rec) => sum + rec.remainingToReturn);
}

int getRemainingOverallQuota(String userId, {int overallCap = 8}) {
  return (overallCap - getUserActiveBorrowedUnits(userId)).clamp(0, overallCap);
}

int getRemainingItemQuota(String userId, String equipmentId,
    {int perItemCap = 3, int overallCap = 8}) {
  final itemUsed = getUserActiveUnitsForEquipment(userId, equipmentId);
  final perItemLeft = (perItemCap - itemUsed).clamp(0, perItemCap);
  final overallLeft = getRemainingOverallQuota(userId, overallCap: overallCap);
  return perItemLeft < overallLeft ? perItemLeft : overallLeft;
}

String formatShortDate(DateTime dt) {
  return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}

// Keep your existing globalEquipmentList below unchanged.
final List<Equipment> globalEquipmentList = [
  ...List.generate(10, (index) {
    final names = [
      ('Beaker', 'assets/images/beaker.jpg'),
      ('Test tube', 'assets/images/testtube.jpg'),
      ('Graduated cylinder', 'assets/images/graduatedcylinder.jpg'),
      ('Erlenmeyer flask', 'assets/images/erlenmeyer.jpg'),
      ('Glass stirring rod', 'assets/images/stirringrod.jpg'),
      ('Glass funnel', 'assets/images/funnel.jpg'),
      ('Watch glass', 'assets/images/watchglass.jpg'),
      ('Petri dish', 'assets/images/petridish.jpg'),
      ('Reagent bottle', 'assets/images/reagentbottle.jpg'),
      ('Glass dropper', 'assets/images/glassdropper.jpg'),
    ];
    return Equipment(
      id: 'med_g_${index + 1}',
      name: names[index].$1,
      modelCode: 'SNT-MG${(index + 1).toString().padLeft(2, '0')}',
      labName: 'Medical Lab',
      category: 'Glassware',
      status: 'Available',
      conditionStatus: 'Good / Ready',
      totalStock: 15,
      availableStock: 15,
      borrowedStock: 0,
      brokenStock: 0,
      location: 'Medical Lab, Cabinet MG${index + 1}',
      imagePath: names[index].$2,
      safetyNote: 'Handle with care—borosilicate glassware. Inspect for cracks.',
      specifications: {
        'Material': 'Borosilicate Glass 3.3',
        'Item Limit': 'Max 3 / 8 total',
      },
      description:
          'Standard medical laboratory glassware used for mixing, measuring, holding solutions, and clinical lab procedures.',
    );
  }),
  ...List.generate(5, (index) {
    final items = [
      ('Microscope', 'assets/images/microscope.jpg', 'SNT-ML01', 5,
          'Use both hands when carrying microscope by arm and base.'),
      ('Glass pipette', 'assets/images/glasspipette.jpg', 'SNT-ML02', 10,
          'Never pipette by mouth; use a proper pipette bulb.'),
      ('Thermometer', 'assets/images/thermometer.jpg', 'SNT-ML03', 10,
          'Avoid sudden thermal shock or dropping on hard surfaces.'),
      ('Hemocytometer', 'assets/images/hemocytometer.jpg', 'SNT-MM01', 12,
          'Clean counting chamber gently with lens/lint-free tissue.'),
      ('Centrifuge tube', 'assets/images/centrifugetube.jpg', 'SNT-MM02', 15,
          'Ensure balanced opposite loads before operating centrifuge.'),
    ];
    final item = items[index];
    return Equipment(
      id: 'med_a_${index + 1}',
      name: item.$1,
      modelCode: item.$3,
      labName: 'Medical Lab',
      category: index >= 3 ? 'Medical Apparatus' : 'Lab Apparatus',
      status: 'Available',
      conditionStatus: 'Good / Ready',
      totalStock: item.$4,
      availableStock: item.$4,
      borrowedStock: 0,
      brokenStock: 0,
      location: 'Medical Lab, Rack ML${index + 1}',
      imagePath: item.$2,
      safetyNote: item.$5,
      specifications: {
        'Grade': 'Clinical & Diagnostic',
        'Item Limit': 'Max 3 / 8 total',
      },
      description:
          'Medical laboratory apparatus for accurate observation, volume transfer, temperature check, and specimen testing.',
    );
  }),
  ...List.generate(10, (index) {
    final items = [
      ('HDMI Cable', 'assets/images/hdmi_cable.jpeg', 'SNT-CL01', 15,
          'Coil cable loosely after use; avoid sharp bends near connectors.',
          'Transmits high-definition digital video and audio to monitors, TVs, or projectors during lab demos and presentations.'),
      ('VGA Cable', 'assets/images/vga_cable.jpeg', 'SNT-CL02', 12,
          'Do not force pins into ports; tighten thumb screws gently.',
          'Connects PCs or laptops to legacy VGA monitors and classroom projectors for display output.'),
      ('LAN Patch Cable (Cat6)', 'assets/images/lan_cable.jpg', 'SNT-CL03', 20,
          'Check RJ45 clips before returning so tabs are not snapped.',
          'Used for wired Ethernet connections, switch/router patching, and networking laboratory exercises.'),
      ('HDMI to VGA Adapter', 'assets/images/hdmi_vga_adapter.jpg', 'SNT-CL04', 12,
          'Disconnect cleanly without pulling on the adapter housing.',
          'Converts digital HDMI output to analog VGA input for connecting modern laptops to older projectors.'),
      ('USB-C Multiport Hub', 'assets/images/usbc_hub.jpg', 'SNT-CL05', 10,
          'Avoid overloading ports with high-draw external drives.',
          'Expands a single USB-C port into multiple USB, display, or network ports for lab workstations and laptops.'),
      ('Extension Cord / Power Strip', 'assets/images/extension_cord.jpg', 'SNT-CL06', 14,
          'Check cord insulation for cuts; turn off switch before unplugging.',
          'Provides extra AC power outlets for laptops, chargers, testers, and lab setups away from wall sockets.'),
      ('RJ45 Crimping Tool', 'assets/images/crimping_tool.jpg', 'SNT-CL07', 10,
          'Engage safety lock latch when storing crimping tool.',
          'Terminates and crimps RJ45 connectors onto twisted-pair Ethernet cables in networking labs.'),
      ('LAN Cable Tester', 'assets/images/lan_tester.jpg', 'SNT-CL08', 8,
          'Never plug live AC mains into remote or main tester jacks.',
          'Tests continuity, wire mapping, open circuits, shorts, and miswires on Ethernet patch and run cables.'),
      ('Presentation Clicker', 'assets/images/presenter_clicker.jpg', 'SNT-CL09', 8,
          'Do not point laser toward eyes; return USB receiver with unit.',
          'Wireless slide advancer and pointer used for class reporting, thesis defense, and lab briefings.'),
      ('Universal Laptop Charger', 'assets/images/laptop_charger.jpeg', 'SNT-CL10', 8,
          'Match voltage/tip before connecting; keep vents unobstructed.',
          'Supplies backup AC-to-DC power for student or faculty laptops during extended lab sessions.'),
    ];
    final item = items[index];
    return Equipment(
      id: 'com_${index + 1}',
      name: item.$1,
      modelCode: item.$3,
      labName: 'Computer Lab',
      category: index < 6 ? 'Cables, Adapters & Power' : 'Lab Tools & Peripherals',
      status: 'Available',
      conditionStatus: 'Good / Ready',
      totalStock: item.$4,
      availableStock: item.$4,
      borrowedStock: 0,
      brokenStock: 0,
      location: 'Computer Lab Stockroom, Shelf CL${index + 1}',
      imagePath: item.$2,
      safetyNote: item.$5,
      specifications: {
        'Lab Division': 'Computer & Networking',
        'Item Limit': 'Max 3 / 8 total',
      },
      description: item.$6,
    );
  }),
  ...List.generate(10, (index) {
    final items = [
      ('Digital Kitchen Scale', 'assets/images/kitchen_scale.jpeg', 'SNT-CU01', 10,
          'Do not exceed max weight capacity; wipe platform clean after use.',
          'Measures ingredient weights accurately in grams or ounces for baking, recipe scaling, and portion control.'),
      ('Measuring Cups & Spoons', 'assets/images/measuring_cups.jpg', 'SNT-CU02', 16,
          'Wash and dry thoroughly before returning to stockroom.',
          'Standardized dry/liquid volume measures for accurate ingredient proportions during culinary prep.'),
      ('Mixing Bowl Set', 'assets/images/mixing_bowl.jpg', 'SNT-CU03', 14,
          'Avoid abrasive steel pads; stack neatly once dry.',
          'Multi-size bowls used for tossing ingredients, marinating, whisking batters, and holding mise en place.'),
      ('Chef Knife', 'assets/images/kitchen_knife.jpg', 'SNT-CU04', 10,
          'Sharp blade—cut away from body and return with blade guard.',
          'All-purpose culinary blade for slicing, dicing, chopping, and mincing vegetables, herbs, and proteins.'),
      ('Cutting Board', 'assets/images/cutting_board.jpg', 'SNT-CU05', 14,
          'Sanitize and air-dry completely to prevent warping or odor.',
          'Provides a dedicated food-safe prep surface to protect blades and maintain kitchen hygiene.'),
      ('Baking Pan', 'assets/images/baking_pan.jpeg', 'SNT-CU06', 15,
          'Use heat mitts when handling hot pans; avoid metal scraping.',
          'Used for oven baking, roasting, sheet-pan meals, pastries, and culinary lab practicals.'),
      ('Whisk & Spatula Set', 'assets/images/whisk_spatula.jpg', 'SNT-CU07', 14,
          'Check heat rating before contact with high-heat cookware.',
          'Blends sauces, batters, and dressings smoothly while scraping bowls and turning food cleanly.'),
      ('Food Thermometer', 'assets/images/food_thermometer.jpg', 'SNT-CU08', 10,
          'Sanitize metal probe before and after testing food temperature.',
          'Checks internal food and cooking temperatures to ensure food safety and proper doneness.'),
      ('Induction Cooker', 'assets/images/induction_cooker.jpg', 'SNT-CU09', 6,
          'Use induction-ready cookware only; glass top retains residual heat.',
          'Portable electromagnetic heating unit for controlled simmering, searing, and demo cooking stations.'),
      ('Stand Mixer', 'assets/images/stand_mixer.jpg', 'SNT-CU10', 4,
          'Lock tilt head and unplug before attaching/removing beaters.',
          'Heavy-duty motorized mixer for whipping cream, creaming butter, and kneading dough in baking labs.'),
    ];
    final item = items[index];
    return Equipment(
      id: 'cul_${index + 1}',
      name: item.$1,
      modelCode: item.$3,
      labName: 'Culinary Lab',
      category: index < 8 ? 'Prep & Measuring Gear' : 'Kitchen Appliances',
      status: 'Available',
      conditionStatus: 'Good / Ready',
      totalStock: item.$4,
      availableStock: item.$4,
      borrowedStock: 0,
      brokenStock: 0,
      location: 'Culinary Lab Pantry, Rack CU${index + 1}',
      imagePath: item.$2,
      safetyNote: item.$5,
      specifications: {
        'Sanitation': 'Food-Safe & Sanitized',
        'Item Limit': 'Max 3 / 8 total',
      },
      description: item.$6,
    );
  }),
];