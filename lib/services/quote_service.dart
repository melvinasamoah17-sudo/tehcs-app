import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

class QuoteRequest {
  final String description, address, budget;
  final List<File> photos;
  const QuoteRequest({
    required this.description,
    this.address = '',
    this.budget = '',
    this.photos = const [],
  });
}

/// Why a quote request could not be sent, in words for the customer.
class QuoteException implements Exception {
  final String message;
  const QuoteException(this.message);
}

enum QuoteResult { sent, queued }

/// Sends construction quote requests to `quote_requests`, which the admin
/// dashboard lists under "Quote requests".
class QuoteService {
  static const maxPhotos = 5;

  static Future<QuoteResult> send(QuoteRequest q) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const QuoteException('Please sign in again to send your request.');
    }
    final doc = FirebaseFirestore.instance.collection('quote_requests').doc();

    final photoUrls = <String>[];
    try {
      for (var i = 0; i < q.photos.length; i++) {
        final ref = FirebaseStorage.instance
            .ref('chat_images/${user.uid}/quote_${doc.id}_$i.jpg');
        await ref
            .putFile(q.photos[i], SettableMetadata(contentType: 'image/jpeg'))
            .timeout(const Duration(seconds: 60));
        photoUrls.add(await ref.getDownloadURL());
      }
    } catch (_) {
      throw const QuoteException(
          'Your photos could not be uploaded. Try again, or remove them and '
          'send your request without photos.');
    }

    try {
      await doc.set({
        'uid': user.uid,
        'clientName': user.displayName ?? '',
        'clientEmail': user.email ?? '',
        'clientPhone': user.phoneNumber ?? '',
        'category': 'Construction',
        'description': q.description,
        'address': q.address,
        'budget': q.budget,
        'photoUrls': photoUrls,
        'photoCount': photoUrls.length,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 15));
      return QuoteResult.sent;
    } on TimeoutException {
      // Firestore keeps the request on the phone and sends it once online.
      return QuoteResult.queued;
    } on FirebaseException catch (e) {
      throw QuoteException(e.code == 'permission-denied'
          ? 'Quote requests are unavailable right now. Please call or message '
              'us and we will help.'
          : 'Your request could not be sent. Please try again.');
    }
  }
}
