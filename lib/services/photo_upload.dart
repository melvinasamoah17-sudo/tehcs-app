import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Uploads a customer's photos to their own folder, which only they and TEHCS
/// staff can open, and returns their web addresses in the same order.
Future<List<String>> uploadCustomerPhotos(
    String name, List<File> photos) async {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final urls = <String>[];
  for (var i = 0; i < photos.length; i++) {
    final ref =
        FirebaseStorage.instance.ref('chat_images/$uid/${name}_$i.jpg');
    await ref
        .putFile(photos[i], SettableMetadata(contentType: 'image/jpeg'))
        .timeout(const Duration(seconds: 60));
    urls.add(await ref.getDownloadURL());
  }
  return urls;
}
