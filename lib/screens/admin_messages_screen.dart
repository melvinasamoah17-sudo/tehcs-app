import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';
import '../theme/dash_theme.dart';
import 'admin_chat_thread_screen.dart';
import '../services/call_service.dart';
import '../services/chat_service.dart';
import '../widgets/chat_media.dart';

class AdminMessagesScreen extends StatelessWidget {
  /// null = admin (every conversation). For staff, the service they work in:
  /// they only see customers who have booked that service ('' = none).
  final String? category;
  const AdminMessagesScreen({super.key, this.category});

  @override
  Widget build(BuildContext context) {
    final cat = category;
    if (cat == null) return _list(context, null);
    if (cat.isEmpty) {
      return _empty('You have not been assigned a service yet, '
          'so there are no customer chats to show.');
    }
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('bookings')
          .where('category', isEqualTo: cat)
          .snapshots(),
      builder: (ctx, bSnap) {
        if (bSnap.hasError) {
          return _empty('Could not load your customers.');
        }
        if (!bSnap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final customers = bSnap.data!.docs
            .map((d) => (d.data()['uid'] ?? '').toString())
            .where((u) => u.isNotEmpty)
            .toSet();
        if (customers.isEmpty) {
          return _empty('No $cat customers yet. Chats from customers who '
              'book $cat will appear here.');
        }
        return _list(context, customers);
      },
    );
  }

  Widget _empty(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(text,
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(fontSize: 14, color: Dash.textMute)),
        ),
      );

  /// [onlyUids] null = everyone.
  Widget _list(BuildContext context, Set<String>? onlyUids) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('chats')
          .orderBy('createdAt', descending: true)
          .snapshots(),
      builder: (ctx, snap) {
        if (snap.hasError) {
          return Center(child: Text('Error: ${snap.error}', style: const TextStyle(color: Colors.red)));
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snap.data?.docs ?? [];
        if (docs.isEmpty) {
          return Center(
            child: Text('No messages yet.', style: GoogleFonts.nunito(fontSize: 14, color: Dash.textMute)),
          );
        }

        // Group by client uid, keeping only the newest message per client
        // (docs already arrive newest-first, so the first occurrence wins).
        final Map<String, QueryDocumentSnapshot> latestByUid = {};
        for (final doc in docs) {
          final data = doc.data() as Map<String, dynamic>;
          final uid = data['uid'] as String? ?? '';
          if (uid.isEmpty) continue;
          if (onlyUids != null && !onlyUids.contains(uid)) continue;
          latestByUid.putIfAbsent(uid, () => doc);
        }
        final conversations = latestByUid.values.toList();
        if (conversations.isEmpty) {
          return _empty(onlyUids == null
              ? 'No messages yet.'
              : 'No messages yet from your $category customers.');
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: conversations.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (ctx, i) {
            final doc = conversations[i];
            final data = doc.data() as Map<String, dynamic>;
            final uid = data['uid'] as String? ?? '';
            final name = data['name'] as String? ?? 'Unknown';
            final email = data['email'] as String? ?? '';
            final text = data['text'] as String? ?? '';
            final from = data['from'] as String? ?? 'client';

            return Card(
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppTheme.navy,
                  child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?', style: const TextStyle(color: Colors.white)),
                ),
                title: Text(name, style: GoogleFonts.barlowCondensed(fontWeight: FontWeight.w800, fontSize: 15)),
                subtitle: Text(
                  from == 'client' ? text : 'You: $text',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.nunito(fontSize: 13, color: Dash.textMute),
                ),
                trailing: from == 'client'
                    ? Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppTheme.gold, shape: BoxShape.circle))
                    : null,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => AdminChatThreadScreen(clientUid: uid, clientName: name, clientEmail: email)),
                ),
                // Admin: long-press a conversation to delete it.
                onLongPress: CallService.isAdmin
                    ? () async {
                        final ok = await confirmDelete(context,
                            title: 'Delete chat?',
                            message: 'All messages with $name will be deleted '
                                'for you and for the customer. This cannot be undone.');
                        if (!ok) return;
                        try {
                          await ChatService.deleteConversation(uid);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                content: Text('Could not delete the chat.')));
                          }
                        }
                      }
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}