import 'package:flutter/material.dart';
import '../models/equipment.dart';
import 'detail_screen.dart';

class CatalogScreen extends StatelessWidget {
  const CatalogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: inventoryRevision,
      builder: (context, _, _) {
        final user = currentUserNotifier.value;
        final labName = user?.labName ?? 'Medical Lab';
        final items =
            globalEquipmentList.where((e) => e.labName == labName).toList();

        return Scaffold(
          backgroundColor: const Color(0xFFF4F7FC),
          appBar: AppBar(
            title: Text('$labName • Equipment Catalog'),
          ),
          body: ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final eq = items[index];
              return ListTile(
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                leading: Image.asset(
                  eq.imagePath,
                  width: 48,
                  height: 48,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.science_outlined),
                ),
                title: Text('${eq.name} (${eq.modelCode})',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    'Available: ${eq.availableStock}/${eq.totalStock} • ${eq.conditionStatus}${eq.brokenStock > 0 ? " (${eq.brokenStock} broken)" : ""}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => DetailScreen(equipment: eq)),
                ),
              );
            },
          ),
        );
      },
    );
  }
}