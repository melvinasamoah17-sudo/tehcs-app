import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/region_service.dart';
import '../theme/app_theme.dart';

/// Lets the user switch between Ghana and the UK. The choice is saved on this
/// phone and on their profile in [collection].
Future<void> showRegionPicker(BuildContext context,
    {String collection = 'clients'}) async {
  final picked = await showModalBottomSheet<AppRegion>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final r in AppRegion.all)
          ListTile(
            leading: Text(r.flag, style: const TextStyle(fontSize: 24)),
            title: Text(r.name),
            trailing: r.code == RegionService.current.code
                ? const Icon(Icons.check, color: AppTheme.green)
                : null,
            onTap: () => Navigator.pop(ctx, r),
          ),
      ]),
    ),
  );
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (picked == null || uid == null) return;
  await RegionService.set(picked);
  try {
    await FirebaseFirestore.instance
        .collection(collection)
        .doc(uid)
        .update({'country': picked.code});
  } catch (_) {}
}
