import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Domain exception thrown by [AuthService] with user-friendly messages.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Real Firebase Authentication + Google Sign-In + per-UID Firestore profile service.
/// Never simulates authentication or creates shared/fake users.
class AuthService {
  AuthService({bool isFirebaseConfigured = false, String? setupError})
      : this._(isFirebaseConfigured, setupError);

  AuthService._(this._isFirebaseConfigured, this._setupError);

  static const Duration _authTimeout = Duration(seconds: 20);

  final bool _isFirebaseConfigured;
  final String? _setupError;
  bool _googleInitialized = false;

  bool get isFirebaseConfigured => _isFirebaseConfigured;
  String? get setupError => _setupError;

  /// Initializes Firebase at app startup without crashing if unconfigured.
  static Future<AuthService> initialize({FirebaseOptions? options}) async {
    try {
      await Firebase.initializeApp(options: options).timeout(_authTimeout);
      return AuthService(isFirebaseConfigured: true);
    } catch (e) {
      return AuthService(
        isFirebaseConfigured: false,
        setupError: 'Firebase initialization failed: $e',
      );
    }
  }

  FirebaseAuth get _auth {
    if (!_isFirebaseConfigured) {
      throw AuthFailure(
        _setupError ??
            'Firebase is not configured. Complete Firebase setup before signing in.',
      );
    }
    return FirebaseAuth.instance;
  }

  User? get currentUser => _isFirebaseConfigured ? _auth.currentUser : null;

  Stream<User?> get authStateChanges =>
      _isFirebaseConfigured ? _auth.authStateChanges() : const Stream.empty();

  Future<T> _withTimeout<T>(Future<T> future) {
    return future.timeout(
      _authTimeout,
      onTimeout: () => throw const AuthFailure(
        'Request timed out. Please check your internet connection and try again.',
      ),
    );
  }

  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _withTimeout(
        _auth.signInWithEmailAndPassword(
          email: email.trim(),
          password: password,
        ),
      );
      final user = credential.user;
      if (user != null) {
        await _withTimeout(user.getIdToken(true));
        await _syncUserDocument(user);
      }
      return credential;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapFirebaseError(e));
    }
  }

  Future<UserCredential> createAccountWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _withTimeout(
        _auth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        ),
      );
      final user = credential.user;
      if (user != null) {
        if (name.trim().isNotEmpty) {
          await _withTimeout(user.updateDisplayName(name.trim()));
          await _withTimeout(user.reload());
        }
        final freshUser = _auth.currentUser ?? user;
        await _withTimeout(freshUser.getIdToken(true));
        await _syncUserDocument(freshUser);
        if (!freshUser.emailVerified) {
          await _withTimeout(freshUser.sendEmailVerification());
        }
      }
      return credential;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapFirebaseError(e));
    }
  }

  Future<UserCredential> signInWithGoogle() async {
    final auth = _auth;
    try {
      if (!_googleInitialized) {
        await _withTimeout(GoogleSignIn.instance.initialize());
        _googleInitialized = true;
      }
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw const AuthFailure(
          'Google Sign-In is not supported on this platform.',
        );
      }

      final account = await _withTimeout(GoogleSignIn.instance.authenticate());
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure(
          'Unable to retrieve Google ID token. Check OAuth client configuration.',
        );
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCredential =
          await _withTimeout(auth.signInWithCredential(credential));
      final user = userCredential.user;
      if (user != null) {
        await _withTimeout(user.getIdToken(true));
        await _syncUserDocument(user);
      }
      return userCredential;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapFirebaseError(e));
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthFailure('Google sign-in was canceled.');
      }
      throw AuthFailure(
        'Google sign-in failed: ${e.description ?? e.code.name}',
      );
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _withTimeout(_auth.sendPasswordResetEmail(email: email.trim()));
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapFirebaseError(e));
    }
  }

  Future<void> sendEmailVerification() async {
    final user = currentUser;
    if (user == null) {
      throw const AuthFailure('No signed-in user found.');
    }
    try {
      await _withTimeout(user.sendEmailVerification());
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapFirebaseError(e));
    }
  }

  Future<User?> reloadCurrentUser() async {
    final user = currentUser;
    if (user == null) return null;
    await _withTimeout(user.reload());
    final refreshed = _auth.currentUser;
    if (refreshed != null) {
      // Force-refresh the ID token so Firestore rules see the updated email_verified claim.
      await _withTimeout(refreshed.getIdToken(true));
      await _syncUserDocument(refreshed);
    }
    return refreshed;
  }

  /// Synchronizes the current authenticated user's profile on session restore.
  Future<void> syncCurrentUserProfile() async {
    final user = currentUser;
    if (user == null) return;
    try {
      await _withTimeout(user.getIdToken(true));
      await _syncUserDocument(user);
    } catch (e) {
      debugPrint('[PrivacyGuard][Firestore] Session profile sync skipped: $e');
    }
  }

  Future<void> signOut() async {
    if (_isFirebaseConfigured) {
      await _withTimeout(_auth.signOut());
    }
    if (_googleInitialized) {
      await _withTimeout(GoogleSignIn.instance.signOut());
    }
  }

  /// Stores/updates the user's isolated record under `users/{uid}` in Firestore.
  /// Logs Firestore errors for diagnostics without blocking authentication.
  Future<void> _syncUserDocument(User user) async {
    try {
      final payload = <String, dynamic>{
        'uid': user.uid,
        'email': user.email,
        'displayName': user.displayName,
        'emailVerified': user.emailVerified,
        'lastSignInAt': FieldValue.serverTimestamp(),
      };
      await _withTimeout(
        FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set(payload, SetOptions(merge: true)),
      );
      debugPrint(
        '[PrivacyGuard][Firestore] Synced profile /users/${user.uid} '
        '(emailVerified=${user.emailVerified})',
      );
    } on FirebaseException catch (e) {
      debugPrint(
        '[PrivacyGuard][Firestore] Failed to sync /users/${user.uid}: '
        'code=${e.code}, message=${e.message}',
      );
    } catch (e) {
      debugPrint(
        '[PrivacyGuard][Firestore] Unexpected error syncing /users/${user.uid}: $e',
      );
    }
  }

  static String _mapFirebaseError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-disabled':
        return 'This account has been disabled. Contact support.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password. Please try again.';
      case 'email-already-in-use':
        return 'An account already exists with this email address.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'Network error. Check your internet connection.';
      default:
        return e.message ?? 'Authentication failed. Please try again.';
    }
  }
}
