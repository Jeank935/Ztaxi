import 'dart:async';
import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'driver_application.dart';
import 'driver_repository.dart';
import 'driver_status.dart';

// Without these limits a weak connection keeps the driver on the spinner:
// Storage retries uploads for 10 minutes and Firestore waits for the server.
const _uploadRetryTime = Duration(seconds: 30);
const _submitTimeout = Duration(seconds: 60);

const _connectionError =
    'No se pudo enviar el registro. Revisa tu conexión e inténtalo de nuevo.';

/// Server mode storage in `users/{uid}`. `firestore.rules` limits each field
/// and only lets the app set `driver_status` to [DriverStatus.pending], so a
/// driver cannot approve themselves.
///
/// License and registration photos are stored as Storage paths, not
/// download links, because a download link bypasses Storage rules.
class FirestoreDriverRepository implements DriverRepository {
  FirestoreDriverRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _storageOverride = storage;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FirebaseStorage? _storageOverride;

  /// Created on the first upload, so a registration without photos never
  /// touches Cloud Storage.
  late final FirebaseStorage _storage =
      (_storageOverride ?? FirebaseStorage.instance)
        ..setMaxUploadRetryTime(_uploadRetryTime);

  /// Cloud Storage needs the Blaze plan in new Firebase projects, and
  /// `taxi-zamora-pruebas` is still on the free plan. Until it changes, the
  /// registration asks for no photos. Once Storage is on and has rules that
  /// limit `drivers/{uid}` to its owner, return true here.
  @override
  bool get acceptsPhotos => false;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const DriverRegistrationException(
        'Inicia sesión antes de registrarte como conductor.',
      );
    }
    return uid;
  }

  @override
  Future<void> submit(DriverApplication application) async {
    final uid = _requireUid();
    try {
      await _send(uid, application).timeout(_submitTimeout);
    } on TimeoutException catch (error, stackTrace) {
      log(
        'Driver registration timed out',
        error: error,
        stackTrace: stackTrace,
      );
      throw const DriverRegistrationException(_connectionError);
    } on FirebaseException catch (error, stackTrace) {
      log(
        'Driver registration failed: ${error.code}',
        error: error,
        stackTrace: stackTrace,
      );
      throw const DriverRegistrationException(_connectionError);
    }
  }

  Future<void> _send(String uid, DriverApplication application) async {
    final folder = 'drivers/$uid';
    final profile = await _upload('$folder/perfil', application.photo);
    final license = await _upload('$folder/licencia', application.licensePhoto);
    final registration = await _upload(
      '$folder/matricula',
      application.registrationPhoto,
    );
    final vehicle = application.vehicle;
    await _userDoc(uid).set({
      'name': application.name,
      // Shown to passengers, so it keeps a download link.
      if (profile != null) 'image': await profile.getDownloadURL(),
      'vehicle_make': vehicle.make,
      'vehicle_model': vehicle.model,
      'vehicle_year': vehicle.year.toString(),
      'vehicle_number': vehicle.plate,
      'vehicle_color': vehicle.color,
      'cooperative': application.cooperative,
      'unit_number': application.unitNumber,
      // Delete stale paths when a document is not sent again.
      'license_path': license?.fullPath ?? FieldValue.delete(),
      'registration_path': registration?.fullPath ?? FieldValue.delete(),
      'driver_status': DriverStatus.pending,
    }, SetOptions(merge: true));
  }

  @override
  Future<bool> hasPendingApplication() async {
    final snapshot = await _userDoc(_requireUid()).get();
    return snapshot.data()?['driver_status'] == DriverStatus.pending;
  }

  /// Returns the uploaded file, or null when the driver did not add the
  /// photo.
  Future<Reference?> _upload(String path, DriverPhoto? photo) async {
    if (photo == null) return null;
    final snapshot = await _storage
        .ref(path)
        .putData(photo.bytes, SettableMetadata(contentType: photo.mimeType));
    return snapshot.ref;
  }
}
