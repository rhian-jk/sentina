import 'package:flutter/material.dart';
import '../models/equipment.dart';
import '../widgets/borrow_dialog.dart';

class DetailScreen extends StatelessWidget {
  final Equipment equipment;

  const DetailScreen({super.key, required this.equipment});

  @override
  Widget build(BuildContext context) {
    final user = currentUserNotifier.value;
    final canBorrow = user != null && user.role != 'Lab Technician';

    return ValueListenableBuilder<int>(
      valueListenable: inventoryRevision,
      builder: (context, _, _) {
        final isAvailable =
            equipment.availableStock > 0 && equipment.status != 'Unavailable';

        return Scaffold(
          backgroundColor: const Color(0xFFF4F7FC),
          appBar: AppBar(
            title: Text(equipment.name),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 220,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Image.asset(
                            equipment.imagePath,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.science_outlined,
                              size: 72,
                              color: Colors.blue.shade700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        '${equipment.name} (${equipment.modelCode})',
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${equipment.labName} • ${equipment.category} • Available: ${equipment.availableStock} / Total Stock: ${equipment.totalStock}${equipment.brokenStock > 0 ? " • Broken/Damaged qty: ${equipment.brokenStock}" : ""}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isAvailable
                              ? Colors.green.shade700
                              : Colors.orange.shade800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Location: ${equipment.location}',
                        style: TextStyle(
                            color: Colors.grey.shade700, fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      Text(equipment.description,
                          style: const TextStyle(fontSize: 14, height: 1.4)),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.amber.shade200),
                        ),
                        child: Text(
                          'Safety / Handling Note: ${equipment.safetyNote}',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.amber.shade900),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text('Specifications',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      ...equipment.specifications.entries.map(
                        (e) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('• ${e.key}: ${e.value}',
                              style: const TextStyle(fontSize: 13)),
                        ),
                      ),
                      if (canBorrow) ...[
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          child: isAvailable
                              ? ElevatedButton(
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder: (_) => BorrowDialog(
                                          initialEquipment: equipment),
                                    );
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1565C0),
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 14),
                                  ),
                                  child: const Text(
                                    'Request to Borrow',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold),
                                  ),
                                )
                              : OutlinedButton.icon(
                                  onPressed: () {
                                    joinEquipmentWaitlist(
                                      user: user,
                                      equipment: equipment,
                                      quantity: 1,
                                    );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            'You will be notified when ${equipment.name} is ready/available.'),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                      Icons.notifications_active_outlined),
                                  label: const Text('Notify Me When Ready'),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 14),
                                  ),
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}