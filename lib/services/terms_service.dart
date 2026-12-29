import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Exception thrown when verifying or saving Terms & Conditions fails.
class TermsFailure implements Exception {
  const TermsFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Stored record of a user's Terms & Conditions acceptance.
class TermsAcceptanceRecord {
  const TermsAcceptanceRecord({
    required this.termsAccepted,
    required this.termsVersion,
  });

  final bool termsAccepted;
  final String termsVersion;
}

/// Abstraction over Firestore `/users/{uid}/preferences/terms_acceptance`.
abstract class TermsAcceptanceStore {
  Future<TermsAcceptanceRecord?> readAcceptance(String uid);
  Future<void> saveAcceptance({
    required String uid,
    required String version,
  });
}

class FirestoreTermsAcceptanceStore implements TermsAcceptanceStore {
  FirestoreTermsAcceptanceStore({this.firestore});

  final FirebaseFirestore? firestore;
  static const Duration _timeout = Duration(seconds: 12);

  DocumentReference<Map<String, dynamic>> _docRef(String uid) {
    final db = firestore ?? FirebaseFirestore.instance;
    return db
        .collection('users')
        .doc(uid)
        .collection('preferences')
        .doc('terms_acceptance');
  }

  @override
  Future<TermsAcceptanceRecord?> readAcceptance(String uid) async {
    final snap = await _docRef(uid).get().timeout(_timeout);
    if (!snap.exists) return null;
    final data = snap.data();
    if (data == null) return null;
    return TermsAcceptanceRecord(
      termsAccepted: data['termsAccepted'] == true,
      termsVersion: data['termsVersion'] as String? ?? '',
    );
  }

  @override
  Future<void> saveAcceptance({
    required String uid,
    required String version,
  }) async {
    await _docRef(uid)
        .set(
          <String, dynamic>{
            'uid': uid,
            'termsAccepted': true,
            'termsVersion': version,
            'termsAcceptedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        )
        .timeout(_timeout);
  }
}

/// Manages versioned Terms & Conditions and Privacy Policy acceptance per UID.
class TermsService {
  TermsService({
    TermsAcceptanceStore? store,
    this.currentVersion = currentTermsVersion,
  }) : _store = store ?? FirestoreTermsAcceptanceStore();

  static const String currentTermsVersion = '1.0.0';
  static final TermsService instance = TermsService();

  final TermsAcceptanceStore _store;
  final String currentVersion;

  Future<bool> hasAcceptedCurrentTerms(String uid) async {
    if (uid.isEmpty) return false;
    try {
      final record = await _store.readAcceptance(uid);
      if (record == null) return false;
      return record.termsAccepted && record.termsVersion == currentVersion;
    } on TimeoutException {
      throw const TermsFailure(
        'Timed out while verifying Terms & Conditions. Please check your connection and retry.',
      );
    } on FirebaseException catch (e) {
      throw TermsFailure(
        e.message ?? 'Unable to verify Terms & Conditions in Firestore.',
      );
    } catch (_) {
      throw const TermsFailure(
        'Unable to verify Terms & Conditions. Please check your connection and retry.',
      );
    }
  }

  Future<void> acceptCurrentTerms(String uid) async {
    if (uid.isEmpty) {
      throw const TermsFailure('Authenticated user is required.');
    }
    try {
      await _store.saveAcceptance(uid: uid, version: currentVersion);
    } on TimeoutException {
      throw const TermsFailure(
        'Saving your acceptance timed out. Please check your connection and try again.',
      );
    } on FirebaseException catch (e) {
      throw TermsFailure(
        e.message ?? 'Failed to save Terms & Conditions acceptance.',
      );
    } catch (_) {
      throw const TermsFailure(
        'Unable to save Terms & Conditions acceptance. Please try again.',
      );
    }
  }
}
